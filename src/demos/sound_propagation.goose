namespace sound_propagation_lesson;
import stage;
import kit;
import std;
import math;

// A footstep is not a circle. It is a loudness that spreads out cell by cell through the level,
// losing a little at every step, and it only goes where a body could walk: through a door,
// round a corner, never through a wall. A guard hears a step when the noise gets to its cell
// with something left. Loudness starts from the surface and from how you move.

let LOOP = 28.0;
let CELL = 5.0;          // the level is a grid of 32 by 20 cells
let COLS = 32;
let ROWS = 20;
let BASE = 26.0;         // how many cells a full-strength step reaches
let BODY = 2.6;

let IDLE = 0;
let GO = 1;
let LOOK = 2;
let BACK = 3;

// How loud each surface is.
let CARPET = 0.35;
let STONE = 0.7;
let METAL = 1.0;

struct Guard {
    x: f64 = 0, y: f64 = 0, hx: f64 = 0, hy: f64 = 0, face: f64 = 0,
    state: i64 = 0, tx: f64 = 0, ty: f64 = 0, wait: f64 = 0, alarm: f64 = 0, goal: i64 = -1,
}

// One footstep, kept while its ripple plays: where, how long ago, and how far it reaches.
struct Step { born: f64 = -99, reach: f64 = 0, cell: i64 = 0 }

struct World {
    px: f64 = 14, py: f64 = 28, speed: f64 = 0, stride: f64 = 0,
    guards: Guard[2] = [Guard {}; 2],
    steps: Step[4] = [Step {}; 4],
    head: i64 = 0,
}
var w = World {};
var wall: bool[640] = [false;640];
var heard: f64[2560] = [9999.0;2560];     // per footstep: how far each cell is from it
var nav: i64[1280] = [9999;1280];         // per guard: how far each cell is from its goal
var queue: i64[4096] = [0;4096];
var ready = false;

// ---- the level ----

fn is_wall(c: i64, r: i64) -> bool {
    if c == 0 || c == COLS - 1 || r == 0 || r == ROWS - 1 { return true; }
    if c == 10 && !(r >= 13 && r <= 15) { return true; }
    if c == 21 && !(r >= 4 && r <= 6) { return true; }
    return false;
}

fn surface_at(c: i64) -> f64 {
    if c <= 10 { return CARPET; }
    if c <= 21 { return STONE; }
    return METAL;
}

fn setup() {
    for i in 640 { wall[i] = is_wall(i % COLS, i / COLS); }
    w.guards[0] = Guard { x: 62, y: 30, hx: 62, hy: 30, face: 3.14 };
    w.guards[1] = Guard { x: 134, y: 76, hx: 134, hy: 76, face: 3.14 };
    ready = true;
}

fn cell_of(x: f64, y: f64) -> i64 {
    let cx = clamp(floor(x / CELL), 0.0, COLS - 1.0) as i64;
    let cy = clamp(floor(y / CELL), 0.0, ROWS - 1.0) as i64;
    return cy * COLS + cx;
}

// A step can go from a cell to a neighbour if the neighbour is open, and for a diagonal, if
// both cells it cuts between are open too.
fn can_go(c: i64, dx: i64, dy: i64) -> bool {
    let cx = c % COLS;
    let cy = c / COLS;
    let nx = cx + dx;
    let ny = cy + dy;
    if nx < 0 || nx >= COLS || ny < 0 || ny >= ROWS { return false; }
    if wall[ny * COLS + nx] { return false; }
    if dx != 0 && dy != 0 {
        if wall[cy * COLS + nx] || wall[ny * COLS + cx] { return false; }
    }
    return true;
}

fn offset(n: i64) -> i64, i64 {
    if n == 0 { return 1, 0; }
    if n == 1 { return -1, 0; }
    if n == 2 { return 0, 1; }
    if n == 3 { return 0, -1; }
    if n == 4 { return 1, 1; }
    if n == 5 { return -1, 1; }
    if n == 6 { return 1, -1; }
    return -1, -1;
}

