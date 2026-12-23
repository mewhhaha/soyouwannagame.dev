namespace match_cascade_lesson;
import stage;
import kit;
import std;
import math;

// A match-three board. One move runs a loop: find runs, clear, fall, refill, check again.
// Every pass of the loop is one link of the chain.

let N = 8;
let CELL = 10.0;
let BX = 7.0;
let BY = 9.0;
let LOOP = 150.0;

let INKS = ["#ff4f86", "#ffc02e", "#2fd98a", "#3aa0ff", "#a65cff"];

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

// The board stands upright, so the rows run up the wall. These give a cell's place in the scene.
fn wall_x(c: f64) -> f64 { return BX + (c + 0.5) * CELL; }
fn wall_z(r: f64) -> f64 { return (N - r - 0.5) * CELL; }

fn gem(kind: i64, x: f64, z: f64, s: f64, turn: f64) {
    if kind == 0 || s <= 0.02 { return; }
    let c = INKS[kind - 1];
    push3(x, 52, z, 0, 0, 0, s);
    if kind == 1 {
        shape3(BALL, 0, 0, 0, 8.2, 6.4, 8.2, c);
        shape3(BALL, -1.6, 2.7, 1.8, 2, 0.8, 1.6, "#fff0f6");
    } else if kind == 2 {
        shape3(ROUND, 0, 0, 0, 7.4, 6, 7.4, c, 0, turn);
        shape3(BLOCK, 0, 3, 0, 3.8, 0.8, 3.8, "#fff3bd", 0, turn);
    } else if kind == 3 {
        shape3(GEM, 0, 0, 0, 8.4, 8.4, 9.6, c, METAL, turn + 0.5);
    } else if kind == 4 {
        shape3(CONE, 0, 0, 0.2, 9.6, 8, 8.6, c, 0, turn);
        shape3(ROCK, -0.9, 2.6, -0.6, 1.4, 0.8, 2.6, "#e2f4ff");
    } else {
        for k in 2 { shape3(ROUND, 0, 0, 0, 3.6, 5.6, 9.2, c, 0, 0, 0, PI / 4 + k * PI / 2); }
        shape3(BALL, 0, 2.6, 0, 2.6, 1.6, 2.6, "#efd9ff");
    }
    pop3();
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
    round_rect(95, 4, 62, 92, 3, "rgba(22,12,52,0.88)");
    for i in 6 {
        let y = 8 + i * 8.6;
        let live = i == row;
        let off = i == 5 && !cascade;
        round_rect(98.5, y, 51, 7.4, 1.8, if live { "#ffd45c" } else { "#352462" });
        label_number(i + 1, 0, 102, y + 1.4, if live { "#5a2f12" } else { "#a48fe0" }, 4.6);
        label(STEP_NAMES[i], 108, y + 1.4, if live { "#3a1c0c" } else if off { "#5d4c8e" } else { "#e4dafc" }, 4.6);
    }
    // The loop: from "check again" back up to "find runs".
    if cascade {
        let c = if row == 5 || row == 1 { "#ffd45c" } else { "#8a74cc" };
        let low = 8 + 5 * 8.6 + 3.7;
        let high = 8 + 8.6 + 3.7;
        line_w(150, low, 153.6, low, c, 1);
        line_w(153.6, low, 153.6, high, c, 1);
        line_w(153.6, high, 151.4, high, c, 1);
        tri(149.8, high, 152.4, high - 1.9, 152.4, high + 1.9, c);
    }
    label("CHAIN", 99, 64, "#b7a5ea", 4.4);
    label("x", 99, 75, "#ffd45c", 8);
    label_number(g.chain, 0, 107, 70, if g.chain > 1 { "#ffd45c" } else { "#ffffff" }, 15);
    label("SCORE", 153.5, 64, "#b7a5ea", 4.4, 2);
    label_number(g.score, 0, 153.5, 71, "#ffffff", 7, 2);
    if g.runs > 0 && !cascade && g.step == IDLE {
        round_rect(97, 87, 58, 7.4, 2, "#ff4d6a");
        label("RUNS LEFT BEHIND", 126, 88.8, "#ffffff", 4.4, 1);
    }
}

