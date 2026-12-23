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

// ---- the picture ----
fn deck(time: f64) {
    shape3(BLOCK, 80, 52, -5, 520, 380, 4, "#1c2547", GRAIN);
    shape3(BLOCK, 80, 42, -1.6, 154, 78, 3, "#54628f", METAL);
    for i in 60 {
        let x = 6 + (i % 10) * 14.8 + 7.4;
        let y = 6 + (i / 10) * 12.0 + 6;
        shape3(BLOCK, x, y, 0, 14.4, 11.6, 0.4, if (i % 10 + i / 10) % 2 == 0 { "#4a6fc0" } else { "#4263b0" });
    }
    for k in 2 {
        let s = k * 2 - 1;
        shape3(BLOCK, 80, 42 + s * 38, 1.2, 154, 2.4, 3.4, "#3b4670", METAL);
        shape3(BLOCK, 80 + s * 76, 42, 1.2, 2.4, 78, 3.4, "#3b4670", METAL);
        rod3(4, 42 + s * 38, 3.2, 156, 42 + s * 38, 3.2, 0.34, "#5ad7ff", NEON);
        rod3(80 + s * 76, 4, 3.2, 80 + s * 76, 80, 3.2, 0.34, "#5ad7ff", NEON);
    }
    // Your computer on the left, the server on the right, and the wire between them.
    shape3(BLOCK, 13, 91, 0, 17, 11, 1, "#c9d3ee", METAL);
    push3(13, 86.4, 5.6, 0, 0.25);
    shape3(BLOCK, 0, 0, 0, 17, 0.9, 10.4, "#c9d3ee", METAL);
    shape3(BLOCK, 0, 0.6, 0, 15, 0.3, 8.6, "#1c8f77", NEON);
    pop3();
    for i in 3 {
        shape3(BLOCK, 141 + i * 7, 90, 6, 6, 9, 16, "#2f3a63", METAL);
        for k in 4 {
            let on = sin(time * (5 + k) + i * 2 + k) > 0;
            shape3(BLOCK, 141 + i * 7, 94.6, 2 + k * 3.2, 4.4, 0.3, 1.4, if on { "#6fc4ff" } else { "#22406e" }, if on { NEON } else { 0.0 });
        }
    }
    for k in 2 { rod3(22, 87.5 + k * 6, 0, 137, 87.5 + k * 6, 0, 0.7, "#0d142c", METAL); }
}

// The heavy ball: a spiked boulder that rolls the way it is going.
fn boulder(x: f64, y: f64, step: f64) {
    let ax, ay = ball(step + 1);
    let head = atan2(ay - y, ax - x);
    push3(x, y, 7, head, 0, step * STEP * 5);
    shape3(BALL, 0, 0, 0, 13, 13, 13, "#e33350", METAL);
    for i in 14 {
        // Spikes spread evenly over the sphere.
        let z = 1 - 2 * (i + 0.5) / 14.0;
        let a = i * 2.39996;
        let r = sqrt(1 - z * z);
        rod3(5.6 * r * cos(a), 5.6 * r * sin(a), 5.6 * z, 8.2 * r * cos(a), 8.2 * r * sin(a), 8.2 * z, 0.75, "#ffd0b8", METAL);
    }
    pop3();
}

export "client-prediction" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let ping = number_control("ping", 200);
    let predict = toggle("predict");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()), ping, predict);
    }

    scene3(time, 0.03 * sin(time * 0.3), 0.98, 0.93, "#101a3c", "#46529a", 80, 52, 0, 380);
    deck(time);
    // The ball, which only the server knows about.
    let bx, by = ball(w.n - 1);
    boulder(bx, by, w.n - 1.0);

    // The server's copy of you right now, then the newest copy the client has heard of.
    for k in 8 {
        let a = k * PI / 4 + time;
        rod3(w.tx + 6.6 * cos(a), w.ty + 6.6 * sin(a), 0.8, w.tx + 6.6 * cos(a + 0.45), w.ty + 6.6 * sin(a + 0.45), 0.8, 0.5, "#ffffff", NEON);
    }
    shape3(CONE, w.tx, w.ty, 19 + sin(time * 5), 3.4, 3.4, 4, "#ffffff", NEON, 0, PI);
    hoop3(w.rx, w.ry, 0.6, 5, 0.5, "#4aa8ff", NEON);
    // How far the client's picture is from the server's.
    let off = hypot(w.tx - w.x, w.ty - w.y);
    let beads = (off / 3) as i64;
    for k in beads { shape3(BALL, w.x + (w.tx - w.x) * (k + 0.5) / beads, w.y + (w.ty - w.y) * (k + 0.5) / beads, 1.2, 1, 1, 1, "#ffd447", NEON); }

    // What you see.
    let ix, iy = input_at(w.n - 1);
    let moving = hypot(ix, iy) > 0.1;
    push3(w.x, w.y, 0.2, if moving { atan2(iy, ix) - PI / 2 } else { 0.0 }, 0, 0, 0.95);
    bot3(if moving { time * 14 } else { 0.0 }, "#2fe0b0");
    pop3();

    // The wire: your inputs go right, the server's states come back left.
    if w.d > 0 {
        let gap = if w.d > 20 { 4 } else { 2 };
        for k in w.d {
            if (w.n - k) % gap != 0 { continue; }
            let u = (k + 0.5) / w.d;
            let jx, jy = input_at(w.n - 1 - k);
            let busy = hypot(jx, jy) > 0.1;
            shape3(ROUND, 22 + 114 * u, 87.5, 1.4, 2.6, 2.6, if busy { 3.0 } else { 1.4 }, "#35f0b8", NEON);
            shape3(ROUND, 136 - 114 * u, 93.5, 1.4, 2.6, 2.6, 2.2, "#4aa8ff", NEON);
        }
    }
    finish3();

    label3("your inputs", 48, 83.6, 0.2, 3.4, "#8dffdf");
    label3("server's answers", 110, 98.2, 0.2, 3.4, "#a5d4ff");
    opacity(0.86);
    round_rect(3, 3, 154, 8.4, 2.4, "#101836");
    opacity(1);
    ell(8.6, 7.2, 1.7, 1.7, "#35f0b8");
    label("what you see", 12, 5.3, WHITE, 3.6);
    ring_w(56, 7.2, 1.6, WHITE, 0.7);
    label("server now", 59.6, 5.3, WHITE, 3.6);
    ring_w(97, 7.2, 1.6, "#4aa8ff", 0.7);
    label("newest answer", 100.6, 5.3, WHITE, 3.6);
}
