namespace tile_water_lesson;
import stage;
import std;
import math;

// Water in a tile world. Every tile holds an amount of water from 0 (empty) to 1 (full).
// Each pass, from the bottom up, a tile does two things:
//   1. it falls: it pours as much as fits into the tile below.
//   2. if it is sitting on something (solid ground or a full tile), it spreads: it shares with
//      each side neighbour that has less, until the surface is level.
// Run a few passes per frame and the water settles in a blink. It is blocky on purpose.

let W = 32;
let H = 20;
let SIZE = 5.0;          // a tile is 5 x 5 stage units
let STEP = 1.0 / 30.0;
let LOOP = 16.0;
let SURFACE = 6;         // the top row of the ground
let DIG_X = 15;          // the autopilot digs down here, through the floor of the lake

var solid: u8[640] = [0; 640];
var amount: f64[640] = [0.0; 640];
var tick = 0;
var ready = false;
var flip = false;        // which way the passes sweep, swapped every pass so neither side is favoured

fn is_solid(x: i64, y: i64) -> bool {
    if x < 0 || x >= W || y < 0 || y >= H { return true; }
    return solid[y * W + x] != 0;
}

fn build_world() {
    for y in H {
        for x in W {
            let i = y * W + x;
            amount[i] = 0.0;
            // Everything from the surface down is ground...
            var ground = y >= SURFACE;
            // ...except the lake basin and a cave below it.
            if y >= SURFACE && y <= 11 && x >= 7 && x <= 24 { ground = false; }
            if y >= 15 && y <= 18 && x >= 8 && x <= 23 { ground = false; }
            // A dry pit beside the lake, which the autopilot tunnels to later.
            if y >= 11 && y <= 15 && x >= 27 && x <= 29 { ground = false; }
            solid[i] = if ground { 1 } else { 0 };
            // The lake starts full to row 7.
            if y >= 7 && y <= 11 && x >= 7 && x <= 24 { amount[i] = 1.0; }
        }
    }
    tick = 0;
}

fn pass(spread: bool) {
    flip = !flip;
    var y = H - 1;
    while y >= 0 {
        for n in W {
            let x = if flip { W - 1 - n } else { n };
            let i = y * W + x;
            if solid[i] != 0 { continue; }
            var a = amount[i];
            if a < 0.001 { continue; }
            // 1. Fall: pour as much as fits into the tile below.
            if !is_solid(x, y + 1) {
                let room = 1.0 - amount[i + W];
                let moved = min(a, room);
                amount[i] = a - moved;
                amount[i + W] = amount[i + W] + moved;
                a = amount[i];
                if a < 0.001 { continue; }
            }
            if !spread { continue; }
            // 2. Spread: only a tile that is resting on something shares sideways.
            let resting = is_solid(x, y + 1) || amount[i + W] > 0.999;
            if !resting { continue; }
            for side in 2 {
                let nx = if side == 0 { x - 1 } else { x + 1 };
                if is_solid(nx, y) { continue; }
                let j = y * W + nx;
                let gap = amount[i] - amount[j];
                if gap > 0.03 {
                    let share = gap / 3.0;
                    amount[i] = amount[i] - share;
                    amount[j] = amount[j] + share;
                }
            }
        }
        y -= 1;
    }
}

// The autopilot digs three tiles through the floor of the lake, then two through its bank.
// It breaks one tile every 0.7 seconds. This says which tile it is working on, if any.
let SHAFT_AT = 2.0;
let TUNNEL_AT = 8.5;
fn dig_target(t: f64) -> i64, i64, bool {
    if t >= SHAFT_AT && t < SHAFT_AT + 2.4 {
        return DIG_X, 12 + min(2, floor((t - SHAFT_AT) / 0.7) as i64), true;
    }
    if t >= TUNNEL_AT && t < TUNNEL_AT + 1.7 {
        return 25 + min(1, floor((t - TUNNEL_AT) / 0.7) as i64), 11, true;
    }
    return 0, 0, false;
}

fn world_step(passes: i64, spread: bool) {
    let t = tick * STEP;
    for k in 3 {
        if t >= SHAFT_AT + k * 0.7 { solid[(12 + k) * W + DIG_X] = 0; }
    }
    for k in 2 {
        if t >= TUNNEL_AT + k * 0.7 { solid[11 * W + 25 + k] = 0; }
    }
    for p in passes { pass(spread); }
    tick += 1;
}

