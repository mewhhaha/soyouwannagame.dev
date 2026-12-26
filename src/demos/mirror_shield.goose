namespace mirror_shield_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

// A sunbeam bounced around a temple. The beam goes straight until it meets something. If that is
// a mirror, flip the part of its direction that points into the mirror and carry on.

let LOOP = 15.0;
let TURNING = 1.1;       // radians per second
let PACE = 22.0;
let SHIELD = 5.0;        // half the width of the shield, in stage units
let HOLD = 0.7;          // light must rest on a sun this long to open it

struct V { x: f64, y: f64 }
// Mirrors on stands: where they are and which way they face.
struct Mirror { x: f64, y: f64, face: f64, half: f64 }
let STANDS = [Mirror { 118, 24, 2.072, 6 }, Mirror { 38, 82, -0.425, 6 }];
// Sun emblems, each facing into the room.
struct Emblem { x: f64, y: f64, face: f64 }
let SUNS = [Emblem { 58, 15, PI / 2 }, Emblem { 146, 62, PI }, Emblem { 108, 91, -PI / 2 }];
let SOURCE = V { 14, 32 };       // the hole in the wall, and the way the sunlight comes in
let SUNLIGHT = 0.30;

struct World {
    x: f64 = 72, y: f64 = 49, face: f64 = 2.5, stride: f64 = 0, going: f64 = 0,
    warm: f64[3] = [0.0; 3], lit: bool[3] = [false; 3], clock: f64 = 0, done: f64 = -1,
}
var w = World {};

struct Leg { x: f64 = 0, y: f64 = 0, ex: f64 = 0, ey: f64 = 0, nx: f64 = 0, ny: f64 = 0 }
struct Beam { legs: Leg[6] = [Leg {}; 6], count: i64 = 0, sun: i64 = -1 }

// How far along the ray it meets a flat mirror, or -1. Only the front side reflects.
fn meets(from: V, way: V, m: Mirror) -> f64 {
    let nx = cos(m.face);
    let ny = sin(m.face);
    let into = way.x * nx + way.y * ny;
    if into > -0.001 { return -1; }
    let far = ((m.x - from.x) * nx + (m.y - from.y) * ny) / into;
    if far < 0.05 { return -1; }
    let off = (from.x + way.x * far - m.x) * -ny + (from.y + way.y * far - m.y) * nx;
    return if abs(off) < m.half { far } else { -1.0 };
}

fn trace(most: i64) -> Beam {
    var b = Beam {};
    var from = SOURCE;
    var way = V { cos(SUNLIGHT), sin(SUNLIGHT) };
    let shield = Mirror { w.x + cos(w.face) * 4.4, w.y + sin(w.face) * 4.4, w.face, SHIELD };
    for k in most + 1 {
        // The walls end every beam.
        var far = 400.0;
        if way.x > 0.0001 { far = min(far, (148 - from.x) / way.x); }
        if way.x < -0.0001 { far = min(far, (12 - from.x) / way.x); }
        if way.y > 0.0001 { far = min(far, (93 - from.y) / way.y); }
        if way.y < -0.0001 { far = min(far, (14 - from.y) / way.y); }
        // The person holding the shield blocks the light too.
        let to = (w.x - from.x) * way.x + (w.y - from.y) * way.y;
        if to > 3 && abs((w.x - from.x) * way.y - (w.y - from.y) * way.x) < 1.8 { far = min(far, to - 1.8); }
        var nx = 0.0;
        var ny = 0.0;
        for i in 3 {
            let m = if i == 2 { shield } else { STANDS[i] };
            let d = meets(from, way, m);
            if d > 0 && d < far { far = d; nx = cos(m.face); ny = sin(m.face); }
        }
        let end = V { from.x + way.x * far, from.y + way.y * far };
        b.legs[k] = Leg { from.x, from.y, end.x, end.y, nx, ny };
        b.count = k + 1;
        if nx == 0 && ny == 0 {
            for s, i in SUNS { if hypot(end.x - s.x, end.y - s.y) < 6.5 { b.sun = i; } }
            break;
        }
        // The whole trick: take away twice the part that points into the mirror.
        let into = way.x * nx + way.y * ny;
        way = V { way.x - 2 * into * nx, way.y - 2 * into * ny };
        from = end;
    }
    return b;
}

