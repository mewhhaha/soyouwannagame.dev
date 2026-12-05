namespace forced_perspective_lesson;
import stage;
import std;
import math;

// Left: the room from the side. Right: what the eye sees. Distances are in world units
// along the way the eye looks, so "depth" is how far in front of the eye something is.
let EYE = 2.0;           // eye height above the floor
let C = 0.18;            // how big the box looks on screen: its size divided by its depth
let HELD = 3.6;         // depth the box is held at, close in front of the eye
let K = 4.4;             // side view: pixels per unit
let DX = 6.0;            // side view: where the eye is
let FLOOR_Y = 66.0;      // side view: the floor line
let F = 100.0;           // first person: focal length in pixels
let CX = 120.0;          // first person: screen centre
let HORIZON = 30.0;

let PINK = "#ff6fa8";
let PINK_TOP = "#ffa6cb";
let PINK_SIDE = "#d4487f";

fn lerp(a: f64, b: f64, t: f64) -> f64 { return a + (b - a) * t; }

// The pointer, the slider or the sweep chooses where the aim lands. u runs from 0 (at the feet) to 1 (far off).
fn aim_amount(time: f64, py: f64, hover: bool) -> f64 {
    if hover { return clamp(1.0 - (py - 24.0) / 58.0, 0.0, 1.0); }
    if toggle("sweep") { return 0.5 - 0.5 * cos(time * 0.6); }
    return number_control("far", 0.7);
}

// Side view of a square box of side `size` whose floor contact is at depth `x`.
fn side_box(depth: f64, bottom: f64, size: f64, fill: const u8[:], dashed: bool) {
    let x = DX + (depth - size / 2) * K;
    let y = FLOOR_Y - (bottom + size) * K;
    if dashed {
        dash_box(x, y, size * K, size * K, fill, 1.5);
    } else {
        rect(x, y, size * K, size * K, fill);
        box(x, y, size * K, size * K, "#0a0a24");
    }
}

fn side_view(tn: f64, depth: f64, size: f64, scale_on: bool) {
    opacity(0.6);
    rect(2, 16, 76, 76, "#0b0a24");
    opacity(1);
    box(2, 16, 76, 76, "#ffffff33");
    let eye_y = FLOOR_Y - EYE * K;
    rect(3, FLOOR_Y, 74, 91 - FLOOR_Y, "#1d1c4a");
    line(3, FLOOR_Y, 77, FLOOR_Y, "#8a88c8");
    // Straight ahead, and the two rays that touch the top and the bottom of the box.
    line(DX, eye_y, 77, eye_y, "#ffffff44", 1.5, 2.0);
    let top_slope = tn - C / 2;
    let bottom_slope = tn + C / 2;
    // The rays stop where the box meets the floor.
    let reach = depth * K;
    opacity(0.18);
    quad(DX, eye_y, DX + reach, eye_y + top_slope * reach, DX + reach, eye_y + bottom_slope * reach, DX, eye_y, "#ffd447");
    opacity(1);
    line(DX, eye_y, DX + reach, eye_y + top_slope * reach, "#ffd447");
    line(DX, eye_y, DX + reach, eye_y + bottom_slope * reach, "#ffd447");
    // The box as held, close to the eye, on the same rays.
    let held_size = C * HELD;
    side_box(HELD, EYE - tn * HELD - held_size / 2, held_size, "#fff4d6", false);
    label("held", DX + HELD * K + 3, FLOOR_Y - (EYE - tn * HELD) * K - 9, "#fff4d6", 4.0, 1.0);
    // The box once it is placed on the floor, and the stool it is compared with.
    side_box(6.5, 0.0, 0.7, "#6fd6c4", false);
    side_box(depth, 0.0, size, PINK, false);
    ell(DX, eye_y, 2.4, 2.4, "#fff4d6");
    ell(DX + 0.6, eye_y, 1.0, 1.0, "#1c1b3a");
    label("Side view", 40, 8, "#ffffffcc", 4.5, 1.0);
    label("scale", 6, 20, "#ffffffaa", 4.0);
    label_number(size / (C * HELD), 1, 31, 20, "#ffffff", 4.0);
    label("depth", 6, 26, "#ffffffaa", 4.0);
    label_number(depth, 0, 31, 26, "#ffffff", 4.0);
}

