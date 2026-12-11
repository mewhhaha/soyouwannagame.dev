namespace rolling_hp_lesson;
import stage;
import std;
import math;

let STEP = 1.0 / 60.0;
let ROUND = 5.0;      // seconds per fight, three fights on a loop
let HIT_AT = 0.8;     // when the enemy lands its blow in every fight

// Fight 0: win before the counter runs out. Fight 1: heal in time. Fight 2: too slow.
fn start_hp(r: i64) -> f64 { if r == 0 { return 38.0; } if r == 1 { return 30.0; } return 20.0; }
fn blow(r: i64) -> f64 { if r == 0 { return 60.0; } if r == 1 { return 45.0; } return 50.0; }
// What the player does about it, and when: 0 wins the fight, 1 drinks a potion, 2 does nothing.
fn rescue(r: i64) -> i64 { if r == 0 { return 0; } if r == 1 { return 1; } return 2; }
fn rescue_at(r: i64) -> f64 { if r == 0 { return 2.4; } return 2.6; }
let POTION = 40.0;

struct Fight {
    counter: f64 = 0,    // the number on the screen
    pending: f64 = 0,    // damage that has landed but has not rolled off the counter yet
    dead: bool = false,
    won: bool = false,
    healed: bool = false,
    hit: f64 = -9,       // when the blow landed
    done: f64 = -9,      // when the player's rescue happened
}

// Play fight `r` from its start up to `until` seconds. Replaying it every frame keeps it
// right when the timeline is scrubbed.
fn play(r: i64, until: f64, rolling: bool, speed: f64) -> Fight {
    var f = Fight { counter: start_hp(r) };
    var hit_done = false;
    var rescued = false;
    let steps = floor(until / STEP) as i64;
    for s in steps {
        let now = s * STEP;
        if !hit_done && now >= HIT_AT {
            hit_done = true;
            f.hit = now;
            if rolling {
                // The damage is owed, not paid. It comes off the counter a little at a time.
                f.pending = blow(r);
            } else {
                f.counter = f.counter - blow(r);
                if f.counter <= 0 { f.counter = 0; f.dead = true; }
            }
        }
        if rolling && f.pending > 0 && !f.dead && !f.won {
            let paid = min(f.pending, speed * STEP);
            f.counter = f.counter - paid;
            f.pending = f.pending - paid;
            if f.counter <= 0 { f.counter = 0; f.dead = true; }
        }
        // The rescue lands while the counter is still rolling, or it is too late.
        if !rescued && now >= rescue_at(r) && !f.dead {
            rescued = true;
            f.done = now;
            if rescue(r) == 0 { f.won = true; }
            if rescue(r) == 1 {
                f.healed = true;
                f.counter = min(99.0, f.counter + POTION);
                if !rolling { f.pending = 0; }
            }
        }
    }
    return f;
}

// ---- EarthBound psychedelic diamond & wave battle background ----

