namespace spatial_hash_lesson;
import stage;
import kit;
import std;
import math;

let LOOP = 24.0;
let MAX = 1500;
let RADIUS = 1.1;      // to the grid, every sheep is a small circle
let CELL = 4.0;        // wider than a unit, so touching units are always in neighbouring cells
let COLS = 40;
let ROWS = 25;
let EVERY = 6;         // collisions run every sixth step

struct World {
    n: i64 = 0, tick: i64 = 0, seed: i64 = 11,
    x: f64[1500] = [0.0; 1500], y: f64[1500] = [0.0; 1500],
    vx: f64[1500] = [0.0; 1500], vy: f64[1500] = [0.0; 1500],
    head: i64[1000] = [-1; 1000], next: i64[1500] = [-1; 1500],
    grid_checks: i64 = 0, all_checks: i64 = 0, grid: bool = true, focus: i64 = 0,
}
var w = World {};

fn random() -> f64 {
    w.seed = (w.seed * 1103515245 + 12345) % 2147483648;
    return w.seed / 2147483648.0;
}

fn start(n: i64, grid: bool) {
    w = World { n: n, grid: grid, .. };
    for i in n {
        w.x[i] = 5 + random() * 150;
        w.y[i] = 5 + random() * 90;
    }
}

// Push two overlapping circles apart.
fn touch(i: i64, j: i64) {
    let dx = w.x[j] - w.x[i];
    let dy = w.y[j] - w.y[i];
    let d2 = dx * dx + dy * dy;
    if d2 >= 4 * RADIUS * RADIUS { return; }
    let d = max(sqrt(d2), 0.01);
    let push = (RADIUS - d / 2) / d;
    w.x[i] = w.x[i] - dx * push;
    w.y[i] = w.y[i] - dy * push;
    w.x[j] = w.x[j] + dx * push;
    w.y[j] = w.y[j] + dy * push;
}

fn cell_of(x: f64, y: f64) -> i64 {
    let cx = clamp(floor(x / CELL), 0.0, COLS - 1.0) as i64;
    let cy = clamp(floor(y / CELL), 0.0, ROWS - 1.0) as i64;
    return cy * COLS + cx;
}

// Every unit goes into the list of its cell. Then a unit only meets the units in its own and the
// eight surrounding cells. When `resolve` is false it only counts the checks it would make.
fn grid_pass(resolve: bool) -> i64 {
    for c in COLS * ROWS { w.head[c] = -1; }
    for i in w.n {
        let c = cell_of(w.x[i], w.y[i]);
        w.next[i] = w.head[c];
        w.head[c] = i;
    }
    var checks = 0;
    for i in w.n {
        let c = cell_of(w.x[i], w.y[i]);
        let cx = c % COLS;
        let cy = c / COLS;
        for k in 9 {
            let nx = cx + k % 3 - 1;
            let ny = cy + k / 3 - 1;
            if nx < 0 || ny < 0 || nx >= COLS || ny >= ROWS { continue; }
            var j = w.head[ny * COLS + nx];
            while j >= 0 {
                if j > i {
                    checks += 1;
                    if resolve { touch(i, j); }
                }
                j = w.next[j];
            }
        }
    }
    return checks;
}

// The slow way: every unit against every other unit.
fn brute_pass() {
    for i in w.n {
        for j in i + 1..w.n { touch(i, j); }
    }
}

fn step(time: f64, last: bool) {
    // A target the horde chases, on a slow loop.
    let tx = 98 + 42 * sin(time * 0.5);
    let ty = 60 + 22 * sin(time * 0.8 + 1.0);
    for i in w.n {
        // Each unit aims for its own spot around the target, so the crowd spreads out.
        let a = i * 2.4;
        let r = 36 * sqrt((i + 0.5) / w.n);
        let dx = tx + r * cos(a) - w.x[i];
        let dy = ty + r * sin(a) - w.y[i];
        let d = max(hypot(dx, dy), 0.1);
        let speed = 8 + (i % 7) * 1.5;
        w.x[i] = clamp(w.x[i] + dx / d * speed * STEP, 1.0, 159.0);
        w.y[i] = clamp(w.y[i] + dy / d * speed * STEP, 1.0, 99.0);
    }
    w.tick += 1;
    if w.tick % EVERY != 0 { return; }
    // While catching up after a seek, always use the grid: the result is the same, and it is quick.
    if w.grid || !last {
        w.grid_checks = grid_pass(true);
    } else {
        brute_pass();
        w.grid_checks = grid_pass(false);
    }
    w.all_checks = w.n * (w.n - 1) / 2;
}

// ---- the picture ----
fn pasture(time: f64) {
    shape3(BLOCK, 80, 50, -5.4, 186, 126, 10, "#8a5a3a", GRAIN);
    shape3(BLOCK, 80, 50, -0.8, 188, 128, 1.6, "#6fae4c", GRAIN);
    for i in 70 {
        shape3(DRUM, 160 * scenic_seed(i), 100 * scenic_seed(i + 90), -0.02, 8 + 18 * scenic_seed(i + 30), 6 + 9 * scenic_seed(i + 60), 0.14, if i % 2 == 0 { "#7fbd56" } else { "#64a345" }, GRAIN);
    }
    // A fence all the way round.
    for i in 2 {
        let y = -3 + i * 106.0;
        let x = -4 + i * 168.0;
        for k in 2 {
            rod3(-4, y, 2 + k * 2.2, 164, y, 2 + k * 2.2, 0.45, "#e9d8b8");
            rod3(x, -3, 2 + k * 2.2, x, 103, 2 + k * 2.2, 0.45, "#e9d8b8");
        }
        for k in 15 { shape3(BLOCK, -4 + k * 12, y, 2.6, 1.5, 1.5, 6.2, "#cdb68e"); }
        for k in 9 { shape3(BLOCK, x, 8 + k * 12, 2.6, 1.5, 1.5, 6.2, "#cdb68e"); }
    }
    lodge3(128, -11, 0, 1.25, "#c8452f");
    for i in 9 { pine3([-9, 78, 88, 98, 108, 146, 170, 169, -9][i], [30, -9, -11, -9, -10, -9, 18, 66, 74][i], 0, 0.8 + 0.4 * scenic_seed(i)); }
}

