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

fn draw_world() {
    rect(0, 0, 160, 100, "#8cc8ff");
    rect(0, 26, 160, 74, "#a5d6ff");
    rect(0, 52, 160, 48, "#c3e4ff");
    ell(30, 22, 12, 4, "#e8f4ff");
    ell(40, 24, 9, 3.4, "#e8f4ff");
    ell(122, 14, 11, 3.6, "#e8f4ff");
    // Far hills.
    ell(40, 100, 60, 36, "#7ec9a0");
    ell(130, 104, 70, 40, "#6ebd96");
    // The ground, in strips two units wide.
    for i in 80 {
        let x = i * 2.0;
        let a = hills[i * 2];
        let b = hills[i * 2 + 2];
        quad(x, a, x + 2.1, b, x + 2.1, 100, x, 100, "#8a5a44");
        quad(x, a, x + 2.1, b, x + 2.1, b + 3.5, x, a + 3.5, "#4cb86a");
        quad(x, a, x + 2.1, b, x + 2.1, b + 1.2, x, a + 1.2, "#7be08a");
    }
}

fn draw_blob(wire: bool, pressure: f64) {
    let cx, cy = centre();
    // The body: a fan of triangles from the middle to each edge, with an outline on top.
    for i in N {
        let j = (i + 1) % N;
        quad(cx, cy, w.x[i], w.y[i], w.x[j], w.y[j], cx, cy, "#ffd447");
        line(w.x[i], w.y[i], cx, cy, "#ffd447");
    }
    for i in N {
        let j = (i + 1) % N;
        line(w.x[i], w.y[i], w.x[j], w.y[j], "#d98a1c");
    }
    // Eyes and cheeks sit on the middle of the body, so they squash along with it.
    let look = sin(w.tilt) * 2.4;
    ell(cx - 3.3 + look, cy - 1.8, 2.3, 2.6, WHITE);
    ell(cx + 3.3 + look, cy - 1.8, 2.3, 2.6, WHITE);
    ell(cx - 3.0 + look * 1.5, cy - 1.5, 1.1, 1.4, INK);
    ell(cx + 3.6 + look * 1.5, cy - 1.5, 1.1, 1.4, INK);
    ell(cx - 6, cy + 2, 1.5, 1, "#ff9a8a");
    ell(cx + 6, cy + 2, 1.5, 1, "#ff9a8a");
    // A shine on the upper left.
    ell(cx - 5.5, cy - 7, 3, 1.6, "#fff3b0");
    if wire {
        // The springs, and an arrow on every edge for the pressure pushing it out.
        let a = max(area(), PI * R * R * 0.25);
        let p = pressure * 340.0 * PI * R * R * 0.995 / a;
        for i in N {
            let j = (i + 1) % N;
            let ex = w.x[j] - w.x[i];
            let ey = w.y[j] - w.y[i];
            let mx = (w.x[i] + w.x[j]) * 0.5;
            let my = (w.y[i] + w.y[j]) * 0.5;
            let s = p * 0.0035;
            line(mx, my, mx + ey * s, my - ex * s, "#ff2bd6");
            line(w.x[i], w.y[i], w.x[j], w.y[j], INK);
        }
        for i in N { ell(w.x[i], w.y[i], 0.9, 0.9, INK); }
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
    draw_world();
    draw_blob(wire, pressure);
}
