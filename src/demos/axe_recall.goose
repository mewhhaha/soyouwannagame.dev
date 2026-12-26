namespace axe_recall_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

// An axe that comes back. The way out is a plain throw. The way home is not physics at all: the
// game knows where the axe is, where the hand is and how long the trip may take, and draws a
// curve between them.

let LOOP = 6.4;
let OUT_SPEED = 26.0;    // metres per second
let HOME_SPEED = 20.0;
let PATIENCE = 1.5;      // no trip home takes longer than this, in seconds
let WIGGLE = 0.1;        // the axe shakes loose for this long first
let SETTLE = 0.35;       // the last part of the trip turns the handle to the hand

struct P { x: f64, y: f64, z: f64 }
let HAND = P { 0.42, 1.52, 0.35 };

let HELD = 0;
let THROWN = 1;
let STUCK = 2;
let HOMING = 3;
struct World {
    mode: i64 = 0, since: f64 = 0, clock: f64 = 0, spin: f64 = 0, trip: f64 = 0,
    at: P = P { 0.42, 1.52, 0.35 }, catch_age: f64 = 9, throw_age: f64 = 9, dummy: f64 = -1,
    trail: P[26] = [P { 0.0, 0.0, 0.0 }; 26], trails: i64 = 0,
}
var w = World {};

fn blend3(a: P, b: P, t: f64) -> P { P { a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t } }

// A quadratic curve: slide along two straight lines at once, then along the line between them.
fn bend(a: P, middle: P, b: P, t: f64) -> P { blend3(blend3(a, middle, t), blend3(middle, b, t), t) }

fn target(far: f64) -> P { P { -0.35, 1.55, far } }
fn elbow(far: f64, curve: bool) -> P {
    return if curve { P { 2.4 + far * 0.24, 2.3, far * 0.50 } } else { P { 0.05, 1.54, far * 0.5 } };
}
fn trip_time(far: f64, limit: bool) -> f64 {
    let plain = max(far / HOME_SPEED, 0.45);
    return if limit { min(plain, PATIENCE) } else { plain };
}
fn go(mode: i64) { w.mode = mode; w.since = 0; }

fn step(ctrl: Pad, far: f64, curve: bool, limit: bool) {
    w.clock += STEP;
    w.since += STEP;
    w.catch_age += STEP;
    w.throw_age += STEP;
    if w.dummy >= 0 { w.dummy += STEP; }
    let goal = target(far);
    if w.mode == HELD {
        w.at = HAND;
        if ctrl.action_pressed { go(THROWN); w.throw_age = 0; w.trails = 0; }
    } else if w.mode == THROWN {
        let t = w.since * OUT_SPEED / far;
        w.at = blend3(HAND, goal, min(t, 1.0));
        w.at.y += far * 0.05 * sin(PI * min(t, 1.0));
        w.spin -= 17 * STEP;
        if t >= 1 { go(STUCK); w.at = goal; w.spin = 0.5; }
    } else if w.mode == STUCK {
        if ctrl.action_pressed { go(HOMING); w.trip = trip_time(far, limit); w.trails = 0; }
    } else {
        let t = max(w.since - WIGGLE, 0.0) / w.trip;
        // Start slowly and arrive fast: that is what gives the catch its weight.
        let u = pow(min(t, 1.0), 1.35);
        w.at = bend(goal, elbow(far, curve), HAND, u);
        if t > 0 { w.spin += 15 * STEP; }
        if w.dummy < 0 && hypot(w.at.x - dummy_x(far), w.at.z - far * 0.5) < 0.9 { w.dummy = 0; }
        if t >= 1 { go(HELD); w.catch_age = 0; w.spin = 0; }
    }
    // Remember where the axe was, for the streak behind it.
    if w.mode == THROWN || w.mode == HOMING {
        if floor(w.clock * 60) != floor((w.clock - STEP) * 60) {
            for i in 25 { w.trail[25 - i] = w.trail[24 - i]; }
            w.trail[0] = w.at;
            w.trails = min(w.trails + 1, 26);
        }
    }
}
fn dummy_x(far: f64) -> f64 { bend(target(far), elbow(far, true), HAND, 0.5).x }

