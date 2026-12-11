namespace air_juggle_lesson;
import stage;
import kit;
import std;
import math;

// A launcher throws the enemy up. Every later hit resets its fall with a small upward pop, so
// it hangs in the air while the knight keeps hitting it. Each hit also makes gravity a bit
// stronger, so the pops get lower and the combo runs out on its own.

let RUN = 60.0;
let JUMP = 150.0;
let GRAVITY = 420.0;
let LAUNCH = 135.0;      // upward speed of the launcher
let POP = 75.0;          // upward speed of each hit after it
let G0 = 260.0;          // the enemy's gravity before any hit
let FLOOR = 78.0;
let LOOP = 9.0;

let LEVEL = [Solid { 0, 78, 160, 22 }, Solid { -10, 0, 10, 100 }, Solid { 160, 0, 10, 100 }];

// One dot on the enemy's path, so you can see each arc get lower.
struct Dot { x: f64 = 0, y: f64 = 0, hit: i64 = 0 }

struct Enemy {
    x: f64 = 92, y: f64 = 78, vx: f64 = 0, vy: f64 = 0,
    down: f64 = 0,         // seconds left lying on the floor
    flash: f64 = 9,        // seconds since the last hit
}

struct World {
    hero: Body = Body { x: 66, y: 78, w: 10, h: 22 },
    foe: Enemy = Enemy {},
    hits: i64 = 0,         // hits in this combo
    cd: f64 = 0,           // the hunter's attack cooldown
    swing: f64 = 9,        // seconds since the last swing started
    gap: f64 = 0,          // time to the next path dot
    dots: Dot[160] = [Dot {}; 160],
    count: i64 = 0,
    spark_x: f64 = 0, spark_y: f64 = 0,
    t: f64 = 0,
}
var w = World {};

// Gravity for the enemy right now: a little stronger after every hit.
fn gravity(scaling: f64) -> f64 { return G0 * (1 + scaling * w.hits); }

fn reach(h: Body, e: Enemy) -> bool {
    let near = if h.facing > 0 { e.x > h.x - 2 && e.x < h.x + 34 } else { e.x < h.x + 2 && e.x > h.x - 34 };
    return near && e.y > h.y - 28 && e.y - 22 < h.y + 6;
}

// The hunter chases the demon, launches it from the floor, jumps after it and keeps juggling it.
fn replay() -> Input {
    let h = w.hero;
    let e = w.foe;
    var x = 0.0;
    let target = e.x - 24;
    if h.x < target - 2 { x = 1; } else if h.x > target + 2 { x = -1; }
    let flying = e.y < 70 && w.hits > 0;
    let jump = flying && h.ground;
    let grounded = e.y >= 78 && e.down <= 0 && h.ground;
    let action = w.cd <= 0 && ((grounded && reach(h, e)) || (!h.ground && flying && reach(h, e)));
    return Input { x: x, jump: jump, action: action };
}

fn drop_dot() {
    w.dots[w.count % 160] = Dot { w.foe.x, w.foe.y - 11, w.hits };
    w.count += 1;
}

