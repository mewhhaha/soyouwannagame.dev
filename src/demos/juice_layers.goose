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

fn brick_top(row: i64) -> const u8[:] {
    if row == 0 { return "#ff99c4"; }
    if row == 1 { return "#ffc785"; }
    if row == 2 { return "#fff5a3"; }
    return "#9cffd5";
}

fn brick_dark(row: i64) -> const u8[:] {
    if row == 0 { return "#a81959"; }
    if row == 1 { return "#b34d0e"; }
    if row == 2 { return "#b8890b"; }
    return "#128c5c";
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

// Glowing beveled neon Breakout brick with cute blinking eyes when juiced!
fn draw_neon_brick(row: i64, look_x: f64, look_y: f64, blink: bool, cracked: bool, white_flash: bool) {
    if lv == 0 {
        rect(-BW / 2, -BH / 2, BW, BH, brick_colour(row));
        return;
    }
    let hw = BW * 0.5;
    let hh = BH * 0.5;
    if white_flash {
        round_rect(-hw, -hh, BW, BH, 1.1, WHITE);
        return;
    }
    // Deep beveled shadow edge + vibrant neon glossy pill face
    round_rect(-hw, -hh, BW, BH, 1.1, brick_dark(row));
    round_rect(-hw + 0.4, -hh + 0.35, BW - 0.8, BH - 1.1, 0.9, brick_colour(row));
    // Radiant top neon gloss bar
    round_rect(-hw + 1.0, -hh + 0.55, BW - 2.0, 1.25, 0.5, brick_top(row));

    // Cute expressive Jonasson-Purho Breakout eyes looking toward the incoming ball!
    if lv >= 2 {
        let ex0 = -2.2;
        let ex1 = 2.2;
        let ey = 0.25;
        if cracked {
            // Shocked X-eyes + glowing neon crack line on tumbling broken brick!
            line_w(ex0 - 0.9, ey - 0.8, ex0 + 0.9, ey + 0.8, "#140c24", 0.6);
            line_w(ex0 - 0.9, ey + 0.8, ex0 + 0.9, ey - 0.8, "#140c24", 0.6);
            line_w(ex1 - 0.9, ey - 0.8, ex1 + 0.9, ey + 0.8, "#140c24", 0.6);
            line_w(ex1 - 0.9, ey + 0.8, ex1 + 0.9, ey - 0.8, "#140c24", 0.6);
            line_w(-1.5, -hh + 0.3, 0.4, 0.0, "#fff8d6", 0.55);
            line_w(0.4, 0.0, 2.2, hh - 0.4, "#fff8d6", 0.55);
        } else if blink {
            line_w(ex0 - 1.0, ey, ex0 + 1.0, ey, "#140c24", 0.6);
            line_w(ex1 - 1.0, ey, ex1 + 1.0, ey, "#140c24", 0.6);
        } else {
            ell(ex0, ey, 1.15, 1.15, WHITE);
            ell(ex1, ey, 1.15, 1.15, WHITE);
            ell(ex0 + look_x * 0.45, ey + look_y * 0.4, 0.58, 0.58, "#100a24");
            ell(ex1 + look_x * 0.45, ey + look_y * 0.4, 0.58, 0.58, "#100a24");
        }
    }
}

fn draw_world() {
    let t = sim_time();

    // ---- Arcade board background ----
    if lv >= 7 {
        // Rich deep-indigo starlit neon arcade board
        grad_rect(0, 0, 160, 100, "#0b0a22", "#1a1340");
        // Subtle neon perspective arcade grid
        for gx in 9 {
            let x = gx * 20.0;
            line_w(x, 0.0, x, 100.0, "rgba(110,140,255,0.08)", 0.45);
        }
        for gy in 6 {
            let y = gy * 20.0;
            line_w(0.0, y, 160.0, y, "rgba(110,140,255,0.08)", 0.45);
        }
        // Twinkling arcade stars
        for s in 34 {
            let sx = ((s * 613 + 19) % 154) + 3.0;
            let sy = ((s * 277 + 13) % 92) + 4.0;
            let tw = 0.35 + 0.5 * sin(t * (2.2 + (s % 4) * 0.6) + s * 1.9);
            opacity(tw);
            ell(sx, sy, 0.35 + (s % 2) * 0.16, 0.35 + (s % 2) * 0.16, if s % 4 == 0 { "#ff9ce0" } else { "#a8e6ff" });
        }
        opacity(1.0);

        // Radiant impact pulse wash & dual shockwave rings from (w.hx, w.hy)!
        if w.pulse > 0.01 {
            additive(true);
            opacity(min(1.0, w.pulse * 0.34 * mult));
            radial_glow(w.hx, w.hy, 58.0 * (1.2 - 0.3 * w.pulse), "#7c4dff", "#22105200");
            opacity(w.pulse * 0.72);
            ring_w(w.hx, w.hy, (1.0 - w.pulse) * 68.0 + 3.0, "#c8b3ff", 1.25);
            opacity(w.pulse * 0.42);
            ring_w(w.hx, w.hy, (1.0 - w.pulse) * 44.0 + 2.0, "#75f0ff", 0.8);
            additive(false);
            opacity(1.0);
        }

        // Glowing neon-tube walls that wobble when hit & breathe gently!
        let amp = (0.25 + w.wob * 2.0) * (if mult > 1.0 { 2.0 } else { 1.0 });
        additive(true);
        for k in 25 {
            let y = k * 4.0;
            let wave = sin(y * 0.12 + t * 4.0) * amp;
            rect(wave - 1.0, y, 3.2, 4.1, "rgba(76,204,255,0.48)");
            rect(wave - 0.2, y, 1.4, 4.1, "#bdf4ff");
            rect(157.8 - wave, y, 3.2, 4.1, "rgba(76,204,255,0.48)");
            rect(158.8 - wave, y, 1.4, 4.1, "#bdf4ff");
        }
        for k in 40 {
            let x = k * 4.0;
            let wave = sin(x * 0.12 + t * 4.0) * amp;
            rect(x, wave - 1.0, 4.1, 3.0, "rgba(76,204,255,0.48)");
            rect(x, wave - 0.2, 4.1, 1.3, "#bdf4ff");
        }
        additive(false);
    } else if lv >= 1 {
        grad_rect(0, 0, 160, 100, "#0b0c18", "#121426");
    } else {
        rect(0, 0, 160, 100, "#0a0a0a");
    }

    // Layer 4: punchy camera screen shake
    save();
    if lv >= 4 && w.trauma > 0 {
        let a = w.trauma * 5.0 * mult;
        translate(floor(sin(t * 137) * a + 0.5), floor(cos(t * 113) * a + 0.5));
    }

    // ---- Glowing neon bricks ----
    for i in 40 {
        if w.bricks[i].alive {
            let col = i % COLS;
            let row = i / COLS;
            let bx = BX + col * PITCH_X;
            var by = BY + row * PITCH_Y;
            if lv >= 7 { by += sin(t * 3.0 + col * 0.7) * 0.7; }
            let grow = if lv >= 1 { min(1.0, max(0.0, (t - w.bricks[i].born) / 0.2)) } else { 1.0 };
            if grow > 0 {
                let cx = bx + BW * 0.5;
                let cy = by + BH * 0.5;
                let dx = w.x - cx;
                let dy = w.y - cy;
                let dist = max(hypot(dx, dy), 0.1);
                // Blink nervously when the ball swoops close!
                let blink = dist < 14.0 || ((floor(t * 1.4 + i * 0.37) as i64) % 13 == 0 && (t * 1.4 + i * 0.37) % 1.0 < 0.12);
                // Soft ambient neon bloom under bricks at high juice
                if lv >= 6 {
                    additive(true);
                    opacity(0.2);
                    radial_glow(cx, cy, 7.2, brick_colour(row), "rgba(0,0,0,0.0)");
                    additive(false);
                    opacity(1.0);
                }
                save();
                translate(cx, cy);
                scale(grow, grow);
                draw_neon_brick(row, dx / dist, dy / dist, blink, false, false);
                restore();
            }
        }
    }

    // Layer 1: tumbling broken neon bricks with cracked shocked faces; Layer 6 flashes white!
    for i in 24 {
        let c = w.chunks[i];
        if c.age < 1.0 {
            save();
            translate(c.x, c.y);
            rotate(c.rot);
            let s = 1.0 - c.age * 0.45;
            scale(s, s);
            opacity(1.0 - c.age * c.age);
            draw_neon_brick(c.row, 0.0, 0.0, false, true, lv >= 6 && c.age < 0.07);
            restore();
        }
    }
    opacity(1.0);

    // Layer 3: sparkling neon confetti & shard particles!
    for i in 160 {
        let s = w.sparks[i];
        if s.age < s.life {
            let fade = min(1.0, 2.0 * (1.0 - s.age / s.life));
            let col = if s.row == 4 { WHITE } else { brick_colour(s.row) };
            let size = (if mult > 1.0 { 3.0 } else { 2.0 }) * (0.4 + 0.6 * fade);
            additive(true);
            opacity(fade);
            if i % 3 == 0 {
                cross(s.x, s.y, col, size * 0.9);
            } else {
                save();
                translate(s.x, s.y);
                rotate(s.age * 11.0 + i);
                rect(-size * 0.6, -size * 0.4, size * 1.2, size * 0.8, col);
                restore();
            }
            additive(false);
        }
    }
    opacity(1.0);

    // Layer 6: glowing neon comet ball trail!
    if lv >= 6 {
        let n = if mult > 1.0 { 12 } else { 8 };
        additive(true);
        for i in n {
            let f = 1.0 - (i + 1) / (n + 1.0);
            let tx = w.trail_x[i];
            let ty = w.trail_y[i];
            opacity(0.32 * f);
            radial_glow(tx, ty, R * (1.9 * f + 0.5), "#5ce6ff", "rgba(70,120,255,0.0)");
            opacity(0.62 * f);
            ell(tx, ty, R * f * 0.95, R * f * 0.95, if i < 3 { "#e0faff" } else { "#5ce6ff" });
        }
        additive(false);
        opacity(1.0);
    }

    // ---- Gleaming metallic paddle with thruster sheen ----
    let lean = if lv >= 1 { (w.px - w.shown) * 0.012 } else { 0.0 };
    let sx = if lv >= 2 { 1.0 + 0.3 * w.psq } else { 1.0 };
    let sy = if lv >= 2 { 1.0 - 0.45 * w.psq } else { 1.0 };
    let dip = if lv >= 2 { 1.6 * w.psq } else { 0.0 };
    if lv >= 1 {
        save();
        translate(w.shown, PY + PH / 2 + dip);
        rotate(lean);
        scale(sx, sy);
        // Subtle cyan thruster underglow beneath the paddle
        if lv >= 6 {
            additive(true);
            radial_glow(0.0, 2.2, 12.5, "rgba(72,226,255,0.45)", "rgba(40,110,255,0.0)");
            additive(false);
        }
        // Gleaming brushed-chrome metallic paddle hull + cyan neon bumper caps
        round_rect(-PW / 2, -PH / 2, PW, PH, 1.9, "#324066");
        round_rect(-PW / 2 + 0.5, -PH / 2 + 0.4, PW - 1.0, PH - 0.8, 1.5, "#cfd9f2");
        round_rect(-PW / 2 + 1.8, -PH / 2 + 0.55, PW - 3.6, 1.35, 0.7, WHITE);
        // Glowing cyan end bumpers
        round_rect(-PW / 2 + 0.4, -PH / 2 + 0.4, 3.6, PH - 0.8, 1.4, "#38e8ff");
        round_rect(PW / 2 - 4.0, -PH / 2 + 0.4, 3.6, PH - 0.8, 1.4, "#38e8ff");
        restore();
    } else {
        rect(floor(w.px - PW / 2), PY, PW, PH, WHITE);
    }

    // ---- Radiant comet ball ----
    if lv >= 2 {
        save();
        translate(w.x, w.y);
        rotate(atan2(w.vy, w.vx));
        let along = 1.3 - 0.75 * w.sq;
        let across = 0.85 + 0.55 * w.sq;
        if lv >= 6 {
            additive(true);
            radial_glow(0.0, 0.0, R * 2.6, if w.bflash > 0.2 { brick_colour(w.bcol) } else { "#7eefff" }, "rgba(0,0,0,0.0)");
            additive(false);
        }
        ell(0, 0, R * along, R * across, WHITE);
        if lv >= 6 && w.bflash > 0 {
            opacity(w.bflash);
            ell(0, 0, R * along, R * across, brick_colour(w.bcol));
            opacity(1.0);
        }
        ell(-0.5, -0.5, R * 0.42, R * 0.38, WHITE);
        restore();
    } else {
        rect(floor(w.x - R), floor(w.y - R), 2 * R, 2 * R, WHITE);
    }
    restore();

    // Layer 6: crisp screen impact punch flash
    if lv >= 6 && w.flash > 0 {
        opacity(w.flash * 0.75);
        rect(0, 0, 160, 100, WHITE);
        opacity(1.0);
    }
}

// Crisp toggleable juice indicator meter pill!
fn draw_meter() {
    round_rect(82.0, 2.0, 75.0, 8.6, 2.2, "rgba(10,10,26,0.86)");
    line_w(84.5, 2.4, 154.5, 2.4, if mult > 1.0 { "#ff5978" } else { "rgba(140,220,255,0.5)" }, 0.55);
    label(if mult > 1.0 { "MAX!" } else { "JUICE" }, 85.0, 4.4, if mult > 1.0 { "#ff708c" } else { "#c4d0f2" }, 3.4);
    for i in 7 {
        let lit = i < lv;
        let c = if i == 0 { "#ff4d94" } else if i == 1 { "#ff9436" } else if i == 2 { "#ffe042" } else if i == 3 { "#36e8a0" } else if i == 4 { MINT } else if i == 5 { "#4ce6ff" } else { "#b9a7ff" };
        let px = 107.0 + i * 6.8;
        round_rect(px, 4.1, 5.2, 4.4, 0.9, if lit { c } else { "#22253d" });
        if i == lv - 1 {
            box(px - 0.6, 3.5, 6.4, 5.6, WHITE);
        }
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
