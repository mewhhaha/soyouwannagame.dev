namespace party_trail_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Only the leader is steered. The others walk through the leader's old footprints: the game keeps
// a list of where the leader has been, and each follower stands a fixed number of entries back.

let LOOP = 19.0;
let PACE = 25.0;
let STORE = 256;
let EVERY = 0.5;         // stage units between two footprints
let FEET = 2.6;          // half the width of a hero

struct Print { x: f64 = 0, y: f64 = 0, face: f64 = 0 }
var prints: Print[256] = [Print {}; 256];
struct Hero { x: f64 = 0, y: f64 = 0, face: f64 = 0, stride: f64 = 0, going: f64 = 0, blocked: f64 = 0 }
struct World { heroes: Hero[4] = [Hero {}; 4], head: i64 = 0, owed: f64 = 0, clock: f64 = 0 }
var w = World {};

struct Block { x: f64, y: f64, w: f64, h: f64 }
// The stream with its bridge, the house, the well, two hedges and the shed.
let BLOCKS = [Block { 74, -10, 14, 36 }, Block { 74, 40, 14, 70 }, Block { 28, 20, 26, 20 }, Block { 34, 62, 22, 5 },
              Block { 108, 18, 5, 26 }, Block { 108, 39, 28, 5 }, Block { 116, 66, 14, 13 }];
let ROUTE = [Print { 20, 84, 0 }, Print { 64, 80, 0 }, Print { 64, 33, 0 }, Print { 100, 33, 0 }, Print { 100, 55, 0 }, Print { 142, 55, 0 },
             Print { 142, 88, 0 }, Print { 100, 88, 0 }, Print { 100, 33, 0 }, Print { 64, 33, 0 }, Print { 64, 52, 0 }, Print { 20, 52, 0 }, Print { 20, 84, 0 }];

fn solid(x: f64, y: f64) -> bool {
    for b in BLOCKS {
        if x > b.x - FEET && x < b.x + b.w + FEET && y > b.y - FEET && y < b.y + b.h + FEET { return true; }
    }
    return x < 6 || x > 154 || y < 10 || y > 94;
}

fn start() {
    w = World {};
    for i in STORE { prints[i] = Print { 20 , 84, 0 }; }
    for i in 4 { w.heroes[i] = Hero { x: 20, y: 84, .. }; }
}

fn pilot(t: f64) -> Input {
    // Walk the route corner by corner, with a rest by the well.
    if t > 8.6 && t < 10.0 { return Input {}; }
    var best = 1;
    var left = (if t < 8.6 { t } else { t - 1.4 }) * PACE;
    for i in 12 {
        let long = hypot(ROUTE[i + 1].x - ROUTE[i].x, ROUTE[i + 1].y - ROUTE[i].y);
        best = i + 1;
        if left < long { break; }
        left -= long;
        if i == 11 { return Input {}; }
    }
    let dx = ROUTE[best].x - w.heroes[0].x;
    let dy = ROUTE[best].y - w.heroes[0].y;
    let far = max(hypot(dx, dy), 0.4);
    return Input { x: dx / far, y: dy / far };
}

fn walk_to(h: Hero&, nx: f64, ny: f64, face: f64) {
    let gone = hypot(nx - h.x, ny - h.y);
    h.stride += gone * 0.46;
    h.going += (min(gone / (PACE * STEP), 1.0) - h.going) * 12 * STEP;
    h.x = nx;
    h.y = ny;
    h.face += angle_delta(h.face, face) * 14 * STEP;
}

