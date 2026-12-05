namespace pickup_magnet_lesson;
import stage;
import kit;
import std;
import math;

// Gems drop around the player. Any gem that comes inside the magnet radius is hooked: from then
// on it flies at the player and speeds up every step, so nothing has to be stepped on exactly.

let LOOP = 22.85;       // the autopilot's path repeats after this long
let SPEED = 38.0;
let TOUCH = 3.6;        // how close a gem must be to count when there is no magnet
let LIFE = 5.0;         // seconds a gem waits on the ground
let EVERY = 0.25;        // seconds between drops
let SLOTS = 24;

struct Gem { x: f64 = 0, y: f64 = 0, life: f64 = 0, hooked: f64 = -1, vx: f64 = 0, vy: f64 = 0, spin: f64 = 0 }
struct World {
    x: f64 = 80, y: f64 = 50,
    gems: Gem[24] = [Gem {}; 24],
    next: i64 = 0, drop: f64 = 0.2, seed: i64 = 7,
    got: i64 = 0, lost: i64 = 0, pop: f64[3][8] = [[-9.0, 0.0, 0.0]; 8], pops: i64 = 0,
}
var w = World {};

// A small random number generator: the same seed always gives the same drops.
fn rnd() -> f64 {
    w.seed = (w.seed * 1103515245 + 12345) % 2147483648;
    return ((w.seed / 65536) % 32768) / 32768.0;
}

// A figure of eight across the field, close to the gems but never exactly on them.
fn replay() -> Input {
    let t = sim_time();
    return Input { x: 0.8 * cos(0.55 * t), y: 0.7 * cos(0.825 * t) };
}

fn step(ctrl: Pad, magnet: bool, radius: f64) {
    w.x = clamp(w.x + ctrl.x * SPEED * STEP, 6.0, 154.0);
    w.y = clamp(w.y + ctrl.y * SPEED * STEP, 6.0, 94.0);
    let t = sim_time();

    // Drop a gem somewhere around the player every so often.
    w.drop -= STEP;
    if w.drop <= 0 {
        w.drop += EVERY;
        let a = rnd() * 2 * PI;
        let d = 14 + rnd() * 52;
        let g = Gem {
            x: clamp(w.x + d * cos(a), 8.0, 152.0), y: clamp(w.y + 0.8 * d * sin(a), 8.0, 92.0),
            life: LIFE, spin: rnd() * 6,
        };
        if w.gems[w.next].life > 0 && w.gems[w.next].hooked < 0 { w.lost += 1; }
        w.gems[w.next] = g;
        w.next = (w.next + 1) % SLOTS;
    }

    for &g in w.gems {
        if g.life <= 0 { continue; }
        let d = hypot(w.x - g.x, w.y - g.y);
        if d < TOUCH {
            g.life = 0;
            w.got += 1;
            w.pop[w.pops % 8] = [t, g.x, g.y];
            w.pops += 1;
            continue;
        }
        // The trick: inside the radius a gem is hooked, and a hooked gem speeds up every step.
        if magnet && g.hooked < 0 && d < radius { g.hooked = 0; }
        if g.hooked >= 0 {
            g.hooked += STEP;
            let speed = 20 + 330 * g.hooked * g.hooked;
            g.x += (w.x - g.x) / d * min(speed * STEP, d);
            g.y += (w.y - g.y) / d * min(speed * STEP, d);
        } else {
            g.life -= STEP;
            if g.life <= 0 { w.lost += 1; }
        }
    }
}

fn gem(x: f64, y: f64, size: f64, hot: bool, spin: f64) {
    let s = size + 0.35 * sin(spin);
    ell(x, y + 1.2, size, size * 0.5, "rgba(0,0,0,0.3)");
    quad(x, y - s, x + s * 0.8, y, x, y + s, x - s * 0.8, y, if hot { "#c9fff2" } else { "#3ed8b0" });
    quad(x, y - s, x + s * 0.8, y, x, y, x - s * 0.8, y, if hot { WHITE } else { "#8ae2cf" });
}

export "pickup-magnet" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let magnet = toggle("magnet");
    let radius = number_control("radius", 24);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()), magnet, radius);
    }

    artwork("clearing");
    let t = sim_time();
    // The magnet's reach.
    if magnet {
        ell(w.x, w.y, radius, radius * 0.8, "rgba(138,226,207,0.09)");
        ring(w.x, w.y, radius, MINT, 2, 2);
    }
    for g in w.gems {
        if g.life <= 0 { continue; }
        let hot = g.hooked >= 0;
        if hot {
            // A streak behind a hooked gem shows how fast it is going.
            let d = hypot(w.x - g.x, w.y - g.y);
            let back = min(2.0 + 40 * g.hooked * g.hooked, 14.0);
            if d > 1 { line(g.x, g.y, g.x - (w.x - g.x) / d * back, g.y - (w.y - g.y) / d * back, "rgba(201,255,242,0.7)"); }
        }
        let fade = if hot { 1.0 } else { clamp(g.life / 1.2, 0.0, 1.0) };
        opacity(fade);
        gem(g.x, g.y, 3.2, hot, g.spin + 6 * t);
        opacity(1);
    }
    for p in w.pop {
        let age = t - p[0];
        if age < 0 || age > 0.3 { continue; }
        opacity(1 - age / 0.3);
        ring(p[1], p[2], 2 + 9 * age / 0.3, WHITE);
        opacity(1);
    }
    // The player.
    ell(w.x + 0.8, w.y + 0.8, 5, 5, "rgba(0,0,0,0.35)");
    ell(w.x, w.y, 4.8, 4.8, SKY);
    ell(w.x, w.y, 3.2, 3.2, "#9ec4ff");

    // What was picked up, and what was left to fade.
    rect(3, 3, 52, 12, "rgba(14,15,38,0.88)");
    gem(9, 9, 2.8, false, 0);
    label("COLLECTED", 14, 5.5, "#c4c9ee", 4);
    label_number(w.got, 0, 53, 5, MINT, 5.5, 2);
    rect(105, 3, 52, 12, "rgba(14,15,38,0.88)");
    label("LEFT BEHIND", 108, 5.5, "#c4c9ee", 4);
    label_number(w.lost, 0, 155, 5, RED, 5.5, 2);
}