// A sheep in three low-detail pieces, because there may be 1500 of them.
fn sheep(i: i64, angle: f64, wool: const u8[:], face: const u8[:], glow: bool) {
    let hop = 0.45 * abs(sin(w.tick * STEP * 7 + i * 1.7));
    let c = cos(angle);
    let s = sin(angle);
    shape3(ROCK, w.x[i], w.y[i], 1.35 + hop, 2.7, 2.1, 2.0, wool, if glow { NEON } else { GRAIN }, angle);
    shape3(GEM, w.x[i] + 1.4 * c, w.y[i] + 1.4 * s, 1.9 + hop, 1.2, 1.0, 1.3, face, 0, angle);
}

export "spatial-hash" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let count = number_control("count", 700) as i64;
    let grid = toggle("grid");
    if count != w.n || grid != w.grid { clock.started = false; }
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(count, grid); }
    for i in steps {
        tick(Input {});
        step(sim_time(), i == steps - 1);
    }

    // The farmer with the bucket, whom every sheep follows.
    let now = sim_time();
    let tx = 98 + 42 * sin(now * 0.5);
    let ty = 60 + 22 * sin(now * 0.8 + 1.0);
    let heading = atan2(22 * 0.8 * cos(now * 0.8 + 1.0), 42 * 0.5 * cos(now * 0.5));

    scene3(time, -0.10 + 0.04 * sin(time * 0.3), 0.96, 0.84, "#8ccdf0", "#f4f3cf", 80, 48, 0, 380);
    pasture(time);
    // One sheep is followed. With the grid it only checks the nine cells around it.
    let f = w.focus;
    let fc = cell_of(w.x[f], w.y[f]);
    let fx = fc % COLS;
    let fy = fc / COLS;
    if grid {
        for k in COLS + 1 { rod3(k * CELL, 0, 0.16, k * CELL, 100, 0.16, 0.07, "#e8f7b0"); }
        for k in ROWS + 1 { rod3(0, k * CELL, 0.16, 160, k * CELL, 0.16, 0.07, "#e8f7b0"); }
        for k in 9 {
            let nx = fx + k % 3 - 1;
            let ny = fy + k / 3 - 1;
            if nx < 0 || ny < 0 || nx >= COLS || ny >= ROWS { continue; }
            shape3(BLOCK, (nx + 0.5) * CELL, (ny + 0.5) * CELL, 0.25, CELL - 0.25, CELL - 0.25, 0.3, "#ffd23f", NEON);
        }
    }
    for i in w.n {
        if i == f { continue; }
        let near = abs(floor(w.x[i] / CELL) - fx) <= 1 && abs(floor(w.y[i] / CELL) - fy) <= 1;
        let tested = !grid || near;
        let angle = atan2(ty - w.y[i], tx - w.x[i]) + 0.7 * sin(i * 3.1);
        sheep(i, angle, if tested { "#ffc928" } else if i % 9 == 0 { "#d9cbb8" } else { "#fbf6ea" }, "#3b2f33", false);
    }
    // The followed sheep is the black one, under a marker.
    sheep(f, atan2(ty - w.y[f], tx - w.x[f]), "#2a2433", "#f2e3cf", false);
    hoop3(w.x[f], w.y[f], 0.6, 2.6, 0.24, "#ff4f8b", NEON);
    let bob = 11 + sin(time * 5);
    shape3(CONE, w.x[f], w.y[f], bob, 4.4, 4.4, 5.2, "#ff4f8b", NEON, 0, PI);
    push3(tx, ty, 0, heading, 0, 0, 0.95);
    scout3(now * 9, "#3f7fd0", "#e8b04a", false);
    pop3();
    finish3();

    // How many pairs got tested last time, with and without the grid.
    opacity(0.86);
    round_rect(3, 3, 68, 33, 2.4, "#16241c");
    opacity(1);
    label("SHEEP", 7, 6, "#b9d3b0", 3.6);
    label_number(w.n, 0, 67, 5.6, WHITE, 4.2, 2);
    label("ALL PAIRS", 7, 13, if grid { "#b9d3b0" } else { "#ff8a7a" }, 3.6);
    label_number(w.all_checks, 0, 67, 12.6, if grid { "#b9d3b0" } else { "#ff8a7a" }, 4.2, 2);
    label("GRID", 7, 20, if grid { "#ffd23f" } else { "#b9d3b0" }, 3.6);
    label_number(w.grid_checks, 0, 67, 19.6, if grid { "#ffd23f" } else { "#b9d3b0" }, 4.2, 2);
    let share = if w.all_checks > 0 { w.grid_checks / (w.all_checks as f64) } else { 0.0 };
    round_rect(7, 27, 60, 2.6, 1.2, "#38513f");
    round_rect(7, 27, 60 * clamp(share, 0.03, 1.0), 2.6, 1.2, "#ffd23f");
    label("the grid's share of all pairs", 7, 31.2, "#b9d3b0", 2.7);
}
