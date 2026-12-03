namespace pseudo_3d_road_lesson;
import stage;
import kit;
import std;
import math;

// A road with no 3D in it. The picture is built one screen row at a time, from the bottom up.
// Each row is a slice of road at some distance. Its width is one over that distance, and a
// bend or a hill is only a sideways or upwards nudge that grows from row to row.
// The picture is a 320 x 200 buffer, drawn at half size on the stage so the pixels stay chunky.

let SW = 320;
let SH = 200;
let HORIZON = 72;      // the screen row where the road ends
let FOCAL = 160.0;     // scale of the picture, in pixels per world unit at distance one
let EYE = 1.0;         // how high the camera sits above the road
let STRIPE = 1.4;      // length of one light or dark band of road, in world units
let LOOP = 60.0;
let TOP_SPEED = 85.0;  // world units per second

var pixels: u8[256000] = [0; 256000];
// What the road pass saw at each row, for drawing the roadside objects afterwards.
var row_z: f64[200] = [0.0; 200];
var row_x: f64[200] = [0.0; 200];     // where the middle of the road is on screen
var row_y: f64[200] = [0.0; 200];     // the row after the hill's nudge
var row_clip: f64[200] = [0.0; 200];  // the nearer road has covered everything from here down
var row_pos: f64[200] = [0.0; 200];   // how far along the track this row is

struct Car { dist: f64 = 0, side: f64 = 0, speed: f64 = 48, heading: f64 = 0 }
var car = Car {};

// The track is just two formulas of distance along it. One says how sharply the road bends,
// the other how high it is. Both repeat, and both are scaled by the controls.
var bend_scale = 1.0;
var hill_scale = 1.0;
fn bend(at: f64) -> f64 {
    return bend_scale * 0.0042 * (sin(at * 0.0125) + 0.7 * sin(at * 0.0049 + 2.0));
}
fn hill(at: f64) -> f64 {
    return hill_scale * (4.2 * sin(at * 0.0172) + 2.0 * sin(at * 0.0067 + 1.0));
}

fn hash(a: i64) -> i64 {
    var h = a * 374761393 + 668265263;
    h = (h ^ (h >> 13)) * 1274126177;
    return (h ^ (h >> 16)) & 1023;
}

fn put(x: i64, y: i64, r: f64, g: f64, b: f64) {
    if x < 0 || y < 0 || x >= SW || y >= SH { return; }
    let i = 4 * (SW * y + x);
    pixels[i] = clamp(r, 0.0, 255.0) as u8;
    pixels[i + 1] = clamp(g, 0.0, 255.0) as u8;
    pixels[i + 2] = clamp(b, 0.0, 255.0) as u8;
    pixels[i + 3] = 255;
}

// A filled box, stopping above the row `clip` so nearer road can hide it.
fn box_px(x0: f64, y0: f64, x1: f64, y1: f64, r: f64, g: f64, b: f64, clip: f64) {
    let ya = max(floor(y0) as i64, 0);
    let yb = min(ceil(min(y1, clip)) as i64, SH);
    let xa = max(floor(x0) as i64, 0);
    let xb = min(ceil(x1) as i64, SW);
    for y in ya..yb {
        for x in xa..xb { put(x, y, r, g, b); }
    }
}

// The sky, a sun, and two ridges of far hills that slide sideways as the road turns.
fn draw_backdrop(turned: f64) {
    for y in HORIZON + 1 {
        let t = y / HORIZON as f64;
        for x in SW {
            put(x, y, mix_value(72, 232, t * t), mix_value(120, 188, t), mix_value(214, 170, t));
        }
    }
    for x in SW {
        let far = (x + turned * 0.4) * 0.018;
        let near = (x + turned) * 0.026;
        let far_top = HORIZON - 16 - 10 * sin(far) - 5 * sin(far * 2.7 + 1);
        let near_top = HORIZON - 8 - 8 * sin(near + 2) - 4 * sin(near * 3.1);
        for y in HORIZON + 1 {
            if y >= near_top { put(x, y, 70, 82, 128); }
            else if y >= far_top { put(x, y, 128, 128, 176); }
        }
    }
    for y in 0..SH {
        for x in 0..SW {
            let dx = x - 238 + turned * 0.05;
            let dy = y - 40;
            if dx * dx + dy * dy < 100 && y < HORIZON { put(x, y, 255, 236, 150); }
        }
    }
}

