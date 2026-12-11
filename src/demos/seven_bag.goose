namespace seven_bag_lesson;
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

let LOOP = 16.0;
let COUNT = 1400;   // pieces dealt for the histogram
let BUCKETS = 17;   // pieces between two of the chosen piece: 1 to 16, then 17 or more

// Seven block shapes as four cells each, (x, y) pairs.
let SHAPES = [0, 0, 1, 0, 2, 0, 3, 0,
              0, 0, 1, 0, 0, 1, 1, 1,
              0, 0, 1, 0, 2, 0, 1, 1,
              1, 0, 2, 0, 0, 1, 1, 1,
              0, 0, 1, 0, 1, 1, 2, 1,
              0, 0, 0, 1, 1, 1, 2, 1,
              2, 0, 0, 1, 1, 1, 2, 1];
let PAINT = ["#55d6ff", "#ffd447", "#b36bff", "#3ed598", "#ff5d6c", "#6f8cff", "#ff9f4a"];
let WIDTH = [4, 2, 3, 3, 3, 3, 3];
let SKY2 = "#6fa8ff";

var seed = 1;
fn rnd() -> f64 {
    seed = (seed * 48271) % 2147483647;
    return seed / 2147483647.0;
}

var random_deal: u8[1400] = [0; 1400];
var bag_deal: u8[1400] = [0; 1400];

// Pure random: every piece is a fresh pick of seven.
// The bag: put all seven in, shuffle, deal them, and when the bag is empty fill it again.
fn deal() {
    seed = 11;
    for k in COUNT { random_deal[k] = (rnd() * 7) as u8; }
    var bag = [0, 1, 2, 3, 4, 5, 6];
    for k in COUNT {
        let slot = k % 7;
        if slot == 0 {
            // Shuffle (Fisher-Yates).
            for i in 0..6 {
                let j = 6 - i;
                let pick = (rnd() * (j + 1)) as i64;
                let held = bag[j];
                bag[j] = bag[pick];
                bag[pick] = held;
            }
        }
        bag_deal[k] = bag[slot] as u8;
    }
}

// How many pieces pass between the chosen piece, and the longest stretch without it.
fn gaps(pieces: u8[:], count: i64, which: i64, out: f64[:]) -> i64 {
    for b in BUCKETS { out[b] = 0.0; }
    var gap = 0;
    var longest = 0;
    var total = 0;
    for k in count {
        gap += 1;
        if pieces[k] == which {
            out[min(gap, BUCKETS) - 1] += 1;
            total += 1;
            longest = max(longest, gap - 1);
            gap = 0;
        }
    }
    longest = max(longest, gap);
    if total > 0 {
        for b in BUCKETS { out[b] = out[b] / total; }
    }
    return longest;
}

fn piece(kind: i64, x: f64, y: f64, size: f64, alpha: f64) {
    opacity(alpha);
    let w = WIDTH[kind] * size;
    for c in 4 {
        let cx = SHAPES[kind * 8 + c * 2];
        let cy = SHAPES[kind * 8 + c * 2 + 1];
        rect(x - w / 2 + cx * size, y + cy * size, size - 0.5, size - 0.5, PAINT[kind]);
    }
    opacity(1);
}

export "seven-bag" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let bag = toggle("bag");
    let which = clamp(number_control("piece", 1), 1.0, 7.0) as i64 - 1;
    let t = time % LOOP;
    let count = max(1.0, min(COUNT * 1.0, t * 160.0)) as i64;
    deal();

    var hist_random: f64[17] = [0.0; 17];
    var hist_bag: f64[17] = [0.0; 17];
    let worst_random = gaps(random_deal[..], count, which, hist_random[..]);
    let worst_bag = gaps(bag_deal[..], count, which, hist_bag[..]);

    draw_image("bg/disco.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.74)");
    let start = (t * 3) as i64;

    // The queue: the next pieces to come. Gold lines mark where one bag ends.
    for i in 11 {
        let k = start + i;
        let kind = (if bag { bag_deal[k] } else { random_deal[k] }) as i64;
        let x = 12 + i * 13.6;
        piece(kind, x, 6, 3.0, if kind == which { 1.0 } else { 0.6 });
        if bag && k % 7 == 0 { line(x - 7.5, 2, x - 7.5, 16, SUN); }
    }
    write(if bag { "SEVEN BAG" } else { "PURE RANDOM" }, 5, 20, if bag { SUN } else { SKY2 });

    // The strip: a long run of deals. Only the chosen piece is lit, so droughts show as dark gaps.
    for i in 100 {
        let k = start + i;
        let kind = (if bag { bag_deal[k] } else { random_deal[k] }) as i64;
        let lit = kind == which;
        rect(5 + i * 1.5, 28, 1.2, 9, if lit { PAINT[kind] } else { "#242842" });
        if bag && k % 7 == 0 { rect(5 + i * 1.5, 38, 1.2, 2, SUN); }
    }

    // The histogram: how many pieces pass between two of the chosen piece.
    let base = 82.0;
    var top = 0.12;
    for b in BUCKETS { top = max(top, max(hist_random[b], hist_bag[b])); }
    rect(5, 46, 150, base - 46, "#171a2e");
    let bw = 150.0 / BUCKETS;
    for b in BUCKETS {
        let x = round(5 + b * bw) + 1;
        let hr = round(hist_random[b] / top * (base - 48));
        let hb = round(hist_bag[b] / top * (base - 48));
        rect(x, base - hr, 3, hr, SKY2);
        rect(x + 3, base - hb, 3, hb, SUN);
    }
    line(5, base, 155, base, "#5a6190");
    write("PIECES BETWEEN TWO OF THEM", 5, 85, "#9aa0c8");

    // The longest drought of the whole run.
    write("DROUGHT", 5, 93, WHITE);
    write("RANDOM", 40, 93, SKY2);
    write_num(worst_random, 66, 93, SKY2);
    write("BAG", 90, 93, SUN);
    write_num(worst_bag, 106, 93, SUN);
}
