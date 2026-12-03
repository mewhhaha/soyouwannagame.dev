namespace billboard_sprites_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0; 64000];

// The ground is a wrapping 128 x 128 height map and colour map, drawn column by column
// (the same voxel marching as the Comanche lesson), and bent down with distance so the world
// curves away like a small planet. Next to the pixels we keep a depth buffer: how far from the
// camera each pixel's ground is. The sprites test against it.
var heights: f64[16384] = [0.0; 16384];
var colours: u8[49152] = [0; 49152];
var zbuf: f64[16000] = [0.0; 16000];
var stars: u8[16000] = [0; 16000];
var ready = false;

let WATER_LEVEL = 0.28;
let CX = 64.0;              // the village: a campfire in the middle of a flat clearing
let CY = 64.0;
let FOCAL = 80.0;
let HORIZON = 10.0;         // screen row of the flat horizon, before the ground bends away
let CURVE = 0.0028;         // how fast the ground falls away: height lost = CURVE * distance^2
let CELL = 0.32;            // world size of one sprite pixel
let HEIGHT_SCALE = 24.0;
let FOLLOWERS = 14;
let DEPTH_BIAS = 1.5;       // ground is sampled in steps, so allow a little slack

// ---- the objects in the world: followers, a campfire, huts and trees ----
// Every one is a flat card standing on a spot of the map. Kinds: 0 follower, 1 campfire, 2 hut, 3 tree.
var kind: i64[64] = [0; 64];
var wx: f64[64] = [0.0; 64];
var wy: f64[64] = [0.0; 64];
var face_x: f64[64] = [1.0; 64];
var face_y: f64[64] = [0.0; 64];
var seen_z: f64[64] = [0.0; 64];
var seen_x: f64[64] = [0.0; 64];
var seen_y: f64[64] = [0.0; 64];
var seen_size: f64[64] = [0.0; 64];
var seen_ground: f64[64] = [0.0; 64];
var order: i64[64] = [0; 64];
var total = 0;
var eye_x = 0.0;
var eye_y = 0.0;
// Where each follower walks: a circle around the village with its own radius, speed and phase.
var walk_r: f64[16] = [0.0; 16];
var walk_w: f64[16] = [0.0; 16];
var walk_phase: f64[16] = [0.0; 16];

// ---- follower art: five views of a 7 x 12 pixel figure, two walk frames each ----
// 0 nothing, 1 skin, 2 hair, 3 tunic, 4 eye, 5 legs, 6 pack, 7 nose.
// View 0 faces you, 1 is front three-quarter, 2 is side, 3 is back three-quarter, 4 shows the back.
// Views 1 to 3 face right; the left-facing ones are the same art, mirrored.
var art: u8[840] = [0; 840];
var pal_r: f64[24] = [0.0; 24];
var pal_g: f64[24] = [0.0; 24];
var pal_b: f64[24] = [0.0; 24];

fn mix(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }
fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}

fn lattice(ix: i64, iy: i64, n: i64, octave: i64) -> f64 {
    let x = ((ix % n) + n) % n;
    let y = ((iy % n) + n) % n;
    let s = sin(x * 127.1 + y * 311.7 + octave * 74.7 + 13.37) * 43758.5453;
    return s - floor(s);
}

fn noise(x: f64, y: f64, n: i64, octave: i64) -> f64 {
    let fx = floor(x);
    let fy = floor(y);
    let tx = x - fx;
    let ty = y - fy;
    let ux = tx * tx * (3 - 2 * tx);
    let uy = ty * ty * (3 - 2 * ty);
    let ix = fx as i64;
    let iy = fy as i64;
    let a = mix(lattice(ix, iy, n, octave), lattice(ix + 1, iy, n, octave), ux);
    let b = mix(lattice(ix, iy + 1, n, octave), lattice(ix + 1, iy + 1, n, octave), ux);
    return mix(a, b, uy);
}

fn terrain_noise(mx: i64, my: i64) -> f64 {
    var sum = 0.0;
    var amp = 0.5;
    var total_amp = 0.0;
    var n = 4;
    for o in 4 {
        let s = n / 128.0;
        sum = sum + amp * noise(mx * s, my * s, n, o);
        total_amp = total_amp + amp;
        amp = amp * 0.5;
        n = n * 2;
    }
    return sum / total_amp;
}

