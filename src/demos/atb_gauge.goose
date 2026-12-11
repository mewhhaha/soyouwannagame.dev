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
    return "Wraith";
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

// Where a fighter is drawn: it lunges toward its target during the animation.
fn lunge(i: i64) -> f64 {
    if w.f[i].state != 2 { return 0.0; }
    let p = clamp(w.f[i].t / ACT, 0.0, 1.0);
    let tx = foot_x(w.f[i].target);
    if w.f[i].cmd == 2 { return 0.0; }
    return (tx - foot_x(i)) * 0.5 * sin(PI * p);
}

// ---- Final Fantasy IV silver-framed deep-blue gradient windows ----

fn ff_window(x: f64, y: f64, wd: f64, ht: f64) {
    // Drop shadow & dark outer bezel.
    opacity(0.65);
    round_rect(x + 0.8, y + 1.0, wd, ht, 2.2, "#02040d");
    opacity(1.0);
    round_rect(x - 0.8, y - 0.8, wd + 1.6, ht + 1.6, 2.2, "#070b1c");
    // Crisp bright white-silver outer frame.
    round_rect(x, y, wd, ht, 1.8, "#e6eeff");
    // Inner blue-silver double border trim.
    round_rect(x + 0.9, y + 0.9, wd - 1.8, ht - 1.8, 1.2, "#5982d8");
    // Classic FF IV deep royal-blue vertical gradient interior.
    grad_rect(x + 1.5, y + 1.5, wd - 3.0, ht - 3.0, "#1d3ea8", "#07103c");
    // Subtle top interior sheen.
    opacity(0.28);
    rect(x + 1.6, y + 1.6, wd - 3.2, 2.2, "#7ab0ff");
    opacity(1.0);
}

fn gauge_bar(x: f64, y: f64, width: f64, height: f64, gauge: f64, ready: bool) {
    round_rect(x - 0.7, y - 0.7, width + 1.4, height + 1.4, 1.0, "#050816");
    rect(x, y, width, height, "#0c1430");
    let on = ready && (w.fx * 7.0) % 1.0 < 0.5;
    let fill_w = max(0.0, width * gauge);
    if fill_w > 0.2 {
        if ready {
            grad_rect(x, y, fill_w, height, if on { "#fff8cc" } else { "#ffd24a" }, if on { "#ffe070" } else { "#d4881a" }, true);
        } else {
            grad_rect(x, y, fill_w, height, "#1e88e5", "#58f0ff", true);
        }
        // Crisp top specular highlight along the ATB bar.
        opacity(0.65);
        rect(x, y, fill_w, height * 0.35, "#ffffff");
        opacity(1.0);
    }
    box(x - 0.3, y - 0.3, width + 0.6, height + 0.6, if ready && on { "#fff6b0" } else { "#8cb0ee" });
}

// Party sheet: knight, scout, mage, wraith, slime and bat.
fn monster(i: i64) {
    let x = foot_x(i) + lunge(i);
    let y = foot_y(i);
    let pulse = sin(w.fx * 4 + i);
    let lift = if i == 3 { 0.0 } else { 3 + pulse * 1.8 };
    ell(x, y, 10, 2, "rgba(10,4,36,0.6)");
    draw_frame("sprites/party.webp", if i == 3 { 4 } else { 3 }, 0, 6, 1,
               x - 15, y - 30 - lift, 30, 30, i == 4);
    if w.f[i].flash < 0.2 {
        additive(true);
        radial_glow(x, y - 11, 14, WHITE, "#fff0");
        additive(false);
    }
    // Crisp HP and ATB gauge beneath the monster (kept cleanly above the bottom status window).
    round_rect(x - 10.0, y + 1.8, 20.0, 6.2, 1.0, "rgba(6,8,20,0.78)");
    rect(x - 9.0, y + 2.6, 18.0, 1.5, "#2a1020");
    grad_rect(x - 9.0, y + 2.6, 18.0 * w.f[i].hp / 100.0, 1.5, "#ff5568", "#c41e3a", true);
    gauge_bar(x - 9.0, y + 5.1, 18.0, 2.0, w.f[i].gauge, w.f[i].state > 0);
}

