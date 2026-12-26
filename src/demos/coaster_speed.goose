namespace coaster_speed_lesson;
import stage;
import std;
import math;

// A coaster has one motor: the chain that drags the train up the first hill. After that every
// bit of speed is paid for with height, and friction keeps a little of each payment.

let GRAVITY = 9.8;
let STEP = 1.0 / 120.0;
let KNOTS = 24;
let PARTS = 240;         // straight pieces the track is drawn from
let CHAIN = 7.0;         // speed of the lift, metres per second
let CARS = 5;
let GAP = 5.4;           // metres from one car to the next

// The track is a closed loop of points: x and y across the park, z up. The first hill is scaled.
struct Knot { x: f64, y: f64, z: f64, lift: bool }
let PLAN = [
    Knot { 34, 88, 4, false }, Knot { 22, 82, 4, false }, Knot { 16, 70, 6, true }, Knot { 16, 56, 15, true }, Knot { 16, 42, 25, true },
    Knot { 18, 30, 32, true }, Knot { 27, 21, 34, false }, Knot { 40, 20, 24, false }, Knot { 54, 24, 7, false }, Knot { 66, 27, 4, false },
    Knot { 78, 26.5, 8, false }, Knot { 82.5, 25, 16.5, false }, Knot { 73, 23, 24.5, false }, Knot { 63.5, 21, 16.5, false }, Knot { 68, 19.5, 8, false },
    Knot { 80, 18, 4, false }, Knot { 98, 19, 7, false }, Knot { 116, 24, 18, false }, Knot { 132, 34, 21, false }, Knot { 140, 50, 10, false },
    Knot { 134, 68, 5, false }, Knot { 114, 78, 13, false }, Knot { 92, 82, 11, false }, Knot { 62, 88, 5, false },
];

struct Point { x: f64 = 0, y: f64 = 0, z: f64 = 0 }
var track: Point[240] = [Point {}; 240];
var reach: f64[241] = [0.0; 241];     // metres of track up to each point
var made = -1.0;

struct Train { s: f64 = 44, v: f64 = 3, sim: f64 = 0, top: f64 = 0, heavy: f64 = 1, stuck: f64 = 0, laps: i64 = 0 }
var train = Train {};
var was_drag = -1.0;

fn knot_z(i: i64, hill: f64) -> f64 {
    let k = PLAN[i % KNOTS];
    if i % KNOTS >= 2 && i % KNOTS <= 7 { return 4 + (k.z - 4) * (hill - 4) / 30; }
    return k.z;
}

// A smooth curve through every point.
fn curve(a: f64, b: f64, c: f64, d: f64, t: f64) -> f64 {
    return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t);
}
fn build(hill: f64) {
    if made == hill { return; }
    made = hill;
    for i in PARTS {
        let f = i * KNOTS / (PARTS as f64);
        let k = floor(f) as i64;
        let t = f - k;
        let a = PLAN[(k + KNOTS - 1) % KNOTS];
        let b = PLAN[k % KNOTS];
        let c = PLAN[(k + 1) % KNOTS];
        let d = PLAN[(k + 2) % KNOTS];
        track[i] = Point { curve(a.x, b.x, c.x, d.x, t), curve(a.y, b.y, c.y, d.y, t),
            max(curve(knot_z(k + KNOTS - 1, hill), knot_z(k, hill), knot_z(k + 1, hill), knot_z(k + 2, hill), t), 3.2) };
    }
    for i in PARTS {
        let a = track[i];
        let b = track[(i + 1) % PARTS];
        reach[i + 1] = reach[i] + hypot(hypot(b.x - a.x, b.y - a.y), b.z - a.z);
    }
}

// Which piece of track is `s` metres along, and how far into it.
fn piece(s: f64) -> i64, f64 {
    let whole = reach[PARTS];
    var q = s % whole;
    if q < 0 { q += whole; }
    var low = 0;
    var high = PARTS;
    while high - low > 1 {
        let m = (low + high) / 2;
        if reach[m] <= q { low = m; } else { high = m; }
    }
    return low, (q - reach[low]) / max(reach[low + 1] - reach[low], 0.0001);
}
fn place(s: f64) -> Point {
    let i, t = piece(s);
    let a = track[i];
    let b = track[(i + 1) % PARTS];
    return Point { mix_value(a.x, b.x, t), mix_value(a.y, b.y, t), mix_value(a.z, b.z, t) };
}
fn on_chain(s: f64) -> bool {
    let i, t = piece(s);
    let k = i * KNOTS / PARTS;
    return k >= 1 && k <= 5;
}

