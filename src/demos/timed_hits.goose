namespace timed_hits_lesson;
import stage;
import kit;
import std;
import math;

// A timed hit. The attack is an animation on a fixed clock with one instant of impact.
// Pressing the button in a short window just before that instant adds damage (on your attack)
// or blocks the blow (on theirs). Everything is judged from the time of the press compared with
// the time of the impact, so the timeline at the bottom is the whole mechanic.
// Turns alternate: your attack, then theirs. One press per turn counts.

let TURN = 2.2;       // seconds from the start of one turn to the start of the next
let IMPACT = 1.0;     // seconds into a turn when the blow lands
let END = 1.5;        // the move is over; the rest is a pause
let LOOP = 13.2;      // six turns, then it starts over
let HERO_X = 36.0;
let FOE_X = 122.0;
let FEET = 68.0;
let LANE_X = 8.0;
let LANE_W = 144.0;

// What the autopilot does each turn: the press time relative to the impact.
// Good presses sit inside the default window; the others are too early or too late.
fn habit(turn: i64) -> f64 {
    let k = turn % 6;
    if k == 0 { return -0.08; }
    if k == 1 { return -0.06; }
    if k == 2 { return -0.35; }
    if k == 3 { return 0.06; }
    if k == 4 { return -0.07; }
    return -0.09;
}

struct World {
    t: f64 = 0,
    turn: i64 = -1,
    hero_hp: f64 = 40, foe_hp: f64 = 80,
    press: f64 = -1,         // when the button went down this turn, in seconds into the turn
    good: bool = false,
    landed: bool = false,
    result: i64 = 0,         // 0 pending, 1 good, 2 too early, 3 too late, 4 nothing pressed
    hit_at: f64 = -9,        // when a blow last landed, for the flash
    hit_foe: bool = false,
    amount: f64 = 0,
    bonus: bool = false,
}
var w = World {};

fn replay() -> Input {
    let turn = floor(w.t / TURN) as i64;
    let local = w.t - turn * TURN;
    let at = IMPACT + habit(turn);
    if local >= at && local < at + 0.03 { return Input { action: true }; }
    return Input {};
}

fn step(ctrl: Pad, window: f64, timed: bool) {
    w.t += STEP;
    let turn = floor(w.t / TURN) as i64;
    let local = w.t - turn * TURN;
    if turn != w.turn {
        w.turn = turn;
        w.press = -1;
        w.good = false;
        w.landed = false;
        w.result = 0;
    }
    let mine = turn % 2 == 0;

    // The press. Only the first one in a turn counts, so mashing does not help.
    if timed && ctrl.action_pressed && w.press < 0 && local < END {
        w.press = local;
        let early = IMPACT - window;
        if local >= early && local <= IMPACT {
            w.good = true;
            w.result = 1;
        } else if local < early {
            w.result = 2;
        } else {
            w.result = 3;
        }
    }

    // The blow lands at one instant. A good press has already been recorded by now.
    if local >= IMPACT && !w.landed {
        w.landed = true;
        w.hit_at = w.t;
        w.hit_foe = mine;
        if timed && w.result == 0 { w.result = 4; }
        if mine {
            w.bonus = w.good;
            w.amount = if w.good { 20.0 } else { 10.0 };
            w.foe_hp -= w.amount;
            if w.foe_hp <= 0 { w.foe_hp = 80; }
        } else {
            w.bonus = w.good;
            w.amount = if w.good { 0.0 } else { 12.0 };
            w.hero_hp -= w.amount;
            if w.hero_hp <= 0 { w.hero_hp = 40; }
        }
    }
}

// How far the attacker is along its move: runs in, leaps, lands, goes back.
fn reach(local: f64) -> f64 {
    if local < 0.5 { return 0.6 * ease_in_out(local / 0.5); }
    if local < IMPACT { return mix_value(0.6, 1.0, ease_in_out((local - 0.5) / 0.5)); }
    return 1.0 - ease_in_out(clamp((local - IMPACT) / 0.5, 0.0, 1.0));
}

fn blow_flash(x: f64, y: f64, age: f64, big: bool) {
    guard age >= 0 && age < 0.3 else { return; }
    let fade = 1 - age / 0.3;
    let r = (if big { 17.0 } else { 11.0 }) * (0.5 + age * 2.0);
    additive(true);
    opacity(0.6 * fade);
    glow(x, y, r * 1.4, 255, 220, 140);
    opacity(1);
    save();
    translate(x, y);
    quad(-r, 0, 0, -1.4, r, 0, 0, 1.4, WHITE);
    quad(0, -r * 0.8, 1.2, 0, 0, r * 0.8, -1.2, 0, if big { GOLD } else { WHITE });
    restore();
    additive(false);
}

// The enemy: a mossy rock with a face, my own design.
fn foe(x: f64, hit: f64) {
    let squash = sin(w.t * 3) * 0.5;
    opacity(0.45);
    ell(x, FEET + 1, 14, 2.5, "#000000");
    opacity(1);
    let flash = hit < 0.15;
    let body = if flash { WHITE } else { "#7d6aa8" };
    let dark = if flash { WHITE } else { "#3b2f66" };
    ell(x, FEET - 11, 13, 11 - squash, dark);
    ell(x, FEET - 12, 11.8, 10 - squash, body);
    quad(x - 11, FEET - 18, x - 7, FEET - 27, x - 3, FEET - 20, x - 3, FEET - 20, dark);
    quad(x + 3, FEET - 20, x + 7, FEET - 27, x + 11, FEET - 18, x + 11, FEET - 18, dark);
    ell(x - 4.5, FEET - 13, 2.4, 3, WHITE);
    ell(x + 4.5, FEET - 13, 2.4, 3, WHITE);
    ell(x - 4.9, FEET - 12.4, 1.1, 1.6, INK);
    ell(x + 4.1, FEET - 12.4, 1.1, 1.6, INK);
    line(x - 4, FEET - 6, x + 4, FEET - 6, dark);
}

