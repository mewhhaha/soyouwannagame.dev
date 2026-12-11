namespace pheromone_trails_lesson;
import stage;
import std;
import math;

// No ant knows the way. Ants wander. An ant that finds food walks home along the cells it came
// by, laying scent as it goes: more for a short trip than a long one, and strongest near the food.
// An ant looking for food walks toward stronger scent. Scent evaporates, so a trail nobody walks
// fades. On a short route ants come and go sooner, so it is topped up more often than the long
// one, and in time the colony settles on it.

let GW = 80;
let GH = 50;
let CELLS = 4000;
let CELL = 2.0;              // stage units per scent cell
let ANTS = 150;
let CRUMBS = 240;            // cells an ant remembers on its way out
let LOOP = 50.0;
let RATE = 100.0;            // simulation steps per second
let SPEED = 0.32;            // distance an ant moves per step
let SENSE = 4.5;             // how far ahead an ant smells
let MAX_SCENT = 8.0;

let NEST_X = 16.0;
let NEST_Y = 14.0;
let FOOD_X = 144.0;
let FOOD_Y = 14.0;

var solid: u8[4000] = [0; 4000];
var scent: f64[4000] = [0.0; 4000];  // "food this way", laid by ants walking home with food
var ax: f64[150] = [0.0; 150];
var ay: f64[150] = [0.0; 150];
var aa: f64[150] = [0.0; 150];       // heading, in radians
var mode: u8[150] = [0; 150];        // 0 searching, 1 carrying food home, 2 giving up and going home
var crumbs: i32[36000] = [0; 36000]; // the cells each ant passed, in order
var count: i64[150] = [0; 150];      // how many are remembered
var trip: i64[150] = [0; 150];       // how many there were when the food was found
var last_cell: i64[150] = [0; 150];
var table_sin: f64[256] = [0.0; 256];
var table_cos: f64[256] = [0.0; 256];

var seed = 1;
var ticks = 0;
var last_time = -1.0;
var delivered = 0;
var short_share = 0.5;               // recent share of homeward trips through the short door

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

// Angles go through a table of 256 steps, so the ants do not call sin and cos thousands of times.
fn slot_of(a: f64) -> i64 { (((a * 40.7436654) as i64) % 256 + 256) % 256 }
fn ang_sin(a: f64) -> f64 { table_sin[slot_of(a)] }
fn ang_cos(a: f64) -> f64 { table_cos[slot_of(a)] }

fn cell_at(x: f64, y: f64) -> i64 {
    let cx = floor(x / CELL) as i64;
    let cy = floor(y / CELL) as i64;
    if cx < 0 || cy < 0 || cx >= GW || cy >= GH { return -1; }
    return cy * GW + cx;
}

fn is_solid(x: f64, y: f64) -> bool {
    let c = cell_at(x, y);
    return c < 0 || solid[c] == 1;
}

// ---- the map: a wall with two doors, the top one on the short way ----

fn build_map() {
    for i in CELLS { solid[i] = 0; }
    for x in GW { solid[x] = 1; solid[(GH - 1) * GW + x] = 1; }
    for y in GH { solid[y * GW] = 1; solid[y * GW + GW - 1] = 1; }
    for y in GH {
        let door_top = y >= 4 && y <= 10;
        let door_bottom = y >= 42 && y <= 47;
        if !door_top && !door_bottom { solid[y * GW + 39] = 1; solid[y * GW + 40] = 1; }
    }
}

fn restart() {
    for i in 256 { table_sin[i] = sin(i / 40.7436654); table_cos[i] = cos(i / 40.7436654); }
    build_map();
    seed = 5;
    for i in CELLS { scent[i] = 0.0; }
    for i in ANTS {
        ax[i] = NEST_X + (rnd() - 0.5) * 6.0;
        ay[i] = NEST_Y + (rnd() - 0.5) * 6.0;
        aa[i] = rnd() * 6.2832;
        mode[i] = 0;
        count[i] = 0;
        last_cell[i] = -1;
    }
    ticks = 0;
    delivered = 0;
    short_share = 0.5;
}

