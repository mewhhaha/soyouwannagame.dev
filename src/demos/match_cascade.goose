namespace match_cascade_lesson;
import stage;
import kit;
import std;
import math;

// A match-three board. One move runs a loop: find runs, clear, fall, refill, check again.
// Every pass of the loop is one link of the chain.

let N = 8;
let CELL = 10.0;
let BX = 5.0;
let BY = 9.0;
let LOOP = 150.0;

let GEM = [PINK, SUN, MOSS, SKY, "#b36bff"];

// The steps of the loop. The timer inside a step is scaled by the speed control.
let IDLE = 0;
let SWAP = 1;
let FIND = 2;
let CLEAR = 3;
let FALL = 4;
let REFILL = 5;
let CHECK = 6;
let BACK = 7;
let LENGTH = [0.7, 0.32, 0.6, 0.35, 0.36, 0.36, 0.3, 0.32];

struct Board {
    kind: i64[64] = [0; 64],      // 0 is empty, 1 to 5 are the gem shapes
    mark: i64[64] = [0; 64],      // 1 while a cell is part of a run
    ox: f64[64] = [0.0; 64],      // where a gem is drawn, in cells, away from where it logically is
    oy: f64[64] = [0.0; 64],
    seed: i64 = 11,
}
var field = Board {};

struct Game {
    step: i64 = 0, t: f64 = 0, chain: i64 = 0, cleared: i64 = 0, score: i64 = 0,
    from: i64 = 0, to: i64 = 1, picked: bool = false, runs: i64 = 0,
    cur: i64 = 27, grab: bool = false, dx: i64 = 0, dy: i64 = 0,
}
var g = Game {};

fn rnd(board: Board&) -> f64 {
    board.seed = (board.seed * 48271) % 2147483647;
    return board.seed / 2147483647.0;
}

// Mark every cell that sits in a horizontal or vertical run of three or more. Returns how many.
fn find_runs(board: Board&) -> i64 {
    for i in 64 { board.mark[i] = 0; }
    for r in N {
        var c = 0;
        while c < N {
            let k = board.kind[r * N + c];
            var e = c + 1;
            while e < N {
                if board.kind[r * N + e] != k { break; }
                e += 1;
            }
            if k != 0 && e - c >= 3 {
                for j in c..e { board.mark[r * N + j] = 1; }
            }
            c = e;
        }
    }
    for c in N {
        var r = 0;
        while r < N {
            let k = board.kind[r * N + c];
            var e = r + 1;
            while e < N {
                if board.kind[e * N + c] != k { break; }
                e += 1;
            }
            if k != 0 && e - r >= 3 {
                for j in r..e { board.mark[j * N + c] = 1; }
            }
            r = e;
        }
    }
    var count = 0;
    for i in 64 { count += board.mark[i]; }
    return count;
}

fn clear_marked(board: Board&) {
    for i in 64 {
        if board.mark[i] == 1 { board.kind[i] = 0; board.mark[i] = 0; }
    }
}

// Gravity: in each column, slide every gem down to the lowest free cell.
// The gem remembers how far it fell, so the picture can catch up.
fn fall(board: Board&) {
    for c in N {
        var low = N - 1;
        for k in N {
            let r = N - 1 - k;
            let i = r * N + c;
            if board.kind[i] != 0 {
                if r != low {
                    board.kind[low * N + c] = board.kind[i];
                    board.oy[low * N + c] = r - low;
                    board.kind[i] = 0;
                }
                low -= 1;
            }
        }
    }
}

// Refill: the empty cells left at the top of each column get new gems from above the board.
fn refill(board: Board&) {
    for c in N {
        var empty = 0;
        for r in N {
            if board.kind[r * N + c] == 0 { empty += 1; }
        }
        for r in empty {
            board.kind[r * N + c] = 1 + (rnd(board) * 5) as i64;
            board.oy[r * N + c] = -empty;
        }
    }
}

fn swap_cells(board: Board&, a: i64, b2: i64) {
    let k = board.kind[a];
    board.kind[a] = board.kind[b2];
    board.kind[b2] = k;
}

