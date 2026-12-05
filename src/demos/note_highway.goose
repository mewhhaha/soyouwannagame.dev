namespace note_highway_lesson;
import stage;
import kit;
import std;
import math;

// A note highway. A song chart is a list of notes, and each note is just a time in seconds and a
// lane. Nothing moves the notes. Every frame each one is drawn at (note time - now): zero is the
// hit line, and a bigger gap puts it further up the road, smaller because of perspective.
// A hit is judged by the same difference between the time you pressed and the note's time.

let LOOP = 8.0;
let LAG = 0.12;          // this pretend screen shows the picture 120 ms late
let PERFECT = 0.045;
let GOOD = 0.09;
let CATCH = 0.15;        // a press further than this from a note does not touch it
let HORIZON = -14.0;     // y where the road would shrink to a point
let LINE = 78.0;         // y of the hit line
let DEPTH = 2.5;         // how fast the road shrinks with distance

let FAR = 1.25;          // the road ends this many seconds-of-road away
let N = 26;
let NOTE_T = [1.0, 1.5, 2.0, 2.5, 3.0, 3.0, 3.5, 3.75, 4.0, 4.5, 4.5, 5.0, 5.25, 5.5, 5.75, 6.0, 6.0, 6.5, 6.75, 7.0, 7.25, 2.25, 4.25, 6.25, 3.25, 5.0];
let NOTE_L = [0, 1, 2, 3, 0, 2, 1, 2, 3, 0, 1, 2, 1, 2, 3, 3, 1, 0, 1, 2, 3, 1, 2, 0, 3, 3];
let TINT = ["#4cc9f0", "#b388ff", "#ffd166", "#ff6b8b"];

struct Hit { err: f64 = 0, at: f64 = -9 }

struct World {
    done: i64[26] = [-1; 26],      // newest cycle of each note that was hit or missed
    kind: i64[26] = [0; 26],       // how: 1 perfect, 2 good, 3 early or late, 4 missed
    px: f64 = 0, py: f64 = 0,
    press: f64[4] = [-9.0; 4],
    burst: f64[4] = [-9.0; 4],
    combo: i64 = 0,
    hits: Hit[8] = [Hit {}; 8], head: i64 = 0,
    word: i64 = 0, word_t: f64 = -9, word_lane: i64 = 0,
}
var w = World {};

// The autopilot presses when a note LOOKS like it is on the line. The screen is late, so
// unless the offset cancels the delay, it presses late.
fn replay(offset: f64) -> Input {
    let t = sim_time();
    var x = 0.0;
    var y = 0.0;
    for i in N {
        let jitter = ((i * 37) % 11 - 5) * 0.004;
        let tp = NOTE_T[i] + LAG - offset + jitter;
        if t >= tp && t < tp + 0.06 {
            let l = NOTE_L[i];
            if l == 0 { x = -1.0; } else if l == 3 { x = 1.0; } else if l == 1 { y = 1.0; } else { y = -1.0; }
        }
    }
    return Input { x: x, y: y };
}

fn judge(l: i64, t: f64) {
    // Find the nearest unresolved note in this lane.
    var best = -1;
    var best_err = 99.0;
    for i in N {
        if NOTE_L[i] == l {
            let c = floor((t - NOTE_T[i]) / LOOP + 0.5);
            let err = t - (NOTE_T[i] + c * LOOP);
            if abs(err) <= CATCH && w.done[i] < c as i64 && abs(err) < abs(best_err) {
                best = i;
                best_err = err;
            }
        }
    }
    if best < 0 { return; }
    let c = floor((t - NOTE_T[best]) / LOOP + 0.5) as i64;
    let a = abs(best_err);
    let kind = if a <= PERFECT { 1 } else if a <= GOOD { 2 } else { 3 };
    w.done[best] = c;
    w.kind[best] = kind;
    w.hits[w.head] = Hit { best_err, t };
    w.head = (w.head + 1) % 8;
    w.burst[l] = t;
    w.word = if kind == 3 { if best_err < 0 { 4 } else { 5 } } else { kind };
    w.word_t = t;
    w.word_lane = l;
    if kind == 3 { w.combo = 0; } else { w.combo += 1; }
}

fn step(ctrl: Pad, offset: f64) {
    let t = sim_time();
    let now = [ctrl.x < -0.5, ctrl.y > 0.5, ctrl.y < -0.5, ctrl.x > 0.5];
    let was = [w.px < -0.5, w.py > 0.5, w.py < -0.5, w.px > 0.5];
    for l in 4 {
        if now[l] {
            if !was[l] { judge(l, t); w.press[l] = t; }
        }
    }
    w.px = ctrl.x;
    w.py = ctrl.y;
    // A note nobody caught is missed once its window has closed.
    for i in N {
        let c = floor((t - NOTE_T[i] - CATCH) / LOOP) as i64;
        if w.done[i] < c {
            w.done[i] = c;
            w.kind[i] = 4;
            w.combo = 0;
            w.word = 6;
            w.word_t = t;
            w.word_lane = NOTE_L[i];
        }
    }
}

// Where a note is on screen. z is 0 on the hit line and 1 at the far end of the road.
fn squeeze(z: f64) -> f64 { return 1.0 / (1.0 + DEPTH * z); }
fn road_y(s: f64) -> f64 { return HORIZON + (LINE - HORIZON) * s; }
fn lane_x(l: f64, s: f64) -> f64 { return 80 + (l - 1.5) * 17 * s; }

fn arrow(l: i64, x: f64, y: f64, s: f64, color: const u8[:]) {
    let a = 2.6 * s;
    if l == 0 { quad(x - a, y, x + a, y - a, x + a, y - a, x + a, y + a, color); }
    else if l == 3 { quad(x + a, y, x - a, y - a, x - a, y - a, x - a, y + a, color); }
    else if l == 1 { quad(x, y + a, x - a, y - a, x - a, y - a, x + a, y - a, color); }
    else { quad(x, y - a, x - a, y + a, x - a, y + a, x + a, y + a, color); }
}

