namespace truss_bridge_lesson;
import stage;
import sideview;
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

// ---- The gorge. The bridge is drawn twice, a front frame and a back frame, with the road
// between them. Both frames show the same joints. ----

let WIDE = 17.0;         // how far apart the two frames are

// Mix from plain wood toward a colour. u runs from 0 to 1.
fn stress_color(s: f64, colours: bool) -> const u8[:] {
    let u = abs(s) / (LIMIT * 0.92);
    if !colours || u < 0.12 { return "#ffd9a0"; }
    if s > 0 {
        // Stretched: toward red.
        if u < 0.28 { return "#ffb08a"; }
        if u < 0.5 { return "#ff8268"; }
        if u < 0.75 { return "#ff5148"; }
        return "#ff1f3a";
    }
    // Squeezed: toward blue.
    if u < 0.28 { return "#b4d0f0"; }
    if u < 0.5 { return "#7ab4ff"; }
    if u < 0.75 { return "#3f8cff"; }
    return "#1f5cff";
}

fn gorge(time: f64) {
    side3(time, 0.2, "#4fbcff", "#ffeccc");
    // Hills and clouds behind.
    for i in 8 { shape3(BALL, -6 + i * 25.0, -120 - (i % 2) * 20, 22 + (i % 2) * 6, 52, 30, 54 + 20 * scenic_seed(i), if i % 2 == 0 { "#8ee06a" } else { "#6fd488" }); }
    for i in 4 {
        let x = ((i * 57 + time * 1.8) % 230) - 34;
        for k in 3 { shape3(BALL, x + k * 9 - 9, -150, 56 + (i % 2) * 7, 17 - 5 * abs(k - 1.0), 9, 10 - 2 * abs(k - 1.0), "#ffffff"); }
    }
    // The river, with foam where it meets the walls.
    shape3(BLOCK, 80, -10, 3, 130, 200, 10, "#34b4f0", WAVES);
    for i in 14 { shape3(BALL, 40 + (i * 23 + time * 3) % 80, -8 - (i * 17 % 60), 8, 7, 2, 0.8, "#e6fbff"); }
    // Two cliffs in layers, each layer reaching out a little differently.
    for s in 2 {
        let dir = if s == 0 { -1.0 } else { 1.0 };
        let edge = if s == 0 { LEFT } else { LEFT + 8 * PANEL };
        for k in 6 {
            let out = 1.6 * sin(k * 2.1 + s * 2) - k * 0.7;
            shape3(ROUND, edge + dir * (32 - out), -26, 35 - 1.9 - k * 7.4, 64, 60, 7.4, if k % 2 == 0 { "#e8a070" } else { "#d98658" }, GRAIN);
        }
        shape3(ROUND, edge + dir * 32.4, -26, 36.4, 64, 61, 3.6, "#74dc5c");
        // The road up to the bridge.
        shape3(BLOCK, edge + dir * 32, -WIDE / 2, 38.2, 64, WIDE - 1, 1.6, "#6a6890");
        for k in 7 { shape3(BLOCK, edge + dir * (5 + k * 8.0), -WIDE / 2, 39.1, 4, 1, 0.2, "#fff0b0"); }
        for k in 4 {
            pine3(edge + dir * (8 + k * 9.0), -29 - (k * 13 % 17), 38, 0.85 + 0.3 * scenic_seed(k + s * 5));
            shape3(ROCK, edge + dir * (6 + k * 8.0), -1.6, 39, 3, 2.4, 2.6, if k % 2 == 0 { "#ff8fc0" } else { "#ffffff" }, 0, k);
        }
    }
    lodge3(146, -31, 38, 1.0, "#ff5f7c");
}

fn draw_beams(colours: bool) {
    for b in beams {
        if alive[b] == 0 { continue; }
        let a = ba[b];
        let c = bb[b];
        let color = stress_color(strain[b], colours);
        for side in 2 {
            let y = -side * WIDE;
            rod3(nx[a], y, high(ny[a]), nx[c], y, high(ny[c]), if b < 8 { 1.25 } else { 1.05 }, color);
        }
        if b < 8 {
            // Planks across the road, following the two joints.
            for k in 5 {
                let u = (k + 0.5) / 5;
                shape3(BLOCK, mix_value(nx[a], nx[c], u), -WIDE / 2, high(mix_value(ny[a], ny[c], u)) + 0.9, 1.95, WIDE - 1, 1.1, if (b + k) % 2 == 0 { "#c98a56" } else { "#b87848" }, 0, 0, 0, atan2(ny[c] - ny[a], nx[c] - nx[a]));
            }
        }
    }
    for i in NODES {
        for side in 2 { shape3(BALL, nx[i], -side * WIDE, high(ny[i]), if fixed[i] == 1 { 5.0 } else { 3.6 }, 3.6, if fixed[i] == 1 { 5.0 } else { 3.6 }, if fixed[i] == 1 { "#ff5f7c" } else { "#6a5ce0" }); }
        // Rods across the top hold the two frames together.
        if i > 8 { rod3(nx[i], 0, high(ny[i]), nx[i], -WIDE, high(ny[i]), 0.6, "#8a7cf0"); }
    }
}