fn step(ctrl: Pad, pop: bool, scaling: f64) {
    var h .= w.hero;
    var e .= w.foe;
    w.t += STEP;
    w.swing += STEP;
    w.cd = max(0.0, w.cd - STEP);
    e.flash += STEP;

    h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
    if ctrl.jump_pressed && h.ground { h.vy = -JUMP; }
    h.vy += GRAVITY * STEP;
    move_body(h, LEVEL[..], STEP);
    if ctrl.x == 0 && e.x < h.x && h.x - e.x < 40 && !h.ground { h.facing = -1; }

    if ctrl.action_pressed && w.cd <= 0 {
        w.cd = 0.2;
        w.swing = 0;
        let airborne = e.y < FLOOR;
        if reach(h, e) && (airborne || e.down <= 0) {
            if !airborne {
                // The launcher: throw it up and start a new combo.
                e.vy = -LAUNCH;
                w.hits = 1;
                w.count = 0;
            } else {
                w.hits += 1;
                // The pop: a hit in the air replaces its fall with a small upward speed.
                if pop { e.vy = -POP; }
            }
            e.vx = 14 * h.facing;
            e.flash = 0;
            w.spark_x = e.x - 5 * h.facing;
            w.spark_y = e.y - 12;
            // The hunter hangs in the air a moment too, to keep up.
            if !h.ground { h.vy = min(h.vy, -30.0); }
        }
    }

    // The enemy: falls with the combo's gravity, lies down when it lands, then gets up.
    if e.y < FLOOR || e.vy < 0 {
        e.vy += gravity(scaling) * STEP;
        e.y += e.vy * STEP;
        e.x += e.vx * STEP;
        e.vx = approach(e.vx, 0.0, 70 * STEP);
        w.gap -= STEP;
        if w.gap <= 0 { drop_dot(); w.gap = 0.03; }
        if e.y >= FLOOR {
            e.y = FLOOR;
            e.vy = 0;
            e.vx = 0;
            e.down = 0.9;
        }
    } else if e.down > 0 {
        e.down -= STEP;
        if e.down <= 0 { w.hits = 0; }
    } else {
        e.x += clamp(92 - e.x, -1.0, 1.0) * 20 * STEP;
    }
    e.x = clamp(e.x, 20.0, 148.0);
}

// Glowing horned gothic demon juggled aloft!
fn draw_demon(e: Enemy, time: f64) {
    let tilt = clamp(e.vy * 0.004, -0.45, 0.52);
    draw_frame("sprites/party.webp", 5, 0, 6, 1, e.x - 16, e.y - 32, 32, 32, true, tilt);
    if e.flash < 0.09 {
        additive(true);
        radial_glow(e.x, e.y - 11, 16, "#fff0d9", "#ff244000");
        additive(false);
    }
}

fn draw_hunter(h: Body, swing: f64, time: f64) {
    let leap = !h.ground || swing < 0.2;
    let stride = if !leap && abs(h.vx) > 4 { abs(sin(time * 14)) * 2 } else { 0.0 };
    draw_frame("sprites/hunter.webp", if leap { 1 } else { 0 }, 0, 2, 1,
               h.x - 16, h.y - 32 - stride, 32, 32, h.facing < 0);
}

// Dramatic sweeping crimson & cyan DMC crescent blade slash!
fn slash(h: Body, age: f64, hits: i64) {
    guard age >= 0 && age < 0.14 else { return; }
    let f = h.facing;
    let sweep = age / 0.14;
    let up = hits % 2 == 1;
    let cx = h.x + 3.0 * f;
    let cy = h.y - 14.0;
    let fade = clamp(1.0 - max(0.0, sweep - 0.55) / 0.45, 0.0, 1.0);

    additive(true);
    for i in 7 {
        let u0 = i / 7.0;
        let u1 = (i + 1) / 7.0;
        let head = min(1.0, sweep * 1.65);
        let tail = max(0.0, sweep * 1.65 - 0.65);
        let t0 = mix_value(tail, head, u0);
        let t1 = mix_value(tail, head, u1);
        let a0 = if up { 1.25 - 2.55 * t0 } else { -1.35 + 2.55 * t0 };
        let a1 = if up { 1.25 - 2.55 * t1 } else { -1.35 + 2.55 * t1 };

        let outer_rx = 26.5;
        let outer_ry = 20.0;
        let mid_rx = 21.0;
        let mid_ry = 15.8;
        let inner_rx = 16.2;
        let inner_ry = 12.2;

        // Outer crimson Devil Trigger crescent flare
        opacity(fade * 0.78 * (0.35 + 0.65 * u1));
        quad(cx + cos(a0) * outer_rx * f, cy + sin(a0) * outer_ry,
             cx + cos(a1) * outer_rx * f, cy + sin(a1) * outer_ry,
             cx + cos(a1) * inner_rx * f, cy + sin(a1) * inner_ry,
             cx + cos(a0) * inner_rx * f, cy + sin(a0) * inner_ry,
             if u0 < 0.45 { "#ff244c" } else { "#ff5978" });

        // Electric cyan razor edge along the leading crescent arc
        opacity(fade * 0.92 * u1);
        quad(cx + cos(a0) * outer_rx * f, cy + sin(a0) * outer_ry,
             cx + cos(a1) * outer_rx * f, cy + sin(a1) * outer_ry,
             cx + cos(a1) * mid_rx * f, cy + sin(a1) * mid_ry,
             cx + cos(a0) * mid_rx * f, cy + sin(a0) * mid_ry,
             if u0 < 0.5 { "#4ce6ff" } else { WHITE });
    }
    additive(false);
    opacity(1.0);
}

