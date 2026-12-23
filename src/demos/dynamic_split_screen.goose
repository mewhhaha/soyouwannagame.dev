namespace dynamic_split_screen_lesson;
import stage;
import kit;
import std;
import math;

// Two players, one screen. While they are close the camera sits between them. When they are
// too far apart, the screen splits along a line at right angles to the line between them,
// and each half follows its own player.

let LOOP = 16.0;
let WW = 400.0;       // the world is 400 x 260
let WH = 260.0;
let CX = 80.0;        // the middle of the screen
let CY = 50.0;
let SPEED = 50.0;

struct Guy { x: f64 = 0, y: f64 = 0, dir: f64 = 0 }
struct World { a: Guy = Guy { x: 330, y: 130, dir: -1.5 }, b: Guy = Guy { x: 340, y: 139, dir: -1.5 } }
var w = World {};

struct Rock { x: f64, y: f64, r: f64, tree: bool }
let ROCKS = [
    Rock { 200, 130, 9, false }, Rock { 168, 112, 5, false }, Rock { 236, 150, 6, false },
    Rock { 40, 40, 12, true }, Rock { 360, 220, 11, true }, Rock { 60, 215, 9, true },
    Rock { 345, 40, 9, true }, Rock { 130, 235, 6, false }, Rock { 270, 60, 10, true },
    Rock { 120, 60, 7, false }, Rock { 300, 175, 6, false }, Rock { 20, 130, 8, true },
];

// Walk toward a point and slow down on arrival.
fn steer(g: Guy, tx: f64, ty: f64) -> Input {
    let dx = tx - g.x;
    let dy = ty - g.y;
    let len = hypot(dx, dy);
    if len < 0.01 { return Input {}; }
    let k = min(1.0, len / 6.0) / len;
    return Input { x: dx * k, y: dy * k };
}

// Player one walks a slow oval. Player two walks the same oval, but a little ahead and then
// a little behind, so they start together, drift to opposite sides, and meet again.
fn target_a(t: f64) -> Guy {
    let a = 2 * PI * t / LOOP;
    return Guy { x: 200 + 130 * cos(a), y: 130 + 70 * sin(a) };
}
fn target_b(t: f64) -> Guy {
    let a = 2 * PI * t / LOOP;
    let b = a + PI * (1 - cos(a)) / 2;
    // A few steps to one side, so they never stand in the same spot.
    return Guy { x: 210 + 130 * cos(b), y: 139 + 70 * sin(b) };
}

fn walk_guy(g: Guy&, inp: Input) {
    if hypot(inp.x, inp.y) > 0.08 {
        g.dir = atan2(inp.y, inp.x);
    }
    g.x += inp.x * SPEED * STEP;
    g.y += inp.y * SPEED * STEP;
    for r in ROCKS {
        let dx = g.x - r.x;
        let dy = g.y - r.y;
        let d = hypot(dx, dy);
        if d < r.r + 3 && d > 0.001 {
            g.x = r.x + dx / d * (r.r + 3);
            g.y = r.y + dy / d * (r.r + 3);
        }
    }
    g.x = clamp(g.x, 4.0, WW - 4);
    g.y = clamp(g.y, 4.0, WH - 4);
}

fn step() {
    let t = sim_time();
    let a = tick(steer(w.a, target_a(t).x, target_a(t).y));
    walk_guy(w.a, Input { x: a.x, y: a.y });
    let tb = target_b(t);
    walk_guy(w.b, steer(w.b, tb.x, tb.y));
}

// ---- drawing the village, once per view ----

let ZOOM = 0.92;
let LEAN = 0.95;      // the camera's height above the ground, in radians

// Is something near enough to this camera to be worth drawing?
fn in_view(x: f64, y: f64, x0: f64, y0: f64, r: f64) -> bool {
    return abs(x - x0) < 95 + r && abs(y - y0) < 76 + r;
}

