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
    if row == 0 { return "#ff4d94"; }
    if row == 1 { return "#ff9436"; }
    if row == 2 { return "#ffe042"; }
    return "#36e8a0";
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

// ---- drawing ----

// A brick at its own origin. From level 2 on it has eyes, and they follow the ball.
fn jelly(row: i64, look_x: f64, look_y: f64, blink: bool, broken: bool, white: bool) {
    let c = if white { "#ffffff" } else { brick_colour(row) };
    if lv == 0 {
        shape3(BLOCK, 0, 0, 1, BW, BH, 2, c);
        return;
    }
    shape3(ROUND, 0, 0, 2.6, BW + 0.4, BH + 0.4, 5.2, c, if white { NEON } else { 0.0 });
    if lv < 2 || white { return; }
    for s in 2 {
        let x = s * 5 - 2.5;
        if broken {
            for k in 2 { shape3(BLOCK, x, 0, 5.4, 2.6, 0.7, 0.6, "#2a1240", 0, PI / 4 + k * PI / 2); }
        } else if blink {
            shape3(BLOCK, x, 0, 5.4, 2.4, 0.7, 0.6, "#2a1240");
        } else {
            shape3(BALL, x, 0, 4.9, 3, 3, 2, "#ffffff");
            shape3(ROCK, x + look_x * 0.6, look_y * 0.6, 5.7, 1.4, 1.4, 1, "#2a1240");
        }
    }
}

// How far the floor is pushed up at a point by the ring spreading from the last hit.
fn ripple(x: f64, y: f64) -> f64 {
    if w.pulse <= 0.01 { return 0.0; }
    let d = hypot(x - w.hx, y - w.hy) - (1 - w.pulse) * 95;
    return exp(-d * d / 110) * w.pulse * 7 * mult;
}

fn table(t: f64) {
    if lv < 7 {
        shape3(BLOCK, 80, 52, -2, 164, 112, 4, if lv == 0 { "#2a2a34" } else { "#3a3370" });
    } else {
        // Layer 7: a floor of tiles that a hit sends a wave through.
        for i in 160 {
            let x = 5 + (i % 16) * 10.0;
            let y = 1 + (i / 16) * 11.0;
            let up = ripple(x, y);
            shape3(ROUND, x, y, up - 3, 9.6, 10.6, 5, if up > 1.4 { "#ff6fd0" } else if (i % 16 + i / 16) % 2 == 0 { "#4c3aa8" } else { "#5844bc" }, if up > 1.4 { NEON } else { 0.0 });
        }
    }
    // Walls. They wobble at level 7.
    let amp = if lv >= 7 { 0.3 + 2.4 * w.wob * mult } else { 0.0 };
    let glow = if lv >= 7 { NEON } else { 0.0 };
    let c = if lv == 0 { "#8a8a98" } else { "#4fd4ff" };
    for k in 11 {
        let y = 1 + k * 10.4;
        let wave = sin(y * 0.12 + t * 9) * amp;
        shape3(ROUND, -3 + wave, y, 2, 4, 11, 9, c, glow);
        shape3(ROUND, 163 - wave, y, 2, 4, 11, 9, c, glow);
    }
    for k in 16 { shape3(ROUND, 5 + k * 10, -3 + sin(k * 1.2 + t * 9) * amp, 2, 10.6, 4, 9, c, glow); }
}

