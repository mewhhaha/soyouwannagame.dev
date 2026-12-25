namespace posture_health_lesson;
import stage;
import kit;
import wayfarer;
import std;
import math;

// The body is the health bar. One number, health, moves a few parts of the walk: how fast it is,
// how far the chest tips, where one hand goes and how long the right foot dares to stay down.

let LOOP = 17.0;
let SIZE = 2.35;
let PACE = 30.0;

struct World {
    health: f64 = 100,
    shown: f64 = 100,        // the body follows a little later than the number
    x: f64 = 0, phase: f64 = 0, breath: f64 = 0,
    struck: f64 = -9,        // when the last arrow landed
    drank: f64 = -9,
}
var w = World {};

// Nobody playing: three arrows, a long limp, then a potion.
fn replay() -> Input {
    let t = sim_time();
    let hit = (t > 1.6 && t < 1.7) || (t > 4.6 && t < 4.7) || (t > 7.4 && t < 7.5);
    return Input { x: 0, y: 0, jump: t > 12.6 && t < 12.7, action: hit };
}

// How hurt the body looks, in two parts. First a hand goes to the side, then the leg gives way.
fn sore(start: f64) -> f64 { return smoothly(0, 1, (start - w.shown) / max(start * 0.45, 1)); }
fn lame(start: f64) -> f64 { return smoothly(0, 1, (start * 0.62 - w.shown) / max(start * 0.4, 1)); }

fn step(ctrl: Pad, body: bool, start: f64) {
    let now = sim_time();
    if ctrl.action_pressed && now - w.struck > 0.5 {
        w.struck = now;
        w.health = max(8.0, w.health - 30);
    }
    if ctrl.jump_pressed && now - w.drank > 1.6 { w.drank = now; }
    // The potion works half way through the drink.
    if now - w.drank > 0.8 && now - w.drank < 0.82 { w.health = 100; }
    w.shown = settle(w.shown, w.health, 5, STEP);
    let slow = if body { 1 - 0.18 * sore(start) - 0.42 * lame(start) } else { 1.0 };
    let since = now - w.struck;
    let stagger = if since < 0.5 { 0.35 + since * 1.3 } else { 1.0 };
    let v = PACE * slow * stagger;
    w.x += v * STEP;
    w.phase += v * STEP / (STEP_LEN * SIZE);
    w.breath += STEP * (2.2 + (if body { 3.5 * lame(start) } else { 0.0 }));
}

// ---- the castle road, which repeats every few steps ----

fn lantern(x: f64, y: f64, z: f64, t: f64) {
    rod3(x, y - 4, z + 6, x, y, z + 6, 0.5, "#3b2f4a", METAL);
    rod3(x, y, z + 6, x, y, z + 3, 0.25, "#3b2f4a");
    shape3(HEX, x, y, z, 4, 4, 5.4, "#3b2f4a", METAL);
    shape3(HEX, x, y, z, 3.3, 4.3, 4, if sin(t * 7 + x) > -0.8 { "#ffc45e" } else { "#ffb04a" }, NEON);
    shape3(CONE, x, y, z + 3.8, 5, 5, 2.6, "#53406a", METAL);
}

