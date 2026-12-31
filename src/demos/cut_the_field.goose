namespace cut_the_field_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// A closed line splits the open field in two. Which half is yours? Fill outward from the enemy:
// every open square the fill can't reach belongs to you.

let LOOP = 23.0;
let COLS = 32;
let ROWS = 18;
let ALL = 576;
let S = 4.7;

struct World { cell: u8[576] = [0; 576], when: f32[576] = [-9; 576], x: i64 = 0, y: i64 = 9, sx: f64 = 0, sy: f64 = 9, wait: f64 = 0, ex: f64 = 20, ey: f64 = 8, vx: f64 = 1, vy: f64 = 0.7, tail: f64[2][14] = [[20.0, 8.0]; 14], tick: f64 = 0, drawing: bool = false, hx: i64 = 0, hy: i64 = 9, got: i64 = 0, cuts: i64 = 0, hurt: f64 = -9, lost: i64 = 0, seed: i64 = 3, leg: i64 = 0, dir: i64[2] = [0, 0] }
var w = World {};
// Cells: 0 open, 1 mine, 2 the line being drawn.
fn at(x: i64, y: i64) -> u8 { if x < 0 || y < 0 || x >= COLS || y >= ROWS { return 1; } return w.cell[y * COLS + x]; }
fn at_x(c: f64) -> f64 { return 80 + (c - 15.5) * S; }
fn at_y(r: f64) -> f64 { return 55 + (r - 8.5) * S; }

fn start() {
    w = World {};
    for i in ALL { let x = i % COLS; let y = i / COLS; if x == 0 || y == 0 || x == COLS - 1 || y == ROWS - 1 { w.cell[i] = 1; } }
}

fn close_line(by_enemy: bool) {
    let now = sim_time();
    // Mark everything the enemy can still reach. Sweep until nothing changes.
    var seen = [false; 576];
    var from = (w.ey + 0.5) as i64 * COLS + (w.ex + 0.5) as i64;
    seen[from] = true;
    var again = true;
    while again {
        again = false;
        for i in ALL {
            if seen[i] || w.cell[i] != 0 { continue; }
            if seen[i - 1] || seen[i + 1] || seen[i - COLS] || seen[i + COLS] { seen[i] = true; again = true; }
        }
        for n in ALL {
            let i = ALL - 1 - n;
            if seen[i] || w.cell[i] != 0 { continue; }
            if seen[i - 1] || seen[i + 1] || seen[i - COLS] || seen[i + COLS] { seen[i] = true; again = true; }
        }
    }
    var a = 0;
    var b = 0;
    for i in ALL { if w.cell[i] == 0 { if seen[i] { a += 1; } else { b += 1; } } }
    // The other rule takes the smaller half and doesn't care who is in it.
    let flip = !by_enemy && b > a;
    for i in ALL {
        if w.cell[i] == 2 || (w.cell[i] == 0 && seen[i] == flip) {
            w.cell[i] = 1; w.got += 1;
            w.when[i] = (now + 0.02 * hypot(i % COLS - w.x * 1.0, i / COLS - w.y * 1.0)) as f32;
        }
    }
    w.cuts += 1;
}

fn drop_line() {
    for i in ALL { if w.cell[i] == 2 { w.cell[i] = 0; } }
    w.x = w.hx; w.y = w.hy; w.drawing = false; w.hurt = sim_time(); w.lost += 1;
}

fn step(ctrl: Pad, speed: f64, by_enemy: bool) {
    let now = sim_time();
    // The spark wanders and bounces off anything that isn't open.
    let old = [w.ex, w.ey];
    let k = speed * STEP;
    let turn = 0.9 * sin(now * 1.7) * STEP;
    let vx = w.vx * cos(turn) - w.vy * sin(turn);
    let vy = w.vx * sin(turn) + w.vy * cos(turn);
    let n = hypot(vx, vy);
    w.vx = vx / n; w.vy = vy / n;
    let hit_x = at((w.ex + w.vx * k + 0.5 + 0.7 * (if w.vx > 0 { 1.0 } else { -1.0 })) as i64, (w.ey + 0.5) as i64);
    let hit_y = at((w.ex + 0.5) as i64, (w.ey + w.vy * k + 0.5 + 0.7 * (if w.vy > 0 { 1.0 } else { -1.0 })) as i64);
    if (hit_x == 2 || hit_y == 2) && now - w.hurt > 1 { drop_line(); }
    if hit_x != 0 { w.vx = -w.vx; } else { w.ex += w.vx * k; }
    if hit_y != 0 { w.vy = -w.vy; } else { w.ey += w.vy * k; }
    w.tick += STEP;
    if w.tick > 0.05 { w.tick -= 0.05; for i in 13 { w.tail[13 - i] = w.tail[12 - i]; } w.tail[0] = [w.ex, w.ey]; }
    w.sx += clamp(w.x - w.sx, -13 * STEP, 13 * STEP);
    w.sy += clamp(w.y - w.sy, -13 * STEP, 13 * STEP);
    w.wait -= STEP;
    if w.wait > 0 || now - w.hurt < 0.6 { return; }
    let dx = ctrl.x as i64;
    let dy = if dx != 0 { 0 } else { ctrl.y as i64 };
    if dx == 0 && dy == 0 { return; }
    let nx = w.x + dx;
    let ny = w.y + dy;
    if nx < 0 || ny < 0 || nx >= COLS || ny >= ROWS || at(nx, ny) == 2 { return; }
    w.wait = 0.085; w.dir = [dx, dy];
    if at(nx, ny) == 0 {
        if !w.drawing { w.drawing = true; w.hx = w.x; w.hy = w.y; }
        w.cell[ny * COLS + nx] = 2; w.when[ny * COLS + nx] = now as f32;
    }
    w.x = nx; w.y = ny;
    if w.drawing && at(nx, ny) == 1 { w.drawing = false; close_line(by_enemy); }
}

