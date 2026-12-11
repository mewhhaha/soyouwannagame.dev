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

// Terraria starry dusk sky with crescent moon, twilight clouds & pine silhouettes.
fn draw_terraria_sky(time: f64) {
    grad_rect(0, 0, 160, 100, "#101738", "#202b5c");
    grad_rect(0, 0, 160, SURFACE * SIZE + 1.0, "#101738", "#483f78");

    // Twinkling twilight stars
    for s in 28 {
        let sx = ((s * 613 + 17) % 154) + 3.0;
        let sy = ((s * 277 + 11) % 21) + 2.0;
        let tw = 0.45 + 0.55 * sin(time * (2.2 + (s % 4) * 0.7) + s * 1.9);
        opacity(tw);
        ell(sx, sy, 0.35 + (s % 2) * 0.18, 0.35 + (s % 2) * 0.18, if s % 5 == 0 { "#ffe7a8" } else { "#dbe6ff" });
    }
    opacity(1.0);

    // Glowing golden-ivory crescent moon!
    let mx = 136.0;
    let my = 12.0;
    additive(true);
    radial_glow(mx, my, 15.0, "rgba(255,238,175,0.28)", "rgba(255,215,120,0.0)");
    additive(false);
    ell(mx, my, 5.6, 5.6, "#fff1bd");
    ell(mx + 2.2, my - 1.1, 5.0, 5.0, "#242c5c");

    // Soft twilight clouds drifting gently
    let drift = sin(time * 0.25) * 2.5;
    ell(36.0 + drift, 12.5, 13.0, 3.2, "rgba(86,92,148,0.55)");
    ell(45.0 + drift, 10.2, 8.5, 2.8, "rgba(104,108,166,0.52)");
    ell(96.0 - drift * 0.6, 17.5, 15.0, 3.4, "rgba(92,90,145,0.48)");

    // Distant twilight pine forest silhouettes along the horizon
    for p in 18 {
        let px = p * 9.5 + 2.0;
        let ph = 6.5 + (p % 3) * 2.8;
        tri(px - 4.2, SURFACE * SIZE + 1.0, px + 4.2, SURFACE * SIZE + 1.0, px, SURFACE * SIZE - ph, "#1f2a4f");
    }

    // Two charming Terraria surface trees standing on the mossy grass banks
    for t_idx in 2 {
        let tx = if t_idx == 0 { 16.0 } else { 142.0 };
        let ty = SURFACE * SIZE;
        rect(tx - 1.2, ty - 11.0, 2.4, 11.2, "#593824");
        rect(tx - 0.5, ty - 11.0, 0.9, 11.0, "#754c32");
        ell(tx, ty - 13.5, 6.2, 5.0, "#1d7a42");
        ell(tx - 1.2, ty - 14.8, 4.4, 3.5, "#33ad59");
        ell(tx + 2.2, ty - 12.2, 3.4, 2.8, "#25964d");
    }
}

// Richly textured Terraria soil, dungeon stone bricks, & mossy grass tiles!
fn draw_solid_tile(x: i64, y: i64) {
    let px = x * SIZE;
    let py = y * SIZE;
    let h = (x * 37 + y * 91) % 7;

    if y >= 12 {
        // Carved dungeon stone bricks with stratified blue-slate depth
        let base = if h < 2 { "#505675" } else if h < 5 { "#5b6182" } else { "#646b8f" };
        rect(px, py, SIZE + 0.08, SIZE + 0.08, base);
        // Brick mortar seams (staggered every row)
        line_w(px, py + 2.5, px + SIZE, py + 2.5, "#353952", 0.45);
        let vx = if y % 2 == 0 { px + 2.5 } else { px + 4.5 };
        line_w(vx, py, vx, py + 2.5, "#353952", 0.45);
        let vx2 = if y % 2 == 0 { px + 0.5 } else { px + 2.5 };
        line_w(vx2, py + 2.5, vx2, py + SIZE, "#353952", 0.45);
        // Subtle beveled top edge where exposed to open cavern
        if !is_solid(x, y - 1) {
            rect(px, py, SIZE, 0.85, "#838cb5");
        }
        // Occasional sparkling subterranean ore vein glint!
        if (x * 19 + y * 43) % 13 == 0 {
            rect(px + 1.2, py + 1.2, 1.4, 1.2, "#ffd95e");
            rect(px + 2.8, py + 3.0, 1.1, 1.0, "#66e0ff");
        }
    } else {
        // Stratified Terraria dirt & loam soil with pebble flecks
        let deep_dirt = y >= 9;
        let base = if deep_dirt {
            if h < 2 { "#78482f" } else if h < 5 { "#845034" } else { "#6e4129" }
        } else {
            if h < 2 { "#945e3d" } else if h < 5 { "#875436" } else { "#a16844" }
        };
        rect(px, py, SIZE + 0.08, SIZE + 0.08, base);
        // Pebble & root texture specks
        rect(px + 0.8 + (h % 3) * 1.1, py + 1.2 + (h % 2) * 1.6, 1.1, 0.9, "#5c341f");
        if h % 2 == 0 {
            rect(px + 2.8, py + 3.4, 1.2, 0.8, "#b0764f");
        }
        // Darkened soil shadow beneath stone seam
        if !is_solid(x, y + 1) {
            rect(px, py + SIZE - 0.7, SIZE, 0.7, "#4d2b18");
        }
        // Lush mossy green Terraria grass crust on any soil exposed to air!
        if y > 0 && !is_solid(x, y - 1) && amount[(y - 1) * W + x] < 0.02 {
            rect(px, py, SIZE + 0.08, 1.9, "#249c45");
            rect(px, py, SIZE + 0.08, 0.85, "#6ef065");
            // Hanging mossy grass tufts
            rect(px + 0.8, py + 1.7, 1.2, 0.8, "#29b54e");
            rect(px + 3.2, py + 1.7, 1.1, 0.65, "#1f873b");
        }
    }
}