fn step(drag: f64) {
    train.sim += STEP;
    // The whole train is one weight. Its height is the average of its cars.
    var pull = 0.0;
    var chained = false;
    for c in CARS {
        let s = train.s - c * GAP;
        pull -= GRAVITY * (place(s + 0.5).z - place(s - 0.5).z) / CARS;
        if on_chain(s) { chained = true; }
    }
    train.v += pull * STEP;
    // Wheels rub a fixed amount. Air pushes back harder the faster you go.
    let rub = (0.16 + 0.0016 * train.v * train.v) * drag * STEP;
    train.v = if train.v > 0 { max(train.v - rub, 0) } else { min(train.v + rub, 0) };
    // The chain never lets the train run slower than itself, or slide back.
    if chained && train.v < CHAIN { train.v = min(train.v + 14 * STEP, CHAIN); }
    // Rubber wheels push the train through the station.
    let home = (train.s % reach[PARTS]) > reach[PARTS] - 26 || (train.s % reach[PARTS]) < 14;
    if home { train.v += clamp(6 - train.v, -9 * STEP, 9 * STEP); }
    train.s += train.v * STEP;
    train.top = max(train.top, abs(train.v));
    train.stuck = if abs(train.v) < 1.2 && !chained && !home { train.stuck + STEP } else { max(train.stuck - 0.4 * STEP, 0) };
    // How heavy the riders feel: the push that bends their path, plus gravity, along their spine.
    let a = place(train.s - 16);
    let b = place(train.s - 10);
    let c = place(train.s - 4);
    let bend_z = (a.z - 2 * b.z + c.z) / 36;
    let bend_side = hypot(a.x - 2 * b.x + c.x, a.y - 2 * b.y + c.y) / 36;
    let felt = hypot(1 + bend_z * train.v * train.v / GRAVITY, bend_side * train.v * train.v / GRAVITY);
    train.heavy += (felt - train.heavy) * 8 * STEP;
}

// Heading, climb, and whether the track is upside down here: in the loop, that is where it runs back.
fn frame_at(s: f64) -> f64, f64, bool {
    let a = place(s - 0.7);
    let b = place(s + 0.7);
    let i, t = piece(s);
    return atan2(b.y - a.y, b.x - a.x), atan2(b.z - a.z, max(hypot(b.x - a.x, b.y - a.y), 0.0001)), in_loop(i) && b.x < a.x;
}
fn in_loop(i: i64) -> bool { i * KNOTS / PARTS >= 10 && i * KNOTS / PARTS < 14 }

