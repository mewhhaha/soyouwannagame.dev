namespace culture_borders_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// Nobody draws the border. Every city pours culture over the tiles around it, each tile keeps a
// count for every side, and it belongs to whoever has the most there.

let LOOP = 26.0;
let COLS = 15;
let ROWS = 9;
let ALL = 135;
let S = 10.0;

struct City { x: i64, y: i64, side: i64, power: f64, level: i64 }
struct World {
    cities: City[4] = [City { 3, 4, 0, 3, 1 }, City { 11, 2, 1, 3, 1 }, City { 10, 7, 2, 3, 1 }, City { 6, 7, 0, 2, 1 }],
    sum: f64[3][135] = [[0.0; 3]; 135], owner: i64[135] = [-1; 135], turned: f64[135] = [-9.0; 135], pick: i64 = 0, built: f64 = -9, tick: f64 = 0,
}
var w = World {};
fn at_x(c: f64) -> f64 { return 80 + (c - 7) * S; }
fn at_y(r: f64) -> f64 { return 54 + (r - 4) * S; }
fn water(x: i64, y: i64) -> bool { return hypot(x - 7.4, (y - 2.2) * 1.3) < 1.5 || (x == 14 && y > 5) || (x == 0 && y < 2); }

fn spread(reach: f64, keeps: bool) {
    for i in ALL {
        let x = i % COLS;
        let y = i / COLS;
        if !keeps { w.sum[i] = [0.0, 0.0, 0.0]; }
        for c in w.cities {
            let d = hypot(x - c.x * 1.0, y - c.y * 1.0);
            // A stronger city reaches further, and gives less the further away a tile is.
            let far = reach + sqrt(c.power);
            if d < far { w.sum[i][c.side] += c.power * (1 - d / far) * 0.1; }
        }
        var best = -1;
        var most = 0.01;
        for s in 3 { if w.sum[i][s] > most { most = w.sum[i][s]; best = s; } }
        if best != w.owner[i] { w.owner[i] = best; w.turned[i] = sim_time(); }
    }
}

fn step(ctrl: Pad, was: Input, reach: f64, keeps: bool) {
    if ctrl.x != 0 && was.x != ctrl.x { w.pick = (w.pick + ctrl.x as i64 + 4) % 4; }
    if ctrl.action_pressed || ctrl.jump_pressed {
        var c .= w.cities[w.pick];
        if c.level < 5 { c.level += 1; c.power *= 1.9; w.built = sim_time(); }
    }
    w.tick += STEP;
    if w.tick > 0.1 { w.tick -= 0.1; spread(reach, keeps); }
}

let TAPS = [[4.0, 0, 1], [5.0, 0, 1], [8.8, 1, 0], [9.4, 0, 1], [10.4, 0, 1], [11.4, 0, 1], [15.6, 1, 0], [16.2, 0, 1], [17.2, 0, 1], [18.2, 0, 1], [19.2, 0, 1]];
fn pilot(t: f64) -> Input {
    for k in TAPS { if t >= k[0] && t < k[0] + 0.12 { return Input { x: k[1], action: k[2] > 0.5, .. }; } }
    return Input {};
}

let FLAG = ["#ff4b5c", "#3f8bff", "#ffc93c"];
let LAND = ["#e88a7c", "#7fa8e0", "#e6cf74"];

