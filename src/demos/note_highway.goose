namespace note_highway_lesson;
import stage;
import kit;
import std;
import math;

// A note highway. A song chart is a list of notes, and each note is just a time in seconds and a
// lane. Nothing moves the notes. Every frame each one is drawn at (note time - now): zero is the
// hit line, and a bigger gap puts it further up the road.
// A hit is judged by the same difference between the time you pressed and the note's time.

let LOOP = 8.0;
let LAG = 0.12;          // this pretend screen shows the picture 120 ms late
let PERFECT = 0.045;
let GOOD = 0.09;
let CATCH = 0.15;        // a press further than this from a note does not touch it
let LINE = 70.0;         // where the hit line crosses the road
let ROAD = 210.0;        // how much road lies ahead of it
let LANE = 14.0;         // how wide a lane is
let BEAT = 0.5;          // two beats a second

let N = 26;
let NOTE_T = [1.0, 1.5, 2.0, 2.5, 3.0, 3.0, 3.5, 3.75, 4.0, 4.5, 4.5, 5.0, 5.25, 5.5, 5.75, 6.0, 6.0, 6.5, 6.75, 7.0, 7.25, 2.25, 4.25, 6.25, 3.25, 5.0];
let NOTE_L = [0, 1, 2, 3, 0, 2, 1, 2, 3, 0, 1, 2, 1, 2, 3, 3, 1, 0, 1, 2, 3, 1, 2, 0, 3, 3];
let TINT = ["#28b8ff", "#a05cff", "#ffb52e", "#ff3f7f"];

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

fn lane_x(l: f64) -> f64 { return 80 + (l - 1.5) * LANE; }

// 1 on every beat, then quickly fading: the whole stage bounces to this.
fn pulse(t: f64) -> f64 { return exp(-5 * (t % BEAT) / BEAT); }

// ---- the concert ----
fn sun_strips(t: f64) {
    // A striped sun behind the stage, made of flat bars.
    let beat = pulse(t);
    let size = 88 + 3 * beat;
    for i in 13 {
        let u = (i + 0.5) / 13 * 2 - 1;
        let w = 2 * size * sqrt(1 - u * u);
        let c = ["#fff08a", "#ffdf6e", "#ffc95c", "#ffb052", "#ff974e", "#ff7d50", "#ff6656", "#ff5162", "#fb4072", "#ec3585", "#d62f98", "#b92ca8", "#9a2bb2"][i];
        shape3(BLOCK, 80, -330, 44 - u * size, w, 2, size * 2 / 13 * (0.93 - 0.045 * i), c, NEON);
    }
    for i in 120 {
        let a = scenic_seed(i);
        let x = -420 + 1000 * a;
        let s = 0.7 + 1.1 * scenic_seed(i + 300);
        shape3(GEM, x, -380, 10 + 190 * scenic_seed(i + 150), s, s, s, "#cfd6ff", NEON);
    }
    for i in 26 {
        // A dark skyline at the edge of the world.
        let x = -390 + i * 37.0;
        if abs(x - 80) < 74 { continue; }
        let h = 30 + 56 * scenic_seed(i + 20);
        shape3(BLOCK, x, -300, h / 2 - 20, 27, 10, h, "#1c1040");
        for k in 5 { shape3(BLOCK, x - 8 + 16 * scenic_seed(i * 5 + k), -294, h * (0.2 + 0.14 * k) - 14, 4, 1, 2, if k % 2 == 0 { "#ff5fa2" } else { "#55d6ff" }, NEON); }
    }
}