fn draw_psychedelic_bg(time: f64, danger: bool) {
    // Deep cosmic indigo-to-plum base gradient
    grad_rect(0, 0, 160, 100, if danger { "#2a0e32" } else { "#181040" }, if danger { "#14081e" } else { "#0e1d3e" }, false);

    // Undulating horizontal psychedelic wave ribbons
    for row in 0..16 {
        let y0 = row * 6.5;
        let ph = time * 1.9 + row * 0.55;
        let col = if row % 4 == 0 {
            "#a832d8"
        } else if row % 4 == 1 {
            "#24b8c8"
        } else if row % 4 == 2 {
            "#e84898"
        } else {
            "#5a4cf0"
        };
        opacity(0.24 + 0.08 * sin(ph));
        for seg in 0..8 {
            let x0 = seg * 20.0;
            let x1 = x0 + 20.0;
            let dy0 = 3.2 * sin(ph + seg * 0.78) + 1.4 * cos(time * 2.6 - seg * 0.5);
            let dy1 = 3.2 * sin(ph + (seg + 1) * 0.78) + 1.4 * cos(time * 2.6 - (seg + 1) * 0.5);
            let thick = 3.4 + 1.2 * sin(time * 1.4 + row * 0.8);
            quad(x0, y0 + dy0, x1, y0 + dy1, x1, y0 + dy1 + thick, x0, y0 + dy0 + thick, col);
        }
    }

    // Undulating EarthBound diamond tile mosaic drifting diagonally
    let scroll_x = (time * 9.0) % 24.0;
    let scroll_y = (time * 5.0) % 18.0;
    for r in -1..7 {
        for c in -1..9 {
            let bx = c * 24.0 + (if r % 2 == 0 { 0.0 } else { 12.0 }) - scroll_x;
            let by = r * 18.0 - scroll_y;
            let wave_x = 3.6 * sin(time * 2.2 + r * 0.75);
            let wave_y = 2.8 * cos(time * 1.8 + c * 0.65);
            let cx = bx + wave_x;
            let cy = by + wave_y;
            let pulse = 0.72 + 0.28 * sin(time * 2.8 + c * 0.9 + r * 0.8);
            let rx = 8.4 * pulse;
            let ry = 6.2 * pulse;
            let dcol = if (c + r) % 3 == 0 { "#ff5cc8" } else if (c + r) % 3 == 1 { "#3ce6d4" } else { "#9d6bff" };
            opacity(0.26);
            quad(cx, cy - ry, cx + rx, cy, cx, cy + ry, cx - rx, cy, dcol);
            opacity(0.32);
            quad(cx, cy - ry * 0.52, cx + rx * 0.52, cy, cx, cy + ry * 0.52, cx - rx * 0.52, cy, "#fff2a8");
        }
    }
    opacity(1.0);

    // Soft central stage vignette & ethereal battle glow
    radial_glow(80, 36, 54, "rgba(170, 90, 255, 0.22)", "rgba(10, 6, 26, 0.0)");
    grad_rect(0, 52, 160, 48, "rgba(8, 6, 18, 0.0)", "rgba(8, 6, 18, 0.58)", false);
}

// ---- Classic EarthBound black-bordered white/silver-trimmed window ----

fn eb_window(x: f64, y: f64, w: f64, h: f64, alert: bool) {
    // Drop shadow
    round_rect(x + 1.0, y + 1.4, w, h, 3.0, "rgba(4, 4, 12, 0.68)");
    // Outer black frame
    round_rect(x, y, w, h, 3.0, "#0b0c16");
    // Crisp white/silver (or crimson alert) trim border
    round_rect(x + 0.8, y + 0.8, w - 1.6, h - 1.6, 2.4, if alert { "#ff6878" } else { "#e6ecfa" });
    // Secondary metallic silver-slate bevel
    round_rect(x + 1.5, y + 1.5, w - 3.0, h - 3.0, 1.9, if alert { "#992638" } else { "#7e8ba8" });
    // Classic deep black EarthBound interior
    round_rect(x + 2.1, y + 2.1, w - 4.2, h - 4.2, 1.4, "#0d0f1d");
}

// ---- Expressive EarthBound Hero & Radio Boss (gpt-image HD sprites) ----

fn draw_hero_sprite(x: f64, y: f64, jolt: f64, dead: bool, won: bool, healed: bool, time: f64) {
    let bob = if dead { 0.0 } else { sin(time * 5.2) * 0.8 };
    let hx = x - 4.0 * jolt;
    let hy = y + bob + (if dead { 4.2 } else { 0.0 });

    // Ground shadow
    ell(hx, y + 13.8, 12.0, 2.8, "rgba(6, 4, 16, 0.56)");

    // Subtle PSI healing aura
    if healed {
        radial_glow(hx, hy - 1.0, 18.0, "rgba(96, 255, 192, 0.48)", "rgba(96, 255, 192, 0.0)");
    }

    let pose = if dead || jolt > 0.08 { 1 } else if won { 2 } else { 0 };
    let tilt = if dead { -0.58 } else { -0.16 * jolt };
    if dead { opacity(0.74); }
    draw_frame("sprites/radio.webp", pose, 0, 4, 1, hx - 19, hy - 24, 38, 38, false, tilt);
    opacity(1.0);
}