// Flickering warm Terraria dungeon wall torch (snuffs out when submerged by water!).
fn draw_wall_torch(tx: i64, ty: i64, time: f64) {
    let i = ty * W + tx;
    if solid[i] != 0 { return; }
    let x = tx * SIZE + SIZE * 0.5;
    let y = ty * SIZE + SIZE * 0.65;
    // Wooden torch stick mounted to cavern stone back-wall
    line_w(x, y + 1.4, x, y - 1.2, "#8a5a32", 1.0);
    // Snuffed out if flooded!
    if amount[i] > 0.25 {
        ell(x, y - 1.4, 0.7, 0.7, "#2a334a");
        return;
    }
    let flick = 1.0 + 0.14 * sin(time * 21.0 + tx * 3.0) + 0.08 * cos(time * 34.0);
    additive(true);
    radial_glow(x, y - 1.6, 15.5 * flick, "rgba(255,180,68,0.44)", "rgba(255,110,24,0.0)");
    radial_glow(x, y - 1.6, 5.5 * flick, "rgba(255,242,165,0.7)", "rgba(255,150,40,0.0)");
    additive(false);
    tri(x - 1.0, y - 1.2, x + 1.0, y - 1.2, x + sin(time * 18.0 + tx) * 0.45, y - 3.4 * flick, "#ff9924");
    ell(x, y - 1.7, 0.65, 0.85, "#fff7cc");
}

// Glistening translucent terraced sapphire Terraria water with crisp white surface highlights!
fn draw_water(x: i64, y: i64, a: f64, time: f64) {
    let px = x * SIZE;
    let py = y * SIZE;
    // A tile with water above it is drawn full, so a falling column looks joined.
    var level = a;
    if y > 0 && amount[(y - 1) * W + x] > 0.02 { level = 1.0; }
    let h = max(0.85, level * SIZE);
    let top_y = py + SIZE - h;
    let deep = y > 1 && amount[(y - 1) * W + x] > 0.02 && amount[(y - 2) * W + x] > 0.02;

    // Translucent sapphire liquid body so dungeon stone back-walls glow faintly behind
    let col = if deep { "rgba(24,96,204,0.84)" } else { "rgba(42,148,242,0.78)" };
    rect(px, top_y, SIZE + 0.08, h + 0.08, col);

    // Subtle internal caustic light band shimmering through deeper water
    if h > 2.4 {
        let shim = 0.12 + 0.09 * sin(time * 3.8 + x * 0.9 + y * 1.3);
        opacity(shim);
        rect(px + 0.6, top_y + h * 0.45, SIZE - 1.2, 0.75, "#9ce6ff");
        opacity(1.0);
    }

    // Bright crisp white-cyan surface highlight crest on exposed liquid tops
    if level < 1.0 {
        rect(px, top_y, SIZE + 0.08, 1.05, "#87dcff");
        rect(px, top_y, SIZE + 0.08, 0.48, "#eefaff");
        let glint = sin(time * 5.0 + x * 1.7);
        if glint > 0.55 {
            rect(px + 1.2 + glint, top_y - 0.15, 1.4, 0.5, WHITE);
        }
    }
}

