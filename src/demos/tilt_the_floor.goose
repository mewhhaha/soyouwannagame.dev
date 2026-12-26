namespace tilt_the_floor_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

// The player never touches the ball. The stick leans the floor, and gravity does the pushing.
// The course stays level in memory. Leaning it is the same as leaning gravity the other way,
// so only the arrow of gravity moves, and the picture leans to match.

let GRAVITY = 9.8;
let BALL = 0.5;          // radius in metres
let LEAN_SPEED = 7.0;    // how fast the floor follows the stick
let DRAG = 0.28;         // speed lost to rolling, per second
let LOOP = 13.0;

// The course, in metres. x runs right and z runs away from the camera.
struct Slab { x: f64, z: f64, w: f64, d: f64 }   // middle and half size
let COURSE = [Slab { 0, 0, 2.2, 2.2 }, Slab { 0, 5.0, 0.95, 3.2 }, Slab { 2.6, 9.0, 3.6, 1.1 },
              Slab { 5.2, 12.4, 1.0, 2.6 }, Slab { 2.4, 15.8, 3.8, 1.0 }, Slab { 0, 20.0, 2.3, 3.4 }];
struct Spot { x: f64, z: f64 }
let WAY = [Spot { 0, 6.0 }, Spot { 0.2, 9.0 }, Spot { 4.9, 9.1 }, Spot { 5.2, 12.0 }, Spot { 5.0, 15.6 }, Spot { 0.4, 15.9 }, Spot { 0, 21.4 }, Spot { 0, 21.4 }];
let FRUIT = [Spot { 0, 3.6 }, Spot { 0, 6.4 }, Spot { 2.6, 9.1 }, Spot { 5.2, 12.4 }, Spot { 2.6, 15.8 }, Spot { 0, 18.4 }];
let GOAL_Z = 21.4;

struct World {
    x: f64 = 0, y: f64 = 0, z: f64 = -0.6, vx: f64 = 0, vy: f64 = 0, vz: f64 = 0,
    lean_x: f64 = 0, lean_z: f64 = 0,          // radians: downhill to the right, downhill ahead
    side: f64[3] = [1.0, 0.0, 0.0], up: f64[3] = [0.0, 1.0, 0.0],
    next: i64 = 0, got: bool[6] = [false; 6], fruit: i64 = 0, won: f64 = -1, fell: f64 = 0, clock: f64 = 0,
    look_x: f64 = 0, look_z: f64 = 0,
}
var w = World {};

fn floor_here(x: f64, z: f64) -> bool {
    for s in COURSE { if abs(x - s.x) < s.w + 0.1 && abs(z - s.z) < s.d + 0.1 { return true; } }
    return false;
}

// Turn one arrow painted on the ball about the axis (ax, 0, az).
fn roll(v: f64[3], ax: f64, az: f64, angle: f64) -> f64[3] {
    let c = cos(angle);
    let s = sin(angle);
    let along = (ax * v[0] + az * v[2]) * (1 - c);
    return [v[0] * c - az * v[1] * s + ax * along,
            v[1] * c + (az * v[0] - ax * v[2]) * s,
            v[2] * c + ax * v[1] * s + az * along];
}

// The replay steers like a careful player: lean towards the next corner, and lean back to brake.
fn pilot() -> Input {
    if w.won >= 0 { return Input { x: clamp(-w.vx, -1, 1), y: clamp(w.vz, -1, 1) }; }
    let to = WAY[min(w.next, 7)];
    let dx = to.x - w.x;
    let dz = to.z - w.z;
    let far = max(hypot(dx, dz), 0.01);
    let pace = min(3.9, 1.0 + far * 1.15);
    return Input { x: clamp((dx / far * pace - w.vx) * 1.1, -1, 1), y: clamp(0 - (dz / far * pace - w.vz) * 1.1, -1, 1) };
}

