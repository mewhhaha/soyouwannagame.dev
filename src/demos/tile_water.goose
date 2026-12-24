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

// ---- The cutaway. Tiles are blocks 20 deep, and the front faces sit on the stage plane. ----

// The whole world leans back by this angle and the camera leans with it. Nothing moves on
// screen, but the sun now reaches the fronts of the blocks.
let LEAN = 0.95;
let LOOK = 0.2;             // how far the camera looks down, so the tops of blocks show
let ZOOM = 1.0 / cos(LOOK);
fn lean_y(y: f64, z: f64) -> f64 { return y * cos(LEAN) - z * sin(LEAN); }
fn lean_z(y: f64, z: f64) -> f64 { return y * sin(LEAN) + z * cos(LEAN); }

fn high(row: f64) -> f64 { return 100 - row * SIZE; }

fn backdrop(time: f64) {
    scene3(time, 0, LOOK + LEAN, ZOOM, "#45b8ff", "#fff0c8", 80, lean_y(0, 50), lean_z(0, 50), 1400);
    push3(0, 0, 0, 0, LEAN);
    shape3(BALL, 112, -150, 60, 13, 13, 13, "#ffe58a", NEON);
    for i in 9 { shape3(BALL, -10 + i * 24.0, -100 + (i % 2) * 24, 48, 44, 30, 28 + 14 * scenic_seed(i), if i % 2 == 0 { "#8ee06a" } else { "#62cf7c" }); }
    for i in 4 {
        let x = ((i * 53 + time * 1.6) % 220) - 30;
        for k in 3 { shape3(BALL, x + k * 8 - 8, -130, 63 + (i % 2) * 5, 15 - 4 * abs(k - 1.0), 9, 9 - 2 * abs(k - 1.0), "#ffffff"); }
    }
    // What is left behind when a tile is dug out: darker earth, then darker stone.
    shape3(BLOCK, 80, -22, 54, 176, 3, 32, "#a8603f");
    shape3(BLOCK, 80, -22, 18, 176, 3, 41, "#4a3f86");
    // The banks.
    pine3(8, -11, 70, 0.95);
    pine3(18, -15, 70, 0.75);
    lodge3(144, -11, 70, 0.95, "#ff5f7c");
    for i in 7 {
        let x = if i < 3 { 13 + i * 7.0 } else { 128 + (i - 3) * 9.0 };
        rod3(x, -3, 70, x, -3, 72.6, 0.35, "#2f9a56");
        shape3(BALL, x, -3, 73, 2, 2, 1.7, ["#ff8fc0", "#ffffff", "#ffd23c"][i % 3]);
    }
}

fn ground() {
    for y in SURFACE..H {
        var x = 0;
        while x < W {
            if solid[y * W + x] == 0 { x += 1; continue; }
            let left = x * SIZE;
            if y >= 12 {
                // Stone, laid as bricks two tiles long wherever two fit.
                let two = (x + y) % 2 == 0 && x + 1 < W && solid[y * W + x + 1] != 0;
                let wide = if two { SIZE * 2 } else { SIZE };
                let shade = (x * 37 + y * 91) % 3;
                shape3(BLOCK, left + wide / 2, -10, high(y + 0.5), wide - 0.2, 20, SIZE - 0.2, ["#8b8cf0", "#7a7ae0", "#9a9cf8"][shade]);
                if (x * 19 + y * 43) % 17 == 0 {
                    for k in 3 { shape3(GEM, left + 1.4 + k * 1.2, 0.2, high(y + 0.5) + (k % 2) * 1.2 - 0.6, 1.6, 1.6, 2, if x % 2 == 0 { "#ffd84a" } else { "#5ff0ff" }, NEON, 0, 0, k * 0.6); }
                }
                x += if two { 2 } else { 1 };
            } else {
                let shade = (x * 37 + y * 91) % 3;
                shape3(BLOCK, left + 2.5, -10, high(y + 0.5), 4.9, 20, 4.9, ["#e89a62", "#dc8a54", "#f2a870"][shade]);
                if y == SURFACE { shape3(ROUND, left + 2.5, -9.6, high(y) - 0.6, 5.2, 21, 2.2, if x % 2 == 0 { "#5fd45a" } else { "#74e468" }); }
                x += 1;
            }
        }
    }
}

