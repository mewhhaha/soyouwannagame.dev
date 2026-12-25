namespace safe_first_try_lesson;
import stage;
import kit;
import sideview;
import wayfarer;
import std;
import math;

// One idea, four rooms. Meet the crumbling stone over solid ground, use it over a drop, meet it
// again with something changed, then finish with a flourish. No room needs a sign.

let LOOP = 17.0;
let RUN = 46.0;
let GRAV = 300.0;
let LEAP = 118.0;

let FLOOR = 80.0;
let HIGH = 60.0;

struct Stone { x: f64, y: f64, w: f64 }
let STONES = [
    // Room 1: three in a row over a floor.
    Stone { 62, 60, 14 }, Stone { 76, 60, 14 }, Stone { 90, 60, 14 },
    // Room 2: the same row over a drop.
    Stone { 172, 60, 14 }, Stone { 186, 60, 14 }, Stone { 200, 60, 14 }, Stone { 214, 60, 14 },
    // Room 3: apart, and climbing.
    Stone { 290, 56, 15 }, Stone { 326, 48, 15 }, Stone { 362, 40, 15 },
    // Room 4: one last pair before the flag.
    Stone { 438, 60, 14 }, Stone { 452, 60, 14 },
];
let ROOMS = [0.0, 136.0, 264.0, 404.0];
let FLAG = 494.0;

struct World {
    me: Body = Body { x: 20, y: 60, w: 6, h: 16 },
    cam: f64 = 0, phase: f64 = 0,
    hit: f64[12] = [-99.0; 12],      // when each stone was first stepped on
    knows: bool = false,             // has felt one give way
    fell: i64 = 0, drop: f64 = -9, pause: f64 = 0,
    done: f64 = -9,
}
var w = World {};
var solids: Solid[24] = [Solid { 0, 0, 1, 1 }; 24];
var solid_count = 0;

// A stone holds for a moment, falls, and comes back a little later.
let BACK = 2.6;
fn stone_there(i: i64, hold: f64) -> bool {
    let t = sim_time() - w.hit[i];
    return t < hold || t > hold + BACK;
}

fn add_solid(x: f64, y: f64, wide: f64, tall: f64) { solids[solid_count] = Solid { x, y, wide, tall }; solid_count += 1; }

fn place_ground(safe: bool) {
    solid_count = 0;
    add_solid(-60, HIGH, 122, 80);
    if safe {
        // The floor under the first row, with a step back up.
        add_solid(62, FLOOR, 42, 60);
        add_solid(62, FLOOR - 8, 10, 8);
    }
    add_solid(104, HIGH, 68, 80);
    add_solid(228, HIGH, 48, 80);
    add_solid(392, HIGH, 46, 100);
    add_solid(466, HIGH, 160, 80);
}

// Nobody playing. The first stone gets a careful step and a wait. Once one has given way, run.
fn replay(safe: bool) -> Input {
    let me = w.me;
    let now = sim_time();
    if now < 0.4 || w.done > 0 || now - w.drop < 1.0 { return Input {}; }
    if !w.knows && me.x > 70 && me.x < 100 && me.y < 62 { return Input {}; }
    if me.y > 64 && me.x < 106 && me.x > 60 {
        // Down on the safe floor: back to the step, then up.
        if me.x > 77 && me.y > 76 && w.pause < 1.5 { return Input { x: if now - w.hit[0] < 1.6 { 0.0 } else { -1.0 } }; }
        w.pause = 2;
        if me.ground && me.y < 74 { return if stone_there(1, 0.4) { Input { x: 0.0, jump: true } } else { Input {} }; }
        if me.ground && me.x < 78 { return Input { x: -1, jump: true }; }
        return Input { x: if me.x > 70 { -1.0 } else { 0.0 } };
    }
    // Room 3 needs a jump from the end of each stone.
    let edges = [264.5, 303.0, 339.0, 375.0];
    for e in edges { if me.ground && me.x > e && me.x < e + 5 { return Input { x: 1, jump: true }; } }
    return Input { x: 1, jump: !me.ground && me.vy < 0 };
}

