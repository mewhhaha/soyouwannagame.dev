namespace client_prediction_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Client-side prediction, as in QuakeWorld. The server owns the game. Your inputs travel to it,
// and its answers travel back, each taking half the ping. Every step is one tick of the clock.

let LOOP = 12.0;
let SPEED = 48.0;
let KEEP = 1024;                 // how many steps of history the ring buffers hold
let LEFT = 12.0;
let RIGHT = 148.0;
let TOP = 12.0;
let BOTTOM = 72.0;

struct World {
    n: i64 = 0,                              // steps since the start
    ix: f64[1024] = [0.0; 1024],             // your input on each step
    iy: f64[1024] = [0.0; 1024],
    sx: f64[1024] = [30.0; 1024],            // where the server had you after each step
    sy: f64[1024] = [44.0; 1024],
    x: f64 = 30, y: f64 = 44,                // where the client draws you
    rx: f64 = 30, ry: f64 = 44,              // the newest server state the client has received
    tx: f64 = 30, ty: f64 = 44,              // the server's state right now
    d: i64 = 0,                              // steps a message takes one way
}
var w = World {};

// A hazard only the server knows about: a heavy ball that shoves you away.
fn ball(step: f64) -> f64, f64 {
    let t = step * STEP;
    return 80 + 56 * sin(0.8 * t), 42 + 26 * sin(1.3 * t + 1);
}

// One step of movement. The server and the client run exactly this, so with no ball they agree.
fn walk_step(x: f64, y: f64, ix: f64, iy: f64) -> f64, f64 {
    return clamp(x + ix * SPEED * STEP, LEFT, RIGHT), clamp(y + iy * SPEED * STEP, TOP, BOTTOM);
}

fn input_at(i: i64) -> f64, f64 {
    if i < 0 { return 0.0, 0.0; }
    return w.ix[i % KEEP], w.iy[i % KEEP];
}

fn server_at(i: i64) -> f64, f64 {
    if i < 0 { return 30.0, 44.0; }
    return w.sx[i % KEEP], w.sy[i % KEEP];
}

// Nobody playing: chase where the ball is about to be, so it gets bumped, then wander off.
fn replay() -> Input {
    let t = sim_time();
    let here = max(w.n - 1, 0);
    let bx, by = ball(w.n + 40);
    let chase = t % 6.0 < 3.4;
    let tx = if chase { bx } else { 80 + 58 * sin(0.7 * t) };
    let ty = if chase { by } else { 42 + 26 * sin(1.1 * t + 0.5) };
    let dx = tx - w.sx[here % KEEP];
    let dy = ty - w.sy[here % KEEP];
    let d = max(hypot(dx, dy), 0.001);
    let go = clamp(d / 6, 0.0, 1.0);
    return Input { x: dx / d * go, y: dy / d * go };
}

fn step(ctrl: Pad, ping: f64, predict: bool) {
    let n = w.n;
    let d = floor(ping / 1000.0 / STEP + 0.5) as i64;
    w.d = d;
    w.ix[n % KEEP] = ctrl.x;
    w.iy[n % KEEP] = ctrl.y;

    // The server applies the input that left the client `d` steps ago.
    let jx, jy = input_at(n - d);
    let ox, oy = server_at(n - 1);
    var sx, sy = walk_step(ox, oy, jx, jy);
    let bx, by = ball(n);
    let gap = hypot(sx - bx, sy - by);
    if gap < 12 {
        // Pushed clear of the ball, and a little further.
        sx = clamp(bx + (sx - bx) / gap * 20, LEFT, RIGHT);
        sy = clamp(by + (sy - by) / gap * 20, TOP, BOTTOM);
    }
    w.sx[n % KEEP] = sx;
    w.sy[n % KEEP] = sy;
    w.tx = sx;
    w.ty = sy;

    // The newest state to arrive was sent `d` steps ago, so it holds your inputs up to step n - 2d.
    let rx, ry = server_at(n - d);
    w.rx = rx;
    w.ry = ry;
    var x = rx;
    var y = ry;
    if predict {
        // Prediction: start from the server's state, then replay every input it has not seen yet.
        for i in n - 2 * d + 1..n + 1 {
            let ix, iy = input_at(i);
            x, y = walk_step(x, y, ix, iy);
        }
    }
    w.x = x;
    w.y = y;
    w.n = n + 1;
}

