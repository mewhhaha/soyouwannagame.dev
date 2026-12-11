namespace paddle_angle_lesson;
import stage;
import kit;
import std;
import math;

// A flat paddle with a true reflection gives the player no say: the ball leaves at the angle
// it came in. Breakout-style games send the ball off at an angle chosen by WHERE on the paddle
// it landed. Centre goes straight up, the edges go sideways. That is the player's aim.

let LOOP = 30.0;
let SPEED = 80.0;       // ball speed, units per second, the same before and after a hit
let R = 1.4;            // ball radius
let PY = 87.0;          // paddle top
let PW = 24.0;
let PH = 2.5;
let PSPEED = 150.0;
let COLS = 10;
let ROWS = 5;
let BRICK_W = 14.0;
let BRICK_H = 5.0;
let BRICKS_X = 4.5;
let BRICKS_Y = 9.0;
let ROW_COLOUR = ["#ff5d6c", "#ff9a4d", "#ffd447", "#3ed598", "#6fa8ff"];

struct World {
    px: f64 = 80,
    bx: f64 = 80, by: f64 = 80, vx: f64 = 0, vy: f64 = 0,
    hold: f64 = 0.5,                   // seconds the ball waits on the paddle before it is served
    alive: bool[50] = [true; 50],
    serves: i64 = 0,
    hit_u: f64 = 0, hit_angle: f64 = 0, hit_at: f64 = -9,
}
var w = World {};

fn brick_x(c: i64) -> f64 { return BRICKS_X + c * (BRICK_W + 1); }
fn brick_y(r: i64) -> f64 { return BRICKS_Y + r * (BRICK_H + 1); }

// Where a falling ball will reach the paddle, folding its path back at the side walls.
fn landing_x() -> f64 {
    let t = (PY - R - w.by) / w.vy;
    var x = w.bx + w.vx * t;
    let span = 160.0 - 2 * R;
    x = (x - R) % (2 * span);
    if x < 0 { x += 2 * span; }
    if x > span { x = 2 * span - x; }
    return x + R;
}

// The autopilot's target: aim for the bottom-most row's farthest brick, or just catch the ball.
fn autopilot(aim: bool, spread: f64) -> f64 {
    if w.hold > 0 || w.vy <= 0 { return w.px; }
    let land = landing_x();
    if !aim { return land; }
    var tx = land;
    var ty = 20.0;
    var far = -1.0;
    for r in 0..ROWS {
        let row = ROWS - 1 - r;
        for c in COLS {
            if w.alive[row * COLS + c] {
                let cx = brick_x(c) + BRICK_W / 2;
                if abs(cx - land) > far {
                    far = abs(cx - land);
                    tx = cx;
                    ty = brick_y(row) + BRICK_H;
                }
            }
        }
        if far >= 0 { break; }
    }
    let want = atan2(tx - land, PY - ty);
    let u = clamp(want / spread, -0.95, 0.95);
    return land - u * PW / 2;
}

fn serve() {
    w.bx = w.px;
    w.by = PY - R;
    w.vx = 0;
    w.vy = 0;
    w.hold = 0.5;
    w.serves += 1;
}

fn hit_paddle(aim: bool, spread: f64) {
    // How far from the paddle's centre the ball landed, from -1 (left edge) to 1 (right edge).
    let u = clamp((w.bx - w.px) / (PW / 2), -1.0, 1.0);
    if aim {
        // The angle comes from the hit position, whatever angle the ball came in at.
        let a = u * spread;
        w.vx = SPEED * sin(a);
        w.vy = -SPEED * cos(a);
        w.hit_angle = a;
    } else {
        // True reflection: flip the vertical speed and keep everything else.
        w.vy = -abs(w.vy);
        w.hit_angle = atan2(w.vx, -w.vy);
    }
    w.hit_u = u;
    w.hit_at = sim_time();
    w.by = PY - R;
}

fn hit_bricks() {
    for i in ROWS * COLS {
        if !w.alive[i] { continue; }
        let x = brick_x(i % COLS);
        let y = brick_y(i / COLS);
        if w.bx + R > x && w.bx - R < x + BRICK_W && w.by + R > y && w.by - R < y + BRICK_H {
            w.alive[i] = false;
            // Bounce off whichever side the ball is closest to sinking into.
            let over_x = min(w.bx + R - x, x + BRICK_W - (w.bx - R));
            let over_y = min(w.by + R - y, y + BRICK_H - (w.by - R));
            if over_x < over_y { w.vx = -w.vx; } else { w.vy = -w.vy; }
            return;
        }
    }
}

