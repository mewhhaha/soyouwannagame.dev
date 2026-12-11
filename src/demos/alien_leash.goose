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

// ---- retro-CRT Sevastopol deck & Xenomorph rendering ----

fn draw_vent_hatch(x: f64, y: f64) {
    round_rect(x - 2.6, y - 2.6, 5.2, 5.2, 0.7, "#071a12");
    box(x - 2.4, y - 2.4, 4.8, 4.8, "#298f5c");
    for s in 3 {
        let sy = y - 1.3 + s * 1.3;
        line_w(x - 1.6, sy, x + 1.6, sy, "#3cd888", 0.55);
    }
}

fn draw_deck_schematic() {
    // Deep CRT phosphor-green Sevastopol terminal backdrop.
    rect(0, 0, W, H, "#030b07");
    radial_glow(80, 50, 96, "rgba(18,78,48,0.34)", "rgba(2,8,5,0.0)");

    // Crisp emerald tactical coordinate grid on walkable station corridors.
    opacity(0.24);
    for gx in 1..32 {
        let major = gx % 2 == 0;
        line_w(gx * 5.0, 0, gx * 5.0, H, if major { "#195e3c" } else { "#0d3522" }, if major { 0.45 } else { 0.3 });
    }
    for gy in 1..20 {
        let major = gy % 2 == 0;
        line_w(0, gy * 5.0, W, gy * 5.0, if major { "#195e3c" } else { "#0d3522" }, if major { 0.45 } else { 0.3 });
    }
    opacity(1);

    // Subtle deck corridor zone labels baked into the CRT schematic floor.
    opacity(0.32);
    label("MEDBAY A", 38, 22, "#36c97f", 3.2, 1);
    label("AIRLOCK B", 118, 22, "#36c97f", 3.2, 1);
    label("CORRIDOR 04", 38, 83, "#36c97f", 3.0, 1);
    label("REACTOR JUNCTION", 118, 83, "#36c97f", 3.0, 1);
    opacity(1);

    // Sevastopol corridor bulkheads: dark armored hull fill, structural diagonal hatch & bright phosphor edge walls.
    for cy in ROWS {
        for cx in COLS {
            if !solid(cx, cy) { continue; }
            let x = cx * CELL;
            let y = cy * CELL;
            rect(x, y, CELL, CELL, "#071811");
            // Structural bulkhead inner diagonal truss.
            line_w(x + 1.2, y + CELL - 1.2, x + CELL - 1.2, y + 1.2, "#0d2e20", 0.55);
            if (cx + cy) % 2 == 0 {
                line_w(x + 1.2, y + 1.2, x + CELL - 1.2, y + CELL - 1.2, "#0b271b", 0.45);
            }
            // Crisp glowing bulkhead perimeter ONLY along corridor-facing edges.
            let edge = "#38d986";
            let inner = "#145938";
            if !solid(cx, cy - 1) {
                rect(x, y + 0.9, CELL, 1.0, inner);
                line_w(x, y + 0.4, x + CELL, y + 0.4, edge, 0.9);
            }
            if !solid(cx, cy + 1) {
                rect(x, y + CELL - 1.9, CELL, 1.0, inner);
                line_w(x, y + CELL - 0.4, x + CELL, y + CELL - 0.4, edge, 0.9);
            }
            if !solid(cx - 1, cy) {
                rect(x + 0.9, y, 1.0, CELL, inner);
                line_w(x + 0.4, y, x + 0.4, y + CELL, edge, 0.9);
            }
            if !solid(cx + 1, cy) {
                rect(x + CELL - 1.9, y, 1.0, CELL, inner);
                line_w(x + CELL - 0.4, y, x + CELL - 0.4, y + CELL, edge, 0.9);
            }
        }
    }

    // Recessed Sevastopol ceiling/wall air-vent hatches (iconic Alien traversal points).
    draw_vent_hatch(75, 25);
    draw_vent_hatch(55, 45);
    draw_vent_hatch(115, 65);
    draw_vent_hatch(25, 65);
}

// Raycasted Xenomorph vision fan clipped cleanly against corridor walls.
fn draw_xeno_vision() {
    let rays = 18;
    let col = if w.mode == CHASE { "rgba(255,66,86,0.28)" } else { "rgba(182,255,108,0.16)" };
    let rim = if w.mode == CHASE { "rgba(255,86,104,0.65)" } else { "rgba(170,255,112,0.45)" };

    // Faint hearing proximity ring.
    ell(w.x, w.y, HEAR_RANGE, HEAR_RANGE, "rgba(64,230,136,0.05)");
    ring_w(w.x, w.y, HEAR_RANGE, "rgba(74,238,148,0.22)", 0.45, 1.6, 2.0);

    var prev_x = w.x;
    var prev_y = w.y;
    for i in rays + 1 {
        let a = w.heading - SEE_HALF + (2.0 * SEE_HALF) * (i as f64) / (rays as f64);
        var r = 0.0;
        while r < SEE_RANGE && !wall_at(w.x + r * cos(a), w.y + r * sin(a)) { r += 1.5; }
        let ex = w.x + r * cos(a);
        let ey = w.y + r * sin(a);
        if i > 0 {
            tri(w.x, w.y, prev_x, prev_y, ex, ey, col);
            line_w(prev_x, prev_y, ex, ey, rim, 0.45);
        }
        prev_x = ex;
        prev_y = ey;
    }
}