fn cell(x: i64, y: i64) -> i64 { (((y % 128) + 128) % 128) * 128 + ((x % 128) + 128) % 128 }

// Gentle rolling hills, a flat clearing for the village and a lake to one side. Not yet clamped to the water level.
fn raw_height(x: i64, y: i64) -> f64 {
    let n = terrain_noise(x, y);
    var h = clamp((n - 0.3) * 1.5 + 0.3, 0.0, 1.0);
    let vx = x - CX;
    let vy = y - CY;
    h = mix(0.5, h, smoothstep(13.0, 26.0, sqrt(vx * vx + vy * vy)));
    let lx = x - (CX + 31);
    let ly = y - (CY - 15);
    h = mix(0.14, h, smoothstep(6.0, 13.0, sqrt(lx * lx + ly * ly)));
    return h;
}

fn build_maps() {
    for y in 128 {
        for x in 128 { heights[cell(x, y)] = max(raw_height(x, y), WATER_LEVEL); }
    }
    for y in 128 {
        for x in 128 {
            let h = heights[cell(x, y)];
            let slope = heights[cell(x - 1, y)] - heights[cell(x + 1, y)] + heights[cell(x, y - 1)] - heights[cell(x, y + 1)];
            let grain = lattice(x, y, 128, 9);
            let vx = x - CX;
            let vy = y - CY;
            let village = 1 - smoothstep(4.0, 9.0, sqrt(vx * vx + vy * vy));
            var r = 0.0;
            var g = 0.0;
            var b = 0.0;
            if h <= WATER_LEVEL + 0.001 {
                let deep = clamp((WATER_LEVEL - raw_height(x, y)) * 5, 0.0, 1.0);
                r = mix(70.0, 26.0, deep);
                g = mix(150.0, 84.0, deep);
                b = mix(196.0, 150.0, deep);
            } else if h < 0.34 {
                r = 222.0; g = 205.0; b = 150.0;
            } else {
                let t = clamp((h - 0.34) / 0.5, 0.0, 1.0);
                r = mix(104.0, 74.0, t) + grain * 12;
                g = mix(170.0, 134.0, t) + grain * 14;
                b = mix(72.0, 56.0, t);
                // A beaten earth patch around the fire.
                r = mix(r, 158.0 + grain * 10, village * 0.8);
                g = mix(g, 124.0 + grain * 10, village * 0.8);
                b = mix(b, 82.0, village * 0.8);
            }
            var shade = 1.0;
            if h > WATER_LEVEL + 0.001 { shade = clamp(1 + slope * 4.5, 0.7, 1.3); }
            let i = cell(x, y) * 3;
            colours[i] = clamp(r * shade, 0.0, 255.0) as u8;
            colours[i + 1] = clamp(g * shade, 0.0, 255.0) as u8;
            colours[i + 2] = clamp(b * shade, 0.0, 255.0) as u8;
        }
    }
}

fn height_at(x: f64, y: f64) -> f64 {
    let fx = floor(x);
    let fy = floor(y);
    let tx = x - fx;
    let ty = y - fy;
    let ix = fx as i64;
    let iy = fy as i64;
    let a = mix(heights[cell(ix, iy)], heights[cell(ix + 1, iy)], tx);
    let b = mix(heights[cell(ix, iy + 1)], heights[cell(ix + 1, iy + 1)], tx);
    return mix(a, b, ty);
}

// ---- art tables ----
fn put_row(view: i64, frame: i64, row: i64, a: i64[7]) {
    for i in 7 { art[((view * 2 + frame) * 12 + row) * 7 + i] = a[i] as u8; }
}
// A row shared by both walk frames.
fn both(view: i64, row: i64, a: i64[7]) {
    put_row(view, 0, row, a);
    put_row(view, 1, row, a);
}
fn standing_legs(view: i64) {
    put_row(view, 0, 10, [0, 5, 5, 0, 5, 5, 0]);
    put_row(view, 0, 11, [0, 5, 5, 0, 5, 5, 0]);
    put_row(view, 1, 10, [0, 5, 5, 0, 5, 5, 0]);
    put_row(view, 1, 11, [5, 5, 0, 0, 0, 5, 5]);
}

