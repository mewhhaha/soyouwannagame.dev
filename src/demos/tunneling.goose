namespace tunneling_lesson;
import stage;
import std;
import math;

let FPS = 30.0;        // physics frames per second
let EVERY = 10;        // frames between shots
let MUZZLE = 18.0;
let WALL = 98.0;       // left face of the wall
let THICK = 4.0;
let BODY = 125.0;      // left edge of the hurtbox hiding behind it
let BODY_W = 14.0;
let HALF = 1.0;        // the bullet is 2 px long
let FLOOR = 74.0;
let LANES = [46.0, 56.0, 66.0];

// Does the bullet touch the box [left, left + width] on this frame, and where does it stop?
fn contact(from: f64, to: f64, left: f64, width: f64, swept: bool) -> bool, f64 {
    if swept {
        // Swept: test the whole path since the last frame, the way a raycast does.
        return from - HALF < left + width && to + HALF > left, max(from, left - HALF);
    }
    // Discrete: only test where the bullet is now. Fast bullets can step right over the wall.
    return to + HALF > left && to - HALF < left + width, to;
}

// One shot, worked out frame by frame. `skip` is the frame that jumped the wall untested.
struct Flight { y: f64 = 0, x0: f64 = 0, end: i64 = 0, end_x: f64 = 0, struck: i64 = 0, skip: i64 = -1 }

fn fly(k: i64, speed: f64, swept: bool) -> Flight {
    // Shots leave part-way through a frame, so each one is tested at different spots.
    let x0 = MUZZLE + (k * 0.618 - floor(k * 0.618)) * speed;
    var f = Flight { y: LANES[k % 3], x0: x0, end_x: x0 };
    var prev = x0;
    loop {
        f.end += 1;
        let x = x0 + f.end * speed;
        let wall, wall_x = contact(prev, x, WALL, THICK, swept);
        if wall { f.end_x = wall_x; f.struck = 1; return f; }
        if prev < WALL && x > WALL + THICK { f.skip = f.end; }
        let body, body_x = contact(prev, x, BODY, BODY_W, swept);
        if body { f.end_x = body_x; f.struck = 2; return f; }
        if x > W + 4 { f.end_x = x; return f; }
        prev = x;
    }
}

// The range stands upright: heights run up from the floor.
let TALL = 1.35;
fn high(y: f64) -> f64 { (FLOOR - y) * TALL }

fn range(t: f64, speed: f64) {
    // A sunny yard with a striped fence, bunting and hay bales.
    shape3(BLOCK, 80, 60, -3, 420, 260, 6, "#8fd06a", GRAIN);
    shape3(BLOCK, 80, 56, -2.9, 420, 34, 6, "#e6c78e", GRAIN);
    for i in 27 { shape3(ROUND, -28 + i * 8.4, 0, 16, 8, 3, 34, if i % 2 == 0 { "#3f7fa8" } else { "#34709a" }, GRAIN); }
    for i in 2 { shape3(BLOCK, 80, 2.2, 10 + i * 14, 240, 1.4, 3, "#2c5f86", GRAIN); }
    for i in 6 { shape3(ROCK, -20 + i * 42.0, -70, 20, 60, 30, 60 + 24 * scenic_seed(i), if i % 2 == 0 { "#5fb35a" } else { "#6fc166" }); }
    let inks = ["#ffd23c", "#3fa6ff", "#ff5f8f", "#5fd68a"];
    for i in 21 {
        let u = i / 20.0;
        let sag = 5 * sin(PI * ((u * 4) % 1.0));
        shape3(CONE, -6 + 172 * u, 4, 45 - sag, 5, 1.6, 6, inks[i % 4], 0, 0, 0, PI);
    }
    for i in 3 { shape3(DRUM, 58 + i * 12.0 - (i / 2) * 18, 12, if i == 2 { 14.0 } else { 5.0 }, 10, 11, 10, "#f0c95a", GRAIN, 0, PI / 2); }
    // Marks on the ground, one bullet step apart.
    for i in 60 {
        let x = MUZZLE + i * speed;
        if x > 158 { break; }
        shape3(BLOCK, x, 67, 0.3, 0.7, 6, 0.4, "#b58a50");
    }
}

fn guns(frame: i64, newest: i64) {
    shape3(ROUND, 5, 52, 16, 12, 14, 38, "#4b5fae", METAL);
    shape3(ROUND, 5, 59.4, 32, 8, 1.4, 4, "#ffd23c", NEON);
    for i in 3 {
        // The one that has just fired kicks back.
        let kick = if newest % 3 == i { 3.0 * max(0.0, 1 - (frame - newest * EVERY) / 5.0) } else { 0.0 };
        let z = high(LANES[i]);
        rod3(8 - kick, 52, z, MUZZLE - 1 - kick, 52, z, 2.6, "#3a4a8c", METAL);
        shape3(DRUM, MUZZLE - 1 - kick, 52, z, 6.6, 6.6, 2.4, "#ffd23c", METAL, 0, 0, PI / 2);
    }
}

