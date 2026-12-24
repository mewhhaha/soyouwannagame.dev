namespace world_rotate_lesson;
import stage;
import std;
import math;

// A tiny 3D world of blocks. Play happens on the flat picture the world makes from one side.
// The world is 8 blocks wide (x), 6 deep (z) and 4 tall (y). The camera starts at the low-z side.

let S = 12.5;            // one block in the scene
let K = 4.0;             // plan view: pixels per block
let PX = 27.0;           // plan view centre (the world's centre, block (4, 3))
let PY = 70.0;
let RING = 17.0;         // how far the camera sits from the centre in the plan
let SPEED = 2.2;         // walking speed, blocks per second
let LOOP = 8.0;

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

let PAINT_LIGHT = ["#9cbcff", "#ffc270", "#7af0b8"];
let PAINT_DARK = ["#7298ff", "#ffa040", "#46d898"];

// Block coordinates to scene coordinates. Depth runs away from the front camera.
fn at_x(x: f64) -> f64 { (x - 4.0) * S }
fn at_y(z: f64) -> f64 { (3.0 - z) * S }
fn at_z(y: f64) -> f64 { y * S }

fn stone(c: Cube, t: f64) {
    push3(at_x(c.x + 0.5), at_y(c.z + 0.5), at_z(c.y + 0.5));
    let inset = if c.pillar { 0.6 } else { 0.0 };
    shape3(BLOCK, 0, 0, 0, S - inset, S - inset, S, if c.pillar { PAINT_DARK[c.kind] } else { PAINT_LIGHT[c.kind] });
    for q in 4 {
        // The same carving on every side, so the block reads from any camera.
        push3(0, 0, 0, q * PI / 2);
        shape3(BLOCK, 0, S / 2 - 0.2, -1, S * 0.62, 1, S * 0.5, if c.pillar { PAINT_LIGHT[c.kind] } else { PAINT_DARK[c.kind] });
        if c.pillar { shape3(BLOCK, 0, S / 2 + 0.2, -1, 2.4, 1, 2.4, "#ffe27a", METAL); }
        else {
            shape3(BLOCK, 0, S / 2 + 0.2, -1.4, 2, 1, 4.4, "#ffe27a", METAL);
            shape3(BLOCK, 0, S / 2 + 0.2, -0.4, 4.4, 1, 1.6, "#ffe27a", METAL);
            // Turf hanging over the edge.
            for k in 4 { shape3(BLOCK, (k - 1.5) * S / 4, S / 2 + 0.3, S / 2 - 1.8 - (k * 7 + c.x as i64 + q) % 3 * 0.7, S / 4, 1.2, 3.4, if k % 2 == 0 { "#5fd35a" } else { "#4cbf50" }); }
        }
        pop3();
    }
    if !c.pillar { shape3(BLOCK, 0, 0, S / 2 + 0.4, S + 1.2, S + 1.2, 1.4, "#76e066", GRAIN); }
    pop3();
}

fn islands(t: f64) {
    for c in CUBES[..] {
        stone(c, t);
        // Each pillar stands on its own floating rock.
        if c.pillar && c.y == 0 {
            push3(at_x(c.x + 0.5), at_y(c.z + 0.5), 0);
            shape3(ROUND, 0, 0, -1.6, S * 1.7, S * 1.7, 3.6, "#76e066", GRAIN);
            for k in 3 { shape3(ROCK, 0, 0, -6 - k * 6, S * (1.65 - k * 0.42), S * (1.65 - k * 0.42), 9, if k % 2 == 0 { "#b98d76" } else { "#a67c68" }, GRAIN, k); }
            for k in 3 { shape3(ROCK, S * 0.7 * cos(k * 2.1 + c.x), S * 0.7 * sin(k * 2.1 + c.x), 1.2, 2.6, 2.6, 2.2, if k == 1 { "#ff8fc0" } else { "#ffe27a" }); }
            pop3();
        }
    }
    // Flowers and a small tree on the platforms.
    pine3(at_x(0.3), at_y(1.75), at_z(4), 0.55);
    shape3(ROCK, at_x(2.3), at_y(4.7), at_z(4) + 1.6, 2, 2, 2, "#ff8fc0");
    shape3(ROCK, at_x(6.8), at_y(3.7), at_z(4) + 1.6, 2, 2, 2, "#ffffff");
    // The golden cube floats over D.
    push3(at_x(6.5), at_y(2.5), at_z(5.1) + 1.5 * sin(t * 3), t * 1.4, 0.6, 0.6);
    shape3(BLOCK, 0, 0, 0, 5, 5, 5, "#ffd23c", NEON);
    pop3();
    // Clouds behind, so the turn is easy to see. None stands where the camera would look through it.
    for i in 13 {
        let a = 2.5 + i * 0.24 + 0.05 * sin(t * 0.3 + i);
        let r = 88 + 44 * scenic_seed(i);
        let z = -14 + 84 * scenic_seed(i + 20);
        for k in 3 { shape3(BALL, r * cos(a) + (k - 1.0) * 9 * sin(a), r * sin(a) - (k - 1.0) * 9 * cos(a), z, 15 - 4 * abs(k - 1.0), 15 - 4 * abs(k - 1.0), 8, "#ffffff"); }
    }
}