fn step(ctrl: Pad, safe: bool, hold: f64) {
    let now = sim_time();
    var me .= w.me;
    if now - w.drop < 0.7 { return; }
    let base = solid_count;
    for i in 12 { if stone_there(i, hold) { add_solid(STONES[i].x, STONES[i].y, STONES[i].w, 7); } }
    me.vx = approach(me.vx, ctrl.x * RUN, 420 * STEP);
    if ctrl.jump_pressed && me.ground { me.vy = -LEAP; }
    if ctrl.jump_released && me.vy < -40 { me.vy = -40; }
    me.vy += GRAV * STEP;
    let was = me.x;
    move_body(me, solids[..solid_count], STEP);
    solid_count = base;
    me.x = max(me.x, 5);
    w.phase += abs(me.x - was) / STEP_LEN;
    if me.ground {
        for i in 12 {
            let s = STONES[i];
            if abs(me.y - s.y) < 0.5 && me.x + 3 > s.x && me.x - 3 < s.x + s.w && now - w.hit[i] > hold + BACK { w.hit[i] = now; }
        }
    }
    for i in 12 { let t = now - w.hit[i]; if t > hold && t < hold + 0.05 && abs(me.x - STONES[i].x - 7) < 14 { w.knows = true; } }
    if me.y > 126 {
        w.fell += 1;
        w.drop = now;
        var home = 20.0;
        for i in 1..4 { if me.x > ROOMS[i] + 30 { home = [20.0, 152.0, 254.0, 420.0][i]; } }
        me.x = home; me.y = HIGH; me.vx = 0; me.vy = 0; me.ground = true;
    }
    if me.x > FLAG - 6 && w.done < 0 { w.done = now; }
    me.x = min(me.x, FLAG + 14);
    w.cam = settle(w.cam, clamp(me.x - 62, 0, 372), 5, STEP);
}

// ---- floating ruins at dawn ----

fn pillar(x: f64, z: f64, tall: f64, c: const u8[:]) {
    shape3(ROUND, x, -26, z + 1.5, 10, 10, 3, "#fff6ea", GRAIN);
    shape3(DRUM, x, -26, z + tall / 2, 6.4, 6.4, tall, c, GRAIN);
    for k in 5 { let a = k * 0.63; rod3(x + 3.2 * cos(a), -26 + 3.2 * sin(a), z + 3, x + 3.2 * cos(a), -26 + 3.2 * sin(a), z + tall - 2, 0.4, "#ffffff"); }
    shape3(ROUND, x, -26, z + tall, 10, 10, 3, "#fff6ea", GRAIN);
}

fn island(s: Solid, cam: f64, grass: bool) {
    let x = s.x - cam;
    if x > 210 || x + s.w < -50 { return; }
    let top = high(s.y);
    let n = max(1, (s.w / 11.5) as i64);
    for i in n {
        let k = s.w / n;
        let gx = x + (i + 0.5) * k;
        let u = scenic_seed(s.x + i * 3.0);
        shape3(ROUND, gx, -8, top - 1.8, k - 0.3, 30, 3.6, if i % 2 == 0 { "#fff0dc" } else { "#f6dfc8" }, GRAIN);
        if s.h > 20 {
            shape3(ROUND, gx, -8, top - 8.6, k - 0.3, 28, 9.6, if i % 2 == 0 { "#e8b8c0" } else { "#dea9b6" }, GRAIN);
            shape3(ROCK, gx, -8, top - 19 - u * 5, k * 1.4, 26, 22 + u * 10, if i % 2 == 0 { "#b98ac4" } else { "#a87aba" }, GRAIN, u * 6);
            shape3(ROCK, gx + 2, -8, top - 33 - u * 8, k, 18, 18 + u * 8, "#9470b4", GRAIN, u * 9);
        }
        if grass && u > 0.45 && s.h > 20 {
            for q in 3 { shape3(CONE, gx - 2 + q * 1.6, 3, top + 1.2, 1, 1, 3 + q % 2, "#7fcf8a", GRAIN, 0, 0, (q - 1) * 0.25); }
        }
    }
}

