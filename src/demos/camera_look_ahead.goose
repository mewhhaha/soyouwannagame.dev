namespace camera_look_ahead_lesson;
import stage;
import std;
import math;

var body = CourierTurn {};

// Where the courier stands. The floor is much wider than the screen.
let HOME = 160.0;

// Move the camera centre in the aim direction.
fn look_offset(aim: f64, lead: f64) -> f64 {
    clamp(aim, -1.0, 1.0) * lead
}

// A key turning slowly on a lit stand.
fn stand(x: f64, y: f64, t: f64) {
    shape3(DRUM, x, y, 2, 9, 9, 4, "#4a2a78", METAL);
    hoop3(x, y, 4.2, 4.2, 0.5, "#ffd35c", NEON);
    push3(x, y, 10 + sin(t * 2), t * 1.3);
    hoop3(0, 0, 3, 1.9, 0.7, "#ffd35c", METAL);
    rod3(0, 0, 1, 0, 0, -4.4, 0.6, "#ffd35c", METAL);
    for i in 2 { rod3(0, 0, -4.2 + i * 1.7, 2, 0, -4.2 + i * 1.7, 0.5, "#ffd35c", METAL); }
    pop3();
}

// The next room on one side: a wall with a doorway, a guard and a key. side is -1 or 1.
fn next_room(side: f64, t: f64) {
    let wall = HOME + side * 62;
    let trim = if side < 0 { "#28e0ff" } else { "#ff4fa8" };
    for i in 2 {
        let y = 14 + i * 74.0;
        shape3(BLOCK, wall, y, 7, 5, 40, 14, "#34205c", GRAIN);
        shape3(BLOCK, wall, y, 14.4, 5.4, 40, 0.8, trim, NEON);
        wall3(wall - 2.5, y - 20, 5, 40, 14);
        shape3(ROUND, wall, 34.5 + i * 33, 8, 6.4, 2.4, 16, "#8a5bd0", METAL);
    }
    shape3(BLOCK, HOME + side * 100, 51, 0.3, 40, 26, 0.7, if side < 0 { "#1d4a86" } else { "#8a2458" }, GRAIN);
    stand(HOME + side * 92, 74, t);
    // The guard paces up and down behind the door.
    let y = 34 + 9 * sin(t * 0.8 + side);
    push3(HOME + side * 102, y, 0, if cos(t * 0.8 + side) > 0 { 0.0 } else { PI }, 0, 0, 1.05);
    bot3(t * 6, if side < 0 { "#ff9b3d" } else { "#ff4660" });
    pop3();
    // A sofa and a lamp in the corner.
    push3(HOME + side * 104, 88, 0, 0);
    shape3(ROUND, 0, 0, 2.4, 22, 8, 4.8, if side < 0 { "#1fb5b0" } else { "#d23b74" });
    shape3(ROUND, 0, 4, 5, 22, 3, 8, if side < 0 { "#178d92" } else { "#a82a5c" });
    pop3();
    torch3(HOME + side * 98, 58, 24, 0, 2 * PI, 62, if side < 0 { "#4fb8ff" } else { "#ff6fb4" }, 0.55);
}

fn dance_floor(t: f64) {
    shape3(BLOCK, HOME, 50, -3, 330, 150, 4, "#2a1a48", GRAIN);
    let inks = ["#ff3d9a", "#7a3dff", "#22c8ff", "#ffb52e"];
    for r in 6 {
        for c in 8 {
            // Lit tiles change with the beat.
            let k = scenic_seed(r * 8 + c + floor(t * 2) * 48);
            let x = HOME - 45.5 + c * 13.0;
            let y = 17.5 + r * 13.0;
            if k > 0.72 { shape3(BLOCK, x, y, -0.8, 12, 12, 0.8, inks[(k * 97) as i64 % 4], NEON); }
            else { shape3(BLOCK, x, y, -0.8, 12, 12, 0.8, if (r + c) % 2 == 0 { "#4b3286" } else { "#5a3c9c" }, METAL); }
        }
    }
    // The bar along the back wall, and speakers either side of it.
    shape3(BLOCK, HOME, -8, 9, 330, 6, 18, "#241540", GRAIN);
    shape3(BLOCK, HOME, 2, 4, 72, 7, 8, "#6a3a2a", GRAIN);
    shape3(BLOCK, HOME, 5.7, 7, 72, 0.6, 1, "#28e0ff", NEON);
    for i in 15 {
        let x = HOME - 32 + i * 4.6;
        shape3(DRUM, x, -4, 13, 2, 2, 5 + 2 * scenic_seed(i), inks[i % 4], NEON);
    }
    for s in 2 {
        let x = HOME - 48 + s * 96;
        shape3(ROUND, x, 3, 9, 13, 9, 18, "#17102c");
        for k in 2 { shape3(DRUM, x, 7.4, 5 + k * 8, 7 + 0.6 * sin(t * 12), 7, 1, "#7a5bc8", METAL, 0, PI / 2); }
    }
}

export "camera-look-ahead" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let aim = if hover { clamp((px - 80) / 50.0, -1.0, 1.0) } else { sin(time * 0.8) };
    let look = look_offset(aim, number_control("lead", 30));
    let facing = steer_courier(body, time, HOME, 52, 0, 0, if aim >= 0 { 0.0 } else { PI });

    scene3(time, 0, 1.08, 1.0, "#0e0820", "#0e0820", HOME + look, 47, 0, 420);
    night3(0.42);
    dance_floor(time);
    next_room(-1, time);
    next_room(1, time);
    torch3(HOME, 52, 9, facing, 0.42, 88, "#fff0b0", 1.0);
    torch3(HOME, 52, 22, 0, 2 * PI, 60, "#a97bff", 0.5);
    push3(HOME, 52, 0, facing, 0, 0, 1.15);
    scout3(0, "#1fae9b", "#5ff0d0", true);
    rod3(4, 2.4, 6.4, 8.4, 0.4, 7, 1.1, "#24324c", METAL);
    shape3(BALL, 9, 0.3, 7, 3, 3, 3, "#fffdae", NEON);
    pop3();
    hoop3(HOME, 52, 0.4, 8, 0.4, "#5ff0d0", NEON);
    finish3();

    // The middle of the screen.
    opacity(0.8);
    line_w(80, 0, 80, 100, "#ffffff", 0.5, 2, 3);
    opacity(1.0);
    // How far you can see on each side of the courier.
    round_rect(40, 88, 80, 9, 3, "rgba(18,10,40,0.90)");
    let left = 34 * (80 - look) / 122;
    let right = 34 * (80 + look) / 122;
    round_rect(80 - left, 91.2, left - 1.6, 2.8, 1.2, if look < 0 { "#5ff0d0" } else { "#6b5a9c" });
    round_rect(81.6, 91.2, right - 1.6, 2.8, 1.2, if look > 0 { "#5ff0d0" } else { "#6b5a9c" });
    ell(80, 92.6, 1.7, 1.7, "#ffffff");
}
