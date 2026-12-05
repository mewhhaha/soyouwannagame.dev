namespace smart_loot_lesson;
import stage;
import std;
import math;

// Twelve crates break in a row while a simulated player loses health and ammo between them.
// Plain loot rolls a table. Smart loot looks at how far each bar is below its target and rolls
// in proportion to that. Everything is worked out from the time, so scrubbing is safe.

let CRATES = 12;
let FIRST = 2.0;       // when the first crate breaks
let GAP = 2.6;         // seconds between crates
let LOOP = FIRST + GAP * CRATES + 1.0;
let HEALTH_GIFT = 35.0;
let AMMO_GIFT = 40.0;

// What the player loses before each crate: the same story in both modes.
let HURT = [20.0, 5.0, 0.0, 20.0, 40.0, 0.0, 30.0, 0.0, 40.0, 20.0, 10.0, 40.0];
let SHOT = [5.0, 5.0, 20.0, 0.0, 0.0, 20.0, 10.0, 5.0, 10.0, 5.0, 5.0, 20.0];

// Level just before each crate breaks and just after: health in 0..11, ammo in 12..23.
var before: f64[24] = [0.0; 24];
var after: f64[24] = [0.0; 24];
var kind: i64[12] = [0; 12];       // 0 = nothing, 1 = health, 2 = ammo
var verdict: i64[12] = [0; 12];    // 0 = nothing, 1 = it was needed, 2 = wasted

// A repeatable "random" number for crate i: both modes roll the same dice.
fn dice(i: i64) -> f64 {
    var s = (i * 7919 + 104729 + 29) % 2147483648;
    s = (s * 1103515245 + 12345) % 2147483648;
    s = (s * 1103515245 + 12345) % 2147483648;
    return ((s / 65536) % 32768) / 32768.0;
}

// The trick. How short is each bar of its target, from 0 to 1? Roll in proportion to that.
// When nothing is short, the crate holds only scrap.
fn smart_pick(health: f64, ammo: f64, target: f64, roll: f64) -> i64 {
    let need_h = max(0.0, target - health) / target;
    let need_a = max(0.0, target - ammo) / target;
    let total = need_h + need_a;
    if total < 0.15 { return 0; }
    if roll * total < need_h { return 1; }
    return 2;
}

// The plain way: a fixed table, 40% health, 40% ammo, 20% scrap.
fn plain_pick(roll: f64) -> i64 {
    if roll < 0.4 { return 1; }
    if roll < 0.8 { return 2; }
    return 0;
}

fn play_out(smart: bool, target: f64) {
    var health = 90.0;
    var ammo = 90.0;
    for i in CRATES {
        health = max(health - HURT[i], 3.0);
        ammo = max(ammo - SHOT[i], 3.0);
        before[i] = health;
        before[12 + i] = ammo;
        let pick = if smart { smart_pick(health, ammo, target, dice(i)) } else { plain_pick(dice(i)) };
        kind[i] = pick;
        verdict[i] = 0;
        if pick == 1 {
            verdict[i] = if health < target { 1 } else { 2 };
            health = min(100.0, health + HEALTH_GIFT);
        }
        if pick == 2 {
            verdict[i] = if ammo < target { 1 } else { 2 };
            ammo = min(100.0, ammo + AMMO_GIFT);
        }
        after[i] = health;
        after[12 + i] = ammo;
    }
}

fn crate_time(i: i64) -> f64 { FIRST + GAP * i }

// The bar's level at time t: it drains in the second before a crate and refills just after.
fn level(which: i64, t: f64) -> f64 {
    var rest = 90.0;
    for i in CRATES {
        let ti = crate_time(i);
        if t < ti - 1.4 { return rest; }
        if t < ti - 0.2 { return mix_value(rest, before[which * 12 + i], ease_in_out((t - ti + 1.4) / 1.2)); }
        if t < ti + 0.5 { return before[which * 12 + i]; }
        if t < ti + 0.9 { return mix_value(before[which * 12 + i], after[which * 12 + i], ease_in_out((t - ti - 0.5) / 0.4)); }
        rest = after[which * 12 + i];
    }
    return rest;
}

fn crate_box(x: f64, y: f64, s: f64, shake: f64) {
    let h = s / 2;
    ell(x, y + h + 1, h + 4, 3.2, "rgba(0,0,0,0.35)");
    rect(x - h + shake, y - h, s, s, "#9a6348");
    rect(x - h + shake, y - h, s, 3, "#b87a58");
    rect(x - h + shake, y - h + s - 3, s, 3, "#7c4c3a");
    rect(x - h + shake, y - h, 3, s, "#7c4c3a");
    rect(x + h - 3 + shake, y - h, 3, s, "#7c4c3a");
    line(x - h + 3 + shake, y - h + 3, x + h - 3 + shake, y + h - 3, "#7c4c3a");
    line(x + h - 3 + shake, y - h + 3, x - h + 3 + shake, y + h - 3, "#7c4c3a");
}

