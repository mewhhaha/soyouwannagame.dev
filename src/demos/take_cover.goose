namespace take_cover_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// Cover belongs to a side of a tile, not to the soldier. It only counts against a shot that comes
// from that side, so the way to beat it is to walk around it.

let LOOP = 24.0;
let S = 12.0;            // the size of a tile
let COLS = 13;
let ROWS = 8;
let AIM = 65.0;

// The soldier's tile, and what stands on its four sides: 0 nothing, 1 low, 2 tall.
let ME_X = 6;
let ME_Y = 4;
struct World { x: i64 = 1, y: i64 = 4, sx: f64 = 1, sy: f64 = 4, walk: f64 = 0, face: f64 = 0, shot: f64 = -9, wait: f64 = 2.0, hits: i64 = 0, misses: i64 = 0, seed: i64 = 7, hit: bool = false, side: i64 = 0 }
var w = World {};

// Crates on the board: column, row, and whether they are tall.
let CRATES = [[5, 4, 2], [6, 3, 1], [3, 1, 1], [9, 6, 2], [10, 2, 1], [2, 6, 2]];
fn crate_at(x: i64, y: i64) -> i64 {
    for c in CRATES { if c[0] == x && c[1] == y { return c[2]; } }
    return 0;
}

struct Odds { cover: i64, chance: f64, side_x: i64, side_y: i64 }
// Look at the one or two sides that face the shooter. The best cover among them counts.
fn odds(fx: i64, fy: i64, flanks: bool) -> Odds {
    var best = Odds { 0, AIM, 0, 0 };
    let dx = fx - ME_X;
    let dy = fy - ME_Y;
    for i in 4 {
        let sx = [1, -1, 0, 0][i];
        let sy = [0, 0, 1, -1][i];
        // A side faces the shooter when the shot comes in at 45 degrees or less to it.
        let toward = dx * sx + dy * sy;
        let across = abs(dx * sy + dy * sx);
        if flanks && (toward <= 0 || toward < across) { continue; }
        let c = crate_at(ME_X + sx, ME_Y + sy);
        if c > best.cover { best = Odds { c, AIM - 20 * c, sx, sy }; }
    }
    return best;
}

fn step(ctrl: Pad, was: Input, flanks: bool) {
    // One tile for each press.
    if hypot(w.sx - w.x, w.sy - w.y) < 0.12 {
        var nx = w.x;
        var ny = w.y;
        if ctrl.x != 0 { nx += ctrl.x as i64; } else if ctrl.y != 0 { ny += ctrl.y as i64; }
        let free = nx >= 0 && nx < COLS && ny >= 0 && ny < ROWS && crate_at(nx, ny) == 0 && !(nx == ME_X && ny == ME_Y);
        if free && (nx != w.x || ny != w.y) { w.x = nx; w.y = ny; }
    }
    let dx = w.x - w.sx;
    let dy = w.y - w.sy;
    let d = hypot(dx, dy);
    if d > 0.001 {
        let pace = min(d, 3.6 * STEP);
        w.sx += dx / d * pace; w.sy += dy / d * pace; w.walk += pace * S;
    }
    let to = if d > 0.05 { atan2(dy, dx) } else { atan2(ME_Y - w.sy, ME_X - w.sx) };
    w.face += angle_delta(w.face, to) * 10 * STEP;
    w.wait -= STEP;
    if d < 0.01 && w.wait <= 0 && sim_time() - w.shot > 1.6 {
        w.shot = sim_time();
        w.wait = 2.0;
        w.hit = roll_dice(w.seed) * 100 < odds(w.x, w.y, flanks).chance;
        if w.hit { w.hits += 1; } else { w.misses += 1; }
    }
}

