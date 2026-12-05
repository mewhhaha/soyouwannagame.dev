namespace alien_leash_lesson;
import stage;
import kit;
import std;
import math;

let LOOP = 36.0;
let COLS = 16;
let ROWS = 10;
let CELL = 10.0;
// The map, 16 cells by 10 rows, one row after another. '#' is wall.
let MAP = "#################......#.......##......#..##...##..............####.#####.#######......#.......##.####.#..###..##......#.......##..............#################";

let SEE_RANGE = 40.0;   // the creature's eyes: a cone with a line of sight
let SEE_HALF = 0.8;     // half the cone's angle in radians
let HEAR_RANGE = 14.0;  // its ears: footsteps close by, through walls
let SEARCH_SPEED = 13.0;
let CHASE_SPEED = 21.0;
let PLAYER_SPEED = 18.0;

let ROUTE = [[1.0, 3.0], [3.0, 3.0], [3.0, 5.0], [1.0, 5.0], [1.0, 8.0], [14.0, 8.0], [14.0, 5.0], [9.0, 5.0], [9.0, 3.0]];

let SEARCH = 0;
let CHASE = 1;
let STUNNED = 2;

struct World {
    px: f64 = 15, py: f64 = 35,        // the player
    x: f64 = 135, y: f64 = 15, heading: f64 = PI,  // the creature
    mode: i64 = 0, stun: f64 = 0, lost: f64 = 0, chase_time: f64 = 0,
    goal_x: f64 = 135, goal_y: f64 = 15, wait: f64 = 0.5,
    seen_at_x: f64 = 0, seen_at_y: f64 = 0,
    unseen: f64 = 0, relax: f64 = 4,    // director: time since the creature saw the player, loosening time
    away: f64 = 0,                      // after a catch the creature is pulled away and ignores the player
    hx: f64 = 80, hy: f64 = 50, hr: f64 = 50,   // the hint circle the director hands out
    seed: i64 = 7, dist_goal: i64 = -1,
    dist: i64[160] = [-1; 160],
    caught: f64 = -9,
}
var w = World {};

fn solid(cx: i64, cy: i64) -> bool {
    if cx < 0 || cy < 0 || cx >= COLS || cy >= ROWS { return true; }
    return MAP[cy * COLS + cx] == 35;
}
fn wall_at(x: f64, y: f64) -> bool { return solid(floor(x / CELL) as i64, floor(y / CELL) as i64); }

fn random() -> f64 {
    w.seed = (w.seed * 1103515245 + 12345) % 2147483648;
    return w.seed / 2147483648.0;
}

// Where the autopilot player is on its loop around the map, 0 to 1 along the route.
fn route_point(u: f64) -> f64[2] {
    let n = ROUTE.len;
    var total = 0.0;
    for i in n {
        let a = ROUTE[i];
        let b = ROUTE[(i + 1) % n];
        total += hypot(b[0] - a[0], b[1] - a[1]);
    }
    var left = (u % 1.0) * total;
    for i in n {
        let a = ROUTE[i];
        let b = ROUTE[(i + 1) % n];
        let len = hypot(b[0] - a[0], b[1] - a[1]);
        if left <= len {
            let f = left / len;
            return [(a[0] + (b[0] - a[0]) * f + 0.5) * CELL, (a[1] + (b[1] - a[1]) * f + 0.5) * CELL];
        }
        left -= len;
    }
    return [15.0, 35.0];
}

// Is there a clear line between two points? March along it and look for walls.
fn clear_line(ax: f64, ay: f64, bx: f64, by: f64) -> bool {
    let d = hypot(bx - ax, by - ay);
    let n = floor(d / 2.0) as i64;
    for i in n {
        let f = (i + 1.0) / (n + 1.0);
        if wall_at(ax + (bx - ax) * f, ay + (by - ay) * f) { return false; }
    }
    return true;
}

// The creature's own senses. The director never feeds it anything from here.
fn sees_player() -> bool {
    let dx = w.px - w.x;
    let dy = w.py - w.y;
    let d = hypot(dx, dy);
    if d > SEE_RANGE { return false; }
    let turn = atan2(sin(atan2(dy, dx) - w.heading), cos(atan2(dy, dx) - w.heading));
    if abs(turn) > SEE_HALF { return false; }
    return clear_line(w.x, w.y, w.px, w.py);
}
fn hears_player() -> bool { return hypot(w.px - w.x, w.py - w.y) < HEAR_RANGE; }

// Breadth-first distances to the goal cell, so the creature can walk downhill through the rooms.
fn flood(gx: i64, gy: i64) {
    for i in 160 { w.dist[i] = -1; }
    var queue = [0; 160];
    var head = 0;
    var tail = 1;
    queue[0] = gy * COLS + gx;
    w.dist[queue[0]] = 0;
    while head < tail {
        let c = queue[head];
        head += 1;
        let cx = c % COLS;
        let cy = c / COLS;
        for k in 4 {
            let nx = cx + (if k == 0 { 1 } else if k == 1 { -1 } else { 0 });
            let ny = cy + (if k == 2 { 1 } else if k == 3 { -1 } else { 0 });
            if solid(nx, ny) || w.dist[ny * COLS + nx] >= 0 { continue; }
            w.dist[ny * COLS + nx] = w.dist[c] + 1;
            queue[tail] = ny * COLS + nx;
            tail += 1;
        }
    }
}