fn build_art() {
    // Front: a face with two eyes.
    both(0, 0, [0, 0, 2, 2, 2, 0, 0]);
    both(0, 1, [0, 2, 2, 2, 2, 2, 0]);
    both(0, 2, [0, 1, 4, 1, 4, 1, 0]);
    both(0, 3, [0, 1, 1, 1, 1, 1, 0]);
    both(0, 4, [0, 0, 1, 1, 1, 0, 0]);
    both(0, 5, [0, 3, 3, 3, 3, 3, 0]);
    both(0, 6, [1, 3, 3, 3, 3, 3, 1]);
    both(0, 7, [1, 3, 3, 3, 3, 3, 1]);
    both(0, 8, [0, 3, 3, 3, 3, 3, 0]);
    both(0, 9, [0, 3, 3, 3, 3, 3, 0]);
    standing_legs(0);
    // Front three-quarter: the face has turned to the right, the nose pokes out.
    both(1, 0, [0, 0, 2, 2, 2, 0, 0]);
    both(1, 1, [0, 2, 2, 2, 2, 2, 0]);
    both(1, 2, [0, 2, 1, 4, 1, 4, 7]);
    both(1, 3, [0, 2, 1, 1, 1, 1, 0]);
    both(1, 4, [0, 0, 1, 1, 1, 0, 0]);
    both(1, 5, [0, 3, 3, 3, 3, 3, 0]);
    both(1, 6, [1, 3, 3, 3, 3, 1, 1]);
    both(1, 7, [1, 3, 3, 3, 3, 1, 1]);
    both(1, 8, [0, 3, 3, 3, 3, 3, 0]);
    both(1, 9, [0, 3, 3, 3, 3, 3, 0]);
    standing_legs(1);
    // Side: a profile with a nose, an eye and an arm swinging forward.
    both(2, 0, [0, 0, 2, 2, 2, 0, 0]);
    both(2, 1, [0, 2, 2, 2, 2, 2, 0]);
    both(2, 2, [0, 2, 2, 1, 4, 1, 7]);
    both(2, 3, [0, 2, 2, 1, 1, 1, 0]);
    both(2, 4, [0, 0, 1, 1, 1, 0, 0]);
    both(2, 5, [0, 0, 3, 3, 3, 0, 0]);
    both(2, 6, [0, 3, 3, 3, 3, 1, 1]);
    both(2, 7, [0, 3, 3, 3, 3, 0, 0]);
    both(2, 8, [0, 0, 3, 3, 3, 0, 0]);
    both(2, 9, [0, 0, 3, 3, 3, 0, 0]);
    put_row(2, 0, 10, [0, 0, 5, 0, 5, 0, 0]);
    put_row(2, 0, 11, [0, 5, 5, 0, 0, 5, 5]);
    put_row(2, 1, 10, [0, 0, 5, 5, 5, 0, 0]);
    put_row(2, 1, 11, [0, 0, 5, 5, 5, 0, 0]);
    // Back three-quarter: mostly hair and the pack.
    both(3, 0, [0, 0, 2, 2, 2, 0, 0]);
    both(3, 1, [0, 2, 2, 2, 2, 2, 0]);
    both(3, 2, [0, 2, 2, 2, 2, 1, 7]);
    both(3, 3, [0, 2, 2, 2, 1, 1, 0]);
    both(3, 4, [0, 0, 2, 2, 1, 0, 0]);
    both(3, 5, [0, 3, 3, 3, 3, 3, 0]);
    both(3, 6, [1, 3, 6, 6, 3, 1, 1]);
    both(3, 7, [1, 3, 6, 6, 3, 1, 1]);
    both(3, 8, [0, 3, 3, 3, 3, 3, 0]);
    both(3, 9, [0, 3, 3, 3, 3, 3, 0]);
    standing_legs(3);
    // Back: all hair, no face, a pack on the shoulders.
    both(4, 0, [0, 0, 2, 2, 2, 0, 0]);
    both(4, 1, [0, 2, 2, 2, 2, 2, 0]);
    both(4, 2, [0, 2, 2, 2, 2, 2, 0]);
    both(4, 3, [0, 2, 2, 2, 2, 2, 0]);
    both(4, 4, [0, 0, 2, 2, 2, 0, 0]);
    both(4, 5, [0, 3, 3, 3, 3, 3, 0]);
    both(4, 6, [1, 3, 6, 6, 6, 3, 1]);
    both(4, 7, [1, 3, 6, 6, 6, 3, 1]);
    both(4, 8, [0, 3, 3, 3, 3, 3, 0]);
    both(4, 9, [0, 3, 3, 3, 3, 3, 0]);
    standing_legs(4);
}

