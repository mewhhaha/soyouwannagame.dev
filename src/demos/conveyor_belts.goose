namespace conveyor_belts_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Moving every item on every belt, every tick, is a lot of work for a belt that mostly just slides.
// Another way: keep for each item only the gap to the item in front of it. While a lane is moving
// freely nothing about the gaps changes, so only the first item that can still move needs touching.
// The counter shows how many items each method reads or writes per tick.

let LANES = 5;
let CAP = 16;                 // most items a lane can hold
let LOOP = 30.0;
let V = 0.34;                 // distance a free item moves in one tick
let MIN = 5.2;                // closest two items can sit, centre to centre
let EPS = 0.000001;

// Each lane is a path of three points. Lanes: 0 and 1 feed lane 2 (a merge), lane 2 feeds
// lanes 3 and 4 (a splitter).
let LX = [8.0, 44.0, 44.0,   8.0, 44.0, 44.0,   44.0, 84.0, 84.0,   88.0, 88.0, 126.0,   88.0, 88.0, 126.0];
let LY = [22.0, 22.0, 45.0,  78.0, 78.0, 55.0,  50.0, 50.0, 50.0,   46.0, 30.0, 30.0,    54.0, 70.0, 70.0];

var len: f64[5] = [0.0; 5];
// Items in a lane are numbered from the front. val is the position along the lane when every
// item is moved, or the gap to the item in front when gaps are tracked.
var val: f64[80] = [0.0; 80];
var kind: i64[80] = [0; 80];
var hot: u8[80] = [0; 80];      // touched this tick, for drawing
var head: i64[5] = [0; 5];
var count: i64[5] = [0; 5];
var tail: f64[5] = [0.0; 5];    // gap tracking: room between the last item and the start of the lane
var lead: i64[5] = [0; 5];      // gap tracking: first item that can still move

var ticks = 0;
var last_time = -1.0;
var gap_mode = true;
var touched = 0;
var shown = 0;
var merge_turn = 0;
var split_turn = 0;
var made: i64[2] = [0; 2];
var taken: i64[2] = [0; 2];

fn seg_len(l: i64, i: i64) -> f64 {
    return hypot(LX[l * 3 + i + 1] - LX[l * 3 + i], LY[l * 3 + i + 1] - LY[l * 3 + i]);
}

fn slot(l: i64, k: i64) -> i64 { l * CAP + (head[l] + k) % CAP }

// ---- the lanes ----

fn reset_lane(l: i64) {
    head[l] = 0;
    count[l] = 0;
    tail[l] = len[l];
    lead[l] = 0;
}

fn restart() {
    for l in LANES { len[l] = seg_len(l, 0) + seg_len(l, 1); reset_lane(l); }
    ticks = 0;
    merge_turn = 0;
    split_turn = 0;
    for i in 2 { made[i] = -1000; taken[i] = -1000; }
}

fn has_room(l: i64) -> bool {
    if count[l] == 0 { return true; }
    if gap_mode { return tail[l] >= MIN - EPS; }
    return val[slot(l, count[l] - 1)] >= MIN - EPS;
}

fn front_ready(l: i64) -> bool {
    if count[l] == 0 { return false; }
    let f = val[slot(l, 0)];
    if gap_mode { return f <= EPS; }
    return f >= len[l] - EPS;
}

fn push_item(l: i64, which: i64) {
    let i = slot(l, count[l]);
    kind[i] = which;
    if gap_mode {
        val[i] = tail[l];       // the gap to whatever is in front, or to the end of an empty lane
        tail[l] = 0.0;
        if count[l] == 0 { lead[l] = 0; }
    } else {
        val[i] = 0.0;
    }
    count[l] = count[l] + 1;
}

fn pop_item(l: i64) {
    head[l] = (head[l] + 1) % CAP;
    count[l] = count[l] - 1;
    // The new front item has the end of the lane ahead of it and room to move.
    lead[l] = 0;
}

