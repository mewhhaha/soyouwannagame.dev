namespace pickup_feedback_lesson;
import stage;
import kit;
import std;
import math;

let RUN = 70.0;
let JUMP = 150.0;
let GRAVITY = 420.0;
let LOOP = 7.0;

let POP = 0.12;          // seconds the coin takes to pop
let FLOAT = 0.5;         // seconds the "+1" floats
let FLY = 0.32;          // seconds a coin takes to reach the counter
let CHAIN = 0.25;        // grab another coin within this long and the pitch keeps climbing
let RESPAWN = 2.1;       // seconds until a taken coin comes back
let HIT = 7.0;           // grab distance from the middle of the runner

let LEVEL = [Solid { 0, 76, 160, 24 }];
let COUNTER_X = 131.0;
let COUNTER_Y = 10.5;

struct Coin {
    hx: f64 = 0, hy: f64 = 0,   // where it lives
    x: f64 = 0, y: f64 = 0,     // where it is now (the magnet moves it)
    got: f64 = -99,             // when it was taken
    back: f64 = 0,              // when it returns
}

struct World {
    hero: Body = Body { x: 10, y: 76 },
    coins: Coin[24] = [Coin {}; 24],
    n: i64 = 0,
    total: i64 = 0,
    combo: i64 = 0,
    last: f64 = -99,
}
var w = World {};

fn add_coin(x: f64, y: f64) {
    w.coins[w.n] = Coin { x, y, x, y, -99, 0 };
    w.n = w.n + 1;
}

// A row on the ground, then an arc that follows the jump the replay makes, then another row.
fn setup() {
    w = World {};
    for i in 5 { add_coin(22.0 + 8.0 * i, 67); }
    for i in 6 {
        let t = 0.1 * (i + 1);
        add_coin(70.0 + RUN * t, 65.0 - (JUMP * t - GRAVITY * t * t / 2));
    }
    for i in 4 { add_coin(128.0 + 8.0 * i, 67); }
}

// Run right, and jump where the arc of coins begins.
fn replay(world: World) -> Input {
    let h = world.hero;
    return Input { x: 1, jump: h.ground && h.x >= 70 && h.x < 72 };
}

fn step(ctrl: Pad, magnet: f64) {
    var h .= w.hero;
    h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
    if ctrl.jump_pressed && h.ground { h.vy = -JUMP; }
    h.vy += GRAVITY * STEP;
    move_body(h, LEVEL[..], STEP);
    if h.x > 168 { h.x = -6; }

    let t = sim_time();
    let cx = h.x;
    let cy = h.y - 11;
    for i in w.n {
        if t < w.coins[i].back { continue; }
        let dx = cx - w.coins[i].x;
        let dy = cy - w.coins[i].y;
        let d = hypot(dx, dy);
        if d < HIT {
            // The whole rule: the coin is gone and the counter goes up.
            w.coins[i].got = t;
            w.coins[i].back = t + RESPAWN;
            w.combo = if t - w.last < CHAIN { min(w.combo + 1, 8) } else { 1 };
            w.last = t;
            w.total = w.total + 1;
        } else if d < magnet {
            // Magnet: the nearer the runner, the harder the pull, so a near miss still lands.
            let m = min(d, (50 + 260 * (1 - d / magnet)) * STEP);
            w.coins[i].x = w.coins[i].x + dx / d * m;
            w.coins[i].y = w.coins[i].y + dy / d * m;
        }
    }
    if h.y > 140 { setup(); }
}

// Tiny 3 by 5 pixel digits, packed row by row.
let DIGITS = [0x7B6F, 0x2C97, 0x73E7, 0x73CF, 0x5BC9, 0x79CF, 0x79EF, 0x7249, 0x7BEF, 0x7BCF];
let PLUS = 0x5D0;

fn glyph(mask: i64, x: f64, y: f64, s: f64, color: const u8[:]) {
    for r in 5 {
        for c in 3 {
            if ((mask >> (14 - (r * 3 + c))) & 1) == 1 {
                rect(x + c * s, y + r * s, s, s, color);
            }
        }
    }
}

fn number_text(n: i64, x: f64, y: f64, s: f64, color: const u8[:]) {
    let count = if n >= 100 { 3 } else if n >= 10 { 2 } else { 1 };
    var v = n;
    for i in count {
        glyph(DIGITS[v % 10], x + 4.0 * s * (count - 1 - i), y, s, color);
        v = v / 10;
    }
}

fn draw_coin(x: f64, y: f64, spin: f64, size: f64) {
    // A spinning coin is a squeezed ellipse: its width follows |cos|.
    let rw = (0.25 + 0.75 * abs(cos(spin))) * 3.4 * size;
    ell(x, y, rw + 0.9, 4.0 * size + 0.9, INK);
    ell(x, y, rw, 4.0 * size, SUN);
    ell(x, y, rw * 0.5, 2.8 * size, GOLD);
}

