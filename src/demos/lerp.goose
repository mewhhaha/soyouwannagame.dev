namespace lerp_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

let TICKS = 720;        // ticks per second: both frame rates land exactly on this clock
let SPEED = -log(0.9) * 60.0;  // the per-second pull that equals 0.1 per frame at 60 fps
let TRAIL = 96;
let SHOWN = 0.6;        // seconds of trail to draw
let STOPS = [[26.0, 24.0], [134.0, 24.0], [134.0, 76.0], [26.0, 76.0]];

struct Follower { fps: i64, x: f64 = 0, y: f64 = 0, trail: f64[3][96] = [[0.0, 0.0, -1e9]; 96], head: i64 = 0 }
struct World { tick: i64 = -1, timed: bool = false,
               followers: Follower[2] = [Follower { fps: 20, .. }, Follower { fps: 144, .. }] }
var w = World {};

fn lerp(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }

// One update of the follower. A fixed 0.1 is a tenth of the gap per frame, so more frames
// means more pull per second. 1 − exp(−speed × dt) gives the same pull per second at any rate.
fn follow(x: f64, target: f64, dt: f64, timed: bool) -> f64 {
    let fraction = if timed { 1 - exp(-SPEED * dt) } else { 0.1 };
    return lerp(x, target, fraction);
}

// The pointer, or without one a target that rests at a corner, then flicks to the next.
fn goal(t: f64, px: f64, py: f64, hover: bool) -> f64, f64 {
    if hover { return px, py; }
    let leg = floor(t / 1.5);
    let i = leg as i64 % 4;
    let u = ease_in_out(clamp((t - leg * 1.5 - 1.1) / 0.4, 0.0, 1.0));
    let a = STOPS[i];
    let b = STOPS[(i + 1) % 4];
    return lerp(a[0], b[0], u), lerp(a[1], b[1], u);
}

