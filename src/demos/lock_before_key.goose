namespace lock_before_key_lesson;
import stage;
import std;
import math;

var walker = CourierTurn {};

let SPEED = 26.0;      // units per second
let HOLD = 3.0;        // seconds to rest before the loop restarts
let STEP = 3.0;        // units per counted step
let N = 18;            // waypoints per route
let GATE_X = 68.0;
let GATE_Y = 22.0;
let KEY_ON = [32.0, 38.0];      // alcove beside the gate hall, seen through a window
let KEY_OFF = [136.0, 76.0];    // first room on the way, before the gate is ever seen
var window_open = true;

// Every room and corridor, as x, y, w, h.
let FLOORS = [
    [6.0, 70.0, 24.0, 24.0],     // start
    [30.0, 78.0, 22.0, 8.0],
    [52.0, 62.0, 32.0, 32.0],    // hub
    [36.0, 50.0, 8.0, 30.0],
    [10.0, 30.0, 38.0, 22.0],    // key alcove
    [64.0, 50.0, 8.0, 14.0],
    [54.0, 28.0, 28.0, 24.0],    // gate hall
    [58.0, 22.0, 20.0, 8.0],
    [50.0, 4.0, 36.0, 20.0],     // treasure room
    [84.0, 78.0, 16.0, 8.0],
    [100.0, 62.0, 48.0, 32.0],   // east room
    [120.0, 44.0, 8.0, 18.0],
    [100.0, 8.0, 48.0, 36.0],    // north-east room
];

// A route is a list of stops: x, y, seconds to pause, what happens there.
// 1 sees the gate, 2 finds the key knowing the gate, 3 finds the key blind,
// 4 shrugs, 5 opens the gate, 6 reaches the treasure.
let ON_ROUTE = [
    [18.0, 82.0, 0.4, 0.0], [68.0, 82.0, 0.0, 0.0], [68.0, 40.0, 1.9, 1.0], [68.0, 82.0, 0.0, 0.0],
    [40.0, 82.0, 0.0, 0.0], [40.0, 44.0, 0.0, 0.0], [32.0, 38.0, 1.9, 2.0], [40.0, 44.0, 0.0, 0.0],
    [40.0, 82.0, 0.0, 0.0], [68.0, 82.0, 0.0, 0.0], [68.0, 40.0, 0.8, 5.0], [68.0, 12.0, 1.6, 6.0],
    [68.0, 12.0, 0.0, 0.0], [68.0, 12.0, 0.0, 0.0], [68.0, 12.0, 0.0, 0.0], [68.0, 12.0, 0.0, 0.0],
    [68.0, 12.0, 0.0, 0.0], [68.0, 12.0, 0.0, 0.0],
];
let OFF_ROUTE = [
    [18.0, 82.0, 0.4, 0.0], [68.0, 82.0, 0.0, 0.0], [124.0, 82.0, 0.0, 0.0], [136.0, 76.0, 1.5, 3.0],
    [124.0, 70.0, 0.0, 0.0], [124.0, 26.0, 1.3, 4.0], [124.0, 82.0, 0.0, 0.0], [68.0, 82.0, 0.0, 0.0],
    [40.0, 82.0, 0.0, 0.0], [40.0, 44.0, 0.0, 0.0], [32.0, 38.0, 1.3, 4.0], [40.0, 44.0, 0.0, 0.0],
    [40.0, 82.0, 0.0, 0.0], [68.0, 82.0, 0.0, 0.0], [68.0, 40.0, 1.3, 4.0], [68.0, 40.0, 0.8, 5.0],
    [68.0, 12.0, 1.6, 6.0], [68.0, 12.0, 0.0, 0.0],
];

// 3 by 5 pixel letters packed into 15 bits, row by row.
let DIGITS = [0x7B6F, 0x2C97, 0x73E7, 0x73CF, 0x5BC9, 0x79CF, 0x79EF, 0x7249, 0x7BEF, 0x7BCF];
let LETTER_O = 0x7B6F;
let LETTER_N = 0x7B6D;
let LETTER_F = 0x79E4;
let MARK_Q = 0x72C2;
let MARK_BANG = 0x2482;