fn hero(i: i64) {
    let x = foot_x(i) + lunge(i);
    let y = foot_y(i);
    var shake = 0.0;
    if w.f[i].flash < 0.2 { shake = sin(w.f[i].flash * 90.0) * 1.4; }
    var bob = 0.0;
    if w.f[i].state == 1 { bob = -abs(sin(w.fx * 7.0)) * 2.0; }
    let hx = x + shake;
    let hy = y + bob;

    // Ground shadow + glowing golden ready aura ring when hero's ATB is full!
    opacity(0.48);
    ell(x, y + 0.6, 7.2, 1.8, "#02040d");
    opacity(1.0);
    if w.f[i].state == 1 {
        let pulse = 0.55 + 0.45 * sin(w.fx * 8.0);
        additive(true);
        opacity(0.5 * pulse);
        radial_glow(x, y - 1.0, 10.0, "#ffe46b", "#00000000");
        additive(false);
        opacity(1.0);
        ring_w(x, y + 0.4, 7.2, "#ffe26a", 0.9);
    }

    let acting = w.f[i].state == 2;
    let skill = acting && w.f[i].cmd == 1;
    let heal = acting && w.f[i].cmd == 2;
    let tilt = if acting { -0.15 } else { 0.0 };
    draw_frame("sprites/party.webp", i, 0, 6, 1, hx - 12, hy - 24, 24, 24, false, tilt);
    if acting && !heal {
        arc_stroke(hx - 5, hy - 12, 12, 2.1, 4.2, if skill { "#8dfaff" } else { "#ffe484" }, 1.8);
    }

    // Crisp white hit flash silhouette overlay.
    if w.f[i].flash < 0.2 {
        opacity(0.75 * (1.0 - w.f[i].flash / 0.2));
        ell(hx, hy - 11.0, 5.5, 9.5, WHITE);
        opacity(1.0);
    }

    // Healing emerald aura sparkles rising during Heal cast.
    if heal {
        additive(true);
        opacity(0.65);
        radial_glow(hx, hy - 11.0, 12.0, "#3effa8", "#00000000");
        for k in 5 {
            let a = w.fx * 8.0 + k * 1.25;
            ell(hx + cos(a) * 6.0, hy - 4.0 - ((w.f[i].t * 32.0 + k * 4.0) % 18.0), 1.1, 1.1, "#b8ffdc");
        }
        additive(false);
        opacity(1.0);
    }

    // Classic bouncing golden pointer above active ready hero.
    if w.f[i].state == 1 {
        let ay = y - 28.5 + bob;
        tri(x - 3.2, ay - 0.5, x + 3.2, ay - 0.5, x, ay + 4.0, "#12162e");
        tri(x - 2.4, ay, x + 2.4, ay, x, ay + 3.2, "#ffe45e");
    }
}

fn draw_impact_vfx() {
    for i in 5 {
        if w.f[i].flash < 0.22 {
            let u = w.f[i].flash / 0.22;
            let tx = foot_x(i);
            let ty = foot_y(i) - 10.0;
            additive(true);
            opacity((1.0 - u) * 0.85);
            radial_glow(tx, ty, 5.0 + u * 11.0, "#fff4b8", "#00000000");
            line_w(tx - 6.0 - u * 4.0, ty - 5.0 - u * 3.0, tx + 6.0 + u * 4.0, ty + 5.0 + u * 3.0, "#ffffff", 1.4);
            line_w(tx + 6.0 + u * 3.0, ty - 5.0 - u * 3.0, tx - 6.0 - u * 3.0, ty + 5.0 + u * 3.0, "#7ef4ff", 1.1);
            additive(false);
            opacity(1.0);
        }
    }
}

fn pop_number(i: i64) {
    let age = w.f[i].pop_age;
    if age > 0.9 { return; }
    let x = foot_x(i);
    let y = foot_y(i) - 29.0 - age * 9.0;
    let heal = w.f[i].pop < 0;
    let alpha = clamp(1.0 - max(0.0, (age - 0.55) / 0.35), 0.0, 1.0);
    opacity(alpha);
    label_number(abs(w.f[i].pop), 0, x + 0.7, y + 0.7, "#050712", 6.2, 1);
    label_number(abs(w.f[i].pop), 0, x, y, if heal { "#5effb2" } else { "#ffffff" }, 6.2, 1);
    opacity(1.0);
}

