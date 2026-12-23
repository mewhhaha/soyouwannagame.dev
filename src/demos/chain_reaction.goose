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
let BX = 6.0;
let LOOP = 400.0;

let BLOB = ["#ff4d62", "#35c977", "#3d9dff", "#ffc62e", "#ad62f5"];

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

// The well stands upright on a lawn. These give a cell's place in the scene.
fn wall_x(c: f64) -> f64 { return BX + (c + 0.5) * CELL; }
fn wall_z(r: f64) -> f64 { return (ROWS - r - 0.5) * CELL; }

fn blob(kind: i64, x: f64, z: f64, s: f64, squash: f64, time: f64, i: i64) {
    if kind == 0 || s <= 0.02 { return; }
    let wide = s * (1 + 0.22 * squash);
    let tall = s * (1 - 0.22 * squash);
    push3(x, 52, z - CELL / 2 * (1 - tall));
    shape3(BALL, 0, 0, 0, 8.8 * wide, 8 * s, 8.6 * tall, BLOB[kind - 1]);
    // Everybody blinks, but not at once.
    let open = if (time * 0.5 + i * 0.37) % 2.0 < 0.08 { 0.2 } else { 1.0 };
    for e in 2 {
        let u = (e * 2.4 - 1.2) * wide;
        shape3(ROCK, u, 3.5 * s, 0.4 * s, 2.3 * s, 1.4 * s, 3.2 * s * open, "#ffffff");
        shape3(ROCK, u + 0.2, 4.2 * s, 0.3 * s, 1.2 * s, 0.7 * s, 2 * s * open, "#231a3c");
    }
    shape3(ROCK, -2.2 * wide, 2.8 * s, 2.4 * tall, 1.6 * s, 0.8 * s, 1.1 * s, "#ffffff");
    pop3();
}

fn garden(time: f64) {
    shape3(BLOCK, 80, 40, -6, 460, 200, 8, "#7fcf5c", GRAIN);
    for i in 9 {
        shape3(BALL, -30 + i * 28.0, -70, -6, 70, 40, 44 + 26 * scenic_seed(i), if i % 2 == 0 { "#63b85a" } else { "#75c767" });
    }
    for i in 6 {
        let x = (scenic_seed(i) * 230 + time * 2) % 230.0 - 34;
        for k in 3 { shape3(ROCK, x + k * 8.0, -60, 82 + 14 * scenic_seed(i + 9), 15 - 2 * abs(k - 1.0), 8, 8, "#ffffff"); }
    }
    // The well: a glass-backed frame of bright pipes.
    let mid = BX + COLS * CELL / 2;
    let high = ROWS * CELL;
    shape3(BLOCK, mid, 45, high / 2, COLS * CELL + 2, 2, high, "#33306b");
    for r in ROWS {
        for c in COLS { if (r + c) % 2 == 0 { shape3(BLOCK, wall_x(c), 46.2, wall_z(r), CELL, 0.6, CELL, "#3d3a7d"); } }
    }
    for s in 2 {
        rod3(BX - 2.4 + s * (COLS * CELL + 4.8), 51, -2, BX - 2.4 + s * (COLS * CELL + 4.8), 51, high + 2, 2.2, "#ffb53d");
        shape3(BALL, BX - 2.4 + s * (COLS * CELL + 4.8), 51, high + 3, 6.4, 6.4, 6.4, "#ff6f7d");
    }
    shape3(ROUND, mid, 51, -2.4, COLS * CELL + 12, 12, 4.8, "#ff8a4c");
}

