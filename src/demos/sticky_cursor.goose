namespace sticky_cursor_lesson;
import stage;
import kit;
import std;
import math;

let TOP_SPEED = 130.0;   // cursor speed at full stick, in stage units per second
let REACT = 0.25;        // how long the autopilot takes to let go once it sees the button
let LOOP = 11.0;
let TARGETS = [1, 5, 7, 3];
let WORDS = ["MAP", "GEAR", "SKILLS", "QUESTS", "ARMOR", "SHIPS", "SOCIAL", "SHOP"];

fn bx(i: i64) -> f64 { 15.0 + (i % 4) * 34.0 }
fn by(i: i64) -> f64 { 18.0 + (i / 4) * 22.0 }
let BW = 28.0;
let BH = 15.0;

struct World {
    x: f64 = 80, y: f64 = 62, speed: f64 = 0,
    sx: f64 = 0, sy: f64 = 0,
    phase: i64 = 0, target: i64 = 0, timer: f64 = 0, dx: f64 = 0, dy: f64 = 0,
    misses: i64 = 0, clicks: i64 = 0, clicked: f64 = -9,
    count: i64 = 0,
    speeds: f64[90] = [0.0; 90],       // the last stretch of cursor speed, for the graph
    trail_x: f64[40] = [0.0; 40],      // where the cursor has been
    trail_y: f64[40] = [0.0; 40],
}
var w = World {};

// The button under the cursor, or -1.
fn button_at(x: f64, y: f64) -> i64 {
    for i in 8 {
        if x >= bx(i) && x <= bx(i) + BW && y >= by(i) && y <= by(i) + BH { return i; }
    }
    return -1;
}

// A player who steers at a button, lets go a moment after they see the cursor on it,
// and nudges back if they went past.
fn autopilot() -> Input {
    let t = TARGETS[w.target];
    let cx = bx(t) + BW / 2;
    let cy = by(t) + BH / 2;
    let len = max(0.001, hypot(cx - w.x, cy - w.y));
    let over = button_at(w.x, w.y) == t;
    if w.phase == 0 {
        if over {
            w.phase = 1;
            w.timer = 0;
        } else {
            w.dx = (cx - w.x) / len;
            w.dy = (cy - w.y) / len;
            return Input { x: w.dx, y: w.dy };
        }
    }
    if w.phase == 1 {
        // Reaction time: the stick is still held for a moment after the button appears.
        w.timer += STEP;
        if w.timer >= REACT {
            w.phase = 2;
            w.timer = 0;
        }
        return Input { x: w.dx, y: w.dy };
    }
    if w.phase == 2 {
        w.timer += STEP;
        if w.timer >= 0.35 {
            w.timer = 0;
            if over {
                w.phase = 3;
                w.clicks += 1;
                w.clicked = sim_time();
            } else {
                w.phase = 4;
                w.misses += 1;
            }
        }
        return Input {};
    }
    if w.phase == 4 {
        if over {
            w.phase = 3;
            w.timer = 0;
            w.clicks += 1;
            w.clicked = sim_time();
            return Input {};
        }
        return Input { x: (cx - w.x) / len * 0.4, y: (cy - w.y) / len * 0.4 };
    }
    w.timer += STEP;
    if w.timer >= 0.5 {
        w.phase = 0;
        w.target = (w.target + 1) % 4;
    }
    return Input {};
}

fn step(ctrl: Pad, grip: f64) {
    var sx = ctrl.x;
    var sy = ctrl.y;
    let m = hypot(sx, sy);
    if m > 1 {
        sx = sx / m;
        sy = sy / m;
    }
    // The trick: over a button the same stick moves the cursor more slowly.
    let slow = if button_at(w.x, w.y) >= 0 { 1.0 - grip } else { 1.0 };
    let vx = sx * TOP_SPEED * slow;
    let vy = sy * TOP_SPEED * slow;
    w.x = clamp(w.x + vx * STEP, 2.0, 158.0);
    w.y = clamp(w.y + vy * STEP, 2.0, 66.0);
    w.speed = hypot(vx, vy);
    w.sx = sx;
    w.sy = sy;
    w.count += 1;
    if w.count % 3 == 0 {
        for i in 89 { w.speeds[i] = w.speeds[i + 1]; }
        w.speeds[89] = w.speed;
    }
    if w.count % 6 == 0 {
        for i in 39 {
            w.trail_x[i] = w.trail_x[i + 1];
            w.trail_y[i] = w.trail_y[i + 1];
        }
        w.trail_x[39] = w.x;
        w.trail_y[39] = w.y;
    }
}

// ---- drawing ----

let CANDY = ["#5ab4ff", "#ffb03c", "#c08bff", "#ff8a5c", "#5fdca4", "#6f8dff", "#ff7fb8", "#ffd23c"];