fn pilot(t: f64) -> Input {
    // The angle that sends the light to each sun in turn: halfway between the source and the target.
    var aim = 2.5;
    if t > 0.8 { aim = facing_to(V { SUNS[0].x, SUNS[0].y }); }
    if t > 4.6 { aim = facing_to(V { STANDS[1].x, STANDS[1].y }); }
    if t > 9.0 { aim = facing_to(V { STANDS[0].x, STANDS[0].y }); }
    // Walk until the middle of the shield is in the beam.
    let sx = w.x + cos(w.face) * 4.4 - SOURCE.x;
    let sy = w.y + sin(w.face) * 4.4 - SOURCE.y;
    let off = sx * sin(SUNLIGHT) - sy * cos(SUNLIGHT);
    let across = cos(w.face) * sin(SUNLIGHT) - sin(w.face) * cos(SUNLIGHT);
    let walk = if abs(across) > 0.15 { off / across } else { 0.0 };
    return Input { x: clamp(angle_delta(w.face, aim) * 6, -1, 1), y: if t > 0.8 { clamp(walk * 0.8, -1, 1) } else { 0.0 } };
}
fn facing_to(goal: V) -> f64 {
    var face = w.face;
    for i in 6 {
        let sx = w.x + cos(face) * 4.4;
        let sy = w.y + sin(face) * 4.4;
        let a = atan2(goal.y - sy, goal.x - sx);
        let b = SUNLIGHT + PI;
        face = b + angle_delta(b, a) / 2;
    }
    return face;
}

fn step(ctrl: Pad, most: i64) {
    w.clock += STEP;
    w.face = angle_delta(0, w.face + ctrl.x * TURNING * STEP);
    let go = 0 - ctrl.y;
    let nx = clamp(w.x + cos(w.face) * go * PACE * STEP, 34, 124);
    let ny = clamp(w.y + sin(w.face) * go * PACE * STEP, 22, 78);
    w.stride += hypot(nx - w.x, ny - w.y) * 0.46 * (if go < 0 { -1.0 } else { 1.0 });
    w.going += (abs(go) - w.going) * 10 * STEP;
    w.x = nx;
    w.y = ny;
    let b = trace(most);
    for i in 3 {
        w.warm[i] = clamp(w.warm[i] + (if b.sun == i { STEP / HOLD } else { -STEP * 1.5 }), 0, 1);
        if w.warm[i] >= 1 { w.lit[i] = true; }
    }
    if w.lit[0] && w.lit[1] && w.lit[2] && w.done < 0 { w.done = w.clock; }
    if playing() && w.done >= 0 && w.clock - w.done > 4 { w = World {}; }
}

