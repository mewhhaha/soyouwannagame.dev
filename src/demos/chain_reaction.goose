namespace chain_reaction_lesson;
import stage;
import kit;
import std;
import math;

// A falling-blob board. Groups of four or more touching blobs of one colour pop, everything
// above falls, and the fall can make new groups, which pop in turn. Each link multiplies the score.

let COLS = 6;
let ROWS = 10;
let CELL = 9.0;
let RB = 4.2;    // blob radius
let BX = 6.0;
let BY = 5.0;
let LOOP = 400.0;

let BLOB = [RED, MOSS, SKY, SUN, "#b36bff"];

// A hand-built stack, top row first. R G B Y P are the five colours. One group of four is
// ready to pop; everything after it is set up to fall into place.
let STACK = ["......",
             ".BR..R",
             ".PR..Y",
             ".PY.BB",
             "PYRYBY",
             "YYBPRB",
             "BPYGYB",
             "RRYGPB",
             "YYBRRR",
             "YYGGPP"];

// The score multiplier for the first twelve links of a chain.
let CHAIN_POWER = [0, 8, 16, 32, 64, 96, 128, 160, 192, 224, 256, 288];
let BAR_MAX = 10000.0;

let HOLD = 0;
let FIND = 1;
let POP = 2;
let FALL = 3;
let DONE = 4;
let LENGTH = [1.4, 0.55, 0.38, 0.4, 2.4];

struct Game {
    kind: i64[60] = [0; 60],
    mark: i64[60] = [0; 60],
    oy: f64[60] = [0.0; 60],        // how far above its cell a falling blob is drawn, in cells
    step: i64 = 0, t: f64 = 0, chain: i64 = 0, score: i64 = 0,
    links: i64[12] = [0; 12],       // score of each link so far
    pops_x: f64 = 0, pops_y: f64 = 0, pops: i64 = 0,
}
var g = Game {};

fn load_stack() {
    g = Game {};
    for r in ROWS {
        for c in COLS {
            let ch = STACK[r][c];
            var k = 0;
            if ch == 'R' { k = 1; } else if ch == 'G' { k = 2; } else if ch == 'B' { k = 3; }
            else if ch == 'Y' { k = 4; } else if ch == 'P' { k = 5; }
            g.kind[r * COLS + c] = k;
        }
    }
}

// Mark every blob that sits in a group of four or more of its own colour (up and down, left and
// right, not diagonal). A flood fill from each unvisited blob finds its group.
fn find_groups() -> i64 {
    var seen = [0; 60];
    var stack = [0; 60];
    var members = [0; 60];
    for i in 60 { g.mark[i] = 0; }
    var total = 0;
    for start in 60 {
        if g.kind[start] != 0 && seen[start] == 0 {
            let colour = g.kind[start];
            var top = 0;
            var count = 0;
            stack[0] = start;
            top = 1;
            seen[start] = 1;
            while top > 0 {
                top -= 1;
                let i = stack[top];
                members[count] = i;
                count += 1;
                let c = i % COLS;
                let r = i / COLS;
                for d in 4 {
                    let nc = c + (if d == 0 { 1 } else if d == 1 { -1 } else { 0 });
                    let nr = r + (if d == 2 { 1 } else if d == 3 { -1 } else { 0 });
                    if nc >= 0 && nc < COLS && nr >= 0 && nr < ROWS {
                        let j = nr * COLS + nc;
                        if g.kind[j] == colour && seen[j] == 0 {
                            seen[j] = 1;
                            stack[top] = j;
                            top += 1;
                        }
                    }
                }
            }
            if count >= 4 {
                for m in count { g.mark[members[m]] = 1; }
                total += count;
            }
        }
    }
    return total;
}

// Remove the marked blobs and let everything above drop to the lowest free cell.
fn pop_and_fall() {
    for i in 60 {
        if g.mark[i] == 1 { g.kind[i] = 0; g.mark[i] = 0; }
    }
    for c in COLS {
        var low = ROWS - 1;
        for k in ROWS {
            let r = ROWS - 1 - k;
            let i = r * COLS + c;
            if g.kind[i] != 0 {
                if r != low {
                    g.kind[low * COLS + c] = g.kind[i];
                    g.oy[low * COLS + c] = r - low;
                    g.kind[i] = 0;
                }
                low -= 1;
            }
        }
    }
}

fn start_link(n: i64, multiply: bool) {
    g.chain += 1;
    let power = if multiply { max(CHAIN_POWER[min(g.chain - 1, 11)], 1) } else { 1 };
    let gain = n * 10 * power;
    g.score += gain;
    if g.chain <= 12 { g.links[g.chain - 1] = gain; }
    // Where the popup goes: the middle of everything that popped.
    var sx = 0.0;
    var sy = 0.0;
    for i in 60 {
        if g.mark[i] == 1 { sx += i % COLS; sy += i / COLS; }
    }
    g.pops_x = sx / n;
    g.pops_y = sy / n;
    g.pops = power;
    g.step = FIND;
    g.t = 0;
}

fn next_step(multiply: bool) {
    g.t = 0;
    if g.step == HOLD {
        let n = find_groups();
        if n > 0 { start_link(n, multiply); }
    } else if g.step == FIND {
        g.step = POP;
    } else if g.step == POP {
        pop_and_fall();
        g.step = FALL;
    } else if g.step == FALL {
        for i in 60 { g.oy[i] = 0.0; }
        // Check again: did the fall make a new group?
        let n = find_groups();
        if n > 0 { start_link(n, multiply); } else { g.step = DONE; }
    } else {
        load_stack();
    }
}

