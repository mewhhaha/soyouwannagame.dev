namespace smart_loot_lesson;
import stage;
import std;
import math;

// Twelve crates break in a row while a simulated player loses health and ammo between them.
// Plain loot rolls a table. Smart loot looks at how far each bar is below its target and rolls
// in proportion to that. Everything is worked out from the time, so scrubbing is safe.

let CRATES = 12;
let FIRST = 2.0;       // when the first crate opens
let GAP = 2.6;         // seconds between crates
let LOOP = FIRST + GAP * CRATES + 1.0;
let HEALTH_GIFT = 35.0;
let AMMO_GIFT = 40.0;

// What the player loses before each crate: the same story in both modes.
let HURT = [20.0, 5.0, 0.0, 20.0, 40.0, 0.0, 30.0, 0.0, 40.0, 20.0, 10.0, 40.0];
let SHOT = [5.0, 5.0, 20.0, 0.0, 0.0, 20.0, 10.0, 5.0, 10.0, 5.0, 5.0, 20.0];

// Level just before each crate opens and just after: health in 0..11, ammo in 12..23.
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

// ---- drawing ----

// What a crate can hold: a heart, a battery pack for the blaster, or a rusty cog.
fn reward(k: i64) {
    if k == 1 {
        for s in 2 { shape3(BALL, s * 5 - 2.5, 0, 2, 6.6, 5, 6.6, "#ff4f74"); }
        shape3(GEM, 0, 0, -0.6, 11.4, 5, 11, "#ff4f74");
        shape3(BLOCK, 0, 2.6, 1, 1.8, 1, 6, "#ffffff");
        shape3(BLOCK, 0, 2.6, 1, 6, 1, 1.8, "#ffffff");
    } else if k == 2 {
        for j in 3 {
            shape3(DRUM, j * 4.4 - 4.4, 0, -0.6, 4, 4, 9, "#ffb52e");
            shape3(DRUM, j * 4.4 - 4.4, 0, 4.4, 2, 2, 1.4, "#fff2c0", METAL);
            shape3(DRUM, j * 4.4 - 4.4, 0, -3.4, 4.2, 4.2, 2, "#3a3466");
        }
    } else {
        for j in 8 { shape3(BLOCK, 4.4 * cos(j * PI / 4), 0, 4.4 * sin(j * PI / 4), 3, 3, 3, "#b0a4c4", METAL, 0, 0, -j * PI / 4); }
        shape3(DRUM, 0, 0, 0, 8.4, 8.4, 2.6, "#c4b8d8", METAL, 0, PI / 2);
        shape3(DRUM, 0, 1.2, 0, 3, 3, 2, "#6a5a80", 0, 0, PI / 2);
    }
}

// A glass tube that shows how much is left. The gold ring is the target.
fn tube(x: f64, value: f64, target: f64, c: const u8[:], t: f64) {
    let tall = 46.0;
    let z = 8.0;
    let low = value < target;
    shape3(DRUM, x, 8, 4, 24, 24, 8, "#5b48b8");
    shape3(DRUM, x, 8, z + tall + 2, 22, 22, 4, "#5b48b8");
    shape3(BALL, x, 8, z + tall + 5, 9, 9, 6, "#ffcf3c", METAL);
    let full = max(1.0, value / 100 * tall);
    shape3(DRUM, x, 8, z + full / 2, 16, 16, full, c, NEON);
    shape3(DRUM, x, 8, z + full, 15.6, 15.6, 0.8, "#ffffff", NEON);
    for k in 4 {
        let u = (t * 0.5 + k * 0.25) % 1.0;
        shape3(BALL, x + 4 * sin(k * 2.6), 16.4, z + full * u, 1.8, 1, 1.8, "#ffffff");
    }
    for k in 4 { rod3(x + 9.6 * cos(k * PI / 2 + 0.78), 8 + 9.6 * sin(k * PI / 2 + 0.78), z, x + 9.6 * cos(k * PI / 2 + 0.78), 8 + 9.6 * sin(k * PI / 2 + 0.78), z + tall, 0.8, "#cfc4ff", METAL); }
    let ring = z + target / 100 * tall;
    hoop3(x, 8, ring, if low { 11.4 + 0.8 * sin(t * 8) } else { 11.0 }, 0.9, "#ffe03c", NEON);
}

