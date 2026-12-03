namespace juice_layers_lesson;
import stage;
import kit;
import std;
import math;

// A plain Breakout. The rules never change: only how loudly the game answers a hit.
// Level 0 is the bare rules. Each step up adds one layer of feedback, in this order:
//   1 tumbling bricks   2 squash and stretch   3 particles   4 screen shake
//   5 hit-stop          6 trail and colour     7 pulsing background, wobbling walls

let LOOP = 30.0;
let COLS = 10;
let ROWS = 4;
let BW = 14.0;
let BH = 5.0;
let BX = 5.0;
let BY = 15.0;
let PITCH_X = 15.0;
let PITCH_Y = 6.0;
let PY = 91.0;          // paddle top
let PW = 24.0;
let PH = 4.0;
let R = 2.5;            // ball radius
let SPEED = 100.0;
let PAD_SPEED = 150.0;

struct Brick { alive: bool = true, born: f64 = 0 }
struct Chunk { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, rot: f64 = 0, vr: f64 = 0, row: i64 = 0, age: f64 = 99 }
struct Spark { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, row: i64 = 0, age: f64 = 99, life: f64 = 1 }

struct World {
    px: f64 = 80, shown: f64 = 80, pvx: f64 = 0,
    x: f64 = 80, y: f64 = 80, vx: f64 = 30, vy: f64 = -95,
    bricks: Brick[40] = [Brick {}; 40],
    left: i64 = 40, wait: f64 = 0,
    chunks: Chunk[24] = [Chunk {}; 24], next_chunk: i64 = 0,
    sparks: Spark[160] = [Spark {}; 160], next_spark: i64 = 0,
    trail_x: f64[12] = [80.0; 12], trail_y: f64[12] = [80.0; 12], trail_tick: i64 = 0,
    sq: f64 = 0,          // ball squash, 1 right after an impact
    psq: f64 = 0,         // paddle squash
    trauma: f64 = 0,      // screen shake, falls off quickly
    freeze: i64 = 0,      // steps left of hit-stop
    flash: f64 = 0,       // white flash over the whole screen
    bflash: f64 = 0,      // ball takes the colour of the brick it broke
    bcol: i64 = 0,
    pulse: f64 = 0, hx: f64 = 80, hy: f64 = 40,   // background pulse and where it came from
    wob: f64 = 0,         // wall wobble
    hits: i64 = 0, seed: i64 = 7,
}
var w = World {};
var lv = 7;            // juice level this frame
var mult = 1.0;        // "too much" overdrive

fn brick_colour(row: i64) -> const u8[:] {
    if row == 0 { return PINK; }
    if row == 1 { return "#ff9f43"; }
    if row == 2 { return SUN; }
    return MOSS;
}

// A small deterministic random source, so the same moment always looks the same.
fn rnd() -> f64 {
    w.seed = (w.seed * 1103515245 + 12345) % 2147483648;
    return ((w.seed / 65536) % 1024) / 1024.0;
}

fn refill() {
    for i in 40 {
        w.bricks[i] = Brick { true, sim_time() + (i % COLS) * 0.03 };
    }
    w.left = 40;
}

fn serve() {
    w.x = w.px;
    w.y = PY - 8;
    let a = (rnd() - 0.5) * 1.2;
    w.vx = sin(a) * SPEED;
    w.vy = -cos(a) * SPEED;
}

// Layer 1: a broken brick falls and tumbles instead of vanishing.
fn drop_brick(i: i64, ox: f64, oy: f64) {
    let k = w.next_chunk;
    w.next_chunk = (k + 1) % 24;
    w.chunks[k] = Chunk {
        ox + BW / 2, oy + BH / 2, w.vx * 0.25 + (rnd() - 0.5) * 40, -45 - rnd() * 25,
        0, (rnd() - 0.5) * 16, i / COLS, 0,
    };
}

// Layer 3: a burst of particles in the colour of what was hit.
fn burst(x: f64, y: f64, row: i64, count: i64, power: f64) {
    for n in count {
        let a = rnd() * 6.2832;
        let s = (0.35 + rnd() * 0.65) * power;
        let k = w.next_spark;
        w.next_spark = (k + 1) % 160;
        w.sparks[k] = Spark { x, y, cos(a) * s, sin(a) * s - 15, row, 0, 0.35 + rnd() * 0.4 };
    }
}

