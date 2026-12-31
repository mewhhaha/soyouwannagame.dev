namespace brownout_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// The whole power net is one fraction: what is made, over what is wanted. Every machine runs at
// that fraction of its speed, so a shortage makes the factory slow and never switches it off.

let LOOP = 26.0;
let EACH = 30.0;         // what one engine can make
let NEED = 10.0;         // what one machine wants

struct World { presses: i64 = 4, engines: i64 = 2, share: f64 = 1, coal: f64 = 1, turn: f64[12] = [0.0; 12], made: f64 = 0, cold: f64 = 0, added: f64 = -9, boiler: f64 = -9 }
var w = World {};

fn step(ctrl: Pad, shares: bool, spiral: bool) {
    if ctrl.action_pressed && w.presses < 12 { w.presses += 1; w.added = sim_time(); }
    if ctrl.jump_pressed && w.engines < 4 { w.engines += 1; w.boiler = sim_time(); }
    // The arms that feed coal to the engines need power too. Less power, less coal, less power.
    if spiral { w.coal = clamp(w.coal + (min(w.share * 1.12, 1.0) - w.coal) * 0.9 * STEP, 0.02, 1); } else { w.coal = min(w.coal + STEP, 1); }
    let make = w.engines * EACH * w.coal;
    let want = w.presses * NEED;
    var to = min(make / want, 1.0);
    if !shares {
        // All or nothing: a fuse that blows and is tried again.
        w.cold = max(w.cold - STEP, 0.0);
        if to < 1 && w.cold <= 0 { w.cold = 3; }
        if w.cold > 0.6 { to = 0; } else if w.cold > 0 { to = 1; }
    }
    w.share += (to - w.share) * 6 * STEP;
    for i in w.presses {
        w.turn[i] += w.share * STEP * 1.1;
        if w.turn[i] >= 1 { w.turn[i] -= 1; w.made += 1; }
    }
}

fn pilot(t: f64) -> Input {
    // Add machines past the limit, look at the damage, then add engines.
    for a in [4.0, 5.0, 8.0, 9.0, 10.0, 11.0, 12.0] { if t >= a && t < a + 0.1 { return Input { action: true }; } }
    for a in [18.0, 20.5] { if t >= a && t < a + 0.1 { return Input { jump: true }; } }
    return Input {};
}

fn spot(i: i64) -> f64, f64 { return 58 + (i % 4) * 26.0, 32 + (i / 4) * 24.0; }

fn press(x: f64, y: f64, turn: f64, share: f64, drop: f64) {
    let lit = share;
    let down = if turn < 0.2 { turn / 0.2 } else if turn < 0.35 { 1.0 } else { max(0.0, 1 - (turn - 0.35) / 0.35) };
    push3(x, y, 1 + drop);
    shape3(BLOCK, 0, 0, 1.6, 16, 11, 3.2, "#59627c", METAL);
    shape3(BLOCK, 0, 0, 3.6, 12, 8, 1, "#39405e");
    for s in 2 { shape3(BLOCK, s * 13 - 6.5, -1, 9, 2.4, 6, 13, "#e8a13c"); shape3(CUBE, s * 13 - 6.5, 2.2, 6, 2.6, 0.4, 2, "#2b2f4e"); }
    shape3(BLOCK, 0, -1, 16, 16, 7, 3.6, "#ffb93f");
    rod3(0, 0, 15, 0, 0, 10 - 4.4 * down, 1.4, "#dfe6f2", METAL);
    shape3(BLOCK, 0, 0, 9 - 4.4 * down, 8.6, 6.6, 2.6, "#7f8bb0", METAL);
    // The hot plate that is being pressed.
    shape3(ROUND, 0, 0, 4.6, 6, 4.4, 1.4 + 1.6 * (if turn < 0.18 { 1.0 } else { 0.0 }), if turn < 0.6 { "#ff8a3d" } else { "#c9d2e6" }, if turn < 0.6 { NEON } else { METAL });
    // A lamp that is as bright as the net allows.
    shape3(BALL, 0, 2.6, 19, 3 + 1.6 * lit, 3 + 1.6 * lit, 3 + 1.6 * lit, if lit > 0.95 { "#a6ffc4" } else if lit > 0.6 { "#ffe27a" } else if lit > 0.2 { "#ff9a4d" } else { "#7a3a44" }, if lit > 0.1 { NEON } else { 0.0 });
    pop3();
}

