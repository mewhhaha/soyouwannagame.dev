namespace catch_bar_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

// One button, one bar. Holding the button pushes the bar up and letting go drops it. The bar has
// weight, so it answers late and overshoots, and keeping it still means tapping.

let LOOP = 15.0;
let LIFT = 1.55;         // pushes up, in bar lengths per second squared
let DROP = 1.35;         // pulls down
let BOUNCE = 0.42;       // how much speed is left after hitting the bottom
let FILL = 0.16;         // the catch meter, per second
let LEAK = 0.15;

struct World {
    bar: f64 = 0.1, v: f64 = 0, fish: f64 = 0.25, fv: f64 = 0, goal: f64 = 0.4, rest: f64 = 0.8,
    meter: f64 = 0.3, on: bool = false, clock: f64 = 0, dice: i64 = 5, held: bool = false, tug: f64 = 0,
    state: i64 = 0, since: f64 = 0, caught: i64 = 0,       // 0 fighting, 1 landed, 2 lost
}
var w = World {};

fn random() -> f64 {
    w.dice = (w.dice * 1103 + 12345) % 65536;
    return (w.dice % 1000) / 1000.0;
}

fn step(ctrl: Pad, size: f64, temper: f64, weight: bool) {
    w.clock += STEP;
    w.since += STEP;
    if w.state != 0 {
        if w.since > 3 { let n = w.caught; let d = w.dice; w = World { caught: n, dice: d, .. }; }
        return;
    }
    // The fish picks a depth, darts to it, rests a while and picks again.
    w.rest -= STEP;
    if w.rest <= 0 {
        w.goal = clamp(w.fish + (random() - 0.5) * (0.5 + temper * 0.9), 0.04, 0.96);
        w.rest = 0.35 + random() * (1.7 - temper);
    }
    w.fv += ((w.goal - w.fish) * (14 + 26 * temper) - w.fv * 6.5) * STEP;
    w.fish = clamp(w.fish + w.fv * STEP, 0.02, 0.98);
    // The bar. `bar` is its lower edge, from 0 at the bottom to 1 - size at the top.
    w.held = ctrl.jump || ctrl.action || ctrl.y < 0;
    if weight {
        w.v += (if w.held { LIFT } else { -DROP }) * STEP;
    } else {
        w.v = if w.held { 0.62 } else { -0.62 };
    }
    w.bar += w.v * STEP;
    if w.bar < 0 { w.bar = 0; w.v = if weight && w.v < -0.12 { -w.v * BOUNCE } else { 0.0 }; }
    if w.bar > 1 - size { w.bar = 1 - size; w.v = min(w.v, 0); }
    w.on = w.fish > w.bar && w.fish < w.bar + size;
    w.meter = clamp(w.meter + (if w.on { FILL } else { -LEAK }) * STEP, 0, 1);
    w.tug += ((if w.on { 1.0 } else { 0.35 }) - w.tug) * 6 * STEP;
    if w.meter >= 1 { w.state = 1; w.since = 0; w.caught += 1; }
    if w.meter <= 0 { w.state = 2; w.since = 0; }
}

// The replay aims a little ahead: it asks where the bar will be when its speed has run out.
fn pilot(size: f64) -> Input {
    let middle = w.bar + size / 2;
    let soon = middle + w.v * 0.30;
    return Input { jump: soon < w.fish + 0.02 };
}

