namespace float_precision_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];
let SCALE = 22.0;    // pixels per metre
let ZOOM = 40.0;     // the magnifier's extra enlargement
let NOSE = [1.62, 0.0];

// The ship's true position and the chase camera's, both in 64-bit metres, and its turn.
struct View { ship: f64[2], cam: f64[2], c: f32, s: f32, floating: bool }

// Where one of the ship's vertices lands, in metres from the camera. The engine keeps positions in
// 32-bit floats, which hold about seven significant digits, so far from the origin a vertex's world
// position rounds to the nearest step a float can hold, and subtracting the camera's rounded
// position afterwards cannot bring the lost digits back. A floating origin subtracts the camera
// first, in 64 bits, so the 32-bit sums stay small and keep their precision.
fn to_camera(v: View, local: f64[2]) -> f64[2] {
    let lx = local[0] as f32;
    let ly = local[1] as f32;
    let rx = lx * v.c - ly * v.s;
    let ry = lx * v.s + ly * v.c;
    if v.floating {
        return [((v.ship[0] - v.cam[0]) as f32 + rx) as f64, ((v.ship[1] - v.cam[1]) as f32 + ry) as f64];
    }
    let wx = v.ship[0] as f32 + rx;
    let wy = v.ship[1] as f32 + ry;
    return [(wx - v.cam[0] as f32) as f64, (wy - v.cam[1] as f32) as f64];
}

// The gap between neighbouring 32-bit floats near x: 24 significant bits.
fn float_step(x: f64) -> f64 { pow(2.0, floor(log2(max(abs(x), 1e-30))) - 23) }

fn screen(v: View, local: f64[2]) -> f64[2] {
    let p = to_camera(v, local);
    return [80 + p[0] * SCALE, 56 - p[1] * SCALE];
}

// One flat-coloured part of the hull, from four corners in ship metres, outlined in ink.
fn part(v: View, a: f64[2], b: f64[2], c: f64[2], d: f64[2], colour: const u8[:]) {
    let p = [screen(v, a), screen(v, b), screen(v, c), screen(v, d)];
    quad(p[0][0], p[0][1], p[1][0], p[1][1], p[2][0], p[2][1], p[3][0], p[3][1], colour);
    for k in 4 {
        line(p[k][0], p[k][1], p[(k + 1) % 4][0], p[(k + 1) % 4][1], "#1b1830");
    }
}

// A small rocket coasting nose-first: engine, fuel tank, decoupler and a crew pod.
fn rocket(v: View) {
    part(v, [-1.2, 0.6], [-0.62, 0.6], [-1.2, 1.08], [-1.45, 1.08], "#e8505b");
    part(v, [-1.2, -0.6], [-0.62, -0.6], [-1.2, -1.08], [-1.45, -1.08], "#e8505b");
    part(v, [-1.2, -0.34], [-1.2, 0.34], [-1.75, 0.54], [-1.75, -0.54], "#5a5f7a");
    part(v, [-1.2, -0.6], [0.5, -0.6], [0.5, 0.6], [-1.2, 0.6], "#ecebe4");
    part(v, [-0.95, -0.6], [-0.72, -0.6], [-0.72, 0.6], [-0.95, 0.6], "#f08a3c");
    part(v, [0.12, -0.6], [0.35, -0.6], [0.35, 0.6], [0.12, 0.6], "#f08a3c");
    part(v, [0.5, -0.63], [0.63, -0.63], [0.63, 0.63], [0.5, 0.63], "#3b3f5c");
    part(v, [0.63, -0.6], [1.38, -0.3], [1.38, 0.3], [0.63, 0.6], "#c9cce0");
    part(v, [1.38, -0.3], [NOSE[0], -0.1], [NOSE[0], 0.1], [1.38, 0.3], "#8d93b8");
    part(v, [0.86, 0.06], [1.12, 0.02], [1.12, 0.26], [0.86, 0.36], "#6fa8ff");
    let base = screen(v, [1.0, 0.48]);
    let tip = screen(v, [1.22, 0.98]);
    line(base[0], base[1], tip[0], tip[1], "#8d93b8");
}

fn hash(x: f64, y: f64) -> f64 {
    let h = sin(x * 12.9898 + y * 78.233) * 43758.5453;
    return h - floor(h);
}