fn step(ctrl: Pad, gap: f64, trail: bool, only_moving: bool) {
    w.clock += STEP;
    let push = min(hypot(ctrl.x, ctrl.y), 1.0);
    var lead = w.heroes[0];
    var face = lead.face;
    var nx = lead.x;
    var ny = lead.y;
    if push > 0.05 {
        face = atan2(ctrl.y, ctrl.x);
        let sx = lead.x + cos(face) * push * PACE * STEP;
        let sy = lead.y + sin(face) * push * PACE * STEP;
        if !solid(sx, ny) { nx = sx; }
        if !solid(nx, sy) { ny = sy; }
    }
    let gone = hypot(nx - lead.x, ny - lead.y);
    walk_to(lead, nx, ny, face);
    w.heroes[0] = lead;
    // Leave a footprint for every half unit walked. Counting time instead of distance would keep
    // adding footprints while the leader stands still, and the party would pile up.
    w.owed += if only_moving { gone } else { PACE * STEP };
    while w.owed >= EVERY {
        w.owed -= EVERY;
        w.head = (w.head + 1) % STORE;
        prints[w.head] = Print { nx, ny, face };
    }
    for i in 1..4 {
        var h = w.heroes[i];
        if trail {
            let back = min(floor(gap * i / EVERY), STORE - 2.0) as i64;
            let a = prints[(w.head - back + STORE) % STORE];
            let b = prints[(w.head - back - 1 + STORE) % STORE];
            // Slide between two footprints, so that nobody moves in little jumps.
            let u = 1 - w.owed / EVERY;
            walk_to(h, mix_value(a.x, b.x, u), mix_value(a.y, b.y, u), a.face);
        } else {
            // Head straight for the one ahead, and get stuck on whatever is in between.
            let to = w.heroes[i - 1];
            let far = hypot(to.x - h.x, to.y - h.y);
            var fx = h.x;
            var fy = h.y;
            let a = atan2(to.y - h.y, to.x - h.x);
            if far > gap {
                let sx = h.x + cos(a) * PACE * 1.05 * STEP;
                let sy = h.y + sin(a) * PACE * 1.05 * STEP;
                if !solid(sx, fy) { fx = sx; }
                if !solid(fx, sy) { fy = sy; }
                let made = hypot(fx - h.x, fy - h.y);
                h.blocked = if made < PACE * STEP * 0.5 { h.blocked + STEP } else { max(h.blocked - STEP, 0) };
            } else { h.blocked = 0; }
            walk_to(h, fx, fy, if far > gap { a } else { h.face });
        }
        if trail { h.blocked = 0; }
        w.heroes[i] = h;
    }
}