fn step(ctrl: Pad, most: f64) {
    w.clock += STEP;
    // The floor leans towards the stick, quickly but not at once.
    let ease = 1 - exp(-LEAN_SPEED * STEP);
    w.lean_x += (ctrl.x * most - w.lean_x) * ease;
    w.lean_z += (0 - ctrl.y * most - w.lean_z) * ease;
    let rolling = w.y <= 0.001 && w.y > -0.3 && floor_here(w.x, w.z);
    if rolling {
        w.y = 0;
        w.vy = 0;
        // A solid ball that rolls gets five sevenths of the pull along the slope. The rest spins it.
        w.vx += GRAVITY * sin(w.lean_x) * 5 / 7 * STEP;
        w.vz += GRAVITY * sin(w.lean_z) * 5 / 7 * STEP;
        w.vx *= 1 - DRAG * STEP;
        w.vz *= 1 - DRAG * STEP;
    } else {
        w.vy -= GRAVITY * 1.6 * STEP;
        w.y += w.vy * STEP;
        w.fell += STEP;
    }
    w.x += w.vx * STEP;
    w.z += w.vz * STEP;
    // Rolling without slipping: the ball turns by the distance covered over its radius.
    let speed = hypot(w.vx, w.vz);
    if speed > 0.001 {
        w.side = roll(w.side, w.vz / speed, 0 - w.vx / speed, speed * STEP / BALL);
        w.up = roll(w.up, w.vz / speed, 0 - w.vx / speed, speed * STEP / BALL);
    }
    let to = WAY[min(w.next, 7)];
    if hypot(to.x - w.x, to.z - w.z) < 0.75 && w.next < 7 { w.next += 1; }
    for f, i in FRUIT {
        if !w.got[i] && hypot(f.x - w.x, f.z - w.z) < 0.85 { w.got[i] = true; w.fruit += 1; }
    }
    if w.won < 0 && w.z > GOAL_Z - 0.2 && abs(w.x) < 1.4 && w.y > -0.3 { w.won = w.clock; }
    w.look_x += (w.x * 0.8 - w.look_x) * 3 * STEP;
    w.look_z += (w.z - w.look_z) * 6 * STEP;
    if w.fell > 1.3 || (playing() && w.won >= 0 && w.clock - w.won > 2.5) { w = World {}; }
}

