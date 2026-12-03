namespace wave_function_collapse_lesson;
import stage;
import std;
import math;

// A small town street map, solved one cell at a time.
// Every cell starts able to be any of 7 tiles. Collapsing a cell picks one tile, and then
// every neighbour drops the tiles that no longer fit. The number in a cell is how many are left.

let COLS = 26;
let ROWS = 16;
let CELLS = 416;
let CS = 6.0;
let OX = 2.0;
let OY = 2.0;
let TILES = 7;
let ALL = 127;

// Each tile is four edges, N E S W (bits 1 2 4 8). A set bit is a road crossing that edge.
// Empty, two straights and four corners. No dead ends: every road has to go somewhere,
// so a careless choice can leave a cell with no tile that fits.
let SOCKET = [0, 10, 5, 3, 6, 12, 9];
let WEIGHT = [4.0, 2.0, 2.0, 1.4, 1.4, 1.4, 1.4];
let DX = [0, 1, 0, -1];
let DY = [-1, 0, 1, 0];

// ALLOW[d * TILES + t]: the tiles that may sit on side d of tile t. The two touching edges must agree.
var ALLOW: i64[28] = [0; 28];
var rules_ready = false;

var opts: i64[416] = [0; 416];   // bit t set means tile t is still possible here
var born: i64[416] = [0; 416];   // tick when the cell last changed
var seeded: i64[416] = [0; 416]; // cells the pointer or the autopilot forced
var saved: i64[416] = [0; 416];
var stack: i64[416] = [0; 416];
var queued: i64[416] = [0; 416];
var sp = 0;

var seed = 1;
var ticks = 0;
var last_time = -1.0;
var acc = 0.0;
var phase = 0;      // 0 solving, 1 finished, 2 contradiction
var phase_ticks = 0;
var round_no = 0;
var round_ticks = 0;
var edited = false;
var focus = -1;     // the cell collapsed last
var bad = -1;       // the cell that ran out of tiles
var last_cell = -1;
var restarts = 0;

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

fn popcount(m: i64) -> i64 {
    var n = 0;
    for t in TILES { n = n + ((m >> t) & 1); }
    return n;
}

fn setup_rules() {
    for d in 4 {
        for t in TILES {
            let mine = (SOCKET[t] >> d) & 1;
            var mask = 0;
            for u in TILES {
                if ((SOCKET[u] >> ((d + 2) % 4)) & 1) == mine { mask = mask | (1 << u); }
            }
            ALLOW[d * TILES + t] = mask;
        }
    }
    rules_ready = true;
}

// Roads may run off the edge of the map, so every cell starts with every tile.
fn open_cell(i: i64) -> i64 { ALL }

fn push(i: i64) {
    if queued[i] == 0 {
        queued[i] = 1;
        stack[sp] = i;
        sp = sp + 1;
    }
}

// Spread the news: each neighbour keeps only the tiles that fit at least one tile still possible here.
// Returns false when some cell is left with nothing.
fn propagate() -> bool {
    while sp > 0 {
        sp = sp - 1;
        let c = stack[sp];
        queued[c] = 0;
        let cx = c % COLS;
        let cy = c / COLS;
        for d in 4 {
            let nx = cx + DX[d];
            let ny = cy + DY[d];
            if nx < 0 || ny < 0 || nx >= COLS || ny >= ROWS { continue; }
            let n = ny * COLS + nx;
            var fits = 0;
            for t in TILES {
                if ((opts[c] >> t) & 1) == 1 { fits = fits | ALLOW[d * TILES + t]; }
            }
            let left = opts[n] & fits;
            if left != opts[n] {
                if left == 0 {
                    bad = n;
                    for k in sp { queued[stack[k]] = 0; }
                    sp = 0;
                    return false;
                }
                opts[n] = left;
                born[n] = ticks;
                push(n);
            }
        }
    }
    return true;
}

fn pick_tile(m: i64, skip_empty: bool) -> i64 {
    var total = 0.0;
    for t in TILES {
        if ((m >> t) & 1) == 1 && !(skip_empty && t == 0) { total = total + WEIGHT[t]; }
    }
    var r = rnd() * total;
    var chosen = -1;
    for t in TILES {
        if ((m >> t) & 1) == 1 && !(skip_empty && t == 0) {
            chosen = t;
            if r < WEIGHT[t] { return t; }
            r = r - WEIGHT[t];
        }
    }
    return chosen;
}

fn new_round() {
    seed = 500 + round_no * 97;
    for i in CELLS {
        opts[i] = open_cell(i);
        seeded[i] = 0;
        born[i] = -100;
        queued[i] = 0;
    }
    sp = 0;
    for i in CELLS { push(i); }
    propagate();
    phase = 0;
    phase_ticks = 0;
    round_ticks = 0;
    edited = false;
    focus = -1;
    bad = -1;
    acc = 0.0;
}

