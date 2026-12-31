namespace next_stop_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// Nobody plans a trip. Each station only knows how many stops it is to every shape. A passenger
// boards a train if its next stop is closer to the right shape than here.

let LOOP = 30.0;
let STOPS = 9;
let FAR = 99;

struct Stop { x: f64, y: f64, shape: i64 }       // 0 round, 1 triangle, 2 square, 3 star
let PLAN = [Stop { 24, 34, 0 }, Stop { 56, 26, 1 }, Stop { 88, 34, 0 }, Stop { 122, 26, 2 }, Stop { 58, 58, 0 }, Stop { 96, 62, 1 }, Stop { 136, 58, 0 }, Stop { 30, 84, 2 }, Stop { 112, 86, 3 }];
// Three lines, as lists of stations. -1 ends a list.
let LINES = [[0, 1, 2, 3, 6, -1], [7, 4, 2, 5, 8, -1], [0, 4, 5, 6, -1, -1]];
let SIZE = [5, 5, 4];
let PAINT = ["#ff4b5c", "#3f8bff", "#ffc02e"];

struct Rider { want: i64 = -1, at: i64 = -1, train: i64 = -1, since: f64 = 0, hops: i64 = 0 }
struct Train { line: i64 = 0, leg: i64 = 0, way: i64 = 1, u: f64 = 0, rest: f64 = 0.8 }
struct World { riders: Rider[48] = [Rider {}; 48], trains: Train[6] = [Train {}; 6], many: i64 = 3, next: f64 = 0.3, seed: i64 = 4, home: i64 = 0, hops: i64 = 0, glad: f64[9] = [-9.0; 9], lost: i64 = 0 }
var w = World {};
var steps_to: i64[4][9] = [[99; 4]; 9];

// Spread outward from every station of a shape, one stop at a time.
fn learn() {
    for s in 4 {
        for i in STOPS { steps_to[i][s] = if PLAN[i].shape == s { 0 } else { FAR }; }
        for round in STOPS {
            for l in 3 {
                for k in SIZE[l] - 1 {
                    let a = LINES[l][k];
                    let b = LINES[l][k + 1];
                    steps_to[a][s] = min(steps_to[a][s], steps_to[b][s] + 1);
                    steps_to[b][s] = min(steps_to[b][s], steps_to[a][s] + 1);
                }
            }
        }
    }
}

fn start(many: i64) {
    w = World { many: many, .. };
    learn();
    for i in 6 { w.trains[i] = Train { line: i % 3, leg: if i < 3 { 0 } else { SIZE[i % 3] - 1 }, way: if i < 3 { 1 } else { -1 }, rest: 0.6 + 0.3 * i, .. }; }
}

fn step(clever: bool) {
    let now = sim_time();
    w.next -= STEP;
    if w.next <= 0 {
        w.next = 0.42;
        for i in 48 {
            if w.riders[i].want >= 0 { continue; }
            let at = (roll_dice(w.seed) * STOPS) as i64;
            var want = (roll_dice(w.seed) * 4) as i64;
            if want == PLAN[at].shape { want = (want + 1) % 4; }
            var waiting = 0;
            for r in w.riders { if r.want >= 0 && r.at == at { waiting += 1; } }
            if waiting < 8 { w.riders[i] = Rider { want, at, -1, now, 0 }; } else { w.lost += 1; }
            break;
        }
    }
    for i in w.many {
        var a .= w.trains[i];
        if a.rest > 0 {
            a.rest -= STEP;
            if a.rest > 0 { continue; }
        }
        a.u += STEP * 26 / hypot(PLAN[LINES[a.line][a.leg]].x - PLAN[LINES[a.line][a.leg + a.way]].x, PLAN[LINES[a.line][a.leg]].y - PLAN[LINES[a.line][a.leg + a.way]].y);
        if a.u < 1 { continue; }
        // Arrive: turn round at the end of the line, let people off, let people on.
        a.u = 0; a.leg += a.way; a.rest = 0.7;
        if a.leg == 0 { a.way = 1; } else if a.leg == SIZE[a.line] - 1 { a.way = -1; }
        let here = LINES[a.line][a.leg];
        let next = LINES[a.line][a.leg + a.way];
        var aboard = 0;
        for &r in w.riders {
            if r.want < 0 || r.train != i { continue; }
            r.hops += 1;
            if PLAN[here].shape == r.want { w.home += 1; w.hops += r.hops; w.glad[here] = now; r.want = -1; r.train = -1; continue; }
            let stay = if clever { steps_to[next][r.want] < steps_to[here][r.want] } else { r.hops % 3 != 0 };
            if !stay { r.train = -1; r.at = here; r.since = now; } else { aboard += 1; }
        }
        for &r in w.riders {
            if r.want < 0 || r.at != here || r.since == now || aboard >= 6 { continue; }
            let good = if clever { steps_to[next][r.want] < steps_to[here][r.want] } else { true };
            if good { r.train = i; r.at = -1; aboard += 1; }
        }
    }
}

