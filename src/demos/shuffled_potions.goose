namespace shuffled_potions_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// What a potion does and what it looks like are two lists. A new game shuffles one of them, so the
// red bottle that healed you last time may put you to sleep today.

let LOOP = 24.0;
let KINDS = 7;
let SHELF = 9;

let NAMES = ["HEAL", "POISON", "FLOAT", "GROW", "SLEEP", "HASTE", "SHRINK"];
let GLASS = ["#ff4b5c", "#3f8bff", "#ffc93c", "#4fd07a", "#b56cff", "#ff8a3d", "#5fe0ea"];

struct World {
    does: i64[7] = [0, 1, 2, 3, 4, 5, 6], known: bool[7] = [false; 7], shelf: i64[9] = [0; 9], full: bool[9] = [true; 9],
    pick: i64 = 4, px: f64 = 80, drank: f64 = -9, act: i64 = -1, game: i64 = 0, sips: i64 = 0, gulp: i64 = 0, begun: f64 = 0, size: f64 = 1, up: f64 = 0,
}
var w = World {};

fn deal(game: i64, shuffles: bool) {
    w = World { game: game, begun: sim_time(), .. };
    var dice = 977 + (if shuffles { game } else { 0 }) * 4241;
    for i in 4 { let _ = roll_dice(dice); }
    // Walk down the list and swap each effect with a random one that is still to come.
    for i in KINDS - 1 {
        let j = i + (roll_dice(dice) * (KINDS - i)) as i64;
        let k = w.does[i];
        w.does[i] = w.does[j];
        w.does[j] = k;
    }
    // The shelf always holds the same glasses, so only the insides change.
    w.shelf = [2, 0, 4, 1, 0, 3, 5, 1, 6];
}

fn step(ctrl: Pad, was: Input, shuffles: bool) {
    let now = sim_time();
    w.px += (80 + (w.pick - 4) * 15.0 - w.px) * 9 * STEP;
    let since = now - w.drank;
    let on = since > 0.8 && since < 3.0;
    w.size += ((if on && w.act == 3 { 1.7 } else if on && w.act == 6 { 0.5 } else { 1.0 }) - w.size) * 6 * STEP;
    w.up += ((if on && w.act == 2 { 13.0 } else { 0.0 }) - w.up) * 4 * STEP;
    if since < 2.6 { return; }
    if w.sips >= 3 { let g = w.game + 1; deal(g, shuffles); return; }
    if ctrl.x != 0 && was.x != ctrl.x {
        for n in SHELF { let to = w.pick + ctrl.x as i64 * (n + 1); if to < 0 || to >= SHELF { break; } if w.full[to] { w.pick = to; break; } }
    }
    if (ctrl.action_pressed || ctrl.jump_pressed) && w.full[w.pick] {
        w.gulp = w.shelf[w.pick];
        w.full[w.pick] = false;
        w.known[w.gulp] = true;
        w.act = w.does[w.gulp];
        w.drank = now;
        w.sips += 1;
    }
}

let TAPS = [[0.8, 2], [3.6, -1], [3.9, 2], [6.7, 1], [7.0, 2], [10.8, 2], [13.6, -1], [13.9, 2], [16.7, 1], [17.0, 2], [20.8, 2]];
fn pilot(t: f64) -> Input {
    for k in TAPS { if t >= k[0] && t < k[0] + 0.12 { return Input { x: if k[1] == 2 { 0.0 } else { k[1] }, action: k[1] == 2, .. }; } }
    return Input {};
}

fn bottle(x: f64, y: f64, z: f64, kind: i64, size: f64, t: f64, tip: f64 = 0) {
    push3(x, y, z, 0.3, 0, tip, size);
    let c = GLASS[kind];
    if kind % 3 == 0 { shape3(BALL, 0, 0, 3.6, 7.4, 7.4, 7.2, c, METAL); }
    else if kind % 3 == 1 { shape3(ROUND, 0, 0, 3.6, 6, 6, 7.2, c, METAL); }
    else { shape3(CONE, 0, 0, 4, 8.4, 8.4, 8, c, METAL); }
    shape3(DRUM, 0, 0, 0.4, 5, 5, 0.8, c);
    shape3(DRUM, 0, 0, 8, 2.4, 2.4, 3.2, "#e8f4ff", METAL);
    shape3(DRUM, 0, 0, 10, 2.8, 2.8, 1.8, "#b5713c", GRAIN);
    shape3(BALL, -1.4, 2.6, 4.8, 1.2, 0.8, 2, "#ffffff", NEON);
    for k in 2 { let u = (t * 0.5 + k * 0.5 + kind * 0.3) % 1; shape3(BALL, 0.8 - k * 1.8, 2.9, 1.6 + 3.6 * u, 0.7, 0.6, 0.7, "#ffffff"); }
    pop3();
}

