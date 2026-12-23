namespace marching_squares_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Diggable terrain from a grid of numbers. Each grid point holds a density: 0 is air, 1 is rock,
// and 0.5 is the surface. Digging just lowers the numbers near the drill.
// To draw it, look at each square of four neighbouring points, see which of the four are rock
// (16 combinations), and draw the shape that fits.

let GX = 33;           // grid points across and down, 5 stage units apart
let GY = 21;
let SP = 5.0;
let LOOP = 16.0;       // the drill starts again every 16 seconds
let STEP = 1.0 / 30.0;
let BRUSH = 6.0;

var dens: f64[693] = [0.0; 693];
var sim = 0.0;
var ready = false;

// The shape of the current square: up to 8 points, in order round its edge.
var vx: f64[8] = [0.0; 8];
var vy: f64[8] = [0.0; 8];
var vedge: u8[8] = [0; 8];
var vn = 0;

fn surface(x: f64) -> f64 { 44.0 + 6.0 * sin(x * 0.05) + 4.0 * sin(x * 0.13 + 1.0) }

// A fresh hillside with two caves buried in it.
fn reset() {
    for gy in GY {
        for gx in GX {
            let x = gx * SP;
            let y = gy * SP;
            var d = clamp(0.5 + (y - surface(x)) / 5.0, 0.0, 1.0);
            d = min(d, clamp(0.5 + (hypot(x - 42.0, y - 76.0) - 8.0) / 5.0, 0.0, 1.0));
            d = min(d, clamp(0.5 + (hypot(x - 115.0, y - 70.0) - 10.0) / 5.0, 0.0, 1.0));
            dens[gy * GX + gx] = d;
        }
    }
    sim = 0.0;
}

// Digging: lower every number near the drill, most of all the ones closest to it.
fn dig(x: f64, y: f64, power: f64) {
    for gy in GY {
        for gx in GX {
            let d = hypot(gx * SP - x, gy * SP - y);
            if d < BRUSH {
                let i = gy * GX + gx;
                dens[i] = max(0.0, dens[i] - power * (1.0 - d / BRUSH));
            }
        }
    }
}

// Where the autopilot drill is at time t: a loop through the hill, from waypoint to waypoint.
let WX = [10.0, 30.0, 58.0, 88.0, 116.0, 146.0, 124.0, 92.0, 64.0, 34.0, 10.0];
let WY = [40.0, 62.0, 74.0, 64.0, 80.0, 62.0, 52.0, 56.0, 50.0, 56.0, 40.0];

fn drill_x(t: f64) -> f64 {
    let u = t / LOOP * 10.0;
    let k = min(floor(u) as i64, 9);
    let f = u - k;
    let s = f * f * (3.0 - 2.0 * f);
    return WX[k] + (WX[k + 1] - WX[k]) * (f * 0.5 + s * 0.5);
}

fn drill_y(t: f64) -> f64 {
    let u = t / LOOP * 10.0;
    let k = min(floor(u) as i64, 9);
    let f = u - k;
    let s = f * f * (3.0 - 2.0 * f);
    return WY[k] + (WY[k + 1] - WY[k]) * (f * 0.5 + s * 0.5);
}

// Where along an edge the surface crosses, between two grid values.
fn cross_at(a: f64, b: f64, interpolate: bool) -> f64 {
    if interpolate { return (0.5 - a) / (b - a); }
    return 0.5;
}

// Work out the shape of one square. Walk round its edge: a corner counts when it is rock,
// and an edge gets a point when its two corners disagree.
fn build_cell(cx: i64, cy: i64, interpolate: bool) -> i64 {
    let a = dens[cy * GX + cx];
    let b = dens[cy * GX + cx + 1];
    let c = dens[(cy + 1) * GX + cx + 1];
    let e = dens[(cy + 1) * GX + cx];
    let sa = a >= 0.5;
    let sb = b >= 0.5;
    let sc = c >= 0.5;
    let se = e >= 0.5;
    let x0 = cx * SP;
    let y0 = cy * SP;
    let x1 = x0 + SP;
    let y1 = y0 + SP;
    vn = 0;
    if sa { put(x0, y0, 0); }
    if sa != sb { put(x0 + SP * cross_at(a, b, interpolate), y0, 1); }
    if sb { put(x1, y0, 0); }
    if sb != sc { put(x1, y0 + SP * cross_at(b, c, interpolate), 1); }
    if sc { put(x1, y1, 0); }
    if sc != se { put(x1 - SP * cross_at(c, e, interpolate), y1, 1); }
    if se { put(x0, y1, 0); }
    if se != sa { put(x0, y1 - SP * cross_at(e, a, interpolate), 1); }
    // Which of the 16 combinations this is: one bit per rock corner.
    return (if sa { 1 } else { 0 }) + (if sb { 2 } else { 0 }) + (if sc { 4 } else { 0 }) + (if se { 8 } else { 0 });
}

