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

// ---- drawing ----

let TILE = 18.0;       // the dance floor is a row of tiles that never ends
let DISCO = ["#ff3fc8", "#2fe0ff", "#ffd23c", "#8f6bff"];

fn skeleton(x: f64, y: f64, p: f64, left: bool) {
    push3(x, y, 1 + 5 * p, if left { 0.3 } else { -0.3 }, 0, if left { 0.12 } else { -0.12 }, 1.15);
    let bone = "#f4f0ff";
    for s in 2 {
        let side = s * 2 - 1.0;
        rod3(side * 1.4, 0, 5, side * 2.4, 0.6 * side, 0, 0.6, bone);
        let up = (s == 0) == left;
        rod3(side * 2.4, 0, 9.6, side * 5, 0.6, if up { 12.6 } else { 7.0 }, 0.55, bone);
        rod3(side * 5, 0.6, if up { 12.6 } else { 7.0 }, side * 5.4, 1, if up { 16.0 } else { 4.0 }, 0.5, bone);
    }
    rod3(0, 0, 4.6, 0, 0, 11, 0.7, bone);
    for k in 3 { shape3(ROUND, 0, 0, 6.6 + k * 1.6, 4.4 + k * 0.7, 2.6, 0.9, bone); }
    shape3(BALL, 0, 0, 14.6, 7.6, 7, 7, bone);
    shape3(ROUND, 0, 1.4, 11.4, 4.2, 4, 2, bone);
    for s in 2 { shape3(BALL, s * 3 - 1.5, 3, 14.4, 2.2, 1.4, 2.6, "#2a1450"); shape3(ROCK, s * 3 - 1.5, 3.6, 14.4, 1, 1, 1, "#5ff4ff", NEON); }
    pop3();
}

fn torch(x: f64, y: f64, t: f64, p: f64) {
    rod3(x, y, 17, x, y + 3, 24, 0.9, "#a86a3c");
    for f in 4 {
        let u = (t * 2.1 + f * 0.25) % 1.0;
        let d = (5.4 + 2 * p) * (1 - u);
        shape3(ROCK, x + 0.7 * sin(f * 2.0 + t * 9), y + 3, 25 + 8 * u, d, d, d * 1.2, if u < 0.35 { "#fff0a0" } else { "#ff8a2f" }, NEON);
    }
}

// Only the tiles near the camera are drawn, and each is worked out from its number.
fn crypt(cam: f64, t: f64, p: f64, beat: i64, groove: bool) {
    scene3(t, 0, 0.56, 1.12, "#1c1144", "#4a2580", cam, 6, 13, 420);
    let first = floor(cam / TILE) as i64 - 6;
    for k in 13 {
        let c = first + k;
        let x = c * TILE;
        for r in 5 {
            let lit = ((r + c + beat) % 2 + 2) % 2 == 0;
            let hue = DISCO[((c * 3 + r * 2) % 4 + 4) % 4];
            let lift = if lit { 1.6 * p } else { 0.0 };
            shape3(ROUND, x, -26 + r * TILE, -3 + lift, TILE - 0.7, TILE - 0.7, 6, if lit { hue } else { "#54469c" });
            if lit && p > 0.12 { shape3(ROUND, x, -26 + r * TILE, 0.1 + lift, (TILE - 4) * (0.55 + 0.45 * p), (TILE - 4) * (0.55 + 0.45 * p), 0.8, if groove { "#fff1a8" } else { hue }, NEON); }
        }
        // The back wall, with pillars, torches and arches.
        for z in 4 { shape3(ROUND, x + (z % 2) * TILE / 2, -40, 5 + z * 10, TILE - 0.4, 8, 9.6, if (z + c) % 2 == 0 { "#7a62c4" } else { "#6b55b2" }, GRAIN); }
        if c % 4 == 0 {
            shape3(BLOCK, x, -34, 20, 8, 7, 42, "#8f78d8", GRAIN);
            torch(x, -30, t + c, p);
        }
        if (c % 4 + 4) % 4 == 2 {
            shape3(ROUND, x, -35.6, 12, 14, 2, 24, "#2a1658");
            skeleton(x, -22, p, ((c / 4 + beat) % 2 + 2) % 2 == 0);
        }
        if (c % 6 + 6) % 6 == 1 { skeleton(x, 48, p, (beat % 2) == 0); }
    }
    light3(cam - 40, -22, 24, 46);
    light3(cam + 40, -22, 24, 46);
}