// Spread the noise: a flood fill from the footstep. A neighbour is reached for the cost of one
// step (a bit more on a diagonal), and we stop once nothing is left of the noise.
fn spread(slot: i64, origin: i64, reach: f64, through_walls: bool) {
    let base = slot * 640;
    for i in 640 { heard[base + i] = 9999.0; }
    if through_walls {
        // Straight-line hearing: only the distance counts, whatever is in between.
        for i in 640 {
            let dx: f64 = (i % COLS) - (origin % COLS);
            let dy: f64 = (i / COLS) - (origin / COLS);
            let d = hypot(dx, dy);
            if d < reach { heard[base + i] = d; }
        }
        return;
    }
    heard[base + origin] = 0.0;
    queue[0] = origin;
    var head = 0;
    var tail = 1;
    while head < tail {
        let c = queue[head % 4096];
        head += 1;
        for n in 8 {
            let dx, dy = offset(n);
            if can_go(c, dx, dy) {
                let k = (c / COLS + dy) * COLS + (c % COLS + dx);
                let cost = if dx != 0 && dy != 0 { 1.414 } else { 1.0 };
                let d = heard[base + c] + cost;
                if d < heard[base + k] && d < reach {
                    heard[base + k] = d;
                    queue[tail % 4096] = k;
                    tail += 1;
                }
            }
        }
    }
}

// ---- who walks where ----

// How loud one footstep is, in cells: the surface under you times how you move.
fn loudness(c: i64, mode: f64) -> f64 {
    return BASE * surface_at(c % COLS) * mode;
}

// A plain breadth-first fill from a guard's goal, so it can walk downhill to the noise.
fn fill_nav(g: i64, goal: i64) {
    let base = g * 640;
    for i in 640 { nav[base + i] = 9999; }
    nav[base + goal] = 0;
    queue[0] = goal;
    var head = 0;
    var tail = 1;
    while head < tail {
        let c = queue[head];
        head += 1;
        for n in 4 {
            let dx, dy = offset(n);
            if can_go(c, dx, dy) {
                let k = (c / COLS + dy) * COLS + (c % COLS + dx);
                if nav[base + k] == 9999 {
                    nav[base + k] = nav[base + c] + 1;
                    queue[tail] = k;
                    tail += 1;
                }
            }
        }
    }
    w.guards[g].goal = goal;
}

fn walk_toward(g: i64, tx: f64, ty: f64, speed: f64) -> bool {
    let goal = cell_of(tx, ty);
    if w.guards[g].goal != goal { fill_nav(g, goal); }
    let here = cell_of(w.guards[g].x, w.guards[g].y);
    if here == goal && hypot(tx - w.guards[g].x, ty - w.guards[g].y) < 2.0 { return true; }
    var best = here;
    for n in 8 {
        let dx, dy = offset(n);
        if can_go(here, dx, dy) {
            let k = (here / COLS + dy) * COLS + (here % COLS + dx);
            if nav[g * 640 + k] < nav[g * 640 + best] { best = k; }
        }
    }
    var gx = (best % COLS) * CELL + CELL / 2;
    var gy = (best / COLS) * CELL + CELL / 2;
    if here == goal { gx = tx; gy = ty; }
    let a = atan2(gy - w.guards[g].y, gx - w.guards[g].x);
    w.guards[g].x += cos(a) * speed * STEP;
    w.guards[g].y += sin(a) * speed * STEP;
    w.guards[g].face = a;
    return false;
}

fn turn_to(from: f64, to: f64, rate: f64) -> f64 {
    var d = to - from;
    while d > PI { d -= 2 * PI; }
    while d < -PI { d += 2 * PI; }
    return from + clamp(d, -rate, rate);
}

fn step_guard(g: i64) {
    var gd = w.guards[g];
    if gd.alarm > 0 { gd.alarm -= STEP; }
    w.guards[g].alarm = gd.alarm;
    if gd.state == GO {
        if walk_toward(g, gd.tx, gd.ty, 26) {
            w.guards[g].state = LOOK;
            w.guards[g].wait = 2.0;
        }
    } else if gd.state == LOOK {
        w.guards[g].wait = gd.wait - STEP;
        w.guards[g].face = gd.face + 2.2 * STEP;
        if gd.wait <= 0 { w.guards[g].state = BACK; }
    } else if gd.state == BACK {
        if walk_toward(g, gd.hx, gd.hy, 20) {
            w.guards[g].state = IDLE;
            w.guards[g].face = 3.14;
        }
    }
}