let CANYON = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_axe;      // x, y, z, spin
        vec4 u_state;    // time, distance to the tree, frost glow, how far through the arm's swing
        vec4 u_hand;     // where the throwing hand is, then 1 while the axe flies free
        vec4 u_dummy;    // x, z, how far it has fallen, kick from the catch
    };
    """, sculpt::TOOLS, sculpt::POSED, """
    // The axe about its grip: the handle runs up, the blade points ahead.
    // 20 wood, 21 steel, 22 leather, 23 rune
    void axe(inout vec2 hit, vec3 p, float size) {
        p /= size;
        float before = hit.x;
        near(hit, limb(p, vec3(0.0, -0.38, 0.0), vec3(0.0, 0.52, 0.0), 0.024, 0.026) * size, 20.0);
        near(hit, limb(p, vec3(0.0, -0.30, 0.0), vec3(0.0, -0.05, 0.0), 0.032, 0.032) * size, 22.0);
        vec3 b = p - vec3(0.0, 0.40, 0.0);
        // A bearded blade: a slab between two circles, thin towards the edge.
        float slab = abs(b.x) - 0.032 * smoothstep(0.34, 0.0, b.z) - 0.004;
        float shape = max(length(b.yz - vec2(-0.03, 0.10)) - 0.235, -(length(b.yz - vec2(0.27, 0.05)) - 0.16));
        shape = max(shape, -(length(b.yz - vec2(-0.27, 0.02)) - 0.15));
        near(hit, max(max(slab, shape), -b.z - 0.03) * 0.8 * size, 21.0);
        near(hit, box(b, vec3(0.042, 0.075, 0.06), 0.012) * size, 21.0);
        near(hit, box(b - vec3(0.0, 0.0, -0.11), vec3(0.03, 0.05, 0.06), 0.012) * size, 21.0);
        near(hit, max(abs(abs(b.x) - 0.036) - 0.004, abs(length(b.yz - vec2(-0.01, 0.10)) - 0.06) - 0.012) * size, 23.0);
    }
    // 1 snow, 2 rock, 3 tree, 4 fur, 5 hair, 6 straw, 7 rope, 10 up the thrower, 20 up the axe.
    vec2 scene(vec3 p) {
        float path = 0.6 * sin(p.z * 0.16);
        float side = abs(p.x - path);
        float snow = p.y - 0.10 * vnoise(p.xz * 0.9) - 0.9 * smoothstep(3.2, 6.5, side) * (0.6 + 0.8 * vnoise(p.xz * 0.35 + 4.0));
        vec2 hit = vec2(snow * 0.8, 1.0);
        // Canyon walls in slabs of basalt.
        float wall = 6.0 + 1.3 * vnoise(vec2(p.z * 0.22, sign(p.x) * 7.0)) - side;
        if (wall < 2.2) {
            // Columns of different depth, broken off at different heights.
            float c = p.z * 0.75, a = floor(c), h = hash11(a + 40.0 * step(0.0, p.x)), s = floor(p.y * 0.35 + 3.0 * h);
            wall += 0.75 * h + 0.45 * hash11(s + a * 7.0) + 0.22 * smoothstep(0.38, 0.5, abs(fract(c) - 0.5)) + 0.12 * vnoise(p.yz * 2.5);
            near(hit, wall * 0.62, 2.0);
        } else near(hit, wall - 1.2, 2.0);
        // The dead tree that takes the hit.
        vec3 t = p - vec3(-0.35, 0.0, u_state.y + 0.42);
        float d = length(t.xz) - 1.2;
        if (d > 0.5) near(hit, d, 3.0);
        else {
            float bark = 0.03 * sin(atan(t.z, t.x) * 11.0 + t.y * 1.5) + 0.02 * vnoise(vec2(atan(t.z, t.x) * 5.0, t.y * 3.0));
            near(hit, (length(t.xz) - mix(0.52, 0.34, clamp(t.y / 6.0, 0.0, 1.0)) - 0.3 * smoothstep(0.7, 0.0, t.y) - bark) * 0.8, 3.0);
            near(hit, limb(t, vec3(0.2, 3.0, 0.0), vec3(1.6, 4.2, 0.1), 0.13, 0.04), 3.0);
            near(hit, limb(t, vec3(-0.2, 2.6, 0.0), vec3(-1.5, 3.9, 0.0), 0.12, 0.03), 3.0);
            near(hit, max(abs(t.y - 1.55) - 0.36, abs(length(t.xz) - 0.47)) - 0.02, 7.0);
        }
        // A straw dummy that only the curved way home can reach.
        vec3 s = p - vec3(u_dummy.x, 0.0, u_dummy.y);
        d = length(s - vec3(0.0, 0.9, 0.0)) - 1.35;
        if (d > 0.3) near(hit, d, 6.0);
        else {
            s.xy = turn(-1.45 * u_dummy.z) * s.xy;
            near(hit, limb(s, vec3(0.0, 0.0, 0.0), vec3(0.0, 1.0, 0.0), 0.05, 0.05), 3.0);
            near(hit, limb(s, vec3(0.0, 0.8, 0.0), vec3(0.0, 1.35, 0.0), 0.19, 0.24) - 0.012 * sin(atan(s.z, s.x) * 24.0), 6.0);
            near(hit, length(s - vec3(0.0, 1.72, 0.0)) - 0.17, 6.0);
            near(hit, limb(s, vec3(-0.6, 1.3, 0.0), vec3(0.6, 1.3, 0.0), 0.07, 0.07), 6.0);
            near(hit, min(hoop(s - vec3(0.0, 1.55, 0.0), 0.12, 0.04), hoop(s - vec3(0.0, 1.0, 0.0), 0.225, 0.025)), 7.0);
        }
        // The thrower stands with their back to us. `posed` faces +x, so turn it to face the canyon.
        vec3 q = p - vec3(0.0, 0.06, 0.0);
        d = length(q - vec3(0.0, 1.0, 0.0)) - 1.45;
        if (d > 0.4) near(hit, d, 10.0);
        else {
            q = vec3(q.z, q.y, -q.x);
            vec3 hand = vec3(u_hand.z, u_hand.y - 0.06, -u_hand.x);
            float lean = 0.10 * u_state.w;
            vec3 hip = vec3(0.0, 0.92, 0.02), chest = vec3(0.05 + lean, 1.38, 0.0), head = vec3(0.09 + lean, 1.70, 0.02);
            posed(hit, q, hip, chest, head, hand, vec3(0.16, 1.02, 0.42), vec3(-0.20, 0.09, -0.24), vec3(0.24, 0.09, 0.24), 10.0);
            vec3 f = q - chest;
            float fluff = 0.022 * vnoise(vec2(atan(f.z, f.x) * 9.0, f.y * 26.0));
            near(hit, (egg(f - vec3(-0.03, 0.03, 0.0), vec3(0.24, 0.17, 0.34)) - fluff) * 0.8, 4.0);
            near(hit, (max(limb(q, chest - vec3(0.10, 0.0, 0.0), vec3(-0.17, 0.55, 0.0), 0.15, 0.25), -0.02 - q.x - 0.2) - fluff) * 0.8, 24.0);
            near(hit, hoop(q - vec3(0.0, 0.95, 0.0), 0.155, 0.035), 12.0);
            near(hit, max(egg(q - head - vec3(-0.02, 0.02, 0.0), vec3(0.135, 0.15, 0.122)), 0.03 - (q.y - head.y) + (q.x - head.x) * 0.9), 5.0);
            near(hit, limb(q, head + vec3(-0.11, -0.02, 0.0), head + vec3(-0.17, -0.30, 0.0), 0.045, 0.02), 5.0);
        }
        vec3 a = p - u_axe.xyz;
        d = length(a) - 0.95;
        if (d > 0.3) near(hit, d, 21.0);
        else {
            a.zy = turn(u_axe.w) * a.zy;
            axe(hit, a, 1.25);
        }
        return hit;
    }
    """, sculpt::RAYS, """
    void main() {
        vec3 o = vec3(1.0, 2.15, -2.9), d = looking(uv + vec2(0.0, 0.004 * u_dummy.w), 0.08, 1.05);
        vec3 to_sun = normalize(vec3(0.52, 0.42, 0.50));
        vec3 haze = mix(vec3(0.26, 0.40, 0.60), vec3(1.05, 0.66, 0.38), pow(max(dot(d, to_sun), 0.0), 4.0));
        vec2 hit = march(o, d, 1.0, 60.0, 120);
        vec3 p = o + d * hit.x, col = mix(haze, vec3(0.20, 0.42, 0.78), smoothstep(0.05, 0.6, d.y));
        vec2 cloud = puffs(d, to_sun, u_state.x * 0.01, 0.45);
        col = mix(col, mix(vec3(0.60, 0.68, 0.82), vec3(1.2, 1.05, 0.9), cloud.y), cloud.x * 0.7);
        if (hit.y > 0.5) {
            float k = hit.y;
            vec3 n = facing(p, 0.0015 * hit.x + 0.001), paint = vec3(0.5), glow = vec3(0.0);
            float gloss = 0.06, rough = 0.6;
            if (k < 1.5) { paint = vec3(0.80, 0.87, 0.96); gloss = 0.12; n = normalize(n + 0.10 * (vec3(vnoise(p.xz * 14.0), 0.5, vnoise(p.xz * 14.0 + 7.0)) - 0.5)); }
            else if (k < 2.5) {
                paint = mix(vec3(0.055, 0.065, 0.085), vec3(0.17, 0.17, 0.19), vnoise(p.yz * vec2(2.0, 3.0)));
                paint = mix(paint, vec3(0.80, 0.87, 0.96), smoothstep(0.35, 0.65, n.y + 0.3 * vnoise(p.xz * 3.0)));
            }
            else if (k < 3.5) paint = mix(vec3(0.07, 0.045, 0.03), vec3(0.22, 0.15, 0.10), vnoise(vec2(p.x * 14.0, p.y * 3.0)));
            else if (k < 4.5) paint = mix(vec3(0.12, 0.08, 0.055), vec3(0.42, 0.32, 0.22), vnoise(p.xy * 26.0));
            else if (k < 5.5) paint = vec3(0.18, 0.055, 0.02);
            else if (k < 6.5) paint = mix(vec3(0.42, 0.26, 0.07), vec3(0.85, 0.62, 0.22), vnoise(p.xy * vec2(40.0, 6.0)));
            else if (k < 7.5) paint = vec3(0.62, 0.06, 0.04);
            else if (k < 10.5) paint = vec3(0.10, 0.16, 0.22);
            else if (k < 11.5) paint = vec3(0.72, 0.50, 0.40);
            else if (k < 12.5) { paint = vec3(0.13, 0.065, 0.03); gloss = 0.2; }
            else if (k < 13.5) paint = vec3(0.10, 0.09, 0.09);
            else if (k < 20.5) paint = vec3(0.24, 0.12, 0.05);
            else if (k < 21.5) { paint = vec3(0.40, 0.48, 0.56); gloss = 1.4; rough = 0.28; glow = vec3(0.10, 0.55, 0.95) * u_state.z; }
            else if (k < 22.5) paint = vec3(0.11, 0.03, 0.02);
            else if (k < 23.5) { paint = vec3(0.05, 0.3, 0.5); glow = vec3(0.3, 1.6, 2.8) * (0.5 + u_state.z); }
            else paint = mix(vec3(0.20, 0.03, 0.02), vec3(0.42, 0.08, 0.05), vnoise(p.xy * 9.0));
            float open = dot(n, to_sun) > 0.0 ? shadow(p + n * 0.02, to_sun, 9.0, 9.0) : 0.0, ao = corners(p, n, 0.10);
            vec3 lit = vec3(1.25, 0.98, 0.72) * 1.55 * open * max(dot(n, to_sun), 0.0) + mix(vec3(0.20, 0.26, 0.36), vec3(0.24, 0.38, 0.66), 0.5 + 0.5 * n.y) * 0.80 * ao;
            // The axe is cold enough to light the snow.
            vec3 way = u_axe.xyz - p;
            lit += vec3(0.08, 0.55, 1.1) * (0.35 + 1.4 * u_state.z) * ao / (0.35 + dot(way, way)) * (k > 20.0 ? 0.3 : 1.0);
            float edge = pow(1.0 - max(dot(n, -d), 0.0), 3.5);
            col = paint * lit + gloss * 1.4 * shine(n, -d, to_sun, rough) * open + glow + edge * 0.30 * vec3(0.7, 0.85, 1.1) * ao * (k > 3.5 ? 1.0 : 0.3);
            col = mix(col, haze, 1.0 - exp(-hit.x * hit.x * 0.0007));
        }
        // Snowflakes on four sheets of air.
        for (int i = 0; i < 4; i++) {
            float f = float(i), size = 7.0 + 6.0 * f;
            vec2 q = uv * vec2(1.6, 1.0) * size + vec2(u_state.x * (0.5 + 0.2 * f) + 0.3 * sin(u_state.x + f), -u_state.x * (1.6 + 0.3 * f));
            vec2 id = floor(q);
            float r = length(fract(q) - 0.25 - 0.5 * vec2(hash21(id + f), hash21(id + f + 9.0)));
            col += 0.55 * step(0.55, hash21(id + 31.0 * f)) * smoothstep(0.055, 0.01, r);
        }
        col = film(vivid(col * 0.95, 1.08));
        vec2 v = uv - 0.5;
        color = vec4(col * (1.0 - 0.55 * dot(v, v)) + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_axe: float4, u_state: float4, u_hand: float4, u_dummy: float4 }
var effect = gfx::Pipeline { 0 };
let VIEW = sculpt::Lens { 1.0, 2.15, -2.9, 0.08, 1.05 };

export "axe-recall" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let far = number_control("far", 14);
    let curve = toggle("curve");
    let limit = toggle("limit");
    let settle = toggle("settle");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    let call = 1.0 + far / OUT_SPEED + 0.7;
    for i in steps {
        let t = sim_time();
        let press = (t > 0.8 && t < 0.9) || (t > call && t < call + 0.1);
        step(tick(Input { action: press }), far, curve, limit);
    }
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(CANYON); }

    // The spin only has to look right at the very end, so ease it to the angle that the hand needs.
    var spin = w.spin;
    var frost = 0.15;
    var left = 0.0;
    if w.mode == STUCK { spin = 0.35 + 0.12 * exp(-w.since * 14) * sin(w.since * 70); }
    if w.mode == HOMING {
        left = max(w.trip + WIGGLE - w.since, 0.0);
        frost = 1.0;
        if w.since < WIGGLE { spin = 0.35 + 0.16 * sin(w.since * 130); }
        if settle {
            let u = ease_in_out(clamp(1 - left / SETTLE, 0, 1));
            let turns = floor(spin / (2 * PI) + 0.5) * 2 * PI;
            spin = mix_value(spin, turns, u);
        }
    }
    if w.mode == THROWN { frost = 0.7; }
    if w.mode == HELD { spin = 0; frost = 0.15 + exp(-w.catch_age * 5); }

    // The arm: wind up and throw, hang loose, then reach out for the catch.
    var reach = P { 0.42, 1.52, 0.35 };
    let rest = P { 0.44, 0.98, 0.10 };
    var swing = 0.0;
    if w.mode == THROWN || w.mode == STUCK {
        let u = ease_in_out(clamp((w.throw_age - 0.12) / 0.5, 0, 1));
        reach = blend3(P { 0.22, 1.42, 0.55 }, rest, u);
        swing = 1 - u;
    }
    if w.mode == HOMING { reach = blend3(rest, HAND, ease_in_out(clamp(w.since / 0.25, 0, 1))); }
    if w.mode == HELD {
        let kick = exp(-w.catch_age * 9);
        reach = P { 0.42 - 0.10 * kick, 1.52 - 0.06 * kick, 0.35 - 0.42 * kick };
        swing = 0 - 0.8 * kick;
    }
    let shown = if w.mode == HELD { reach } else { w.at };
    let fall = if w.dummy < 0 { 0.0 } else { let u = min(w.dummy / 0.45, 1.0); u * u };
    fill_screen_smooth(effect, Numbers {
        float4 { shown.x as f32, shown.y as f32, shown.z as f32, spin as f32 },
        float4 { time as f32, far as f32, frost as f32, swing as f32 },
        float4 { reach.x as f32, reach.y as f32, reach.z as f32, 0.0 },
        float4 { dummy_x(far) as f32, (far * 0.5) as f32, fall as f32, (sin(w.catch_age * 60) * exp(-w.catch_age * 12)) as f32 },
    });

    // The way home, dotted on the air.
    if w.mode == STUCK || w.mode == HOMING {
        for i in 24 {
            let p = bend(target(far), elbow(far, curve), HAND, (i + 0.5) / 24);
            let s = sculpt::seen(VIEW, p.x, p.y, p.z);
            let r = clamp(0.045 * s.scale, 0.55, 1.2);
            ell(s.x, s.y, r + 0.3, r + 0.3, "rgba(10,40,70,0.55)");
            ell(s.x, s.y, r, r, "#ffe08a");
        }
        opacity(1);
    }
    // The streak: wide and bright at the axe, thin and dim behind it.
    if w.mode == THROWN || w.mode == HOMING {
        additive(true);
        for i in max(w.trails - 1, 0) {
            let a = sculpt::seen(VIEW, w.trail[i].x, w.trail[i].y, w.trail[i].z);
            let b = sculpt::seen(VIEW, w.trail[i + 1].x, w.trail[i + 1].y, w.trail[i + 1].z);
            let k = 1 - i / 26.0;
            if a.scale > 90 { continue; }
            opacity(0.50 * k * k);
            line_w(a.x, a.y, b.x, b.y, "#3fb4ff", 0.42 * a.scale * k);
            opacity(0.8 * k * k);
            line_w(a.x, a.y, b.x, b.y, "#d8f6ff", 0.10 * a.scale * k);
        }
        opacity(1);
        additive(false);
    }
    round_rect(100, 80, 55, 15, 3, "rgba(12,22,36,0.74)");
    let total = trip_time(far, limit);
    let gone = if w.mode == HOMING { clamp(w.since - WIGGLE, 0, w.trip) } else if w.mode == HELD && w.catch_age < 8 { total } else { 0.0 };
    label("WAY HOME", 103.5, 83, "#9fd8ff", 4);
    label_number(gone, 2, 144, 82.4, WHITE, 5, 2);
    label("s", 146, 83, "#9fd8ff", 4);
    round_rect(103.5, 90, 48, 1.8, 0.9, "rgba(255,255,255,0.18)");
    round_rect(103.5, 90, max(1.8, 48 * min(gone / 2.4, 1.0)), 1.8, 0.9, "#62c9ff");
    // The longest wait that is allowed.
    line_w(103.5 + 48 * PATIENCE / 2.4, 88.8, 103.5 + 48 * PATIENCE / 2.4, 93, if limit { "#ffd447" } else { "rgba(255,255,255,0.25)" }, 0.7);
}