fn hit_brick(i: i64) {
    let bx = BX + (i % COLS) * PITCH_X;
    let by = BY + (i / COLS) * PITCH_Y;
    let row = i / COLS;
    w.bricks[i].alive = false;
    w.left = w.left - 1;
    if lv >= 1 { drop_brick(i, bx, by); }
    if lv >= 2 { w.sq = 1.0 * mult; }
    if lv >= 3 { burst(bx + BW / 2, by + BH / 2, row, (9 * mult) as i64, 55.0 * mult); }
    if lv >= 4 { w.trauma = min(1.0, max(w.trauma, 0.45 * mult)); }
    if lv >= 5 { w.freeze = max(w.freeze, (6 * mult) as i64); }
    if lv >= 6 { w.flash = if mult > 1 { 0.7 } else { 0.28 }; w.bflash = 1; w.bcol = row; }
    if lv >= 7 { w.pulse = 1; w.hx = bx + BW / 2; w.hy = by + BH / 2; w.wob = max(w.wob, 0.6 * mult); }
}

fn hit_paddle() {
    if lv >= 2 { w.psq = 1.0 * mult; w.sq = 0.7 * mult; }
    if lv >= 3 { burst(w.x, PY, 4, (5 * mult) as i64, 40.0 * mult); }
    if lv >= 4 { w.trauma = min(1.0, max(w.trauma, 0.2 * mult)); }
    if lv >= 6 { w.flash = max(w.flash, 0.1 * mult); }
    if lv >= 7 { w.pulse = max(w.pulse, 0.5); w.hx = w.x; w.hy = PY; }
}

fn hit_wall() {
    if lv >= 2 { w.sq = max(w.sq, 0.6 * mult); }
    if lv >= 7 { w.wob = max(w.wob, 0.5 * mult); }
}

// The paddle only follows the controls and the ball only follows the rules; none of this
// depends on the juice level, except that hit-stop pauses both for a few steps.
fn rules(ctrl: Pad) {
    w.pvx = ctrl.x * PAD_SPEED;
    w.px = min(160.0 - PW / 2, max(PW / 2, w.px + w.pvx * STEP));
    w.x += w.vx * STEP;
    w.y += w.vy * STEP;
    if w.x < R { w.x = R; w.vx = abs(w.vx); hit_wall(); }
    if w.x > 160 - R { w.x = 160 - R; w.vx = -abs(w.vx); hit_wall(); }
    if w.y < R { w.y = R; w.vy = abs(w.vy); hit_wall(); }
    if w.vy > 0 && w.y + R >= PY && w.y - R <= PY + PH && abs(w.x - w.px) <= PW / 2 + R {
        let t = min(1.0, max(-1.0, (w.x - w.px) / (PW / 2)));
        w.vx = t * 70.0;
        w.vy = -sqrt(SPEED * SPEED - w.vx * w.vx);
        w.y = PY - R;
        w.hits += 1;
        hit_paddle();
    }
    if w.y > 104 { serve(); }
    if w.left > 0 {
        var done = false;
        for i in 40 {
            if w.bricks[i].alive && !done {
                let bx = BX + (i % COLS) * PITCH_X;
                let by = BY + (i / COLS) * PITCH_Y;
                if w.x + R > bx && w.x - R < bx + BW && w.y + R > by && w.y - R < by + BH {
                    // Came in from above or below: bounce vertically. Otherwise from the side.
                    let py = w.y - w.vy * STEP;
                    if py + R <= by || py - R >= by + BH { w.vy = -w.vy; } else { w.vx = -w.vx; }
                    hit_brick(i);
                    done = true;
                }
            }
        }
        if w.left == 0 { w.wait = 0.5; }
    }
}

