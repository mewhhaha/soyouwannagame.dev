namespace points_of_sail_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

// A sail turns wind into speed, and how much depends on one angle: the one between the bow and
// the wind. Straight into it the sail only flaps. To get upwind, sail beside it and zigzag.

let LOOP = 26.0;
let TOP = 15.0;          // stage units per second on the best heading
let HELM = 1.15;         // radians per second at full speed
let MARKS = 26;

struct V { x: f64 = 0, y: f64 = 0 }
struct World {
    x: f64 = 30, y: f64 = 60, face: f64 = -0.2, speed: f64 = 6, helm: f64 = 0, side: f64 = 1, boom: f64 = 0.5,
    clock: f64 = 0, wake: V[26] = [V {}; 26], marks: i64 = 0, laid: f64 = 0, tack: f64 = 1, tacks: i64 = 0,
    got: f64 = -1, buoys: i64 = 0, goal: V = V { 122, 27 },
}
var w = World {};

// The share of top speed at this angle off the wind, in radians from 0 (dead ahead) to PI (astern).
fn drive(off: f64, dead: f64, zone: bool) -> f64 {
    if !zone { return 1.0; }
    let edge = dead / 2;
    if off < edge { return 0.0; }
    // Rises quickly out of the dead zone, is best with the wind a bit behind the beam, eases off astern.
    let rise = min((off - edge) / 0.42, 1.0);
    let far = max(off - 1.95, 0.0);
    return (0.55 + 0.45 * sin(min(off, 1.95) / 1.95 * PI / 2)) * (0.35 + 0.65 * rise) - 0.24 * far;
}

fn pilot(from: f64, dead: f64, zone: bool) -> Input {
    let dx = w.goal.x - w.x;
    let dy = w.goal.y - w.y;
    let straight = atan2(dy, dx);
    let close = dead / 2 + 0.20;
    var aim = straight;
    let off = angle_delta(from, straight);
    if zone && abs(off) < close {
        // The mark lies upwind. Hold one side of the wind until the other side points at the mark.
        aim = from + w.tack * close;
        let other = from - w.tack * close;
        let past = angle_delta(other, straight) * w.tack;
        let wall = (w.x < 26 && cos(aim) < 0) || (w.x > 132 && cos(aim) > 0) || (w.y < 28 && sin(aim) < 0) || (w.y > 64 && sin(aim) > 0);
        if past < 0.03 || wall { w.tack = -w.tack; w.tacks += 1; aim = from + w.tack * close; }
    }
    return Input { x: clamp(angle_delta(w.face, aim) * 4, -1, 1) };
}

fn step(ctrl: Pad, from: f64, dead: f64, zone: bool) {
    w.clock += STEP;
    // `from` is where the wind comes from. This is the angle everything depends on.
    let off = angle_delta(w.face, from);
    let share = drive(abs(off), dead, zone);
    // A heavy hull: speed follows slowly, so a quick turn through the wind can coast across.
    w.speed += (TOP * share - w.speed) * (if share * TOP > w.speed { 0.9 } else { 0.42 }) * STEP;
    w.helm += (ctrl.x - w.helm) * 6 * STEP;
    w.face = angle_delta(0, w.face + w.helm * HELM * (0.45 + 0.55 * w.speed / TOP) * STEP);
    w.x += cos(w.face) * w.speed * STEP;
    w.y += sin(w.face) * w.speed * STEP;
    // The sea goes on past the edge: sail off one side and come back on the other.
    if w.x < -8 || w.x > 168 || w.y < -8 || w.y > 108 {
        w.x = if w.x < -8 { 167.0 } else if w.x > 168 { -7.0 } else { w.x };
        w.y = if w.y < -8 { 107.0 } else if w.y > 108 { -7.0 } else { w.y };
        w.marks = 0;
    }
    // The yard swings to the side away from the wind, further out the more it blows from behind.
    let to = (if off > 0 { -1.0 } else { 1.0 }) * clamp(abs(off) * 0.5, 0.12, 1.45);
    w.boom += (to - w.boom) * 3.5 * STEP;
    w.side += ((if off > 0 { 1.0 } else { -1.0 }) - w.side) * 2.5 * STEP;
    w.laid += w.speed * STEP;
    if w.laid > 1.5 || w.marks == 0 {
        w.laid = 0;
        for i in 25 { w.wake[25 - i] = w.wake[24 - i]; }
        w.wake[0] = V { w.x, w.y };
        w.marks = min(w.marks + 1, MARKS);
    }
    if hypot(w.goal.x - w.x, w.goal.y - w.y) < 9 {
        w.got = w.clock;
        w.buoys += 1;
        let spots = [V { 122, 27 }, V { 38, 34 }, V { 118, 62 }, V { 36, 58 }];
        w.goal = spots[w.buoys % 4];
    }
}

