namespace soft_body_lesson;
import stage;
import kit;
import std;
import math;

// A squishy blob from two forces. A ring of points is joined by springs, which keep the
// outline from stretching. Inside is a pressure, like air in a balloon, that pushes every
// edge outward, harder the smaller the blob gets, so the area stays about the same.
// Squash it and the pressure pushes back. Drop the pressure and the ring just collapses.

let N = 24;                    // points on the ring
let R = 13.0;                  // radius of the blob when it is round
let GRAVITY = 200.0;
let SUB = 4;                   // physics steps per kit step
let LOOP = 12.0;

struct World {
    x: f64[24] = [0.0; 24],
    y: f64[24] = [0.0; 24],
    vx: f64[24] = [0.0; 24],
    vy: f64[24] = [0.0; 24],
    tilt: f64 = 0,             // how far the world is tipped, in radians
    touching: bool = false,
}
var w = World {};

// The ground is a table of heights, one per unit of width, built once.
var hills: f64[161] = [88.0; 161];
var hills_ready = false;

fn build_hills() {
    for i in 161 {
        let x = i as f64;
        let rise = 9.0 * exp(-pow((x - 88) / 10, 2));
        hills[i] = 84 + 2 * sin(x * 0.09) - rise + 7 * clamp((x - 122) / 20, 0.0, 1.0);
    }
    hills_ready = true;
}

fn ground_at(x: f64) -> f64 {
    let c = clamp(x, 0.0, 159.99);
    let i = floor(c) as i64;
    let f = c - i;
    return hills[i] * (1 - f) + hills[i + 1] * f;
}

fn spawn(cx: f64, cy: f64) {
    for i in N {
        let a = 2 * PI * i / N;
        w.x[i] = cx + R * cos(a);
        w.y[i] = cy + R * sin(a);
        w.vx[i] = 0;
        w.vy[i] = 0;
    }
    w.tilt = 0;
}

fn restart() {
    w = World {};
    if !hills_ready { build_hills(); }
    spawn(30, 30);
}

// Nobody playing: drop and squash, tip the world to roll over the hill, hop, and roll back.
fn replay() -> Input {
    let t = sim_time();
    if t > 1.7 && t < 4.3 { return Input { x: 1 }; }
    if t > 4.6 && t < 4.7 { return Input { jump: true }; }
    if t > 6.0 && t < 8.6 { return Input { x: -1 }; }
    if t > 9.0 && t < 9.1 { return Input { jump: true }; }
    return Input {};
}

// Area of the polygon by the shoelace formula.
fn area() -> f64 {
    var a = 0.0;
    for i in N {
        let j = (i + 1) % N;
        a = a + w.x[i] * w.y[j] - w.x[j] * w.y[i];
    }
    return a * 0.5;
}

