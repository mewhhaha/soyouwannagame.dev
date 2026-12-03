namespace last_sliver_health_lesson;
import stage;
import std;
import math;

// A 3x5 pixel font, one bit per dot, so labels need no text support.
let CHARS = "0123456789%ABCDEFGHIJKLMNOPQRSTUVWXYZ:.- ";
let FONT = [31599, 11415, 29671, 29647, 23497, 31183, 31215, 29257, 31727, 31695, 21157, 11245, 27566, 31015, 27502, 31143, 31140, 31087, 23533, 29847, 4719, 23469, 18727, 24557, 31597, 31599, 31716, 31609, 27565, 31183, 29842, 23407, 23402, 23549, 23213, 23186, 29351, 1040, 2, 448, 0];


fn write(text: const u8[:], x: f64, y: f64, colour: const u8[:]) {
    for n in 0..text.len {
        for k in 0..CHARS.len {
            if CHARS[k] == text[n] {
                let g = FONT[k];
                for dot in 15 {
                    if (g / (1 << (14 - dot))) % 2 == 1 {
                        rect(x + n * 4 + dot % 3, y + dot / 3, 1, 1, colour);
                    }
                }
            }
        }
    }
}

// Write a whole number; returns the x just after it.
fn write_num(n: i64, x: f64, y: f64, colour: const u8[:]) -> f64 {
    var digits = 1;
    var rest = n / 10;
    while rest > 0 { digits += 1; rest /= 10; }
    var p = 1;
    for i in digits - 1 { p *= 10; }
    var at = x;
    for i in digits {
        let d = (n / p) % 10;
        let g = FONT[d];
        for dot in 15 {
            if (g / (1 << (14 - dot))) % 2 == 1 { rect(at + dot % 3, y + dot / 3, 1, 1, colour); }
        }
        at += 4;
        p /= 10;
    }
    return at;
}

let LOOP = 48.0;     // thirty fights, then it starts over
let ROUND = 1.6;     // seconds per fight
let ROUNDS = 30;
let FIRST = 0.1;     // when the first hit lands, and the gap between hits
let GAP = 0.09;
let SLIVER = 15.0;   // the last 15% of the bar
let BAR_X = 28.0;
let BAR_W = 124.0;

// A tiny random number generator: the same seed always gives the same fight.
var seed = 1;
fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

fn hit_count(r: i64) -> i64 {
    seed = r * 7919 + 29;
    rnd();
    return 5 + (rnd() * 5) as i64;
}
// Damage of hit `i` in fight `r`, in percent of a full bar.
fn hit_damage(r: i64, i: i64) -> f64 {
    seed = r * 7919 + 29 + (i + 1) * 104729;
    rnd();
    rnd();
    return 5.0 + rnd() * 13.0;
}

// The trick. Above the sliver a hit costs what it says. Inside the sliver the bar
// still shows the same amount of drop per point, but the player really has `worth`
// times as many hit points there, so each hit drains the bar `worth` times slower.
fn take_hit(bar: f64, damage: f64, worth: f64) -> f64 {
    var b = bar;
    var d = damage;
    if b > SLIVER {
        if d <= b - SLIVER { return b - d; }
        d -= b - SLIVER;
        b = SLIVER;
    }
    return b - d / worth;
}

// What the shown bar reads in fight `r` after `shots` hits. Zero or less means dead.
fn bar_after(r: i64, shots: i64, worth: f64) -> f64 {
    var b = 100.0;
    for i in shots {
        b = take_hit(b, hit_damage(r, i), worth);
        if b <= 0 { return b; }
    }
    return b;
}

// 0 = clean win, 1 = close escape (alive with the shown bar in the sliver), 2 = dead.
fn outcome(r: i64, worth: f64) -> i64 {
    let b = bar_after(r, hit_count(r), worth);
    if b <= 0 { return 2; }
    if b <= SLIVER { return 1; }
    return 0;
}

// The real hit points left, counted in "ordinary" percent.
fn real_points(bar: f64, worth: f64) -> f64 {
    if bar > SLIVER { return bar + SLIVER * (worth - 1); }
    return max(bar, 0.0) * worth;
}