export "note-highway" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let offset = number_control("offset", 120) / 1000.0;
    let speed = number_control("speed", 2);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(offset)), offset);
    }
    let t = sim_time();
    // The picture on this screen is the chart as it was LAG ago, moved by the offset.
    let seen = t - LAG + offset;
    let reach = 2.4 / speed;

    // Backdrop and road.
    rect(0, 0, 160, 100, "#0c0a1c");
    for k in 5 {
        opacity(0.07);
        rect(0, 0, 160, 30.0 - k * 6, "#7a5cff");
    }
    opacity(1);
    let bottom = 88.0;
    let sb = (bottom - HORIZON) / (LINE - HORIZON);
    let st = squeeze(FAR);
    for l in 4 {
        let a = lane_x(l - 0.5, st);
        let b = lane_x(l + 0.5, st);
        let c = lane_x(l + 0.5, sb);
        let d = lane_x(l - 0.5, sb);
        let lit = clamp(1 - (t - w.press[l]) / 0.15, 0.0, 1.0);
        quad(a, road_y(st), b, road_y(st), c, bottom, d, bottom, if l % 2 == 0 { "#161232" } else { "#1b1740" });
        if lit > 0 {
            opacity(0.35 * lit);
            quad(a, road_y(st), b, road_y(st), c, bottom, d, bottom, TINT[l]);
            opacity(1);
        }
    }
    for k in 5 {
        line(lane_x(k - 0.5, st), road_y(st), lane_x(k - 0.5, sb), bottom, "#2f2a66");
    }
    // Beat lines slide down the road, so the scroll reads even between notes.
    for k in 16 {
        let d = (floor(seen / 0.5) + k) * 0.5 - seen;
        let z = d / reach;
        if z > 0 && z < FAR {
            let s = squeeze(z);
            line(lane_x(-0.5, s), road_y(s), lane_x(3.5, s), road_y(s), "#2b2766");
        }
    }

    // The notes, farthest first. A note is drawn at (its time - now) and nowhere else.
    for pass in 3 {
        let cyc = floor(seen / LOOP) as i64 + 1 - pass;
        for j in N {
            let i = N - 1 - j;
            let to = NOTE_T[i] + cyc * LOOP;
            let d = to - seen;
            let z = d / reach;
            let spent = w.done[i] >= cyc && w.kind[i] != 4;
            if z > -0.12 && z < FAR && !spent {
                let s = squeeze(max(z, -0.2));
                let missed = w.done[i] >= cyc;
                let x = lane_x(NOTE_L[i], s);
                let y = road_y(s);
                opacity(clamp((FAR - z) * 6, 0.0, 1.0));
                ell(x, y, 7.6 * s, 3.6 * s, if missed { "#4a4768" } else { "#0c0a1c" });
                ell(x, y, 6.6 * s, 2.9 * s, if missed { "#6c688f" } else { TINT[NOTE_L[i]] });
                if !missed { ell(x, y - 0.5 * s, 3.4 * s, 1.1 * s, WHITE); }
                opacity(1);
            }
        }
    }

    // The hit line and the pads on it.
    for l in 4 {
        let x = lane_x(l, 1.0);
        let lit = clamp(1 - (t - w.press[l]) / 0.15, 0.0, 1.0);
        ell(x, LINE, 7.6, 3.6, "#0c0a1c");
        ell(x, LINE, 6.6, 2.9, if lit > 0 { TINT[l] } else { "#2a2560" });
        arrow(l, x, LINE, 1.0, if lit > 0 { WHITE } else { TINT[l] });
        let since = t - w.burst[l];
        if since < 0.3 {
            opacity(1 - since / 0.3);
            ring(x, LINE, 4 + 14 * since, WHITE);
            opacity(1);
        }
    }

    // The word for the latest press or miss.
    if t - w.word_t < 0.8 {
        opacity(clamp(1.6 - (t - w.word_t) * 2, 0.0, 1.0));
        var text = "perfect";
        var color = MOSS;
        if w.word == 2 { text = "good"; color = SKY; }
        if w.word == 4 { text = "early"; color = SUN; }
        if w.word == 5 { text = "late"; color = SUN; }
        if w.word == 6 { text = "miss"; color = RED; }
        label(text, 3, 24, color, 5.0);
        opacity(1);
    }

    // The timing meter: early to the left, late to the right, newest mark brightest.
    rect(50, 93, 60, 4, "#16133a");
    rect(79.6, 91, 0.8, 8, WHITE);
    var sum = 0.0;
    var count = 0;
    for h in w.hits {
        let age = t - h.at;
        if age < 4.0 {
            opacity(1 - age / 4.0);
            rect(80 + clamp(h.err, -0.15, 0.15) * 200 - 0.6, 92, 1.2, 6, if abs(h.err) <= GOOD { MOSS } else { RED });
            opacity(1);
            sum += h.err;
            count += 1;
        }
    }
    label("early", 47, 92.5, "#8d93b8", 4.0, 2.0);
    label("late", 113, 92.5, "#8d93b8", 4.0);
    if count > 0 {
        let mean = sum / count * 1000;
        label("avg", 3, 4, "#8d93b8", 4.0);
        label_number(mean, 0, 3, 10, if abs(mean) < 20 { MOSS } else { SUN }, 6.0);
        label("ms", 21, 11, "#8d93b8", 4.0);
    }
    label("streak", 157, 4, "#8d93b8", 4.0, 2.0);
    label_number(w.combo as f64, 0, 157, 10, WHITE, 6.0, 2.0);
}
