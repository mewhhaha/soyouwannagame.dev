namespace unseen_statues_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Three things that only move while nobody looks. Each stands on one of nine plinths. Every step
// the game asks one question of each: can the player see it? If the answer has just turned to no,
// it is somewhere else already.

let LOOP = 16.0;
let WALK = 24.0;         // stage units per second
let TURNING = 2.5;       // radians per second
let WIDTH = 5.5;         // half the width of a statue, in stage units
let NEAR = 11.0;         // closer than this counts as seen, even behind your back

struct Spot { x: f64, y: f64 }
let PLINTHS = [Spot { 27, 25 }, Spot { 58, 15 }, Spot { 99, 15 }, Spot { 134, 26 }, Spot { 143, 57 },
               Spot { 121, 82 }, Spot { 80, 87 }, Spot { 38, 81 }, Spot { 17, 54 }];
struct Thing { at: i64 = 0, seen: bool = false, since: f64 = 9, from: i64 = 0, jumps: i64 = 0 }
struct World {
    x: f64 = 80, y: f64 = 52, face: f64 = -1.2, stride: f64 = 0, going: f64 = 0,
    things: Thing[3] = [Thing { at: 1, .. }, Thing { at: 4, .. }, Thing { at: 7, .. }],
    caught: i64 = 0, blink: f64 = 9, dice: i64 = 7,
}
var w = World {};

// Is any part of something this wide inside the torch beam? The angle grows by the statue's own
// half width, so an elbow at the edge of the light counts as seen.
fn in_view(s: Spot, half: f64, whole: bool) -> bool {
    let dx = s.x - w.x;
    let dy = s.y - w.y;
    let far = max(hypot(dx, dy), 0.1);
    if far < NEAR { return true; }
    let slack = if whole { atan2(WIDTH, far) } else { 0.0 };
    return abs(angle_delta(w.face, atan2(dy, dx))) < half + slack;
}

fn taken(k: i64) -> bool {
    for t in w.things { if t.at == k { return true; } }
    return false;
}

// Pick a free plinth. With the check on, it must also be out of sight.
fn choose(half: f64, whole: bool, check: bool) -> i64 {
    w.dice = (w.dice * 1103 + 12345) % 65536;
    let first = (w.dice / 7) % 9;
    for i in 9 {
        let k = (first + i * 4) % 9;
        if taken(k) { continue; }
        if check && in_view(PLINTHS[k], half, whole) { continue; }
        return k;
    }
    return -1;
}

fn pilot(t: f64) -> Input {
    // Look, turn away, look back.
    let aims = [-1.95, -1.95, 1.4, -1.95, -0.35, 2.75, -0.35, 0.9];
    let k = min(floor(t / 2.0), 7.0) as i64;
    let off = angle_delta(w.face, aims[k]);
    let step_in = if t % 2.0 > 1.1 && t % 2.0 < 1.55 { -0.7 } else { 0.0 };
    return Input { x: clamp(off * 5, -1, 1), y: if k % 2 == 1 { step_in } else { 0 - step_in } };
}

fn step(ctrl: Pad, half: f64, whole: bool, check: bool) {
    w.face = angle_delta(0, w.face + ctrl.x * TURNING * STEP);
    let go = 0 - ctrl.y;
    let nx = clamp(w.x + cos(w.face) * go * WALK * STEP, 32, 128);
    let ny = clamp(w.y + sin(w.face) * go * WALK * STEP, 30, 72);
    w.stride += hypot(nx - w.x, ny - w.y) * 0.46 * (if go < 0 { -1.0 } else { 1.0 });
    w.going += (abs(go) - w.going) * 10 * STEP;
    w.x = nx;
    w.y = ny;
    w.blink += STEP;
    for i in 3 {
        let was = w.things[i];
        let now = in_view(PLINTHS[was.at], half, whole);
        w.things[i].since += STEP;
        if was.seen && !now {
            let k = choose(half, whole, check);
            if k >= 0 {
                w.things[i] = Thing { at: k, seen: in_view(PLINTHS[k], half, whole), since: 0, from: was.at, jumps: was.jumps + 1 };
                // The mistake this lesson is about: it popped up in plain sight.
                if w.things[i].seen { w.caught += 1; w.blink = 0; }
                continue;
            }
        }
        w.things[i].seen = now;
    }
}