// Play a whole move on a copy of the board and report the chain it would make.
fn rehearse(board: Board&) -> i64 {
    var links = 0;
    var cleared = 0;
    while true {
        let n = find_runs(board);
        if n == 0 { break; }
        links += 1;
        cleared += n;
        clear_marked(board);
        fall(board);
        refill(board);
    }
    return links * 100 + cleared;
}

// Autopilot: try every swap on a copy and keep the one that makes the longest chain.
fn pick_move() {
    var best = 0;
    for i in 64 {
        for d in 2 {
            let c = i % N;
            let r = i / N;
            let j = if d == 0 { i + 1 } else { i + N };
            if (d == 0 && c < N - 1) || (d == 1 && r < N - 1) {
                var trial = field;
                swap_cells(trial, i, j);
                let score = rehearse(trial);
                if score > best {
                    best = score;
                    g.from = i;
                    g.to = j;
                }
            }
        }
    }
    g.picked = true;
}

// A fresh board with no runs on it.
fn new_board() {
    field = Board {};
    for i in 64 {
        var k = 1 + (rnd(field) * 5) as i64;
        var tries = 0;
        while tries < 10 {
            let c = i % N;
            let r = i / N;
            let flat = c >= 2 && field.kind[i - 1] == k && field.kind[i - 2] == k;
            let tall = r >= 2 && field.kind[i - N] == k && field.kind[i - 2 * N] == k;
            if !flat && !tall { break; }
            k = 1 + (rnd(field) * 5) as i64;
            tries += 1;
        }
        field.kind[i] = k;
    }
    g = Game {};
}

// Start a swap: the gems change places in the logic at once, and the picture slides them over.
fn start_swap(a: i64, b2: i64, back: bool) {
    swap_cells(field, a, b2);
    field.ox[a] = (b2 % N) - (a % N);
    field.oy[a] = (b2 / N) - (a / N);
    field.ox[b2] = (a % N) - (b2 % N);
    field.oy[b2] = (a / N) - (b2 / N);
    g.step = if back { BACK } else { SWAP };
    g.t = 0;
    if !back { g.chain = 0; g.cleared = 0; g.runs = 0; }
}

fn zero_offsets() {
    for i in 64 { field.ox[i] = 0.0; field.oy[i] = 0.0; }
}

fn next_step(cascade: bool) {
    g.t = 0;
    if g.step == SWAP {
        zero_offsets();
        let n = find_runs(field);
        if n == 0 { start_swap(g.from, g.to, true); return; }
        g.chain = 1;
        g.step = FIND;
    } else if g.step == FIND {
        g.step = CLEAR;
    } else if g.step == CLEAR {
        var n = 0;
        for i in 64 { n += field.mark[i]; }
        g.score += n * 10 * g.chain;
        g.cleared += n;
        clear_marked(field);
        fall(field);
        g.step = FALL;
    } else if g.step == FALL {
        zero_offsets();
        refill(field);
        g.step = REFILL;
    } else if g.step == REFILL {
        zero_offsets();
        g.step = CHECK;
    } else if g.step == CHECK {
        let n = find_runs(field);
        g.runs = n;
        if n > 0 && cascade {
            g.chain += 1;
            g.step = FIND;
        } else {
            g.step = IDLE;
            g.picked = false;
        }
    } else if g.step == BACK {
        zero_offsets();
        g.step = IDLE;
        g.picked = false;
        for i in 64 { field.mark[i] = 0; }
    } else {
        // Idle is over: make the chosen move.
        if !g.picked { pick_move(); }
        start_swap(g.from, g.to, false);
    }
}

// Keyboard: arrows move the cursor, Space or X picks a gem up, then an arrow swaps it that way.
fn play(ctrl: Pad) {
    let dx = if ctrl.x > 0.5 { 1 } else if ctrl.x < -0.5 { -1 } else { 0 };
    let dy = if ctrl.y > 0.5 { 1 } else if ctrl.y < -0.5 { -1 } else { 0 };
    let fresh_x = dx != 0 && dx != g.dx;
    let fresh_y = dy != 0 && dy != g.dy;
    g.dx = dx;
    g.dy = dy;
    if ctrl.jump_pressed || ctrl.action_pressed { g.grab = !g.grab; }
    if !fresh_x && !fresh_y { return; }
    let c = g.cur % N;
    let r = g.cur / N;
    let nc = clamp(c + (if fresh_x { dx } else { 0 }), 0, N - 1);
    let nr = clamp(r + (if fresh_y { dy } else { 0 }), 0, N - 1);
    let target = nr * N + nc;
    if g.grab {
        g.grab = false;
        if target != g.cur {
            g.from = g.cur;
            g.to = target;
            g.cur = target;
            start_swap(g.from, g.to, false);
        }
    } else {
        g.cur = target;
    }
}

