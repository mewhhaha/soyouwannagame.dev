namespace diagonal_speed_lesson;
import stage;
import kit;
import std;
import math;

let SPEED = 30.0;      // pixels per second for a full push on the stick
let SX = 18.0;         // both couriers start here
let SY = 18.0;
let FINISH = 72.0;     // the finish line is this far from the start in every direction
let READY = 0.6;
let RACE = 4.2;        // seconds from one start to the next in the replay
let HOLD = 1.2;        // seconds both stay on the line before a race you play starts again
let DOT = 0.2;         // a trail dot every this many seconds
let SIZE = 0.8;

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
var pacer_feet = CourierTurn {};
var racer_feet = CourierTurn {};

fn run(r: Runner&, ix: f64, iy: f64, normalize: bool) {
    if r.finished { return; }
    let x, y = stick(ix, iy, normalize);
    r.vx = x * SPEED;
    r.vy = y * SPEED;
    r.x = clamp(r.x + r.vx * STEP, 9.0, 151.0);
    r.y = clamp(r.y + r.vy * STEP, 9.0, 91.0);
    if abs(r.vx) + abs(r.vy) > 0 { r.heading = atan2(r.vy, r.vx); }
    // Drop a dot at a fixed interval: the wider apart they are, the faster the courier.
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

fn arrow(x: f64, y: f64, dx: f64, dy: f64, color: const u8[:]) {
    let length = hypot(dx, dy);
    if length < 1 { return; }
    let ux = dx / length;
    let uy = dy / length;
    let tx = x + dx;
    let ty = y + dy;
    line(x, y, tx - 2 * ux, ty - 2 * uy, color);
    quad(tx, ty, tx - 3.5 * ux + 2 * uy, ty - 3.5 * uy - 2 * ux,
         tx - 3.5 * ux - 2 * uy, ty - 3.5 * uy + 2 * ux, tx, ty, color);
}

fn draw_runner(r: Runner, feet: CourierTurn&, time: f64, color: const u8[:], dot: const u8[:]) {
    for i in r.count { ell(r.dots[2 * i], r.dots[2 * i + 1], 0.9, 0.9, dot); }
    opacity(0.55);
    ell(r.x, r.y, 7, 7, color);
    opacity(1);
    steer_courier(feet, time, r.x, r.y, r.heading, r.heading, r.heading, SIZE);
    draw_steering_courier(feet, SIZE);
    // Velocity: how far the courier gets in 0.6 seconds.
    arrow(r.x, r.y, r.vx * 0.6, r.vy * 0.6, color);
    if r.finished { ring(r.x, r.y, 9, WHITE); }
}

// The input as a vector, inside the circle of length 1 and the square the arrow keys can reach.
fn draw_stick(ix: f64, iy: f64, normalize: bool) {
    let cx = 130.0;
    let cy = 52.0;
    let u = 17.0;
    rect(104, 26, 52, 52, "rgba(8,14,26,0.78)");
    box(cx - u, cy - u, 2 * u, 2 * u, "#3c4a66");
    line(cx - u - 3, cy, cx + u + 3, cy, "#2c3850");
    line(cx, cy - u - 3, cx, cy + u + 3, "#2c3850");
    ring(cx, cy, u, "#9fb3d9");
    arrow(cx, cy, u, 0, MINT);
    let x, y = stick(ix, iy, normalize);
    let length = hypot(x, y);
    if length > 1.01 {
        // The red tip, outside the circle, is the extra 41% that two arrow keys add.
        let ex = x / length;
        let ey = y / length;
        line(cx, cy, cx + ex * u, cy + ey * u, SKY);
        arrow(cx + ex * u, cy + ey * u, (x - ex) * u, (y - ey) * u, RED);
    } else {
        arrow(cx, cy, x * u, y * u, SKY);
    }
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

    draw_image("bg/test-cell.webp", 0, 0, 160, 100);
    rect(0, 0, 160, 100, "rgba(11,8,29,0.25)");
    // The finish line: every point on it is the same distance from the start.
    save();
    clip_sector(SX, SY, PI / 4, PI / 2, FINISH + 4);
    opacity(0.16);
    ell(SX, SY, FINISH, FINISH, "#8ae2cf");
    opacity(1);
    restore();
    save();
    clip_sector(SX, SY, PI / 4, PI / 2 + 0.1, FINISH + 4);
    ring(SX, SY, FINISH, INK);
    ring(SX, SY, FINISH, GOLD, 2, 2);
    restore();
    line(SX, SY, SX + FINISH, SY, "#5c7d7a", 1, 3);
    line(SX, SY, SX + FINISH * 0.7071, SY + FINISH * 0.7071, "#5c6a8a", 1, 3);
    ell(SX, SY, 3, 3, INK);
    ring(SX, SY, 3, WHITE);

    // How far the pacer still had to go when the diagonal courier crossed the line.
    if w.gap > 1 {
        let x = SX + FINISH - w.gap;
        rect(x, SY - 9, w.gap, 2, RED);
        rect(x, SY - 11, 1, 6, RED);
    }
    draw_runner(w.pacer, pacer_feet, time, MINT, "#bff5e8");
    draw_runner(w.racer, racer_feet, time, SKY, "#c4dcff");
    let live = playing();
    draw_stick(if live { clock.prev.x } else { 1.0 }, if live { clock.prev.y } else { 1.0 }, normalize);
}
