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
let NAME = ["CHASE", "AHEAD", "MIRROR", "SHY"];

// A walker sits on tile (x, y), heading (dx, dy), and has covered t of the way to the next tile.
struct Walker { x: i64 = 0, y: i64 = 0, dx: i64 = 0, dy: i64 = 0, t: f64 = 0 }

struct World {
    hero: Walker = Walker { x: 14, y: 15 },
    chasers: Walker[4] = [Walker {}; 4],
    face_x: i64 = 0, face_y: i64 = -1,    // the way the player last moved
    want_x: i64 = 0, want_y: i64 = 0,     // the way the player wants to go next
    rng: i64 = 7,
    popped: f64[4] = [-9.0; 4],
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

let FONT_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 .:-/";
let FONT = [11245, 27566, 14627, 27502, 31143, 31140, 14699, 23533, 29847, 4714, 23469, 18727, 24557, 27501, 11114, 27556, 11123, 27565, 14478, 29842, 23407, 23402, 23549, 23213, 23186, 29351, 31599, 11415, 25255, 25230, 23497, 31118, 14831, 29330, 31727, 31694, 0, 2, 1040, 448, 4772];

fn glyph(code: u8, x: f64, y: f64, color: const u8[:]) {
    for k in 0..FONT_CHARS.len {
        if FONT_CHARS[k] == code {
            for dot in 15 {
                if (FONT[k] / (1 << (14 - dot))) % 2 == 1 {
                    rect(x + dot % 3, y + dot / 3, 1, 1, color);
                }
            }
        }
    }
}

fn write(text: const u8[:], x: f64, y: f64, color: const u8[:]) {
    for n in 0..text.len { glyph(text[n], x + n * 4, y, color); }
}

// A one-unit line is thick on this stage, so draw hairlines at half scale.
fn hairline(x1: f64, y1: f64, x2: f64, y2: f64, color: const u8[:], dash: f64 = 0.0, gap: f64 = 0.0) {
    save();
    scale(0.5, 0.5);
    line(x1 * 2, y1 * 2, x2 * 2, y2 * 2, color, dash, gap);
    restore();
}

fn px_of(tx: f64) -> f64 { return OX + (tx + 0.5) * TILE; }
fn py_of(ty: f64) -> f64 { return OY + (ty + 0.5) * TILE; }

fn square(x: f64, y: f64, r: f64, color: const u8[:]) {
    quad(x - r, y - r, x + r, y - r, x + r, y + r, x - r, y + r, color);
}

fn draw_maze() {
    rect(OX, OY, COLS * TILE, ROWS * TILE, "#0d0f26");
    for ty in ROWS {
        for tx in COLS {
            if open(tx, ty) { continue; }
            let x = OX + tx * TILE;
            let y = OY + ty * TILE;
            rect(x, y, TILE, TILE, "#1a2058");
            // A bright edge wherever the wall meets a corridor.
            if open(tx, ty - 1) { rect(x, y, TILE, 1, "#5967e8"); }
            if open(tx, ty + 1) { rect(x, y + TILE - 1, TILE, 1, "#5967e8"); }
            if open(tx - 1, ty) { rect(x, y, 1, TILE, "#5967e8"); }
            if open(tx + 1, ty) { rect(x + TILE - 1, y, 1, TILE, "#5967e8"); }
        }
    }
}

fn draw_chaser(i: i64, x: f64, y: f64, dx: f64, dy: f64, flash: bool) {
    square(x, y, 2.2, if flash { WHITE } else { COLOUR[i] });
    // Eyes look the way it is heading.
    for e in 2 {
        let ex = x - 1.0 + e * 2.0 + dx * 0.5;
        let ey = y - 0.4 + dy * 0.5;
        ell(ex, ey, 0.85, 0.95, WHITE);
        ell(ex + dx * 0.3, ey + dy * 0.3, 0.45, 0.45, INK);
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

    rect(0, 0, 160, 100, "#06071a");
    draw_maze();

    if lines {
        for i in 4 {
            let c = w.chasers[i];
            let tx, ty = target(i, same);
            // Keep the marker on the stage, even when the target lies outside the maze.
            let mx = clamp(px_of(tx), 2.5, 157.5);
            let my = clamp(py_of(ty), 2.5, 87.5);
            if i == 2 && !same {
                // Show the mirror: the first chaser, the tile ahead of the player, and the far side.
                let hx, hy = hero_tile();
                let ax = px_of(w.chasers[0].x as f64);
                let ay = py_of(w.chasers[0].y as f64);
                hairline(ax, ay, mx, my, COLOUR[2], 1.5, 1.5);
                let ahead_x = px_of(hx + w.face_x * 2.0);
                let ahead_y = py_of(hy + w.face_y * 2.0);
                ell(ahead_x, ahead_y, 1.1, 1.1, COLOUR[2]);
            }
            if i == 3 && !same {
                let hx, hy = hero_tile();
                if hypot(hx - w.chasers[3].x as f64, hy - w.chasers[3].y as f64) <= 8 {
                    // Inside eight tiles it gives up and heads for its corner.
                    ring(px_of(w.chasers[3].x as f64), py_of(w.chasers[3].y as f64), 8 * TILE, COLOUR[3], 1.5, 2.5);
                }
            }
            hairline(px_of(tile_x(c)), py_of(tile_y(c)), mx, my, COLOUR[i], 1.5, 1.5);
            opacity(0.4);
            square(mx, my, 2.5, COLOUR[i]);
            opacity(1);
            save();
            scale(0.5, 0.5);
            box((mx - 2.5) * 2, (my - 2.5) * 2, 10, 10, COLOUR[i]);
            restore();
        }
    }

    // The player: a gold disc with a tick showing which way it faces.
    let h = w.hero;
    let hx = px_of(tile_x(h));
    let hy = py_of(tile_y(h));
    ell(hx, hy, 2.4, 2.4, GOLD);
    ell(hx + w.face_x * 1.2, hy + w.face_y * 1.2, 0.8, 0.8, "#7a4a1a");

    for i in 4 {
        let c = w.chasers[i];
        draw_chaser(i, px_of(tile_x(c)), py_of(tile_y(c)), c.dx as f64, c.dy as f64,
                    sim_time() - w.popped[i] < 0.15);
    }

    // Legend.
    for i in 4 {
        let x = 7.0 + i * 38.0;
        square(x + 2, 93, 2.2, COLOUR[i]);
        write(NAME[i], x + 7, 91, if same { "#707590" } else { WHITE });
    }
}
