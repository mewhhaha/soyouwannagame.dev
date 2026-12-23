namespace vision_cone_lesson;
import stage;
import std;
import math;

var body = CourierTurn {};

const eye_x = 55.0;
const eye_y = 52.0;
const reach = 68.0;
struct Cabinet { x: f64, y: f64, w: f64, h: f64 }
let cabinets = [Cabinet { x: 23, y: 20, w: 20, h: 12 },
                Cabinet { x: 79, y: 46, w: 11, h: 12 },
                Cabinet { x: 71, y: 78, w: 16, h: 12 }];

// Rows of book spines along the front of a case.
fn books(x: f64, y: f64, z: f64, w: f64, seed: f64) {
    let inks = ["#b8433f", "#2f7f86", "#d99a3c", "#5a4d9c", "#4f8a53"];
    let n = (w / 1.5) as i64;
    for i in n {
        let k = scenic_seed(i + seed);
        shape3(BLOCK, x - w / 2 + (i + 0.5) * w / n, y, z + k * 0.7, w / n * 0.86, 1.2, 3 + k * 1.4, inks[(k * 97) as i64 % 5]);
    }
}

fn library(time: f64) {
    shape3(BLOCK, 80, 50, -4, 190, 140, 5, "#3a2430");
    for i in 78 {
        let row = i / 6;
        let x = i % 6 * 30 + 6.0 + row % 2 * 13;
        shape3(BLOCK, x, row * 8 + 2.0, -1, 29.7, 7.8, 2, if scenic_seed(i) < 0.5 { "#a86c50" } else { "#95593f" }, GRAIN);
    }
    shape3(BLOCK, 84, 52, 0.1, 104, 34, 0.4, "#e0ab58");
    shape3(BLOCK, 84, 52, 0.2, 101, 31, 0.5, "#8c2f4a", GRAIN);
    shape3(BLOCK, 84, 52, 0.3, 92, 22, 0.5, "#a33d56", GRAIN);
    // Tall shelves along the back wall and a low rail in front.
    shape3(BLOCK, 80, -3, 9, 180, 8, 18, "#5b3a35", GRAIN);
    for i in 7 {
        let x = 9 + i * 23.6;
        shape3(BLOCK, x, 1.2, 9, 20, 0.8, 15, "#3b2430");
        for k in 2 { books(x, 1.9, 4 + k * 7.0, 18, i * 31.0 + k * 13); }
        shape3(BLOCK, x + 11.8, 1.4, 9, 2, 2, 18, "#7d5242");
    }
    for s in 2 { shape3(BLOCK, s * 170 - 5.0, 50, 5, 8, 120, 10, "#5b3a35", GRAIN); }
    for i in 6 {
        let x = 12 + i % 3 * 68.0;
        let y = 12 + i / 3 * 78.0;
        shape3(DRUM, x, y, 2.4, 6, 6, 5, "#c98552");
        for k in 7 {
            let b = k * 0.9 + 0.3 * sin(time * 0.8 + k);
            shape3(ROCK, x + 2.8 * cos(b), y + 2.8 * sin(b), 7, 6.5, 2.6, 2.4, "#4f9c68", GRAIN, b, 0, 0.5);
        }
    }
    for i in 3 {
        let c = cabinets[i];
        let x = c.x + c.w / 2;
        let y = c.y + c.h / 2;
        shape3(BLOCK, x, y, 6, c.w, c.h, 12, "#6d4334", GRAIN);
        shape3(BLOCK, x, y, 12.2, c.w + 1, c.h + 1, 1, "#d59a5c", GRAIN);
        for k in 2 {
            shape3(BLOCK, x, y + c.h / 2 + 0.2, 3.5 + k * 5.2, c.w - 2, 0.4, 4.6, "#331f29");
            books(x, y + c.h / 2 + 0.4, 3 + k * 5.2, c.w - 3, i * 57.0 + k * 19);
        }
        shape3(BALL, x + 2, y - 1, 14.4, 3.6, 3.6, 3.6, "#5fa9c4", GRAIN);
        shape3(BLOCK, x - 3, y + 1, 13.2, 4.6, 3.4, 1.2, "#c8524d");
    }
}

fn intruder(x: f64, y: f64, yaw: f64, phase: f64) {
    push3(x, y, 0, yaw, 0, 0, 0.95);
    scout3(phase, "#a13a55", "#ff7445", false);
    shape3(ROUND, -4, 0, 7, 3.4, 5.6, 6, "#5c3048");
    shape3(BLOCK, 4, 0, 11.4, 1.2, 6, 1.4, "#ffeb69", NEON);
    pop3();
}

export "vision-cone" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(time, 0, 1.12, 0.99, "#120e22", "#120e22", 80, 47.5, 0, 420);
    let tx = pick3(0, px, py, 2);
    let ty = pick3(1, px, py, 2);
    let target = if hover { atan2(ty - eye_y, tx - eye_x) } else { 0.18 * sin(time * 0.9) };
    let aim = steer_courier(body, time, eye_x, eye_y, 0, 0, target);
    night3(0.44);
    library(time);

    // The view is a torch: a direction, a width and a reach. The cabinets stop it.
    let half = number_control("width", 66) * PI / 360;
    torch3(eye_x, eye_y, 9, aim, half, reach, "#ffe6a4", 1.1);
    if toggle("occlusion") {
        for c in cabinets { wall3(c.x, c.y, c.w, c.h, 13); }
    }
    for s in 2 {
        let a = aim + (s * 2 - 1) * half;
        rod3(eye_x + 8 * cos(a), eye_y + 8 * sin(a), 0.8, eye_x + reach * cos(a), eye_y + reach * sin(a), 0.8, 0.16, "#ffd98a", NEON);
    }

    // Nothing here is drawn unless the torch reaches it.
    unseen3(true);
    let a = time * 0.85;
    intruder(102 + 6 * cos(a), 52 + 23 * sin(a), atan2(23 * cos(a), -6 * sin(a)), time * 6);
    intruder(30 + 4 * sin(time * 0.6), 13.5, if cos(time * 0.6) > 0 { 0.0 } else { PI }, time * 3);
    intruder(97, 86 + 4 * sin(time * 0.5), 2.2 + 0.5 * sin(time * 0.7), 0);
    unseen3(false);

    push3(eye_x, eye_y, 0, aim, 0, 0, 1.05);
    scout3(0, "#3a62b4", "#55afff", true);
    rod3(4, 2.4, 6.4, 8.4, 0.4, 7, 1.1, "#24324c", METAL);
    shape3(BALL, 9, 0.3, 7, 3, 3, 3, "#fffdae", NEON);
    pop3();
    torch3(eye_x, eye_y, 18, 0, PI, 13, "#86c4ff", 0.6);
    finish3();
}