// Move an item from the front of one lane to the start of another, if there is room.
fn transfer(from: i64, to: i64) -> bool {
    if !front_ready(from) || !has_room(to) { return false; }
    push_item(to, kind[slot(from, 0)]);
    pop_item(from);
    return true;
}

// ---- moving ----

// The plain way: every item moves, one after another from the front, and stops short of the
// item in front.
fn move_every_item(l: i64) {
    var ahead = len[l] + MIN;
    for k in count[l] {
        let i = slot(l, k);
        let next = min(val[i] + V, ahead - MIN);
        val[i] = next;
        ahead = next;
        hot[i] = 1;
        touched = touched + 1;
    }
}

// Is there room between this item and the one in front, beyond the minimum?
fn has_slack(l: i64, k: i64) -> bool {
    let floor_gap = if k == 0 { 0.0 } else { MIN };
    return val[slot(l, k)] - floor_gap > EPS;
}

// The gap way. Items before lead are packed against a stopped item, so they stay put. The item
// at lead closes its gap. The items behind it travel with it, so their gaps do not change.
// Only if the item at lead runs out of room does the movement carry on to the next one.
fn move_gaps(l: i64) {
    while lead[l] < count[l] && !has_slack(l, lead[l]) {
        hot[slot(l, lead[l])] = 1;
        touched = touched + 1;
        lead[l] = lead[l] + 1;
    }
    if lead[l] >= count[l] { return; }
    var moved_ahead = 0.0;
    var k = lead[l];
    var all_move = false;
    while k < count[l] && !all_move {
        let i = slot(l, k);
        let floor_gap = if k == 0 { 0.0 } else { MIN };
        let moved = min(V, val[i] - floor_gap + moved_ahead);
        val[i] = val[i] - (moved - moved_ahead);
        hot[i] = 1;
        touched = touched + 1;
        moved_ahead = moved;
        if moved >= V - EPS { all_move = true; }
        k = k + 1;
    }
    // The last item moved too, so the free room at the start of the lane grows.
    tail[l] = tail[l] + moved_ahead;
    while lead[l] < count[l] && !has_slack(l, lead[l]) {
        hot[slot(l, lead[l])] = 1;
        touched = touched + 1;
        lead[l] = lead[l] + 1;
    }
}

// Switching method: rewrite the numbers of every lane in the other form.
fn change_method(to_gaps: bool) {
    for l in LANES {
        var pos = [0.0; 16];
        let n = count[l];
        for k in n {
            let i = slot(l, k);
            if gap_mode { pos[k] = if k == 0 { len[l] - val[i] } else { pos[k - 1] - val[i] }; } else { pos[k] = val[i]; }
        }
        for k in n {
            let i = slot(l, k);
            if to_gaps { val[i] = if k == 0 { len[l] - pos[k] } else { pos[k - 1] - pos[k] }; } else { val[i] = pos[k]; }
        }
        tail[l] = if n == 0 { len[l] } else { pos[n - 1] };
        lead[l] = 0;
        if to_gaps { while lead[l] < n && !has_slack(l, lead[l]) { lead[l] = lead[l] + 1; } }
    }
    gap_mode = to_gaps;
}

// ---- the factory: two makers, a merge, a splitter and two users ----

