namespace paper_flip_lesson;
import stage;
import sideview;
import pixelhero;
import std;
import math;

let SIZE = 2.9;          // stage units per sprite pixel
let FLOOR = 17.0;        // height of the stage floor
let TURN = 0.55;         // seconds a full turn takes at normal speed
let HOLD = 1.9;          // seconds from the start of one turn to the start of the next

// One card per side: the left one flips instantly, the right one turns like paper.
var turn = 0.0;          // 0 faces right, PI faces left
var shade = 0.5;

// The card turns about its vertical axis, so its screen width is cos(angle). It passes through
// zero (edge on) and comes out the other side mirrored, because the width goes negative.
fn paper_width(angle: f64) -> f64 { return cos(angle); }

// ---- A toy theatre. Everything in it is a cut-out. ----

fn cutout_cloud(x: f64, z: f64, y: f64, size: f64) {
    rod3(x, y, z, x, y, 112, 0.25, "#ffffff");
    for k in 3 {
        let d = (15 - 5 * abs(k - 1.0)) * size;
        shape3(DRUM, x + (k - 1.0) * 8 * size, y + k * 0.2, z, d, d * 0.8, 1.6, "#ffffff", 0, 0, PI / 2);
    }
}

fn cutout_tree(x: f64, y: f64, size: f64, c: const u8[:]) {
    push3(x, y, FLOOR, 0, 0, 0, size);
    shape3(BLOCK, 0, 0, 4, 3, 1.4, 9, "#b8683c");
    shape3(DRUM, 0, -0.2, 14, 17, 17, 1.2, "#fff6e4", 0, 0, PI / 2);
    shape3(DRUM, 0, 0.6, 14, 14.6, 14.6, 1.2, c, 0, 0, PI / 2);
    for k in 3 { shape3(DRUM, k * 3.6 - 3.6, 1.3, 12 + (k % 2) * 5, 2, 2, 0.8, "#ff5f7c", 0, 0, PI / 2); }
    pop3();
}

fn theatre(time: f64) {
    side3(time, 0.22, "#5fc4ff", "#ffe9b8");
    shape3(BLOCK, 80, -62, 60, 240, 2, 160, "#5cc8ff");
    // A paper sun with turning rays.
    push3(132, -57, 76, 0, 0, time * 0.4);
    for k in 12 { shape3(CONE, 11 * sin(k * PI / 6), 0, 11 * cos(k * PI / 6), 4, 1, 6, "#ffb52e", 0, 0, 0, k * PI / 6); }
    shape3(DRUM, 0, 0.6, 0, 18, 18, 1.4, "#ffe04a", 0, 0, PI / 2);
    pop3();
    let sway = sin(time * 0.9) * 2;
    cutout_cloud(34 + sway, 80, -50, 1.1);
    cutout_cloud(84 - sway, 88, -46, 0.9);
    cutout_cloud(122 + sway, 70, -42, 0.8);
    // Hills, one sheet behind the other, each with a white edge.
    for i in 3 {
        let x = [30.0, 126, 78][i];
        let d = [84.0, 92, 76][i];
        let y = [-44.0, -40, -34][i];
        shape3(DRUM, x, y - 0.8, FLOOR - 12, d + 4, d + 4, 1.4, "#fff6e4", 0, 0, PI / 2);
        shape3(DRUM, x, y, FLOOR - 12, d, d, 1.4, ["#6fdc9c", "#54cc8c", "#a0e860"][i], 0, 0, PI / 2);
    }
    cutout_tree(14, -26, 0.9, "#38c070");
    cutout_tree(80, -28, 0.75, "#58d070");
    cutout_tree(147, -25, 1.0, "#38c070");
    // Floorboards.
    for i in 17 { shape3(BLOCK, i * 10.4 - 4, -6, FLOOR - 2, 10.2, 62, 4, if i % 2 == 0 { "#ffb870" } else { "#f5a45c" }); }
    shape3(BLOCK, 80, 26, FLOOR - 11, 190, 3, 20, "#c8385c");
    for i in 7 {
        shape3(DRUM, 14 + i * 22.0, 25, FLOOR + 0.6, 7, 7, 2, "#ffd23c", METAL);
        shape3(BALL, 14 + i * 22.0, 25, FLOOR + 2, 4.6, 4.6, 3.4, "#fff6c0", NEON);
    }
    // Curtains.
    for s in 2 {
        for k in 4 { shape3(DRUM, if s == 0 { -4 + k * 4.2 } else { 164 - k * 4.2 }, 14 - k, 56, 5.4, 6, 90, if k % 2 == 0 { "#ff4a6e" } else { "#e03a60" }); }
    }
    for i in 11 { shape3(BALL, i * 16.0, 16, 103, 19, 6, 21, if i % 2 == 0 { "#ff4a6e" } else { "#e03a60" }); }
}

