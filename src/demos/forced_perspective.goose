namespace forced_perspective_lesson;
import stage;
import std;
import math;

// The big picture is what the eye sees. The small one is the same room from the side. Distances
// are along the way the eye looks, so "depth" is how far in front of the eye something is.
let EYE = 2.0;           // eye height above the floor
let C = 0.18;            // how big the box looks on screen: its size divided by its depth
let HELD = 3.6;          // depth the box is held at, close in front of the eye
let U = 2.0;             // scene units for one unit of the room
let LENS = 50.0;         // focal length, in scene units
let LEAN = 0.12;         // the eye looks down a little

// The pointer, the slider or the sweep chooses where the aim lands. u runs from 0 (at the feet) to 1 (far off).
fn aim_amount(time: f64, py: f64, hover: bool) -> f64 {
    if hover { return clamp(1.0 - (py - 24.0) / 58.0, 0.0, 1.0); }
    if toggle("sweep") { return 0.5 - 0.5 * cos(time * 0.6); }
    return number_control("far", 0.7);
}

// The puzzle block: a toy box with a ribbon. It is drawn one unit wide, then scaled.
fn toy(x: f64, y: f64, z: f64, size: f64) {
    push3(x, y, z, 0, 0, 0, size * U);
    shape3(BLOCK, 0, 0, 0.5, 1, 1, 1, "#ff6fa3");
    shape3(BLOCK, 0, 0, 0.5, 0.22, 1.02, 1.02, "#fff1c9");
    shape3(BLOCK, 0, 0, 0.5, 1.02, 0.22, 1.02, "#fff1c9");
    for s in 2 { shape3(BALL, s * 0.3 - 0.15, 0, 1.08, 0.34, 0.2, 0.2, "#ffd23c", 0, 0, 0, (s - 0.5) * 0.9); }
    pop3();
}

// A brass post, one unit tall, and a stool. Their real sizes never change.
fn post(x: f64, y: f64) {
    push3(x, y, 0, 0, 0, 0, U);
    shape3(DRUM, 0, 0, 0.04, 0.42, 0.42, 0.08, "#8a5a2c", METAL);
    rod3(0, 0, 0, 0, 0, 0.94, 0.055, "#ffcf5c", METAL);
    shape3(BALL, 0, 0, 1, 0.2, 0.2, 0.2, "#ffcf5c", METAL);
    pop3();
}
fn stool(x: f64, y: f64) {
    push3(x, y, 0, 0, 0, 0, U);
    for i in 4 { rod3((i % 2) * 0.5 - 0.25, (i / 2) * 0.5 - 0.25, 0, (i % 2) * 0.4 - 0.2, (i / 2) * 0.4 - 0.2, 0.5, 0.05, "#7a4a2c"); }
    shape3(DRUM, 0, 0, 0.58, 0.74, 0.74, 0.2, "#22b6a0");
    pop3();
}

// ---- what the eye sees ----

// The eye stands at the near end of a long gallery, looking away down it.
let NEAR = 60.0;
fn along(depth: f64) -> f64 { NEAR - depth * U }

fn gallery(t: f64) {
    // Floor tiles, two units square.
    shape3(BLOCK, 80, along(14), -0.6, 7.4 * U, 34 * U, 1, "#f4e6cc");
    for r in 15 {
        for c in 4 {
            if (r + c) % 2 == 0 { shape3(BLOCK, 80 + (c * 1.8 - 2.7) * U, along(1 + r * 1.8), -0.55, 1.8 * U, 1.8 * U, 1, "#3f5a78"); }
        }
    }
    for s in 2 {
        let side = s * 2 - 1.0;
        let wall = 80 + side * 3.7 * U;
        shape3(BLOCK, wall, along(14), 1.8 * U, 0.4, 34 * U, 3.7 * U, if s == 0 { "#ffd08a" } else { "#ffc67c" });
        shape3(BLOCK, wall - side * 0.3, along(14), 0.45 * U, 0.4, 34 * U, 0.9 * U, "#2f9aa0");
        shape3(BLOCK, wall - side * 0.4, along(14), 0.95 * U, 0.5, 34 * U, 0.12, "#ffe2a8");
        let inks = ["#4f9cf0", "#ff6f91", "#5fcf8a", "#b07cf5", "#ffd23c"];
        for i in 6 {
            // Paintings, with a lamp over each.
            let y = along(4.4 + i * 4.2 + s * 1.4);
            shape3(BLOCK, wall - side * 0.3, y, 2.1 * U, 0.3, 1.9 * U, 1.4 * U, "#ffcf5c", METAL);
            shape3(BLOCK, wall - side * 0.4, y, 2.1 * U, 0.3, 1.6 * U, 1.1 * U, inks[(i + s * 2) % 5]);
            shape3(BALL, wall - side * 0.5, y + 0.6, 1.95 * U, 0.3, 1.1, 1.1, inks[(i + s * 2 + 2) % 5]);
            shape3(BALL, wall - side * 0.7, y, 3 * U, 0.5, 1.4, 0.4, "#fff3c0", NEON);
        }
    }
    // A glass roof: white beams with the sky and clouds behind.
    for i in 8 { rod3(80 - 3.7 * U, along(2 + i * 3.8), 3.65 * U, 80 + 3.7 * U, along(2 + i * 3.8), 3.65 * U, 0.24, "#ffffff"); }
    rod3(80, along(1), 3.7 * U, 80, along(29), 3.7 * U, 0.2, "#ffffff");
    for i in 7 { shape3(BALL, 40 + i * 14 + 3 * sin(t * 0.1 + i), along(48), 14 + 9 * scenic_seed(i), 17, 5, 5, "#ffffff"); }
    // The far end: an arched door.
    shape3(BLOCK, 80, along(29), 1.8 * U, 7.6 * U, 0.5, 3.7 * U, "#ffb765");
    shape3(BLOCK, 80, along(28.8), 1.2 * U, 1.8 * U, 0.5, 2.4 * U, "#3d2a4a");
    shape3(BALL, 80, along(28.8), 2.4 * U, 1.8 * U, 0.5, 1.4 * U, "#3d2a4a");
    for i in 6 { for s in 2 { post(80 + (s * 2 - 1.0) * 2.5 * U, along(4 + i * 3.0)); } }
    stool(80 + 1.7 * U, along(6.5));
}