fn draw_world(x0: f64, y0: f64, t: f64) {
    shape3(BLOCK, 200, 130, -7, 900, 760, 6, "#3fa9d6", WAVES);
    shape3(BLOCK, 200, 130, -3.4, 412, 272, 5, "#f3dca0", GRAIN);
    for j in 13 {
        for i in 20 {
            let x = i * 20 + 10.0;
            let y = j * 20 + 10.0;
            if !in_view(x, y, x0, y0, 10) { continue; }
            shape3(BLOCK, x, y, -1, 19.96, 19.96, 2, if (i + j) % 2 == 0 { "#8fd064" } else { "#84c65b" }, GRAIN);
            // Flowers and tufts.
            let k = scenic_seed(i * 13 + j * 7);
            for n in 2 {
                let fx = x - 7 + 14 * scenic_seed(i + j * 31 + n * 57);
                let fy = y - 7 + 14 * scenic_seed(i * 3 + j * 17 + n * 91);
                if k < 0.6 { shape3(ROCK, fx, fy, 0.6, 1.8, 1.8, 1.4, if n == 0 { "#fff3a8" } else { "#ff9ec1" }); }
                else { shape3(CONE, fx, fy, 1, 1.4, 1.4, 3, "#5aa548"); }
            }
        }
    }
    // Two paths that cross in the middle.
    shape3(BLOCK, 200, 130, 0.1, 400, 13, 0.6, "#e8c98d", GRAIN);
    shape3(BLOCK, 200, 130, 0.12, 13, 260, 0.6, "#e8c98d", GRAIN);
    if in_view(110, 170, x0, y0, 30) {
        shape3(DRUM, 110, 170, 0.2, 60, 38, 1, "#f3dca0", GRAIN);
        shape3(DRUM, 110, 170, 0.5, 54, 33, 1, "#3fa9d6", WAVES);
        for i in 3 {
            let a = t * 0.5 + i * 2.1;
            push3(110 + 16 * cos(a), 170 + 9 * sin(a), 1.4, atan2(9 * cos(a), -16 * sin(a)));
            shape3(BALL, 0, 0, 0.6, 5, 3.4, 3, "#ffffff");
            shape3(BALL, 2.2, 0, 2.6, 2.4, 2.2, 2.2, "#ffffff");
            shape3(CONE, 3.8, 0, 2.5, 1.2, 1.2, 1.6, "#ff9d3c", 0, 0, 0, PI / 2);
            pop3();
        }
    }
    let roofs = ["#d9574a", "#3f86c9", "#e39a35", "#8a63c4"];
    for i in ROCKS.len {
        let r = ROCKS[i];
        if !in_view(r.x, r.y, x0, y0, r.r + 10) { continue; }
        if r.tree {
            lodge3(r.x, r.y, 0, r.r * 0.16, roofs[i % 4]);
        } else if i == 0 {
            // The fountain in the square.
            shape3(DRUM, r.x, r.y, 1.6, 18, 18, 4, "#d8dcea", GRAIN);
            shape3(DRUM, r.x, r.y, 3.4, 15, 15, 1, "#59c2ec", WAVES);
            shape3(DRUM, r.x, r.y, 5, 4, 4, 9, "#d8dcea");
            shape3(DRUM, r.x, r.y, 9.6, 9, 9, 1.4, "#d8dcea");
            for k in 8 {
                let u = (t * 1.2 + k * 0.125) % 1.0;
                let a = k * PI / 4;
                shape3(ROCK, r.x + cos(a) * 7 * u, r.y + sin(a) * 7 * u, 11 + 10 * u * (1 - u) - 6 * u * u, 1.6, 1.6, 1.8, "#d6f4ff");
            }
        } else {
            for k in 3 { shape3(ROCK, r.x + (k - 1) * r.r * 0.5, r.y + (k % 2) * 2, 2.4, r.r * 1.3, r.r * 1.3, r.r + k, "#a3a7b8", GRAIN, k + i); }
        }
    }
    for i in 90 {
        // Trees, hay and sheep, clear of the ring that the players walk.
        let x = 16 + 368 * scenic_seed(i + 11);
        let y = 14 + 232 * scenic_seed(i + 333);
        let ring = hypot((x - 200) / 130, (y - 130) / 70);
        if !in_view(x, y, x0, y0, 8) || (ring > 0.74 && ring < 1.3) || abs(x - 200) < 14 || abs(y - 130) < 14 { continue; }
        if hypot((x - 110) / 36, (y - 170) / 26) < 1 { continue; }
        let k = scenic_seed(i + 71);
        if k < 0.5 {
            pine3(x, y, 0, 0.9 + k);
        } else if k < 0.75 {
            shape3(DRUM, x, y, 4, 8, 8, 9, "#eec35a", GRAIN, k * 9, PI / 2);
            shape3(DRUM, x, y, 4, 4, 4, 9.3, "#d9a63f", 0, k * 9, PI / 2);
        } else {
            push3(x + 3 * sin(t * 0.4 + i), y, 0, k * 20 + 0.4 * sin(t * 0.7 + i));
            shape3(ROCK, 0, 0, 4, 8, 5.6, 5.6, "#ffffff", GRAIN);
            shape3(ROUND, 4.4, 0, 5, 3, 2.6, 3, "#4a4458");
            for s in 4 { rod3(s / 2 * 4 - 2.0, s % 2 * 3 - 1.5, 2.4, s / 2 * 4 - 2.0, s % 2 * 3 - 1.5, 0, 0.5, "#4a4458"); }
            pop3();
        }
    }
    for i in 34 {
        // Pines round the edge of the island.
        let a = i * PI / 17;
        let x = 200 + 192 * clamp(1.3 * cos(a), -1.0, 1.0);
        let y = 130 + 122 * clamp(1.3 * sin(a), -1.0, 1.0);
        if in_view(x, y, x0, y0, 8) { pine3(x, y, 0, 1.1 + 0.5 * scenic_seed(i)); }
    }
}