fn set_colour(i: i64, r: f64, g: f64, b: f64) {
    pal_r[i] = r;
    pal_g[i] = g;
    pal_b[i] = b;
}

fn build_palette() {
    set_colour(1, 236.0, 188.0, 144.0);   // skin
    set_colour(2, 88.0, 54.0, 34.0);      // hair
    set_colour(3, 52.0, 104.0, 232.0);    // tunic
    set_colour(4, 24.0, 20.0, 40.0);      // eye
    set_colour(5, 74.0, 54.0, 42.0);      // legs
    set_colour(6, 168.0, 112.0, 56.0);    // pack
    set_colour(7, 206.0, 142.0, 104.0);   // nose
    set_colour(8, 44.0, 128.0, 62.0);     // leaves
    set_colour(9, 86.0, 172.0, 74.0);     // sunlit leaves
    set_colour(10, 112.0, 76.0, 46.0);    // trunk
    set_colour(11, 178.0, 128.0, 84.0);   // hut wall
    set_colour(12, 196.0, 156.0, 72.0);   // thatch
    set_colour(13, 224.0, 188.0, 98.0);   // thatch highlight
    set_colour(14, 58.0, 38.0, 28.0);     // door
    set_colour(15, 255.0, 140.0, 30.0);   // flame
    set_colour(16, 255.0, 226.0, 96.0);   // flame core
    set_colour(17, 26.0, 84.0, 48.0);     // shaded leaves
    set_colour(18, 238.0, 196.0, 58.0);   // yellow tunic
    set_colour(19, 132.0, 90.0, 60.0);    // hut wall in shade
}

// ---- world set-up ----
fn add_object(k: i64, x: f64, y: f64) {
    kind[total] = k;
    wx[total] = x;
    wy[total] = y;
    total = total + 1;
}

fn build_world() {
    for i in FOLLOWERS {
        // The last four walk a wide circle out over the hills, the others stay near the fire.
        walk_r[i] = if i >= FOLLOWERS - 4 { 22.0 + (i % 2) * 3 } else { 4.0 + (i % 6) * 1.3 };
        let dir = if i % 3 == 0 { -1.0 } else { 1.0 };
        walk_w[i] = dir * (1.5 + (i % 4) * 0.25) / walk_r[i];
        walk_phase[i] = i * 2.4;
        add_object(0, CX, CY);
    }
    add_object(1, CX, CY);
    for i in 3 { add_object(2, CX + cos(0.6 + i * 2.1) * 13.5, CY + sin(0.6 + i * 2.1) * 13.5); }
    // Trees are scattered on the dry grass, outside the village.
    var placed = 0;
    for i in 90 {
        let tx = CX + (lattice(i, 3, 128, 31) - 0.5) * 80;
        let ty = CY + (lattice(i, 7, 128, 32) - 0.5) * 80;
        let dx = tx - CX;
        let dy = ty - CY;
        let h = height_at(tx, ty);
        if placed < 26 && dx * dx + dy * dy > 20 * 20 && h > 0.4 {
            add_object(3, tx, ty);
            placed = placed + 1;
        }
    }
    // Stars, fixed in the sky.
    for i in 16000 {
        let s = sin(i * 12.9898 + 4.1) * 43758.5453;
        let f = s - floor(s);
        stars[i] = if f > 0.988 { (110 + (f - 0.988) * 12000) as u8 } else { 0 };
    }
}

fn follower_x(i: i64, t: f64) -> f64 {
    let a = walk_phase[i] + walk_w[i] * t;
    return CX + cos(a) * (walk_r[i] + 0.8 * sin(t * 0.6 + i));
}
fn follower_y(i: i64, t: f64) -> f64 {
    let a = walk_phase[i] + walk_w[i] * t;
    return CY + sin(a) * (walk_r[i] + 0.8 * sin(t * 0.6 + i));
}

