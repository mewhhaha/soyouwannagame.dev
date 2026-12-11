namespace client_prediction_lesson;
import stage;
import kit;
import std;
import math;

// Client-side prediction, as in QuakeWorld. The server owns the game. Your inputs travel to it,
// and its answers travel back, each taking half the ping. Every step is one tick of the clock.

let LOOP = 12.0;
let SPEED = 48.0;
let KEEP = 1024;                 // how many steps of history the ring buffers hold
let LEFT = 12.0;
let RIGHT = 148.0;
let TOP = 12.0;
let BOTTOM = 72.0;

struct World {
    n: i64 = 0,                              // steps since the start
    ix: f64[1024] = [0.0; 1024],             // your input on each step
    iy: f64[1024] = [0.0; 1024],
    sx: f64[1024] = [30.0; 1024],            // where the server had you after each step
    sy: f64[1024] = [44.0; 1024],
    x: f64 = 30, y: f64 = 44,                // where the client draws you
    rx: f64 = 30, ry: f64 = 44,              // the newest server state the client has received
    tx: f64 = 30, ty: f64 = 44,              // the server's state right now
    d: i64 = 0,                              // steps a message takes one way
}
var w = World {};

// A hazard only the server knows about: a heavy ball that shoves you away.
fn ball(step: f64) -> f64, f64 {
    let t = step * STEP;
    return 80 + 56 * sin(0.8 * t), 42 + 26 * sin(1.3 * t + 1);
}

// One step of movement. The server and the client run exactly this, so with no ball they agree.
fn walk_step(x: f64, y: f64, ix: f64, iy: f64) -> f64, f64 {
    return clamp(x + ix * SPEED * STEP, LEFT, RIGHT), clamp(y + iy * SPEED * STEP, TOP, BOTTOM);
}

fn input_at(i: i64) -> f64, f64 {
    if i < 0 { return 0.0, 0.0; }
    return w.ix[i % KEEP], w.iy[i % KEEP];
}

fn server_at(i: i64) -> f64, f64 {
    if i < 0 { return 30.0, 44.0; }
    return w.sx[i % KEEP], w.sy[i % KEEP];
}

// Nobody playing: chase where the ball is about to be, so it gets bumped, then wander off.
fn replay() -> Input {
    let t = sim_time();
    let here = max(w.n - 1, 0);
    let bx, by = ball(w.n + 40);
    let chase = t % 6.0 < 3.4;
    let tx = if chase { bx } else { 80 + 58 * sin(0.7 * t) };
    let ty = if chase { by } else { 42 + 26 * sin(1.1 * t + 0.5) };
    let dx = tx - w.sx[here % KEEP];
    let dy = ty - w.sy[here % KEEP];
    let d = max(hypot(dx, dy), 0.001);
    let go = clamp(d / 6, 0.0, 1.0);
    return Input { x: dx / d * go, y: dy / d * go };
}

fn step(ctrl: Pad, ping: f64, predict: bool) {
    let n = w.n;
    let d = floor(ping / 1000.0 / STEP + 0.5) as i64;
    w.d = d;
    w.ix[n % KEEP] = ctrl.x;
    w.iy[n % KEEP] = ctrl.y;

    // The server applies the input that left the client `d` steps ago.
    let jx, jy = input_at(n - d);
    let ox, oy = server_at(n - 1);
    var sx, sy = walk_step(ox, oy, jx, jy);
    let bx, by = ball(n);
    let gap = hypot(sx - bx, sy - by);
    if gap < 12 {
        // Pushed clear of the ball, and a little further.
        sx = clamp(bx + (sx - bx) / gap * 20, LEFT, RIGHT);
        sy = clamp(by + (sy - by) / gap * 20, TOP, BOTTOM);
    }
    w.sx[n % KEEP] = sx;
    w.sy[n % KEEP] = sy;
    w.tx = sx;
    w.ty = sy;

    // The newest state to arrive was sent `d` steps ago, so it holds your inputs up to step n - 2d.
    let rx, ry = server_at(n - d);
    w.rx = rx;
    w.ry = ry;
    var x = rx;
    var y = ry;
    if predict {
        // Prediction: start from the server's state, then replay every input it has not seen yet.
        for i in n - 2 * d + 1..n + 1 {
            let ix, iy = input_at(i);
            x, y = walk_step(x, y, ix, iy);
        }
    }
    w.x = x;
    w.y = y;
    w.n = n + 1;
}

fn blob(x: f64, y: f64, body: const u8[:]) {
    radial_glow(x, y, 13, "#24ffcb77", "#24ffcb00");
    ell(x, y + 5.6, 5, 1.3, "#07080f");
    round_rect(x - 5, y - 5, 10, 10, 3, INK);
    round_rect(x - 4.3, y - 4.4, 8.6, 8.2, 2.7, body);
    round_rect(x - 3.4, y - 2.6, 6.8, 4.2, 1.7, "#182541");
    rect(x - 2.1, y - 1.8, 1.2, 2.2, WHITE);
    rect(x + 0.9, y - 1.8, 1.2, 2.2, WHITE);
}

export "client-prediction" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let ping = number_control("ping", 200);
    let predict = toggle("predict");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()), ping, predict);
    }

    draw_image("bg/hull.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.36)");
    rect(6, 6, 148, 72, "rgba(18,23,42,0.24)");
    box(6, 6, 148, 72, "#4b6187");

    // The ball, which only the server knows about.
    let bx, by = ball(w.n - 1);
    ell(bx, by + 8, 8, 2, "#0a0b14");
    radial_glow(bx, by, 16, "#ff4b7377", "#ff4b7300");
    ell(bx, by, 8, 8, "#4a1620");
    ell(bx, by, 6.6, 6.6, RED);
    ell(bx - 2, by - 2.4, 2, 1.6, "#ffb3ba");

    // The server's copy of you right now, then the newest copy the client has heard of.
    ring(w.tx, w.ty, 7.5, WHITE, 2, 1.5);
    ring(w.rx, w.ry, 5.8, SKY);
    // How far the client's picture is from the server's.
    line(w.x, w.y, w.tx, w.ty, "#8a90b8", 1, 1.5);
    blob(w.x, w.y, MINT);

    // The wire: your inputs go right, the server's states come back left.
    rect(0, 79, W, 21, "#071022f0");
    label("INPUT", 2, 84, MINT, 5);
    label("STATE", 158, 89, SKY, 5, 2);
    label("YOU", 8, 0.8, MINT, 4.5);
    label("SERVER", 80, 0.8, WHITE, 4.5, 1);
    label("REPLY", 152, 0.8, SKY, 4.5, 2);
    line(22, 86, 138, 86, "#4b6187");
    line(22, 92, 138, 92, "#4b6187");
    if w.d > 0 {
        for k in w.d {
            if k % 3 != 0 { continue; }
            let u = (k + 0.5) / w.d;
            rect(22 + 116 * u - 1.5, 84.5, 3, 3, MINT);
            rect(138 - 116 * u - 1.5, 90.5, 3, 3, SKY);
        }
    }
}