// Bold glowing Devil May Cry Style Rank badge (D / C / B / A / S / SS / SSS) + gravity gauge!
fn draw_style_hud(hits: i64, flash: f64, scaling: f64) {
    let rank_txt = if hits >= 7 { "SSS" } else if hits == 6 { "SS" } else if hits == 5 { "S" } else if hits == 4 { "A" } else if hits == 3 { "B" } else if hits == 2 { "C" } else if hits == 1 { "D" } else { "-" };
    let rank_sub = if hits >= 7 { "SMOKIN' STYLE!" } else if hits == 6 { "SICK SKILLS!" } else if hits == 5 { "SAVAGE!" } else if hits == 4 { "APOCALYPTIC" } else if hits == 3 { "BADASS" } else if hits == 2 { "CRAZY" } else if hits == 1 { "DISMAL" } else { "LAUNCH FOE" };
    let rank_col = if hits >= 7 { "#ffe64d" } else if hits == 6 { "#ff47d1" } else if hits == 5 { "#ff3654" } else if hits == 4 { "#ff8836" } else if hits == 3 { "#ffd047" } else if hits == 2 { "#47e6a1" } else if hits == 1 { "#6fb5ff" } else { "#7e86a8" };

    // Sleek dark glass DMC Style panel in top-right corner
    round_rect(103.0, 2.5, 54.0, 29.5, 2.6, "rgba(10,8,20,0.86)");
    line_w(105.5, 2.9, 154.5, 2.9, rank_col, 0.75);

    // Popping glow behind Style Rank letter when a hit lands!
    let pop = if hits > 0 && flash < 0.16 { 1.0 + 0.32 * (1.0 - flash / 0.16) } else { 1.0 };
    if hits > 0 {
        additive(true);
        radial_glow(117.5, 11.5, 10.5 * pop, rank_col, "rgba(0,0,0,0.0)");
        additive(false);
    }

    // Crisp outlined glowing DMC Style Rank letters
    let rsize = (if hits >= 7 { 8.4 } else if hits == 6 { 9.6 } else { 11.2 }) * pop;
    let rx = 117.5;
    let ry = 10.8 - rsize * 0.45;
    label(rank_txt, rx + 0.6, ry + 0.6, "#080610", rsize, 1.0);
    label(rank_txt, rx, ry, rank_col, rsize, 1.0);

    // Subtitle & numeric hit readout
    label(rank_sub, 154.5, 5.2, rank_col, 3.0, 2.0);
    label("HITS", 131.5, 10.5, "#9ea6c8", 3.3);
    label_number(hits as f64, 0, 154.5, 9.8, WHITE, 4.8, 2.0);

    // Hit pips row
    for i in 10 {
        let lit = i < hits;
        round_rect(106.5 + i * 4.8, 19.2, 3.8, 3.8, 0.7, if lit { rank_col } else { "#1f233a" });
    }

    // Gravity growth bar under the hit counter
    let gmax = G0 * 5.0;
    let gfrac = min(1.0, gravity(scaling) / gmax);
    label("GRAVITY", 106.5, 25.0, "#9ea6c8", 2.9);
    round_rect(128.5, 25.5, 25.5, 3.2, 0.9, "#1c2036");
    grad_rect(128.5, 25.7, 25.5 * gfrac, 2.8,
              if gravity(scaling) > G0 * 3.0 { "#ff4d7a" } else { "#5ce8b8" },
              if gravity(scaling) > G0 * 3.0 { "#ff9447" } else { "#42c2ff" }, true);
}