// Nobody playing: creep along the carpet next to the guard's wall, run for the door, tiptoe
// through the stone room, then run across the metal floor.
fn route(t: f64) -> f64, f64, f64 {
    let wx = [14.0, 44.0, 44.0, 44.0, 70.0, 70.0, 96.0, 100.0, 100.0, 124.0, 150.0, 120.0, 100.0, 70.0, 44.0, 14.0, 14.0];
    let wy = [28.0, 28.0, 56.0, 72.0, 72.0, 72.0, 72.0, 40.0, 28.0, 28.0, 28.0, 28.0, 50.0, 72.0, 72.0, 72.0, 28.0];
    let wt = [0.0, 2.0, 4.5, 5.5, 7.0, 10.5, 12.0, 13.5, 14.5, 16.0, 18.0, 20.0, 22.0, 24.0, 25.5, 27.0, 28.0];
    // How the player moves in each stretch: 1 run, 0.6 walk, 0.25 creep.
    let wm = [1.0, 0.25, 0.25, 1.0, 0.6, 0.25, 0.25, 0.25, 0.6, 1.0, 1.0, 0.6, 0.6, 0.6, 0.6, 0.25, 0.25];
    for i in 16 {
        if t >= wt[i] && t < wt[i + 1] {
            let u = (t - wt[i]) / (wt[i + 1] - wt[i]);
            return wx[i] + (wx[i + 1] - wx[i]) * u, wy[i] + (wy[i + 1] - wy[i]) * u, wm[i];
        }
    }
    return 14.0, 28.0, 0.25;
}

var mode = 0.6;      // 1 running, 0.6 walking, 0.25 creeping, 0 still

fn replay() -> Input {
    let t = sim_time();
    let tx, ty, m = route(t);
    mode = m;
    let dx = tx - w.px;
    let dy = ty - w.py;
    let d = max(hypot(dx, dy), 0.001);
    let go = clamp(d / 2.0, 0.0, 1.0);
    return Input { x: dx / d * go, y: dy / d * go, jump: m > 0.9, action: m < 0.3 };
}

fn push_out(x: f64, y: f64) -> f64, f64 {
    var rx = x;
    var ry = y;
    for k in 3 {
        let c0 = clamp(floor(rx / CELL), 1.0, 30.0) as i64;
        let r0 = clamp(floor(ry / CELL), 1.0, 18.0) as i64;
        for dr in 3 {
            for dc in 3 {
                let c = c0 + dc - 1;
                let r = r0 + dr - 1;
                if wall[r * COLS + c] {
                    let bx = clamp(rx, c * CELL, c * CELL + CELL);
                    let by = clamp(ry, r * CELL, r * CELL + CELL);
                    let d = hypot(rx - bx, ry - by);
                    if d < BODY && d > 0.0001 {
                        rx = bx + (rx - bx) / d * BODY;
                        ry = by + (ry - by) / d * BODY;
                    }
                }
            }
        }
    }
    return rx, ry;
}

fn step(ctrl: Pad, by_path: bool) {
    let len = max(1.0, hypot(ctrl.x, ctrl.y));
    var top = 30.0;
    var m = 0.6;
    if ctrl.action { top = 15.0; m = 0.25; } else if ctrl.jump { top = 46.0; m = 1.0; }
    let vx = ctrl.x / len * top * min(1.0, len);
    let vy = ctrl.y / len * top * min(1.0, len);
    let nx, ny = push_out(w.px + vx * STEP, w.py + vy * STEP);
    w.px = nx;
    w.py = ny;
    w.speed = hypot(vx, vy);
    mode = m;

    // One footstep every stride. It floods outward and any guard it reaches goes to look.
    w.stride += w.speed * STEP;
    if w.speed > 1.0 && w.stride > 9.0 {
        w.stride = 0;
        let here = cell_of(w.px, w.py);
        let reach = loudness(here, m);
        let slot = w.head;
        w.head = (w.head + 1) % 4;
        w.steps[slot] = Step { sim_time(), reach, here };
        spread(slot, here, reach, !by_path);
        for g in 2 {
            let d = heard[slot * 640 + cell_of(w.guards[g].x, w.guards[g].y)];
            if d < reach && w.guards[g].state != GO {
                w.guards[g].state = GO;
                w.guards[g].tx = w.px;
                w.guards[g].ty = w.py;
                w.guards[g].alarm = 1.2;
            }
        }
    }
    for g in 2 { step_guard(g); }
}