fn sim_tick(make_every: i64) {
    let t = ticks / 60.0;
    for i in 80 { hot[i] = 0; }
    touched = 0;
    // The users take an item now and then. The second one stops for a while, so the splitter
    // sends everything one way, and then the belts back up.
    let stopped = t % LOOP > 6.0 && t % LOOP < 17.0;
    let wait0 = if stopped { 66 } else { 24 };
    if ticks - taken[0] >= wait0 && front_ready(3) { pop_item(3); taken[0] = ticks; }
    if !stopped && ticks - taken[1] >= 24 && front_ready(4) { pop_item(4); taken[1] = ticks; }
    // The splitter hands out items in turn, and skips an output that is full.
    if front_ready(2) {
        if split_turn == 0 { if transfer(2, 3) { split_turn = 1; } else if transfer(2, 4) { split_turn = 0; } }
        else { if transfer(2, 4) { split_turn = 0; } else if transfer(2, 3) { split_turn = 1; } }
    }
    // The merge lets the two lanes in turn, and a lane that has nothing waiting does not hold the other.
    if merge_turn == 0 { if transfer(0, 2) { merge_turn = 1; } else if transfer(1, 2) { merge_turn = 0; } }
    else { if transfer(1, 2) { merge_turn = 0; } else if transfer(0, 2) { merge_turn = 1; } }
    // The makers drop an item onto the start of their lane when there is room.
    for p in 2 {
        if ticks - made[p] >= make_every + p * 5 && has_room(p) { push_item(p, p); made[p] = ticks; }
    }
    for l in LANES {
        if gap_mode { move_gaps(l); } else { move_every_item(l); }
    }
    ticks = ticks + 1;
    shown = touched;
}

// ---- drawing ----

fn lane_point(l: i64, s: f64) -> f64[2] {
    let a = seg_len(l, 0);
    if s <= a || seg_len(l, 1) < 0.001 {
        let u = if a < 0.001 { 0.0 } else { clamp(s / a, 0.0, 1.0) };
        return [LX[l * 3] + (LX[l * 3 + 1] - LX[l * 3]) * u, LY[l * 3] + (LY[l * 3 + 1] - LY[l * 3]) * u];
    }
    let u = clamp((s - a) / seg_len(l, 1), 0.0, 1.0);
    return [LX[l * 3 + 1] + (LX[l * 3 + 2] - LX[l * 3 + 1]) * u, LY[l * 3 + 1] + (LY[l * 3 + 2] - LY[l * 3 + 1]) * u];
}

