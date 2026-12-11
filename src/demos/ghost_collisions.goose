namespace ghost_collisions_lesson;
import stage;
import kit;
import std;
import math;

let FLOOR = 72.0;
let SIZE = 18.0;       // the crate is a square this many pixels across
let PUSH = 37.0;       // walking speed while pushing
let SHOVE = 300.0;     // how quickly the push gets the crate up to speed, pixels per second squared
let GRAVITY = 600.0;
let GOAL = 124.0;      // the crate's left edge when it sits on the switch
let LOOP = 5.0;

// Ten 16-pixel tiles side by side, or the same floor as one long box.
let TILES = [Solid { 0, 72, 16, 28 }, Solid { 16, 72, 16, 28 }, Solid { 32, 72, 16, 28 }, Solid { 48, 72, 16, 28 },
             Solid { 64, 72, 16, 28 }, Solid { 80, 72, 16, 28 }, Solid { 96, 72, 16, 28 }, Solid { 112, 72, 16, 28 },
             Solid { 128, 72, 16, 28 }, Solid { 144, 72, 16, 28 }];
let MERGED = [Solid { 0, 72, 160, 28 }];

// `x` is the left edge and `y` the bottom edge.
struct Crate { x: f64 = 12, y: f64 = FLOOR, vx: f64 = 0, vy: f64 = 0 }
// The corner's overlap with the last box it entered: how far past the seam, and how deep.
struct Entry { past: f64 = -1, deep: f64 = 0 }
struct World { crate: Crate = Crate {}, entry: Entry = Entry {}, stuck: f64 = -1, seam: f64 = 0, home: f64 = -1 }
var w = World {};

// The naive fix for an overlap with one box: move out along whichever axis is shallower.
// Each box answers on its own. Sunk a hair into the floor at a seam, the shallow way out of
// the next box is sideways, back through its hidden left wall.
fn push_out(c: Crate, b: Solid) -> f64, f64 {
    let left = c.x + SIZE - b.x;
    let right = b.x + b.w - c.x;
    let up = c.y - b.y;
    let down = b.y + b.h - (c.y - SIZE);
    if left <= 0 || right <= 0 || up <= 0 || down <= 0 { return 0, 0; }
    let px = if left < right { -left } else { right };
    let py = if up < down { -up } else { down };
    if abs(px) < abs(py) { return px, 0; }
    return 0, py;
}

fn step(ctrl: Pad, floor: const Solid[:]) {
    var c .= w.crate;
    let pushing = ctrl.x > 0 && c.x < GOAL;
    c.vx = if pushing { approach(c.vx, PUSH, SHOVE * STEP) } else { 0.0 };
    c.vy += GRAVITY * STEP;
    let front = c.x + SIZE;
    c.x += c.vx * STEP;
    c.y += c.vy * STEP;
    // Ask every box how to get out of it, then take the biggest answer along each axis.
    var sx = 0.0;
    var sy = 0.0;
    var wall = 0.0;
    for b in floor {
        if b.x > 0 && front <= b.x && c.x + SIZE > b.x {
            w.entry = Entry { c.x + SIZE - b.x, c.y - b.y };
        }
        let px, py = push_out(c, b);
        if abs(px) > abs(sx) { sx = px; wall = b.x; }
        if abs(py) > abs(sy) { sy = py; }
    }
    c.x += sx;
    c.y += sy;
    if sy != 0 { c.vy = 0; }
    if sx < 0 && c.vx > 0 {
        c.vx = 0;
        if w.stuck < 0 { w.stuck = sim_time(); w.seam = wall; }
    }
    if c.x >= GOAL && w.home < 0 { w.home = sim_time(); }
}

fn arrow(x: f64, y: f64, dx: f64, dy: f64, color: const u8[:]) {
    let length = hypot(dx, dy);
    let ux = dx / length;
    let uy = dy / length;
    line(x, y, x + dx - 2 * ux, y + dy - 2 * uy, color);
    quad(x + dx, y + dy, x + dx - 3 * ux + 2 * uy, y + dy - 3 * uy - 2 * ux,
         x + dx - 3 * ux - 2 * uy, y + dy - 3 * uy + 2 * ux, x + dx, y + dy, color);
}