// Everything that only exists to be looked at keeps moving, even during hit-stop.
fn feedback() {
    w.shown = if lv >= 1 { w.shown + (w.px - w.shown) * min(1.0, 40 * STEP) } else { w.px };
    w.sq = max(0.0, w.sq - 6 * STEP);
    w.psq = max(0.0, w.psq - 7 * STEP);
    w.trauma = max(0.0, w.trauma - 2.2 * STEP);
    w.flash = max(0.0, w.flash - 3.5 * STEP);
    w.bflash = max(0.0, w.bflash - 3 * STEP);
    w.pulse = max(0.0, w.pulse - 1.6 * STEP);
    w.wob = max(0.0, w.wob - 1.2 * STEP);
    for i in 24 {
        if w.chunks[i].age < 1.0 {
            w.chunks[i].vy = w.chunks[i].vy + 210 * STEP;
            w.chunks[i].x = w.chunks[i].x + w.chunks[i].vx * STEP;
            w.chunks[i].y = w.chunks[i].y + w.chunks[i].vy * STEP;
            w.chunks[i].rot = w.chunks[i].rot + w.chunks[i].vr * STEP;
            w.chunks[i].age = w.chunks[i].age + STEP;
        }
    }
    for i in 160 {
        if w.sparks[i].age < w.sparks[i].life {
            w.sparks[i].vy = w.sparks[i].vy + 130 * STEP;
            w.sparks[i].x = w.sparks[i].x + w.sparks[i].vx * STEP;
            w.sparks[i].y = w.sparks[i].y + w.sparks[i].vy * STEP;
            w.sparks[i].age = w.sparks[i].age + STEP;
        }
    }
}

fn step(ctrl: Pad) {
    if w.wait > 0 {
        w.wait -= STEP;
        if w.wait <= 0 { refill(); }
    }
    if w.freeze > 0 {
        w.freeze -= 1;
    } else {
        rules(ctrl);
        w.trail_tick += 1;
        if w.trail_tick % 2 == 0 {
            for i in 11 {
                w.trail_x[11 - i] = w.trail_x[10 - i];
                w.trail_y[11 - i] = w.trail_y[10 - i];
            }
            w.trail_x[0] = w.x;
            w.trail_y[0] = w.y;
        }
    }
    feedback();
}

// With nobody playing, the paddle tracks the ball, aiming a little off-centre so the shots vary.
fn autopilot() -> Input {
    let off = ((w.hits * 37) % 11 - 5) * 1.5;
    let want = w.x + off - w.px;
    return Input { x: min(1.0, max(-1.0, want / 3.0)) };
}

