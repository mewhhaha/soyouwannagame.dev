namespace poisson_disk_lesson;
import stage;
import std;
import math;

// Trees that never crowd each other. Bridson's method grows a set of points that are all
// at least `r` apart. It keeps a list of "active" points and tries spots in a ring around them.

let MAXP = 700;
let TRIES = 30;       // spots to try around an active point before giving up on it
let ROUND = 10.0;
let FH = 92.0;        // the clearing is 160 wide and 92 deep
let GROW = 4.0;       // seconds to plant the whole forest

// The planted trees, in the order they were accepted.
var spaced_x: f64[700] = [0.0; 700];
var spaced_y: f64[700] = [0.0; 700];
var from_of: i64[700] = [0; 700];    // which earlier tree this one was found next to
var random_x: f64[700] = [0.0; 700];
var random_y: f64[700] = [0.0; 700];
var crowded: bool[700] = [false; 700];   // random trees with a neighbour closer than r
// Spots that were tried and turned down on the way to each tree.
let MAXF = 3000;
var fail_x: f64[3000] = [0.0; 3000];
var fail_y: f64[3000] = [0.0; 3000];
var fails = 0;
var fail_end: i64[700] = [0; 700];
var count = 0;
var spaced_closest = 0.0;
var random_closest = 0.0;

// A grid with cells of r / sqrt(2): a cell can hold at most one point, so checking the
// neighbours of a spot means looking at a 5 by 5 block of cells and nothing else.
var cells: i64[1700] = [0; 1700];   // 0 empty, otherwise tree number + 1
var cell = 1.0;
var gw = 1;
var gh = 1;
var active: i64[700] = [0; 700];

var seed = 1;
var built_round = -1;
var built_r = -1.0;

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

// Is a new tree at (x, y) at least r from every tree already planted?
fn is_free(x: f64, y: f64, r: f64) -> bool {
    if x < 1 || y < 1 || x > W - 1 || y > FH - 1 { return false; }
    let cx = floor(x / cell) as i64;
    let cy = floor(y / cell) as i64;
    for dy in -2..3 {
        for dx in -2..3 {
            let ax = cx + dx;
            let ay = cy + dy;
            if ax < 0 || ay < 0 || ax >= gw || ay >= gh { continue; }
            let id = cells[ay * gw + ax];
            if id == 0 { continue; }
            if hypot(spaced_x[id - 1] - x, spaced_y[id - 1] - y) < r { return false; }
        }
    }
    return true;
}

fn plant(x: f64, y: f64, from: i64) -> i64 {
    spaced_x[count] = x;
    spaced_y[count] = y;
    from_of[count] = from;
    fail_end[count] = fails;
    cells[floor(y / cell) as i64 * gw + floor(x / cell) as i64] = count + 1;
    count = count + 1;
    return count - 1;
}

fn closest_pair(xs: f64[700]&, ys: f64[700]&, n: i64) -> f64 {
    var best = 999.0;
    for i in n {
        for j in (i + 1)..n {
            best = min(best, hypot(xs[i] - xs[j], ys[i] - ys[j]));
        }
    }
    return best;
}

fn build(round: i64, r: f64) {
    seed = 77 + round * 389;
    cell = r / 1.4142136;
    gw = ceil(W / cell) as i64;
    gh = ceil(FH / cell) as i64;
    for i in 1700 { cells[i] = 0; }
    count = 0;
    fails = 0;

    // Bridson: start with one tree, then keep growing from the active ones.
    var live = 0;
    active[0] = plant(W * (0.3 + 0.4 * rnd()), FH * (0.3 + 0.4 * rnd()), -1);
    live = 1;
    while live > 0 && count < MAXP {
        let pick = floor(rnd() * live) as i64;
        let origin = active[pick];
        var found = false;
        for k in TRIES {
            // A random spot between r and 2r away: far enough to be allowed, close enough to be useful.
            let angle = rnd() * 6.2831853;
            let dist = r * (1.0 + rnd());
            let x = spaced_x[origin] + cos(angle) * dist;
            let y = spaced_y[origin] + sin(angle) * dist;
            if is_free(x, y, r) {
                active[live] = plant(x, y, origin);
                live = live + 1;
                found = true;
                break;
            }
            if fails < MAXF { fail_x[fails] = x; fail_y[fails] = y; fails = fails + 1; }
        }
        // Nothing fits around it any more: retire it.
        if !found {
            live = live - 1;
            active[pick] = active[live];
        }
    }

    // The same number of trees dropped anywhere, for comparison.
    for i in count {
        random_x[i] = 1 + rnd() * (W - 2);
        random_y[i] = 1 + rnd() * (FH - 2);
    }
    spaced_closest = closest_pair(spaced_x, spaced_y, count);
    random_closest = closest_pair(random_x, random_y, count);
    for i in count {
        crowded[i] = false;
        for j in count {
            if i != j && hypot(random_x[i] - random_x[j], random_y[i] - random_y[j]) < r { crowded[i] = true; }
        }
    }
}

