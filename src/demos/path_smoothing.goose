namespace path_smoothing_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

let COLS = 32;
let ROWS = 20;
let CELL = 5.0;
let SPEED = 36.0;
let LOOP = 90.0;
let PAUSE = 0.7;     // how long the units rest at each stop

// Walls as blocks of cells: x, y, width, height.
let BLOCKS = [[9, 7, 3, 4], [22, 6, 4, 3], [15, 2, 2, 5], [6, 13, 5, 2], [21, 14, 3, 3], [26, 10, 3, 4]];
// The stops the two units travel between.
let STOPS = [[3, 3], [18, 17], [29, 4], [10, 12]];

struct World {
    leg: i64 = 0, rest: f64 = 0,
    rx: f64[200] = [0.0; 200], ry: f64[200] = [0.0; 200], rn: i64 = 0, rlen: f64 = 0,
    sx: f64[200] = [0.0; 200], sy: f64[200] = [0.0; 200], sn: i64 = 0, slen: f64 = 0,
    a: f64 = 0, b: f64 = 0,    // distance walked along the grid path and along the smoothed path
    smooth: bool = true,
}
var w = World {};

fn blocked(cx: i64, cy: i64) -> bool {
    if cx < 0 || cy < 0 || cx >= COLS || cy >= ROWS { return true; }
    for k in BLOCKS {
        if cx >= k[0] && cx < k[0] + k[2] && cy >= k[1] && cy < k[1] + k[3] { return true; }
    }
    return false;
}
fn wall_at(x: f64, y: f64) -> bool { return blocked(floor(x / CELL) as i64, floor(y / CELL) as i64); }

// A* over the grid, four neighbours. The straight-line distance as a guess keeps the route near
// the direct line, and moving only along the axes turns that line into stairs.
fn find_path(sx: i64, sy: i64, gx: i64, gy: i64) {
    var g = [999999.0; 640];
    var from = [-1; 640];
    var open = [false; 640];
    var done = [false; 640];
    let start = sy * COLS + sx;
    let goal = gy * COLS + gx;
    g[start] = 0;
    open[start] = true;
    for round in 640 {
        var best = -1;
        var best_f = 999999.0;
        for c in 640 {
            if !open[c] { continue; }
            let dx = (c % COLS - gx) as f64;
            let dy = (c / COLS - gy) as f64;
            // Among equal guesses, prefer cells close to the straight line from start to goal.
            let off = abs(dx * (sy - gy) - dy * (sx - gx));
            let f = g[c] + hypot(dx, dy) + 0.001 * off;
            if f < best_f { best_f = f; best = c; }
        }
        if best < 0 || best == goal { break; }
        open[best] = false;
        done[best] = true;
        for k in 4 {
            let nx = best % COLS + (if k == 0 { 1 } else if k == 1 { -1 } else { 0 });
            let ny = best / COLS + (if k == 2 { 1 } else if k == 3 { -1 } else { 0 });
            if blocked(nx, ny) { continue; }
            let n = ny * COLS + nx;
            if done[n] || g[best] + 1 >= g[n] { continue; }
            g[n] = g[best] + 1;
            from[n] = best;
            open[n] = true;
        }
    }
    // Walk back from the goal, then store it start first.
    var count = 0;
    var c = goal;
    while c >= 0 && count < 200 {
        w.rx[count] = (c % COLS + 0.5) * CELL;
        w.ry[count] = (c / COLS + 0.5) * CELL;
        count += 1;
        c = from[c];
    }
    for i in count / 2 {
        let j = count - 1 - i;
        let x = w.rx[i];
        let y = w.ry[i];
        w.rx[i] = w.rx[j];
        w.ry[i] = w.ry[j];
        w.rx[j] = x;
        w.ry[j] = y;
    }
    w.rn = count;
}

