import stage;
import wayfarer;
import kit;
import std;
import math;

// Props shared by the fifty lessons from games: people, trees, cars, floors and the labels on top.
// They are all built from the small shapes in `stage.goose`. X runs right, Y comes toward the
// viewer and Z is up, in stage units.

// ---- chance ----

// The same seed always gives the same numbers, so a replay looks the same every time.
fn roll_dice(seed: i64&) -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

// ---- labels on top of the picture ----

let PANEL_INK = "rgba(14,18,44,0.88)";

// A dark plate with a word on it.
fn plate(text: const u8[:], x: f64, y: f64, wide: f64, ink: const u8[:] = "#f3f4ff") {
    round_rect(x, y, wide, 9.4, 2.4, PANEL_INK);
    label(text, x + wide / 2, y + 2.6, ink, 4.3, 1);
}
// A word on the left and a number on the right.
fn counter(text: const u8[:], value: f64, x: f64, y: f64, wide: f64, ink: const u8[:] = "#ffe27a", decimals: f64 = 0) {
    round_rect(x, y, wide, 9.4, 2.4, PANEL_INK);
    label(text, x + 3.6, y + 2.7, "#c9d2f4", 4.0);
    label_number(value, decimals, x + wide - 3.6, y + 1.9, ink, 5.6, 2);
}
// A word and a bar that fills from the left.
fn gauge(text: const u8[:], full: f64, x: f64, y: f64, wide: f64, ink: const u8[:] = "#7df7a8") {
    round_rect(x, y, wide, 9.4, 2.4, PANEL_INK);
    label(text, x + 3.6, y + 2.7, "#c9d2f4", 4.0);
    let from = x + 6 + 2.42 * text.len;
    let long = x + wide - 3.6 - from;
    round_rect(from, y + 3.2, long, 3, 1.5, "rgba(255,255,255,0.16)");
    if full > 0.01 { round_rect(from, y + 3.2, max(long * min(full, 1.0), 2.4), 3, 1.5, ink); }
}
// A small word that floats over a spot in the scene. Call it after finish3.
fn floating(text: const u8[:], x: f64, y: f64, ink: const u8[:], size: f64 = 4.0) {
    let wide = size * 0.62 * text.len + 4;
    round_rect(x - wide / 2, y - size * 0.75, wide, size * 1.6, size * 0.45, PANEL_INK);
    label(text, x, y - size * 0.42, ink, size, 1);
}

// ---- people ----

// Somebody small and simple, for crowds. Faces local +X. Drive phase with the distance walked.
fn peg3(x: f64, y: f64, z: f64, yaw: f64, phase: f64, coat: const u8[:], hair: const u8[:], size: f64 = 1.0) {
    let swing = sin(phase);
    push3(x, y, z, yaw, 0, 0, size);
    for i in 2 {
        let s = i * 2 - 1.0;
        shape3(ROUND, s * swing * 1.5 + 0.3, s * 1.2, 1.1 + max(0.0, s * cos(phase)) * abs(swing), 2.6, 1.8, 2.2, "#3a3354");
        rod3(0, s * 2.4, 6.4, -s * swing * 1.6 + 0.3, s * 2.9, 3.7, 0.72, coat);
        shape3(BALL, -s * swing * 1.6 + 0.3, s * 2.9, 3.4, 1.6, 1.6, 1.6, "#ffcfa0");
    }
    shape3(ROUND, 0, 0, 4.7, 3.8, 4.6, 5.6, coat);
    shape3(BALL, 0.2, 0, 9.4 + 0.3 * abs(swing), 5.4, 5.4, 5.4, "#ffcfa0");
    shape3(BALL, -0.5, 0, 10.2 + 0.3 * abs(swing), 5.8, 5.8, 4.8, hair);
    for i in 2 { shape3(BALL, 2.7, i * 2 - 1.0, 9.2 + 0.3 * abs(swing), 0.6, 0.8, 1.3, "#1d2340"); }
    pop3();
}

// A shiny ball of slime with eyes, for enemies. squash above 0 makes it flat and wide.
fn slime3(x: f64, y: f64, z: f64, yaw: f64, size: f64, squash: f64, c: const u8[:]) {
    push3(x, y, z, yaw, 0, 0, size);
    let h = 7 * (1 - squash);
    let r = 8 * (1 + 0.6 * squash);
    shape3(BALL, 0, 0, h * 0.42, r, r, h, c, METAL);
    shape3(DRUM, 0, 0, 0.4, r * 0.96, r * 0.96, 0.8, c);
    for i in 2 {
        let s = i * 2 - 1.0;
        shape3(BALL, r * 0.4, s * 1.7, h * 0.56, 1.5, 2.2, 2.6, "#ffffff");
        shape3(BALL, r * 0.4 + 0.65, s * 1.6, h * 0.54, 0.7, 1.1, 1.5, "#1d2340");
    }
    pop3();
}

