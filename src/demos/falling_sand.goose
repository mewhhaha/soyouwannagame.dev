namespace falling_sand_lesson;
import stage;
import sideview;
import std;
import math;

let W = 160;
let H = 100;
let LOOP = 22.0;       // the cave starts over every 22 seconds
let STEP = 1.0 / 60.0; // the rules run 60 times a second, whatever the frame rate

// Every cell of the world holds one of these.
let EMPTY = 0;
let STONE = 1;
let WOOD = 2;
let SAND = 3;
let WATER = 4;
let OIL = 5;
let FLAME = 6;
let SMOKE = 7;
let EMBER = 8; // burning wood or oil: stays put, lights its neighbours, then burns out

var kind: u8[16000] = [0; 16000];
var shade: u8[16000] = [0; 16000]; // a random number fixed when the cell is born, so grains look different
var life: u8[16000] = [0; 16000];  // how many steps a flame, ember or puff of smoke has left
var moved: u8[16000] = [0; 16000]; // set once a cell has acted this step, so nothing moves twice
var solid_cells: u8[16000] = [0; 16000]; // what is drawn as blocks: everything but fire and smoke

var seed = 1;
var tick = 0;      // steps simulated since the cave last started over
var ready = false;
var aim_x = 0.0;
var aim_y = 0.0;
var aiming = false;
var pour = 1;      // the material under the pointer

// The scripted sparks: when they land, and where.
let SPARK_BEAM = 330;
let SPARK_OIL = 600;
let BEAM_X = 73;
let BEAM_Y = 50;
let OIL_X = 140;

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

fn inside(x: i64, y: i64) -> bool { x >= 0 && x < W && y >= 0 && y < H }

// Anything outside the grid counts as stone, so nothing can leave the cave.
fn at(x: i64, y: i64) -> i64 {
    if !inside(x, y) { return STONE; }
    return kind[y * W + x];
}

fn put(x: i64, y: i64, k: i64, lifetime: i64) {
    let i = y * W + x;
    kind[i] = k as u8;
    shade[i] = (rnd() * 255) as u8;
    life[i] = clamp(lifetime, 0, 255) as u8;
    moved[i] = 1;
}

fn fill(k: i64, x0: i64, y0: i64, x1: i64, y1: i64) {
    for y in y0..y1 {
        for x in x0..x1 {
            if inside(x, y) { put(x, y, k, 0); }
        }
    }
}

// Two cells trade places, and both are marked as done for this step.
fn swap_cells(a: i64, b: i64) {
    let k = kind[a];
    let s = shade[a];
    let l = life[a];
    kind[a] = kind[b];
    shade[a] = shade[b];
    life[a] = life[b];
    kind[b] = k;
    shade[b] = s;
    life[b] = l;
    moved[a] = 1;
    moved[b] = 1;
}

// The authored cave: a ramp for the sand, a pool, a wooden beam and a pocket of oil.
fn build_cave() {
    for i in 16000 {
        kind[i] = 0;
        life[i] = 0;
        moved[i] = 0;
    }
    seed = 7;
    tick = 0;
    // Walls, floor and a ceiling with two holes where the sand and the water come in.
    fill(STONE, 0, 0, 3, H);
    fill(STONE, 157, 0, W, H);
    fill(STONE, 0, 95, W, H);
    fill(STONE, 0, 0, W, 4);
    fill(EMPTY, 31, 0, 37, 4);
    fill(EMPTY, 106, 0, 112, 4);
    // Stalactites.
    for x in 6..24 {
        let drop = (24 - x) * 0.55;
        fill(STONE, x, 4, x + 1, 4 + drop as i64);
    }
    // The ramp the sand slides down.
    for x in 8..61 {
        let top = 26 + (x - 8) * 0.31;
        fill(STONE, x, top as i64, x + 1, top as i64 + 3);
    }
    // Low rocks on the left.
    fill(STONE, 3, 84, 24, 95);
    fill(STONE, 24, 78, 44, 95);
    fill(STONE, 44, 88, 52, 95);
    // The cup, full of water.
    fill(STONE, 52, 70, 55, 95);
    fill(STONE, 90, 70, 93, 95);
    fill(WATER, 55, 80, 90, 95);
    // A stone pillar from the ceiling, a stone block, and the wooden beam between them.
    fill(STONE, 96, 4, 100, 50);
    fill(STONE, 62, 50, 72, 58);
    fill(WOOD, BEAM_X - 1, BEAM_Y, 114, BEAM_Y + 3);
    // The oil pocket.
    fill(STONE, 118, 62, 121, 95);
    fill(OIL, 121, 82, 157, 95);
    // Settle: forget who has moved.
    for i in 16000 { moved[i] = 0; }
}

