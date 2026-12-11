namespace dodge_roll_lesson;
import stage;
import kit;
import std;
import math;

// A dodge roll is three stretches of time: start-up, then invulnerable frames, then recovery.
// An attack hurts only if it is active at a moment the roll is not invulnerable.
// The lane under the floor shows both timelines on the same scale.

let RUN = 48.0;
let GRAVITY = 420.0;
let LOOP = 3.6;
let ENEMY_X = 120.0;
let HOME = 78.0;         // where the knight waits
let STARTUP = 0.10;      // seconds before the invulnerable part begins
let ROLL_SPEED = 80.0;

// The greatsword swing repeats on a rhythm: wind up, one short active moment, recover, wait.
let FIRST = 0.4;
let CYCLE = 1.8;
let WINDUP = 0.55;
let ACTIVE = 0.12;
let RECOVER = 0.5;

let LEVEL = [Solid { 0, 78, 160, 22 }, Solid { -10, 0, 10, 100 }, Solid { 160, 0, 10, 100 }];

struct World {
    hero: Body = Body { x: 78, y: 78, w: 10, h: 22 },
    hp: i64 = 3,
    roll: f64 = -1,      // seconds since the roll began, or -1
    stun: f64 = 0,
    hurt: f64 = 9,
    landed: bool = false,   // this swing has already hurt us
    t: f64 = 0,
}
var w = World {};

// Where the enemy is in its rhythm, in seconds since the swing began, or -1 while it waits.
fn swing_clock(t: f64) -> f64 {
    if t < FIRST { return -1.0; }
    let p = (t - FIRST) % CYCLE;
    if p < WINDUP + ACTIVE + RECOVER { return p; }
    return -1.0;
}

// The knight rolls in the middle of the first swing's active moment, and far too early on the second.
fn replay(iframes: f64) -> Input {
    let strike = FIRST + WINDUP + ACTIVE / 2;
    let first = strike - STARTUP - iframes / 2;
    let second = strike + CYCLE - 0.62;
    let t = w.t;
    if (t >= first && t < first + 0.04) || (t >= second && t < second + 0.04) {
        return Input { action: true };
    }
    if w.hero.x > HOME + 3 { return Input { x: -1 }; }
    return Input { x: 0.0 };
}

fn step(ctrl: Pad, iframes: f64, recovery: f64) {
    var h .= w.hero;
    w.t += STEP;
    w.hurt += STEP;
    w.stun = max(0.0, w.stun - STEP);
    let total = STARTUP + iframes + recovery;

    if w.roll >= 0 {
        w.roll += STEP;
        // The roll carries the knight toward the enemy, and ends where recovery begins.
        h.vx = if w.roll < STARTUP + iframes { ROLL_SPEED } else { 0.0 };
        if w.roll >= total { w.roll = -1; }
    } else if w.stun <= 0 {
        if ctrl.action_pressed && h.ground {
            w.roll = 0;
        } else {
            h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
        }
    }
    h.vy += GRAVITY * STEP;
    move_body(h, LEVEL[..], STEP);

    // The swing's hitbox is live only for a moment. It hurts once, unless the roll is invulnerable.
    let s = swing_clock(w.t);
    let active = s >= WINDUP && s < WINDUP + ACTIVE;
    if s < WINDUP { w.landed = false; }
    let invulnerable = w.roll >= STARTUP && w.roll < STARTUP + iframes;
    if active && !w.landed && !invulnerable && h.x + 5 > ENEMY_X - 44 && h.x - 5 < ENEMY_X - 4 {
        w.landed = true;
        w.hp = if w.hp > 1 { w.hp - 1 } else { 3 };
        w.hurt = 0;
        w.roll = -1;
        w.stun = 0.3;
        h.vx = -110;
        h.vy = -80;
    }
}

// The greatsword's angle from the boss's hand: raised for the wind-up, swept through for the strike.
fn club_angle(s: f64) -> f64 {
    if s < 0 { return 2.2; }
    if s < WINDUP { return mix_value(2.2, 4.9, ease_in_out(s / WINDUP)); }
    if s < WINDUP + ACTIVE { return mix_value(4.9, 2.6, (s - WINDUP) / ACTIVE); }
    let r = (s - WINDUP - ACTIVE) / RECOVER;
    return mix_value(2.6, 2.2, ease_in_out(r));
}

