namespace combo_balance_lesson;
import stage;
import kit;
import std;
import math;

// A trick combo is a pot of points and a multiplier. Nothing counts until you land cleanly.
// A manual (balancing on two wheels) links one jump to the next so the pot keeps growing,
// but the balance meter gets harder the longer you hold it.

let LOOP = 17.0;
let GROUND = 80.0;
let SKX = 84.0;
let GRAVITY = 300.0;
let JUMP = 160.0;
let TRICK_TIME = 0.26;
let SPEED = 60.0;

struct World {
    y: f64 = 80, vy: f64 = 0,
    air: bool = false,
    air_t: f64 = 0,
    ground_t: f64 = 0,       // seconds since the last landing or bail
    trick: i64 = 0,          // 0 none, otherwise which trick is spinning
    trick_t: f64 = 0,
    tricks_done: i64 = 0,    // tricks since takeoff, to pick the next name
    pot: f64 = 0,
    mult: f64 = 1,
    score: f64 = 0,
    manual: bool = false,
    man_t: f64 = 0,
    bal: f64 = 0, bal_v: f64 = 0,
    bail: f64 = 0,           // seconds of bail left
    jumps: i64 = 0,
    popup: f64 = 0, popup_t: f64 = 0,    // the amount banked, and how long it keeps showing
    tag: i64 = 0, tag_t: f64 = 0,        // last trick name, and how long it keeps showing
    dist: f64 = 0,
}
var w = World {};
var link = true;

// Points for each trick, indexed by the trick number.
fn trick_points(n: i64) -> f64 {
    if n == 1 { return 100.0; }
    if n == 2 { return 100.0; }
    if n == 3 { return 150.0; }
    return 300.0;
}

// How many tricks the autopilot throws on each jump, in a repeating pattern of three.
fn plan_tricks(jump: i64) -> i64 {
    let p = jump % 3;
    if p == 2 { return 3; }
    return 2;
}

// The autopilot. After the first jump of each pattern it holds a manual and balances well, then
// jumps again and banks. After the third jump it holds a manual, lets go and bails.
fn replay(world: World) -> Input {
    var out = Input {};
    let done = (world.jumps - 1) % 3;
    if world.bail > 0 { return out; }
    if world.manual {
        let steady = done != 2 || world.man_t < 0.7;
        if steady { out.x = clamp(world.bal * 1.3 + world.bal_v * 0.3, -1.0, 1.0); }
        out.jump = steady && world.man_t > 1.8;
        return out;
    }
    if world.air {
        let k = world.tricks_done;
        let wanted = plan_tricks(world.jumps - 1);
        out.action = k < wanted && world.air_t > 0.06 + k * 0.3 && world.trick == 0;
        // On the way down, hold up so the landing turns into a manual.
        if world.vy > 0 && world.y > GROUND - 40 && (done == 0 || done == 2) { out.y = -1; }
        return out;
    }
    out.jump = world.ground_t > 0.5;
    return out;
}

fn bank() {
    if w.pot > 0 {
        w.popup = w.pot * w.mult;
        w.popup_t = 1.2;
        w.score += w.popup;
    }
    w.pot = 0;
    w.mult = 1;
    w.manual = false;
}

fn step(ctrl: Pad) {
    w.dist += SPEED * STEP;
    w.ground_t += STEP;
    w.popup_t = max(0.0, w.popup_t - STEP);
    w.tag_t = max(0.0, w.tag_t - STEP);

    if w.bail > 0 {
        w.bail -= STEP;
        if w.bail <= 0 { w.ground_t = 0; }
        return;
    }

    if w.manual {
        // The meter gets harder the longer you hold it: the push and the lean both grow with time.
        w.man_t += STEP;
        let hard = 1.0 + 0.9 * w.man_t;
        let push = 5.0 * sin(w.man_t * 7.3) + 3.5 * sin(w.man_t * 11.1 + 1.0);
        w.bal_v += (push * hard + w.bal * 3.0 * hard - ctrl.x * 16.0) * STEP;
        w.bal_v = w.bal_v * 0.99;
        w.bal += w.bal_v * STEP;
        w.pot += 120 * STEP;
        if abs(w.bal) > 1.0 {
            // Lost the balance: the whole pot is gone.
            w.manual = false;
            w.pot = 0;
            w.mult = 1;
            w.bail = 0.9;
            w.air = false;
            w.trick = 0;
            return;
        }
        if ctrl.jump_pressed {
            w.manual = false;
            w.air = true;
            w.air_t = 0;
            w.vy = -JUMP;
            w.jumps += 1;
            w.tricks_done = 0;
        }
        // A manual keeps the combo open until you jump or let it end with down.
        if ctrl.y > 0.5 { bank(); w.ground_t = 0; }
        return;
    }

    if !w.air {
        if ctrl.jump_pressed {
            w.air = true;
            w.air_t = 0;
            w.vy = -JUMP;
            w.jumps += 1;
            w.tricks_done = 0;
        }
        return;
    }

    // In the air.
    w.air_t += STEP;
    w.vy += GRAVITY * STEP;
    w.y += w.vy * STEP;
    if w.trick > 0 {
        w.trick_t += STEP;
        if w.trick_t >= TRICK_TIME {
            // A trick only counts when it is finished: it adds to the pot and raises the multiplier.
            w.pot += trick_points(w.trick);
            w.mult += 1;
            w.tag = w.trick;
            w.tag_t = 0.7;
            w.trick = 0;
            w.tricks_done += 1;
        }
    } else if ctrl.action_pressed {
        w.trick = w.tricks_done % 4 + 1;
        w.trick_t = 0;
    }

    if w.y >= GROUND {
        w.y = GROUND;
        w.vy = 0;
        w.air = false;
        w.ground_t = 0;
        if w.trick > 0 {
            // Landing in the middle of a trick is a bail.
            w.trick = 0;
            w.pot = 0;
            w.mult = 1;
            w.bail = 0.9;
        } else if link && ctrl.y < -0.5 && w.pot > 0 {
            w.manual = true;
            w.man_t = 0;
            w.bal = 0;
            w.bal_v = 0;
            w.mult += 1;
        } else {
            bank();
        }
    }
}