fn band(t: f64) {
    let beat = pulse(t);
    // The stage, two speaker stacks and a robot on keyboards.
    shape3(BLOCK, 80, -178, -1, 150, 40, 14, "#1b1238");
    shape3(BLOCK, 80, -157.6, 5.4, 150, 1, 1, "#ff4fa0", NEON);
    for i in 2 {
        let side = i * 2 - 1;
        for k in 3 {
            let z = 15 + k * 17.0;
            shape3(ROUND, 80 + side * 58, -180, z, 24, 14, 16.4, "#241a44");
            shape3(DRUM, 80 + side * 58, -172.6, z, 13 + 2 * beat, 13 + 2 * beat, 1.4, "#4a3b80", 0, 0, PI / 2);
            shape3(DRUM, 80 + side * 58, -171.8, z, 6 + 2 * beat, 6 + 2 * beat, 1.4, if k % 2 == 0 { "#ff4f9c" } else { "#3fd0ff" }, NEON, 0, PI / 2);
        }
    }
    push3(80, -182, 6 + 3 * beat, 0.16 * sin(t * PI / BEAT), 0, 0.08 * sin(t * PI / BEAT), 2.7);
    bot3(t * PI / BEAT, "#ff7a45");
    pop3();
    shape3(ROUND, 80, -166, 17, 46, 9, 3, "#362a63");
    for k in 12 { shape3(BLOCK, 61 + k * 3.5, -164, 18.8, 2.8, 5, 1, if (floor(t / BEAT * 2) * 5 + k * 3) % 7 < 1.5 { "#7dfcff" } else { "#f3efff" }, if (floor(t / BEAT * 2) * 5 + k * 3) % 7 < 1.5 { NEON } else { 0.0 }); }
}

fn towers(t: f64) {
    // Equaliser towers down both sides of the road. Each beat throws them up and they fall back.
    let number = floor(t / BEAT);
    for i in 2 {
        let side = i * 2 - 1;
        for k in 9 {
            let y = 48 - k * 24.0;
            let x = 80 + side * 45;
            let level = 8 * pulse(t + k * 0.035) * (0.45 + 0.55 * scenic_seed(number * 3 + k + i * 9)) + 1.4 + sin(t * 3 + k);
            for q in 8 {
                let on = q < level;
                let c = if !on { "#20183f" } else if q < 4 { "#25d9ff" } else if q < 6 { "#a65cff" } else { "#ff4590" };
                shape3(BLOCK, x, y, -7 + q * 4.2, 8, 8, 3.1, c, if on { NEON } else { 0.0 });
            }
        }
    }
}

fn crowd(t: f64) {
    for i in 74 {
        let side = i % 2 * 2 - 1;
        let row = i / 2 % 5;
        let y = 74 - (i / 10) * 21.0 + 7 * scenic_seed(i);
        let x = 80 + side * (59 + row * 12 + 5 * scenic_seed(i + 90));
        let hop = 3.4 * abs(sin((t / BEAT + 0.12 * scenic_seed(i + 30)) * PI));
        let z = -15 + hop;
        shape3(BALL, x, y, z, 8, 6, 11, "#33235c");
        shape3(BALL, x, y, z + 8, 5.4, 5.4, 5.8, ["#6f4a7c", "#4d3a78", "#7b5170"][i % 3]);
        let wave = 2.6 * sin(t * PI / BEAT + i);
        if i % 3 != 0 {
            for j in 2 {
                let arm = j * 2 - 1;
                rod3(x + arm * 3, y, z + 3, x + arm * 4 + wave, y, z + 14, 0.9, "#6f4a7c");
                if j == i % 2 { rod3(x + arm * 4 + wave, y, z + 14, x + arm * 4 + wave * 1.6, y, z + 21, 0.55, TINT[i % 4], NEON); }
            }
        }
    }
}

fn gem_note(x: f64, y: f64, c: const u8[:], missed: bool) {
    shape3(DRUM, x, y, 1.6, 11.6, 11.6, 2.2, if missed { "#3a3650" } else { "#f7f3ff" });
    shape3(DRUM, x, y, 2.9, 10, 10, 1.6, if missed { "#5b5674" } else { c }, if missed { 0.0 } else { NEON });
    if !missed { shape3(BALL, x, y, 3.8, 5, 5, 2.2, "#ffffff", NEON); }
}

