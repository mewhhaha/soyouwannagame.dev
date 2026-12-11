namespace invincibility_frames_lesson;
import stage;
import kit;
import std;
import math;

// After a hit the knight is pushed away and cannot be hurt again for a short while. The
// flicker only shows that window to the player; the rule is a timer that blocks damage.

let RUN = 52.0;
let JUMP = 140.0;
let GRAVITY = 420.0;
let LOOP = 6.0;
let HEARTS = 5;
let LEVEL = [Solid { 0.0, 78.0, 160.0, 22.0 }, Solid { -10.0, 0.0, 10.0, 100.0 }, Solid { 160.0, 0.0, 10.0, 100.0 }];

struct World {
    hero: Body = Body { x: 18.0, y: 78.0, w: 10.0, h: 22.0 },
    hp: i64 = 5,
    safe: f64 = 0.0,     // seconds of invulnerability left
    stun: f64 = 0.0,     // seconds the stick is ignored after a hit
    hurt: f64 = 9.0,     // seconds since the last hit, for the knockback spark
    hit_x: f64 = 0.0,    // impact coordinates for knockback sparks
    hit_y: f64 = 66.0,
    dead: f64 = 0.0,
    ex: f64 = 112.0,     // the patrolling hard-hat Mettaur bot
    edir: f64 = -1.0,
    t: f64 = 0.0,
}
var w = World {};

// Walk straight at the patrolling bot, hop once, walk back. Hits come from contact.
fn replay() -> Input {
    let t = w.t;
    if t < 0.3 { return Input { x: 0.0 }; }
    if t < 3.4 { return Input { x: 1.0 }; }
    if t < 4.6 { return Input { x: -1.0 }; }
    return Input { x: 1.0 };
}

fn step(ctrl: Pad, rule: bool, window: f64) {
    var h .= w.hero;
    w.t += STEP;
    w.hurt += STEP;
    w.safe = max(0.0, w.safe - STEP);
    w.stun = max(0.0, w.stun - STEP);

    // The hard-hatted Mettaur bot patrols the cavern floor.
    w.ex += w.edir * 40.0 * STEP;
    if w.ex < 64.0 { w.edir = 1.0; }
    if w.ex > 142.0 { w.edir = -1.0; }

    if w.hp <= 0 {
        w.dead += STEP;
        h.vx = 0.0;
        if w.dead > 1.4 { w = World {}; return; }
    } else if w.stun <= 0.0 {
        h.vx = approach(h.vx, ctrl.x * RUN, 900.0 * STEP);
        if ctrl.jump_pressed && h.ground { h.vy = -JUMP; }
    }
    h.vy += GRAVITY * STEP;
    move_body(h, LEVEL[..], STEP);

    // Contact damage. With the rule on, a hit starts the timer and nothing can hurt us until it ends.
    let touching = h.x + 5.0 > w.ex - 8.0 && h.x - 5.0 < w.ex + 8.0 && h.y > 66.0;
    if touching && w.hp > 0 && (w.safe <= 0.0 || !rule) {
        w.hp -= 1;
        w.hurt = 0.0;
        w.hit_x = (h.x + w.ex) * 0.5;
        w.hit_y = h.y - 10.0;
        w.stun = 0.22;
        if rule { w.safe = window; }
        let away = if h.x < w.ex { -1.0 } else { 1.0 };
        h.vx = away * 80.0;
        h.vy = -90.0;
    }
}

// ---- Sunlit Cavern Lighting & Atmospheric Shafts ----