// Menacing dark-chitin Xenomorph silhouette with long undulating whip-tail & domed skull.
fn draw_creature() {
    let t = sim_time();
    let chase = w.mode == CHASE;
    let rate = if chase { 15.0 } else { 7.5 };

    // Subtle predator menace aura on the CRT floor.
    additive(true);
    radial_glow(w.x, w.y, if chase { 13.0 } else { 9.5 },
        if chase { "rgba(255,58,76,0.34)" } else { "rgba(86,255,160,0.20)" },
        "rgba(0,0,0,0.0)");
    additive(false);

    save();
    translate(w.x, w.y);
    rotate(w.heading);

    // Long articulated biomechanical Xenomorph tail undulating behind it + razor blade tip.
    var tx = -3.8;
    var ty = 0.0;
    for s in 5 {
        let k = (s + 1) as f64;
        let nx = -3.8 - k * 2.3;
        let ny = sin(t * rate - k * 0.95) * (0.9 + k * 0.48);
        line_w(tx, ty, nx, ny, "#07100e", 1.85 - k * 0.22);
        line_w(tx, ty, nx, ny, "#2b5e4c", 0.65 - k * 0.08);
        tx = nx;
        ty = ny;
    }
    // Razor spear tip at the end of the tail.
    tri(tx - 2.6, ty, tx + 0.5, ty - 1.1, tx + 0.5, ty + 1.1, "#4df0a4");

    // Four stalking clawed limbs reaching out as it prowls.
    let stride = sin(t * rate);
    // Front grasping forearms
    line_w(1.5, -2.1, 4.6 + stride * 1.4, -4.4, "#0b1714", 1.25);
    line_w(4.6 + stride * 1.4, -4.4, 6.2 + stride * 1.6, -3.4, "#47a87c", 0.65);
    line_w(1.5, 2.1, 4.6 - stride * 1.4, 4.4, "#0b1714", 1.25);
    line_w(4.6 - stride * 1.4, 4.4, 6.2 - stride * 1.6, 3.4, "#47a87c", 0.65);
    // Hind digitigrade legs
    line_w(-2.0, -2.0, -4.2 - stride * 1.2, -4.1, "#0b1714", 1.2);
    line_w(-2.0, 2.0, -4.2 + stride * 1.2, 4.1, "#0b1714", 1.2);

    // Dark obsidian-chitin ribcage torso & protruding dorsal tubes.
    ell(-0.8, 0, 4.2, 2.5, "#081210");
    ell(-0.8, 0, 3.4, 1.9, "#142922");
    // Dorsal biomechanical spines.
    line_w(-2.6, -1.6, -4.2, -2.5, "#2f7859", 0.65);
    line_w(-2.6, 1.6, -4.2, 2.5, "#2f7859", 0.65);
    line_w(-0.8, -1.7, -2.2, -2.7, "#3ca378", 0.65);
    line_w(-0.8, 1.7, -2.2, 2.7, "#3ca378", 0.65);

    // Iconic elongated smooth Xenomorph skull protruding forward + glossy specular crown.
    ell(2.4, 0, 4.1, 1.85, "#060e0d");
    ell(2.6, 0, 3.4, 1.35, "#19362c");
    ell(3.6, -0.3, 2.1, 0.55, if chase { "#ff8892" } else { "#6effc2" });
    // Menacing inner jaw glint when hunting.
    if chase {
        ell(6.0, 0, 0.9, 0.7, "#ff3b52");
    }
    restore();
}

// Pulsing circular green M314 Motion Tracker ping ripple & Ripley blip.
fn draw_motion_tracker_player(time: f64) {
    let ping1 = (time * 0.85) % 1.0;
    let ping2 = (time * 0.85 + 0.5) % 1.0;

    additive(true);
    radial_glow(w.px, w.py, 9.5, "rgba(62,255,152,0.34)", "rgba(62,255,152,0.0)");
    // Concentric expanding M314 sonar ping waves.
    opacity((1.0 - ping1) * 0.75);
    ring_w(w.px, w.py, 3.2 + ping1 * 18.0, "#42ff9a", 0.8);
    opacity((1.0 - ping2) * 0.45);
    ring_w(w.px, w.py, 3.2 + ping2 * 18.0, "#24cf76", 0.55);
    // Subtle rotating tracker sweep sector.
    let sweep = time * 2.4;
    opacity(0.28);
    arc_fill(w.px, w.py, 10.0, sweep - 0.5, sweep, "rgba(74,255,162,0.5)");
    opacity(1);
    additive(false);

    // Crisp phosphor-green player marker dot & tracking brackets.
    ring_w(w.px, w.py, 4.2, "#4ef7a2", 0.6);
    ell(w.px, w.py, 2.5, 2.5, "#144d30");
    ell(w.px, w.py, 1.7, 1.7, "#8effc8");
    ell(w.px, w.py, 0.7, 0.7, "#ffffff");
}