fn ease(p: f64) -> f64 { p * p * (3.0 - 2.0 * p) }

// How far through its slide a gem is: 1 at the start, 0 when it has arrived.
fn remaining(p: f64) -> f64 {
    if g.step == SWAP || g.step == BACK { return 1.0 - ease(p); }
    return 1.0 - p * p;
}

fn gem(kind: i64, cx: f64, cy: f64, s: f64, alpha: f64) {
    if kind == 0 || s <= 0.01 { return; }
    let col = GEM[kind - 1];
    opacity(alpha);
    if kind == 1 {
        ell(cx, cy, 3.9 * s, 3.9 * s, col);
    } else if kind == 2 {
        rect(cx - 3.4 * s, cy - 3.4 * s, 6.8 * s, 6.8 * s, col);
    } else if kind == 3 {
        quad(cx, cy - 4.7 * s, cx + 4.3 * s, cy, cx, cy + 4.7 * s, cx - 4.3 * s, cy, col);
    } else if kind == 4 {
        quad(cx, cy - 4.4 * s, cx + 4.6 * s, cy + 3.5 * s, cx - 4.6 * s, cy + 3.5 * s, cx - 4.6 * s, cy + 3.5 * s, col);
    } else {
        rect(cx - 1.8 * s, cy - 4.2 * s, 3.6 * s, 8.4 * s, col);
        rect(cx - 4.2 * s, cy - 1.8 * s, 8.4 * s, 3.6 * s, col);
    }
    opacity(0.36 * alpha);
    tri(cx - 2.8 * s, cy + 1.7 * s, cx + 2.8 * s, cy + 1.7 * s, cx, cy + 3.6 * s, INK);
    tri(cx, cy - 3.5 * s, cx + 2 * s, cy - 0.6 * s, cx - 2 * s, cy - 0.6 * s, WHITE);
    opacity(0.8 * alpha);
    ell(cx - 1.1 * s, cy - 1.3 * s, 1.0 * s, 1.0 * s, WHITE);
    opacity(1.0);
}

let STEP_NAMES = ["SWAP", "FIND RUNS", "CLEAR", "FALL", "REFILL", "CHECK AGAIN"];

// Which row of the list lights up for each step of the loop.
fn list_row() -> i64 {
    if g.step == SWAP || g.step == BACK { return 0; }
    if g.step == FIND { return 1; }
    if g.step == CLEAR { return 2; }
    if g.step == FALL { return 3; }
    if g.step == REFILL { return 4; }
    if g.step == CHECK { return 5; }
    return -1;
}

fn draw_panel(cascade: bool) {
    let row = list_row();
    for i in 6 {
        let y = 9.0 + i * 8.5;
        let live = i == row;
        let off = i == 5 && !cascade;
        rect(98, y, 54, 7, if live { "#2d3578" } else { BG2 });
        if live { rect(98, y, 2, 7, SUN); }
        label_number(i + 1, 0, 103, y + 1.2, if live { SUN } else { STONE2 }, 4.6);
        label(STEP_NAMES[i], 109, y + 1.2, if off { "#4a4a58" } else if live { WHITE } else { STONE }, 4.6);
    }
    // The loop: from "check again" back up to "find runs".
    if cascade {
        let hot = row == 5 || row == 1;
        let col = if hot { SUN } else { STONE2 };
        line(155, 9.0 + 5 * 8.5 + 3.5, 158, 9.0 + 5 * 8.5 + 3.5, col);
        line(158, 9.0 + 5 * 8.5 + 3.5, 158, 9.0 + 8.5 + 3.5, col);
        line(158, 9.0 + 8.5 + 3.5, 155, 9.0 + 8.5 + 3.5, col);
        line(155, 9.0 + 8.5 + 3.5, 157, 9.0 + 8.5 + 1.2, col);
        line(155, 9.0 + 8.5 + 3.5, 157, 9.0 + 8.5 + 5.8, col);
    }
    label("CHAIN", 98, 68, STONE, 4.4);
    label_number(g.chain, 0, 118, 62, if g.chain > 1 { SUN } else { WHITE }, 16);
    label("SCORE", 98, 88, STONE, 4.4);
    label_number(g.score, 0, 154, 87.5, WHITE, 5.4, 2);
    if g.runs > 0 && !cascade && g.step == IDLE {
        label("RUNS LEFT BEHIND", 5, 92, RED, 5.0);
    }
}

