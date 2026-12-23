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
let EVERY = 0.25;       // seconds between drops
let SLOTS = 24;

struct Gem { x: f64 = 0, y: f64 = 0, life: f64 = 0, hooked: f64 = -1, vx: f64 = 0, vy: f64 = 0, spin: f64 = 0 }
struct World {
    x: f64 = 80, y: f64 = 50, heading: f64 = 0.7, stride: f64 = 0,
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
    let pace = hypot(ctrl.x, ctrl.y);
    if pace > 0.08 {
        w.heading += clamp(angle_delta(w.heading, atan2(ctrl.y, ctrl.x)), -9 * STEP, 9 * STEP);
        w.stride += min(pace, 1.4) * SPEED * STEP;
    }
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

// An old graveyard at night, lit by pumpkins.
fn graveyard(time: f64) {
    shape3(BLOCK, 80, 50, -4, 420, 330, 6, "#4d7a58", GRAIN);
    for i in 60 {
        let x = scenic_seed(i) * 170 - 5;
        let y = scenic_seed(i + 90) * 108 - 4;
        shape3(ROCK, x, y, -1.2, 12, 8, 1.1, if i % 2 == 0 { "#5a8d60" } else { "#46714f" }, GRAIN, i);
        for k in 2 { shape3(CONE, x + k * 1.4, y + 2, 0.4, 0.9, 0.9, 3 + scenic_seed(i + k), "#79b074", 0, 0, 0.2, 0.3 * k - 0.2 + 0.1 * sin(time * 2 + i)); }
    }
    // A cobbled path winds through.
    for i in 40 {
        let u = i / 40.0;
        let y = 52 + 14 * sin(u * 7) + 5 * scenic_seed(i + 7);
        shape3(ROCK, u * 172 - 6, y, -0.9, 7, 5.4, 1.6, "#8f97a8", GRAIN, i * 1.3);
    }
    let graves = [[20.0, 20.0], [38.0, 14.0], [60.0, 22.0], [104.0, 16.0], [126.0, 24.0], [146.0, 14.0], [14.0, 74.0], [40.0, 84.0], [118.0, 80.0], [144.0, 72.0]];
    for i in 10 {
        let x = graves[i][0];
        let y = graves[i][1];
        push3(x, y, 0, 0.12 * sin(i * 3.0), 0.1, 0.12 * sin(i * 2.0));
        shape3(BLOCK, 0, 5, -0.4, 8, 10, 1.4, "#6b5a4c", GRAIN);
        if i % 3 == 1 {
            shape3(BLOCK, 0, 0, 5, 2, 1.8, 11, "#a9b2c4", GRAIN);
            shape3(BLOCK, 0, 0, 7.4, 7, 1.8, 2, "#a9b2c4", GRAIN);
        } else {
            shape3(BLOCK, 0, 0, 3.6, 7.4, 2.4, 7, "#a9b2c4", GRAIN);
            shape3(DRUM, 0, 0, 7, 7.4, 7.4, 2.4, "#a9b2c4", GRAIN, 0, PI / 2);
            shape3(BLOCK, 0, 1.3, 5.6, 4, 0.3, 0.6, "#6c768c");
            shape3(BLOCK, 0, 1.3, 4, 3, 0.3, 0.6, "#6c768c");
        }
        pop3();
    }
    for i in 9 { pine3(4 + i * 19.0, -8 - 5 * scenic_seed(i), 0, 1.5 + 0.5 * scenic_seed(i + 5)); }
    for s in 2 {
        // Bare trees at the sides.
        let x = 6 + s * 148.0;
        rod3(x, 40, 0, x + 1, 39, 17, 1.3, "#5b4a50");
        for k in 5 {
            let a = k * 1.3 + s;
            rod3(x + 0.6, 39.4, 8 + k * 2.0, x + 7 * cos(a), 39.4 + 7 * sin(a), 14 + k * 1.6, 0.6, "#5b4a50");
        }
    }
    let lamps = [[30.0, 40.0], [130.0, 46.0], [78.0, 88.0]];
    for i in 3 {
        let x = lamps[i][0];
        let y = lamps[i][1];
        for k in 5 { shape3(BALL, x + 1.6 * cos(k * 1.257), y + 1.6 * sin(k * 1.257), 2.6, 4, 4, 5, "#f08030"); }
        rod3(x, y, 4.4, x + 0.6, y, 6.6, 0.5, "#4c7a3c");
        for k in 2 { shape3(CONE, x - 1.4 + k * 2.8, y + 3.4, 3.4, 1.4, 0.8, 1.4, "#ffe45c", NEON); }
        shape3(BLOCK, x, y + 3.6, 1.7, 3.2, 0.5, 0.7, "#ffe45c", NEON);
        torch3(x, y + 4, 10, 0, 2 * PI, 38 + sin(time * 9 + i * 2), "#ff9a3c", 0.9);
    }
}

fn gem_colour(g: Gem) -> const u8[:] {
    let k = (floor(g.spin * 10.0) as i64) % 7;
    return if k == 0 { "#ffc93c" } else if k <= 2 { "#4df09a" } else { "#45dcff" };
}

fn hunter(t: f64) {
    push3(w.x, w.y, 0, w.heading, 0, 0, 1.15);
    scout3(w.stride * 0.5, "#8f2f4c", "#3c3560", false);
    // A wide hat, and a cape that lifts as the hunter runs.
    shape3(DRUM, 0, 0, 14, 13, 13, 0.8, "#2c2748");
    shape3(CONE, 0, 0, 18, 8, 8, 8, "#3a3360");
    shape3(DRUM, 0, 0, 15, 7.6, 7.6, 1.4, "#e2465c");
    for k in 3 { shape3(BLOCK, -4.6 - k * 1.4, 0, 7 - k * 1.5 + 0.5 * sin(t * 9 + k), 2.2, 6 + k, 3, "#c23350", 0, 0, 0, 0.6); }
    pop3();
}

export "pickup-magnet" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let magnet = toggle("magnet");
    let radius = number_control("radius", 24);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(replay()), magnet, radius); }

    let t = sim_time();
    scene3(t, 0, 1.0, 0.95, "#141a3c", "#24305c", 80, 46, 0, 420);
    night3(0.64);
    graveyard(t);
    // The magnet's reach is the pool of light around the hunter.
    if magnet && radius > 0.5 {
        torch3(w.x, w.y, 16, 0, PI, radius, "#4dfbe0", 0.7);
        hoop3(w.x, w.y, 0.8, radius, 0.4, "#8dfff0", NEON);
        for k in 3 {
            let u = 1 - (t * 0.9 + k / 3.0) % 1.0;
            hoop3(w.x, w.y, 0.8, max(1.0, radius * u), 0.2 * (1 - u) + 0.04, "#4dfbe0", NEON);
        }
    }
    for g in w.gems {
        if g.life <= 0 { continue; }
        let hot = g.hooked >= 0;
        let c = gem_colour(g);
        let size = if hot { 1.0 } else { clamp(g.life / 1.2, 0.0, 1.0) };
        // A hooked gem lifts off the ground as it speeds up.
        let z = 6 + sin(t * 3 + g.spin) + (if hot { min(4.0, 10 * g.hooked) } else { 0.0 });
        shape3(GEM, g.x, g.y, z, 7 * size, 7 * size, 10 * size, c, METAL, t * 2 + g.spin);
        shape3(GEM, g.x, g.y, z, 4.4 * size, 4.4 * size, 7.4 * size, if hot { "#ffffff" } else { c }, NEON, t * 2 + g.spin);
        if hot {
            let d = max(1.0, hypot(w.x - g.x, w.y - g.y));
            let back = min(3 + 60 * g.hooked * g.hooked, 20.0);
            rod3(g.x, g.y, z, g.x - (w.x - g.x) / d * back, g.y - (w.y - g.y) / d * back, z - 1, 0.7, c, NEON);
        }
    }
    for p in w.pop {
        let age = t - p[0];
        if age < 0 || age > 0.35 { continue; }
        let u = age / 0.35;
        for k in 6 {
            let a = k * PI / 3 + p[1];
            shape3(GEM, w.x + cos(a) * 11 * u, w.y + sin(a) * 11 * u, 9 + 8 * u, 2.4 * (1 - u), 2.4 * (1 - u), 2.4 * (1 - u), "#d8fff6", NEON);
        }
    }
    hunter(t);
    finish3();

    for i in 2 {
        let x = 3 + i * 98.0;
        round_rect(x, 3, 56, 10, 2.4, "rgba(12,14,38,0.90)");
        label(if i == 0 { "COLLECTED" } else { "LEFT BEHIND" }, x + 4, 5.8, "#c9d2f4", 4.2);
        label_number(if i == 0 { w.got } else { w.lost }, 0, x + 52, 5, if i == 0 { "#7df7dc" } else { "#ff8d98" }, 5.8, 2);
    }
}