fn engine3(x: f64, y: f64, t: f64, coal: f64, drop: f64) {
    push3(x, y, 1 + drop);
    shape3(BLOCK, 0, 0, 1.6, 27, 14, 3.2, "#4a5270", GRAIN);
    shape3(DRUM, 0, 0, 8, 11, 11, 21, "#5f8fc4", METAL, PI / 2, PI / 2);
    for k in 3 { shape3(DRUM, -7 + k * 7.0, 0, 8, 11.8, 11.8, 1.2, "#ffc94a", METAL, PI / 2, PI / 2); }
    shape3(BLOCK, -11.6, 0, 6, 5, 9, 8, "#8a4436", GRAIN);
    shape3(BLOCK, -11.6, 4.6, 5.4, 3.4, 0.6, 3.4, "#ff8a2a", if coal > 0.3 { NEON } else { 0.0 });
    let a = t * 9 * coal;
    shape3(DRUM, 12.4, 0, 8, 12, 12, 1.8, "#c9384e", 0, PI / 2, PI / 2);
    rod3(13.4, 5 * cos(a), 8 + 5 * sin(a), 13.4, -5 * cos(a), 8 - 5 * sin(a), 0.7, "#ffe9c4");
    rod3(-11.6, 0, 9, -11.6, 0, 22, 2, "#39405e", METAL);
    for k in 5 { let u = (t * 0.5 + k * 0.2) % 1; let s = (2 + 7 * u) * coal * min(1.0, (1 - u) * 3); shape3(ROCK, -11.6 + 7 * u, -4 * u, 23 + 22 * u, s, s, s, "#e8ebf4", 0, k); }
    pop3();
}

export "brownout" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let shares = toggle("shares");
    let spiral = toggle("spiral");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(pilot(sim_time())), shares, spiral); }
    let t = sim_time();
    scene3(t, 0, 0.92, 1.0, "#2a3352", "#46527a", 80, 54, 2, 400);
    night3(0.5 + 0.42 * w.share);
    shape3(BLOCK, 80, 50, -6, 700, 600, 6, "#57606e", GRAIN);
    paving3(-14, 4, 188, 100, 17, "#6b748a", "#646d83", "#727b92");
    for i in 12 { shape3(CUBE, 42 + i * 9.0, 16, 0.1, 5, 3, 0.4, if i % 2 == 0 { "#ffc93c" } else { "#2b2f4e" }, 0, 0.0); }
    for i in w.engines { engine3(20, 24 + i * 21.0, t, w.coal, if i == w.engines - 1 { 40 * max(0.0, 1 - (t - w.boiler) / 0.35) } else { 0.0 }); }
    for i in 4 { if i >= w.engines { shape3(BLOCK, 20, 24 + i * 21.0, 0.2, 27, 14, 0.5, "#6b7388"); } }
    // Poles and wires carry the light of the net.
    for r in 3 {
        let y = 41 + r * 24.0;
        for k in 5 { let x = 43 + k * 26.0; rod3(x, y, 0, x, y, 21, 0.9, "#7a5230", GRAIN); shape3(BLOCK, x, y, 20, 1, 7, 1, "#7a5230"); if k > 0 { for s in 2 { rod3(x - 26, y + s * 5 - 2.5, 20.6, x - 13, y + s * 5 - 2.5, 18.6, 0.24, "#e0a05c"); rod3(x - 13, y + s * 5 - 2.5, 18.6, x, y + s * 5 - 2.5, 20.6, 0.24, "#e0a05c"); } } }
        if w.share > 0.03 { for k in 7 { let x = 43 + (t * 40 * w.share + k * 15) % 104; shape3(GEM, x, y + 2.5, 19.8, 2, 1.4, 1.4, "#8ff0ff", NEON); } }
    }
    for i in 12 {
        let x, y = spot(i);
        if i >= w.presses { shape3(BLOCK, x, y, 0.2, 17, 12, 0.5, "#6b7388"); continue; }
        press(x, y, w.turn[i], w.share, if i == w.presses - 1 { 40 * max(0.0, 1 - (t - w.added) / 0.35) } else { 0.0 });
    }
    for k in 4 { torch3([66.0, 118.0, 66.0, 118.0][k], [40.0, 40.0, 80.0, 80.0][k], 30, 0, 2 * PI, 60, "#ffd9a0", 0.55 * w.share); }
    finish3();
    let make = w.engines * EACH * w.coal;
    let want = w.presses * NEED;
    let ink = if w.share > 0.97 { "#7df7a8" } else if w.share > 0.5 { "#ffe27a" } else { "#ff8d98" };
    counter("MADE", make, 4, 3, 34, "#8fe8ff");
    counter("WANTED", want, 41, 3, 40, "#ffb980");
    gauge("SPEED", w.share, 84, 3, 40, ink);
    counter("PLATES", w.made, 127, 3, 30);
}
