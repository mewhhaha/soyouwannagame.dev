namespace light_gem_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

// How visible you are is one number: the light that reaches you, scaled down when you keep
// still or creep. The guard reads that number, not a cone and a distance alone.
// The floor is lit by a fragment shader; the very same light sum runs on the CPU at the
// player's feet, so the gem and the picture can never disagree.

let LOOP = 20.0;
let AMBIENT = 0.04;
let RANGE = 58.0;         // how far the guard can see at best
let HALF_VIEW = 0.9;      // half of the guard's field of view, in radians
let BODY = 2.6;           // radius of the player

struct Box { x: f64, y: f64, w: f64, h: f64 }
struct Lamp { x: f64, y: f64, r: f64, k: f64 }

let WALLS = [Box { 54, 26, 8, 30 }, Box { 88, 50, 30, 8 }, Box { 14, 62, 22, 10 }, Box { 128, 18, 10, 26 }];
let LAMPS = [Lamp { 36, 34, 54, 1.3 }, Lamp { 122, 68, 52, 1.3 }];

struct World {
    heading: f64 = 0, stride: f64 = 0, patrol: f64 = 0,
    px: f64 = 12, py: f64 = 86, speed: f64 = 0, creep: bool = false,
    aware: f64 = 0,      // 0 the guard has noticed nothing, 1 the guard has you
    caught: f64 = 0,     // seconds left of the "caught" flash
    gx: f64 = 72, gy: f64 = 34, face: f64 = 0,
}
var w = World {};

var effect = gfx::Pipeline { 0 };
var built = false;

// ---- the light ----

// Does the segment a to b pass through the box? Clip it against each pair of box edges.
fn hits(b: Box, ax: f64, ay: f64, bx: f64, by: f64) -> bool {
    var t0 = 0.0;
    var t1 = 1.0;
    for k in 2 {
        var o = ax;
        var d = bx - ax;
        var lo = b.x;
        var hi = b.x + b.w;
        if k == 1 {
            o = ay;
            d = by - ay;
            lo = b.y;
            hi = b.y + b.h;
        }
        if abs(d) < 0.00001 {
            if o < lo || o > hi { return false; }
        } else {
            let u = (lo - o) / d;
            let v = (hi - o) / d;
            t0 = max(t0, min(u, v));
            t1 = min(t1, max(u, v));
        }
    }
    return t0 < t1;
}

fn blocked(ax: f64, ay: f64, bx: f64, by: f64) -> bool {
    for b in WALLS {
        if hits(b, ax, ay, bx, by) { return true; }
    }
    return false;
}

// Lamps flicker a little, so the number is never a constant.
fn strength(i: i64) -> f64 {
    let t = sim_time();
    if i == 0 { return LAMPS[0].k * (0.94 + 0.06 * sin(t * 6.1)); }
    return LAMPS[1].k * (0.93 + 0.07 * sin(t * 4.3 + 1.0));
}

// The light that reaches a point: each lamp's smooth falloff, unless a wall is in the way.
fn light_at(x: f64, y: f64) -> f64 {
    var total = AMBIENT;
    for i in 2 {
        let l = LAMPS[i];
        let d = hypot(x - l.x, y - l.y);
        if d < l.r && !blocked(l.x, l.y, x, y) {
            let t = 1.0 - d / l.r;
            total += strength(i) * t * t * (3.0 - 2.0 * t);
        }
    }
    return min(total, 1.0);
}

// The gem. Light, times how much of you the guard can pick out: movement gives you away.
fn visibility() -> f64 {
    var stance = 1.0;
    if w.speed < 2.0 { stance = 0.55; } else if w.creep { stance = 0.7; }
    return light_at(w.px, w.py) * stance;
}

// ---- who goes where ----

// The guard walks between two posts and turns round at each end, so the cone sweeps the room.
fn guard_at(t: f64) -> f64, f64, f64 {
    let c = t % 10.0;
    var f = 0.0;
    if c < 3.5 {
        f = c / 3.5;
    } else if c < 5.0 {
        f = 1.0;
    } else if c < 8.5 {
        f = 1.0 - (c - 5.0) / 3.5;
    }
    var face = 0.0;
    if c >= 3.5 && c < 5.0 { face = PI * (c - 3.5) / 1.5; }
    if c >= 5.0 && c < 8.5 { face = PI; }
    if c >= 8.5 { face = PI + PI * (c - 8.5) / 1.5; }
    return 70 + 48 * f, 34.0, face;
}

