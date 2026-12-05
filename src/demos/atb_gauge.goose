namespace atb_gauge_lesson;
import stage;
import kit;
import std;
import math;

// Active Time Battle. Every fighter owns a gauge that fills at a rate set by its speed.
// A full gauge means "your turn". The gauge is the only clock a fighter needs: no turn order
// list, just whoever fills up first acts first. The gauge restarts at zero after the turn.
// A hero whose gauge is full opens a menu. In active mode the others keep filling while you
// choose, so thinking costs time. In wait mode every gauge stops while a menu is open.

let LOOP = 40.0;
let CHOOSE = 1.1;     // seconds the autopilot takes to pick a command
let ACT = 0.55;       // length of one attack animation
let HIT = 0.25;       // moment in the animation when the damage lands

// Gauge fill per second at speed 1.
fn base_rate(i: i64) -> f64 {
    if i == 0 { return 0.26; }
    if i == 1 { return 0.20; }
    if i == 2 { return 0.23; }
    if i == 3 { return 0.17; }
    return 0.21;
}
fn name(i: i64) -> const u8[:] {
    if i == 0 { return "Knight"; }
    if i == 1 { return "Scout"; }
    if i == 2 { return "Mage"; }
    if i == 3 { return "Slime"; }
    return "Ghost";
}
fn command(c: i64) -> const u8[:] {
    if c == 0 { return "Attack"; }
    if c == 1 { return "Skill"; }
    if c == 2 { return "Heal"; }
    return "Strike";
}
fn foot_x(i: i64) -> f64 {
    if i == 0 { return 128.0; }
    if i == 1 { return 145.0; }
    if i == 2 { return 108.0; }
    if i == 3 { return 28.0; }
    return 48.0;
}
fn foot_y(i: i64) -> f64 {
    if i == 0 { return 52.0; }
    if i == 1 { return 60.0; }
    if i == 2 { return 70.0; }
    if i == 3 { return 52.0; }
    return 66.0;
}

struct Fighter {
    gauge: f64 = 0, hp: f64 = 100, state: i64 = 0,   // 0 filling, 1 ready for a command, 2 acting
    t: f64 = 0, target: i64 = 0, cmd: i64 = 0, landed: bool = false,
    ready: f64 = 0, flash: f64 = 9, pop: f64 = 0, pop_age: f64 = 9,
}
struct Entry { who: i64 = 0, cmd: i64 = 0, tgt: i64 = 0, amount: f64 = 0 }

struct World {
    f: Fighter[5] = [Fighter {}; 5],
    menu: i64 = -1,       // the hero whose menu is open, or -1
    menu_t: f64 = 0,
    n: i64 = 0,           // actions taken so far
    fx: f64 = 0,
    log: Entry[4] = [Entry {}; 4],
    logged: i64 = 0,
}
var w = World {};

fn start(i: i64) {
    let n = w.n;
    w.n = n + 1;
    w.f[i].state = 2;
    w.f[i].t = 0;
    w.f[i].landed = false;
    if i < 3 {
        w.f[i].cmd = n % 3;
        w.f[i].target = 3 + n % 2;
        if n % 3 == 2 { w.f[i].target = i; }
    } else {
        w.f[i].cmd = 3;
        w.f[i].target = (n * 7 + 1) % 3;
    }
}

// The damage lands in the middle of the animation.
fn land(i: i64) {
    let n = w.n * 37 + i * 11;
    var amount = 8.0 + (n % 9);
    let c = w.f[i].cmd;
    let t = w.f[i].target;
    if c == 1 { amount = amount * 1.6; }
    if c == 2 {
        w.f[t].hp = min(100.0, w.f[t].hp + 25);
        amount = -25.0;
    } else {
        w.f[t].hp = w.f[t].hp - amount;
        if w.f[t].hp <= 0 { w.f[t].hp = 100; }
        w.f[t].flash = 0;
    }
    w.f[t].pop = amount;
    w.f[t].pop_age = 0;
    w.log[w.logged % 4] = Entry { i, c, t, amount };
    w.logged = w.logged + 1;
}