// What a crate gives: a green plus for health, three bullets for ammo, a dim spark for scrap.
fn item(kind: i64, x: f64, y: f64, size: f64) {
    if kind == 1 {
        rect(x - size, y - size, 2 * size, 2 * size, "#2a8a62");
        rect(x - size + 0.8, y - size + 0.8, 2 * size - 1.6, 2 * size - 1.6, MOSS);
        rect(x - size * 0.2, y - size * 0.7, size * 0.4, size * 1.4, WHITE);
        rect(x - size * 0.7, y - size * 0.2, size * 1.4, size * 0.4, WHITE);
    } else if kind == 2 {
        rect(x - size, y - size, 2 * size, 2 * size, "#a8842a");
        rect(x - size + 0.8, y - size + 0.8, 2 * size - 1.6, 2 * size - 1.6, GOLD);
        for k in 3 {
            rect(x - size * 0.6 + k * size * 0.5, y - size * 0.6, size * 0.28, size * 1.2, "#6b5314");
        }
    } else {
        ring(x, y, size * 0.6, "#6c7199");
    }
}

fn bar(y: f64, name: const u8[:], value: f64, target: f64, colour: const u8[:]) {
    let x0 = 76.0;
    let w = 76.0;
    label(name, x0, y - 7, "#c4c9ee", 4);
    label_number(value, 0, x0 + w, y - 7, colour, 4, 2);
    rect(x0 - 1, y - 1, w + 2, 10, "#05050a");
    rect(x0, y, w, 8, "#1c2038");
    rect(x0, y, w * value / 100.0, 8, colour);
    let tx = x0 + w * target / 100.0;
    line(tx, y - 3, tx, y + 11, WHITE);
}

export "smart-loot" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let smart = toggle("smart");
    let target = number_control("target", 60);
    play_out(smart, target);
    let t = time % LOOP;
    let i = clamp(floor((t - FIRST + 1.2) / GAP), 0.0, CRATES - 1.0) as i64;
    let ti = crate_time(i);
    let health = level(0, t);
    let ammo = level(1, t);

    rect(0, 0, 160, 100, "#10121f");
    rect(0, 70, 160, 1, LINE);
    // The crate: visible from just after the last one until it breaks.
    let age = t - ti;
    if age < 0 {
        let shake = if age > -0.35 { sin(t * 90) * 0.8 } else { 0.0 };
        let grow = clamp((age + GAP - 1.1) / 0.3, 0.0, 1.0);
        if grow > 0 { crate_box(30, 46, 22 * grow, shake); }
    } else if age < 0.6 {
        // Burst: planks fly out and fade, and the item rises from the middle.
        let a = age / 0.6;
        opacity(1 - a);
        for k in 6 {
            let ang = k * PI / 3 + 0.4;
            let dx = 30 + (6 + 22 * a) * cos(ang);
            let dy = 46 + (6 + 22 * a) * sin(ang) + 18 * a * a;
            save();
            translate(dx, dy);
            rotate(ang + 6 * a);
            rect(-4, -1.5, 8, 3, "#9a6348");
            restore();
        }
        opacity(1);
        let lift = ease_in_out(clamp(age / 0.5, 0.0, 1.0));
        item(kind[i], 30 + 38 * lift, 46 - 8 * lift, 4.5);
    }
    // Next to the crate: what it decided.
    if age > 0 && age < 1.1 {
        let word = if kind[i] == 1 { "HEALTH" } else if kind[i] == 2 { "AMMO" } else { "SCRAP" };
        label(word, 30, 63, if verdict[i] == 2 { RED } else { MOSS }, 5, 1);
    }

    bar(27, "HEALTH", health, target, MOSS);
    bar(49, "AMMO", ammo, target, GOLD);
    label("TARGET", 76 + 76 * target / 100.0, 58, WHITE, 3.5, 1);

    // The last six crates and how each one landed.
    var useful = 0;
    var wasted = 0;
    var done = 0;
    for k in CRATES {
        if t < crate_time(k) + 0.3 { continue; }
        done += 1;
        if verdict[k] == 1 { useful += 1; }
        if verdict[k] == 2 { wasted += 1; }
    }
    for j in 6 {
        let k = done - 6 + j;
        let x = 6.0 + 25 * j;
        if k < 0 { continue; }
        let v = verdict[k];
        let edge = if v == 1 { MOSS } else if v == 2 { RED } else { "#4a4f78" };
        rect(x, 76, 22, 14, "#1a1d33");
        box(x, 76, 22, 14, edge);
        item(kind[k], x + 11, 83, 4);
        if v == 2 {
            line(x + 2, 78, x + 20, 88, RED);
            line(x + 2, 88, x + 20, 78, RED);
        }
        label(if v == 1 { "needed" } else if v == 2 { "wasted" } else { "scrap" }, x + 11, 92, edge, 3.5, 1);
    }
    label("NEEDED", 5, 4, MOSS, 4);
    label_number(useful, 0, 38, 3.6, MOSS, 5, 2);
    label("WASTED", 123, 4, RED, 4, 2);
    label_number(wasted, 0, 155, 3.6, RED, 5, 2);
}
