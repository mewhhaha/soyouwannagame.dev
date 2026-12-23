namespace pseudo_random_crits_lesson;
import stage;
import std;
import math;

let LOOP = 14.0;
let ATTACKS = 1500;    // attacks counted in the histogram
let WINDOW = 24;       // attacks shown as pillars
let SWING = 0.4;       // seconds per attack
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

// ---- the picture ----
fn garden(time: f64) {
    shape3(BLOCK, 80, 40, -4, 520, 330, 6, "#5d7f4a", GRAIN);
    shape3(DRUM, 80, 22, -0.9, 104, 50, 1.4, "#cbb591", GRAIN);
    shape3(DRUM, 80, 22, -0.3, 86, 40, 0.8, "#ddc9a4", GRAIN);
    for i in 22 {
        let x = -40 + i * 11.5 + 5 * scenic_seed(i);
        pine3(x, -20 - 22 * scenic_seed(i + 50), 0, 1.3 + 0.8 * scenic_seed(i + 20));
    }
    // The shrine gate.
    for k in 2 {
        let x = 58 + k * 44.0;
        rod3(x, -8, 0, x, -8, 34, 2.1, "#d9402f");
        shape3(DRUM, x, -8, 1, 6, 6, 2.4, "#2c2733");
    }
    shape3(BLOCK, 80, -8, 27, 56, 2.4, 2.8, "#d9402f");
    shape3(BLOCK, 80, -8, 34.4, 66, 4.2, 3.4, "#d9402f");
    shape3(BLOCK, 80, -8, 37, 70, 5.4, 2, "#2c2733");
    shape3(BLOCK, 80, -7, 30.8, 6, 2, 5, "#ffd061");
    // Stone lanterns.
    for k in 4 {
        let x = [22, 40, 120, 138][k];
        let y = [12, -2, -2, 12][k];
        shape3(DRUM, x, y, 3, 2.6, 2.6, 6, "#8d8a95", GRAIN);
        shape3(BLOCK, x, y, 7.4, 4.4, 4.4, 3.4, "#ffc766", NEON);
        shape3(CONE, x, y, 10.6, 8.4, 8.4, 3.4, "#6b6876", GRAIN);
        light3(x, y, 8, 26);
    }
    for i in 26 {
        // Petals on the wind.
        let u = (time * (0.05 + 0.04 * scenic_seed(i)) + scenic_seed(i + 9)) % 1.0;
        shape3(GEM, 170 - 180 * u, -10 + 70 * scenic_seed(i + 30), 40 - 38 * u + 2 * sin(time * 2 + i), 0.9, 0.9, 0.4, "#ffb3cf", 0, time + i);
    }
}

// The fighter's sword goes up slowly and comes down at 0.35 of the way through each attack.
fn fighter(u: f64, crit: bool) {
    let up = clamp(u / 0.25, 0.0, 1.0);
    let cut = clamp((u - 0.25) / 0.10, 0.0, 1.0);
    let back = clamp((u - 0.55) / 0.4, 0.0, 1.0);
    let lunge = 5 * cut * (1 - back);
    let swing = -0.5 - 0.9 * up * (1 - cut) + 1.9 * cut * (1 - back);
    push3(65 + lunge, 22, if crit { 5 * sin(PI * clamp(u / 0.35, 0.0, 1.0)) } else { 0.0 }, 0.3, 0, 0, 1.25);
    scout3(1.1, "#2f6fd6", "#e9edf6", true);
    push3(3.6, -2, 8, 0, 0, swing);
    rod3(0, 0, -1.6, 0, 0, 1.6, 0.6, "#5a3a24");
    shape3(BLOCK, 0, 0, 1.8, 3.6, 1.2, 0.8, "#ffc54e", METAL);
    shape3(BLOCK, 0, 0, 8.4, 1.7, 0.6, 12.6, if crit { "#ffe27a" } else { "#eaf4ff" }, if crit { NEON } else { METAL });
    shape3(CONE, 0, 0, 15.6, 1.7, 0.6, 2, if crit { "#ffe27a" } else { "#eaf4ff" }, METAL);
    pop3();
    pop3();
}

// A straw training dummy on a spring.
fn dummy(since: f64, crit: bool) {
    let shake = if since < 0 { 0.0 } else { (if crit { 0.75 } else { 0.28 }) * exp(-since * 7) * cos(since * 26) };
    shape3(DRUM, 94, 22, 0.8, 11, 11, 1.6, "#6d4a31", GRAIN);
    push3(94, 22, 1, 0, 0, shake);
    rod3(0, 0, 0, 0, 0, 18, 1, "#8a5b38");
    shape3(DRUM, 0, 0, 9, 9, 9, 9, "#e8c069", GRAIN);
    for k in 2 { shape3(DRUM, 0, 0, 6.6 + k * 5, 9.5, 9.5, 0.9, "#a3522f"); }
    rod3(0, -9, 11, 0, 9, 11, 1.1, "#8a5b38");
    for k in 2 { shape3(BALL, 0, k * 18 - 9, 11, 3.6, 3.6, 3.6, "#e8c069", GRAIN); }
    shape3(BALL, 0, 0, 17.8, 8, 8, 8, "#f0d089", GRAIN);
    shape3(DRUM, 0, 0, 21, 10, 10, 1, "#a3522f");
    shape3(CONE, 0, 0, 23.4, 6.6, 6.6, 4.4, "#c2613a");
    for k in 2 { shape3(BALL, -3.6, k * 3 - 1.5, 18.4, 0.9, 1.2, 1.6, INK); }
    pop3();
}

