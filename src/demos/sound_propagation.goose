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
    phase: f64 = 0, state: i64 = 0, tx: f64 = 0, ty: f64 = 0, wait: f64 = 0, alarm: f64 = 0, goal: i64 = -1,
}

// One footstep, kept while its ripple plays: where, how long ago, and how far it reaches.
struct Step { born: f64 = -99, reach: f64 = 0, cell: i64 = 0 }

struct World {
    face: f64 = 0, px: f64 = 14, py: f64 = 28, speed: f64 = 0, stride: f64 = 0,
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


fn replay() -> Input {
    let t = sim_time();
    let tx, ty, m = route(t);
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
    if w.speed>1 { w.face=atan2(vy,vx); }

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
    for g in 2 {
        let x=w.guards[g].x;
        let y=w.guards[g].y;
        step_guard(g);
        w.guards[g].phase+=hypot(w.guards[g].x-x,w.guards[g].y-y)*0.58;
    }
}

// ---- drawing ----

let PITCH = 1.0;     // how far the camera looks down

// A cell is drawn longer on the ground than it is wide, so that it comes out square on the
// tilted screen. Every position from the simulation goes through here.
fn down(y: f64) -> f64 { return y / sin(PITCH); }

fn house(t: f64) {
    scene3(t, 0, PITCH, 1, "#3a2a78", "#8a5ad0", 80, down(50), 0, 100000);
    let deep = down(CELL);
    // Carpet, stone, metal.
    shape3(BLOCK, 27.5, down(50), -0.6, 50, down(95), 1.2, "#ff7fa8");
    shape3(BLOCK, 27.5, down(50), 0, 41, down(80), 0.3, "#ffa8c4");
    for i in 24 { shape3(DRUM, 12 + (i % 4) * 10.4 + (i / 4 % 2) * 4, down(16 + (i / 4) * 13.6), 0.2, 4.6, 4.6, 0.3, if i % 2 == 0 { "#ffd6e4" } else { "#ff6f9c" }); }
    for i in 5 {
        for j in 9 { shape3(ROUND, 60 + i * 10, down(10 + j * 10), -0.6, 9.7, down(9.7), 1.4, ["#a9b4ec", "#98a4e2", "#b8c2f4"][(i * 2 + j) % 3]); }
    }
    for i in 5 {
        for j in 9 {
            shape3(BLOCK, 115 + i * 10, down(10 + j * 10), -0.6, 9.8, down(9.8), 1.2, if (i + j) % 2 == 0 { "#5fd0d8" } else { "#4fbec8" }, METAL);
            shape3(HEX, 111.4 + i * 10, down(6.6 + j * 10), 0.1, 1.2, 1.2, 0.4, "#e8fbff", METAL);
        }
    }
    // Walls, with a cream top.
    for i in 640 {
        if !wall[i] { continue; }
        let x = (i % COLS + 0.5) * CELL;
        let y = down((i / COLS + 0.5) * CELL);
        shape3(CUBE, x, y, 3, CELL, deep, 6, "#8a68e8");
        shape3(CUBE, x, y, 6.3, CELL, deep, 0.8, "#fff0d8");
    }
    // Things on top of the walls: plants and lamps.
    for i in 7 {
        let x = [2.5, 2.5, 157.5, 157.5, 52.5, 107.5, 107.5][i];
        let y = down([24.0, 62, 34, 78, 30, 60, 84][i]);
        if i % 2 == 0 {
            shape3(DRUM, x, y, 8, 3.6, 3.6, 3, "#ff8a4a");
            for k in 5 { shape3(BALL, x + 1.4 * cos(k * 1.257), y + 1.4 * sin(k * 1.257), 11, 2.6, 2.6, 3.4, "#4fd070"); }
        } else {
            shape3(DRUM, x, y, 8, 3, 3, 3, "#ffd23c", METAL);
            shape3(BALL, x, y, 11, 4, 4, 4, "#fff0a0", NEON);
        }
    }
}

// Every cell the noise has reached pops up as a tile, highest at the front of the wave.
fn ripples() {
    for s in 4 {
        let age = sim_time() - w.steps[s].born;
        let reach = w.steps[s].reach;
        if age < 0 || age > 1.2 { continue; }
        let front = age * 16.0;
        for i in 640 {
            let d = heard[s * 640 + i];
            if d >= reach || d > front { continue; }
            let edge = clamp(1.0 - (front - d) / 3.4, 0.0, 1.0);
            let left = (1 - 0.65 * d / reach) * (1 - age / 1.2);
            let up = (0.4 + 3.6 * edge) * left;
            if up < 0.12 { continue; }
            let over = if wall[i] { 6.6 } else { 0.0 };
            let size = 0.5 + 0.42 * min(1.0, up);
            shape3(CUBE, (i % COLS + 0.5) * CELL, down((i / COLS + 0.5) * CELL), over + up / 2 + 0.2, CELL * size, down(CELL) * size, up, if up > 2 { "#fff27a" } else if up > 1.1 { "#ffd23c" } else if up > 0.5 { "#ffb02e" } else { "#ff9a2e" });
        }
    }
}

// Lean a character back and turn it a little our way, so the camera sees its face and not just
// the top of its head.
fn stand(x: f64, y: f64, face: f64, size: f64) {
    push3(x, down(y), 0.3, 0, 0.45);
    push3(0, 0, 0, face + 0.5 * cos(face), 0, 0, size);
}
fn stood() { pop3(); pop3(); }

// A guard cat. Its ears turn and it stands tall when it has heard something.
fn cat(g: Guard, coat: const u8[:], t: f64) {
    let awake = g.state == GO || g.state == LOOK;
    let step = sin(g.phase);
    stand(g.x, g.y, g.face, 0.95);
    for k in 4 {
        let sx = if k < 2 { 2.6 } else { -2.6 };
        let sy = (k % 2) * 3.4 - 1.7;
        let swing = step * (if k == 0 || k == 3 { 1.4 } else { -1.4 }) * (if g.state == GO || g.state == BACK { 1.0 } else { 0.0 });
        rod3(sx, sy, 2.6, sx + swing, sy, 0.6, 1, "#fff4e4");
    }
    shape3(BALL, -0.4, 0, 4, 9, 6.4, 5.6, coat);
    shape3(BALL, 0.6, 0, 3, 6.4, 5, 4, "#fff4e4");
    for k in 4 { rod3(-4 - k * 0.8, 0, 4 + k * 1.3, -4.8 - k * 0.8, 1.2 * sin(t * 5 + k), 5.3 + k * 1.3, 0.8, coat); }
    push3(3.4, 0, if awake { 8.6 } else { 7.2 });
    shape3(BALL, 0, 0, 0, 7, 8, 6.6, coat);
    shape3(BALL, 2.6, 0, -1.2, 2.6, 4, 2.6, "#fff4e4");
    shape3(BALL, 3.8, 0, -0.6, 0.9, 1.3, 0.9, "#ff6f9c");
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(CONE, -0.4, s * 2.5, 3.6, 2.6, 2.8, 3.6, coat, 0, 0, s * -0.25);
        shape3(BALL, 2.9, s * 1.9, 0.8, 1.3, 1.9, if awake { 2.4 } else { 0.7 }, if awake { "#ffe84a" } else { "#4a3050" }, if awake { NEON } else { 0.0 });
        if awake { shape3(BALL, 3.5, s * 1.9, 0.8, 0.5, 0.6, 1.8, "#2a1430"); }
    }
    // The guard's cap.
    shape3(DRUM, -0.2, 0, 3.6, 5, 5, 1.8, "#3a4ac0");
    shape3(ROUND, 2.6, 0, 3, 3, 4, 0.7, "#2a3690");
    shape3(BALL, 2.3, 0, 3.8, 0.8, 1.3, 1.3, "#ffd23c", METAL);
    pop3();
    stood();
}