let FACTORY = embed_shader("frag", sculpt::HEAD, """
    layout(set = 2, binding = 0) uniform sampler2D u_items;   // for each place on a lane, the nearest item
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;       // seconds, how far the belts have run, the second user has stopped
        vec4 u_seg[9];     // the straight pieces of belt: from x, z to x, z
        vec4 u_lane[9];    // which lane it belongs to, and how far along that lane it starts
        vec4 u_box[4];     // the machines: x, z, colour, how fast it turns
    };
    const vec3 EYE = vec3(0.0, 13.0, -4.6);
    const vec3 SUN = vec3(-0.58, 0.62, 0.42);
    """, sculpt::TOOLS, """
    // 1 floor, 2 belt, 3 rail, 4 wooden crate, 5 teal case, 6 machine, 7 machine trim, 8 rotor, 9 pipe, 10 hub, 11 glass tank.
    vec4 found = vec4(0.0);     // the item that was hit: position in its own space, and whether it was touched
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y, 1.0);
        for (int i = 0; i < 9; i++) {
            vec2 a = u_seg[i].xy, b = u_seg[i].zw, way = b - a;
            float len = length(way);
            if (len < 0.01) continue;
            way /= len;
            vec2 r = p.xz - a;
            float u = dot(r, way), v = dot(r, vec2(-way.y, way.x));
            float d = box(vec3(u - 0.5 * len, p.y - 0.4, v), vec3(0.5 * len + 0.38, 0.55, 0.42), 0.0);
            if (d > 0.4) { near(hit, d, 2.0); continue; }
            vec3 q = vec3(u - 0.5 * len, p.y, v);
            near(hit, box(q - vec3(0.0, 0.34, 0.0), vec3(0.5 * len + 0.36, 0.07, 0.33), 0.03), 2.0);
            near(hit, box(vec3(q.x, q.y - 0.36, abs(q.z) - 0.37), vec3(0.5 * len + 0.36, 0.11, 0.035), 0.015), 3.0);
            near(hit, box(vec3(mod(u + 0.4, 0.8) - 0.4, q.y - 0.14, abs(q.z) - 0.30), vec3(0.045, 0.16, 0.045), 0.01) + max(abs(q.x) - 0.5 * len - 0.3, 0.0), 3.0);
            if (abs(v) < 0.6) {
                vec4 it = texelFetch(u_items, ivec2(clamp((clamp(u, 0.0, len) + u_lane[i].y) * 10.0, 0.0, 63.0), int(u_lane[i].x)), 0);
                float at = (it.r * 255.0 * 256.0 + it.g * 255.0) / 100.0 - u_lane[i].y;
                if (it.b > 0.1 && at > -0.02 && at < len + 0.02) {
                    vec3 c = vec3(u - at, p.y - 0.64, v);
                    float e = box(c, vec3(0.215, 0.215, 0.215), it.b > 0.7 ? 0.07 : 0.02);
                    if (e < hit.x) { hit = vec2(e, it.b > 0.7 ? 5.0 : 4.0); found = vec4(c, it.a); }
                }
            }
        }
        for (int i = 0; i < 2; i++) {
            vec3 q = p - vec3(i == 0 ? u_seg[4].x : u_seg[4].z, 0.0, 0.0);
            near(hit, can(q - vec3(0.0, 0.25, 0.0), 0.62, 0.25, 0.04), 10.0);
        }
        for (int i = 0; i < 4; i++) {
            vec3 q = p - vec3(u_box[i].x, 0.0, u_box[i].y);
            float d = length(q - vec3(0.0, 0.6, 0.0)) - 1.75;
            if (d > 0.4) { near(hit, d, 6.0); continue; }
            float out_x = i < 2 ? 1.0 : -1.0;
            near(hit, max(box(q - vec3(0.0, 0.55, 0.0), vec3(0.74, 0.55, 0.86), 0.10), -box(q - vec3(0.74 * out_x, 0.62, 0.0), vec3(0.30, 0.32, 0.36), 0.03)), 6.0);
            near(hit, box(q - vec3(0.0, 0.10, 0.0), vec3(0.84, 0.11, 0.96), 0.04), 7.0);
            near(hit, box(vec3(abs(q.x) - 0.66, q.y - 0.6, abs(q.z) - 0.78), vec3(0.09, 0.62, 0.09), 0.03), 7.0);
            // A drum with a rotor on the roof, and a chimney.
            near(hit, max(can(q - vec3(0.0, 1.14, 0.0), 0.56, 0.13, 0.04), -can(q - vec3(0.0, 1.30, 0.0), 0.46, 0.16, 0.02)), 7.0);
            vec3 w = q - vec3(0.0, 1.20, 0.0);
            w.xz = turn(u_box[i].w) * w.xz;
            float a = atan(w.z, w.x), k = 1.0471976;
            a = mod(a, k) - 0.5 * k;
            float r = length(w.xz);
            vec3 g = vec3(r * cos(a), w.y, r * sin(a));
            near(hit, min(can(w, 0.27, 0.05, 0.02), box(g - vec3(0.30, 0.0, 0.0), vec3(0.11, 0.045, 0.055), 0.02)), 8.0);
            near(hit, can(w, 0.10, 0.12, 0.03), 7.0);
            vec3 c = q - vec3(-0.55 * out_x, 0.95, 0.62);
            near(hit, max(can(c, 0.15 - 0.03 * c.y, 0.75, 0.02), -can(c - vec3(0.0, 0.7, 0.0), 0.08, 0.3, 0.0)), 9.0);
        }
        // Pipes along the back wall, storage tanks and stacks of crates.
        near(hit, min(length(p.yz - vec2(0.32, 4.35)) - 0.15, length(p.yz - vec2(0.62, 4.62)) - 0.13), 9.0);
        vec3 m = vec3(mod(p.x + 0.9, 1.8) - 0.9, p.y - 0.32, p.z - 4.35);
        near(hit, max(length(m.yz) - 0.21, abs(m.x) - 0.06), 7.0);
        for (int i = 0; i < 2; i++) {
            vec3 q = p - vec3(-6.6 + 0.95 * float(i), 0.0, 0.05 - 0.2 * float(i));
            near(hit, limb(q, vec3(0.0, 0.2, 0.0), vec3(0.0, 1.05, 0.0), 0.40, 0.40), 11.0);
            near(hit, min(hoop(q - vec3(0.0, 0.32, 0.0), 0.41, 0.045), hoop(q - vec3(0.0, 0.95, 0.0), 0.41, 0.045)), 7.0);
        }
        vec3 q = p - vec3(4.9, 0.0, 0.0);
        q.xz = turn(0.2) * q.xz;
        vec3 c = vec3(abs(q.x) - 0.36, q.y - 0.30, q.z);
        float pile = min(box(c, vec3(0.32, 0.30, 0.32), 0.03), box(q - vec3(0.06, 0.88, 0.02), vec3(0.30, 0.28, 0.30), 0.03));
        if (pile < hit.x) { hit = vec2(pile, 4.0); found = vec4(q.y > 0.6 ? (q - vec3(0.06, 0.88, 0.02)) * 0.7 : c * 0.7, 0.0); }
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 tint(float k) { return k < 0.5 ? vec3(1.0, 0.48, 0.08) : k < 1.5 ? vec3(0.05, 0.72, 0.62) : k < 2.5 ? vec3(0.20, 0.78, 0.36) : vec3(0.92, 0.06, 0.08); }
    void main() {
        vec2 s = uv * vec2(160.0, 100.0);
        float t = u_time.x;
        vec3 o = EYE, d = normalize(vec3((s.x - 80.0) * 0.1, 0.0, (50.0 - s.y) * 0.1) - EYE);
        vec2 hit = march(o, d, 9.0, 24.0, 100);
        vec3 p = o + d * hit.x;
        scene(p);
        vec4 it = found;
        vec3 n = facing(p, 0.006), paint = vec3(0.3), glow = vec3(0.0), sun = normalize(SUN);
        float kind = hit.y, rough = 0.5;
        if (kind < 1.5) {
            vec2 g = p.xz / 1.6, f = abs(fract(g) - 0.5);
            float worn = fbm(p.xz * 1.3), edge = max(f.x, f.y);
            paint = mix(vec3(0.13, 0.17, 0.21), vec3(0.25, 0.26, 0.27), worn) * (0.85 + 0.3 * hash21(floor(g)));
            paint *= 1.0 - 0.6 * smoothstep(0.485, 0.495, edge);
            if (min(f.x, f.y) > 0.43 && edge < 0.47) paint = vec3(0.08);
            // Yellow lines round the work area, and oil.
            vec2 a = abs(p.xz - vec2(0.0, 0.0)) - vec2(7.6, 3.85);
            float line = abs(max(a.x, a.y));
            if (line < 0.07) paint = mix(paint, vec3(0.95, 0.60, 0.08), smoothstep(0.30, 0.45, worn + 0.15));
            if (max(a.x, a.y) > 0.07 && max(a.x, a.y) < 0.34) paint = mix(paint, fract((p.x + p.z) * 1.6) > 0.5 ? vec3(0.80, 0.48, 0.06) : vec3(0.05), 0.8 * smoothstep(0.32, 0.45, worn + 0.12));
            float oil = smoothstep(0.56, 0.66, fbm(p.xz * 0.8 + 6.0));
            paint = mix(paint, vec3(0.05, 0.055, 0.07), oil * 0.75);
            rough = mix(0.65, 0.22, oil);
        }
        else if (kind < 2.5) {
            paint = vec3(0.09, 0.10, 0.12);
            // Chevrons painted on the belt show which way it runs.
            for (int i = 0; i < 9; i++) {
                vec2 way = u_seg[i].zw - u_seg[i].xy, r = p.xz - u_seg[i].xy;
                float len = length(way);
                if (len < 0.01) continue;
                way /= len;
                float u = dot(r, way), v = dot(r, vec2(-way.y, way.x));
                if (abs(v) > 0.33 || u < -0.1 || u > len + 0.1) continue;
                float run = u + abs(v) * 0.7 - u_time.y;
                paint = mix(vec3(0.07, 0.08, 0.10), vec3(0.17, 0.19, 0.22), step(0.5, fract(run * 8.0)));
                if (fract(run * 1.1) < 0.16) paint = vec3(0.75, 0.48, 0.10);
                break;
            }
        }
        else if (kind < 3.5) { paint = vec3(0.82, 0.46, 0.10) * (0.75 + 0.4 * vnoise(p.xz * 9.0)); rough = 0.35; }
        else if (kind < 5.5) {
            vec3 q = abs(it.xyz) / 0.215;
            float a = max(q.x, max(q.y, q.z)), b = min(q.x, min(q.y, q.z)), mid = q.x + q.y + q.z - a - b;
            if (kind < 4.5) {
                paint = mix(vec3(0.62, 0.36, 0.14), vec3(0.80, 0.52, 0.24), vnoise(vec2(it.x * 60.0, it.z * 12.0)));
                paint *= mid > 0.76 ? 1.12 : 0.62 + 0.25 * step(0.12, fract(it.z * 14.0));
                if (abs(q.x - q.z) < 0.16 && mid < 0.80) paint = vec3(0.80, 0.52, 0.24);
            } else {
                paint = vec3(0.04, 0.52, 0.48);
                if (q.x < 0.18) paint = vec3(0.82, 0.86, 0.80);
                rough = 0.25;
                if (length(it.xz) < 0.07 && it.y > 0.1) glow = vec3(0.2, 1.5, 1.2);
            }
            // The items this tick read or wrote get a white outline.
            if (it.w > 0.5) glow = vec3(3.2, 3.2, 2.8) * smoothstep(0.66, 0.80, mid) + vec3(0.30);
        }
        else {
            int i = 0;
            for (int j = 1; j < 4; j++) if (distance(p.xz, u_box[j].xy) < distance(p.xz, u_box[i].xy)) i = j;
            vec3 c = tint(u_box[i].z);
            vec3 q = p - vec3(u_box[i].x, 0.0, u_box[i].y);
            if (kind < 6.5) {
                paint = mix(c, vec3(0.6), 0.12) * 0.75 * (0.75 + 0.4 * fbm(p.xz * 4.0 + p.y * 3.0));
                rough = 0.35;
                if (n.y < 0.5 && abs(q.x) < 0.66 && abs(q.z) < 0.38 && q.y < 0.95 && q.y > 0.3) glow = c * 1.1;
                if (n.z < -0.5 && abs(q.y - 0.62) < 0.13 && abs(q.x) < 0.40) glow = c * 2.4 * step(0.25, fract(q.x * 7.0)) * step(fract(t * 0.7 + float(i) * 0.3), 0.35 + q.x + 0.5);
            }
            else if (kind < 7.5) { paint = vec3(0.16, 0.18, 0.22); rough = 0.3; }
            else if (kind < 8.5) { paint = vec3(0.90, 0.72, 0.40); rough = 0.25; }
            else if (kind < 9.5) { paint = p.z > 3.5 ? (p.y > 0.52 ? vec3(0.62, 0.28, 0.12) : vec3(0.10, 0.36, 0.42)) : vec3(0.40, 0.30, 0.26); rough = 0.3; }
            else if (kind < 10.5) {
                vec2 r = p.xz - vec2(p.x < 0.0 ? u_seg[4].x : u_seg[4].z, 0.0);
                paint = vec3(0.17, 0.19, 0.23);
                float ring = length(r);
                if (abs(ring - 0.52) < 0.05) glow = vec3(2.4, 1.2, 0.2);
                r = turn(-u_time.y * 1.4) * r;
                if (ring < 0.42 && abs(abs(r.x) + 1.2 * r.y - 0.08) < 0.07) paint = vec3(0.95, 0.70, 0.20);
            }
            else { paint = vec3(0.05, 0.22, 0.24); glow = mix(vec3(0.02, 0.60, 0.52), vec3(1.6, 0.62, 0.08), step(-6.1, p.x)) * (0.35 + 0.35 * vnoise(vec2(p.x * 7.0, p.y * 7.0 - t * 1.5))) * step(p.y, 1.05); rough = 0.12; }
        }
        float ao = corners(p, n, 0.08), open = shadow(p + n * 0.012, sun, 5.0, 10.0);
        // Sun through a sawtooth roof falls in broad stripes.
        float bar = smoothstep(0.10, 0.22, abs(fract((p.x - p.y * 0.6 + p.z * 0.35) * 0.26 + 0.1) - 0.5));
        vec3 lit = vec3(1.50, 0.98, 0.58) * 1.0 * max(dot(n, sun), 0.0) * open * (0.22 + 0.78 * bar) + mix(vec3(0.14, 0.13, 0.17), vec3(0.24, 0.30, 0.42), n.y * 0.5 + 0.5) * ao;
        for (int i = 0; i < 4; i++) {
            vec3 to = vec3(u_box[i].x + (i < 2 ? 1.0 : -1.0), 0.7, u_box[i].y) - p;
            lit += tint(u_box[i].z) * (0.5 + 0.5 * max(dot(n, normalize(to)), 0.0)) * (i == 3 && u_time.z > 0.5 ? 1.3 + 0.7 * sin(t * 6.0) : 0.7) / (0.4 + dot(to, to));
        }
        vec3 col = paint * lit + glow + vec3(1.0, 0.8, 0.6) * shine(n, -d, sun, rough) * open * bar * 0.5;
        // Steam from the chimneys.
        for (int i = 0; i < 4; i++) {
            if (i == 3 && u_time.z > 0.5) continue;
            vec3 top = vec3(u_box[i].x + (i < 2 ? -0.55 : 0.55), 1.7, u_box[i].y + 0.62);
            vec3 on = o + d * dot(top - o, d);
            for (int j = 0; j < 5; j++) {
                float life = fract(t * 0.35 + float(j) * 0.2 + float(i) * 0.13);
                vec3 q = on - top - vec3(0.5 * life, 1.2 * life, 0.25 * life);
                float r = 0.12 + 0.42 * life, a = smoothstep(r, 0.0, length(q) + 0.12 * vnoise(on.xz * 7.0 + life * 4.0));
                col = mix(col, vec3(0.80, 0.68, 0.60), a * 0.42 * (1.0 - life));
            }
        }
        vec2 v = uv - 0.5;
        color = vec4(film(vivid(col, 1.08)) * (1.0 - 0.7 * dot(v, v)), 1.0);
    }
    """);