let VILLAGE = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_hero[4];    // x, z, heading, stride
        vec4 u_going;      // how fast each one walks
        vec4 u_time;
    };
    const vec3 EYE = vec3(0.0, 13.0, -8.4);
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    float bridge(vec3 p) { return max(abs(p.x - 0.1) - 1.05, abs(p.z - 1.7) - 0.62); }
    // 1 grass, 2 water, 3 wood, 4 plaster, 5 thatch, 6 stone, 7 leaves, 8 window, 9 fence; 10, 20, 30, 40 the party; +7 hat, +8 metal, +9 staff light.
    vec2 scene(vec3 p) {
        float bank = abs(p.x - 0.1 + 0.10 * sin(p.z * 1.9)) - 0.72;
        vec2 hit = vec2(max(p.y, -bank * 0.7), 1.0);
        near(hit, p.y + 0.22 + max(0.0, bank * 0.5), 2.0);
        vec3 q = p - vec3(0.1, 0.10 + 0.10 * (1.0 - (p.x - 0.1) * (p.x - 0.1)), 1.7);
        near(hit, box(q, vec3(1.1, 0.05, 0.62), 0.02) * 0.8 + 0.012 * step(0.42, abs(fract(p.x * 4.0) - 0.5)), 3.0);
        near(hit, min(box(vec3(q.x, q.y - 0.34, abs(q.z) - 0.62), vec3(1.1, 0.035, 0.035), 0.01), box(vec3(mod(q.x + 0.35, 0.7) - 0.35, q.y - 0.16, abs(q.z) - 0.62), vec3(0.04, 0.22, 0.04), 0.01) + step(1.15, abs(q.x))) * 0.8, 3.0);
        // The house and the shed.
        for (int i = 0; i < 2; i++) {
            vec3 h = p - (i == 0 ? vec3(-3.9, 0.0, 2.0) : vec3(4.3, 0.0, -2.25)), s = i == 0 ? vec3(1.18, 0.62, 0.88) : vec3(0.60, 0.42, 0.54);
            float d = length(h) - (i == 0 ? 2.4 : 1.5);
            if (d > 0.3) { near(hit, d, 5.0); continue; }
            near(hit, box(h - vec3(0.0, s.y, 0.0), s, 0.03), 4.0);
            near(hit, box(vec3(abs(h.x) - s.x + 0.05, h.y - s.y, abs(h.z) - s.z + 0.05), vec3(0.075, s.y, 0.075), 0.01), 3.0);
            // Thatch: two slopes that hang over the walls.
            float roof = max((h.y - 2.0 * s.y - 0.12) * 0.80 + (abs(h.z) - 0.62 * s.z) * 0.60, max(abs(h.x) - s.x - 0.18, 2.0 * s.y - 0.24 - h.y));
            roof = max(roof, abs(h.z) - s.z - 0.26);
            near(hit, roof - 0.03 + 0.025 * vnoise(vec2(h.x * 14.0, h.z * 3.0)), 5.0);
            near(hit, box(h - vec3(-0.25, 0.42, -s.z), vec3(0.20, 0.42, 0.04), 0.02), 3.0);
            if (i == 0) {
                near(hit, box(vec3(h.x - 0.55, h.y - 0.72, h.z + s.z), vec3(0.20, 0.19, 0.03), 0.01), 8.0);
                near(hit, box(h - vec3(0.72, 1.75, 0.35), vec3(0.17, 0.45, 0.17), 0.03), 6.0);
            }
        }
        // Dry stone walls.
        q = p - vec3(-3.5, 0.0, -1.45);
        float stones = 0.03 * vnoise(p.xz * 8.0 + p.y * 9.0);
        near(hit, box(q - vec3(0.0, 0.2, 0.0), vec3(1.08, 0.26, 0.22), 0.08) + stones, 6.0);
        near(hit, min(box(p - vec3(3.05, 0.2, 1.9), vec3(0.22, 0.26, 1.30), 0.08), box(p - vec3(4.2, 0.2, 0.85), vec3(1.38, 0.26, 0.22), 0.08)) + stones, 6.0);
        // Round trees along the edges.
        for (int i = 0; i < 7; i++) {
            float f = float(i);
            vec3 c = i < 4 ? vec3(-6.8 + f * 1.75 + step(2.5, f) * 6.2, 0.0, 4.35 + 0.3 * sin(f * 3.0)) : vec3(i == 4 ? 6.9 : i == 5 ? 5.2 : -7.4, 0.0, i == 4 ? 2.9 : i == 5 ? 3.2 : 0.4);
            vec3 t = p - c;
            float d = length(t - vec3(0.0, 0.8, 0.0)) - 1.05;
            if (d > 0.4) { near(hit, d, 7.0); continue; }
            near(hit, limb(t, vec3(0.0), vec3(0.0, 0.8, 0.0), 0.11, 0.08), 3.0);
            float lumps = 0.10 * (vnoise(t.xz * 5.0 + t.y * 4.0 + f) + vnoise(t.zy * 6.0 + f));
            near(hit, (min(length(t - vec3(0.0, 1.10, 0.0)) - 0.52, min(length(t - vec3(0.32, 0.85, 0.12)) - 0.36, length(t - vec3(-0.30, 0.90, -0.12)) - 0.38)) - lumps) * 0.75, 7.0);
        }
        // Four heroes: a swordsman, a fighter with a pack, a priest, a mage.
        for (int i = 0; i < 4; i++) {
            float kind = 10.0 + 10.0 * float(i);
            q = (p - vec3(u_hero[i].x, bridge(p) < 0.0 ? 0.18 : 0.0, u_hero[i].y)) / 0.62;
            float d = length(q - vec3(0.0, 1.0, 0.0)) - 1.25;
            if (d > 0.3) { near(hit, d * 0.62, kind); continue; }
            q.xz = turn(u_hero[i].z) * q.xz;
            vec2 h = vec2(1e5, 0.0);
            person(h, q, u_hero[i].w, max(u_going[i], 0.10), i == 0, kind);
            vec3 c = q - vec3(0.055, 1.70, 0.0);
            if (i == 1) {
                near(h, box(q - vec3(-0.25, 1.18, 0.0), vec3(0.13, 0.27, 0.21), 0.08), kind + 7.0);
                near(h, limb(q, vec3(-0.25, 1.48, -0.26), vec3(-0.25, 1.48, 0.26), 0.08, 0.08), kind + 8.0);
            }
            if (i == 2) {
                near(h, max(limb(q, vec3(0.0, 1.0, 0.0), vec3(0.0, 0.12, 0.0), 0.19, 0.32), 0.10 - q.y), kind);
                near(h, box(c - vec3(-0.02, 0.17, 0.0), vec3(0.10, 0.17, 0.07), 0.05), kind + 7.0);
            }
            if (i == 3) {
                near(h, max(abs(c.y - 0.05) - 0.02, length(c.xz) - 0.36), kind + 7.0);
                near(h, limb(c, vec3(0.0, 0.05, 0.0), vec3(-0.16, 0.55, 0.0), 0.18, 0.02), kind + 7.0);
                near(h, limb(q, vec3(0.26, 0.05, -0.30), vec3(0.26, 1.72, -0.30), 0.028, 0.028), kind + 2.0);
                near(h, length(q - vec3(0.26, 1.82, -0.30)) - 0.11, kind + 9.0);
            }
            if (i == 0) near(h, limb(q, vec3(-0.05, 1.05, 0.26), vec3(-0.62, 0.62, 0.30), 0.035, 0.02), kind + 8.0);
            near(hit, h.x * 0.62, h.y);
        }
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 clothes(float kind) {
        int who = int(kind / 10.0 + 0.001) - 1;
        float part = floor(kind - 10.0 * float(who + 1) + 0.5);
        vec3 coat = who == 0 ? vec3(0.10, 0.22, 0.62) : who == 1 ? vec3(0.78, 0.30, 0.05) : who == 2 ? vec3(0.88, 0.86, 0.78) : vec3(0.34, 0.09, 0.50);
        if (part < 0.5) return coat;
        if (part < 1.5) return vec3(0.82, 0.54, 0.38);
        if (part < 2.5) return vec3(0.20, 0.10, 0.05);
        if (part < 3.5) return who == 1 ? vec3(0.16, 0.24, 0.14) : vec3(0.16, 0.14, 0.18);
        if (part < 4.5) return vec3(0.70, 0.06, 0.06);
        if (part < 5.5) return who == 1 ? vec3(0.55, 0.12, 0.03) : who == 2 ? vec3(0.16, 0.30, 0.55) : vec3(0.60, 0.42, 0.10);
        if (part < 7.5) return who == 1 ? vec3(0.42, 0.26, 0.11) : who == 2 ? vec3(0.10, 0.42, 0.55) : vec3(0.28, 0.06, 0.46);
        if (part < 8.5) return vec3(0.62, 0.64, 0.68);
        return vec3(0.2, 0.9, 0.8);
    }
    float path(vec2 q) {
        // The lane: the same corners that the replay walks.
        float d = 1e5;
        vec2 c[8] = vec2[8](vec2(-6.0, -3.4), vec2(-1.6, -3.0), vec2(-1.6, 1.7), vec2(2.0, 1.7), vec2(2.0, -0.5), vec2(6.2, -0.5), vec2(6.2, -3.8), vec2(2.0, -3.8));
        for (int i = 0; i < 8; i++) {
            vec2 a = c[i], b = i == 7 ? c[4] : c[i + 1], ab = b - a;
            d = min(d, length(q - a - ab * clamp(dot(q - a, ab) / dot(ab, ab), 0.0, 1.0)));
        }
        vec2 a = vec2(-1.6, -0.2), b = vec2(-6.0, -0.2);
        d = min(d, length(q - a - (b - a) * clamp(dot(q - a, b - a) / dot(b - a, b - a), 0.0, 1.0)));
        a = vec2(-6.0, -0.2); b = vec2(-6.0, -3.4);
        return min(d, length(q - a - (b - a) * clamp(dot(q - a, b - a) / dot(b - a, b - a), 0.0, 1.0)));
    }
    void main() {
        vec2 stage = uv * vec2(160.0, 100.0);
        vec3 o = EYE, d = normalize(vec3((stage.x - 80.0) * 0.1, 0.0, (50.0 - stage.y) * 0.1) - EYE);
        vec2 hit = march(o, d, 9.0, 24.0, 110);
        vec3 p = o + d * hit.x, n = facing(p, 0.004), paint = vec3(0.5), glow = vec3(0.0), sun = normalize(vec3(-0.62, 0.62, 0.05));
        float k = hit.y, gloss = 0.05, t = u_time.x;
        if (k < 1.5) {
            float lane = path(p.xz) + 0.28 * (fbm(p.xz * 2.2 + 30.0) - 0.5);
            float blades = vnoise(p.xz * vec2(16.0, 9.0) + 90.0);
            paint = mix(vec3(0.075, 0.23, 0.045), vec3(0.25, 0.42, 0.09), 0.55 * fbm(p.xz * 0.9 + 40.0) + 0.45 * blades);
            vec3 dirt = mix(vec3(0.42, 0.29, 0.16), vec3(0.60, 0.45, 0.27), vnoise(p.xz * 7.0 + 70.0));
            paint = mix(dirt, paint, smoothstep(0.34, 0.46, lane));
            // Flowers in the grass.
            vec2 g = p.xz * 3.3, id = floor(g);
            float r = length(fract(g) - 0.25 - 0.5 * vec2(hash21(id + 60.0), hash21(id + 61.0)));
            if (hash21(id + 70.0) > 0.80 && lane > 0.6 && p.y > -0.02) paint = mix(paint, hash21(id + 71.0) < 0.5 ? vec3(0.95, 0.75, 0.10) : vec3(0.95, 0.88, 0.95), smoothstep(0.13, 0.09, r));
            if (p.y < -0.02) paint = vec3(0.34, 0.24, 0.13);
            n = normalize(n + 0.35 * vec3(blades - 0.5, 0.0, vnoise(p.xz * 13.0 + 120.0) - 0.5));
        }
        else if (k < 2.5) {
            float h = vnoise(p.xz * vec2(3.5, 1.6) + vec2(0.0, t * 1.1) + 50.0);
            paint = mix(vec3(0.02, 0.20, 0.30), vec3(0.08, 0.42, 0.48), h);
            n = normalize(vec3(0.35 * (h - 0.5), 1.0, 0.35 * (vnoise(p.xz * 4.0 + t + 80.0) - 0.5)));
            gloss = 0.8;
            glow = vec3(0.55, 0.75, 0.80) * smoothstep(0.70, 0.80, h) * 0.35;
        }
        else if (k < 3.5) paint = mix(vec3(0.24, 0.13, 0.06), vec3(0.42, 0.26, 0.13), vnoise(p.xz * vec2(9.0, 3.0) + p.y * 4.0));
        else if (k < 4.5) paint = vec3(0.72, 0.62, 0.46);
        else if (k < 5.5) paint = mix(vec3(0.44, 0.26, 0.09), vec3(0.74, 0.52, 0.22), vnoise(vec2(p.x * 16.0, p.z * 4.0 + p.y * 3.0)));
        else if (k < 6.5) paint = mix(vec3(0.26, 0.26, 0.27), vec3(0.50, 0.48, 0.45), vnoise(p.xz * 6.0 + p.y * 5.0));
        else if (k < 7.5) paint = mix(vec3(0.05, 0.20, 0.05), vec3(0.30, 0.46, 0.09), smoothstep(0.3, 1.6, p.y) * (0.6 + 0.6 * vnoise(p.xz * 9.0)));
        else if (k < 8.5) { paint = vec3(0.1); glow = vec3(1.5, 0.85, 0.25); }
        else {
            paint = clothes(k);
            if (mod(k, 10.0) > 8.6) glow = vec3(0.3, 1.6, 1.4);
            if (mod(k, 10.0) > 7.6) gloss = 0.7;
        }
        float open = dot(n, sun) > 0.0 ? shadow(p + n * 0.02, sun, 6.0, 8.0) : 0.0, ao = corners(p, n, 0.11);
        vec3 lit = vec3(1.35, 1.08, 0.72) * 1.35 * open * max(dot(n, sun), 0.0) + mix(vec3(0.24, 0.22, 0.20), vec3(0.32, 0.42, 0.58), 0.5 + 0.5 * n.y) * 0.85 * ao;
        vec3 col = paint * lit + glow + gloss * shine(n, -d, sun, 0.35) * open;
        // Shadows of clouds drift over the valley.
        col *= 0.80 + 0.20 * smoothstep(0.40, 0.56, fbm(p.xz * 0.22 + vec2(t * 0.05, 0.0) + 15.0));
        col = film(vivid(col * 1.02, 1.12));
        vec2 v = uv - 0.5;
        color = vec4(col * (1.0 - 0.5 * dot(v, v)) + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_hero: float4[4], u_going: float4, u_time: float4 }
var effect = gfx::Pipeline { 0 };
let COLOURS = ["#4f8bff", "#ff8a3d", "#fff3d6", "#c08bff"];

export "party-trail" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let gap = number_control("gap", 11);
    let trail = toggle("trail");
    let only_moving = toggle("moving");
    let shown = toggle("shown");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); }
    for i in steps { step(tick(pilot(sim_time())), gap, trail, only_moving); }
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(VILLAGE); }
    var heroes = [float4 { 0.0, 0.0, 0.0, 0.0 }; 4];
    for h, i in w.heroes {
        heroes[i] = float4 { ((h.x - 80) * 0.1) as f32, ((50 - h.y) * 0.1) as f32, (0 - h.face) as f32, (h.stride * 1.45) as f32 };
    }
    fill_screen_smooth(effect, Numbers {
        heroes,
        float4 { w.heroes[0].going as f32, w.heroes[1].going as f32, w.heroes[2].going as f32, w.heroes[3].going as f32 },
        float4 { time as f32, 0.0, 0.0, 0.0 },
    });
    // The list itself: every third footprint, and the four entries in use.
    if shown && trail {
        let long = min(floor(gap * 3 / EVERY) + 1, STORE - 2.0) as i64;
        for i in long / 3 {
            let p = prints[(w.head - i * 3 + STORE) % STORE];
            opacity(0.85 - 0.45 * i * 3 / long);
            ell(p.x, p.y, 0.62, 0.62, WHITE);
        }
        opacity(1);
    }
    for i in 4 {
        let h = w.heroes[i];
        if shown { ring_w(h.x, h.y, 3.4, COLOURS[i], 0.8); }
        if h.blocked > 0.4 {
            let c = sculpt::lifted(13, -8.4, h.x, h.y, 1.75);
            round_rect(c.x - 3, c.y - 8, 6, 7.4, 2, "#ffffff");
            label("!", c.x, c.y - 7.4, "#e0243a", 6, 1);
        }
    }
}