fn draw_bar(y: f64, label: const u8[:], bar: f64, worth: f64, real: bool) {
    write(label, 3, y + 2, "#9aa0c8");
    let total = if real { 100.0 + SLIVER * (worth - 1) } else { 100.0 };
    let sliver_w = (if real { SLIVER * worth } else { SLIVER }) / total * BAR_W;
    let amount = (if real { real_points(bar, worth) } else { max(bar, 0.0) }) / total * BAR_W;
    rect(BAR_X - 1, y - 1, BAR_W + 2, 10, "#05050a");
    rect(BAR_X, y, BAR_W, 8, "#1c2038");
    // The sliver gets its own tint so the bonus can be seen on the real bar.
    if real && worth > 1 { rect(BAR_X, y, sliver_w, 8, "#2a3a44"); }
    let low = bar <= SLIVER;
    rect(BAR_X, y, amount, 8, if low { RED } else { MOSS });
    line(BAR_X + sliver_w, y - 2, BAR_X + sliver_w, y + 10, GOLD);
}

fn blob(x: f64, y: f64, w: f64, h: f64, body: const u8[:], dark: const u8[:], squint: bool) {
    ell(x, y + h + 1, w * 0.9, 2.2, "#06060c");
    ell(x, y, w, h, dark);
    ell(x, y - 1, w - 1.2, h - 1.2, body);
    let ey = y - h * 0.25;
    if squint {
        line(x - 5, ey - 1, x - 2, ey + 1, INK);
        line(x - 5, ey + 1, x - 2, ey - 1, INK);
        line(x + 2, ey - 1, x + 5, ey + 1, INK);
        line(x + 2, ey + 1, x + 5, ey - 1, INK);
    } else {
        ell(x - 3.5, ey, 1.8, 2.4, WHITE);
        ell(x + 3.5, ey, 1.8, 2.4, WHITE);
        ell(x - 3.0, ey + 0.4, 0.9, 1.2, INK);
        ell(x + 4.0, ey + 0.4, 0.9, 1.2, INK);
    }
}

export "last-sliver-health" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let worth = if toggle("sliver") { max(1.0, number_control("worth", 2)) } else { 1.0 };
    let t = time % LOOP;
    let r = min((t / ROUND) as i64, ROUNDS - 1);
    let local = t - r * ROUND;

    // Replay the current fight up to now.
    let total_hits = hit_count(r);
    var shots = 0;
    for i in total_hits {
        if local >= FIRST + i * GAP { shots = i + 1; }
    }
    let bar = bar_after(r, shots, worth);
    let dead = bar <= 0;
    let last_hit = FIRST + (shots - 1) * GAP;
    let since = local - last_hit;

    // Count the fights that are over.
    var escapes = 0;
    var deaths = 0;
    for k in r {
        let o = outcome(k, worth);
        if o == 1 { escapes += 1; }
        if o == 2 { deaths += 1; }
    }

    rect(0, 0, 160, 100, "#10121f");
    rect(0, 70, 160, 30, "#171a2e");
    draw_bar(6, "SHOWN", bar, worth, false);
    draw_bar(20, "REAL", bar, worth, true);

    // The fight: a blob and a brute, a little jolt on every hit.
    let jolt = if shots > 0 && since < 0.08 && !dead { 1.0 - since / 0.08 } else { 0.0 };
    let hx = 44.0 - 3 * jolt;
    let sink = if dead { min(1.0, since * 3) * 5.0 } else { 0.0 };
    blob(hx, 52 + sink, 11, 9 - sink * 0.4, if dead { "#6d7299" } else { SKY }, "#2a4a9a", dead);
    if jolt > 0 { ell(hx, 50, 14, 12, "rgba(255,93,108,0.35)"); }
    let lunge = if shots > 0 && since < 0.08 { 6.0 * (1 - since / 0.08) } else { 0.0 };
    blob(118 - lunge, 52, 12, 11, RED, "#8a2a38", false);
    if jolt > 0 {
        cross(hx + 10, 46, WHITE, 3 + 4 * jolt);
    }
    // Survived on a sliver: a gold ring around the blob once the fight is over.
    if local > FIRST + total_hits * GAP && !dead && bar <= SLIVER {
        ring(44, 53, 13 + sin(time * 8), GOLD);
        write("PHEW", 36, 32, GOLD);
    }
    if local > FIRST + total_hits * GAP && dead { write("DEAD", 36, 32, RED); }

    // One pip per fight: green clean win, gold close escape, red dead.
    for k in ROUNDS {
        let x = 6 + k * 5;
        var colour = "#2a2f48";
        if k < r {
            let o = outcome(k, worth);
            colour = if o == 2 { RED } else if o == 1 { GOLD } else { MOSS };
        }
        rect(x, 76, 4, 6, colour);
    }
    write("CLOSE ESCAPES", 6, 87, GOLD);
    write_num(escapes, 62, 87, GOLD);
    write("DEATHS", 92, 87, RED);
    write_num(deaths, 120, 87, RED);
}
