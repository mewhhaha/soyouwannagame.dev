namespace character_glance_lesson;
import stage;
import kit;
import wayfarer;
import std;
import math;

// The hero looks at what matters. Each frame, find the nearest interesting thing in front of the
// body, turn the eyes there first and let the head follow. Nobody points and no arrow appears.

let LOOP = 15.0;
let SIZE = 1.7;
let WALK = 30.0;

// A loose brick, a jar that is not empty and a patch of dug earth. The last one is a bird, which
// is only there to be alive.
struct Spot { x: f64, y: f64, z: f64, sx: f64, sy: f64 }     // where it is, and where to stand
let SPOTS = [
    Spot { 118, 17, 20, 118, 32 },
    Spot { 31, 33, 7, 40, 42 },
    Spot { 122, 80, 1, 113, 73 },
];
let PATROL = [[24.0, 66.0], [136.0, 60.0], [136.0, 46.0], [28.0, 52.0]];

struct World {
    x: f64 = 30, y: f64 = 70, face: f64 = 0, phase: f64 = 0, moving: f64 = 0,
    head: f64 = 0, eyes: f64 = 0, nod: f64 = 0,
    focus: i64 = -1, held: f64 = 0,
    found: f64[3] = [-1.0; 3],
    search: f64 = -9,
    leg: i64 = 0,
}
var w = World {};

fn found_all() -> bool { return w.found[0] >= 0 && w.found[1] >= 0 && w.found[2] >= 0; }

// The nearest thing worth a look: close enough, and not behind the back.
fn pick_focus(range: f64) -> i64 {
    var best = -1;
    var nearest = range;
    for i in 3 {
        if w.found[i] >= 0 { continue; }
        let s = SPOTS[i];
        let d = hypot(s.x - w.x, s.y - w.y);
        let turn = abs(turn_to(w.face, atan2(s.y - w.y, s.x - w.x)));
        // What is already being looked at gets a bonus, so the eyes don't flicker between two things.
        let score = if i == w.focus { d - 6 } else { d };
        if score < nearest && turn < 2.1 { nearest = score; best = i; }
    }
    return best;
}

fn go(x: f64, y: f64) -> Input {
    let d = hypot(x - w.x, y - w.y);
    if d < 1.5 { return Input {}; }
    return Input { x: (x - w.x) / d, y: (y - w.y) / d };
}

// Nobody playing: walk a round, but trust the glance. When it settles, go and search there.
fn replay(look: bool) -> Input {
    if sim_time() - w.search < 1.3 { return Input {}; }
    if sim_time() < 1.0 { return Input {}; }
    if found_all() { return go(80, 38); }
    if look && w.focus >= 0 && w.held > 1.1 {
        let s = SPOTS[w.focus];
        if hypot(s.sx - w.x, s.sy - w.y) < 2 { return Input { action: w.held > 1.2 }; }
        return go(s.sx, s.sy);
    }
    let p = PATROL[w.leg % 4];
    if hypot(p[0] - w.x, p[1] - w.y) < 3 { w.leg += 1; }
    return go(p[0], p[1]);
}