// ---- things ----

fn leafy3(x: f64, y: f64, z: f64, size: f64, c: i64 = 0) {
    let dark = ["#2f8f4e", "#e08a2c", "#e98bb0"][c];
    let mid = ["#48ad55", "#f0a63a", "#f7a9c6"][c];
    let light = ["#74c95e", "#ffc65a", "#ffcadd"][c];
    push3(x, y, z, x * 1.7, 0, 0, size);
    rod3(0, 0, 0, 0.3, 0, 6, 1.1, "#8a5a3c", GRAIN);
    shape3(ROCK, 0, 0, 9, 10, 10, 8, dark, GRAIN);
    shape3(ROCK, 2.6, 1.4, 10.4, 7, 7, 6, mid, GRAIN, 1);
    shape3(ROCK, -2.4, -0.6, 11.6, 6.6, 6.6, 5.6, mid, GRAIN, 2);
    shape3(ROCK, -0.6, 0.4, 13, 5.4, 5.4, 4.4, light, GRAIN, 3);
    pop3();
}

fn crate3(x: f64, y: f64, z: f64, size: f64, yaw: f64 = 0) {
    push3(x, y, z + size / 2, yaw, 0, 0, size / 8);
    shape3(BLOCK, 0, 0, 0, 7.4, 7.4, 7.4, "#c98c4e", GRAIN);
    for i in 4 {
        let a = (i % 2) * 7 - 3.5;
        let b = (i / 2) * 7 - 3.5;
        shape3(BLOCK, a, b, 0, 1.3, 1.3, 8, "#8d5630", GRAIN);
        shape3(BLOCK, 0, a, b, 8, 1.3, 1.3, "#9c6237", GRAIN);
        shape3(BLOCK, a, 0, b, 1.3, 8, 1.3, "#9c6237", GRAIN);
    }
    pop3();
}

fn barrel3(x: f64, y: f64, z: f64, size: f64 = 1.0) {
    push3(x, y, z, 0, 0, 0, size);
    shape3(DRUM, 0, 0, 4, 6.2, 6.2, 8, "#b5713c", GRAIN);
    shape3(DRUM, 0, 0, 4, 6.9, 6.9, 4.4, "#c07c43", GRAIN);
    for i in 2 { shape3(DRUM, 0, 0, 1.6 + i * 4.8, 6.9, 6.9, 0.9, "#59627c", METAL); }
    shape3(DRUM, 0, 0, 8, 5.2, 5.2, 0.4, "#8d5630");
    pop3();
}

// A car that faces +X. braking lights the back up.
fn car3(x: f64, y: f64, z: f64, yaw: f64, c: const u8[:], size: f64 = 1.0, braking: bool = false, lean: f64 = 0.0) {
    push3(x, y, z, yaw, 0, lean, size);
    for i in 4 {
        let a = (i % 2) * 7.2 - 3.6;
        let b = (i / 2) * 5.4 - 2.7;
        shape3(DRUM, a, b, 1.3, 2.7, 2.7, 1.3, "#23273c", 0, 0, PI / 2);
        shape3(DRUM, a, b * 1.12, 1.3, 1.3, 1.3, 1.2, "#dfe6f2", METAL, 0, PI / 2);
    }
    shape3(ROUND, 0, 0, 2.4, 12, 5.8, 2.6, c);
    shape3(ROUND, -0.8, 0, 4.4, 6.4, 5, 2.8, "#27385c", METAL);
    shape3(ROUND, -0.9, 0, 5.4, 5, 4.6, 1.2, c);
    for i in 2 {
        let s = i * 3.8 - 1.9;
        shape3(BLOCK, 6, s, 2.7, 0.5, 1.3, 0.9, "#fff3b8", NEON);
        shape3(BLOCK, -6, s, 2.9, 0.5, 1.5, 0.9, if braking { "#ff3b4a" } else { "#8c2434" }, if braking { NEON } else { 0.0 });
    }
    pop3();
}

// A puff of pieces that flies apart. u runs from 0 to 1.
fn burst3(x: f64, y: f64, z: f64, u: f64, reach: f64, c: const u8[:], many: i64 = 10) {
    if u <= 0 || u >= 1 { return; }
    for i in many {
        let a = i * 2.4;
        let up = 0.3 + 0.7 * scenic_seed(i + 3);
        let far = reach * (1 - (1 - u) * (1 - u));
        let s = reach * 0.24 * (1 - u);
        shape3(if i % 2 == 0 { GEM } else { ROCK }, x + cos(a) * far * (1.1 - up * 0.6), y + sin(a) * far * (1.1 - up * 0.6), z + up * far, s, s, s,
               if i % 3 == 0 { "#ffffff" } else { c }, NEON, a);
    }
}