// Pine, round tree or striped marker post. `u` is how many pixels one world unit is at this row.
fn draw_thing(kind: i64, x: f64, y: f64, u: f64, clip: f64) {
    if kind == 0 {
        box_px(x - 0.12 * u, y - 0.9 * u, x + 0.12 * u, y, 96, 62, 38, clip);
        for k in 3 {
            let top = y - (1.2 + 0.85 * (k + 1)) * u;
            let half = (1.35 - 0.3 * k) * u;
            for row in 0..ceil(1.2 * u) as i64 {
                let f = row / (1.2 * u);
                box_px(x - half * f, top + row, x + half * f, top + row + 1, 28 + 12 * k, 110 + 14 * k, 60 + 6 * k, clip);
            }
        }
    } else if kind == 1 {
        box_px(x - 0.14 * u, y - 1.3 * u, x + 0.14 * u, y, 110, 74, 46, clip);
        for row in 0..ceil(2.6 * u) as i64 {
            let f = row / (2.6 * u) * 2 - 1;
            let half = 1.3 * u * sqrt(max(0.0, 1 - f * f));
            box_px(x - half, y - 3.9 * u + row, x + half, y - 3.9 * u + row + 1, 54 + 20 * (1 - f), 150 + 20 * (1 - f), 70, clip);
        }
    } else {
        let stripes = 5;
        for k in stripes {
            box_px(x - 0.16 * u, y - (0.4 + 0.4 * k) * u, x + 0.16 * u, y - 0.4 * k * u, if k % 2 == 0 { 240 } else { 220 }, if k % 2 == 0 { 240 } else { 60 }, if k % 2 == 0 { 240 } else { 60 }, clip);
        }
    }
}

// The road, one row at a time, from the bottom of the screen up. `lines` marks some rows.
fn draw_road(lines: bool, stripes: bool) {
    var maxy = SH as f64;     // the highest row filled so far
    var bend_speed = 0.0;     // how fast the road is turning at this row: the sideways nudge
    var swing = 0.0;          // how far sideways it has got by now
    var last_z = EYE * FOCAL / (SH - HORIZON);
    var last_at = car.dist;
    let eye_height = hill(car.dist);
    for row in 0..SH - HORIZON - 1 {
        let y = SH - 1 - row;
        // Depth from the row: the lower the row, the nearer. This is the whole 3D.
        let z = EYE * FOCAL / (y - HORIZON);
        let at = car.dist + z;
        let gap = z - last_z;
        // A bend adds to the nudge, and the nudge adds to the sideways offset, row after row.
        bend_speed += bend(at) * gap;
        swing += bend_speed * gap;
        last_z = z;
        let scale = FOCAL / z;
        let cx = SW / 2 + (swing - car.side) * scale;
        let half = scale;
        // A hill lifts the row by its height, scaled by depth like everything else.
        let lifted = y - (hill(at) - eye_height) * scale;
        row_z[row] = z;
        row_x[row] = cx;
        row_y[row] = lifted;
        row_clip[row] = maxy;
        row_pos[row] = at;
        if lifted >= maxy { continue; }
        // Light or dark band, from the distance along the track. Far rows jump many bands at
        // once, so the bands fade to their average there instead of flickering.
        let fade = if stripes { clamp(1.8 - gap / STRIPE, 0.0, 1.0) } else { 0.0 };
        let even = if (floor(at / STRIPE) as i64) % 2 == 0 { 1.0 } else { 0.0 };
        let m = 0.5 + (even - 0.5) * fade;
        let haze = clamp(z / 230 - 0.08, 0.0, 0.85);
        for yy in max(floor(lifted) as i64, 0)..(maxy as i64) {
            for x in SW {
                let d = abs(x + 0.5 - cx);
                var r = 0.0;
                var g = 0.0;
                var b = 0.0;
                if d < half {
                    let tar = 80 + 24 * m;
                    r = tar; g = tar + 2; b = tar + 12;
                    // Lane lines, only on every other band, so they look dashed.
                    if abs(d - half / 3) < half * 0.018 && even == 1 && fade > 0.5 { r = 230; g = 230; b = 222; }
                } else if d < half * 1.14 {
                    r = mix_value(236, 220, m); g = mix_value(236, 40, m); b = mix_value(236, 50, m);
                } else {
                    r = mix_value(40, 58, m); g = mix_value(140, 176, m); b = mix_value(58, 72, m);
                }
                put(x, yy, mix_value(r, 205, haze), mix_value(g, 206, haze), mix_value(b, 214, haze));
            }
        }
        if lines && row % 7 == 0 {
            for x in SW {
                if abs(x + 0.5 - cx) < half * 1.14 { put(x, lifted as i64, 255, 255, 255); }
            }
        }
        maxy = floor(lifted);
    }
}

