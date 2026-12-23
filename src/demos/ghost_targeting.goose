namespace ghost_targeting_lesson;
import stage;
import kit;
import std;
import math;

// Four chasers share ONE movement rule. At every tile they look at the exits ahead and take the
// one that ends closest to their target tile. They never turn back. The only difference
// between them is how each picks that target tile.

let COLS = 29;
let ROWS = 17;
let TILE = 5.0;
let OX = 7.0;
let OY = 2.0;
let LOOP = 24.0;
let HERO_SPEED = 24.0;    // units per second
let CHASER_SPEED = 21.0;

let MAZE = [
    "#############################",
    "#.......#...........#.......#",
    "#.###.#.#.#.#####.#.#.#.###.#",
    "#...........................#",
    "#.###.#.###.#####.###.#.###.#",
    "#.........#.......#.........#",
    "#.#.#.#.#.#.#####.#.#.#.#.#.#",
    "#...#...................#...#",
    "#.#.#.#.#.#########.#.#.#.#.#",
    "#.#...#...#.......#...#...#.#",
    "#.#.#.#.#.#.#.#.#.#.#.#.#.#.#",
    "#.#.....#...#...#...#.....#.#",
    "#.#.###.###.#.#.#.###.###.#.#",
    "#...#...#...........#...#...#",
    "#.#.#.#.#.#.#####.#.#.#.#.#.#",
    "#.........#.......#.........#",
    "#############################",
];

// Up, left, down, right. When two exits tie, the first one in this list wins.
let DX = [0, -1, 0, 1];
let DY = [-1, 0, 1, 0];

let HOME_X = [1, 27, 1, 27];
let HOME_Y = [1, 1, 9, 9];
let COLOUR = ["#ff5d6c", "#e46bff", "#4fe3ff", "#ffb340"];
let NAME = ["at player", "4 ahead", "mirrored", "shy"];

// A walker sits on tile (x, y), heading (dx, dy), and has covered t of the way to the next tile.
struct Walker { x: i64 = 0, y: i64 = 0, dx: i64 = 0, dy: i64 = 0, t: f64 = 0 }

struct World {
    hero: Walker = Walker { x: 14, y: 15 },
    chasers: Walker[4] = [Walker {}; 4],
    face_x: i64 = 0, face_y: i64 = -1,    // the way the player last moved
    want_x: i64 = 0, want_y: i64 = 0,     // the way the player wants to go next
    rng: i64 = 7,
    popped: f64[4] = [-9.0; 4],
    taken: bool[493] = [false; 493],      // coins, one per tile
}
var w = World {};

fn open(x: i64, y: i64) -> bool {
    if x < 0 || y < 0 || x >= COLS || y >= ROWS { return false; }
    return MAZE[y][x] == 46;
}

fn tile_x(g: Walker) -> f64 { return g.x as f64 + g.dx as f64 * g.t; }
fn tile_y(g: Walker) -> f64 { return g.y as f64 + g.dy as f64 * g.t; }

// The tile the player is on right now.
fn hero_tile() -> f64, f64 {
    let h = w.hero;
    let near = round(h.t);
    return h.x as f64 + h.dx as f64 * near, h.y as f64 + h.dy as f64 * near;
}

// Where chaser i is aiming. This is the whole difference between them.
fn target(i: i64, same: bool) -> f64, f64 {
    let hx, hy = hero_tile();
    if same || i == 0 { return hx, hy; }
    let fx = w.face_x as f64;
    let fy = w.face_y as f64;
    if i == 1 {
        // Four tiles ahead of the player: where the player will be, not where they are.
        return hx + fx * 4, hy + fy * 4;
    }
    if i == 2 {
        // Take the tile two ahead of the player, then mirror the first chaser through it.
        let px = hx + fx * 2;
        let py = hy + fy * 2;
        let a = w.chasers[0];
        return px * 2 - a.x as f64, py * 2 - a.y as f64;
    }
    // The shy one chases from far away but runs to its own corner once it gets close.
    let me = w.chasers[3];
    if hypot(hx - me.x as f64, hy - me.y as f64) > 8 { return hx, hy; }
    return 1.0, 15.0;
}

