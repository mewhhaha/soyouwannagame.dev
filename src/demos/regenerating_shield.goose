namespace regenerating_shield_lesson;
import stage;
import kit;
import std;
import math;

// Damage empties the shield first, then the health underneath. Every hit restarts a timer.
// Stay out of trouble for `delay` seconds and the shield fills up again. Health never does.

let LOOP = 12.0;
let SHIELD = 60.0;
let VITAL = 40.0;      // health under the shield
let PLAIN = 100.0;     // the same total, as one bar
let HIT = 15.0;        // damage of one bolt
let RUN = 60.0;
let BOLT = 150.0;
let EVERY = 0.3;       // seconds between the enemy's shots

// The wall, the two places the player stands, and the gunman.
let WALL = Solid { 66, 24, 8, 28 };
let SAFE_X = 46.0;
let SAFE_Y = 38.0;
let OPEN_Y = 10.0;
let GUN_X = 138.0;
let GUN_Y = 36.0;

struct Bolt { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, live: bool = false, mine: bool = false }
struct Spark { x: f64 = 0, y: f64 = 0, born: f64 = -9 }
struct World {
    x: f64 = SAFE_X, y: f64 = SAFE_Y,
    shield: f64 = SHIELD, health: f64 = VITAL,
    regen: bool = true,
    last_hit: f64 = -99, down: f64 = -1, flash: f64 = -9, eflash: f64 = -9,
    fire: f64 = 0.1, shoot: f64 = 0,
    bolts: Bolt[24] = [Bolt {}; 24], head: i64 = 0,
    sparks: Spark[8] = [Spark {}; 8], spark_head: i64 = 0,
    t: f64 = 0,
    shield_log: f64[148] = [0.0; 148], health_log: f64[148] = [0.0; 148], upto: i64 = 0,
}
var w = World {};

fn start(regen: bool) {
    w = World {};
    w.regen = regen;
    w.shield = if regen { SHIELD } else { 0.0 };
    w.health = if regen { VITAL } else { PLAIN };
}

fn add_bolt(x: f64, y: f64, vx: f64, vy: f64, mine: bool) {
    w.bolts[w.head] = Bolt { x, y, vx, vy, true, mine };
    w.head = (w.head + 1) % 24;
}
fn add_spark(x: f64, y: f64) {
    w.sparks[w.spark_head] = Spark { x, y, w.t };
    w.spark_head = (w.spark_head + 1) % 8;
}

// The trick: damage goes to the shield first, and every hit restarts the wait.
fn hurt(amount: f64) {
    let soaked = min(w.shield, amount);
    w.shield -= soaked;
    w.health = max(0.0, w.health - (amount - soaked));
    w.last_hit = w.t;
    w.flash = w.t;
    if w.health <= 0 && w.down < 0 { w.down = w.t; }
}

// Nobody playing: step out for a while, get back behind the wall, wait, step out again.
fn pilot() -> Input {
    let t = w.t;
    let open = (t > 0.8 && t < 2.9) || (t > 7.5 && t < 9.6);
    let goal = if open { OPEN_Y } else { SAFE_Y };
    let gap = goal - w.y;
    if abs(gap) < 1.0 { return Input {}; }
    return Input { y: sign(gap) };
}