fn lane_x(local: f64) -> f64 { LANE_X + local / END * LANE_W }

fn lane(window: f64, timed: bool, mine: bool, local: f64) {
    opacity(0.78);
    rect(0, 76, 160, 24, "#05060f");
    opacity(1);
    label(if mine { "YOUR ATTACK" } else { "THEIR ATTACK" }, LANE_X, 78, if mine { GOLD } else { PINK }, 4);

    // The move, in three parts.
    rect(lane_x(0), 89, lane_x(0.5) - lane_x(0), 5, "#2e3a6a");
    rect(lane_x(0.5), 89, lane_x(IMPACT) - lane_x(0.5), 5, "#6d4fa8");
    rect(lane_x(IMPACT), 89, lane_x(END) - lane_x(IMPACT), 5, "#3a3550");
    if timed {
        // The window: press while the playhead is inside the gold band.
        rect(lane_x(IMPACT - window), 85, lane_x(IMPACT) - lane_x(IMPACT - window), 9, "#ffda83");
            }
    rect(lane_x(IMPACT) - 0.6, 83, 1.2, 14, RED);
    label("impact", lane_x(IMPACT) + 2, 96, "#ff8e98", 3.4);
    if w.press >= 0 {
        rect(lane_x(w.press) - 0.7, 83, 1.4, 14, if w.good { MOSS } else { "#9aa0c8" });
    }
    let head = clamp(local, 0.0, END);
    rect(lane_x(head) - 0.5, 82, 1.0, 16, WHITE);

    // The verdict, once the blow has landed.
    if !timed {
        label("no timing, no bonus", 152, 78, "#7b83b8", 4, 2);
    } else if w.landed || w.result >= 2 {
        let r = w.result;
        var text = "";
        var c = WHITE;
        if r == 1 { text = if mine { "NICE! double damage" } else { "BLOCKED" }; c = MOSS; }
        if r == 2 { text = "too early"; c = "#9aa0c8"; }
        if r == 3 { text = "too late"; c = "#9aa0c8"; }
        if r == 4 { text = "no press"; c = "#9aa0c8"; }
        label(text, 152, 78, c, 4, 2);
    } else {
        label("press X at the red line", 152, 78, "#7b83b8", 4, 2);
    }
}

fn bar(x: f64, hp: f64, max: f64, c: const u8[:]) {
    rect(x - 0.6, 4.4, 52.2, 5.2, "#05060f");
    rect(x, 5, 51, 4, "#241a30");
    rect(x, 5, 51 * clamp(hp / max, 0.0, 1.0), 4, c);
}

export "timed-hits" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let window = number_control("window", 0.2);
    let timed = toggle("timed");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()), window, timed);
    }

    artwork("cave");
    opacity(0.4);
    rect(0, 0, 160, 100, "#0b1024");
    opacity(1);
    ledge(0, FEET, 160, 32);

    let turn = max(w.turn, 0);
    let mine = turn % 2 == 0;
    let local = w.t - turn * TURN;
    let r = reach(local);
    var hx = HERO_X;
    var fx = FOE_X;
    var hlift = 0.0;
    var flift = 0.0;
    if mine { hx = mix_value(HERO_X, FOE_X - 26, r); }
    else { fx = mix_value(FOE_X, HERO_X + 26, r); }
    // The leap is a hop; the landing is the impact.
    if local > 0.5 && local < IMPACT {
        let hop = sin(PI * (local - 0.5) / 0.5) * 9;
        if mine { hlift = hop; } else { flift = hop; }
    }
    let hit_age = w.t - w.hit_at;

    foe(fx, if w.hit_foe { hit_age } else { 9.0 });
    opacity(0.45);
    ell(hx, FEET, 7, 1.5, "#000000");
    opacity(1);
    let pose = if mine && local > 0.5 && local < 1.2 { REACH } else if mine && local < 0.5 { walk(w.t * 3) } else if !mine && !w.hit_foe && hit_age < 0.3 { LAND } else { STAND };
    actor(hx, FEET - hlift, pose, 2, "base", "knight", false);
    if !w.hit_foe && hit_age < 0.15 {
        opacity(1 - hit_age / 0.15);
        actor(hx, FEET, pose, 2, "white", "knight", false);
        opacity(1);
    }

    // Impact effects at the point of contact.
    if w.hit_foe {
        blow_flash(FOE_X - 12, FEET - 14, hit_age, w.bonus);
    } else if w.bonus {
        // A block: a ring of light instead of a blow.
        if hit_age < 0.3 {
            ring(HERO_X + 13, FEET - 14, 4 + hit_age * 40, MOSS);
            ring(HERO_X + 13, FEET - 14, 2 + hit_age * 26, WHITE);
        }
    } else {
        blow_flash(HERO_X + 13, FEET - 14, hit_age, false);
    }
    if hit_age < 0.9 {
        let x = if w.hit_foe { FOE_X } else { HERO_X };
        let y = FEET - 40 - hit_age * 8;
        if w.hit_foe || !w.bonus {
            label_number(w.amount, 0, x, y, if w.bonus && w.hit_foe { GOLD } else { WHITE }, if w.bonus && w.hit_foe { 8 } else { 6 }, 1);
        } else {
            label("BLOCK", x, y, MOSS, 6, 1);
        }
    }

    bar(26, w.hero_hp, 40, MOSS);
    bar(103, w.foe_hp, 80, RED);
    lane(window, timed, mine, local);
    signal_jump(clock.prev.action);
}