// The one rule: of the exits that are open and not straight back, take the one whose next tile
// is closest to the target.
fn choose(g: Walker&, tx: f64, ty: f64) {
    var best = -1;
    var best_d = 1000000.0;
    for k in 4 {
        let nx = g.x + DX[k];
        let ny = g.y + DY[k];
        if !open(nx, ny) { continue; }
        if DX[k] == -g.dx && DY[k] == -g.dy && (g.dx != 0 || g.dy != 0) { continue; }
        let d = (nx - tx) * (nx - tx) + (ny - ty) * (ny - ty);
        if d < best_d {
            best_d = d;
            best = k;
        }
    }
    if best < 0 {
        // A dead end: the only way out is back.
        g.dx = -g.dx;
        g.dy = -g.dy;
        return;
    }
    g.dx = DX[best];
    g.dy = DY[best];
}

fn reset_world() {
    w = World {};
    for i in 4 {
        w.chasers[i] = Walker { x: HOME_X[i], y: HOME_Y[i] };
        var c .= w.chasers[i];
        choose(c, 14.0, 15.0);
    }
}

// With nobody playing, the player wanders: at each junction a fixed pseudo-random pick.
fn wander(h: Walker) {
    var count = 0;
    var picks = [0, 0, 0, 0];
    for k in 4 {
        if open(h.x + DX[k], h.y + DY[k]) && !(DX[k] == -h.dx && DY[k] == -h.dy) {
            picks[count] = k;
            count = count + 1;
        }
    }
    if count == 0 { return; }
    w.rng = (w.rng * 1103 + 12345) % 65537;
    let k = picks[(w.rng / 7) % count];
    w.want_x = DX[k];
    w.want_y = DY[k];
}

fn step(ctrl: Pad, same: bool) {
    var h .= w.hero;
    if playing() {
        if ctrl.x > 0.5 { w.want_x = 1; w.want_y = 0; }
        if ctrl.x < -0.5 { w.want_x = -1; w.want_y = 0; }
        if ctrl.y > 0.5 { w.want_x = 0; w.want_y = 1; }
        if ctrl.y < -0.5 { w.want_x = 0; w.want_y = -1; }
    } else if h.dx == 0 && h.dy == 0 {
        wander(h);
    }
    // Turning straight back is allowed at any moment.
    if h.t > 0 && w.want_x == -h.dx && w.want_y == -h.dy && (h.dx != 0 || h.dy != 0) {
        h.x = h.x + h.dx;
        h.y = h.y + h.dy;
        h.dx = w.want_x;
        h.dy = w.want_y;
        h.t = 1.0 - h.t;
    }
    if h.dx == 0 && h.dy == 0 && open(h.x + w.want_x, h.y + w.want_y) {
        h.dx = w.want_x;
        h.dy = w.want_y;
    }
    if h.dx != 0 || h.dy != 0 {
        h.t += HERO_SPEED * STEP / TILE;
        if h.t >= 1 {
            h.x = h.x + h.dx;
            h.y = h.y + h.dy;
            h.t -= 1;
            if !playing() { wander(h); }
            if (w.want_x != 0 || w.want_y != 0) && open(h.x + w.want_x, h.y + w.want_y) {
                h.dx = w.want_x;
                h.dy = w.want_y;
            } else if !open(h.x + h.dx, h.y + h.dy) {
                h.dx = 0;
                h.dy = 0;
                h.t = 0;
            }
        }
        if h.dx != 0 || h.dy != 0 { w.face_x = h.dx; w.face_y = h.dy; }
    }

    w.taken[h.y * COLS + h.x] = true;

    let hx = tile_x(h);
    let hy = tile_y(h);
    for i in 4 {
        var c .= w.chasers[i];
        c.t += CHASER_SPEED * STEP / TILE;
        if c.t >= 1 {
            c.x = c.x + c.dx;
            c.y = c.y + c.dy;
            c.t -= 1;
            let tx, ty = target(i, same);
            choose(c, tx, ty);
        }
        // Caught: that chaser goes back to its start.
        if hypot(tile_x(c) - hx, tile_y(c) - hy) < 1.0 {
            w.chasers[i] = Walker { x: HOME_X[i], y: HOME_Y[i] };
            var home .= w.chasers[i];
            choose(home, hx, hy);
            w.popped[i] = sim_time();
        }
    }
}