fn draw_sunlit_cavern(t: f64) {
    draw_image("bg/skyport.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.2)");
    // Light subtle depth vignette at the top edge while keeping the cavern bright & sunlit!
    grad_rect(0.0, 0.0, 160.0, 26.0, "rgba(8,14,28,0.42)", "rgba(8,14,28,0.0)");

    // Warm golden-cyan sunbeams streaming from the sunlit cave opening on the left.
    additive(true);
    opacity(0.15);
    quad(8.0, 0.0, 38.0, 0.0, 82.0, 78.0, 40.0, 78.0, "#fff2bd");
    opacity(0.10);
    quad(54.0, 0.0, 78.0, 0.0, 120.0, 78.0, 90.0, 78.0, "#c8f2ff");
    // Drifting sunlit cavern dust motes.
    for i in 10 {
        let mx = (((i as f64) * 29.0 + t * (2.6 + ((i % 3) as f64))) % 150.0) + 5.0;
        let my = 18.0 + ((i * 19) % 52) as f64 + sin(t * 1.9 + (i as f64)) * 2.4;
        let pulse = 0.3 + 0.7 * abs(sin(t * 2.3 + (i as f64) * 1.4));
        opacity(pulse * 0.42);
        ell(mx, my, 0.9, 0.9, "#fff6c7");
    }
    additive(false);
    opacity(1.0);

    ledge(0.0, 78.0, 160.0, 22.0, "steel");
    // Subtle rim highlight along top floor edge for crisp silhouette grounding.
    opacity(0.24);
    line_w(0.0, 78.2, 160.0, 78.2, "#fff3b8", 0.7);
    opacity(1.0);
}

// ---- Iconic Mega Man Hard-Hatted Robotic Mettaur / Construction Bot ----

fn draw_mettaur(x: f64, dir: f64, t: f64) {
    let bob = abs(sin(t * 11.0)) * 0.7;
    let wheel_spin = x * 0.45;
    let ink = "#121826";

    // Contact shadow on the cavern floor.
    opacity(0.48);
    ell(x, 78.6, 10.8, 2.2, "#060a14");
    opacity(1.0);

    save();
    translate(x, 78.0);
    scale(dir, 1.0);

    // Armored robotic twin treads & rolling gear hubs.
    round_rect(-8.4, -4.4, 16.8, 4.4, 2.0, ink);
    round_rect(-7.4, -3.6, 14.8, 2.8, 1.3, "#3c465c");
    // Rolling steel tread wheels with animated spokes.
    for k in 3 {
        let wx = -5.0 + (k as f64) * 5.0;
        ell(wx, -2.2, 1.35, 1.35, "#192030");
        ell(wx, -2.2, 0.85, 0.85, "#92a3bd");
        line_w(
            wx - cos(wheel_spin) * 0.75, -2.2 - sin(wheel_spin) * 0.75,
            wx + cos(wheel_spin) * 0.75, -2.2 + sin(wheel_spin) * 0.75,
            "#2a3347", 0.45
        );
    }
    // Lower armored chassis collar with industrial hazard trim.
    round_rect(-7.0, -7.8 - bob, 14.0, 4.0, 1.2, ink);
    rect(-6.1, -7.1 - bob, 12.2, 2.6, "#2c364d");
    rect(-6.1, -5.2 - bob, 12.2, 0.9, "#f5b822");

    // Recessed glossy dark visor face peeking beneath the hard hat!
    round_rect(-6.2, -11.6 - bob, 13.0, 5.4, 1.8, ink);
    round_rect(-5.4, -10.9 - bob, 11.4, 4.2, 1.4, "#151d2e");
    // Glowing cyan-amber robotic eyes looking forward (right in local space).
    additive(true);
    radial_glow(2.2, -8.8 - bob, 4.2, "rgba(72,235,255,0.45)", "rgba(72,235,255,0.0)");
    additive(false);
    ell(-0.4, -8.8 - bob, 1.35, 1.55, "#42ebff");
    ell(3.5, -8.8 - bob, 1.35, 1.55, "#42ebff");
    ell(-0.1, -9.2 - bob, 0.55, 0.65, WHITE);
    ell(3.8, -9.2 - bob, 0.55, 0.65, WHITE);

    // Iconic glossy yellow construction hard-hat helmet dome!
    // Outer silhouette & warm shaded dome.
    ell(0.0, -13.0 - bob, 9.8, 7.6, ink);
    arc_fill(0.0, -11.2 - bob, 8.9, PI, 2.0 * PI, "#e69f14");
    arc_fill(-0.3, -11.4 - bob, 8.3, PI, 2.0 * PI, "#ffd62e");
    // Glossy sunlit top highlight crescent across the helmet dome.
    arc_stroke(-0.2, -11.6 - bob, 6.6, -2.55, -0.75, "#fff7b8", 1.5);
    ell(-2.4, -15.8 - bob, 2.2, 1.0, "#ffffff");

    // Flared yellow hard-hat brim overhanging the robotic visor!
    round_rect(-10.4, -12.6 - bob, 21.4, 2.8, 1.3, ink);
    grad_rect(-9.6, -11.9 - bob, 19.8, 1.5, "#ffe461", "#d98b10");
    rect(-9.2, -11.9 - bob, 19.0, 0.55, "#fff8cc");

    // Iconic Mettaur Cross Emblem (`+`) stamped on the front of the helmet!
    let cx = 2.6;
    let cy = -15.4 - bob;
    round_rect(cx - 2.6, cy - 1.15, 5.2, 2.3, 0.5, ink);
    round_rect(cx - 1.15, cy - 2.6, 2.3, 5.2, 0.5, ink);
    rect(cx - 2.0, cy - 0.65, 4.0, 1.3, "#f2f7ff");
    rect(cx - 0.65, cy - 2.0, 1.3, 4.0, "#f2f7ff");

    // Crackling sparking cyan-white energy bolt emitting at its front bumper!
    let j1 = sin(t * 32.0) * 1.4;
    let j2 = cos(t * 27.0) * 1.6;
    additive(true);
    radial_glow(8.8, -8.2 - bob, 5.5 + abs(j1), "rgba(84,236,255,0.55)", "rgba(84,236,255,0.0)");
    line_w(6.2, -8.5 - bob, 9.2, -9.8 - bob + j1, "#4de8ff", 1.3);
    line_w(9.2, -9.8 - bob + j1, 11.4, -7.2 - bob + j2, "#fff59e", 1.1);
    line_w(6.4, -8.5 - bob, 9.2, -9.8 - bob + j1, WHITE, 0.55);
    ell(11.4, -7.2 - bob + j2, 1.0, 1.0, WHITE);
    additive(false);

    restore();
}

