namespace marching_squares_lesson;
import stage;
import std;
import math;

// Diggable terrain from a grid of numbers. Each grid point holds a density: 0 is air, 1 is rock,
// and 0.5 is the surface. Digging just lowers the numbers near the drill.
// To draw it, look at each square of four neighbouring points, see which of the four are rock
// (16 combinations), and draw the shape that fits.

let GX = 33;           // grid points across and down, 5 stage units apart
let GY = 21;
let SP = 5.0;
let LOOP = 16.0;       // the drill starts again every 16 seconds
let STEP = 1.0 / 30.0;
let BRUSH = 6.0;

var dens: f64[693] = [0.0; 693];
var sim = 0.0;
var ready = false;

// The shape of the current square: up to 8 points, in order round its edge.
var vx: f64[8] = [0.0; 8];
var vy: f64[8] = [0.0; 8];
var vedge: u8[8] = [0; 8];
var vn = 0;

fn surface(x: f64) -> f64 { 44.0 + 6.0 * sin(x * 0.05) + 4.0 * sin(x * 0.13 + 1.0) }

// A fresh hillside with two caves buried in it.
fn reset() {
    for gy in GY {
        for gx in GX {
            let x = gx * SP;
            let y = gy * SP;
            var d = clamp(0.5 + (y - surface(x)) / 5.0, 0.0, 1.0);
            d = min(d, clamp(0.5 + (hypot(x - 42.0, y - 76.0) - 8.0) / 5.0, 0.0, 1.0));
            d = min(d, clamp(0.5 + (hypot(x - 115.0, y - 70.0) - 10.0) / 5.0, 0.0, 1.0));
            dens[gy * GX + gx] = d;
        }
    }
    sim = 0.0;
}

// Digging: lower every number near the drill, most of all the ones closest to it.
fn dig(x: f64, y: f64, power: f64) {
    for gy in GY {
        for gx in GX {
            let d = hypot(gx * SP - x, gy * SP - y);
            if d < BRUSH {
                let i = gy * GX + gx;
                dens[i] = max(0.0, dens[i] - power * (1.0 - d / BRUSH));
            }
        }
    }
}

// Where the autopilot drill is at time t: a loop through the hill, from waypoint to waypoint.
let WX = [10.0, 30.0, 58.0, 88.0, 116.0, 146.0, 124.0, 92.0, 64.0, 34.0, 10.0];
let WY = [40.0, 62.0, 74.0, 64.0, 80.0, 62.0, 52.0, 56.0, 50.0, 56.0, 40.0];

fn drill_x(t: f64) -> f64 {
    let u = t / LOOP * 10.0;
    let k = min(floor(u) as i64, 9);
    let f = u - k;
    let s = f * f * (3.0 - 2.0 * f);
    return WX[k] + (WX[k + 1] - WX[k]) * (f * 0.5 + s * 0.5);
}

fn drill_y(t: f64) -> f64 {
    let u = t / LOOP * 10.0;
    let k = min(floor(u) as i64, 9);
    let f = u - k;
    let s = f * f * (3.0 - 2.0 * f);
    return WY[k] + (WY[k + 1] - WY[k]) * (f * 0.5 + s * 0.5);
}

// Where along an edge the surface crosses, between two grid values.
fn cross_at(a: f64, b: f64, interpolate: bool) -> f64 {
    if interpolate { return (0.5 - a) / (b - a); }
    return 0.5;
}

// Work out the shape of one square. Walk round its edge: a corner counts when it is rock,
// and an edge gets a point when its two corners disagree.
fn build_cell(cx: i64, cy: i64, interpolate: bool) -> i64 {
    let a = dens[cy * GX + cx];
    let b = dens[cy * GX + cx + 1];
    let c = dens[(cy + 1) * GX + cx + 1];
    let e = dens[(cy + 1) * GX + cx];
    let sa = a >= 0.5;
    let sb = b >= 0.5;
    let sc = c >= 0.5;
    let se = e >= 0.5;
    let x0 = cx * SP;
    let y0 = cy * SP;
    let x1 = x0 + SP;
    let y1 = y0 + SP;
    vn = 0;
    if sa { put(x0, y0, 0); }
    if sa != sb { put(x0 + SP * cross_at(a, b, interpolate), y0, 1); }
    if sb { put(x1, y0, 0); }
    if sb != sc { put(x1, y0 + SP * cross_at(b, c, interpolate), 1); }
    if sc { put(x1, y1, 0); }
    if sc != se { put(x1 - SP * cross_at(c, e, interpolate), y1, 1); }
    if se { put(x0, y1, 0); }
    if se != sa { put(x0, y1 - SP * cross_at(e, a, interpolate), 1); }
    // Which of the 16 combinations this is: one bit per rock corner.
    return (if sa { 1 } else { 0 }) + (if sb { 2 } else { 0 }) + (if sc { 4 } else { 0 }) + (if se { 8 } else { 0 });
}

