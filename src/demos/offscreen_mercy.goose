namespace offscreen_mercy_lesson;
import stage;
import kit;
import std;
import math;

// Six spitters circle the player and take turns to shoot. The bright rectangle is the camera.
// With mercy on, a spitter outside it charges its next shot slowly, so the player is rarely
// shot by something they cannot see.

let LOOP = 13.96;       // two laps of the autopilot's circle
let HALF_W = 40.0;      // half the camera rectangle
let HALF_H = 24.0;
let SPEED = 34.0;
let RELOAD = 1.7;       // seconds of charge before a spitter fires
let SHOT_SPEED = 42.0;
let FOES = 6;

// Each spitter has a seat on a slow circle around the player: starting angle, spin, distance.
let PHASE = [0.0, 1.05, 2.1, 3.15, 4.2, 5.25];
let SPIN = [0.5, -0.4, 0.35, -0.55, 0.45, -0.3];
let DIST = [34.0, 52.0, 38.0, 56.0, 32.0, 46.0];

struct Foe { x: f64 = 80, y: f64 = 50, charge: f64 = 0, flash: f64 = 0 }
// `unseen` remembers whether the shot was fired from outside the camera.
struct Shot { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, life: f64 = 0, unseen: bool = false }
struct World {
    x: f64 = 80, y: f64 = 50,
    foes: Foe[6] = [Foe {}; 6],
    shots: Shot[24] = [Shot {}; 24],
    next: i64 = 0,
    seen_hits: i64 = 0, unseen_hits: i64 = 0, hurt: f64 = 0,
}
var w = World {};

fn fresh() -> World {
    var f = World { x: 96, y: 50, .. };
    for &e, i in f.foes {
        e.charge = i * 0.3;
        e.x = 80 + DIST[i] * cos(PHASE[i]);
        e.y = 50 + 0.7 * DIST[i] * sin(PHASE[i]);
    }
    return f;
}

// The camera follows the player but cannot leave the level.
fn camera() -> f64, f64 {
    return clamp(w.x, HALF_W, 160.0 - HALF_W), clamp(w.y, HALF_H, 100.0 - HALF_H);
}

fn on_screen(x: f64, y: f64) -> bool {
    let cx, cy = camera();
    return abs(x - cx) < HALF_W && abs(y - cy) < HALF_H;
}

// Two laps round a circle, then start over.
fn replay() -> Input {
    let a = 0.9 * sim_time();
    return Input { x: -0.42 * sin(a), y: 0.42 * cos(a) };
}

fn step(ctrl: Pad, mercy: bool, rate: f64) {
    w.x = clamp(w.x + ctrl.x * SPEED * STEP, 8.0, 152.0);
    w.y = clamp(w.y + ctrl.y * SPEED * STEP, 8.0, 92.0);
    w.hurt = max(0.0, w.hurt - STEP);
    let t = sim_time();
    for &e, i in w.foes {
        // Glide toward the seat, so the ring around the player keeps turning.
        let a = PHASE[i] + SPIN[i] * t;
        let sx = clamp(w.x + DIST[i] * cos(a), 6.0, 154.0);
        let sy = clamp(w.y + 0.7 * DIST[i] * sin(a), 6.0, 94.0);
        let d = hypot(sx - e.x, sy - e.y);
        if d > 0.01 {
            let m = min(d, 42 * STEP);
            e.x += (sx - e.x) / d * m;
            e.y += (sy - e.y) / d * m;
        }
        e.flash = max(0.0, e.flash - STEP);
        // The trick: a spitter out of sight charges at a fraction of the normal rate.
        let hidden = !on_screen(e.x, e.y);
        e.charge += STEP * (if hidden && mercy { rate } else { 1.0 });
        if e.charge >= RELOAD {
            e.charge = 0;
            e.flash = 0.3;
            let dx = w.x - e.x;
            let dy = w.y - e.y;
            let len = hypot(dx, dy);
            w.shots[w.next] = Shot {
                x: e.x, y: e.y, vx: dx / len * SHOT_SPEED, vy: dy / len * SHOT_SPEED,
                life: 2.4, unseen: hidden,
            };
            w.next = (w.next + 1) % 24;
        }
    }
    for &s in w.shots {
        if s.life <= 0 { continue; }
        s.x += s.vx * STEP;
        s.y += s.vy * STEP;
        s.life -= STEP;
        if hypot(s.x - w.x, s.y - w.y) < 5.5 {
            s.life = 0;
            w.hurt = 0.35;
            if s.unseen { w.unseen_hits += 1; } else { w.seen_hits += 1; }
        }
    }
}

