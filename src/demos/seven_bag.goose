namespace seven_bag_lesson;
import stage;
import std;
import math;

let LOOP = 16.0;
let RATE = 1.5;      // pieces dealt per second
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

// ---- the picture ----
// A piece built from four cubes, standing up, centred on x with its feet at z.
fn piece(kind: i64, x: f64, y: f64, z: f64, size: f64, turn: f64, dim: bool) {
    push3(x, y, z, turn, 0, 0, size);
    for c in 4 {
        let cx = SHAPES[kind * 8 + c * 2] + 0.5 - WIDTH[kind] / 2.0;
        let cy = 1.5 - SHAPES[kind * 8 + c * 2 + 1];
        shape3(ROUND, cx, 0, cy, 0.96, 0.96, 0.96, if dim { "#3b3f5e" } else { PAINT[kind] });
        if !dim { shape3(BLOCK, cx - 0.12, 0.49, cy + 0.14, 0.42, 0.06, 0.42, "#ffffff"); }
    }
    pop3();
}

let BELT = 13.0;       // how high the belt is
let GAP = 17.0;        // from one piece to the next

fn workshop(t: f64, time: f64) {
    shape3(BLOCK, 80, 30, -4, 520, 340, 6, "#6d5a86", GRAIN);
    for i in 60 {
        shape3(BLOCK, -10 + (i % 12) * 17, -22 + i / 12 * 17.0, -0.9, 16.6, 16.6, 0.5, if (i % 12 + i / 12) % 2 == 0 { "#8a74a8" } else { "#7d6799" });
    }
    // The back wall, with windows and shelves of toys.
    shape3(BLOCK, 80, -30, 30, 260, 4, 66, "#ffb08a");
    shape3(BLOCK, 80, -28, 3, 260, 3, 8, "#a44e4a");
    for i in 5 {
        let x = 2 + i * 39.0;
        shape3(BLOCK, x, -28, 50, 25, 2, 20, "#fff0d8");
        shape3(BLOCK, x, -27.4, 50, 22, 2, 17, "#5fb4e0", NEON);
        shape3(BLOCK, x, -26, 50, 1.2, 1, 18, "#fff0d8");
        shape3(BLOCK, x, -26, 50, 23, 1, 1.2, "#fff0d8");
    }
    // The belt on its legs, with rollers that turn.
    shape3(BLOCK, 92, 14, BELT - 1.6, 164, 13, 1.6, "#2b2e44");
    for k in 2 { shape3(BLOCK, 92, 7 + 14 * k, BELT - 1, 164, 1.2, 3, "#ffbf3c", METAL); }
    let shift = (t * RATE * GAP) % 6.8;
    for i in 25 {
        let x = 8 + i * 6.8 + shift;
        if x < 174 { shape3(BLOCK, x, 14, BELT - 0.7, 1, 12.4, 0.4, "#565b7d"); }
    }
    for i in 5 {
        for k in 2 { rod3(14 + i * 38, 9 + 10 * k, 0, 14 + i * 38, 9 + 10 * k, BELT - 2, 0.9, "#4d5270", METAL); }
    }
}

