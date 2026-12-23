namespace metaballs_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Gel from plain balls. Every drop is a point with a bump of influence around it that fades to
// nothing at a set distance. Walk along each pixel's ray and add up the bumps of the drops nearby.
// Where that total first crosses a threshold, the ray has hit gel. Two drops close together add
// their bumps, so the space between them crosses it too and they join. Pull them apart and the
// join thins and snaps. The same sum, weighted by each drop's colour, mixes the two gels.
// The drops are simulated here, on the CPU. The graphics card does the adding up.

let GEL = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 head;         // time, threshold, show balls, number of drops
        vec4 view;         // camera angle, camera height
        vec4 drops[52];    // x, y, z, strength. A negative strength is orange gel.
    };

    // How far a drop's bump reaches. A lone drop shows up as a ball a bit under half this wide.
    const float REACH = 0.86;
    const vec3 BOWL = vec3(0.0, 1.95, 0.0);
    const float BOWL_R = 1.72;
    const float RIM = 2.25;
    const vec3 BLUE = vec3(0.01, 0.30, 1.0);
    const vec3 ORANGE = vec3(1.0, 0.27, 0.01);

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }

    // ---- the test chamber ----
    // Pale panels with dark gaps. p is a spot on a wall in metres.
    vec3 panels(vec2 p, float soft) {
        vec2 cell = p / vec2(1.9, 1.5);
        vec2 id = floor(cell);
        vec2 f = abs(fract(cell) - 0.5);
        float gap = smoothstep(0.480, 0.492, max(f.x, f.y));
        float bevel = smoothstep(0.455, 0.478, max(f.x, f.y));
        vec3 c = vec3(0.55, 0.57, 0.60) * (0.82 + 0.25 * hash(id + 3.0));
        if (hash(id * 1.7 + 9.0) > 0.80) c = vec3(0.10, 0.11, 0.13);
        // Seen through gel or in a reflection, the panels blur into one pale wall.
        return mix(mix(c * (1.0 - 0.25 * bevel), vec3(0.015), gap), vec3(0.42, 0.44, 0.47), soft);
    }

    // Where a ray inside the box-shaped room meets a wall, and what it sees there.
    vec3 room(vec3 ro, vec3 rd, float soft, out float reach) {
        vec3 low = vec3(-7.4, 0.0, -4.2);
        vec3 high = vec3(7.4, 8.6, 13.0);
        vec3 t3 = max((low - ro) / rd, (high - ro) / rd);
        reach = min(t3.x, min(t3.y, t3.z));
        vec3 p = ro + rd * reach;
        vec3 c;
        if (reach == t3.y) {
            if (rd.y > 0.0) {
                // The ceiling is mostly two long lamps.
                float lamp = smoothstep(0.55, 0.5, abs(abs(p.x) - 3.0));
                return mix(vec3(0.05), vec3(3.2, 3.4, 3.6), lamp);
            }
            c = panels(p.xz + 0.4, soft) * 0.62;
        } else if (reach == t3.x) c = panels(p.zy, soft);
        else c = panels(p.xy + vec2(0.95, 0.0), soft);
        // Light falls from the lamps, and corners are darker.
        float fall = 0.30 + 0.75 * smoothstep(0.0, 8.0, p.y);
        float corner = smoothstep(0.0, 1.4, min(min(p.x - low.x, high.x - p.x) + float(reach == t3.x) * 9.0,
                                               min(p.z - low.z, 9.0) + float(reach == t3.z) * 9.0));
        c *= fall * (0.45 + 0.55 * corner) * (reach == t3.y ? 1.6 : 1.0);
        // Each pipe throws its own colour on the walls around it.
        vec3 a = p - vec3(-4.7, 5.6, -0.4), b = p - vec3(4.7, 5.6, -0.4);
        c += BLUE * 1.1 / (1.0 + dot(a, a) * 0.42) * (0.25 + c);
        c += ORANGE * 1.1 / (1.0 + dot(b, b) * 0.42) * (0.25 + c);
        return c;
    }

    // Ray against a box turned about z, for the chutes. Returns the distance or -1.
    float slab(vec3 ro, vec3 rd, vec3 mid, float turn, vec3 size, out vec3 n) {
        float s = sin(turn), k = cos(turn);
        mat2 m = mat2(k, -s, s, k);
        vec3 o = ro - mid;
        o.xy = m * o.xy;
        vec3 d = rd;
        d.xy = m * d.xy;
        vec3 a = -o / d, b = abs(size / d);
        vec3 near3 = a - b, far3 = a + b;
        float tn = max(near3.x, max(near3.y, near3.z)), tf = min(far3.x, min(far3.y, far3.z));
        if (tn > tf || tn < 0.0) return -1.0;
        n = -sign(d) * step(near3.yzx, near3.xyz) * step(near3.zxy, near3.xyz);
        n.xy = n.xy * m;
        return tn;
    }

    // Upright pipe hanging from the ceiling.
    float pipe(vec3 ro, vec3 rd, vec2 at, float r, float low, float high, out vec3 n) {
        vec2 o = ro.xz - at;
        float a = dot(rd.xz, rd.xz), b = dot(o, rd.xz), c = dot(o, o) - r * r;
        float h = b * b - a * c;
        if (h < 0.0) return -1.0;
        float t = (-b - sqrt(h)) / a;
        vec3 p = ro + rd * t;
        if (p.y < low || p.y > high) return -1.0;
        n = vec3((p.xz - at) / r, 0.0).xzy;
        return t;
    }

    // ---- the gel ----
    vec4 near_drops[18];
    int found = 0;

    // Add up the bumps at p. Each is (1 - d^2 / reach^2)^3: 1 in the middle, exactly 0 at the
    // reach and smooth all the way. blend collects how much of the total is orange.
    float total_at(vec3 p, out vec3 slope, out float blend) {
        float total = 0.0;
        slope = vec3(0.0);
        blend = 0.0;
        for (int i = 0; i < found; i++) {
            vec3 off = p - near_drops[i].xyz;
            float q = 1.0 - dot(off, off) / (REACH * REACH);
            if (q > 0.0) {
                float s = abs(near_drops[i].w);
                float bump = q * q * q * s;
                total += bump;
                slope -= q * q * s * off;
                blend += near_drops[i].w < 0.0 ? bump : 0.0;
            }
        }
        blend /= max(total, 1e-4);
        return total;
    }

    vec3 gel_colour(float blend) {
        // The pure mix of blue and orange is grey, so push the middle toward hot pink.
        vec3 c = mix(BLUE, ORANGE, smoothstep(0.08, 0.92, blend));
        return c + vec3(0.65, -0.12, 0.32) * 4.0 * blend * (1.0 - blend);
    }

    void main() {
        int n_drops = int(head.w);
        float thr = head.y;
        float a = view.x;
        vec3 ro = vec3(sin(a) * 10.4, view.y, cos(a) * 10.4);
        vec3 fwd = normalize(vec3(0.0, 2.75, 0.0) - ro);
        vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
        vec3 up = cross(right, fwd);
        vec2 s = (uv - 0.5) * vec2(1.6, -1.0);
        vec3 rd = normalize(fwd * 1.42 + right * s.x + up * s.y);

        float reach;
        vec3 col = room(ro, rd, 0.0, reach);
        vec3 p = ro + rd * reach;
        if (p.y < 0.01) {
            // The polished floor mirrors the wall. The gel above it blocks the lamps and tints it.
            float skip;
            vec3 up_ray = vec3(rd.x, -rd.y, rd.z);
            float fres = 0.10 + 0.9 * pow(1.0 + rd.y, 5.0);
            col += room(p + vec3(0.0, 0.02, 0.0), up_ray, 0.35, skip) * fres;
            float shade = 0.0;
            vec3 tint = vec3(0.0);
            for (int i = 0; i < n_drops; i++) {
                vec3 d = drops[i].xyz - p;
                float k = abs(drops[i].w) * max(d.y, 0.0) / pow(dot(d, d) + 0.25, 1.5);
                shade += k;
                tint += k * (drops[i].w < 0.0 ? ORANGE : BLUE);
            }
            col = col * exp(-shade * 0.16) + tint * 0.018;
        }

        // Steel pipes with a glowing collar, and the two chutes under them.
        vec3 n;
        for (int i = 0; i < 2; i++) {
            float side = i == 0 ? -1.0 : 1.0;
            vec3 hue = i == 0 ? BLUE : ORANGE;
            vec2 at = vec2(side * 4.7, 0.0);
            float t = pipe(ro, rd, at, 0.52, 5.75, 8.6, n);
            float cuff = pipe(ro, rd, at, 0.68, 5.55, 6.05, n);
            if (cuff > 0.0 && cuff < reach) {
                reach = cuff;
                float glow = smoothstep(0.10, 0.06, abs(ro.y + rd.y * cuff - 5.8));
                col = mix(vec3(0.10, 0.11, 0.13) * (0.6 + 0.8 * max(0.0, n.z + n.x * side)), hue * 2.8 + 0.25, glow);
            } else {
                t = pipe(ro, rd, at, 0.52, 5.75, 8.6, n);
                if (t > 0.0 && t < reach) {
                    reach = t;
                    float shine = pow(max(0.0, n.z * 0.7 - n.x * 0.7), 8.0);
                    col = vec3(0.20, 0.22, 0.25) * (0.35 + 0.8 * max(0.0, n.z)) + shine * 0.6;
                    col *= 1.0 - 0.5 * smoothstep(0.04, 0.0, abs(fract(ro.y + rd.y * t) - 0.5));
                }
            }
            // Each chute: a dark tray with a lit edge.
            vec3 mid = i == 0 ? vec3(-3.35, 3.95, 0.0) : vec3(3.35, 3.55, 0.0);
            float turn = side * 0.33;
            for (int k = 0; k < 3; k++) {
                vec3 size = k == 0 ? vec3(2.35, 0.09, 0.95) : vec3(2.35, 0.20, 0.06);
                vec3 at3 = mid + vec3(0.0, k == 0 ? 0.0 : 0.16, float(k == 1) * 1.0 - float(k == 2) * 1.0);
                float ts = slab(ro, rd, at3, turn, size, n);
                if (ts > 0.0 && ts < reach) {
                    reach = ts;
                    vec3 q = ro + rd * ts;
                    col = vec3(0.30, 0.33, 0.37) * (0.35 + 0.75 * max(0.0, n.y) + 0.25 * max(0.0, n.z));
                    if (k == 1 && n.z > 0.5) {
                        float along = abs(q.y - at3.y + tan(turn) * -(q.x - at3.x));
                        col = mix(col, hue * 2.2 + 0.12, smoothstep(0.07, 0.03, along));
                    }
                    if (k == 0 && n.y > 0.5) col += hue * 0.10;
                }
            }
        }

        // The far side of the glass bowl goes behind the gel.
        vec3 ob = ro - BOWL;
        float bb = dot(ob, rd), hb = bb * bb - dot(ob, ob) + BOWL_R * BOWL_R;
        float t_front = -1.0, t_back = -1.0;
        if (hb > 0.0) {
            t_front = -bb - sqrt(hb);
            t_back = -bb + sqrt(hb);
            vec3 q = ro + rd * t_back;
            if (q.y < RIM && t_back < reach) {
                vec3 m = (q - BOWL) / BOWL_R;
                col = col * 0.90 + vec3(0.35, 0.45, 0.5) * 0.35 * pow(1.0 - abs(dot(m, rd)), 3.0);
            }
        }

        // Most drops are nowhere near this ray. Keep the ones it passes through, and stop early
        // if even all their bumps together could not reach the threshold.
        float start = 1e4, stop = 0.0, most = 0.0;
        float ball = 1e4;
        vec4 ball_drop = vec4(0.0);
        for (int i = 0; i < n_drops; i++) {
            vec4 d = drops[i];
            vec3 off = d.xyz - ro;
            float mid = dot(off, rd);
            float d2 = dot(off, off) - mid * mid;
            float half2 = REACH * REACH - d2;
            if (half2 > 0.0 && found < 18) {
                near_drops[found++] = d;
                start = min(start, mid - sqrt(half2));
                stop = max(stop, mid + sqrt(half2));
                float q = half2 / (REACH * REACH);
                most += q * q * q * abs(d.w);
            }
            // The plain ball each drop would be on its own.
            float r = 0.36 * sqrt(abs(d.w));
            if (d2 < r * r && mid - sqrt(r * r - d2) < ball) {
                ball = mid - sqrt(r * r - d2);
                ball_drop = d;
            }
        }

        float hit = -1.0;
        float blend = 0.0;
        vec3 normal = vec3(0.0), slope;
        if (head.z > 0.5) {
            if (ball < reach) {
                hit = ball;
                normal = normalize(ro + rd * hit - ball_drop.xyz);
                blend = ball_drop.w < 0.0 ? 1.0 : 0.0;
            }
        } else if (most > thr) {
            // Walk the ray until the total crosses the threshold, then halve the last step to
            // close in on the exact spot.
            float pace = max(0.09, (stop - start) / 44.0);
            float t = start + pace * 0.5;
            for (int i = 0; i < 44; i++) {
                if (t > min(stop, reach)) break;
                if (total_at(ro + rd * t, slope, blend) > thr) { hit = t; break; }
                t += pace;
            }
            if (hit > 0.0) {
                float lo = hit - pace, hi = hit;
                for (int i = 0; i < 6; i++) {
                    float m = 0.5 * (lo + hi);
                    if (total_at(ro + rd * m, slope, blend) > thr) hi = m; else lo = m;
                }
                hit = hi;
                total_at(ro + rd * hit, slope, blend);
                // The total falls away fastest straight out of the surface.
                normal = normalize(-slope);
            }
        }

        if (hit > 0.0) {
            vec3 q = ro + rd * hit;
            vec3 base = gel_colour(blend);
            vec3 sun = normalize(vec3(-0.45, 0.85, 0.55));
            float facing = max(0.0, dot(normal, -rd));
            float fres = 0.04 + 0.96 * pow(1.0 - facing, 5.0);
            // Look through the gel: bent light, soaked in the gel's colour. Thin parts stay bright.
            float skip, unused;
            vec3 through = room(q, refract(rd, normal, 0.80), 0.85, skip);
            float thick = head.z > 0.5 ? 0.7 : total_at(q + rd * 0.45, slope, unused);
            vec3 body = base * (0.22 + 0.62 * max(0.0, dot(normal, sun)) + 0.25 * max(0.0, normal.y));
            vec3 clear = through * (base * 1.7 + 0.03);
            col = mix(clear, body, clamp(0.35 + 0.4 * thick, 0.0, 0.88));
            col += base * 0.55 * pow(1.0 - facing, 2.0);
            // A wet skin: the room's lamps mirrored in the surface.
            vec3 mirror = room(q, reflect(rd, normal), 0.8, skip);
            col += mirror * fres;
            col += vec3(1.0, 0.97, 0.92) * pow(max(0.0, dot(reflect(rd, normal), sun)), 90.0) * 1.8;
            reach = hit;
        }

        // The near side of the bowl, over everything inside it.
        if (hb > 0.0) {
            vec3 q = ro + rd * t_front;
            if (q.y < RIM && t_front < reach) {
                vec3 m = (q - BOWL) / BOWL_R;
                float skip;
                float edge = pow(1.0 - abs(dot(m, rd)), 3.0);
                col = col * (1.0 - 0.35 * edge) + room(q, reflect(rd, m), 0.5, skip) * (0.035 + 0.45 * edge);
                col += vec3(0.8, 0.95, 1.0) * edge * 0.10;
            }
        }
        float t_rim = (RIM - ro.y) / rd.y;
        if (t_rim > 0.0 && t_rim < reach + 0.3) {
            float width = abs(length((ro + rd * t_rim).xz) - sqrt(BOWL_R * BOWL_R - (RIM - BOWL.y) * (RIM - BOWL.y)));
            col += vec3(0.75, 0.9, 1.0) * 0.55 * smoothstep(0.09, 0.02, width);
        }

        // Expose, roll off the highlights, darken the corners.
        col *= 1.15 - 0.55 * dot(uv - 0.5, uv - 0.5) * 2.0;
        col = (col * (2.2 * col + 0.05)) / (col * (2.0 * col + 0.55) + 0.12);
        col = pow(clamp(col, 0.0, 1.0), vec3(1.0 / 1.9));
        color = vec4(col + (hash(gl_FragCoord.xy + 17.0) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { head: float4, view: float4, drops: float4[52] }

var effect = gfx::Pipeline { 0 };
var built = false;

// ---- the drops ----
const MAX: i64 = 52;
const STEP: f64 = 1.0 / 60.0;
const GRAVITY: f64 = 9.0;
const RADIUS: f64 = 0.30;      // how big a drop is for collisions
const LIFE: f64 = 5.2;         // seconds before a drop shrinks away
const PERIOD: f64 = 0.102;

struct Drop { p: float3, v: float3, born: f64, orange: bool }
let EMPTY = Drop { float3 { 0.0, 0.0, 0.0 }, float3 { 0.0, 0.0, 0.0 }, -100.0, false };
var gel: Drop[52] = [EMPTY; 52];
var made: i64 = 0;     // how many drops have ever been emitted
var tick: i64 = 0;     // how many steps have run

fn rnd(seed: f64) -> f64 {
    let v = sin(seed * 12.9898) * 43758.5453;
    return v - floor(v);
}

fn reset() {
    for i in MAX { gel[i] = EMPTY; }
    made = 0;
    tick = 0;
}

// The pipes take turns. Each lets out a glob, then pauses, so drops arrive in strings.
fn emit(now: f64) {
    while now >= made * PERIOD {
        let orange = floor(now / 1.3) % 2 == 1;
        let side = if orange { 1.0 } else { -1.0 };
        if now % 1.3 < 1.12 {
            gel[made % MAX] = Drop {
                float3 { (side * 4.7 + 0.14 * (rnd(made * 1.3) - 0.5)) as f32, 5.6, (0.5 * (rnd(made * 2.1) - 0.5)) as f32 },
                float3 { 0.0, -1.5, 0.0 }, now, orange,
            };
        }
        made = made + 1;
    }
}

// Keep a drop on top of a chute, sliding down it, and between its rails.
fn on_chute(d: Drop&, mx: f64, my: f64, turn: f64) {
    let c = cos(turn);
    let s = sin(turn);
    let ox = d.p.x - mx;
    let oy = d.p.y - my;
    let along = ox * c + oy * s;
    let above = oy * c - ox * s;
    if abs(along) < 2.4 && above < RADIUS + 0.09 && above > -0.35 {
        let lift = RADIUS + 0.09 - above;
        d.p.x -= (s * lift) as f32;
        d.p.y += (c * lift) as f32;
        let into = d.v.y * c - d.v.x * s;
        if into < 0 {
            d.v.x += (1.12 * into * s) as f32;
            d.v.y -= (1.12 * into * c) as f32;
        }
        d.p.z = clamp(d.p.z, -0.6, 0.6) as f32;
    }
}

// Keep a drop inside the bowl, and off the floor if it misses.
fn in_bowl(d: Drop&) {
    let oy = d.p.y - 1.95;
    let dist = sqrt(d.p.x * d.p.x + oy * oy + d.p.z * d.p.z);
    let room = 1.72 - RADIUS;
    if d.p.y < 2.25 && dist > room && dist < 2.2 {
        let nx = d.p.x / dist;
        let ny = oy / dist;
        let nz = d.p.z / dist;
        d.p -= float3 { nx as f32, ny as f32, nz as f32 } * ((dist - room) as f32);
        let out = d.v.x * nx + d.v.y * ny + d.v.z * nz;
        if out > 0 { d.v -= float3 { nx as f32, ny as f32, nz as f32 } * ((1.15 * out) as f32); }
        d.v = d.v * 0.985;
    }
    if d.p.y < RADIUS {
        d.p.y = RADIUS as f32;
        d.v = float3 { d.v.x * 0.94, d.v.y * -0.2, d.v.z * 0.94 };
    }
}

fn world_step() {
    let now = tick * STEP;
    emit(now);
    for i in MAX {
        if now - gel[i].born < LIFE {
            gel[i].v.y -= (GRAVITY * STEP) as f32;
            gel[i].p += gel[i].v * (STEP as f32);
            on_chute(gel[i], -3.35, 3.95, -0.33);
            on_chute(gel[i], 3.35, 3.55, 0.33);
            in_bowl(gel[i]);
        }
    }
    // Drops that touch push each other apart and share a little speed, so a pile spreads out
    // and settles instead of sitting on one point.
    for i in MAX {
        if now - gel[i].born >= LIFE { continue; }
        for j in i + 1..MAX {
            if now - gel[j].born >= LIFE { continue; }
            let off = gel[j].p - gel[i].p;
            let d2 = dot(off, off);
            let apart = (RADIUS * 1.75) as f32;
            if d2 < apart * apart && d2 > 0.00001 {
                let d = sqrt(d2);
                let push = off * ((apart - d) * 0.35 / d);
                gel[i].p -= push;
                gel[j].p += push;
                let mean = (gel[i].v + gel[j].v) * 0.5;
                gel[i].v = gel[i].v * 0.9 + mean * 0.1;
                gel[j].v = gel[j].v * 0.9 + mean * 0.1;
            }
        }
    }
    tick = tick + 1;
}

export "metaballs" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(GEL);
        built = true;
        reset();
    }
    // Follow the timeline: start over if it jumped back, and catch up if it ran ahead.
    // The first four seconds are skipped, so the bowl is never empty.
    let target = time + 4.0;
    if target < tick * STEP - 0.05 { reset(); }
    let behind = floor((target - tick * STEP) / STEP) as i64;
    let cap = if dt == 0 { 2400 } else { 300 };
    for n in min(behind, cap) { world_step(); }

    let turn = if hover { (px / 160 - 0.5) * 0.7 } else { 0.16 * sin(time * 0.35) };
    let height = if hover { 2.4 + 2.6 * py / 100 } else { 3.9 + 0.3 * sin(time * 0.27) };
    var pack = Numbers {
        float4 { time as f32, number_control("threshold", 0.5) as f32, if toggle("circles") { 1.0 } else { 0.0 }, 0.0 },
        float4 { turn as f32, height as f32, 0.0, 0.0 },
        [float4 { 0.0, 0.0, 0.0, 0.0 }; 52],
    };
    // Each drop grows in as it leaves the pipe and shrinks away at the end of its life.
    let now = tick * STEP;
    var count = 0;
    for d in gel {
        let age = now - d.born;
        if age < LIFE {
            let strength = min(age / 0.15 + 0.05, 1.0) * clamp((LIFE - age) / 0.7, 0.0, 1.0);
            pack.drops[count] = float4 { d.p.x, d.p.y, d.p.z, (if d.orange { -strength } else { strength }) as f32 };
            count = count + 1;
        }
    }
    pack.head.w = count as f32;
    fill_screen_smooth(effect, pack);
}