fn bars(values: f64[:], x: f64, wide: f64, base: f64, top: f64, tall: f64, shift: f64, color: const u8[:]) {
    let bw = wide / BUCKETS;
    for b in BUCKETS {
        let h = values[b] / top * tall;
        if h > 0.2 { round_rect(x + b * bw + shift, base - h, bw * 0.4, h, min(0.8, h / 2), color); }
    }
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

    // The attack going on now, for the chosen rule.
    let now = (t / SWING) as i64;
    let u = t / SWING - now;
    let crit = if prd { crit_prd[now] == 1 } else { crit_random[now] == 1 };
    let since = (u - 0.35) * SWING;

    scene3(time, -0.05 + 0.03 * sin(time * 0.3), 0.46, 1.10, "#3d3f86", "#ffa77a", 80, 45, -2, 330);
    garden(time);
    fighter(u, crit);
    dummy(since, crit);
    if since >= 0 && crit {
        let grow = since / (SWING * 0.65);
        for i in 16 {
            let a = i * 0.3927;
            let d = 4 + 16 * sqrt(grow);
            shape3(GEM, 90 + d * cos(a), 27, 14 + d * sin(a), 2.6 * (1 - grow), 2.6 * (1 - grow), 2.6 * (1 - grow), if i % 2 == 0 { "#ffd447" } else { "#ff7a3c" }, NEON);
        }
    }
    // One pillar per attack: how likely it was to crit. The newest is on the right.
    shape3(BLOCK, 80, 58, 0.2, 140, 8.5, 1, "#3b3547", GRAIN);
    for i in WINDOW {
        let k = now - i;
        if k < 0 { continue; }
        let landed = i > 0 || since >= 0;
        let hit = landed && (if prd { crit_prd[k] == 1 } else { crit_random[k] == 1 });
        let p = if prd { chance_prd[k] } else { chance };
        let x = 143 - (i + u) * 5.6;
        if x < 14 { continue; }
        let h = max(0.8, p * 22);
        shape3(ROUND, x, 58, 0.7 + h / 2, 4.2, 4.2, h, if hit { "#ffd02e" } else if prd { "#7f7bff" } else { "#4a9bff" }, if hit { NEON } else { 0.0 });
        if hit { shape3(GEM, x, 58, 4.4 + h, 4.4, 4.4, 4.4, "#ffd02e", NEON, time * 2); }
    }
    finish3();

    // The damage number jumps off the dummy.
    if since >= 0 {
        let x = screen3(0, 94, 22, 26);
        let y = screen3(1, 94, 22, 26) - 14 * since / SWING;
        if crit {
            label("CRIT!", x + 0.4, y - 5.6, "#5a1d10", 8, 1.0);
            label("CRIT!", x, y - 6, "#ffe04a", 8, 1.0);
        } else {
            label("hit", x, y - 2, WHITE, 5, 1.0);
        }
    }
    opacity(0.84);
    round_rect(3, 3, if prd { 62.0 } else { 54.0 }, 9, 2.4, "#17142b");
    round_rect(3, 65, 154, 32, 2.4, "#17142b");
    opacity(1);
    label(if prd { "PSEUDO-RANDOM" } else { "TRUE RANDOM" }, 7, 5.4, if prd { SUN } else { SKY2 }, 4.4);

    // The histogram: how many attacks pass between crits.
    var top = 0.12;
    for b in BUCKETS { top = max(top, max(hist_random[b], hist_prd[b])); }
    bars(hist_random[..], 7, 98, 88, top, 17, 0.6, SKY2);
    bars(hist_prd[..], 7, 98, 88, top, 17, 3.2, SUN);
    rect(7, 88, 98, 0.4, "#6d6a94");
    for b in BUCKETS { label_number(b + 1, 0, 7 + (b + 0.5) * 98 / BUCKETS, 89.4, "#a7a3cf", 2.6, 1.0); }
    label("attacks between crits", 7, 67, "#c9c6ea", 3.2);
    label("15 or more", 105, 92.8, "#a7a3cf", 2.4, 2.0);

    // The longest drought of the whole run.
    rect(109.5, 69, 0.4, 24, "#3a3658");
    label("longest drought", 113, 67, "#c9c6ea", 3.2);
    label("random", 113, 75, SKY2, 4.2);
    label_number(worst_random, 0, 152, 73.6, SKY2, 7, 2.0);
    label("pseudo", 113, 86, SUN, 4.2);
    label_number(worst_prd, 0, 152, 84.6, SUN, 7, 2.0);
}