fn draw_embers(time: f64) {
    additive(true);
    for i in 18 {
        let phase = (time * (0.22 + (i % 4) * 0.06) + i * 0.173) % 1.0;
        let ex = ((i * 29.0 + sin(time * 1.4 + i) * 6.0) % 160.0 + 160.0) % 160.0;
        let ey = 79.0 - phase * 74.0;
        let alpha = sin(phase * PI) * 0.85;
        let r = 0.65 + (i % 3) * 0.3;
        opacity(alpha * 0.55);
        ell(ex, ey, r * 2.4, r * 2.4, "#ff5c1a");
        opacity(alpha);
        ell(ex, ey, r, r, "#ffd275");
    }
    additive(false);
    opacity(1.0);
}

fn draw_boss(s: f64) {
    let windup = s >= 0 && s < WINDUP;
    let active = s >= WINDUP && s < WINDUP + ACTIVE;
    let lean = if windup { 3.2 * ease_in_out(s / WINDUP) } else if active { -2.2 } else { 0.0 };

    // Ground contact shadow under the towering cathedral boss.
    opacity(0.62);
    ell(ENEMY_X + lean * 0.5, 78.8, 19.0, 3.2, "#05060a");
    opacity(1.0);

    // Towering Souls boss sprite (natural aspect 1.0756).
    let bh = 52.0;
    let bw = bh * 1.0756;
    draw_frame("sprites/souls-boss.webp", 0.0, 0.0, 1.0, 1.0, ENEMY_X + lean - bw * 0.5, 79.5 - bh, bw, bh, false, if windup { 0.05 * s / WINDUP } else { 0.0 });

    // Subtle fiery red eye telegraph glint during wind-up.
    if windup {
        let u = s / WINDUP;
        additive(true);
        opacity(0.35 + 0.55 * u);
        radial_glow(ENEMY_X + lean - 1.0, 39.2, 6.5 * u + 2.0, "#ff4838", "#00000000");
        additive(false);
        opacity(1.0);
    }

    // Sweeping greatsword arc trail during active strike and early recovery.
    let a = club_angle(s);
    let hx = ENEMY_X + lean - 8.0;
    let hy = 57.0;

    if active {
        let u = (s - WINDUP) / ACTIVE;
        additive(true);
        opacity(0.55);
        arc_stroke(hx, hy, 29.0, a, 4.9, "#ff4a36", 8.5);
        opacity(0.85);
        arc_stroke(hx, hy, 31.5, a, min(4.9, a + 1.4), "#ffe9b8", 2.8);
        opacity(0.9);
        arc_stroke(hx, hy, 33.0, a, min(4.9, a + 0.9), "#ffffff", 1.2);
        additive(false);
        opacity(1.0);
    } else if s >= WINDUP + ACTIVE && s < WINDUP + ACTIVE + 0.14 {
        let fade = 1.0 - (s - WINDUP - ACTIVE) / 0.14;
        additive(true);
        opacity(0.38 * fade);
        arc_stroke(hx, hy, 30.0, 2.6, 4.5, "#ff6b3d", 5.5 * fade);
        additive(false);
        opacity(1.0);
    }

    // Gleaming Dark Souls greatsword anchored at boss gauntlet.
    save();
    translate(hx, hy);
    rotate(a);
    // Pommel & leather grip.
    rect(-6.5, -1.2, 7.0, 2.4, "#2c2420");
    ell(-7.0, 0.0, 1.9, 1.9, "#9e8548");
    // Ornate iron crossguard.
    quad(-0.5, -5.8, 2.6, -4.4, 2.6, 4.4, -0.5, 5.8, "#3e424f");
    line_w(0.8, -5.0, 0.8, 5.0, "#b89b58", 0.9);
    // Heavy broad greatsword blade with razor highlight & central fuller.
    quad(2.4, -2.8, 33.5, -2.0, 39.0, 0.0, 2.4, 0.0, "#dce6f5");
    quad(2.4, 0.0, 39.0, 0.0, 33.5, 2.0, 2.4, 2.8, "#7b8699");
    line_w(4.0, 0.0, 27.0, 0.0, "#2f3542", 0.9);
    // Wind-up glint along blade tip.
    if windup {
        let u = s / WINDUP;
        additive(true);
        opacity(0.4 + 0.5 * u);
        radial_glow(35.0, 0.0, 7.0 * u, "#ffbb55", "#00000000");
        additive(false);
        opacity(1.0);
    }
    restore();
    // Gauntlet grip over hilt.
    ell(hx, hy, 2.9, 2.9, "#484759");
    ring_w(hx, hy, 2.9, "#11121a", 0.7);
}

