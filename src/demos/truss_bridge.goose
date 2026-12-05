namespace truss_bridge_lesson;
import stage;
import std;
import math;

// A truss bridge is joints and beams. A beam is a spring between two joints: when the joints
// are further apart than the beam's own length it pulls them together (tension), and when
// they are closer it pushes them apart (compression). Its stress is how far it is stretched
// or squeezed, as a fraction of its length. Colour the beam by that number, and when it goes
// past the beam's limit, snap it. Whatever it was holding up is now held by the rest.

let STEP = 1.0 / 600.0;  // springs this stiff need small steps
let LOOP = 18.0;
let LEFT = 36.0;         // the cliffs: the bridge spans from x = 36 to x = 124
let DECK = 62.0;
let TOP = 46.0;
let PANEL = 11.0;
let NODES = 16;
let MAXB = 32;
let STIFF = 90000.0;     // force for a beam stretched by its whole length
let MASS = 1.0;
let GRAV = 120.0;
let LIMIT = 0.075;       // a beam snaps when stretched or squeezed by this fraction of its length
let TRUCK = 2400.0;      // the weight of the truck, in force units
let SPEED = 14.0;        // how fast the truck drives

var nx: f64[16] = [0.0; 16];
var ny: f64[16] = [0.0; 16];
var vx: f64[16] = [0.0; 16];
var vy: f64[16] = [0.0; 16];
var fx: f64[16] = [0.0; 16];
var fy: f64[16] = [0.0; 16];
var fixed: u8[16] = [0; 16];

var ba: i64[32] = [0; 32];
var bb: i64[32] = [0; 32];
var rest: f64[32] = [0.0; 32];
var alive: u8[32] = [0; 32];
var strain: f64[32] = [0.0; 32];
var beams = 0;

var tick = 0;
var ready = false;
var last_strong = true;
var load = 1.0;
var truck_fall = false;
var truck_y = 0.0;
var truck_vy = 0.0;
var truck_x = 0.0;

fn add_beam(a: i64, b: i64) {
    ba[beams] = a;
    bb[beams] = b;
    rest[beams] = hypot(nx[a] - nx[b], ny[a] - ny[b]);
    alive[beams] = 1;
    beams += 1;
}

// Joints 0 to 8 run along the road, 9 to 15 along the top. Joint 8 + i is the one above road joint i.
fn build(strong: bool) {
    for i in 9 {
        nx[i] = LEFT + PANEL * i;
        ny[i] = DECK;
        fixed[i] = if i == 0 || i == 8 { 1 } else { 0 };
    }
    for i in 1..8 {
        nx[8 + i] = LEFT + PANEL * i;
        ny[8 + i] = TOP;
        fixed[8 + i] = 0;
    }
    for i in NODES {
        vx[i] = 0.0;
        vy[i] = 0.0;
    }
    beams = 0;
    // The road, the top, and the posts between them.
    for i in 8 { add_beam(i, i + 1); }
    for i in 1..7 { add_beam(8 + i, 9 + i); }
    for i in 1..8 { add_beam(i, 8 + i); }
    // The ends lean in to the first top joints.
    add_beam(0, 9);
    add_beam(8, 15);
    // Diagonals, leaning toward the middle. These are what keep a bridge from folding sideways.
    add_beam(9, 2);
    add_beam(10, 3);
    add_beam(15, 6);
    add_beam(14, 5);
    add_beam(11, 4);
    if strong { add_beam(13, 4); }
    tick = 0;
    truck_fall = false;
    truck_y = 0.0;
    truck_vy = 0.0;
}

fn truck_at(t: f64) -> f64 { return 12.0 + SPEED * (t - 1.0); }

// Height of the road at x, from the joints along it.
fn road_y(x: f64) -> f64 {
    let f = clamp((x - LEFT) / PANEL, 0.0, 7.999);
    let k = floor(f) as i64;
    let u = f - k;
    return ny[k] * (1.0 - u) + ny[k + 1] * u;
}

fn step_world(t: f64) {
    for i in NODES {
        fx[i] = 0.0;
        fy[i] = MASS * GRAV;
    }
    // The truck presses on the two road joints under it, more on the nearer one.
    let tx = truck_at(t);
    truck_x = tx;
    if !truck_fall && tx > LEFT && tx < LEFT + 8 * PANEL {
        let f = (tx - LEFT) / PANEL;
        let k = floor(f) as i64;
        let u = f - k;
        // The truck falls once the road beneath it has snapped.
        var road_ok = false;
        for b in beams {
            if alive[b] == 1 && ba[b] == k && bb[b] == k + 1 { road_ok = true; }
        }
        if road_ok {
            fy[k] = fy[k] + TRUCK * load * (1.0 - u);
            fy[k + 1] = fy[k + 1] + TRUCK * load * u;
            truck_y = road_y(tx);
        } else {
            truck_fall = true;
            truck_vy = 0.0;
        }
    }
    if truck_fall {
        truck_vy += GRAV * STEP;
        truck_y += truck_vy * STEP;
    }
    // Every beam: pull or push its two joints, and soak up some of their motion along the beam.
    for b in beams {
        if alive[b] == 0 { continue; }
        let a = ba[b];
        let c = bb[b];
        let dx = nx[c] - nx[a];
        let dy = ny[c] - ny[a];
        let len = max(hypot(dx, dy), 0.0001);
        let s = (len - rest[b]) / rest[b];
        strain[b] = s;
        if abs(s) > LIMIT {
            alive[b] = 0;
            continue;
        }
        let ux = dx / len;
        let uy = dy / len;
        let along = (vx[c] - vx[a]) * ux + (vy[c] - vy[a]) * uy;
        let force = STIFF * s + 60.0 * along;
        fx[a] = fx[a] + ux * force;
        fy[a] = fy[a] + uy * force;
        fx[c] = fx[c] - ux * force;
        fy[c] = fy[c] - uy * force;
    }
    for i in NODES {
        if fixed[i] == 1 { continue; }
        vx[i] = (vx[i] + fx[i] / MASS * STEP) * 0.998;
        vy[i] = (vy[i] + fy[i] / MASS * STEP) * 0.998;
        nx[i] = nx[i] + vx[i] * STEP;
        ny[i] = ny[i] + vy[i] * STEP;
    }
    tick += 1;
}

