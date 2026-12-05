namespace poisson_disk_lesson;
import stage;
import std;
import math;

// Trees that never crowd each other. Bridson's method grows a set of points that are all
// at least `r` apart. It keeps a list of "active" points and tries spots in a ring around them.

let MAXP = 700;
let TRIES = 30;       // spots to try around an active point before giving up on it
let ROUND = 10.0;
let FH = 92.0;        // the forest fills the stage above the caption bar
let GROW = 4.0;       // seconds to plant the whole forest

// The planted trees, in the order they were accepted.
var spaced_x: f64[700] = [0.0; 700];
var spaced_y: f64[700] = [0.0; 700];
var from_of: i64[700] = [0; 700];    // which earlier tree this one was found next to
var random_x: f64[700] = [0.0; 700];
var random_y: f64[700] = [0.0; 700];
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
}

let CANOPY = ["#2c7a4b", "#276d43", "#348a54"];

// A round canopy built from a main blob and three lobes, so each tree has its own outline.
let LOBE_X = [0.5, -0.45, 0.05, -0.5, 0.45, -0.05];
let LOBE_Y = [0.15, 0.2, -0.5, 0.2, -0.15, 0.5];

fn draw_tree(x: f64, y: f64, radius: f64, shade: i64) {
    opacity(0.3);
    ell(x + radius * 0.25, y + radius * 0.3, radius, radius * 0.95, "#1b4a30");
    opacity(1.0);
    let o = (shade % 2) * 3;
    for k in 3 {
        ell(x + LOBE_X[o + k] * radius, y + LOBE_Y[o + k] * radius, radius * 0.62, radius * 0.62, CANOPY[shade]);
    }
    ell(x, y, radius * 0.82, radius * 0.82, CANOPY[shade]);
    ell(x - radius * 0.22, y - radius * 0.28, radius * 0.5, radius * 0.45, "#4fa968");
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

    rect(0, 0, W, FH, "#a9db8c");
    if show_grid {
        opacity(0.5);
        for i in gw { line(i * cell, 0, i * cell, FH, "#7fb860"); }
        for j in gh + 1 { line(0, j * cell, W, j * cell, "#7fb860"); }
        opacity(1.0);
    }

    // Draw back to front so lower trees overlap the ones behind them.
    let radius = r * 0.5;
    for i in shown {
        let x = if spaced { spaced_x[i] } else { random_x[i] };
        let y = if spaced { spaced_y[i] } else { random_y[i] };
        draw_tree(x, y, radius, (i * 7) % 3);
    }

    // The latest tree and where it came from: the ring around its parent is where it was tried.
    if spaced && shown > 0 && shown < count {
        let i = shown - 1;
        let from = from_of[i];
        if from >= 0 {
            ring(spaced_x[from], spaced_y[from], r, "#ffffff", 1.5, 1.5);
            ring(spaced_x[from], spaced_y[from], r * 2, "#ffffff", 1.5, 1.5);
            line(spaced_x[from], spaced_y[from], spaced_x[i], spaced_y[i], "#ffd447");
            ell(spaced_x[i], spaced_y[i], 1.2, 1.2, "#ffd447");
        }
    }

    // The closest two trees anywhere in the forest.
    rect(0, FH, W, 8, "#0c1a12");
    label(if spaced { "min distance kept" } else { "pure random" }, 4, 94, "#e8f4e8", 4.0);
    label("closest pair", 124, 94, "#8fb89a", 4.0, 2.0);
    label_number(if spaced { spaced_closest } else { random_closest }, 1, 157, 94, "#ffffff", 4.0, 2.0);
}