// Stars, and the limb of the planet below with its atmosphere, sliding past as the ship orbits.
fn backdrop(time: f64) {
    for y in 100 {
        for x in 160 {
            let r = hypot(x - 50.0, y - 900.0);
            var c = [12.0 + y * 0.12, 10.0 + y * 0.1, 30.0 + y * 0.25];
            if hash(x, y) > 0.988 { c = [210.0, 214.0, 255.0]; }
            if r < 820 {
                let lat = sqrt(820 - r);
                let lon = x * (0.4 + 0.08 * lat) + time * 3;
                let land = sin(lon * 0.09) + sin(lon * 0.031 + lat * 0.7) > 0.7;
                let cloud = sin(lon * 0.21 + lat * 1.3) + sin(lon * 0.05 - lat * 0.9) > 1.1;
                c = if cloud { [226.0, 236.0, 250.0] } else if land { [92.0, 142.0, 96.0] } else { [42.0, 98.0, 170.0] };
                c = c * (0.7 + 0.3 * min(1.0, lat / 6));
            } else if r < 832 {
                let glow = 1 - (r - 820) / 12;
                c = c + ([120.0, 190.0, 255.0] - c) * glow * glow;
            }
            put_rgb(pixels[..], x, y, c[0], c[1], c[2]);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}

// A dot at every place a 32-bit float can put a vertex: whole steps away from the camera.
// Hidden while the steps are too fine to see.
fn lattice(x0: f64, y0: f64, w: f64, h: f64, ox: f64, oy: f64, sx: f64, sy: f64) {
    if sx < 2.5 || sy < 2.5 { return; }
    var x = ox - sx * floor((ox - x0) / sx);
    while x < x0 + w {
        var y = oy - sy * floor((oy - y0) / sy);
        while y < y0 + h {
            rect(x, y, 1, 1, "#3d4f8a");
            y += sy;
        }
        x += sx;
    }
}

// The magnifier: the nose tip enlarged 40 times. The crosshair is where the tip really is, and
// the bright square is where the 32-bit maths puts it, always on one of the dots.
fn magnifier(v: View, step: f64[2]) {
    let x0 = 112.0;
    let y0 = 4.0;
    let cx = x0 + 22;
    let cy = y0 + 16;
    let nose = screen(v, NOSE);
    line(nose[0], nose[1], x0, y0 + 32, "#8d93b8", 1, 2);
    line(nose[0], nose[1], x0, y0, "#8d93b8", 1, 2);
    rect(x0, y0, 44, 32, "#0e0f26");
    let truth = [v.ship[0] - v.cam[0] + NOSE[0] * (v.c as f64), v.ship[1] - v.cam[1] + NOSE[0] * (v.s as f64)];
    let drawn = to_camera(v, NOSE);
    let gap = SCALE * ZOOM;
    let ex = cx + (drawn[0] - truth[0]) * gap;
    let ey = cy - (drawn[1] - truth[1]) * gap;
    lattice(x0, y0, 44, 32, ex, ey, step[0] * gap, step[1] * gap);
    line(cx - 4, cy, cx + 5, cy, "#ffd447");
    line(cx, cy - 4, cx, cy + 5, "#ffd447");
    rect(clamp(ex, x0 + 1, x0 + 43) - 1, clamp(ey, y0 + 1, y0 + 31) - 1, 3, 3, "#ff2bd6");
    box(x0, y0, 44, 32, "#8d93b8");
}

export "float-precision" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let far = pow(10.0, number_control("distance", 6.5));
    let floating = toggle("origin");
    backdrop(time);
    // The ship drifts on its orbit, rocking gently, and the chase camera sways behind it.
    let ship = [0.7 * far + 0.6 * time, 0.7 * far + 0.3 * sin(time * 0.4)];
    let cam = ship + [0.25 * sin(time * 0.6), 0.15 * sin(time * 0.83)];
    let turn = (0.12 * sin(time * 0.5)) as f32;
    let v = View { ship: ship, cam: cam, c: cos(turn), s: sin(turn), floating: floating };
    let step = if floating { [0.0, 0.0] } else { [float_step(cam[0]), float_step(cam[1])] };
    lattice(0, 0, 160, 100, 80, 56, step[0] * SCALE, step[1] * SCALE);
    rocket(v);
    magnifier(v, step);
}