fn step(wait: bool, speed: f64) {
    w.fx = w.fx + STEP;
    // Wait mode: the clock stops while a menu is open.
    let k = if wait && w.menu >= 0 { 0.0 } else { STEP };
    for i in 5 {
        w.f[i].flash = w.f[i].flash + STEP;
        w.f[i].pop_age = w.f[i].pop_age + STEP;
        if w.f[i].state == 0 {
            let rate = base_rate(i) * (if i == 0 { speed } else { 1.0 });
            w.f[i].gauge = min(1.0, w.f[i].gauge + rate * k);
            if w.f[i].gauge >= 1.0 {
                // Enemies act the moment they fill. Heroes wait for a command.
                if i >= 3 {
                    start(i);
                } else {
                    w.f[i].state = 1;
                    w.f[i].ready = w.fx;
                }
            }
        } else if w.f[i].state == 2 {
            w.f[i].t = w.f[i].t + k;
            if !w.f[i].landed && w.f[i].t >= HIT {
                w.f[i].landed = true;
                land(i);
            }
            if w.f[i].t >= ACT {
                w.f[i].state = 0;
                w.f[i].gauge = 0;
            }
        }
    }
    // One menu at a time: the hero who filled first.
    if w.menu < 0 {
        var best = 9.0e9;
        for i in 3 {
            if w.f[i].state == 1 && w.f[i].ready < best {
                best = w.f[i].ready;
                w.menu = i;
                w.menu_t = 0;
            }
        }
    } else {
        w.menu_t = w.menu_t + STEP;
        if w.menu_t >= CHOOSE {
            start(w.menu);
            w.menu = -1;
        }
    }
}

fn hero_costume(i: i64) -> const u8[:] {
    if i == 0 { return "knight"; }
    if i == 1 { return "runner"; }
    return "director";
}
fn hero_pal(i: i64) -> const u8[:] {
    if i == 0 { return "base"; }
    if i == 1 { return "moss"; }
    return "sky";
}

// Where a fighter is drawn: it lunges toward its target during the animation.
fn lunge(i: i64) -> f64 {
    if w.f[i].state != 2 { return 0.0; }
    let p = clamp(w.f[i].t / ACT, 0.0, 1.0);
    let tx = foot_x(w.f[i].target);
    if w.f[i].cmd == 2 { return 0.0; }
    return (tx - foot_x(i)) * 0.5 * sin(PI * p);
}

fn gauge_bar(x: f64, y: f64, width: f64, height: f64, gauge: f64, ready: bool) {
    rect(x - 0.6, y - 0.6, width + 1.2, height + 1.2, "#05060f");
    rect(x, y, width, height, "#1a2040");
    let on = ready && (w.fx * 6) % 1.0 < 0.5;
    let c = if ready { if on { WHITE } else { GOLD } } else { SKY };
    rect(x, y, width * gauge, height, c);
}

fn blob(i: i64) {
    let x = foot_x(i) + lunge(i);
    let y = foot_y(i);
    let squash = sin(w.fx * 4 + i * 2) * 0.6;
    let body = if i == 3 { "#8fe388" } else { "#b79bff" };
    let dark = if i == 3 { "#2e6b4a" } else { "#4a3a8a" };
    let h = 7.5 - squash;
    let wd = 9.5 + squash;
    opacity(0.45);
    ell(x, y + 1, wd, 2, "#000000");
    opacity(1);
    ell(x, y - h + 1, wd, h, dark);
    ell(x, y - h, wd - 1.2, h - 1.2, body);
    ell(x - 3, y - h - 1, 1.6, 2.2, WHITE);
    ell(x + 3, y - h - 1, 1.6, 2.2, WHITE);
    ell(x - 3.4, y - h - 0.6, 0.8, 1.2, INK);
    ell(x + 2.6, y - h - 0.6, 0.8, 1.2, INK);
    if w.f[i].flash < 0.2 {
        opacity(1 - w.f[i].flash / 0.2);
        ell(x, y - h + 1, wd, h, WHITE);
        opacity(1);
    }
    // Health and gauge under the enemy.
    rect(x - 9, y + 4, 18, 1.5, "#2a1020");
    rect(x - 9, y + 4, 18 * w.f[i].hp / 100, 1.5, RED);
    gauge_bar(x - 9, y + 7, 18, 2.5, w.f[i].gauge, w.f[i].state > 0);
}