fn step(ctrl: Pad, delay: f64, rate: f64) {
    let alive = w.down < 0;
    if alive {
        w.x = clamp(w.x + ctrl.x * RUN * STEP, 6.0, 62.0);
        w.y = clamp(w.y + ctrl.y * RUN * STEP, 6.0, 64.0);
    }

    // The gunman shoots at wherever you are standing when he fires.
    w.fire -= STEP;
    if w.fire <= 0 {
        w.fire += EVERY;
        let dx = w.x - GUN_X;
        let dy = w.y - GUN_Y;
        let len = hypot(dx, dy);
        add_bolt(GUN_X - 5, GUN_Y, dx / len * BOLT, dy / len * BOLT, false);
        w.eflash = w.t;
    }
    // You shoot back whenever you can see him.
    w.shoot -= STEP;
    if alive && w.y < 22 && w.shoot <= 0 {
        w.shoot = 0.3;
        let dx = GUN_X - w.x;
        let dy = GUN_Y - w.y;
        let len = hypot(dx, dy);
        add_bolt(w.x + 4, w.y, dx / len * 200, dy / len * 200, true);
    }

    for i in 24 {
        if w.bolts[i].live {
            let b = w.bolts[i];
            let nx = b.x + b.vx * STEP;
            let ny = b.y + b.vy * STEP;
            w.bolts[i].x = nx;
            w.bolts[i].y = ny;
            let in_wall = nx > WALL.x && nx < WALL.x + WALL.w && ny > WALL.y && ny < WALL.y + WALL.h;
            if in_wall {
                w.bolts[i].live = false;
                add_spark(nx, ny);
            } else if b.mine && nx > GUN_X - 5 {
                w.bolts[i].live = false;
                w.eflash = w.t;
            } else if !b.mine && alive && hypot(nx - w.x, ny - w.y) < 4.5 {
                w.bolts[i].live = false;
                hurt(HIT);
            } else if nx < 0 || nx > 160 || ny < 0 || ny > 70 {
                w.bolts[i].live = false;
            }
        }
    }

    // The other half of the trick: a quiet spell and the shield comes back.
    if w.regen && alive && w.t - w.last_hit >= delay {
        w.shield = min(SHIELD, w.shield + rate * STEP);
    }
    w.t += STEP;
    let col = min(147, floor(w.t / LOOP * 148) as i64);
    w.shield_log[col] = w.shield;
    w.health_log[col] = w.health;
    w.upto = col;
}

// ---- drawing ----

fn corridor(t: f64) {
    shape3(BLOCK, 80, 36, -4, 230, 130, 5, "#1f2746");
    for i in 84 {
        let x = i % 14 * 13 - 4.0;
        let y = i / 14 * 13 - 1.0;
        shape3(BLOCK, x, y, -1, 12.6, 12.6, 2, if (i % 14 + i / 14) % 2 == 0 { "#8d9cc4" } else { "#7d8cb6" }, GRAIN);
    }
    // The back wall, with windows on the stars.
    shape3(BLOCK, 80, -10, 9, 200, 6, 18, "#5c6a98", GRAIN);
    for i in 8 {
        let x = 4 + i * 22.0;
        shape3(ROUND, x, -7.2, 10, 15, 1.6, 9, "#10183a", METAL);
        for k in 3 { shape3(GEM, x - 5 + 10 * scenic_seed(i * 3 + k), -6.2, 7 + 6 * scenic_seed(i * 5 + k), 0.9, 0.5, 0.9, "#ffffff", NEON); }
        shape3(BLOCK, x + 11, -6.4, 9, 3.4, 2.4, 18, "#7988ba", METAL);
        shape3(BLOCK, x + 11, -5, 9, 0.8, 0.6, 12, "#63e6ff", NEON);
    }
    for i in 5 { shape3(BLOCK, 8 + i * 36.0, 62, 0.1, 16, 1, 0.4, "#63e6ff", NEON); }
    // The wall you hide behind.
    let x = WALL.x + WALL.w / 2;
    let y = WALL.y + WALL.h / 2;
    shape3(BLOCK, x, y, 7, WALL.w, WALL.h, 15, "#b3bfde", GRAIN);
    shape3(BLOCK, x, y, 14.8, WALL.w + 1.4, WALL.h + 1.4, 1.6, "#e1e8f8");
    for k in 4 { shape3(BLOCK, x, WALL.y + 4 + k * 6.7, 16, 5, 3, 0.6, if k % 2 == 0 { "#ffb545" } else { "#39426c" }); }
    shape3(BLOCK, x, WALL.y + WALL.h + 0.3, 6, 3, 0.6, 9, "#63e6ff", NEON);
}