// Put a road tile at (cx, cy). The 3 by 3 patch around it is cleared first, so there is room for it
// to fit, and then the rest of the map has to agree. If it cannot, everything is put back.
fn seed_at(cx: i64, cy: i64) {
    for i in CELLS { saved[i] = opts[i]; }
    for dy in -1..2 {
        for dx in -1..2 {
            let x = cx + dx;
            let y = cy + dy;
            if x >= 0 && y >= 0 && x < COLS && y < ROWS {
                opts[y * COLS + x] = open_cell(y * COLS + x);
                seeded[y * COLS + x] = 0;
                born[y * COLS + x] = ticks;
            }
        }
    }
    for dy in -2..3 {
        for dx in -2..3 {
            let x = cx + dx;
            let y = cy + dy;
            if x >= 0 && y >= 0 && x < COLS && y < ROWS { push(y * COLS + x); }
        }
    }
    var ok = propagate();
    let i = cy * COLS + cx;
    if ok && popcount(opts[i]) > 1 {
        let t = pick_tile(opts[i], true);
        if t >= 0 {
            opts[i] = 1 << t;
            push(i);
            ok = propagate();
        }
    }
    if ok {
        seeded[i] = 1;
        phase = 0;
        phase_ticks = 0;
        focus = i;
        born[i] = ticks;
    } else {
        for k in CELLS { opts[k] = saved[k]; }
    }
}

// One collapse: choose a cell, choose a tile for it, and spread the consequences.
fn collapse_step() {
    var best = -1;
    var best_n = 99;
    var ties = 0;
    let lowest = toggle("entropy");
    for i in CELLS {
        let n = popcount(opts[i]);
        if n > 1 {
            if !lowest {
                ties = ties + 1;
                if rnd() * ties < 1.0 { best = i; }
            } else if n < best_n {
                best_n = n;
                best = i;
                ties = 1;
            } else if n == best_n {
                ties = ties + 1;
                if rnd() * ties < 1.0 { best = i; }
            }
        }
    }
    if best < 0 {
        phase = 1;
        phase_ticks = 0;
        return;
    }
    let t = pick_tile(opts[best], false);
    opts[best] = 1 << t;
    born[best] = ticks;
    focus = best;
    push(best);
    if !propagate() {
        phase = 2;
        phase_ticks = 0;
        restarts = restarts + 1;
    }
}

fn sim_tick() {
    ticks = ticks + 1;
    round_ticks = round_ticks + 1;
    // The autopilot drops five seeds early in each round.
    if phase != 2 && round_ticks % 8 == 0 && round_ticks >= 8 && round_ticks <= 40 {
        let k = round_ticks / 8 - 1;
        seed_at(3 + ((round_no * 5 + k * 7 + 2) % (COLS - 6)), 2 + ((round_no * 3 + k * 5) % (ROWS - 4)));
    }
    if phase == 0 {
        acc = acc + number_control("speed", 16) / 60.0;
        while acc >= 1.0 && phase == 0 {
            acc = acc - 1.0;
            collapse_step();
        }
    } else if phase == 1 {
        phase_ticks = phase_ticks + 1;
        // Once finished, rub out one patch and let it solve again around the rest.
        if phase_ticks == 100 && !edited {
            edited = true;
            seed_at(6 + (round_no * 7) % (COLS - 12), 4 + (round_no * 5) % (ROWS - 8));
        }
        if phase_ticks > 190 {
            round_no = round_no + 1;
            new_round();
        }
    } else {
        phase_ticks = phase_ticks + 1;
        if phase_ticks > 100 {
            round_no = round_no + 1;
            new_round();
        }
    }
}

fn advance(time: f64) {
    if time == last_time { return; }
    if last_time < 0.0 || time < last_time || time - last_time > 0.5 {
        ticks = 0;
        round_no = 0;
        restarts = 0;
        last_cell = -1;
        new_round();
    }
    let target = floor(time * 60.0) as i64;
    while ticks < target { sim_tick(); }
    last_time = time;
}

// ---- drawing ----

// Tiny 3 by 5 pixel digits, packed row by row.
let DIGITS = [0x7B6F, 0x2C97, 0x73E7, 0x73CF, 0x5BC9, 0x79CF, 0x79EF, 0x7249, 0x7BEF, 0x7BCF];

fn glyph(mask: i64, x: f64, y: f64, color: const u8[:]) {
    for r in 5 {
        for c in 3 {
            if ((mask >> (14 - (r * 3 + c))) & 1) == 1 { rect(x + c, y + r, 1, 1, color); }
        }
    }
}

// Colour by how many tiles are left: few is bright, all of them is dark.
let HEAT = ["#000000", "#000000", "#ffd447", "#ff9a52", "#f2607a", "#d94a9a", "#a845b5", "#3a3070"];
let GRASS = ["#5fae5a", "#68b862", "#58a554"];
let ROOF = ["#d9534f", "#e08a3c", "#4f7fd0"];

fn is_road(i: i64) -> bool {
    // A decided cell that is any tile but the empty plot.
    return popcount(opts[i]) == 1 && (opts[i] & 1) == 0;
}