// A torch on the back wall. Water puts it out.
fn wall_torch(tx: i64, ty: i64, time: f64) {
    let i = ty * W + tx;
    if solid[i] != 0 { return; }
    let x = tx * SIZE + 2.5;
    let z = high(ty + 0.5);
    rod3(x, -20, z - 2, x, -17, z + 1, 0.7, "#8a4a2e");
    if amount[i] > 0.25 { return; }
    let flick = 1 + 0.16 * sin(time * 21 + tx * 3);
    shape3(BALL, x, -17, z + 2, 2.6, 2.6, 3 * flick, "#ff9a2e", NEON);
    shape3(CONE, x, -17, z + 3.8, 2, 2, 3.4 * flick, "#ffd86a", NEON);
    light3(x, lean_y(-14, z), lean_z(-14, z), 25 * flick);
}

fn wet(x: i64, y: i64) -> bool { return y >= 0 && y < H && solid[y * W + x] == 0 && amount[y * W + x] > 0.02; }

// The height of the first water surface at or below a row in one column, or 0 if there is none.
fn surface_z(x: i64, from: i64) -> f64 {
    for y in from..H {
        if solid[y * W + x] != 0 { return high(y); }
        if wet(x, y) { return high(y + 1) + amount[y * W + x] * SIZE; }
    }
    return 0;
}

// Tiles of water stacked in one column are drawn as one block. Only the top tile shows how
// full it is: a tile with water above it is drawn full, so a falling column looks joined.
fn water(time: f64) {
    for x in W {
        var y = 0;
        while y < H {
            if !wet(x, y) { y += 1; continue; }
            let top = y;
            while wet(x, y) { y += 1; }
            let low = high(y);
            let lift = high(top + 1) + max(0.18, amount[top * W + x]) * SIZE;
            let cx = x * SIZE + 2.5;
            let light_part = min(5.0, lift - low);
            shape3(BLOCK, cx, -10.4, lift - light_part / 2, SIZE, 19.4, light_part, "#3cb4ff");
            if lift - low > 5 { shape3(BLOCK, cx, -10.4, (low + lift - 5) / 2, SIZE, 19.4, lift - 5 - low, if x % 2 == 0 { "#2487ee" } else { "#2a90f4" }); }
            // A pale lip along the surface, with a ripple running through it.
            shape3(BLOCK, cx, -10, lift + 0.12 * sin(time * 5 + x), SIZE, 20.4, 0.9, "#b4f0ff");
        }
    }
    // Bubbles rise through whatever water they find.
    for i in 26 {
        let x = 36 + 86 * scenic_seed(i);
        let z = 6 + (time * (5 + 4 * scenic_seed(i + 9)) + 70 * scenic_seed(i + 40)) % 62;
        let tx = floor(x / SIZE) as i64;
        let ty = floor((100 - z) / SIZE) as i64;
        if wet(tx, ty) && wet(tx, ty - 1) {
            let d = 0.8 + 0.9 * scenic_seed(i + 70);
            shape3(HEX, x, 0, z, d, d, 0.8, "#a8e8ff", 0, 0, PI / 2);
        }
    }
    // Spray where the lake pours through the hole into the cave.
    if solid[14 * W + DIG_X] == 0 && wet(DIG_X, 13) {
        let z = surface_z(DIG_X - 1, 15);
        for k in 9 {
            let u = (time * 2.2 + k * 0.111 * 3) % 1;
            let a = (k % 2) * 2 - 1.0;
            let d = 2.6 * (1 - u * 0.6);
            shape3(BALL, DIG_X * SIZE + 2.5 + a * (2 + u * (5 + k)), -2, z + 7 * u * (1 - u) * 3, d, d, d, "#e8fbff");
        }
    }
}

fn fish(x: f64, z: f64, dir: f64, c: const u8[:], time: f64) {
    push3(x, 0.4, z, if dir > 0 { 0.0 } else { PI }, 0, 0.1 * sin(time * 6));
    let s = dir;
    shape3(BALL, 0, 0, 0, 6, 1.8, 4, c);
    shape3(CONE, -3.8, 0, 0, 3.6, 1, 3.4, c, 0, 0.4 * sin(time * 14), 0, PI / 2);
    shape3(BALL, 0, 0, 2, 2.4, 1, 1.8, "#fff0c0");
    shape3(BALL, 1.6, s * 0.9, 0.5, 1.4, 0.7, 1.4, "#ffffff");
    shape3(BALL, 1.9, s * 1.2, 0.5, 0.7, 0.5, 0.8, "#24184a");
    pop3();
}

