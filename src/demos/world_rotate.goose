namespace world_rotate_lesson;
import stage;
import std;
import math;

// A tiny 3D world of blocks. Play happens on the flat picture the world makes from one side.
// The world is 8 blocks wide (x), 6 deep (z) and 4 tall (y). The camera starts at the low-z side.

let S = 9.0;             // flat view: pixels per block
let FX = 113.0;          // flat view centre
let FY = 50.0;
let K = 5.0;             // plan view: pixels per block
let PX = 33.0;           // plan view centre (the world's centre, block (4, 3))
let PY = 50.0;
let RING = 26.0;         // how far the camera sits from the centre in the plan
let SPEED = 2.2;         // walking speed, blocks per second
let LOOP = 8.0;

// The view: turn the world by `yaw` about its centre, then look from the side with a small
// tilt that only shows while the world is turning.
var cs = 1.0;
var sn = 0.0;
var tilt_cos = 1.0;
var tilt_sin = 0.0;

struct Cube { x: f64, y: f64, z: f64, kind: i64, pillar: bool }

// Three platforms, four blocks above the ground, each held up by one pillar.
// Kind 0 is A, 1 is B, 2 is D. From the front, A and B touch and D is far to the right.
// Seen from the side, B, D and A are in a row.
let CUBES = [
    Cube { 0.0, 3.0, 1.0, 0, false }, Cube { 1.0, 3.0, 1.0, 0, false },
    Cube { 2.0, 3.0, 4.0, 1, false }, Cube { 3.0, 3.0, 4.0, 1, false },
    Cube { 6.0, 3.0, 2.0, 2, false }, Cube { 6.0, 3.0, 3.0, 2, false },
    Cube { 0.0, 0.0, 1.0, 0, true }, Cube { 0.0, 1.0, 1.0, 0, true }, Cube { 0.0, 2.0, 1.0, 0, true },
    Cube { 3.0, 0.0, 4.0, 1, true }, Cube { 3.0, 1.0, 4.0, 1, true }, Cube { 3.0, 2.0, 4.0, 1, true },
    Cube { 6.0, 0.0, 3.0, 2, true }, Cube { 6.0, 1.0, 3.0, 2, true }, Cube { 6.0, 2.0, 3.0, 2, true },
];

fn kind_color(kind: i64) -> const u8[:] {
    if kind == 0 { return "#8ea6ff"; }
    if kind == 1 { return "#ffb35c"; }
    return "#5fd9a6";
}

// Blocks to screen: turn about the centre, then drop the depth (or nearly, mid-turn).
fn view(x: f64, y: f64, z: f64) -> f64, f64, f64 {
    let a = (x - 4.0) * cs + (z - 3.0) * sn;
    let d = (z - 3.0) * cs - (x - 4.0) * sn;
    return FX + a * S, FY - ((y - 2.0) * tilt_cos + d * tilt_sin) * S, d;
}

fn face(x0: f64, y0: f64, z0: f64, x1: f64, y1: f64, z1: f64, x2: f64, y2: f64, z2: f64,
        x3: f64, y3: f64, z3: f64, color: const u8[:], shade: f64) {
    let ax, ay, ad = view(x0, y0, z0);
    let bx, by, bd = view(x1, y1, z1);
    let cx, cy, cd = view(x2, y2, z2);
    let dx, dy, dd = view(x3, y3, z3);
    quad(ax, ay, bx, by, cx, cy, dx, dy, color);
    if shade > 0 {
        opacity(shade);
        quad(ax, ay, bx, by, cx, cy, dx, dy, "#0a0a24");
        opacity(1);
    }
    let edge = "#0a0a2099";
    line(ax, ay, bx, by, edge);
    line(bx, by, cx, cy, edge);
    line(cx, cy, dx, dy, edge);
    line(dx, dy, ax, ay, edge);
}