// ---- drawing ----

fn px_of(tx: f64) -> f64 { return OX + (tx + 0.5) * TILE; }
fn py_of(ty: f64) -> f64 { return OY + (ty + 0.5) * TILE; }

let WALL = 3.4;

// Is this tile a wall that has a corridor on the side (dx, dy)?
fn rim(x: i64, y: i64, dx: i64, dy: i64) -> bool {
    return x >= 0 && y >= 0 && x < COLS && y < ROWS && !open(x, y) && open(x + dx, y + dy);
}

fn draw_maze() {
    shape3(BLOCK, 80, 45, -3.2, 460, 340, 2, "#0b0d2a", GRAIN);
    shape3(BLOCK, OX + COLS * TILE / 2, OY + ROWS * TILE / 2, -0.7, COLS * TILE + 4, ROWS * TILE + 4, 1.2, "#1b1f4d", METAL);
    // Walls, joined into long blocks where they run on.
    for y in ROWS {
        var from = 0;
        for x in COLS + 1 {
            if x < COLS && !open(x, y) { continue; }
            if x > from { shape3(BLOCK, OX + (from + x) * TILE / 2, py_of(y), WALL / 2 - 0.1, (x - from) * TILE, TILE, WALL, "#2f3cc0"); }
            from = x + 1;
        }
    }
    // A tube of light along every edge that faces a corridor.
    for side in 2 {
        let d = side * 2 - 1;
        for y in ROWS {
            var from = -1;
            for x in COLS + 1 {
                let on = rim(x, y, 0, d);
                if on && from < 0 { from = x; }
                if !on && from >= 0 {
                    let at = py_of(y) + d * 2.3;
                    rod3(OX + from * TILE + 0.2, at, WALL, OX + x * TILE - 0.2, at, WALL, 0.26, "#6f8bff", NEON);
                    from = -1;
                }
            }
        }
        for x in COLS {
            var from = -1;
            for y in ROWS + 1 {
                let on = rim(x, y, d, 0);
                if on && from < 0 { from = y; }
                if !on && from >= 0 {
                    let at = px_of(x) + d * 2.3;
                    rod3(at, OY + from * TILE + 0.2, WALL, at, OY + y * TILE - 0.2, WALL, 0.26, "#6f8bff", NEON);
                    from = -1;
                }
            }
        }
    }
}

// A chaser: a jelly with a wavy hem. Its eyes look the way it is heading.
fn draw_chaser(i: i64, x: f64, y: f64, dx: f64, dy: f64, flash: bool) {
    let c = if flash { "#ffffff" } else { COLOUR[i] };
    let t = sim_time();
    push3(x, y, 0.5 + 0.25 * sin(t * 6 + i), 0, 0, 0, 1.15);
    shape3(DRUM, 0, 0, 2.2, 4, 4, 2.6, c);
    shape3(BALL, 0, 0, 3.6, 4, 4, 4, c);
    for k in 6 {
        let a = k * PI / 3 + t * 2;
        shape3(BALL, 1.5 * cos(a), 1.5 * sin(a), 0.9 + 0.2 * sin(t * 12 + k * 2), 1.4, 1.4, 1.6, c);
    }
    // The eyes sit on the front and turn with the heading.
    push3(0, 0, 4, atan2(dy, dx));
    for e in 2 {
        let s = e * 2 - 1;
        shape3(BALL, 1.35, s * 0.85, 0.35, 1.3, 1.3, 1.7, "#ffffff");
        shape3(BALL, 1.85, s * 0.85, 0.45, 0.7, 0.8, 1, "#141a4a");
    }
    pop3();
    pop3();
}

// A row of beads, so a line reads as a line even when it crosses walls.
fn beads(ax: f64, ay: f64, bx: f64, by: f64, z: f64, color: const u8[:]) {
    let n = max(1.0, hypot(bx - ax, by - ay) / 3.2) as i64;
    let shift = (sim_time() * 1.6) % 1.0;
    for k in n {
        let u = (k + shift) / n;
        shape3(GEM, ax + (bx - ax) * u, ay + (by - ay) * u, z, 1.5, 1.5, 1.5, color, NEON);
    }
}