fn drum_pad(l: i64, t: f64) {
    let x = lane_x(l);
    let lit = clamp(1 - (t - w.press[l]) / 0.18, 0.0, 1.0);
    let z = 1.2 - 0.9 * lit;
    shape3(DRUM, x, LINE, 0.7, 13.4, 13.4, 1.4, "#c9c3e8", METAL);
    shape3(DRUM, x, LINE, z, 11.4, 11.4, 1.7, if lit > 0.1 { TINT[l] } else { "#1c1538" }, if lit > 0.1 { NEON } else { 0.0 });
    hoop3(x, LINE, 1.5, 6, 0.35, TINT[l], NEON);
    // An arrow for the key: left, down, up, right.
    let dx = [-1.0, 0.0, 0.0, 1.0][l];
    let dy = [0.0, 1.0, -1.0, 0.0][l];
    for j in 2 {
        let k = j * 2 - 1;
        rod3(x + dx * 2.5, LINE + dy * 2.5, z + 1.2, x - dx * 0.8 - dy * 2.8 * k, LINE - dy * 0.8 + dx * 2.8 * k, z + 1.2, 0.55, if lit > 0.1 { "#ffffff" } else { TINT[l] }, NEON);
    }
    // A hit throws up a column of light, a ring and sparks.
    let since = t - w.burst[l];
    if since >= 0 && since < 0.5 {
        let u = since / 0.5;
        let fade = (1 - u) * (1 - u);
        rod3(x, LINE, 1, x, LINE, 8 + 60 * sqrt(u), 2.6 * fade, TINT[l], NEON);
        hoop3(x, LINE, 2.4, 6 + 14 * sqrt(u), 0.8 * fade, "#ffffff", NEON);
        for k in 16 {
            let a = k * PI / 8 + l;
            let v = 24 + 34 * scenic_seed(k * 3 + l);
            shape3(GEM, x + cos(a) * v * since, LINE + sin(a) * v * since, 3 + (50 + 40 * scenic_seed(k)) * since - 130 * since * since, 2 * (1 - u), 2 * (1 - u), 2 * (1 - u), if k % 3 == 0 { "#ffffff" } else { TINT[l] }, NEON, a);
        }
        light3(x, LINE, 6, 46 * (1 - u));
    }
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
    // Seconds of music that fit on the road ahead.
    let reach = 3.0 / speed;

    let beat = pulse(seen);
    scene3(time, 0.05 * sin(time * 0.7) + angle3(), 0.29, 1.0 + 0.012 * beat, "#0b0524", "#5a1c6b", 80, 20, 0, 160);
    sun_strips(seen);
    band(seen);
    towers(seen);
    crowd(seen);

    // The road: four lanes, two rails and a line for every beat.
    shape3(BLOCK, 80, LINE + 20 - 130, -18, 600, 420, 4, "#150b33");
    for l in 4 {
        shape3(BLOCK, lane_x(l), LINE + 40 - 133, -1, LANE - 0.3, 266, 2, if l % 2 == 0 { "#211745" } else { "#2a1d55" }, METAL);
        let lit = clamp(1 - (t - w.press[l]) / 0.25, 0.0, 1.0);
        if lit > 0 { shape3(BLOCK, lane_x(l), LINE - 60, 0.05, (LANE - 1) * lit, 120, 0.2, TINT[l], NEON); }
    }
    let hot = w.combo >= 10;
    for i in 5 {
        let edge = i == 0 || i == 4;
        let x = lane_x(i - 0.5);
        rod3(x, LINE + 42, if edge { 1.4 } else { 0.1 }, x, LINE - ROAD - 16, if edge { 1.4 } else { 0.1 }, if edge { 0.9 } else { 0.2 }, if !edge { "#6a56c8" } else if hot { "#ffc12e" } else { "#ff3f9d" }, NEON);
    }
    for k in 24 {
        let number = floor(seen / BEAT) + k;
        let y = LINE - (number * BEAT - seen) / reach * ROAD;
        if y > LINE - ROAD - 10 && y < LINE + 40 {
            rod3(lane_x(-0.5), y, 0.1, lane_x(3.5), y, 0.1, if number % 4 == 0 { 0.45 } else { 0.2 }, "#8f78ff", NEON);
        }
    }

    // The notes. Each one is drawn at (its time - now) and nowhere else.
    for pass in 3 {
        let cycle = floor(seen / LOOP) as i64 + 1 - pass;
        for i in N {
            let away = NOTE_T[i] + cycle * LOOP - seen;
            let y = LINE - away / reach * ROAD;
            let spent = w.done[i] >= cycle && w.kind[i] != 4;
            if y > LINE - ROAD - 8 && y < LINE + 36 && !spent {
                gem_note(lane_x(NOTE_L[i]), y, TINT[NOTE_L[i]], w.done[i] >= cycle);
            }
        }
    }
    for l in 4 { drum_pad(l, t); }
    if hot {
        // A long streak sets the sides of the road alight.
        for k in 40 {
            let u = (seen * (0.9 + scenic_seed(k)) + scenic_seed(k + 50)) % 1;
            let side = k % 2 * 2 - 1;
            let y = LINE + 14 - 110 * scenic_seed(k + 80);
            let s = 4.6 * (1 - u);
            shape3(GEM, 80 + side * (LANE * 2 + 1 + 2 * sin(u * 9 + k)), y, 2 + 17 * u, s, s, s * 1.7, if u < 0.3 { "#ffe88a" } else if u < 0.6 { "#ff9c2e" } else { "#ff4b3a" }, NEON, k + u);
        }
    }
    finish3();

    // Beams sweep through the haze.
    save();
    additive(true);
    for i in 6 {
        let side = if i < 3 { 0.0 } else { 160.0 };
        let aim = 80 + 70 * sin(seen * (0.6 + 0.13 * i) + i * 1.7);
        opacity(0.05 + 0.07 * beat);
        quad(side - 1, -4, side + 1, -4, aim + 15, 101, aim - 15, 101, TINT[i % 4]);
    }
    restore();

    // The word for the latest press or miss.
    let age = t - w.word_t;
    if age < 0.7 {
        var text = "PERFECT";
        var color = "#7dffb8";
        if w.word == 2 { text = "GOOD"; color = "#7fdcff"; }
        if w.word == 4 { text = "EARLY"; color = "#ffd35c"; }
        if w.word == 5 { text = "LATE"; color = "#ffd35c"; }
        if w.word == 6 { text = "MISS"; color = "#ff6680"; }
        let size = 7 + 4 * exp(-age * 18);
        opacity(clamp((0.7 - age) * 4, 0.0, 1.0));
        label(text, 80.5, 42.5 - size / 2 - age * 6, "#12082c", size, 1.0);
        label(text, 80, 42 - size / 2 - age * 6, color, size, 1.0);
        opacity(1);
    }

    // The timing meter: early to the left, late to the right, newest mark brightest.
    opacity(0.8);
    round_rect(27, 88, 106, 10, 2.4, "#120a2c");
    opacity(1);
    rect(47, 92.4, 66, 1.2, "#4a3c86");
    rect(80 - GOOD * 220, 92, GOOD * 440, 2, "#2f8f70");
    rect(79.6, 89.6, 0.8, 6.8, WHITE);
    var sum = 0.0;
    var count = 0;
    for h in w.hits {
        let old = t - h.at;
        if old < 4.0 {
            opacity(1 - old / 4.0);
            rect(80 + clamp(h.err, -0.15, 0.15) * 220 - 0.7, 90, 1.4, 6, if abs(h.err) <= PERFECT { "#7dffb8" } else if abs(h.err) <= GOOD { "#7fdcff" } else { "#ff6680" });
            opacity(1);
            sum += h.err;
            count += 1;
        }
    }
    label("early", 44.5, 91, "#b7aee6", 3.6, 2.0);
    label("late", 115.5, 91, "#b7aee6", 3.6);
    opacity(0.8);
    round_rect(4, 4, 32, 16, 2.4, "#120a2c");
    round_rect(124, 4, 32, 16, 2.4, "#120a2c");
    opacity(1);
    label("average", 7, 6.6, "#b7aee6", 3.2);
    if count > 0 {
        let mean = sum / count * 1000;
        label_number(mean, 0, 25, 11.6, if abs(mean) < 20 { "#7dffb8" } else { "#ffd35c" }, 5.6, 2.0);
        label("ms", 27, 13.4, "#b7aee6", 3.2);
    }
    label("streak", 153, 6.6, "#b7aee6", 3.2, 2.0);
    label_number(w.combo as f64, 0, 153, 11.6, if hot { "#ffc12e" } else { WHITE }, 5.6, 2.0);
}