// ---- one ant ----

// How strong the scent is a little way ahead of the ant. Walls count as nothing.
fn smell(x: f64, y: f64, a: f64) -> f64 {
    let c = cell_at(x + ang_cos(a) * SENSE, y + ang_sin(a) * SENSE);
    if c < 0 || solid[c] == 1 { return -1.0; }
    return scent[c];
}

// Turn toward a point, by at most a little each step.
fn steer_to(i: i64, tx: f64, ty: f64) {
    let dx = tx - ax[i];
    let dy = ty - ay[i];
    let len = max(0.001, hypot(dx, dy));
    let cross = ang_cos(aa[i]) * dy - ang_sin(aa[i]) * dx;
    let along = ang_cos(aa[i]) * dx + ang_sin(aa[i]) * dy;
    if along < 0.0 {
        aa[i] = aa[i] + (if cross >= 0.0 { 0.5 } else { -0.5 });
    } else {
        aa[i] = aa[i] + clamp(cross / len * 0.8, -0.5, 0.5);
    }
}

fn step_ant(i: i64) {
    let x = ax[i];
    let y = ay[i];
    var a = aa[i];
    if mode[i] == 0 {
        // Searching: walk toward stronger scent if there is any, otherwise wander.
        let l = smell(x, y, a - 0.6);
        let m = smell(x, y, a);
        let r = smell(x, y, a + 0.6);
        if max(l, max(m, r)) > 0.04 {
            if m >= l && m >= r { a = a + (rnd() - 0.5) * 0.2; }
            else if l > r { a = a - 0.3 + (rnd() - 0.5) * 0.2; }
            else { a = a + 0.3 + (rnd() - 0.5) * 0.2; }
        } else {
            a = a + (rnd() - 0.5) * 0.45;
        }
        aa[i] = a;
        // Remember each new cell on the way out.
        let c = cell_at(x, y);
        if c >= 0 && c != last_cell[i] {
            last_cell[i] = c;
            if count[i] < CRUMBS { crumbs[i * CRUMBS + count[i]] = c as i32; count[i] = count[i] + 1; }
            else { mode[i] = 2; }       // lost: give up and go home
        }
    } else {
        // Going home: step back along the cells it came by, one after another.
        var k = count[i] - 1;
        if k >= 0 {
            let c = crumbs[i * CRUMBS + k] as i64;
            let tx = (c % GW) * CELL + CELL / 2;
            let ty = (c / GW) * CELL + CELL / 2;
            if hypot(tx - x, ty - y) < 1.6 { count[i] = k; k = k - 1; }
            if k >= 0 {
                let c2 = crumbs[i * CRUMBS + k] as i64;
                steer_to(i, (c2 % GW) * CELL + CELL / 2, (c2 / GW) * CELL + CELL / 2);
            }
        }
        // Lay scent: more for a short trip, and more near the food than near the nest.
        if mode[i] == 1 {
            let here = cell_at(x, y);
            if here >= 0 {
                let quality = clamp(70.0 / max(1.0, trip[i] * 1.0), 0.3, 2.0);
                let near_food = 0.4 + 0.6 * (count[i] * 1.0) / max(1.0, trip[i] * 1.0);
                scent[here] = min(MAX_SCENT, scent[here] + 0.5 * quality * near_food);
            }
        }
    }
    // Move, or turn away from a wall.
    let nx = x + ang_cos(aa[i]) * SPEED;
    let ny = y + ang_sin(aa[i]) * SPEED;
    if is_solid(nx, ny) {
        aa[i] = aa[i] + 1.2 + rnd() * 1.8;
    } else {
        // Count each trip home through the wall, to see which door the colony prefers.
        if mode[i] == 1 && x >= 80.0 && nx < 80.0 {
            short_share = short_share * 0.96 + (if ny < 50.0 { 0.04 } else { 0.0 });
        }
        ax[i] = nx;
        ay[i] = ny;
    }
    // Reaching the food or the nest.
    if mode[i] == 0 && hypot(ax[i] - FOOD_X, ay[i] - FOOD_Y) < 5.5 {
        mode[i] = 1; trip[i] = count[i];
    } else if mode[i] != 0 && (count[i] <= 0 || hypot(ax[i] - NEST_X, ay[i] - NEST_Y) < 4.0) {
        if mode[i] == 1 { delivered = delivered + 1; }
        mode[i] = 0; count[i] = 0; last_cell[i] = -1;
        aa[i] = aa[i] + 3.1416;
    }
}