fn store(t: f64, age: f64, k: i64, useful: bool) {
    scene3(t, 0, 0.36, 1, "#6a4fd0", "#ffb3cf", 80, 14, 26, 420);
    // A supply room: checkered floor, shelves full of boxes.
    for i in 84 { shape3(BLOCK, -20 + (i % 14) * 16.0, -20 + (i / 14) * 18.0, -2, 16, 18, 4, if (i % 14 + i / 14) % 2 == 0 { "#ffd9a8" } else { "#f7c48e" }); }
    shape3(BLOCK, 80, -32, 40, 260, 6, 90, "#8f78ec");
    for i in 9 { shape3(BLOCK, i * 20.0, -28.6, 40, 1.6, 1, 90, "#a08af5"); }
    for r in 2 {
        shape3(BLOCK, 48, -24, 32 + r * 21, 108, 12, 2, "#ffcf9a", GRAIN);
        for i in 8 {
            let seed = scenic_seed(i + r * 9);
            shape3(ROUND, 2 + i * 13.2, -24, 38 + r * 21 + seed * 2, 10, 9, 10 + seed * 4, ["#ff7f9c", "#ffc24a", "#5fd6b0", "#6fa8ff"][(i * 3 + r) % 4]);
            shape3(BLOCK, 2 + i * 13.2, -19.2, 38 + r * 21, 2.4, 0.8, 9, "#ffffff");
        }
    }

    // The crate on its pad: it rattles, springs open and shuts again.
    let settle = ease_in_out(clamp((1.7 - age) / 0.28, 0, 1));
    let open = ease_in_out(clamp(age / 0.24, 0, 1)) * settle;
    let shake = if age > -0.4 && age < 0 { 1.0 * sin(t * 74) } else { 0.0 };
    let glow = ["#d8ccf0", "#ff6f94", "#ffc83c"][k];
    shape3(DRUM, 54, 14, 1, 48, 48, 2.4, "#5b48b8");
    hoop3(54, 14, 2.6, 21, 0.9, glow, NEON);
    push3(54 + shake, 14, 2 + abs(shake), -0.16);
    shape3(ROUND, 0, 0, 8, 30, 20, 15, "#ff9340");
    for j in 2 { shape3(BLOCK, j * 20 - 10.0, 0, 8, 4, 20.8, 15.6, "#ffe07a", METAL); }
    if open > 0 { shape3(BLOCK, 0, 0, 15.6, 26, 16, 1, glow, NEON); }
    push3(0, -10, 15.6, 0, open * 1.9);
    shape3(ROUND, 0, 10, 2.6, 31, 21, 6, "#ffa956");
    for j in 2 { shape3(BLOCK, j * 20 - 10.0, 10, 2.6, 4, 21.6, 6.6, "#ffe07a", METAL); }
    shape3(ROUND, 0, 20.6, 0.6, 6, 2, 6, "#5b48b8");
    pop3();
    pop3();

    if age > 0.08 && age < 1.7 {
        // The gift hops up, then flies to the tube it fills.
        let up = ease_in_out(clamp((age - 0.08) / 0.3, 0, 1));
        let go = if k == 0 { 0.0 } else { ease_in_out(clamp((age - 0.5) / 0.4, 0, 1)) };
        let gx = mix_value(54, if k == 1 { 112.0 } else { 141.0 }, go);
        let gz = 16 + 20 * up + 34 * go * (1 - go) + 24 * go;
        let size = 1.25 * up * (if k == 0 { settle } else { 1 - 0.9 * clamp((go - 0.8) * 5, 0, 1) });
        if size > 0.15 {
            push3(gx, 18, gz, 0.4 * sin(t * 4), 0, 0, size);
            reward(k);
            pop3();
        }
        for j in 16 {
            let a = j * 2.4;
            let f = (age * 1.3 + scenic_seed(j)) % 1.0;
            let d = 2.6 * (1 - f) * settle;
            shape3(GEM, 54 + 17 * cos(a), 14 + 11 * sin(a), 16 + f * 26, d, d, 1.8 * d, glow, NEON);
        }
        light3(54, 26, 26, 34 * settle);
    }
}