// One small physics step. `h` is its length in seconds.
fn physics(h: f64, pressure: f64, stiff: f64) {
    var fx = [0.0; 24];
    var fy = [0.0; 24];
    let chord = 2 * R * sin(PI / N);
    let chord2 = 2 * R * sin(2 * PI / N);
    let rest = PI * R * R * 0.995;
    let a = max(area(), rest * 0.25);
    let p = pressure * 340.0 * rest / a;
    let k = stiff * 14000.0;
    for i in N {
        let j = (i + 1) % N;
        let l = (i + 2) % N;
        // The air pushes each edge straight out. The outward direction of an edge is its
        // vector turned a quarter turn, and its length is already in the vector.
        let ex = w.x[j] - w.x[i];
        let ey = w.y[j] - w.y[i];
        fx[i] += p * ey * 0.5;
        fy[i] -= p * ex * 0.5;
        fx[j] += p * ey * 0.5;
        fy[j] -= p * ex * 0.5;
        // A spring along the edge, with damping so it settles.
        let len = max(hypot(ex, ey), 0.0001);
        let ux = ex / len;
        let uy = ey / len;
        let rel = (w.vx[j] - w.vx[i]) * ux + (w.vy[j] - w.vy[i]) * uy;
        let f = k * (len - chord) + 45 * rel;
        fx[i] += f * ux;
        fy[i] += f * uy;
        fx[j] -= f * ux;
        fy[j] -= f * uy;
        // A weaker spring to the second neighbour keeps the outline from kinking.
        let bx = w.x[l] - w.x[i];
        let by = w.y[l] - w.y[i];
        let blen = max(hypot(bx, by), 0.0001);
        let bf = k * 0.8 * (blen - chord2) + 20 * ((w.vx[l] - w.vx[i]) * bx + (w.vy[l] - w.vy[i]) * by) / blen;
        fx[i] += bf * bx / blen;
        fy[i] += bf * by / blen;
        fx[l] -= bf * bx / blen;
        fy[l] -= bf * by / blen;
    }
    let gx = GRAVITY * sin(w.tilt);
    let gy = GRAVITY * cos(w.tilt);
    w.touching = false;
    for i in N {
        w.vx[i] = (w.vx[i] + (fx[i] + gx) * h) * 0.999;
        w.vy[i] = (w.vy[i] + (fy[i] + gy) * h) * 0.999;
        w.x[i] += w.vx[i] * h;
        w.y[i] += w.vy[i] * h;
        // Hold each point on top of the ground, and slow it down along the ground.
        let top = ground_at(w.x[i]) - 1.0;
        if w.y[i] > top {
            let s = (ground_at(w.x[i] + 1) - ground_at(w.x[i] - 1)) * 0.5;
            let nl = sqrt(s * s + 1);
            let nx = s / nl;
            let ny = -1 / nl;
            w.y[i] = top;
            let into = w.vx[i] * nx + w.vy[i] * ny;
            if into < 0 {
                w.vx[i] -= into * nx;
                w.vy[i] -= into * ny;
            }
            w.vx[i] = w.vx[i] * 0.985;
            w.touching = true;
        }
        if w.x[i] < 3 { w.x[i] = 3; w.vx[i] = max(w.vx[i], 0.0); }
        if w.x[i] > 157 { w.x[i] = 157; w.vx[i] = min(w.vx[i], 0.0); }
    }
}

fn step(ctrl: Pad, pressure: f64, stiff: f64) {
    w.tilt = approach(w.tilt, ctrl.x * 0.5, 3.0 * STEP);
    if ctrl.jump_pressed {
        // A push from below: every point gets thrown up, and the pressure does the rest.
        for i in N { w.vy[i] -= 105; }
    }
    for s in SUB {
        physics(STEP / SUB, pressure, stiff);
    }
}

// ---- drawing ----

fn centre() -> f64, f64 {
    var cx = 0.0;
    var cy = 0.0;
    for i in N {
        cx = cx + w.x[i];
        cy = cy + w.y[i];
    }
    return cx / N, cy / N;
}

// The physics is flat: x across and y down. The picture stands it up and gives it thickness.
fn high(y: f64) -> f64 { 100 - y }

let SWEETS = ["#ff7c9c", "#5fdca4", "#ffd23c", "#7fb4ff", "#c79bff"];

fn sweet_tree(x: f64, y: f64, size: f64, i: i64, t: f64) {
    push3(x, y, high(ground_at(x)) - 1, 0, 0, 0.05 * sin(t * 2.2 + i), size);
    rod3(0, 0, 0, 0, 0, 16, 1.1, "#fff1dc");
    for k in 4 { shape3(DRUM, 0, 0, 2.5 + k * 4, 2.5, 2.5, 1.4, "#ff8fa8"); }
    shape3(BALL, 0, 0, 21, 15, 13, 14, SWEETS[i % 5]);
    for k in 5 { shape3(ROCK, 5.4 * cos(k * 1.257 + 0.5), 5.4, 21 + 4.8 * sin(k * 1.257 + 0.5), 2.2, 2, 2.2, "#ffffff"); }
    pop3();
}