// The raider's walk: shoot at the tall crate, then the low one, then come round behind.
let WALK = [[3.6, 1, 4], [4.0, 1, 3], [4.4, 1, 2], [4.8, 1, 1], [5.2, 1, 0], [5.6, 2, 0], [6.0, 3, 0], [6.4, 4, 0], [6.8, 5, 0], [7.2, 6, 0], [11.0, 7, 0], [11.4, 8, 0], [11.8, 9, 0], [12.2, 10, 0], [12.6, 11, 0], [13.0, 11, 1], [13.4, 11, 2], [13.8, 11, 3], [14.2, 11, 4], [18.4, 11, 5], [18.8, 11, 6], [19.2, 11, 7], [19.6, 10, 7], [20.0, 9, 7], [20.4, 8, 7], [20.8, 7, 7], [21.2, 6, 7]];
fn pilot(t: f64) -> Input {
    for k in WALK {
        if t >= k[0] && t < k[0] + 0.4 {
            return Input { x: clamp(k[1] - w.x, -1.0, 1.0), y: clamp(k[2] - w.y, -1.0, 1.0) };
        }
    }
    return Input {};
}

fn at_x(c: f64) -> f64 { return 80 + (c - 6) * S; }
fn at_y(r: f64) -> f64 { return 54 + (r - 3.5) * S; }

fn shield3(x: f64, y: f64, z: f64, yaw: f64, kind: i64, on: bool) {
    let c = if !on { "#ff4b5c" } else if kind == 2 { "#5fe0ff" } else { "#ffd24a" };
    push3(x, y, z, yaw);
    shape3(CUBE, 0, 0, 3.4, 0.5, 5.4, 4.6, c, NEON);
    shape3(WEDGE, 0, 0, 0.6, 5.6, 6, 0.5, c, NEON, 0, 0, PI / 2);
    if kind == 1 { shape3(CUBE, 0.1, 0, 4.4, 0.6, 5.6, 2.9, "#23263f"); }
    pop3();
}

