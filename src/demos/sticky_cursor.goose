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

    draw_image("bg/harbour.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.74)");
    label("PICK AN ITEM", 80, 5, "#9aa0c8", 5.0, 1.0);

    // The menu. The target is marked, the button under the cursor lights up.
    let under = button_at(w.x, w.y);
    let goal = if playing() { -1 } else { TARGETS[w.target] };
    for i in 8 {
        let flash = i == goal && sim_time() - w.clicked < 0.45;
        let fill = if flash { MOSS } else if i == under { "#3a4f8a" } else { "#1c2038" };
        rect(bx(i), by(i), BW, BH, fill);
        box(bx(i), by(i), BW, BH, if i == under { SKY } else { "#2a2f48" });
        label(WORDS[i], bx(i) + BW / 2, by(i) + 5, if i == under { WHITE } else { "#9aa0c8" }, 4.5, 1.0);
        if i == goal { dash_box(bx(i) - 2, by(i) - 2, BW + 4, BH + 4, GOLD); }
    }

    // Where the cursor has been.
    for i in 40 {
        opacity(i / 50.0);
        rect(w.trail_x[i] - 1, w.trail_y[i] - 1, 2, 2, PINK);
    }
    opacity(1);

    // The cursor: a small arrow, tip at the position.
    quad(w.x, w.y, w.x + 6, w.y + 3, w.x + 2.6, w.y + 3.4, w.x + 2.4, w.y + 7, WHITE);

    // How fast the cursor is moving: the number, and the last couple of seconds as a graph.
    label("CURSOR SPEED", 10, 72, "#9aa0c8", 4.5);
    label_number(w.speed, 0, 10, 80, WHITE, 8.0);
    rect(48, 72, 62, 24, "#0b0c18");
    for i in 90 {
        let h = w.speeds[i] / TOP_SPEED * 22.0;
        if h > 0.2 { rect(48.5 + i * 0.68, 95 - h, 0.7, h, MINT); }
    }
    label("MISSES", 120, 72, "#9aa0c8", 4.5);
    label_number(w.misses, 0, 154, 72, RED, 4.5, 2.0);
    label("CLICKS", 120, 80, "#9aa0c8", 4.5);
    label_number(w.clicks, 0, 154, 80, MOSS, 4.5, 2.0);
    // The stick, so you can see what the thumb is doing.
    ring(137, 90, 6, "#3a4060");
    ell(137 + w.sx * 4.5, 90 + w.sy * 4.5, 2, 2, SKY);
}