export "ghost-targeting" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let same = toggle("same");
    let lines = toggle("lines");
    let steps, reset = advance(time, dt, LOOP);
    if reset { reset_world(); }
    for s in steps {
        step(tick(Input {}), same);
    }

    // The view leans a little with the player.
    let h = w.hero;
    let hx = px_of(tile_x(h));
    let hy = py_of(tile_y(h));
    scene3(time, 0.05 * sin(time * 0.25), 1.08, 0.96, "#0b0f35", "#31206b", 80, 50, 0, 380);
    draw_maze();
    // Coins the player has not picked up yet.
    for y in ROWS {
        for x in COLS {
            if open(x, y) && !w.taken[y * COLS + x] { shape3(GEM, px_of(x), py_of(y), 1.4, 0.9, 0.9, 0.9, "#ffe9a8", NEON); }
        }
    }

    if lines {
        for i in 4 {
            let c = w.chasers[i];
            let tx, ty = target(i, same);
            // Keep the marker on the stage, even when the target lies outside the maze.
            let mx = clamp(px_of(tx), 2.5, 157.5);
            let my = clamp(py_of(ty), 0.0, 90.0);
            if i == 2 && !same {
                // Show the mirror: the first chaser, the tile ahead of the player, and the far side.
                let ax, ay = hero_tile();
                beads(px_of(w.chasers[0].x as f64), py_of(w.chasers[0].y as f64), mx, my, 5, COLOUR[2]);
                shape3(BALL, px_of(ax + w.face_x * 2.0), py_of(ay + w.face_y * 2.0), 5, 2.4, 2.4, 2.4, COLOUR[2], NEON);
            }
            if i == 3 && !same {
                let ax, ay = hero_tile();
                if hypot(ax - w.chasers[3].x as f64, ay - w.chasers[3].y as f64) <= 8 {
                    // Inside eight tiles it gives up and heads for its corner.
                    hoop3(px_of(w.chasers[3].x as f64), py_of(w.chasers[3].y as f64), 5, 8 * TILE, 0.3, COLOUR[3], NEON);
                }
            }
            beads(px_of(tile_x(c)), py_of(tile_y(c)), mx, my, 5.4 + i * 0.5, COLOUR[i]);
            // The target tile itself, with a pin above it.
            let size = if same { 4.8 + i * 0.7 } else { 4.8 };
            for k in 2 {
                let s = (k * 2 - 1) * size / 2;
                rod3(mx - size / 2, my + s, WALL + 0.6, mx + size / 2, my + s, WALL + 0.6, 0.42, COLOUR[i], NEON);
                rod3(mx + s, my - size / 2, WALL + 0.6, mx + s, my + size / 2, WALL + 0.6, 0.42, COLOUR[i], NEON);
            }
            if !same { shape3(CONE, mx, my, 9 + sin(time * 5 + i), 2.8, 2.8, 4, COLOUR[i], NEON, 0, PI); }
        }
    }

    // The player: a golden robot, with a cone showing which way it faces.
    push3(hx, hy, 0, atan2(w.face_y as f64, w.face_x as f64) - PI / 2, 0, 0, 0.44);
    bot3(sim_time() * 12, "#ffc12e");
    pop3();
    shape3(CONE, hx + w.face_x * 3.6, hy + w.face_y * 3.6, 2, 1.6, 1.6, 2.4, "#fff0a8", NEON, 0, -(w.face_y as f64) * PI / 2, (w.face_x as f64) * PI / 2);
    hoop3(hx, hy, 0.3, 2.6, 0.22, "#ffd447", NEON);

    for i in 4 {
        let c = w.chasers[i];
        let age = sim_time() - w.popped[i];
        draw_chaser(i, px_of(tile_x(c)), py_of(tile_y(c)), c.dx as f64, c.dy as f64, age < 0.15);
    }
    finish3();

    // Legend.
    opacity(0.85);
    round_rect(3, 88.6, 154, 9, 2.4, "#0a0c26");
    opacity(1);
    for i in 4 {
        let x = 9 + i * 38.0;
        ell(x + 1.8, 93, 1.8, 1.8, COLOUR[i]);
        rect(x, 93, 3.6, 2, COLOUR[i]);
        label(if same { "at player" } else { NAME[i] }, x + 6, 91.3, if same { "#8f95c4" } else { WHITE }, 3.6);
    }
}