fn step(ctrl: Pad, look: bool, range: f64) {
    let now = sim_time();
    let len = hypot(ctrl.x, ctrl.y);
    w.moving = approach(w.moving, if len > 0.1 { 1.0 } else { 0.0 }, STEP * 7);
    if len > 0.1 {
        let v = WALK * STEP / max(1.0, len);
        w.x = clamp(w.x + ctrl.x * v, 22, 140);
        w.y = clamp(w.y + ctrl.y * v, 30, 84);
        w.phase += v / (STEP_LEN * SIZE);
        w.face += clamp(turn_to(w.face, atan2(ctrl.y, ctrl.x)), -7 * STEP, 7 * STEP);
    }
    let f = pick_focus(range);
    w.held = if f == w.focus && f >= 0 { w.held + STEP } else { 0.0 };
    w.focus = f;
    var want = 0.0;
    var tip = 0.0;
    if look && f >= 0 {
        let s = SPOTS[f];
        want = turn_to(w.face, atan2(s.y - w.y, s.x - w.x));
        tip = atan2(14.5 * SIZE - s.z, hypot(s.x - w.x, s.y - w.y));
    }
    // The head stops at the shoulder. The eyes cover what is left, and they always get there first.
    w.head = settle(w.head, clamp(want, -1.15, 1.15), 6, STEP);
    w.eyes = settle(w.eyes, clamp((want - w.head) * 2.4, -2.2, 2.2), 20, STEP);
    w.nod = settle(w.nod, clamp(tip * 0.6, -0.3, 0.5), 6, STEP);
    if len <= 0.1 && f >= 0 && look && hypot(SPOTS[f].sx - w.x, SPOTS[f].sy - w.y) < 8 {
        w.face += clamp(turn_to(w.face, atan2(SPOTS[f].y - w.y, SPOTS[f].x - w.x)), -4 * STEP, 4 * STEP);
    }
    if ctrl.action_pressed && now - w.search > 0.8 {
        w.search = now;
        for i in 3 {
            if w.found[i] < 0 && hypot(SPOTS[i].sx - w.x, SPOTS[i].sy - w.y) < 12 { w.found[i] = now; break; }
        }
    }
}

// ---- the courtyard ----

let GEMS = ["#3fe0c4", "#ff6f9c", "#ffc53d"];

fn wall(t: f64) {
    for s in 2 { shape3(BLOCK, 80 + (s * 2 - 1.0) * 66, 7, 25, 104, 6, 52, "#a48b70", GRAIN); }
    let open = if found_all() { smoothly(0.6, 2.4, sim_time() - max(w.found[0], max(w.found[1], w.found[2]))) } else { 0.0 };
    for r in 6 {
        for i in 15 {
            let x = -8 + i * 13.0 + (if r % 2 == 0 { 0.0 } else { 6.5 });
            let z = 4 + r * 7.6;
            if abs(x - 80) < 18 && r < 5 { continue; }
            // One brick is loose. It sits a little proud and slides out when it is searched.
            let loose = r == 2 && abs(x - 118) < 6.6;
            let u = scenic_seed((r * 17 + i) as f64);
            var y = 10 + u * 0.8;
            if loose { y += if w.found[0] >= 0 { 8 * smoothly(0.1, 0.7, sim_time() - w.found[0]) } else { 0.9 + 0.35 * max(0.0, sin(t * 2.3)) }; }
            shape3(ROUND, if loose { 118.0 } else { x }, y, z, 12.6, 9, 7.2, if loose { "#d8bfa0" } else if u < 0.35 { "#cdb596" } else if u < 0.7 { "#d9c3a2" } else { "#c2a88c" }, GRAIN);
        }
    }
    for i in 9 { shape3(ROUND, 2 + i * 20.0, 11, 51, 17, 12, 5, "#e6d3b2", GRAIN); }
    // The gate, with a socket over it for each find.
    for s in 2 {
        shape3(ROUND, 80 + (s * 2 - 1.0) * 17, 13, 20, 7, 11, 42, "#e6d3b2", GRAIN);
        push3(80 + (s * 2 - 1.0) * 13, 13, 18, -(s * 2 - 1.0) * 1.3 * open);
        shape3(ROUND, -(s * 2 - 1.0) * 6.5, 0, 0, 12.6, 3, 34, "#7a9c8c", METAL);
        for k in 3 { shape3(BLOCK, -(s * 2 - 1.0) * 6.5, 1.5, -11 + k * 11, 11, 1, 2, "#53705f", METAL); }
        shape3(BALL, -(s * 2 - 1.0) * 11, 2, 0, 2, 2, 2, "#ffcf5a", METAL);
        pop3();
    }
    shape3(BLOCK, 80, 6, 18, 28, 2, 36, "#fff0b8", NEON);
    shape3(ROUND, 80, 13, 43, 44, 12, 9, "#e6d3b2", GRAIN);
    for i in 3 {
        let x = 68 + i * 12.0;
        shape3(BALL, x, 19, 43, 5.6, 1.6, 5.6, "#6f5a4c");
        let f = w.found[i];
        if f >= 0 { shape3(GEM, x, 19.6, 43, 5 * smoothly(0.8, 1.2, sim_time() - f), 3, 5 * smoothly(0.8, 1.2, sim_time() - f), GEMS[i], NEON); }
    }
    // Ivy.
    for i in 40 {
        let x = [4.0, 52.0, 146.0, 104.0][i % 4] + 9 * scenic_seed(i * 2.0) - 4;
        let z = 48 - 34 * scenic_seed(i * 2.0 + 1) * (if i % 4 == 3 { 0.4 } else { 1.0 });
        shape3(BALL, x, 15.4, z, 5.4, 2.6, 4.4, if i % 3 == 0 { "#6fb04c" } else { "#4f9348" }, GRAIN, i, 0, 0.12 * sin(t * 1.3 + i));
    }
}