fn put(x: f64, y: f64, edge: u8) {
    vx[vn] = x;
    vy[vn] = y;
    vedge[vn] = edge;
    vn = vn + 1;
}

// Fill the current shape (a convex polygon) as a fan of triangles. `grow` pushes the outline out a
// hair so neighbouring shapes overlap and no seams show. The shape is moved by (ox, oy) after
// being measured from (x0, y0) and scaled by k, which lets the close-up reuse it.
var gx_: f64[8] = [0.0; 8];
var gy_: f64[8] = [0.0; 8];

fn fill_shape(x0: f64, y0: f64, ox: f64, oy: f64, k: f64, grow: f64, color: const u8[:]) {
    if vn < 3 { return; }
    var mx = 0.0;
    var my = 0.0;
    for i in vn { mx = mx + vx[i]; my = my + vy[i]; }
    mx = mx / vn;
    my = my / vn;
    for i in vn {
        let dx = vx[i] - mx;
        let dy = vy[i] - my;
        let len = max(hypot(dx, dy), 0.01);
        gx_[i] = ox + (vx[i] - x0 + dx / len * grow) * k;
        gy_[i] = oy + (vy[i] - y0 + dy / len * grow) * k;
    }
    for i in 1..(vn - 1) {
        quad(gx_[0], gy_[0], gx_[i], gy_[i], gx_[i + 1], gy_[i + 1], gx_[i + 1], gy_[i + 1], color);
    }
}

fn rock_colour(y: f64) -> const u8[:] {
    if y < 58.0 { return "#8b5a3c"; }
    if y < 80.0 { return "#74483f"; }
    return "#5a3d52";
}