export "shuffled-potions" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let shuffles = toggle("shuffle");
    let steps, reset = advance(time, dt, LOOP);
    if reset { deal(0, shuffles); }
    for i in steps { let was = clock.prev; step(tick(pilot(sim_time())), was, shuffles); }
    let t = sim_time();
    let since = t - w.drank;
    let on = since > 0.8 && since < 3.0;
    front3(t, 0, 0.42, 1.0, "#1d1636", "#37264f", 80, 48, 26, 330);
    night3(0.62);
    // A shop in a cellar.
    brickwall3(-20, -14, 200, 84, "#6d6590", "#645c86", "#756d99");
    paving3(-20, -13, 200, 90, 15, "#7d7396", "#726889", "#877da2");
    for s in 2 {
        let x = 24 + s * 112.0;
        for r in 2 {
            shape3(BLOCK, x, -8, 40 + r * 18.0, 36, 9, 2, "#8a5a3c", GRAIN);
            for k in 5 { let c = scenic_seed(k * 3.0 + r + s * 7); if k % 2 == 0 { bottle(x - 13 + k * 6.4, -8, 41 + r * 18.0, (k * 3 + r * 2 + s) % 7, 0.7, t); } else { for b in 3 { shape3(BLOCK, x - 14.6 + k * 6.4 + b * 1.8, -8, 45.4 + r * 18.0, 1.5, 6, 7 + 2 * c, ["#c9384e", "#3f86c4", "#e0a13c"][(b + k) % 3]); } } }
        }
    }
    push3(80, -9, 0);
    shape3(BLOCK, 0, 0, 12, 26, 8, 24, "#5a5278", GRAIN); shape3(BLOCK, 0, 1.4, 9, 18, 8, 16, "#1a1020");
    for k in 4 { shape3(CONE, -5 + k * 3.4, 4, 6 + sin(t * 11 + k), 5, 4, 11, if k % 2 == 0 { "#ff8a2a" } else { "#ffd24a" }, NEON); }
    shape3(BLOCK, 0, 1, 25, 30, 11, 2.4, "#7a7098", GRAIN);
    pop3();
    front_torch(80, 6, 14, 90, "#ff9a4d", 1.0);
    for s in 2 { front_torch(14 + s * 132.0, 40, 40, 90, "#ffc98a", 0.8); }
    // The counter with today's bottles.
    shape3(BLOCK, 80, 66, 5, 148, 17, 12, "#8a5236", GRAIN);
    shape3(BLOCK, 80, 66, 12, 154, 21, 2, "#b5713c", GRAIN);
    for i in SHELF {
        let x = 80 + (i - 4) * 15.0;
        if !w.full[i] { continue; }
        let lift = if i == w.pick && since > 2.6 { 2 + sin(t * 6) } else { 0.0 };
        bottle(x, 66, 13 + lift, w.shelf[i], 0.95, t);
        if i == w.pick && since > 2.6 { ring3(x, 66, 13.6, 6, 0.8, "#fff6c4"); }
    }
    // The hero behind the counter.
    var p = Pose {};
    let sip = smoothly(0.05, 0.3, since) * (1 - smoothly(0.7, 0.9, since));
    p.right = if since < 1 { 1.0 } else { 0.0 };
    p.rx = 3.4; p.ry = 0.6; p.rz = 4 + 4.4 * sip;
    p.nod = -0.45 * sip;
    if on && w.act == 4 { p.nod = 0.6; p.blink = 1; p.lean = 0.2; }
    if on && w.act == 5 { p.stride = 1; p.phase = t * 4; p.lean = 0.2; }
    if on && w.act == 1 { p.side = 0.2 * sin(t * 9); p.lean = 0.3; }
    if on && w.act == 2 { p.air = 1; }
    if on && w.act == 0 { p.left = 1; p.right = 1; p.lx = 0.5; p.ly = -4.4; p.lz = 9; p.rx = 0.5; p.ry = 4.4; p.rz = 9; }
    let coat = if on && w.act == 1 { "#7fbf4a" } else if on && w.act == 0 { "#ff8fa8" } else { "#e0a13c" };
    let shake = if on && w.act == 5 { 1.6 * sin(t * 40) } else { 0.0 };
    push3(w.px + shake, 44, w.up, PI / 2, 0, 0, 1.75 * w.size);
    traveller3(p, coat, "#4f86ff", "#5a3428");
    if since < 0.9 { push3(4.4, 0.6, 9.8 + 4.4 * sip, 0, 0, -1.7 * sip, 0.5); bottle(0, 0, 0, w.gulp, 1, t); pop3(); }
    pop3();
    if on {
        let u = (since - 0.8) / 2.2;
        let c = GLASS[w.gulp];
        for k in 10 { let a = k * 2.4 + t * 2; let v = (u * 2 + k * 0.1) % 1; shape3(GEM, w.px + 15 * cos(a), 46 + 9 * sin(a), 8 + 44 * v, 2.6 * (1 - v), 2.6 * (1 - v), 2.6 * (1 - v), c, NEON, t * 3); }
    }
    finish_front3();
    for i in SHELF {
        // A glass that was tasted once is named everywhere.
        if !w.full[i] { continue; }
        let k = w.shelf[i];
        let x = front_at(0, 80 + (i - 4) * 15.0, 77, 5);
        let y = front_at(1, 80 + (i - 4) * 15.0, 77, 5);
        round_rect(x - 7.6, y - 3, 15.2, 6.4, 1.8, PANEL_INK);
        label(if w.known[k] { NAMES[w.does[k]] } else { "?" }, x, y - 1.6, if w.known[k] { "#fff6c4" } else { "rgba(255,255,255,0.55)" }, if w.known[k] { 3.6 } else { 4.4 }, 1);
    }
    if on { plate(NAMES[w.act], 60, 3, 40, GLASS[w.gulp]); }
    counter("GAME", w.game + 1, 4, 3, 30);
    if t - w.begun < 1.6 && w.game > 0 { plate(if shuffles { "SHUFFLED AGAIN" } else { "SAME AS BEFORE" }, 52, 3, 56, "#8fe8ff"); }
}