// A small model for each menu entry, about seven units across.
fn model(i: i64, t: f64) {
    if i == 0 {
        shape3(BALL, 0, 0, 0, 7.4, 7.4, 7.4, "#3f9cf0", PLANET, t * 0.8);
        hoop3(0, 0, 0, 4.8, 0.5, "#ffd76a", METAL);
    } else if i == 1 {
        for k in 6 { shape3(BLOCK, 3 * cos(k * 1.047 + t * 0.5), 3 * sin(k * 1.047 + t * 0.5), 0, 2.4, 2, 2.4, "#ffffff", METAL, k * 1.047 + t * 0.5); }
        shape3(DRUM, 0, 0, 0, 6, 6, 2.4, "#ffffff", METAL);
        shape3(DRUM, 0, 0, 0.4, 2.4, 2.4, 2.4, "#5a4a7a");
    } else if i == 2 {
        for k in 5 { shape3(GEM, 2.1 * cos(k * 1.257 + t * 0.6), 2.1 * sin(k * 1.257 + t * 0.6), 0, 5.6, 2.6, 3, "#ff9a2f", 0, k * 1.257 + t * 0.6); }
    } else if i == 3 {
        rod3(-4.4, 0, 0, 4.4, 0, 0, 1.4, "#fff1d0");
        for s in 2 { shape3(BALL, s * 9 - 4.5, 0, 0, 2, 2, 2, "#c9502f"); }
        shape3(ROUND, 0, 2.2, -1, 7.4, 4.4, 0.7, "#fff8e4");
        for k in 2 { shape3(BLOCK, 0, 1.6 + k * 1.4, -0.5, 5, 0.5, 0.4, "#a07a5a"); }
    } else if i == 4 {
        shape3(ROUND, 0, -0.8, 0, 7, 5, 2.4, "#e4ecff", METAL);
        shape3(CONE, 0, 2.6, 0, 6.4, 2.4, 4, "#e4ecff", METAL, 0, -PI / 2);
        shape3(BLOCK, 0, 0, 1, 1.4, 6, 1, "#ff5f7c");
        shape3(BLOCK, 0, -0.6, 1, 5.4, 1.4, 1, "#ff5f7c");
    } else if i == 5 {
        push3(0, 0, 1, 0.5 + 0.15 * sin(t * 2));
        rod3(-3, 0, 0, 2.4, 0, 0, 1.7, "#ffffff");
        shape3(CONE, 4, 0, 0, 3.4, 3.4, 3.6, "#ff5f7c", 0, 0, 0, PI / 2);
        for s in 2 { shape3(WEDGE, -2.4, s * 5 - 2.5, 0, 3, 2.4, 1, "#ff5f7c"); }
        shape3(BALL, 0.8, 0, 1.4, 2, 2, 1.4, "#5ad4ff");
        shape3(ROCK, -4.6, 0, 0, 3 + sin(t * 20), 2, 2, "#ffd23c", NEON);
        pop3();
    } else if i == 6 {
        for s in 2 {
            shape3(ROUND, s * 5 - 2.5, 1.6, 0, 4.6, 3.6, 3, if s == 0 { "#ffffff" } else { "#7a4fd8" });
            shape3(BALL, s * 5 - 2.5, -1.4, 1, 3.8, 3.8, 3.8, "#ffd9b0");
        }
    } else {
        shape3(BALL, 0, 0.8, 0, 7.4, 6.6, 5, "#c9803c");
        shape3(CONE, 0, -3, 0, 4, 4, 3.4, "#c9803c", 0, 0, -PI / 2);
        shape3(DRUM, 0, 1, 2.6, 3.8, 3.8, 0.8, "#ffe27a", METAL);
    }
}

fn button(i: i64, lit: bool, goal: bool, pressed: bool, t: f64) {
    let x = bx(i) + BW / 2;
    let y = by(i) + BH / 2;
    let z = if pressed { 0.4 } else if lit { 3.4 } else { 2.0 };
    shape3(ROUND, x, y, 0.4, BW + 2, BH + 2, 2, "#1c1654");
    shape3(ROUND, x, y, z, BW, BH, 5, if pressed { "#5dffb0" } else { CANDY[i] });
    shape3(ROUND, x, y - 0.6, z + 2.4, BW - 3, BH - 3.4, 0.8, if lit { "#ffffff" } else { "#fff4e4" });
    push3(x - 8.6, y - 0.4, z + 5.4 + (if lit { sin(t * 5) } else { 0.0 }), 0, 0, 0, 1.05);
    model(i, t);
    pop3();
    if goal {
        // A dashed gold frame marks the target.
        for k in 7 { for s in 2 { shape3(ROUND, bx(i) + 2 + k * 4, y + (s * 2 - 1.0) * (BH / 2 + 2.2), 2.4, 2.4, 1, 1, "#ffe03c", NEON); } }
        for k in 4 { for s in 2 { shape3(ROUND, x + (s * 2 - 1.0) * (BW / 2 + 2.2), by(i) + 1.8 + k * 3.8, 2.4, 1, 2.2, 1, "#ffe03c", NEON); } }
    }
}