export "take-cover" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let flanks = toggle("flanks");
    let shown = toggle("shields");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { let was = clock.prev; step(tick(pilot(sim_time())), was, flanks); }
    let t = sim_time();
    scene3(t, -0.34, 0.86, 1.02, "#1f2e4a", "#33506b", 80, 53, 0, 420);
    shape3(BLOCK, 80, 50, -9, 600, 500, 6, "#3d5f58", GRAIN);
    paving3(at_x(-0.5), at_y(-0.5), COLS * S, ROWS * S, S, "#8fa39c", "#83978f", "#9aada5");
    // Containers and lamps around the yard.
    for i in 6 {
        let x = -14 + i * 40.0;
        let c = ["#d8604c", "#3f86c4", "#e0a13c"][i % 3];
        shape3(BLOCK, x, -14, 5, 36, 16, 18, c, METAL);
        for k in 9 { shape3(CUBE, x - 16 + k * 4.0, -5.8, 5, 1, 0.6, 15, "#2b3550"); }
        if i % 2 == 0 { shape3(BLOCK, x + 6, -15, 22, 30, 14, 16, ["#4aa36c", "#d8604c", "#3f86c4"][(i / 2) % 3], METAL); }
    }
    for c in CRATES {
        let x = at_x(c[0]);
        let y = at_y(c[1]);
        if c[2] == 2 { crate3(x, y, 0, 10); crate3(x + 0.5, y - 0.3, 10, 8.4, 0.2); } else { for k in 3 { shape3(ROUND, x, y + k * 3.4 - 3.4, 1.6, 10, 3.4, 3, "#c9b483", GRAIN); shape3(ROUND, x, y + k * 3 - 3, 4.4, 9, 3, 2.8, "#d6c293", GRAIN); } }
    }
    let o = odds(w.x, w.y, flanks);
    // Every tile shows what a shot from there would find.
    if shown {
        for i in COLS * ROWS {
            let c = i % COLS;
            let r = i / COLS;
            if crate_at(c, r) != 0 || (c == ME_X && r == ME_Y) { continue; }
            let k = odds(c, r, flanks).cover;
            shape3(CUBE, at_x(c), at_y(r), 0.05, S * 0.86, S * 0.86, 0.3, if k == 2 { "#5b9fb4" } else if k == 1 { "#b3a062" } else { "#a8646a" });
        }
    }
    let mx = at_x(ME_X);
    let my = at_y(ME_Y);
    // Both sides of the soldier's tile that have cover carry a shield.
    if shown {
        shield3(mx - S * 0.46, my, 9, PI, 2, o.cover == 2);
        shield3(mx, my - S * 0.46, 7, -PI / 2, 1, o.cover == 1);
    }
    let rx = at_x(w.sx);
    let ry = at_y(w.sy);
    let since = t - w.shot;
    var p = Pose {};
    p.sink = 1.7; p.lean = 0.3;
    p.left = 1; p.right = 1; p.lx = 4.2; p.ly = -0.4; p.lz = 4.4; p.rx = 2.4; p.ry = 1; p.rz = 3.6;
    let hurt = if w.hit && since > 0.2 && since < 0.5 { 1.0 } else { 0.0 };
    push3(mx - hurt * 1.4 * cos(atan2(ry - my, rx - mx)), my, 0, atan2(ry - my, rx - mx), 0, -0.3 * hurt, 0.78);
    traveller3(p, if hurt > 0 { "#ffffff" } else { "#3f86ff" }, "#f4f6ff", "#3a2a4a");
    push3(3, 0.4, 10.4); rod3(0, 0, 0, 6, 0, 0, 0.7, "#2a3048", METAL); shape3(BLOCK, -1, 0, -0.4, 4, 1.4, 2, "#dfe6f2"); pop3();
    pop3();
    // The raider.
    var q = Pose {};
    q.phase = w.walk / STEP_LEN; q.stride = if hypot(w.x - w.sx, w.y - w.sy) > 0.02 { 1.0 } else { 0.0 };
    q.left = 1; q.right = 1; q.lx = 4.6; q.ly = -0.4; q.lz = 4.6; q.rx = 2.4; q.ry = 1; q.rz = 3.8;
    push3(rx, ry, 0, w.face, 0, 0, 0.84);
    traveller3(q, "#c9384e", "#2a2036", "#2a2036");
    push3(4, 0.2, 10.6); rod3(0, 0, 0, 7 - max(0.0, 1 - since * 6) * 2, 0, 0, 0.8, "#2a2036", METAL); pop3();
    pop3();
    if since < 0.3 {
        // The shot: into the crate, past the soldier, or home.
        let u = min(since / 0.12, 1.0);
        let ex = if w.hit { mx } else if o.cover > 0 { mx + o.side_x * S * 0.9 } else { mx + (mx - rx) * 0.7 + 4 };
        let ey = if w.hit { my } else if o.cover > 0 { my + o.side_y * S * 0.9 } else { my + (my - ry) * 0.7 + 5 };
        rod3(rx + (ex - rx) * max(u - 0.4, 0.1), ry + (ey - ry) * max(u - 0.4, 0.1), 9, rx + (ex - rx) * u, ry + (ey - ry) * u, 9, 0.6, "#fff0a0", NEON);
        if since > 0.1 { burst3(ex, ey, 8, (since - 0.1) / 0.3, 8, if w.hit { "#ff5d6c" } else { "#ffd98a" }); }
    }
    if shown { for i in 1..16 { let u = i / 16.0; shape3(BALL, rx + (mx - rx) * u, ry + (my - ry) * u, 9, 0.8, 0.8, 0.8, if o.cover == 0 { "#ff5d6c" } else { "#ffffff" }, NEON); } }
    finish3();
    let sx = screen3(0, rx, ry, 17);
    let sy = max(screen3(1, rx, ry, 17), 25);
    round_rect(sx - 11, sy - 11, 22, 10, 3, PANEL_INK);
    label_number(o.chance, 0, sx + 3.4, sy - 9.2, if o.chance > 50 { "#ff8d98" } else { "#7df7a8" }, 6.6, 2);
    label("%", sx + 4.2, sy - 8.4, "#c9d2f4", 5);
    if since > 0.12 && since < 1.0 { floating(if w.hit { "HIT" } else { "MISS" }, screen3(0, mx, my, 16), screen3(1, mx, my, 16) - since * 6, if w.hit { "#ff8d98" } else { "#ffffff" }, 4.6); }
    plate(if o.cover == 2 { "TALL COVER -40" } else if o.cover == 1 { "LOW COVER -20" } else { "FLANKED" }, 4, 3, 54, if o.cover == 0 { "#ff8d98" } else if o.cover == 2 { "#8fe8ff" } else { "#ffe27a" });
    counter("HITS", w.hits, 98, 3, 27, "#ff8d98");
    counter("MISSES", w.misses, 127, 3, 30, "#7df7a8");
}