// ---- the picture ----
let ARENA = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;     // seconds, the server's copy is worth showing, how far the ball has rolled, which way
        vec4 u_you;      // x, z, heading, stride
        vec4 u_copy;     // the same for the server's copy
        vec4 u_ball;     // x, z, how hard you run, 0
    };
    const vec3 EYE = vec3(0.0, 13.0, -6.0);
    const vec3 SUN = vec3(-0.55, 0.70, 0.35);
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    // 1 deck, 2 stone rim, 3 iron, 4 lava, 5 blue lamp, 6 green lamp, 10 ball, 11 spike. 20 you, 30 the server's copy.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y + 1.1 + 0.05 * vnoise(p.xz * 3.0 + u_time.x * 0.3), 4.0);
        // The deck stands on a block of masonry in a lake of lava.
        vec3 c = p - vec3(0.0, 0.0, 0.8);
        vec2 g = abs(fract(p.xz / 0.95 + vec2(0.0, 0.16)) - 0.5);
        float groove = 0.03 * smoothstep(0.455, 0.495, max(g.x, g.y));
        near(hit, box(c + vec3(0.0, 1.0, 0.0), vec3(7.72, 1.0 - groove, 3.95), 0.02), 1.0);
        vec2 e = abs(c.xz) - vec2(7.72, 3.92);
        float rim = length(max(e, 0.0)) + min(max(e.x, e.y), 0.0);
        near(hit, box(vec3(rim, p.y - 0.02, 0.0), vec3(0.13, 0.17, 1.0), 0.04), 2.0);
        // Short posts with lamps along the rim.
        vec3 k = vec3(mod(c.x + 0.97, 1.94) - 0.97, p.y, abs(c.z) - 3.92);
        near(hit, max(box(k - vec3(0.0, 0.18, 0.0), vec3(0.17, 0.30, 0.17), 0.04), abs(c.x) - 7.9), 2.0);
        near(hit, max(length(k - vec3(0.0, 0.52, 0.0)) - 0.10, abs(c.x) - 7.9), 5.0);
        // Below: your computer, the wires, and the server.
        near(hit, box(p - vec3(0.0, -0.42, -4.12), vec3(7.9, 0.30, 0.62), 0.05), 2.0);
        near(hit, min(length(p.yz - vec2(-0.08, -3.8)) - 0.075, length(p.yz - vec2(-0.08, -4.4)) - 0.075), 3.0);
        vec3 q = p - vec3(-6.7, 0.0, -4.1);
        if (length(q) < 1.8) {
            near(hit, box(q - vec3(0.0, 0.0, -0.18), vec3(0.62, 0.07, 0.34), 0.03), 3.0);
            vec3 r = q - vec3(0.0, 0.36, 0.24);
            r.yz = turn(-0.35) * r.yz;
            near(hit, box(r, vec3(0.62, 0.38, 0.05), 0.03), 3.0);
            near(hit, box(r - vec3(0.0, 0.0, -0.04), vec3(0.54, 0.31, 0.025), 0.01), 6.0);
        } else near(hit, length(q) - 1.3, 3.0);
        q = p - vec3(6.7, 0.0, -4.1);
        if (length(q) < 2.2) {
            q.x = mod(q.x + 0.31, 0.62) - 0.31;
            float all_of_it = abs(p.x - 6.7) - 0.93;
            near(hit, max(box(q - vec3(0.0, 0.42, 0.0), vec3(0.28, 0.52, 0.40), 0.03), all_of_it), 3.0);
            vec3 l = vec3(abs(q.x) - 0.12, mod(p.y, 0.20) - 0.10, q.z + 0.40);
            near(hit, max(max(box(l, vec3(0.07, 0.03, 0.02), 0.01), abs(p.y - 0.45) - 0.40), all_of_it), 5.0);
            l = vec3(abs(q.x) - 0.12, p.y - 0.94, mod(p.z, 0.20) - 0.10);
            near(hit, max(max(box(l, vec3(0.07, 0.02, 0.03), 0.01), abs(p.z + 4.1) - 0.3), all_of_it), 5.0);
        } else near(hit, length(q) - 1.7, 3.0);
        // The ball only the server knows about.
        q = p - vec3(u_ball.x, 0.68, u_ball.y);
        if (length(q) < 1.3) {
            q.xz = turn(u_time.w) * q.xz;
            q.xy = turn(u_time.z) * q.xy;
            near(hit, length(q) - 0.58, 10.0);
            for (int i = 0; i < 16; i++) {
                float z = 1.0 - 2.0 * (float(i) + 0.5) / 16.0, r = sqrt(1.0 - z * z), a = float(i) * 2.39996;
                vec3 way = vec3(r * cos(a), r * sin(a), z);
                near(hit, limb(q, way * 0.52, way * 0.84, 0.11, 0.012), 11.0);
            }
        } else near(hit, length(q) - 1.0, 10.0);
        q = p - vec3(u_you.x, 0.0, u_you.y);
        q.xz = turn(u_you.z) * q.xz;
        armed = true;
        person(hit, q / 0.95, u_you.w, u_ball.z, false, 20.0);
        if (length(q - vec3(0.0, 1.0, 0.0)) < 1.3) {
            q /= 0.95;
            near(hit, egg(q - vec3(0.05, 1.66, 0.0), vec3(0.155, 0.165, 0.14)), 27.0);
            near(hit, egg(vec3(q.x, q.y, abs(q.z)) - vec3(0.0, 1.42, 0.22), vec3(0.13, 0.10, 0.11)), 27.0);
            near(hit, box(q - vec3(-0.21, 1.20, 0.0), vec3(0.07, 0.17, 0.13), 0.03), 22.0);
        }
        if (u_time.y > 0.5) {
            q = p - vec3(u_copy.x, 0.0, u_copy.y);
            q.xz = turn(u_copy.z) * q.xz;
            person(hit, q / 0.95, u_copy.w, u_ball.z, false, 30.0);
        }
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 lava(vec2 q) {
        float t = u_time.x * 0.12;
        float m = fbm(q * 0.9 + vec2(t, -t) + 0.8 * fbm(q * 1.7 - t));
        return mix(mix(vec3(0.05, 0.010, 0.012), vec3(0.75, 0.07, 0.008), smoothstep(0.36, 0.50, m)), vec3(3.8, 1.10, 0.10), smoothstep(0.52, 0.72, m));
    }
    void main() {
        vec2 s = uv * vec2(160.0, 100.0);
        vec3 o = EYE, d = normalize(vec3((s.x - 80.0) * 0.1, 0.0, (50.0 - s.y) * 0.1) - EYE);
        vec2 hit = march(o, d, 9.0, 26.0, 110);
        vec3 p = o + d * hit.x, n = facing(p, 0.006), paint = vec3(0.3), glow = vec3(0.0), sun = normalize(SUN);
        float kind = hit.y, rough = 0.55, t = u_time.x;
        if (kind < 1.5) {
            vec2 g = p.xz / 0.95 + vec2(0.0, 0.16), id = floor(g), f = abs(fract(g) - 0.5);
            paint = mix(vec3(0.045, 0.055, 0.095), vec3(0.095, 0.095, 0.15), hash21(id)) * (0.65 + 0.7 * fbm(p.xz * 2.4));
            paint *= 1.0 - 0.55 * smoothstep(0.45, 0.49, max(f.x, f.y));
            // Brass inlay: a big ring and a rune in some of the tiles.
            float r = length(p.xz - vec2(0.0, 0.8));
            if (abs(r - 2.6) < 0.05 || abs(r - 2.85) < 0.022) { paint = vec3(0.75, 0.46, 0.16); rough = 0.25; }
            vec2 w = fract(g) - 0.5;
            if (hash21(id + 9.0) > 0.86 && abs(length(w) - 0.24) < 0.03) { paint = vec3(0.62, 0.38, 0.14); rough = 0.25; }
            rough = mix(rough, 0.25, smoothstep(0.5, 0.7, fbm(p.xz * 1.1 + 4.0)));
        }
        else if (kind < 2.5) paint = mix(vec3(0.10, 0.07, 0.07), vec3(0.19, 0.14, 0.13), vnoise(p.xz * 4.0 + p.y * 5.0));
        else if (kind < 3.5) { paint = vec3(0.06, 0.065, 0.09); rough = 0.3; }
        else if (kind < 4.5) glow = lava(p.xz);
        else if (kind < 5.5) glow = vec3(0.10, 0.75, 3.0) * (p.z < -3.4 ? 0.3 + 0.9 * step(0.45, hash21(floor(p.xy * vec2(8.0, 5.0)) + floor(t * 5.0))) : 0.9);
        else if (kind < 6.5) {
            vec2 q = vec2(p.x + 6.7, p.y);
            glow = vec3(0.02, 0.55, 0.30) * (0.6 + 0.4 * step(0.4, fract(p.y * 9.0))) + vec3(0.1, 1.8, 0.9) * smoothstep(0.05, 0.02, length(q - vec2(0.3 * sin(t), 0.35 + 0.1 * cos(t * 1.7))));
        }
        else if (kind < 10.5) { paint = vec3(0.40, 0.055, 0.06); rough = 0.28; vec3 q = p - vec3(u_ball.x, 0.68, u_ball.y); q.xz = turn(u_time.w) * q.xz; q.xy = turn(u_time.z) * q.xy; glow = vec3(3.2, 0.40, 0.02) * smoothstep(0.04, 0.0, abs(vnoise(q.xy * 4.0 + q.z * 3.0) - 0.5)) * 0.9; }
        else if (kind < 11.5) { paint = vec3(0.80, 0.70, 0.58); rough = 0.25; }
        else {
            float part = kind - 20.0;
            if (part < 0.5) paint = vec3(0.03, 0.46, 0.34);
            else if (part < 1.5) paint = vec3(0.75, 0.50, 0.36);
            else if (part < 2.5) paint = vec3(0.12, 0.10, 0.10);
            else if (part < 3.5) paint = vec3(0.10, 0.24, 0.22);
            else if (part < 6.5) paint = vec3(0.20, 0.21, 0.25);
            else { paint = vec3(0.08, 0.72, 0.50); rough = 0.25; }
        }
        float ao = corners(p, n, 0.09), open = (dot(n, sun) > 0.0 ? shadow(p + n * 0.015, sun, 5.0, 10.0) : 0.0);
        vec3 lit = vec3(1.05, 0.95, 1.15) * 1.15 * max(dot(n, sun), 0.0) * open + mix(vec3(0.32, 0.12, 0.06), vec3(0.15, 0.16, 0.32), n.y * 0.5 + 0.5) * ao;
        // Lava light creeps in from the sides, and the ball glows.
        vec2 e = abs(p.xz - vec2(0.0, 0.8)) - vec2(7.8, 4.0);
        lit += vec3(1.8, 0.42, 0.05) * exp(-abs(max(e.x, e.y)) * 1.6) * 0.55;
        vec3 to = vec3(u_ball.x, 0.6, u_ball.y) - p;
        lit += vec3(1.7, 0.22, 0.05) * 0.5 / (0.5 + dot(to, to)) * step(0.4, length(to));
        to = vec3(u_you.x, 1.4, u_you.y) - p;
        lit += vec3(0.05, 0.75, 0.50) * 0.45 / (0.6 + dot(to, to));
        vec3 col = paint * lit + glow + vec3(0.9, 0.9, 1.1) * shine(n, -d, sun, rough) * open * 0.16;
        if (kind > 29.5) {
            // The server's copy is a ghost made of light.
            float edge = pow(1.0 - max(dot(n, -d), 0.0), 1.5);
            col = vec3(0.10, 0.12, 0.17) + vec3(1.2, 1.35, 1.7) * (edge + 0.12) * (0.75 + 0.25 * step(0.5, fract(p.y * 14.0 - t * 2.0)));
        }
        // Heat rising over the lava.
        if (kind > 3.5 && kind < 4.5) col *= 0.85 + 0.3 * vnoise(p.xz * 2.0 + t);
        vec2 v = uv - 0.5;
        color = vec4(film(vivid(col, 1.1)) * (1.0 - 0.7 * dot(v, v)), 1.0);
    }
    """);

struct Numbers { u_time: float4, u_you: float4, u_copy: float4, u_ball: float4 }
var effect = gfx::Pipeline { 0 };

export "client-prediction" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let ping = number_control("ping", 200);
    let predict = toggle("predict");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()), ping, predict);
    }

    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(ARENA); }
    let bx, by = ball(w.n - 1);
    let ax, ay = ball(w.n);
    let off = hypot(w.tx - w.x, w.ty - w.y);
    let ix, iy = input_at(w.n - 1);
    let jx, jy = input_at(w.n - 1 - w.d);
    let going = hypot(ix, iy) > 0.1;
    fill_screen_smooth(effect, Numbers {
        float4 { time as f32, if off > 4 { 1.0 } else { 0.0 }, (w.n * STEP * 5) as f32, (-atan2(ay - by, ax - bx)) as f32 },
        float4 { ((w.x - 80) * 0.1) as f32, ((50 - w.y) * 0.1) as f32, (if going { -atan2(iy, ix) } else { 1.2 }) as f32, (time * 11) as f32 },
        float4 { ((w.tx - 80) * 0.1) as f32, ((50 - w.ty) * 0.1) as f32, (if hypot(jx, jy) > 0.1 { -atan2(jy, jx) } else { 1.2 }) as f32, (time * 11 + 1) as f32 },
        float4 { ((bx - 80) * 0.1) as f32, ((50 - by) * 0.1) as f32, if going { 1.0 } else { 0.0 }, 0.0 },
    });

    // The server's copy of you right now, then the newest copy the client has heard of.
    additive(true);
    radial_glow(w.rx, w.ry, 9, "rgba(40,120,255,0.35)", "#0000");
    additive(false);
    ring_w(w.rx, w.ry, 5.4, "#4aa8ff", 0.9);
    ring_w(w.tx, w.ty, 6.8, WHITE, 0.7, 2.4, 1.6);
    let head = sculpt::lifted(13, -6, w.tx, w.ty, 2.3);
    let bob = sin(time * 5) * 0.6;
    tri(head.x - 2, head.y - 3 + bob, head.x + 2, head.y - 3 + bob, head.x, head.y + bob, WHITE);
    // How far the client's picture is from the server's.
    if off > 4 { line_w(w.x, w.y, w.tx, w.ty, "#ffd447", 0.7, 1.4, 1.4); }

    // The wire: your inputs go right, the server's states come back left.
    if w.d > 0 {
        let gap = if w.d > 20 { 4 } else { 2 };
        additive(true);
        for k in w.d {
            if (w.n - k) % gap != 0 { continue; }
            let u = (k + 0.5) / w.d;
            let hx, hy = input_at(w.n - 1 - k);
            let busy = hypot(hx, hy) > 0.1;
            let x = 21 + 112 * u;
            let y = 154 - x;
            radial_glow(x, 88, if busy { 4.2 } else { 2.4 }, "rgba(40,255,180,0.8)", "#0000");
            additive(false);
            round_rect(x - 1.4, if busy { 86.4 } else { 87.4 }, 2.8, if busy { 3.2 } else { 1.2 }, 0.6, "#5cf2c0");
            additive(true);
            radial_glow(y, 94, 3.4, "rgba(60,150,255,0.8)", "#0000");
            additive(false);
            round_rect(y - 1.4, 93, 2.8, 2, 0.6, "#6cb8ff");
            additive(true);
        }
        additive(false);
    }
    label("your inputs", 24, 82.6, "#8dffdf", 3.2);
    label("server's answers", 132, 96, "#a5d4ff", 3.2, 2);
    opacity(0.86);
    round_rect(3, 3, 154, 8.4, 2.4, "#0d0f1f");
    opacity(1);
    ell(8.6, 7.2, 1.7, 1.7, "#35f0b8");
    label("what you see", 12, 5.3, WHITE, 3.6);
    ring_w(56, 7.2, 1.6, WHITE, 0.7);
    label("server now", 59.6, 5.3, WHITE, 3.6);
    ring_w(97, 7.2, 1.6, "#4aa8ff", 0.7);
    label("newest answer", 100.6, 5.3, WHITE, 3.6);
}