fn sim_tick(evap: f64) {
    for i in ANTS { step_ant(i); }
    // Evaporation: every cell keeps a little less of its scent each step.
    let keep = 1.0 - evap;
    for c in CELLS { scent[c] = scent[c] * keep; }
    ticks = ticks + 1;
}

// ---- drawing ----

fn draw_scent() {
    for c in CELLS {
        let f = scent[c];
        if f > 0.05 { opacity(min(1.0, f * 0.3)); rect((c % GW) * CELL, (c / GW) * CELL, CELL, CELL, "#ffc24a"); }
    }
    opacity(1.0);
}

export "pheromone-trails" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let t = time % LOOP;
    if last_time < 0.0 || t < last_time || t - last_time > 0.5 { restart(); }
    last_time = t;
    let evap = number_control("evap", 4.0) * 0.0005;
    let target = floor(t * RATE) as i64;
    while ticks < target { sim_tick(evap); }

    // The pointer wipes the scent under it.
    if hover {
        for dy in -3..4 { for dx in -3..4 {
            let c = cell_at(px + dx * CELL, py + dy * CELL);
            if c >= 0 && solid[c] == 0 { scent[c] = 0.0; }
        } }
    }

    draw_image("bg/burrow.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.54)");
    for c in CELLS { if solid[c] == 0 && ((c % GW) + (c / GW)) % 2 == 0 { rect((c % GW) * CELL, (c / GW) * CELL, CELL, CELL, "#211d19"); } }
    if toggle("scent") { draw_scent(); }
    // Walls.
    for c in CELLS { if solid[c] == 1 { rect((c % GW) * CELL, (c / GW) * CELL, CELL, CELL, "#4a4540"); } }
    // The nest: a mound with a hole in it.
    ell(NEST_X, NEST_Y, 7.0, 7.0, "#5a3f2c"); ell(NEST_X, NEST_Y, 5.0, 5.0, "#7a5638"); ell(NEST_X, NEST_Y, 2.4, 2.4, "#120e0b");
    // A heap of crumbs.
    for k in 14 {
        let a = k * 2.4;
        let d = 1.0 + (k % 4) * 1.1;
        ell(FOOD_X + cos(a) * d, FOOD_Y + sin(a) * d, 1.5, 1.5, if k % 2 == 0 { "#7be0a4" } else { "#4cc084" });
    }
    for i in ANTS {
        ell(ax[i], ay[i], 0.95, 0.75, "#e9e2d8");
        if mode[i] == 1 { ell(ax[i] + ang_cos(aa[i]) * 1.4, ay[i] + ang_sin(aa[i]) * 1.4, 0.9, 0.9, "#7be0a4"); }
    }

    // Numbers.
    rect(0, 0, W, 9.0, "rgba(10,8,6,0.65)");
    label("FOOD HOME", 3, 2, "#8fa3bd", 3.6);
    label_number(delivered, 0, 40, 1.5, "#7be0a4", 5.0);
    label("SHORT ROUTE", 80, 2, "#8fa3bd", 3.6);
    rect(110, 2.2, 28, 3.4, "#3b342d");
    rect(110, 2.2, 28.0 * short_share, 3.4, "#ffc24a");
    label_number(short_share * 100.0, 0, 157, 1.8, "#ffc24a", 4.0, 2);
}
