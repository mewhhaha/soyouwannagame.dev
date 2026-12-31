namespace move_range_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// A unit gets a purse of move points. Every square has a price, and the price depends on who is
// asking. Spread out from the unit, spend as you go, and stop where the purse is empty.

let LOOP = 24.0;
let COLS = 14;
let ROWS = 8;
let ALL = 112;
let S = 10.6;

// r road, g grass, w woods, m mountain, s sea, c city
let MAP = "ggwwggmmgggsss\ngcwggggmmggwss\nrrrrrgggmgcwgs\ngwwgrggwwgrrrr\nggmgrrrrrrrgwg\nsgmmgwggwgrggc\nssggcwwggmrrrr\nsssgggwggmmgwg";
fn ground_at(i: i64) -> u8 { return MAP[(i / COLS) * (COLS + 1) + i % COLS]; }
// 0 foot, 1 tank, 2 truck. 99 means never.
fn price(c: u8, unit: i64, same: bool) -> i64 {
    if c == 's' { return 99; }
    if c == 'm' && unit > 0 { return 99; }
    if same { return 1; }
    if c == 'r' || c == 'c' { return 1; }
    if c == 'g' { return [1, 1, 2][unit]; }
    if c == 'w' { return [1, 2, 3][unit]; }
    return 2;
}

struct World { spot: i64 = 60, cx: i64 = 4, cy: i64 = 4, left: i64[112] = [-1; 112], from: i64[112] = [-1; 112], path: i64[16] = [-1; 16], len: i64 = 0, go: f64 = -9, x: f64 = 4, y: f64 = 4, face: f64 = 0, shown: f64 = 0, unit: i64 = -1, purse: i64 = 0, same: bool = false, trips: i64 = 0, no: f64 = -9 }
var w = World {};

fn spread(unit: i64, purse: i64, same: bool) {
    w.left = [-1; 112]; w.from = [-1; 112];
    w.left[w.spot] = purse;
    // Always continue from the square with the most points left, so each one is settled once.
    var done = [false; 112];
    for n in ALL {
        var best = -1;
        for i in ALL { if !done[i] && w.left[i] >= 0 && (best < 0 || w.left[i] > w.left[best]) { best = i; } }
        if best < 0 { break; }
        done[best] = true;
        for d in 4 {
            let x = best % COLS + [1, 0, -1, 0][d];
            let y = best / COLS + [0, 1, 0, -1][d];
            if x < 0 || y < 0 || x >= COLS || y >= ROWS { continue; }
            let i = y * COLS + x;
            let rest = w.left[best] - price(ground_at(i), unit, same);
            if rest > w.left[i] && rest >= 0 { w.left[i] = rest; w.from[i] = best; }
        }
    }
    w.shown = sim_time();
}

fn start(unit: i64, purse: i64, same: bool) { w = World { unit: unit, purse: purse, same: same, .. }; spread(unit, purse, same); }

fn step(ctrl: Pad, was: Input) {
    let now = sim_time();
    if w.go > 0 {
        // Walk the path, square by square.
        let u = (now - w.go) * 6;
        let k = u as i64;
        if k >= w.len - 1 { w.spot = w.path[w.len - 1]; w.x = w.spot % COLS; w.y = w.spot / COLS; w.go = -9; w.trips += 1; spread(w.unit, w.purse, w.same); return; }
        let a = w.path[k]; let b = w.path[k + 1];
        w.x = a % COLS + (b % COLS - a % COLS) * (u - k); w.y = a / COLS + (b / COLS - a / COLS) * (u - k);
        w.face = atan2(b / COLS - a / COLS + 0.0, b % COLS - a % COLS + 0.0);
        return;
    }
    if ctrl.x != 0 && was.x != ctrl.x { w.cx = clamp(w.cx + ctrl.x as i64, 0, COLS - 1); }
    if ctrl.y != 0 && was.y != ctrl.y { w.cy = clamp(w.cy + ctrl.y as i64, 0, ROWS - 1); }
    // The way to the cursor, read backwards.
    let goal = w.cy * COLS + w.cx;
    w.len = 0;
    if w.left[goal] >= 0 {
        var back = [-1; 16];
        var i = goal;
        while i >= 0 && w.len < 16 { back[w.len] = i; w.len += 1; i = w.from[i]; }
        for k in w.len { w.path[k] = back[w.len - 1 - k]; }
    }
    if ctrl.action_pressed || ctrl.jump_pressed { if w.len > 1 { w.go = now; } else { w.no = now; } }
}

