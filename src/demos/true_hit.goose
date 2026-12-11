namespace true_hit_lesson;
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

let LOOP = 10.0;
let BUCKETS = 19;      // displayed chances 5%, 10% ... 95%
let MAX_ROLLS = 300;   // attacks simulated per displayed chance
let RATE = 50.0;       // attacks per second while the chart fills
let CX = 14.0;         // the chart: x from 14 to 152, y from 10 (100%) down to 64 (0%)
let CW = 138.0;
let CY = 10.0;
let CH = 54.0;

var seed = 1;
fn rnd() -> f64 {
    seed = (seed * 48271) % 2147483647;
    return seed / 2147483647.0;
}

// Attack `k` against a displayed chance: two random numbers, drawn the same way in both modes.
fn roll_a(bucket: i64, k: i64) -> f64 {
    seed = (bucket * 1000003 + k * 7919 + 17) % 2147483647;
    rnd();
    rnd();
    return rnd();
}
fn roll_b(bucket: i64, k: i64) -> f64 {
    seed = (bucket * 1000003 + k * 7919 + 17) % 2147483647;
    rnd();
    rnd();
    rnd();
    rnd();
    return rnd();
}

// The trick: roll twice, average, and compare with the displayed chance.
// One roll is the honest version. Two rolls pull the result towards the middle.
fn hits(bucket: i64, k: i64, shown: f64, twice: bool) -> bool {
    let a = roll_a(bucket, k);
    if !twice { return a < shown; }
    return (a + roll_b(bucket, k)) / 2 < shown;
}

// What the average of two rolls gives in the long run.
fn expected(shown: f64) -> f64 {
    if shown < 0.5 { return 2 * shown * shown; }
    return 1 - 2 * (1 - shown) * (1 - shown);
}

fn px_x(shown: f64) -> f64 { return CX + shown * CW; }
fn px_y(rate: f64) -> f64 { return CY + CH * (1 - rate); }

export "true-hit" fn draw(time: f64, dt: f64, ph: f64, py: f64, hover: bool) {
    let twice = toggle("twice");
    let pick = clamp(number_control("shown", 75), 5.0, 95.0);
    let t = time % LOOP;
    let rolls = min((t * RATE) as i64, MAX_ROLLS);
    let picked = clamp(round(pick / 5.0) as i64 - 1, 0, BUCKETS - 1);

    draw_image("bg/windmill.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.74)");
    rect(CX, CY, CW, CH, "#171a2e");
    // Gridlines at 25%, 50% and 75%.
    for g in 3 {
        let y = CY + CH * (g + 1) / 4.0;
        line(CX, y, CX + CW, y, "#262b46");
    }
    line(CX, CY + CH, CX + CW, CY + CH, "#5a6190");

    // One bar per displayed chance: how often attacks really hit.
    var picked_rate = 0.0;
    var picked_hits = 0;
    let bar_w = CW / BUCKETS;
    for b in BUCKETS {
        let shown = (b + 1) * 0.05;
        var count = 0;
        for k in rolls {
            if hits(b, k, shown, twice) { count += 1; }
        }
        let rate = if rolls > 0 { count as f64 / rolls } else { shown };
        let x = round(CX + b * bar_w) + 1.0;
        let top = round(px_y(rate));  // whole units, so the bar sits exactly on the axis
        rect(x, top, 6, CY + CH - top, if rate > shown + 0.04 { MOSS } else if rate < shown - 0.04 { RED } else { SKY });
        if b == picked {
            picked_rate = rate;
            picked_hits = count;
            box(x - 1, top - 1, 8, CY + CH - top + 1, WHITE);
        }
    }

    // The promise: a bar that matched the displayed chance would touch this line.
    line(px_x(0.0), px_y(0.0), px_x(1.0), px_y(1.0), WHITE, 2, 2);
    // The two-roll curve, for reference.
    if twice {
        for i in 40 {
            let a = i / 40.0;
            let c = (i + 1) / 40.0;
            line(px_x(a), px_y(expected(a)), px_x(c), px_y(expected(c)), SUN);
        }
    }
    write("REAL", 2, 2, "#9aa0c8");
    write(if twice { "TWO ROLLS" } else { "ONE ROLL" }, 118, 2, SUN);
    write("SHOWN CHANCE", 54, 67, "#9aa0c8");
    write("0", 12, 67, "#9aa0c8");
    write("100", 142, 67, "#9aa0c8");

    // The chosen chance: the last 40 attacks, hit or miss.
    write("SHOWN", 4, 75, WHITE);
    let end = write_num((picked + 1) * 5, 27, 75, SUN);
    write("%", end, 75, SUN);
    write("REAL", 4, 83, WHITE);
    let up = picked_rate >= (picked + 1) * 0.05 - 0.04;
    let real_end = write_num(round(picked_rate * 100) as i64, 27, 83, if up { MOSS } else { RED });
    write("%", real_end, 83, if up { MOSS } else { RED });
    for n in 40 {
        let k = rolls - 1 - n;
        if k < 0 { continue; }
        let x = 40 + (n % 20) * 6;
        let y = 76 + (n / 20) * 8;
        rect(x, y, 5, 6, if hits(picked, k, (picked + 1) * 0.05, twice) { MOSS } else { "#7a2e3a" });
    }
}