// ---- drawing ----

fn floor_art() {
    rect(0, 0, W, H, "#10121f");
    rect(CELL, CELL, 10 * CELL, 18 * CELL, "#3a2234");       // carpet
    rect(11 * CELL, CELL, 11 * CELL, 18 * CELL, "#2b3048");   // stone
    rect(22 * CELL, CELL, 9 * CELL, 18 * CELL, "#223540");    // metal
    // Carpet pattern, stone joints and grating, so the surfaces can be told apart.
    for i in 10 { line(CELL + i * 5, CELL, CELL + i * 5, 95, "rgba(255,120,150,0.07)"); }
    for i in 9 { line(55 + i * 10, CELL, 55 + i * 10, 95, "rgba(255,255,255,0.07)"); }
    for j in 9 { line(55, CELL + j * 10, 105, CELL + j * 10, "rgba(255,255,255,0.07)"); }
    for i in 18 { line(110, CELL + i * 5, 155, CELL + i * 5, "rgba(120,220,255,0.10)"); }
    for i in 9 { line(110 + i * 5, CELL, 110 + i * 5, 95, "rgba(120,220,255,0.10)"); }
}

fn walls_art() {
    for i in 640 {
        if wall[i] {
            let x = (i % COLS) * CELL;
            let y = (i / COLS) * CELL;
            rect(x, y, CELL, CELL, "#3a4268");
            rect(x, y, CELL, 1.2, "#566096");
        }
    }
}

fn guard_art(g: i64) {
    let gd = w.guards[g];
    ell(gd.x, gd.y + 0.6, 3.2, 3.2, "#d8556a");
    line(gd.x, gd.y, gd.x + cos(gd.face) * 6, gd.y + sin(gd.face) * 6, "#ffd0d8");
    if gd.alarm > 0 { label("?", gd.x, gd.y - 12, "#ffd447", 8, 1); }
}

export "sound-propagation" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !ready { setup(); }
    let by_path = toggle("paths");
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        setup();
    }
    for i in steps { step(tick(replay()), by_path); }

    floor_art();
    walls_art();

    // The ripples: every cell the noise reached, brightest at the front of the wave.
    for s in 4 {
        let age = sim_time() - w.steps[s].born;
        let reach = w.steps[s].reach;
        if age >= 0 && age < 1.2 {
            let front = age * 16.0;
            for i in 640 {
                let d = heard[s * 640 + i];
                if d < reach && d <= front {
                    let edge = clamp(1.0 - (front - d) / 3.0, 0.0, 1.0);
                    let a = (0.18 + 0.6 * edge) * (1.0 - 0.75 * d / reach) * (1.0 - age / 1.2);
                    if a > 0.01 {
                        opacity(a);
                        rect((i % COLS) * CELL, (i / COLS) * CELL, CELL, CELL, "#7be4ff");
                    }
                }
            }
            opacity(1);
        }
    }

    guard_art(0);
    guard_art(1);

    // The player.
    ell(w.px, w.py + 0.6, BODY, BODY, "#79d6c0");
    ell(w.px, w.py - 1.2, 1.0, 1.0, "#d8fff4");

    label("carpet", 28, 90, "#9a7a90", 4, 1);
    label("stone", 80, 90, "#8d93b8", 4, 1);
    label("metal", 132, 90, "#7fa7bd", 4, 1);
    label(if by_path { "noise follows the floor" } else { "noise goes straight through walls" }, 80, 0.6, "#f3f4ff", 4.2, 1);
}