fn courtyard(t: f64) {
    for i in 14 {
        for j in 8 {
            let u = scenic_seed((i * 9 + j * 5) as f64);
            shape3(ROUND, -4 + i * 13.0, 22 + j * 12.0, -1.6 + 0.5 * u, 12.4, 11.4, 3.2, if u < 0.3 { "#c9b89c" } else if u < 0.7 { "#d6c6a8" } else { "#bfae96" }, GRAIN);
            if u > 0.8 { for k in 3 { shape3(CONE, 2.5 + i * 13.0 + k, 28 + j * 12.0, 1, 0.8, 0.8, 3.4, "#79ad50", 0, 0, 0, 0.3 * (k - 1) + 0.08 * sin(t * 2 + i)); } }
        }
    }
    shape3(BLOCK, 80, 60, -3.6, 300, 140, 3, "#8a9c5c", GRAIN);
    // The jar that is not empty rattles now and then. Its neighbours don't.
    for i in 4 {
        let x = [31.0, 19.0, 10.0, 22.0][i];
        let y = [33.0, 29.0, 38.0, 41.0][i];
        let c = ["#c9683f", "#5a86b8", "#c9683f", "#d8a04a"][i];
        let live = i == 0 && w.found[1] < 0;
        let rattle = if live { 0.09 * sin(t * 40) * smoothly(0.86, 0.9, (t * 0.45) % 1) } else { 0.0 };
        let broke = i == 0 && w.found[1] >= 0 && sim_time() - w.found[1] > 0.3;
        if broke {
            for k in 7 { let a = k * 0.9; shape3(WEDGE, x + 6 * cos(a), y + 5 * sin(a), 0.7, 3.4, 3, 0.8, c, GRAIN, a * 2, 0.2); }
            continue;
        }
        push3(x, y, 0, 0, 0, rattle, 0.9 + 0.12 * (i % 3));
        shape3(DRUM, 0, 0, 1, 5, 5, 2, c);
        shape3(BALL, 0, 0, 5.6, 9.6, 9.6, 9.6, c, GRAIN);
        shape3(DRUM, 0, 0, 5.6, 9.9, 9.9, 1.2, "#fff0d0");
        shape3(DRUM, 0, 0, 10.8, 5, 5, 2.6, c, GRAIN);
        shape3(DRUM, 0, 0, 12.2, 6.2, 6.2, 1.2, "#fff0d0");
        pop3();
    }
    // Dug earth between the slabs.
    shape3(BALL, 122, 80, 0, 15, 11, 1.6, "#8a6242", GRAIN);
    for k in 5 { shape3(ROCK, 122 + 6 * cos(k * 1.3), 80 + 4 * sin(k * 1.3), 0.9, 2.4, 2, 1.4, "#a3764f", GRAIN, k); }
    // A broken column with a bird that hops about on it.
    shape3(DRUM, 146, 30, 1.5, 13, 13, 3, "#e6d3b2", GRAIN);
    for k in 3 { shape3(DRUM, 146, 30, 6 + k * 6.6, 9.4, 9.4, 6.2, if k == 1 { "#d6c1a0" } else { "#e6d3b2" }, GRAIN); }
    push3(146 + 1.4 * sin(floor(t * 0.8) * 2), 30, 22.2 + 1.6 * max(0.0, sin(t * 0.8 * 2 * PI) - 0.6), 2.2 + floor(t * 0.8) * 0.9);
    shape3(BALL, 0, 0, 2, 4.4, 3.2, 3.2, "#4f8fe0"); shape3(BALL, 1.7, 0, 4, 2.6, 2.6, 2.6, "#4f8fe0");
    shape3(CONE, 3.3, 0, 3.9, 0.9, 0.9, 1.6, "#ffb23c", 0, 0, 0, PI / 2); shape3(BLOCK, -3, 0, 2.6, 3, 1.4, 0.5, "#376fc0", 0, 0, 0, 0.3);
    for s in 2 { shape3(BALL, 2.3, (s * 2 - 1.0) * 1.05, 4.4, 0.5, 0.5, 0.6, INK); }
    pop3();
}