fn duck(x: f64, z: f64, time: f64) {
    push3(x, -6, z, 0.5, 0, 0.08 * sin(time * 3.4), 1.1);
    shape3(BALL, 0, 0, 1.6, 8, 5.6, 4.8, "#ffd62e");
    shape3(CONE, -3.8, 0, 3, 2.4, 2.4, 3, "#ffd62e", 0, 0, 0, -0.9);
    shape3(BALL, 2, 0, 5.6, 4.8, 4.6, 4.6, "#ffd62e");
    shape3(BALL, 4.5, 0, 5, 2.6, 2.4, 1.1, "#ff7a2e");
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(BALL, 3.6, s * 1.5, 6.3, 0.9, 0.9, 1.2, "#24184a");
        shape3(BALL, -0.6, s * 2.6, 2.2, 4.4, 1.6, 2.8, "#ffbe2a");
    }
    pop3();
}

// The pick, with chips flying off the tile it is hitting.
fn pick(x: f64, z: f64, t: f64) {
    let swing = 0.55 * sin(t * 14);
    push3(x - 1.5, 5, z + 1, 0, 0, 0.55 + swing, 1.15);
    rod3(0, 0, -1, 0, 0, 13, 0.9, "#ffc070");
    push3(0, 0, 10.6);
    shape3(CONE, 4, 0, -0.6, 2.8, 2.8, 8, "#eef2ff", METAL, 0, 0, PI / 2 + 0.25);
    shape3(CONE, -4, 0, -0.6, 2.8, 2.8, 8, "#eef2ff", METAL, 0, 0, -PI / 2 - 0.25);
    shape3(ROUND, 0, 0, 0, 3.6, 3, 3, "#ff5f7c");
    pop3();
    pop3();
    for k in 7 {
        let u = (t * 2.2 + k / 7.0) % 1;
        let a = 0.4 + k * 0.38;
        let d = 1.8 * (1 - u);
        shape3(ROCK, x + cos(a) * 13 * u, 4, z + sin(a) * 13 * u - 12 * u * u, d, d, d, "#ffe0a8", 0, k + u * 5);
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
        let hx = floor((80 + (px - 80) / ZOOM) / SIZE) as i64;
        let hy = floor(py / SIZE) as i64;
        if hx >= 1 && hx < W - 1 && hy >= SURFACE && hy < H - 1 {
            solid[hy * W + hx] = 0;
            hover_tx = hx;
            hover_ty = hy;
        }
    }

    backdrop(time);
    ground();
    wall_torch(10, 16, time);
    wall_torch(21, 16, time);
    wall_torch(28, 13, time);
    water(time);
    // The duck rides the lake down. The fish keep to the deep end of what is left.
    duck(52 + 3 * sin(time * 0.7), surface_z(10, SURFACE) - 0.6, time);
    for k in 2 {
        let u = time * (0.5 + k * 0.13) + k * 2;
        let x = (if k == 0 { 62.0 } else { 99.0 }) + 16 * sin(u);
        let z = high(12) + (if k == 0 { 5.0 } else { 9.5 }) + sin(time * 2 + k);
        let deep = surface_z(floor(x / SIZE) as i64, SURFACE) - 3;
        if deep > high(12) + 1.4 { fish(x, min(z, deep), if cos(u) > 0 { 1.0 } else { -1.0 }, if k == 0 { "#ff8a2e" } else { "#ff5f94" }, time); }
    }
    let dx, dy, digging = dig_target(tick * STEP);
    if !hover && digging { pick(dx * SIZE + SIZE / 2, high(dy), tick * STEP); }
    pop3();
    finish3();

    if show {
        for y in H {
            for x in W {
                let a = amount[y * W + x];
                if solid[y * W + x] == 0 && a > 0.04 {
                    let cx = 80 + (x * SIZE + SIZE / 2 - 80) * ZOOM;
                    label_number(round(a * 9.0), 0, cx + 0.3, y * SIZE + 1.2, "#0c2a6c", 3.6, 1.0);
                    label_number(round(a * 9.0), 0, cx, y * SIZE + 0.9, "#ffffff", 3.6, 1.0);
                }
            }
        }
    }
    if hover_tx >= 0 {
        let x = 80 + (hover_tx * SIZE - 80) * ZOOM;
        box(x + 0.3, hover_ty * SIZE + 0.3, SIZE - 0.6, SIZE - 0.6, "#ffe47a");
    }

    round_rect(3, 3, 40, 9.4, 3, "rgba(44,26,110,0.92)");
    label("PASSES", 7, 5.6, "#d9ccff", 4.4);
    label_number(passes as f64, 0, 39, 5.4, WHITE, 4.8, 2);
    if !spread {
        round_rect(46, 3, 42, 9.4, 3, "rgba(44,26,110,0.92)");
        label("FALLS ONLY", 67, 5.6, "#ffd23c", 4.4, 1);
    }
}