fn crumbler(i: i64, cam: f64, hold: f64) {
    let s = STONES[i];
    let x = s.x + s.w / 2 - cam;
    if x < -30 || x > 190 { return; }
    let t = sim_time() - w.hit[i];
    var z = high(s.y);
    var shake = 0.0;
    var size = 1.0;
    if t < hold { shake = sin(t * 80) * 0.7 * smoothly(0, hold, t); }
    else if t < hold + BACK { let f = t - hold; z -= 150 * f * f; if f > 0.8 { return; } }
    else if t < hold + BACK + 0.3 { size = smoothly(0, 0.3, t - hold - BACK); }
    // Cracked and a different colour, and the same everywhere it is used.
    push3(x + shake, -4, z, 0, 0, shake * 0.05, size);
    for k in 4 {
        let u = scenic_seed(i * 5.0 + k);
        let gap = if t < hold { 0.5 * t / hold } else if t < hold + BACK { 0.5 + 4 * (t - hold) } else { 0.0 };
        shape3(ROUND, (k % 2) * s.w * 0.5 - s.w * 0.25 + (k % 2 * 2 - 1.0) * gap, (k / 2) * 9.0 - 4.5, -3.4 - u * 0.6 - gap * u, s.w * 0.49, 8.8, 6.4, if k % 3 == 0 { "#6fc4d8" } else { "#5ab0ca" }, GRAIN, 0, 0, gap * 0.06 * (u - 0.5));
    }
    for k in 3 { rod3(-4 + k * 3.0, 9, -1 - k % 2 * 2, -2.6 + k * 3.0, 9.2, -5 + k % 2 * 1.5, 0.3, "#2f6f8c"); }
    pop3();
    if t < hold + 0.4 {
        for k in 6 {
            let f = (t * 2.4 + k / 6.0) % 1;
            shape3(ROCK, x - s.w * 0.4 + k * s.w * 0.16, 2, z - 7 - 26 * f * f, 1.5 * (1 - f), 1.5 * (1 - f), 1.5 * (1 - f), "#8fdcea");
        }
    }
}

fn heavens(t: f64, cam: f64) {
    shape3(BALL, 112 - cam * 0.03, -230, 62, 36, 6, 36, "#f2d6a4", NEON);
    for i in 13 {
        let x = i * 38.0 - cam * 0.12 - 30;
        shape3(BALL, x, -200, 6 + 8 * sin(i * 2.0), 70, 16, 34, if i % 2 == 0 { "#ffd3cf" } else { "#ffc4cc" });
    }
    for i in 9 {
        // Far islands, each with a small temple.
        let x = i * 74.0 - cam * 0.32 - 20;
        let z = 38 + 16 * sin(i * 2.2) + 1.4 * sin(t * 0.7 + i);
        shape3(ROUND, x, -110, z, 38, 20, 4, "#ffe2d6", GRAIN);
        shape3(ROCK, x, -110, z - 13, 32, 18, 26, "#dcc0e2", GRAIN, i);
        for k in 4 { shape3(DRUM, x - 9 + k * 6, -108, z + 8, 2, 2, 12, "#fff6ec"); }
        shape3(ROUND, x, -108, z + 14.6, 23, 8, 2, "#fff6ec");
        shape3(PEAK, x, -108, z + 18, 23, 8, 6, "#f4b9ae");
    }
    for i in 15 { shape3(BALL, i * 34.0 - (cam * 0.6 + t * 1.5) % 34 - 40, -50 + 9 * sin(i * 2.0), -4 + 3 * sin(t * 0.5 + i), 52, 34, 20, if i % 2 == 0 { "#ffffff" } else { "#ffeef0" }); }
}