let GOALS = [[10, 4], [10, 2], [5, 2], [2, 2], [4, 4]];
fn pilot(t: f64) -> Input {
    let g = GOALS[w.trips % 5];
    if w.go > 0 || t - w.shown < 1.4 { return Input {}; }
    if (t % 0.24) > 0.12 { return Input {}; }
    // Walk the cursor there. If the goal is out of reach, take the closest square that isn't.
    var best = w.spot; var far = 999.0;
    for i in ALL { if w.left[i] >= 0 { let d = abs(i % COLS - g[0]) + abs(i / COLS - g[1]) + 0.0; if d < far { far = d; best = i; } } }
    if w.cx != best % COLS { return Input { x: if best % COLS > w.cx { 1.0 } else { -1.0 }, .. }; }
    if w.cy != best / COLS { return Input { y: if best / COLS > w.cy { 1.0 } else { -1.0 }, .. }; }
    if best == w.spot { w.trips += 1; return Input {}; }
    return Input { action: true };
}

fn at_x(c: f64) -> f64 { return 80 + (c - 6.5) * S; }
fn at_y(r: f64) -> f64 { return 54 + (r - 3.5) * S; }

export "move-range" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let unit = number_control("unit", 1) as i64;
    let purse = number_control("points", 6) as i64;
    let same = !toggle("prices");
    let steps, reset = advance(time, dt, LOOP);
    if reset || unit != w.unit || purse != w.purse || same != w.same { start(unit, purse, same); }
    for i in steps { let was = clock.prev; step(tick(pilot(sim_time())), was); }
    let t = sim_time();
    scene3(t, 0, 0.98, 1.0, "#7fcdf0", "#d4f0ea", 80, 54, 0, 420);
    shape3(BLOCK, 80, 50, -8, 700, 600, 6, "#3f9fd0", WAVES);
    shape3(BLOCK, 80, 54, -3, COLS * S + 3, ROWS * S + 3, 5, "#b98a56", GRAIN);
    for i in ALL {
        let c = ground_at(i);
        let x = at_x(i % COLS); let y = at_y(i / COLS);
        let rest = w.left[i];
        // The wave of light runs outward when the unit is picked.
        let far = purse - rest;
        let lit = rest >= 0 && w.go < 0 && (t - w.shown) * 9 > far;
        if c == 's' { shape3(CUBE, x, y, -0.8, S, S, 1.6, "#4fb4e0", WAVES); continue; }
        let pop = if lit { 0.6 + 1.4 * max(0.0, 1 - ((t - w.shown) * 9 - far) * 0.5) } else { 0.0 };
        shape3(BLOCK, x, y, 0.2 + pop, S - 0.2, S - 0.2, 2, if lit { if (i + i / COLS) % 2 == 0 { "#6fb4f5" } else { "#62a8ee" } } else if c == 'r' { "#cbb48c" } else if (i + i / COLS) % 2 == 0 { "#92d267" } else { "#88c95e" }, GRAIN);
        let z = 1.2 + pop;
        if c == 'r' { for d in 4 { let nx = i % COLS + [1, 0, -1, 0][d]; let ny = i / COLS + [0, 1, 0, -1][d]; if nx < 0 || ny < 0 || nx >= COLS || ny >= ROWS { continue; } let o = ground_at(ny * COLS + nx); if o == 'r' || o == 'c' { shape3(CUBE, x + [2.7, 0.0, -2.7, 0.0][d], y + [0.0, 2.7, 0.0, -2.7][d], z + 0.05, if d % 2 == 0 { 5.4 } else { 4.4 }, if d % 2 == 0 { 4.4 } else { 5.4 }, 0.3, if lit { "#d8e8ff" } else { "#f0dfb8" }); } } }
        else if c == 'w' { pine3(x - 2.6, y - 1.4, z, 0.52); pine3(x + 2.4, y - 2, z, 0.44); pine3(x + 0.4, y + 2.4, z, 0.5); }
        else if c == 'm' { shape3(PEAK, x, y, z + 5, 10, 9.4, 11, "#9a94a0", GRAIN); shape3(PEAK, x, y, z + 8.8, 3.7, 3.5, 4, "#ffffff"); }
        else if c == 'c' { shape3(BLOCK, x - 2, y - 1, z + 4, 4, 4.4, 8, "#fff0d6"); shape3(BLOCK, x + 2.4, y + 0.6, z + 2.6, 3.6, 4, 5.4, "#ffd9a0"); shape3(PEAK, x - 2, y - 1, z + 9.4, 5, 5.4, 3, "#ff5d5d"); shape3(PEAK, x + 2.4, y + 0.6, z + 6.3, 4.6, 5, 2.4, "#ff5d5d"); }
    }
    if w.len > 1 { for k in w.len - 1 { if w.go > 0 && k < ((t - w.go) * 6) as i64 { continue; } let a = w.path[k]; let b = w.path[k + 1]; if k == w.len - 2 { arrow3(at_x(a % COLS), at_y(a / COLS), at_x(b % COLS), at_y(b / COLS), 3.6, 2.6, "#ffef8a"); } else { rod3(at_x(a % COLS), at_y(a / COLS), 3.6, at_x(b % COLS), at_y(b / COLS), 3.6, 2.2, "#ffef8a", NEON); } } }
    let ok = w.left[w.cy * COLS + w.cx] >= 0;
    for e in 4 { let a = e * PI / 2; shape3(CUBE, at_x(w.cx) + S * 0.48 * cos(a), at_y(w.cy) + S * 0.48 * sin(a), 4, 0.9, S, 0.9, if ok { "#ffffff" } else { "#ff5d6c" }, NEON, a); }
    let go = w.go > 0;
    push3(at_x(w.x), at_y(w.y), 2.4, w.face, 0, 0, 0.95);
    if unit == 0 { var p = Pose {}; p.stride = if go { 1.0 } else { 0.0 }; p.phase = t * 3; push3(0, 0, 0, if go { 0.0 } else { PI / 2 }, 0, 0, 1.05); traveller3(p, "#ff4b5c", "#ffd24a", "#5a3428"); pop3(); }
    else if unit == 1 {
        for k in 2 { shape3(ROUND, 0, k * 6.4 - 3.2, 1.6, 9.6, 2.4, 3.2, "#39405e", GRAIN); for j in 4 { shape3(CUBE, -3.6 + ((j + (if go { t * 8 } else { 0.0 })) % 4) * 2.4, k * 6.4 - 3.2, 3.2, 1, 2.6, 0.4, "#59629c"); } }
        shape3(BLOCK, 0, 0, 3, 8.6, 5.4, 3, "#ff4b5c"); shape3(DRUM, -0.6, 0, 5.4, 5.4, 5.4, 2.8, "#ff6f7a"); rod3(1.6, 0, 5.6, 8, 0, 6, 1.4, "#ffd0c4"); shape3(DRUM, -1, 0, 7, 2.6, 2.6, 0.8, "#c9384e");
    } else {
        shape3(BLOCK, -1.4, 0, 4.2, 7, 5.4, 4.6, "#ff6f7a"); shape3(BLOCK, 3.6, 0, 3.4, 3.4, 5.2, 3.8, "#ff4b5c"); shape3(BLOCK, 4.4, 0, 4.4, 2, 4.4, 1.6, "#bfe9ff", METAL);
        for k in 6 { shape3(DRUM, -3.6 + (k / 2) * 3.6, (k % 2) * 5.6 - 2.8, 1.5, 3, 3, 1.4, "#22264a", 0, 0, PI / 2); }
    }
    pop3();
    finish3();
    // What is left in the purse when you get there.
    if w.go < 0 { for i in ALL { let rest = w.left[i]; if rest >= 0 && i != w.spot && (t - w.shown) * 9 > purse - rest { label_number(rest, 0, screen3(0, at_x(i % COLS) + 3.2, at_y(i / COLS) + 3.6, 2.6), screen3(1, at_x(i % COLS) + 3.2, at_y(i / COLS) + 3.6, 2.6) - 2, "#0f2350", 3.8, 1); } } }
    plate(["FOOT", "TANK", "TRUCK"][unit], 4, 3, 28, "#ff8d98");
    counter("POINTS", purse, 36, 3, 34);
    var count = 0;
    for n in w.left { if n >= 0 { count += 1; } }
    counter("IN REACH", count - 1, 74, 3, 40, "#8fc0ff");
    if t - w.no < 0.8 { plate("TOO FAR", 122, 3, 34, "#ff8d98"); }
}
