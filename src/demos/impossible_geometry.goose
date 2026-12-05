namespace impossible_geometry_lesson;
import stage;
import std;
import math;

let S = 7.0;             // screen pixels per world unit
let CX = 68.0;           // where world (0, 0, 0) lands on the stage
let CY = 50.0;
let SPEED = 2.4;         // walking speed, units per second
let LIFT = 3.0;          // walkway B is 3 units nearer, in x and z, and 3 higher than where A ends

// The view is a plain turn of the world about the vertical axis, then a fixed isometric
// projection. `turned` is how far the camera has left the one angle where A and B line up.
var turned = 0.0;
var turn_cos = 1.0;
var turn_sin = 0.0;

fn project(x: f64, y: f64, z: f64) -> f64, f64 {
    let u = x * turn_cos - z * turn_sin;
    let v = x * turn_sin + z * turn_cos;
    // Screen x is u - v, screen y is (u + v) / 2 - y. Moving by (1, 1, 1) changes neither.
    return CX + (u - v) * S, CY + ((u + v) * 0.5 - y) * S;
}

struct Block { x0: f64, y0: f64, z0: f64, x1: f64, y1: f64, z1: f64, far: bool }

// Walkway A is the sand-coloured one. Walkway B is the coral one: three units higher and
// three units nearer the camera along both ground axes, so it ends where A seems to end.
let BLOCKS = [
    Block { -6.0, -5.0, -1.3, -4.5, 0.0, 1.3, false },     // tower A
    Block { -4.5, -0.35, -0.5, 0.5, 0.0, 0.5, false },     // walkway A
    Block { 2.0, -2.0, -6.2, 4.0, 3.0, -4.0, true },       // tower B
    Block { 2.65, 2.65, -4.2, 3.35, 3.0, 3.5, true },      // walkway B
];

fn box_depth(b: Block) -> f64 {
    // Larger means nearer the camera: the sum of the turned ground axes and the height.
    let x = (b.x0 + b.x1) * 0.5;
    let z = (b.z0 + b.z1) * 0.5;
    let y = (b.y0 + b.y1) * 0.5;
    return (x * turn_cos - z * turn_sin) + (x * turn_sin + z * turn_cos) + y;
}

fn corner_quad(x0: f64, y0: f64, z0: f64, x1: f64, y1: f64, z1: f64, x2: f64, y2: f64, z2: f64,
               x3: f64, y3: f64, z3: f64, color: const u8[:]) {
    let ax, ay = project(x0, y0, z0);
    let bx, by = project(x1, y1, z1);
    let cx, cy = project(x2, y2, z2);
    let dx, dy = project(x3, y3, z3);
    quad(ax, ay, bx, by, cx, cy, dx, dy, color);
}

fn draw_block(b: Block) {
    let top = if b.far { "#ff9a8a" } else { "#f4dfae" };
    let lit = if b.far { "#d9685f" } else { "#cfa86e" };
    let dark = if b.far { "#a84350" } else { "#9c7647" };
    // Right face (x = x1), left face (z = z1), top.
    corner_quad(b.x1, b.y0, b.z0, b.x1, b.y0, b.z1, b.x1, b.y1, b.z1, b.x1, b.y1, b.z0, dark);
    corner_quad(b.x0, b.y0, b.z1, b.x1, b.y0, b.z1, b.x1, b.y1, b.z1, b.x0, b.y1, b.z1, lit);
    corner_quad(b.x0, b.y1, b.z0, b.x1, b.y1, b.z0, b.x1, b.y1, b.z1, b.x0, b.y1, b.z1, top);
}

// Where the walker is `t` seconds into the loop: along A, a hop onto B, to the end, and back.
// The last number is 1 just after a hop and fades to 0, to mark where the walker landed.
fn walker(t: f64) -> f64, f64, f64, f64 {
    let len_a = 5.2 / SPEED;
    let len_b = 7.7 / SPEED;
    let forward = len_a + len_b;
    let pause = 0.6;
    let u = t % (2 * (forward + pause));
    var f = 0.0;
    var age = u - len_a;
    if u < forward {
        f = u;
    } else if u < forward + pause {
        f = forward;
    } else {
        f = max(0.0, forward - (u - forward - pause));
        age = u - (forward + pause + len_b);
    }
    var hop = 0.0;
    if age >= 0 && age < 0.5 { hop = 1.0 - age / 0.5; }
    if f < len_a {
        return -5.2 + SPEED * f, 0.0, 0.0, hop;
    }
    return 3.0, LIFT, LIFT - SPEED * (f - len_a), hop;
}