export "match-cascade" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    draw_image("bg/amethyst.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.61)");
    let cascade = toggle("cascade");
    let speed = number_control("speed", 1);
    let steps, reset = advance(time, dt, LOOP);
    if reset { new_board(); }
    for i in steps {
        let ctrl = tick(Input {});
        if g.step == IDLE {
            if playing() {
                play(ctrl);
            } else {
                if !g.picked { pick_move(); }
                g.t += STEP * speed;
                if g.t >= LENGTH[IDLE] { next_step(cascade); }
            }
        } else {
            g.t += STEP * speed;
            if g.t >= LENGTH[g.step] { next_step(cascade); }
        }
    }

    // The board.
    rect(BX - 1, BY - 1, N * CELL + 2, N * CELL + 2, BG2);
    for i in 64 {
        if (i % N + i / N) % 2 == 0 {
            rect(BX + (i % N) * CELL, BY + (i / N) * CELL, CELL, CELL, "#1d1e2c");
        }
    }
    let p = clamp(g.t / LENGTH[g.step], 0.0, 1.0);
    let slide = remaining(p);
    let flash = if g.step == FIND { 0.5 + 0.5 * sin(g.t * 26.0) } else { 0.0 };
    for i in 64 {
        let c = i % N;
        let r = i / N;
        let cx = BX + (c + 0.5 + field.ox[i] * slide) * CELL;
        let cy = BY + (r + 0.5 + field.oy[i] * slide) * CELL;
        let marked = field.mark[i] == 1;
        var size = 1.0;
        if marked && g.step == CLEAR { size = 1.0 - ease(p); }
        if marked && g.step == FIND { size = 1.0 + 0.1 * flash; }
        // A gem fades in as it comes down from above the board.
        let alpha = clamp((cy - BY + 3.0) / 6.0, 0.0, 1.0);
        gem(field.kind[i], cx, cy, size, alpha);
        if marked && g.step == FIND {
            opacity(0.55 * flash);
            rect(BX + c * CELL + 0.5, BY + r * CELL + 0.5, CELL - 1, CELL - 1, WHITE);
            opacity(1.0);
        }
        if marked && g.step == CLEAR && p < 0.5 {
            opacity(0.5 * (1.0 - 2.0 * p));
            ring(cx, cy, 4.0 + 8.0 * p, WHITE);
            opacity(1.0);
        }
        // Runs the loop did not look for: shown with a dashed box.
        if marked && g.step == IDLE && !cascade {
            dash_box(BX + c * CELL + 0.5, BY + r * CELL + 0.5, CELL - 1, CELL - 1, RED, 2.0);
        }
    }
    // The check: a line sweeps over the board and looks at every cell.
    if g.step == CHECK {
        let y = BY + p * N * CELL;
        opacity(0.6);
        rect(BX, y - 0.5, N * CELL, 1.0, SKY);
        opacity(1.0);
    }
    // The chosen swap, shown before it happens, and the cursor when someone plays.
    if g.step == IDLE && !playing() && g.picked && g.t > 0.2 {
        for k in 2 {
            let i = if k == 0 { g.from } else { g.to };
            box(BX + (i % N) * CELL, BY + (i / N) * CELL, CELL, CELL, WHITE);
        }
    }
    if playing() && g.step == IDLE {
        box(BX + (g.cur % N) * CELL, BY + (g.cur / N) * CELL, CELL, CELL, if g.grab { SUN } else { WHITE });
    }
    draw_panel(cascade);
}