fn turret(t: f64) {
    let kick = clamp(1 - (t - w.eflash) / 0.12, 0.0, 1.0);
    let a = atan2(w.y - GUN_Y, w.x - GUN_X);
    shape3(DRUM, GUN_X, GUN_Y, 1.2, 20, 20, 3, "#4a2f78", METAL);
    hoop3(GUN_X, GUN_Y, 2.8, 9, 0.5, "#ff6ae0", NEON);
    push3(GUN_X, GUN_Y, 8 + 0.6 * sin(t * 3), a);
    shape3(BALL, -kick, 0, 0, 13, 13, 11, "#8a4fd0", METAL);
    shape3(BALL, 4.4 - kick, 0, 1, 6, 6, 6, "#ffd2f6", NEON);
    for s in 2 {
        let side = s * 2 - 1.0;
        shape3(WEDGE, -2, side * 8, 2, 11, 6, 2.4, "#6a3bb0", METAL, 0.5 * side);
        rod3(-1 - kick * 2, side * 5, -1, 11 - kick * 3, side * 3, -1, 1.2, "#3c2468", METAL);
    }
    if kick > 0.4 { shape3(GEM, 13, 0, 0, 7, 7, 7, "#ffb6f4", NEON, t * 40); }
    pop3();
}

// The shield is a cage of hexagons that brightens with its charge.
fn shield_cage(x: f64, y: f64, full: f64, c: const u8[:], t: f64) {
    let thick = 0.14 + 0.3 * full;
    for ring in 3 {
        let up = 0.25 + ring * 0.45;
        let r = 10.5 * cos(up);
        let z = 7 + 10.5 * sin(up);
        let turn = t * (0.6 + 0.2 * ring);
        for k in 6 {
            let a = turn + k * PI / 3;
            let b = a + PI / 3;
            rod3(x + r * cos(a), y + r * sin(a), z, x + r * cos(b), y + r * sin(b), z, thick, c, NEON);
            if ring < 2 {
                let up2 = up + 0.45;
                let r2 = 10.5 * cos(up2);
                let a2 = t * (0.8 + 0.2 * ring) + k * PI / 3;
                rod3(x + r * cos(a), y + r * sin(a), z, x + r2 * cos(a2), y + r2 * sin(a2), 7 + 10.5 * sin(up2), thick * 0.7, c, NEON);
            }
        }
    }
    hoop3(x, y, 0.8, 10.5, thick * 1.4, c, NEON);
}

fn soldier(alive: bool, hit: bool, t: f64) {
    push3(w.x, w.y, if alive { 0.0 } else { 3.0 }, 0.35 * atan2(GUN_Y - w.y, GUN_X - w.x), 0, if alive { 0.0 } else { -PI / 2 }, 0.98);
    let coat = if hit { "#ffffff" } else if alive { "#4f9a5c" } else { "#6a7080" };
    scout3((w.x + w.y) * 0.5, coat, if hit { "#ffffff" } else if alive { "#6fc07a" } else { "#858b9c" }, true);
    carbine3();
    shape3(ROUND, 4, 0, 11, 1.6, 6, 3.4, "#ffc445", METAL);
    pop3();
}

