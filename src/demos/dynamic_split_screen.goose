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

struct Guy { x: f64 = 0, y: f64 = 0 }
struct World { a: Guy = Guy { x: 330, y: 130 }, b: Guy = Guy { x: 340, y: 138 } }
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
    return Guy { x: 200 + 130 * cos(b), y: 130 + 70 * sin(b) };
}

fn walk_guy(g: Guy&, inp: Input) {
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

// ---- drawing the world, once per view ----

fn draw_world(x0: f64, y0: f64) {
    let i0 = floor((x0 - CX) / 16) as i64;
    let j0 = floor((y0 - CY) / 16) as i64;
    for j in 0..9 {
        for i in 0..11 {
            let tx = (i0 + i) * 16;
            let ty = (j0 + j) * 16;
            let inside = tx >= 0 && ty >= 0 && tx < 400 && ty < 260;
            let light = (i0 + i + j0 + j) % 2 == 0;
            let col = if !inside { "#06070d" } else if light { "#1d3a30" } else { "#1a342b" };
            rect(tx, ty, 16, 16, col);
            // A tuft of grass or a flower on some tiles.
            let h = ((tx * 73 + ty * 151) / 16) % 7;
            if inside && h == 0 { rect(tx + 5, ty + 7, 1, 3, "#2f6b4c"); rect(tx + 7, ty + 8, 1, 2, "#2f6b4c"); }
            if inside && h == 3 { rect(tx + 9, ty + 4, 2, 2, "#d8c06a"); }
        }
    }
    // A pond and a stone path, so the floor is easy to read as it slides.
    ell(110, 170, 26, 14, "#1d4a8a");
    ell(110, 170, 22, 11, WATER);
    rect(0, 126, 400, 8, "#2f4a40");
    rect(196, 0, 8, 260, "#2f4a40");
    for r in ROCKS {
        ell(r.x + 1, r.y + 2, r.r, r.r, "#0c1a15");
        if r.tree {
            ell(r.x, r.y, r.r, r.r, "#1c7a56");
            ell(r.x - r.r * 0.15, r.y - r.r * 0.2, r.r * 0.75, r.r * 0.75, LEAF);
            ell(r.x - r.r * 0.3, r.y - r.r * 0.35, r.r * 0.35, r.r * 0.35, MOSS);
        } else {
            ell(r.x, r.y, r.r, r.r, STONE2);
            ell(r.x - r.r * 0.2, r.y - r.r * 0.25, r.r * 0.7, r.r * 0.7, STONE);
        }
    }
}

fn draw_guy(g: Guy, body: const u8[:], name: const u8[:]) {
    ell(g.x, g.y + 2.5, 5.5, 4.0, "#0a1410");
    ell(g.x, g.y, 5.2, 5.2, INK);
    ell(g.x, g.y, 4.3, 4.3, body);
    ell(g.x - 1.2, g.y - 1.4, 1.5, 1.5, WHITE);
    label(name, g.x, g.y - 15, WHITE, 5.0, 1.0);
}

// Show the world with its centre on (x0, y0), keeping only the side of the screen where
// side * (distance along the normal) is positive. The clip is done before moving anything.
fn draw_view(x0: f64, y0: f64, nx: f64, ny: f64, side: f64, clipped: bool) {
    save();
    if clipped {
        let px = -ny * 400;
        let py = nx * 400;
        let ox = -side * nx * 400;
        let oy = -side * ny * 400;
        clip_out_quad(CX + px, CY + py, CX - px, CY - py, CX - px + ox, CY - py + oy, CX + px + ox, CY + py + oy);
    }
    save();
    translate(CX - x0, CY - y0);
    draw_world(x0, y0);
    draw_guy(w.a, SKY, "1");
    draw_guy(w.b, GOLD, "2");
    restore();
    // A thin frame in the player's colour marks where each view ends.
    if clipped { box(0.5, 0.5, 159, 99, if side < 0 { SKY } else { GOLD }); }
    restore();
}

fn keep_in_world(x: f64, y: f64) -> Guy {
    return Guy { x: clamp(x, CX, WW - CX), y: clamp(y, CY, WH - CY) };
}

export "dynamic-split-screen" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let dynamic = toggle("dynamic");
    let reach = number_control("reach", 60);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step();
    }

    let dx = w.b.x - w.a.x;
    let dy = w.b.y - w.a.y;
    let d = hypot(dx, dy);
    // The line between the players, and the line across the screen at right angles to it.
    let nx = if d > 0.001 { dx / d } else { 1.0 };
    let ny = if d > 0.001 { dy / d } else { 0.0 };

    if dynamic {
        if d <= reach {
            // Close: one view, centred between them.
            let m = keep_in_world((w.a.x + w.b.x) / 2, (w.a.y + w.b.y) / 2);
            draw_view(m.x, m.y, nx, ny, 1, false);
        } else {
            // Apart: each half is centred so its player sits reach/2 from the middle of the
            // screen, exactly where it was while the two shared one view. Nothing jumps.
            let off = reach / 2;
            let ca = keep_in_world(w.a.x + nx * off, w.a.y + ny * off);
            let cb = keep_in_world(w.b.x - nx * off, w.b.y - ny * off);
            draw_view(ca.x, ca.y, nx, ny, -1, true);
            draw_view(cb.x, cb.y, nx, ny, 1, true);
            // The divider fades in as the split opens.
            let px2 = -ny * 200;
            let py2 = nx * 200;
            let t = min(1.0, (d - reach) / 14) * 1.6;
            let tx = nx * t / 2;
            let ty = ny * t / 2;
            quad(CX + px2 - tx, CY + py2 - ty, CX - px2 - tx, CY - py2 - ty,
                 CX - px2 + tx, CY - py2 + ty, CX + px2 + tx, CY + py2 + ty, WHITE);
        }
    } else {
        // Fixed: always a vertical split, player one on the left.
        let ca = keep_in_world(w.a.x + 40, w.a.y);
        let cb = keep_in_world(w.b.x - 40, w.b.y);
        draw_view(ca.x, ca.y, 1, 0, -1, true);
        draw_view(cb.x, cb.y, 1, 0, 1, true);
        rect(79.2, 0, 1.6, 100, WHITE);
    }
}