fn finds(t: f64) {
    // Each find jumps out, hangs in the air and flies to its socket over the gate.
    for i in 3 {
        let age = sim_time() - w.found[i];
        if w.found[i] < 0 || age > 1.2 { continue; }
        let s = SPOTS[i];
        let out = smoothly(0.1, 0.5, age);
        let fly = smoothly(0.7, 1.2, age);
        let x = mix_value(s.x, 68 + i * 12.0, fly);
        let y = mix_value(s.y + 6 * out, 20, fly);
        let z = mix_value(s.z + 13 * out, 43, fly);
        shape3(GEM, x, y, z, 5.4 * out, 5.4 * out, 7.4 * out, GEMS[i], NEON, t * 5);
        for k in 10 { let a = k * 0.63 + t * 3; shape3(GEM, x + 7 * cos(a) * out, y, z + 7 * sin(a) * out, 1.2, 1.2, 1.2, "#fff6c8", NEON); }
    }
}

export "character-glance" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let look = toggle("look");
    let line_on = toggle("line");
    let range = number_control("range", 60);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(replay(look)), look, range); }

    front3(time, -0.1, 0.5, 1.12, "#63b7ea", "#ffe9bd", 80, 52, 14, 360);
    courtyard(time);
    wall(time);
    finds(time);

    var p = Pose {};
    p.phase = w.phase;
    p.stride = w.moving;
    p.lean = 0.06 * w.moving;
    p.look = w.head;
    p.eyes = w.eyes;
    p.nod = w.nod;
    let since = sim_time() - w.search;
    let dig = if since >= 0 && since < 0.7 { sin(PI * since / 0.7) } else { 0.0 };
    p.right = dig; p.rx = 5; p.ry = 1; p.rz = 5;
    p.lean += 0.25 * dig;
    p.blink = if time % 3.4 < 0.1 { 1.0 } else { 0.0 };
    push3(w.x, w.y, 0, w.face, 0, 0, SIZE);
    traveller3(p, "#4fa63f", "#fff3dc", "#e8b548");
    pop3();
    if line_on && look && w.focus >= 0 {
        // The same ray the code uses, from the eyes to the target.
        let s = SPOTS[w.focus];
        for k in 14 {
            let u = (k + (time * 3) % 1) / 14;
            shape3(BALL, mix_value(w.x, s.x, u), mix_value(w.y, s.y + 5, u), mix_value(14.6 * SIZE, s.z + 1, u), 1.1, 1.1, 1.1, "#ffffff", NEON);
        }
    }
    finish_front3();
}
