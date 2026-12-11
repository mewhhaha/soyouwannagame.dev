namespace pseudo_random_crits_lesson;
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

let LOOP = 14.0;
let ATTACKS = 1500;    // attacks counted in the histogram
let WINDOW = 60;       // attacks shown in the strip
let BUCKETS = 15;      // the histogram: attacks between crits, 1 to 14 and 15 or more
let SKY2 = "#6fa8ff";

var seed = 1;
fn rnd() -> f64 {
    seed = (seed * 48271) % 2147483647;
    return seed / 2147483647.0;
}

var roll: f64[1500] = [0.0; 1500];
var crit_random: u8[1500] = [0; 1500];
var crit_prd: u8[1500] = [0; 1500];
var chance_prd: f64[1500] = [0.0; 1500];

// With step c, the chance on the nth attack since the last crit is n * c.
// How often does that crit overall? Find the c that makes it exactly `chance`.
fn crit_rate(c: f64) -> f64 {
    var survive = 1.0;
    var expected = 0.0;
    for n in 1..200 {
        expected += survive;
        let p = min(1.0, n * c);
        survive *= 1 - p;
        if p >= 1.0 { break; }
    }
    return 1.0 / expected;
}
fn prd_step(chance: f64) -> f64 {
    var lo = 0.0;
    var hi = chance;
    for i in 28 {
        let mid = (lo + hi) / 2;
        if crit_rate(mid) < chance { lo = mid; } else { hi = mid; }
    }
    return (lo + hi) / 2;
}

// Both modes see the same random numbers, so the difference is only the rule.
fn simulate(chance: f64) {
    seed = 7;
    let step = prd_step(chance);
    var misses = 0;
    for k in ATTACKS {
        let u = rnd();
        roll[k] = u;
        crit_random[k] = if u < chance { 1 } else { 0 };
        // Pseudo-random: the chance grows with every miss and starts over after a crit.
        let p = min(1.0, (misses + 1) * step);
        chance_prd[k] = p;
        if u < p {
            crit_prd[k] = 1;
            misses = 0;
        } else {
            crit_prd[k] = 0;
            misses += 1;
        }
    }
}

// How often each gap between crits happened, and the longest run of misses.
fn gaps(crits: u8[:], count: i64, out: f64[:]) -> i64 {
    for b in BUCKETS { out[b] = 0.0; }
    var gap = 0;
    var longest = 0;
    var total = 0;
    for k in count {
        gap += 1;
        if crits[k] == 1 {
            out[min(gap, BUCKETS) - 1] += 1;
            total += 1;
            gap = 0;
        } else {
            longest = max(longest, gap);
        }
    }
    longest = max(longest, gap);
    if total > 0 {
        for b in BUCKETS { out[b] = out[b] / total; }
    }
    return longest;
}

export "pseudo-random-crits" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let chance = clamp(number_control("chance", 25), 10.0, 50.0) / 100.0;
    let prd = toggle("prd");
    let t = time % LOOP;
    let count = max(1.0, min(ATTACKS * 1.0, t * 250.0)) as i64;
    simulate(chance);

    var hist_random: f64[15] = [0.0; 15];
    var hist_prd: f64[15] = [0.0; 15];
    let worst_random = gaps(crit_random[..], count, hist_random[..]);
    let worst_prd = gaps(crit_prd[..], count, hist_prd[..]);

    draw_image("bg/shrine.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.74)");

    // The strip: the last attacks of the chosen mode. Gold squares are crits.
    // Under each one, how likely that attack was to crit.
    let start = (t * 10) as i64;
    let sw = 150.0 / WINDOW;
    for i in WINDOW {
        let k = start + i;
        let crit = if prd { crit_prd[k] == 1 } else { crit_random[k] == 1 };
        let p = if prd { chance_prd[k] } else { chance };
        let x = 5 + i * sw;
        rect(x, 4, sw - 0.6, 5, if crit { SUN } else { "#2a2f48" });
        let h = round(p * 20);
        rect(x, 32 - h, sw - 0.6, h, if crit { SUN } else { "#3a4a9a" });
    }
    line(5, 32, 155, 32, "#5a6190");
    write("CHANCE", 5, 34, "#9aa0c8");
    write(if prd { "PSEUDO-RANDOM" } else { "TRUE RANDOM" }, 88, 34, if prd { SUN } else { SKY2 });

    // The histogram: how many attacks pass between crits.
    let base = 80.0;
    var top = 0.12;
    for b in BUCKETS { top = max(top, max(hist_random[b], hist_prd[b])); }
    rect(5, 44, 150, base - 44, "#171a2e");
    let bw = 150.0 / BUCKETS;
    for b in BUCKETS {
        let x = 5 + b * bw;
        let hr = round(hist_random[b] / top * (base - 46));
        let hp = round(hist_prd[b] / top * (base - 46));
        rect(round(x) + 1, base - hr, 4, hr, SKY2);
        rect(round(x) + 5, base - hp, 4, hp, SUN);
    }
    line(5, base, 155, base, "#5a6190");
    write("ATTACKS BETWEEN CRITS", 5, 83, "#9aa0c8");

    // The longest drought of the whole run.
    write("DROUGHT", 5, 92, WHITE);
    write("RANDOM", 40, 92, SKY2);
    write_num(worst_random, 66, 92, SKY2);
    write("PRD", 90, 92, SUN);
    write_num(worst_prd, 106, 92, SUN);
}