fn draw_world(show: bool, time: f64) {
    draw_terraria_sky(time);

    // First draw subterranean carved dungeon brick back-walls behind caves & lake bed
    for y in H {
        for x in W {
            let i = y * W + x;
            if solid[i] == 0 {
                let in_cave = (y >= 15 && x >= 8 && x <= 23) || (y >= 11 && x >= 27 && x <= 29);
                let in_shaft = y >= 12 && y <= 14 && x >= 1 && x < W - 1;
                if in_cave || in_shaft {
                    let px = x * SIZE;
                    let py = y * SIZE;
                    let bg = if (x + y) % 2 == 0 { "#252940" } else { "#202438" };
                    rect(px, py, SIZE + 0.08, SIZE + 0.08, bg);
                    line_w(px, py + 2.5, px + SIZE, py + 2.5, "#171a2b", 0.4);
                    line_w(px + (if y % 2 == 0 { 2.5 } else { 4.2 }), py,
                           px + (if y % 2 == 0 { 2.5 } else { 4.2 }), py + 2.5, "#171a2b", 0.4);
                }
            }
        }
    }

    // Flickering warm wall torches inside the cavern & side pit (behind water!)
    draw_wall_torch(10, 16, time);
    draw_wall_torch(21, 16, time);
    draw_wall_torch(28, 13, time);

    // Solid terrain tiles
    for y in H {
        for x in W {
            if solid[y * W + x] != 0 {
                draw_solid_tile(x, y);
            }
        }
    }

    // Translucent glistening sapphire water over the cavern & back-walls
    for y in H {
        for x in W {
            let a = amount[y * W + x];
            if solid[y * W + x] == 0 && a > 0.004 {
                draw_water(x, y, a, time);
            }
        }
    }

    if show {
        for y in H {
            for x in W {
                let i = y * W + x;
                if solid[i] == 0 && amount[i] > 0.04 {
                    rect(x * SIZE, y * SIZE, SIZE, 0.35, "rgba(8,18,44,0.7)");
                    rect(x * SIZE, y * SIZE, 0.35, SIZE, "rgba(8,18,44,0.7)");
                    label_number(round(amount[i] * 9.0), 0, x * SIZE + SIZE / 2 + 0.3, y * SIZE + 1.1, "#061026", 3.2, 1.0);
                    label_number(round(amount[i] * 9.0), 0, x * SIZE + SIZE / 2, y * SIZE + 0.85, "#ffffff", 3.2, 1.0);
                }
            }
        }
    }
}

// Terraria steel pickaxe swinging with crisp rock-chip sparks!
fn draw_pick(x: f64, y: f64, t: f64) {
    let swing = sin(t * 14.0) * 0.65;
    save();
    translate(x, y - 3.6);
    rotate(-0.65 + swing);
    // Wooden haft
    line_w(0.0, 1.0, 0.0, -9.2, "#4a2c12", 1.7);
    line_w(0.0, 0.8, 0.0, -9.0, "#d4a66a", 0.95);
    // Curved Terraria steel pick head
    arc_stroke(0.0, -6.2, 4.1, -2.35, -0.78, "#262c3d", 2.2);
    arc_stroke(0.0, -6.2, 4.1, -2.35, -0.78, "#dce6fa", 1.25);
    ell(0.0, -9.2, 1.1, 1.1, "#9aa6c4");
    restore();
    // Little spark glint right on strike downswing
    if swing > 0.45 {
        cross(x, y + 0.5, "#ffe485", 2.4);
    }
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
    var hover_tx = -1;
    var hover_ty = -1;
    if hover {
        let hx = floor(px / SIZE) as i64;
        let hy = floor(py / SIZE) as i64;
        if hx >= 1 && hx < W - 1 && hy >= SURFACE && hy < H - 1 {
            solid[hy * W + hx] = 0;
            hover_tx = hx;
            hover_ty = hy;
        }
    }

    draw_world(show, time);
    let dx, dy, digging = dig_target(tick * STEP);
    if !hover && digging { draw_pick(dx * SIZE + SIZE / 2, dy * SIZE, tick * STEP); }
    if hover_tx >= 0 {
        box(hover_tx * SIZE + 0.3, hover_ty * SIZE + 0.3, SIZE - 0.6, SIZE - 0.6, "#ffe47a");
    }

    // Crisp dark-pill HUD badge in upper-left dusk sky
    round_rect(3.5, 3.0, 48.0, 7.6, 2.0, "rgba(10,14,32,0.82)");
    line_w(5.5, 3.4, 49.5, 3.4, "#66c7ff", 0.55);
    label("PASSES", 6.5, 5.0, "#a8c2e8", 3.6);
    label_number(passes as f64, 0, 35.5, 4.7, "#7ee3ff", 4.1, 2);
    label(if spread { "LVL" } else { "FALL" }, 49.0, 5.0, if spread { MOSS } else { SUN }, 3.4, 2);
}