fn draw_knight(iframes: f64, recovery: f64) {
    let h = w.hero;
    let invulnerable = w.roll >= STARTUP && w.roll < STARTUP + iframes;
    let rolling = w.roll >= 0;
    let kh = 28.0;
    let kw = kh * 0.9583;

    // Ground contact shadow.
    opacity(0.55);
    ell(h.x, 78.6, if rolling { 9.0 } else { 7.5 }, 1.8, "#05060a");
    opacity(1.0);

    // Dust puffs kicked up behind the knight during a dodge roll.
    if rolling && w.roll < STARTUP + iframes + 0.08 {
        for i in 4 {
            let d = (i as f64 + 1.0) * 4.2;
            let fade = clamp(1.0 - (i as f64) * 0.22, 0.15, 0.75);
            opacity(fade * 0.45);
            ell(h.x - d, 77.2 - (i % 2) * 1.3, 2.8 + i * 0.5, 1.4 + i * 0.25, "#9ba2b0");
        }
        opacity(1.0);
    }

    // Compute smooth forward somersault pose while rolling.
    var angle = 0.0;
    var y_off = 0.0;
    if rolling {
        let move_t = STARTUP + iframes;
        if w.roll < move_t {
            let u = clamp(w.roll / max(0.05, move_t), 0.0, 1.0);
            angle = u * 2.0 * PI;
            y_off = 3.2 * sin(u * PI);
        } else {
            // Recovery crouch after completing the somersault.
            let ru = clamp((w.roll - move_t) / max(0.05, recovery), 0.0, 1.0);
            angle = 0.22 * (1.0 - ru);
            y_off = 2.0 * (1.0 - ru);
        }
    } else if w.hurt < 0.28 {
        angle = -0.32 * (1.0 - w.hurt / 0.28);
    } else if abs(h.vx) > 4.0 && h.ground {
        y_off = -abs(sin(w.t * abs(h.vx) * 0.2)) * 1.1;
    }

    let kx = h.x - kw * 0.5;
    let ky = h.y - 24.8 + y_off;

    // Golden Dark Souls invulnerability shimmer + ghost afterimage during i-frames!
    if invulnerable {
        additive(true);
        opacity(0.65);
        radial_glow(h.x, h.y - 10.5, 17.5, "#ffd45e", "#ff9e2400");
        opacity(0.75);
        ring_w(h.x, h.y - 10.5, 11.0 + sin(w.t * 40.0) * 1.0, "#ffe48f", 1.1, 3.0, 2.0);
        additive(false);
        opacity(0.32);
        draw_frame("sprites/souls-knight.webp", 0.0, 0.0, 1.0, 1.0, kx - 5.5, ky, kw, kh, false, angle - 0.45);
        opacity(0.88);
    }

    draw_frame("sprites/souls-knight.webp", 0.0, 0.0, 1.0, 1.0, kx, ky, kw, kh, false, angle);
    opacity(1.0);

    // Crisp impact shockwave & crimson flash when hit.
    if w.hurt < 0.22 {
        let u = w.hurt / 0.22;
        additive(true);
        opacity((1.0 - u) * 0.85);
        radial_glow(h.x, h.y - 11.0, 10.0 + u * 12.0, "#ff4a52", "#00000000");
        ring_w(h.x, h.y - 11.0, 4.0 + 13.0 * u, "#ffd6d8", 1.2);
        additive(false);
        opacity(1.0);
    }
}

fn draw_souls_hud(iframes: f64, recovery: f64) {
    // Classic Dark Souls top-left crimson HP & emerald Stamina bars inside dark weathered bezel.
    opacity(0.82);
    round_rect(21.0, 4.0, 62.0, 13.5, 2.0, "#0a0b10");
    opacity(1.0);
    box(21.0, 4.0, 62.0, 13.5, "#6b5e46");

    // Crimson HP bar (3 segments matching w.hp = 1..3).
    let bx = 32.0;
    let bw = 48.0;
    rect(bx, 6.2, bw, 4.2, "#241014");
    let hp_w = bw * (w.hp as f64) / 3.0;
    grad_rect(bx, 6.2, hp_w, 4.2, "#c72432", "#7d121d");
    rect(bx, 6.2, hp_w, 1.1, "#f25a68");
    // Segment dividers so all 3 hits read clearly.
    line_w(bx + bw / 3.0, 6.2, bx + bw / 3.0, 10.4, "#0a0b10", 0.8);
    line_w(bx + bw * 2.0 / 3.0, 6.2, bx + bw * 2.0 / 3.0, 10.4, "#0a0b10", 0.8);
    box(bx, 6.2, bw, 4.2, "#8c7a5b");
    label("HP", 23.2, 6.4, "#e6cfa3", 3.6);

    // Emerald Stamina bar (dips cleanly during a roll and regenerates after recovery).
    let total = STARTUP + iframes + recovery;
    let stam = if w.roll >= 0 {
        clamp(1.0 - 0.55 * (1.0 - max(0.0, (w.roll - STARTUP) / max(0.1, total))), 0.35, 1.0)
    } else {
        1.0
    };
    rect(bx, 12.0, bw * 0.85, 3.2, "#0f2118");
    grad_rect(bx, 12.0, bw * 0.85 * stam, 3.2, "#38b86b", "#1e6e3e");
    rect(bx, 12.0, bw * 0.85 * stam, 0.9, "#7ff0a8");
    box(bx, 12.0, bw * 0.85, 3.2, "#6b5e46");
    label("ST", 23.2, 11.7, "#a3d9b8", 3.6);
}