// The passenger. Its size shows how heavy the truck is.
fn elephant(time: f64) {
    let skin = "#ff9fd0";
    shape3(BALL, 0, 0, 5, 10, 8, 8.6, skin);
    for k in 4 { shape3(DRUM, (k % 2) * 5 - 2.6, (k / 2) * 4 - 2.0, 1.4, 2.8, 2.8, 3.6, "#f088bc"); }
    push3(4.6, 0, 8.2, -0.45, 0, 0.06 * sin(time * 5));
    shape3(BALL, 0, 0, 0, 7.4, 7, 7, skin);
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(BALL, -1, s * 4.4, 0.6, 1.6, 6.4, 6.4, "#ffc4e4", 0, s * (0.4 + 0.25 * sin(time * 8)));
        shape3(BALL, 3, s * 1.8, 1.1, 1, 1.2, 1.7, "#2a1c4a");
    }
    var x = 3.0;
    var z = -0.6;
    for k in 5 {
        let a = -1.2 + k * 0.5 + 0.2 * sin(time * 4);
        rod3(x, 0, z, x + 1.5 * cos(a), 0, z + 1.5 * sin(a), 1.1 - k * 0.08, skin);
        x += 1.5 * cos(a);
        z += 1.5 * sin(a);
    }
    pop3();
}

fn draw_truck(time: f64) {
    let x = truck_x;
    if x < -18.0 || x > 178.0 { return; }
    var y = DECK;
    var angle = 0.0;
    if x > LEFT && x < LEFT + 8 * PANEL && !truck_fall {
        y = road_y(x);
        let k = floor(clamp((x - LEFT) / PANEL, 0.0, 7.999)) as i64;
        angle = atan2(ny[k + 1] - ny[k], nx[k + 1] - nx[k]);
    } else if truck_fall {
        y = truck_y;
        angle = 0.55 * min(1.0, truck_vy / 75.0);
    }
    let z = high(y) + 1.4;
    if z < -14 { return; }
    push3(x, -WIDE / 2, z, 0, 0, angle);
    for k in 4 {
        let wx = if k % 2 == 0 { -5.4 } else { 5.6 };
        push3(wx, (k / 2) * 9 - 4.5, 2.3, 0, PI / 2);
        shape3(DRUM, 0, 0, 0, 4.8, 4.8, 2.2, "#3a2f5c");
        shape3(HEX, 0, 0, 0, 2.6, 2.6, 2.7, "#ffe27a", 0, x * 0.42);
        pop3();
    }
    shape3(ROUND, 0, 0, 3.8, 20, 8.6, 2.2, "#4a3f86");
    // Cab.
    shape3(ROUND, 6.6, 0, 7.4, 6.6, 8.4, 7.4, "#ff4f5e");
    shape3(ROUND, 6.8, 0, 9, 5.4, 8.7, 3, "#a8ecff", METAL);
    shape3(ROUND, 9.4, 0, 4.4, 1.4, 8.8, 1.8, "#ffffff", METAL);
    shape3(BALL, 9.9, 2.6, 6, 1, 1.8, 1.8, "#fff6b0", NEON);
    // Open bed with the passenger in it.
    shape3(BLOCK, -3.4, 4, 6.4, 13, 0.8, 3, "#ffb02e");
    shape3(BLOCK, -3.4, -4, 6.4, 13, 0.8, 3, "#ffb02e");
    shape3(BLOCK, -9.6, 0, 6.4, 0.8, 8.4, 3, "#ffb02e");
    push3(-3.6, 0, 5.4, 0, 0, 0, 0.92 * pow(load, 0.34));
    elephant(time);
    pop3();
    pop3();
    // The splash.
    let deep = 10 - z;
    if truck_fall && deep > 0 && deep < 22 {
        let u = deep / 22;
        for k in 18 {
            let a = k * 0.7;
            let v = 6 + 5 * scenic_seed(k);
            shape3(BALL, x + cos(a) * v * (0.4 + 1.4 * u), -WIDE / 2 + sin(a) * v, 9 + v * 6 * u * (1 - u), 4 * (1 - u) + 0.6, 4 * (1 - u) + 0.6, 4 * (1 - u) + 0.6, "#e6fbff");
        }
    }
}

fn draw_scene(colours: bool, strong: bool, time: f64) {
    gorge(time);
    draw_beams(colours);
    draw_truck(time);
    finish_side3();

    round_rect(3, 3, 44, 9.4, 3, "rgba(44,26,110,0.92)");
    label("WEIGHT", 7, 5.6, "#d9ccff", 4.4);
    label_number(load, 1, 43, 5.4, WHITE, 4.8, 2);
    if !strong {
        round_rect(50, 3, 42, 9.4, 3, "rgba(150,24,60,0.94)");
        label("NO BRACING", 71, 5.6, "#ffffff", 4.4, 1);
    }
    if colours {
        round_rect(97, 3, 60, 9.4, 3, "rgba(44,26,110,0.92)");
        ell(102, 7.7, 1.8, 1.8, "#ff5148");
        label("PULLED", 105.4, 5.6, "#ffc2bc", 4);
        ell(128, 7.7, 1.8, 1.8, "#3f8cff");
        label("PUSHED", 131.4, 5.6, "#bcd8ff", 4);
    }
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

    draw_scene(colours, strong, time);
}