fn pour_at(x: i64, y: i64, k: i64) {
    if !inside(x, y) || x < 3 || x > 156 || y < 4 || y > 94 { return; }
    let here = at(x, y);
    if k == FLAME {
        if here == EMPTY || here == SMOKE { put(x, y, FLAME, 14 + (rnd() * 12) as i64); }
    } else if here == EMPTY {
        put(x, y, k, 0);
    }
}

// The pointer pours the chosen material with a small round brush.
fn brush() {
    let cx = floor(aim_x) as i64;
    let cy = floor(aim_y) as i64;
    for dy in -2..3 {
        for dx in -2..3 {
            if dx * dx + dy * dy <= 5 && rnd() < 0.55 { pour_at(cx + dx, cy + dy, pour); }
        }
    }
}

// Pipes in the ceiling: sand always, water in two bursts.
fn emit() {
    for x in 32..36 {
        if at(x, 3) == EMPTY && rnd() < 0.35 { put(x, 3, SAND, 0); }
    }
    let t = tick * STEP;
    if (t < 4.5 || t > 15.0) && tick % 2 == 1 {
        for x in 107..110 {
            if at(x, 3) == EMPTY && rnd() < 0.8 { put(x, 3, WATER, 0); }
        }
    }
}

// The two sparks that start the fires, then nothing else touches the scene.
fn spark() {
    if tick == SPARK_BEAM {
        put(BEAM_X, BEAM_Y, EMBER, 160);
        put(BEAM_X, BEAM_Y - 1, FLAME, 20);
    }
    if tick == SPARK_OIL {
        var y = 40;
        while y < 94 && at(OIL_X, y) != OIL { y += 1; }
        put(OIL_X, y, EMBER, 100);
        put(OIL_X, y - 1, FLAME, 20);
    }
}

// Can something of kind `k` move into a cell holding `target`? Sand sinks through liquids and
// water sinks through oil, because they are denser.
fn can_enter(k: i64, target: i64) -> bool {
    if target == EMPTY { return true; }
    if k == SAND { return target == WATER || target == OIL; }
    if k == WATER { return target == OIL; }
    return false;
}

// A cell that already moved this step is left alone, otherwise a falling column of sand
// would carry the water it displaces all the way up in one go.
fn try_move(i: i64, x: i64, y: i64, k: i64) -> bool {
    if can_enter(k, at(x, y)) && moved[y * W + x] == 0 {
        swap_cells(i, y * W + x);
        return true;
    }
    return false;
}

// Fall straight down; otherwise slide down and to one side. `dir` says which side to try first.
fn fall(i: i64, x: i64, y: i64, k: i64, dir: i64) -> bool {
    if try_move(i, x, y + 1, k) { return true; }
    if try_move(i, x + dir, y + 1, k) { return true; }
    return try_move(i, x - dir, y + 1, k);
}

// Liquids that cannot fall spread sideways over empty cells, up to `reach` cells.
// Gaps with something above them are skipped, or bubbles would wander through the pool forever.
fn spread(i: i64, x: i64, y: i64, k: i64, dir: i64, reach: i64) -> bool {
    for pass in 2 {
        let d = if pass == 0 { dir } else { -dir };
        var far = 0;
        for n in 1..reach + 1 {
            if at(x + d * n, y) != EMPTY { break; }
            if moved[y * W + x + d * n] == 1 { break; }
            // A gap with liquid above it is about to be filled from above: leave it.
            let above = at(x + d * n, y - 1);
            if above != EMPTY && above != STONE && above != WOOD && above != SMOKE { break; }
            far = n;
        }
        if far > 0 {
            swap_cells(i, y * W + x + d * far);
            return true;
        }
    }
    return false;
}