fn glyph(mask: i64, x: f64, y: f64, color: const u8[:]) {
    for r in 5 {
        for c in 3 {
            if ((mask >> (14 - (r * 3 + c))) & 1) == 1 {
                rect(x + c, y + r, 1, 1, color);
            }
        }
    }
}

fn number_text(n: i64, x: f64, y: f64, color: const u8[:]) {
    let count = if n >= 100 { 3 } else if n >= 10 { 2 } else { 1 };
    var v = n;
    for i in count {
        glyph(DIGITS[v % 10], x + 4.0 * (count - 1 - i), y, color);
        v = v / 10;
    }
}

fn wp(on: bool, i: i64) -> f64[4] {
    var p = if on { ON_ROUTE[i] } else { OFF_ROUTE[i] };
    // Without the window the walker has to stop and think before it remembers the gate.
    if on && i == 6 && !window_open {
        p = [p[0], p[1], 3.4, p[3]];
    }
    return p;
}

struct Ride { x: f64, y: f64, angle: f64, stop: i64, since: f64, dist: f64, reached: i64 }

// Where the walker is at time t, a pure function of t, so scrubbing can never break it.
// since is the time since it reached stop number reached.
fn ride(on: bool, t: f64) -> Ride {
    let first = wp(on, 0);
    var angle = 0.0;
    var depart = first[2];
    var prev_arrive = 0.0;
    var dist = 0.0;
    if t < depart {
        return Ride { x: first[0], y: first[1], angle: angle, stop: 0, since: t, dist: 0.0, reached: 0 };
    }
    for i in 1..N {
        let a = wp(on, i - 1);
        let b = wp(on, i);
        let len = hypot(b[0] - a[0], b[1] - a[1]);
        let arrive = depart + len / SPEED;
        if len > 0.0 {
            angle = atan2(b[1] - a[1], b[0] - a[0]);
        }
        if t < arrive {
            let f = (t - depart) / (arrive - depart);
            return Ride { x: mix_value(a[0], b[0], f), y: mix_value(a[1], b[1], f), angle: angle,
                          stop: -1, since: t - prev_arrive, dist: dist + len * f, reached: i - 1 };
        }
        dist = dist + len;
        if t < arrive + b[2] {
            return Ride { x: b[0], y: b[1], angle: angle, stop: i, since: t - arrive, dist: dist, reached: i };
        }
        depart = arrive + b[2];
        prev_arrive = arrive;
    }
    let last = wp(on, N - 1);
    return Ride { x: last[0], y: last[1], angle: angle, stop: N - 1, since: 99.0, dist: dist, reached: N - 1 };
}

// Total seconds and total steps of one run.
fn measure(on: bool) -> f64[2] {
    var seconds = wp(on, 0)[2];
    var length = 0.0;
    for i in 1..N {
        let a = wp(on, i - 1);
        let b = wp(on, i);
        let len = hypot(b[0] - a[0], b[1] - a[1]);
        length = length + len;
        seconds = seconds + len / SPEED + b[2];
    }
    return [seconds, length / STEP];
}

fn draw_key(x: f64, y: f64, scale_by: f64) {
    save();
    translate(x, y);
    scale(scale_by, scale_by);
    ell(-2.5, 0, 2.4, 2.4, GOLD);
    ell(-2.5, 0, 1.0, 1.0, "#232846");
    rect(-0.5, -0.6, 6.5, 1.2, GOLD);
    rect(3.5, 0.6, 1, 1.8, GOLD);
    rect(5.2, 0.6, 1, 1.3, GOLD);
    restore();
}