struct Numbers { u_time: float4, u_seg: float4[9], u_lane: float4[9], u_box: float4[4] }
var effect = gfx::Pipeline { 0 };
var places = gfx::Texture { 0 };
var sharp = gfx::Sampler { 0 };
var place_px: u8[1280] = [0; 1280];
let LEFT = 13.0;       // the lanes sit this far to the right on the stage

fn px_x(x: f64) -> f32 { return ((x + LEFT - 80) * 0.1) as f32; }
fn px_z(y: f64) -> f32 { return ((50 - y) * 0.1) as f32; }

// For every place along every lane, write down the nearest item, so the shader finds it in one look.
fn mark_items() {
    for l in LANES {
        var best: f64[64] = [999.0; 64];
        var at = 0.0;
        for c in 64 { place_px[(l * 64 + c) * 4 + 2] = 0; }
        for k in count[l] {
            let i = slot(l, k);
            if gap_mode { at = if k == 0 { len[l] - val[i] } else { at - val[i] }; } else { at = val[i]; }
            let from = max(floor(at) as i64 - 4, 0);
            for c in from..min(from + 10, 64) {
                let far = abs(c + 0.5 - at);
                if far >= best[c] { continue; }
                best[c] = far;
                let n = (l * 64 + c) * 4;
                let code = floor(max(at, 0.0) * 10 + 0.5) as i64;
                place_px[n] = (code / 256) as u8;
                place_px[n + 1] = (code % 256) as u8;
                place_px[n + 2] = if kind[i] == 0 { 128 } else { 255 };
                place_px[n + 3] = if hot[i] == 1 { 255 } else { 0 };
            }
        }
    }
    gfx::update_texture(places, place_px[..]);
}

