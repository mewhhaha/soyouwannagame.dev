namespace diagonal_speed_lesson;
import stage;
import kit;
import std;
import math;

let SPEED = 30.0;      // pixels per second for a full push on the stick
let SX = 18.0;         // both runners start here
let SY = 18.0;
let FINISH = 72.0;     // the finish line is this far from the start in every direction
let READY = 0.6;
let RACE = 4.2;        // seconds from one start to the next in the replay
let HOLD = 1.2;        // seconds both stay on the line before a race you play starts again
let DOT = 0.2;         // a marker every this many seconds

// The fix in one function. Arrow keys give a direction, so the vector they make should
// never be longer than 1. Right plus down is (1, 1), which is √2 ≈ 1.41 long.
fn stick(x: f64, y: f64, normalize: bool) -> f64, f64 {
    let length = hypot(x, y);
    if normalize && length > 1 { return x / length, y / length; }
    return x, y;
}

struct Runner {
    x: f64 = SX, y: f64 = SY, vx: f64 = 0, vy: f64 = 0, heading: f64 = 0.6,
    finished: bool = false, dots: f64[48] = [0.0; 48], count: i64 = 0,
}
struct World { t: f64 = 0, pacer: Runner = Runner {}, racer: Runner = Runner {}, gap: f64 = -1, last: f64 = 0 }
var w = World {};

fn run(r: Runner&, ix: f64, iy: f64, normalize: bool) {
    if r.finished { return; }
    let x, y = stick(ix, iy, normalize);
    r.vx = x * SPEED;
    r.vy = y * SPEED;
    r.x = clamp(r.x + r.vx * STEP, 9.0, 151.0);
    r.y = clamp(r.y + r.vy * STEP, 9.0, 91.0);
    if abs(r.vx) + abs(r.vy) > 0 { r.heading = atan2(r.vy, r.vx); }
    // Drop a marker at a fixed interval: the wider apart they are, the faster the runner.
    let since = w.t - READY;
    if since >= r.count * DOT && r.count < 24 {
        r.dots[2 * r.count] = r.x;
        r.dots[2 * r.count + 1] = r.y;
        r.count += 1;
    }
    let reach = hypot(r.x - SX, r.y - SY);
    if reach >= FINISH {
        r.x = SX + (r.x - SX) * FINISH / reach;
        r.y = SY + (r.y - SY) * FINISH / reach;
        r.finished = true;
        r.vx = 0;
        r.vy = 0;
        w.last = w.t;
    }
}

fn step(ctrl: Pad, normalize: bool) {
    w.t += STEP;
    if w.t < READY { return; }
    run(w.pacer, 1, 0, normalize);
    run(w.racer, ctrl.x, ctrl.y, normalize);
    // When the first one crosses, remember how far the other still had to go.
    if w.gap < 0 && w.racer.finished != w.pacer.finished {
        w.gap = FINISH - hypot(w.pacer.x - SX, w.pacer.y - SY);
    }
}

fn arrow3(x: f64, y: f64, z: f64, dx: f64, dy: f64, c: const u8[:]) {
    let length = hypot(dx, dy);
    if length < 1 { return; }
    let ux = dx / length;
    let uy = dy / length;
    rod3(x, y, z, x + dx - ux * 3, y + dy - uy * 3, z, 0.7, c);
    // A cone points up on its own. Lay it down along the arrow.
    let a = atan2(uy, ux);
    shape3(CONE, x + dx - ux * 1.6, y + dy - uy * 1.6, z, 3.6, 3.6, 4, c, 0, a, 0, PI / 2);
}

fn draw_runner(r: Runner, c: const u8[:], cap: const u8[:]) {
    // A flag every fifth of a second: wider gaps mean a faster runner.
    for i in r.count {
        shape3(DRUM, r.dots[2 * i], r.dots[2 * i + 1], 0.3, 2.8, 2.8, 0.7, c);
        shape3(DRUM, r.dots[2 * i], r.dots[2 * i + 1], 0.6, 1.4, 1.4, 0.7, WHITE);
    }
    let run = hypot(r.x - SX, r.y - SY);
    let hop = if r.finished { 2.4 * abs(sin(w.t * 7)) } else { 0.0 };
    push3(r.x, r.y, hop, r.heading, 0, 0, 1);
    scout3(run * 0.5, c, cap, false);
    shape3(BLOCK, 2.9, 0, 6.6, 0.6, 3.4, 2.6, WHITE);
    pop3();
    arrow3(r.x, r.y, 3, r.vx * 0.55, r.vy * 0.55, c);
}