let TEMPLE = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_me;         // x, z, heading, stride
        vec4 u_state;      // time, how fast they walk, how many legs, how far the door has opened
        vec4 u_leg[6];     // x, z to x, z
        vec4 u_sun[3];     // x, z, warmth, 1 once lit
        vec4 u_stand[2];   // x, z, heading
    };
    const vec3 EYE = vec3(0.0, 13.0, -6.6);
    const float HIGH = 0.95;
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    // 1 floor, 2 sandstone, 3 painted band, 4 mirror, 5 gold, 6 emblem, 7 pot, 8 water, 9 leaves, 10 up the hero, 18 the shield's rim.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y, 1.0);
        // Walls that lean in a little, with a ledge and a recess between half columns.
        float wall = min(min(p.x + 7.0, 7.0 - p.x), min(p.z + 4.6, 3.75 - p.z)) + 0.05 * p.y;
        near(hit, max(wall, p.y - 1.75), 2.0);
        near(hit, max(max(wall - 0.12, p.y - 0.34), -p.y), 2.0);
        near(hit, max(max(wall - 0.07, p.y - 1.70), 1.45 - p.y), 3.0);
        vec3 c = vec3(abs(p.x) - 5.75, p.y, abs(p.z + 0.42) - 3.2);
        float a = atan(c.z, c.x), d = length(c.xz);
        near(hit, max(d - 0.42 - 0.03 * cos(a * 12.0), p.y - (p.z > 0.0 ? 1.9 : 0.55 + 0.12 * sin(a * 2.0 + p.x))) * 0.9, 2.0);
        // The front pair has fallen, so that nothing hides the floor.
        if (p.z > 0.0) near(hit, max(d - 0.42 - 0.35 * smoothstep(1.5, 2.1, p.y), abs(p.y - 1.95) - 0.22) * 0.8, 3.0);
        near(hit, box(c - vec3(0.0, 0.10, 0.0), vec3(0.58, 0.12, 0.58), 0.03), 2.0);
        // A pool in the middle of the far side, with lilies.
        vec3 w = p - vec3(0.9, 0.0, 2.95);
        near(hit, max(box(w, vec3(1.25, 0.18, 0.66), 0.04), -box(w, vec3(1.06, 0.5, 0.48), 0.02)), 3.0);
        near(hit, box(w - vec3(0.0, 0.03, 0.0), vec3(1.08, 0.06, 0.50), 0.01), 8.0);
        // Pots and palms.
        c = vec3(abs(p.x + 0.2) - 4.5, p.y, p.z + 3.9);
        near(hit, blend(egg(c - vec3(0.0, 0.32, 0.0), vec3(0.32, 0.36, 0.32)), can(c - vec3(0.0, 0.66, 0.0), 0.16, 0.10, 0.03), 0.08), 7.0);
        for (int i = 0; i < 2; i++) {
            vec3 q = p - vec3(u_stand[i].x, 0.0, u_stand[i].y);
            if (length(q.xz) > 1.3) { near(hit, length(q.xz) - 1.0, 5.0); continue; }
            q.xz = turn(u_stand[i].z) * q.xz;
            near(hit, can(q - vec3(-0.12, 0.08, 0.0), 0.42, 0.08, 0.03), 2.0);
            near(hit, limb(q, vec3(-0.12, 0.1, 0.0), vec3(-0.12, 0.7, 0.0), 0.09, 0.06), 5.0);
            near(hit, max(length(vec2(q.z, q.y - HIGH) ) - 0.62, abs(q.x + 0.05) - 0.05), 4.0);
            near(hit, length(vec2(length(vec2(q.z, q.y - HIGH)) - 0.63, q.x + 0.05)) - 0.07, 5.0);
        }
        for (int i = 0; i < 3; i++) {
            vec3 q = p - vec3(u_sun[i].x, HIGH, u_sun[i].y);
            if (length(q) > 1.6) { near(hit, length(q) - 1.2, 6.0); continue; }
            // Every emblem faces the middle of the room along its wall's normal.
            q = abs(u_sun[i].x) > 6.0 ? vec3(q.z, q.y, -q.x * sign(u_sun[i].x)) : vec3(q.x, q.y, -q.z * sign(u_sun[i].y));
            q.yz = turn(-0.75) * q.yz;
            float r = length(q.xy), t = atan(q.y, q.x);
            float rays = 0.62 + 0.17 * abs(fract(t / 6.2831853 * 12.0) - 0.5) * 2.0;
            near(hit, max(r - rays, abs(q.z) - 0.07) * 0.8, 5.0);
            near(hit, egg(q - vec3(0.0, 0.0, 0.05), vec3(0.42, 0.42, 0.14)), 6.0);
        }
        vec3 q = p - vec3(u_me.x, 0.0, u_me.y);
        q.xz = turn(u_me.z) * q.xz;
        if (length(q - vec3(0.2, 1.0, 0.0)) > 1.7) { near(hit, length(q - vec3(0.2, 1.0, 0.0)) - 1.4, 10.0); return hit; }
        spare = 1;
        person(hit, q, u_me.w, max(u_state.y, 0.12), true, 10.0);
        near(hit, limb(q, vec3(0.0, 1.36, -0.19), vec3(0.36, 1.08, 0.0), 0.075, 0.055), 10.0);
        // The shield: round, a little domed, bright as water.
        vec3 s = q - vec3(0.46, HIGH, 0.0);
        near(hit, max(length(s.yz) - 0.48, abs(s.x + 0.25 * dot(s.yz, s.yz)) - 0.03), 4.0);
        near(hit, length(vec2(length(s.yz) - 0.48, s.x + 0.055)) - 0.055, 18.0);
        return hit;
    }
    """, sculpt::RAYS, """
    // Carved signs: simple strokes in a grid.
    float carving(vec2 p) {
        vec2 id = floor(p), f = fract(p) - 0.5;
        float h = hash21(id), d;
        if (h < 0.25) d = abs(length(f) - 0.22);
        else if (h < 0.5) d = min(abs(f.x), abs(f.y - 0.1)) + step(0.3, max(abs(f.x), abs(f.y)));
        else if (h < 0.75) d = abs(f.y - 0.12 * sin(f.x * 18.0)) + step(0.32, abs(f.x));
        else d = abs(abs(f.x) + f.y * 0.6 - 0.1) + step(0.26, abs(f.y));
        return smoothstep(0.07, 0.03, d);
    }
    void main() {
        vec2 stage = uv * vec2(160.0, 100.0);
        vec3 o = EYE, d = normalize(vec3((stage.x - 80.0) * 0.1, 0.0, (50.0 - stage.y) * 0.1) - EYE);
        vec2 hit = march(o, d, 8.0, 24.0, 100);
        vec3 p = o + d * hit.x, n = facing(p, 0.004), paint = vec3(0.5), glow = vec3(0.0);
        float k = hit.y, gloss = 0.08, rough = 0.5, t = u_state.x;
        if (k < 1.5) {
            // Big flagstones, sand blown against the walls, and a gold sun in the middle.
            vec2 q = p.xz / vec2(1.55, 1.15);
            q.x += 0.5 * mod(floor(q.y), 2.0);
            vec2 f = abs(fract(q) - 0.5);
            float seam = smoothstep(0.475, 0.495, max(f.x, f.y));
            paint = mix(vec3(0.40, 0.25, 0.13), vec3(0.56, 0.37, 0.20), hash21(floor(q))) * (0.75 + 0.5 * fbm(p.xz * 2.6 + 30.0)) * (1.0 - 0.6 * seam);
            float r = length(p.xz + vec2(0.6, 0.05)), ray = abs(fract(atan(p.z, p.x + 0.6) / 6.2831853 * 16.0) - 0.5) * 2.0;
            float inlay = max(smoothstep(0.05, 0.03, abs(r - 2.1)), max(smoothstep(0.04, 0.02, abs(r - 1.95)), step(1.0, r) * step(r, 1.35 + 0.45 * ray) * step(0.35, ray)));
            paint = mix(paint, vec3(0.10, 0.30, 0.34), step(r, 1.9) * 0.45);
            paint = mix(paint, vec3(0.85, 0.52, 0.16), inlay * 0.85);
            float edge = min(7.0 - abs(p.x), min(4.6 + p.z, 3.75 - p.z));
            paint = mix(paint, vec3(0.66, 0.46, 0.26), smoothstep(1.3, 0.1, edge + 1.2 * fbm(p.xz * 0.9 + 8.0) - 0.4));
            gloss = 0.12;
        }
        else if (k < 3.5) {
            paint = mix(vec3(0.44, 0.27, 0.14), vec3(0.62, 0.42, 0.24), fbm(vec2(p.x + p.z, p.y) * 3.0 + 20.0));
            vec2 at = abs(n.x) > abs(n.z) ? vec2(p.z, p.y) : vec2(p.x, p.y);
            if (n.y < 0.5) paint *= 1.0 - 0.6 * carving(at * 2.6 + 0.3);
            if (k > 2.5) paint = mix(vec3(0.05, 0.28, 0.34), vec3(0.70, 0.14, 0.07), step(0.5, fract((at.x + 0.0) * 1.8)));
        }
        else if (k < 4.5) { paint = vec3(0.55, 0.68, 0.75); gloss = 2.0; rough = 0.12; glow = vec3(0.22, 0.34, 0.42) * (0.5 + 0.5 * n.y); }
        else if (k < 5.5 || k > 17.5) { paint = vec3(0.90, 0.52, 0.14); gloss = 1.1; rough = 0.3; }
        else if (k < 6.5) {
            for (int i = 0; i < 3; i++) if (length(p - vec3(u_sun[i].x, HIGH, u_sun[i].y)) < 0.8) {
                float on = max(u_sun[i].w, u_sun[i].z);
                paint = mix(vec3(0.30, 0.17, 0.09), vec3(0.62, 0.30, 0.04), on);
                glow = vec3(0.75, 0.24, 0.02) * (on * on) * (0.8 + 0.3 * n.y);
            }
        }
        else if (k < 7.5) paint = mix(vec3(0.50, 0.17, 0.07), vec3(0.08, 0.26, 0.30), step(0.5, fract(p.y * 5.0)) * step(0.2, p.y) * step(p.y, 0.5));
        else if (k < 8.5) {
            paint = vec3(0.01, 0.12, 0.14);
            vec2 q = p.xz * 2.2;
            vec2 id = floor(q), f = fract(q) - 0.5;
            float leaf = step(0.45, hash21(id + 2.0)) * step(length(f), 0.36) * step(0.35, abs(atan(f.y, f.x)));
            paint = mix(paint, vec3(0.06, 0.26, 0.07), leaf);
            n = normalize(n + (1.0 - leaf) * 0.10 * vec3(vnoise(p.xz * 6.0 + t), 0.0, vnoise(p.xz * 6.0 - t) - 0.5));
            gloss = 1.2; rough = 0.2;
        }
        else if (k < 10.5) paint = vec3(0.04, 0.16, 0.22);
        else if (k < 11.5) paint = vec3(0.70, 0.46, 0.30);
        else if (k < 12.5) paint = vec3(0.16, 0.08, 0.04);
        else if (k < 13.5) paint = vec3(0.50, 0.42, 0.30);
        else if (k < 14.5) paint = vec3(0.02, 0.22, 0.24);
        else paint = vec3(0.03);
        float ao = corners(p, n, 0.13);
        vec3 key = normalize(vec3(-0.55, 0.70, -0.15));
        float open = dot(n, key) > 0.0 ? shadow(p + n * 0.02, key, 5.0, 6.0) : 0.0;
        vec3 lit = vec3(0.75, 0.60, 0.52) * 0.50 * open * max(dot(n, key), 0.0) + mix(vec3(0.20, 0.12, 0.08), vec3(0.17, 0.22, 0.32), 0.5 + 0.5 * n.y) * ao;
        // Every leg of the beam lights what is near it.
        vec3 haze = vec3(0.0), air = o + d * ((HIGH - o.y) / d.y);
        int legs = int(u_state.z + 0.5);
        for (int i = 0; i < 6; i++) {
            if (i >= legs) break;
            vec2 a = u_leg[i].xy, ab = u_leg[i].zw - a;
            float len = max(length(ab), 0.01);
            float s = clamp(dot(p.xz - a, ab) / (len * len), 0.0, 1.0);
            vec3 way = vec3(a + ab * s, HIGH).xzy - p;
            float far = dot(way, way);
            lit += vec3(1.0, 0.66, 0.26) * 0.62 * ao * (0.35 + 0.65 * max(dot(n, normalize(way)), 0.0)) / (0.22 + far);
            // The beam itself, drawn in the air at shield height, with dust that drifts through it.
            vec2 q = air.xz - a;
            float along = dot(q, ab) / len, off = abs(q.x * ab.y - q.y * ab.x) / len;
            float ends = smoothstep(-0.05, 0.10, along) * smoothstep(-0.05, 0.10, len - along);
            float dust = 0.65 + 0.7 * vnoise(air.xz * 3.0 + vec2(t * 0.35, -t * 0.2));
            haze += (vec3(1.0, 0.62, 0.22) * smoothstep(0.42, 0.0, off) * 0.45 * dust + vec3(1.0, 0.90, 0.62) * smoothstep(0.17, 0.05, off) * 1.05) * ends;
            // A star where it strikes.
            vec2 e = air.xz - u_leg[i].zw;
            haze += vec3(1.0, 0.80, 0.45) * 0.05 / (0.035 + dot(e, e));
        }
        for (int i = 0; i < 3; i++) {
            vec3 way = vec3(u_sun[i].x * 0.9, HIGH, u_sun[i].y * 0.9) - p;
            lit += vec3(1.0, 0.50, 0.12) * 1.1 * u_sun[i].w * ao / (1.1 + dot(way, way));
        }
        vec3 col = paint * lit + glow + gloss * shine(n, -d, key, rough) * (0.25 + open) * vec3(1.0, 0.8, 0.6);
        // The beam stands above the floor, so it is laid over anything that is lower.
        if (p.y < HIGH + 0.25 || k < 4.5) col += haze;
        col = film(vivid(col * 1.18, 1.14));
        vec2 v = uv - 0.5;
        color = vec4(col * (1.0 - 0.75 * dot(v, v)) + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_me: float4, u_state: float4, u_leg: float4[6], u_sun: float4[3], u_stand: float4[2] }
var effect = gfx::Pipeline { 0 };

export "mirror-shield" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let most = number_control("bounces", 4) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(pilot(sim_time())), most); }
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(TEMPLE); }
    let b = trace(most);
    var legs = [float4 { 0.0, 0.0, 0.0, 0.0 }; 6];
    for i in b.count {
        let l = b.legs[i];
        legs[i] = float4 { ((l.x - 80) * 0.1) as f32, ((50 - l.y) * 0.1) as f32, ((l.ex - 80) * 0.1) as f32, ((50 - l.ey) * 0.1) as f32 };
    }
    var suns = [float4 { 0.0, 0.0, 0.0, 0.0 }; 3];
    for s, i in SUNS { suns[i] = float4 { ((s.x - 80) * 0.1) as f32, ((50 - s.y) * 0.1) as f32, w.warm[i] as f32, if w.lit[i] { 1.0 } else { 0.0 } }; }
    var stands = [float4 { 0.0, 0.0, 0.0, 0.0 }; 2];
    for m, i in STANDS { stands[i] = float4 { ((m.x - 80) * 0.1) as f32, ((50 - m.y) * 0.1) as f32, (0 - m.face) as f32, 0.0 }; }
    fill_screen_smooth(effect, Numbers {
        float4 { ((w.x - 80) * 0.1) as f32, ((50 - w.y) * 0.1) as f32, (0 - w.face) as f32, w.stride as f32 },
        float4 { time as f32, w.going as f32, b.count as f32, 0.0 },
        legs, suns, stands,
    });
    // The two equal angles, at every mirror the light meets.
    if toggle("angles") {
        for i in b.count {
            let l = b.legs[i];
            if l.nx == 0 && l.ny == 0 { continue; }
            let c = sculpt::lifted(13, -6.6, l.ex, l.ey, 0.95);
            let n = sculpt::lifted(13, -6.6, l.ex + l.nx * 15, l.ey + l.ny * 15, 0.95);
            line_w(c.x, c.y, n.x, n.y, "rgba(255,255,255,0.9)", 0.6, 1.6, 1.2);
            let normal = atan2(l.ny, l.nx);
            let back = angle_delta(normal, atan2(l.y - l.ey, l.x - l.ex));
            for side in 2 {
                let sweep = if side == 0 { back } else { -back };
                arc_stroke(c.x, c.y, 8.5, min(normal, normal + sweep), max(normal, normal + sweep), if side == 0 { "#ffd447" } else { "#6fe3ff" }, 1.1);
                let mid = normal + (if sweep > 0 { 1.0 } else { -1.0 }) * max(abs(sweep) / 2, 0.40);
                if abs(back) > 0.2 { label_number(abs(back) * 180 / PI, 0, c.x + cos(mid) * 13, c.y + sin(mid) * 12 - 2.2, WHITE, 4.4, 1); }
            }
        }
    }
    for i in 3 {
        let s = SUNS[i];
        let c = sculpt::lifted(13, -6.6, s.x, s.y, 0.95);
        if w.warm[i] > 0 && !w.lit[i] { arc_stroke(clamp(c.x, 9, 151), clamp(c.y, 9, 91), 7.4, -PI / 2, -PI / 2 + 2 * PI * w.warm[i], WHITE, 1.2); }
        ell(70 + i * 10, 94.5, 2.8, 2.8, "rgba(30,14,6,0.8)");
        ell(70 + i * 10, 94.5, 1.9, 1.9, if w.lit[i] { "#ffc23d" } else { "#5d4330" });
    }
}