// ---- drawing the cards ----
// The colour a card has at one of its pixels: 0 means see-through.
fn follower_texel(view: i64, frame: i64, gx: i64, gy: i64) -> i64 {
    return art[((view * 2 + frame) * 12 + gy) * 7 + gx] as i64;
}
// Round things do not need direction frames: a tree or a hut looks the same from every side,
// so each is a single card.
fn tree_texel(gx: i64, gy: i64) -> i64 {
    let ex = (gx - 5.0) / 5.3;
    let ey = (gy - 6.5) / 6.7;
    if ex * ex + ey * ey <= 1.0 {
        let v = (5 - gx) * 0.5 + (6.5 - gy) * 0.6 + (lattice(gx, gy, 64, 5) - 0.5) * 3;
        if v > 1.6 { return 9; }
        if v < -2.2 { return 17; }
        return 8;
    }
    if gy >= 13 && gx >= 4 && gx <= 6 { return 10; }
    return 0;
}
fn hut_texel(gx: i64, gy: i64) -> i64 {
    if gy < 6 {
        let half = 1.5 + gy * 1.3;
        if abs(gx - 7.5) <= half { return if (gx + gy) % 3 == 0 { 13 } else { 12 }; }
        return 0;
    }
    if gx >= 2 && gx <= 13 {
        if gx >= 6 && gx <= 9 && gy >= 8 { return 14; }
        return if gx >= 11 { 19 } else { 11 };
    }
    return 0;
}
fn fire_texel(gx: i64, gy: i64, flick: i64) -> i64 {
    if gy == 5 { return if gx >= 0 && gx <= 4 { 10 } else { 0 }; }
    let half = (gy + 1) * 0.5 - 0.2;
    if abs(gx - 2.0 + (flick - 1) * 0.5 * (4 - gy) / 4.0) <= half {
        return if gy >= 3 && abs(gx - 2) <= 0.8 { 16 } else { 15 };
    }
    return 0;
}

// Which of the five views shows for a unit facing (fx, fy), seen along (dx, dy) from the camera.
// The angle between where it faces and where the camera is decides: 0 is facing you, 4 is its back.
// Negative means it faces the left of the screen, so the right-facing art is mirrored.
fn direction_view(fx: f64, fy: f64, dx: f64, dy: f64) -> i64 {
    let len = sqrt(dx * dx + dy * dy);
    let along = (fx * dx + fy * dy) / len;
    let across = (fx * -dy + fy * dx) / len;
    let angle = atan2(across, -along);
    return floor(angle / (PI / 4) + 0.5) as i64;
}

// A soft dark ellipse on the ground under the feet. Its depth is the ground's depth at each row,
// so a hill in front can hide it too.
fn blob_shadow(i: i64, radius: f64, strength: f64, depth_test: bool) {
    let z = seen_z[i];
    let rx = radius * FOCAL / z;
    let ry = max(radius * (seen_ground[i]) * FOCAL / (z * z), 0.6);
    let x0 = max(floor(seen_x[i] - rx), 0.0) as i64;
    let x1 = min(ceil(seen_x[i] + rx), 159.0) as i64;
    let y0 = max(floor(seen_y[i] - ry), 0.0) as i64;
    let y1 = min(ceil(seen_y[i] + ry), 99.0) as i64;
    for y in y1 - y0 + 1 {
        for x in x1 - x0 + 1 {
            let sx = x0 + x;
            let sy = y0 + y;
            let ddx = (sx + 0.5 - seen_x[i]) / rx;
            let ddy = (sy + 0.5 - seen_y[i]) / ry;
            let d2 = ddx * ddx + ddy * ddy;
            if d2 < 1.0 {
                // Rows below the feet are nearer ground, rows above are further.
                let ground_z = z - (sy + 0.5 - seen_y[i]) * z * z / (seen_ground[i] * FOCAL);
                let p = sy * 160 + sx;
                if !depth_test || ground_z < zbuf[p] + DEPTH_BIAS {
                    let dark = 1 - strength * (1 - d2) * 0.9;
                    let q = p * 4;
                    pixels[q] = (pixels[q] * dark) as u8;
                    pixels[q + 1] = (pixels[q + 1] * dark) as u8;
                    pixels[q + 2] = (pixels[q + 2] * dark) as u8;
                }
            }
        }
    }
}