// The landmark: big, tall, tinted and lit. Without the light it is just a gate.
fn gate(lit: bool, open: f64, time: f64) {
    let post = if lit { MAG } else { STONE2 };
    let cap = if lit { "#ff8be8" } else { STONE };
    let bars = if lit { GOLD } else { "#555a7c" };
    if lit {
        additive(true);
        opacity(0.38 + 0.1 * sin(time * 3));
        glow(GATE_X, GATE_Y, 20, 255, 43, 214);
        opacity(1);
        additive(false);
    }
    // Behind the bars: the treasure room, dark until the gate lifts.
    rect(62, 14, 12, 16, if open > 0.0 { "#3a2f1f" } else { "#0b0d17" });
    let rise = 16.0 * open;
    for i in 5 {
        rect(62.6 + 2.5 * i, 14, 1.2, 16.0 - rise, bars);
    }
    rect(57, 14, 5, 16, post);
    rect(74, 14, 5, 16, post);
    rect(57, 14, 1, 16, cap);
    rect(74, 14, 1, 16, cap);
    quad(55, 14, 61, 6, 75, 6, 81, 14, post);
    quad(58, 14, 62, 8, 74, 8, 78, 14, if lit { "#b3189a" } else { "#555a7c" });
    rect(55, 14, 26, 2, cap);
    if lit && open < 1.0 {
        // Big padlock on the bars.
        ell(68, 18.2, 2.6, 2.6, GOLD);
        ell(68, 18.2, 1.3, 1.3, "#232846");
        rect(64, 21, 8, 6, GOLD);
        rect(67.4, 22.6, 1.2, 2.4, "#232846");
    }
}

fn thought(kind: f64, since: f64, x: f64, y: f64, shrug_first: bool) {
    let pop = clamp(since * 7, 0.0, 1.0);
    let s = 0.85 * pop * (1.0 + 0.25 * sin(pop * PI));
    save();
    translate(x, y - 11);
    scale(s, s);
    ell(-1, 7, 1.1, 1.1, WHITE);
    ell(-1.5, 9.4, 0.7, 0.7, WHITE);
    ell(0, 0, 7.2, 5.0, WHITE);
    ell(-3.5, 1.5, 3.6, 3.2, WHITE);
    ell(3.5, 1.5, 3.6, 3.2, WHITE);
    var dots = kind == 4.0 || (shrug_first && kind == 2.0);
    if dots {
        for i in 3 {
            rect(-3.5 + 3.0 * i, 1, 1.4, 1.4, "#707590");
        }
    } else if kind == 1.0 || kind == 3.0 {
        glyph(MARK_Q, -1.5, -3, "#c01fa5");
    } else {
        glyph(MARK_BANG, -1.5, -3, "#e08a00");
    }
    restore();
}