export "air-juggle" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let pop = toggle("pop");
    let scaling = number_control("scaling", 0.25);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()), pop, scaling);
    }

    // ---- Gothic Cathedral Arena backdrop ----
    draw_image("bg/souls-arena.webp", 0, 0, 160, 100);
    // Subtle dark vignette for razor-sharp foreground readability
    grad_rect(0, 0, 160, 26, "rgba(6,8,18,0.45)", "rgba(6,8,18,0.0)");
    grad_rect(0, 77, 160, 23, "rgba(10,12,24,0.35)", "rgba(6,7,14,0.72)");
    // Crisp cathedral stone floor rim at y = 78
    line_w(0, 78.2, 160, 78.2, "rgba(175,205,235,0.32)", 0.85);

    // Floating gothic cathedral ember motes rising in the light shafts
    additive(true);
    for m in 10 {
        let mx = ((m * 37 + 14) % 150) + sin(time * 1.4 + m * 2.1) * 4.0;
        let my = 80.0 - ((time * (6.0 + (m % 3) * 2.5) + m * 11.0) % 78.0);
        opacity(0.45);
        ell(mx, my, 0.65, 0.65, if m % 2 == 0 { "#ff9647" } else { "#ffd278" });
    }
    additive(false);
    opacity(1.0);

    let h = w.hero;
    let e = w.foe;

    // The enemy's trajectory arc dots, coloured by combo hit count!
    for k in 160 {
        if k < w.count {
            let d = w.dots[k];
            let u = d.hit / 10.0;
            let col = if u < 0.35 { "#52f0c0" } else if u < 0.7 { "#ffd447" } else { "#ff4d88" };
            ell(d.x, d.y, 1.05, 1.05, col);
        }
    }

    // Ground shadows shrink smoothly as the demon is juggled higher
    let lift = clamp((FLOOR - e.y) / 60.0, 0.0, 1.0);
    opacity(0.55 * (1.0 - 0.6 * lift));
    ell(e.x, 78.8, 9.5 - 4.0 * lift, 2.2 - lift, "#04050a");
    opacity(0.52);
    ell(h.x, 78.8, 8.2, 1.9, "#04050a");
    opacity(1.0);

    draw_demon(e, w.t);
    draw_hunter(h, w.swing, w.t);
    slash(h, w.swing, w.hits);

    // Dramatic DMC hit-spark starburst & shockwave at point of blade impact!
    let sage = e.flash;
    if sage < 0.22 {
        let su = sage / 0.22;
        additive(true);
        opacity(0.9 * (1.0 - su));
        radial_glow(w.spark_x, w.spark_y, 11.5 + 4.0 * su, "rgba(255,242,190,0.95)", "rgba(255,54,100,0.0)");
        ring_w(w.spark_x, w.spark_y, 2.5 + 11.5 * su, "#7eeaff", 1.0);
        for k in 6 {
            let ang = k * 1.0472 + (w.hits as f64) * 0.7;
            let len = (5.0 + (k % 2) * 3.5) * (1.15 - 0.4 * su);
            line_w(w.spark_x + cos(ang) * 1.5, w.spark_y + sin(ang) * 1.5,
                   w.spark_x + cos(ang) * (1.5 + len), w.spark_y + sin(ang) * (1.5 + len),
                   if k % 2 == 0 { WHITE } else { "#ff5978" }, 0.95);
        }
        cross(w.spark_x, w.spark_y, WHITE, 3.5 * (1.0 - su) + 1.5);
        additive(false);
        opacity(1.0);
    }

    draw_style_hud(w.hits, e.flash, scaling);
    signal_jump(clock.prev.jump);
}