// One bar of three coloured stretches, left to right, with a crisp white playhead at `at` seconds in.
fn lane(x0: f64, y: f64, scale: f64, a: f64, b: f64, c: f64, ca: const u8[:], cb: const u8[:], cc: const u8[:], at: f64) {
    rect(x0, y, a * scale, 3.2, ca);
    rect(x0 + a * scale, y, b * scale, 3.2, cb);
    rect(x0 + (a + b) * scale, y, c * scale, 3.2, cc);
    if at >= 0 {
        rect(x0 + at * scale - 0.6, y - 1.5, 1.3, 6.2, WHITE);
    }
}

export "dodge-roll" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let iframes = number_control("iframes", 0.25);
    let recovery = number_control("recovery", 0.22);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(iframes)), iframes, recovery);
    }

    // Gothic stone cathedral boss arena.
    rect(0.0, 0.0, 160.0, 100.0, "#0b0d14");
    draw_image("bg/souls-arena.webp", 0.0, 0.0, 160.0, 100.0);

    // Subtle dark vignette at the bottom & cathedral flagstone arena ledge.
    opacity(0.28);
    grad_rect(0.0, 0.0, 160.0, 100.0, "#07090f", "#0b0d1400");
    opacity(1.0);
    draw_embers(time);

    // Weathered cathedral flagstone floor slab at y = 78.
    grad_rect(0.0, 78.0, 160.0, 5.5, "#323842", "#1a1e26");
    line_w(0.0, 78.2, 160.0, 78.2, "#6c7585", 0.9);
    for i in 10 {
        line_w(i * 17.0 + 4.0, 78.2, i * 17.0 + 2.0, 83.0, "#12151c", 0.7);
    }

    let s = swing_clock(w.t);
    draw_boss(s);

    // The active greatsword strike hitbox flashed while live.
    if s >= WINDUP && s < WINDUP + ACTIVE {
        opacity(0.28);
        round_rect(ENEMY_X - 44.0, 56.0, 40.0, 22.0, 2.0, "#ff3b47");
        opacity(0.75);
        line_w(ENEMY_X - 44.0, 77.6, ENEMY_X - 4.0, 77.6, "#ff5c66", 1.2);
        opacity(1.0);
    }

    draw_knight(iframes, recovery);
    draw_souls_hud(iframes, recovery);

    // Dual frame-data timelines on one scale (60 px/sec), framed in obsidian & tarnished bronze.
    opacity(0.88);
    rect(0.0, 83.0, 160.0, 17.0, "#08090f");
    opacity(1.0);
    line_w(0.0, 83.0, 160.0, 83.0, "#6b5e46", 0.8);

    let scale = 60.0;
    let x0 = 26.0;
    label("SWING", 4.0, 85.4, "#c8baa0", 3.4);
    lane(x0, 85.8, scale, WINDUP, ACTIVE, RECOVER, "#b87a24", "#e83b4a", "#433a54", s);
    label("ROLL", 4.0, 92.2, "#c8baa0", 3.4);
    lane(x0, 92.6, scale, STARTUP, iframes, recovery, "#5268c7", "#f5c84c", "#433a54", w.roll);

    // Crisp compact legend on the right of the timeline tray.
    rect(112.0, 86.2, 3.0, 2.6, "#e83b4a");
    label("HIT", 116.5, 85.6, "#f09ca3", 3.2);
    rect(112.0, 93.0, 3.0, 2.6, "#f5c84c");
    label("I-FRAMES", 116.5, 92.4, "#ffe28a", 3.2);

    signal_jump(clock.prev.action);
}