// The walker: a white robot with a red hat. It always turns its face to the camera.
fn walker(x: f64, z: f64, yaw: f64, facing: f64, moving: bool, t: f64) {
    push3(at_x(x), at_y(z), at_z(4) + 1, -yaw - facing * 0.6, 0, 0, 1.05);
    bot3(if moving { t * 13 } else { 0.0 }, "#ffffff");
    push3(0, 0, 15.6, 0, 0.1);
    shape3(DRUM, 0, 0, 0, 6, 6, 4.4, "#e8304a");
    rod3(0, 0, 2.2, 2.6, 1.4, 2, 0.3, "#ffd23c");
    shape3(BALL, 2.8, 1.6, 0.6, 1.2, 1.2, 2.2, "#ffd23c");
    pop3();
    pop3();
}

// The truth from above. The camera circles the world; the yellow bar is the flat picture it takes.
fn plan(yaw: f64, wx: f64, wz: f64) {
    round_rect(3, 44, 48, 53, 4, "rgba(24,40,96,0.90)");
    label("FROM ABOVE", PX, 47, "#bfe0ff", 3.8, 1);
    for c in CUBES[..] {
        if c.y == 3.0 {
            round_rect(PX + (c.x - 4.0) * K + 0.2, PY + (3.0 - c.z - 1) * K + 0.2, K - 0.4, K - 0.4, 0.8, PAINT_LIGHT[c.kind]);
        }
    }
    label("A", PX - 3.0 * K, PY + 2.2 * K, "#a9c5ff", 4.2, 1);
    label("B", PX - 1.0 * K, PY - 3.4 * K, "#ffc98a", 4.2, 1);
    label("D", PX + 2.5 * K, PY - 2.7 * K, "#8df0c0", 4.2, 1);

    // The camera looks along (-sin, -cos) here. Its picture is a bar at right angles to that.
    let vx = -sin(yaw);
    let vy = -cos(yaw);
    let rx = cos(yaw);
    let ry = -sin(yaw);
    let cx = PX - RING * vx;
    let cy = PY - RING * vy;
    line_w(cx - 13 * rx, cy - 13 * ry, cx + 13 * rx, cy + 13 * ry, "#ffd23c", 1.4);
    ell(cx - 3 * vx, cy - 3 * vy, 1.8, 1.8, "#ffd23c");

    // Rays run straight to the picture, whatever the depth. A's end and B's start meet there.
    let ends = [2.0, 1.5, 2.0, 4.5];
    for i in 2 {
        let ex = PX + (ends[i * 2] - 4.0) * K;
        let ey = PY + (3.0 - ends[i * 2 + 1]) * K;
        let t = (ex - cx) * vx + (ey - cy) * vy;
        let c = if i == 0 { "#a9c5ff" } else { "#ffc98a" };
        line_w(ex, ey, ex - t * vx, ey - t * vy, c, 0.7, 1.4, 1.4);
        ell(ex - t * vx, ey - t * vy, 1.2, 1.2, c);
    }
    ell(PX + (wx - 4.0) * K, PY + (3.0 - wz) * K, 1.7, 1.7, "#ffffff");
    ell(PX + (wx - 4.0) * K, PY + (3.0 - wz) * K, 0.9, 0.9, "#e8304a");
}

export "world-rotate" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let flat = toggle("flat");
    let show_plan = toggle("plan");
    let lt = time % LOOP;
    let wx, wz, yaw = script(lt, flat);
    let nx, nz, nyaw = script((lt + 0.05) % LOOP, flat);
    let dx = nx - wx;
    let dz = nz - wz;
    let moving = hypot(dx, dz) > 0.01 && abs(nyaw - yaw) < 0.01;
    let facing = if dx * cos(yaw) + dz * sin(yaw) < -0.005 { -1.0 } else { 1.0 };

    // The lens is so far away that near and far blocks come out the same size.
    // The camera tilts down only in the middle of a turn, to show the depth it is hiding.
    let aside = if show_plan { -18.0 } else { 0.0 };
    scene3(time, yaw, 0.55 * sin(2 * yaw), 0.92, "#3f9cf2", "#d2f3ff", aside * cos(yaw), -aside * sin(yaw), 32, 100000);
    islands(time);
    walker(wx, wz, yaw, facing, moving, time);
    finish3();

    if show_plan { plan(yaw, wx, wz); }

    let still = yaw < 0.1 || yaw > 1.47;
    if !flat && lt < 3.0 {
        round_rect(3, 3, 69, 9.4, 3, "rgba(170,28,56,0.94)");
        label("BLOCKED: B IS 3 DEEPER", 37.5, 5.7, "#ffffff", 4.2, 1);
    } else if still {
        round_rect(3, 3, 69, 9.4, 3, "rgba(24,40,96,0.90)");
        label(if yaw < 0.1 { "FRONT: A MEETS B" } else { "SIDE: B, D, A IN A ROW" }, 37.5, 5.7, "#ffffff", 4.2, 1);
    }
}
