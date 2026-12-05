namespace damage_numbers_lesson;
import stage;
import kit;
import std;
import math;

// Every hit throws a number out of the point it landed on. The number's size and colour say how
// big the hit was, and a little spread keeps a fast stream of them readable.

let LOOP = 12.0;
let EX = 112.0;      // the target's centre
let EY = 58.0;
let ERX = 15.0;
let ERY = 20.0;
let GUN_X = 30.0;
let LIFE = 1.0;      // seconds a number stays on screen

// kind 0 normal, 1 critical, 2 massive critical
struct Pop { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, age: f64 = 0, val: f64 = 0, kind: i64 = 0, on: bool = false }

struct World {
    aim: f64 = 0,
    cd: f64 = 0,
    flash: f64 = 0,
    shot_t: f64 = 9,
    hit_x: f64 = 0, hit_y: f64 = 0,
    hp: f64 = 600,
    total: f64 = 0,
    count: i64 = 0,
    seed: i64 = 5,
    pops: Pop[64] = [Pop {}; 64],
    head: i64 = 0,
    last: i64 = -1,          // the slot of the newest number
}
var w = World {};
var shown = true;
var spread = true;
var rate = 8.0;

fn rnd() -> f64 {
    w.seed = (w.seed * 1103515245 + 12345) % 2147483648;
    return ((w.seed / 65536) % 32768) / 32768.0;
}

// The autopilot holds fire and sweeps the aim up and down the target.
fn replay(world: World) -> Input {
    return Input { y: sin(sim_time() * 1.7), action: true };
}

// How big the number is drawn. It grows with the square root of the damage, so a hit ten times
// stronger is only about three times bigger and the largest still fits on screen.
fn pop_size(val: f64) -> f64 {
    return 2.8 + sqrt(val) * 1.0;
}

fn spawn(val: f64, kind: i64) {
    // With spread off every number starts on the same spot and rises straight up.
    var x = w.hit_x;
    var y = w.hit_y;
    var vx = 0.0;
    var vy = -40.0;
    if spread {
        // Merge a quick run of small hits into the newest number instead of piling up more.
        let n = w.pops[if w.last >= 0 { w.last } else { 0 }];
        if kind == 0 && w.last >= 0 && n.on && n.kind == 0 && n.age < 0.06 {
            w.pops[w.last].val = n.val + val;
            return;
        }
        // Jitter the start, then send each number off on its own arc. Left and right alternate.
        x += (rnd() - 0.5) * 10;
        y += (rnd() - 0.5) * 8;
        let side = if w.count % 2 == 0 { 1.0 } else { -1.0 };
        vx = side * (10 + rnd() * 26);
        vy = -(48 + rnd() * 24);
    }
    w.pops[w.head] = Pop { x, y, vx, vy, 0, val, kind, true };
    w.last = w.head;
    w.head = (w.head + 1) % 64;
}

fn fire() {
    w.cd += 1.0 / rate;
    w.flash = 0.05;
    w.shot_t = 0;
    w.count += 1;
    // Where the shot lands on the target's left edge.
    let ay = clamp(w.aim, -0.9, 0.9);
    w.hit_y = EY + ay * ERY;
    w.hit_x = EX - ERX * sqrt(1 - ay * ay);
    let roll = rnd();
    var val = 9 + floor(rnd() * 7);
    var kind = 0;
    if roll < 0.06 {
        val = 75 + floor(rnd() * 20);
        kind = 2;
    } else if roll < 0.22 {
        val = 26 + floor(rnd() * 12);
        kind = 1;
    }
    w.total += val;
    w.hp -= val;
    if w.hp <= 0 { w.hp = 600; }
    spawn(val, kind);
}

fn step(ctrl: Pad) {
    w.aim += (ctrl.y - w.aim) * 0.2;
    w.cd = max(0.0, w.cd - STEP);
    w.flash = max(0.0, w.flash - STEP);
    w.shot_t += STEP;
    if ctrl.action && w.cd <= 0 { fire(); }
    for i in 64 {
        if w.pops[i].on {
            w.pops[i].age += STEP;
            w.pops[i].vy += 55 * STEP;
            w.pops[i].x += w.pops[i].vx * STEP;
            w.pops[i].y += w.pops[i].vy * STEP;
            if w.pops[i].age > LIFE { w.pops[i].on = false; }
        }
    }
}

// ---- drawing ----

fn pop_color(kind: i64) -> const u8[:] {
    if kind == 2 { return "#ff6a3d"; }
    if kind == 1 { return "#ffd447"; }
    return "#f3f4ff";
}

fn draw_pop(p: Pop) {
    let u = p.age / LIFE;
    // A quick pop in size at the start, and a fade over the last third.
    let pop = 1 + 0.6 * max(0.0, 1 - p.age / 0.12);
    let size = pop_size(p.val) * pop;
    let fade = clamp((1 - u) * 3.0, 0.0, 1.0);
    opacity(fade);
    label_number(p.val, 0, p.x + 0.5, p.y + 0.5, "#0a0a14", size, 1);
    label_number(p.val, 0, p.x, p.y, pop_color(p.kind), size, 1);
    opacity(1);
}

export "damage-numbers" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    shown = toggle("numbers");
    spread = toggle("spread");
    rate = number_control("rate", 8);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)));
    }

    rect(0, 0, 160, 100, "#12142a");
    for i in 5 {
        rect(10 + i * 34, 20, 8, 58, "#181b36");
    }
    rect(0, 78, 160, 22, "#232842");
    rect(0, 78, 160, 2, "#40466a");

    // The target.
    ell(EX, 80, 20, 4, "#00000070");
    let hit = w.shot_t < 0.04;
    ell(EX, EY, ERX, ERY, if hit { "#b58cf0" } else { "#7a4ac6" });
    ell(EX - 5, EY - 6, 2.2, 2.2, INK);
    ell(EX + 3, EY - 6, 2.2, 2.2, INK);
    rect(EX - 12, EY - 39, 24, 3, "#00000090");
    rect(EX - 12, EY - 39, 24 * w.hp / 600, 3, RED);

    // The shooter and its shot.
    ell(GUN_X, 79, 10, 2.5, "#0a0a14");
    ell(GUN_X, 66, 8, 9, SKY);
    rect(GUN_X + 3, 63 + w.aim * 4, 20, 4, "#cfd3ee");
    if w.shot_t < 0.04 {
        line(GUN_X + 23, 65 + w.aim * 4, w.hit_x, w.hit_y, "#ffe9a8");
        ell(GUN_X + 25, 65 + w.aim * 4, 3, 3, "#ffd447");
    }

    if shown {
        for i in 64 {
            if w.pops[i].on { draw_pop(w.pops[i]); }
        }
    }

    label("DAMAGE", 154, 2, "#8d93b8", 4, 2);
    label_number(w.total, 0, 154, 7, WHITE, 6, 2);
    signal_jump(clock.prev.jump);
}