// A beam as a thin quad, so it can be coloured and drawn at any angle.
fn beam_quad(x0: f64, y0: f64, x1: f64, y1: f64, half: f64, color: const u8[:]) {
    let dx = x1 - x0;
    let dy = y1 - y0;
    let len = max(hypot(dx, dy), 0.0001);
    let ox = -dy / len * half;
    let oy = dx / len * half;
    quad(x0 + ox, y0 + oy, x1 + ox, y1 + oy, x1 - ox, y1 - oy, x0 - ox, y0 - oy, color);
}

fn draw_beams(colours: bool) {
    for b in beams {
        if alive[b] == 0 { continue; }
        let a = ba[b];
        let c = bb[b];
        let road = ny[a] > DECK - 3 && ny[c] > DECK - 3 && b < 8;
        beam_quad(nx[a], ny[a], nx[c], ny[c], if road { 1.5 } else { 0.9 }, if road { "#6b4a35" } else { "#c79a62" });
        if colours {
            let s = strain[b];
            let amount = min(1.0, abs(s) / (LIMIT * 0.8));
            opacity(amount);
            beam_quad(nx[a], ny[a], nx[c], ny[c], if road { 1.5 } else { 0.9 }, if s > 0 { "#ff3347" } else { "#2f8bff" });
            opacity(1);
        }
    }
    for i in NODES {
        if i >= 9 || i == 0 || i == 8 || ny[i] < 150 { ell(nx[i], ny[i], 1.5, 1.5, "#1a1c33"); }
    }
}

fn draw_truck() {
    let x = truck_x;
    if x < -14 || x > 174 { return; }
    var y = 0.0;
    var angle = 0.0;
    if x > LEFT && x < LEFT + 8 * PANEL && !truck_fall {
        y = road_y(x);
        let f = clamp((x - LEFT) / PANEL, 0.0, 7.999);
        let k = floor(f) as i64;
        angle = atan2(ny[k + 1] - ny[k], nx[k + 1] - nx[k]);
    } else if truck_fall {
        y = truck_y;
        angle = 0.5 * min(1.0, truck_vy / 80.0);
    } else {
        y = DECK;
    }
    save();
    translate(x, y - 1.5);
    rotate(angle);
    rect(-7.0, -8.0, 9.0, 6.5, "#e8744a");
    rect(2.0, -6.0, 5.0, 4.5, "#f3b84a");
    rect(3.2, -5.2, 2.2, 1.8, "#bfe3ff");
    ell(-3.8, -0.8, 2.2, 2.2, "#1a1c33");
    ell(4.0, -0.8, 2.2, 2.2, "#1a1c33");
    ell(-3.8, -0.8, 0.8, 0.8, "#9aa0c8");
    ell(4.0, -0.8, 0.8, 0.8, "#9aa0c8");
    restore();
}

fn draw_scene(colours: bool) {
    rect(0, 0, 160, 100, "#2a3a78");
    rect(0, 38, 160, 40, "#3a4a8e");
    ell(128, 22, 7, 7, "#ffe9a6");
    // The river at the bottom of the gorge.
    rect(0, 90, 160, 10, "#2d6fcf");
    rect(0, 90, 160, 1.2, "#8cc4ff");
    // Cliffs on both sides.
    rect(0, 62, LEFT, 38, "#6b4a35");
    rect(LEFT + 8 * PANEL, 62, 160 - LEFT - 8 * PANEL, 38, "#6b4a35");
    rect(0, 62, LEFT, 2.4, "#58bb5e");
    rect(LEFT + 8 * PANEL, 62, 160 - LEFT - 8 * PANEL, 2.4, "#58bb5e");
    rect(0, 72, LEFT - 2, 6, "#5d3f2c");
    rect(LEFT + 8 * PANEL + 2, 76, 160 - LEFT - 8 * PANEL - 2, 6, "#5d3f2c");
    draw_beams(colours);
    draw_truck();
}

export "truss-bridge" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    load = number_control("load", 1.0);
    let strong = toggle("braced");
    let colours = toggle("stress");
    if !ready || strong != last_strong {
        build(strong);
        ready = true;
        last_strong = strong;
    }

    // Follow the timeline: start over when it loops or jumps back, and catch up when it jumps ahead.
    let target = time % LOOP;
    if target < tick * STEP - 0.05 { build(strong); }
    let behind = floor((target - tick * STEP) / STEP) as i64;
    let cap = if dt == 0 { 9000 } else { 200 };
    for n in min(behind, cap) { step_world(tick * STEP); }

    draw_scene(colours);
}