fn park(t: f64) {
    // A green board with paths, a lake, trees and tents.
    shape3(ROUND, 80, 54, -3, 172, 100, 6, "#4fae4a", GRAIN);
    shape3(ROUND, 80, 54, -6.6, 176, 104, 3, "#8a5a3c", GRAIN);
    shape3(DRUM, 104, 50, 0.1, 44, 30, 0.5, "#f0d79c");
    shape3(DRUM, 104, 50, 0.35, 40, 26, 0.5, "#2fb4e4", WAVES);
    for i in 13 {
        let u = i / 12.0;
        shape3(DRUM, mix_value(38, 78, u), 66 + 5 * sin(u * 5), 0.15, 9, 9, 0.4, "#ecd3a4");
        shape3(DRUM, 57 + 3 * sin(i * 0.8), mix_value(34, 84, u), 0.15, 8, 8, 0.4, "#ecd3a4");
    }
    for i in 34 {
        let x = 4 + 152 * scenic_seed(i * 1.7 + 2);
        let y = if i % 2 == 0 { 7 + 6 * scenic_seed(i + 0.4) } else { 92 + 8 * scenic_seed(i + 0.7) };
        pine3(x, y, 0, 0.55 + 0.5 * scenic_seed(i * 3.1));
    }
    for i in 9 {
        let x = 28 + 14 * scenic_seed(i * 5.3);
        let y = 36 + 28 * scenic_seed(i * 2.9 + 1);
        shape3(DRUM, x, y, 1.6, 0.9, 0.9, 3.4, "#7a4a30");
        shape3(BALL, x, y, 5, 5.5, 5.5, 5.5, if i % 3 == 0 { "#ff9ecb" } else { "#77cf5a" });
    }
    // Striped tents and a wheel.
    for i in 3 {
        let x = 66 + i * 12.0;
        let y = 63 + (i % 2) * 6;
        for k in 6 {
            let a = k * PI / 3;
            shape3(BLOCK, x + 2.6 * cos(a), y + 2.6 * sin(a), 2, 1.6, 2.8, 4, if k % 2 == 0 { "#ffffff" } else if i == 1 { "#3c8dff" } else { "#ff4f6a" }, 0, a);
        }
        shape3(CONE, x, y, 5.6, 9, 9, 4, if i == 1 { "#3c8dff" } else { "#ff4f6a" });
        shape3(BALL, x, y, 8, 1, 1, 1, "#ffd447");
    }
    push3(42, 50, 15, -0.5);
    for k in 12 {
        let a = k * PI / 6 + t * 0.25;
        let n = a + PI / 6;
        rod3(0, 0, 0, 11 * cos(a), 0, 11 * sin(a), 0.32, "#fff4e0");
        rod3(11 * cos(a), 0, 11 * sin(a), 11 * cos(n), 0, 11 * sin(n), 0.5, "#ff5fa8");
        shape3(ROUND, 11 * cos(a), 0, 11 * sin(a) - 1.6, 2.3, 2.3, 2, if k % 3 == 0 { "#ffd447" } else if k % 3 == 1 { "#4fd0ff" } else { "#8be36a" });
    }
    rod3(0, 1, 0, -6, 1.5, -15, 0.7, "#e8eef8");
    rod3(0, 1, 0, 6, 1.5, -15, 0.7, "#e8eef8");
    pop3();
    // People on the paths.
    for i in 22 {
        let u = (scenic_seed(i * 2.3) + t * 0.008 * (if i % 2 == 0 { 1.0 } else { -1.0 }) + 1) % 1;
        let x = if i % 3 == 0 { 57 + 3 * sin(u * 9.6) + (i % 4) - 1.5 } else { mix_value(38, 78, u) };
        let y = if i % 3 == 0 { mix_value(34, 84, u) } else { 66 + 5 * sin(u * 5) + (i % 4) - 1.5 };
        shape3(DRUM, x, y, 1.1, 0.9, 0.9, 1.6, if i % 4 == 0 { "#ff5d6c" } else if i % 4 == 1 { "#3c8dff" } else if i % 4 == 2 { "#ffd447" } else { "#8a5cf0" });
        shape3(BALL, x, y, 2.4, 1, 1, 1, "#ffd9b8");
    }
    // The station.
    shape3(ROUND, 48, 92.5, 1.4, 30, 4, 2.8, "#e9dcc6");
    for i in 4 { rod3(35 + i * 8.7, 93.5, 2, 35 + i * 8.7, 93.5, 9.4, 0.35, "#ffffff"); }
    shape3(ROUND, 48, 91.5, 10, 32, 8, 1.1, "#ff5a4f");
    shape3(ROUND, 48, 91.5, 10.9, 28, 5, 0.9, "#ff8a5c");
}

fn rails(hill: f64) {
    let color = "#ff3d57";
    for i in PARTS {
        let a = track[i];
        let b = track[(i + 1) % PARTS];
        let h = atan2(b.y - a.y, b.x - a.x);
        let sx = if in_loop(i) { 0.0 } else { -sin(h) * 0.95 };
        let sy = if in_loop(i) { 0.95 } else { cos(h) * 0.95 };
        // One heavy beam under two rails.
        // In the loop, "under" means away from its middle.
        var ux = 0.0;
        var uz = -0.9;
        if in_loop(i) || in_loop((i + 1) % PARTS) {
            let far = hypot(a.x - 73, a.z - 14.5);
            ux = (a.x - 73) / far * 0.9;
            uz = (a.z - 14.5) / far * 0.9;
        }
        rod3(a.x + ux, a.y, a.z + uz, b.x + ux, b.y, b.z + uz, 0.62, "#ffffff");
        rod3(a.x + sx, a.y + sy, a.z, b.x + sx, b.y + sy, b.z, 0.3, color);
        rod3(a.x - sx, a.y - sy, a.z, b.x - sx, b.y - sy, b.z, 0.3, color);
        if i % 2 == 0 { rod3(a.x + sx, a.y + sy, a.z, a.x - sx, a.y - sy, a.z, 0.24, "#ffd9dd"); }
        let k = i * KNOTS / PARTS;
        // The chain.
        if k >= 1 && k <= 5 { shape3(BLOCK, a.x, a.y, a.z - 0.1, 0.7, 0.7, 0.35, "#4a4458", METAL); }
        // Legs down to the ground, except where the loop crosses over itself.
        if i % 5 == 0 && a.z > 4.4 && !(k >= 10 && k <= 14) {
            rod3(a.x, a.y, a.z - 1.2, a.x + sx * 2.2, a.y + sy * 2.2, 0, 0.36, "#e6ecf8");
            rod3(a.x, a.y, a.z - 1.2, a.x - sx * 2.2, a.y - sy * 2.2, 0, 0.36, "#e6ecf8");
            if a.z > 14 { rod3(a.x + sx * 1.1, a.y + sy * 1.1, a.z / 2, a.x - sx * 1.1, a.y - sy * 1.1, a.z / 2, 0.26, "#e6ecf8"); }
        }
    }
    // Two tall legs carry the loop.
    for k in 2 {
        rod3(72, 23, 24, 72 + (k * 2 - 1.0) * 5, 30, 0, 0.5, "#e6ecf8");
        rod3(72, 23, 24, 72 + (k * 2 - 1.0) * 5, 14, 0, 0.5, "#e6ecf8");
    }
}