fn put(x: f64, y: f64, edge: u8) {
    vx[vn] = x;
    vy[vn] = y;
    vedge[vn] = edge;
    vn = vn + 1;
}

// Fill the current shape (a convex polygon) as a fan of triangles, for the close-up. The square
// at (x0, y0) lands on (ox, oy), k times as large.
var gx_: f64[8] = [0.0; 8];
var gy_: f64[8] = [0.0; 8];

fn fill_shape(x0: f64, y0: f64, ox: f64, oy: f64, k: f64, color: const u8[:]) {
    if vn < 3 { return; }
    for i in vn {
        gx_[i] = ox + (vx[i] - x0) * k;
        gy_[i] = oy + (vy[i] - y0) * k;
    }
    for i in 1..(vn - 1) {
        quad(gx_[0], gy_[0], gx_[i], gy_[i], gx_[i + 1], gy_[i + 1], gx_[i + 1], gy_[i + 1], color);
        // Cover the hairline between this piece and the next.
        if i + 2 < vn { line_w(gx_[0], gy_[0], gx_[i + 1], gy_[i + 1], color, 0.5); }
    }
}

// ---- the picture ----
// The outline is flat, so the shader gives the rock a thickness: the hill is a slice of ground cut
// open at the front. A ray that enters through a tunnel walks on until it meets a side or the back.
let CAVE = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 head;           // time, mode, how far the drill has turned, the pointer is digging
        vec4 rig;            // the drill's place, and the way it points
        vec4 grains[174];    // the grid of numbers, four to a vec4
    };
    const float DEEP = 13.0;

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }
    float noise(vec2 p) {
        vec2 i = floor(p), f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + 1.0), u.x), u.y);
    }
    float grain(ivec2 g) {
        g = clamp(g, ivec2(0), ivec2(32, 20));
        int i = g.y * 33 + g.x;
        return grains[i / 4][i % 4];
    }
    float blend(vec2 p) {
        vec2 g = clamp(p / 5.0, vec2(0.0), vec2(31.999, 19.999));
        ivec2 i = ivec2(g);
        vec2 f = fract(g);
        return mix(mix(grain(i), grain(i + ivec2(1, 0)), f.x), mix(grain(i + ivec2(0, 1)), grain(i + ivec2(1, 1)), f.x), f.y);
    }
    // Is this spot rock? The same rule as build_cell: find the shape for the square, then ask
    // which side of its outline the spot is on.
    bool rock(vec2 p) {
        if (p.y > 99.9) return true;
        p.x = clamp(p.x, 0.01, 159.9);
        if (p.y < 0.01) return false;
        if (head.y < 0.5) return grain(ivec2(floor(p / 5.0 + 0.5))) >= 0.5;
        ivec2 i = ivec2(p / 5.0);
        vec2 f = p / 5.0 - vec2(i);
        float v[4];
        v[0] = grain(i); v[1] = grain(i + ivec2(1, 0)); v[2] = grain(i + ivec2(1, 1)); v[3] = grain(i + ivec2(0, 1));
        // Most squares are all rock or all air, and those need no outline.
        vec4 full = step(0.5, vec4(v[0], v[1], v[2], v[3]));
        float corners = full.x + full.y + full.z + full.w;
        if (corners < 0.5) return false;
        if (corners > 3.5) return true;
        vec2 at[4];
        at[0] = vec2(0.0); at[1] = vec2(1.0, 0.0); at[2] = vec2(1.0); at[3] = vec2(0.0, 1.0);
        vec2 first = vec2(-1.0), last = vec2(-1.0);
        bool started = false, inside = true;
        for (int k = 0; k < 4; k++) {
            int n = (k + 1) & 3;
            for (int part = 0; part < 2; part++) {
                vec2 q;
                if (part == 0) {
                    if (v[k] < 0.5) continue;
                    q = at[k];
                } else {
                    if ((v[k] >= 0.5) == (v[n] >= 0.5)) continue;
                    q = mix(at[k], at[n], head.y > 1.5 ? (0.5 - v[k]) / (v[n] - v[k]) : 0.5);
                }
                if (!started) { first = q; started = true; }
                else if ((q.x - last.x) * (f.y - last.y) - (q.y - last.y) * (f.x - last.x) < -1e-4) inside = false;
                last = q;
            }
        }
        if (!started) return false;
        if ((first.x - last.x) * (f.y - last.y) - (first.y - last.y) * (f.x - last.x) < -1e-4) inside = false;
        return inside;
    }

    float ground(float x) { return 44.0 + 6.0 * sin(x * 0.05) + 4.0 * sin(x * 0.13 + 1.0); }

    // Layers of soil and stone, with pebbles, fossils and gems set in them.
    vec3 strata(vec2 p) {
        float down = p.y - ground(p.x) + 3.0 * noise(p * 0.12) + 1.2 * noise(p * 0.5);
        vec3 c = mix(vec3(0.42, 0.21, 0.10), vec3(0.33, 0.15, 0.09), smoothstep(6.0, 8.0, down));
        c = mix(c, vec3(0.36, 0.13, 0.13), smoothstep(16.0, 17.2, down));
        c = mix(c, vec3(0.24, 0.10, 0.17), smoothstep(28.0, 29.2, down));
        c = mix(c, vec3(0.13, 0.08, 0.17), smoothstep(41.0, 42.5, down));
        c *= 0.78 + 0.32 * noise(p * 0.9) + 0.20 * noise(p * 3.1);
        vec2 cell = floor(p / 6.5), f = fract(p / 6.5) - 0.5;
        float h = hash(cell);
        vec2 off = f - 0.5 * (vec2(hash(cell + 3.0), hash(cell + 9.0)) - 0.5);
        float size = 0.10 + 0.13 * hash(cell + 5.0);
        float stone = length(off * vec2(1.0, 1.3) + 0.03 * (noise(p * 1.5) - 0.5)) - size;
        if (h > 0.45) c = mix(c, c * 1.5 + 0.03 * (1.0 - 5.0 * off.y), smoothstep(0.02, -0.02, stone));
        return c;
    }
    vec4 gems(vec2 p) {
        vec2 cell = floor(p / 9.0), f = fract(p / 9.0) - 0.5;
        if (hash(cell + 40.0) < 0.80 || p.y < ground(p.x) + 14.0) return vec4(0.0);
        vec2 q = f - 0.4 * (vec2(hash(cell + 1.0), hash(cell + 2.0)) - 0.5);
        float a = 0.0;
        vec3 hue = hash(cell + 7.0) < 0.33 ? vec3(0.1, 0.9, 1.0) : hash(cell + 7.0) < 0.66 ? vec3(1.0, 0.25, 0.65) : vec3(1.0, 0.75, 0.15);
        float shade = 1.0;
        for (int i = 0; i < 3; i++) {
            float t = -0.6 + 0.6 * float(i);
            vec2 r = mat2(cos(t), sin(t), -sin(t), cos(t)) * (q - vec2(0.0, 0.10));
            r.y += 0.10;
            float d = max(abs(r.x) * 1.0 + max(0.0, -r.y - 0.08) * 0.7, abs(r.y) * 0.36) - 0.055;
            if (d < 0.0) { a = 1.0; shade = r.x > 0.0 ? 0.65 : 1.25; }
        }
        return vec4(hue * shade, a);
    }

    // The digging machine: cab, glass, tracks and a spiral cone. x points the way it drills.
    vec2 machine(vec3 p) {
        vec3 q = p - vec3(-1.4, 0.2, 0.0);
        float cab = length(max(abs(q) - vec3(1.9, 1.3, 1.2), 0.0)) - 0.9;
        vec2 hit = vec2(cab, 1.0);
        float glass = length((q - vec3(0.5, -1.6, 0.0)) / vec3(1.5, 1.25, 1.5)) - 1.0;
        if (glass * 1.2 < hit.x) hit = vec2(glass * 1.2, 2.0);
        vec3 t = vec3(q.x - clamp(q.x, -1.7, 1.7), q.y - 2.2, abs(q.z) - 1.7);
        float track = max(length(t.xy) - 0.95, abs(t.z) - 0.55);
        if (track < hit.x) hit = vec2(track, 3.0);
        float along = p.x - 1.4;
        float turn = atan(p.y - 0.2, p.z);
        float wide = 2.5 * (1.0 - along / 5.2) + 0.28 * sin(turn * 2.0 - along * 4.0 + head.z);
        float cone = max((length(vec2(p.y - 0.2, p.z)) - wide) * 0.72, max(-along, along - 5.2));
        if (cone < hit.x) hit = vec2(cone, 4.0);
        float pipe = max(length(q.xz - vec2(-1.8, 0.8)) - 0.35, max(-3.6 - q.y, q.y));
        if (pipe < hit.x) hit = vec2(pipe, 5.0);
        return hit;
    }

    vec3 sky(vec2 p) {
        vec3 c = mix(vec3(0.10, 0.36, 0.72), vec3(0.95, 0.74, 0.55), pow(clamp(p.y / 52.0, 0.0, 1.0), 1.4));
        float sun = length(p - vec2(112.0, 17.0));
        c += vec3(1.0, 0.75, 0.35) * (smoothstep(6.0, 5.4, sun) * 1.1 + 0.38 * exp(-sun * 0.06));
        float far = 36.0 - 9.0 * noise(vec2(p.x * 0.045, 3.0)) - 3.0 * noise(vec2(p.x * 0.17, 8.0));
        c = mix(c, vec3(0.45, 0.42, 0.62), 0.85 * smoothstep(-0.3, 0.3, p.y - far));
        float near = 43.0 - 8.0 * noise(vec2(p.x * 0.07 + 20.0, 5.0)) - 2.0 * noise(vec2(p.x * 0.3, 1.0));
        c = mix(c, vec3(0.24, 0.38, 0.42), 0.9 * smoothstep(-0.3, 0.3, p.y - near));
        float puff = noise(vec2(p.x * 0.05 + head.x * 0.03, p.y * 0.16)) * 0.7 + noise(vec2(p.x * 0.14 + head.x * 0.04, p.y * 0.4)) * 0.3;
        return mix(c, vec3(1.0, 0.95, 0.92), 0.8 * smoothstep(0.56, 0.72, puff) * smoothstep(34.0, 8.0, p.y));
    }

    void main() {
        vec2 p = uv * vec2(160.0, 100.0);
        // The eye floats in front of the middle and a little above it, so tunnels show their floors.
        vec3 eye = vec3(80.0 + 14.0 * sin(head.x * 0.25), 30.0, 210.0);
        vec3 ray = normalize(vec3(p, 0.0) - eye);
        float across = 1.0 / -ray.z;
        vec3 c;
        vec2 lamp = rig.xy + rig.zw * 4.0;
        bool front = rock(p);
        float depth = 0.0;
        vec2 hit = p, n = vec2(0.0);
        if (!front) {
            // Walk in until the outline is crossed, then halve the last step to land on it.
            depth = DEEP;
            for (int i = 1; i <= 13; i++) {
                float d = DEEP * float(i) / 13.0;
                if (rock(p + ray.xy * across * d)) {
                    float lo = d - DEEP / 13.0, hi = d;
                    for (int k = 0; k < 7; k++) {
                        float m = 0.5 * (lo + hi);
                        if (rock(p + ray.xy * across * m)) hi = m; else lo = m;
                    }
                    depth = hi;
                    break;
                }
            }
            hit = p + ray.xy * across * depth;
        }
        // Which way the outline faces here. Blocks and midpoints face in steps, so feel around.
        for (int i = 0; i < 10 && !front; i++) {
            float a = 0.6283 * float(i);
            vec2 s = vec2(cos(a), sin(a));
            if (!rock(hit + s * 0.9)) n += s;
        }
        float bare = length(n);
        n = bare > 0.01 ? n / bare : vec2(0.0);
        float under = hit.y - ground(hit.x);
        vec2 to = lamp - hit;
        float beam = 1.0 / (1.0 + dot(to, to) * 0.012);
        float sunlit = exp(-max(0.0, under + 1.0) * 0.13);
        vec3 glow = vec3(1.0, 0.66, 0.30);
        if (front) {
            // The cut face: evenly lit, with a bright lip where it meets a tunnel or the sky.
            c = strata(p) * (1.02 - 0.0045 * max(0.0, under)) * 1.7;
            vec4 g = gems(p);
            c = mix(c, g.rgb * (0.65 + 0.35 * sin(head.x * 3.0 + p.x)), g.a);
            float lip = 0.0;
            for (int i = 0; i < 8; i++) {
                float a = 0.7854 * float(i);
                if (!rock(p + 0.75 * vec2(cos(a), sin(a)))) lip += 0.125;
            }
            float blade = 1.6 + 1.5 * noise(vec2(p.x * 1.7, 2.0));
            bool turf = false;
            for (int i = 1; i <= 4; i++) if (!rock(p - vec2(0.0, blade * float(i) * 0.25))) turf = true;
            if (turf && under < 5.0 + 3.0 * noise(vec2(p.x * 0.3, 1.0))) c = mix(vec3(0.16, 0.52, 0.12), vec3(0.48, 0.80, 0.18), lip * 1.6 + 0.4 * noise(p * vec2(4.0, 1.0)));
            else c += vec3(0.34, 0.20, 0.13) * smoothstep(0.0, 0.5, lip);
            c += glow * 0.10 * beam;
        } else if (depth < DEEP - 0.01) {
            // A side of the tunnel, or the top of the hill.
            vec2 skin = vec2(dot(hit, vec2(-n.y, n.x)), depth);
            c = strata(hit) * (0.75 + 0.5 * noise(skin * vec2(0.9, 0.9)));
            bool lawn = under < 5.0 && n.y < -0.35;
            if (lawn) c = mix(vec3(0.20, 0.55, 0.13), vec3(0.45, 0.76, 0.20), noise(skin * 1.6)) * (0.75 + 0.35 * noise(skin * vec2(5.0, 2.0)));
            float day = 0.25 + 1.1 * max(0.0, dot(n, normalize(vec2(0.35, -1.0))));
            c *= day * (0.12 + 1.3 * sunlit) + 0.13 + glow * 3.4 * beam * (0.25 + 0.75 * max(0.0, dot(n, normalize(to))));
            c *= 1.0 - 0.45 * depth / DEEP;
        } else if (hit.y > ground(hit.x) + 1.5) {
            // The back of the tunnel.
            c = strata(hit + 31.0) * 0.55;
            vec4 g = gems(hit + 27.0);
            c = mix(c, g.rgb * 0.5, g.a);
            float close = 0.0;
            for (int i = 0; i < 8; i++) {
                float a = 0.7854 * float(i);
                if (rock(hit + 2.6 * vec2(cos(a), sin(a)))) close += 0.125;
            }
            c *= (0.16 + 0.7 * sunlit + glow * 3.2 * beam) * (1.0 - 0.6 * close);
        } else {
            c = sky(p);
            // The same hill goes on behind.
            float back = ground(hit.x) + 1.5;
            c = mix(c, vec3(0.25, 0.48, 0.17), smoothstep(-0.2, 0.2, hit.y - back + 1.6 + 0.8 * noise(hit * vec2(1.4, 0.2))));
        }

        // The machine sits halfway into the slice.
        vec2 way = rig.zw;
        float flip = way.x < 0.0 ? -1.0 : 1.0;
        vec3 from = vec3(p - rig.xy, 5.5) + ray * -4.0;
        float t = 0.0;
        vec2 got = vec2(9.0, 0.0);
        if (length(p - rig.xy) < 11.0) {
            for (int i = 0; i < 48; i++) {
                vec3 q = from + ray * t;
                q = vec3(dot(q.xy, way), dot(q.xy, vec2(-way.y, way.x)) * flip, q.z);
                got = machine(q);
                if (got.x < 0.02 || t > 18.0) break;
                t += got.x * 0.85;
            }
            // Rock in front of it hides it, except the part that has just been cut open.
            if (got.x < 0.05) {
                vec3 w = from + ray * t;
                vec3 q = vec3(dot(w.xy, way), dot(w.xy, vec2(-way.y, way.x)) * flip, w.z);
                vec2 e = vec2(0.03, 0.0);
                vec3 m = normalize(vec3(machine(q + e.xyy).x - machine(q - e.xyy).x, machine(q + e.yxy).x - machine(q - e.yxy).x, machine(q + e.yyx).x - machine(q - e.yyx).x));
                vec3 world = vec3(way * m.x + vec2(-way.y, way.x) * flip * m.y, m.z);
                vec3 paint = got.y < 1.5 ? vec3(1.0, 0.56, 0.05) : got.y < 2.5 ? vec3(0.10, 0.32, 0.42) : got.y < 3.5 ? vec3(0.09, 0.09, 0.12) : got.y < 4.5 ? vec3(0.62, 0.66, 0.74) : vec3(0.30, 0.30, 0.34);
                if (got.y < 1.5 && abs(q.y - 0.9) < 0.35) paint = fract((q.x + q.y) * 0.8) > 0.5 ? vec3(0.08) : vec3(1.0, 0.75, 0.10);
                if (got.y > 2.5 && got.y < 3.5) paint *= 0.7 + 1.6 * step(0.5, fract(q.x * 1.4 - head.z * 0.15));
                float lit = 0.35 + 0.75 * max(0.0, dot(world, normalize(vec3(0.3, -0.8, 0.6))));
                vec3 half_way = normalize(vec3(0.3, -0.8, 0.6) - ray);
                c = paint * lit * 1.25 + vec3(1.0, 0.9, 0.75) * pow(max(0.0, dot(world, half_way)), 34.0) * (got.y > 1.5 && got.y < 2.5 ? 1.2 : 0.55);
                if (got.y < 2.5 && got.y > 1.5) c += vec3(0.25, 0.6, 0.7) * pow(1.0 - max(0.0, -dot(world, ray)), 2.0);
            }
        }
        // Chips fly from the tip.
        for (int i = 0; i < 9; i++) {
            float age = fract(head.x * 1.9 + float(i) * 0.111);
            vec2 v = vec2(hash(vec2(float(i), floor(head.x * 1.9 + float(i) * 0.111))) - 0.5, -0.9 * hash(vec2(float(i) + 9.0, 1.0)));
            vec2 q = p - rig.xy - way * 5.5 - v * age * 20.0 + way * age * 5.0 - vec2(0.0, 16.0 * age * age);
            c = mix(c, vec3(0.95, 0.60, 0.28), smoothstep(0.65, 0.35, max(abs(q.x), abs(q.y)) / (1.0 - 0.6 * age)));
        }
        float halo = length(p - lamp);
        c += glow * 0.16 * exp(-halo * 0.20) * step(ground(rig.x), rig.y);
        c *= 1.10 - 0.5 * dot(uv - 0.5, uv - 0.5);
        c = pow(clamp(c * 1.08 / (0.92 + 0.30 * c), 0.0, 1.0), vec3(0.76));
        color = vec4(c, 1.0);
    }
    """);

struct Numbers { head: float4, rig: float4, grains: float4[174] }
var effect = gfx::Pipeline { 0 };
var built = false;
// Where the pointer was, so the machine can face the way it is dragged.
var old_x = 0.0;
var old_y = 0.0;
var aim = 0.0;

export "marching-squares" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let mode = clamp(number_control("mode", 2) as i64, 0, 2);
    let samples = toggle("samples");

    // The terrain is a function of time: replay the drill from the start of the loop.
    let target = time % LOOP;
    if !ready || target < sim - 0.0001 {
        reset();
        ready = true;
    }
    var steps = 0;
    while sim + STEP <= target && steps < 600 {
        sim = sim + STEP;
        dig(drill_x(sim), drill_y(sim), 0.4);
        steps = steps + 1;
    }
    if steps == 600 { sim = target; }
    // The pointer digs too, while it is over the picture.
    if hover { dig(px, py, 0.4 * clamp(dt * 30.0, 0.0, 2.0)); }

    let dx = if hover { px } else { drill_x(target) };
    let dy = if hover { py } else { drill_y(target) };
    if hover {
        if hypot(dx - old_x, dy - old_y) > 0.4 {
            aim = atan2(dy - old_y, dx - old_x);
            old_x = dx;
            old_y = dy;
        }
    } else {
        let next = min(target + 0.05, LOOP - 0.001);
        let last = max(next - 0.1, 0.0);
        aim = atan2(drill_y(next) - drill_y(last), drill_x(next) - drill_x(last));
        old_x = dx;
        old_y = dy;
    }
    if gpu_ready() {
        if !built { effect = screen_shader(CAVE); built = true; }
        var pack = Numbers {
            float4 { time as f32, mode as f32, (time * 14) as f32, 0.0 },
            float4 { dx as f32, dy as f32, cos(aim) as f32, sin(aim) as f32 },
            [float4 { 0.0, 0.0, 0.0, 0.0 }; 174],
        };
        for i in 173 {
            pack.grains[i] = float4 { dens[i * 4] as f32, dens[i * 4 + 1] as f32, dens[i * 4 + 2] as f32, dens[i * 4 + 3] as f32 };
        }
        pack.grains[173].x = dens[692] as f32;
        fill_screen_smooth(effect, pack);
    }

    // The grid numbers: a dot for each point, bright where the rock is.
    if samples {
        for gy in GY {
            for gx in GX {
                let d = dens[gy * GX + gx];
                let r = 0.35 + 0.75 * d;
                ell(gx * SP, gy * SP, r + 0.25, r + 0.25, "#1a1030");
                ell(gx * SP, gy * SP, r, r, if d >= 0.5 { "#ffffff" } else { "#57c8ff" });
            }
        }
    }

    // A close-up of the square under the drill: which corners are rock, and the shape it gets.
    // The close-up shows the mixed square nearest the drill (or the one under it, if none is mixed).
    var cx = clamp(floor(dx / SP), 0.0, GX - 2.0) as i64;
    var cy = clamp(floor(dy / SP), 0.0, GY - 2.0) as i64;
    var near = 9999.0;
    for qy in (GY - 1) {
        for qx in (GX - 1) {
            let mid = hypot(qx * SP + SP / 2 - dx, qy * SP + SP / 2 - dy);
            if mid > BRUSH + 3 || mid >= near { continue; }
            let m = build_cell(qx, qy, true);
            if m != 0 && m != 15 { near = mid; cx = qx; cy = qy; }
        }
    }
    // Mark that square in the picture.
    box(cx * SP, cy * SP, SP, SP, "#ffffff");
    let k = 4.0;
    let bx = 132.0;
    let by = 13.0;
    opacity(0.90);
    round_rect(bx - 5, 4, 4 * SP + 10, 39, 2.4, "#1a1230");
    opacity(1);
    rect(bx, by, 4 * SP, 4 * SP, "#3a2c5c");
    let case = build_cell(cx, cy, mode == 2);
    if mode > 0 {
        fill_shape(cx * SP, cy * SP, bx, by, k, "#c0763f");
        for i in vn {
            let j = (i + 1) % vn;
            if vedge[i] == 1 && vedge[j] == 1 { line_w(bx + (vx[i] - cx * SP) * k, by + (vy[i] - cy * SP) * k, bx + (vx[j] - cx * SP) * k, by + (vy[j] - cy * SP) * k, "#8dff6a", 0.9); }
        }
    }
    for q in 4 {
        let ex = (q == 1 || q == 2);
        let ey = (q >= 2);
        let gx = cx + (if ex { 1 } else { 0 });
        let gy = cy + (if ey { 1 } else { 0 });
        let d = dens[gy * GX + gx];
        let sx = bx + (if ex { 20.0 } else { 0.0 });
        let sy = by + (if ey { 20.0 } else { 0.0 });
        // In block mode every corner fills its own quarter of the square.
        if mode == 0 && d >= 0.5 { rect(if ex { bx + 10 } else { bx }, if ey { by + 10 } else { by }, 10, 10, "#c0763f"); }
        ell(sx, sy, 2.2, 2.2, "#1a1230");
        ell(sx, sy, 1.7, 1.7, if d >= 0.5 { "#ffffff" } else { "#57c8ff" });
    }
    label("this square", bx + 10, 6.4, "#c7bbec", 3.0, 1);
    label("case", bx, 37, "#c7bbec", 3.6);
    label_number(case, 0, bx + 20, 36.6, "#ffffff", 4.4, 2);

    let name = if mode == 0 { "BLOCKS" } else if mode == 1 { "16 SHAPES" } else { "INTERPOLATED" };
    opacity(0.90);
    round_rect(4, 4, if mode == 2 { 40.0 } else { 32.0 }, 9, 2.4, "#1a1230");
    opacity(1);
    label(name, 7.4, 6.6, if mode == 2 { "#8dff6a" } else { "#ffd35c" }, 4.0);
}
