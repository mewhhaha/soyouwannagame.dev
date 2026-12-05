namespace cloth_cape_lesson;
import stage;
import kit;
import std;
import math;

// A cape is a grid of points joined by links that want to keep one length. Every step each
// point moves on its own (Verlet: its last move carries on, plus gravity and wind). Then the links
// are corrected, several times: each link pulls its two ends together or pushes them apart
// until it is the right length again. Fix the top row to the shoulders and the rest hangs.
// More correction rounds mean stiffer cloth, because each round undoes more of the stretch.

let RUN = 60.0;
let JUMP = 165.0;
let GRAVITY = 460.0;
let LOOP = 12.0;
let COLS = 9;
let ROWS = 9;
let COUNT = 81;
let DROP = 3.7;          // the length of a link running down the cape
let SHOULDERS = 31.0;    // how high the shoulders are above the feet
let GROUND = 78.0;

let LEVEL = [Solid { 0, 78, 160, 22 }];

struct World { body: Body = Body { x: 46, y: 78, w: 14, h: 40 } }
var w = World {};

// Where each point is now, and where it was one step ago.
var cx: f64[81] = [0.0; 81];
var cy: f64[81] = [0.0; 81];
var ox: f64[81] = [0.0; 81];
var oy: f64[81] = [0.0; 81];
var wind_on = true;
var rounds = 8;

// A link along the cape gets longer toward the hem, so the cape widens as it falls.
fn across(r: i64) -> f64 { return 2.2 + 0.3 * r; }

// Where the top row is pinned: spread along the shoulders.
fn pin_x(c: i64) -> f64 { return w.body.x + (c - (COLS - 1) / 2.0) * across(0); }
fn pin_y() -> f64 { return w.body.y - SHOULDERS; }

fn reset_cape() {
    for r in ROWS {
        for c in COLS {
            let i = r * COLS + c;
            cx[i] = w.body.x + (c - (COLS - 1) / 2.0) * across(r);
            cy[i] = pin_y() + r * DROP;
            ox[i] = cx[i];
            oy[i] = cy[i];
        }
    }
}

// The autopilot: run right, stop and let the cape swing, run left with a hop, and so on.
fn replay() -> Input {
    let t = sim_time() % LOOP;
    var dir = 0.0;
    if t >= 0.4 && t < 1.9 { dir = 1.0; }
    if t >= 3.6 && t < 5.4 { dir = -1.0; }
    if t >= 7.4 && t < 8.1 { dir = 1.0; }
    let jump = (t > 1.2 && t < 1.3) || (t > 4.5 && t < 4.6);
    return Input { x: dir, jump: jump };
}

// Pull one link back to its length. Both ends move half the error each, unless one is pinned.
fn fix_link(a: i64, b: i64, rest: f64) {
    let dx = cx[b] - cx[a];
    let dy = cy[b] - cy[a];
    let d = max(hypot(dx, dy), 0.0001);
    let k = (d - rest) / d * 0.5;
    let top_a = a < COLS;
    let top_b = b < COLS;
    let fa = if top_a { 0.0 } else if top_b { 2.0 } else { 1.0 };
    let fb = if top_b { 0.0 } else if top_a { 2.0 } else { 1.0 };
    cx[a] = cx[a] + dx * k * fa;
    cy[a] = cy[a] + dy * k * fa;
    cx[b] = cx[b] - dx * k * fb;
    cy[b] = cy[b] - dy * k * fb;
}

fn step_cloth(t: f64) {
    // 1. Every free point carries on with its last move, plus gravity and wind.
    for r in ROWS {
        for c in COLS {
            let i = r * COLS + c;
            if r == 0 { continue; }
            let vx = (cx[i] - ox[i]) * 0.995;
            let vy = (cy[i] - oy[i]) * 0.995;
            var ax = 0.0;
            var ay = GRAVITY;
            if wind_on {
                // A gust that comes and goes, a little different on every row so the hem ripples.
                let gust = 0.55 + 0.45 * sin(t * 1.7 + r * 0.45) + 0.25 * sin(t * 4.1 + c * 0.7 + r * 0.3);
                ax = 400.0 * gust;
                ay = ay - 140.0 * gust * r / ROWS;
            }
            ox[i] = cx[i];
            oy[i] = cy[i];
            cx[i] = cx[i] + vx + ax * STEP * STEP;
            cy[i] = cy[i] + vy + ay * STEP * STEP;
            // The ground stops the hem.
            if cy[i] > GROUND - 0.4 { cy[i] = GROUND - 0.4; }
        }
    }
    // 2. Pin the top row to the shoulders.
    for c in COLS {
        cx[c] = pin_x(c);
        cy[c] = pin_y();
        ox[c] = cx[c];
        oy[c] = cy[c];
    }
    // 3. Correct the links, over and over. Each round fixes some and spoils some,
    // and the more rounds there are the closer every link gets to its length.
    for round in rounds {
        for r in ROWS {
            for c in COLS {
                let i = r * COLS + c;
                if c + 1 < COLS { fix_link(i, i + 1, across(r)); }
                if r + 1 < ROWS { fix_link(i, i + COLS, DROP); }
                // Links that skip a point keep the cloth from crumpling into a heap.
                if c + 2 < COLS { fix_link(i, i + 2, across(r) * 2.0); }
                if r + 2 < ROWS { fix_link(i, i + 2 * COLS, DROP * 2.0); }
            }
        }
        for c in COLS {
            cx[c] = pin_x(c);
            cy[c] = pin_y();
        }
    }
    for i in COUNT {
        if cy[i] > GROUND - 0.4 { cy[i] = GROUND - 0.4; }
    }
}

