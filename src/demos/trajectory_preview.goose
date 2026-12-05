namespace trajectory_preview_lesson;
import stage;
import kit;
import std;
import math;

let GRAVITY = 130.0;      // what the real flight uses
let DRAG = 0.25;          // air slows the pebble a little
let WRONG_G = 90.0;       // the gravity a hand-written formula assumed, long ago
let VMAX = 150.0;         // launch speed at full pull
let SLING_X = 24.0;
let SLING_Y = 64.0;
let GROUND = 84.0;
let R = 3.2;
let EVERY = 8;            // one dot per this many steps
let LOOP = 9.0;

struct Ball { x: f64, y: f64, vx: f64, vy: f64 }

// One step of flight. The real pebble and the preview both call this, so they cannot disagree.
fn fly(b: Ball&) {
    b.vx -= b.vx * DRAG * STEP;
    b.vy += GRAVITY * STEP;
    b.x += b.vx * STEP;
    b.y += b.vy * STEP;
}

struct Piece { x: f64, y: f64, vx: f64, vy: f64, kind: f64 }

struct World {
    ang: f64 = 0.5, pow: f64 = 0.3,
    flying: bool = false, ball: Ball = Ball { SLING_X, SLING_Y, 0, 0 },
    landed: f64 = -1,                       // seconds since the pebble stopped
    trail: f64[64] = [0.0; 64], trail_n: i64 = 0, steps: i64 = 0,
    hit: bool = false, pieces: Piece[4] = [Piece { 0, 0, 0, 0, 0 }; 4],
    tries: i64 = 0,
}
var w = World {};

fn rebuild_tower() {
    for i in 3 {
        w.pieces[i] = Piece { 118.0, GROUND - 8.0 * (i + 1), 0, 0, 0 };
    }
    w.pieces[3] = Piece { 118.0, GROUND - 28.0, 0, 0, 1 };
    w.hit = false;
}

// Two tries on a loop: the first is pulled back a little and falls short, the second is pulled
// further and aimed higher.
fn replay(world: World) -> Input {
    let t = sim_time();
    if t > 0.6 && t < 1.05 { return Input { x: 1 }; }
    if t > 1.9 && t < 2.0 { return Input { action: true }; }
    if t > 4.2 && t < 4.6 { return Input { x: 1, y: -1 }; }
    if t > 4.6 && t < 5.0 { return Input { x: 1 }; }
    if t > 5.4 && t < 5.5 { return Input { action: true }; }
    return Input {};
}

fn step(ctrl: Pad) {
    if !w.flying {
        if w.landed < 0 {
            w.ang = clamp(w.ang - ctrl.y * 0.7 * STEP, 0.2, 1.3);
            w.pow = clamp(w.pow + ctrl.x * 0.4 * STEP, 0.3, 1.0);
        }
        if w.landed > 1.0 { w.landed = -1; w.trail_n = 0; w.ball = Ball { SLING_X, SLING_Y, 0, 0 }; }
        if w.landed < 0 && ctrl.action_pressed {
            if w.hit { rebuild_tower(); }
            let s = w.pow * VMAX;
            w.ball = Ball { SLING_X, SLING_Y, s * cos(w.ang), -s * sin(w.ang) };
            w.flying = true;
            w.trail_n = 0;
            w.steps = 0;
        }
    } else {
        fly(w.ball);
        w.steps += 1;
        if w.steps % EVERY == 0 && w.trail_n < 32 {
            w.trail[w.trail_n * 2] = w.ball.x;
            w.trail[w.trail_n * 2 + 1] = w.ball.y;
            w.trail_n += 1;
        }
        // The tower: three crates and a jelly on top.
        if !w.hit && w.ball.x > 113.0 && w.ball.x < 123.0 && w.ball.y > GROUND - 32.0 {
            w.hit = true;
            for i in 4 {
                w.pieces[i].vx = w.ball.vx * 0.25 + 10.0 * (i - 1.5);
                w.pieces[i].vy = -40.0 - 18.0 * i;
            }
            w.ball.vx = w.ball.vx * 0.2;
            w.ball.vy = -30.0;
        }
        if w.ball.y > GROUND - R {
            w.ball.y = GROUND - R;
            w.flying = false;
            w.landed = 0;
        }
    }
    if w.landed >= 0 { w.landed += STEP; }
    if w.hit {
        for i in 4 {
            let p = w.pieces[i];
            var vy = p.vy + GRAVITY * STEP;
            var y = p.y + vy * STEP;
            var vx = p.vx;
            if y > GROUND - 4 {
                y = GROUND - 4;
                vy = 0;
                vx = vx * 0.9;
            }
            w.pieces[i] = Piece { p.x + vx * STEP, y, vx, vy, p.kind };
        }
    }
}