fn draw_hero(g: Guy, first: bool) {
    push3(g.x, g.y, 0, g.dir, 0, 0, 1.15);
    let phase = (g.x + g.y) * 0.35;
    if first {
        scout3(phase, "#2f7de0", "#5fb2ff", false);
        shape3(CONE, -0.4, 0, 16, 5, 5, 5, "#ffd45c");
    } else {
        scout3(phase, "#ee6a2c", "#ff9c50", false);
        for s in 2 { shape3(CONE, -0.6, s * 5 - 2.5, 15, 2.6, 2.6, 4, "#fff2dc"); }
    }
    pop3();
    hoop3(g.x, g.y, 0.8, 7, 0.45, if first { "#5fc4ff" } else { "#ffa14f" }, NEON);
}

fn tag(g: Guy, name: const u8[:], c: const u8[:]) {
    let x = screen3(0, g.x, g.y, 24);
    let y = screen3(1, g.x, g.y, 24);
    round_rect(x - 6, y - 5, 12, 6.6, 2, "rgba(18,24,52,0.90)");
    label(name, x, y - 3.8, c, 4.4, 1);
}

// Show the world with its centre on (x0, y0), keeping only the side of the screen where
// side * (distance along the normal) is positive. The clip is done before drawing anything.
fn draw_view(x0: f64, y0: f64, nx: f64, ny: f64, side: f64, clipped: bool, t: f64) {
    save();
    if clipped {
        let px = -ny * 400;
        let py = nx * 400;
        let ox = -side * nx * 400;
        let oy = -side * ny * 400;
        clip_out_quad(CX + px, CY + py, CX - px, CY - py, CX - px + ox, CY - py + oy, CX + px + ox, CY + py + oy);
    }
    scene3(t, 0, LEAN, ZOOM, "#8fd3ee", "#8fd3ee", x0, y0, 0, 1200);
    draw_world(x0, y0, t);
    draw_hero(w.a, true);
    draw_hero(w.b, false);
    finish3();
    tag(w.a, "P1", "#7ccbff");
    tag(w.b, "P2", "#ffb26e");
    restore();
}

fn divider(nx: f64, ny: f64, open: f64) {
    let px = -ny * 200;
    let py = nx * 200;
    line_w(CX + px, CY + py, CX - px, CY - py, "#141a38", 3.4 * open);
    line_w(CX + px, CY + py, CX - px, CY - py, "#ffffff", 1.7 * open);
}

fn keep_in_world(x: f64, y: f64) -> Guy {
    return Guy { x: clamp(x, CX, WW - CX), y: clamp(y, CY, WH - CY) };
}

export "dynamic-split-screen" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let dynamic = toggle("dynamic");
    let reach = number_control("reach", 60);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(); }

    // The camera leans, so a step down the board covers less of the screen than a step across.
    let across = ZOOM;
    let down = ZOOM * sin(LEAN);
    let dx = (w.b.x - w.a.x) * across;
    let dy = (w.b.y - w.a.y) * down;
    let d = hypot(dx, dy);
    // The line between the players, and the line across the screen at right angles to it.
    let nx = if d > 0.001 { dx / d } else { 1.0 };
    let ny = if d > 0.001 { dy / d } else { 0.0 };
    let t = sim_time();
    let split = !dynamic || d > reach;

    if !split {
        // Close: one view, centred between them.
        let m = keep_in_world((w.a.x + w.b.x) / 2, (w.a.y + w.b.y) / 2);
        draw_view(m.x, m.y, nx, ny, 1, false, t);
    } else if dynamic {
        // Apart: each half is centred so its player sits reach/2 from the middle of the
        // screen, exactly where it was while the two shared one view. Nothing jumps.
        let ox = nx * reach / 2 / across;
        let oy = ny * reach / 2 / down;
        let ca = keep_in_world(w.a.x + ox, w.a.y + oy);
        let cb = keep_in_world(w.b.x - ox, w.b.y - oy);
        draw_view(ca.x, ca.y, nx, ny, -1, true, t);
        draw_view(cb.x, cb.y, nx, ny, 1, true, t);
        divider(nx, ny, min(1.0, (d - reach) / 14.0));
    } else {
        // Fixed: always a vertical split, player one on the left.
        let ca = keep_in_world(w.a.x + 40 / across, w.a.y);
        let cb = keep_in_world(w.b.x - 40 / across, w.b.y);
        draw_view(ca.x, ca.y, 1, 0, -1, true, t);
        draw_view(cb.x, cb.y, 1, 0, 1, true, t);
        divider(1, 0, 1);
    }

    let c = if !dynamic { "#ffba6b" } else if split { "#7ce9ff" } else { "#8df5b0" };
    round_rect(3, 3, 46, 8.6, 2.2, "rgba(18,24,52,0.90)");
    label(if !dynamic { "FIXED SPLIT" } else if split { "SPLIT VIEW" } else { "ONE VIEW" }, 26, 5.2, c, 4.4, 1);
}