fn draw_enemy_sprite(x: f64, y: f64, jolt: f64, down: bool, sink: f64, time: f64) {
    let hover = if down { 0.0 } else { sin(time * 3.8) * 1.9 };
    let ex = x - 11.5 * jolt;
    let ey = y + hover + sink * 0.7;

    // Ground hover shadow
    ell(ex, y + 14.5, max(5.0, 12.2 - sink * 0.45), 2.7, "rgba(6, 4, 16, 0.56)");

    // Radio aura + crackling PSI rings
    if !down {
        let pulse = 0.85 + 0.15 * sin(time * 6.5);
        radial_glow(ex, ey - 1.5, 20.0 * pulse, "rgba(220, 72, 255, 0.34)", "rgba(255, 72, 132, 0.0)");
        if jolt > 0.05 {
            radial_glow(ex - 6.0, ey - 2.0, 15.0 * jolt, "rgba(255, 240, 140, 0.65)", "rgba(255, 80, 140, 0.0)");
        }
    }

    let tilt = if down { 0.7 * min(1.0, sink / 4.0) } else { -0.1 * jolt + 0.025 * sin(time * 2.8) };
    if down { opacity(0.6); }
    draw_frame("sprites/radio.webp", 3, 0, 4, 1, ex - 18, ey - 20, 36, 36, false, tilt);
    opacity(1);
}

// ---- Realistic 3D-Shaded Rolling Mechanical Odometer HP Drums ----

fn draw_drum_wheel(x: f64, y: f64, w: f64, h: f64, digit: f64, frac: f64, text_col: const u8[:], drum_top: const u8[:], drum_mid: const u8[:]) {
    // Cylindrical drum backing gradient
    rect(x, y, w, h, drum_mid);
    grad_rect(x, y, w, h * 0.42, drum_top, drum_mid, false);
    grad_rect(x, y + h * 0.58, w, h * 0.42, drum_mid, drum_top, false);

    // Two adjacent digits scrolling smoothly like a mechanical counter wheel rolling down:
    // As value decreases (frac goes 1.0 -> 0.0), higher digit scrolls up off top while lower rolls up from bottom.
    let d_lo = floor(digit) % 10.0;
    let d_hi = (d_lo + 1.0) % 10.0;
    let pitch = 11.5;
    let cy = y + 3.2;

    // Lower digit entering from below as frac -> 0
    if frac < 0.98 {
        let a_lo = clamp(1.0 - frac * 0.65, 0.25, 1.0);
        opacity(a_lo);
        label_number(d_lo, 0, x + w * 0.5, cy + frac * pitch, text_col, 11.5, 1.0);
    }
    // Higher digit exiting upward as frac -> 0
    if frac > 0.02 {
        let a_hi = clamp(0.35 + frac * 0.65, 0.25, 1.0);
        opacity(a_hi);
        label_number(d_hi, 0, x + w * 0.5, cy - (1.0 - frac) * pitch, text_col, 11.5, 1.0);
    }
    opacity(1.0);

    // 3D cylindrical top & bottom curvature shading overlays + metallic center gleam
    grad_rect(x, y, w, 5.2, "rgba(4, 6, 14, 0.88)", "rgba(4, 6, 14, 0.0)", false);
    grad_rect(x, y + h - 5.2, w, 5.2, "rgba(4, 6, 14, 0.0)", "rgba(4, 6, 14, 0.90)", false);
    rect(x + 0.6, y + h * 0.34, w - 1.2, 1.2, "rgba(255, 255, 255, 0.14)");
    // Crisp side grooves between wheels
    rect(x, y, 0.65, h, "rgba(0, 0, 0, 0.65)");
    rect(x + w - 0.55, y, 0.55, h, "rgba(255, 255, 255, 0.12)");
}