// ---- Knockback Sparks, I-Frame Shimmer & Mega Man Defeat Orbs ----

fn draw_knockback_sparks(x: f64, y: f64, age: f64) {
    guard age >= 0.0 && age < 0.28 else { return; }
    let u = age / 0.28;
    let fade = 1.0 - u;
    additive(true);
    opacity(fade * 0.9);
    radial_glow(x, y, 6.0 + u * 14.0, "rgba(170,248,255,0.92)", "rgba(56,170,255,0.0)");
    ring_w(x, y, 3.2 + u * 14.5, WHITE, 1.6 * fade + 0.35);
    ring_w(x, y, 1.8 + u * 9.5, "#66e8ff", 1.1 * fade + 0.3);
    // 6 sharp electric knockback sparks flying outward!
    for k in 6 {
        let a = (k as f64) * 1.0472 + 0.42;
        let r0 = 2.5 + u * 7.5;
        let r1 = 6.5 + u * 14.5;
        line_w(
            x + cos(a) * r0, y + sin(a) * r0,
            x + cos(a) * r1, y + sin(a) * r1,
            if k % 2 == 0 { WHITE } else { "#ffe26a" },
            if k % 2 == 0 { 1.35 } else { 1.0 }
        );
        ell(x + cos(a) * r1, y + sin(a) * r1, 0.9 * fade + 0.2, 0.9 * fade + 0.2, WHITE);
    }
    additive(false);
    opacity(1.0);
}