fn draw_pebble(x: f64, y: f64) {
    ell(x, y, R, R, PINK);
    ell(x - 0.6, y - 1.0, R - 1.2, R - 1.6, "#ffb6cb");
    ell(x - 1.0, y - 0.6, 0.8, 0.8, WHITE);
    ell(x + 1.1, y - 0.6, 0.8, 0.8, WHITE);
    ell(x - 0.9, y - 0.5, 0.4, 0.4, INK);
    ell(x + 1.2, y - 0.5, 0.4, 0.4, INK);
}

fn draw_piece(p: Piece) {
    if p.kind == 0 {
        box(p.x - 4, p.y - 4, 8, 8, DIRT);
        rect(p.x - 3, p.y - 3, 6, 6, DIRT2);
        line(p.x - 3, p.y - 3, p.x + 3, p.y + 3, DIRT);
    } else {
        ell(p.x, p.y, 4.4, 3.8, MOSS);
        ell(p.x - 1.5, p.y - 0.8, 0.9, 0.9, INK);
        ell(p.x + 1.5, p.y - 0.8, 0.9, 0.9, INK);
    }
}

export "trajectory-preview" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let show = toggle("preview");
    let formula = toggle("formula");
    let count = number_control("dots", 14) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; rebuild_tower(); }
    for i in steps { step(tick(replay(w))); }

    artwork("valley");
    rect(0, GROUND, 160, 16, DIRT2);
    rect(0, GROUND, 160, 2, LEAF);
    rect(0, GROUND + 7, 160, 9, DIRT);

    // The sling: a post, two bands, and the pouch held back where the pull is.
    let pull = 8.0 + 14.0 * w.pow;
    let pouch_x = SLING_X - cos(w.ang) * pull;
    let pouch_y = SLING_Y + sin(w.ang) * pull;
    rect(SLING_X - 1, SLING_Y + 4, 3, GROUND - SLING_Y - 4, DIRT);
    line(SLING_X - 1, SLING_Y + 4, SLING_X - 3, SLING_Y - 2, DIRT);
    line(SLING_X + 1, SLING_Y + 4, SLING_X + 3, SLING_Y - 2, DIRT);
    let held = !w.flying && w.landed < 0;
    if held {
        line(SLING_X - 3, SLING_Y - 2, pouch_x, pouch_y, GOLD);
        line(SLING_X + 3, SLING_Y - 2, pouch_x, pouch_y, GOLD);
    }

    // The preview. Copy the pebble, run the same flight step on the copy, and drop a dot every few steps.
    if show {
        let s = w.pow * VMAX;
        var ghost = Ball { SLING_X, SLING_Y, s * cos(w.ang), -s * sin(w.ang) };
        let total = count * EVERY;
        for n in 1..total + 1 {
            var gx = 0.0;
            var gy = 0.0;
            if formula {
                // A closed-form parabola with gravity typed in by hand: no drag, and the wrong g.
                let t = (n as f64) * STEP;
                gx = SLING_X + s * cos(w.ang) * t;
                gy = SLING_Y - s * sin(w.ang) * t + 0.5 * WRONG_G * t * t;
            } else {
                fly(ghost);
                gx = ghost.x;
                gy = ghost.y;
            }
            if gy > GROUND { break; }
            if n % EVERY == 0 {
                let k = (n as f64) / (EVERY * count) as f64;
                opacity(1.0 - 0.6 * k);
                let tone = if formula { RED } else { WHITE };
                ell(gx, gy, 1.5 - 0.5 * k, 1.5 - 0.5 * k, tone);
            }
        }
        opacity(1);
    }

    // Where the real pebble actually went.
    for i in 0..w.trail_n {
        opacity(0.7);
        ring(w.trail[i * 2], w.trail[i * 2 + 1], 1.2, SKY);
    }
    opacity(1);

    for i in 4 { draw_piece(w.pieces[i]); }
    if held { draw_pebble(pouch_x, pouch_y); } else { draw_pebble(w.ball.x, w.ball.y); }

    opacity(0.5);
    rect(2, 2, 32, 14, INK);
    rect(80, 2, 78, 7, INK);
    opacity(1);
    label("angle", 4, 4, WHITE, 4.0);
    label_number(w.ang * 180.0 / 3.14159265, 0, 24, 4, GOLD, 4.0);
    label("pull", 4, 10, WHITE, 4.0);
    label_number(w.pow * 100.0, 0, 24, 10, GOLD, 4.0);
    let note = if !show { "no preview" } else if formula { "formula, wrong gravity" } else { "same step as the flight" };
    label(note, 156, 4, if formula { "#ff9aa5" } else { WHITE }, 4.0, 2.0);
}