fn draw_hp_odometer(v: f64, x: f64, y: f64, danger: bool, moving: bool) {
    let clamped = max(v, 0.0);
    let whole = floor(clamped);
    let frac = if moving { clamped - whole } else { 0.0 };

    let ones = whole % 10.0;
    let tens = floor((whole % 100.0) / 10.0);
    let hundreds = floor(whole / 100.0);

    // Smooth mechanical carry-over: tens wheel rotates in lockstep when ones crosses 0 <-> 9
    let tens_frac = if moving && ones >= 8.999 && frac > 0.0 { frac } else { 0.0 };
    let hund_frac = if moving && tens >= 8.999 && ones >= 8.999 && frac > 0.0 { frac } else { 0.0 };

    let dw = 13.0;
    let dh = 18.0;
    let gap = 1.4;
    let total_w = dw * 3.0 + gap * 2.0;

    // Outer recessed chrome bezel behind drums
    round_rect(x - 1.8, y - 1.8, total_w + 3.6, dh + 3.6, 2.0, "#505a7a");
    rect(x - 0.9, y - 0.9, total_w + 1.8, dh + 1.8, "#05060c");

    let text_col = if danger { "#ff7080" } else { "#f5f8ff" };
    let d_top = if danger { "#2a0e18" } else { "#141a2e" };
    let d_mid = if danger { "#4a1626" } else { "#242e4d" };

    draw_drum_wheel(x, y, dw, dh, hundreds, hund_frac, if hundreds > 0 || hund_frac > 0.01 { text_col } else { "#556080" }, d_top, d_mid);
    draw_drum_wheel(x + dw + gap, y, dw, dh, tens, tens_frac, if hundreds > 0 || tens > 0 || tens_frac > 0.01 { text_col } else { "#556080" }, d_top, d_mid);
    draw_drum_wheel(x + (dw + gap) * 2.0, y, dw, dh, ones, frac, text_col, d_top, d_mid);

    // Mask strips above and below the drum window (kept cleanly inside the window border!)
    rect(x - 2.0, y - 4.2, total_w + 4.0, 2.6, "#0d0f1d");
    rect(x - 2.0, y + dh + 1.6, total_w + 4.0, 2.4, "#0d0f1d");
    // Crisp metallic top/bottom aperture rim highlights
    rect(x - 1.2, y - 1.6, total_w + 2.4, 0.8, "#94a2c8");
    rect(x - 1.2, y + dh + 0.8, total_w + 2.4, 0.8, "#3a4360");
    // Tick indicator notches flanking the middle line
    tri(x - 2.8, y + dh * 0.5 - 1.6, x - 0.8, y + dh * 0.5, x - 2.8, y + dh * 0.5 + 1.6, if danger { "#ff6878" } else { "#ffd447" });
    tri(x + total_w + 2.8, y + dh * 0.5 - 1.6, x + total_w + 0.8, y + dh * 0.5, x + total_w + 2.8, y + dh * 0.5 + 1.6, if danger { "#ff6878" } else { "#ffd447" });
}