fn draw_tile(t: i64, cx: i64, cy: i64) {
    let x = OX + cx * CS;
    let y = OY + cy * CS;
    let h = (cx * 7 + cy * 13 + (cx * cy) % 5) % 3;
    rect(x, y, CS, CS, GRASS[h]);
    let s = SOCKET[t];
    if s != 0 {
        let m = CS / 2.0;
        // A dark strip under a lighter one makes the road's kerb.
        for pass in 2 {
            let w = if pass == 0 { 3.0 } else { 2.0 };
            let col = if pass == 0 { "#a38e66" } else { "#e3d3a8" };
            rect(x + m - w / 2, y + m - w / 2, w, w, col);
            for d in 4 {
                if ((s >> d) & 1) == 1 {
                    if d == 0 { rect(x + m - w / 2, y, w, m, col); }
                    if d == 2 { rect(x + m - w / 2, y + m, w, m, col); }
                    if d == 3 { rect(x, y + m - w / 2, m, w, col); }
                    if d == 1 { rect(x + m, y + m - w / 2, m, w, col); }
                }
            }
        }
    } else {
        // An empty plot: a house when a road runs past, otherwise a tree or just grass.
        var near = false;
        for d in 4 {
            let nx = cx + DX[d];
            let ny = cy + DY[d];
            if nx >= 0 && ny >= 0 && nx < COLS && ny < ROWS && is_road(ny * COLS + nx) { near = true; }
        }
        if near && (cx + cy * 3) % 4 != 1 {
            rect(x + 1.2, y + 2.4, 3.6, 2.6, "#f3e8d2");
            rect(x + 2.4, y + 3.6, 1.2, 1.4, "#7a5a44");
            quad(x + 0.7, y + 2.5, x + 5.3, y + 2.5, x + 3.0, y + 0.6, x + 3.0, y + 0.6, ROOF[(cx * 5 + cy) % 3]);
        } else if (cx * 3 + cy * 5) % 4 == 0 {
            rect(x + 2.6, y + 3.6, 0.8, 1.6, "#6b4a35");
            ell(x + 3.0, y + 2.8, 1.7, 1.7, "#2f8a4d");
        }
    }
}

fn draw_open(i: i64, n: i64) {
    let x = OX + (i % COLS) * CS;
    let y = OY + (i / COLS) * CS;
    rect(x + 0.3, y + 0.3, CS - 0.6, CS - 0.6, HEAT[n]);
    if toggle("counts") && n < TILES {
        glyph(DIGITS[n], x + 1.5, y + 0.5, if n <= 5 { "#241236" } else { "#f3f4ff" });
    }
}

export "wave-function-collapse" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !rules_ready { setup_rules(); }
    advance(time);
    // The pointer drops a road seed on whichever cell it enters.
    if hover {
        let cx = floor((px - OX) / CS) as i64;
        let cy = floor((py - OY) / CS) as i64;
        let cell = cy * COLS + cx;
        if cx >= 0 && cy >= 0 && cx < COLS && cy < ROWS && cell != last_cell && phase != 2 {
            last_cell = cell;
            seed_at(cx, cy);
        }
    } else {
        last_cell = -1;
    }

    rect(0, 0, W, H, "#0e1020");
    for i in CELLS {
        let n = popcount(opts[i]);
        if n == 1 {
            var t = 0;
            for k in TILES { if ((opts[i] >> k) & 1) == 1 { t = k; } }
            draw_tile(t, i % COLS, i / COLS);
        } else {
            draw_open(i, n);
        }
        // A cell that just changed glows for a moment, so you can watch the news spread.
        let age = ticks - born[i];
        if age >= 0 && age < 14 {
            opacity(0.55 * (1.0 - age / 14.0));
            rect(OX + (i % COLS) * CS, OY + (i / COLS) * CS, CS, CS, "#ffffff");
            opacity(1.0);
        }
        if seeded[i] == 1 && popcount(opts[i]) == 1 {
            box(OX + (i % COLS) * CS + 0.4, OY + (i / COLS) * CS + 0.4, CS - 0.8, CS - 0.8, "#ff2bd6");
        }
    }
    if focus >= 0 && phase == 0 {
        box(OX + (focus % COLS) * CS, OY + (focus / COLS) * CS, CS, CS, "#ffffff");
    }
    if phase == 2 && bad >= 0 {
        // The cell with no tile left, with the board dimmed around it.
        let bx = OX + (bad % COLS) * CS;
        let by = OY + (bad / COLS) * CS;
        let pulse = 0.5 + 0.5 * sin(phase_ticks * 0.4);
        opacity(0.3);
        rect(0, 0, W, H, "#10000a");
        opacity(1.0);
        rect(bx, by, CS, CS, "#ff3b4e");
        box(bx - 1.5 - pulse, by - 1.5 - pulse, CS + 3 + 2 * pulse, CS + 3 + 2 * pulse, "#ff3b4e");
        line(bx + 1.3, by + 1.3, bx + CS - 1.3, by + CS - 1.3, "#ffffff");
        line(bx + CS - 1.3, by + 1.3, bx + 1.3, by + CS - 1.3, "#ffffff");
    }
}
