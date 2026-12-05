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

fn fighter(x: f64, y: f64, w: f64, h: f64, body: const u8[:], dark: const u8[:], squint: bool) {
    ell(x, y + h + 1, w * 0.9, 2.2, "#06060c");
    ell(x, y, w, h, dark);
    ell(x, y - 1, w - 1.2, h - 1.2, body);
    let ey = y - h * 0.25;
    if squint {
        line(x - 5, ey - 1, x - 2, ey + 1, INK);
        line(x - 5, ey + 1, x - 2, ey - 1, INK);
        line(x + 2, ey - 1, x + 5, ey + 1, INK);
        line(x + 2, ey + 1, x + 5, ey - 1, INK);
    } else {
        ell(x - 3.5, ey, 1.8, 2.4, WHITE);
        ell(x + 3.5, ey, 1.8, 2.4, WHITE);
        ell(x - 3.0, ey + 0.4, 0.9, 1.2, INK);
        ell(x + 4.0, ey + 0.4, 0.9, 1.2, INK);
    }
}

// The counter, one digit at a time. The ones digit fades from one number to the next, so
// while the value changes fast it blurs like an odometer.
fn counter_text(v: f64, x: f64, y: f64, colour: const u8[:], moving: bool) {
    let whole = floor(max(v, 0.0));
    let frac = if moving { max(v, 0.0) - whole } else { 0.0 };
    let hundreds = floor(whole / 100.0);
    let tens = floor((whole % 100.0) / 10.0);
    let ones = whole % 10.0;
    let next = (whole + 1.0) % 10.0;
    if hundreds > 0 { label_number(hundreds, 0, x - 16, y, colour, 12.0, 1.0); }
    if hundreds > 0 || tens > 0 { label_number(tens, 0, x - 8, y, colour, 12.0, 1.0); }
    opacity(1.0 - frac);
    label_number(ones, 0, x, y - frac * 2, colour, 12.0, 1.0);
    opacity(frac);
    label_number(next, 0, x, y + (1.0 - frac) * 2, colour, 12.0, 1.0);
    opacity(1);
}

export "rolling-hp" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let rolling = toggle("rolling");
    let speed = number_control("speed", 14);
    let t = time % (ROUND * 3);
    let r = min((t / ROUND) as i64, 2);
    let local = t - r * ROUND;
    let f = play(r, local, rolling, speed);

    rect(0, 0, 160, 100, "#10121f");
    rect(0, 52, 160, 48, "#171a2e");

    // The fight. The brute lunges when it hits and faints when it loses.
    let since = local - f.hit;
    let jolt = if since >= 0 && since < 0.12 { 1.0 - since / 0.12 } else { 0.0 };
    let enemy_down = f.won;
    let sink = if enemy_down { min(1.0, (local - f.done) * 3) * 5.0 } else { 0.0 };
    fighter(40 - 3 * jolt, 38 + (if f.dead { 4.0 } else { 0.0 }), 11, 9, if f.dead { STONE2 } else { SKY }, "#2a4a9a", f.dead);
    fighter(118 - 8 * jolt, 36 + sink, 12, 11 - sink * 0.4, RED, "#8a2a38", enemy_down);
    if jolt > 0 { cross(50, 32, WHITE, 3 + 4 * jolt); }
    if f.healed && local - f.done < 0.6 {
        let a = 1.0 - (local - f.done) / 0.6;
        opacity(a);
        cross(40, 24 - 6 * (1 - a), MINT, 4);
        label("+40", 48, 20 - 6 * (1 - a), MINT, 5.0);
        opacity(1);
    }
    if f.won && local - f.done < 0.3 { line(52, 36, 104, 34, WHITE); }

    // The panel, with the number everyone is watching.
    box(8, 60, 70, 34, "#2a2f48");
    rect(9, 61, 68, 32, "#0b0c18");
    label("HERO HP", 14, 64, "#9aa0c8", 4.5);
    let low = f.counter <= 15.0;
    counter_text(f.counter, 46, 74, if f.dead || low { RED } else { WHITE }, f.pending > 0 && !f.won && !f.dead);

    // What is owed, and how the fight came out.
    let seen = local >= HIT_AT;
    label("BLOW", 92, 62, "#9aa0c8", 4.5);
    if seen { label_number(blow(r), 0, 124, 62, WHITE, 4.5, 2.0); }
    label("OWED", 92, 70, "#9aa0c8", 4.5);
    label_number(if f.won { 0.0 } else { f.pending }, 0, 124, 70, GOLD, 4.5, 2.0);
    if f.dead {
        label("KO", 92, 82, RED, 9.0);
    } else if f.won || f.healed {
        label("SAVED", 92, 82, MOSS, 9.0);
    }
}