// A flat ring made of short pieces, for reach and warnings. part draws only some of it.
fn ring3(x: f64, y: f64, z: f64, r: f64, thick: f64, c: const u8[:], part: f64 = 1.0) {
    let many = clamp(r * 2.2, 16.0, 56.0) as i64;
    for i in many {
        if i >= many * part { break; }
        let a = i * 2 * PI / many - PI / 2;
        shape3(CUBE, x + r * cos(a), y + r * sin(a), z, thick, 2 * PI * r / many + 0.1, thick * 0.6, c, NEON, a);
    }
}

// An arrow on the ground from a to b.
fn arrow3(ax: f64, ay: f64, bx: f64, by: f64, z: f64, wide: f64, c: const u8[:]) {
    let a = atan2(by - ay, bx - ax);
    let long = hypot(bx - ax, by - ay);
    if long < 0.5 { return; }
    let head = min(wide * 3, long);
    shape3(CUBE, (ax + bx - cos(a) * head) / 2, (ay + by - sin(a) * head) / 2, z, max(long - head, 0.01), wide, wide * 0.5, c, NEON, a);
    shape3(WEDGE, bx - cos(a) * head * 0.62, by - sin(a) * head * 0.62, z, head * 1.2, head * 1.2, wide * 0.5, c, NEON, a);
}

// ---- places ----

// Grass out to the horizon, with patches, tufts and flowers. Nothing here is taller than 3.
fn meadow3(t: f64, seed: f64, c: const u8[:] = "#7cc257", dark: const u8[:] = "#6ab14e", light: const u8[:] = "#93d165") {
    shape3(BLOCK, 80, 50, -4, 620, 460, 8, c, GRAIN);
    for i in 46 {
        let x = -40 + 240 * scenic_seed(seed + i * 1.7);
        let y = -50 + 170 * scenic_seed(seed + i * 2.3 + 60);
        shape3(DRUM, x, y, 0.02 + i * 0.003, 16 + 14 * scenic_seed(i + seed), 11, 0.1, if i % 2 == 0 { dark } else { light }, GRAIN, i);
    }
    for i in 70 {
        let x = -10 + 180 * scenic_seed(seed + i * 3.1 + 9);
        let y = -20 + 134 * scenic_seed(seed + i * 4.3 + 17);
        let sway = 0.12 * sin(t * 1.8 + x * 0.2);
        for k in 2 { shape3(CONE, x + k * 0.9, y + k * 0.5, 0.9, 0.6, 0.6, 2.2, if i % 3 == 0 { light } else { "#4f9a45" }, 0, 0, 0.1, sway + k * 0.3 - 0.15); }
        if i % 6 == 0 { shape3(BALL, x + 1.8, y, 1.1, 1.3, 1.3, 1.0, ["#ffffff", "#ffd54a", "#ff8fb0"][(i / 6) % 3]); }
    }
}

// Trees along the far edge and the sides.
fn woods3(seed: f64, back: f64 = -8, tint: i64 = 0) {
    for i in 15 {
        let x = -22 + i * 14.6 + 5 * scenic_seed(seed + i);
        let y = back - 9 * scenic_seed(seed + i + 40);
        let size = 1.2 + 0.7 * scenic_seed(seed + i + 80);
        if i % 3 == 2 { pine3(x, y, 0, size); } else { leafy3(x, y, 0, size, tint); }
        if i % 2 == 0 { leafy3(x + 6, y - 17, 0, size * 1.2, tint); }
    }
}

// Flagstones with uneven edges and tones. Tops are at z = 0.
fn paving3(x: f64, y: f64, wide: f64, deep: f64, size: f64, a: const u8[:], b: const u8[:], c: const u8[:]) {
    shape3(BLOCK, x + wide / 2, y + deep / 2, -5, wide, deep, 6, "#3a3548");
    let cols = (wide / size + 0.5) as i64;
    let rows = (deep / size + 0.5) as i64;
    for j in rows {
        for i in cols {
            let u = scenic_seed(i * 3.7 + j * 11.3 + x);
            shape3(BLOCK, x + (i + 0.5) * wide / cols, y + (j + 0.5) * deep / rows, -1.2 - 0.35 * u, wide / cols - 0.5, deep / rows - 0.5, 2.4,
                   if u < 0.4 { a } else if u < 0.75 { b } else { c }, GRAIN);
        }
    }
}