// A stone frame in a crystal cave.
fn cave(time: f64) {
    for i in 38 {
        let k = scenic_seed(i);
        let x = -30 + 230 * scenic_seed(i + 40);
        let z = -20 + 130 * scenic_seed(i + 80);
        shape3(ROCK, x, 14 - 16 * k, z, 34, 20, 30, if i % 2 == 0 { "#3f2a72" } else { "#4c3384" }, GRAIN, k * 6);
        if i % 2 == 0 { shape3(GEM, x + 6, 30, z, 4 + 5 * k, 4, 12 + 12 * k, if i % 4 == 0 { "#a866ff" } else { "#5a7dff" }, METAL, k, 0, (k - 0.5) * 1.6); }
    }
    let mid = BX + N * CELL / 2;
    shape3(BLOCK, mid, 44, N * CELL / 2, N * CELL + 8, 6, N * CELL + 8, "#2a1a52", GRAIN);
    for s in 2 {
        shape3(ROUND, BX - 2.6 + s * (N * CELL + 5.2), 50, N * CELL / 2, 5, 14, N * CELL + 10, "#c9a26a", GRAIN);
        shape3(ROUND, mid, 50, -2.6 + s * (N * CELL + 5.2), N * CELL + 10, 14, 5, "#d8b27a", GRAIN);
        for t in 2 { shape3(GEM, BX - 2.6 + s * (N * CELL + 5.2), 58, -2.6 + t * (N * CELL + 5.2), 6, 5, 7, "#ff5d9e", METAL, time * 0.6); }
    }
}

export "match-cascade" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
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

    scene3(time, -0.05, 0.10, 1.0, "#1c0f3c", "#3a2170", 80, 50, 40, 500);
    cave(time);
    let p = clamp(g.t / LENGTH[g.step], 0.0, 1.0);
    let slide = remaining(p);
    for i in 64 {
        let c = i % N;
        let r = i / N;
        let marked = field.mark[i] == 1;
        // Sockets on the back plate, lit while their gem is part of a run.
        let lit = marked && (g.step == FIND || g.step == CLEAR);
        let left = marked && g.step == IDLE && !cascade;
        shape3(BLOCK, wall_x(c), 47.2, wall_z(r), 9.2, 1, 9.2, if lit { "#ffb52e" } else if left { "#ff4d6a" } else if (c + r) % 2 == 0 { "#4a3486" } else { "#3e2b74" }, if (lit && g.step == FIND) || left { NEON } else { 0.0 });
        let x = wall_x(c + field.ox[i] * slide);
        let z = wall_z(r + field.oy[i] * slide);
        var size = 1.0;
        if marked && g.step == CLEAR { size = 1.0 - ease(p); }
        if marked && g.step == FIND { size = 1.06 + 0.10 * sin(g.t * 22); }
        // New gems grow as they come in over the top edge.
        size *= clamp((N * CELL + 2 - z) / 5, 0.0, 1.0);
        gem(field.kind[i], x, z, size, if marked { g.t * 4 } else { 0.0 });
        if marked && g.step == CLEAR {
            // Splinters fly out toward you.
            for k in 5 {
                let a = k * 1.257 + i;
                let s = 2.6 * (1 - p);
                shape3(GEM, x + cos(a) * 12 * p, 54 + 22 * p, z + sin(a) * 12 * p - 8 * p * p, s, s, s * 1.4, INKS[field.kind[i] - 1], NEON, a);
            }
        }
    }
    // The check looks at every row, top to bottom.
    if g.step == CHECK { shape3(BLOCK, BX + N * CELL / 2, 58, N * CELL * (1 - p), N * CELL, 0.8, 1.2, "#7fe3ff", NEON); }
    // The chosen swap, shown before it happens, and the cursor when someone plays.
    for k in 2 {
        let live = playing();
        let i = if live { g.cur } else if k == 0 { g.from } else { g.to };
        if g.step != IDLE || (live && k == 1) || (!live && (!g.picked || g.t < 0.2)) { continue; }
        let c = if live && g.grab { "#ffd45c" } else { "#ffffff" };
        for s in 2 {
            shape3(BLOCK, wall_x(i % N), 57, wall_z(i / N) - 5 + s * 10, 10.8, 1, 0.9, c, NEON);
            shape3(BLOCK, wall_x(i % N) - 5 + s * 10, 57, wall_z(i / N), 0.9, 1, 10.8, c, NEON);
        }
    }
    finish3();
    draw_panel(cascade);
}