export "safe-first-try" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let safe = toggle("safe");
    let names = toggle("names");
    let hold = number_control("hold", 0.45);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    place_ground(safe);
    for i in steps { step(tick(replay(safe)), safe, hold); }
    let now = sim_time();
    let cam = w.cam;
    let me = w.me;

    side3(time, 0.2, "#7fb4f0", "#ffd9c4");
    heavens(time, cam);
    for i in solid_count { island(solids[i], cam, true); }
    for i in 12 { crumbler(i, cam, hold); }
    for i in 9 {
        let x = [6.0, 34.0, 112.0, 160.0, 234.0, 270.0, 400.0, 430.0, 520.0][i];
        pillar(x - cam, high(HIGH), if i % 3 == 1 { 20.0 } else { 38.0 }, "#ffe9d6");
    }
    // The flag at the end.
    push3(FLAG - cam, -4, high(HIGH));
    shape3(ROUND, 0, 0, 1.5, 8, 8, 3, "#e8b8c0", GRAIN);
    rod3(0, 0, 0, 0, 0, 42, 0.9, "#fff6ea", METAL);
    shape3(BALL, 0, 0, 43, 3.4, 3.4, 3.4, "#ffd23c", METAL);
    let rise = if w.done > 0 { smoothly(0, 0.8, now - w.done) } else { 0.0 };
    for k in 8 { shape3(BLOCK, 1.6 + k * 1.9, 0.9 * sin(time * 6 - k * 0.7), 12 + 24 * rise, 2.1, 0.5, 10 - k * 0.5, if k % 2 == 0 { "#ff5f7a" } else { "#ff7a8e" }); }
    pop3();
    if w.done > 0 && now - w.done < 1.6 {
        let f = now - w.done;
        for k in 26 { let a = k * 2.4; let v = 12 + 30 * scenic_seed(k); shape3(BLOCK, FLAG - cam + v * cos(a) * f, 6, high(HIGH) + 38 + v * sin(a) * f - 22 * f * f, 1.7, 0.5, 1.7, ["#ffd23c", "#5fd0e0", "#ff7fa8", "#ffffff"][k % 4], NEON, k + f * 7, f * 9); }
    }

    var p = Pose {};
    p.phase = w.phase;
    p.stride = clamp(abs(me.vx) / RUN, 0, 1);
    p.air = if me.ground { 0.0 } else { 1.0 };
    p.lean = 0.14 * p.stride;
    p.blink = if time % 3.3 < 0.1 { 1.0 } else { 0.0 };
    // Looks down when a stone starts to shake.
    for i in 12 { let t = now - w.hit[i]; if t < hold && abs(me.x - STONES[i].x - 7) < 8 && p.stride < 0.3 { p.nod = 0.5; } }
    let cheer = if w.done > 0 { smoothly(0, 0.3, now - w.done) } else { 0.0 };
    p.left = cheer; p.right = cheer;
    p.lx = 0.5; p.ly = -4; p.lz = 9; p.rx = 0.5; p.ry = 4; p.rz = 9;
    if now - w.drop > 0.7 || ((now * 12) as i64) % 2 == 0 {
        push3(me.x - cam, -2, high(me.y), if me.facing > 0 { 0.45 + 0.9 * cheer } else { PI - 0.45 }, 0, 0, 0.95);
        traveller3(p, "#ff8a4a", "#ffffff", "#3a2f5c");
        pop3();
    }
    finish_side3();

    if names {
        // The four steps, for the reader. The player never sees these.
        var room = 0;
        for i in 4 { if me.x >= ROOMS[i] { room = i; } }
        let words = ["Try it safely", "Now it counts", "A twist", "Finish"];
        for i in 4 {
            let x = 5 + i * 38.0;
            round_rect(x, 4, 36, 7.6, 2.6, if i == room { "rgba(52,36,92,0.94)" } else { "rgba(52,36,92,0.45)" });
            label(words[i], x + 18, 5.9, if i == room { "#ffe27a" } else { "rgba(255,255,255,0.75)" }, 3.8, 1);
        }
    }
}
