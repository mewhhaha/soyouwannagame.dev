namespace wave_function_collapse_lesson;
import stage;
import std;
import math;

// A small seaside town, solved one cell at a time.
// Every cell starts able to be any of 7 tiles. Collapsing a cell picks one tile, and then
// every neighbour drops the tiles that no longer fit. The number in a cell is how many are left.

let COLS = 20;
let ROWS = 13;
let CELLS = 260;
let CS = 8.0;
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

var opts: i64[260] = [0; 260];   // bit t set means tile t is still possible here
var born: i64[260] = [0; 260];   // tick when the cell last changed
var seeded: i64[260] = [0; 260]; // cells the pointer or the autopilot forced
var saved: i64[260] = [0; 260];
var stack: i64[260] = [0; 260];
var queued: i64[260] = [0; 260];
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

// Cars. They only read the finished tiles, so they show that every road really joins up.
struct Car { cell: i64 = -1, from: i64 = 0, to: i64 = 0, u: f64 = 0 }
var cars: Car[14] = [Car {}; 14];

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
    for i in 14 { cars[i] = Car {}; }
}

fn is_road(i: i64) -> bool {
    // A decided cell that is any tile but the empty plot.
    return popcount(opts[i]) == 1 && (opts[i] & 1) == 0;
}
fn tile_of(i: i64) -> i64 {
    for t in TILES { if ((opts[i] >> t) & 1) == 1 { return t; } }
    return 0;
}
// Every road tile has exactly two open sides. Come in by one and leave by the other.
fn way_out(i: i64, from: i64) -> i64 {
    for d in 4 { if d != from && ((SOCKET[tile_of(i)] >> d) & 1) == 1 { return d; } }
    return from;
}
fn drive(k: i64) {
    let c = cars[k];
    if c.cell < 0 || !is_road(c.cell) || ((SOCKET[tile_of(c.cell)] >> c.from) & 1) == 0 {
        // Look for a decided road to start on.
        cars[k] = Car {};
        let i = (ticks * 37 + k * 71) % CELLS;
        if is_road(i) && ticks % 3 == 0 {
            for d in 4 {
                if ((SOCKET[tile_of(i)] >> d) & 1) == 1 { cars[k] = Car { cell: i, from: d, to: way_out(i, d) }; }
            }
        }
        return;
    }
    cars[k].u = c.u + 0.032 + 0.0014 * (k % 5);
    if cars[k].u >= 1 {
        let x = c.cell % COLS + DX[c.to];
        let y = c.cell / COLS + DY[c.to];
        let into = (c.to + 2) % 4;
        if x >= 0 && y >= 0 && x < COLS && y < ROWS && is_road(y * COLS + x) {
            cars[k] = Car { cell: y * COLS + x, from: into, to: way_out(y * COLS + x, into), u: 0 };
        } else if x >= 0 && y >= 0 && x < COLS && y < ROWS {
            cars[k].u = 1;       // the road ahead is not decided yet, so wait
        } else {
            cars[k] = Car {};    // drove off the map
        }
    }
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
    if phase != 2 { for k in 14 { drive(k); } }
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
        if phase_ticks == 130 && !edited {
            edited = true;
            seed_at(6 + (round_no * 7) % (COLS - 12), 4 + (round_no * 5) % (ROWS - 8));
        }
        if phase_ticks > 330 {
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

// ---- the picture ----

// Colour by how many tiles are left: few is hot, all of them is cool.
let HEAT = ["#ffffff", "#ffffff", "#ffe04a", "#ffb03a", "#ff7d52", "#f2559a", "#a65ae0", "#5c6fd6"];
let WALL = ["#ffe9c9", "#ffc9b0", "#bfe6e0", "#ffdf8f", "#f7b7c4", "#d9e6ff"];
let ROOF = ["#e2543f", "#c8443f", "#ee7b3a", "#3f7fa8", "#d9593a"];
let TREE = ["#3f9d52", "#57b558", "#2f8752", "#7cc152"];

fn cell_x(i: i64) -> f64 { (i % COLS + 0.5) * CS }
fn cell_y(i: i64) -> f64 { (i / COLS + 0.5) * CS }

// Everything below is drawn round (0, 0), in a cell 8 across.
fn house(h: i64, near: i64) {
    let floors = 1 + (h * 7 + h / 3) % 3;
    let tall = 2.6 * floors + 0.6;
    let wall = WALL[h % 6];
    let roof = ROOF[(h / 2) % 5];
    // Turn the front door toward the road.
    push3(0, 0, 0.7, [PI, -PI / 2, 0.0, PI / 2][near]);
    shape3(BLOCK, 0, -0.3, tall / 2, 5.4, 4.7, tall, wall);
    shape3(BLOCK, 0, -0.3, 0.3, 5.9, 5.2, 0.7, "#b9a68e", GRAIN);
    if h % 4 == 0 {
        shape3(PEAK, 0, -0.3, tall + 1.7, 6.6, 5.9, 3.6, roof);
    } else {
        // A gable roof: two slabs leaning on a turned block.
        shape3(BLOCK, 0, -0.3, tall - 0.1, 3.7, 4.6, 3.7, wall, 0, 0, 0, PI / 4);
        for j in 2 {
            let side = j * 2 - 1;
            shape3(BLOCK, side * 1.55, -0.3, tall + 1.15, 4.3, 5.7, 0.7, roof, 0, 0, 0, side * 0.72);
        }
        shape3(BLOCK, 1.5, -1.5, tall + 2.2, 0.9, 0.9, 2.2, "#c78a66");
    }
    shape3(BLOCK, -1.1, 2.1, 1.25, 1.2, 0.3, 2.1, "#6b4238");
    for f in floors {
        let z = 1.9 + f * 2.6;
        if f > 0 { shape3(BLOCK, -1.2, 2.1, z, 1.1, 0.25, 1.2, "#ffe9a0", NEON); }
        shape3(BLOCK, 1.3, 2.1, z, 1.1, 0.25, 1.2, if (h + f) % 3 == 0 { "#4d6f8c" } else { "#ffe9a0" }, if (h + f) % 3 == 0 { 0.0 } else { NEON });
    }
    pop3();
}

fn little_tree(x: f64, y: f64, s: f64, h: i64) {
    rod3(x, y, 0.6, x, y, 0.6 + 2 * s, 0.4 * s, "#7a4c35");
    if h % 3 == 0 {
        shape3(CONE, x, y, 0.6 + 3.2 * s, 3.2 * s, 3.2 * s, 3.6 * s, TREE[h % 4], GRAIN);
        shape3(CONE, x, y, 0.6 + 5 * s, 2.4 * s, 2.4 * s, 3 * s, TREE[h % 4], GRAIN);
    } else {
        shape3(ROCK, x, y, 0.6 + 3.2 * s, 3.6 * s, 3.4 * s, 3.2 * s, TREE[h % 4], GRAIN);
        shape3(ROCK, x + 0.7 * s, y + 0.5 * s, 0.6 + 4.2 * s, 2.5 * s, 2.5 * s, 2.3 * s, TREE[(h + 1) % 4], GRAIN);
    }
}

fn look(i: i64) -> i64 { floor(scenic_seed(i + 3) * 997) as i64 }

// Which side of an empty plot has a road beside it, or -1 when no house stands there.
fn door_side(i: i64) -> i64 {
    var near = -1;
    if popcount(opts[i]) != 1 || tile_of(i) != 0 || look(i) % 5 == 1 { return -1; }
    for d in 4 {
        let nx = i % COLS + DX[d];
        let ny = i / COLS + DY[d];
        if nx >= 0 && ny >= 0 && nx < COLS && ny < ROWS && is_road(ny * COLS + nx) { near = d; }
    }
    return near;
}

fn draw_tile(i: i64) {
    let t = tile_of(i);
    let h = look(i);
    // A new tile drops in, squashes and settles.
    let age = (ticks - born[i]) / 60.0;
    let fall = max(0.0, 1 - age / 0.22);
    let pop = 1 + 0.24 * exp(-7 * age) * sin(age * 22);
    push3(cell_x(i), cell_y(i), 16 * fall * fall, 0, 0, 0, if age < 1.2 { pop } else { 1.0 });
    shape3(BLOCK, 0, 0, 0, CS - 0.1, CS - 0.1, 1.2, if (i % COLS + i / COLS) % 2 == 0 { "#8ccb62" } else { "#7fc058" }, GRAIN);
    let s = SOCKET[t];
    if s != 0 {
        // Pavement first, then the road on top of it, one arm for every open side.
        for pass in 2 {
            let w = if pass == 0 { 5.6 } else { 3.9 };
            let z = if pass == 0 { 0.66 } else { 0.78 };
            let c = if pass == 0 { "#e9dcc3" } else { "#59607a" };
            shape3(DRUM, 0, 0, z, w, w, 0.24, c);
            for d in 4 {
                if ((s >> d) & 1) == 1 {
                    let sideways = d % 2 == 1;
                    shape3(BLOCK, DX[d] * CS / 4, DY[d] * CS / 4, z, if sideways { CS / 2 } else { w }, if sideways { w } else { CS / 2 }, 0.24, c);
                    if pass == 1 {
                        shape3(HEX, DX[d] * CS * 0.31, DY[d] * CS * 0.31, 0.93, if sideways { 1.7 } else { 0.3 }, if sideways { 0.3 } else { 1.7 }, 0.06, "#ffe9a8");
                    }
                }
            }
        }
        if h % 5 == 0 {
            // A street lamp in a corner of the cell.
            rod3(-3.3, -3.3, 0.6, -3.3, -3.3, 4.8, 0.2, "#3b4562");
            shape3(GEM, -3.3, -3.3, 5, 1.2, 1.2, 1.2, "#fff0ae", NEON);
        }
    } else {
        // An empty plot: a house when a road runs past, otherwise trees or just grass.
        let near = door_side(i);
        if near >= 0 {
            house(h, near);
        } else if h % 7 == 2 {
            shape3(DRUM, 0, 0, 0.7, 6, 5.4, 0.4, "#e8d9b0");
            shape3(DRUM, 0, 0, 0.85, 5, 4.4, 0.4, "#4fb7dd", WAVES);
            little_tree(-2.8, -2.6, 0.8, h);
        } else {
            for j in 1 + h % 3 {
                little_tree((scenic_seed(h + j) - 0.5) * 5.4, (scenic_seed(h + j + 40) - 0.5) * 5.4, 0.9 + 0.5 * scenic_seed(h + j + 9), h + j);
            }
        }
    }
    pop3();
}

fn draw_open(i: i64, n: i64) {
    // Undecided: a block as tall as its list of tiles. It drops a little whenever the list shrinks.
    let age = (ticks - born[i]) / 60.0;
    let news = if age >= 0 { exp(-6 * age) } else { 0.0 };
    let tall = 0.9 * n + 1.4 * news;
    shape3(ROUND, cell_x(i), cell_y(i), tall / 2 - 0.6, CS - 0.7, CS - 0.7, tall, if news > 0.55 { "#ffffff" } else { HEAT[n] }, if news > 0.55 { NEON } else { 0.0 });
}

fn draw_car(k: i64) {
    let c = cars[k];
    if c.cell < 0 || !is_road(c.cell) { return; }
    // Curve from the side it came in by to the side it leaves by, keeping to the right.
    let half = CS / 2;
    let ax = DX[c.from] * half;
    let ay = DY[c.from] * half;
    let bx = DX[c.to] * half;
    let by = DY[c.to] * half;
    let u = c.u;
    let x = (1 - u) * (1 - u) * ax + u * u * bx;
    let y = (1 - u) * (1 - u) * ay + u * u * by;
    let vx = -(1 - u) * ax + u * bx;
    let vy = -(1 - u) * ay + u * by;
    let v = max(0.001, hypot(vx, vy));
    push3(cell_x(c.cell) + x - vy / v * 0.95, cell_y(c.cell) + y + vx / v * 0.95, 0.9, atan2(vy, vx));
    let paint = ["#ff5a4d", "#ffd23f", "#3fa7ff", "#ffffff", "#ff8fc0", "#35c98b"][k % 6];
    shape3(ROUND, 0, 0, 0.75, 2.9, 1.5, 1.0, paint);
    shape3(ROUND, -0.2, 0, 1.45, 1.6, 1.3, 0.9, "#2d3a55", METAL);
    for j in 4 { shape3(DRUM, (j / 2 * 2 - 1) * 0.9, (j % 2 * 2 - 1) * 0.72, 0.35, 0.7, 0.7, 0.25, "#20222e", 0, 0, PI / 2); }
    for j in 2 { shape3(GEM, 1.45, (j * 2 - 1) * 0.45, 0.8, 0.4, 0.4, 0.4, "#fff6c4", NEON); }
    pop3();
}

fn coast(time: f64) {
    shape3(BLOCK, 80, 52, -12, 620, 520, 4, "#2fa7c9", WAVES);
    shape3(BLOCK, 80, 52, -7, 178, 122, 9, "#f4d79a", GRAIN);
    shape3(BLOCK, 80, 52, -3.6, 168, 112, 6, "#c99a6a", GRAIN);
    for i in 64 {
        // Rocks and foam along the shore.
        let along = i / 4 * 11.5 - 6;
        let side = i % 4;
        let x = if side == 0 { along } else if side == 1 { along } else if side == 2 { -10.0 } else { 170.0 };
        let y = if side == 0 { -9.0 } else if side == 1 { 113.0 } else { along * 0.66 };
        let s = scenic_seed(i);
        if s < 0.5 { shape3(ROCK, x + 4 * s, y + 3 * s, -8, 7 + 7 * s, 5 + 4 * s, 6 + 6 * s, "#8f8577", GRAIN, i); }
        shape3(ROCK, x + 6 * (s - 0.5), y + (if side == 0 { -3 } else if side == 1 { 3 } else { 0 }), -9.8, 9 + 3 * sin(time * 1.6 + i), 1.4, 0.8, "#dffcff");
    }
    for i in 3 {
        // Sailing boats out in the bay.
        let u = (time * 0.012 + i * 0.37) % 1;
        push3(-90 + 340 * u, [-34.0, 134.0, -52.0][i], -9.4 + 0.4 * sin(time * 2 + i), 0, 0.05 * sin(time * 1.7 + i));
        shape3(ROUND, 0, 0, 0.6, 12, 4.6, 3, "#fff4e2");
        shape3(ROUND, 0, 0, 1.9, 10, 3.4, 0.8, "#c9653f");
        rod3(0, 0, 1, 0, 0, 14, 0.3, "#7a5138");
        shape3(PEAK, 2.3, 0, 8, 4.4, 0.4, 10.4, ["#ff6b57", "#ffffff", "#ffd257"][i]);
        shape3(PEAK, -1.9, 0, 7, 3, 0.4, 8, "#fff6e6");
        pop3();
    }
}

export "wave-function-collapse" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !rules_ready { setup_rules(); }
    advance(time);

    let failed = phase == 2;
    scene3(time, -0.12 + angle3(), 0.94, 0.86, if failed { "#7a2f47" } else { "#8fd6ee" }, if failed { "#d98a72" } else { "#ffe9c4" }, 80, 53, 0, 380);
    // The pointer drops a road seed on whichever cell it enters.
    if hover {
        let cx = floor(pick3(0, px, py, 1) / CS) as i64;
        let cy = floor(pick3(1, px, py, 1) / CS) as i64;
        let cell = cy * COLS + cx;
        if cx >= 0 && cy >= 0 && cx < COLS && cy < ROWS && cell != last_cell && phase != 2 {
            last_cell = cell;
            seed_at(cx, cy);
        }
    } else {
        last_cell = -1;
    }

    coast(time);
    for i in CELLS {
        let n = popcount(opts[i]);
        if n == 1 { draw_tile(i); } else { draw_open(i, n); }
        let age = (ticks - born[i]) / 60.0;
        if seeded[i] == 1 && n == 1 && age < 1.1 {
            // A map pin marks a road seed.
            let z = 3 + 14 * exp(-8 * age) + 1.2 * abs(sin(age * 7)) + max(0.0, age - 0.8) * 60;
            shape3(CONE, cell_x(i), cell_y(i), z + 2.4, 3, 3, 5, "#ff2f8f", 0, 0, PI);
            shape3(BALL, cell_x(i), cell_y(i), z + 6, 5, 5, 5, "#ff2f8f");
            shape3(BALL, cell_x(i), cell_y(i) + 1.9, z + 6.6, 2, 1.8, 2, WHITE, NEON);
        }
    }
    for k in 14 { draw_car(k); }
    if focus >= 0 && phase == 0 {
        hoop3(cell_x(focus), cell_y(focus), 1.4, 6.4, 0.35, "#ffffff", NEON);
    }
    if failed && bad >= 0 {
        // The cell with no tile left.
        let beat = 0.5 + 0.5 * sin(phase_ticks * 0.2);
        let x = cell_x(bad);
        let y = cell_y(bad);
        light3(x, y, 12, 44);
        shape3(ROUND, x, y, 4, CS, CS, 9, "#ff2f45", NEON);
        for j in 2 { rod3(x - 3, y - 3 + j * 6, 13, x + 3, y + 3 - j * 6, 13, 0.7, "#ffffff", NEON); }
        hoop3(x, y, 1.6, 8 + 5 * beat, 0.5, "#ff5a68", NEON);
        rod3(x, y, 9, x, y, 46, 0.4 + 0.3 * beat, "#ff5a68", NEON);
    }
    finish3();

    if toggle("counts") {
        for i in CELLS {
            let n = popcount(opts[i]);
            // A house in the cell in front hides the number behind it.
            let hidden = i + COLS < CELLS && door_side(i + COLS) >= 0;
            if n > 1 && n < TILES && !(failed && i == bad) && !hidden {
                number3(n as f64, 0, cell_x(i), cell_y(i), 0.9 * n - 0.5, 5.4, if n <= 5 { "#2a1838" } else { "#ffffff" });
            }
        }
    }
    if failed {
        round_rect(41, 84, 78, 13, 2.6, "#5a1026");
        label("NO TILE FITS HERE", 80, 87, "#ffd9d2", 5.6, 1.0);
    }
}