fn draw_world() {
    let t = sim_time();
    // Layer 7: the background throbs and a ring leaves the point of impact.
    rect(0, 0, 160, 100, if lv >= 7 { "#14122e" } else { "#0a0a0a" });
    if lv >= 7 {
        opacity(min(1.0, w.pulse * 0.3 * mult));
        rect(0, 0, 160, 100, "#5b3fb5");
        opacity(w.pulse * 0.5);
        ring(w.hx, w.hy, (1 - w.pulse) * 70, "#b9a7ff");
        opacity(1);
        // Walls that wobble when anything touches them, and breathe a little when nothing does.
        let amp = (0.25 + w.wob * 2) * (if mult > 1 { 2.0 } else { 1.0 });
        for k in 25 {
            let y = k * 4.0;
            let wave = sin(y * 0.12 + t * 4) * amp;
            rect(wave - 1, y, 3, 4, SKY);
            rect(158 - wave, y, 3, 4, SKY);
        }
        for k in 40 {
            let x = k * 4.0;
            rect(x, sin(x * 0.12 + t * 4) * amp - 1, 4, 3, SKY);
        }
    }

    // Layer 4: the whole playfield shifts by a random offset that dies away.
    save();
    if lv >= 4 && w.trauma > 0 {
        let a = w.trauma * 5.0 * mult;
        translate(floor(sin(t * 137) * a + 0.5), floor(cos(t * 113) * a + 0.5));
    }

    // Bricks.
    for i in 40 {
        if w.bricks[i].alive {
            let bx = BX + (i % COLS) * PITCH_X;
            var by = BY + (i / COLS) * PITCH_Y;
            if lv >= 7 { by += sin(t * 3 + (i % COLS) * 0.7) * 0.7; }
            let grow = if lv >= 1 { min(1.0, max(0.0, (t - w.bricks[i].born) / 0.2)) } else { 1.0 };
            if grow > 0 {
                save();
                translate(bx + BW / 2, by + BH / 2);
                scale(grow, grow);
                rect(-BW / 2, -BH / 2, BW, BH, brick_colour(i / COLS));
                restore();
            }
        }
    }
    // Layer 1: the broken bricks. Layer 6 paints them white for their first instant.
    for i in 24 {
        let c = w.chunks[i];
        if c.age < 1.0 {
            save();
            translate(c.x, c.y);
            rotate(c.rot);
            let s = 1 - c.age * 0.5;
            scale(s, s);
            opacity(1 - c.age * c.age);
            rect(-BW / 2, -BH / 2, BW, BH, if lv >= 6 && c.age < 0.07 { WHITE } else { brick_colour(c.row) });
            restore();
        }
    }
    opacity(1);
    // Layer 3: particles.
    for i in 160 {
        let s = w.sparks[i];
        if s.age < s.life {
            opacity(min(1.0, 2 * (1 - s.age / s.life)));
            let size = if mult > 1 { 3.0 } else { 2.0 };
            rect(floor(s.x), floor(s.y), size, size, if s.row == 4 { WHITE } else { brick_colour(s.row) });
        }
    }
    opacity(1);

    // Layer 6: a trail of fading ball copies.
    if lv >= 6 {
        let n = if mult > 1 { 12 } else { 8 };
        for i in n {
            let f = 1.0 - (i + 1) / (n + 1.0);
            opacity(0.5 * f);
            ell(w.trail_x[i], w.trail_y[i], R * f, R * f, SKY);
        }
        opacity(1);
    }

    // The paddle. Layer 1 eases it and leans it into the move; layer 2 bulges it on a hit.
    let lean = if lv >= 1 { (w.px - w.shown) * 0.012 } else { 0.0 };
    let sx = if lv >= 2 { 1 + 0.3 * w.psq } else { 1.0 };
    let sy = if lv >= 2 { 1 - 0.45 * w.psq } else { 1.0 };
    let dip = if lv >= 2 { 1.6 * w.psq } else { 0.0 };
    if lv >= 1 {
        save();
        translate(w.shown, PY + PH / 2 + dip);
        rotate(lean);
        scale(sx, sy);
        rect(-PW / 2, -PH / 2, PW, PH, WHITE);
        restore();
    } else {
        rect(floor(w.px - PW / 2), PY, PW, PH, WHITE);
    }

    // The ball. Layer 2 stretches it along its motion and squashes it on impact.
    if lv >= 2 {
        save();
        translate(w.x, w.y);
        rotate(atan2(w.vy, w.vx));
        let along = 1.3 - 0.75 * w.sq;
        let across = 0.85 + 0.55 * w.sq;
        ell(0, 0, R * along, R * across, WHITE);
        if lv >= 6 && w.bflash > 0 {
            opacity(w.bflash);
            ell(0, 0, R * along, R * across, brick_colour(w.bcol));
            opacity(1);
        }
        restore();
    } else {
        rect(floor(w.x - R), floor(w.y - R), 2 * R, 2 * R, WHITE);
    }
    restore();

    // Layer 6: a quick white flash over everything.
    if lv >= 6 && w.flash > 0 {
        opacity(w.flash);
        rect(0, 0, 160, 100, WHITE);
        opacity(1);
    }
}

// One pip per layer, lit up to the current level; the newest one is boxed.
fn draw_meter() {
    for i in 7 {
        let lit = i < lv;
        let c = if i == 0 { PINK } else if i == 1 { "#ff9f43" } else if i == 2 { SUN } else if i == 3 { MOSS } else if i == 4 { MINT } else if i == 5 { SKY } else { "#b9a7ff" };
        rect(110 + i * 7, 4, 5, 4, if lit { c } else { LINE });
        if i == lv - 1 { box(109 + i * 7, 3, 7, 6, WHITE); }
    }
}

export "juice-layers" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    lv = min(7.0, max(0.0, floor(number_control("level", 7) + 0.5))) as i64;
    mult = if toggle("too_much") { 2.6 } else { 1.0 };
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        refill();
    }
    for i in steps {
        let replay = autopilot();
        step(tick(replay));
    }
    draw_world();
    draw_meter();
    signal_jump(clock.prev.jump);
}
