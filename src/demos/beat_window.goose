namespace beat_window_lesson;
import stage;
import kit;
import std;
import math;

// Moving on the beat. The song is a clock that only counts up: beat number b happens at
// START + b * BEAT seconds. A press is stamped with the clock's time, compared with the nearest
// beat, and counts if it lands within `window` seconds either side. Nothing here asks which
// frame the press arrived on.

let BEAT = 0.5;        // 120 beats per minute
let START = 0.5;       // when beat 0 sounds
let LOOP = 8.9;
let HX = 40.0;         // where beats arrive on the strip
let SPEED = 60.0;      // strip units per second
let FPS = 8.0;         // the slow frame rate used when judging by frame

struct Mark { t: f64 = -99, stamp: f64 = -99, good: bool = false }

struct World {
    tile: i64 = 0, from: i64 = 0,
    hop_t: f64 = -9, stumble_t: f64 = -9,
    last_hit: i64 = -1,    // newest beat that was hit
    checked: i64 = -1,     // newest beat whose window has closed
    combo: i64 = 0,
    err: f64 = 0, shown: f64 = -9, shown_good: bool = false,
    marks: Mark[6] = [Mark {}; 6], head: i64 = 0,
}
var w = World {};

fn beat_time(b: i64) -> f64 { START + b * BEAT }

// The autopilot is a little early or late on every beat, and skips one.
let OFFSET = [0.0, 0.03, -0.04, 0.06, -0.02, 0.15, 0.01, -0.05, 0.04, -0.17, 0.02, 0.07, -0.03, 0.0, 0.12, -0.01];

fn replay() -> Input {
    let t = sim_time();
    for k in 16 {
        let tp = beat_time(k) + OFFSET[k];
        if k != 8 && t >= tp && t < tp + 0.04 { return Input { jump: true }; }
    }
    return Input {};
}

fn step(ctrl: Pad, window: f64, by_clock: bool) {
    let t = sim_time();
    if ctrl.jump_pressed || ctrl.action_pressed {
        // Judged by the music clock: the time of the press itself.
        // Judged by frame: the time of the next frame, which is when the game gets to look.
        let stamp = if by_clock { t } else { ceil(t * FPS) / FPS };
        let b = floor((stamp - START) / BEAT + 0.5) as i64;
        let err = stamp - beat_time(b);
        let good = b >= 0 && b > w.last_hit && abs(err) <= window;
        w.marks[w.head] = Mark { t, stamp, good };
        w.head = (w.head + 1) % 6;
        w.err = err;
        w.shown = t;
        w.shown_good = good;
        if good {
            w.from = w.tile;
            w.tile += 1;
            w.hop_t = t;
            w.last_hit = b;
            w.combo += 1;
        } else {
            w.stumble_t = t;
            w.combo = 0;
        }
    }
    // A beat nobody hit breaks the streak once its window has closed.
    while beat_time(w.checked + 1) + window < t {
        w.checked += 1;
        if w.checked > w.last_hit { w.combo = 0; }
    }
}

fn pulse(t: f64) -> f64 {
    let since = (t - START) % BEAT;
    if t < START { return 0.0; }
    return exp(-since * 9.0);
}

export "beat-window" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let window = number_control("window", 0.1);
    let by_clock = toggle("clock");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()), window, by_clock);
    }
    let t = sim_time();
    let p = pulse(t);

    rect(0, 0, 160, 100, "#0d0b1f");
    // The pulse: a disc that jumps on every beat and fades.
    opacity(0.12 + 0.3 * p);
    ell(80, 58, 17 + 5 * p, 17 + 5 * p, "#7a5cff");
    opacity(p);
    ring(80, 58, 20 + 26 * (1 - p), "#b9a8ff");
    opacity(1);

    // The strip: beats slide toward the line. The band is the window.
    rect(0, 10, 160, 22, "#16133a");
    let half = window * SPEED;
    opacity(0.5);
    rect(HX - half, 10, half * 2, 22, if by_clock { "#3ed598" } else { "#ffd447" });
    opacity(1);
    let first = max(0.0, floor((t - START) / BEAT) - 1) as i64;
    for k in 8 {
        let b = first + k;
        let x = HX + (beat_time(b) - t) * SPEED;
        if x > -2 && x < 162 {
            let near = max(0.0, 1 - abs(x - HX) / 20.0);
            rect(x - 1, 12, 2, 18, if near > 0.6 { WHITE } else { "#8d93b8" });
        }
    }
    rect(HX - 0.4, 8, 0.8, 26, WHITE);
    // Where each recent press landed: filled when it counted, red when it did not.
    for m in w.marks {
        let x = HX + (m.stamp - t) * SPEED;
        if m.stamp > -50 && x > 0 && x < 160 {
            if !by_clock {
                let rx = HX + (m.t - t) * SPEED;
                line(rx, 21, x, 21, "#ff5d6c");
                ring(rx, 21, 1.4, WHITE);
            }
            ell(x, 21, 2.2, 2.2, if m.good { MOSS } else { RED });
        }
    }

    // Four counting dots, one per beat in the bar.
    let bar = floor((t - START) / BEAT) as i64;
    for i in 4 {
        let lit = t >= START && bar % 4 == i;
        ell(64 + i * 11.0, 40, 2.4, 2.4, if lit { WHITE } else { "#2b2766" });
    }

    // The floor and the hopper.
    for i in 8 {
        rect(16 + i * 16.0 + 0.5, 76, 15, 8, if (i % 2) == 0 { "#241f52" } else { "#2e2965" });
    }
    let since = t - w.hop_t;
    let u = clamp(since / 0.18, 0.0, 1.0);
    let to = (w.tile % 8) as f64;
    // Hop along the row; going back to the first tile is a plain jump cut.
    let from = if w.tile % 8 == 0 { to } else { (w.from % 8) as f64 };
    let slide = 24 + 16 * mix_value(from, to, ease_in_out(u));
    let jump = 7 * sin(PI * u);
    let bad = t - w.stumble_t;
    let shake = if bad < 0.25 { 1.6 * sin(bad * 70) } else { 0.0 };
    let squash = 1 + 0.15 * p;
    ell(slide + shake, 76, 5, 1.4, "#07060f");
    ell(slide + shake, 70 - jump, 6 / squash, 6 * squash, if bad < 0.25 { RED } else { MINT });
    rect(slide + shake - 2.8, 68 - jump, 1.4, 2.4, INK);
    rect(slide + shake + 1.4, 68 - jump, 1.4, 2.4, INK);

    // What the last press was.
    if t - w.shown < 1.4 {
        let early = w.err < 0;
        opacity(clamp(1.4 - (t - w.shown), 0.0, 1.0));
        let color = if w.shown_good { MOSS } else { RED };
        label(if w.shown_good { "on the beat" } else if early { "early" } else { "late" }, 80, 90, color, 5.0, 1.0);
        label_number(w.err * 1000, 0, 114, 90, color, 5.0, 2.0);
        label("ms", 116, 90, color, 5.0, 0.0);
        opacity(1);
    }
    label("window +/-", 4, 2, "#8d93b8", 4.0);
    label_number(window * 1000, 0, 46, 2, WHITE, 4.0);
    label("combo", 156, 2, "#8d93b8", 4.0, 2.0);
    label_number(w.combo as f64, 0, 156, 36, WHITE, 6.0, 2.0);
}