let LAKE = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;     // seconds, how hard the fish pulls, landed since, lost since
        vec4 u_tip;      // the rod's tip x, y, z, and how far the rod bends
        vec4 u_float;    // the float x, y, z, ripples
        vec4 u_fish;     // x, y, z, turn. Only while it is out of the water
    };
    const vec3 EYE = vec3(0.3, 2.35, -5.6);
    """, sculpt::TOOLS, sculpt::NATURE, sculpt::PEOPLE, """
    vec3 base_of() { return vec3(-1.62, 1.28, 0.55); }
    // 1 jetty, 2 posts, 3 lantern glass, 4 lantern frame, 5 bucket, 6 reeds, 7 float, 8 rod, 9 fish, 10 up the angler, 17 hat, 18 far shore.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(1e5, 0.0);
        // Planks that run out over the water.
        vec3 q = p - vec3(-2.3, 0.30, -1.2);
        float gap = abs(fract(p.z * 3.2) - 0.5);
        near(hit, box(q, vec3(0.85, 0.05, 2.3), 0.02) + 0.02 * smoothstep(0.40, 0.48, gap), 1.0);
        q = vec3(abs(p.x + 2.3) - 0.80, p.y - 0.15, mod(p.z + 0.35, 1.5) - 0.75);
        near(hit, max(can(q, 0.075, 0.42, 0.02), max(p.z - 1.3, -3.6 - p.z)), 2.0);
        q = p - vec3(-3.02, 1.0, 1.02);
        near(hit, can(q + vec3(0.0, 0.3, 0.0), 0.07, 0.85, 0.02), 2.0);
        near(hit, limb(q, vec3(0.0, 0.46, 0.0), vec3(0.34, 0.52, 0.0), 0.025, 0.02), 4.0);
        q -= vec3(0.34, 0.30, 0.0);
        near(hit, can(q, 0.075, 0.09, 0.02), 3.0);
        near(hit, min(can(q - vec3(0.0, 0.12, 0.0), 0.10, 0.02, 0.01), can(q + vec3(0.0, 0.11, 0.0), 0.09, 0.02, 0.01)), 4.0);
        q = p - vec3(-2.85, 0.50, -0.1);
        near(hit, max(can(q, 0.17 + 0.12 * q.y, 0.16, 0.02), -can(q - vec3(0.0, 0.06, 0.0), 0.145 + 0.12 * q.y, 0.16, 0.01)), 5.0);
        // Reeds at the sides.
        q = p;
        float bank = q.x > 0.0 ? 5.2 : -5.4;
        if (abs(q.x - bank) < 1.7) {
            q.x -= bank;
            vec2 id = floor(q.xz / 0.34);
            vec2 l = q.xz - (id + 0.5) * 0.34;
            float h = hash21(id + bank), tall = 0.6 + 1.1 * h;
            l += 0.10 * (vec2(h, hash21(id + 4.0)) - 0.5) + vec2(0.05 * sin(u_time.x * 1.2 + h * 9.0) * q.y, 0.0);
            float d = max(length(l) - 0.012, q.y - tall);
            d = min(d, limb(vec3(l.x, q.y, l.y), vec3(0.0, tall - 0.24, 0.0), vec3(0.0, tall - 0.04, 0.0), 0.034, 0.03));
            near(hit, max(d, step(0.72, h) * 0.2) * 0.6, 6.0);
        } else near(hit, abs(q.x - bank) - 1.5, 6.0);
        // The angler, who leans back against the pull.
        q = p - vec3(-1.95, 0.35, 0.35);
        if (length(q - vec3(0.0, 0.95, 0.0)) < 1.7) {
            q.xz = turn(0.75) * q.xz;
            q.x += 0.13 * u_time.y * q.y;
            spare = 2;
            person(hit, q, 0.9, 0.55, false, 10.0);
            vec3 grip = vec3(0.42, 1.06, 0.02);
            near(hit, min(limb(q, vec3(0.0, 1.36, 0.19), vec3(0.14, 1.06, 0.24), 0.075, 0.06), limb(q, vec3(0.14, 1.06, 0.24), grip, 0.06, 0.045)), 10.0);
            near(hit, min(limb(q, vec3(0.0, 1.36, -0.19), vec3(0.10, 1.05, -0.24), 0.075, 0.06), limb(q, vec3(0.10, 1.05, -0.24), grip - vec3(0.14, 0.05, 0.0), 0.06, 0.045)), 10.0);
            vec3 h = q - vec3(0.03, 1.76, 0.0);
            near(hit, max(length(vec2(length(h.xz) * 0.42, h.y + 0.05 + 0.18 * length(h.xz))) - 0.115, length(h.xz) - 0.34) * 0.7, 17.0);
            near(hit, egg(h, vec3(0.135, 0.12, 0.135)), 17.0);
        } else near(hit, length(q - vec3(0.0, 0.95, 0.0)) - 1.4, 10.0);
        // The rod bends towards the fish.
        vec3 a = base_of(), b = u_tip.xyz, last_at = a;
        if (length(p - (a + b) * 0.5) < 2.4) for (int i = 1; i <= 7; i++) {
            float s = float(i) / 7.0;
            vec3 at = mix(a, b, s) + vec3(-0.10, 0.85, -0.10) * u_tip.w * s * (1.0 - s) * 2.0;
            near(hit, limb(p, last_at, at, mix(0.030, 0.010, s - 0.14), mix(0.030, 0.010, s)), 8.0);
            last_at = at;
        }
        q = p - u_float.xyz;
        near(hit, min(egg(q, vec3(0.085, 0.10, 0.085)), limb(q, vec3(0.0, 0.08, 0.0), vec3(0.0, 0.24, 0.0), 0.014, 0.010)), 7.0);
        if (u_fish.y > -0.5) {
            q = (p - u_fish.xyz) / 0.85;
            if (length(q) < 0.9) { q.xy = turn(u_fish.w) * q.xy; near(hit, fish(q, u_time.x * 22.0, 0.17) * 1.0, 9.0); }
            else near(hit, (length(q) - 0.6) * 0.85, 9.0);
        }
        return hit;
    }
    """, sculpt::RAYS, """
    const vec3 SUN = vec3(0.46, 0.10, 0.88);
    vec3 heaven(vec3 d) {
        float up = max(d.y, 0.0);
        vec3 col = mix(vec3(1.35, 0.52, 0.22), vec3(0.62, 0.22, 0.46), smoothstep(0.0, 0.22, up));
        col = mix(col, vec3(0.08, 0.10, 0.36), smoothstep(0.14, 0.62, up));
        float s = max(dot(d, normalize(SUN)), 0.0);
        col += vec3(1.5, 0.55, 0.16) * (0.55 * pow(s, 24.0) + 0.25 * pow(s, 5.0));
        col = mix(col, vec3(3.0, 1.9, 0.9), smoothstep(0.9983, 0.9990, s));
        vec2 c = puffs(vec3(d.x, up + 0.01, d.z), normalize(SUN + vec3(0.0, 0.3, 0.0)), u_time.x * 0.012, 0.48);
        col = mix(col, mix(vec3(0.42, 0.16, 0.36), vec3(1.6, 0.66, 0.36), c.y), c.x * 0.75);
        // Hills in three layers, each paler with distance, and firs along the nearest.
        float a = d.x / max(d.z, 0.1);
        for (int i = 0; i < 3; i++) {
            float f = float(i);
            float ridge = 0.125 - 0.040 * f + 0.075 * (fbm(vec2(a * (2.0 + 1.5 * f) + 9.0 * f, 3.0 + f)) - 0.5);
            if (i == 2) { float x = a * 34.0, h = hash11(floor(x)); ridge = 0.018 + 0.030 * h * (1.0 - 1.6 * abs(fract(x) - 0.5)) + 0.012 * vnoise(vec2(a * 5.0, 1.0)); }
            col = mix(col, mix(vec3(0.62, 0.26, 0.38), vec3(0.055, 0.050, 0.14), f / 2.0) + vec3(0.35, 0.10, 0.02) * pow(s, 8.0) * (1.0 - 0.45 * f), smoothstep(0.0, 0.0022, ridge - d.y));
        }
        return col;
    }
    float ripples(vec2 q) {
        float t = u_time.x, h = 0.5 * vnoise(q * vec2(1.6, 3.4) + vec2(t * 0.35, -t * 0.55)) + 0.25 * vnoise(q * vec2(3.6, 7.0) - vec2(t * 0.6, t * 0.8));
        float r = length(q - u_float.xz);
        return h * 0.045 + 0.018 * u_float.w * sin(r * 17.0 - t * 9.0) * exp(-r * 1.5);
    }
    vec3 surface(vec3 o, vec3 d, vec2 hit) {
        vec3 p = o + d * hit.x, n = facing(p, 0.003), paint = vec3(0.4), glow = vec3(0.0), sun = normalize(SUN + vec3(0.0, 0.12, 0.0));
        float k = hit.y, gloss = 0.10;
        if (k < 1.5) paint = mix(vec3(0.16, 0.085, 0.045), vec3(0.34, 0.20, 0.11), hash11(floor(p.z * 3.2))) * (0.7 + 0.5 * vnoise(vec2(p.x * 2.0, p.z * 26.0)));
        else if (k < 2.5) paint = vec3(0.15, 0.085, 0.05);
        else if (k < 3.5) glow = vec3(3.0, 1.45, 0.35);
        else if (k < 4.5) paint = vec3(0.03, 0.03, 0.035);
        else if (k < 5.5) paint = vec3(0.24, 0.40, 0.46);
        else if (k < 6.5) paint = mix(vec3(0.07, 0.12, 0.04), vec3(0.24, 0.12, 0.05), step(0.9, p.y));
        else if (k < 7.5) { paint = p.y > u_float.y ? vec3(0.95, 0.06, 0.05) : vec3(0.95); gloss = 0.6; }
        else if (k < 8.5) { paint = vec3(0.35, 0.14, 0.04); gloss = 0.5; }
        else if (k < 9.5) { paint = mix(vec3(0.95, 0.80, 0.60), vec3(0.95, 0.32, 0.10), smoothstep(-0.05, 0.12, (p - u_fish.xyz).y + 0.05 * sin(p.x * 30.0))); gloss = 1.5; }
        else if (k < 10.5) paint = vec3(0.12, 0.30, 0.42);
        else if (k < 11.5) paint = vec3(0.74, 0.44, 0.30);
        else if (k < 12.5) paint = vec3(0.12, 0.07, 0.04);
        else if (k < 13.5) paint = vec3(0.24, 0.20, 0.17);
        else if (k > 16.5) paint = vec3(0.72, 0.52, 0.22);
        else paint = vec3(0.12, 0.05, 0.02);
        float ao = corners(p, n, 0.08);
        vec3 lit = vec3(1.5, 0.62, 0.26) * 1.5 * max(dot(n, sun), 0.0) * shadow(p + n * 0.01, sun, 4.0, 10.0) + mix(vec3(0.22, 0.13, 0.16), vec3(0.30, 0.24, 0.42), 0.5 + 0.5 * n.y) * ao;
        vec3 way = vec3(-2.68, 1.30, 0.95) - p;
        lit += vec3(1.0, 0.50, 0.16) * 0.8 * ao * (0.3 + 0.7 * max(dot(n, normalize(way)), 0.0)) / (0.20 + dot(way, way));
        float rim = pow(1.0 - max(dot(n, -d), 0.0), 3.0) * (0.4 + 0.6 * max(dot(d, sun), 0.0));
        return paint * lit + glow + rim * vec3(1.2, 0.50, 0.26) * ao * 0.8 + gloss * shine(n, -d, sun, 0.3) * vec3(1.5, 0.8, 0.5);
    }
    void main() {
        vec3 o = EYE, d = looking(uv, 0.13, 1.05);
        float sea = d.y < 0.0 ? (0.02 - o.y) / d.y : 1e4;
        vec2 hit = march(o, d, 1.0, min(sea, 24.0), 100);
        vec3 col;
        if (hit.y > 0.5 && hit.x < sea) col = surface(o, d, hit);
        else if (d.y >= 0.0) col = heaven(d);
        else {
            // The lake: a mirror that ripples, over dark green.
            vec3 p = o + d * sea;
            float e = 0.02 + 0.004 * sea, h = ripples(p.xz);
            vec3 n = normalize(vec3(h - ripples(p.xz + vec2(e, 0.0)), e * (1.0 + 0.10 * sea), h - ripples(p.xz + vec2(0.0, e))));
            vec3 r = reflect(d, n);
            r.y = abs(r.y);
            vec3 mirror = heaven(r);
            if (sea < 11.0) {
                vec2 again = march(p, r, 0.03, 7.0, 34);
                if (again.y > 0.5) mirror = surface(p, r, again) * 0.75;
            }
            float f = 0.04 + 0.96 * pow(1.0 - max(dot(n, -d), 0.0), 5.0);
            vec3 deep = mix(vec3(0.012, 0.055, 0.075), vec3(0.03, 0.12, 0.12), vnoise(p.xz * 0.8));
            col = mix(deep, mirror, clamp(f * 1.6 + 0.14, 0.0, 1.0));
            float ring_at = length(p.xz - u_float.xz);
            col += vec3(1.1, 0.75, 0.6) * u_float.w * smoothstep(0.05, 0.0, abs(ring_at - 0.16 - 0.05 * sin(u_time.x * 11.0))) * 0.35;
            // A dark shape turning under the float.
            vec2 s = turn(u_time.x * 1.7) * (p.xz - u_float.xz - 0.25 * vec2(sin(u_time.x * 1.3), cos(u_time.x * 1.7)));
            if (u_time.z < 0.0) col *= 1.0 - 0.6 * smoothstep(1.0, 0.4, length(s / vec2(0.55, 0.16)));
        }
        // Spray where the fish breaks the surface.
        float since = max(u_time.z, u_time.w);
        if (since >= 0.0 && since < 1.1) for (int i = 0; i < 34; i++) {
            float f = float(i), a = hash11(f) * 6.283, speed = 0.6 + 1.5 * hash11(f + 5.0);
            vec3 at = u_float.xyz + vec3(cos(a) * speed * since * 0.7, (1.6 + 2.0 * hash11(f + 8.0)) * since - 4.4 * since * since, sin(a) * speed * since * 0.7);
            if (at.y < 0.0) continue;
            float near_ray = length(cross(at - o, d));
            col += vec3(1.3, 0.85, 0.65) * smoothstep(0.035, 0.008, near_ray) * 0.9;
        }
        // Fireflies.
        for (int i = 0; i < 12; i++) {
            float f = float(i);
            vec3 at = vec3(mix(-4.5, 4.5, hash11(f + 2.0)) + 0.4 * sin(u_time.x * 0.7 + f), 0.5 + 1.2 * hash11(f + 6.0) + 0.2 * sin(u_time.x + f * 2.0), 1.0 + 3.0 * hash11(f + 9.0));
            float r = length(cross(at - o, d));
            col += vec3(1.2, 1.0, 0.3) * 0.0009 / (0.0006 + r * r) * (0.5 + 0.5 * sin(u_time.x * 2.2 + f * 1.9)) * 0.35;
        }
        col = film(vivid(col * 0.95, 1.1));
        vec2 v = uv - 0.5;
        color = vec4(col * (1.0 - 0.5 * dot(v, v)) + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_time: float4, u_tip: float4, u_float: float4, u_fish: float4 }
var effect = gfx::Pipeline { 0 };

let TOP = 9.0;           // the track on the stage
let LONG = 78.0;

export "catch-bar" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let size = number_control("size", 26) / 100;
    let temper = number_control("temper", 0.5);
    let weight = toggle("weight");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(if playing() { Input {} } else { pilot(size) }), size, temper, weight); }
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(LAKE); }

    // The float follows the fish below, and the rod's tip follows the float.
    let pull = if w.state == 0 { w.tug } else { 0.1 };
    let fx = 0.55 + 0.45 * sin(w.clock * 0.9) + 0.25 * sin(w.clock * 2.3);
    let fz = 1.9 + 0.5 * sin(w.clock * 0.7 + 1);
    let fy = 0.03 - 0.05 * pull * (0.5 + 0.5 * sin(w.clock * 9));
    var fish = float4 { 0.0, -9.0, 0.0, 0.0 };
    if w.state == 1 {
        // Out of the water on an arc, onto the jetty.
        let u = min(w.since / 1.15, 1.0);
        fish = float4 { mix_value(fx, -1.35, u) as f32, (0.1 + 5.2 * u * (1 - u) + 0.75 * u) as f32, mix_value(fz, -0.4, u) as f32, (1.1 - 2.6 * u) as f32 };
    }
    fill_screen_smooth(effect, Numbers {
        float4 { time as f32, pull as f32, if w.state == 1 { w.since as f32 } else { -1.0 }, if w.state == 2 { w.since as f32 } else { -1.0 } },
        float4 { (-0.45 + 0.1 * pull) as f32, (2.55 - 0.65 * pull) as f32, 1.45, (0.25 + 0.75 * pull) as f32 },
        float4 { fx as f32, fy as f32, fz as f32, (0.3 + 0.7 * pull) as f32 },
        fish,
    });
    // The line from the rod to the float.
    let lens = sculpt::Lens { 0.3, 2.35, -5.6, 0.13, 1.05 };
    let a = sculpt::seen(lens, -0.45 + 0.1 * pull, 2.55 - 0.65 * pull, 1.45);
    let b = sculpt::seen(lens, fx, fy + 0.22, fz);
    line_w(a.x, a.y, b.x, b.y, "rgba(255,236,214,0.75)", 0.28);

    // The track, as deep as the lake.
    round_rect(127, TOP - 4, 28, LONG + 12, 4, "rgba(36,18,44,0.82)");
    round_rect(130, TOP, 13, LONG, 3, "#1d4a72");
    grad_rect(130.8, TOP + 1, 11.4, LONG - 2, "#4fa6c9", "#17355f");
    for i in 7 { line_w(131, TOP + LONG * (i + 1) / 8, 133, TOP + LONG * (i + 1) / 8, "rgba(255,255,255,0.35)", 0.4); }
    let y1 = TOP + LONG * (1 - w.bar - size);
    round_rect(130.8, y1, 11.4, LONG * size, 2.6, if w.on { "#7de04b" } else { "#3f9a4a" });
    round_rect(132, y1 + 1.2, 9, 1.6, 0.8, "rgba(255,255,255,0.5)");
    // The fish on the track.
    let y = TOP + LONG * (1 - w.fish);
    let wag = sin(w.clock * 16) * 0.8;
    tri(139.4, y, 143.2, y - 2.6 + wag, 143.2, y + 2.6 + wag, "#ff9a3d");
    ell(136.2, y, 4.2, 2.6, "#ffb347");
    ell(136.0, y + 0.8, 3.2, 1.4, "#ffe0a6");
    ell(133.8, y - 0.6, 0.6, 0.6, "#2b1430");
    // The catch meter.
    round_rect(146, TOP, 5, LONG, 2, "rgba(0,0,0,0.4)");
    let tall = max(LONG * w.meter, 3);
    round_rect(146.6, TOP + LONG - tall, 3.8, tall, 1.6, if w.meter > 0.66 { "#8ef05a" } else if w.meter > 0.33 { "#ffd447" } else { "#ff5d5d" });
    if w.state != 0 {
        round_rect(45, 8, 44, 11, 4, "rgba(36,18,44,0.82)");
        label(if w.state == 1 { "CAUGHT" } else { "IT GOT AWAY" }, 67, 11, if w.state == 1 { "#a8f07a" } else { "#ff9a9a" }, 5, 1);
    }
}
