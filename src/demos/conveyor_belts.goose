namespace conveyor_belts_lesson;
import stage;
import std;
import math;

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

fn draw_belt(l: i64) {
    for i in 2 {
        let x0 = LX[l * 3 + i];
        let y0 = LY[l * 3 + i];
        let x1 = LX[l * 3 + i + 1];
        let y1 = LY[l * 3 + i + 1];
        if abs(x1 - x0) + abs(y1 - y0) < 0.001 { continue; }
        rect(min(x0, x1) - 3.6, min(y0, y1) - 3.6, abs(x1 - x0) + 7.2, abs(y1 - y0) + 7.2, "#27344a");
    }
    for i in 2 {
        let x0 = LX[l * 3 + i];
        let y0 = LY[l * 3 + i];
        let x1 = LX[l * 3 + i + 1];
        let y1 = LY[l * 3 + i + 1];
        if abs(x1 - x0) + abs(y1 - y0) < 0.001 { continue; }
        rect(min(x0, x1) - 2.8, min(y0, y1) - 2.8, abs(x1 - x0) + 5.6, abs(y1 - y0) + 5.6, "#151e2e");
    }
}

fn draw_items(l: i64) {
    var at = 0.0;
    for k in count[l] {
        let i = slot(l, k);
        if gap_mode {
            at = if k == 0 { len[l] - val[i] } else { at - val[i] };
        } else {
            at = val[i];
        }
        let p = lane_point(l, at);
        let col = if kind[i] == 0 { "#ffbf5e" } else { "#6fe0c0" };
        if hot[i] == 1 { rect(p[0] - 2.7, p[1] - 2.7, 5.4, 5.4, "#ffffff"); }
        rect(p[0] - 2.1, p[1] - 2.1, 4.2, 4.2, col);
    }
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

    draw_image("bg/hull.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.54)");
    for l in LANES { draw_belt(l); }
    // The merge and the splitter.
    rect(40.8, 44.0, 6.4, 12.0, "#27344a");
    rect(41.6, 45.0, 4.8, 10.0, "#151e2e");
    rect(81.0, 43.0, 14.0, 14.0, "#3b4c69");
    rect(82.4, 44.4, 11.2, 11.2, "#151e2e");
    label("merge", 49, 40, "#8fa3bd", 3.8);
    label("splitter", 84, 36, "#8fa3bd", 3.8, 2);
    // The makers and the users.
    rect(1.0, 17.5, 4.6, 9.0, "#ffbf5e");
    rect(1.0, 73.5, 4.6, 9.0, "#6fe0c0");
    let stopped = t > 6.0 && t < 17.0;
    rect(129.0, 25.0, 8.0, 10.0, "#3b4c69");
    rect(129.0, 65.0, 8.0, 10.0, if stopped { "#ff4d5e" } else { "#3b4c69" });
    if stopped { label("user stopped", 133.0, 77.0, "#ff4d5e", 3.8, 1); }
    var total = 0;
    for l in LANES {
        draw_items(l);
        total = total + count[l];
    }

    // The counter.
    let tone = if gap_mode { "#6fe0c0" } else { "#ffbf5e" };
    label(if gap_mode { "TRACK GAPS" } else { "MOVE EVERY ITEM" }, 156, 4, tone, 5.0, 2);
    label("items touched per tick", 100, 38, "#8fa3bd", 3.8);
    label_number(shown, 0, 100, 44, tone, 11.0);
    label("of", 100, 58, "#8fa3bd", 3.8);
    label_number(total, 0, 108, 58, "#f3f4ff", 3.8);
    label("on the belts", 117, 58, "#8fa3bd", 3.8);
}
