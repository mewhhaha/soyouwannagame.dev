namespace roll_twice_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// "Advantage" adds no number to your roll. You roll twice and keep the better one. That helps most
// when the odds are even, and hardly at all when they are nearly zero or nearly sure.

let LOOP = 26.0;
let N = 20;

struct World { seen: i64[20] = [0; 20], face: i64[3] = [20, 7, 13], old: i64[3] = [1, 1, 1], rolled: f64 = -9, keep: i64 = 0, rolls: i64 = 0, wins: i64 = 0, seed: i64 = 5, wait: f64 = 0.8, dice: i64 = 2, up: bool = true, need: i64 = 11 }
var w = World {};

fn chance(need: i64, dice: i64, up: bool) -> f64 {
    let one = (N - need + 1.0) / N;
    // Better of several: it only fails if every die fails. Worse of several: all must succeed.
    return if up { 1 - pow(1 - one, dice * 1.0) } else { pow(one, dice * 1.0) };
}

fn roll(dice: i64, up: bool, need: i64) {
    w.old = w.face;
    w.keep = 0;
    for i in dice {
        w.face[i] = 1 + (roll_dice(w.seed) * N) as i64;
        if (up && w.face[i] > w.face[w.keep]) || (!up && w.face[i] < w.face[w.keep]) { w.keep = i; }
    }
    let v = w.face[w.keep];
    w.seen[v - 1] += 1; w.rolls += 1;
    if v >= need { w.wins += 1; }
    w.rolled = sim_time();
}

fn step(ctrl: Pad, dice: i64, up: bool, need: i64) {
    if ctrl.action_pressed || ctrl.jump_pressed { roll(dice, up, need); }
}
fn pilot(t: f64) -> Input {
    // Slowly at first, then a whole evening of dice.
    let gap = if t < 6 { 1.5 } else if t < 10 { 0.5 } else { 0.13 };
    return Input { action: t > 0.7 && t < 25 && (t % gap) < gap * 0.5 };
}

fn die3(x: f64, y: f64, z: f64, a: f64, b: f64, size: f64, c: const u8[:], m: f64) {
    // Twenty sides: a ball of twelve corners, drawn as three crossed gems.
    push3(x, y, z, a, b, 0, size);
    shape3(HEX, 0, 0, 0, 14, 14, 8, c, m, PI / 6); shape3(HEX, 0, 0, 0, 11, 11, 13, c, m);
    shape3(GEM, 0, 0, 0, 16, 16, 15, c, m, 0.5);
    pop3();
}

export "roll-twice" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let dice = number_control("dice", 2) as i64;
    let up = toggle("better");
    let need = number_control("need", 11) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset || dice != w.dice || up != w.up || need != w.need { w = World { dice: dice, up: up, need: need, .. }; }
    for i in steps { step(tick(pilot(sim_time())), dice, up, need); }
    let t = sim_time();
    let since = t - w.rolled;
    scene3(t, 0, 0.8, 1.0, "#24183e", "#4a2f5e", 80, 50, 6, 380);
    table3("#8a4f38", "#7f4732", "#955840");
    // A round tray of green felt with a gold rim, a candle, a potion and a map.
    shape3(DRUM, 80, 72, 0.4, 106, 52, 2.6, "#c98a3c", METAL); shape3(DRUM, 80, 72, 1.2, 100, 47, 2.6, "#2f7a5c", GRAIN);
    for k in 2 { let x = 13 + k * 134.0; shape3(DRUM, x, 60, 1, 15, 15, 1.6, "#c98a3c", METAL); shape3(DRUM, x, 60, 7, 7, 7, 13, "#fff0d6"); shape3(CONE, x, 60, 17 + 0.4 * sin(t * 13), 3, 3, 6, "#ffb93f", NEON); }
    for i in dice {
        let x = 80 + (i - (dice - 1) * 0.5) * 31;
        let go = clamp(since / 0.42, 0, 1);
        let keep = i == w.keep && since > 0.42;
        let hop = 26 * go * (1 - go) * 4 * 0.6;
        let spin = (1 - go) * 9;
        let z = 10 + hop + (if keep { 1.5 } else { 0.0 });
        die3(x + (1 - go) * -30, 72 + (1 - go) * 10, z, spin + i, spin * 0.7, if keep { 1.12 } else { 0.92 }, if since < 0.42 { "#7a5cff" } else if !keep { "#5a5488" } else if w.face[i] >= need { "#38b878" } else { "#e0485e" }, METAL);
        if keep { ring3(x, 72, 3, 13, 1.1, "#ffe27a"); }
    }
    // One column for every result.
    var top = 1;
    for n in w.seen { top = max(top, n); }
    let tall = max(8.0, top * 1.0);
    for i in N {
        let x = 80 + (i - 9.5) * 7.3;
        let good = i + 1 >= need;
        shape3(BLOCK, x, 33, 0.8, 6.8, 9, 1.8, if good { "#2f7a5c" } else { "#7a3548" });
        let h = 34.0 * w.seen[i] / tall;
        if h > 0 { shape3(BLOCK, x, 33, 1.6 + h / 2, 5.4, 7, h, if good { "#5fe39a" } else { "#ff6f7f" }); }
        // What the rule promises, as a floating bar.
        if w.rolls > 0 { let p = if up { chance(i + 1, dice, true) - chance(i + 2, dice, true) } else { chance(i + 1, dice, false) - chance(i + 2, dice, false) }; let e = 34 * p * w.rolls / tall; if e < 60 { shape3(CUBE, x, 37.6, 1.8 + e, 6.4, 0.8, 0.9, "#ffe27a", NEON); } }
        if i % 3 == 1 || i == 19 || i == 0 { number3(i + 1, 0, x, 42, 1.6, 5, "#ffffff"); }
    }
    finish3();
    for i in dice { if since > 0.3 { let x = 80 + (i - (dice - 1) * 0.5) * 31; label_number(w.face[i], 0, screen3(0, x, 76, 18), screen3(1, x, 76, 18) - 4, "#ffffff", if i == w.keep { 9 } else { 6.6 }, 1); } }
    counter("NEED", need, 4, 3, 28);
    counter("CHANCE %", chance(need, dice, up) * 100, 36, 3, 44, "#8fe8ff");
    counter("SO FAR %", if w.rolls > 0 { w.wins * 100.0 / w.rolls } else { 0.0 }, 82, 3, 42, "#7df7a8");
    counter("ROLLS", w.rolls, 126, 3, 32);
}