fn hero(i: i64) {
    let x = foot_x(i) + lunge(i);
    let y = foot_y(i);
    let pose = if w.f[i].state == 2 { if w.f[i].t < HIT { BRACE } else { REACH } } else { STAND };
    var shake = 0.0;
    if w.f[i].flash < 0.2 { shake = sin(w.f[i].flash * 90) * 1.2; }
    opacity(0.45);
    ell(x, y, 7, 1.5, "#000000");
    opacity(1);
    var bob = 0.0;
    if w.f[i].state == 1 { bob = -abs(sin(w.fx * 7)) * 2; }
    actor(x + shake, y + bob, pose, 2, hero_pal(i), hero_costume(i), true);
    if w.f[i].flash < 0.2 {
        opacity(1 - w.f[i].flash / 0.2);
        actor(x + shake, y, pose, 2, "white", hero_costume(i), true);
        opacity(1);
    }
    if w.f[i].state == 1 {
        let ay = y - 28 + bob;
        quad(x - 3, ay, x + 3, ay, x, ay + 4, x, ay + 4, GOLD);
    }
}

fn pop_number(i: i64) {
    let age = w.f[i].pop_age;
    if age > 0.9 { return; }
    let x = foot_x(i);
    let y = foot_y(i) - 30 - age * 8;
    let heal = w.f[i].pop < 0;
    label_number(abs(w.f[i].pop), 0, x, y, if heal { MOSS } else { WHITE }, 6, 1);
}

fn menu_box() {
    if w.menu < 0 { return; }
    let x = 62.0;
    let y = 17.0;
    opacity(0.85);
    rect(x, y, 34, 30, "#0b1030");
    opacity(1);
    box(x, y, 34, 30, SKY);
    label(name(w.menu), x + 3, y + 2, GOLD, 4);
    let pick = w.f[w.menu].cmd;
    // The cursor drifts down to the command the autopilot has already decided on.
    let cursor = if w.menu_t < 0.5 { 0 } else { pick };
    // The command shown is the one the hero will use next.
    for c in 3 {
        label(command(c), x + 8, y + 9 + c * 6.5, if c == cursor { WHITE } else { "#7b83b8" }, 4);
    }
    rect(x + 3, y + 10 + cursor * 6.5, 2.4, 2.4, GOLD);
    rect(x + 2, y + 27, 30 * w.menu_t / CHOOSE, 1.2, "#3a4a8a");
}

export "atb-gauge" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let speed = number_control("speed", 1.0);
    let wait = toggle("wait");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        tick(Input {});
        step(wait, speed);
    }

    artwork("cave");
    opacity(0.55);
    rect(0, 0, 160, 100, "#080b1c");
    opacity(1);

    // Back row first so nearer fighters draw on top.
    blob(3);
    blob(4);
    hero(0);
    hero(1);
    hero(2);
    for i in 5 { pop_number(i); }
    menu_box();

    // Mode tag.
    let frozen = wait && w.menu >= 0;
    label(if wait { "WAIT MODE" } else { "ACTIVE MODE" }, 3, 3, if wait { MINT } else { GOLD }, 4);
    if frozen { label("time stopped", 3, 8.5, MINT, 4); }

    // The party panel and the turn log.
    opacity(0.8);
    rect(0, 76, 160, 24, "#05060f");
    opacity(1);
    for i in 3 {
        let y = 78.5 + i * 7.2;
        label(name(i), 3, y, WHITE, 4);
        label_number(w.f[i].hp, 0, 36, y, "#9aa0c8", 4, 2);
        gauge_bar(40, y + 0.5, 36, 3.6, w.f[i].gauge, w.f[i].state == 1);
    }
    line(80, 77, 80, 99, LINE);
    label("Turn log", 84, 77, "#7b83b8", 3.6);
    for r in 4 {
        let idx = w.logged - 1 - r;
        if idx >= 0 {
            let e = w.log[idx % 4];
            let y = 82.0 + r * 4.6;
            let c = if r == 0 { WHITE } else { "#8890c0" };
            label(name(e.who), 84, y, c, 3.8);
            label(command(e.cmd), 106, y, c, 3.8);
            label_number(abs(e.amount), 0, 157, y, if e.amount < 0 { MOSS } else { c }, 3.8, 2);
        }
    }
}