fn road(t: f64) {
    let shift = w.x;
    // Paving, in rows that are offset like bricks.
    let first = floor((shift - 110) / 17) as i64;
    for i in 16 {
        for j in 5 {
            let k = first + i;
            let x = k * 17.0 + (if j % 2 == 0 { 0.0 } else { 8.5 }) - shift + 80;
            let shade = scenic_seed((k * 7 + j * 3) as f64);
            shape3(ROUND, x, 22 + j * 13.0, -2 + shade * 0.5, 16.4, 12.4, 4, if shade < 0.35 { "#b79ab8" } else if shade < 0.7 { "#c7a9b8" } else { "#a78db0" }, GRAIN);
            if shade > 0.86 { shape3(ROCK, x + 7, 28 + j * 13.0, 0.4, 3, 2, 2, "#7fae5a", GRAIN); }
        }
    }
    shape3(BLOCK, 80, 60, -4.4, 330, 110, 4, "#6d5a80");
    // The wall, with an arch, a banner and a buttress in every span.
    let span = 58.0;
    let start = floor((shift - 120) / span) as i64;
    shape3(BLOCK, 80, 0, 32, 330, 12, 72, "#8f7aa8", GRAIN);
    shape3(BLOCK, 80, 7, 3, 330, 4, 7, "#7a6796", GRAIN);
    for i in 6 {
        let k = start + i;
        let x = k * span - shift + 80;
        shape3(ROUND, x, 9, 24, 9, 10, 52, "#a68fbc", GRAIN);
        shape3(ROUND, x, 10, 50, 12, 13, 4, "#c7b0d2", GRAIN);
        shape3(ROUND, x, 11, 2, 12, 13, 6, "#8f7aa8", GRAIN);
        lantern(x, 20, 34, t);
        let m = x + span / 2;
        for b in 14 {
            let u = scenic_seed((k * 31 + b) as f64);
            shape3(ROUND, m - 20 + 40 * u, 6.4, 6 + b * 4.4, 9, 1.6, 3.8, if b % 3 == 0 { "#a28bba" } else { "#83709e" }, GRAIN);
        }
        if k % 2 == 0 {
            // A dark archway with a view of the evening behind it.
            shape3(BLOCK, m, 6.6, 17, 24, 1.6, 34, "#e08a6c", NEON);
            shape3(DRUM, m, 6.6, 34, 24, 24, 1.6, "#e08a6c", NEON, 0, PI / 2);
            shape3(PEAK, m - 4, 7.6, 11, 26, 0.6, 24, "#a8587c", NEON);
            shape3(PEAK, m + 7, 7.9, 7, 22, 0.6, 17, "#70407a", NEON);
            for q in 9 {
                let a = q * PI / 8;
                shape3(ROUND, m + 14 * cos(a), 8, 34 + 14 * sin(a), 5.2, 4, 4.6, "#d3bddb", GRAIN, 0, 0, -a);
            }
            for s in 2 { for q in 5 { shape3(ROUND, m + (s * 2 - 1.0) * 14, 8, 3 + q * 6.4, 5, 4, 6, "#d3bddb", GRAIN); } }
        } else {
            let sway = sin(t * 1.4 + k) * 0.05;
            push3(m, 9, 52, 0, 0, sway);
            shape3(BLOCK, 0, 0, -14, 15, 0.8, 28, "#d6405e");
            shape3(BLOCK, 0, 0.5, -14, 11, 0.6, 26, "#ef5f6c");
            shape3(WEDGE, 0, 0, -29, 15, 0.8, 6, "#d6405e");
            shape3(GEM, 0, 1, -13, 8, 1.4, 11, "#ffd86a", METAL);
            rod3(-9, 0, 0.6, 9, 0, 0.6, 0.8, "#ffd86a", METAL);
            pop3();
        }
        // Barrels and crates against the wall.
        if k % 2 != 0 {
            for q in 2 {
                shape3(DRUM, m + 12 + q * 8, 17 + q * 2, 5, 8, 8, 10, "#b5713f", GRAIN);
                for h in 2 { shape3(DRUM, m + 12 + q * 8, 17 + q * 2, 2.6 + h * 5, 8.4, 8.4, 1, "#4d4360", METAL); }
            }
        }
        // Grass at the near edge of the road, which slides past fastest.
        for q in 9 {
            let u = scenic_seed((k * 13 + q) as f64);
            shape3(CONE, x + q * 6.4 + 4 * u, 86 + 6 * u, 1.5, 1.6, 1.6, 6 + 5 * u, if q % 2 == 0 { "#5f9a58" } else { "#7fb65e" }, GRAIN, 0, 0, 0.2 * sin(t * 2 + q));
        }
    }
}