// A vertical face is drawn when its normal points toward the camera. The darker it faces away, the darker it is.
fn side(c: Cube, nx: f64, nz: f64, extra: f64) {
    let toward = nz * cs - nx * sn;       // how much the normal points away from the camera
    if toward >= -0.001 { return; }
    let shade = 0.5 * (1.0 + toward) + extra;
    let x = c.x + (if nx > 0 { 1.0 } else { 0.0 });
    let z = c.z + (if nz > 0 { 1.0 } else { 0.0 });
    let col = kind_color(c.kind);
    if nx != 0 {
        face(x, c.y, c.z, x, c.y, c.z + 1, x, c.y + 1, c.z + 1, x, c.y + 1, c.z, col, shade);
    } else {
        face(c.x, c.y, z, c.x + 1, c.y, z, c.x + 1, c.y + 1, z, c.x, c.y + 1, z, col, shade);
    }
}

fn draw_cube(c: Cube) {
    let extra = if c.pillar { 0.25 } else { 0.0 };
    side(c, -1.0, 0.0, extra);
    side(c, 1.0, 0.0, extra);
    side(c, 0.0, -1.0, extra);
    side(c, 0.0, 1.0, extra);
    face(c.x, c.y + 1, c.z, c.x + 1, c.y + 1, c.z, c.x + 1, c.y + 1, c.z + 1, c.x, c.y + 1, c.z + 1,
         kind_color(c.kind), if c.pillar { 0.15 } else { 0.0 });
}

fn cube_depth(c: Cube) -> f64 {
    let a, b, d = view(c.x + 0.5, c.y + 0.5, c.z + 0.5);
    return d;
}

fn ease(u: f64) -> f64 { let t = clamp(u, 0.0, 1.0); return t * t * (3.0 - 2.0 * t); }

// The walker's script. Returns its x and z, and the camera yaw. `flat` is the rule that
// throws depth away: with it, the walker crosses wherever the picture is joined up.
fn script(t: f64, flat: bool) -> f64, f64, f64 {
    let walk = 3.0 / SPEED;
    let t1 = 0.4;                      // start of the first walk, in the front view
    let t2 = t1 + walk + 0.4;          // start of the turn
    let t3 = t2 + 1.5 + 0.3;           // start of the second walk, in the side view
    let t4 = t3 + walk + 0.4;          // start of the turn back
    let t5 = t4 + 1.5 + 0.3;           // start of the walk home
    var x = 0.5;
    var z = 1.5;
    var yaw = 0.0;
    if t < t2 {
        x = 0.5 + SPEED * clamp(t - t1, 0.0, walk);
        // Block A ends at x = 2. Past it the walker is on B, three blocks deeper.
        if x >= 2.0 && flat { z = 4.5; }
        if !flat { x = min(x, 1.9); }
    } else if t < t4 {
        x = if flat { 3.5 } else { 1.9 };
        z = if flat { 4.5 } else { 1.5 };
        yaw = 1.5708 * ease((t - t2) / 1.5);
        if t >= t3 && flat {
            // Seen from the side the screen runs along z, so the walker walks along z.
            z = 4.5 - SPEED * clamp(t - t3, 0.0, walk);
            // B, then D (six blocks away in x), then A.
            x = if z >= 4.0 { 3.5 } else if z >= 2.0 { 6.5 } else { 1.5 };
        }
    } else {
        x = if flat { 1.5 } else { 1.9 };
        z = 1.5;
        yaw = 1.5708 * (1.0 - ease((t - t4) / 1.5));
        if t >= t5 { x = x - clamp((t - t5) * SPEED, 0.0, x - 0.5); }
    }
    return x, z, yaw;
}

// A round stand-in with two eyes. (x, y) is where its feet touch.
fn bean(x: f64, y: f64) {
    ell(x, y + 0.3, 3.6, 1.2, "#00000055");
    ell(x, y - 3.6, 3.4, 3.8, "#fff4d6");
    ell(x - 1.2, y - 4.2, 0.6, 0.9, "#2a2450");
    ell(x + 1.2, y - 4.2, 0.6, 0.9, "#2a2450");
    ell(x - 1.6, y - 0.7, 1.2, 0.8, "#fff4d6");
    ell(x + 1.6, y - 0.7, 1.2, 0.8, "#fff4d6");
}