// Can a unit about 3 units wide walk straight from one point to the other?
fn clear_line(ax: f64, ay: f64, bx: f64, by: f64) -> bool {
    let d = hypot(bx - ax, by - ay);
    if d < 0.01 { return true; }
    let nx = -(by - ay) / d * 1.5;
    let ny = (bx - ax) / d * 1.5;
    let n = floor(d / 1.0) as i64 + 1;
    for i in n + 1 {
        let f = (i as f64) / (n as f64);
        let x = ax + (bx - ax) * f;
        let y = ay + (by - ay) * f;
        if wall_at(x, y) || wall_at(x + nx, y + ny) || wall_at(x - nx, y - ny) { return false; }
    }
    return true;
}

// String pulling: from where you stand, skip ahead to the furthest waypoint you can see.
fn smooth_path() {
    var anchor = 0;
    w.sx[0] = w.rx[0];
    w.sy[0] = w.ry[0];
    var count = 1;
    while anchor < w.rn - 1 {
        var next = anchor + 1;
        var i = w.rn - 1;
        while i > anchor + 1 {
            if clear_line(w.rx[anchor], w.ry[anchor], w.rx[i], w.ry[i]) { next = i; break; }
            i -= 1;
        }
        w.sx[count] = w.rx[next];
        w.sy[count] = w.ry[next];
        count += 1;
        anchor = next;
    }
    w.sn = count;
}

fn length_of(xs: const f64[:], ys: const f64[:], n: i64) -> f64 {
    var total = 0.0;
    for i in n - 1 { total += hypot(xs[i + 1] - xs[i], ys[i + 1] - ys[i]); }
    return total;
}

// Where you are after walking `d` units along a path.
fn along(xs: const f64[:], ys: const f64[:], n: i64, d: f64) -> f64[2] {
    var left = d;
    for i in n - 1 {
        let len = hypot(xs[i + 1] - xs[i], ys[i + 1] - ys[i]);
        if left <= len {
            let f = if len > 0 { left / len } else { 0.0 };
            return [xs[i] + (xs[i + 1] - xs[i]) * f, ys[i] + (ys[i + 1] - ys[i]) * f];
        }
        left -= len;
    }
    return [xs[n - 1], ys[n - 1]];
}

fn start_leg() {
    let from = STOPS[w.leg % 4];
    let to = STOPS[(w.leg + 1) % 4];
    find_path(from[0], from[1], to[0], to[1]);
    smooth_path();
    w.rlen = length_of(w.rx[..], w.ry[..], w.rn);
    w.slen = length_of(w.sx[..], w.sy[..], w.sn);
    w.a = 0;
    w.b = 0;
    w.rest = 0;
}

fn step() {
    // The smoothed walker follows the stairs when smoothing is off.
    let stairs = !w.smooth;
    if w.a < w.rlen { w.a += SPEED * STEP; }
    if w.b < (if stairs { w.rlen } else { w.slen }) { w.b += SPEED * STEP; }
    let slow = if stairs { w.rlen } else { w.slen };
    if w.a >= w.rlen && w.b >= slow {
        w.rest += STEP;
        if w.rest > PAUSE {
            w.leg += 1;
            start_leg();
        }
    }
}