fn dancer(x: f64, jump: f64, p: f64, stumbled: bool, combo: i64, t: f64) {
    push3(x, 10, 1 + jump, if stumbled { 0.7 + 0.5 * sin(t * 40) } else { 0.75 }, 0, if stumbled { 0.35 * sin(t * 30) } else { 0.0 }, 1.45);
    scout3(if jump > 0.2 { 1.2 } else { 0.0 }, if stumbled { "#ff4f68" } else { "#2f8cff" }, "#ffd98a", true);
    // A ponytail and a shovel.
    shape3(BALL, -5, 0, 10 + p * 2, 4, 3.4, 6, "#ffb52e");
    rod3(4, -3.4, 4, 5.6, -5.6, 14, 0.5, "#b0723c");
    shape3(ROUND, 5.9, -5.9, 16, 3.4, 1, 5, "#e6f2ff", METAL);
    pop3();
    if combo >= 2 && !stumbled {
        // Notes fly off a good streak.
        for k in 5 {
            let u = (t * 0.9 + k * 0.2) % 1.0;
            let a = k * 2.4;
            let nx = x + (8 + 8 * u) * cos(a);
            let nz = 14 + 22 * u;
            let d = 1 - u;
            shape3(BALL, nx, 12, nz, 3.4 * d, 2.4 * d, 2.8 * d, DISCO[k % 4], NEON);
            rod3(nx + 1.4 * d, 12, nz, nx + 1.4 * d, 12, nz + 6 * d, 0.45 * d, DISCO[k % 4], NEON);
        }
    }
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
    let beat = floor((t - START) / BEAT) as i64;
    let groove = w.combo >= 2;

    // The dancer hops in a fifth of a second. The camera takes longer, so it glides.
    let since = t - w.hop_t;
    let hop = clamp(since / 0.2, 0.0, 1.0);
    let x = TILE * mix_value(w.from, w.tile, ease_in_out(hop));
    let cam = TILE * mix_value(w.from, w.tile, ease_in_out(clamp(since / 0.45, 0.0, 1.0))) + 12;
    let stumbled = t - w.stumble_t < 0.3;
    crypt(cam, t, p, beat, groove);
    dancer(x, 11 * sin(PI * hop), p, stumbled, w.combo, t);
    finish3();

    // The strip: beats roll left and are judged as they cross the white line.
    round_rect(4, 4, 152, 20, 4, "rgba(24,14,66,0.92)");
    let band = if by_clock { "#2fe08a" } else { "#ffd23c" };
    let half = window * SPEED;
    opacity(0.55);
    rect(HX - half, 5, half * 2, 18, band);
    opacity(1);
    let first_b = max(0.0, floor((t - START) / BEAT) - 1) as i64;
    for k in 8 {
        let b = first_b + k;
        let bx = HX + (beat_time(b) - t) * SPEED;
        if bx > 7 && bx < 153 {
            let near = max(0.0, 1 - abs(bx - HX) / 14.0);
            let r = 3 + 1.8 * near;
            // Each beat is a heart.
            let c = if near > 0.4 { "#ff5f9c" } else { "#a48cf0" };
            ell(bx - r * 0.45, 13, r * 0.56, r * 0.56, c);
            ell(bx + r * 0.45, 13, r * 0.56, r * 0.56, c);
            tri(bx - r * 0.95, 13.4, bx + r * 0.95, 13.4, bx, 13.4 + r * 1.15, c);
        }
    }
    rect(HX - 0.6, 5, 1.2, 18, WHITE);

    // Where each recent press landed. Judged by frame, a red line joins the press to its late stamp.
    for m in w.marks {
        let mx = HX + (m.stamp - t) * SPEED;
        if m.stamp > -50 && mx > 7 && mx < 153 {
            if !by_clock {
                let rx = max(7.0, HX + (m.t - t) * SPEED);
                line_w(rx, 20, mx, 20, "#ff5d6c", 1.2);
                ring_w(rx, 20, 1.6, WHITE, 0.8);
            }
            ell(mx, 20, 2.2, 2.2, if m.good { "#5dffb0" } else { "#ff4a60" });
        }
    }

    round_rect(4, 87, 38, 9.4, 3, "rgba(24,14,66,0.92)");
    label("WINDOW", 7.5, 89.8, "#c9b8ff", 3.8);
    label_number(window * 1000, 0, 33, 89.5, WHITE, 4.4, 2);
    label("MS", 38.5, 89.8, "#c9b8ff", 3.4, 2);
    round_rect(124, 87, 32, 9.4, 3, "rgba(24,14,66,0.92)");
    label("COMBO", 127.5, 89.8, "#c9b8ff", 3.8);
    label_number(w.combo as f64, 0, 152.5, 89.2, if groove { "#ffd23c" } else { WHITE }, 5, 2);

    if t - w.shown < 1.2 {
        opacity(clamp((1.2 - (t - w.shown)) * 3, 0.0, 1.0));
        round_rect(45, 86, 76, 11, 4, if w.shown_good { "rgba(14,122,76,0.95)" } else { "rgba(178,28,60,0.95)" });
        label(if w.shown_good { "ON THE BEAT" } else if w.err < 0 { "TOO EARLY" } else { "TOO LATE" }, 49, 89.4, WHITE, 4.4);
        label_number(w.err * 1000, 0, 109, 89.2, WHITE, 4.8, 2);
        label("MS", 117.5, 89.6, WHITE, 3.8, 2);
        opacity(1);
    }
}