// Roadside things sit at fixed places along the track. Draw the far ones first.
fn draw_things() {
    var seen = 0;
    var slots = [0; 64];
    // Find the row each thing's place on the track falls in.
    let spacing = 7.0;
    for row in 0..SH - HORIZON - 2 {
        let a = row_pos[row];
        let b = row_pos[row + 1];
        let n = floor(a / spacing);
        if floor(b / spacing) > n && seen < 64 { slots[seen] = row; seen += 1; }
    }
    for k in seen {
        let row = slots[seen - 1 - k];
        if row_z[row] < 5 { continue; }
        let index = floor(row_pos[row] / spacing) as i64 + 1;
        let kind = hash(index) % 5;
        let left = hash(index + 77) % 2 == 0;
        let away = 2.4 + (hash(index + 5) % 100) / 100.0 * 3.0;
        if kind > 2 && hash(index + 9) % 3 != 0 { continue; }
        let scale = FOCAL / row_z[row];
        let x = row_x[row] + (if left { -away } else { away }) * scale;
        draw_thing(if kind > 2 { 2 } else { kind }, x, row_y[row], scale, row_clip[row]);
    }
}

// The car from behind, a few pixels bigger than you would think so it reads.
fn draw_car(lean: f64, bump: f64) {
    let k = 1.35;
    let x = SW / 2 + lean * 5;
    let y = SH - 12 - bump;
    box_px(x - 34 * k, y - 2 * k, x + 34 * k, y + 6 * k, 40, 70, 40, 1000);
    box_px(x - 30 * k, y - 11 * k, x - 21 * k, y + 2 * k, 20, 20, 24, 1000);
    box_px(x + 21 * k, y - 11 * k, x + 30 * k, y + 2 * k, 20, 20, 24, 1000);
    box_px(x - 29 * k, y - 25 * k, x + 29 * k, y - 8 * k, 214, 44, 52, 1000);
    box_px(x - 29 * k, y - 11 * k, x + 29 * k, y - 8 * k, 150, 26, 40, 1000);
    box_px(x - 20 * k, y - 36 * k, x + 20 * k, y - 24 * k, 190, 36, 46, 1000);
    box_px(x - 16 * k, y - 34 * k, x + 16 * k, y - 26 * k, 34, 48, 80, 1000);
    box_px(x - 27 * k, y - 30 * k, x + 27 * k, y - 27 * k, 240, 90, 70, 1000);
    box_px(x - 27 * k, y - 23 * k, x - 17 * k, y - 17 * k, 255, 210, 90, 1000);
    box_px(x + 17 * k, y - 23 * k, x + 27 * k, y - 17 * k, 255, 210, 90, 1000);
}

fn step(ctrl: Pad) {
    let here = bend(car.dist);
    let want = if ctrl.y < 0 { 38 + (TOP_SPEED - 38) * -ctrl.y } else if ctrl.y > 0 { 8.0 } else { 38.0 };
    // Off the road, grass drags the car down.
    let cap = if abs(car.side) > 1.15 { 26.0 } else { 1000.0 };
    car.speed = approach(car.speed, min(want, cap), 60 * STEP);
    // Steering moves the car across the road. A bend pushes it outwards, harder when fast.
    car.side += (ctrl.x * 1.6 * car.speed / 60 - here * car.speed * 4.0) * STEP * 1.2;
    car.side = clamp(car.side, -2.2, 2.2);
    car.dist += car.speed * STEP;
    car.heading += here * car.speed * STEP * 60;
}

// With nobody at the keys the car weaves gently across the road and holds a steady speed.
fn autopilot() -> Input {
    let aim = 0.55 * sin(0.6 * sim_time());
    let push = bend(car.dist) * 45;
    return Input { x: clamp((aim - car.side) * 3 + push, -1.0, 1.0), y: -0.6 };
}

export "pseudo-3d-road" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    bend_scale = number_control("curve", 1);
    hill_scale = if toggle("hills") { 1.0 } else { 0.0 };
    let steps, reset = advance(time, dt, LOOP);
    if reset { car = Car {}; }
    for i in steps {
        step(tick(if playing() { Input {} } else { autopilot() }));
    }
    draw_backdrop(car.heading);
    draw_road(toggle("lines"), toggle("stripes"));
    draw_things();
    let bump = if (floor(car.dist * 0.6) as i64) % 2 == 0 { 0.0 } else { 1.0 };
    draw_car(clamp(-bend(car.dist) * 150, -1.0, 1.0), bump);
    save();
    scale(0.5, 0.5);
    pixel_buffer(pixels[..], SW, SH);
    restore();
}