// A wall of bricks that faces the viewer, standing on z = 0 at depth y.
fn brickwall3(x: f64, y: f64, wide: f64, tall: f64, a: const u8[:], b: const u8[:], c: const u8[:]) {
    shape3(BLOCK, x + wide / 2, y - 2, tall / 2, wide, 3, tall, "#2f2b40");
    let rows = (tall / 7 + 0.5) as i64;
    let cols = (wide / 13 + 0.5) as i64;
    for j in rows {
        for i in cols + j % 2 {
            let u = scenic_seed(i * 5.1 + j * 7.7 + x);
            let w = wide / cols;
            let left = max((i - (j % 2) * 0.5) * w, 0.0);
            let right = min((i + 1 - (j % 2) * 0.5) * w, wide);
            shape3(BLOCK, x + (left + right) / 2, y - 0.6 + 0.6 * u, (j + 0.5) * tall / rows, right - left - 0.5, 3, tall / rows - 0.5,
                   if u < 0.4 { a } else if u < 0.75 { b } else { c }, GRAIN);
        }
    }
}

// Planks of a big table, for lessons that are board games.
fn table3(a: const u8[:] = "#a8693f", b: const u8[:] = "#9a5d37", c: const u8[:] = "#b57546") {
    for i in 16 {
        let u = scenic_seed(i * 2.7);
        shape3(BLOCK, 80, -52 + i * 13.0, -3, 420, 12.6, 6, if u < 0.35 { a } else if u < 0.7 { b } else { c }, GRAIN);
    }
}

// Clouds that drift. Use it for skies and for looking down from high up.
fn clouds3(t: f64, y: f64, z: f64, many: i64, spread: f64, c: const u8[:] = "#ffffff") {
    for i in many {
        let x = (scenic_seed(i * 7.0) * 260 + t * (1.4 + scenic_seed(i + 2.0))) % 260 - 50;
        let d = y + spread * (scenic_seed(i + 30.0) - 0.5);
        let h = z + 14 * (scenic_seed(i + 50.0) - 0.5);
        let s = 0.8 + 0.6 * scenic_seed(i + 70.0);
        shape3(BALL, x, d, h, 26 * s, 13, 9 * s, c);
        shape3(BALL, x - 8 * s, d + 1, h + 2.4, 13 * s, 11, 9 * s, c);
        shape3(BALL, x + 5 * s, d + 1, h + 3.6, 15 * s, 12, 11 * s, c);
    }
}

// ---- lessons played by touching the picture ----

// The replay follows the timeline until somebody touches the picture. From then on the lesson runs
// in real time, and half a minute after the last touch it goes back to the replay.
struct Hand { sim: f64 = 0, acc: f64 = 0, live: f64 = 0, last: f64 = 0, begun: bool = false }
var hand = Hand {};
fn hand_clock(time: f64, dt: f64, loop_len: f64, touched: bool) -> i64, bool {
    var reset = !hand.begun;
    if touched { hand.live = 30; }
    if hand.live > 0 && time + 0.0001 >= hand.last {
        hand.last = time;
        hand.live -= dt;
        hand.begun = true;
        if hand.live > 0 {
            hand.acc = min(hand.acc + dt, 0.1);
            let steps = floor(hand.acc / STEP);
            hand.acc -= steps * STEP;
            hand.sim += steps * STEP;
            return steps as i64, reset;
        }
        reset = true;
    }
    let target = time % loop_len;
    if target + 0.000001 < hand.sim || hand.live != 0 || time + 0.0001 < hand.last { reset = true; }
    hand.begun = true;
    hand.live = 0;
    hand.last = time;
    hand.acc = 0;
    if reset { hand.sim = 0; }
    let steps = floor((target - hand.sim) / STEP + 0.0001);
    hand.sim += steps * STEP;
    return steps as i64, reset;
}
fn hand_live() -> bool { return hand.live > 0; }

// A closed track with two straights and two half circles, `s` along it. Gives x, y and heading.
fn oval(s: f64, half: f64, r: f64) -> f64, f64, f64 {
    let whole = 4 * half + 2 * PI * r;
    var d = s % whole;
    if d < 0 { d += whole; }
    if d < 2 * half { return d - half, r, 0.0; }
    d -= 2 * half;
    if d < PI * r { let a = d / r; return half + r * sin(a), r * cos(a), 0.0 - a; }
    d -= PI * r;
    if d < 2 * half { return half - d, 0.0 - r, PI; }
    d -= 2 * half;
    let a = d / r;
    return 0.0 - half - r * sin(a), 0.0 - r * cos(a), PI - a;
}
fn oval_length(half: f64, r: f64) -> f64 { return 4 * half + 2 * PI * r; }