fn token(shape: i64, x: f64, y: f64, z: f64, size: f64, c: const u8[:], m: f64 = 0) {
    if shape == 0 { shape3(DRUM, x, y, z, 5 * size, 5 * size, 2.4 * size, c, m); }
    else if shape == 1 { shape3(WEDGE, x, y + 0.5 * size, z, 6.6 * size, 6.6 * size, 2.4 * size, c, m, -PI / 6 + PI); }
    else if shape == 2 { shape3(BLOCK, x, y, z, 4.7 * size, 4.7 * size, 2.4 * size, c, m); }
    else { for k in 2 { shape3(BLOCK, x, y, z, 4.8 * size, 4.8 * size, 2.4 * size, c, m, k * PI / 4); } }
}

export "next-stop" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let many = number_control("trains", 6) as i64;
    let clever = toggle("clever");
    let shown = number_control("shape", 3) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset || many != w.many { start(many); }
    for i in steps { let _ = tick(Input {}); step(clever); }
    let t = sim_time();
    scene3(t, 0, 1.04, 1.0, "#e8e2d4", "#f4efe4", 80, 55, 0, 420);
    shape3(BLOCK, 80, 50, -5, 600, 500, 8, "#efe8d8", GRAIN);
    // A river of blue card, and blocks of town.
    for i in 40 { let u = i / 39.0; shape3(DRUM, 176 * u - 8, 74 - 34 * u + 8 * sin(u * 8), -0.7, 17, 17, 0.6, "#a9d8ea"); }
    for i in 60 {
        let x = 4 + 152 * scenic_seed(i * 2.0);
        let y = 14 + 84 * scenic_seed(i * 2.0 + 1);
        let u = (x + 8) / 176;
        if abs(y - (74 - 34 * u + 8 * sin(u * 8))) < 11 { continue; }
        shape3(BLOCK, x, y, 0, 7 + 5 * scenic_seed(i + 3.0), 6, 1.2 + 1.8 * scenic_seed(i + 8.0), if i % 3 == 0 { "#e2dac6" } else { "#e8e0ce" });
    }
    for l in 3 {
        for k in SIZE[l] - 1 {
            let a = PLAN[LINES[l][k]];
            let b = PLAN[LINES[l][k + 1]];
            let o = l * 1.4 - 1.4;
            rod3(a.x, a.y + o, 1.4, b.x, b.y + o, 1.4, 1.5, PAINT[l]);
        }
    }
    for s, i in PLAN {
        let glad = max(0.0, 1 - (t - w.glad[i]) / 0.5);
        token(s.shape, s.x, s.y, 2.4, 2.35 + 0.3 * glad, "#2b2f4e");
        token(s.shape, s.x, s.y, 3.2, 1.75 + 0.3 * glad, if s.shape == shown { "#fff0a0" } else { "#ffffff" }, if s.shape == shown { NEON } else { 0.0 });
        var n = 0;
        for r in w.riders {
            if r.want < 0 || r.at != i { continue; }
            token(r.want, s.x + 9.4 + (n % 4) * 4.6, s.y - 5.6 + (n / 4) * 4.8, 2.4 + 0.5 * abs(sin(t * 5 + n)), 0.72, if r.want == shown { "#ff7a2a" } else { "#4a5270" });
            n += 1;
        }
    }
    for i in w.many {
        let a = w.trains[i];
        let p = PLAN[LINES[a.line][a.leg]];
        let q = PLAN[LINES[a.line][a.leg + a.way]];
        let o = a.line * 1.4 - 1.4;
        let e = a.u * a.u * (3 - 2 * a.u);
        push3(p.x + (q.x - p.x) * e, p.y + o + (q.y - p.y) * e, 3.6, atan2(q.y - p.y, q.x - p.x));
        shape3(ROUND, 0, 0, 1.6, 17, 8.4, 4, PAINT[a.line]);
        shape3(BLOCK, 0, 0, 3.4, 14.6, 6.4, 0.6, "#fff6e6");
        for s in 2 { shape3(BLOCK, 8.4, s * 4 - 2.0, 1.6, 0.5, 1.4, 1, "#fff6c4", NEON); }
        var n = 0;
        for r in w.riders { if r.want >= 0 && r.train == i { token(r.want, -4.8 + (n / 2) * 4.8, (n % 2) * 3.2 - 1.6, 4.4, 0.58, if r.want == shown { "#ff7a2a" } else { "#4a5270" }); n += 1; } }
        pop3();
    }
    finish3();
    // How many stops to the shape in question, from everywhere.
    for s, i in PLAN {
        let v = steps_to[i][shown];
        let x = screen3(0, s.x, s.y, 5);
        let y = screen3(1, s.x, s.y, 5);
        label_number(v, 0, x, y - 3, if v == 0 { "#c9581a" } else { "#2b2f4e" }, 6, 1);
    }
    counter("ARRIVED", w.home, 4, 3, 42, "#7df7a8");
    counter("STOPS EACH", if w.home > 0 { w.hops * 1.0 / w.home } else { 0.0 }, 50, 3, 52, "#ffe27a", 1);
    counter("GAVE UP", w.lost, 118, 3, 38, if w.lost > 0 { "#ff8d98" } else { "#c9d2f4" });
}
