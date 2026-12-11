namespace hit_flash_lesson;
import stage;
import std;
import math;

let LOOP = 3.0;
let HITS = [0.6, 1.1, 1.6];   // three strikes in a steady rhythm
let FLOOR = 86.0;
let SIZE = 3.0;

// A cheap repeatable "random" number in 0..1 for spark debris.
fn hash(n: f64) -> f64 {
    let s = sin(n * 127.1 + 311.7) * 43758.5453;
    return s - floor(s);
}

// How white the enemy is drawn `age` seconds after a hit:
// pure white for three frames, then a quick fade back to its own colours.
fn flash_amount(age: f64) -> f64 {
    if age < 0 || age > 0.12 { return 0.0; }
    if age < 0.05 { return 1.0; }
    return 1 - (age - 0.05) / 0.07;
}

// Knockback: shoved away fast, then the enemy walks back to its spot.
fn shove(age: f64, force: f64) -> f64 {
    if age < 0 { return 0.0; }
    return force * (1 - exp(-age * 30)) * exp(-age * 2.5);
}

// The nail swing: an arc that sweeps down in front of the hero, thick at the blade, thin at the tail.
fn slash(x: f64, y: f64, age: f64) {
    guard age > -0.03 && age < 0.1 else { return; }
    let p = (age + 0.03) / 0.13;
    let head = -1.3 + 2.4 * min(1.0, p * 2.2);
    let tail = -1.3 + 2.4 * clamp((p - 0.25) / 0.75, 0.0, 1.0);
    for i in 14 {
        let u0 = i / 14.0;
        let u1 = (i + 1) / 14.0;
        let a0 = mix_value(tail, head, u0);
        let a1 = mix_value(tail, head, u1 + 0.03);   // overlap a little so no seams show
        let r0 = 1 - (1 + 6 * sin(PI * u0 * u0 * u0)) / 25;
        let r1 = 1 - (1 + 6 * sin(PI * u1 * u1 * u1)) / 25;
        quad(x + cos(a0) * 25, y + sin(a0) * 19, x + cos(a1) * 25, y + sin(a1) * 19,
             x + cos(a1) * 25 * r1, y + sin(a1) * 19 * r1, x + cos(a0) * 25 * r0, y + sin(a0) * 19 * r0,
             if u0 < 0.45 { SKY } else { WHITE });
    }
}

// A star burst, a warm glow and a few chips flying off the contact point.
fn spark(x: f64, y: f64, age: f64, seed: f64) {
    guard age >= 0 && age < 0.4 else { return; }
    let fade = 1 - age / 0.4;
    additive(true);
    opacity(0.55 * fade);
    glow(x, y, 9, 255, 196, 120);
    opacity(1);
    let burst = 1 - age / 0.1;
    if burst > 0 {
        let r = 8 * burst + 3;
        save();
        translate(x, y);
        rotate(0.5 * seed);
        quad(-r * 1.5, 0, 0, -1.3, r * 1.5, 0, 0, 1.3, WHITE);
        quad(0, -r, 1, 0, 0, r, -1, 0, GOLD);
        restore();
    }
    for i in 7 {
        let a = -PI * 0.95 + PI * 0.9 * hash(seed * 7 + i);
        let speed = 45 + 60 * hash(seed * 13 + i);
        let cx = x + cos(a) * speed * age;
        let cy = y + sin(a) * speed * age + 160 * age * age;
        rect(cx, cy, 2 - age * 3, 1, if i % 2 == 0 { GOLD } else { WHITE });
    }
    additive(false);
}

export "hit-flash" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let t = time % LOOP;

    // Sum up every strike: how far the enemy is shoved, how white it is, and the hero's timing.
    var push = 0.0;
    var flash = 0.0;
    var since = 9.0;   // seconds since the latest strike landed
    var until = 9.0;   // seconds until the next one lands
    for hit, i in HITS {
        let age = t - hit;
        push += shove(age, if i == 2 { 16.0 } else { 8.0 });
        flash = max(flash, flash_amount(age));
        if age >= 0 { since = min(since, age); } else { until = min(until, -age); }
    }
    if !toggle("knock") { push = 0.0; }
    if !toggle("flash") { flash = 0.0; }

    // A dim cave so a white sprite stands out the way it does in Hollow Knight.
    draw_image("bg/bluebell.webp");
    ledge(0, FLOOR, 160, 100 - FLOOR, "moss");
    opacity(0.28);
    rect(0, 0, 160, 100, "#0b1024");
    opacity(1);

    let hero_x = 52 + 5 * shove(since, 1.0);   // the hero steps into each swing
    let enemy_x = 100 + push;
    opacity(0.5);
    ell(hero_x, FLOOR, 12, 2, "#000000");
    ell(enemy_x, FLOOR, 12, 2, "#000000");
    opacity(1);

    let hero_pose = if until < 0.09 { BRACE } else if since < 0.15 { REACH } else { STAND };
    actor(hero_x, FLOOR, hero_pose, SIZE, "base", "wisp");

    // Shoved back, the enemy flinches, then walks back in.
    let enemy_pose = if push > 0.5 && since < 0.2 { LAND } else if push > 1.5 { walk(t) } else { STAND };
    actor(enemy_x, FLOOR, enemy_pose, SIZE, "base", "rogue", true);
    // The flash: the same sprite in the same pose, with every opaque pixel painted white.
    if flash > 0 {
        opacity(flash);
        actor(enemy_x, FLOOR, enemy_pose, SIZE, "white", "rogue", true);
        opacity(1);
    }

    for hit, i in HITS {
        slash(hero_x + 2, FLOOR - 21, t - hit);
        spark(enemy_x - 9, FLOOR - 20, t - hit, i + 1);
    }
}