// A coin that waits: it bobs, spins and glints, so it reads as something to take.
fn draw_waiting(i: i64, t: f64) {
    let c = w.coins[i];
    var size = 1.0;
    if c.got > -90 { size = clamp((t - c.back) / 0.15, 0.0, 1.0); }
    if size <= 0 { return; }
    let y = c.y + 1.2 * sin(t * 4 + i * 0.7);
    draw_coin(c.x, y, t * 5 + i * 0.5, size);
    let glint = (t * 0.9 + i * 0.37) % 1.0;
    if glint < 0.12 { cross(c.x + 1, y - 2, WHITE, 2.5 * size); }
}

// What a taken coin leaves behind, each part a pure function of the time since the grab.
fn draw_pickup(i: i64, t: f64, pop: bool, plus: bool, fly: bool) {
    let c = w.coins[i];
    let a = t - c.got;
    if a < 0 { return; }
    if pop && a < 0.22 {
        // The coin swells and fades, a ring opens, and sparks fly off.
        if a < POP {
            let u = a / POP;
            save();
            translate(c.x, c.y);
            scale(1 + 0.9 * u, 1 + 0.9 * u);
            opacity(1 - u);
            draw_coin(0, 0, 0, 1);
            restore();
            opacity(1);
        }
        let r = a / 0.22;
        opacity(1 - r);
        ring(c.x, c.y, 3 + 9 * r, WHITE);
        for k in 6 {
            let ang = k * PI / 3 + 0.4;
            let from = 4 + 9 * r;
            line(c.x + cos(ang) * from, c.y + sin(ang) * from,
                 c.x + cos(ang) * (from + 3 * (1 - r)), c.y + sin(ang) * (from + 3 * (1 - r)), if k % 2 == 0 { WHITE } else { SUN });
        }
        opacity(1);
    }
    if plus && a < FLOAT {
        // The receipt: "+1" rises from the spot and fades.
        let u = a / FLOAT;
        let lift = 1 - (1 - u) * (1 - u);
        let ty = c.y - 7 - 12 * lift;
        opacity(clamp((1 - u) * 2.5, 0.0, 1.0));
        glyph(PLUS, c.x - 4 + 1, ty + 1, 1, INK);
        glyph(DIGITS[1], c.x + 1, ty + 1, 1, INK);
        glyph(PLUS, c.x - 4, ty, 1, WHITE);
        glyph(DIGITS[1], c.x, ty, 1, SUN);
        opacity(1);
    }
    if fly && a < FLY {
        // The destination: the coin flies to the counter, so the eye learns where the score lives.
        let u = a / FLY;
        let e = u * u;
        let fx = mix_value(c.x, COUNTER_X, e);
        let fy = mix_value(c.y, COUNTER_Y, e) - 14 * sin(PI * u) * (1 - u);
        let ex = mix_value(c.x, COUNTER_X, max(0.0, u - 0.12) * max(0.0, u - 0.12));
        let ey = mix_value(c.y, COUNTER_Y, max(0.0, u - 0.12) * max(0.0, u - 0.12)) - 14 * sin(PI * max(0.0, u - 0.12)) * (1 - max(0.0, u - 0.12));
        line(ex, ey, fx, fy, GOLD);
        draw_coin(fx, fy, a * 20, 0.75);
    }
}

export "pickup-feedback" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let pop = toggle("pop");
    let plus = toggle("plus");
    let fly = toggle("fly");
    let pitch = toggle("pitch");
    let magnet = number_control("magnet", 20);
    let steps, reset = advance(time, dt, LOOP);
    if reset { setup(); }
    for i in steps {
        step(tick(replay(w)), magnet);
    }
    let t = sim_time();

    draw_image("bg/sunmeadow.webp");
    draw_solids(LEVEL[..], "turf");
    for i in w.n {
        if t >= w.coins[i].back { draw_waiting(i, t); }
    }
    draw_body(w.hero, "courier-tail");
    for i in w.n {
        draw_pickup(i, t, pop, plus, fly);
    }

    // The counter. With the fly layer it only counts coins that have arrived, then bumps.
    var shown = w.total;
    var bump = 1.0;
    if fly {
        for i in w.n {
            let a = t - w.coins[i].got;
            if a >= 0 && a < FLY { shown = shown - 1; }
            let q = (a - FLY) / 0.25;
            if q >= 0 && q < 1 { bump = max(bump, 1 + 0.5 * (1 - q) * (1 - q)); }
        }
    }
    save();
    translate(COUNTER_X + 10, COUNTER_Y);
    scale(bump, bump);
    rect(-17, -7.5, 34, 15, INK);
    draw_coin(-10, 0, 0, 0.9);
    number_text(shown % 1000, -3, -5, 2, WHITE);
    restore();

    // The streak: a note climbs one step per quick grab and falls back when you pause.
    if pitch {
        let level = if t - w.last < CHAIN { w.combo } else { 0 };
        rect(76, 2, 36, 21, INK);
        for i in 8 {
            let top = 20.0 - 2 - i;
            rect(79 + 4 * i, top, 3, 2 + i, if i < level { SUN } else { STONE2 });
        }
        if level > 0 {
            let nx = 80.5 + 4 * (level - 1);
            let ny = 16.0 - level;
            rect(nx + 1.2, ny - 5, 1, 5, WHITE);
            ell(nx, ny, 1.8, 1.3, WHITE);
        }
    }
    signal_jump(clock.prev.jump);
}