fn draw_defeat_orbs(x: f64, y: f64, dead_t: f64) {
    let u = clamp(dead_t / 1.1, 0.0, 1.0);
    let fade = 1.0 - u;
    additive(true);
    opacity(fade);
    for k in 8 {
        let a = (k as f64) * 0.7854;
        let dist = 4.0 + u * 34.0;
        let ox = x + cos(a) * dist;
        let oy = y + sin(a) * dist;
        radial_glow(ox, oy, 4.8 * fade + 1.0, "#75f0ff", "#00000000");
        ell(ox, oy, 2.2 * fade + 0.6, 2.2 * fade + 0.6, "#66e8ff");
        ell(ox, oy, 1.1 * fade + 0.3, 1.1 * fade + 0.3, WHITE);
    }
    additive(false);
    opacity(1.0);
}

// ---- Sleek Mega Man-Inspired Segmented Health Bar & I-Frame Gauge (CLEAR OF signal_jump x >= 22!) ----

fn draw_megaman_hud(rule: bool, window: f64) {
    // Starts cleanly at x = 22.0 so top-left signal_jump (5..18, 5..18) is completely unobstructed!
    round_rect(22.0, 3.8, 76.0, 17.6, 2.4, "rgba(8,14,28,0.88)");
    box(22.0, 3.8, 76.0, 17.6, "#4f8ed1");
    line_w(23.5, 4.2, 96.5, 4.2, "rgba(140,224,255,0.4)", 0.55);

    // Top row: Mega Man iconic segmented golden energy cells!
    label("HP", 24.6, 6.2, "#8ce6ff", 3.6);
    for i in HEARTS {
        let sx = 35.5 + (i as f64) * 8.6;
        let full = i < w.hp;
        let just_lost = i == w.hp && w.hurt < 0.25;
        // Dark metallic recessed cell bezel.
        round_rect(sx, 5.6, 7.2, 5.8, 0.9, "#0b1121");
        if full {
            grad_rect(sx + 0.5, 6.1, 6.2, 4.8, "#fff294", "#e69412");
            // Crisp Mega Man pale-white center stripe highlight!
            rect(sx + 0.8, 7.2, 5.6, 1.3, "#ffffff");
        } else if just_lost {
            let fa = 1.0 - w.hurt / 0.25;
            opacity(fa);
            rect(sx + 0.5, 6.1, 6.2, 4.8, "#ff4d5e");
            opacity(1.0);
        } else {
            rect(sx + 0.5, 6.1, 6.2, 4.8, "#18223a");
        }
        box(sx, 5.6, 7.2, 5.8, if full { "#ffe47a" } else { "#2f3d5e" });
    }
    label_number(max(0.0, w.hp as f64), 0, 86.0, 6.2, WHITE, 3.6, 2.0);
    label("/5", 86.5, 6.2, "#7b8eb0", 3.4);

    // Bottom row: Invulnerability Window countdown meter!
    let active = w.safe > 0.0;
    label("I-FRAME", 24.6, 14.2, if active { "#78f3ff" } else { "#7e90b3" }, 3.1);
    let bx = 46.8;
    let bw = 47.5;
    round_rect(bx, 14.0, bw, 4.2, 1.0, "#10182b");
    if active && window > 0.0 {
        let fw = bw * clamp(w.safe / window, 0.0, 1.0);
        grad_rect(bx + 0.4, 14.4, max(0.4, fw - 0.8), 3.4, "#8ff7ff", "#2591eb", true);
        rect(bx + 0.5, 14.5, max(0.0, fw - 1.0), 1.0, "#ffffff");
        additive(true);
        radial_glow(bx + fw, 16.1, 4.2, "rgba(120,244,255,0.75)", "rgba(60,180,255,0.0)");
        additive(false);
    } else if !rule {
        label("OFF", bx + bw * 0.5, 14.4, "#ff6b7a", 3.0, 1.0);
    }
    box(bx, 14.0, bw, 4.2, if active { "#8cf7ff" } else { "#2c3c5c" });
}

