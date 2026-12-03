namespace falling_sand_lesson;
import stage;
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
var glow: f64[16000] = [0.0; 16000];
var pixels: u8[64000] = [0; 64000];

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

// A soft orange light around every flame and ember.
fn light_fires() {
    for i in 16000 { glow[i] = 0.0; }
    for y in 4..95 {
        for x in 3..157 {
            let k = kind[y * W + x];
            if k == FLAME || k == EMBER {
                let power = if k == FLAME { 0.7 } else { 0.5 };
                for dy in -4..5 {
                    for dx in -4..5 {
                        let nx = x + dx;
                        let ny = y + dy;
                        if inside(nx, ny) {
                            let d = sqrt((dx * dx + dy * dy) as f64);
                            if d < 4.5 { glow[ny * W + nx] += power * (1 - d / 4.5) * (1 - d / 4.5); }
                        }
                    }
                }
            }
        }
    }
}

fn paint(time: f64) {
    for y in H {
        for x in W {
            let i = y * W + x;
            let k = kind[i];
            let s = shade[i] / 255.0;
            let g = min(glow[i], 1.4);
            // The cave wall behind everything: dark, with slow patches of lighter rock.
            let patch = sin(x * 0.13 + sin(y * 0.09) * 2) * sin(y * 0.11 + x * 0.05);
            var r = 24 + 5 * patch + y * 0.06;
            var gr = 22 + 5 * patch;
            var b = 38 + 7 * patch;
            if k == STONE {
                let lit = if at(x, y - 1) != STONE { 1.3 } else { 1.0 };
                let f = (0.72 + 0.4 * s) * lit;
                r = 100 * f;
                gr = 106 * f;
                b = 134 * f;
            } else if k == WOOD {
                let grain = if (x + y / 2) % 3 == 0 { 0.82 } else { 1.0 };
                let f = (0.85 + 0.3 * s) * grain;
                r = 156 * f;
                gr = 98 * f;
                b = 56 * f;
            } else if k == SAND {
                let f = 0.84 + 0.32 * s;
                r = 236 * f;
                gr = 196 * f;
                b = 112 * f * (0.9 + 0.2 * s);
            } else if k == WATER {
                let top = at(x, y - 1) == EMPTY || at(x, y - 1) == SMOKE;
                let f = 0.9 + 0.2 * s;
                if top {
                    r = 150;
                    gr = 205;
                    b = 255;
                } else {
                    r = 42 * f;
                    gr = (100 + 16 * (1 - y / 100.0)) * f;
                    b = 214 * f;
                }
            } else if k == OIL {
                let top = at(x, y - 1) == EMPTY || at(x, y - 1) == SMOKE;
                let f = 0.85 + 0.3 * s;
                if top {
                    r = 170;
                    gr = 120;
                    b = 150;
                } else {
                    r = 92 * f;
                    gr = 56 * f;
                    b = 40 * f;
                }
            } else if k == EMBER {
                let flicker = 0.5 + 0.5 * sin(time * 14 + s * 40);
                let heat = min(life[i] / 50.0, 1.0);
                r = mix_value(130, 255, heat * (0.6 + 0.4 * flicker));
                gr = mix_value(30, 150, heat * flicker);
                b = 24;
            } else if k == FLAME {
                let heat = min(life[i] / 14.0, 1.0);
                r = 255;
                gr = mix_value(110, 235, heat * (0.7 + 0.3 * s));
                b = mix_value(30, 110, heat * s);
            } else if k == SMOKE {
                let a = min(life[i] / 90.0, 1.0) * (0.35 + 0.25 * s);
                r = mix_value(r, 150, a);
                gr = mix_value(gr, 150, a);
                b = mix_value(b, 165, a);
            }
            if k != FLAME && k != EMBER {
                r += 150 * g;
                gr += 70 * g;
                b += 10 * g;
            }
            put_rgb(pixels[..], x, y, r, gr, b);
        }
    }
}

// A spark drops from the ceiling just before each fire starts.
fn draw_spark(sx: f64, sy: f64, start: i64) {
    let u = (tick - (start - 36)) / 36.0;
    if u < 0 || u > 1 { return; }
    let y = 4 + (sy - 4) * u * u;
    additive(true);
    ell(sx + 0.5, y, 4.5, 4.5, "#5a2d0a");
    ell(sx + 0.5, y, 2.2, 2.2, "#ffb347");
    additive(false);
    ell(sx + 0.5, y, 1, 1, "#fff3c4");
}

export "falling-sand" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    pour = clamp(number_control("material", 1) as i64, 1, 5);
    // Material 4 is fire; the others are sand, water, oil, stone in that order.
    pour = if pour == 1 { SAND } else if pour == 2 { WATER } else if pour == 3 { OIL } else if pour == 4 { FLAME } else { STONE };
    let alternate = toggle("alternate");
    aiming = hover;
    aim_x = px;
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

    light_fires();
    paint(time);
    pixel_buffer(pixels[..], 160, 100);
    draw_spark(BEAM_X, BEAM_Y - 1, SPARK_BEAM);
    draw_spark(OIL_X, 81, SPARK_OIL);
}