// Draw one card. It is always a flat rectangle facing the screen, with its feet at the ground point.
// The art is picked per kind (and per view for followers), and every pixel is tested against the depth buffer.
fn draw_card(i: i64, time: f64, frames: bool, depth_test: bool, fog_far: f64) {
    let k = kind[i];
    var cols = 7;
    var rows = 12;
    if k == 1 { cols = 5; rows = 6; }
    if k == 2 { cols = 16; rows = 12; }
    if k == 3 { cols = 11; rows = 20; }
    let ps = seen_size[i];
    let left = seen_x[i] - cols * ps * 0.5;
    let top = seen_y[i] - rows * ps;
    let z = seen_z[i];
    var view = 0;
    var mirror = false;
    var frame = 0;
    var tunic = 3;
    if k == 0 {
        if frames {
            // Pick one of the pre-drawn views from the angle between the way it faces and the way the camera looks at it.
            let sector = direction_view(face_x[i], face_y[i], wx[i] - eye_x, wy[i] - eye_y);
            view = abs(sector);
            mirror = sector < 0;
        }
        frame = (time * 3.5 + i * 0.37) as i64 % 2;
        if i % 5 == 0 { tunic = 18; }
    }
    let fog = smoothstep(0.35, 1.0, z / fog_far) * 0.6;
    let x0 = max(floor(left), 0.0) as i64;
    let x1 = min(ceil(left + cols * ps), 160.0) as i64;
    let y0 = max(floor(top), 0.0) as i64;
    let y1 = min(ceil(top + rows * ps), 100.0) as i64;
    let flick = (time * 9) as i64 % 3;
    for y in y1 - y0 {
        for x in x1 - x0 {
            let sx = x0 + x;
            let sy = y0 + y;
            var gx = floor((sx + 0.5 - left) / ps) as i64;
            let gy = floor((sy + 0.5 - top) / ps) as i64;
            if mirror { gx = cols - 1 - gx; }
            if gx >= 0 && gx < cols && gy >= 0 && gy < rows {
                var c = 0;
                if k == 0 { c = follower_texel(view, frame, gx, gy); }
                if k == 1 { c = fire_texel(gx, gy, flick); }
                if k == 2 { c = hut_texel(gx, gy); }
                if k == 3 { c = tree_texel(gx, gy); }
                if c == 3 { c = tunic; }
                let p = sy * 160 + sx;
                if c > 0 && (!depth_test || z < zbuf[p] + DEPTH_BIAS) {
                    let q = p * 4;
                    pixels[q] = mix(pal_r[c], 118.0, fog) as u8;
                    pixels[q + 1] = mix(pal_g[c], 168.0, fog) as u8;
                    pixels[q + 2] = mix(pal_b[c], 228.0, fog) as u8;
                    zbuf[p] = z;
                }
            }
        }
    }
}