let SEA = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ship;       // x, z, heading, heel
        vec4 u_wind;       // time, the way the wind blows, yard angle, how full the sail is
        vec4 u_goal;       // x, z, how long since the last one was reached, ship speed 0 to 1
        vec4 u_wake[13];   // two points in each
    };
    const vec3 EYE = vec3(0.0, 13.0, -7.6);
    """, sculpt::TOOLS, sculpt::NATURE, """
    float swell(vec2 q) {
        float t = u_wind.x;
        vec2 l = turn(u_wind.y) * q;
        float h = 0.10 * sin(l.x * 1.7 - t * 1.5 + 1.3 * vnoise(q * 0.55)) + 0.06 * sin(l.x * 3.1 + l.y * 0.8 - t * 2.3);
        return h + 0.09 * vnoise(l * vec2(2.6, 1.1) - vec2(t * 0.9, 0.0));
    }
    // 1 hull, 2 trim, 3 sail, 4 mast, 5 shield red, 6 shield gold, 7 buoy, 8 flag, 9 rock, 14 grass; 10 to 12 palms.
    vec2 ship(vec3 p) {
        vec3 q = p - vec3(u_ship.x, 0.05 + 0.4 * swell(u_ship.xy), u_ship.y);
        float away = length(q - vec3(0.0, 0.8, 0.0)) - 1.75;
        if (away > 0.4) return vec2(away, 1.0);
        q.xz = turn(u_ship.z) * q.xz;
        q.yz = turn(u_ship.w) * q.yz;
        q.xy = turn(0.05 * sin(u_wind.x * 1.4)) * q.xy;
        // A long narrow hull whose ends sweep up.
        float s = clamp(q.x / 1.42, -1.0, 1.0), wide = 0.34 * sqrt(max(1.0 - s * s, 0.0)) + 0.012;
        float keel = 0.42 * pow(abs(s), 3.2) - 0.14, top = keel + 0.36;
        vec2 c = vec2(abs(q.z) - wide * smoothstep(keel - 0.05, top, q.y), q.y);
        float outer = max(max(c.x, max(keel - q.y, q.y - top)), abs(q.x) - 1.42);
        float inner = max(c.x + 0.05, keel + 0.10 - q.y);
        vec2 hit = vec2(max(outer, -inner) * 0.6, 1.0);
        near(hit, max(abs(c.x + 0.01) - 0.028, abs(q.y - top) - 0.025) * 0.6 + step(1.40, abs(q.x)), 2.0);
        // Curled prow and tail.
        for (int i = 0; i < 2; i++) {
            float d = i == 0 ? 1.0 : -1.0;
            vec3 a = vec3(1.36 * d, 0.42, 0.0), b = vec3(1.60 * d, 0.86, 0.0), e = vec3((i == 0 ? 1.80 : -1.44), i == 0 ? 1.02 : 1.06, 0.0);
            near(hit, min(limb(q, a, b, 0.07, 0.05), limb(q, b, e, 0.055, i == 0 ? 0.065 : 0.03)), 2.0);
        }
        // Shields along the rails, oars stowed.
        float cell = clamp(floor(q.x / 0.27 + 0.5), -3.0, 3.0), sx = cell * 0.27, sz = 0.34 * sqrt(max(1.0 - (sx * sx) / 2.02, 0.0));
        vec3 h = vec3(q.x - sx, q.y - 0.235 - 0.42 * pow(abs(sx / 1.42), 3.2), abs(q.z) - sz - 0.03);
        near(hit, max(length(h.xy) - 0.125, abs(h.z) - 0.018), mod(cell, 2.0) == 0.0 ? 5.0 : 6.0);
        near(hit, length(h - vec3(0.0, 0.0, 0.02)) - 0.035, 2.0);
        // Mast, yard and a square sail that bellies out.
        near(hit, limb(q, vec3(0.0, 0.0, 0.0), vec3(0.0, 2.0, 0.0), 0.045, 0.03), 4.0);
        vec3 y = q - vec3(0.0, 1.78, 0.0);
        y.xz = turn(u_wind.z) * y.xz;
        near(hit, limb(y, vec3(0.0, 0.0, -0.82), vec3(0.0, 0.0, 0.82), 0.03, 0.03), 4.0);
        float down = clamp(-y.y / 1.12, 0.0, 1.0), full = u_wind.w;
        float belly = full * 0.44 * sin(down * 2.7 + 0.2) * (1.0 - pow(abs(y.z) / 0.95, 2.0)) + (1.0 - abs(full)) * 0.10 * sin(y.z * 7.0 + y.y * 5.0 - u_wind.x * 14.0) * down;
        near(hit, max(max(abs(y.x - belly) - 0.014, abs(y.z) - 0.76 + 0.05 * down), max(y.y, -1.12 - y.y)) * 0.55, 3.0);
        // Two of the crew.
        near(hit, min(limb(q, vec3(-0.85, 0.1, 0.0), vec3(-0.87, 0.52, 0.0), 0.10, 0.08), 9.0), 5.0);
        near(hit, length(q - vec3(-0.86, 0.67, 0.0)) - 0.085, 13.0);
        near(hit, limb(q, vec3(0.55, 0.05, 0.1), vec3(0.55, 0.44, 0.1), 0.10, 0.08), 6.0);
        near(hit, length(q - vec3(0.56, 0.58, 0.1)) - 0.085, 13.0);
        return hit;
    }
    float isle(vec2 q, vec2 c, float r) { return length((q - c) * vec2(1.0, 1.2)) - r - 0.35 * (vnoise(q * 1.5 + c) - 0.5); }
    vec2 scene(vec3 p) {
        vec2 hit = ship(p);
        float land = min(isle(p.xz, vec2(6.9, -3.9), 0.75), min(isle(p.xz, vec2(7.4, 0.4), 0.9), isle(p.xz, vec2(-7.3, -0.3), 1.05)));
        float hill = 0.55 * smoothstep(0.35, -0.8, land) + 0.12 * vnoise(p.xz * 3.0) - 0.10;
        near(hit, max((p.y - hill) * 0.6, land - 0.4), p.y > 0.26 ? 14.0 : 9.0);
        if (land < 2.5) {
            palm(hit, (p - vec3(7.3, 0.3, 0.5)) / 0.62, 2.1, -0.7, 0.3, u_wind.x);
            palm(hit, (p - vec3(-7.35, 0.3, -0.1)) / 0.62, 2.3, 0.8, 0.8, u_wind.x + 2.0);
        }
        vec3 b = p - vec3(u_goal.x, 0.05 + 0.5 * swell(u_goal.xy), u_goal.y);
        if (length(b) < 2.2) {
            b.xy = turn(0.10 * sin(u_wind.x * 1.6)) * b.xy;
            near(hit, max(limb(b, vec3(0.0, -0.1, 0.0), vec3(0.0, 0.5, 0.0), 0.34, 0.16), -0.2 - b.y), 7.0);
            near(hit, limb(b, vec3(0.0, 0.5, 0.0), vec3(0.0, 1.55, 0.0), 0.03, 0.025), 4.0);
            vec3 f = b - vec3(0.0, 1.35, 0.0);
            f.xz = turn(u_wind.y) * f.xz;
            near(hit, max(max(abs(f.z - 0.07 * sin(f.x * 7.0 - u_wind.x * 9.0)) - 0.012, abs(f.y) - 0.20 + 0.16 * f.x), abs(f.x - 0.42) - 0.40) * 0.6, 8.0);
        } else near(hit, length(b) - 1.8, 7.0);
        return hit;
    }
    """, sculpt::RAYS, """
    void main() {
        vec2 stage = uv * vec2(160.0, 100.0);
        vec3 ground = vec3((stage.x - 80.0) * 0.1, 0.0, (50.0 - stage.y) * 0.1);
        vec3 o = EYE, d = normalize(ground - EYE), sun = normalize(vec3(-0.50, 0.62, 0.42));
        float sea = -o.y / d.y, t = u_wind.x;
        vec2 hit = march(o, d, 8.0, sea + 0.4, 90);
        vec3 p = o + d * hit.x, col;
        vec3 w = o + d * sea;
        // The surface moves up and down a little: slide the point along the ray once.
        w += d * (-swell(w.xz) / d.y) * -1.0;
        if (hit.y > 0.5 && hit.x < length(w - o) + 0.02) {
            float k = hit.y, gloss = 0.10;
            vec3 n = facing(p, 0.003), paint = vec3(0.5);
            if (k < 1.5) paint = mix(vec3(0.20, 0.09, 0.035), vec3(0.42, 0.21, 0.09), step(0.16, fract(p.y * 9.0)) * (0.7 + 0.3 * vnoise(p.xz * 6.0)));
            else if (k < 2.5) { paint = vec3(0.72, 0.42, 0.12); gloss = 0.3; }
            else if (k < 3.5) {
                vec3 y = p - vec3(u_ship.x, 0.0, u_ship.y);
                y.xz = turn(u_ship.z) * y.xz;
                y.xz = turn(u_wind.z) * y.xz;
                paint = fract(y.z * 2.63 + 0.25) < 0.5 ? vec3(0.78, 0.05, 0.04) : vec3(0.92, 0.84, 0.68);
            }
            else if (k < 4.5) paint = vec3(0.34, 0.19, 0.09);
            else if (k < 5.5) paint = vec3(0.62, 0.05, 0.05);
            else if (k < 6.5) paint = vec3(0.90, 0.60, 0.10);
            else if (k < 7.5) { paint = fract(p.y * 3.4) < 0.5 ? vec3(0.95, 0.24, 0.04) : vec3(0.95); gloss = 0.5; }
            else if (k < 8.5) paint = vec3(1.0, 0.72, 0.05);
            else if (k < 9.5) paint = mix(vec3(0.72, 0.56, 0.34), vec3(0.38, 0.33, 0.29), smoothstep(0.7, 0.4, n.y));
            else if (k < 10.5) paint = vec3(0.38, 0.24, 0.14);
            else if (k < 11.5) paint = vec3(0.10, 0.36, 0.07);
            else if (k < 12.5) paint = vec3(0.28, 0.14, 0.06);
            else if (k < 13.5) paint = vec3(0.85, 0.56, 0.38);
            else paint = mix(vec3(0.13, 0.36, 0.09), vec3(0.34, 0.50, 0.14), vnoise(p.xz * 5.0));
            float open = dot(n, sun) > 0.0 ? shadow(p + n * 0.01, sun, 4.0, 9.0) : 0.0, ao = corners(p, n, 0.08);
            // Sailcloth lets some light through.
            float through = k > 2.5 && k < 3.5 ? 0.45 : 0.0;
            vec3 lit = vec3(1.25, 1.05, 0.80) * 1.4 * (open * max(dot(n, sun), 0.0) + through * 0.5) + vec3(0.32, 0.44, 0.60) * (0.7 + 0.3 * n.y) * ao;
            col = paint * lit + gloss * shine(n, -d, sun, 0.35) * open;
        } else {
            float e = 0.045, h = swell(w.xz);
            vec3 n = normalize(vec3(h - swell(w.xz + vec2(e, 0.0)), e, h - swell(w.xz + vec2(0.0, e))));
            n = normalize(n + 0.16 * vec3(vnoise(w.xz * 7.0 + t) - 0.5, 0.0, vnoise(w.xz * 7.0 - t + 40.0) - 0.5));
            float land = min(isle(w.xz, vec2(6.9, -3.9), 0.75), min(isle(w.xz, vec2(7.4, 0.4), 0.9), isle(w.xz, vec2(-7.3, -0.3), 1.05)));
            float shallow = exp(-max(land - 0.1, 0.0) * 1.9);
            vec3 water = mix(vec3(0.008, 0.085, 0.17), vec3(0.015, 0.19, 0.27), smoothstep(-0.08, 0.20, h));
            water = mix(water, vec3(0.06, 0.55, 0.50), shallow * 0.85);
            float open = shadow(w + vec3(0.0, 0.03, 0.0), sun, 4.0, 7.0);
            col = water * (0.45 + 0.85 * open * max(dot(n, sun), 0.0)) + vec3(0.30, 0.45, 0.62) * 0.35 * pow(1.0 - max(dot(n, -d), 0.0), 3.0);
            col += vec3(1.3, 1.1, 0.8) * 0.9 * pow(max(dot(reflect(d, n), sun), 0.0), 90.0) * open;
            // Whitecaps, foam round the islands, and the wake.
            float lace = vnoise(w.xz * 9.0 + t * 0.3) * 0.6 + vnoise(w.xz * 19.0 - t * 0.5) * 0.4;
            float foam = smoothstep(0.145, 0.20, h) * smoothstep(0.50, 0.70, lace) * 0.8;
            foam = max(foam, smoothstep(0.30, 0.05, abs(land - 0.30 - 0.10 * sin(t * 1.2 + w.x))) * smoothstep(0.42, 0.62, lace));
            for (int i = 0; i < 25; i++) {
                vec2 a = i % 2 == 0 ? u_wake[i / 2].xy : u_wake[i / 2].zw, b = i % 2 == 0 ? u_wake[i / 2].zw : u_wake[i / 2 + 1].xy;
                if (b.x > 90.0) break;
                vec2 ab = b - a, pa = w.xz - a;
                float s = clamp(dot(pa, ab) / max(dot(ab, ab), 0.0001), 0.0, 1.0), age = (float(i) + s) / 25.0;
                float off = length(pa - ab * s), wide = 0.16 + 0.75 * age;
                float line = smoothstep(0.17, 0.0, abs(off - wide)) + 0.55 * smoothstep(wide, 0.0, off) * smoothstep(0.35, 0.65, lace);
                foam = max(foam, line * (1.0 - age) * (0.35 + 0.65 * smoothstep(0.3, 0.6, lace)) * u_goal.w * 1.3);
            }
            float ringing = u_goal.z;
            col = mix(col, vec3(0.92, 0.98, 1.0) * (0.55 + 0.45 * open), clamp(foam, 0.0, 0.92));
        }
        // Gusts: thin streaks of air that run with the wind above everything.
        vec2 g = turn(u_wind.y) * ground.xz;
        for (int i = 0; i < 2; i++) {
            float f = float(i), lane = floor(g.y * 1.1 + f * 0.5), h = hash11(lane + 30.0 * f + 80.0);
            float x = g.x * 0.13 - t * (0.32 + 0.16 * h) + h * 7.0, cell = fract(x), curl = 0.13 * sin(g.x * 1.1 + h * 20.0);
            float line = smoothstep(0.045, 0.0, abs(fract(g.y * 1.1 + f * 0.5) - 0.5 + curl)) * smoothstep(0.0, 0.42, cell) * smoothstep(0.50, 0.44, cell) * step(0.35, hash21(vec2(floor(x), lane + 80.0)));
            col = mix(col, vec3(1.0), line * 0.50);
        }
        col = film(vivid(col * 1.05, 1.12));
        vec2 v = uv - 0.5;
        color = vec4(col * (1.0 - 0.45 * dot(v, v)) + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_ship: float4, u_wind: float4, u_goal: float4, u_wake: float4[13] }
var effect = gfx::Pipeline { 0 };

export "points-of-sail" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let dead = number_control("dead", 90) * PI / 180;
    let zone = toggle("zone");
    // Where the wind comes from: 0 is the right of the picture, 90 the top.
    let from = 0 - number_control("wind", 45) * PI / 180;
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(if playing() { Input {} } else { pilot(from, dead, zone) }), from, dead, zone); }
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(SEA); }
    let off = angle_delta(w.face, from);
    let share = drive(abs(off), dead, zone);
    var wake = [float4 { 99.0, 0.0, 99.0, 0.0 }; 13];
    for i in 13 {
        let a = i * 2;
        let b = a + 1;
        if b < w.marks {
            wake[i] = float4 { ((w.wake[a].x - 80) * 0.1) as f32, ((50 - w.wake[a].y) * 0.1) as f32, ((w.wake[b].x - 80) * 0.1) as f32, ((50 - w.wake[b].y) * 0.1) as f32 };
        }
    }
    let heel = w.side * 0.24 * share * abs(sin(off));
    // The sail fills away from the wind, or flaps when nothing drives it.
    fill_screen_smooth(effect, Numbers {
        float4 { ((w.x - 80) * 0.1) as f32, ((50 - w.y) * 0.1) as f32, (0 - w.face) as f32, heel as f32 },
        float4 { time as f32, (0 - from - PI) as f32, w.boom as f32, clamp(share * 1.5, 0, 1) as f32 },
        float4 { ((w.goal.x - 80) * 0.1) as f32, ((50 - w.goal.y) * 0.1) as f32, 0.0, clamp(w.speed / TOP, 0, 1) as f32 },
        wake,
    });
    // A ring round the ship: grey where the sail is useless, green where it is best.
    let c = sculpt::lifted(13, -7.6, w.x, w.y, 0.1);
    for i in 72 {
        let a = from + (i + 0.5) * PI / 36;
        let good = drive(abs(angle_delta(from, a)), dead, zone);
        opacity(if good <= 0 { 0.80 } else { 0.35 + 0.6 * good });
        arc_stroke(c.x, c.y, 19, a - 0.040, a + 0.040, if good <= 0 { "#39414e" } else if good > 0.88 { "#6dff9a" } else if good > 0.6 { "#d4f56a" } else { "#ffc05a" }, if good <= 0 { 2.4 } else { 0.8 + 1.8 * good });
    }
    opacity(1);
    // The wind's own arrow, on the ring, and a notch for the bow.
    let wx = c.x + 26 * cos(from);
    let wy = c.y + 26 * sin(from);
    let ex = c.x + 21 * cos(from);
    let ey = c.y + 21 * sin(from);
    line_w(wx, wy, ex, ey, WHITE, 1.3);
    tri(ex - 1.6 * cos(from), ey - 1.6 * sin(from), ex + 2.2 * cos(from - 0.9), ey + 2.2 * sin(from - 0.9), ex + 2.2 * cos(from + 0.9), ey + 2.2 * sin(from + 0.9), WHITE);
    let bx = c.x + 19 * cos(w.face);
    let by = c.y + 19 * sin(w.face);
    ell(bx, by, 2.1, 2.1, "#0c2340");
    ell(bx, by, 1.4, 1.4, "#ffd447");
    round_rect(5, 84, 63, 11, 3, "rgba(8,24,44,0.78)");
    label("OFF THE WIND", 8, 87.6, "#9fd8ff", 3.8);
    label_number(abs(off) * 180 / PI, 0, 49, 86.8, WHITE, 5.2, 2);
    label("deg", 50.5, 87.8, "#9fd8ff", 3.8);
    round_rect(71, 84, 46, 11, 3, "rgba(8,24,44,0.78)");
    label("SPEED", 74, 87.6, "#9fd8ff", 3.8);
    round_rect(88, 88.4, 26, 2.4, 1.2, "rgba(255,255,255,0.2)");
    round_rect(88, 88.4, max(26 * clamp(w.speed / TOP, 0, 1), 2.4), 2.4, 1.2, if share <= 0 { "#ff8f6b" } else { "#6dff9a" });
}