let CITY = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;       // seconds
        vec4 u_drone[2];   // x, z, and how far each one tilts along x and z. Pink, then blue
        vec4 u_goal;       // x, z of the lantern
    };
    const vec3 EYE = vec3(0.0, 13.0, -5.5);
    const vec3 PINK = vec3(3.0, 0.16, 0.95), BLUE = vec3(0.05, 0.85, 3.2), GOLD = vec3(3.0, 1.20, 0.12);
    """, sculpt::TOOLS, """
    // The streets run between blocks of 2.6 by 2.6. Every block has its own height.
    float tall(vec2 id) { float h = hash21(id + 5.0); return 0.9 + 3.4 * h * h; }
    vec2 city(vec3 p) {
        p.y += 7.0;
        vec2 id = floor(p.xz / 2.6), q = p.xz - (id + 0.5) * 2.6;
        float h = tall(id), r = hash21(id + 11.0);
        vec2 half_size = vec2(0.98 - 0.25 * r, 0.98 - 0.25 * hash21(id + 17.0));
        float d = box(vec3(q.x, p.y, q.y), vec3(half_size.x, h, half_size.y), 0.03);
        d = max(d, -box(vec3(q.x, p.y - h, q.y), vec3(half_size.x - 0.07, 0.07, half_size.y - 0.07), 0.0));
        // Set back floors on the tall ones, and tanks and vents on the roofs.
        if (h > 2.2) d = min(d, box(vec3(q.x, p.y - h, q.y), vec3(half_size.x * 0.6, 0.75 * r + 0.15, half_size.y * 0.6), 0.03));
        else d = min(d, can(vec3(q.x - 0.35, p.y - h - 0.15, q.y - 0.3 + 0.5 * r), 0.20, 0.24, 0.03));
        d = min(d, box(vec3(q.x + 0.45 * half_size.x, p.y - h, q.y + 0.4 * half_size.y), vec3(0.16, 0.16, 0.22), 0.02));
        vec2 hit = vec2(min(d, p.y), d < p.y ? 1.0 : 2.0);
        float edge = 1.3 - max(abs(q.x), abs(q.y));
        return vec2(min(hit.x, max(edge + 0.10, p.y - 5.6)), hit.y);
    }
    // 1 city, 2 street. 10 and 20 the drones: +0 shell, +1 dark, +2 light, +3 rotor. 30 lantern paper, 31 its frame.
    vec2 scene(vec3 p) {
        vec2 hit = p.y < -1.0 ? city(p) : vec2(p.y + 1.15, 1.0);
        hit.x *= 0.92;
        for (int i = 0; i < 2; i++) {
            vec3 q = p - vec3(u_drone[i].x, 0.0, u_drone[i].y);
            float kind = i == 0 ? 10.0 : 20.0, d = length(q) - 1.15;
            if (d > 0.3) { near(hit, d, kind); continue; }
            q.xy = turn(u_drone[i].z) * q.xy;
            q.zy = turn(u_drone[i].w) * q.zy;
            near(hit, blend(egg(q, vec3(0.34, 0.17, 0.34)), can(q - vec3(0.0, 0.05, 0.0), 0.22, 0.13, 0.05), 0.08), kind);
            near(hit, hoop(q, 0.335, 0.030), kind + 2.0);
            near(hit, length(q - vec3(0.0, 0.17, 0.0)) - 0.10, kind + 2.0);
            vec3 m = vec3(abs(q.x), q.y, abs(q.z));
            near(hit, limb(m, vec3(0.2, 0.0, 0.2), vec3(0.52, 0.06, 0.52), 0.05, 0.035), kind + 1.0);
            m -= vec3(0.52, 0.08, 0.52);
            near(hit, can(m, 0.055, 0.075, 0.02), kind + 1.0);
            near(hit, hoop(m, 0.27, 0.022), kind);
            m.xz = turn(u_time.x * 37.0) * m.xz;
            near(hit, box(m - vec3(0.0, 0.05, 0.0), vec3(0.24, 0.008, 0.028), 0.005), kind + 3.0);
        }
        vec3 q = p - vec3(u_goal.x, 0.06 * sin(u_time.x * 2.0), u_goal.y);
        float d = length(q) - 0.75;
        if (d > 0.3) near(hit, d, 30.0);
        else {
            q.xz = turn(u_time.x * 0.9) * q.xz;
            float a = atan(q.z, q.x);
            near(hit, egg(q, vec3(0.34, 0.36, 0.34)) + 0.012 * cos(a * 10.0), 30.0);
            near(hit, min(can(q - vec3(0.0, 0.34, 0.0), 0.15, 0.035, 0.01), hoop(q - vec3(0.0, 0.43, 0.0), 0.06, 0.014)), 31.0);
            near(hit, limb(q, vec3(0.0, -0.34, 0.0), vec3(0.0, -0.62, 0.0), 0.02, 0.04), 31.0);
        }
        return hit;
    }
    """, sculpt::RAYS, """
    void main() {
        vec2 s = uv * vec2(160.0, 100.0);
        vec3 o = EYE, d = normalize(vec3((s.x - 80.0) * 0.1, 0.0, (50.0 - s.y) * 0.1) - EYE);
        vec2 hit = march(o, d, 11.0, 28.0, 120);
        vec3 p = o + d * hit.x, n = facing(p, 0.006), paint = vec3(0.1), glow = vec3(0.0);
        float kind = hit.y, rough = 0.4, t = u_time.x;
        vec2 id = floor(p.xz / 2.6), q = p.xz - (id + 0.5) * 2.6;
        if (kind < 1.5) {
            float up = p.y + 7.0, r = hash21(id + 23.0);
            paint = mix(vec3(0.055, 0.050, 0.085), vec3(0.10, 0.085, 0.13), r);
            if (n.y < 0.5) {
                // Rows of windows, some of them lit.
                float along = abs(n.x) > abs(n.z) ? p.z : p.x;
                vec2 w = vec2(along * 5.5, up * 5.0), f = abs(fract(w) - 0.5);
                float lamp = hash21(floor(w) + id * 7.0);
                if (f.x < 0.30 && f.y < 0.30) {
                    paint = vec3(0.02, 0.03, 0.05);
                    if (lamp > 0.52) glow = (lamp > 0.90 ? vec3(0.35, 0.9, 1.6) : lamp > 0.80 ? vec3(1.5, 0.35, 0.9) : vec3(1.7, 0.90, 0.34)) * (0.35 + 0.7 * fract(lamp * 37.0));
                }
                // A neon sign down one corner.
                if (r > 0.45 && abs(q.x + 0.55) < 0.10 && n.z < -0.5 && fract(up * 2.2) < 0.72 && up > 0.6) glow = (r > 0.72 ? vec3(2.8, 0.2, 1.2) : vec3(0.1, 1.9, 2.4)) * (0.8 + 0.2 * step(0.1, vnoise(vec2(t * 6.0, r * 40.0))));
            } else {
                paint *= 0.7 + 0.6 * fbm(p.xz * 5.0);
                rough = 0.25;
                // Lit edges round the roof of some, and a red lamp on the tall ones.
                vec2 e = vec2(0.98 - 0.25 * hash21(id + 11.0), 0.98 - 0.25 * hash21(id + 17.0)) - abs(q);
                if (r > 0.60 && min(e.x, e.y) < 0.055 && min(e.x, e.y) > 0.015) glow = (r > 0.8 ? vec3(0.10, 1.2, 2.0) : vec3(2.0, 0.25, 1.0)) * 0.9;
                if (tall(id) > 2.6 && length(q) < 0.10) glow = vec3(4.0, 0.15, 0.08) * step(0.5, fract(t * 0.6 + r));
            }
        }
        else if (kind < 2.5) {
            // Streets with cars: warm lights one way, red the other.
            paint = vec3(0.030, 0.030, 0.045);
            rough = 0.15;
            for (int i = 0; i < 2; i++) {
                float across = i == 0 ? mod(p.x + 1.3, 2.6) - 1.3 : mod(p.z + 1.3, 2.6) - 1.3, along = i == 0 ? p.z : p.x;
                float lane = across > 0.0 ? 1.0 : -1.0, road = floor((i == 0 ? p.x : p.z) / 2.6 + 0.5);
                float run = along * 1.1 - lane * t * (1.3 + 0.5 * hash11(road + 3.0)), cell = floor(run), f = fract(run) - 0.5;
                if (hash21(vec2(cell, road * 3.0 + lane)) > 0.45) glow += (lane > 0.0 ? vec3(2.8, 1.9, 0.9) : vec3(3.0, 0.16, 0.05)) * smoothstep(0.11, 0.03, abs(abs(across) - 0.13)) * smoothstep(0.20, 0.04, abs(f));
                glow += vec3(0.6, 0.42, 0.18) * 0.18 * exp(-abs(across) * 7.0);
            }
        }
        else if (kind > 29.5) {
            if (kind < 30.5) { float a = atan(p.z - u_goal.y, p.x - u_goal.x); glow = vec3(3.0, 1.25, 0.16) * (0.75 + 0.25 * n.y); }
            else paint = vec3(0.45, 0.25, 0.08);
        }
        else {
            bool pink = kind < 19.5;
            float part = kind - (pink ? 10.0 : 20.0);
            vec3 mine = pink ? PINK : BLUE;
            if (part < 0.5) { paint = pink ? vec3(0.86, 0.46, 0.62) : vec3(0.46, 0.70, 0.90); rough = 0.22; }
            else if (part < 1.5) { paint = vec3(0.07, 0.07, 0.10); rough = 0.3; }
            else if (part < 2.5) glow = mine * 1.1;
            else paint = vec3(0.35, 0.36, 0.42);
        }
        vec3 moon = normalize(vec3(-0.45, 0.80, 0.40));
        float ao = corners(p, n, 0.12);
        vec3 lit = vec3(0.42, 0.50, 0.95) * max(dot(n, moon), 0.0) * (dot(n, moon) > 0.0 ? shadow(p + n * 0.02, moon, 5.0, 9.0) : 0.0) * 1.1 + mix(vec3(0.30, 0.12, 0.26), vec3(0.10, 0.12, 0.30), n.y * 0.5 + 0.5) * ao;
        // Everybody carries a searchlight that points straight down.
        for (int i = 0; i < 3; i++) {
            vec2 at = i < 2 ? u_drone[i].xy : u_goal.xy;
            vec3 ink = i == 0 ? PINK : i == 1 ? BLUE : GOLD, to = vec3(at.x, 0.0, at.y) - p;
            float down = max(to.y, 0.0), spread = length(to.xz) / (0.35 + 0.30 * down);
            lit += ink * 3.4 * smoothstep(1.0, 0.45, spread) * step(0.3, down) * max(n.y * 0.8 + 0.2, 0.0) * (i == 2 ? 0.45 : 1.0);
            lit += ink * 0.55 / (0.35 + dot(to, to)) * (0.4 + 0.6 * max(dot(n, normalize(to + 0.001)), 0.0)) * step(0.45, length(to));
        }
        vec3 col = paint * lit + glow + vec3(0.7, 0.8, 1.2) * shine(n, -d, moon, rough) * 0.07;
        // Mist between the towers takes on the colour of the signs.
        if (kind < 2.5) {
            float deep = smoothstep(-2.0, -7.0, p.y), m = fbm(p.xz * 0.5 + vec2(t * 0.05, 0.0));
            col = mix(col, mix(vec3(0.16, 0.05, 0.20), vec3(0.04, 0.12, 0.22), m), deep * (0.20 + 0.45 * m));
            // Keep the chase readable: the city stays in the dark.
            col *= 0.82;
        }
        // The beams show in the mist.
        for (int i = 0; i < 2; i++) {
            float sum = 0.0;
            for (int k = 0; k < 7; k++) {
                float y = -0.5 - 0.75 * float(k);
                vec3 q3 = o + d * ((y - o.y) / d.y);
                if (y < p.y) break;
                sum += smoothstep(1.0, 0.0, length(q3.xz - u_drone[i].xy) / (0.35 + 0.30 * -y));
            }
            col += (i == 0 ? PINK : BLUE) * sum * 0.020;
        }
        vec2 v = uv - 0.5;
        color = vec4(film(vivid(col, 1.1)) * (1.0 - 0.7 * dot(v, v)), 1.0);
    }
    """);

struct Numbers { u_time: float4, u_drone: float4[2], u_goal: float4 }
var effect = gfx::Pipeline { 0 };

export "lerp" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let timed = toggle("fixed");
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(CITY); }
    let mx = clamp(px, 6.0, 154.0);
    let my = clamp(py, 6.0, 94.0);
    let now = floor(time * TICKS) as i64;
    if w.tick < 0 || now < w.tick || now - w.tick > 3 * TICKS || timed != w.timed {
        // Replay the last three seconds; anything older has long faded out of the followers.
        let start = max(0, now - 3 * TICKS);
        let x, y = goal(start as f64 / TICKS, mx, my, hover);
        w = World { tick: start, timed: timed,
                    followers: [Follower { fps: 20, x: x, y: y, .. }, Follower { fps: 144, x: x, y: y, .. }] };
    }
    while w.tick < now {
        w.tick += 1;
        let gx, gy = goal(w.tick as f64 / TICKS, mx, my, hover);
        for &f in w.followers {
            if w.tick % (TICKS / f.fps) != 0 { continue; }
            let step = 1.0 / f.fps;
            f.x = follow(f.x, gx, step, timed);
            f.y = follow(f.y, gy, step, timed);
            f.trail[f.head] = [f.x, f.y, w.tick as f64];
            f.head = (f.head + 1) % TRAIL;
        }
    }

    let gx, gy = goal(time, mx, my, hover);
    let inks = ["#ff6fa5", "#5cc8ff"];
    let slow = w.followers[0];
    let fast = w.followers[1];
    // A drone leans the way it is pulled.
    fill_screen_smooth(effect, Numbers {
        float4 { time as f32, 0.0, 0.0, 0.0 },
        [float4 { ((slow.x - 80) * 0.1) as f32, ((50 - slow.y) * 0.1) as f32, clamp((gx - slow.x) * 0.012, -0.5, 0.5) as f32, clamp((slow.y - gy) * 0.012, -0.5, 0.5) as f32 },
         float4 { ((fast.x - 80) * 0.1) as f32, ((50 - fast.y) * 0.1) as f32, clamp((gx - fast.x) * 0.012, -0.5, 0.5) as f32, clamp((fast.y - gy) * 0.012, -0.5, 0.5) as f32 }],
        float4 { ((gx - 80) * 0.1) as f32, ((50 - gy) * 0.1) as f32, 0.0, 0.0 },
    });
    ring_w(gx, gy, 6.6 + 0.6 * sin(time * 3), "#ffd65c", 0.6, 3, 2);

    // One bead per update: sparse at 20 fps, a near-solid line at 144 fps.
    additive(true);
    for f, k in w.followers {
        for e in f.trail {
            let age = (w.tick - e[2]) / TICKS;
            if age > SHOWN || age < 0.02 { continue; }
            let size = (if k == 0 { 2.3 } else { 1.1 }) * (1 - age / SHOWN);
            radial_glow(e[0], e[1], size * 2.2, if k == 0 { "rgba(255,70,150,0.8)" } else { "rgba(50,160,255,0.6)" }, "#0000");
            ell(e[0], e[1], size * 0.6, size * 0.6, if k == 0 { "#ffd0e4" } else { "#c8ecff" });
        }
    }
    additive(false);
    let gap = hypot(slow.x - fast.x, slow.y - fast.y);
    if gap > 9 { line_w(slow.x, slow.y, fast.x, fast.y, "rgba(255,255,255,0.7)", 0.45, 1.6, 1.4); }

    round_rect(28, 88, 104, 9.6, 2.4, "rgba(8,8,28,0.88)");
    ell(34, 92.8, 1.7, 1.7, inks[0]);
    label("20 FPS", 38, 90.4, inks[0], 5);
    ell(65, 92.8, 1.7, 1.7, inks[1]);
    label("144 FPS", 69, 90.4, inks[1], 5);
    label("APART", 101, 91, "#a9acd6", 4);
    label_number(gap, 0, 128, 90.4, if gap > 1.5 { "#ffd65c" } else { "#8dffc0" }, 5, 2);
}
