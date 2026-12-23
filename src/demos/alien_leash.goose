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
    px: f64 = 15, py: f64 = 35, pface: f64 = 0, pstride: f64 = 0,   // the player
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
    let ox = w.px;
    let oy = w.py;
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

    let moved = hypot(w.px - ox, w.py - oy);
    if moved > 0.01 {
        let turn = atan2(w.py - oy, w.px - ox) - w.pface;
        w.pface += clamp(atan2(sin(turn), cos(turn)), -10 * STEP, 10 * STEP);
        w.pstride += moved;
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

// ---- drawing ----

// Name every solid run of the map as one box, so a long wall stays one piece.
fn bulkheads(draw_them: bool) {
    for cy in 1..ROWS - 1 {
        var cx = 1;
        while cx < COLS - 1 {
            if !solid(cx, cy) { cx += 1; continue; }
            var end = cx;
            while end < COLS - 1 && solid(end, cy) { end += 1; }
            // Reach a little into the walls above and below, so no light slips through a joint.
            let up = solid(cx, cy - 1);
            let x = cx * CELL;
            let y = cy * CELL;
            let wide = (end - cx) * CELL;
            if draw_them {
                bulkhead(x, y, wide, CELL);
            } else {
                wall3(x, if up { y - 0.5 } else { y }, wide, if up { CELL + 0.5 } else { CELL }, 11);
            }
            cx = end;
        }
    }
}

fn bulkhead(x: f64, y: f64, wide: f64, deep: f64) {
    shape3(BLOCK, x + wide / 2, y + deep / 2, 4.5, wide, deep, 10, "#42576a", GRAIN);
    shape3(BLOCK, x + wide / 2, y + deep / 2, 9.8, wide - 1, deep - 1, 1.2, "#6a8296", GRAIN);
    // Pipes run along the top and drop down the front.
    rod3(x + 1, y + 3, 11, x + wide - 1, y + 3, 11, 0.9, "#c07a45", METAL);
    rod3(x + 1, y + 6.4, 10.8, x + wide - 1, y + 6.4, 10.8, 0.6, "#8fa9b8", METAL);
    let n = (wide / CELL) as i64;
    for i in n {
        let u = x + (i + 0.5) * CELL;
        shape3(BLOCK, u - 3, y + deep + 0.2, 4.4, 1.2, 0.8, 9, "#5a7084", METAL);
        shape3(BLOCK, u + 1, y + deep + 0.2, 6.8, 3.6, 0.5, 0.8, if i % 3 == 1 { "#ff9d54" } else { "#67e6d0" }, NEON);
        for k in 2 { shape3(BLOCK, u + 1, y + deep + 0.15, 2 + k * 1.6, 4.6, 0.5, 0.7, "#263544"); }
    }
}

fn station(time: f64) {
    shape3(BLOCK, 80, 50, -4, 190, 140, 5, "#121b27");
    for i in 112 {
        let cx = i % 14 + 1;
        let cy = i / 14 + 1;
        if solid(cx, cy) { continue; }
        let x = cx * CELL + 5;
        let y = cy * CELL + 5;
        shape3(BLOCK, x, y, -1, 9.7, 9.7, 2, if (cx + cy) % 2 == 0 { "#788a98" } else { "#6b7d8c" }, GRAIN);
        if (cx * 7 + cy * 3) % 5 == 0 {
            // A floor grate over blue light.
            shape3(BLOCK, x, y, 0.05, 6.4, 6.4, 0.3, "#18384a");
            for k in 4 { shape3(BLOCK, x - 2.4 + k * 1.6, y, 0.2, 0.7, 6.4, 0.4, "#4b6374", METAL); }
        }
    }
    // The hull.
    shape3(BLOCK, 80, 4, 5, 176, 12, 12, "#42576a", GRAIN);
    shape3(BLOCK, 80, 97, 3, 176, 13, 8, "#42576a", GRAIN);
    for s in 2 { shape3(BLOCK, 3 + s * 154.0, 50, 5, 13, 108, 12, "#42576a", GRAIN); }
    for i in 14 {
        let x = 15 + i * 10.0;
        shape3(BLOCK, x, 10.2, 6.4, 5, 0.6, 1, if i % 4 == 0 { "#ff9d54" } else { "#67e6d0" }, NEON);
        shape3(BLOCK, x + 5, 10.2, 5, 1.4, 1, 11, "#5a7084", METAL);
    }
    bulkheads(true);
    // Lockers, barrels and a medical bed to hide behind. They sit clear of the walking lines.
    let props = [[13.0, 13.0], [147.0, 13.0], [66.5, 13.0], [83.5, 13.0], [66.5, 72.0], [147.0, 72.5], [13.0, 72.5], [94.0, 57.0]];
    for i in 8 {
        let x = props[i][0];
        let y = props[i][1];
        if i % 2 == 0 {
            shape3(DRUM, x, y, 2.4, 4, 4, 5, "#d29a3f", METAL);
            shape3(DRUM, x, y, 3, 4.2, 4.2, 0.8, "#2c3947");
        } else {
            shape3(ROUND, x, y, 2.2, 4.6, 4.2, 4.4, "#5e8b77", GRAIN);
            shape3(BLOCK, x, y, 4.6, 2.4, 1, 0.4, "#dff6e2");
        }
    }
}

// The creature: a long skull, a ribbed back and a tail that swings with its pace.
fn creature(time: f64) {
    let chase = w.mode == CHASE;
    let rate = if chase { 15.0 } else { 7.5 };
    let t = sim_time() * rate;
    let shell = "#6f8ba6";
    push3(w.x, w.y, 0, w.heading, 0, 0, 1.15);
    var tx = -3.0;
    var ty = 0.0;
    var tz = 5.2;
    for s in 7 {
        let k = (s + 1) as f64;
        let nx = -3 - k * 1.9;
        let ny = sin(t * 0.5 - k * 0.8) * (0.5 + k * 0.42);
        let nz = 5.2 + 0.5 * k + 0.4 * sin(t * 0.4 + k);
        rod3(tx, ty, tz, nx, ny, nz, 0.95 - k * 0.1, shell, METAL);
        shape3(CONE, nx, ny, nz + 0.8, 0.9, 0.9, 1.6, "#5c7a93", METAL);
        tx = nx;
        ty = ny;
        tz = nz;
    }
    shape3(CONE, tx - 1.4, ty, tz, 1.4, 1.4, 3.6, "#a9ffe0", METAL, 0, 0, -PI / 2);
    for s in 2 {
        let side = s * 2.0 - 1;
        let step = sin(t + s * PI);
        // Hind legs, then the long arms.
        rod3(-2, side * 1.6, 5, -1 + step * 2, side * 3.2, 3.2, 0.7, shell, METAL);
        rod3(-1 + step * 2, side * 3.2, 3.2, -2.4 + step * 2.4, side * 3, 0.5, 0.5, shell, METAL);
        rod3(2, side * 1.8, 6.4, 4.2 - step * 1.6, side * 3.8, 4.4, 0.6, shell, METAL);
        rod3(4.2 - step * 1.6, side * 3.8, 4.4, 6.4 - step * 1.8, side * 3, 1.4, 0.45, shell, METAL);
    }
    for k in 4 {
        shape3(BALL, -2.6 + k * 1.5, 0, 5.8 + 0.4 * k, 2.6, 4 - 0.3 * abs(k - 1.5), 3.4, shell, METAL);
        if k < 3 { for s in 2 { rod3(-2 + k * 1.4, s * 2 - 1.0, 7, -3.6 + k * 1.4, s * 4 - 2.0, 9.6, 0.32, "#5c7a93", METAL); } }
    }
    shape3(BALL, 3.6, 0, 8.6, 9.6, 3.2, 3.4, "#89a8c4", METAL, 0, 0, 0.12);
    shape3(BALL, 7.2, 0, 7, 2.4, 2.2, 2, "#cfe4ec", METAL);
    // A row of lights down the spine keeps it readable in the dark.
    for k in 4 { shape3(BALL, 6 - k * 2.4, 0, 10.2 - 0.5 * k, 1.5, 0.7, 0.6, if chase { "#ff5a5e" } else { "#b8ff8a" }, NEON); }
    pop3();
}

fn survivor(time: f64) {
    push3(w.px, w.py, 0, w.pface, 0, 0, 0.78);
    scout3(w.pstride * 0.6, "#c9784a", "#f0e4c8", false);
    // The motion tracker in both hands.
    shape3(ROUND, 5, 0, 5.8, 2.6, 3.6, 2, "#33453f");
    shape3(BLOCK, 5, 0, 7, 1.8, 2.6, 0.4, "#8affb4", NEON);
    pop3();
}

export "alien-leash" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let director = toggle("director");
    let smallest = number_control("leash", 16);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(Input {}), director, smallest); }

    scene3(time, 0, 1.18, 1.0, "#060a12", "#060a12", 80, 50, 0, 420);
    night3(0.42);
    station(time);
    bulkheads(false);
    wall3(0, 90, 160, 10, 11);
    let relax = w.relax > 0;
    let leash = if relax { "#5cb8ff" } else { "#ff4fd4" };
    let chase = w.mode == CHASE;

    // The creature's eyes and ears: a cone the walls stop, and a small circle they don't.
    torch3(w.x, w.y, 9, w.heading, SEE_HALF, SEE_RANGE, if chase { "#ff4a4a" } else { "#b8ff8a" }, 1.0);
    hoop3(w.x, w.y, 0.8, HEAR_RANGE * (0.96 + 0.04 * sin(time * 5)), 0.16, if chase { "#ff7a6e" } else { "#b8ff8a" }, NEON);
    torch3(w.px, w.py, 9, 0, PI, 19, "#ffe0a6", 1.0);
    if director {
        // The hint shines down from above, so it ignores the walls, like the director does.
        torch3(w.hx, w.hy, 150, 0, PI, w.hr, leash, 0.5);
        hoop3(w.hx, w.hy, 11.5, w.hr, 0.55, leash, NEON);
        for k in 8 {
            let a = time * 0.4 + k * PI / 4;
            shape3(CONE, w.hx + (w.hr + 2.2) * cos(a), w.hy + (w.hr + 2.2) * sin(a), 11.5, 2, 2, 3, leash, NEON, 0, sin(a) * PI / 2, -cos(a) * PI / 2);
        }
    }
    creature(time);
    survivor(time);
    // Tracker pings.
    for k in 2 {
        let u = (time * 0.8 + k * 0.5) % 1.0;
        hoop3(w.px, w.py, 0.6, 3 + u * 13, 0.3 * (1 - u), "#8affb4", NEON);
    }
    let age = sim_time() - w.caught;
    if age >= 0 && age < 0.7 { hoop3(w.px, w.py, 2, 4 + 50 * age, 1.4 * (1 - age / 0.7), "#ff5a5e", NEON); }
    finish3();
    if age >= 0 && age < 0.5 {
        opacity(0.4 * (1 - age / 0.5));
        rect(0, 0, W, H, "#ff3040");
        opacity(1);
    }

    // What each brain is doing.
    round_rect(3, 1.6, 62, 7.6, 2, "rgba(5,10,18,0.90)");
    ell(7.6, 5.4, 1.5, 1.5, if director { leash } else { "#5d6d7c" });
    label("DIRECTOR", 11, 3.4, "#dbe7f2", 4);
    label(if !director { "OFF" } else if relax { "LOOSENS" } else { "TIGHTENS" }, 62, 3.4, if director { leash } else { "#8497a8" }, 4, 2);
    round_rect(95, 1.6, 62, 7.6, 2, "rgba(5,10,18,0.90)");
    let c = if chase { "#ff6a62" } else if w.mode == STUNNED { "#7ccbff" } else { "#b8ff8a" };
    ell(99.6, 5.4, 1.5, 1.5, c);
    label("CREATURE", 103, 3.4, "#dbe7f2", 4);
    label(if chase { "SEES YOU" } else if w.mode == STUNNED { "BACKS OFF" } else { "SEARCHES" }, 154, 3.4, c, 4, 2);
}
