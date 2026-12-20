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
    seed: i64 = 5,
    pops: Pop[64] = [Pop {}; 64],
    head: i64 = 0,
    last: i64 = -1,          // the slot of the newest number
}
var w = World {};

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
        // Stagger the origins around the impact and fan into four columns.
        let lane = w.head%4;
        let side = if lane%2 == 0 { -1.0 } else { 1.0 };
        x = 101 + side*(10 + 20*(lane/2));
        vx = side*13;
        vy = -min(58.0, y - 2);
    }
    w.pops[w.head] = Pop { x, y, vx, vy, 0, val, kind, true };
    w.last = w.head;
    w.head = (w.head + 1) % 64;
}

fn fire() {
    w.cd += 1.0 / rate;
    w.flash = 0.05;
    w.shot_t = 0;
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
    if !spread { return; }
    // Reserve room for the newest hit, including its critical label, then
    // work backwards through each column. Older hits only move upwards.
    for j in 60 {
        let i = (w.head + 63 - j)%64;
        let older = (i + 60)%64;
        let hit = w.pops[i];
        if !hit.on || !w.pops[older].on { continue; }
        let gap = pop_size(w.pops[older].val) + (if hit.kind > 0 { 7.0 } else { 2.0 });
        w.pops[older].y = min(w.pops[older].y, hit.y - gap);
    }
}

// ---- drawing ----

fn pop_color(kind: i64) -> const u8[:] {
    if kind == 2 { return "#ff4d24"; }
    if kind == 1 { return "#ffe23b"; }
    return "#ffffff";
}

fn draw_outlined_number(val: f64, x: f64, y: f64, col: const u8[:], size: f64) {
    let o = max(0.65, size * 0.075);
    label_number(val, 0, x - o, y, "#120d0e", size, 1.0);
    label_number(val, 0, x + o, y, "#120d0e", size, 1.0);
    label_number(val, 0, x, y - o, "#120d0e", size, 1.0);
    label_number(val, 0, x, y + o, "#120d0e", size, 1.0);
    label_number(val, 0, x + o * 1.1, y + o * 1.1, "#120d0e", size, 1.0);
    label_number(val, 0, x, y, col, size, 1.0);
}

fn draw_outlined_text(text: const u8[:], x: f64, y: f64, col: const u8[:], size: f64) {
    let o = max(0.55, size * 0.09);
    label(text, x - o, y, "#120d0e", size, 1.0);
    label(text, x + o, y, "#120d0e", size, 1.0);
    label(text, x, y - o, "#120d0e", size, 1.0);
    label(text, x, y + o, "#120d0e", size, 1.0);
    label(text, x, y, col, size, 1.0);
}

fn draw_pop(p: Pop) {
    let u = p.age / LIFE;
    // A quick pop in size at the start, and a fade over the last third.
    let pop = 1.0 + 0.32 * max(0.0, 1.0 - p.age / 0.12);
    let size = pop_size(p.val) * pop;
    let fade = clamp((1.0 - u) * 3.0, 0.0, 1.0);

    // Comic burst flash behind massive crits right when they pop!
    if p.kind == 2 && p.age < 0.18 {
        let bu = 1.0 - p.age / 0.18;
        opacity(bu * 0.85);
        for k in 6 {
            let a = k * 1.0472 + 0.2;
            let r1 = (7.5 + 5.0 * (1.0 - bu)) * bu + 4.0;
            tri(p.x + cos(a - 0.25) * 2.5, p.y + size * 0.4 + sin(a - 0.25) * 2.5,
                p.x + cos(a + 0.25) * 2.5, p.y + size * 0.4 + sin(a + 0.25) * 2.5,
                p.x + cos(a) * r1, p.y + size * 0.4 + sin(a) * r1, "#ffae24");
        }
        opacity(1.0);
    }

    opacity(fade);
    if p.kind == 2 {
        draw_outlined_text("CRIT!", p.x, p.y - size * 0.46, "#ffea47", max(4.2, size * 0.42));
    } else if p.kind == 1 && p.age < 0.42 && spread {
        draw_outlined_text("CRIT!", p.x, p.y - size * 0.48, "#ffd43b", max(3.4, size * 0.40));
    }
    draw_outlined_number(p.val, p.x, p.y, pop_color(p.kind), size);
    opacity(1.0);
}

fn duel() {
    let kick = w.flash*36;
    ell(EX, 83, 24, 3, "#28132199");
    ell(25, 82, 20, 2.4, "#28132199");
    draw_frame("expedition/combat.webp", 1, 0, 3, 2, EX - 30 + kick, 23, 63, 63);
    draw_frame("expedition/combat.webp", 0, 0, 3, 2, 2 - kick, 32, 54, 54);
    round_rect(EX - 22, 87.5, 44, 4.5, 1, "#251427");
    rect(EX - 21, 88.5, 42*w.hp/600, 2.5, "#ff5935");
    if w.shot_t < 0.1 {
        opacity(1 - w.shot_t*10);
        line_w(55, 54, w.hit_x, w.hit_y, "#fffac1", 0.7);
        fire_frame(55 - kick, 54, 29, 0, true);
        fire_frame(w.hit_x, w.hit_y, 17, w.shot_t*30, true);
        opacity(1);
    }
}

export "damage-numbers" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let shown = toggle("numbers");
    spread = toggle("spread");
    rate = number_control("rate", 8);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)));
    }

    // Cel-shaded Pandora desert canyon backdrop.
    grad_rect(0.0, 0.0, 160.0, 100.0, "#1c80a6", "#f09943");
    draw_image("bg/pandora-desert.webp", 0.0, 0.0, 160.0, 100.0);

    // Subtle warm foreground canyon rim vignette for dramatic character contrast.
    opacity(0.18);
    grad_rect(0.0, 74.0, 160.0, 26.0, "#3b1b0c00", "#1f0d06");
    opacity(1.0);

    duel();
    if shown {
        for i in 64 {
            if w.pops[i].on { draw_pop(w.pops[i]); }
        }
    }

    round_rect(20, 5, 49, 10, 2, "#241421ed");
    label("DAMAGE", 23, 8, "#ffcb5b", 4);
    label_number(w.total, 0, 66, 7, WHITE, 6, 2);

    signal_jump(clock.prev.jump);
}