fn blob(kind: i64, cx: f64, cy: f64, s: f64) {
    if kind == 0 || s <= 0.01 { return; }
    ell(cx, cy, RB * s, RB * s, BLOB[kind - 1]);
    for eye in 2 {
        let ex = cx + (eye * 2 - 1) * 1.25 * s;
        ell(ex, cy, 1.22 * s, 1.75 * s, WHITE);
        ell(ex + 0.25 * s, cy + 0.25 * s, 0.68 * s, 1.14 * s, INK);
    }
    opacity(0.65);
    ell(cx - 1.2 * s, cy - 1.4 * s, 1.4 * s, 1.2 * s, WHITE);
    opacity(1.0);
}

fn draw_board(multiply: bool) {
    rect(BX - 1, BY - 1, COLS * CELL + 2, ROWS * CELL + 2, BG2);
    let p = clamp(g.t / LENGTH[g.step], 0.0, 1.0);
    let flash = if g.step == FIND { 0.5 + 0.5 * sin(g.t * 24.0) } else { 0.0 };
    let falling = g.step == FALL;
    // Touching blobs of one colour are joined, so groups read as one shape.
    if !falling {
        for i in 60 {
            let c = i % COLS;
            let r = i / COLS;
            let k = g.kind[i];
            let shrink = if g.mark[i] == 1 && g.step == POP { 1.0 - p } else { 1.0 };
            if k != 0 && c + 1 < COLS && g.kind[i + 1] == k {
                rect(BX + (c + 0.5) * CELL, BY + (r + 0.5) * CELL - RB * 0.86 * shrink, CELL, RB * 1.60 * shrink, BLOB[k - 1]);
            }
            if k != 0 && r + 1 < ROWS && g.kind[i + COLS] == k {
                rect(BX + (c + 0.5) * CELL - 3.0 * shrink, BY + (r + 0.5) * CELL, 6.0 * shrink, CELL, BLOB[k - 1]);
            }
        }
    }
    for i in 60 {
        let c = i % COLS;
        let r = i / COLS;
        let marked = g.mark[i] == 1;
        let cx = BX + (c + 0.5) * CELL;
        let cy = BY + (r + 0.5 - g.oy[i] * (1.0 - p * p)) * CELL;
        let size = if marked && g.step == POP { 1.0 - p } else if marked && g.step == FIND { 1.0 + 0.1 * flash } else { 1.0 };
        blob(g.kind[i], cx, cy, size);
        if marked && g.step == FIND {
            opacity(0.6 * flash);
            ell(cx, cy, RB + 0.4, RB + 0.4, WHITE);
            opacity(1.0);
        }
        if marked && g.step == POP && p < 0.6 {
            opacity(0.7 * (1.0 - p / 0.6));
            ring(cx, cy, 3.5 + 10.0 * p, WHITE);
            opacity(1.0);
        }
    }
    // The multiplier for this link floats up from where the blobs popped.
    if multiply && (g.step == FIND || g.step == POP) {
        let age = (if g.step == FIND { 0.0 } else { 1.0 }) + p;
        let ux = BX + (g.pops_x + 0.5) * CELL;
        let uy = BY + (g.pops_y + 0.5) * CELL - 4.0 - 6.0 * age;
        opacity(0.8);
        rect(ux - 6.5, uy - 1.2, 17, 7.6, INK);
        opacity(1.0);
        label("x", ux - 0.5, uy, GOLD, 5.0, 2);
        label_number(g.pops, 0, ux + 0.5, uy, GOLD, 5.0, 0);
    }
}

fn draw_panel(multiply: bool) {
    label("CHAIN", 66, 6, STONE, 4.4);
    label_number(g.chain, 0, 90, 3, if g.chain > 1 { SUN } else { WHITE }, 17);
    label("SCORE", 156, 6, STONE, 4.4, 2);
    label_number(g.score, 0, 156, 14, WHITE, 6.0, 2);
    // One bar per link: how much that link was worth.
    label("LINK", 66, 25, STONE, 3.6);
    if multiply {
        label("WORTH", 156, 25, STONE, 3.6, 2);
    } else {
        label("EVERY LINK THE SAME", 156, 25, RED, 3.6, 2);
    }
    for i in 10 {
        let y = 31.0 + i * 5.6;
        let live = i < g.chain;
        label_number(i + 1, 0, 69, y, if live { WHITE } else { STONE2 }, 3.8, 1);
        rect(74, y + 0.2, 82, 3.8, BG2);
        if live {
            let w = max(g.links[i] / BAR_MAX * 82.0, 1.0);
            rect(74, y + 0.2, w, 3.8, if i == g.chain - 1 { SUN } else { "#c9922e" });
        }
    }
    // The three steps of one link.
    let names = ["FIND", "POP", "FALL"];
    for i in 3 {
        let on = g.step == i + 1;
        rect(66 + i * 30, 90, 28, 7, if on { "#2d3578" } else { BG2 });
        label(names[i], 80 + i * 30, 91.3, if on { WHITE } else { STONE2 }, 4.4, 1);
    }
}

export "chain-reaction" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let multiply = toggle("multiplier");
    let speed = number_control("speed", 1);
    let steps, reset = advance(time, dt, LOOP);
    if reset { load_stack(); }
    for i in steps {
        tick(Input {});
        g.t += STEP * speed;
        if g.t >= LENGTH[g.step] { next_step(multiply); }
    }
    draw_image("bg/sunmeadow.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.72)");
    draw_board(multiply);
    draw_panel(multiply);
}