fn factory(t: f64, stopped: bool) -> bool {
    if !gpu_ready() { return false; }
    if effect.id == 0 {
        effect = screen_shader(FACTORY);
        places = gfx::texture2d(64, 5);
        sharp = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
    }
    mark_items();
    var seg = [float4 { 0.0, 0.0, 0.0, 0.0 }; 9];
    var info = [float4 { 0.0, 0.0, 0.0, 0.0 }; 9];
    // Pieces 0 and 1 are lane 0, and so on. Piece 4 is the straight middle lane, 5 to 8 lead out.
    var n = 0;
    for l in LANES {
        for part in 2 {
            let i = l * 3 + part;
            let d = seg_len(l, part);
            if d < 0.01 { continue; }
            seg[n] = float4 { px_x(LX[i]), px_z(LY[i]), px_x(LX[i + 1]), px_z(LY[i + 1]) };
            info[n] = float4 { l as f32, (if part == 0 { 0.0 } else { seg_len(l, 0) * 0.1 }) as f32, 0.0, 0.0 };
            n += 1;
        }
    }
    let spin = (ticks * 0.03) as f32;
    let numbers = Numbers {
        float4 { t as f32, (ticks * V * 0.1) as f32, if stopped { 1.0 } else { 0.0 }, 0.0 },
        seg, info,
        [float4 { px_x(1), px_z(22), 0.0, spin }, float4 { px_x(1), px_z(78), 1.0, -spin },
         float4 { px_x(133), px_z(30), 2.0, spin }, float4 { px_x(133), px_z(70), if stopped { 3.0 } else { 2.0 }, if stopped { 0.4 } else { -spin } }],
    };
    smooth_begin();
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, places, sharp);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    smooth_end();
    return true;
}