fn pawn(x: f64, y: f64, lit: f64) {
    ell(x, y + 0.5, 2.4, 1.0, "#00000066");
    quad(x - 2.2, y, x + 2.2, y, x + 0.9, y - 5.2, x - 0.9, y - 5.2, "#f6f1e4");
    ell(x, y - 6.6, 1.8, 1.8, "#f6f1e4");
    rect(x - 2.0, y - 4.6, 4.0, 1.0, "#6a5acd");
    if lit > 0 {
        opacity(lit);
        ring(x, y - 3.0, 9.0 - 6.0 * lit, "#ffffff");
        opacity(1);
    }
}

// The real layout seen from above: where the two walkways are in the world, however the camera looks.
fn plan(wx: f64, wz: f64, eye: f64) {
    let ox = 118.0;
    let oy = 60.0;
    let k = 3.5;
    opacity(0.55);
    rect(ox, oy, 38, 38, "#0b0a20");
    opacity(1);
    box(ox, oy, 38, 38, "#ffffff44");
    // plan (x, z) -> stage
    let a0 = ox + (-6.0 + 6.5) * k;
    let a1 = ox + (0.5 + 6.5) * k;
    let az0 = oy + (-0.5 + 6.5) * k;
    rect(a0, az0, a1 - a0, 1.0 * k, "#f4dfae");
    let bx0 = ox + (2.65 + 6.5) * k;
    let bz0 = oy + (-4.2 + 6.5) * k;
    rect(bx0, bz0, 0.7 * k, 7.7 * k, "#ff9a8a");
    // the link: only the walker's rule connects these two spots
    line(ox + 7.0 * k, oy + 6.5 * k, ox + 9.5 * k, oy + 9.5 * k, "#ffffff", 1.5, 1.5);
    ell(ox + (wx + 6.5) * k, oy + (wz + 6.5) * k, 1.4, 1.4, "#ffffff");
    // the eye: it sits on the +x +z side, and turns with the camera
    let ex = ox + 19.0 + 12.0 * cos(eye);
    let ez = oy + 19.0 + 12.0 * sin(eye);
    line(ex, ez, ex - 5.0 * cos(eye), ez - 5.0 * sin(eye), "#ffd447");
    ell(ex, ez, 1.8, 1.8, "#ffd447");
    label("Real layout", ox + 19.0, oy - 6.5, "#ffffffcc", 4.0, 1.0);
}

export "impossible-geometry" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let turn_on = toggle("turn");
    let show_plan = toggle("plan");
    let goal = if turn_on { -0.4 } else { 0.0 };
    if time < 0.05 { turned = goal; }
    turned = turned + (goal - turned) * min(1.0, 7.0 * min(dt, 0.1));
    turn_cos = cos(turned);
    turn_sin = sin(turned);

    rect(0, 0, 160, 100, "#1c1b3a");
    rect(0, 62, 160, 38, "#22204a");

    // Draw far blocks first, so nearer blocks cover them.
    var order = [0, 1, 2, 3];
    for i in 4 {
        for j in 3 {
            if box_depth(BLOCKS[order[j]]) > box_depth(BLOCKS[order[j + 1]]) {
                let tmp = order[j];
                order[j] = order[j + 1];
                order[j + 1] = tmp;
            }
        }
    }
    for i in 4 { draw_block(BLOCKS[order[i]]); }

    let wx, wy, wz, hop = walker(time);
    let sx, sy = project(wx, wy, wz);
    pawn(sx, sy, hop);

    if show_plan { plan(wx, wz, 0.7854 - turned); }
    if abs(turned) < 0.08 {
        label("Looks connected", 6, 6, "#f4dfae", 5.0);
    } else {
        label("Not connected", 6, 6, "#ff9a8a", 5.0);
    }
}