// ---- drawing ----

fn trick_name(n: i64) -> const u8[:] {
    if n == 1 { return "KICKFLIP"; }
    if n == 2 { return "HEELFLIP"; }
    if n == 3 { return "SHOVE IT"; }
    return "360 FLIP";
}

fn draw_world() {
    rect(0, 0, 160, 100, "#141833");
    // Far skyline and near rail posts scroll at different speeds, so the skater seems to roll.
    for i in 12 {
        let x = (i * 22 - (w.dist * 0.15) % 264.0 + 264.0) % 264.0 - 20;
        rect(x, 40 - (i % 3) * 8, 14, 40, "#1c2142");
        rect(x, 40 - (i % 3) * 8, 14, 2, "#2a3060");
    }
    rect(0, GROUND, 160, 30, "#2a2f4c");
    rect(0, GROUND, 160, 2, "#4a5080");
    for i in 10 {
        let x = (i * 20 - w.dist % 200.0 + 200.0) % 200.0 - 20;
        rect(x, GROUND + 8, 8, 1, "#3a4066");
        rect(x + 10, GROUND + 16, 8, 1, "#3a4066");
    }
}

fn draw_skater() {
    var by = w.y;
    var lean = 0.0;
    if w.manual { lean = -0.4 + w.bal * 0.25; }
    if w.bail > 0 { by = GROUND; }
    save();
    translate(SKX, by);
    scale(0.85, 0.85);
    if w.bail > 0 {
        // Tumbling off: the board shoots away and the skater lies down.
        let u = 0.9 - w.bail;
        rect(10 + u * 50, -3, 16, 2, "#ff7a3d");
        rect(-9, -4, 18, 4, "#d94a63");
        ell(-12, -4, 3, 3, GOLD);
        restore();
        return;
    }
    // A manual tips the board back onto its rear wheels, so turn about the rear wheel.
    translate(-6, 0);
    rotate(lean);
    translate(6, 0);
    // Board: a trick squashes it like a spin, and a bright shine cue shows it flipping.
    var thick = 2.0;
    var length = 18.0;
    if w.trick > 0 {
        let u = w.trick_t / TRICK_TIME;
        if w.trick == 3 {
            length = 18.0 * abs(cos(u * 6.2832));
        } else {
            thick = 2.0 + 3.0 * abs(sin(u * 6.2832));
        }
    }
    rect(-length / 2, -5 - thick / 2, length, thick, "#ff7a3d");
    ell(-6, -2.5, 1.6, 1.6, WHITE);
    ell(6, -2.5, 1.6, 1.6, WHITE);
    // Skater: legs, torso and head.
    rect(-5, -17, 3, 12, "#3a4a9a");
    rect(2, -17, 3, 12, "#3a4a9a");
    rect(-5, -29, 10, 13, SKY);
    ell(0, -34, 4.5, 4.5, GOLD);
    rect(-6 - (if w.air || w.manual { 4.0 } else { 0.0 }), -26, 4, 2, SKY);
    rect(5, -26, 4 + (if w.air || w.manual { 3.0 } else { 0.0 }), 2, SKY);
    restore();
}

fn draw_meter() {
    let x = SKX - 34.0;
    let y = 22.0;
    let width = 68.0;
    rect(x - 1, y - 1, width + 2, 9, "#000000b0");
    rect(x, y, width, 7, "#6b2a38");
    rect(x + width * 0.2, y, width * 0.6, 7, "#2a7a5a");
    rect(x + width * 0.4, y, width * 0.2, 7, MOSS);
    let nx = x + width * (0.5 + w.bal * 0.5);
    rect(nx - 1, y - 3, 2, 13, WHITE);
    label("BALANCE", x + width / 2, 32, "#8d93b8", 4, 1);
}

export "combo-balance" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    link = toggle("link");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)));
    }

    draw_world();
    draw_skater();

    // The pot, the multiplier and the running total.
    let live = w.pot > 0 || w.manual;
    label_number(w.pot, 0, 52, 4, if live { SUN } else { "#5a5f80" }, 7, 2);
    label("X", 56, 5.5, "#8d93b8", 5);
    label_number(w.mult, 0, 63, 4, if live { WHITE } else { "#5a5f80" }, 7);
    label("SCORE", 154, 2, "#8d93b8", 4, 2);
    label_number(w.score, 0, 154, 7, WHITE, 6, 2);

    if w.manual { draw_meter(); }
    if w.tag_t > 0 && w.tag > 0 { label(trick_name(w.tag), SKX + 20, max(30.0, w.y - 28) - (0.7 - w.tag_t) * 6, MINT, 5); }
    if w.popup_t > 0 {
        let digits = if w.popup >= 10000 { 5.0 } else if w.popup >= 1000 { 4.0 } else { 3.0 };
        let py = 16 + (1.2 - w.popup_t) * 6;
        label("+", 154 - digits * 3.8 - 2, py, MOSS, 6, 2);
        label_number(w.popup, 0, 154, py, MOSS, 6, 2);
    }
    if w.bail > 0 { label("BAIL", SKX, 44, RED, 7, 1); }
    signal_jump(clock.prev.jump);
}