fn playfield(t: f64) {
    // Layer 4: a knock to the camera.
    let a = if lv >= 4 { w.trauma * 4 * mult } else { 0.0 };
    scene3(t, 0, 1.08, 0.95, if lv == 0 { "#16161c" } else { "#1d1350" }, if lv == 0 { "#16161c" } else { "#3a1f7c" },
           80 + sin(t * 137) * a, 48 + cos(t * 113) * a, 0, 420);
    table(t);

    for i in 40 {
        if !w.bricks[i].alive { continue; }
        let x = BX + (i % COLS) * PITCH_X + BW / 2;
        let y = BY + (i / COLS) * PITCH_Y + BH / 2;
        let grow = if lv >= 1 { clamp((t - w.bricks[i].born) / 0.2, 0.0, 1.0) } else { 1.0 };
        if grow <= 0 { continue; }
        let dx = w.x - x;
        let dy = w.y - y;
        let far = max(hypot(dx, dy), 0.1);
        push3(x, y, if lv >= 7 { ripple(x, y) + 0.7 + 0.7 * sin(t * 3 + (i % COLS) * 0.7) } else { 0.0 }, 0, 0, 0, grow);
        jelly(i / COLS, dx / far, dy / far, far < 13, false, false);
        pop3();
    }

    // Layer 1: broken bricks tumble up at you and away.
    for c in w.chunks {
        if c.age >= 1 { continue; }
        push3(c.x, c.y, 8 + 70 * c.age * (1 - c.age), c.rot * 0.5, c.rot, c.rot * 0.7, 1 - 0.5 * c.age);
        jelly(c.row, 0, 0, false, true, lv >= 6 && c.age < 0.07);
        pop3();
    }
    // Layer 3: crumbs in the colour of the brick.
    for i in 160 {
        let s = w.sparks[i];
        if s.age >= s.life { continue; }
        let u = 1 - s.age / s.life;
        let d = (if mult > 1 { 4.0 } else { 2.8 }) * min(1.0, 2 * u);
        shape3(if i % 2 == 0 { GEM } else { BLOCK }, s.x, s.y, 5 + 30 * u * (1 - u), d, d, d, if s.row == 4 { "#ffffff" } else { brick_colour(s.row) }, if lv >= 6 { NEON } else { 0.0 }, s.age * 9 + i, s.age * 7);
    }
    // Layer 6: a comet's tail.
    if lv >= 6 {
        let n = if mult > 1 { 12 } else { 9 };
        for i in n {
            let f = 1 - (i + 1) / (n + 1.0);
            shape3(ROCK, w.trail_x[i], w.trail_y[i], 3.4, 5.4 * f, 5.4 * f, 5 * f, if w.bflash > 0.2 { brick_colour(w.bcol) } else { "#5ce6ff" }, NEON);
        }
    }

    // The paddle: a plain bar, then a springy cushion.
    if lv == 0 {
        shape3(BLOCK, w.px, PY + PH / 2, 1, PW, PH, 2, "#ffffff");
    } else {
        let squash = if lv >= 2 { w.psq } else { 0.0 };
        push3(w.shown, PY + PH / 2 + 1.6 * squash, 3, -(w.px - w.shown) * 0.012);
        shape3(ROUND, 0, 0, 0, PW * (1 + 0.3 * squash), PH * (1.1 - 0.4 * squash), 6, "#ffffff");
        for s in 2 { shape3(BALL, (s * 2 - 1.0) * PW * (1 + 0.3 * squash) / 2, 0, 0, 5.4, 5.4 - 1.6 * squash, 6.6, "#ff5fa8", if lv >= 6 { NEON } else { 0.0 }); }
        if lv >= 2 { for s in 2 { shape3(BALL, s * 6 - 3.0, -0.4, 3, 2.6, 2.4, 1.4, "#2a1240"); } }
        pop3();
    }

    // The ball stretches along its path and flattens when it hits.
    if lv >= 2 {
        shape3(BALL, w.x, w.y, 3.6, 2 * R * (1.35 - 0.8 * w.sq), 2 * R * (0.9 + 0.6 * w.sq), 5, if lv >= 6 && w.bflash > 0.2 { brick_colour(w.bcol) } else { "#ffffff" }, if lv >= 6 { NEON } else { 0.0 }, atan2(w.vy, w.vx));
    } else {
        shape3(BLOCK, w.x, w.y, 1, 2 * R, 2 * R, 2, "#ffffff");
    }
    finish3();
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
    playfield(sim_time());

    // Layer 6: the whole screen blinks.
    if lv >= 6 && w.flash > 0 {
        opacity(w.flash * 0.6);
        rect(0, 0, 160, 100, WHITE);
        opacity(1.0);
    }

    round_rect(4, 2.6, 152, 9.4, 4, "rgba(26,14,76,0.94)");
    label(if mult > 1.0 { "TOO MUCH" } else { "JUICE" }, 8.4, 5.2, if mult > 1.0 { "#ff7f9c" } else { "#d6c6ff" }, 4.4);
    for i in 7 { round_rect(40 + i * 7, 4.7, 5.6, 5.2, 1.5, if i < lv { ["#ff4d94", "#ff9436", "#ffe042", "#36e8a0", "#3fd8d0", "#4cb4ff", "#b9a7ff"][i] } else { "#4a3a80" }); }
    var name: const u8[:] = "JUST THE RULES";
    if lv == 1 { name = "+ TUMBLING BRICKS"; }
    if lv == 2 { name = "+ SQUASH, STRETCH"; }
    if lv == 3 { name = "+ CRUMBS"; }
    if lv == 4 { name = "+ SCREEN SHAKE"; }
    if lv == 5 { name = "+ FROZEN FRAMES"; }
    if lv == 6 { name = "+ TRAIL AND FLASH"; }
    if lv == 7 { name = "+ WAVES AND WOBBLE"; }
    label(name, 152, 5.2, WHITE, 4.2, 2);
}