fn ground_x(lateral: f64, depth: f64) -> f64 { return CX + F * lateral / depth; }
fn ground_y(height: f64, depth: f64) -> f64 { return HORIZON + F * (EYE - height) / depth; }

fn post(lateral: f64, depth: f64) {
    let x = ground_x(lateral, depth);
    let w = max(1.0, F * 0.25 / depth);
    let y0 = ground_y(0.0, depth);
    let y1 = ground_y(1.0, depth);
    rect(x - w / 2, y1, w, y0 - y1, "#7e84d9");
}

fn stool(lateral: f64, depth: f64) {
    let x0 = ground_x(lateral - 0.35, depth);
    let x1 = ground_x(lateral + 0.35, depth);
    let y0 = ground_y(0.0, depth);
    let y1 = ground_y(0.7, depth);
    rect(x0, y1, x1 - x0, y0 - y1, "#6fd6c4");
    rect(x0, y1, x1 - x0, 2, "#a6f0e2");
    box(x0, y1, x1 - x0, y0 - y1, "#0a0a24");
}

fn first_person(tn: f64, depth: f64, size: f64) {
    // Sky and floor.
    rect(82, 16, 76, 76, "#2a2d6e");
    rect(82, HORIZON, 76, 92 - HORIZON, "#262a5c");
    // Floor tiles: lines that run into the distance, and lines across at each depth.
    let bottom = 92.0;
    let bottom_depth = F * EYE / (bottom - HORIZON);
    for i in 11 {
        let lat = (i - 5) * 1.0;
        let span = F * lat / bottom_depth;
        let t = if abs(span) > 38.0 { 38.0 / abs(span) } else { 1.0 };
        line(CX, HORIZON, CX + span * t, HORIZON + (bottom - HORIZON) * t, "#4a4fa0");
    }
    var z = bottom_depth;
    for i in 14 {
        let y = ground_y(0.0, z);
        if y > HORIZON + 0.5 { line(82, y, 158, y, "#4a4fa0"); }
        z = z * 1.3;
    }
    rect(82, HORIZON - 0.5, 76, 1, "#8f95ff");
    // Posts that stand 1 unit tall, to judge the size against.
    for i in 6 {
        let d = 6.0 * pow(1.3, i * 1.0 + 1.0);
        post(-3.0, d);
        post(3.0, d);
    }
    // A stool 0.7 units tall. A box deeper than the stool is drawn behind it.
    let stool_depth = 6.5;
    if depth <= stool_depth { stool(1.2, stool_depth); }
    // The box. Its base sits on the floor at its depth.
    let size_px = F * size / depth;
    let bx = CX - size_px / 2;
    let by = ground_y(0.0, depth) - size_px;
    ell(CX, by + size_px, size_px * 0.62, max(1.0, size_px * 0.14), "#00000066");
    // The top face is a thin slanted strip, since the eye is above a small box.
    if EYE > size {
        let t = size_px * 0.22;
        quad(bx, by, bx + size_px, by, bx + size_px - t * 0.6, by - t, bx + t * 0.6, by - t, PINK_TOP);
    }
    rect(bx, by, size_px, size_px, PINK);
    rect(bx + size_px * 0.43, by, size_px * 0.14, size_px, "#fff4d6");
    box(bx, by, size_px, size_px, "#0a0a24");
    if depth > stool_depth { stool(1.2, stool_depth); }
    label("First person", 120, 8, "#ffffffcc", 4.5, 1.0);
    if toggle("scale") {
        label("Same size on screen", 120, 94, "#ffd447", 4.0, 1.0);
    } else {
        label("Smaller the farther it goes", 120, 94, "#ff7a7a", 4.0, 1.0);
    }
}

export "forced-perspective" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let scale_on = toggle("scale");
    let u = aim_amount(time, py, hover);
    // The aim is a slope: how far the ray drops for each unit it travels forward.
    let tn = lerp(0.466, 0.05, u);
    // The box is as far as the ray goes before the box, scaled to look the same, touches the floor.
    let depth = EYE / (tn + C / 2);
    let size = if scale_on { C * depth } else { C * HELD };

    rect(0, 0, 160, 100, "#171640");
    side_view(tn, depth, size, scale_on);
    first_person(tn, depth, size);
}