// The truth from above. The camera circles the world; the yellow bar is the flat picture it takes.
fn plan(yaw: f64, wx: f64, wz: f64) {
    opacity(0.6);
    rect(2, 16, 62, 64, "#0b0a24");
    opacity(1);
    box(2, 16, 62, 64, "#ffffff33");
    for c in CUBES[..] {
        if c.y == 3.0 {
            rect(PX + (c.x - 4.0) * K, PY + (c.z - 3.0) * K, K, K, kind_color(c.kind));
            box(PX + (c.x - 4.0) * K, PY + (c.z - 3.0) * K, K, K, "#0a0a2099");
        }
    }
    label("A", PX - 3.0 * K, PY - 2.0 * K - 6.5, "#8ea6ff", 4.5, 1.0);
    label("B", PX - 1.5 * K, PY + 2.0 * K + 1.5, "#ffb35c", 4.5, 1.0);
    label("D", PX + 2.5 * K, PY - 1.0 * K - 6.5, "#5fd9a6", 4.5, 1.0);
    // The camera looks along (-sin, cos). Its picture is a bar at right angles to that.
    let vx = -sin(yaw);
    let vz = cos(yaw);
    let rx = cos(yaw);
    let rz = sin(yaw);
    let cx = PX - RING * vx;
    let cz = PY - RING * vz;
    line(cx - 16 * rx, cz - 16 * rz, cx + 16 * rx, cz + 16 * rz, "#ffd447");
    ell(cx - 3 * vx, cz - 3 * vz, 1.8, 1.8, "#ffd447");
    // Rays run straight to the picture, whatever the depth. A's end and B's start meet there.
    let ends = [2.0, 1.5, 2.0, 4.5];
    for i in 2 {
        let ex = PX + (ends[i * 2] - 4.0) * K;
        let ez = PY + (ends[i * 2 + 1] - 3.0) * K;
        let t = (ex - cx) * vx + (ez - cz) * vz;
        let col = if i == 0 { "#8ea6ff" } else { "#ffb35c" };
        line(ex, ez, ex - t * vx, ez - t * vz, col, 1.5, 1.5);
        ell(ex - t * vx, ez - t * vz, 1.1, 1.1, col);
    }
    let sx = PX + (wx - 4.0) * K;
    let sz = PY + (wz - 3.0) * K;
    ell(sx, sz, 1.6, 1.6, "#ffffff");
}

export "world-rotate" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let flat = toggle("flat");
    let show_plan = toggle("plan");
    let wx, wz, yaw = script(time % LOOP, flat);
    cs = cos(yaw);
    sn = sin(yaw);
    let pitch = 0.3 * sin(2.0 * yaw);
    tilt_cos = cos(pitch);
    tilt_sin = sin(pitch);

    rect(0, 0, 160, 100, "#171640");
    rect(68, 16, 90, 64, "#0f0f30");
    box(68, 16, 90, 64, "#ffffff22");

    // Far blocks first.
    var order = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14];
    for i in 15 {
        for j in 14 {
            if cube_depth(CUBES[order[j]]) < cube_depth(CUBES[order[j + 1]]) {
                let tmp = order[j];
                order[j] = order[j + 1];
                order[j + 1] = tmp;
            }
        }
    }
    for i in 15 { draw_cube(CUBES[order[i]]); }

    let sx, sy, sd = view(wx, 4.0, wz);
    bean(sx, sy);

    if show_plan { plan(yaw, wx, wz); }
    label("From above", 33, 8, "#ffffffcc", 4.5, 1.0);
    label("What you play", 113, 8, "#ffffffcc", 4.5, 1.0);
    if !flat && time % LOOP < 3.0 {
        label("Blocked: B is 3 deeper", 113, 86, "#ff7a7a", 4.5, 1.0);
    } else if yaw < 0.1 || yaw > 1.47 {
        label(if yaw < 0.1 { "Front: A meets B" } else { "Side: B, D, A in a row" }, 113, 86, "#ffffffcc", 4.5, 1.0);
    }
}