export "tunneling" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let speed = number_control("speed", 14);
    let swept = toggle("swept");
    let frame = floor(time * FPS) as i64;
    let newest = frame / EVERY;
    var flights = [Flight {}; 8];
    var hurt = false;    // a ball that slipped through is hitting the one hiding
    for i in 8 {
        let k = newest - i;
        if k < 0 { continue; }
        flights[i] = fly(k, speed, swept);
        let since = frame - k * EVERY - flights[i].end;
        if flights[i].struck == 2 && since >= 0 && since < 4 { hurt = true; }
    }

    scene3(time, -0.10, 0.17, 0.98, "#62bdf5", "#e2f6ff", 81, 50, 24, 420);
    range(time, speed);
    guns(frame, newest);

    // The wall, exactly as thick as the test thinks it is, in glass and timber.
    shape3(BLOCK, WALL + THICK / 2, 52, 19, THICK, 26, 38, "#a8743f", GRAIN);
    for i in 4 { shape3(BLOCK, WALL + THICK / 2, 52, 3 + i * 10.6, THICK + 0.8, 27, 2, "#c98f52", GRAIN); }
    shape3(ROUND, WALL + THICK / 2, 52, 39, THICK + 3, 30, 3, "#ffd23c");

    // The one hiding behind it.
    push3(BODY + BODY_W / 2 + (if hurt { 2 } else { 0 }), 52, 0, 0.9, 0, if hurt { 0.2 } else { 0.0 }, 1.75);
    bot3(if hurt { time * 40 } else { 0.0 }, if hurt { "#ff6b7d" } else { "#ffffff" });
    pop3();
    if hurt { for k in 5 { shape3(GEM, BODY + 6 + 9 * cos(k * 1.26 + time * 6), 58, 34 + 3 * sin(k * 1.26 + time * 6), 2.4, 2.4, 3, "#ffd23c", NEON, time * 5); } }

    for i in 8 {
        let k = newest - i;
        if k < 0 { continue; }
        let f = flights[i];
        let age = frame - k * EVERY;
        let fade = clamp(1.0 - (age - f.end) / 20.0, 0.0, 1.0);
        if fade <= 0 { continue; }
        let z = high(f.y);
        // A ball for every position the game actually tested.
        for n in min(age, f.end) + 1 {
            let x = if n == f.end { f.end_x } else { f.x0 + n * speed };
            let was = f.x0 + (n - 1) * speed;
            let through = f.skip >= 0 && n >= f.skip;
            if n > 0 && swept { rod3(was, 60, z, x, 60, z, 0.75 * fade, "#c04dff", NEON); }
            if n > 0 && n == f.skip {
                // The jump over the wall that nobody tested.
                for d in 5 { shape3(BALL, was + (x - was) * (d + 0.5) / 5, 66, z, 1.1 * fade, 1.1 * fade, 1.1 * fade, "#ff2f4f", NEON); }
            }
            shape3(ROCK, x, 60, z, 4 * fade, 4 * fade, 4 * fade, if through { "#ff2f4f" } else { "#ffffff" });
        }
        if age < 3 { for d in 5 { shape3(ROCK, MUZZLE + 2 + age * 2, 52 + 4 * sin(d * 1.26) * (1 + age), z + 4 * cos(d * 1.26) * (1 + age) * 0.6, 3 - age, 3 - age, 3 - age, "#ffffff"); } }
        if age < f.end {
            shape3(BALL, f.x0 + age * speed, 60, z, 5.4, 5.4, 5.4, if f.skip >= 0 && age >= f.skip { "#ff2f4f" } else { "#ffb01f" });
        } else if age - f.end < 6 && f.struck > 0 {
            let u = (age - f.end) / 6.0;
            for d in 9 {
                let a = d * 0.7;
                let s = 3.2 * (1 - u);
                shape3(ROCK, f.end_x - 9 * u * abs(cos(a * 2)), 60 + 8 * u * cos(a), z + 9 * u * sin(a), s, s, s, if f.struck == 1 { "#ffb01f" } else { "#ff2f4f" });
            }
        }
    }
    finish3();
    // The last eight finished shots: green if the wall stopped it, red if it got through.
    round_rect(70, 3, 87, 9, 3, "rgba(28,34,82,0.90)");
    label("LAST 8", 75, 5.5, "#c9d6ff", 4.2);
    for i in 8 {
        let k = newest - i;
        let f = flights[i];
        if k < 0 || frame - k * EVERY < f.end { continue; }
        round_rect(149.4 - i * 7.2, 5.2, 5, 4.6, 1.2, if f.struck == 1 { "#4fdc86" } else { "#ff4d62" });
    }
}