fn step(ctrl: Pad) {
    var b .= w.body;
    b.vx = approach(b.vx, ctrl.x * RUN, 700 * STEP);
    if ctrl.jump_pressed && b.ground { b.vy = -JUMP; }
    b.vy += GRAVITY * STEP;
    move_body(b, LEVEL[..], STEP);
    if b.x > 150 { b.x = 150; }
    if b.x < 10 { b.x = 10; }
    step_cloth(sim_time());
}

// The cape, one patch at a time. The patches alternate in two shades, so you can see the cloth stretch.
fn draw_cape(mesh: bool) {
    for r in (ROWS - 1) {
        for c in (COLS - 1) {
            let a = r * COLS + c;
            let b = a + 1;
            let d = a + COLS;
            let e = d + 1;
            let dark = (r + c) % 2 == 0;
            quad(cx[a], cy[a], cx[b], cy[b], cx[e], cy[e], cx[d], cy[d], if dark { "#168f8a" } else { "#1ba39b" });
            // Patches that are squeezed get a fold shadow, stretched ones get lighter.
            let w0 = (across(r) + across(r + 1)) / 2.0;
            let rest = w0 * DROP;
            let area = abs((cx[b] - cx[a]) * (cy[d] - cy[a]) - (cx[d] - cx[a]) * (cy[b] - cy[a]));
            let ratio = area / rest;
            if ratio < 0.85 {
                opacity(min(0.6, (0.85 - ratio) * 1.4));
                quad(cx[a], cy[a], cx[b], cy[b], cx[e], cy[e], cx[d], cy[d], "#06302f");
                opacity(1);
            } else if ratio > 1.2 {
                opacity(min(0.5, (ratio - 1.2) * 0.5));
                quad(cx[a], cy[a], cx[b], cy[b], cx[e], cy[e], cx[d], cy[d], "#c6fff4");
                opacity(1);
            }
        }
    }
    // Gold trim along the hem.
    for c in (COLS - 1) {
        let a = (ROWS - 1) * COLS + c;
        line(cx[a], cy[a], cx[a + 1], cy[a + 1], "#f2c14e");
    }
    if mesh {
        for r in ROWS {
            for c in COLS {
                let i = r * COLS + c;
                if c + 1 < COLS { line(cx[i], cy[i], cx[i + 1], cy[i + 1], "#eafffb"); }
                if r + 1 < ROWS { line(cx[i], cy[i], cx[i + COLS], cy[i + COLS], "#eafffb"); }
            }
        }
        for i in COUNT {
            let pinned = i < COLS;
            ell(cx[i], cy[i], 0.8, 0.8, if pinned { "#ffd447" } else { "#0e0f26" });
        }
    }
}

// A round little knight seen from the front, with the cape hanging from its shoulders behind it.
// Drawn at 1.4 times its size, with the feet at (0, 0).
fn draw_figure() {
    let b = w.body;
    let stride = if b.ground && abs(b.vx) > 4 { sin(sim_time() * abs(b.vx) * 0.17) * 2.2 } else { 0.0 };
    let lift = if b.ground { 0.0 } else { 2.0 };
    save();
    translate(b.x, b.y);
    scale(1.4, 1.4);
    // Legs.
    ell(-2.6, -2.0 - max(stride, 0.0) - lift, 2.4, 2.2, "#2a2f5c");
    ell(2.6, -2.0 - max(-stride, 0.0) - lift, 2.4, 2.2, "#2a2f5c");
    // Body, belt and arms.
    ell(0, -11.0, 6.0, 8.5, "#3c4a9a");
    rect(-5.6, -8.4, 11.2, 1.6, "#f2c14e");
    ell(-6.2, -14.0, 2.4, 2.4, "#3c4a9a");
    ell(6.2, -14.0, 2.4, 2.4, "#3c4a9a");
    // Head: a round helmet with a visor slit, and the clasp at the neck.
    ell(0, -25.0, 5.6, 5.6, "#c9cfe8");
    rect(-3.6, -26.0, 7.2, 1.7, "#0e0f26");
    ell(0, -21.0, 2.0, 1.4, "#f2c14e");
    restore();
}

export "cloth-cape" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    rounds = clamp(number_control("rounds", 8) as i64, 1, 20);
    wind_on = toggle("wind");
    let mesh = toggle("mesh");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; reset_cape(); }
    for i in steps {
        step(tick(replay()));
    }

    rect(0, 0, 160, 100, "#252b5c");
    rect(0, 40, 160, 38, "#2f3670");
    ground(GROUND);
    draw_cape(mesh);
    draw_figure();
}
