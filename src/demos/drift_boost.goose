namespace drift_boost_lesson;
import stage;
import kit;
import std;
import math;

// A kart that charges a mini-turbo while it drifts. Holding the drift button through a corner
// fills a charge meter. The meter has stages, and the sparks change colour as each one is
// reached. Letting go gives a burst of speed that is longer for a higher stage.

let LOOP = 22.0;
let VIEW = 2.3;          // zoom of the follow camera
let HALF = 13.0;         // half the road width
let CRUISE = 76.0;
let BOOSTED = 118.0;
let PER = 11;            // curve points between two corners
let N = 143;             // points on the track centre line (13 corners)

// Charge needed for each stage, in seconds of drifting at charge speed 1.
let STAGE_AT = [0.0, 0.5, 1.1, 1.8];
// How long the burst lasts after releasing at each stage.
let BURST = [0.0, 0.6, 1.1, 1.7];
let SPARK_COLOUR = ["#f1efe4", "#4fa3ff", "#ff9a2e", "#c56bff"];

// The track: a closed loop through these points, smoothed with a Catmull-Rom curve.
let CORNERS = [
    -2.0, 0.0, 100.0, -10.0, 190.0, 10.0, 232.0, 70.0, 190.0, 130.0, 112.0, 138.0, 82.0, 178.0,
    112.0, 224.0, 62.0, 262.0, -20.0, 242.0, -52.0, 182.0, -42.0, 110.0, -30.0, 50.0,
];
var track_x: f64[143] = [0.0; 143];
var track_y: f64[143] = [0.0; 143];
var norm_x: f64[143] = [0.0; 143];   // which way is sideways at each point, length 1
var norm_y: f64[143] = [0.0; 143];
var built = false;

struct Kart {
    x: f64 = 0, y: f64 = 0, heading: f64 = 0, speed: f64 = 70,
    drift: f64 = 0,          // 0 = driving, -1 or 1 = drifting to that side
    charge: f64 = 0,         // seconds of drifting, scaled by charge speed
    burst: f64 = 0,          // seconds of boost left
    spin: f64 = 0,           // how far the body is turned out of line with the path
    spawn: i64 = 0,
}
var k = Kart {};
var near = 0;                // index of the closest track point

struct Spark { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, life: f64 = 0, colour: i64 = 0 }
var sparks: Spark[72] = [Spark {}; 72];
var next_spark = 0;

fn noise(n: i64) -> f64 {
    let s = sin(n * 12.9898 + 4.1414) * 43758.5453;
    return s - floor(s);
}

fn catmull(a: f64, b: f64, c: f64, d: f64, t: f64) -> f64 {
    return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t);
}

fn build_track() {
    let corners = 13;
    var n = 0;
    for i in corners {
        for j in PER {
            if n < N {
                let t = j as f64 / PER;
                let p0 = (i + corners - 1) % corners;
                let p1 = i;
                let p2 = (i + 1) % corners;
                let p3 = (i + 2) % corners;
                track_x[n] = catmull(CORNERS[p0 * 2], CORNERS[p1 * 2], CORNERS[p2 * 2], CORNERS[p3 * 2], t);
                track_y[n] = catmull(CORNERS[p0 * 2 + 1], CORNERS[p1 * 2 + 1], CORNERS[p2 * 2 + 1], CORNERS[p3 * 2 + 1], t);
                n += 1;
            }
        }
    }
    // Sideways at each point comes from its two neighbours, so the road has no gaps in a bend.
    for i in N {
        let dx = track_x[(i + 1) % N] - track_x[(i + N - 1) % N];
        let dy = track_y[(i + 1) % N] - track_y[(i + N - 1) % N];
        let len = hypot(dx, dy);
        norm_x[i] = -dy / len;
        norm_y[i] = dx / len;
    }
    built = true;
}

fn start_over() {
    k = Kart { x: track_x[0], y: track_y[0] };
    k.heading = atan2(track_y[3] - track_y[0], track_x[3] - track_x[0]);
    near = 0;
    for i in 72 { sparks[i] = Spark {}; }
}

fn stage_of(charge: f64) -> i64 {
    var s = 0;
    for i in 4 {
        if charge >= STAGE_AT[i] && i > 0 { s = i; }
    }
    return s;
}

// The angle between where the kart points and the track point `ahead` steps further on.
fn bend_to(ahead: i64) -> f64 {
    let i = (near + ahead) % N;
    return angle_delta(k.heading, atan2(track_y[i] - k.y, track_x[i] - k.x));
}