fn step(ctrl: Pad, aim: bool, spread: f64) {
    // Move the paddle: the keys, or the autopilot's target.
    if playing() {
        w.px += ctrl.x * PSPEED * STEP;
    } else {
        let to = autopilot(aim, spread) - w.px;
        w.px += clamp(to, -PSPEED * STEP, PSPEED * STEP);
    }
    w.px = clamp(w.px, PW / 2, 160 - PW / 2);

    if w.hold > 0 {
        w.bx = w.px;
        w.hold -= STEP;
        if w.hold <= 0 {
            // Serve a little off vertical, alternating sides.
            let a = if w.serves % 2 == 0 { 0.35 } else { -0.35 };
            w.vx = SPEED * sin(a);
            w.vy = -SPEED * cos(a);
        }
        return;
    }

    w.bx += w.vx * STEP;
    w.by += w.vy * STEP;
    if w.bx < R { w.bx = R; w.vx = abs(w.vx); }
    if w.bx > 160 - R { w.bx = 160 - R; w.vx = -abs(w.vx); }
    if w.by < R { w.by = R; w.vy = abs(w.vy); }
    hit_bricks();
    if w.vy > 0 && w.by + R >= PY && w.by + R <= PY + PH + 2 && abs(w.bx - w.px) <= PW / 2 + R {
        hit_paddle(aim, spread);
    }
    if w.by > 104 { serve(); }
    var left = 0;
    for i in ROWS * COLS { if w.alive[i] { left += 1; } }
    if left == 0 { w.alive = [true; 50]; }
}

// ---- drawing ----

let FONT_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 .:-/";
let FONT = [11245, 27566, 14627, 27502, 31143, 31140, 14699, 23533, 29847, 4714, 23469, 18727, 24557, 27501, 11114, 27556, 11123, 27565, 14478, 29842, 23407, 23402, 23549, 23213, 23186, 29351, 31599, 11415, 25255, 25230, 23497, 31118, 14831, 29330, 31727, 31694, 0, 2, 1040, 448, 4772];

fn glyph(code: u8, x: f64, y: f64, color: const u8[:]) {
    for k in 0..FONT_CHARS.len {
        if FONT_CHARS[k] == code {
            for dot in 15 {
                if (FONT[k] / (1 << (14 - dot))) % 2 == 1 {
                    rect(x + dot % 3, y + dot / 3, 1, 1, color);
                }
            }
        }
    }
}

fn write(text: const u8[:], x: f64, y: f64, color: const u8[:]) {
    for n in 0..text.len { glyph(text[n], x + n * 4, y, color); }
}

fn number(value: i64, x: f64, y: f64, color: const u8[:]) {
    let digits = "0123456789";
    var v = value;
    var count = 1;
    if v >= 10 { count = 2; }
    if v >= 100 { count = 3; }
    for i in count {
        glyph(digits[v % 10], x + (count - 1 - i) * 4, y, color);
        v = v / 10;
    }
}

// A one-unit line is thick on this stage, so draw hairlines at half scale.
fn hairline(x1: f64, y1: f64, x2: f64, y2: f64, color: const u8[:], dash: f64 = 0.0, gap: f64 = 0.0) {
    save();
    scale(0.5, 0.5);
    line(x1 * 2, y1 * 2, x2 * 2, y2 * 2, color, dash, gap);
    restore();
}

fn bar(x: f64, y: f64, width: f64, height: f64, color: const u8[:]) {
    quad(x, y, x + width, y, x + width, y + height, x, y + height, color);
}

export "paddle-angle" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let aim = toggle("aim");
    let spread = number_control("spread", 60) * 3.14159265 / 180;
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(Input {}), aim, spread);
    }

    draw_image("bg/cosmos.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.54)");
    rect(0, 0, 160, 1, "#2a3070");
    rect(0, 0, 1, 94, "#2a3070");
    rect(159, 0, 1, 94, "#2a3070");

    for i in ROWS * COLS {
        if w.alive[i] {
            rect(brick_x(i % COLS), brick_y(i / COLS), BRICK_W, BRICK_H, ROW_COLOUR[i / COLS]);
        }
    }

    // The path: where the ball is going to land, and where it will leave from there.
    if w.vy > 0 && w.hold <= 0 {
        let land = landing_x();
        hairline(w.bx, w.by, land, PY - R, "#8d93b8", 1.5, 1.5);
        let u = clamp((land - w.px) / (PW / 2), -1.0, 1.0);
        var a = u * spread;
        if !aim { a = atan2(w.vx, w.vy); }
        let reach = 45.0;
        hairline(land, PY - R, land + sin(a) * reach, PY - R - cos(a) * reach, MINT, 2, 2);
    }

    // The paddle, with a tick at several points showing which way the ball would leave there.
    bar(w.px - PW / 2, PY, PW, PH, "#dfe3ff");
    bar(w.px - 3, PY, 6, PH, WHITE);
    for k in 7 {
        let u = (k - 3) / 3.0;
        let a = if aim { u * spread } else { 0.0 };
        let x = w.px + u * PW / 2;
        hairline(x, PY - 0.6, x + sin(a) * 4, PY - 0.6 - cos(a) * 4, MINT);
    }

    ell(w.bx, w.by, R, R, WHITE);

    // The last hit: where on the paddle, and the angle it sent the ball out at.
    write(if aim { "ANGLE FROM HIT POINT" } else { "TRUE REFLECTION" }, 4, 94, if aim { MINT } else { SUN });
    write("LAST HIT", 96, 94, "#8d93b8");
    let deg = round(abs(w.hit_angle) * 180 / 3.14159265) as i64;
    number(deg, 131, 94, WHITE);
    write("DEG", 142, 94, "#8d93b8");
}