fn flower(x: f64, y: f64, i: i64, t: f64) {
    push3(x, y, high(ground_at(x)) - 0.5, 0, 0, 0.14 * sin(t * 2.4 + i));
    rod3(0, 0, 0, 0, 0, 5, 0.4, "#2f9a4a");
    for k in 5 { shape3(ROCK, 1.6 * cos(k * 1.257), 0, 5.4 + 1.6 * sin(k * 1.257), 2, 1.2, 2, if i % 2 == 0 { "#ffffff" } else { "#ff9cc2" }); }
    shape3(ROCK, 0, 0.7, 5.4, 1.7, 1.2, 1.7, "#ffcf3c");
    pop3();
}

fn storybook(t: f64) {
    scene3(t, 0, 0.16, 1, "#35b4f5", "#fff0c4", 80, 0, 50, 420);
    // Tipping the world turns everything in it about the middle. Down stays down.
    push3(80, 0, 50, 0, 0, w.tilt * 0.36);
    push3(-80, 0, -50);
    // A sun with petals.
    for k in 10 { shape3(BALL, 128 + 13 * cos(k * 0.628 + t * 0.3), -90, 78 + 13 * sin(k * 0.628 + t * 0.3), 6.4, 4, 6.4, "#ff9d1f", NEON); }
    shape3(BALL, 128, -88, 78, 21, 12, 21, "#ffcf2e", NEON);
    for s in 2 { shape3(BALL, 124.6 + s * 7, -81, 79.5, 2.2, 1.4, 3, "#6b3f1c"); }
    for k in 7 { shape3(ROCK, 128 + (k - 3.0) * 1.3, -81, 73.4 + abs(k - 3.0) * abs(k - 3.0) * 0.24, 1.8, 1.4, 1.4, "#6b3f1c"); }
    // Clouds and far hills.
    for i in 5 {
        let x = (i * 57 + t * (1.4 + i * 0.3)) % 260.0 - 50;
        let z = 70 + 13 * sin(i * 2.4);
        for k in 3 { shape3(BALL, x + k * 8 - 8, -110, z + (if k == 1 { 2.4 } else { 0.0 }), 15, 9, if k == 1 { 12.0 } else { 8.0 }, "#ffffff"); }
    }
    for i in 6 { shape3(BALL, -34 + i * 46, -76 - (i % 2) * 22, 0, 82, 50, 54 + (i % 3) * 14, if i % 2 == 0 { "#a8ee6c" } else { "#7fdc74" }); }
    // The ground is the same table of heights the physics uses.
    for i in 62 {
        let x = -44 + i * 4.0;
        let a = ground_at(x);
        let b = ground_at(x + 4);
        let mid = high((a + b) / 2);
        shape3(BLOCK, x + 2, 0, mid - 34, 4.1, 50, 64, if (i / 2) % 2 == 0 { "#ffb469" } else { "#ffa050" });
        shape3(BLOCK, x + 2, 0, mid - 2, 4.4 / cos(atan2(b - a, 4.0)), 54, 4, if (i / 2) % 2 == 0 { "#7df05c" } else { "#68e04e" }, 0, 0, 0, atan2(b - a, 4.0));
    }
    for i in 6 { sweet_tree(-12 + i * 37.0, -17 - (i % 2) * 5, 0.85 + 0.2 * scenic_seed(i), i, t); }
    for i in 11 { flower(3 + i * 15.6, if i % 2 == 0 { 19.0 } else { -9.0 }, i, t + i); }
}