export "marching-squares" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let mode = clamp(number_control("mode", 2) as i64, 0, 2);
    let samples = toggle("samples");

    // The terrain is a function of time: replay the drill from the start of the loop.
    let target = time % LOOP;
    if !ready || target < sim - 0.0001 {
        reset();
        ready = true;
    }
    var steps = 0;
    while sim + STEP <= target && steps < 600 {
        sim = sim + STEP;
        dig(drill_x(sim), drill_y(sim), 0.4);
        steps = steps + 1;
    }
    if steps == 600 { sim = target; }
    // The pointer digs too, while it is over the picture.
    if hover { dig(px, py, 0.4 * clamp(dt * 30.0, 0.0, 2.0)); }

    // Sky, and a dark back wall under where the hill first was.
    rect(0, 0, W, H, "#9ccbee");
    rect(0, 0, W, 16, "#6aa6dc");
    rect(0, 16, W, 14, "#7db4e6");
    rect(0, 30, W, 14, "#8cc0ea");
    ell(100, 14, 7, 7, "#ffe9a6");
    for i in 160 {
        let x = i * 1.0;
        let s = surface(x);
        rect(x, s + 3.0, 1.2, H - s, "#2a2038");
    }
    rect(0, 78, W, 22, "#211a30");
    opacity(0.5);
    rect(0, 90, W, 10, "#171123");
    opacity(1.0);

    // The rock.
    for cy in (GY - 1) {
        for cx in (GX - 1) {
            let colour = rock_colour(cy * SP);
            if mode == 0 {
                // Blocks: each grid point is a square, either rock or not.
                if dens[cy * GX + cx] >= 0.5 { rect(cx * SP - 2.5 + 0.0, cy * SP - 2.5, SP, SP, colour); }
            } else {
                build_cell(cx, cy, mode == 2);
                fill_shape(0.0, 0.0, 0.0, 0.0, 1.0, 0.3, colour);
            }
        }
    }
    // Last row and column of blocks, which the loop above leaves out.
    if mode == 0 {
        for gx in GX { if dens[(GY - 1) * GX + gx] >= 0.5 { rect(gx * SP - 2.5, (GY - 1) * SP - 2.5, SP, SP, rock_colour((GY - 1) * SP)); } }
        for gy in GY { if dens[gy * GX + GX - 1] >= 0.5 { rect((GX - 1) * SP - 2.5, gy * SP - 2.5, SP, SP, rock_colour(gy * SP)); } }
    }

    // A grass line wherever the rock meets the air, drawn from the same shapes.
    if mode > 0 {
        for cy in (GY - 1) {
            for cx in (GX - 1) {
                build_cell(cx, cy, mode == 2);
                for i in vn {
                    let j = (i + 1) % vn;
                    if vedge[i] == 1 && vedge[j] == 1 && vn > 2 {
                        line(vx[i], vy[i], vx[j], vy[j], if vy[i] < 70 { "#5fd17a" } else { "#a58bc9" });
                    }
                }
            }
        }
    }

    // The grid numbers: a dot for each point, bright where the rock is.
    if samples {
        for gy in GY {
            for gx in GX {
                let d = dens[gy * GX + gx];
                let r = 0.4 + 0.9 * d;
                ell(gx * SP, gy * SP, r, r, if d >= 0.5 { "#ffffff" } else { "#232a4a" });
            }
        }
    }

    // The drill, or the pointer.
    let dx = if hover { px } else { drill_x(target) };
    let dy = if hover { py } else { drill_y(target) };
    ring(dx, dy, BRUSH, "#ffffff", 1.5, 1.5);
    ell(dx, dy, 2.2, 2.2, "#ffb347");
    ell(dx, dy, 0.9, 0.9, "#3a2a14");

    // A close-up of the square under the drill: which corners are rock, and the shape it gets.
    // The close-up shows the mixed square nearest the drill (or the one under it, if none is mixed).
    var cx = clamp(floor(dx / SP), 0.0, GX - 2.0) as i64;
    var cy = clamp(floor(dy / SP), 0.0, GY - 2.0) as i64;
    var near = 9999.0;
    for qy in (GY - 1) {
        for qx in (GX - 1) {
            let mid = hypot(qx * SP + SP / 2 - dx, qy * SP + SP / 2 - dy);
            if mid > BRUSH + 3 || mid >= near { continue; }
            let m = build_cell(qx, qy, true);
            if m != 0 && m != 15 { near = mid; cx = qx; cy = qy; }
        }
    }
    let k = 4.0;
    let bx = 132.0;
    let by = 10.0;
    rect(bx - 2, by - 8, 4 * SP + 4, 4 * SP + 18, "#0e0c18");
    box(bx - 2, by - 8, 4 * SP + 4, 4 * SP + 18, "#3a3560");
    let case = build_cell(cx, cy, mode == 2);
    if mode > 0 {
        fill_shape(cx * SP, cy * SP, bx, by, k, 0.0, "#8b5a3c");
        for i in vn {
            let j = (i + 1) % vn;
            if vedge[i] == 1 && vedge[j] == 1 { line(bx + (vx[i] - cx * SP) * k, by + (vy[i] - cy * SP) * k, bx + (vx[j] - cx * SP) * k, by + (vy[j] - cy * SP) * k, "#5fd17a"); }
        }
    }
    for q in 4 {
        let ex = (q == 1 || q == 2);
        let ey = (q >= 2);
        let gx = cx + (if ex { 1 } else { 0 });
        let gy = cy + (if ey { 1 } else { 0 });
        let d = dens[gy * GX + gx];
        ell(bx + (if ex { 20.0 } else { 0.0 }), by + (if ey { 20.0 } else { 0.0 }), 1.8, 1.8, if d >= 0.5 { "#ffffff" } else { "#232a4a" });
    }
    label("square", bx, by - 6, "#8d93b8", 3.6);
    label("case", bx, by + 22, "#8d93b8", 3.6);
    label_number(case, 0, bx + 14, by + 22, "#ffffff", 3.6);

    label(if mode == 0 { "blocks" } else if mode == 1 { "marching squares" } else { "with interpolation" }, 4, 4, "#0e0c18", 4.5);
}