// ---- the same room from the side ----

fn side_view(tn: f64, depth: f64, size: f64, t: f64) {
    save();
    // Keep the drawing inside a frame.
    clip_out_quad(-5, -5, 5, -5, 5, 105, -5, 105);
    clip_out_quad(67, -5, 165, -5, 165, 105, 67, 105);
    clip_out_quad(-5, -5, 165, -5, 165, 5, -5, 5);
    clip_out_quad(-5, 33, 165, 33, 165, 105, -5, 105);
    scene3(t, 0, 0.12, 1.7, "#25356e", "#3f59a8", 42, 0, -12, 100000);
    shape3(BLOCK, 20, 0, -0.9, 60, 9, 1.6, "#f4e6cc");
    for i in 9 { shape3(BLOCK, i * 3.6 + 1, 0, -0.8, 1.8, 9.1, 1.6, "#5a78a8"); }
    // The eye: the one looking down the gallery.
    push3(0, 0, 0, 0, 0, 0, 0.32);
    scout3(0, "#3a62d4", "#ffd23c", false);
    pop3();
    let ex = 0.6;
    let ez = EYE * U;
    // The two rays that hold the box, top and bottom.
    for s in 2 {
        let slope = tn + (s - 0.5) * C;
        let reach = min(depth + size * 0.5, 17.0) * U;
        rod3(ex, 2, ez, ex + reach, 2, ez - slope * reach, 0.13, "#ffd23c", NEON);
    }
    let small = C * HELD;
    toy(HELD * U, 0, (EYE - tn * HELD - small / 2) * U, small);
    stool(6.5 * U, -3);
    for i in 5 { post((4 + i * 3.0) * U, -3); }
    toy(depth * U, 0, 0, size);
    finish3();
    restore();
    for i in 2 {
        line_w(5, 5 + i * 28, 67, 5 + i * 28, "#ffffff", 0.9);
        line_w(5 + i * 62, 5, 5 + i * 62, 33, "#ffffff", 0.9);
    }
    round_rect(7, 7, 25, 6.4, 2, "rgba(20,28,74,0.85)");
    label("FROM THE SIDE", 19.5, 8.7, "#ffffff", 2.9, 1);
}

export "forced-perspective" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let u = aim_amount(time, py, hover);
    // The aim is a slope: how far the ray drops for each unit it travels forward.
    let tn = mix_value(0.466, 0.05, u);
    // The box is as far as the ray goes before the box, scaled to look the same, touches the floor.
    let depth = EYE / (tn + C / 2);
    let size = if toggle("scale") { C * depth } else { C * HELD };

    scene3(time, 0, LEAN, 100 / LENS, "#4fa8f5", "#d8f4ff", 80, NEAR - LENS * cos(LEAN), EYE * U - LENS * sin(LEAN), LENS);
    gallery(time);
    toy(80, along(depth), 0, size);
    finish3();

    side_view(tn, depth, size, time);
    round_rect(108, 5, 47, 17, 3, "rgba(20,28,74,0.90)");
    label("SIZE", 112, 7.8, "#ffb0cc", 4.2);
    label("x", 133, 7.8, "#ffffff", 4.2);
    label_number(size / (C * HELD), 1, 151, 7.2, "#ffffff", 5.4, 2);
    label("DISTANCE", 112, 15.2, "#a9d2ff", 4.2);
    label_number(depth, 1, 151, 14.6, "#ffffff", 5.4, 2);
}