// The card: a sheet of white card with the picture printed right through it, so the back shows
// the same picture the other way round. Turning it for real gives the cosine by itself.
fn card(cx: f64, angle: f64, instant: bool) {
    // The instant card has no in-between. It is on one side or the other.
    let yaw = if instant { if cos(angle) < 0 { PI } else { 0.0 } } else { angle };
    push3(cx, 4, FLOOR, yaw);
    shape3(ROUND, 0, 0, 0.8, 15, 7, 1.6, "#8a5cf0");
    for y in 16 {
        for x in 16 {
            let c = hero_rgb(x, y, false);
            if c < 0 { continue; }
            let px = (x - 7.5) * SIZE;
            let pz = (15.5 - y) * SIZE + 1.4;
            shape3(CUBE, px, 0, pz, SIZE + 2.2, 0.9, SIZE + 2.2, "#ffffff");
            shape3(CUBE, px, 0, pz, SIZE, 1.5, SIZE, hex_of(c, 1.08));
        }
    }
    pop3();
}

// The painted shadow is the card's footprint on the floor, so it thins with it.
fn shadow(cx: f64, width: f64, instant: bool) {
    let w = if instant { 1.0 } else { abs(width) };
    if shade < 0.02 { return; }
    let dark = 1 - shade;
    shape3(DRUM, cx, 6, FLOOR + 0.1, max(3.0, 42 * w), 12, 0.3, hex(110 + 140 * dark, 60 + 118 * dark, 60 + 48 * dark));
}

// Where the card is when nobody is pointing: hold, turn to the left, hold, turn back.
fn on_its_own(time: f64, speed: f64) -> f64 {
    let t = max(0.0, time * speed - 0.7) % (2 * HOLD);
    let u = clamp((t % HOLD) / TURN, 0.0, 1.0);
    if time * speed < 0.7 { return 0.0; }
    return PI * (if t < HOLD { u } else { 1 - u });
}

// Pointing makes both cards face the pointer. Otherwise they turn on their own, left then right.
fn steer(time: f64, dt: f64, px: f64, hover: bool, speed: f64) {
    let goal = if hover { if px > 80 { 0.0 } else { PI } } else { on_its_own(time, speed) };
    // A little faster than one full turn in TURN seconds, so it can catch up after pointing.
    let step = 1.2 * PI / TURN * dt * speed;
    turn = if dt == 0 && !hover { goal } else { turn + clamp(goal - turn, -step, step) };
}

export "paper-flip" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let speed = number_control("speed", 1);
    shade = number_control("shadow", 0.5);
    steer(time, min(dt, 0.05), px, hover, speed);

    theatre(time);
    let w = paper_width(turn);
    shadow(41, w, true);
    shadow(119, w, false);
    card(41, turn, true);
    card(119, turn, false);
    finish_side3();

    for i in 2 {
        let cx = 41.0 + 78.0 * i;
        round_rect(cx - 25, 3, 50, 9.4, 3, "rgba(44,26,110,0.94)");
        label(if i == 0 { "INSTANT FLIP" } else { "PAPER TURN" }, cx, 5.4, if i == 0 { "#9cdcff" } else { "#ffe27a" }, 4.6, 1);
        // The width of the card over one turn: a step on the left, a cosine on the right.
        round_rect(cx - 23, 86, 46, 12, 3, "rgba(44,26,110,0.94)");
        line_w(cx - 18, 92, cx + 18, 92, "rgba(255,255,255,0.3)", 0.5, 1.4, 1.4);
        for s in 24 {
            let u0 = s / 24.0;
            let u1 = (s + 1) / 24.0;
            let y0 = if i == 0 { if u0 < 0.5 { 1.0 } else { -1.0 } } else { cos(u0 * PI) };
            let y1 = if i == 0 { if u1 < 0.5 { 1.0 } else { -1.0 } } else { cos(u1 * PI) };
            line_w(cx - 18 + 36 * u0, 92 - 3.8 * y0, cx - 18 + 36 * u1, 92 - 3.8 * y1, if i == 0 { "#5fb8ff" } else { "#ffc93c" }, 0.9);
        }
        let now = if i == 0 { if w < 0 { -1.0 } else { 1.0 } } else { w };
        ell(cx - 18 + 36 * turn / PI, 92 - 3.8 * now, 2, 2, WHITE);
    }
}