fn menu_box() {
    if w.menu < 0 { return; }
    let x = 60.0;
    let y = 14.0;
    ff_window(x, y, 38.0, 32.5);
    label(name(w.menu), x + 4.0, y + 2.8, "#ffe26a", 4.1);
    line_w(x + 2.8, y + 8.0, x + 35.2, y + 8.0, "#7ea6f2", 0.5);
    let pick = w.f[w.menu].cmd;
    // The cursor drifts down to the command the autopilot has already decided on.
    let cursor = if w.menu_t < 0.5 { 0 } else { pick };
    for c in 3 {
        let cy = y + 9.5 + c * 6.5;
        if c == cursor {
            opacity(0.32);
            round_rect(x + 2.4, cy - 0.6, 33.2, 5.4, 1.0, "#78b8ff");
            opacity(1.0);
        }
        label(command(c), x + 9.5, cy, if c == cursor { "#ffffff" } else { "#96a8db" }, 4.0);
    }
    // Classic FF IV gloved white/gold pointer cursor.
    let py = y + 11.4 + cursor * 6.5;
    tri(x + 3.8, py - 1.8, x + 3.8, py + 1.8, x + 7.8, py, "#ffffff");
    tri(x + 4.2, py - 1.1, x + 4.2, py + 1.1, x + 7.0, py, "#ffe26a");
    // Autopilot selection timer strip.
    rect(x + 3.0, y + 29.0, 32.0, 1.4, "#08102e");
    grad_rect(x + 3.0, y + 29.0, 32.0 * w.menu_t / CHOOSE, 1.4, "#58e8ff", "#ffe26a", true);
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

    draw_image("bg/grotto.webp", 0, 0, W, 79);
    rect(0, 0, W, 79, "rgba(7,6,32,0.37)");

    // Back row first so nearer fighters draw on top.
    monster(3);
    monster(4);
    hero(0);
    hero(1);
    hero(2);
    draw_impact_vfx();
    for i in 5 { pop_number(i); }
    menu_box();

    // Mode badge pill in top-left with classic FF blue/silver framing.
    let frozen = wait && w.menu >= 0;
    let pill_h = if frozen { 14.5 } else { 9.0 };
    ff_window(3.0, 2.5, 43.0, pill_h);
    label(if wait { "WAIT MODE" } else { "ACTIVE MODE" }, 6.5, 4.8, if wait { "#7effd4" } else { "#ffe26a" }, 4.0);
    if frozen {
        label("TIME STOPPED", 6.5, 10.4, "#9ef6ff", 3.5);
    }

    // Classic Final Fantasy IV Bottom Battle Status & Turn Log Windows.
    ff_window(2.0, 75.5, 80.0, 23.2);
    ff_window(83.5, 75.5, 74.5, 23.2);

    // Party status rows with flashing Active highlight & ATB gauges.
    for i in 3 {
        let y = 78.0 + i * 6.8;
        let active_row = w.f[i].state == 1;
        if active_row {
            let pulse = 0.22 + 0.16 * sin(w.fx * 10.0);
            opacity(pulse);
            round_rect(4.0, y - 0.8, 76.0, 6.2, 1.0, "#ffe46b");
            opacity(1.0);
        }
        label(name(i), 5.2, y, if active_row { "#fff4a8" } else { "#f2f6ff" }, 4.0);
        label_number(w.f[i].hp, 0, 39.5, y, if w.f[i].hp < 35 { "#ff7c8a" } else { "#b6c8f5" }, 4.0, 2);
        gauge_bar(43.0, y + 0.6, 35.5, 3.6, w.f[i].gauge, active_row);
    }

    // Turn log inside matching FF IV window.
    label("TURN LOG", 87.0, 76.8, "#9ec0ff", 3.4);
    line_w(86.2, 80.8, 155.2, 80.8, "#5278cc", 0.5);
    for r in 4 {
        let idx = w.logged - 1 - r;
        if idx >= 0 {
            let e = w.log[idx % 4];
            let y = 81.8 + r * 4.1;
            let c = if r == 0 { "#ffffff" } else { "#99aedf" };
            label(name(e.who), 87.0, y, c, 3.5);
            label(command(e.cmd), 112.0, y, if e.amount < 0 { "#6effb8" } else { c }, 3.5);
            label_number(abs(e.amount), 0, 154.8, y, if e.amount < 0 { "#6effb8" } else if r == 0 { "#ffe26a" } else { c }, 3.5, 2);
        }
    }
}