export "ghost-collisions" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let merged = toggle("merged");
    let floor = if merged { MERGED[..] } else { TILES[..] };
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(Input { x: 1 }), floor); }
    let c = w.crate;
    let t = sim_time();

    draw_image("bg/grotto.webp");
    ledge(0, FLOOR, 160, 100 - FLOOR, "moss");
    // The switch the crate is meant to reach, and its lamp.
    let lit = w.home >= 0;
    rect(GOAL, FLOOR - 2, SIZE, 2, "#4b4f63");
    rect(GOAL + 2, FLOOR - 3, SIZE - 4, 1, if lit { MOSS } else { "#8d93b8" });
    rect(GOAL + SIZE + 6, FLOOR - 14, 2, 14, "#3a3346");
    if lit { glow(GOAL + SIZE + 7, FLOOR - 15, 8, 62, 213, 152); }
    ell(GOAL + SIZE + 7, FLOOR - 15, 2.5, 2.5, if lit { "#b8ffd9" } else { "#ff5d6c" });

    // The colliders, as a debug view would draw them.
    opacity(0.45);
    for b in floor { box(b.x + 0.5, b.y + 0.5, b.w - 1, b.h - 1, "#8ae2cf"); }
    opacity(1);

    // The explorer keeps walking into the crate until it reaches the switch, stuck or not.
    actor(c.x - 6, FLOOR, if lit { STAND } else { walk(t * 0.8) }, 2, "base", "wisp");
    draw_prop("crate", c.x, c.y - SIZE, SIZE, SIZE);

    // Each box under the crate pushes it straight up...
    for b in floor {
        let left = max(b.x, c.x) + 1;
        let right = min(b.x + b.w, c.x + SIZE) - 1;
        if right - left > 2 { arrow((left + right) / 2, FLOOR + 9, 0, -7, MINT); }
    }
    // ...except the one that caught the crate's corner, which pushes it back.
    if w.stuck >= 0 {
        let flash = 0.5 + 0.5 * cos((t - w.stuck) * 9);
        opacity(flash);
        rect(w.seam - 0.5, FLOOR, 1.5, 28, RED);
        opacity(1);
        arrow(w.seam + 3, FLOOR - 5, -12, 0, RED);
    }
    if lit {
        opacity(clamp(1 - (t - w.home), 0.0, 1.0));
        ring(GOAL + SIZE / 2, FLOOR - 2, 4 + 20 * (t - w.home), MOSS);
        opacity(1);
    }
    magnify(w.entry, merged, c);
}

// A close-up of the crate's front corner, overlaps blown up 100 times. Each box offers the
// shallower way out: up while the corner is well past the seam, sideways when it is barely past.
fn magnify(e: Entry, merged: bool, c: Crate) {
    let x = 94.0;
    let y = 6.0;
    let seam = x + 16;
    let top = y + 21;
    let zoom = 100.0;
    let past = if merged { 22.0 } else { max(0.0, e.past) * zoom };
    let deep = (if merged || e.past < 0 { GRAVITY * STEP * STEP } else { e.deep }) * zoom;
    line(x + 30, y + 36, c.x + SIZE, c.y, "#ffffff66", 1, 2);
    rect(x, y, 60, 36, "#0b1020");
    rect(x + 1, top, 58, 14, "#7b3b2b");
    rect(x + 1, top, 58, 1, "#b9c45a");
    // The crate's corner, sunk a little into the floor.
    rect(x + 1, y + 1, seam + past - x - 1, top + deep - y - 1, "#d29a55");
    rect(seam + past - 1, y + 1, 1, top + deep - y - 1, "#7a4a24");
    rect(x + 1, top + deep - 1, seam + past - x - 1, 1, "#7a4a24");
    opacity(0.85);
    rect(x + 1, top, seam - x - 1, deep, MINT);
    let sideways = !merged && e.past >= 0 && past < deep;
    rect(seam, top, past, deep, if sideways { RED } else { MINT });
    opacity(0.6);
    if merged { box(x + 1.5, top + 0.5, 57, 13, MINT); }
    else {
        box(x + 1.5, top + 0.5, seam - x - 2, 13, MINT);
        box(seam + 0.5, top + 0.5, x + 58 - seam, 13, MINT);
    }
    opacity(1);
    box(x + 0.5, y + 0.5, 59, 35, "#8ae2cf");
    arrow(x + 8, top - 2, 0, -9, MINT);
    if sideways {
        arrow(seam + past + 4, top - 5, -12, 0, RED);
    } else if !merged {
        arrow(seam + past / 2, top - 2, 0, -9, MINT);
    }
}