// Corners the replay walks to, one after the other.
let PATH = [[0, 13], [8, 13], [8, 17], [15, 17], [15, 12], [23, 12], [23, 17], [31, 17], [31, 5], [26, 5], [26, 0], [12, 0], [12, 5], [0, 5], [0, 9], [12, 9], [12, 5], [18, 5], [18, 0]];
fn pilot(t: f64) -> Input {
    if t < 0.8 || w.leg > PATH.len as i64 { return Input {}; }
    // The last cut waits until the spark is in the narrow part, and shuts it in there.
    if w.leg == PATH.len as i64 {
        if w.x > 14 && !w.drawing { return Input { x: -1, .. }; }
        if t < 18.5 && at(w.x, w.y + 1) == 0 { return Input {}; }
        return Input { y: 1, .. };
    }
    let p = PATH[w.leg];
    if w.x == p[0] && w.y == p[1] { w.leg += 1; return Input {}; }
    if w.x != p[0] { return Input { x: if p[0] > w.x { 1.0 } else { -1.0 }, .. }; }
    return Input { y: if p[1] > w.y { 1.0 } else { -1.0 }, .. };
}

export "cut-the-field" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let speed = number_control("speed", 9);
    let by_enemy = toggle("enemy");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); }
    for i in steps { step(tick(pilot(sim_time())), speed, by_enemy); }
    let t = sim_time();
    scene3(t, 0, 1.0, 1.0, "#2a1a4a", "#55306a", 80, 54, 0, 420);
    shape3(BLOCK, 80, 50, -9, 700, 600, 8, "#3a2560", GRAIN);
    shape3(BLOCK, 80, 55, -4, COLS * S + 5, ROWS * S + 5, 5.4, "#7a4a34", GRAIN);
    shape3(BLOCK, 80, 55, -1.4, COLS * S, ROWS * S, 1.2, "#3a3466", GRAIN);
    for i in ALL {
        let c = i % COLS;
        let r = i / COLS;
        let x = at_x(c);
        let y = at_y(r);
        let u = t - w.when[i];
        if w.cell[i] == 0 { if (c + r) % 2 == 0 { shape3(CUBE, x, y, -0.75, S, S, 0.2, "#443d78"); } continue; }
        if w.cell[i] == 2 { shape3(BLOCK, x, y, 0.6, S * 0.8, S * 0.8, 2.6, "#ffb93f", NEON); continue; }
        // Land that has just been won pops up as a garden.
        let grow = if u < 0 { 0.0 } else { min(1.0, u * 4) + 0.5 * sin(min(1.0, u * 4) * PI) };
        shape3(BLOCK, x, y, -1 + 1.6 * grow, S - 0.1, S - 0.1, 3, if (c + r) % 2 == 0 { "#8bd45c" } else { "#7ecb52" }, GRAIN);
        if grow < 0.9 { continue; }
        let k = scenic_seed(i * 7.0);
        if c == 0 || r == 0 || c == COLS - 1 || r == ROWS - 1 { if (c + r) % 4 == 0 { rod3(x, y, 1.6, x, y, 5, 1, "#fff6e6"); } continue; }
        if k < 0.07 { leafy3(x, y, 2, 0.42, (k * 99) as i64 % 3); }
        else if k < 0.3 { shape3(BALL, x, y, 3, 2.2, 2.2, 1.8, ["#ff6f9a", "#ffd24a", "#ffffff", "#b98cff"][(k * 971) as i64 % 4]); }
    }
    // The spark and its ribbon.
    for i in 13 {
        let a = w.tail[i];
        let b = w.tail[i + 1];
        let s = 6.5 * sin(t * 5 + i * 0.3);
        let c = cos(t * 1.1 + i * 0.22);
        let d = sin(t * 1.1 + i * 0.22);
        rod3(at_x(a[0]) - s * c, at_y(a[1]) - s * d * 0.8, 3, at_x(a[0]) + s * c, at_y(a[1]) + s * d * 0.8, 5, 0.9, ["#ff4bd0", "#8a5cff", "#4fc8ff"][i % 3], NEON);
        let _ = b;
    }
    shape3(GEM, at_x(w.ex), at_y(w.ey), 5, 7, 7, 7, "#fff0ff", NEON, t * 4);
    let run = abs(w.x - w.sx) + abs(w.y - w.sy) > 0.05;
    var p = Pose {};
    p.phase = t * 3; p.stride = if run { 1.0 } else { 0.0 };
    push3(at_x(w.sx), at_y(w.sy), 2, atan2(w.dir[1] * 1.0, w.dir[0] * 1.0 + 0.001), 0, 0, 0.95);
    traveller3(p, "#ff4b5c", "#ffd24a", "#5a3428");
    pop3();
    if t - w.hurt < 0.7 { burst3(at_x(w.x), at_y(w.y), 6, (t - w.hurt) / 0.7, 20, "#ff5d6c", 18); }
    finish3();
    counter("YOURS %", w.got * 100.0 / (30 * 16), 4, 3, 42, "#7df7a8");
    counter("CUTS", w.cuts, 50, 3, 28);
    counter("LINES LOST", w.lost, 110, 3, 46, if w.lost > 0 { "#ff8d98" } else { "#c9d2f4" });
}