export "billboard-sprites" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !ready {
        build_maps();
        build_art();
        build_palette();
        build_world();
        ready = true;
    }
    let use_frames = toggle("frames");
    let depth_test = toggle("depth");
    let shadows = toggle("shadows");

    // The camera circles the village, always looking at the fire. The pointer sets the angle while it is over the picture.
    let orbit = if hover { (px - 80) / 80 * 2.6 + 0.8 } else { time * 0.22 + 0.5 };
    let fwd_x = cos(orbit);
    let fwd_y = sin(orbit);
    let right_x = -fwd_y;
    let right_y = fwd_x;
    let cam_x = CX - fwd_x * 28;
    let cam_y = CY - fwd_y * 28;
    eye_x = cam_x;
    eye_y = cam_y;
    let cam_h = max(0.5 * HEIGHT_SCALE + 12, height_at(cam_x, cam_y) * HEIGHT_SCALE + 5);

    // Sky: bright air at the planet's edge, fading up into stars. The edge of the planet
    // is at a different row in each column because the ground bends away with true distance.
    let star_shift = ((orbit * 70) as i64 % 160 + 160) % 160;
    for x in 160 {
        let side = (x - 79.5) / FOCAL;
        let limb = HORIZON + 2 * sqrt(cam_h * CURVE * (1 + side * side)) * FOCAL;
        for y in 100 {
            let t = clamp((limb - y) / 22.0, 0.0, 1.0);
            let air = pow(1 - t, 3.0);
            var r = mix(5.0, 118.0, air);
            var g = mix(8.0, 168.0, air);
            var b = mix(30.0, 228.0, air);
            let star = stars[y * 160 + (x + star_shift) % 160] as f64;
            if star > 0 && air < 0.5 {
                let s = star * (1 - air * 2);
                r = r + s; g = g + s; b = b + s;
            }
            put_rgb(pixels[..], x, y, r, g, b);
            zbuf[y * 160 + x] = 1000000.0;
        }
    }

    // Ground, one column at a time, nearest ground first. Height lost to the curve is CURVE * distance^2,
    // where distance is real distance from the camera, not just depth, so the horizon sags at the sides.
    for x in 160 {
        let side = (x - 79.5) / FOCAL;
        let dir_x = fwd_x + right_x * side;
        let dir_y = fwd_y + right_y * side;
        let bend = CURVE * (1 + side * side);
        let far = sqrt(cam_h / bend) * 1.02;
        var ymin = 100;
        var z = 3.0;
        while z < far && ymin > 0 {
            let mx = cam_x + dir_x * z;
            let my = cam_y + dir_y * z;
            let h = height_at(mx, my) * HEIGHT_SCALE;
            let top = HORIZON + (cam_h - h + bend * z * z) / z * FOCAL;
            let sy = clamp(floor(top), 0.0, 100.0) as i64;
            if sy < ymin {
                let ci = cell(floor(mx) as i64, floor(my) as i64) * 3;
                let fog = smoothstep(0.35, 1.0, z / far);
                let r = mix(colours[ci] as f64, 118.0, fog);
                let g = mix(colours[ci + 1] as f64, 168.0, fog);
                let b = mix(colours[ci + 2] as f64, 228.0, fog);
                for y in ymin - sy {
                    put_rgb(pixels[..], x, sy + y, r, g, b);
                    zbuf[(sy + y) * 160 + x] = z;
                }
                ymin = sy;
            }
            z = z + 0.35 + z * 0.025;
        }
    }

    // Move the followers and work out where every card lands on screen.
    let t = time;
    for i in FOLLOWERS {
        let x = follower_x(i, t);
        let y = follower_y(i, t);
        let nx = follower_x(i, t + 0.1);
        let ny = follower_y(i, t + 0.1);
        let len = sqrt((nx - x) * (nx - x) + (ny - y) * (ny - y));
        wx[i] = x;
        wy[i] = y;
        face_x[i] = (nx - x) / len;
        face_y[i] = (ny - y) / len;
    }
    var shown = 0;
    for i in total {
        let dx = wx[i] - cam_x;
        let dy = wy[i] - cam_y;
        let z = dx * fwd_x + dy * fwd_y;
        // Cards past the curve of the planet are hidden, and so are ones right on top of the camera.
        if z > 10.0 && dx * dx + dy * dy < cam_h / CURVE * 0.92 {
            // A card sits at a 3D point, so it projects like any other point, scaled by 1 / depth.
            // The ground bends with the same curve as the terrain.
            let g = height_at(wx[i], wy[i]) * HEIGHT_SCALE;
            let up = cam_h - g + CURVE * (dx * dx + dy * dy);
            seen_z[i] = z;
            seen_x[i] = 79.5 + (dx * right_x + dy * right_y) / z * FOCAL;
            seen_y[i] = HORIZON + up / z * FOCAL;
            seen_size[i] = CELL * FOCAL / z * (if kind[i] == 1 { 1.5 } else { 1.0 });
            seen_ground[i] = max(up, 1.0);
            order[shown] = i;
            shown = shown + 1;
        }
    }
    // Far to near, so near cards paint over far ones.
    for a in shown {
        let cur = order[a];
        var b = a;
        while b > 0 && seen_z[order[b - 1]] < seen_z[cur] {
            order[b] = order[b - 1];
            b = b - 1;
        }
        order[b] = cur;
    }

    if shadows {
        for a in shown {
            let i = order[a];
            let k = kind[i];
            var radius = 1.0;
            if k == 1 { radius = 1.0; }
            if k == 2 { radius = 2.4; }
            if k == 3 { radius = 2.2; }
            blob_shadow(i, radius, 0.7, depth_test);
        }
    }
    for a in shown {
        let i = order[a];
        draw_card(i, time, use_frames, depth_test, 75.0);
    }
    pixel_buffer(pixels[..], 160, 100);
}