// Nobody playing: sneak through the dark to the pocket under the guard's path, wait for the
// turn, then step into the lamp light and back out.
fn route(t: f64) -> f64, f64, f64 {
    let wx = [12.0, 66.0, 80.0, 98.0, 98.0, 122.0, 122.0, 98.0, 70.0, 12.0, 12.0];
    let wy = [86.0, 86.0, 62.0, 47.0, 47.0, 47.0, 47.0, 47.0, 80.0, 86.0, 86.0];
    let wt = [0.0, 2.5, 4.5, 6.0, 8.5, 10.0, 12.5, 14.0, 16.0, 18.5, 20.0];
    for i in 10 {
        if t >= wt[i] && t < wt[i + 1] {
            let u = (t - wt[i]) / (wt[i + 1] - wt[i]);
            var creep = 0.0;
            if i == 1 || i == 2 || i == 3 { creep = 1.0; }
            return wx[i] + (wx[i + 1] - wx[i]) * u, wy[i] + (wy[i + 1] - wy[i]) * u, creep;
        }
    }
    return 12.0, 86.0, 0.0;
}

fn replay() -> Input {
    let t = sim_time();
    let tx, ty, creep = route(t);
    let dx = tx - w.px;
    let dy = ty - w.py;
    let d = max(hypot(dx, dy), 0.001);
    let go = clamp(d / 2.0, 0.0, 1.0);
    return Input { x: dx / d * go, y: dy / d * go, action: creep > 0.5 };
}

// Can the guard see this point at all: close enough, inside the view and no wall between?
fn in_view(x: f64, y: f64) -> f64 {
    let dx = x - w.gx;
    let dy = y - w.gy;
    let d = hypot(dx, dy);
    if d > RANGE { return 0.0; }
    var off = atan2(dy, dx) - w.face;
    while off > PI { off -= 2 * PI; }
    while off < -PI { off += 2 * PI; }
    if abs(off) > HALF_VIEW { return 0.0; }
    if blocked(w.gx, w.gy, x, y) { return 0.0; }
    return 1.0 - 0.45 * d / RANGE;
}

fn step(ctrl: Pad, by_light: bool) {
    // Walk, or creep while the button is held; stop at walls.
    let top = if ctrl.action { 15.0 } else { 32.0 };
    let len = max(1.0, hypot(ctrl.x, ctrl.y));
    let vx = ctrl.x / len * top;
    let vy = ctrl.y / len * top;
    w.px = clamp(w.px + vx * STEP, 4.0, 156.0);
    w.py = clamp(w.py + vy * STEP, 16.0, 96.0);
    for b in WALLS {
        let cx = clamp(w.px, b.x, b.x + b.w);
        let cy = clamp(w.py, b.y, b.y + b.h);
        let d = hypot(w.px - cx, w.py - cy);
        if d < BODY {
            if d > 0.0001 {
                w.px = cx + (w.px - cx) / d * BODY;
                w.py = cy + (w.py - cy) / d * BODY;
            } else {
                w.py = b.y - BODY;
            }
        }
    }
    w.speed = hypot(vx, vy);
    w.creep = ctrl.action;
    if w.speed > 0 { w.heading = atan2(vy,vx); w.stride += STEP*w.speed*0.6; }

    let gx, gy, face = guard_at(sim_time());
    w.patrol += abs(gx-w.gx)*0.63;
    w.gx = gx;
    w.gy = gy;
    w.face = face;

    // The guard notices at a rate set by what it can see of you: with the gem, that is your
    // visibility; without it, being in the cone is enough.
    let seen = in_view(w.px, w.py);
    let how_much = if by_light { visibility() } else { 1.0 };
    if seen > 0.0 {
        w.aware += 2.2 * how_much * seen * STEP;
    } else {
        w.aware -= 0.4 * STEP;
    }
    w.aware = clamp(w.aware, 0.0, 1.0);
    if w.caught > 0.0 { w.caught -= STEP; }
    if w.aware >= 1.0 {
        w.caught = 1.0;
        w.aware = 0.35;
    }
}

// ---- drawing ----

