namespace traffic_jams_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// Every driver only watches the car ahead. When there is little room, one short tap on the brakes
// grows from car to car and becomes a jam that rolls backwards along the road.

let LOOP = 26.0;
let MOST = 26;
let R = 30.0;            // the road is two straights joined by two half circles
let A = 66.0;
let LONG = 2 * A + 2 * PI * R;
let CAR = 9.6;           // the length of a car, bumper to bumper
let TOP = 36.0;          // the speed everybody would like to drive
let PULL = 5.0;          // how hard a car can speed up. Slow to leave a jam, quick to join one.

struct Car { s: f64 = 0, v: f64 = 0, slow: f64 = 0 }
struct World { cars: Car[26] = [Car {}; 26], many: i64 = 0, tap: f64 = -9 }
var w = World {};

fn start(many: i64) {
    w = World { many: many, .. };
    for i in many { w.cars[i] = Car { s: LONG * i / many, v: 14, .. }; }
}

fn step(ctrl: Pad, ahead: bool) {
    if ctrl.action { w.tap = sim_time(); }
    var push: f64[26] = [0.0; 26];
    for i in w.many {
        let me = w.cars[i];
        let next = w.cars[(i + 1) % w.many];
        let gap = max((next.s - me.s + LONG) % LONG - CAR, 0.2);
        // Room to keep: a little, plus the ground covered in half a second, plus more when closing in.
        var other = next.v;
        if ahead {
            // A calm driver looks over several cars and starts to slow down early and softly.
            other = 0;
            for k in 1..7 { other += w.cars[(i + k) % w.many].v / 6; }
        }
        let want = 0.8 + max(0.0, me.v * 0.2 + me.v * (me.v - other) / (2 * sqrt(PULL * 60)));
        push[i] = PULL * (1 - pow(me.v / TOP, 4) - (want / gap) * (want / gap));
        if ahead { push[i] += 2.5 * (other - me.v); }
    }
    // The first car brakes for one moment.
    if ctrl.action { push[0] = -60; }
    for i in w.many {
        var c .= w.cars[i];
        c.v = clamp(c.v + clamp(push[i], -60, PULL) * STEP, 0, TOP);
        c.s = (c.s + c.v * STEP) % LONG;
        c.slow += ((if push[i] < -6 { 1.0 } else { 0.0 }) - c.slow) * 10 * STEP;
    }
}

struct Place { x: f64, y: f64, a: f64 }
// Where a distance along the road is on the ground, and which way the road runs there.
fn road(s: f64) -> Place {
    var d = (s + LONG) % LONG;
    if d < A { return Place { 80 - A / 2 + d, 52 + R, 0 }; }
    d -= A;
    if d < PI * R { let a = PI / 2 - d / R; return Place { 80 + A / 2 + R * cos(a), 52 + R * sin(a), a - PI / 2 }; }
    d -= PI * R;
    if d < A { return Place { 80 + A / 2 - d, 52 - R, PI }; }
    d -= A;
    let a = -PI / 2 - d / R;
    return Place { 80 - A / 2 + R * cos(a), 52 + R * sin(a), a - PI / 2 };
}

fn town(t: f64) {
    meadow3(t, 3);
    for i in 90 {
        let p = road(LONG * i / 90);
        shape3(BLOCK, p.x, p.y, 0.05, 4.2, 15, 0.9, "#e9dfc9", 0, p.a);
        shape3(CUBE, p.x, p.y, 0.14, 4.3, 12.6, 0.9, "#4b5068", 0, p.a);
        if i % 3 == 0 { shape3(CUBE, p.x, p.y, 0.62, 2.4, 0.6, 0.1, "#f6e9b0", 0, p.a); }
    }
    // A small town inside the ring, and woods outside.
    lodge3(62, 44, 0, 0.95, "#e2574c");
    lodge3(84, 40, 0, 0.8, "#4f8fd8");
    lodge3(103, 50, 0, 0.95, "#e8a13c");
    lodge3(76, 62, 0, 0.8, "#8a63c9");
    leafy3(50, 56, 0, 0.9); leafy3(94, 62, 0, 0.8); leafy3(112, 40, 0, 0.7); leafy3(73, 34, 0, 0.7);
    shape3(DRUM, 60, 62, 0.1, 13, 8, 0.6, "#4db4dc", WAVES);
    woods3(5, 4);
    leafy3(4, 92, 0, 1.3); leafy3(157, 88, 0, 1.2); pine3(2, 30, 0, 1.2); pine3(160, 34, 0, 1.2);
}

export "traffic-jams" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let many = number_control("cars", 20) as i64;
    let ahead = toggle("ahead");
    if many != w.many { clock.started = false; }
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(many); }
    for i in steps { step(tick(Input { action: sim_time() > 5 && sim_time() < 5.6 }), ahead); }
    let t = sim_time();
    scene3(t, 0, 0.98, 1.03, "#a7e0f0", "#d9f2e4", 80, 50, 0, 420);
    town(t);
    let coats = ["#ff6a55", "#ffc53d", "#4fc3e8", "#f4f6ff", "#8d7bf0", "#5fd38a"];
    var sum = 0.0;
    var stopped = 0;
    for i in w.many {
        let c = w.cars[i];
        let p = road(c.s);
        sum += c.v / w.many;
        if c.v < 4 { stopped += 1; }
        car3(p.x, p.y, 0.5, p.a, if i == 0 { "#e2263b" } else { coats[1 + i % 5] }, 0.78, c.slow > 0.4 || c.v < 1.5, 0);
        // A disc under each car: green rolls, red stands.
        let k = c.v / 16;
        shape3(DRUM, p.x, p.y, 0.6, 11, 8.6, 0.12, if k < 0.3 { "#ff4b5c" } else if k < 0.7 { "#ffb03d" } else { "#54e08c" }, NEON);
    }
    finish3();
    let lead = road(w.cars[0].s);
    if t - w.tap < 0.7 && w.tap >= 0 {
        floating("BRAKES", screen3(0, lead.x, lead.y, 8), screen3(1, lead.x, lead.y, 8) - 5, "#ff9aa4");
    }
    counter("SPEED", sum * 2, 4, 3, 40);
    counter("STANDING", stopped, 108, 3, 48, if stopped > 0 { "#ff8d98" } else { "#7df7a8" });
}