// Move toward the goal along the flood, or straight at it when it is in the same cell.
fn walk(speed: f64) {
    let cx = floor(w.x / CELL) as i64;
    let cy = floor(w.y / CELL) as i64;
    let gx = floor(w.goal_x / CELL) as i64;
    let gy = floor(w.goal_y / CELL) as i64;
    if w.dist_goal != gy * COLS + gx {
        flood(gx, gy);
        w.dist_goal = gy * COLS + gx;
    }
    var tx = w.goal_x;
    var ty = w.goal_y;
    if cx != gx || cy != gy {
        var best = w.dist[cy * COLS + cx];
        for k in 4 {
            let nx = cx + (if k == 0 { 1 } else if k == 1 { -1 } else { 0 });
            let ny = cy + (if k == 2 { 1 } else if k == 3 { -1 } else { 0 });
            if solid(nx, ny) { continue; }
            let d = w.dist[ny * COLS + nx];
            if d >= 0 && d < best {
                best = d;
                tx = (nx + 0.5) * CELL;
                ty = (ny + 0.5) * CELL;
            }
        }
    }
    let dx = tx - w.x;
    let dy = ty - w.y;
    let d = hypot(dx, dy);
    if d > 0.5 {
        let step = min(d, speed * STEP);
        w.x += dx / d * step;
        w.y += dy / d * step;
        let want = atan2(dy, dx);
        let turn = atan2(sin(want - w.heading), cos(want - w.heading));
        w.heading += clamp(turn, -6 * STEP, 6 * STEP);
    }
}

// Pick somewhere to search. With the director, only inside the hint circle; without it, anywhere.
fn pick_goal(director: bool) {
    for tries in 24 {
        var x = 10 + random() * 140;
        var y = 10 + random() * 80;
        if director {
            let a = random() * 2 * PI;
            let r = sqrt(random()) * w.hr;
            x = w.hx + r * cos(a);
            y = w.hy + r * sin(a);
        }
        if !wall_at(x, y) && hypot(x - w.x, y - w.y) > 12 {
            w.goal_x = x;
            w.goal_y = y;
            return;
        }
    }
}

// The director always knows where the player is. It only decides how big the hint is.
fn director_step(smallest: f64) {
    var radius = 0.0;
    var cx = 0.0;
    var cy = 0.0;
    if w.relax > 0 {
        // Loosen: a wide circle on the far side of the map, so the player gets room to breathe.
        radius = 40;
        cx = 160 - w.px;
        cy = 100 - w.py;
    } else {
        // Tighten: the longer the creature has gone without seeing the player, the smaller the circle.
        radius = mix_value(46, smallest, clamp(w.unseen / 12, 0.0, 1.0));
        // A rough hint: the circle is never centred exactly on the player.
        cx = w.px + 0.5 * radius * cos(sim_time() * 0.7);
        cy = w.py + 0.5 * radius * sin(sim_time() * 0.9);
    }
    w.hr = approach(w.hr, radius, 7 * STEP);
    w.hx += (cx - w.hx) * min(1.0, 1.5 * STEP);
    w.hy += (cy - w.hy) * min(1.0, 1.5 * STEP);
}

fn step(ctrl: Pad, director: bool, smallest: f64) {
    // The player: the keyboard, or the route when nobody plays.
    if playing() {
        let nx = w.px + ctrl.x * PLAYER_SPEED * STEP;
        let ny = w.py + ctrl.y * PLAYER_SPEED * STEP;
        if !wall_at(nx + (if ctrl.x > 0 { 2.0 } else { -2.0 }), w.py) { w.px = nx; }
        if !wall_at(w.px, ny + (if ctrl.y > 0 { 2.0 } else { -2.0 })) { w.py = ny; }
    } else {
        let p = route_point(sim_time() / LOOP);
        w.px = p[0];
        w.py = p[1];
    }

    if w.relax > 0 { w.relax -= STEP; }
    if w.away > 0 { w.away -= STEP; }
    w.unseen += STEP;
    if director { director_step(smallest); }

    let sees = w.away <= 0 && sees_player();
    if w.stun > 0 {
        w.stun -= STEP;
        w.mode = STUNNED;
        return;
    }
    if sees {
        w.mode = CHASE;
        w.lost = 0;
        w.unseen = 0;
        w.seen_at_x = w.px;
        w.seen_at_y = w.py;
        w.chase_time += STEP;
    } else if w.mode == CHASE {
        w.lost += STEP;
        if w.lost > 1.2 {
            // Lost the trail: search where the player was last seen.
            w.mode = SEARCH;
            w.goal_x = w.seen_at_x;
            w.goal_y = w.seen_at_y;
            w.chase_time = 0;
        }
    }
    if w.mode == CHASE && (w.chase_time > 5 || hypot(w.px - w.x, w.py - w.y) < 5) {
        // A catch, or the creature gives up. Either way the director loosens the leash for a while.
        w.mode = STUNNED;
        w.stun = 1.4;
        w.relax = 7;
        w.away = 6;
        w.wait = 0;
        w.chase_time = 0;
        w.caught = sim_time();
        w.dist_goal = -1;
        w.goal_x = w.x;
        w.goal_y = w.y;
        return;
    }
    if w.mode == CHASE {
        // Straight after what it sees, or where it last saw the player.
        w.goal_x = if sees { w.px } else { w.seen_at_x };
        w.goal_y = if sees { w.py } else { w.seen_at_y };
        walk(CHASE_SPEED);
        return;
    }
    w.mode = SEARCH;
    if w.away <= 0 && hears_player() {
        w.goal_x = w.px;
        w.goal_y = w.py;
    }
    if hypot(w.goal_x - w.x, w.goal_y - w.y) < 3 {
        w.wait -= STEP;
        if w.wait <= 0 {
            pick_goal(director);
            w.wait = 0.4 + random() * 0.8;
        }
    } else {
        walk(SEARCH_SPEED);
    }
}