export "lock-before-key" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let on = toggle("lock_first");
    window_open = toggle("window");
    let plan = measure(on);
    let t = time % (plan[0] + HOLD);
    let me = ride(on, t);

    // What has happened so far.
    var seen = false;
    var has_key = false;
    var key_stop = -1;
    var open_stop = -1;
    var done = false;
    for i in 0..me.reached + 1 {
        let k = wp(on, i)[3];
        if k == 1.0 { seen = true; }
        if k == 2.0 || k == 3.0 { has_key = true; key_stop = i; }
        if k == 5.0 { open_stop = i; }
        if k == 6.0 { done = true; }
    }
    var open = 0.0;
    if open_stop >= 0 {
        open = if me.reached > open_stop { 1.0 } else { clamp(me.since / 0.7, 0.0, 1.0) };
    }

    draw_image("bg/crypt.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.74)");
    for f in FLOORS {
        rect(f[0] - 2, f[1] - 2, f[2] + 4, f[3] + 4, "#4b5280");
    }
    for f in FLOORS {
        rect(f[0], f[1], f[2], f[3], "#232846");
    }
    // The window between the key alcove and the gate hall.
    if window_open {
        rect(48, 30, 6, 14, "#232846");
        rect(48, 30, 6, 1, "#8ae2cf");
        rect(48, 43, 6, 1, "#8ae2cf");
        rect(50.5, 30, 1, 14, "#8ae2cf");
    } else {
        rect(48, 30, 6, 14, "#4b5280");
    }
    cabinet(104, 66, 12, 7);
    cabinet(134, 12, 10, 7);
    cabinet(10, 74, 10, 6);

    // The key and, when the gate is a landmark, the line of sight to it.
    let key_at = if on { KEY_ON } else { KEY_OFF };
    if on && window_open && !has_key {
        let strong = me.stop == 6 || t < 0.0;
        opacity(if strong { 0.9 } else { 0.28 });
        line(key_at[0], key_at[1], GATE_X, GATE_Y + 2, MAG, 2, 2);
        opacity(1);
    }
    if !has_key {
        additive(true);
        opacity(0.5);
        glow(key_at[0], key_at[1], 8, 255, 218, 131);
        opacity(1);
        additive(false);
        draw_key(key_at[0], key_at[1] + sin(time * 3), 1.1);
    }

    // The path walked so far, so a wandering run looks like one.
    for i in 1..me.reached + 1 {
        let a = wp(on, i - 1);
        let b = wp(on, i);
        line(a[0], a[1], b[0], b[1], "rgba(255,218,131,0.4)", 2, 2);
    }
    let from = wp(on, me.reached);
    line(from[0], from[1], me.x, me.y, "rgba(255,218,131,0.4)", 2, 2);

    gate(on, open, time);
    // The dotted memory marker pinned on the gate once it has been seen.
    if seen && open < 1.0 && on {
        opacity(0.6 + 0.4 * sin(time * 4));
        ring(GATE_X, GATE_Y + 2, 18, MAG, 2, 2);
        opacity(1);
        ell(88, 33, 4.2, 4.2, MAG);
        glyph(MARK_Q, 86.5, 30.5, WHITE);
    }
    if done {
        for i in 6 {
            let a = i * 1.05 + t * 2.0;
            let r = 5.0 + 2.0 * sin(t * 5 + i);
            ell(GATE_X + r * 1.6 * cos(a), 9 + r * sin(a), 0.9, 0.9, GOLD);
        }
        ell(GATE_X, 9, 2.4, 2.4, GOLD);
    }

    // The little walker, the courier, drawn a little smaller so it fits the corridors.
    var face = me.angle;
    var kind = 0.0;
    if me.stop >= 0 {
        kind = wp(on, me.stop)[3];
        if kind == 1.0 || kind == 5.0 || kind == 6.0 || (kind == 4.0 && me.x == 68.0) {
            face = -PI / 2;
        }
    }
    steer_courier(walker, t, me.x, me.y, face, face, face, 1.1);
    draw_steering_courier(walker, 1.1);
    if me.stop >= 0 && kind > 0.0 && kind != 6.0 && me.since < wp(on, me.stop)[2] {
        thought(kind, me.since, me.x, me.y, on && !window_open && me.since < 1.5);
    }

    // The counter: the finished runs of both layouts, then this run so far.
    rect(1, 1, 46, 23, "rgba(8,10,20,0.88)");
    let on_steps = measure(true)[1];
    let off_steps = measure(false)[1];
    let biggest = max(on_steps, off_steps);
    glyph(LETTER_O, 3, 3, if on { WHITE } else { "#707590" });
    glyph(LETTER_N, 7, 3, if on { WHITE } else { "#707590" });
    rect(17, 4, 14.0 * on_steps / biggest, 3, if on { MAG } else { "#5a5f86" });
    number_text(on_steps as i64, 33, 3, if on { WHITE } else { "#707590" });
    glyph(LETTER_O, 3, 10, if on { "#707590" } else { WHITE });
    glyph(LETTER_F, 7, 10, if on { "#707590" } else { WHITE });
    glyph(LETTER_F, 11, 10, if on { "#707590" } else { WHITE });
    rect(17, 11, 14.0 * off_steps / biggest, 3, if on { "#5a5f86" } else { MAG });
    number_text(off_steps as i64, 33, 10, if on { "#707590" } else { WHITE });
    // Feet and the live step count of this run, then the key slot.
    ell(4, 19.5, 1.0, 1.5, GOLD);
    ell(7, 21, 1.0, 1.5, GOLD);
    number_text((me.dist / STEP) as i64, 11, 18, if done { GOLD } else { WHITE });
    dash_box(35, 17, 10, 6, "#5a5f86", 2);
    if has_key {
        let held = clamp((me.reached - key_stop) * 5.0 + me.since * 5.0, 0.0, 1.0);
        draw_key(41, 20, 0.7 * held);
    }
}