let KEEP = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 lampa;   // x, y, radius, strength
        vec4 lampb;
        vec4 wall0;   // x, y, width, height
        vec4 wall1;
        vec4 wall2;
        vec4 wall3;
        vec4 opts;    // bands on, time, half the guard's view, how far the guard sees
        vec4 thief;   // x, y, heading, stride
        vec4 keeper;   // x, y, facing, stride
        vec4 state;   // the thief's pace, the guard's pace, how sure the guard is, sneaking
    };
    const vec3 EYE = vec3(0.0, 13.5, -8.4);
    const float TALL = 0.95;
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    // Stage units become metres, ten to one, with the middle of the picture at the origin.
    vec3 place(vec2 stage, float y) { return vec3((stage.x - 80.0) * 0.1, y, (50.0 - stage.y) * 0.1); }
    vec4 wall_at(int i) { return i == 0 ? wall0 : i == 1 ? wall1 : i == 2 ? wall2 : wall3; }

    // Does the segment a to b pass through this box? Clip it against each pair of edges.
    bool crosses(vec2 a, vec2 b, vec4 room) {
        vec2 d = b - a;
        d += vec2(equal(d, vec2(0.0))) * 0.00001;
        vec2 u = (room.xy - a) / d, v = (room.xy + room.zw - a) / d;
        vec2 lo = min(u, v), hi = max(u, v);
        return max(max(lo.x, lo.y), 0.0) < min(min(hi.x, hi.y), 1.0);
    }
    bool blocked(vec2 a, vec2 b) {
        return crosses(a, b, wall0) || crosses(a, b, wall1) || crosses(a, b, wall2) || crosses(a, b, wall3);
    }
    // The very same sum that the lesson runs for the gem: a smooth falloff for each lamp, unless a wall is in the way.
    float lamp_light(vec4 l, vec2 at) {
        float d = length(at - l.xy);
        if (d > l.z || blocked(l.xy, at)) return 0.0;
        float t = 1.0 - d / l.z;
        return l.w * t * t * (3.0 - 2.0 * t);
    }

    // 1 flagstones, 2 wall, 3 coping, 4 iron, 5 fire, 6 wood, 7 gold, 8 rug, 9 plant pot, 11 leaves; 20 up the thief, 40 up the guard.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y, 1.0);
        for (int i = 0; i < 4; i++) {
            vec4 b = wall_at(i);
            vec3 q = p - place(b.xy + b.zw * 0.5, TALL * 0.5), half_size = vec3(b.z, 0.0, b.w) * 0.05;
            half_size.y = TALL * 0.5;
            float d = box(q, half_size, 0.03);
            if (d < 0.3) {
                float row = floor(p.y / 0.36), along = abs(q.x) / half_size.x > abs(q.z) / half_size.z ? p.z : p.x;
                vec2 f = vec2(fract(along / 0.72 + 0.5 * mod(row, 2.0)), fract(p.y / 0.36));
                vec2 e = min(f, 1.0 - f) * vec2(0.72, 0.36);
                d += 0.03 * smoothstep(0.03, 0.0, min(e.x, e.y));
            }
            near(hit, d * 0.9, 2.0);
            near(hit, box(q - vec3(0.0, TALL * 0.5, 0.0), half_size * vec3(1.0, 0.0, 1.0) + vec3(0.07, 0.07, 0.07), 0.03), 3.0);
        }
        for (int i = 0; i < 2; i++) {
            vec4 l = i == 0 ? lampa : lampb;
            vec3 q = p - place(l.xy, 0.0);
            float d = length(q - vec3(0.0, 0.6, 0.0)) - 1.0;
            if (d > 0.3) { near(hit, d, 4.0); continue; }
            // A brazier: a bowl on three legs, with coals and a flame.
            d = max(abs(length(q - vec3(0.0, 0.74, 0.0)) - 0.31) - 0.025, q.y - 0.72);
            float a = mod(atan(q.z, q.x), 2.0943951) - 1.0471976;
            vec3 leg = vec3(length(q.xz) * cos(a), q.y, length(q.xz) * sin(a));
            d = min(d, limb(leg, vec3(0.17, 0.5, 0.0), vec3(0.34, 0.0, 0.0), 0.025, 0.025));
            near(hit, min(d, hoop(q - vec3(0.0, 0.72, 0.0), 0.31, 0.03)), 4.0);
            float t = opts.y * 8.0 + float(i) * 3.0;
            vec3 f = q - vec3(0.05 * sin(t + q.y * 6.0) * q.y, 0.72, 0.05 * cos(t * 0.8 + q.y * 7.0) * q.y);
            d = blend(egg(f, vec3(0.23, 0.10, 0.23)), egg(f - vec3(0.0, 0.16, 0.0), vec3(0.14, 0.24 + 0.03 * sin(t), 0.14)), 0.12);
            d = blend(d, egg(f - vec3(0.08 * sin(t * 0.7), 0.38, 0.06 * cos(t * 0.9)), vec3(0.05, 0.14, 0.05)), 0.08);
            near(hit, d * 0.8, 5.0);
        }
        vec3 q;
        // Things that make it a keep: a barrel and crates, a chest, plants, a table.
        q = p - vec3(6.9, 0.42, 3.9);
        near(hit, can(q, 0.34 + 0.05 * cos(q.y * 3.0), 0.42, 0.03) * 0.9, 6.0);
        near(hit, hoop(vec3(q.x, abs(q.y) - 0.2, q.z), 0.385, 0.022), 4.0);
        q = p - vec3(6.2, 0.33, 3.7);
        q.xz = turn(0.3) * q.xz;
        near(hit, box(q, vec3(0.33), 0.03), 6.0);
        q = p - vec3(-7.1, 0.28, 2.6);
        q.xz = turn(1.35) * q.xz;
        near(hit, box(q, vec3(0.5, 0.28, 0.32), 0.05), 6.0);
        near(hit, max(length(q.yz * vec2(1.0, 0.9) - vec2(0.24, 0.0)) - 0.30, max(abs(q.x) - 0.5, 0.24 - q.y)), 6.0);
        near(hit, max(box(vec3(abs(q.x) - 0.34, q.yz), vec3(0.045, 0.57, 0.36), 0.02), length(q.yz - vec2(0.2, 0.0)) - 0.355), 7.0);
        q = p - vec3(7.0, 0.0, -3.9);
        near(hit, can(q - vec3(0.0, 0.2, 0.0), 0.2 + 0.05 * q.y, 0.2, 0.03), 9.0);
        float d = length(q - vec3(0.0, 0.72, 0.0)) - 0.42;
        if (d < 0.3) d += 0.09 * sin(q.x * 15.0) * sin(q.y * 14.0) * sin(q.z * 16.0);
        near(hit, d * 0.6, 11.0);
        // The rug down the middle of the hall.
        near(hit, box(p - vec3(1.4, 0.008, 1.6), vec3(3.4, 0.02, 0.62), 0.01), 8.0);
        q = p - place(thief.xy, 0.0);
        q.xz = turn(-thief.z) * q.xz;
        float low = 1.0 + 0.24 * state.w;
        q.y *= low;
        q.x -= 0.24 * state.w * smoothstep(0.6, 1.7, q.y);
        person(hit, q / 0.92, thief.w, state.x, true, 20.0);
        q = p - place(keeper.xy, 0.0);
        q.xz = turn(-keeper.z) * q.xz;
        person(hit, q, keeper.w, state.y, false, 40.0);
        near(hit, max(egg(q - vec3(0.03, 1.69, 0.0), vec3(0.155, 0.16, 0.145)), 1.63 - q.y + 0.4 * q.x), 47.0);
        near(hit, limb(q, vec3(0.13, 0.15, 0.27), vec3(0.13, 2.1, 0.27), 0.022, 0.018), 46.0);
        near(hit, egg(q - vec3(0.13, 2.2, 0.27), vec3(0.03, 0.16, 0.06)), 47.0);
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 paint_of(float kind, vec3 p) {
        if (kind < 1.5) {
            vec2 q = p.xz * 1.25;
            q.x += 0.5 * mod(floor(q.y), 2.0);
            vec2 f = abs(fract(q) - 0.5);
            float joint = smoothstep(0.455, 0.495, max(f.x, f.y) + 0.015 * vnoise(p.xz * 9.0));
            vec3 slab = mix(vec3(0.24, 0.23, 0.27), vec3(0.40, 0.35, 0.33), hash21(floor(q))) * (0.7 + 0.5 * fbm(p.xz * 2.6));
            return mix(slab, vec3(0.06), joint);
        }
        if (kind < 2.5) return mix(vec3(0.46, 0.39, 0.35), vec3(0.30, 0.28, 0.31), vnoise(vec2(p.x + p.z, p.y) * 2.0)) * (0.7 + 0.5 * fbm(vec2(p.x + p.z * 1.3, p.y) * 5.0));
        if (kind < 3.5) return vec3(0.50, 0.44, 0.40) * (0.75 + 0.4 * fbm(p.xz * 3.0));
        if (kind < 4.5) return vec3(0.09, 0.085, 0.09);
        if (kind < 6.5) return vec3(0.42, 0.23, 0.11) * (0.6 + 0.6 * vnoise(vec2(p.x * 3.0 + p.z * 3.0, p.y * 24.0)));
        if (kind < 7.5) return vec3(0.95, 0.62, 0.20);
        if (kind < 8.5) {
            vec2 e = vec2(3.4, 0.62) - abs(p.xz - vec2(1.4, 1.6));
            float edge = min(e.x, e.y);
            if (edge < 0.05 || abs(edge - 0.16) < 0.022) return vec3(0.80, 0.52, 0.18);
            return vec3(0.40, 0.035, 0.05) * (0.8 + 0.3 * step(0.5, fract((abs(fract(p.x) - 0.5) + abs(p.z - 1.6)) * 2.5)));
        }
        if (kind < 9.5) return vec3(0.55, 0.24, 0.13);
        if (kind < 11.5) return mix(vec3(0.05, 0.16, 0.04), vec3(0.22, 0.40, 0.08), vnoise(p.xz * 9.0 + p.y * 5.0));
        bool sentry = kind > 39.0;
        float k = kind - (sentry ? 40.0 : 20.0);
        if (k > 6.5) return vec3(0.62, 0.64, 0.70);
        if (k > 5.5) return vec3(0.36, 0.20, 0.10);
        if (k < 0.5) return sentry ? vec3(0.62, 0.10, 0.08) : vec3(0.12, 0.15, 0.17);
        if (k < 1.5) return vec3(0.86, 0.58, 0.42);
        if (k < 2.5) return vec3(0.22, 0.13, 0.08);
        if (k < 3.5) return sentry ? vec3(0.36, 0.36, 0.42) : vec3(0.10, 0.11, 0.14);
        return sentry ? vec3(0.2) : vec3(0.05, 0.22, 0.24);
    }

    void main() {
        // The floor is the picture: this pixel looks at that spot on the ground, so the lesson's own
        // numbers and the picture share one map.
        vec2 stage = uv * vec2(160.0, 100.0);
        vec3 o = EYE, d = normalize(place(stage, 0.0) - EYE);
        vec2 hit = march(o, d, 9.0, 30.0, 100);
        vec3 p = o + d * hit.x, n = facing(p, 0.004), col;
        if (hit.y > 4.5 && hit.y < 5.5) col = mix(vec3(6.0, 1.5, 0.2), vec3(9.0, 6.0, 2.2), max(dot(n, -d), 0.0));
        else {
            vec3 paint = paint_of(hit.y, p);
            float ao = corners(p, n, 0.09);
            // Moonlight from a high window, too weak to give anybody away.
            vec3 moon = normalize(vec3(-0.5, 0.8, -0.35));
            vec3 lit = vec3(0.10, 0.15, 0.30) * max(dot(n, moon), 0.0) * (dot(n, moon) > 0.0 ? shadow(p + n * 0.03, moon, 3.0, 8.0) : 0.0);
            lit += vec3(0.034, 0.042, 0.085) * ao * (0.7 + 0.3 * n.y);
            vec2 at = vec2(p.x * 10.0 + 80.0, 50.0 - p.z * 10.0);
            float person_here = hit.y > 19.0 ? 1.0 : 0.0;
            // A person is lit as a whole, by the light at their feet: the number the gem shows.
            if (person_here > 0.5) at = hit.y > 39.0 ? keeper.xy : thief.xy;
            else at += vec2(n.x, -n.z) * 0.6;
            for (int i = 0; i < 2; i++) {
                vec4 l = i == 0 ? lampa : lampb;
                float level = p.y > TALL - 0.02 && person_here < 0.5 ? l.w * pow(max(1.0 - length(at - l.xy) / l.z, 0.0), 2.0) * 0.45 : lamp_light(l, at);
                if (level <= 0.0) continue;
                vec3 way = place(l.xy, 1.0) - p;
                float far = length(way);
                way /= far;
                // On the ground, light counts for what it is. On anything upright it depends on which way that faces.
                float meets = n.y > 0.9 && p.y < 0.1 ? 1.0 : clamp(0.25 + 0.95 * dot(n, way), 0.0, 1.0);
                float open = p.y < 0.1 ? 0.35 + 0.65 * shadow(p + n * 0.03 + way * 0.05, way, far - 0.5, 5.0) : 1.0;
                lit += vec3(1.0, 0.50, 0.19) * level * meets * open * mix(ao, 1.0, 0.3) * 1.7;
            }
            col = paint * lit;
            if (opts.x > 0.5 && p.y < 0.1 && n.y > 0.8) {
                // The number itself: six bands, dark blue to white, with a line between them.
                float level = min(0.04 + lamp_light(lampa, at) + lamp_light(lampb, at), 1.0) * 6.0;
                float band = min(floor(level), 5.0) / 5.0;
                vec3 tint = mix(mix(vec3(0.010, 0.022, 0.09), vec3(0.16, 0.045, 0.15), min(band * 2.5, 1.0)), vec3(0.95, 0.42, 0.07), max(band * 1.66 - 0.66, 0.0));
                col = mix(tint * (0.7 + 0.6 * dot(paint, vec3(0.5))), vec3(1.0), 0.65 * smoothstep(0.07, 0.0, abs(level - floor(level + 0.5)) / max(fwidth(level) * 12.0, 0.5)));
            }
            // What the guard can see, painted on the ground.
            if (p.y < 0.1) {
                vec2 way = vec2(p.x * 10.0 + 80.0, 50.0 - p.z * 10.0) - keeper.xy;
                float far = length(way), off = acos(clamp(dot(way / max(far, 0.01), vec2(cos(keeper.z), sin(keeper.z))), -1.0, 1.0));
                if (far < opts.w && off < opts.z && !blocked(keeper.xy, keeper.xy + way)) {
                    float rim = smoothstep(0.045, 0.0, opts.z - off) + smoothstep(1.6, 0.2, opts.w - far);
                    vec3 tint = mix(vec3(1.0, 0.72, 0.22), vec3(1.0, 0.10, 0.08), state.z);
                    col += tint * (0.055 + 0.10 * state.z + 0.35 * min(rim, 1.0)) * (1.0 - 0.45 * far / opts.w);
                }
            }
            if (hit.y > 6.5 && hit.y < 7.5 || hit.y > 46.5) col += vec3(1.0, 0.7, 0.35) * pow(max(dot(n, -d), 0.0), 6.0) * 0.12;
            // A cold edge of light keeps the thief readable in the dark.
            if (hit.y > 19.0 && hit.y < 30.0) col += vec3(0.05, 0.22, 0.24) * pow(1.0 - max(dot(n, -d), 0.0), 2.0) * 1.3;
        }
        for (int i = 0; i < 2; i++) {
            vec4 l = i == 0 ? lampa : lampb;
            float miss = length(cross(d, place(l.xy, 1.0) - o));
            col += vec3(1.0, 0.42, 0.12) * 0.045 * l.w / (0.12 + miss * miss);
        }
        col = film(vivid(col * 1.25, 1.1));
        vec2 v = uv - 0.5;
        col *= 1.0 - 0.5 * dot(v, v);
        color = vec4(col + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { lampa: float4, lampb: float4, wall0: float4, wall1: float4, wall2: float4, wall3: float4, opts: float4, thief: float4, keeper: float4, state: float4 }

fn lamp_numbers(i: i64) -> float4 {
    let l = LAMPS[i];
    return float4 { l.x as f32, l.y as f32, l.r as f32, strength(i) as f32 };
}

fn wall_numbers(i: i64) -> float4 {
    let b = WALLS[i];
    return float4 { b.x as f32, b.y as f32, b.w as f32, b.h as f32 };
}

// The gem: dark glass when you are hidden, blazing when you are lit. Eight facets catch it differently.
fn gem(x: f64, y: f64, v: f64) {
    let s = 9.0;
    radial_glow(x, y, s * 2.2, "rgba(4,6,14,0.95)", "rgba(4,6,14,0)");
    opacity(clamp(v * 1.2, 0.0, 1.0));
    additive(true);
    radial_glow(x, y, s * 2.6, "rgba(255,196,84,0.75)", "rgba(255,140,30,0)");
    additive(false);
    opacity(1.0);
    ell(x, y, s * 0.96, s * 1.06, "#8a6a34");
    ell(x, y, s * 0.88, s * 0.98, "#2a1c10");
    for i in 8 {
        let a = (i - 0.5) * PI / 4.0;
        let b = (i + 0.5) * PI / 4.0;
        let ox = s * 0.78;
        let oy = s * 0.88;
        let shade = 0.55 + 0.45 * sin(a * 1.0 + 3.9);
        quad(x + cos(a) * ox, y + sin(a) * oy, x + cos(b) * ox, y + sin(b) * oy, x + cos(b) * ox * 0.5, y + sin(b) * oy * 0.5, x + cos(a) * ox * 0.5, y + sin(a) * oy * 0.5, "#13233f");
        opacity(shade * 0.5);
        quad(x + cos(a) * ox, y + sin(a) * oy, x + cos(b) * ox, y + sin(b) * oy, x + cos(b) * ox * 0.5, y + sin(b) * oy * 0.5, x + cos(a) * ox * 0.5, y + sin(a) * oy * 0.5, "#4f86c9");
        opacity(clamp(v * 1.7 * (0.55 + 0.6 * shade), 0.0, 1.0));
        quad(x + cos(a) * ox, y + sin(a) * oy, x + cos(b) * ox, y + sin(b) * oy, x + cos(b) * ox * 0.5, y + sin(b) * oy * 0.5, x + cos(a) * ox * 0.5, y + sin(a) * oy * 0.5, "#ffc24a");
        opacity(1.0);
    }
    ell(x, y, s * 0.40, s * 0.45, "#1b3458");
    opacity(clamp(v * 2.0, 0.0, 1.0));
    ell(x, y, s * 0.40, s * 0.45, "#ffeeb0");
    opacity(0.8);
    ell(x - s * 0.3, y - s * 0.42, s * 0.12, s * 0.09, "#ffffff");
    opacity(1.0);
}

fn guard_mark() {
    let a = w.aware;
    // Heads lean away from the middle of the picture, because the camera looks down at the hall.
    let hx = w.gx + (w.gx - 80.0) * 0.17;
    let hy = w.gy - 14.5 + (w.gy - 34.0) * 0.2;
    if w.caught > 0.0 {
        label("!", hx, hy - 11.0, "#ff5d6c", 9, 1);
    } else if a > 0.12 {
        label("?", hx, hy - 10.0, "#ffd447", 8, 1);
    }
    if a > 0.02 {
        round_rect(hx - 7, hy - 2.0, 14, 2.4, 1.2, "#10131f");
        round_rect(hx - 6.5, hy - 1.5, max(1.4, 13 * a), 1.4, 0.7, if a > 0.6 { "#ff5d6c" } else { "#ffd447" });
    }
}

export "light-gem" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(KEEP);
        built = true;
    }
    let by_light = toggle("light");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    var pace = 0.0;
    for i in steps {
        let before = w.gx;
        step(tick(replay()), by_light);
        pace = abs(w.gx - before) / STEP;
    }

    let v = visibility();
    let creeping = if w.creep || w.speed < 2.0 { 1.0 } else { 0.0 };
    fill_screen_smooth(effect, Numbers {
        lamp_numbers(0), lamp_numbers(1),
        wall_numbers(0), wall_numbers(1), wall_numbers(2), wall_numbers(3),
        float4 { if toggle("bands") { 1.0 } else { 0.0 }, sim_time() as f32, HALF_VIEW as f32, RANGE as f32 },
        float4 { w.px as f32, w.py as f32, w.heading as f32, w.stride as f32 },
        float4 { w.gx as f32, w.gy as f32, w.face as f32, w.patrol as f32 },
        float4 { min(0.8, w.speed / 32.0) as f32, min(0.65, pace / 22.0) as f32, w.aware as f32, creeping as f32 },
    });
    guard_mark();

    // The gem sits in the corner, as it does in Thief.
    gem(14.0, 87.0, v);
    label("VISIBLE", 27, 82, "#c9b68a", 3.6, 0);
    label_number(v * 100, 0, 27, 87, "#fff3cf", 6.5, 0);
    label(if by_light { "The guard reads the gem" } else { "The guard only checks the cone" }, 156, 94.5, "#c9b68a", 3.6, 2);
}