// The ring of points is the outline. A ball sits just inside each one, and a big one fills the middle.
fn blob(wire: bool, pressure: f64, t: f64) {
    let cx, cy = centre();
    var top = 0;
    var wide = 0.0;
    var tall = 0.0;
    var vx = 0.0;
    for i in N {
        if w.y[i] < w.y[top] { top = i; }
        wide = max(wide, abs(w.x[i] - cx));
        tall = max(tall, abs(w.y[i] - cy));
        vx += w.vx[i] / N;
    }
    let skin = "#ffe23a";
    let round = min(wide, tall);
    for i in N {
        let dx = w.x[i] - cx;
        let dy = w.y[i] - cy;
        let far = max(hypot(dx, dy), 0.1);
        let r = min(9.6, far * 0.86);
        let s = (far - r) / far;
        shape3(BALL, cx + dx * s, 0, high(cy + dy * s), r * 2, r * 2, r * 2, skin);
    }
    shape3(BALL, cx, 0, high(cy), wide * 1.8, min(23.0, round * 1.9), tall * 1.8, skin);
    // A sprout on whichever point is on top.
    let sway = sin(t * 9) * 1.1 - clamp(vx * 0.05, -3.0, 3.0);
    let tx = w.x[top];
    let tz = high(w.y[top]) - 0.6;
    rod3(tx, 0, tz, tx + sway * 0.5, 0, tz + 4.4, 0.7, "#3f9a3c");
    for s in 2 { shape3(BALL, tx + sway * 0.6 + (s * 2 - 1.0) * 2.6, 0, tz + 5.4, 5.4, 2.2, 2.6, "#5fd34a", 0, 0, 0, (s - 0.5) * -0.9); }

    // The face sits at the middle of the points and squashes with them.
    let ex = clamp(wide / R, 0.5, 1.4);
    let ez = clamp(tall / R, 0.35, 1.4);
    let front = 10.8;
    light3(cx - 8, 40, high(cy) + 16, 46);
    let look = cx + 3.4 * sin(w.tilt);
    let cz = high(cy);
    let wink = t % 3.4 > 3.16;
    for s in 2 {
        let side = s * 2 - 1.0;
        let shut = !w.touching || (wink && s == 1);
        let eye = if shut { 1.0 } else { 5.2 };
        shape3(BALL, look + side * 3.7 * ex, front - 0.4, cz + 1.8 * ez, 3.6 * ex, 2.2, eye * ez, "#2a1612");
        if !shut { shape3(BALL, look + (side * 3.7 - 0.6) * ex, front + 0.7, cz + 2.9 * ez, 1.3 * ex, 0.8, 1.5 * ez, "#ffffff"); }
        shape3(BALL, look + side * 7 * ex, front - 2, cz - 1.8 * ez, 3.6 * ex, 2, 2.2 * ez, "#ff8a7a");
    }
    if w.touching {
        for k in 5 { shape3(ROCK, look + (k - 2.0) * 1.1 * ex, front + 0.1, cz + (abs(k - 2.0) * 0.5 - 3) * ez, 1.5 * ex, 1.2, 1.2 * ez, "#5a1f1c"); }
    } else {
        shape3(BALL, look, front - 0.3, cz - 3 * ez, 4.4 * ex, 2, 5 * ez, "#5a1f1c");
        shape3(BALL, look, front + 0.4, cz - 4.2 * ez, 2.8 * ex, 1.2, 2 * ez, "#ff6f86");
    }

    if wire {
        // Springs along the ring, and an arrow on every edge for the push of the air.
        let a = max(area(), PI * R * R * 0.25);
        let p = pressure * 340.0 * PI * R * R * 0.995 / a;
        for i in N {
            let j = (i + 1) % N;
            let dx = w.x[j] - w.x[i];
            let dy = w.y[j] - w.y[i];
            let mx = (w.x[i] + w.x[j]) / 2;
            let my = (w.y[i] + w.y[j]) / 2;
            let s = p * 0.0042;
            rod3(w.x[i], 14, high(w.y[i]), w.x[j], 14, high(w.y[j]), 0.42, "#3a2a7a");
            shape3(ROCK, w.x[i], 14.4, high(w.y[i]), 2.2, 2.2, 2.2, "#ffffff");
            if s > 0.02 {
                rod3(mx, 14, high(my), mx + dy * s, 14, high(my - dx * s), 0.45, "#ff2bb0", NEON);
                shape3(CONE, mx + dy * s, 14, high(my - dx * s), 2, 2, 2.6, "#ff2bb0", NEON, 0, 0, atan2(dy, dx) );
            }
        }
    }
}

export "soft-body" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let pressure = number_control("pressure", 1);
    let stiff = number_control("stiffness", 1);
    let wire = toggle("wire");
    let steps, reset = advance(time, dt, LOOP);
    if reset || !hills_ready { restart(); }
    for i in steps {
        step(tick(replay()), pressure, stiff);
    }
    storybook(sim_time());
    blob(wire, pressure, sim_time());
    pop3();
    pop3();
    finish3();
}