fn tile_colour(x: i64, y: i64) -> const u8[:] {
    let v = (x * 7 + y * 13) % 3;
    if y >= 12 {
        return if v == 0 { "#5f6280" } else if v == 1 { "#585b78" } else { "#666a88" };
    }
    return if v == 0 { "#8b5a3c" } else if v == 1 { "#80523a" } else { "#946141" };
}

fn draw_water(x: i64, y: i64, a: f64) {
    let px = x * SIZE;
    let py = y * SIZE;
    // A tile with water above it is drawn full, so a falling column looks joined.
    var level = a;
    if y > 0 && amount[(y - 1) * W + x] > 0.02 { level = 1.0; }
    let h = max(0.8, level * SIZE);
    let deep = y > 1 && amount[(y - 1) * W + x] > 0.02 && amount[(y - 2) * W + x] > 0.02;
    rect(px, py + SIZE - h, SIZE, h, if deep { "#3577dc" } else { "#4390ee" });
    // A brighter line along the top of the water.
    if level < 1.0 { rect(px, py + SIZE - h, SIZE, 0.7, "#a5d4ff"); }
}

fn draw_world(show: bool) {
    rect(0, 0, 160, 100, "#182545");
    rect(0, 0, 160, SURFACE * SIZE, "#1d2c52");
    ell(132, 14, 7, 7, "#ffe9a6");
    ell(40, 12, 11, 3.2, "#2d3f72");
    ell(48, 9.5, 7, 3, "#2d3f72");
    ell(100, 20, 12, 3.2, "#2d3f72");
    for y in H {
        for x in W {
            let i = y * W + x;
            if solid[i] != 0 {
                rect(x * SIZE, y * SIZE, SIZE, SIZE, tile_colour(x, y));
                // Grass on the top of any ground with air above it.
                if y > 0 && !is_solid(x, y - 1) && amount[i - W] < 0.02 {
                    rect(x * SIZE, y * SIZE, SIZE, 1.4, "#58bb5e");
                }
            } else if (y >= 15 && x >= 8 && x <= 23) || (y >= 11 && x >= 27 && x <= 29) {
                // The back wall of the cave.
                rect(x * SIZE, y * SIZE, SIZE, SIZE, "#3a3d5a");
            }
        }
    }
    // The lake bank behind the water, then the water over it.
    for y in H {
        for x in W {
            let a = amount[y * W + x];
            if solid[y * W + x] == 0 && a > 0.004 {
                draw_water(x, y, a);
            }
        }
    }
    if show {
        for y in H {
            for x in W {
                let i = y * W + x;
                if solid[i] == 0 && amount[i] > 0.04 {
                    let level = if y > 0 && amount[i - W] > 0.02 { 1.0 } else { amount[i] };
                    rect(x * SIZE, y * SIZE, SIZE, 0.35, "#0b1a38");
                    rect(x * SIZE, y * SIZE, 0.35, SIZE, "#0b1a38");
                    label_number(round(amount[i] * 9.0), 0, x * SIZE + SIZE / 2, y * SIZE + 0.9, "#f3f7ff", 3.2, 1.0);
                }
            }
        }
    }
}

// A little pick that swings over the tile being dug.
fn draw_pick(x: f64, y: f64, t: f64) {
    let swing = sin(t * 14.0) * 0.6;
    save();
    translate(x, y - 4.0);
    rotate(-0.7 + swing);
    line(0.0, 0.0, 0.0, -9.0, "#e8d2a0");
    line(-3.0, -9.0, 3.0, -9.0, "#d8dcee");
    restore();
}

export "tile-water" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let passes = clamp(number_control("passes", 3) as i64, 1, 8);
    let spread = toggle("spread");
    let show = toggle("amounts");
    if !ready { build_world(); ready = true; }

    // Follow the timeline: start over when it loops or jumps back, and catch up when it jumps ahead.
    let target = time % LOOP;
    if target < tick * STEP - 0.05 { build_world(); }
    let behind = floor((target - tick * STEP) / STEP) as i64;
    let cap = if dt == 0 { 700 } else { 8 };
    for n in min(behind, cap) { world_step(passes, spread); }

    // The pointer digs the tile under it.
    if hover {
        let hx = floor(px / SIZE) as i64;
        let hy = floor(py / SIZE) as i64;
        if hx >= 1 && hx < W - 1 && hy >= SURFACE && hy < H - 1 { solid[hy * W + hx] = 0; }
    }

    draw_world(show);
    let dx, dy, digging = dig_target(tick * STEP);
    if !hover && digging { draw_pick(dx * SIZE + SIZE / 2, dy * SIZE, tick * STEP); }
}