export "rolling-hp" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let rolling = toggle("rolling");
    let speed = number_control("speed", 14);
    let t = time % (ROUND * 3);
    let r = min((t / ROUND) as i64, 2);
    let local = t - r * ROUND;
    let f = play(r, local, rolling, speed);

    let since = local - f.hit;
    let jolt = if since >= 0 && since < 0.14 { 1.0 - since / 0.14 } else { 0.0 };
    let enemy_down = f.won;
    let sink = if enemy_down { min(1.0, (local - f.done) * 3.0) * 5.0 } else { 0.0 };
    let low = f.counter <= 15.0;
    let is_rolling = f.pending > 0 && !f.won && !f.dead;
    let danger_alert = f.dead || (low && !f.won) || (is_rolling && f.counter - f.pending <= 0.0);

    // Subtle impact screen shake when blow lands
    save();
    if jolt > 0.01 {
        translate(sin(time * 95.0) * 1.8 * jolt, cos(time * 82.0) * 1.2 * jolt);
    }

    // 1. Vibrant Psychedelic EarthBound Background
    draw_psychedelic_bg(time, danger_alert);

    // 2. Classic Top EarthBound Narration Box
    eb_window(12, 3, 136, 12.5, jolt > 0.1 || f.dead);
    if jolt > 0.05 {
        label("SMAAAASH!!", 80, 6.4, "#ffe252", 5.8, 1.0);
    } else if f.dead {
        label("HERO COLLAPSED!", 80, 6.7, "#ff6878", 5.0, 1.0);
    } else if f.won {
        label("YOU WON! COUNTER STOPPED!", 80, 6.7, "#5ef2b6", 4.7, 1.0);
    } else if f.healed && local - f.done < 1.2 {
        label("PSI LIFEUP! +40 HP!", 80, 6.7, "#7ef5d4", 5.0, 1.0);
    } else if is_rolling {
        label("MORTAL DAMAGE! ACT FAST!", 80, 6.7, "#ffd447", 4.7, 1.0);
    } else {
        label("STATIC ATTACKS!", 80, 6.7, "#f0f4ff", 5.0, 1.0);
    }

    // 3. Expressive Hero & Enemy Battle Portraits
    draw_hero_sprite(42, 38, jolt, f.dead, f.won, f.healed && local - f.done < 0.7, time);
    draw_enemy_sprite(118, 37, jolt, enemy_down, sink, time);

    // Dramatic SMASH starburst on blow impact
    if jolt > 0.01 {
        radial_glow(56, 33, 12.0 * jolt, "rgba(255, 240, 130, 0.9)", "rgba(255, 110, 60, 0.0)");
        for k in 8 {
            let a = k * 0.7854 + 0.2;
            let r1 = 3.0 + 7.5 * jolt;
            line_w(56, 33, 56 + cos(a) * r1, 33 + sin(a) * r1, "#fff5b8", 1.1);
        }
        ell(56, 33, 2.5 * jolt, 2.5 * jolt, "#ffffff");
    }

    // PSI Lifeup healing sparkles
    if f.healed && local - f.done < 0.75 {
        let a = 1.0 - (local - f.done) / 0.75;
        opacity(a);
        ring_w(42, 36, 6.0 + 11.0 * (1.0 - a), "#7ef5d4", 1.1);
        cross(42, 23 - 5.0 * (1.0 - a), "#96ffe0", 3.5);
        label("+40", 51, 20 - 5.0 * (1.0 - a), "#7ef5d4", 5.4);
        opacity(1.0);
    }

    // Hero counterattack bat flash on win
    if f.won && local - f.done < 0.35 {
        let wu = 1.0 - (local - f.done) / 0.35;
        opacity(wu);
        line_w(52, 36, 108, 34, "#fff6ba", 1.6);
        radial_glow(110, 34, 10.0 * wu, "rgba(255, 245, 180, 0.9)", "rgba(255, 190, 60, 0.0)");
        opacity(1.0);
    }

    restore();

    // 4. Classic EarthBound Hero Status Window & 3D Rolling Odometer HP Drums
    let pulse_alert = danger_alert && (f.dead || sin(time * 12.0) > -0.2);
    eb_window(6, 56, 80, 40, pulse_alert);

    // Draw odometer first inside window, then window header above its top mask
    draw_hp_odometer(f.counter, 35.0, 71.0, f.dead || low, is_rolling);

    // Classic EarthBound card header & HP label
    rect(8.5, 58.6, 75.0, 8.2, if pulse_alert { "#4c1424" } else { "#1a2342" });
    label("HERO", 12.0, 60.6, "#ffffff", 4.6);
    label("HP", 12.0, 77.0, if danger_alert { "#ff7888" } else { "#9ae6ff" }, 5.6);
    // Tiny hero cap emblem on card header
    ell(76.5, 62.6, 3.0, 2.2, "#de2b38");
    rect(76.5, 62.4, 3.6, 1.1, "#2b52c8");
    // Re-draw crisp bottom border edge over mask just in case
    line_w(8.5, 93.4, 83.5, 93.4, if pulse_alert { "#992638" } else { "#7e8ba8" }, 0.7);

    // 5. Classic EarthBound Combat Telemetry Window (BLOW / OWED / Outcome)
    eb_window(90, 56, 64, 40, f.dead);
    let seen = local >= HIT_AT;
    label("BLOW", 95.5, 61.0, "#a6b4dc", 4.5);
    if seen {
        label_number(blow(r), 0, 148.5, 61.0, "#ffffff", 4.8, 2.0);
    } else {
        label("--", 148.5, 61.0, "#5c6788", 4.8, 2.0);
    }

    let owed = if f.won { 0.0 } else { f.pending };
    label("OWED", 95.5, 68.5, "#a6b4dc", 4.5);
    label_number(owed, 0, 148.5, 68.5, "#ffd447", 4.8, 2.0);

    // Mini owed-damage depletion progress bar
    round_rect(95.5, 75.8, 53.0, 3.2, 1.2, "#191e33");
    let owed_frac = clamp(owed / max(blow(r), 1.0), 0.0, 1.0);
    if owed_frac > 0.005 {
        round_rect(96.0, 76.3, 52.0 * owed_frac, 2.2, 0.9, "#ffb838");
    }

    // Outcome status badge
    if f.dead {
        round_rect(95.5, 82.0, 53.0, 10.2, 2.0, "rgba(255, 64, 88, 0.22)");
        label("KO", 122.0, 83.4, "#ff5d6c", 7.4, 1.0);
    } else if f.won || f.healed {
        round_rect(95.5, 82.0, 53.0, 10.2, 2.0, "rgba(62, 213, 152, 0.22)");
        label("SAVED", 122.0, 83.4, "#4ce8a8", 7.2, 1.0);
    } else if is_rolling {
        round_rect(95.5, 82.0, 53.0, 10.2, 2.0, "rgba(255, 212, 71, 0.16)");
        label("ROLLING...", 122.0, 84.5, "#ffd447", 5.0, 1.0);
    }
}
