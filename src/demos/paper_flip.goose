namespace paper_flip_lesson;
import stage;
import std;
import math;

let SIZE = 3.0;          // screen pixels per sprite pixel
let FEET = 82.0;
let TURN = 0.55;         // seconds a full turn takes at normal speed
let HOLD = 1.9;          // seconds the cards stand still between turns when nobody is pointing
let CARD_W = 12.0 * SIZE;
let CARD_H = 12.0 * SIZE;

// One card per side: the left one flips instantly, the right one turns like paper.
var turn = 0.0;          // 0 faces right, PI faces left
var goal = 0.0;
var wait_left = 1.0;
var shade = 0.5;

// The card turns about its vertical axis, so its screen width is cos(angle). It passes through
// zero (edge on) and comes out the other side mirrored, because the width goes negative.
fn paper_width(angle: f64) -> f64 { return cos(angle); }

fn card(cx: f64, width: f64, frame: f64, instant: bool) {
    // The instant card ignores the angle: it is full width and switches side at the halfway point.
    let w = if instant { if width < 0 { -1.0 } else { 1.0 } } else { width };
    let top = FEET - CARD_H;
    save();
    translate(cx, 0);
    // A negative scale mirrors the card: that is the whole flip.
    scale(if abs(w) < 0.001 { 0.001 } else { w }, 1);
    actor(0, FEET, frame, SIZE);
    restore();
    if !instant {
        // Seen edge on, a card is a hairline of paper.
        let edge = clamp(1 - abs(w) * 7, 0.0, 1.0);
        if edge > 0 {
            opacity(edge);
            rect(cx - 0.5, top + 1, 1, CARD_H - 1, "#f4efe2");
            opacity(1);
        }
    }
}

// The shadow is the card's footprint on the floor: as wide as the card is, so it thins with it.
fn shadow(cx: f64, width: f64, instant: bool) {
    let w = if instant { 1.0 } else { abs(width) };
    opacity(shade);
    ell(cx + 2, FEET + 1, max(0.8, 0.5 * CARD_W * w), 2.6, "#050510");
    opacity(1);
}

// Pointing makes both cards face the pointer. Otherwise they turn on their own, left then right.
fn steer(time: f64, dt: f64, px: f64, hover: bool, speed: f64) {
    if hover {
        goal = if px > 80.0 { 0.0 } else { PI };
        wait_left = 0.6;
    } else {
        wait_left -= dt * speed;
        if wait_left < 0 {
            goal = if goal < 1.0 { PI } else { 0.0 };
            wait_left = HOLD;
        }
    }
    let step = PI / TURN * dt * speed;
    turn = turn + clamp(goal - turn, -step, step);
}

export "paper-flip" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let speed = number_control("speed", 1);
    shade = number_control("shadow", 0.5);
    if time < 0.05 { turn = 0.0; goal = 0.0; wait_left = 0.7; }
    steer(time, min(dt, 0.05), px, hover, speed);

    artwork("parquet");
    // Floor planks make the "world is 3D, characters are flat" contrast.
    let w = paper_width(turn);
    shadow(40, w, true);
    shadow(120, w, false);
    card(40, w, STAND, true);
    card(120, w, STAND, false);
    // Divider and a small turn gauge: a dot rides a cosine curve under each card.
    line(80, 6, 80, 94, "#ffffff44", 2, 2);
    for i in 2 {
        let cx = 40.0 + 80.0 * i;
        let a = turn / PI;
        rect(cx - 15, 92, 30, 1, "#ffffff55");
        let x = cx - 15 + 30 * a;
        let h = if i == 0 { 1.0 } else { cos(turn) };
        let ww = if i == 0 { if cos(turn) < 0 { -1.0 } else { 1.0 } } else { h };
        rect(x - 1, 91 - 3 * ww, 3, 3, if i == 0 { SKY } else { SUN });
    }
}