fn burn_out(i: i64) {
    kind[i] = if rnd() < 0.4 { SMOKE as u8 } else { EMPTY as u8 };
    life[i] = (110 + rnd() * 100) as u8;
}

// Fire looks at its four neighbours: fuel catches, water puts it out.
fn touch(i: i64, x: i64, y: i64, wood_odds: f64, oil_odds: f64) -> bool {
    for n in 4 {
        let nx = x + (if n == 0 { 1 } else if n == 1 { -1 } else { 0 });
        let ny = y + (if n == 2 { 1 } else if n == 3 { -1 } else { 0 });
        let o = at(nx, ny);
        if o == WATER {
            kind[i] = SMOKE as u8;
            life[i] = (60 + rnd() * 50) as u8;
            return true;
        }
        if o == WOOD && rnd() < wood_odds {
            put(nx, ny, EMBER, 90 + (rnd() * 110) as i64);
        } else if o == OIL && rnd() < oil_odds {
            put(nx, ny, EMBER, 70 + (rnd() * 90) as i64);
        }
    }
    return false;
}

fn step_cell(x: i64, y: i64, dir: i64) {
    let i = y * W + x;
    let k = kind[i];
    // Empty, stone and wood never move.
    if k < SAND || moved[i] == 1 { return; }

    if k == SAND {
        fall(i, x, y, k, dir);
    } else if k == WATER {
        if !fall(i, x, y, k, dir) { spread(i, x, y, k, dir, 3); }
    } else if k == OIL {
        if !fall(i, x, y, k, dir) { spread(i, x, y, k, dir, 1); }
    } else if k == FLAME {
        if life[i] == 0 { burn_out(i); return; }
        life[i] = life[i] - 1;
        if touch(i, x, y, 0.04, 0.3) { return; }
        // Flames flicker upward.
        let side = if rnd() < 0.5 { 0 } else if rnd() < 0.5 { dir } else { -dir };
        if rnd() < 0.85 && at(x + side, y - 1) == EMPTY { swap_cells(i, (y - 1) * W + x + side); }
    } else if k == EMBER {
        if life[i] == 0 { burn_out(i); return; }
        life[i] = life[i] - 1;
        if touch(i, x, y, 0.06, 0.3) { return; }
        if at(x, y - 1) == EMPTY {
            let r = rnd();
            if r < 0.1 { put(x, y - 1, FLAME, 8 + (rnd() * 14) as i64); }
            else if r < 0.13 { put(x, y - 1, SMOKE, 110 + (rnd() * 100) as i64); }
        }
    } else if k == SMOKE {
        if life[i] == 0 { kind[i] = EMPTY as u8; return; }
        life[i] = life[i] - 1;
        if rnd() < 0.8 {
            let side = if rnd() < 0.5 { 0 } else if rnd() < 0.5 { dir } else { -dir };
            if at(x + side, y - 1) == EMPTY { swap_cells(i, (y - 1) * W + x + side); }
            else if at(x + dir, y) == EMPTY { swap_cells(i, y * W + x + dir); }
        }
    }
}

// One step of the whole world. Rows run bottom to top so that a grain that falls is never
// visited again below its new home. The sideways scan flips every step if `alternate` is on.
fn world_step(alternate: bool) {
    for i in 16000 { moved[i] = 0; }
    emit();
    spark();
    if aiming { brush(); }
    let dir = if alternate && tick % 2 == 1 { -1 } else { 1 };
    for yi in H - 1 {
        let y = H - 2 - yi;
        for xi in W {
            let x = if dir == 1 { xi } else { W - 1 - xi };
            step_cell(x, y, dir);
        }
    }
    tick += 1;
}

// ---- The cave as a miniature. One cell is one unit, and neighbours of the same material are
// joined into bigger blocks before they are drawn. ----

