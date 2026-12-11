namespace spatial_hash_lesson;
import stage;
import kit;
import std;
import math;

let LOOP = 24.0;
let MAX = 1500;
let RADIUS = 1.1;      // every unit is a small circle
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

    draw_image("bg/cosmos.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.74)");
    if grid {
        for k in COLS + 1 { line(k * CELL, 0, k * CELL, 100, "rgba(120,130,200,0.08)"); }
        for k in ROWS + 1 { line(0, k * CELL, 160, k * CELL, "rgba(120,130,200,0.08)"); }
    }

    // One unit is followed. With the grid it only checks the nine cells around it.
    let f = w.focus;
    let fc = cell_of(w.x[f], w.y[f]);
    let fx = fc % COLS;
    let fy = fc / COLS;
    if grid {
        for k in 9 {
            let nx = fx + k % 3 - 1;
            let ny = fy + k / 3 - 1;
            if nx < 0 || ny < 0 || nx >= COLS || ny >= ROWS { continue; }
            rect(nx * CELL, ny * CELL, CELL, CELL, "rgba(255,212,71,0.3)");
        }
    }
    for i in w.n {
        let near = abs(floor(w.x[i] / CELL) - fx) <= 1 && abs(floor(w.y[i] / CELL) - fy) <= 1;
        let tested = !grid || near;
        ell(w.x[i], w.y[i], RADIUS, RADIUS, if tested { "#ffd447" } else { "#5f78d8" });
    }
    ell(w.x[f], w.y[f], RADIUS + 0.6, RADIUS + 0.6, MINT);
    ring(w.x[f], w.y[f], 4, MINT);

    // How many pairs got tested last time, with and without the grid.
    rect(2, 2, 72, 31, "rgba(10,12,28,0.88)");
    label("UNITS", 4, 3.5, STONE, 4);
    label_number(w.n, 0, 72, 3.5, WHITE, 4, 2);
    label("ALL PAIRS", 4, 10, if grid { STONE } else { RED }, 4);
    label_number(w.all_checks, 0, 72, 10, if grid { STONE } else { RED }, 4, 2);
    label("GRID", 4, 16.5, if grid { MINT } else { STONE }, 4);
    label_number(w.grid_checks, 0, 72, 16.5, if grid { MINT } else { STONE }, 4, 2);
    let share = if w.all_checks > 0 { w.grid_checks / (w.all_checks as f64) } else { 0.0 };
    rect(4, 23, 68, 2.5, "#2b2f55");
    rect(4, 23, 68 * clamp(share, 0.01, 1.0), 2.5, MINT);
    label("of all pairs", 4, 27.5, STONE, 3.5);
}