// The autopilot: steer at a point on the track a little ahead. Hold the drift button when a bend
// is coming, and let go once it has gone by.
fn autopilot() -> Input {
    let aim = bend_to(4);
    var steer = clamp(aim * 2.6, -1.0, 1.0);
    let bend = bend_to(11);
    var hold = false;
    if k.drift == 0 {
        if abs(bend) > 0.5 && k.speed > 40 {
            hold = true;
            steer = (if bend > 0 { 1.0 } else { -1.0 }) * max(abs(steer), 0.5);
        }
    } else {
        hold = bend * k.drift > 0.12;
    }
    return Input { x: steer, jump: hold };
}

fn burst_sparks(x: f64, y: f64, vx: f64, vy: f64, colour: i64, life: f64) {
    sparks[next_spark] = Spark { x, y, vx, vy, life, colour };
    next_spark = (next_spark + 1) % 72;
}

fn step(ctrl: Pad, boost_on: bool, rate: f64) {
    // Start a drift: the button plus a steering direction.
    if ctrl.jump && k.drift == 0 && abs(ctrl.x) > 0.25 && k.speed > 40 {
        k.drift = if ctrl.x > 0 { 1.0 } else { -1.0 };
        k.charge = 0;
    }
    // Let go: the stage reached decides how long the burst lasts.
    if k.drift != 0 && !ctrl.jump {
        if boost_on {
            let got = stage_of(k.charge);
            if got > 0 { k.burst = BURST[got]; }
        }
        k.drift = 0;
        k.charge = 0;
    }

    // Steering. A drift turns at its own rate, and steering into the bend tightens it.
    var turn = ctrl.x * 1.9;
    if k.drift != 0 {
        turn = k.drift * (1.5 + 0.8 * ctrl.x * k.drift);
        k.charge += STEP * rate;
    }
    k.heading += turn * STEP;
    k.spin = approach(k.spin, k.drift * 0.45, 3.0 * STEP);

    // Speed eases toward cruising, or toward the boosted speed while the burst lasts.
    var want = CRUISE;
    if k.burst > 0 {
        want = BOOSTED;
        k.burst -= STEP;
    }
    k.speed = approach(k.speed, want, (if want > k.speed { 150.0 } else { 40.0 }) * STEP);
    k.x += cos(k.heading) * k.speed * STEP;
    k.y += sin(k.heading) * k.speed * STEP;

    // Closest point on the track, and a wall at the edge of the road.
    var best = 1.0e9;
    for i in N {
        let d = hypot(track_x[i] - k.x, track_y[i] - k.y);
        if d < best { best = d; near = i; }
    }
    if best > HALF - 2 {
        let push = (best - (HALF - 2)) / best;
        k.x += (track_x[near] - k.x) * push;
        k.y += (track_y[near] - k.y) * push;
        k.speed = max(k.speed * 0.985, 50.0);
    }

    // Sparks from both rear wheels while drifting, in the colour of the stage reached.
    k.spawn += 1;
    let back_x = -cos(k.heading);
    let back_y = -sin(k.heading);
    if k.drift != 0 && k.spawn % 2 == 0 {
        let colour = stage_of(k.charge);
        for side in 2 {
            let s = (if side == 0 { -1.0 } else { 1.0 });
            let jitter = noise(k.spawn * 2 + side);
            let wx = k.x + back_x * 3.2 - back_y * s * 1.9;
            let wy = k.y + back_y * 3.2 + back_x * s * 1.9;
            // Sparks fly out sideways on the outside of the bend, and a little backward.
            let out = -k.drift * 0.6 + (jitter - 0.5) * 0.8;
            let vx = back_x * (14 + 22 * jitter) - back_y * out * 30;
            let vy = back_y * (14 + 22 * jitter) + back_x * out * 30;
            burst_sparks(wx, wy, vx, vy, colour, 0.25 + 0.2 * noise(k.spawn * 3 + side));
        }
    }
    // Flames from the exhaust during the burst.
    if k.burst > 0 && k.spawn % 2 == 0 {
        let jitter = noise(k.spawn + 7);
        burst_sparks(k.x + back_x * 4, k.y + back_y * 4, back_x * (50 + 30 * jitter), back_y * (50 + 30 * jitter), 4, 0.2);
    }
    for i in 72 {
        var p = sparks[i];
        if p.life > 0 {
            p.x += p.vx * STEP;
            p.y += p.vy * STEP;
            p.vx *= 0.97;
            p.vy *= 0.97;
            p.life -= STEP;
            sparks[i] = p;
        }
    }
}