export "culture-borders" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let reach = number_control("reach", 3);
    let keeps = toggle("keeps");
    let shown = toggle("counts");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { let was = clock.prev; step(tick(pilot(sim_time())), was, reach, keeps); }
    let t = sim_time();
    scene3(t, 0, 1.0, 1.0, "#8fd0ec", "#cfeef2", 80, 53, 0, 420);
    shape3(BLOCK, 80, 50, -8, 700, 600, 6, "#3fa0cc", WAVES);
    shape3(BLOCK, 80, 54, -3, COLS * S + 4, ROWS * S + 4, 5, "#c9a26a", GRAIN);
    var held = [0, 0, 0];
    for i in ALL {
        let c = i % COLS;
        let r = i / COLS;
        let x = at_x(c);
        let y = at_y(r);
        let o = w.owner[i];
        if water(c, r) { shape3(CUBE, x, y, -0.8, S, S, 1.4, "#4fb4de", WAVES); if o >= 0 { held[o] += 1; } continue; }
        let hop = max(0.0, 1 - (t - w.turned[i]) / 0.35);
        shape3(BLOCK, x, y, 0.4 + 2 * hop * (1 - hop) * 4, S - 0.2, S - 0.2, 2, if o < 0 { if (c + r) % 2 == 0 { "#a9d67e" } else { "#9dcc72" } } else { LAND[o] }, GRAIN);
        if o >= 0 { held[o] += 1; }
        let u = scenic_seed(i * 3.3);
        var city = false;
        for k in w.cities { if abs(k.x - c) <= 0 && abs(k.y - r) <= 0 { city = true; } }
        if city { continue; }
        if u < 0.16 { pine3(x - 2, y, 1.4, 0.5); pine3(x + 2.4, y + 1.6, 1.4, 0.42); }
        else if u < 0.26 { shape3(PEAK, x, y, 4.4, 8.4, 8.4, 8, "#a59f94", GRAIN); shape3(PEAK, x, y, 7.1, 3.2, 3.2, 3, "#ffffff"); }
        else if u < 0.36 { for k in 4 { shape3(BLOCK, x - 3 + k * 2, y, 2, 1.1, 7, 1.4, "#f0d264"); } }
        else if shown && o >= 0 {
            // Three little bars: what each side has poured here.
            var top = 0.01;
            for s in 3 { top = max(top, w.sum[i][s]); }
            for s in 3 { let h = 5 * w.sum[i][s] / top; if h > 0.1 { shape3(CUBE, x - 2.2 + s * 2.2, y + 2, 1.4 + h / 2, 1.7, 1.7, h, FLAG[s]); } }
        }
    }
    // A fence wherever two neighbours belong to different sides.
    for i in ALL {
        let c = i % COLS;
        let r = i / COLS;
        let o = w.owner[i];
        for d in 2 {
            let nc = c + 1 - d;
            let nr = r + d;
            let other = if nc < COLS && nr < ROWS { w.owner[nr * COLS + nc] } else { -1 };
            if other == o { continue; }
            let x = at_x(c) + (if d == 0 { S / 2 } else { 0.0 });
            let y = at_y(r) + (if d == 1 { S / 2 } else { 0.0 });
            for s in 2 {
                let who = if s == 0 { o } else { other };
                if who < 0 { continue; }
                let off = (s * 2 - 1.0) * 0.7;
                shape3(CUBE, x + (if d == 0 { off } else { 0.0 }), y + (if d == 1 { off } else { 0.0 }), 2, if d == 0 { 1.1 } else { S + 0.6 }, if d == 0 { S + 0.6 } else { 1.1 }, 1.6, FLAG[who], NEON);
            }
        }
    }
    for c, i in w.cities {
        let x = at_x(c.x);
        let y = at_y(c.y);
        push3(x, y, 1.4, 0, 0, 0, 0.62 + 0.05 * c.level);
        shape3(DRUM, 0, 0, 0.8, 15, 15, 2, "#efe6d4", GRAIN);
        shape3(BLOCK, 0, -1.4, 5.4, 6, 5, 9, "#f7f0e2"); shape3(PEAK, 0, -1.4, 12, 7.6, 6.4, 5, FLAG[c.side]);
        for k in 4 { shape3(BLOCK, -5 + (k % 2) * 10, 1 + (k / 2) * 3.4, 3.4, 3.6, 3, 4.4, "#f2e4c8"); shape3(PEAK, -5 + (k % 2) * 10, 1 + (k / 2) * 3.4, 6.6, 4.6, 4, 2.6, FLAG[c.side]); }
        // One golden column for each monument.
        for k in c.level - 1 { let a = 0.5 + k * 0.7; rod3(8.4 * cos(a), 8.4 * sin(a), 1, 8.4 * cos(a), 8.4 * sin(a), 11, 0.9, "#ffe08a", METAL); shape3(BALL, 8.4 * cos(a), 8.4 * sin(a), 12, 3, 3, 3, "#ffd24a", NEON); }
        pop3();
        if i == w.pick { ring3(x, y, 3.4, 7.4, 1, "#ffffff"); if t - w.built < 1.2 { ring3(x, y, 3, 7 + 26 * (t - w.built), 1.4 * (1.2 - (t - w.built)), FLAG[c.side]); burst3(x, y, 10, (t - w.built) / 0.7, 16, "#ffe27a", 12); } }
    }
    finish3();
    for s in 3 { counter(["RED", "BLUE", "GOLD"][s], held[s], 4 + s * 38.0, 3, 34, ["#ff8d98", "#8fc0ff", "#ffe27a"][s]); }
    counter("LEVEL", w.cities[w.pick].level, 124, 3, 32, ["#ff8d98", "#8fc0ff", "#ffe27a"][w.cities[w.pick].side]);
}