fn cave_walls(time: f64) {
    side3(time, 0.17, "#2a1f66", "#5a3fb0");
    shape3(BLOCK, 80, -19, 50, 190, 4, 130, "#5a49b8", GRAIN);
    for i in 26 {
        let x = 160 * scenic_seed(i);
        let z = 8 + 84 * scenic_seed(i + 40);
        shape3(ROUND, x, -17, z, 8 + 8 * scenic_seed(i + 80), 2, 6 + 5 * scenic_seed(i + 90), if i % 2 == 0 { "#6a58cc" } else { "#4f3fa6" });
    }
    // Glowing crystals on the back wall.
    for i in 9 {
        let x = [16.0, 60, 86, 109, 130, 150, 41, 126, 104][i];
        let z = [48.0, 90, 62, 74, 52, 66, 38, 88, 24][i];
        for k in 3 { shape3(GEM, x + k * 2.4 - 2.4, -15, z + (k % 2) * 2, 3, 3, 8 - 2 * abs(k - 1.0), ["#5ff0ff", "#ff7fd0", "#a8ff7a"][i % 3], NEON, 0, 0, (k - 1.0) * 0.4); }
    }
    // The two pipes in the ceiling.
    for i in 2 {
        let x = if i == 0 { 34.0 } else { 109.0 };
        let c = if i == 0 { "#ffb43c" } else { "#3cb8ff" };
        shape3(ROUND, x - 4.2, -4, 96.6, 2.4, 12, 9, c, METAL);
        shape3(ROUND, x + 4.2, -4, 96.6, 2.4, 12, 9, c, METAL);
    }
}

fn draw_slabs() {
    for i in 16000 { solid_cells[i] = if kind[i] >= FLAME { 0 } else { kind[i] }; }
    find_slabs(solid_cells[..], W, H, 100);
    for n in slab_count {
        let b = slabs[n];
        let k = b.kind;
        let x = b.x + b.w / 2.0;
        let z = high(b.y + b.h / 2.0);
        let v = shade[b.y * W + b.x];
        if b.w * b.h <= 2 && (k == SAND || k == WATER || k == OIL) {
            // A loose grain or drop. Each has its own depth, so a stream has some body.
            let d = if k == SAND { 1.7 } else { 1.5 };
            shape3(GEM, x, -2 - v / 25.0, z, d, d, d, if k == SAND { if v % 2 == 0 { "#ffd45a" } else { "#ffbe3c" } } else if k == WATER { "#7ad4ff" } else { "#c45fd8" });
            continue;
        }
        if k == STONE {
            shape3(CUBE, x, -8, z, b.w, 16, b.h, if v % 3 == 0 { "#a79cf8" } else { "#9b8ef2" }, GRAIN);
        } else if k == WOOD {
            shape3(CUBE, x, -7, z, b.w, 11, b.h, "#e8924a", GRAIN);
        } else if k == SAND {
            shape3(CUBE, x, -7.5, z, b.w, 13, b.h, ["#ffdc6e", "#ffd35a", "#ffe384"][v % 3]);
        } else {
            let open = at(b.x + b.w / 2, b.y - 1);
            let water = k == WATER;
            shape3(CUBE, x, -8, z, b.w, 14, b.h, if water { "#2f9dff" } else { "#8a3fb4" });
            if open == EMPTY || open == SMOKE {
                shape3(CUBE, x, -7.9, high(b.y) - 0.45, b.w, 14, 0.9, if water { "#a8ecff" } else { "#e08af0" });
            }
        }
    }
    // The nails that hold the beam, until it burns.
    for i in 5 {
        let x = BEAM_X + 1 + i * 9;
        if at(x, BEAM_Y + 1) == WOOD { shape3(HEX, x + 0.5, -1.2, high(BEAM_Y + 1.5), 1.4, 1.4, 0.8, "#fff0c8", METAL, 0, PI / 2); }
    }
}