fn draw_road(cx: f64, cy: f64) {
    for i in N {
        let j = (i + 1) % N;
        if abs(track_x[i] - cx) < 90 && abs(track_y[i] - cy) < 60 {
            let ax = track_x[i];
            let ay = track_y[i];
            let bx = track_x[j];
            let by = track_y[j];
            let nx = norm_x[i] * HALF;
            let ny = norm_y[i] * HALF;
            let mx2 = norm_x[j] * HALF;
            let my2 = norm_y[j] * HALF;
            let ex = norm_x[i] * 2.2;
            let ey = norm_y[i] * 2.2;
            let fx = norm_x[j] * 2.2;
            let fy = norm_y[j] * 2.2;
            // Road, then red and white kerbs along both edges.
            quad(ax - nx, ay - ny, ax + nx, ay + ny, bx + mx2, by + my2, bx - mx2, by - my2, "#454a66");
            let kerb = if i % 2 == 0 { "#e8e6ee" } else { "#d94b5a" };
            quad(ax + nx, ay + ny, ax + nx - ex, ay + ny - ey, bx + mx2 - fx, by + my2 - fy, bx + mx2, by + my2, kerb);
            quad(ax - nx, ay - ny, ax - nx + ex, ay - ny + ey, bx - mx2 + fx, by - my2 + fy, bx - mx2, by - my2, kerb);
            if i % 4 == 0 { rect(ax - 0.5, ay - 0.5, 1.2, 1.2, "#6a7090"); }
        }
    }
}

fn draw_kart() {
    save();
    translate(k.x, k.y);
    rotate(k.heading + k.spin);
    // Shadow, body, nose, cab and wheels.
    rect(-3.6, -2.4, 7.6, 5.4, "#00000055");
    rect(-3.8, -2.7, 2.2, 1.4, "#15161f");
    rect(-3.8, 1.3, 2.2, 1.4, "#15161f");
    rect(1.6, -2.7, 2.2, 1.4, "#15161f");
    rect(1.6, 1.3, 2.2, 1.4, "#15161f");
    rect(-3.4, -2.0, 7.4, 4.0, "#2ec4b6");
    rect(2.4, -1.2, 2.2, 2.4, "#22a094");
    rect(-1.4, -1.3, 2.8, 2.6, "#fff3c4");
    rect(-3.8, -1.2, 0.9, 2.4, "#e8e6ee");
    restore();
}

export "drift-boost" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !built { build_track(); start_over(); }
    let boost_on = toggle("boost");
    let rate = number_control("rate", 1.0);
    let steps, reset = advance(time, dt, LOOP);
    if reset { start_over(); }
    for i in steps {
        step(tick(autopilot()), boost_on, rate);
    }

    // The ground, then the world seen by a camera that follows the kart.
    rect(0, 0, 160, 100, "#2b5a48");
    let cx = k.x + cos(k.heading) * 10;
    let cy = k.y + sin(k.heading) * 10;
    save();
    translate(80, 50);
    scale(VIEW, VIEW);
    translate(-cx, -cy);
    draw_road(cx, cy);
    // Sparks and flames.
    additive(true);
    for i in 72 {
        let p = sparks[i];
        if p.life > 0 {
            opacity(min(1.0, p.life * 5));
            let size = if p.colour == 4 { 2.4 } else { 1.3 + 0.4 * p.colour };
            let col = if p.colour == 4 { "#ff8a2a" } else { SPARK_COLOUR[p.colour] };
            rect(p.x - size / 2, p.y - size / 2, size, size, col);
        }
    }
    additive(false);
    opacity(1);
    draw_kart();
    restore();

    // The charge meter: three stages, filled left to right.
    let got = stage_of(k.charge);
    let top = STAGE_AT[3] * 1.1;
    let fill = if k.drift != 0 { min(k.charge / top, 1.0) } else { 0.0 };
    box(48, 90, 64, 6, "#0b0c1a");
    rect(49, 91, 62 * fill, 4, SPARK_COLOUR[got]);
    for i in 3 {
        rect(49 + 62 * STAGE_AT[i + 1] / top - 0.4, 90, 0.8, 6, "#0b0c1a");
    }
    if k.burst > 0 {
        label("TURBO", 80, 82, "#ffd447", 5, 1);
    } else if k.drift != 0 {
        label("DRIFT", 80, 82, SPARK_COLOUR[got], 5, 1);
    }
    signal_jump(clock.prev.jump);
}
