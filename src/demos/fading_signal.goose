namespace fading_signal_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// Power leaves the lever at full strength and loses one for every tile of dust. After enough
// tiles nothing is left. A repeater takes whatever arrives and sends it on at full strength.

let LOOP = 24.0;
let COLS = 15;
let ROWS = 9;
let ALL = 135;
let S = 10.0;

// Tiles: . nothing, d dust, r repeater, L lever, O lamp, D door
let PLAN = "...............\n.Ldddddddddd...\n...........d...\n..Odddd....dO..\n......d....d...\n......dddddd...\n......d........\n......dddddddD.\n...............";
struct World { tile: u8[135] = [0; 135], power: i64[135] = [0; 135], lit: f64[135] = [-9.0; 135], on: bool = true, cx: i64 = 7, cy: i64 = 1, x: f64 = 7, y: f64 = 1, tick: f64 = 0, flipped: f64 = -9, put: f64 = -9 }
var w = World {};

fn start() { w = World {}; for r in ROWS { for c in COLS { w.tile[r * COLS + c] = PLAN[r * (COLS + 1) + c]; } } w.on = false; }
fn side(i: i64, d: i64) -> i64 {
    let x = i % COLS + [1, 0, -1, 0][d]; let y = i / COLS + [0, 1, 0, -1][d];
    return if x < 0 || y < 0 || x >= COLS || y >= ROWS { -1 } else { y * COLS + x };
}

// One round: every tile looks at its strongest neighbour. News travels one tile a round.
fn spread(full: i64, boosts: bool) {
    var next = [0; 135];
    for i in ALL {
        let c = w.tile[i];
        if c == '.' { continue; }
        if c == 'L' { next[i] = if w.on { full + 1 } else { 0 }; continue; }
        var most = 0;
        for d in 4 { let k = side(i, d); if k < 0 { continue; } let o = w.tile[k]; if o == 'O' || o == 'D' || o == '.' { continue; } if c == 'r' && w.power[k] >= w.power[i] && o == 'd' && w.power[i] > 0 && w.lit[k] > w.lit[i] { continue; } most = max(most, w.power[k]); }
        if c == 'r' && boosts {
            // Only a neighbour that was powered first can feed a repeater, or it would feed itself.
            var fed = false;
            for d in 4 { let k = side(i, d); if k < 0 || w.tile[k] == '.' { continue; } if w.power[k] > 0 && (w.power[i] == 0 || w.lit[k] < w.lit[i]) { fed = true; } }
            next[i] = if fed && w.on { full + 1 } else { 0 };
        } else { next[i] = max(most - 1, 0); }
    }
    for i in ALL { if next[i] > 0 && w.power[i] == 0 { w.lit[i] = sim_time(); } if next[i] == 0 { w.lit[i] = -9; } w.power[i] = next[i]; }
}

fn step(ctrl: Pad, was: Input, full: i64, boosts: bool) {
    if ctrl.x != 0 && was.x != ctrl.x { w.cx = clamp(w.cx + ctrl.x as i64, 0, COLS - 1); }
    if ctrl.y != 0 && was.y != ctrl.y { w.cy = clamp(w.cy + ctrl.y as i64, 0, ROWS - 1); }
    w.x += (w.cx - w.x) * 16 * STEP; w.y += (w.cy - w.y) * 16 * STEP;
    if ctrl.action_pressed || ctrl.jump_pressed {
        let i = w.cy * COLS + w.cx;
        let c = w.tile[i];
        if c == 'L' { w.on = !w.on; w.flipped = sim_time(); }
        else if c == 'd' { w.tile[i] = 'r'; w.put = sim_time(); }
        else if c == 'r' { w.tile[i] = '.'; w.power[i] = 0; w.put = sim_time(); }
        else if c == '.' { w.tile[i] = 'd'; w.power[i] = 0; w.put = sim_time(); }
    }
    w.tick += STEP;
    if w.tick > 0.07 { w.tick -= 0.07; spread(full, boosts); }
}

struct Order { x: i64, y: i64 }
// Throw the lever, see where it dies, then put in two repeaters.
let ORDERS = [Order { 1, 1 }, Order { 11, 3 }, Order { 6, 5 }];
var leg = 0;
var free_at = 0.0;
fn pilot(t: f64) -> Input {
    if t < 0.1 { leg = 0; free_at = 0.4; }
    if leg >= 3 || t < free_at || (t % 0.2) > 0.1 { return Input {}; }
    let o = ORDERS[leg];
    if w.cx != o.x { return Input { x: if o.x > w.cx { 1.0 } else { -1.0 }, .. }; }
    if w.cy != o.y { return Input { y: if o.y > w.cy { 1.0 } else { -1.0 }, .. }; }
    leg += 1; free_at = t + 3.4;
    return Input { action: true };
}

fn at_x(c: f64) -> f64 { return 80 + (c - 7) * S; }
fn at_y(r: f64) -> f64 { return 54 + (r - 4) * S; }