fn spitter(x: f64, y: f64, angle: f64, glow: f64) {
    ell(x + 0.8, y + 0.8, 4.6, 4.6, "rgba(0,0,0,0.35)");
    ell(x, y, 4.4, 4.4, "#7b4fd0");
    ell(x, y, 3.0, 3.0, "#a77dff");
    ell(x + 2.2 * cos(angle), y + 2.2 * sin(angle), 1.5, 1.5, if glow > 0 { WHITE } else { INK });
}

export "offscreen-mercy" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let mercy = toggle("mercy");
    let rate = number_control("rate", 0.05);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = fresh(); }
    for i in steps {
        step(tick(replay()), mercy, rate);
    }

    artwork("slate");
    let cx, cy = camera();
    // Shots and spitters, with the charge of each spitter drawn under it.
    for s in w.shots {
        if s.life <= 0 { continue; }
        ell(s.x, s.y, 2.0, 2.0, if s.unseen { RED } else { GOLD });
        ell(s.x, s.y, 0.9, 0.9, WHITE);
    }
    for e in w.foes {
        let hidden = !on_screen(e.x, e.y);
        let slow = hidden && mercy;
        let a = atan2(w.y - e.y, w.x - e.x);
        if e.flash > 0 { ring(e.x, e.y, 6 + 10 * (0.3 - e.flash), WHITE); }
        spitter(e.x, e.y, a, e.flash);
        rect(e.x - 5, e.y + 6, 10, 1.6, "rgba(14,15,38,0.8)");
        rect(e.x - 5, e.y + 6, 10 * min(e.charge / RELOAD, 1.0), 1.6, if slow { MINT } else { GOLD });
    }
    // The player.
    ell(w.x + 0.8, w.y + 0.8, 5, 5, "rgba(0,0,0,0.35)");
    ell(w.x, w.y, 4.8, 4.8, if w.hurt > 0 { RED } else { SKY });
    ell(w.x, w.y, 3.2, 3.2, if w.hurt > 0 { "#ffb3bd" } else { "#9ec4ff" });
    if w.hurt > 0 { ring(w.x, w.y, 6 + 14 * (0.35 - w.hurt), RED); }

    // Everything outside the camera is what the player cannot see.
    let dim = "rgba(5,6,20,0.62)";
    rect(0, 0, 160, cy - HALF_H, dim);
    rect(0, cy + HALF_H, 160, 100 - cy - HALF_H, dim);
    rect(0, cy - HALF_H, cx - HALF_W, 2 * HALF_H, dim);
    rect(cx + HALF_W, cy - HALF_H, 160 - cx - HALF_W, 2 * HALF_H, dim);
    box(cx - HALF_W, cy - HALF_H, 2 * HALF_W, 2 * HALF_H, WHITE);
    label("CAMERA", cx - HALF_W + 2, cy - HALF_H + 2, WHITE, 3.5);

    // Hits taken, split by whether the shooter was on screen when it fired.
    rect(3, 85, 76, 12, "rgba(14,15,38,0.88)");
    ell(8, 91, 2, 2, GOLD);
    label("HITS SEEN", 12, 88.5, "#c4c9ee", 4);
    label_number(w.seen_hits, 0, 76, 88, GOLD, 5.5, 2);
    rect(81, 85, 76, 12, "rgba(14,15,38,0.88)");
    ell(86, 91, 2, 2, RED);
    label("HITS FROM OFF SCREEN", 90, 88.5, "#c4c9ee", 4);
    label_number(w.unseen_hits, 0, 154, 88, RED, 5.5, 2);
}