let RUIN = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_me;         // x, z, heading, stride
        vec4 u_state;      // time, half the beam, how fast they walk, flash of a mistake
        vec4 u_thing[3];   // x, z, how long since it moved, 1 in the light
        vec4 u_ghost[3];   // x, z of the place it left
    };
    const vec3 EYE = vec3(0.0, 13.0, -7.2);
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    vec3 plinth(int i) {
        vec2 s = i == 0 ? vec2(27.0, 25.0) : i == 1 ? vec2(58.0, 15.0) : i == 2 ? vec2(99.0, 15.0) : i == 3 ? vec2(134.0, 26.0) : i == 4 ? vec2(143.0, 57.0)
               : i == 5 ? vec2(121.0, 82.0) : i == 6 ? vec2(80.0, 87.0) : i == 7 ? vec2(38.0, 81.0) : vec2(17.0, 54.0);
        return vec3((s.x - 80.0) * 0.1, 0.0, (50.0 - s.y) * 0.1);
    }
    // Three statues: a robed figure, a stone hand, a horned head. All in one block of dark crystal.
    float statue(int i, vec3 p) {
        p.y -= 0.42;
        if (i == 0) {
            float d = limb(p, vec3(0.0, 0.1, 0.0), vec3(0.0, 1.25, 0.0), 0.36, 0.17) - 0.025 * sin(atan(p.z, p.x) * 9.0) * smoothstep(1.3, 0.3, p.y);
            d = blend(d, length(p - vec3(0.0, 1.52, -0.04)) - 0.19, 0.10);
            vec3 q = vec3(abs(p.x), p.yz);
            d = blend(d, min(limb(q, vec3(0.20, 1.18, 0.0), vec3(0.24, 0.90, -0.26), 0.09, 0.08), limb(q, vec3(0.24, 0.90, -0.26), vec3(0.03, 1.28, -0.34), 0.08, 0.05)), 0.05);
            return d;
        }
        if (i == 1) {
            float d = box(p - vec3(0.0, 0.62, 0.0), vec3(0.30, 0.34, 0.13), 0.11);
            d = blend(d, limb(p, vec3(0.0, -0.1, 0.0), vec3(0.0, 0.4, 0.0), 0.24, 0.20), 0.1);
            for (int k = 0; k < 4; k++) {
                float f = float(k), x = -0.24 + 0.16 * f, tall = 0.52 - 0.10 * abs(f - 1.4);
                d = blend(d, min(limb(p, vec3(x, 0.88, 0.0), vec3(x * 1.25, 0.95 + tall * 0.6, -0.05), 0.085, 0.075), limb(p, vec3(x * 1.25, 0.95 + tall * 0.6, -0.05), vec3(x * 1.35, 0.95 + tall, -0.17), 0.075, 0.055)), 0.04);
            }
            return blend(d, limb(p, vec3(0.25, 0.5, 0.0), vec3(0.52, 0.88, -0.08), 0.10, 0.065), 0.07);
        }
        vec3 q = vec3(abs(p.x), p.yz);
        float d = blend(egg(p - vec3(0.0, 0.62, 0.0), vec3(0.34, 0.46, 0.34)), egg(p - vec3(0.0, 0.34, -0.22), vec3(0.19, 0.24, 0.20)), 0.16);
        d = max(d, -(length(q - vec3(0.14, 0.64, -0.33)) - 0.095));
        d = blend(d, min(limb(q, vec3(0.24, 0.88, 0.0), vec3(0.55, 1.06, 0.05), 0.11, 0.08), limb(q, vec3(0.55, 1.06, 0.05), vec3(0.58, 1.46, -0.10), 0.08, 0.015)), 0.05);
        return d;
    }
    // 1 paving, 2 plinth, 3 pillar, 4 leaves, 5 lantern, 6 roots, 10 up the visitor, 20 to 22 the statues.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y, 1.0);
        for (int i = 0; i < 9; i++) {
            vec3 q = p - plinth(i);
            float d = length(q.xz) - 0.72;
            if (d > 0.4) { near(hit, d, 2.0); continue; }
            near(hit, min(can(q - vec3(0.0, 0.10, 0.0), 0.64, 0.10, 0.03), can(q - vec3(0.0, 0.29, 0.0), 0.50, 0.13, 0.04)), 2.0);
        }
        for (int i = 0; i < 3; i++) {
            vec3 q = p - vec3(u_thing[i].x, 0.0, u_thing[i].y);
            float d = length(q - vec3(0.0, 1.1, 0.0)) - 1.05;
            if (d > 0.3) { near(hit, d, 20.0); continue; }
            // They always face the middle of the ring.
            vec2 way = normalize(vec2(u_thing[i].x, u_thing[i].y) + 0.001);
            q.xz = vec2(q.x * way.y - q.z * way.x, dot(q.xz, way));
            near(hit, statue(i, q) * 0.85, 20.0 + float(i));
        }
        // Broken pillars and ivy past the ring.
        vec3 c = vec3(abs(p.x) - 7.3, p.y, abs(p.z - 0.1) - 4.35);
        float a = atan(c.z, c.x), tall = 1.5 + 1.3 * hash21(sign(p.xz) + 3.0);
        near(hit, max(length(c.xz) - 0.40 + 0.03 * cos(a * 10.0), p.y - tall - 0.25 * sin(a * 2.0 + p.x)) * 0.85, 3.0);
        near(hit, box(c - vec3(0.0, 0.12, 0.0), vec3(0.58, 0.14, 0.58), 0.04), 3.0);
        vec3 q = p - vec3(u_me.x, 0.0, u_me.y);
        q.xz = turn(u_me.z) * q.xz;
        spare = 1;
        person(hit, q, u_me.w, max(u_state.z, 0.1), false, 10.0);
        if (length(q - vec3(0.0, 1.0, 0.0)) < 1.5) {
            near(hit, limb(q, vec3(0.0, 1.38, -0.19), vec3(0.42, 1.18, -0.20), 0.07, 0.05), 10.0);
            near(hit, limb(q, vec3(0.38, 1.20, -0.20), vec3(0.62, 1.20, -0.20), 0.045, 0.07), 12.0);
            near(hit, box(q - vec3(-0.20, 1.18, 0.0), vec3(0.10, 0.24, 0.17), 0.05), 17.0);
        }
        return hit;
    }
    """, sculpt::RAYS, """
    void main() {
        vec2 stage = uv * vec2(160.0, 100.0);
        vec3 o = EYE, d = normalize(vec3((stage.x - 80.0) * 0.1, 0.0, (50.0 - stage.y) * 0.1) - EYE);
        vec2 hit = march(o, d, 8.0, 26.0, 100);
        vec3 p = o + d * hit.x, n = facing(p, 0.004), paint, glow = vec3(0.0);
        float k = hit.y, gloss = 0.1, rough = 0.5;
        if (k < 1.5) {
            // Round paving laid in rings, with moss in the joints.
            float r = length(p.xz * vec2(0.80, 1.0)), ring = floor(r / 0.85), count = 6.0 + 6.0 * ring;
            float a = atan(p.z, p.x * 0.80) / 6.2831853 * count + 0.5 * mod(ring, 2.0), stone = hash21(vec2(ring, mod(floor(a), count)));
            float joint = max(smoothstep(0.42, 0.485, abs(fract(r / 0.85) - 0.5)), smoothstep(0.5 - 0.055 / max(r / count * 6.28, 0.12), 0.5, abs(fract(a) - 0.5)));
            float moss = smoothstep(0.42, 0.72, fbm(p.xz * 1.3) + 0.30 * joint);
            paint = mix(vec3(0.17, 0.18, 0.21), vec3(0.32, 0.31, 0.32), stone) * (0.7 + 0.6 * fbm(p.xz * 3.0 + 50.0)) * (1.0 - 0.7 * joint);
            paint = mix(paint, vec3(0.05, 0.13, 0.05) * (0.6 + vnoise(p.xz * 9.0 + 200.0)), moss * 0.85);
            n = normalize(n + 0.22 * vec3(vnoise(p.xz * 4.0 + 40.0) - 0.5, 0.0, vnoise(p.xz * 4.0 + 90.0) - 0.5));
            gloss = 0.25;
        }
        else if (k < 3.5) paint = mix(vec3(0.30, 0.29, 0.30), vec3(0.06, 0.15, 0.06), smoothstep(0.45, 0.7, fbm(p.xz * 2.0 + p.y)));
        else if (k < 10.5) paint = vec3(0.80, 0.34, 0.07);
        else if (k < 11.5) paint = vec3(0.70, 0.46, 0.34);
        else if (k < 12.5) paint = vec3(0.09, 0.07, 0.07);
        else if (k < 13.5) paint = vec3(0.12, 0.13, 0.20);
        else if (k < 16.5) paint = vec3(0.05, 0.03, 0.03);
        else if (k < 18.0) paint = vec3(0.12, 0.30, 0.28);
        else {
            // Black crystal with stars inside.
            int i = int(k - 19.5);
            float age = u_thing[i].z;
            paint = vec3(0.10, 0.07, 0.17);
            vec3 cell = floor(p * 13.0);
            float star = step(0.93, hash21(cell.xz + cell.y * 17.0));
            glow = vec3(0.35, 0.22, 0.95) * (0.10 + star * (0.6 + 0.5 * sin(u_state.x * 3.0 + cell.x * 5.0)));
            glow += vec3(0.5, 0.3, 1.4) * exp(-age * 3.0) * 1.6;
            glow += vec3(0.30, 0.16, 0.75) * pow(1.0 - max(dot(n, -d), 0.0), 2.5);
            gloss = 1.4; rough = 0.25;
        }
        float ao = corners(p, n, 0.12);
        // Moonlight everywhere, and a torch that throws hard shadows.
        vec3 moon = normalize(vec3(-0.5, 0.75, 0.42));
        float moonlit = max(dot(n, moon), 0.0) * (dot(n, moon) > 0.0 ? shadow(p + n * 0.02, moon, 5.0, 8.0) : 0.0);
        vec3 lit = vec3(0.16, 0.26, 0.50) * 0.75 * moonlit + vec3(0.035, 0.055, 0.11) * ao;
        vec2 ahead = vec2(cos(u_me.z), sin(u_me.z));
        vec3 lamp = vec3(u_me.xy + ahead * 0.62 + vec2(ahead.y, -ahead.x) * 0.2, 0.0).xzy + vec3(0.0, 1.20, 0.0), way = lamp - p;
        float far = length(way);
        way /= far;
        vec2 off = p.xz - u_me.xy;
        float at = acos(clamp(dot(normalize(off + 0.0001), ahead), -1.0, 1.0)), edge = smoothstep(u_state.y + 0.015, u_state.y - 0.03, at);
        vec3 torch = vec3(0.0);
        if (edge > 0.0) torch = vec3(1.0, 0.80, 0.50) * edge * shadow(p + n * 0.02, way, far - 0.1, 14.0) * 10.0 / (3.0 + far * far * 0.42);
        lit += torch * max(0.15 + 0.85 * dot(n, way), 0.0);
        lit += vec3(1.0, 0.7, 0.4) * 0.35 * ao / (0.5 + 2.0 * dot(off, off));
        for (int i = 0; i < 3; i++) {
            // Light where one has just arrived, and where one has just left.
            vec3 g = vec3(u_ghost[i].x, 0.5, u_ghost[i].y) - p, h = vec3(u_thing[i].x, 0.9, u_thing[i].y) - p;
            lit += vec3(0.45, 0.25, 1.4) * (0.10 + 2.0 * exp(-u_thing[i].z * 3.0)) * ao / (0.4 + dot(h, h) * 1.4);
            lit += vec3(0.45, 0.25, 1.4) * 1.5 * exp(-u_thing[i].z * 2.2) * ao / (0.4 + dot(g, g) * 1.4);
        }
        vec3 col = paint * lit + glow + gloss * (shine(n, -d, way, rough) * torch * 0.5 + shine(n, -d, moon, rough) * vec3(0.2, 0.3, 0.6) * moonlit);
        // Dust in the beam.
        if (edge > 0.0) col += vec3(1.0, 0.75, 0.42) * 0.045 * edge * smoothstep(9.0, 0.0, length(off)) * (0.5 + vnoise(p.xz * 2.0 + u_state.x * 0.5));
        col += vec3(1.0, 0.05, 0.05) * u_state.w * 0.25 * length(uv - 0.5);
        col = film(vivid(col * 1.35, 1.12));
        vec2 v = uv - 0.5;
        color = vec4(col * (1.0 - 0.6 * dot(v, v)) + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_me: float4, u_state: float4, u_thing: float4[3], u_ghost: float4[3] }
var effect = gfx::Pipeline { 0 };

export "unseen-statues" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let half = number_control("beam", 64) * PI / 360;
    let whole = toggle("whole");
    let check = toggle("check");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(pilot(sim_time())), half, whole, check); }
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(RUIN); }
    var things = [float4 { 0.0, 0.0, 0.0, 0.0 }; 3];
    var ghosts = [float4 { 0.0, 0.0, 0.0, 0.0 }; 3];
    for t, i in w.things {
        let a = PLINTHS[t.at];
        let b = PLINTHS[t.from];
        things[i] = float4 { ((a.x - 80) * 0.1) as f32, ((50 - a.y) * 0.1) as f32, min(t.since, 9) as f32, if t.seen { 1.0 } else { 0.0 } };
        ghosts[i] = float4 { ((b.x - 80) * 0.1) as f32, ((50 - b.y) * 0.1) as f32, 0.0, 0.0 };
    }
    fill_screen_smooth(effect, Numbers {
        float4 { ((w.x - 80) * 0.1) as f32, ((50 - w.y) * 0.1) as f32, (0 - w.face) as f32, w.stride as f32 },
        float4 { time as f32, half as f32, w.going as f32, exp(-w.blink * 3) as f32 },
        things, ghosts,
    });
    var moves = 0;
    for t, i in w.things {
        moves += t.jumps;
        let a = PLINTHS[t.at];
        // An open eye over the ones that are being watched, a shut one over the rest.
        let s = sculpt::lifted(13, -7.2, a.x, a.y, 2.55);
        let y = max(s.y, 5.0);
        opacity(if t.seen { 1.0 } else { 0.55 });
        if t.seen {
            ell(s.x, y, 3.4, 2.0, "#fff3cf");
            ell(s.x, y, 1.45, 1.45, "#2a1748");
            ell(s.x - 0.4, y - 0.5, 0.45, 0.45, WHITE);
        } else {
            arc_stroke(s.x, y - 1.3, 3, 0.45, PI - 0.45, "#b9a6ff", 0.8);
        }
        opacity(1);
        // The jump itself, which the player never sees.
        if t.since < 0.9 && t.jumps > 0 {
            let b = PLINTHS[t.from];
            opacity(0.9 - t.since);
            line_w(b.x, b.y - 6, a.x, a.y - 6, if t.seen { "#ff5d6c" } else { "#a58bff" }, 1.0, 2.0, 2.0);
            opacity(1);
        }
    }
    round_rect(5, 85.5, 42, 10, 3, "rgba(12,10,30,0.78)");
    label("MOVED", 8.5, 88.5, "#b9a6ff", 4);
    label_number(moves, 0, 43, 87.6, WHITE, 5.4, 2);
    if !check || w.caught > 0 {
        round_rect(106, 85.5, 49, 10, 3, "rgba(12,10,30,0.78)");
        label("SEEN TO POP", 109.5, 88.5, "#ff9aa6", 4);
        label_number(w.caught, 0, 151, 87.6, if w.caught > 0 { "#ff6b7a" } else { WHITE }, 5.4, 2);
    }
}