fn desk() {
    shape3(BLOCK, 80, 50, -4, 260, 180, 6, "#5a4fc0");
    shape3(ROUND, 80, 37.5, -1.6, 150, 50, 4, "#392f8c");
    // Rows of studs, like a building toy.
    for i in 108 {
        let sx = -4 + (i % 18) * 10.0;
        let sy = (i / 18) * 10.0 + (if i / 18 > 0 { 54.0 } else { 4.0 });
        shape3(DRUM, sx, sy, -0.6, 5.4, 5.4, 1.4, "#6a5fd0");
    }
}

// A white glove. The tip of its finger is the cursor.
fn glove(press: bool) {
    push3(w.x, w.y, if press { 7.0 } else { 9.6 }, 0.35, 0, 0, 0.82);
    rod3(0, 0.8, 0, 0, 6.4, 1.6, 1.3, "#ffffff");
    shape3(BALL, 0, 0.7, 0, 2.6, 2.6, 2.6, "#ffffff");
    shape3(BALL, 1.4, 9, 2.2, 8.4, 7.4, 4.6, "#ffffff");
    for k in 3 { shape3(BALL, 2.4 + k * 1.5, 5.8 + k * 0.9, 2.4, 2.8, 3.8, 3, "#ffffff"); }
    rod3(-1.4, 9, 2, -4, 6.6, 2.4, 1.1, "#ffffff");
    shape3(DRUM, 2, 13, 2.4, 7.4, 7.4, 2.4, "#ff5f7c", 0, 0, PI / 2);
    pop3();
}

export "sticky-cursor" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let grip = if toggle("sticky") { number_control("grip", 0.7) } else { 0.0 };
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        for i in 40 { w.trail_x[i] = w.x; w.trail_y[i] = w.y; }
    }
    for i in steps {
        let auto = if playing() { Input {} } else { autopilot() };
        step(tick(auto), grip);
    }

    let under = button_at(w.x, w.y);
    let goal = if playing() { -1 } else { TARGETS[w.target] };
    let t = sim_time();
    let clicked = t - w.clicked < 0.4;
    scene3(time, 0, 1.13, 1, "#2a2468", "#2a2468", 80, 50, 0, 420);
    desk();
    for i in 8 { button(i, i == under, i == goal, i == goal && clicked, t); }

    // Where the cursor has been.
    for i in 40 {
        let d = 0.5 + i * 0.03;
        shape3(ROCK, w.trail_x[i], w.trail_y[i], 6.4, d, d, d, "#ff8fd0", NEON);
    }
    // The slowdown, drawn as glue: strings from the button to the fingertip.
    if under >= 0 && grip > 0 {
        for k in 6 {
            let a = k * 1.047;
            let gx = clamp(w.x + 9 * cos(a), bx(under) + 1.0, bx(under) + BW - 1);
            let gy = clamp(w.y + 6 * sin(a), by(under) + 1.0, by(under) + BH - 1);
            rod3(gx, gy, 6, w.x, w.y, 9.6, 0.4 + 0.8 * grip, "#ffb52e");
            shape3(BALL, gx, gy, 6.2, 3 + 3 * grip, 3 + 3 * grip, 1.8, "#ffb52e");
        }
    }
    glove(clicked);
    // The stick, so you can see what the thumb is doing.
    shape3(DRUM, 122, 83, 1, 21, 21, 4, "#4a3f9c");
    shape3(DRUM, 122, 83, 2.6, 15, 15, 2, "#241c58");
    rod3(122, 83, 2, 122 + w.sx * 5, 83 + w.sy * 5, 12, 1.8, "#c9d0f5", METAL);
    shape3(BALL, 122 + w.sx * 5.4, 83 + w.sy * 5.4, 13, 10, 10, 8, "#ff5f7c");
    finish3();
    for i in 8 { label3(WORDS[i], bx(i) + 18.8, by(i) + BH / 2 - 0.4, 5.2, if i == 2 || i == 3 || i == 6 { 3.2 } else { 3.9 }, "#2a1f6a"); }

    // How fast the cursor is moving: the number, and the last few seconds as a graph.
    round_rect(5, 72, 100, 25, 4, "rgba(24,16,72,0.92)");
    label("CURSOR SPEED", 9, 75, "#c9bfff", 4);
    label_number(w.speed, 0, 9, 82, WHITE, 9.0);
    for i in 90 {
        let h = w.speeds[i] / TOP_SPEED * 19.0;
        if h > 0.2 { rect(46 + i * 0.62, 94 - h, 0.66, h, if w.speeds[i] < TOP_SPEED * 0.75 && grip > 0 { "#ffd23c" } else { "#4fe0c8" }); }
    }
    line_w(45.5, 94.3, 102, 94.3, "#8f84d8", 0.6);
    round_rect(136, 72, 20, 25, 4, "rgba(24,16,72,0.92)");
    label("MISSES", 146, 74.4, "#c9bfff", 3.3, 1);
    label_number(w.misses, 0, 146, 78.2, "#ff8b9c", 5.4, 1);
    label("CLICKS", 146, 85.4, "#c9bfff", 3.3, 1);
    label_number(w.clicks, 0, 146, 89.2, "#5dffb0", 5.4, 1);
}