// The player: knocked about in the second before each crate, then cheering or shrugging.
fn customer(t: f64, age: f64, good: bool, health: f64) {
    let hurt = age > -1.4 && age < -0.2;
    let hop = if good && age > 0.5 && age < 1.5 { 7 * abs(sin((age - 0.5) * PI * 2)) } else { 0.0 };
    push3(18 + (if hurt { 1.6 * sin(t * 47) } else { 0.0 }), 18, hop, 0.5, 0, if hurt { 0.2 * sin(t * 21) } else { 0.0 }, 1.55);
    bot3(if hurt { t * 12 } else { 0.0 }, if hurt { "#ff6f7c" } else if health < 28 { "#ffb0a0" } else { "#ffffff" });
    pop3();
    if hurt {
        for j in 6 {
            let f = (t * 2.6 + j * 0.167) % 1.0;
            shape3(GEM, 18 + 15 * f * cos(j * 1.047), 26, 14 + 15 * f * sin(j * 1.047), 3 * (1 - f), 3 * (1 - f), 4 * (1 - f), "#ffe03c", NEON);
        }
    }
}

export "smart-loot" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let smart = toggle("smart");
    let target = number_control("target", 60);
    play_out(smart, target);
    let t = time % LOOP;
    let i = clamp(floor((t - FIRST + 1.5) / GAP), 0.0, CRATES - 1.0) as i64;
    let age = t - crate_time(i);
    let health = level(0, t);
    let ammo = level(1, t);

    // Count totals up to the current playback time.
    var useful = 0;
    var wasted = 0;
    var done = 0;
    for k in CRATES {
        if t < crate_time(k) + 0.9 { continue; }
        done += 1;
        if verdict[k] == 1 { useful += 1; }
        if verdict[k] == 2 { wasted += 1; }
    }

    store(t, age, kind[i], verdict[i] == 1);
    customer(t, age, verdict[i] == 1, health);
    tube(112, health, target, "#ff4f74", t);
    tube(141, ammo, target, "#ffb01f", t);
    // The last six crates stand along the front: green if the gift was needed, red if it was wasted.
    for j in 6 {
        let k = done - 6 + j;
        let x = 16 + j * 25.6;
        let c = if k < 0 { "#a08af5" } else if verdict[k] == 1 { "#2fe08a" } else if verdict[k] == 2 { "#ff4058" } else { "#b9aee0" };
        shape3(ROUND, x, 50, 0.8, 21, 13, 4, c);
        if k < 0 { continue; }
        push3(x - (if verdict[k] > 0 { 4.0 } else { 0.0 }), 50, 7.4, 0, 0, 0, 0.82);
        reward(kind[k]);
        pop3();
        if verdict[k] == 1 {
            rod3(x + 3, 52, 6.4, x + 5, 52, 4.4, 0.9, "#ffffff");
            rod3(x + 5, 52, 4.4, x + 9, 52, 9.6, 0.9, "#ffffff");
        } else if verdict[k] == 2 {
            rod3(x + 3.4, 52, 4.6, x + 8.6, 52, 9.6, 0.9, "#ffffff");
            rod3(x + 3.4, 52, 9.6, x + 8.6, 52, 4.6, 0.9, "#ffffff");
        }
    }
    finish3();

    round_rect(4, 4, 56, 9.6, 3, "rgba(44,26,110,0.92)");
    label(if smart { "SMART CRATE" } else { "PLAIN TABLE" }, 32, 6.7, if smart { "#ffe03c" } else { WHITE }, 4.6, 1);
    round_rect(63, 4, 44, 9.6, 3, "rgba(14,122,76,0.95)");
    label("NEEDED", 67, 6.8, WHITE, 4.2);
    label_number(useful, 0, 103, 6.4, WHITE, 5.4, 2);
    round_rect(110, 4, 46, 9.6, 3, "rgba(178,28,60,0.95)");
    label("WASTED", 114, 6.8, WHITE, 4.2);
    label_number(wasted, 0, 152, 6.4, WHITE, 5.4, 2);

    let hx = screen3(0, 112, 20, 4);
    let ax = screen3(0, 141, 20, 4);
    let ly = screen3(1, 112, 20, 5);
    round_rect(hx - 12.5, ly - 3.5, 25, 7, 2.4, "rgba(44,26,110,0.95)");
    label("HEALTH", hx - 10.5, ly - 1.6, "#ffb0c4", 3.2);
    label_number(health, 0, hx + 10.8, ly - 2, WHITE, 4.2, 2);
    round_rect(ax - 12.5, ly - 3.5, 25, 7, 2.4, "rgba(44,26,110,0.95)");
    label("AMMO", ax - 10.5, ly - 1.6, "#ffe0a0", 3.2);
    label_number(ammo, 0, ax + 10.8, ly - 2, WHITE, 4.2, 2);
}