let SKY = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ball;       // x, y, z, time
        vec4 u_lean;       // the lean that is drawn: right, ahead. Then where the camera looks: x, z
        vec4 u_side;       // two arrows painted on the ball, to show how it has rolled
        vec4 u_up;
        vec4 u_slab[6];    // the course
        vec4 u_fruit[6];   // x, z, 1 while it is there
        vec4 u_party;      // how long since the goal, heading of the passenger
    };
    """, sculpt::TOOLS, """
    // From the world as drawn to the level course: undo the lean, about the spot under the ball.
    vec3 level(vec3 p) {
        vec3 c = vec3(u_ball.x, 0.0, u_ball.z);
        p -= c;
        p.xy = turn(-u_lean.x) * p.xy;
        p.zy = turn(-u_lean.y) * p.zy;
        return p + c;
    }
    // 1 course, 2 its trim, 3 glass ball, 4 fruit, 5 goal post, 6 ribbon, 7 passenger, 8 beak, 9 eyes, 10 stalk.
    vec2 scene(vec3 p) {
        vec3 q = level(p);
        vec2 hit = vec2(1e5, 0.0);
        for (int i = 0; i < 6; i++) {
            vec3 l = q - vec3(u_slab[i].x, 0.0, u_slab[i].y);
            near(hit, box(l + vec3(0.0, 0.16, 0.0), vec3(u_slab[i].z, 0.16, u_slab[i].w), 0.04), 1.0);
            near(hit, box(l + vec3(0.0, 0.42, 0.0), vec3(u_slab[i].z - 0.12, 0.14, u_slab[i].w - 0.12), 0.05), 2.0);
        }
        for (int i = 0; i < 6; i++) {
            if (u_fruit[i].z < 0.5) continue;
            vec3 l = q - vec3(u_fruit[i].x, 0.62 + 0.08 * sin(u_ball.w * 3.0 + float(i)), u_fruit[i].y);
            float d = length(l) - 0.45;
            if (d > 0.2) { near(hit, d, 4.0); continue; }
            l.xz = turn(u_ball.w * 2.0 + float(i)) * l.xz;
            near(hit, min(length(l - vec3(0.13, -0.1, 0.0)), length(l - vec3(-0.13, -0.14, 0.03))) - 0.145, 4.0);
            near(hit, min(limb(l, vec3(0.13, 0.0, 0.0), vec3(0.02, 0.3, 0.0), 0.02, 0.02), limb(l, vec3(-0.13, 0.0, 0.0), vec3(0.02, 0.3, 0.0), 0.02, 0.02)), 10.0);
            near(hit, egg(l - vec3(0.13, 0.30, 0.0), vec3(0.13, 0.03, 0.06)), 10.0);
        }
        vec3 g = q - vec3(0.0, 0.0, 21.4);
        near(hit, max(abs(length(g.xy - vec2(0.0, 1.1)) - 1.55) - 0.13, abs(g.z) - 0.13) - 0.03, 5.0);
        if (u_party.x < 0.0) near(hit, box(g - vec3(0.0, 1.1, 0.04 * sin(g.x * 6.0 + u_ball.w * 5.0)), vec3(1.5, 0.12, 0.02), 0.01), 6.0);
        // The passenger stands up straight inside, whatever the ball does.
        vec3 b = p - vec3(u_ball.x, u_ball.y + 0.5, u_ball.z);
        float d = length(b) - 0.5;
        if (d > 0.1) { near(hit, d, 7.0); return hit; }
        b.xz = turn(u_party.y) * b.xz;
        float hop = 0.05 * abs(sin(u_ball.w * 9.0));
        b.y -= hop - 0.02;
        near(hit, blend(egg(b - vec3(0.0, -0.14, 0.0), vec3(0.24, 0.20, 0.21)), length(b - vec3(0.07, 0.10, 0.0)) - 0.165, 0.08), 7.0);
        near(hit, egg(b - vec3(-0.02, -0.12 + 0.05 * sin(u_ball.w * 18.0), sign(b.z) * 0.20), vec3(0.13, 0.08, 0.04)), 7.0);
        near(hit, limb(b, vec3(0.20, 0.08, 0.0), vec3(0.30, 0.06, 0.0), 0.05, 0.01), 8.0);
        near(hit, length(vec3(b.x - 0.19, b.y - 0.15, abs(b.z) - 0.085)) - 0.03, 9.0);
        near(hit, limb(vec3(b.xy, abs(b.z)), vec3(0.0, -0.3, 0.08), vec3(0.05, -0.42, 0.08), 0.025, 0.03), 8.0);
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 heaven(vec3 d) {
        vec3 to_sun = normalize(vec3(-0.45, 0.62, 0.55));
        vec3 col = mix(vec3(0.55, 0.82, 0.98), vec3(0.06, 0.26, 0.72), smoothstep(-0.05, 0.6, d.y));
        vec2 c = puffs(vec3(d.x, abs(d.y) + 0.02, d.z), to_sun, u_ball.w * 0.02, 0.52);
        if (d.y > 0.0) col = mix(col, mix(vec3(0.62, 0.72, 0.92), vec3(1.25, 1.2, 1.1), c.y), c.x * 0.8);
        else {
            // Far below: a sea of clouds with islands of deep blue between them.
            vec2 q = d.xz / (0.05 - d.y) * 1.3 + vec2(u_ball.x, u_ball.z) * 0.06 + u_ball.w * 0.03;
            float here = fbm(q + 0.4 * fbm(q * 2.0)), there = fbm(q + vec2(-0.12, 0.14) + 0.4 * fbm(q * 2.0));
            vec3 low = mix(vec3(0.03, 0.22, 0.52), mix(vec3(0.42, 0.56, 0.86), vec3(1.15, 1.08, 1.0), clamp(0.55 + (here - there) * 4.0, 0.0, 1.0)), smoothstep(0.36, 0.56, here));
            col = mix(col, low, smoothstep(0.0, -0.22, d.y));
        }
        return col + vec3(1.0, 0.75, 0.4) * 0.4 * pow(max(dot(d, to_sun), 0.0), 40.0);
    }
    void main() {
        vec3 o = vec3(u_lean.z, 5.3, u_lean.w - 6.6), d = looking(uv, 0.52, 1.15);
        vec3 to_sun = normalize(vec3(-0.45, 0.80, -0.30));
        vec2 hit = march(o, d, 2.0, 34.0, 90);
        vec3 p = o + d * hit.x, col = heaven(d);
        if (hit.y > 0.5) {
            vec3 n = facing(p, 0.003), q = level(p), paint = vec3(0.8);
            float gloss = 0.25, rough = 0.35;
            if (hit.y < 1.5) {
                float board = mod(floor(q.x * 1.0 + 0.5) + floor(q.z * 1.0 + 0.5), 2.0);
                float run = smoothstep(0.0, 22.0, q.z);
                paint = mix(mix(vec3(0.02, 0.42, 0.42), vec3(0.42, 0.08, 0.50), run), mix(vec3(0.46, 0.86, 0.66), vec3(0.98, 0.52, 0.62), run), board);
                if (n.y < 0.6) paint = vec3(0.95, 0.88, 0.75);
                gloss = 0.5;
            } else if (hit.y < 2.5) paint = vec3(0.98, 0.42, 0.10);
            else if (hit.y < 4.5) { paint = vec3(0.85, 0.02, 0.05); gloss = 1.0; rough = 0.2; }
            else if (hit.y < 5.5) { paint = fract(atan(q.y - 1.1, q.x) * 1.91) < 0.5 ? vec3(0.95, 0.10, 0.16) : vec3(0.96); gloss = 0.6; }
            else if (hit.y < 6.5) paint = mod(floor(q.x * 5.0) + floor(q.y * 8.0), 2.0) < 0.5 ? vec3(0.02) : vec3(0.95);
            else if (hit.y < 7.5) paint = vec3(1.0, 0.66, 0.05);
            else if (hit.y < 8.5) paint = vec3(1.0, 0.26, 0.02);
            else if (hit.y < 9.5) { paint = vec3(0.01); gloss = 2.0; rough = 0.15; }
            else paint = vec3(0.10, 0.45, 0.06);
            float open = dot(n, to_sun) > 0.0 ? shadow(p + n * 0.01, to_sun, 6.0, 12.0) : 0.0, ao = corners(p, n, 0.09);
            vec3 lit = vec3(1.0, 0.93, 0.80) * 1.55 * open * max(dot(n, to_sun), 0.0) + mix(vec3(0.42, 0.45, 0.60), vec3(0.40, 0.58, 0.85), 0.5 + 0.5 * n.y) * 0.75 * ao;
            float edge = pow(1.0 - max(dot(n, -d), 0.0), 4.0);
            col = paint * lit + gloss * (0.9 * shine(n, -d, to_sun, rough) * open + edge * 0.35 * vec3(0.6, 0.8, 1.0));
            col = mix(col, vec3(0.45, 0.70, 0.95), smoothstep(14.0, 34.0, hit.x) * 0.6);
        }
        // The clear shell, laid over whatever is behind it.
        vec3 c = o - vec3(u_ball.x, u_ball.y + 0.5, u_ball.z);
        float b = dot(c, d), h = b * b - dot(c, c) + 0.25;
        if (h > 0.0 && -b - sqrt(h) < hit.x) {
            vec3 n = normalize(c + d * (-b - sqrt(h)));
            vec3 far_n = normalize(c + d * (-b + sqrt(h)));
            float edge = pow(1.0 - max(dot(n, -d), 0.0), 2.5);
            // Two coloured rings turn with the ball. The far side shows through.
            for (int i = 1; i >= 0; i--) {
                vec3 m = i == 0 ? n : far_n;
                float a = abs(dot(m, u_side.xyz)), s = abs(dot(m, u_up.xyz));
                float band = smoothstep(0.17, 0.15, a), other = smoothstep(0.09, 0.07, s);
                float show = i == 0 ? 0.92 : 0.35, light = 0.45 + 0.75 * max(dot(m, to_sun), 0.0);
                col = mix(col, vec3(0.95, 0.10, 0.16) * light, band * show);
                col = mix(col, vec3(1.0, 0.95, 0.85) * light, other * show * (1.0 - band));
            }
            col = mix(col, heaven(reflect(d, n)), 0.08 + 0.6 * edge);
            col += 1.6 * shine(n, -d, to_sun, 0.16);
        }
        // Confetti at the goal.
        if (u_party.x > 0.0) for (int i = 0; i < 46; i++) {
            float f = float(i), t = u_party.x;
            vec2 at = vec2(0.5 + (hash11(f) - 0.5) * (0.25 + 1.1 * t), 0.42 - (0.35 + 0.5 * hash11(f + 9.0)) * t + 0.42 * t * t);
            vec2 l = turn(f + t * 9.0 * (hash11(f + 3.0) - 0.5)) * ((uv - at) * vec2(1.6, 1.0));
            if (abs(l.x) < 0.007 && abs(l.y) < 0.004 + 0.004 * abs(sin(t * 8.0 + f))) col = 1.3 * (0.5 + 0.5 * cos(f * 2.1 + vec3(0.0, 2.1, 4.2)));
        }
        col = film(vivid(col * 0.92, 1.12));
        vec2 v = uv - 0.5;
        color = vec4(col * (1.0 - 0.35 * dot(v, v)) + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_ball: float4, u_lean: float4, u_side: float4, u_up: float4, u_slab: float4[6], u_fruit: float4[6], u_party: float4 }
var effect = gfx::Pipeline { 0 };

export "tilt-the-floor" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let most = number_control("most", 18) * PI / 180;
    let shown = toggle("shown");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(if playing() { Input {} } else { pilot() }), most); }
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(SKY); }
    var slabs = [float4 { 0.0, 0.0, 0.0, 0.0 }; 6];
    for s, i in COURSE { slabs[i] = float4 { s.x as f32, s.z as f32, s.w as f32, s.d as f32 }; }
    var fruit = [float4 { 0.0, 0.0, 0.0, 0.0 }; 6];
    for f, i in FRUIT { fruit[i] = float4 { f.x as f32, f.z as f32, if w.got[i] { 0.0 } else { 1.0 }, 0.0 }; }
    let draw_x = if shown { w.lean_x } else { 0.0 };
    let draw_z = if shown { w.lean_z } else { 0.0 };
    fill_screen_smooth(effect, Numbers {
        float4 { w.x as f32, w.y as f32, w.z as f32, time as f32 },
        float4 { draw_x as f32, draw_z as f32, w.look_x as f32, w.look_z as f32 },
        float4 { w.side[0] as f32, w.side[1] as f32, w.side[2] as f32, 0.0 },
        float4 { w.up[0] as f32, w.up[1] as f32, w.up[2] as f32, 0.0 },
        slabs, fruit,
        float4 { if w.won < 0 { -1.0 } else { (w.clock - w.won + 0.01) as f32 }, atan2(0 - w.vz - 0.3, w.vx) as f32, 0.0, 0.0 },
    });
    // A level seen from above: the dot is the stick, and it shows which way is downhill.
    round_rect(5, 72, 24, 23, 4, "rgba(14,30,62,0.72)");
    ring_w(17, 83.5, 8.6, "rgba(255,255,255,0.35)", 0.6);
    line_w(17, 76, 17, 91, "rgba(255,255,255,0.2)", 0.4);
    line_w(9.5, 83.5, 24.5, 83.5, "rgba(255,255,255,0.2)", 0.4);
    let sx = 17 + 7 * w.lean_x / most;
    let sy = 83.5 - 7 * w.lean_z / most;
    line_w(17, 83.5, sx, sy, "#ffd447", 1.2);
    ell(sx, sy, 1.9, 1.9, "#ffd447");
    round_rect(31, 84, 47, 11, 3, "rgba(14,30,62,0.72)");
    label("LEAN", 34, 87.4, "#a9c8ff", 4);
    label_number(hypot(w.lean_x, w.lean_z) * 180 / PI, 0, 55, 86.4, WHITE, 5.4, 2);
    label("deg", 56.5, 87.4, "#a9c8ff", 4);
    for i in 6 { ell(130 + i * 4.6, 8, 1.6, 1.6, if i < w.fruit { "#ff3b4e" } else { "rgba(14,30,62,0.45)" }); }
}