export "posture-health" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let body = toggle("body");
    let bar = toggle("bar");
    let start = number_control("start", 70);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(replay()), body, start); }
    let now = sim_time();

    front3(time, -0.16, 0.24, 1.42, "#51508f", "#ffb489", 82, 50, 23, 330);
    road(time);

    let a = if body { sore(start) } else { 0.0 };
    let b = if body { lame(start) } else { 0.0 };
    let since = now - w.struck;
    let jolt = if since >= 0 && since < 0.5 { sin(PI * since / 0.5) } else { 0.0 };
    let sip = now - w.drank;
    let drink = if sip >= 0 && sip < 1.4 { smoothly(0, 0.3, sip) * (1 - smoothly(1.05, 1.4, sip)) } else { 0.0 };
    let gasp = sin(w.breath * 2);
    var p = Pose {};
    p.phase = w.phase;
    p.stride = 1 - 0.3 * jolt;
    p.limp = b;
    p.lean = 0.05 + 0.13 * a + 0.24 * b - 0.4 * jolt + b * 0.05 * gasp - 0.25 * drink;
    p.side = 0.1 * a + 0.06 * b * sin(w.phase * 2 * PI);
    p.sink = 0.25 * a + 0.5 * b + 0.3 * jolt;
    p.nod = 0.1 * a + 0.34 * b - 0.45 * drink - 0.3 * jolt;
    // The right hand presses the wound. The left one drinks.
    p.right = a;
    p.rx = 2.1; p.ry = 1.5; p.rz = 1.9 + 0.12 * gasp;
    p.left = drink;
    p.lx = 3.6; p.ly = -0.9; p.lz = 7.4;
    p.blink = max(max(jolt, drink), max(0.55 * b, if (time % 3.1) < 0.12 { 1.0 } else { 0.0 }));
    push3(80, 52, 0, 0.42, 0, 0, SIZE);
    traveller3(p, "#2f9e9a", "#ffc53d", "#7a3b2a");
    if a > 0.3 {
        // A bandage round the chest shows up with the wound.
        push3(0, 0, 6.1 - p.sink, 0, p.side, p.lean);
        shape3(ROUND, 0, 0, 2.7, 3.95, 4.85, 1.3 * a, "#fff1e0");
        shape3(BALL, 1.9, 1.1, 2.7, 0.7, 1.4, 1.2 * a, "#e0465a");
        pop3();
    }
    if drink > 0.05 {
        push3(4.2 * drink + 1, -1.1, 13.9 - 3 * (1 - drink), 0, 0, -0.9 * drink);
        shape3(BALL, 0, 0, 0, 2.2, 2.2, 2.4, "#ff4f74", NEON);
        shape3(DRUM, 0, 0, 1.6, 0.9, 0.9, 1.4, "#ffe9f0", METAL);
        pop3();
    }
    pop3();

    // An arrow comes in from the right, and bits of cloth fly off.
    if since >= 0 && since < 0.45 {
        for k in 12 {
            let v = 14 + 20 * scenic_seed(k);
            let d = k * 2.4;
            shape3(GEM, 84 + v * cos(d) * since * 2, 56, 26 + v * sin(d) * since * 2 - 40 * since * since, 1.7, 1.7, 1.7 * (1 - since), if k % 2 == 0 { "#fff3d0" } else { "#ff6a5a" }, NEON);
        }
        front_light(86, 66, 28, 46 * (1 - since * 2));
        let f = min(1.0, since * 9);
        push3(118 - 32 * f + since * 40, 58, 27 - since * 34, 0, 0, since * 7);
        rod3(-7, 0, 0, 7, 0, 0, 0.5, "#8a5a34");
        shape3(CONE, -8, 0, 0, 2, 2, 3, "#dfe6f5", METAL, 0, 0, -PI / 2);
        shape3(BLOCK, 6, 0, 0, 4, 0.4, 2.6, "#ff6a5a");
        pop3();
    }
    if sip > 0.75 && sip < 2.2 {
        let u = (sip - 0.75) / 1.45;
        for k in 16 {
            let d = k * 0.4 + sip * 2;
            shape3(GEM, 80 + 12 * cos(d), 52 + 12 * sin(d), 4 + 40 * u + 5 * sin(k * 2.1), 1.6 * (1 - u), 1.6 * (1 - u), 2.4 * (1 - u), if k % 2 == 0 { "#9dffb8" } else { "#fff6b0" }, NEON);
        }
    }
    finish_front3();

    if bar {
        round_rect(5, 5, 54, 7, 2.6, "rgba(28,20,52,0.85)");
        round_rect(6.6, 6.6, 50.8, 3.8, 1.6, "#4a3d6c");
        let colour = if w.shown > 60 { "#7be08a" } else if w.shown > 30 { "#ffc84a" } else { "#ff5d6c" };
        round_rect(6.6, 6.6, max(2.0, 50.8 * w.shown / 100), 3.8, 1.6, colour);
    }
}