export "fading-signal" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let full = number_control("full", 15) as i64;
    let boosts = toggle("boosts");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); }
    for i in steps { let was = clock.prev; step(tick(pilot(sim_time())), was, full, boosts); }
    let t = sim_time();
    scene3(t, 0, 0.98, 1.0, "#171a34", "#2e3560", 80, 54, 0, 420);
    night3(0.5);
    shape3(BLOCK, 80, 50, -12, 700, 600, 6, "#242a4c", GRAIN);
    for i in ALL {
        let c = i % COLS; let r = i / COLS;
        let x = at_x(c); let y = at_y(r);
        let u = scenic_seed(i * 3.0);
        shape3(CUBE, x, y, -5, S - 0.2, S - 0.2, 10, if u < 0.33 { "#8a90a8" } else if u < 0.66 { "#838aa2" } else { "#9197ae" }, GRAIN);
        let k = w.tile[i];
        if k == '.' { continue; }
        let p = w.power[i];
        let v = p * 1.0 / (full + 1);
        if k == 'd' || k == 'r' {
            // Lines of dust to every neighbour that belongs to the circuit.
            let c = if p == 0 { "#5a2430" } else if v > 0.75 { "#ff3b3b" } else if v > 0.5 { "#e83232" } else if v > 0.25 { "#c42a30" } else { "#9a2430" };
            for d in 4 { let n = side(i, d); if n < 0 || w.tile[n] == '.' { continue; } shape3(CUBE, x + [2.5, 0.0, -2.5, 0.0][d], y + [0.0, 2.5, 0.0, -2.5][d], 0.5, if d % 2 == 0 { 5.0 } else { 1.6 + 1.6 * v }, if d % 2 == 0 { 1.6 + 1.6 * v } else { 5.0 }, 0.9, c, if p > 0 { NEON } else { 0.0 }); }
            shape3(DRUM, x, y, 0.6, 3.4 + 1.6 * v, 3.4 + 1.6 * v, 1, c, if p > 0 { NEON } else { 0.0 });
            if p > 0 && t - w.lit[i] < 0.25 { shape3(GEM, x, y, 5, 4, 4, 4, "#fff0c4", NEON); }
        }
        if k == 'r' {
            shape3(BLOCK, x, y, 1.6, 8, 8, 2.4, "#d8dcec"); shape3(CUBE, x, y, 3, 6, 1.4, 0.6, if p > 0 { "#ff4b4b" } else { "#7a3a44" }, if p > 0 { NEON } else { 0.0 });
            for s in 2 { shape3(DRUM, x - 2.2 + s * 4.4, y, 4.4, 1.4, 1.4, 4, "#9a6a3c"); shape3(BALL, x - 2.2 + s * 4.4, y, 6.8, 2.4, 2.4, 2.4, if p > 0 { "#ff5d4a" } else { "#5a2430" }, if p > 0 { NEON } else { 0.0 }); }
        }
        if k == 'L' { shape3(BLOCK, x, y, 1.6, 8, 8, 3.4, "#5b6280", GRAIN); let a = if w.on { 0.6 } else { -0.6 }; rod3(x, y, 2, x + 9 * sin(a), y, 2 + 9 * cos(a), 1.7, "#b5713c"); shape3(BALL, x + 9 * sin(a), y, 2 + 9 * cos(a), 3.6, 3.6, 3.6, if w.on { "#ff4b4b" } else { "#d8dcec" }, if w.on { NEON } else { 0.0 }); }
        if k == 'O' {
            let on = p > 0;
            shape3(BLOCK, x, y, 5, 9.4, 9.4, 10, if on { "#ffd76a" } else { "#6a4a38" }, if on { NEON } else { GRAIN });
            for e in 4 { let a = e * PI / 2 + PI / 4; shape3(CUBE, x + 6.4 * cos(a), y + 6.4 * sin(a), 5, 1.4, 1.4, 11, "#8a5a34"); }
            shape3(BLOCK, x, y, 10.6, 10.6, 10.6, 1.4, "#8a5a34");
            if on { torch3(x, y + 5, 14, 0, 2 * PI, 62, "#ffc96a", 1.0); }
        }
        if k == 'D' {
            // The door rises when power arrives.
            let up = if p > 0 { min(1.0, (t - w.lit[i]) * 2) } else { 0.0 };
            for s in 2 { shape3(BLOCK, x, y - 6 + s * 12.0, 8, 6, 3, 17, "#a8aec4", GRAIN); }
            shape3(BLOCK, x, y, 17, 7, 16, 3, "#c2c8da", GRAIN); shape3(BLOCK, x, y, 7 + 9 * up, 2.4, 9.4, 14, "#c98a48", GRAIN);
            if up > 0.5 { torch3(x + 8, y, 10, 0, 2 * PI, 40, "#7dffb0", 0.9); }
        }
    }
    for e in 4 { let a = e * PI / 2; shape3(CUBE, at_x(w.x) + S * 0.5 * cos(a), at_y(w.y) + S * 0.5 * sin(a), 1.4, 0.9, S, 0.9, "#ffffff", NEON, a); }
    if t - w.put < 0.4 { burst3(at_x(w.cx), at_y(w.cy), 4, (t - w.put) / 0.4, 10, "#ffb0a0", 8); }
    if w.on { torch3(at_x(1), at_y(1) + 4, 12, 0, 2 * PI, 46, "#ff7a5a", 0.9); }
    for k in 3 { torch3([30.0, 84.0, 136.0][k], [70.0, 60.0, 64.0][k], 40, 0, 2 * PI, 90, "#b8c4ff", 0.7); }
    finish3();
    for i in ALL { let k = w.tile[i]; if k == 'd' && w.power[i] > 0 { label_number(w.power[i], 0, screen3(0, at_x(i % COLS) + 2.8, at_y(i / COLS) + 3.6, 1), screen3(1, at_x(i % COLS) + 2.8, at_y(i / COLS) + 3.6, 1) - 2, "#ffffff", 3.8, 1); } }
    var lamps = 0; var links = 0;
    for i in ALL { if (w.tile[i] == 'O' || w.tile[i] == 'D') && w.power[i] > 0 { lamps += 1; } if w.tile[i] == 'r' { links += 1; } }
    counter("WORKING", lamps, 4, 3, 40, "#7df7a8");
    counter("REPEATERS", links, 48, 3, 44);
    let at_cursor = w.power[w.cy * COLS + w.cx];
    counter("POWER HERE", min(at_cursor, full), 104, 3, 52, "#ff9a8a");
}
