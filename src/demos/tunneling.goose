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

export "tunneling" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let speed = number_control("speed", 14);
    let swept = toggle("swept");
    let frame = floor(time * FPS) as i64;
    let newest = frame / EVERY;
    var flights = [Flight {}; 8];
    var hurt = false;    // a bullet that slipped through is hitting the one hiding
    for i in 8 {
        let k = newest - i;
        if k < 0 { continue; }
        flights[i] = fly(k, speed, swept);
        let since = frame - k * EVERY - flights[i].end;
        if flights[i].struck == 2 && since >= 0 && since < 4 { hurt = true; }
    }

    draw_image("bg/furnace.webp");
    actor(132 + (if hurt { 2 } else { 0 }), FLOOR, if hurt { LAND } else { BRACE }, 3,
          if hurt { "white" } else { "rose" }, "pilot", true);
    rect(WALL, 24, THICK, FLOOR - 24, "#e8d6ae");
    rect(WALL + THICK - 1, 24, 1, FLOOR - 24, "#a8885c");
    rect(WALL - 1, 22, THICK + 2, 2, "#7a5a3c");
    rect(2, 40, 9, FLOOR - 40, "#2b2f45");
    for y in LANES { rect(9, y - 1, MUZZLE - 9, 2, STONE); }

    for i in 8 {
        let k = newest - i;
        if k < 0 { continue; }
        let f = flights[i];
        let age = frame - k * EVERY;
        let fade = clamp(1.0 - (age - f.end) / 20.0, 0.0, 1.0);
        if fade <= 0 { continue; }
        opacity(fade);
        // A dot for every position the game actually tested.
        for n in min(age, f.end) + 1 {
            let x = if n == f.end { f.end_x } else { f.x0 + n * speed };
            let was = f.x0 + (n - 1) * speed;
            if n > 0 && swept { line(was, f.y, x, f.y, MAG); }
            if n > 0 && n == f.skip { line(was, f.y, x, f.y, RED, 1, 1); }
            let through = f.skip >= 0 && n >= f.skip;
            ell(x, f.y, 1, 1, if through { RED } else { WHITE });
        }
        opacity(1);
        if age == 0 { cross(MUZZLE, f.y, SUN, 3); }
        if age < f.end {
            let x = f.x0 + age * speed;
            rect(x - 2, f.y - 1, 4, 2, if f.skip >= 0 && age >= f.skip { RED } else { SUN });
        } else if age - f.end < 4 && f.struck > 0 {
            cross(f.end_x + HALF, f.y, if f.struck == 1 { WHITE } else { RED }, 4);
            ell(f.end_x + HALF, f.y, 2, 2, if f.struck == 1 { GOLD } else { RED });
        }
    }
    // The last eight finished shots: green if the wall stopped it, red if it got through.
    for i in 8 {
        let k = newest - i;
        let f = flights[i];
        if k < 0 || frame - k * EVERY < f.end { continue; }
        rect(153 - i * 5, 3, 4, 4, if f.struck == 1 { MOSS } else { RED });
    }
}