export "conveyor-belts" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let t = time % LOOP;
    if last_time < 0.0 || t < last_time || t - last_time > 0.5 { restart(); }
    last_time = t;
    let want_gaps = toggle("gaps");
    if want_gaps != gap_mode { change_method(want_gaps); }
    let make_every = clamp(floor(60.0 / number_control("make", 2.3)) as i64, 12, 120);
    let target = floor(t * 60.0) as i64;
    while ticks < target { sim_tick(make_every); }

    let stopped = t>6 && t<17;
    if !factory(time, stopped) { return; }
    var total = 0;
    for l in LANES { total = total + count[l]; }
    for i in 2 {
        let x = 44.0 + 44 * i + LEFT;
        round_rect(x - 11.5, 58, 23, 6, 1.4, "#10192edd");
        label(if i==0 { "merge" } else { "splitter" }, x, 59.2, "#efdbc1", 3.5, 1);
    }
    if stopped {
        round_rect(119, 80, 37, 7, 1.4, "#3c0f1aee");
        label("user stopped", 137.5, 81.6, "#ff9b95", 3.8, 1);
    }
    let tone = if gap_mode { "#6fe0c0" } else { "#ffbf5e" };
    round_rect(95,2,63,11,1.5,"#111729ed");
    label(if gap_mode { "TRACK GAPS" } else { "MOVE EVERY ITEM" },126.5,5,tone,4.7,1);
    round_rect(2,2,86,11,1.5,"#0e172af2");
    label("items touched per tick",5,5.4,"#ceddeb",3.55);
    label_number(shown,0,66,4,tone,6.7,2);
    label("/",68,5.3,"#97b3cd",4.4);
    label_number(total,0,83,4,"#f3f4ff",6.7,2);
}