fn mouse(t: f64) {
    let run = sin(w.stride * PI / 4.5);
    let go = w.speed > 1;
    // It crouches when it creeps.
    let low = if go && w.speed < 20 { 0.78 } else { 1.0 };
    stand(w.px, w.py, w.face, 0.86);
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(BALL, 0.4 + (if go { run * s * 2.4 } else { 0.0 }), s * 1.8, 0.8, 3.4, 2, 1.7, "#ff9fb8");
    }
    shape3(BALL, -0.6, 0, 4 * low, 6.4, 6, 6.4 * low, "#eef0ff");
    shape3(DRUM, -0.4, 0, 4.4 * low, 6.5, 6.4, 1.2, "#3a2f5c");
    shape3(DRUM, -0.4, 0, 2.4 * low, 6.1, 6, 1, "#3a2f5c");
    for k in 4 { rod3(-3 - k, 0, 1.6 + k * 0.7, -4 - k, sin(t * 6 + k), 2.3 + k * 0.7, 0.45, "#ff9fb8"); }
    push3(1.6, 0, 8.6 * low);
    shape3(BALL, 0, 0, 0, 6.6, 6.6, 5.8, "#eef0ff");
    shape3(BALL, 2.8, 0, -0.7, 2.8, 3, 2.4, "#ffffff");
    shape3(BALL, 4.3, 0, -0.5, 1.1, 1.3, 1.1, "#ff5f8a");
    shape3(DRUM, 0.2, 0, 0.7, 6.8, 6.8, 1.9, "#3a2f5c");
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(BALL, -0.6, s * 3.4, 3.2, 1.8, 4.6, 4.6, "#eef0ff");
        shape3(BALL, 0, s * 3.5, 3.2, 1.6, 3, 3, "#ffb0c8");
        shape3(BALL, 3, s * 1.5, 0.8, 1, 1.4, 1.5, "#ffffff", NEON);
    }
    pop3();
    // The loot.
    shape3(BALL, -4, 0, 5.6 * low, 4.6, 4.6, 4.6, "#ffd23c");
    stood();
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

    let t = sim_time();
    house(t);
    ripples();
    cat(w.guards[0], "#ff9a3c", t);
    cat(w.guards[1], "#5a6ae8", t);
    mouse(t);
    finish3();

    for g in w.guards {
        if g.state == GO || g.state == LOOK {
            let pop = 1 + 0.5 * clamp(g.alarm - 0.9, 0.0, 0.3) / 0.3;
            let x = clamp(g.x, 8.0, 152.0);
            let y = max(g.y - 17, 18.0);
            tri(x - 1.6, y + 3, x + 1.6, y + 3, x, y + 6.4, "#ffffff");
            ell(x, y, 4.4 * pop, 4.4 * pop, "#ffffff");
            label("?", x, y - 3 * pop, "#ff3f6e", 6 * pop, 1);
        }
    }
    let names = ["CARPET", "STONE", "METAL"];
    for i in 3 {
        let x = 27.5 + 52.5 * i;
        round_rect(x - 13, 91, 26, 7.6, 3, "rgba(44,26,110,0.92)");
        label(names[i], x, 92.8, "#ffe9c8", 4.2, 1);
    }
    round_rect(38, 1.6, 84, 8.6, 3, if by_path { "rgba(44,26,110,0.94)" } else { "rgba(150,24,60,0.94)" });
    label(if by_path { "NOISE FOLLOWS THE FLOOR" } else { "NOISE GOES THROUGH WALLS" }, 80, 3.8, "#ffffff", 4.4, 1);
}