export "regenerating-shield" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let regen = toggle("regen");
    let delay = number_control("delay", 3);
    let rate = number_control("rate", 40);
    let steps, reset = advance(time, dt, LOOP);
    if reset || regen != w.regen { start(regen); }
    for i in steps {
        if playing() && w.t >= LOOP { start(regen); }
        step(tick(pilot()), delay, rate);
    }

    let t = w.t;
    let alive = w.down < 0;
    let hit = t - w.flash < 0.13;
    let waited = t - w.last_hit;
    let waiting = waited < delay;
    let charging = w.regen && alive && !waiting && w.shield < SHIELD - 0.01;
    let c = if hit { "#ffffff" } else if charging { "#ffe06a" } else { "#5ce9ff" };

    scene3(time, 0, 1.0, 0.94, "#141a3a", "#1c2350", 80, 47, 0, 420);
    night3(0.66);
    corridor(time);
    turret(t);
    soldier(alive, hit, t);
    torch3(GUN_X, GUN_Y, 14, 0, 2 * PI, 42, "#ff5fe0", 1.0);
    if alive && w.shield > 0 {
        shield_cage(w.x, w.y, w.shield / SHIELD, c, time);
        torch3(w.x, w.y, 14, 0, 2 * PI, 34, c, 0.6 + w.shield / SHIELD);
        if charging {
            let u = (time * 1.6) % 1.0;
            hoop3(w.x, w.y, 1 + 16 * u, 11 + 2 * u, 0.6 * (1 - u), "#ffe06a", NEON);
        }
    } else if alive {
        // Nothing left to stop the next one.
        for k in 5 {
            let a = k * 1.3 + floor(time * 14) * 2.1;
            rod3(w.x + 5 * cos(a), w.y + 5 * sin(a), 5 + k * 2, w.x + 9 * cos(a + 0.4), w.y + 9 * sin(a + 0.4), 7 + k * 2, 0.24, "#ff7a6a", NEON);
        }
        torch3(w.x, w.y, 14, 0, 2 * PI, 26, "#ff5a4a", 0.6 + 0.4 * sin(time * 12));
    }
    for i in 24 {
        let b = w.bolts[i];
        if !b.live { continue; }
        let len = max(hypot(b.vx, b.vy), 0.001);
        let ink = if b.mine { "#ffe07a" } else { "#ff62de" };
        rod3(b.x, b.y, 7.5, b.x - b.vx / len * 9, b.y - b.vy / len * 9, 7.5, if b.mine { 0.45 } else { 0.9 }, ink, NEON);
        if !b.mine { shape3(GEM, b.x, b.y, 7.5, 3.6, 3.6, 3.6, "#ffffff", NEON, time * 20); }
    }
    for i in 8 {
        let age = t - w.sparks[i].born;
        if age < 0 || age > 0.25 { continue; }
        let u = age / 0.25;
        for k in 5 {
            let a = k * 1.25 + i;
            shape3(GEM, w.sparks[i].x + 2 + 8 * u * abs(cos(a)), w.sparks[i].y + 8 * u * sin(a), 8 + 6 * u * sin(k * 2.0), 2 * (1 - u), 2 * (1 - u), 2 * (1 - u), "#ffb6f4", NEON);
        }
    }
    finish3();

    // The two numbers, and the timer that every hit starts again.
    round_rect(3, 74, 60, 24, 2.4, "rgba(12,16,42,0.92)");
    let top = if w.regen { SHIELD } else { 0.0 };
    if w.regen {
        label("SHIELD", 6.5, 77, "#8df1ff", 4);
        round_rect(25, 77.2, 35, 3.8, 1.2, "#24305c");
        if w.shield > 2 { round_rect(25, 77.2, 35 * w.shield / top, 3.8, 1.2, c); }
        label("TIMER", 6.5, 91, "#ffe9a0", 4);
        round_rect(25, 91.2, 35, 3.8, 1.2, "#24305c");
        round_rect(25, 91.2, 35 * clamp(waited / max(delay, 0.001), 0.06, 1.0), 3.8, 1.2, if waiting { "#c9a24a" } else { "#ffe06a" });
    }
    label("HEALTH", 6.5, 84, "#ff9aa6", 4);
    round_rect(25, 84.2, 35, 3.8, 1.2, "#24305c");
    if w.health > 2 { round_rect(25, 84.2, 35 * w.health / (if w.regen { VITAL } else { PLAIN }), 3.8, 1.2, "#ff5a70"); }
    if !alive || (w.regen && w.shield < SHIELD - 0.01) {
        let text = if !alive { "DOWN" } else if waiting { "WAITING" } else { "RECHARGING" };
        let ink = if !alive { "#ff7a88" } else if waiting { "#ffffff" } else { "#ffe06a" };
        round_rect(115, 3, 42, 9, 2.4, "rgba(12,16,42,0.90)");
        label(text, 136, 5.3, ink, 4.6, 1);
    }

    // The last twelve seconds: shield stacked on health.
    round_rect(65, 74, 92, 24, 2.4, "rgba(12,16,42,0.92)");
    let slot = 86.0 / 148;
    for i in 148 {
        if i > w.upto { break; }
        let low = w.health_log[i] * 0.2;
        let high = w.shield_log[i] * 0.2;
        if low > 0.05 { rect(68 + i * slot, 96 - low, slot + 0.25, low, "#ff5a70"); }
        if high > 0.05 {
            rect(68 + i * slot, 96 - low - high, slot + 0.25, high, "#3cc9ea");
            rect(68 + i * slot, 96 - low - high, slot + 0.25, 0.9, "#c9f8ff");
        }
    }
    rect(68 + w.upto * slot, 75.5, 0.7, 20.5, "#ffffff");
}
