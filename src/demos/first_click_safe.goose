namespace first_click_safe_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// Nobody wants to lose on the first click. So the mines are laid after it, anywhere but there.
// An empty tile then opens its neighbours too, and theirs, until numbers are all around.

let LOOP = 17.0;
let COLS = 13;
let ROWS = 8;
let ALL = 104;
let S = 11.0;

struct World {
    mine: bool[104] = [false; 104], open: f64[104] = [-1.0; 104], flag: f64[104] = [-1.0; 104],
    laid: bool = false, seed: i64 = 5, boom: f64 = -1, first: i64 = -1, opened: i64 = 0, think: f64 = 1.6, rounds: i64 = 0, won: f64 = -1, shut: f64 = 0,
}
var w = World {};

fn inside(x: i64, y: i64) -> bool { return x >= 0 && x < COLS && y >= 0 && y < ROWS; }
fn count(at: i64) -> i64 {
    var n = 0;
    for k in 9 {
        let x = at % COLS + k % 3 - 1;
        let y = at / COLS + k / 3 - 1;
        if inside(x, y) && w.mine[y * COLS + x] { n += 1; }
    }
    return n;
}

fn lay_mines(many: i64, first: i64, safe: bool) {
    var left = many;
    var tries = 0;
    // Without the rule, the replay shows the unlucky case.
    if !safe && !hand_live() { w.mine[first] = true; left -= 1; }
    while left > 0 && tries < 4000 {
        tries += 1;
        let at = (roll_dice(w.seed) * ALL) as i64;
        // The first tile and the eight around it stay free.
        let near_first = abs(at % COLS - first % COLS) <= 1 && abs(at / COLS - first / COLS) <= 1;
        if w.mine[at] || (safe && near_first) { continue; }
        w.mine[at] = true;
        left -= 1;
    }
    w.laid = true;
}

// Open a tile. With no mine around it, spread like water, one ring at a time.
fn open_tile(at: i64, spread: bool) {
    if w.open[at] >= 0 || w.boom >= 0 { return; }
    let now = hand.sim;
    if w.mine[at] { w.open[at] = now; w.boom = now; return; }
    var line: u8[104] = [0; 104];
    var from = 0;
    var to = 1;
    line[0] = at as u8;
    w.open[at] = now;
    while from < to {
        let here: i64 = line[from];
        from += 1;
        w.opened += 1;
        if count(here) != 0 || !spread { continue; }
        for k in 9 {
            let x = here % COLS + k % 3 - 1;
            let y = here / COLS + k / 3 - 1;
            if !inside(x, y) || w.open[y * COLS + x] >= 0 || to >= ALL { continue; }
            w.open[y * COLS + x] = w.open[here] + 0.06;
            line[to] = (y * COLS + x) as u8;
            to += 1;
        }
    }
}

// The replay reads the numbers like a person does. A number with that many shut tiles around it
// has only mines there, and a number whose mines are all marked has none left.
fn think(many: i64) {
    for pass in 2 {
        for at in ALL {
            if w.open[at] < 0 || w.mine[at] { continue; }
            let n = count(at);
            var shut = 0;
            var marked = 0;
            var pick = -1;
            for k in 9 {
                let x = at % COLS + k % 3 - 1;
                let y = at / COLS + k / 3 - 1;
                if !inside(x, y) { continue; }
                let i = y * COLS + x;
                if w.open[i] < 0 { shut += 1; if w.flag[i] >= 0 { marked += 1; } else { pick = i; } }
            }
            if pick < 0 { continue; }
            if pass == 0 && shut == n { w.flag[pick] = hand.sim; return; }
            if pass == 1 && marked == n { open_tile(pick, true); return; }
        }
    }
    // Nothing is certain. Take a tile that happens to be fine.
    for at in ALL { let i = (at * 37 + 11) % ALL; if w.open[i] < 0 && !w.mine[i] { open_tile(i, true); return; } }
}

fn click(at: i64, many: i64, safe: bool, spread: bool) {
    if !w.laid { w.first = at; lay_mines(many, at, safe); }
    if w.flag[at] < 0 { open_tile(at, spread); }
}

fn step(many: i64, safe: bool, spread: bool) {
    let now = hand.sim;
    w.shut += STEP;
    if w.boom < 0 && w.opened >= ALL - many && w.won < 0 { w.won = w.shut; }
    if (w.boom >= 0 && now - w.boom > 2.6) || (w.won >= 0 && w.shut - w.won > 3) {
        let seed = w.seed;
        let rounds = w.rounds + 1;
        w = World { seed: seed, rounds: rounds, .. };
        w.think = 1.0;
    }
    if hand_live() || w.boom >= 0 { return; }
    w.think -= STEP;
    if w.think <= 0 {
        if !w.laid { click([45, 71, 32][w.rounds % 3], many, safe, spread); w.think = 1.6; }
        else { think(many); w.think = 0.26; }
    }
}

fn at_x(c: f64) -> f64 { return 80 + (c - 6) * S; }
fn at_y(r: f64) -> f64 { return 54 + (r - 3.5) * S; }