// The sack the pieces come out of.
fn sack(t: f64, bag: bool, time: f64) {
    let u = t * RATE - floor(t * RATE);
    let squash = 0.10 * exp(-u * 6) * cos(u * 20);
    push3(10, 14, 0, 0, 0, 0, 1);
    shape3(BLOCK, 0, 0, 5, 20, 17, 10, "#9a5f3c", GRAIN);
    shape3(BALL, 0, 0, 19, 22 * (1 + squash), 19, 22 * (1 - squash), "#c98b52", GRAIN);
    shape3(DRUM, 0, 0, 29, 11, 11, 4, "#b57643", GRAIN);
    hoop3(0, 0, 28.4, 5.8, 0.8, "#ffd447", METAL);
    shape3(CONE, 0, 0, 33, 16, 16, 7, "#d99c60", GRAIN, 0, PI);
    if !bag {
        // Pure random: a die instead of a list of what is left.
        push3(20, 0, 34, time * 0.9, 0.5, time * 0.6);
        shape3(ROUND, 0, 0, 0, 9, 9, 9, "#fff5e6");
        for f in 3 {
            for q in 3 {
                let a = (q - 1) * 2.4;
                shape3(BALL, if f == 0 { 4.5 } else { a }, if f == 1 { 4.5 } else { a }, if f == 2 { 4.5 } else if f == 0 { -a } else { a }, 1.8, 1.8, 1.8, "#e0475c");
            }
        }
        pop3();
    }
    pop3();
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

    let next = floor(t * RATE) as i64;
    scene3(time, 0.03 * sin(time * 0.3), 0.34, 1.14, "#ffc58f", "#ffe3bd", 76, 40, 13, 340);
    workshop(t, time);
    sack(t, bag, time);
    if bag {
        // The shelf shows what is left in this bag: the pieces still to come are lit. Every piece can come out once before the bag is filled again.
        shape3(BLOCK, 90, -24, 30, 108, 9, 1.6, "#7a3b34", GRAIN);
        for q in 7 {
            let kind = bag_deal[next / 7 * 7 + q] as i64;
            let gone = q < next % 7;
            piece(kind, 45 + kind * 15.0, -23, 30.8, 3.6, 0, gone);
        }
    }
    // Pieces ride along the belt in the order they were dealt.
    for i in 11 {
        let k = next - i;
        if k < 0 { continue; }
        let kind = (if bag { bag_deal[k] } else { random_deal[k] }) as i64;
        let age = t * RATE - k;
        let x = 18 + age * GAP;
        let drop = 19 * max(0.0, 1 - age * 2.4) * (0.6 + 0.4 * cos(age * 5));
        piece(kind, x, 14, BELT + drop, 4.2, 0.15 * sin(k * 2.0), false);
        if kind == which {
            hoop3(x, 14, BELT + 0.3, 7.4, 0.6, "#ffffff", NEON);
            shape3(CONE, x, 14, BELT + 13 + sin(time * 6), 3.6, 3.6, 4, "#ffffff", NEON, 0, PI);
        }
        if bag && k % 7 == 0 && k > 0 {
            // A golden gate rides between one bag and the next.
            let gx = x + GAP / 2;
            for s in 2 { rod3(gx, 7.5 + 13 * s, BELT, gx, 7.5 + 13 * s, BELT + 13, 0.7, "#ffd447", NEON); }
            rod3(gx, 7.5, BELT + 13, gx, 20.5, BELT + 13, 0.7, "#ffd447", NEON);
        }
    }
    finish3();

    opacity(0.86);
    round_rect(3, 59, 154, 38, 2.4, "#1f1836");
    opacity(1);
    label(if bag { "SEVEN BAG" } else { "PURE RANDOM" }, 7, 61, if bag { SUN } else { SKY2 }, 4.4);

    // The strip: a hundred deals in a row. Only the chosen piece is lit, so droughts show as gaps.
    for i in 100 {
        let kind = (if bag { bag_deal[i] } else { random_deal[i] }) as i64;
        let lit = kind == which;
        round_rect(7 + i * 1.46, 67, 1.1, 4.6, 0.3, if lit { PAINT[kind] } else { "#3a3158" });
        if bag && i % 7 == 0 { rect(6.75 + i * 1.46, 72.2, 1.5, 0.8, SUN); }
    }
    label("one hundred deals", 153, 61.6, "#b9b0dd", 3.0, 2.0);

    // The histogram: how many pieces pass between two of the chosen piece.
    let base = 91.0;
    var top = 0.12;
    for b in BUCKETS { top = max(top, max(hist_random[b], hist_bag[b])); }
    let bw = 98.0 / BUCKETS;
    for b in BUCKETS {
        let x = 7 + b * bw;
        let hr = hist_random[b] / top * 13;
        let hb = hist_bag[b] / top * 13;
        rect(x + 0.6, base - hr, 2.2, hr, SKY2);
        rect(x + 3.0, base - hb, 2.2, hb, SUN);
        label_number(b + 1, 0, x + bw / 2, 92.2, "#a79dce", 2.5, 1.0);
    }
    rect(7, base, 98, 0.4, "#7a6fa8");
    label("pieces from one to the next", 7, 74.4, "#d6cff2", 3.0);

    // The longest drought of the whole run.
    rect(109.5, 75, 0.4, 19, "#4a3f70");
    label("longest drought", 113, 74.4, "#d6cff2", 3.0);
    label("random", 113, 80.4, SKY2, 4.0);
    label_number(worst_random, 0, 152, 79, SKY2, 6.6, 2.0);
    label("bag", 113, 88.6, SUN, 4.0);
    label_number(worst_bag, 0, 152, 87.4, SUN, 6.6, 2.0);
}