export "invincibility-frames" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let rule = toggle("frames");
    let flicker = toggle("flicker");
    let window = number_control("window", 1.0);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()), rule, window);
    }

    draw_sunlit_cavern(w.t);
    draw_mettaur(w.ex, w.edir, w.t);

    let h = w.hero;
    let invuln = w.safe > 0.0;
    let blinking = invuln && flicker;
    // Classic rapid Mega Man invulnerability flicker cycle.
    let slice = ((w.safe / 0.055) as i64) % 2;
    let shown = !blinking || slice == 0;
    let pose = if w.hurt < 0.3 {
        BRACE
    } else if !h.ground {
        air_pose(-h.vy)
    } else if abs(h.vx) > 4.0 {
        walk(w.t * abs(h.vx) / 50.0)
    } else {
        STAND
    };

    // Grounded contact shadow under the explorer.
    let sh_s = clamp(1.0 - (78.0 - h.y) / 48.0, 0.45, 1.0);
    opacity(0.45 * sh_s);
    ell(h.x, 78.4, 7.2 * sh_s, 1.6 * sh_s, "#060a14");
    opacity(1.0);

    if w.hp <= 0 {
        opacity(max(0.0, 1.0 - w.dead / 0.9));
        actor(h.x, h.y - 6.0 * min(1.0, w.dead * 3.0), LAND, 2.0, "base", "pilot", h.facing < 0.0);
        opacity(1.0);
        draw_defeat_orbs(h.x, h.y - 11.0, w.dead);
    } else {
        // Crisp cyan-white invulnerability shimmer aura when flicker is ON & i-frames are active!
        if blinking {
            additive(true);
            let shimmer = 0.55 + 0.45 * sin(w.t * 36.0);
            opacity(if shown { 0.46 * shimmer } else { 0.22 });
            radial_glow(h.x, h.y - 11.0, 15.5, "rgba(128,244,255,0.85)", "rgba(56,160,255,0.0)");
            // Delicate orbiting cyan-white invulnerability shimmer sparkles.
            for k in 3 {
                let a = w.t * 8.5 + (k as f64) * 2.094;
                let sx = h.x + cos(a) * 10.5;
                let sy = h.y - 11.0 + sin(a) * 11.5;
                opacity(if shown { 0.9 } else { 0.45 });
                ell(sx, sy, 1.15, 1.15, WHITE);
                ell(sx, sy, 2.0, 2.0, "rgba(96,236,255,0.45)");
            }
            additive(false);
            opacity(1.0);
        }

        if shown {
            actor(h.x, h.y, pose, 2.0, "base", "pilot", h.facing < 0.0);
            // Crisp cyan-white shimmering overlay during visible i-frame slices!
            if blinking {
                let flash_a = if w.hurt < 0.08 { 0.85 } else { 0.34 };
                opacity(flash_a);
                actor(h.x, h.y, pose, 2.0, if w.hurt < 0.08 { "white" } else { "sky" }, "pilot", h.facing < 0.0);
                opacity(1.0);
            } else if w.hurt < 0.08 {
                opacity(0.8);
                actor(h.x, h.y, pose, 2.0, "white", "pilot", h.facing < 0.0);
                opacity(1.0);
            }
        } else {
            // Blink-off slice: delicate translucent cyan silhouette echo + dashed shield ring!
            opacity(0.20);
            actor(h.x, h.y, pose, 2.0, "sky", "pilot", h.facing < 0.0);
            opacity(0.45);
            ring_w(h.x, h.y - 11.0, 10.5, "#7af0ff", 0.75, 2.4, 2.2);
            opacity(1.0);
        }
    }

    // Explosive Mega Man knockback sparks right where the hit landed!
    draw_knockback_sparks(w.hit_x, w.hit_y, w.hurt);

    draw_megaman_hud(rule, window);
    signal_jump(clock.prev.jump);
}