fn draw_creature() {
    let t = sim_time();
    save();
    translate(w.x, w.y);
    rotate(w.heading);
    // Six legs that scuttle.
    for k in 6 {
        let side = if k % 2 == 0 { 1.0 } else { -1.0 };
        let at = (k / 2 - 1) * 2.4;
        let kick = sin(t * 18 + k * 1.7) * 1.2;
        line(at, side * 1.6, at + kick, side * 5.5, "#6a2f8f");
        line(at + kick, side * 5.5, at + kick * 1.6 - 1.5, side * 7, "#6a2f8f");
    }
    ell(0, 0, 5.5, 2.8, "#2a1340");
    ell(2.6, 0, 3, 2.2, "#3d1d5c");
    ell(3.6, -1, 0.7, 0.7, if w.mode == CHASE { RED } else { SUN });
    ell(3.6, 1, 0.7, 0.7, if w.mode == CHASE { RED } else { SUN });
    restore();
}

export "alien-leash" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let director = toggle("director");
    let smallest = number_control("leash", 16);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(Input {}), director, smallest);
    }

    rect(0, 0, 160, 100, "#0c0e1c");
    for cy in ROWS {
        for cx in COLS {
            if solid(cx, cy) {
                rect(cx * CELL, cy * CELL, CELL, CELL, "#262b4d");
                rect(cx * CELL, cy * CELL, CELL, 1, "#3a4170");
            }
        }
    }

    // The hint: the only thing the creature is ever told.
    if director {
        ell(w.hx, w.hy, w.hr, w.hr, if w.relax > 0 { "rgba(111,168,255,0.14)" } else { "rgba(255,43,214,0.16)" });
        ring(w.hx, w.hy, w.hr, if w.relax > 0 { SKY } else { MAG }, 2, 2);
    }

    // What the creature can see: a cone, cut short by walls.
    let a0 = w.heading - SEE_HALF;
    let a1 = w.heading + SEE_HALF;
    var reach = SEE_RANGE;
    for k in 3 {
        let a = w.heading + (k - 1) * SEE_HALF * 0.5;
        var r = 0.0;
        while r < SEE_RANGE && !wall_at(w.x + r * cos(a), w.y + r * sin(a)) { r += 2.0; }
        reach = min(reach, r);
    }
    ell(w.x, w.y, HEAR_RANGE, HEAR_RANGE, "rgba(255,212,71,0.05)");
    quad(w.x, w.y, w.x + reach * cos(a0), w.y + reach * sin(a0),
         w.x + reach * 1.05 * cos(w.heading), w.y + reach * 1.05 * sin(w.heading),
         w.x + reach * cos(a1), w.y + reach * sin(a1),
         if w.mode == CHASE { "rgba(255,93,108,0.28)" } else { "rgba(255,212,71,0.16)" });

    // The player.
    ell(w.px, w.py, 3, 3, MINT);
    ring(w.px, w.py, 4.5, "rgba(138,226,207,0.5)");
    draw_creature();

    let age = sim_time() - w.caught;
    if age >= 0 && age < 0.5 {
        opacity(1 - age * 2);
        ring(w.px, w.py, 5 + 40 * age, RED);
        opacity(1);
    }

    // Readouts.
    rect(2, 2, 54, 12, "rgba(10,12,28,0.85)");
    label(if director { "DIRECTOR ON" } else { "DIRECTOR OFF" }, 4, 4, if director { MAG } else { STONE }, 4.5);
    label(if w.mode == CHASE { "CHASE" } else if w.mode == STUNNED { "SCARED OFF" } else { "SEARCH" }, 4, 9, WHITE, 3.5);
    if director {
        rect(104, 2, 54, 12, "rgba(10,12,28,0.85)");
        label("LEASH", 106, 4, STONE, 4);
        label_number(w.hr, 0, 156, 4, if w.relax > 0 { SKY } else { MAG }, 4.5, 2);
        rect(106, 10, 50, 2, "#2b2f55");
        rect(106, 10, 50 * clamp(w.hr / 46, 0.0, 1.0), 2, if w.relax > 0 { SKY } else { MAG });
    }
}