// Flames, embers and smoke are drawn cell by cell. Each half of the cave gets one light,
// placed at the middle of its fire.
fn draw_fire(time: f64) {
    var fx: f64[2] = [0.0; 2];
    var fy: f64[2] = [0.0; 2];
    var fires: f64[2] = [0.0; 2];
    for y in 4..95 {
        for x in 3..157 {
            let i = y * W + x;
            let k = kind[i];
            if k < FLAME { continue; }
            let v = shade[i] / 255.0;
            let z = high(y + 0.5);
            if k == SMOKE {
                let u = min(life[i] / 90.0, 1.0);
                let d = 1 + 2.4 * u;
                shape3(GEM, x + 0.5, -3 - 9 * v, z, d, d, d, if v < 0.5 { "#d8ccf6" } else { "#b9a8e6" }, 0, v * 6);
                continue;
            }
            let side = if x < 118 { 0 } else { 1 };
            fx[side] += x;
            fy[side] += y;
            fires[side] += 1.0;
            if k == EMBER {
                let hot = min(life[i] / 50.0, 1.0) * (0.6 + 0.4 * sin(time * 14 + v * 40));
                shape3(CUBE, x + 0.5, -7, z, 1, 11.4, 1, if hot > 0.6 { "#ffb02e" } else if hot > 0.3 { "#ff6a1e" } else { "#c8321e" }, NEON);
            } else {
                let u = min(life[i] / 14.0, 1.0);
                let d = 1.4 + 1.8 * u;
                shape3(GEM, x + 0.5, -2 - 9 * v, z + 0.6, d, d, d * 1.9, if u > 0.75 { "#fff0a0" } else if u > 0.4 { "#ffc02e" } else { "#ff7a1e" }, NEON);
            }
        }
    }
    for n in 2 {
        if fires[n] > 2 { side_light(fx[n] / fires[n], 6, high(fy[n] / fires[n]) + 3, min(46.0, 16 + fires[n] * 0.35)); }
    }
}

// A spark drops from the ceiling just before each fire starts.
fn draw_spark(sx: f64, sy: f64, start: i64) {
    let u = (tick - (start - 36)) / 36.0;
    if u < 0 || u > 1 { return; }
    let z = high(4 + (sy - 4) * u * u);
    shape3(BALL, sx + 0.5, 0, z, 3.4, 3.4, 3.4, "#fff0a0", NEON);
    for k in 5 { shape3(GEM, sx + 0.5 + sin(k * 9.0 + tick), 0, z + 2 + k * 1.8, 2 - k * 0.3, 2 - k * 0.3, 2.4, "#ff9a2e", NEON); }
}

export "falling-sand" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    pour = clamp(number_control("material", 1) as i64, 1, 5);
    // Material 4 is fire; the others are sand, water, oil, stone in that order.
    pour = if pour == 1 { SAND } else if pour == 2 { WATER } else if pour == 3 { OIL } else if pour == 4 { FLAME } else { STONE };
    let alternate = toggle("alternate");
    aiming = hover;
    aim_x = 80 + (px - 80) * cos(0.17);
    aim_y = py;

    // Follow the timeline: restart when it loops or jumps back, and catch up when it jumps ahead.
    let target = time % LOOP;
    if !ready || target < tick * STEP - 0.05 {
        build_cave();
        ready = true;
    }
    let behind = floor((target - tick * STEP) / STEP) as i64;
    let cap = if dt == 0 { 700 } else { 40 };
    for n in min(behind, cap) { world_step(alternate); }

    cave_walls(time);
    draw_slabs();
    draw_fire(time);
    draw_spark(BEAM_X, BEAM_Y - 1, SPARK_BEAM);
    draw_spark(OIL_X, 81, SPARK_OIL);
    finish_side3();

    if hover {
        // What the pointer pours, and where.
        let n = clamp(number_control("material", 1) as i64, 1, 5) - 1;
        let c = ["#ffd05a", "#7ad4ff", "#d987ee", "#ff8a2e", "#c4bcff"][n];
        ring_w(px, py, 3.4, c, 0.9);
        round_rect(3, 87.6, 34, 9.4, 3, "rgba(44,26,110,0.92)");
        label(["SAND", "WATER", "OIL", "FIRE", "STONE"][n], 20, 90.2, c, 4.4, 1);
    }
}