export "first-click-safe" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let many = number_control("mines", 15) as i64;
    let safe = toggle("safe");
    let spread = toggle("spread");
    let steps, reset = hand_clock(time, dt, LOOP, press_x() >= 0);
    if reset { w = World {}; }
    let stop = hand.sim;
    hand.sim -= steps * STEP;
    for i in steps { hand.sim += STEP; step(many, safe, spread); }
    hand.sim = stop;
    let t = hand.sim;
    scene3(t, 0, 1.02, 1.0, "#cfe9d8", "#e8f4dc", 80, 53, 0, 400);
    let hx = floor((pick3(0, px, py, 4) - at_x(-0.5)) / S) as i64;
    let hy = floor((pick3(1, px, py, 4) - at_y(-0.5)) / S) as i64;
    if press_x() >= 0 && w.boom < 0 && w.won < 0 {
        let x = floor((pick3(0, press_x(), press_y(), 4) - at_x(-0.5)) / S) as i64;
        let y = floor((pick3(1, press_x(), press_y(), 4) - at_y(-0.5)) / S) as i64;
        if inside(x, y) { click(y * COLS + x, many, safe, spread); }
    }
    let over = w.boom >= 0;
    // A garden bed with turf squares.
    meadow3(t, 44, "#86c95f", "#77bb55", "#9bd670");
    shape3(ROUND, 80, 54, -1, COLS * S + 9, ROWS * S + 9, 5, "#a8693f", GRAIN);
    shape3(BLOCK, 80, 54, 0.6, COLS * S + 1, ROWS * S + 1, 3, "#8a5636", GRAIN);
    let burst = if over { t - w.boom } else { -1.0 };
    for i in ALL {
        let c = i % COLS;
        let r = i / COLS;
        let x = at_x(c);
        let y = at_y(r);
        let even = (c + r) % 2 == 0;
        let since = t - w.open[i];
        if w.open[i] >= 0 && since > 0 {
            shape3(BLOCK, x, y, 1.9, S - 0.3, S - 0.3, 1, if even { "#e6c899" } else { "#dcbb88" }, GRAIN);
            let u = since / 0.45;
            // The turf hops out of its square.
            if u < 1 { push3(x + 4 * u, y, 5 + 26 * u * (1 - u), u * 3, u * 5, 0, 1 - u); shape3(BLOCK, 0, 0, 0, S - 0.6, S - 0.6, 4, "#7ccf55", GRAIN); pop3(); }
            if w.mine[i] {
                shape3(BALL, x, y, 5, 7, 7, 7, "#2b2f4e", METAL);
                for k in 6 { let a = k * PI / 3; rod3(x, y, 5, x + 4.8 * cos(a), y + 4.8 * sin(a), 5 + (k % 2) * 2.0, 0.6, "#59627c", METAL); }
                burst3(x, y, 7, since / 0.8, 34, "#ffb03d", 22);
            }
        } else {
            let lift = if c == hx && r == hy && hover && !over { 1.4 } else { 0.0 };
            shape3(BLOCK, x, y, 3.6 + lift, S - 0.4, S - 0.4, 5, if even { "#7ccf55" } else { "#6fc24a" }, GRAIN);
            shape3(CONE, x - 3, y + 2, 6.8 + lift, 0.8, 0.8, 2, "#a2e070");
            if over && w.mine[i] && burst > 0.25 { shape3(BALL, x, y, 8, 6, 6, 6, "#2b2f4e", METAL); }
            if w.flag[i] >= 0 {
                let up = min((t - w.flag[i]) / 0.15, 1.0);
                rod3(x, y, 6, x, y, 6 + 8 * up, 0.5, "#f4f6ff");
                shape3(WEDGE, x + 2.2, y, 6 + 6.4 * up, 5, 5, 0.6, "#ff4b5c", 0, 0, PI / 2);
            }
        }
    }
    if w.first >= 0 && w.open[w.first] >= 0 && t - w.open[w.first] < 2.2 {
        // The square that no mine may touch.
        let x = at_x(w.first % COLS);
        let y = at_y(w.first / COLS);
        if safe { for e in 4 { let a = e * PI / 2; shape3(CUBE, x + S * 1.5 * cos(a), y + S * 1.5 * sin(a), 7, 1, S * 3 + 1, 1, "#fff6c4", NEON, a); } }
        else { ring3(x, y, 7, S * 0.6, 1, "#ff4b5c"); }
    }
    finish3();
    let inks = ["#ffffff", "#2f6fe0", "#2a8f4e", "#e0343f", "#6a3fc0", "#a8431f", "#1f8f9a", "#333344", "#666677"];
    for i in ALL {
        if w.open[i] < 0 || t - w.open[i] < 0.25 || w.mine[i] { continue; }
        let n = count(i);
        if n > 0 { number3(n, 0, at_x(i % COLS), at_y(i / COLS), 2.6, 7.4, inks[n]); }
    }
    counter("MINES", many, 4, 3, 36, "#ff8d98");
    counter("OPEN", w.opened, 120, 3, 36, "#7df7a8");
    if over { plate("BOOM", 62, 3, 36, "#ff8d98"); } else if w.won >= 0 { plate("CLEARED", 58, 3, 44, "#7df7a8"); }
}
