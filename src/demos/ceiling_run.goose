namespace ceiling_run_lesson;
import stage;
import std;
import math;

// The underside of the ceiling, and the floor far below it.
let TOP = 84.0;

// The inside of an old opera house, with the painted ceiling as the running track.
fn opera(t: f64) {
    // The ceiling: gilded beams with red panels between them.
    for i in 13 {
        let x = -6 + i * 15.0;
        shape3(BLOCK, x, 40, TOP + 5, 14.6, 64, 8, "#a8324a", GRAIN);
        shape3(BLOCK, x + 7.5, 40, TOP + 3, 1.6, 64, 6, "#ffcf6b", METAL);
        shape3(GEM, x, 56, TOP + 1, 4, 4, 1.6, "#ffcf6b", METAL);
    }
    shape3(BLOCK, 80, 72, TOP + 5, 200, 2, 9, "#ffcf6b", METAL);
    // Boxes along the back wall, with an audience.
    shape3(BLOCK, 80, -34, 40, 260, 6, 140, "#5a1f3c", GRAIN);
    for r in 3 {
        let z = 8 + r * 24.0;
        shape3(BLOCK, 80, -22, z, 260, 18, 3, "#ffcf6b", METAL);
        shape3(BLOCK, 80, -13, z + 4, 260, 1.6, 7, "#c23a52", GRAIN);
        for i in 9 {
            let x = -8 + i * 22.0;
            shape3(ROUND, x, -14, z + 10, 3, 4, 22, "#f3d9a4", GRAIN);
            shape3(BLOCK, x + 11, -30, z + 13, 18, 1, 18, if (i * 5 + r * 3) % 7 == 0 { "#5a2a3a" } else { "#a5502a" }, NEON);
            for s in 2 { shape3(ROUND, x + 4 + s * 14, -16, z + 13, 4.4, 3, 18, "#d8405a"); }
            for k in 2 {
                let bounce = 0.5 * max(0.0, sin(t * 4 + i * 2.3 + k));
                shape3(BALL, x + 8.4 + k * 5.4, -15, z + 9.6 + bounce, 4.2, 4.2, 4.6, ["#ffd9b0", "#c98d62", "#8a5a42"][(i + k + r) % 3]);
                shape3(ROUND, x + 8.4 + k * 5.4, -15, z + 5.6 + bounce, 5, 4, 5, ["#3d6fc8", "#3fa886", "#f0b04a", "#7a55c8"][(i * 2 + k + r) % 4]);
            }
        }
    }
    // Two chandeliers.
    for c in 2 {
        push3(48 + c * 56.0, 24, TOP - 16, 0.1 * sin(t + c), 0, 0.04 * sin(t * 1.2 + c));
        rod3(0, 0, 0, 0, 0, 17, 0.5, "#ffcf6b", METAL);
        for r in 2 {
            hoop3(0, 0, r * 5 - 5, 10 - r * 4, 0.6, "#ffcf6b", METAL);
            for i in 8 {
                let a = i * PI / 4 + r * 0.4;
                shape3(GEM, (10 - r * 4) * cos(a), (10 - r * 4) * sin(a), r * 5 - 3, 1.5, 1.5, 3.4, "#fff3c0", NEON);
                shape3(GEM, (10 - r * 4) * cos(a), (10 - r * 4) * sin(a), r * 5 - 7.4, 1.4, 1.4, 2.6, "#bfe8ff", METAL);
            }
        }
        pop3();
    }
    // Seats down on the floor.
    shape3(BLOCK, 80, 30, -10, 260, 110, 4, "#6b2a3a", GRAIN);
    for i in 14 { shape3(ROUND, -4 + i * 13.0, 40, -5, 9.6, 5, 9, "#c23a52"); }
}

// The balcony on the far side: solid ground, 124 units from the start.
fn balcony() {
    shape3(BLOCK, 156, 46, 57, 34, 40, 4, "#ffcf6b", METAL);
    shape3(BLOCK, 156, 46, 53, 32, 38, 5, "#f3d9a4", GRAIN);
    shape3(BLOCK, 156, 46, 24, 26, 30, 54, "#8a2f4a", GRAIN);
    shape3(BLOCK, 156, 46, 59.2, 34, 40, 0.8, "#d8405a", GRAIN);
}

// Integrate a constant loss of speed along the ceiling. At zero speed
// contact breaks and gravity takes over.
export "ceiling-run" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, 0, -0.13 + angle3() * 0.56, 0.97, "#3a1430", "#3a1430", 80, 50, 42, 480);
    opera(t);
    balcony();
    let loss = number_control("loss", 22);
    let start = number_control("speed", 70);
    let age = t % 4.5;
    let stop = start / loss;
    let time = min(age, stop);
    let x = 15 + start * time - 0.5 * loss * time * time;
    let reached = x >= 139;
    let drop = 70 * max(0, age - stop) * max(0, age - stop);
    let speed = max(0.0, start - loss * time);

    // Dust the broom has knocked loose, falling behind the runner.
    for j in 30 {
        let u = 15 + j * 4.2;
        let swept = u < x;
        let fall = max(0.0, x - u) * 0.5;
        if !swept {
            shape3(ROCK, u, 56 + 3 * sin(j * 3.1), TOP - 0.2, 4, 4, 2.2, "#c9b8b0", 0, j);
        } else if fall < 30 {
            let s = 3.6 * (1 - fall / 32);
            shape3(ROCK, u + sin(j * 3.1) * fall * 0.3, 56, TOP - fall - fall * fall * 0.03, s, s, s, "#e8dcd4", 0, t * 4 + j);
        }
    }

    let z = if reached { 60.0 } else { TOP - drop };
    if z > -30 {
        // Upside down on the ceiling, turning over in the fall.
        let turn = if reached { 0.0 } else { PI + min(PI * 0.8, drop * 0.05) };
        push3(min(x, 148.0), 56, z, if reached { -0.4 } else { -PI / 2 + 0.7 }, 0, turn, 1.15);
        bot3(if reached { 0.0 } else { x * 0.5 }, "#eafff8");
        // The broom.
        rod3(5, 3, 3, 7, 5, 13, 0.6, "#c98d4f");
        shape3(CONE, 4.8, 2.8, 2, 5, 4, 4.4, "#ffd35c", GRAIN);
        pop3();
    }
    // Speed lines, longer the faster the run.
    if !reached && speed > 1 {
        for k in 4 { rod3(x - 7, 58, TOP - 3 - k * 3, x - 7 - speed * (0.16 + 0.05 * (k % 2)), 58, TOP - 3 - k * 3, 0.3, "#fff0d0", NEON); }
    }
    finish3();

    round_rect(14, 84, 132, 12, 3.4, "rgba(48,14,38,0.92)");
    label(if reached { "ACROSS" } else if time >= stop { "FALL" } else { "SPEED" }, 20, 87.6, WHITE, 5);
    round_rect(46, 87.8, 94, 4.6, 1.8, "#7a3352");
    let full = speed * 0.94;
    if full > 3 { round_rect(46, 87.8, full, 4.6, 1.8, if reached { "#3fd8b4" } else { "#ffcf6b" }); }
}