// One pillar for each link. Its height is what that link was worth.
fn pillars(time: f64) {
    for i in 10 {
        let x = 76 + i * 8.6;
        shape3(ROUND, x, 52, -1, 7.8, 9, 3, "#f3e6c8");
        if i >= g.chain { continue; }
        let last = i == g.chain - 1;
        // The newest pillar shoots up as its group pops.
        let grow = if last && g.step == FIND { ease_in_out(clamp(g.t / LENGTH[FIND], 0.0, 1.0)) } else { 1.0 };
        let tall = max(1.6, g.links[i] / BAR_MAX * 70 * grow);
        let c = BLOB[(i * 2) % 5];
        shape3(ROUND, x, 52, tall / 2, 6.6, 7, tall, if last { "#ffd23c" } else { c });
        shape3(DRUM, x, 52, tall + 0.6, 7.2, 7.2, 1.4, "#fff6dc");
        if last && g.step != HOLD {
            for k in 5 {
                let u = (time * 1.4 + k * 0.2) % 1.0;
                shape3(GEM, x + 6 * cos(k * 2.0) * u, 56, tall + 3 + 9 * u, 1.8 * (1 - u), 1.8 * (1 - u), 2.4 * (1 - u), "#fff0a0", NEON, u * 6);
            }
        }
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

    scene3(time, 0, 0.12, 0.93, "#6cc6f2", "#d6f3ff", 80, 50, 45, 520);
    garden(time);
    pillars(time);
    let p = clamp(g.t / LENGTH[g.step], 0.0, 1.0);
    let falling = g.step == FALL;
    for i in 60 {
        let c = i % COLS;
        let r = i / COLS;
        let k = g.kind[i];
        if k == 0 { continue; }
        let marked = g.mark[i] == 1;
        let x = wall_x(c);
        let z = wall_z(r - g.oy[i] * (1.0 - p * p));
        var size = 1.0;
        if marked && g.step == FIND { size = 1.04 + 0.1 * sin(g.t * 24); }
        if marked && g.step == POP { size = 1 + 0.35 * p - 1.35 * p * p; }
        // A blob that has just landed flattens for a moment.
        let squash = if falling && g.oy[i] < 0 { -0.7 * p * (1 - p) * 2 } else { 0.12 * sin(time * 3 + i) };
        // Touching blobs of one colour are joined, so groups read as one shape.
        if !falling && size > 0.4 {
            if c + 1 < COLS && g.kind[i + 1] == k { shape3(ROUND, x + CELL / 2, 51, z, 6, 5.6 * size, 5.4 * size, BLOB[k - 1]); }
            if r + 1 < ROWS && g.kind[i + COLS] == k { shape3(ROUND, x, 51, z - CELL / 2, 5.4 * size, 5.6 * size, 6, BLOB[k - 1]); }
        }
        blob(k, x, z, size, squash, time, i);
        if marked && g.step == FIND {
            for s in 2 { shape3(BLOCK, x, 47.4, z, 8.8, 0.6, 8.8, "#fff6c8", NEON); }
        }
        if marked && g.step == POP {
            for n in 6 {
                let a = n * 1.05 + i;
                let s = 3 * (1 - p);
                shape3(ROCK, x + cos(a) * 11 * p, 54 + 14 * p, z + sin(a) * 11 * p, s, s, s, BLOB[k - 1], 0, a);
            }
        }
    }
    finish3();

    round_rect(68, 4, 89, 18, 3, "rgba(40,34,96,0.90)");
    label("CHAIN", 72, 7, "#b9b3f2", 4.2);
    label_number(g.chain, 0, 94, 6.4, if g.chain > 1 { "#ffd23c" } else { "#ffffff" }, 13, 1);
    label("SCORE", 152, 7, "#b9b3f2", 4.2, 2);
    label_number(g.score, 0, 152, 13, "#ffffff", 6.4, 2);
    let names = ["FIND", "POP", "FALL"];
    for i in 3 {
        let on = g.step == i + 1;
        round_rect(106, 5.6 + i * 5.1, 20, 4.5, 1.2, if on { "#ffd23c" } else { "#4c4596" });
        label(names[i], 116, 6.3 + i * 5.1, if on { "#40260c" } else { "#a9a2e6" }, 3.4, 1);
    }
    if !multiply {
        round_rect(84, 25, 57, 7.6, 2, "#ff5a6d");
        label("EVERY LINK THE SAME", 112.5, 27, "#ffffff", 3.9, 1);
    }
    // The multiplier for this link floats up from where the blobs popped.
    if multiply && (g.step == FIND || g.step == POP) {
        let age = (if g.step == FIND { 0.0 } else { 1.0 }) + p;
        let x = screen3(0, wall_x(g.pops_x), 58, wall_z(g.pops_y));
        let y = screen3(1, wall_x(g.pops_x), 58, wall_z(g.pops_y)) - 5 - 5 * age;
        round_rect(x - 10.5, y - 5, 21, 10, 3, "#ffffff");
        round_rect(x - 9.8, y - 4.3, 19.6, 8.6, 2.6, "#ff4f86");
        label("x", x - 6.6, y - 2.8, "#fff2b8", 5.2, 1);
        label_number(g.pops, 0, x + 2, y - 3, "#ffffff", 6, 1);
    }
}