// ---- the picture ----
// Every new forest grows in the next season: autumn, winter, spring, summer.
let SKY_TOP = ["#7fa9c9", "#8fb4d8", "#8ccbe8", "#58b4d9"];
let SKY_LOW = ["#ffd9a0", "#eaf3fb", "#ffe3ea", "#d9f3dc"];
let GROUND = ["#b79a4a", "#dfeaf4", "#8fc46a", "#6fb14f"];
let PATCH = ["#c9a653", "#f3f8fd", "#a5d47c", "#83c25c"];
let SOIL = ["#8a5438", "#75809c", "#94623f", "#8c5a3b"];
let LEAF = [
    "#e2572b", "#f0982c", "#c93a35", "#f3bf3f",
    "#e9f2fb", "#cfe0f0", "#b9d0e6", "#ffffff",
    "#ff9dbd", "#ffc2d4", "#f57ba6", "#ffe0ea",
    "#3f9a45", "#6bbb4a", "#2c7f4b", "#8fcc55",
];
let NEEDLE = ["#4f7a45", "#7fa3b8", "#3f9466", "#23734c"];

fn flake(i: i64, k: i64) -> f64 { return scenic_seed(i * 7 + k * 131); }

// A tree about `size` across, popping up out of the ground as `grown` goes from 0 to 1.
fn grow_tree(i: i64, x: f64, y: f64, size: f64, grown: f64, season: i64, t: f64) {
    // Overshoot a little, then settle.
    let u = grown - 1;
    let pop = 1 + 2.7 * u * u * u + 1.7 * u * u;
    let s = size * pop * (0.085 + 0.022 * flake(i, 1));
    if s <= 0.001 { return; }
    push3(x, y, 0, flake(i, 2) * TAU, 0.02 * sin(t * 1.4 + x * 0.08), 0.02 * cos(t * 1.1 + y * 0.1), s);
    if flake(i, 3) < 0.36 {
        // A fir. In winter the tips are capped with snow.
        shape3(HEX, 0, 0, 1.6, 1.7, 1.7, 3.4, "#6d4632");
        for j in 3 {
            let w = 10.6 - j * 2.4;
            shape3(CONE, 0, 0, 5.4 + j * 3.4, w, w, 7.4, NEEDLE[season], GRAIN, j * 1.1);
            if season == 1 { shape3(CONE, 0, 0, 7.2 + j * 3.4, w * 0.56, w * 0.56, 4.4, "#ffffff", 0, j * 1.1); }
        }
    } else {
        // A broadleaf: a trunk and five clumps, each a slightly different colour.
        let tone = floor(flake(i, 4) * 3) as i64;
        rod3(0, 0, 0, 0.4, 0, 7, 0.85, if season == 2 { "#6b4348" } else { "#74503a" });
        shape3(ROCK, 0, 0, 10.4, 9.0, 9.0, 8.0, LEAF[season * 4 + tone], GRAIN);
        for j in 4 {
            let a = j * TAU / 4 + 0.4;
            shape3(ROCK, 2.8 * cos(a), 2.8 * sin(a), 8.6 + 1.5 * (j % 2), 6.8, 6.8, 6.2, LEAF[season * 4 + (tone + 1 + j % 2) % 4], GRAIN);
        }
        shape3(ROCK, 0.5, 0.9, 12.8, 6.0, 6.0, 4.4, LEAF[season * 4 + 3], GRAIN);
    }
    pop3();
}
let TAU = 6.2831853;

fn clearing(season: i64, t: f64) {
    // A slab of ground with a ragged edge, floating in the haze.
    shape3(BLOCK, 80, 46, -5.5, 176, 108, 10, SOIL[season], GRAIN);
    shape3(BLOCK, 80, 46, -14, 150, 86, 9, SOIL[season], GRAIN);
    shape3(BLOCK, 80, 46, -0.75, 178, 110, 1.5, GROUND[season], GRAIN);
    for i in 60 {
        shape3(DRUM, 6 + 148 * flake(i, 11), 2 + 88 * flake(i, 12), -0.05, 9 + 16 * flake(i, 13), 7 + 9 * flake(i, 14), 0.2, PATCH[season], GRAIN);
    }
    for i in 46 {
        // Rocks hang from the rim and sit around the border.
        let side = i % 2 * 2 - 1;
        let along = -6 + 172 * flake(i, 15);
        shape3(ROCK, along, 46 + side * (53 + 2 * flake(i, 16)), -9 - 6 * flake(i, 17), 9 + 9 * flake(i, 18), 7, 10 + 8 * flake(i, 19), SOIL[season], GRAIN, i);
    }
    for i in 26 {
        let x = if i % 2 == 0 { -5.5 } else { 165.5 };
        shape3(ROCK, x + 2 * flake(i, 21), 100 * flake(i, 22) - 4, 0.4, 3 + 3 * flake(i, 23), 3, 2 + 2 * flake(i, 24), "#9a958f", GRAIN, i * 2.1);
    }
    for i in 200 {
        let c = i % 4;
        shape3(CONE, 160 * flake(i, 25), 92 * flake(i, 26), 0.5, 0.7, 0.7, 1.4, if c == 3 { LEAF[season * 4 + 1] } else { PATCH[season] }, 0);
    }
    // Leaves, snow, petals or seeds drift past.
    for i in 70 {
        let p = (t * (0.05 + 0.04 * flake(i, 31)) + flake(i, 32)) % 1;
        let x = -10 + 185 * flake(i, 33) + 9 * sin(t * 0.8 + i);
        shape3(GEM, x, 100 * flake(i, 34), 46 * (1 - p), 0.95, 0.95, 0.4, LEAF[season * 4 + i % 4], 0, t + i, t * 2 + i);
    }
}

