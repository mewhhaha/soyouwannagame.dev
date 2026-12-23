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
    broke: f64[50] = [-9.0; 50],       // when each brick was last hit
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
            w.broke[i] = sim_time();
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

// ---- the picture ----
// A flat arrow on the table, starting at (x, y) and pointing `a` away from straight up.
fn arrow(x: f64, y: f64, a: f64, long: f64, thick: f64, color: const u8[:]) {
    let dx = sin(a);
    let dy = -cos(a);
    rod3(x, y, 2, x + dx * (long - thick * 3), y + dy * (long - thick * 3), 2, thick, color, NEON);
    shape3(CONE, x + dx * (long - thick * 2), y + dy * (long - thick * 2), 2, thick * 4.4, thick * 4.4, thick * 5, color, NEON, 0, -dy * PI / 2, dx * PI / 2);
}

fn table(time: f64) {
    shape3(BLOCK, 80, 50, -9, 520, 380, 6, "#2b2350", GRAIN);
    shape3(BLOCK, 80, 49, -2, 168, 108, 3, "#4b3f86", METAL);
    shape3(BLOCK, 80, 49, -0.4, 162, 102, 0.6, "#2c4aa0", GRAIN);
    for i in 9 { shape3(BLOCK, 16 + i * 16, 49, -0.06, 0.3, 100, 0.12, "#4767c4"); }
    for i in 6 { shape3(BLOCK, 80, 8 + i * 16, -0.06, 160, 0.3, 0.12, "#4767c4"); }
    for k in 2 {
        let s = k * 2 - 1;
        shape3(BLOCK, 80 + s * 82.4, 48, 1.4, 4, 104, 5.4, "#ffb14a", METAL);
        rod3(80 + s * 82.4, -3, 4.4, 80 + s * 82.4, 99, 4.4, 0.4, "#fff0b8", NEON);
    }
    shape3(BLOCK, 80, -2.6, 1.4, 169, 4, 5.4, "#ffb14a", METAL);
    rod3(-2, -2.6, 4.4, 162, -2.6, 4.4, 0.4, "#fff0b8", NEON);
}

export "paddle-angle" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let aim = toggle("aim");
    let spread = number_control("spread", 60) * 3.14159265 / 180;
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(Input {}), aim, spread);
    }

    scene3(time, 0.03 * sin(time * 0.3), 0.98, 0.88, "#251a55", "#e0648a", 80, 50, 0, 380);
    table(time);
    for i in ROWS * COLS {
        let x = brick_x(i % COLS) + BRICK_W / 2;
        let y = brick_y(i / COLS) + BRICK_H / 2;
        let color = ROW_COLOUR[i / COLS];
        if w.alive[i] {
            shape3(ROUND, x, y, 2, BRICK_W, BRICK_H, 4, color);
            for k in 3 { shape3(DRUM, x - 4 + k * 4, y, 4.3, 2.5, 2.5, 1, color); }
        } else {
            // A broken brick flies apart.
            let age = sim_time() - w.broke[i];
            if age >= 0 && age < 0.6 {
                for k in 9 {
                    let a = scenic_seed(i * 9 + k) * 2 * PI;
                    let d = 26 * age * (0.4 + scenic_seed(i + k * 7));
                    let r = 2.6 * (1 - age / 0.6);
                    shape3(BLOCK, x + d * cos(a), y + d * sin(a), 3 + 34 * age - 60 * age * age, r, r, r, color, if age < 0.08 { NEON } else { 0.0 }, a + age * 9, age * 12);
                }
            }
        }
    }

    // The path: where the ball is going to land, and where it will leave from there.
    if w.vy > 0 && w.hold <= 0 {
        let land = landing_x();
        let u = clamp((land - w.px) / (PW / 2), -1.0, 1.0);
        var a = u * spread;
        if !aim { a = atan2(w.vx, w.vy); }
        arrow(land, PY - R, a, 45, 0.55, "#35f0b8");
        // The ball bounces off the walls on its way, so follow it instead of drawing one line.
        var x = w.bx;
        var y = w.by;
        var vx = w.vx;
        for k in 60 {
            x += vx * 0.03;
            y += w.vy * 0.03;
            if x < R { x = 2 * R - x; vx = -vx; }
            if x > 160 - R { x = 2 * (160 - R) - x; vx = -vx; }
            if y > PY - R { break; }
            shape3(BALL, x, y, 1.4, 0.8, 0.8, 0.8, "#ffffff", NEON);
        }
    }

    // The paddle, with a fan of arrows showing which way the ball would leave from each point.
    let dip = 1.4 * exp(-(sim_time() - w.hit_at) * 14);
    shape3(ROUND, w.px, PY + PH / 2 + dip + 0.6, 1.9, PW, 4, 3.6, "#eef1ff", METAL);
    for k in 2 { shape3(ROUND, w.px + (k * 2 - 1) * (PW / 2 - 1.6), PY + PH / 2 + dip + 0.6, 2, 3.4, 4.4, 4.2, "#ff5d8f"); }
    shape3(ROUND, w.px, PY + PH / 2 + dip + 0.6, 2, 3, 4.4, 4.2, "#ffd447");
    for k in 7 {
        let u = (k - 3) / 3.0;
        arrow(w.px + u * PW / 2, PY - 0.8, if aim { u * spread } else { 0.0 }, 7, 0.3, if aim { "#35f0b8" } else { "#8f93b8" });
    }
    // Where on the paddle the last ball landed.
    if sim_time() - w.hit_at < 0.5 && w.hit_at >= 0 {
        hoop3(w.px + w.hit_u * PW / 2, PY, 4, 2 + 10 * (sim_time() - w.hit_at), 0.4, "#ffffff", NEON);
    }

    shape3(BALL, w.bx, w.by, 2, R * 2.6, R * 2.6, R * 2.6, "#fff6d8", NEON);
    light3(w.bx, w.by, 5, 13);
    finish3();

    // The last hit: the angle it sent the ball out at.
    opacity(0.86);
    round_rect(3, 88.6, 68, 8.6, 2.4, "#17123a");
    round_rect(112, 88.6, 45, 8.6, 2.4, "#17123a");
    opacity(1);
    label(if aim { "angle from hit point" } else { "true reflection" }, 7, 91, if aim { MINT } else { SUN }, 3.8);
    label("last hit", 116, 91, "#b0abdc", 3.6);
    label_number(abs(w.hit_angle) * 180 / PI, 0, 149, 90.2, WHITE, 5, 2.0);
    ring_w(151.4, 91.4, 0.8, WHITE, 0.5);
}
