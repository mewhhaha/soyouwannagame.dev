namespace regenerating_shield_lesson;
import stage;
import kit;
import std;
import math;

// Two bars. Damage empties the shield first, then the health under it. A timer records the
// moment of the last hit; once it has been quiet for `delay` seconds the shield refills by
// itself. Health never does. That one rule turns a fight into bursts: step out, take hits,
// get behind cover, wait, go again.

let LOOP = 12.0;
let SHIELD = 60.0;
let VITAL = 40.0;      // health under the shield
let PLAIN = 100.0;     // the same total, as one bar
let HIT = 15.0;        // damage of one bolt
let RUN = 60.0;
let BOLT = 150.0;
let EVERY = 0.3;      // seconds between the enemy's shots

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

    // The arena: the gunman, the wall, and the player.
    rect(0, 0, 160, 70, "#10141c");
    for k in 8 {
        line(0, k * 10 + 5, 160, k * 10 + 5, "#161b26");
    }
    rect(WALL.x, WALL.y, WALL.w, WALL.h, STONE2);
    rect(WALL.x, WALL.y, WALL.w, 2, STONE);
    let eflare = w.t - w.eflash < 0.06;
    rect(GUN_X - 4, GUN_Y - 5, 9, 10, if w.t - w.eflash < 0.1 && w.eflash > 0 { WHITE } else { "#c8506a" });
    rect(GUN_X - 9, GUN_Y - 1.2, 6, 2.4, "#7a2e40");
    if eflare { ell(GUN_X - 10, GUN_Y, 2.5, 2.5, SUN); }

    for i in 8 {
        let age = w.t - w.sparks[i].born;
        if age >= 0 && age < 0.2 {
            opacity(1 - age / 0.2);
            ell(w.sparks[i].x, w.sparks[i].y, 1 + age * 14, 1 + age * 14, SUN);
            opacity(1);
        }
    }
    for i in 24 {
        let b = w.bolts[i];
        if b.live {
            let len = hypot(b.vx, b.vy);
            line(b.x, b.y, b.x - b.vx / len * 6, b.y - b.vy / len * 6, if b.mine { SUN } else { PINK });
            ell(b.x, b.y, 1.4, 1.4, WHITE);
        }
    }

    let alive = w.down < 0;
    let hit = w.t - w.flash < 0.12;
    if alive && w.shield > 0 {
        opacity(0.25 + 0.6 * w.shield / SHIELD);
        ring(w.x, w.y, 6.5, if hit { WHITE } else { MINT });
        opacity(1);
    }
    ell(w.x, w.y, 3.5, 3.5, if !alive { "#6d7299" } else if hit { WHITE } else { SKY });
    line(w.x, w.y, w.x + 6, w.y + (GUN_Y - w.y) * 0.06, "#d8defa");
    if !alive { label("down", w.x, w.y + 6, RED, 5, 1); }

    // The bars. With the shield off it is one plain bar of the same total.
    let waiting = w.t - w.last_hit < delay;
    let full = w.shield >= SHIELD - 0.01;
    if w.regen {
        rect(100, 5, 56, 6, "#1b1b22");
        rect(101, 6, 54 * w.shield / SHIELD, 4, if !waiting && !full { WHITE } else { MINT });
        rect(100, 13, 56, 6, "#1b1b22");
        rect(101, 14, 54 * w.health / VITAL, 4, RED);
        label("shield", 98, 5.5, MINT, 4, 2);
        label("health", 98, 13.5, RED, 4, 2);
        if !full && alive { label(if waiting { "waiting" } else { "recharging" }, 156, 21, "#8d93b8", 4, 2); }
    } else {
        rect(100, 5, 56, 6, "#1b1b22");
        rect(101, 6, 54 * w.health / PLAIN, 4, RED);
        label("health", 98, 5.5, RED, 4, 2);
    }

    // Shield and health over time, stacked, so the bursts show.
    rect(0, 72, 160, 28, BG2);
    for i in 148 {
        if i <= w.upto {
            let hh = w.health_log[i] * 0.24;
            let ss = w.shield_log[i] * 0.24;
            rect(6 + i, 96 - hh, 1.05, hh, "#e0505f");
            rect(6 + i, 96 - hh - ss, 1.05, ss, "#4fc7b4");
        }
    }
    line(6, 96.5, 154, 96.5, "#3a4260");
    signal_jump(clock.prev.jump);
}