fn mark(x: f64, y: f64, r: f64, width: f64, c: const u8[:]) {
    for j in 40 {
        let a = j * TAU / 40;
        let b = a + TAU / 40;
        rod3(x + r * cos(a), y + r * sin(a), 0.7, x + r * cos(b), y + r * sin(b), 0.7, width, c, NEON);
    }
}

export "poisson-disk" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let r = clamp(number_control("spacing", 9), 5, 16);
    let spaced = toggle("spaced");
    let show_grid = toggle("grid");
    let round = floor(time / ROUND) as i64;
    if round != built_round || r != built_r {
        built_round = round;
        built_r = r;
        build(round, r);
    }
    let t = time - round * ROUND;
    let shown = clamp(floor(count * t / GROW) as i64, 0, count);
    let season = round % 4;

    let yaw = if hover { (px / 80 - 1) * 0.35 } else { -0.20 + 0.10 * sin(time * 0.3) };
    let lift = if hover { 0.62 + 0.5 * py / 100 } else { 0.80 };
    scene3(time, yaw, lift, 0.83, SKY_TOP[season], SKY_LOW[season], 80, 47, 1, 330);
    clearing(season, time);

    if show_grid {
        // The cells a check looks at. Each can hold one tree at most.
        for i in gw + 1 { rod3(min(i * cell, W), 0, 0.35, min(i * cell, W), FH, 0.35, 0.16, "#fff6c8", NEON); }
        for j in gh + 1 { rod3(0, min(j * cell, FH), 0.35, W, min(j * cell, FH), 0.35, 0.16, "#fff6c8", NEON); }
        if shown > 0 && shown < count && spaced {
            let cx = floor(spaced_x[shown - 1] / cell);
            let cy = floor(spaced_y[shown - 1] / cell);
            for j in 25 {
                let gx = cx + j % 5 - 2;
                let gy = cy + j / 5 - 2;
                if gx < 0 || gy < 0 || gx >= gw || gy >= gh { continue; }
                shape3(BLOCK, (gx + 0.5) * cell, (gy + 0.5) * cell, 0.3, cell * 0.9, cell * 0.9, 0.3, "#ffe07a", NEON);
            }
        }
    }

    for i in shown {
        let x = if spaced { spaced_x[i] } else { random_x[i] };
        let y = if spaced { spaced_y[i] } else { random_y[i] };
        let age = t - (i + 1) * GROW / count;
        // Each tree claims a disc half the spacing wide. Discs that overlap turn red.
        let clash = !spaced && crowded[i];
        shape3(DRUM, x, y, 0.12 + 0.002 * (i % 40), r * 0.98, r * 0.98, 0.3, if clash { "#ef4b45" } else { PATCH[season] }, if clash { 0.0 } else { GRAIN });
        grow_tree(i, x, y, r, clamp(age / 0.4, 0.0, 1.0), season, time);
    }

    // The newest tree and where it came from. The two rings around its parent hold the spots
    // that were tried. Red ones were too close to another tree.
    if spaced && shown > 0 && shown < count {
        let i = shown - 1;
        let from = from_of[i];
        if from >= 0 {
            mark(spaced_x[from], spaced_y[from], r, 0.22, WHITE);
            mark(spaced_x[from], spaced_y[from], r * 2, 0.22, WHITE);
            for k in max(fail_end[i - 1], fail_end[i] - 40)..fail_end[i] {
                if fail_x[k] < 0 || fail_y[k] < 0 || fail_x[k] > W || fail_y[k] > FH { continue; }
                rod3(fail_x[k], fail_y[k], 0, fail_x[k], fail_y[k], 5, 0.16, RED, NEON);
                shape3(BALL, fail_x[k], fail_y[k], 5.4, 1.3, 1.3, 1.3, RED, NEON);
            }
            rod3(spaced_x[i], spaced_y[i], 0, spaced_x[i], spaced_y[i], 34, 0.4, SUN, NEON);
            shape3(BALL, spaced_x[i], spaced_y[i], 34, 2.4, 2.4, 2.4, SUN, NEON);
        }
    }
    finish3();

    // The closest two trees anywhere in the forest.
    opacity(0.80);
    round_rect(4, 4, 55, 20, 2.0, "#141a26");
    opacity(1);
    label(if spaced { "MINIMUM DISTANCE" } else { "PURE RANDOM" }, 8, 7, if spaced { "#9df0b4" } else { "#ff9a8f" }, 3.6);
    label("closest pair", 8, 15.4, "#b7c0d6", 3.6);
    label_number(if spaced { spaced_closest } else { random_closest }, 1, 55, 12.2, WHITE, 7.4, 2.0);
}
