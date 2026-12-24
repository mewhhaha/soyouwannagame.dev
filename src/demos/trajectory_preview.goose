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
struct Feather { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, ang: f64 = 0, life: f64 = 0 }

struct World {
    ang: f64 = 0.5, pow: f64 = 0.3,
    flying: bool = false, ball: Ball = Ball { SLING_X, SLING_Y, 0, 0 },
    landed: f64 = -1,                       // seconds since the pebble stopped
    trail: f64[64] = [0.0; 64], trail_n: i64 = 0, steps: i64 = 0,
    hit: bool = false, pieces: Piece[4] = [Piece { 0, 0, 0, 0, 0 }; 4],
    tries: i64 = 0,
    hit_t: f64 = -99.0,                     // visual rotation/feather timing only
    feathers: Feather[16] = [Feather {}; 16],
    next_feather: i64 = 0,
}
var w = World {};

fn rebuild_tower() {
    for i in 3 {
        w.pieces[i] = Piece { 118.0, GROUND - 8.0 * (i + 1), 0, 0, 0 };
    }
    w.pieces[3] = Piece { 118.0, GROUND - 28.0, 0, 0, 1 };
    w.hit = false;
    w.hit_t = -99.0;
}

fn puff_feathers(x: f64, y: f64, count: i64) {
    for k in count {
        let kf = k as f64;
        let a = kf * 2.0 * PI / (count as f64) + 0.35 + sin(sim_time() * 11.0 + kf) * 0.4;
        let spd = 16.0 + (k % 3) as f64 * 9.0;
        let slot = w.next_feather % 16;
        w.feathers[slot] = Feather { x, y, cos(a) * spd, sin(a) * spd - 12.0, a, 0.95 };
        w.next_feather += 1;
    }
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
            puff_feathers(SLING_X, SLING_Y, 4);
        }
    } else {
        fly(w.ball);
        w.steps += 1;
        if w.steps % EVERY == 0 && w.trail_n < 32 {
            w.trail[w.trail_n * 2] = w.ball.x;
            w.trail[w.trail_n * 2 + 1] = w.ball.y;
            w.trail_n += 1;
        }
        // The tower: three crates and a raccoon on top.
        if !w.hit && w.ball.x > 113.0 && w.ball.x < 123.0 && w.ball.y > GROUND - 32.0 {
            w.hit = true;
            w.hit_t = sim_time();
            puff_feathers(w.ball.x, w.ball.y, 7);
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
            puff_feathers(w.ball.x, w.ball.y, 4);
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
    // Passive fluttering owl feathers
    for i in 16 {
        if w.feathers[i].life > 0 {
            w.feathers[i].vx *= 0.975;
            w.feathers[i].vy = w.feathers[i].vy * 0.96 + 22.0 * STEP;
            w.feathers[i].x += w.feathers[i].vx * STEP;
            w.feathers[i].y += w.feathers[i].vy * STEP;
            w.feathers[i].ang += 3.8 * STEP;
            w.feathers[i].life -= STEP;
        }
    }
}

// ---- drawing ----

// The garden stands upright: heights run up from the grass.
fn high(y: f64) -> f64 { GROUND - y }

fn garden(t: f64) {
    shape3(BLOCK, 80, 20, -4, 460, 220, 8, "#7ed05a", GRAIN);
    shape3(BLOCK, 80, 74, -4.4, 460, 30, 9, "#8edb66", GRAIN);
    for i in 7 { shape3(BALL, -30 + i * 38.0, -90, -8, 90, 50, 44 + 34 * scenic_seed(i), if i % 2 == 0 { "#58b356" } else { "#68c262" }); }
    // A cottage, a fence and trees at the back.
    lodge3(64, -14, 0, 2.4, "#ff6a4c");
    for i in 26 { shape3(ROUND, -26 + i * 8.6, 12, 5, 3, 1.4, 11, "#ffffff"); }
    shape3(BLOCK, 80, 11, 6.6, 240, 1, 1.6, "#ffffff");
    for i in 7 { pine3(-20 + i * 34.0 + 9 * scenic_seed(i), -26 - 10 * scenic_seed(i + 4), 0, 2.2 + scenic_seed(i + 8)); }
    for i in 30 {
        let x = -10 + 180 * scenic_seed(i + 20);
        let y = 64 + 24 * scenic_seed(i + 60);
        shape3(GEM, x, y, 1, 0.5, 0.5, 3, "#4fa648");
        shape3(ROCK, x, y, 2.6, 2.4, 2.4, 1.6, ["#ff7fb0", "#ffe05c", "#ffffff", "#a88cff"][i % 4]);
    }
    for i in 5 {
        let x = (scenic_seed(i + 90) * 240 + t * 3) % 240.0 - 40;
        for k in 3 { shape3(BALL, x + k * 10.0, -100, 88 + 16 * scenic_seed(i + 95), 18 - 4 * abs(k - 1.0), 10, 9, "#ffffff"); }
    }
}

fn owl(x: f64, z: f64, turn: f64, flap: f64) {
    push3(x, 52, z, 0, 0, turn, 1);
    shape3(BALL, 0, 0, 0, 8.4, 8, 8, "#8a5bd6");
    shape3(BALL, 0.6, 1.6, -1.2, 5.4, 5.4, 5, "#e0c8ff");
    for i in 2 {
        let y = i * 3.6 + 0.2;
        shape3(BALL, 2 - i * 2.8 + 1.4, 3.6, 1.3, 3.2, 1.6, 3.4, "#ffffff");
        shape3(BALL, 2.5 - i * 2.8 + 1.4, 4.3, 1.3, 1.5, 0.9, 1.8, "#2a1a40");
        shape3(CONE, 2.4 - i * 4.4, 0.6, 4.6, 2.2, 2, 3, "#8a5bd6", 0, 0, 0, 0.5 - i);
        shape3(BALL, -1.6, i * 7 - 3.6, 0.6, 5, 1.8, 3.4, "#7046bc", 0, 0, (i * 2 - 1.0) * flap);
    }
    shape3(CONE, 3.8, 3.4, -0.4, 1.8, 1.8, 2.6, "#ffb52e", 0, 0.7, 0, PI / 2 + 0.3);
    pop3();
}

fn raccoon(x: f64, z: f64, turn: f64, t: f64) {
    push3(x, 50, z, 0, 0, turn, 1);
    shape3(BALL, 0, 0, 0, 8, 7, 7.6, "#9aa3b5");
    shape3(BALL, 0, 1.4, -1.4, 5.4, 5, 4.4, "#dfe5ee");
    shape3(BALL, 0, 0, 6, 8.6, 7.4, 7, "#9aa3b5");
    shape3(BALL, 0, 2.6, 6.2, 7.6, 3.2, 3, "#3c4254");
    for i in 2 {
        shape3(BALL, i * 3.4 - 1.7, 4, 6.4, 1.7, 1, 1.9, "#ffffff");
        shape3(BALL, i * 3.4 - 1.9, 4.5, 6.4, 0.9, 0.6, 1.2, "#1a1c28");
        shape3(CONE, i * 5.4 - 2.7, 0, 9.6, 2.8, 2, 3, "#3c4254");
    }
    shape3(BALL, 0, 3.8, 4.8, 2.4, 2, 1.6, "#ffffff");
    shape3(BALL, 0, 4.8, 5.2, 1, 0.8, 0.8, "#1a1c28");
    for k in 4 { shape3(BALL, 4.6 + k * 1.5, -1, -1 + k * 1.3 + 0.5 * sin(t * 3), 3, 2.8, 2.8, if k % 2 == 0 { "#3c4254" } else { "#c2c9d6" }); }
    pop3();
}

fn crate(x: f64, z: f64, turn: f64, i: i64) {
    push3(x, 50, z, 0, 0, turn, 1);
    shape3(BLOCK, 0, 0, 0, 8.6, 9.4, 7.6, if i == 1 { "#9fe3ff" } else { "#d99a55" }, if i == 1 { METAL } else { GRAIN });
    for s in 2 {
        shape3(BLOCK, 0, 4.6, s * 6.2 - 3.1, 9, 0.8, 1.4, if i == 1 { "#e8faff" } else { "#a86c34" });
        shape3(BLOCK, s * 7.4 - 3.7, 4.6, 0, 1.4, 0.8, 7.8, if i == 1 { "#e8faff" } else { "#a86c34" });
    }
    pop3();
}

export "trajectory-preview" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let show = toggle("preview");
    let formula = toggle("formula");
    let count = number_control("dots", 14) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; rebuild_tower(); }
    for i in steps { step(tick(replay(w))); }

    scene3(time, 0.03, 0.14, 0.97, "#4fb4f5", "#dff5ff", 80, 50, 36, 440);
    garden(time);

    // The slingshot: a forked branch, with a band from each prong to the pouch.
    let pull = 8.0 + 14.0 * w.pow;
    let pouch_x = SLING_X - cos(w.ang) * pull;
    let pouch_z = high(SLING_Y) - sin(w.ang) * pull;
    let held = !w.flying && w.landed < 0;
    let fork = high(SLING_Y);
    rod3(SLING_X, 52, 0, SLING_X, 52, fork - 7, 2.1, "#9c6234", GRAIN);
    for s in 2 {
        let y = 46.5 + s * 11.0;
        rod3(SLING_X, 52, fork - 8, SLING_X, y, fork + 3, 1.6, "#b0743f", GRAIN);
        shape3(BALL, SLING_X, y, fork + 3.4, 3.8, 3.8, 3.8, "#ff6a4c");
        if held { rod3(SLING_X, y, fork + 2, pouch_x - 2, 52 + (s * 2 - 1) * 2.4, pouch_z, 0.8, "#5a2a3a"); }
    }
    if !held { rod3(SLING_X, 46.5, fork + 2, SLING_X, 57.5, fork + 2, 0.8, "#5a2a3a"); }

    if show {
        let s = w.pow * VMAX;
        var ghost = Ball { SLING_X, SLING_Y, s * cos(w.ang), -s * sin(w.ang) };
        for n in 1..count * EVERY + 1 {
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
                let r = 3.3 - 1.3 * n / (EVERY * count);
                shape3(ROCK, gx, 52, high(gy), r, r, r, if formula { "#ff3b52" } else { "#ffffff" }, if formula { 0.0 } else { NEON });
            }
        }
    }

    let tumble = if w.hit { clamp(sim_time() - w.hit_t, 0.0, 2.0) } else { 0.0 };
    for i in 4 {
        let p = w.pieces[i];
        // They spin while they fly and end flat on a side.
        let turn = ease_in_out(clamp(tumble / 0.9, 0.0, 1.0)) * PI / 2 * (i + 1);
        if p.kind == 1 { raccoon(p.x, high(p.y) + 0.4, if w.hit { turn } else { 0.05 * sin(time * 3) }, time); }
        else { crate(p.x, high(p.y) - 4, turn, i); }
    }
    for i in 16 {
        let f = w.feathers[i];
        if f.life > 0 {
            let s = min(1.0, f.life * 1.4);
            shape3(BALL, f.x, 54, high(f.y), 3.8 * s, 0.6, 1.8 * s, if i % 2 == 0 { "#8a5bd6" } else { "#e0c8ff" }, 0, 0, 0, f.ang);
        }
    }
    if held {
        shape3(BALL, pouch_x - 2.4, 52, pouch_z, 5, 7, 7, "#7a4326");
        owl(pouch_x, pouch_z, w.ang * 0.45, 0.1);
    } else {
        let turn = if w.flying { -clamp(atan2(w.ball.vy, w.ball.vx), -1.2, 1.2) } else { 0.0 };
        owl(w.ball.x, high(w.ball.y), turn, if w.flying { 0.7 * sin(time * 30) } else { 0.1 });
    }
    finish3();

    // Where the owl actually flew.
    for i in 0..w.trail_n {
        let x = w.trail[i * 2];
        let z = high(w.trail[i * 2 + 1]);
        ring_w(screen3(0, x, 52, z), screen3(1, x, 52, z), 2.1, "#1f63d8", 0.9);
    }

    round_rect(3, 3, 64, 9.4, 3, "rgba(28,44,96,0.90)");
    label("ANGLE", 7, 5.7, "#bfe0ff", 4);
    label_number(w.ang * 180 / PI, 0, 33, 5.2, "#ffd84a", 5, 2);
    label("PULL", 39, 5.7, "#bfe0ff", 4);
    label_number(w.pow * 100, 0, 62, 5.2, "#ffd84a", 5, 2);
    round_rect(87, 3, 70, 9.4, 3, if show && formula { "rgba(150,26,52,0.92)" } else { "rgba(28,44,96,0.90)" });
    label(if !show { "NO PREVIEW" } else if formula { "WRONG GRAVITY" } else { "SAME STEP AS THE FLIGHT" }, 122, 5.7, "#ffffff", 4, 1);
}