// ---- the picture ----
let YARD = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;         // seconds, pieces of the grid path, pieces of the smoothed path, robots
        vec4 u_goal;         // x, z of the flag
        vec4 u_robot[2];     // x, z, heading, hop. First the one on the stairs
        vec4 u_block[6];     // x, z of the middle, and half the size, of each stack of containers
        vec4 u_stairs[48];   // the grid path, piece by piece: from x, z to x, z
        vec4 u_string[12];   // the smoothed path
    };
    const vec3 EYE = vec3(0.0, 13.5, -5.5);
    const vec3 SUN = vec3(-0.60, 0.52, 0.44);
    """, sculpt::TOOLS, """
    vec3 at_box = vec3(0.0);
    vec3 half_box = vec3(1.0);
    float which = 0.0;
    // 1 ground, 2 container, 3 its frame, 4 pole, 5 flag, 6 lamp, 7 barrier. Robots: 20 and 30, +0 shell, +1 wheel, +2 face, +3 light, +4 parcel, +5 tape.
    void robot(inout vec2 hit, vec3 p, float walked, float kind) {
        float d = length(p - vec3(0.0, 0.32, 0.0)) - 0.62;
        if (d > 0.3) { near(hit, d, kind); return; }
        vec3 m = vec3(p.x, p.y, abs(p.z));
        for (int i = 0; i < 3; i++) near(hit, can((m - vec3(-0.21 + 0.21 * float(i), 0.09, 0.20)).xzy, 0.09, 0.045, 0.02), kind + 1.0);
        near(hit, box(p - vec3(0.0, 0.25, 0.0), vec3(0.32, 0.12, 0.19), 0.07), kind);
        near(hit, box(p - vec3(0.21, 0.40, 0.0), vec3(0.11, 0.12, 0.16), 0.06), kind);
        near(hit, box(p - vec3(0.30, 0.41, 0.0), vec3(0.035, 0.075, 0.12), 0.03), kind + 2.0);
        near(hit, min(length(m - vec3(0.335, 0.42, 0.055)) - 0.022, length(p - vec3(0.15, 0.76, 0.0)) - 0.035), kind + 3.0);
        near(hit, limb(p, vec3(0.15, 0.5, 0.0), vec3(0.15, 0.74, 0.0), 0.012, 0.01), kind + 1.0);
        near(hit, box(p - vec3(-0.12, 0.48, 0.0), vec3(0.17, 0.12, 0.15), 0.015), kind + 4.0);
        near(hit, box(p - vec3(-0.12, 0.48, 0.0), vec3(0.03, 0.124, 0.154), 0.01), kind + 5.0);
    }
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y - 0.012 * vnoise(p.xz * 2.0), 1.0);
        for (int i = 0; i < 6; i++) {
            vec3 q = p - vec3(u_block[i].x, 0.0, u_block[i].y);
            vec2 half_size = u_block[i].zw;
            float d = box(q - vec3(0.0, 0.5, 0.0), vec3(half_size.x, 0.56, half_size.y), 0.0);
            if (d > 0.3) { near(hit, d, 2.0); continue; }
            // One container to a row of cells, one or two high.
            bool wide = half_size.x >= half_size.y;
            if (!wide) { q = vec3(q.z, q.y, -q.x); half_size = half_size.yx; }
            float rows = floor(half_size.y * 4.0 + 0.5), row = clamp(floor((q.z + half_size.y) / 0.5), 0.0, rows - 1.0);
            for (int k = -1; k < 2; k++) {
                float r = row + float(k);
                if (r < 0.0 || r > rows - 0.5) continue;
                float high = mod(float(i) + r, 2.0) > 0.5 ? 2.0 : 1.0;
                for (float l = 0.0; l < high; l += 1.0) {
                    vec3 b = q - vec3(0.0, 0.25 + 0.5 * l, (r + 0.5) * 0.5 - half_size.y), h = vec3(half_size.x - 0.02, 0.24, 0.235);
                    float ribs = 0.014 * smoothstep(-0.3, 0.3, sin(b.x * 38.0));
                    float e = box(b, h - vec3(0.02) + vec3(0.0, ribs * 0.6, ribs), 0.01);
                    if (e < hit.x) { hit = vec2(e, 2.0); at_box = b; half_box = h; which = float(i) + r * 2.0 + l * 3.0; }
                    vec3 f = abs(b) - h + 0.018;
                    float bars = min(min(max(abs(f.x) , abs(f.y)), max(abs(f.y), abs(f.z))), max(abs(f.x), abs(f.z))) - 0.022;
                    near(hit, max(bars, box(b, h + 0.012, 0.0)), 3.0);
                }
            }
        }
        // Striped barriers along the top and bottom, and floodlights at the corners.
        vec3 q = vec3(mod(p.x, 1.1) - 0.55, p.y - 0.13, abs(p.z) - 5.12);
        near(hit, box(q, vec3(0.36, 0.14, 0.10), 0.04), 7.0);
        q = vec3(abs(p.x) - 7.7, p.y, abs(p.z) - 4.7);
        near(hit, limb(q, vec3(0.0), vec3(0.0, 1.9, 0.0), 0.05, 0.035), 4.0);
        near(hit, box(q - vec3(-0.12, 1.92, -0.10), vec3(0.17, 0.05, 0.12), 0.03), 6.0);
        // The flag at the next stop.
        q = p - vec3(u_goal.x + 0.24, 0.0, u_goal.y + 0.24);
        if (length(q.xz) < 1.0) {
            near(hit, limb(q, vec3(0.0), vec3(0.0, 1.45, 0.0), 0.025, 0.018), 4.0);
            vec3 f = q - vec3(0.29, 1.22, 0.0);
            f.z += 0.06 * sin(f.x * 8.0 - u_time.x * 7.0) * smoothstep(-0.28, 0.1, f.x);
            near(hit, box(f, vec3(0.28, 0.19, 0.014), 0.01) * 0.7, 5.0);
        } else near(hit, length(q.xz) - 0.75, 4.0);
        for (int i = 0; i < 2; i++) {
            if (float(i) >= u_time.w) break;
            q = p - vec3(u_robot[i].x, u_robot[i].w, u_robot[i].y);
            q.xz = turn(u_robot[i].z) * q.xz;
            robot(hit, q, 0.0, i == 0 ? 20.0 : 30.0);
        }
        return hit;
    }
    """, sculpt::RAYS, """
    float away(vec2 p, vec4 l) { vec2 a = p - l.xy, b = l.zw - l.xy; return length(a - b * clamp(dot(a, b) / max(dot(b, b), 1e-5), 0.0, 1.0)); }
    vec3 lamp(int i) { return vec3(i % 2 == 0 ? -7.6 : 7.6, 1.85, i < 2 ? 4.6 : -4.6); }
    void main() {
        vec2 s = uv * vec2(160.0, 100.0);
        vec3 o = EYE, d = normalize(vec3((s.x - 80.0) * 0.1, 0.0, (50.0 - s.y) * 0.1) - EYE);
        vec2 hit = march(o, d, 10.0, 24.0, 100);
        vec3 p = o + d * hit.x;
        scene(p);
        vec3 b = at_box, h = half_box;
        float id = which;
        vec3 n = facing(p, 0.005), paint = vec3(0.3), glow = vec3(0.0), sun = normalize(SUN);
        float kind = hit.y, rough = 0.6, t = u_time.x;
        const vec3 RED = vec3(3.2, 0.10, 0.16), MINT = vec3(0.04, 2.3, 1.25);
        if (kind < 1.5) {
            vec2 g = p.xz / 0.5, f = abs(fract(g) - 0.5);
            float worn = fbm(p.xz * 1.2), big = max(abs(fract(p.x / 2.0) - 0.5), abs(fract(p.z / 2.0) - 0.5));
            paint = mix(vec3(0.030, 0.042, 0.068), vec3(0.085, 0.090, 0.115), worn) * (0.82 + 0.3 * vnoise(p.xz * 14.0));
            // The grid the search walks on.
            paint *= 1.0 + 0.45 * smoothstep(0.465, 0.49, max(f.x, f.y));
            paint *= 1.0 - 0.5 * smoothstep(0.488, 0.495, big);
            float puddle = smoothstep(0.55, 0.62, fbm(p.xz * 0.7 + 8.0));
            rough = mix(0.7, 0.10, puddle);
            paint *= 1.0 - 0.55 * puddle;
            // Both paths are painted on the ground in light.
            float r = 1e5, m = 1e5, dots = 1e5, posts = 1e5, sides = 1e5;
            for (int i = 0; i < 48; i++) { if (float(i) >= u_time.y) break; r = min(r, away(p.xz, u_stairs[i])); dots = min(dots, distance(p.xz, u_stairs[i].zw)); }
            for (int i = 0; i < 12; i++) { if (float(i) >= u_time.z) break; float k = away(p.xz, u_string[i]); m = min(m, k); sides = min(sides, abs(k - 0.15)); posts = min(posts, distance(p.xz, u_string[i].zw)); }
            glow += RED * (0.9 * smoothstep(0.035, 0.015, r) + 0.8 * smoothstep(0.085, 0.06, dots) + 0.07 * exp(-r * 7.0));
            glow += MINT * (1.0 * smoothstep(0.05, 0.03, m) + 0.35 * smoothstep(0.014, 0.004, sides) + 0.10 * exp(-m * 5.0));
            float ring = abs(posts - 0.20);
            glow += MINT * (smoothstep(0.035, 0.015, ring) + smoothstep(0.11, 0.08, posts));
            ring = abs(distance(p.xz, u_goal.xy) - 0.46 - 0.05 * sin(t * 4.0));
            glow += vec3(2.8, 1.25, 0.08) * (smoothstep(0.045, 0.02, ring) + 0.10 * exp(-ring * 6.0));
        }
        else if (kind < 3.5) {
            float k = mod(id, 6.0);
            vec3 c = k < 0.5 ? vec3(0.66, 0.13, 0.07) : k < 1.5 ? vec3(0.05, 0.32, 0.50) : k < 2.5 ? vec3(0.80, 0.44, 0.06) : k < 3.5 ? vec3(0.10, 0.36, 0.20) : k < 4.5 ? vec3(0.34, 0.16, 0.44) : vec3(0.62, 0.60, 0.55);
            float rust = smoothstep(0.52, 0.70, fbm(p.xz * 3.0 + p.y * 4.0 + id));
            paint = mix(c * (0.75 + 0.4 * vnoise(p.xz * 5.0 + p.y)), vec3(0.28, 0.12, 0.06), rust * 0.7);
            if (kind > 2.5) paint = c * 0.62;
            // A big white mark on the roof of some.
            if (kind < 2.5 && n.y > 0.4 && mod(id, 3.0) < 1.0) { vec2 q = b.xz; if (abs(length(q) - 0.13) < 0.025 || (abs(q.x) < 0.025 && abs(q.y) < 0.13)) paint = vec3(0.80, 0.78, 0.72); }
            rough = 0.42;
        }
        else if (kind < 4.5) paint = vec3(0.30, 0.31, 0.35);
        else if (kind < 5.5) { paint = vec3(1.0, 0.60, 0.05); glow = vec3(0.30, 0.15, 0.0); }
        else if (kind < 6.5) glow = vec3(3.4, 2.4, 1.3);
        else if (kind < 7.5) paint = fract((p.x + p.y * 0.8) * 2.6) > 0.5 ? vec3(0.90, 0.52, 0.04) : vec3(0.07, 0.07, 0.08);
        else {
            bool red = kind < 29.5;
            float part = kind - (red ? 20.0 : 30.0);
            if (part < 0.5) { paint = red ? vec3(0.86, 0.10, 0.12) : vec3(0.03, 0.70, 0.46); rough = 0.25; }
            else if (part < 1.5) paint = vec3(0.05, 0.05, 0.06);
            else if (part < 2.5) { paint = vec3(0.02, 0.03, 0.05); rough = 0.12; }
            else if (part < 3.5) glow = red ? vec3(3.4, 1.6, 0.9) : vec3(1.0, 3.2, 2.4);
            else if (part < 4.5) paint = vec3(0.62, 0.40, 0.21);
            else paint = vec3(0.90, 0.80, 0.60);
        }
        float ao = corners(p, n, 0.08), open = (dot(n, sun) > 0.0 ? shadow(p + n * 0.012, sun, 5.0, 9.0) : 0.0);
        // The last sun of the day, floodlights, and the robots' own colour on the ground.
        vec3 lit = vec3(1.55, 0.78, 0.42) * 0.95 * max(dot(n, sun), 0.0) * open + mix(vec3(0.16, 0.12, 0.16), vec3(0.17, 0.21, 0.42), n.y * 0.5 + 0.5) * ao;
        for (int i = 0; i < 4; i++) { vec3 to = lamp(i) - p; lit += vec3(1.5, 1.05, 0.60) * (0.2 + 0.8 * max(dot(n, normalize(to)), 0.0)) * 0.8 / (0.8 + dot(to, to)); }
        for (int i = 0; i < 2; i++) {
            if (float(i) >= u_time.w) break;
            vec3 to = vec3(u_robot[i].x, 0.7, u_robot[i].y) - p;
            lit += (i == 0 ? RED : MINT) * 0.10 / (0.25 + dot(to, to));
        }
        vec3 col = paint * lit + glow + vec3(1.4, 0.9, 0.6) * shine(n, -d, sun, rough) * open * 0.45;
        if (kind < 1.5 && rough < 0.3) col += mix(vec3(0.10, 0.10, 0.20), vec3(0.42, 0.20, 0.16), 0.5 + 0.5 * d.x) * 0.12;
        vec2 v = uv - 0.5;
        color = vec4(film(vivid(col, 1.1)) * (1.0 - 0.7 * dot(v, v)), 1.0);
    }
    """);

struct Numbers { u_time: float4, u_goal: float4, u_robot: float4[2], u_block: float4[6], u_stairs: float4[48], u_string: float4[12] }
var effect = gfx::Pipeline { 0 };

fn gx(x: f64) -> f32 { return ((x - 80) * 0.1) as f32; }
fn gz(y: f64) -> f32 { return ((50 - y) * 0.1) as f32; }

// A delivery robot with a parcel, facing the way it is going. It hops when it has arrived.
fn courier(xs: const f64[:], ys: const f64[:], n: i64, walked: f64, len: f64, time: f64) -> float4 {
    let at = along(xs, ys, n, walked);
    let ahead = along(xs, ys, n, min(walked + 1.5, len));
    let back = along(xs, ys, n, max(walked - 1.5, 0.0));
    let hop = if walked >= len { 0.3 * abs(sin(time * 8)) } else { 0.0 };
    return float4 { gx(at[0]), gz(at[1]), (-atan2(ahead[1] - back[1], ahead[0] - back[0])) as f32, hop as f32 };
}

export "path-smoothing" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let smooth = toggle("smooth");
    if smooth != w.smooth { clock.started = false; }
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World { smooth: smooth, .. };
        start_leg();
    }
    for i in steps {
        tick(Input {});
        step();
    }

    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(YARD); }
    let nothing = float4 { 0.0, 0.0, 0.0, 0.0 };
    var blocks = [nothing; 6];
    for b, k in BLOCKS {
        blocks[k] = float4 { gx((b[0] + b[2] / 2.0) * CELL), gz((b[1] + b[3] / 2.0) * CELL), (b[2] * CELL * 0.05) as f32, (b[3] * CELL * 0.05) as f32 };
    }
    // The grid path has one waypoint per cell, so every turn is a stair step. The smoothed path
    // keeps only the waypoints that are still needed.
    var stairs = [nothing; 48];
    var string = [nothing; 12];
    let long = min(w.rn - 1, 48);
    let short = if smooth { min(w.sn - 1, 12) } else { 0 };
    for i in long { stairs[i] = float4 { gx(w.rx[i]), gz(w.ry[i]), gx(w.rx[i + 1]), gz(w.ry[i + 1]) }; }
    for i in short { string[i] = float4 { gx(w.sx[i]), gz(w.sy[i]), gx(w.sx[i + 1]), gz(w.sy[i + 1]) }; }
    fill_screen_smooth(effect, Numbers {
        float4 { time as f32, long as f32, short as f32, if smooth { 2.0 } else { 1.0 } },
        float4 { gx(w.rx[w.rn - 1]), gz(w.ry[w.rn - 1]), 0.0, 0.0 },
        [courier(w.rx[..], w.ry[..], w.rn, w.a, w.rlen, time), courier(w.sx[..], w.sy[..], w.sn, w.b, w.slen, time)],
        blocks, stairs, string,
    });

    opacity(0.86);
    round_rect(3, 3, 50, if smooth { 20.0 } else { 12.0 }, 2.4, "#141a33");
    opacity(1);
    label("GRID PATH", 7, 7, "#ff8f98", 3.8);
    label_number(w.rn, 0, 49, 6.6, WHITE, 4.6, 2);
    if smooth {
        label("SMOOTHED", 7, 15, "#5ff5c8", 3.8);
        label_number(w.sn, 0, 49, 14.6, WHITE, 4.6, 2);
    }
}