// The input as a joystick, over the circle of length 1 and the square two arrow keys can reach.
fn draw_stick(ix: f64, iy: f64, normalize: bool) {
    let cx = 130.0;
    let cy = 50.0;
    let u = 15.0;
    shape3(ROUND, cx, cy, 1, 47, 47, 5, "#2c3358");
    shape3(ROUND, cx, cy, 3.6, 43, 43, 1.4, "#3e4878", GRAIN);
    // The corners of the square stick out past the circle. That is the extra length.
    shape3(BLOCK, cx, cy, 4.3, 2 * u + 2, 2 * u + 2, 0.6, "#c4566a");
    shape3(DRUM, cx, cy, 4.7, 2 * u, 2 * u, 0.8, "#56639c", GRAIN);
    hoop3(cx, cy, 5.2, u, 0.55, "#ffe08a");
    let x, y = stick(ix, iy, normalize);
    let length = hypot(x, y);
    let over = length > 1.01;
    if length > 0.05 {
        let ex = x / max(length, 1.0);
        let ey = y / max(length, 1.0);
        rod3(cx, cy, 5.6, cx + ex * u, cy + ey * u, 5.6, 0.9, "#8fc6ff");
        if over { rod3(cx + ex * u, cy + ey * u, 5.6, cx + x * u, cy + y * u, 5.6, 1.1, "#ff5d6c", NEON); }
    }
    shape3(DRUM, cx, cy, 5.6, 8, 8, 2, "#20264a", METAL);
    rod3(cx, cy, 5, cx + x * u, cy + y * u, 15, 1.2, "#c6cee6", METAL);
    shape3(BALL, cx + x * u, cy + y * u, 16, 8, 8, 8, if over { "#ff5d6c" } else { "#53b7ff" });
}

fn field() {
    shape3(BLOCK, 80, 50, -5, 460, 360, 6, "#6fb85a", GRAIN);
    for i in 12 { shape3(BLOCK, i * 26 - 60.0, 50, -2, 13, 300, 0.6, "#7cc866", GRAIN); }
    // The course is a slice of a circle around the start, so every lane is the same length.
    for i in 11 {
        let a = -0.12 + i * 0.181;
        for k in 6 {
            let r = 10 + k * 12.0;
            let wide = r * 0.186 + 0.6;
            shape3(BLOCK, SX + r * cos(a), SY + r * sin(a), -1, 12.4, wide, 1.6, if (i + k) % 2 == 0 { "#e88a5a" } else { "#df7d50" }, GRAIN, a);
        }
    }
    // The checkered line.
    for i in 30 {
        let a = -0.2 + i * 0.0675;
        for k in 2 {
            shape3(BLOCK, SX + (FINISH - 1.5 + k * 3) * cos(a), SY + (FINISH - 1.5 + k * 3) * sin(a), 0, 3, 5, 1, if (i + k) % 2 == 0 { "#fbfbff" } else { "#22284a" }, 0, a);
        }
    }
    for s in 2 {
        // Straight lanes to the two finishers, and a banner over each end.
        let a = s * PI / 4;
        for k in 13 { shape3(BLOCK, SX + (6 + k * 5.0) * cos(a), SY + (6 + k * 5.0) * sin(a), 0, 2.6, 0.5, 0.5, "#fff2dc", 0, a); }
    }
    shape3(DRUM, SX, SY, 0, 11, 11, 0.8, "#fff2dc");
    shape3(DRUM, SX, SY, 0.2, 9, 9, 0.8, "#4d5fa8");
    // A crowd along the back.
    for i in 44 {
        let row = i / 22;
        let x = -2 + i % 22 * 7.6 + row * 3.6;
        let k = scenic_seed(i);
        let y = -9 - row * 5.0;
        let hats = ["#ff7a59", "#ffd23f", "#4cc9b0", "#5aa2ff", "#d070e0"];
        let up = 0.9 * abs(sin(sim_time() * (4 + 2 * k) + k * 9));
        if i % 22 == 0 { shape3(BLOCK, 80, y, row * 2.4, 182, 5, 3 + row * 4.8, "#e9e2d2"); }
        shape3(ROCK, x, y, 4 + row * 3 + up, 4, 3.4, 5, hats[(k * 50) as i64 % 5]);
        shape3(ROCK, x, y, 7.6 + row * 3 + up, 3, 3, 3, "#f3c79a");
    }
    for i in 9 { pine3(4 + i * 20.0, -24 - 4 * scenic_seed(i), 0, 1.3); }
}

export "diagonal-speed" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let normalize = toggle("normalize");
    let steps, reset = advance(time, dt, RACE);
    if reset { w = World {}; }
    for i in steps {
        // The replay starts over on its own clock. A race you play starts over once both are home.
        if playing() && w.pacer.finished && w.racer.finished && w.t > w.last + HOLD { w = World {}; }
        step(tick(Input { x: 1, y: 1 }), normalize);
    }

    scene3(time, 0, 0.98, 0.94, "#a7dcf4", "#cdeec0", 80, 44, 0, 420);
    field();
    // How far the pacer still had to go when the diagonal runner crossed the line.
    if w.gap > 1 { shape3(BLOCK, SX + FINISH - w.gap / 2, SY - 7, 0.6, w.gap, 2.6, 1.6, "#ff4f62", NEON); }
    draw_runner(w.pacer, "#23b795", "#7ff0d2");
    draw_runner(w.racer, "#3f78e0", "#8fbcff");
    let live = playing();
    let ix = if live { clock.prev.x } else { 1.0 };
    let iy = if live { clock.prev.y } else { 1.0 };
    draw_stick(ix, iy, normalize);
    finish3();

    let sx, sy = stick(ix, iy, normalize);
    let length = hypot(sx, sy);
    round_rect(103, 86, 54, 11, 2.4, "rgba(20,24,52,0.90)");
    label("LENGTH", 108, 89.4, "#b9c4ea", 4.4);
    label_number(length, 2, 153, 88.4, if length > 1.01 { "#ff8a92" } else { "#8dffc0" }, 6, 2);
}