fn cars(t: f64) {
    for c in CARS {
        let s = train.s - c * GAP;
        let p = place(s);
        let yaw, pitch, over = frame_at(s);
        push3(p.x, p.y, p.z, yaw, if over { PI } else { 0.0 }, if over { pitch } else { 0 - pitch }, 1.5);
        shape3(ROUND, 0, 0, 0.95, 3.3, 2.5, 1.4, if c == 0 { "#ffd21f" } else { "#2f6bff" });
        if c == 0 { shape3(BALL, 1.5, 0, 0.95, 2.2, 2.3, 1.4, "#ffd21f"); }
        shape3(BLOCK, -0.1, 0, 1.6, 2.3, 1.8, 0.3, "#1c2142");
        for k in 2 {
            let y = k * 1.0 - 0.5;
            shape3(BALL, 0, y, 2.0, 0.8, 0.8, 1, if (c + k) % 3 == 0 { "#ff5fa8" } else if (c + k) % 3 == 1 { "#ffffff" } else { "#8be36a" });
            shape3(BALL, 0, y, 2.75, 0.75, 0.75, 0.8, "#ffd9b8");
            // Arms go up when the riders feel light.
            if train.heavy < 0.75 { rod3(0, y, 2.2, 0.3, y * 1.5, 3.9, 0.15, "#ffd9b8"); }
        }
        pop3();
    }
}

export "coaster-speed" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let hill = number_control("hill", 34);
    let drag = number_control("drag", 1);
    let moved = made != hill || was_drag != drag;
    build(hill);
    was_drag = drag;
    // Replays are worked out from the start, so any moment can be reached again.
    if moved || time + 0.0001 < train.sim { train = Train {}; }
    while train.sim + STEP <= time { step(drag); }

    scene3(time, -0.10 + angle3(), 0.66, 0.93, "#5db8ff", "#ffe9c9", 80, 62, 10);
    for i in 4 {
        let x = ((i * 53 + time * 1.4) % 230) - 34;
        for k in 3 { shape3(BALL, x + k * 9 - 9, -70, 50 + (i % 2) * 8, 17 - 5 * abs(k - 1.0), 9, 9 - 2 * abs(k - 1.0), "#ffffff"); }
    }
    park(time);
    rails(hill);
    cars(time);
    finish3();

    // One bar holds all the energy. Height and speed trade places inside it.
    let front = place(train.s - 2 * GAP);
    let high = GRAVITY * (front.z - 3.2);
    let fast = 0.5 * train.v * train.v;
    let full = GRAVITY * 34.0;
    round_rect(4, 80, 76, 16, 3, "rgba(20,22,52,0.80)");
    label("HEIGHT", 7.5, 82.4, "#9fe3ff", 3.6);
    label("SPEED", 76.5, 82.4, "#ffd447", 3.6, 2);
    round_rect(7.5, 87.6, 69, 5.4, 1.6, "rgba(255,255,255,0.14)");
    let a = 69 * clamp(high / full, 0, 1);
    let b = min(69 * clamp(fast / full, 0, 1), 69 - a);
    rect(7.5, 87.6, a, 5.4, "#46bdf5");
    rect(7.5 + a, 87.6, b, 5.4, "#ffc22e");
    round_rect(113, 80, 43, 16, 3, "rgba(20,22,52,0.80)");
    label_number(abs(train.v) * 3.6, 0, 131, 82.2, WHITE, 5.6, 2);
    label("km/h", 133, 83.6, "#ffd447", 3.8);
    label_number(train.heavy, 1, 131, 88.8, if train.heavy < 0.75 { "#8dffb8" } else if train.heavy > 3 { "#ff8a96" } else { WHITE }, 5.6, 2);
    label("g", 133, 90.2, "#ffd447", 3.8);
    if train.stuck > 0.6 {
        round_rect(52, 6, 56, 10, 4, "rgba(150,20,40,0.9)");
        label("NOT ENOUGH HEIGHT", 80, 9, WHITE, 4.4, 1);
    }
}