export "alien-leash" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let director = toggle("director");
    let smallest = number_control("leash", 16);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(Input {}), director, smallest);
    }

    draw_deck_schematic();

    // The Director hint circle: magenta/pink when tightening pressure, cool cyan-blue when relaxing.
    if director {
        let relax = w.relax > 0;
        let hcol = if relax { "#5cb8ff" } else { "#ff36d0" };
        additive(true);
        radial_glow(w.hx, w.hy, w.hr,
            if relax { "rgba(92,184,255,0.22)" } else { "rgba(255,54,208,0.22)" },
            if relax { "rgba(92,184,255,0.02)" } else { "rgba(255,54,208,0.02)" });
        additive(false);
        ring_w(w.hx, w.hy, w.hr, hcol, 0.95, 2.5, 2.0);
        // Subtle rotating tactical ticks along the director leash perimeter.
        for k in 4 {
            let a = time * 0.45 + k * PI / 2.0;
            line_w(w.hx + cos(a) * (w.hr - 2.0), w.hy + sin(a) * (w.hr - 2.0),
                   w.hx + cos(a) * (w.hr + 2.0), w.hy + sin(a) * (w.hr + 2.0), hcol, 0.75);
        }
        // Soft center crosshair of the rough hint (intentionally offset from player!).
        opacity(0.6);
        line_w(w.hx - 2.5, w.hy, w.hx + 2.5, w.hy, hcol, 0.55);
        line_w(w.hx, w.hy - 2.5, w.hx, w.hy + 2.5, hcol, 0.55);
        opacity(1);
    }

    draw_xeno_vision();
    draw_motion_tracker_player(time);
    draw_creature();

    // Catch / alarm shockwave ring.
    let age = sim_time() - w.caught;
    if age >= 0 && age < 0.5 {
        let u = age / 0.5;
        opacity(1.0 - u);
        ring_w(w.px, w.py, 5.0 + 42.0 * age, "#ff3b52", 1.4);
        rect(0, 0, W, H, "rgba(255,40,60,0.14)");
        opacity(1);
    }

    // Subtle retro-CRT horizontal phosphor scanlines & terminal bezel vignette.
    opacity(0.11);
    for sy in 50 {
        rect(0, sy * 2.0, W, 0.65, "#000000");
    }
    opacity(1);
    box(0.5, 0.5, 159, 99, "rgba(66,232,148,0.38)");

    // Top-left retro-CRT Status HUD.
    round_rect(2.5, 2.0, 56.0, 12.8, 1.8, "rgba(2,12,8,0.90)");
    box(2.7, 2.2, 55.6, 12.4, "rgba(62,235,148,0.45)");
    ell(6.2, 5.8, 1.3, 1.3, if director { (if w.relax > 0 { "#5cb8ff" } else { "#ff36d0" }) } else { "#5e806f" });
    label(if director { "DIRECTOR ON" } else { "DIRECTOR OFF" }, 9.2, 3.8,
        if director { (if w.relax > 0 { "#7ccbff" } else { "#ff7be2" }) } else { "#769c88" }, 4.2);
    let mode_col = if w.mode == CHASE { "#ff5468" } else if w.mode == STUNNED { "#7ccbff" } else { "#5ff5a8" };
    label(if w.mode == CHASE { "HUNTING // CHASE" } else if w.mode == STUNNED { "BACKING OFF" } else { "STALKING // SEARCH" }, 5.0, 9.4, mode_col, 3.3);

    // Top-right Director Leash Gauge.
    if director {
        let relax = w.relax > 0;
        let gcol = if relax { "#5cb8ff" } else { "#ff36d0" };
        round_rect(100.5, 2.0, 57.0, 12.8, 1.8, "rgba(2,12,8,0.90)");
        box(100.7, 2.2, 56.6, 12.4, if relax { "rgba(92,184,255,0.48)" } else { "rgba(255,54,208,0.48)" });
        label(if relax { "LEASH (RELAX)" } else { "LEASH RADIUS" }, 103.5, 3.8, "#8fd6b2", 3.5);
        label_number(w.hr, 0, 154.8, 3.4, gcol, 4.4, 2);
        round_rect(103.5, 9.8, 51.0, 2.8, 1.0, "#0b2419");
        let bw = 51.0 * clamp(w.hr / 46.0, 0.0, 1.0);
        if bw > 0.6 { round_rect(103.5, 9.8, bw, 2.8, 1.0, gcol); }
    }
}
