namespace voxel_terrain_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0; 64000];

// The two maps, 128 x 128 and wrapping at the edges: how high each cell is, and what colour it is.
var heights: f64[16384] = [0.0; 16384];
var colours: u8[49152] = [0; 49152];
var ready = false;

// The camera: a spot on the map, a heading and a height.
var cam_x = 20.0;
var cam_y = 30.0;
var heading = 0.6;
var cam_h = 30.0;

let WATER_LEVEL = 0.28;

fn mix(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }
fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}

// Random number for a lattice point. n is the lattice size, so the noise wraps around.
fn lattice(ix: i64, iy: i64, n: i64, octave: i64) -> f64 {
    let x = ((ix % n) + n) % n;
    let y = ((iy % n) + n) % n;
    let s = sin(x * 127.1 + y * 311.7 + octave * 74.7 + 13.37) * 43758.5453;
    return s - floor(s);
}

// Smooth value noise on a wrapping lattice of n x n points.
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

// Five layers of noise, each twice as fine and half as strong.
fn terrain_noise(mx: i64, my: i64) -> f64 {
    var sum = 0.0;
    var amp = 0.5;
    var total = 0.0;
    var n = 4;
    for o in 5 {
        let s = n / 128.0;
        sum = sum + amp * noise(mx * s, my * s, n, o);
        total = total + amp;
        amp = amp * 0.5;
        n = n * 2;
    }
    return sum / total;
}

fn cell(x: i64, y: i64) -> i64 { (((y % 128) + 128) % 128) * 128 + ((x % 128) + 128) % 128 }

// Build both maps once. Height comes from noise, colour from height, with the slope baked in as light.
fn build_maps() {
    for y in 128 {
        for x in 128 {
            let raw = terrain_noise(x, y);
            let h = clamp((raw - 0.25) * 1.8, 0.0, 1.0);
            heights[cell(x, y)] = max(h, WATER_LEVEL);
        }
    }
    for y in 128 {
        for x in 128 {
            let h = heights[cell(x, y)];
            // Slope towards the light, which shines from the top left.
            let slope = heights[cell(x - 1, y)] - heights[cell(x + 1, y)] + heights[cell(x, y - 1)] - heights[cell(x, y + 1)];
            let grain = lattice(x, y, 128, 9);
            var r = 0.0;
            var g = 0.0;
            var b = 0.0;
            if h <= WATER_LEVEL + 0.001 {
                // Water: deeper where the raw noise sits lower.
                let deep = clamp((0.5 - terrain_noise(x, y)) * 3, 0.0, 1.0);
                r = mix(60.0, 22.0, deep);
                g = mix(130.0, 70.0, deep);
                b = mix(176.0, 128.0, deep);
            } else if h < 0.35 {
                r = 214.0; g = 196.0; b = 140.0;
            } else if h < 0.68 {
                let t = (h - 0.35) / 0.33;
                r = mix(96.0, 52.0, t) + grain * 10;
                g = mix(158.0, 112.0, t) + grain * 12;
                b = mix(70.0, 52.0, t);
            } else if h < 0.82 {
                let t = (h - 0.68) / 0.14;
                r = mix(120.0, 150.0, t) + grain * 14;
                g = mix(106.0, 134.0, t) + grain * 12;
                b = mix(92.0, 124.0, t) + grain * 10;
            } else {
                let t = smoothstep(0.82, 0.92, h);
                r = mix(146.0, 246.0, t);
                g = mix(134.0, 248.0, t);
                b = mix(124.0, 252.0, t);
            }
            var shade = 1.0;
            if h > WATER_LEVEL + 0.001 { shade = clamp(1 + slope * 5.5, 0.55, 1.45); }
            let i = cell(x, y) * 3;
            colours[i] = clamp(r * shade, 0.0, 255.0) as u8;
            colours[i + 1] = clamp(g * shade, 0.0, 255.0) as u8;
            colours[i + 2] = clamp(b * shade, 0.0, 255.0) as u8;
        }
    }
    ready = true;
}

// Height at any spot, blending the four nearest cells so hills are smooth up close.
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

export "voxel-terrain" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !ready { build_maps(); }
    let far = number_control("far", 110);
    let tall = number_control("tall", 1);
    let flat = toggle("flat");
    let scale = if flat { 0.0 } else { 36.0 * tall };

    // Fly forward, weaving a little. The pointer steers instead while it is over the picture.
    let step = min(dt, 0.05);
    let turn = if hover { (px - 80) / 80 * 1.1 } else { sin(time * 0.35) * 0.45 };
    heading = heading + turn * step;
    cam_x = cam_x + cos(heading) * 14 * step;
    cam_y = cam_y + sin(heading) * 14 * step;

    // Stay above the ground under the camera, and a little above the ground ahead.
    var ahead = height_at(cam_x, cam_y);
    ahead = max(ahead, height_at(cam_x + cos(heading) * 10, cam_y + sin(heading) * 10));
    ahead = max(ahead, height_at(cam_x + cos(heading) * 22, cam_y + sin(heading) * 22));
    ahead = max(ahead, height_at(cam_x + cos(heading) * 36, cam_y + sin(heading) * 36) - 0.08);
    var want = ahead * scale + 26 + 4 * sin(time * 0.6);
    if hover { want = want + (50 - py) * 0.5; }
    cam_h = cam_h + (want - cam_h) * min(1.0, step * 3);

    let horizon = 30.0;
    let focal = 80.0;
    let fwd_x = cos(heading);
    let fwd_y = sin(heading);
    // The sideways direction of the screen, as wide as the view.
    let right_x = -fwd_y;
    let right_y = fwd_x;

    // Sky: a gradient that ends in the same colour as the fog.
    for y in 100 {
        let t = clamp(y / horizon, 0.0, 1.0);
        let sr = mix(62.0, 196.0, t * t);
        let sg = mix(112.0, 218.0, t * t);
        let sb = mix(196.0, 236.0, t * t);
        for x in 160 { put_rgb(pixels[..], x, y, sr, sg, sb); }
    }

    // One column at a time. Walk away from the camera along that column's ray, and draw a strip
    // only where the ground sticks up above everything nearer. ymin is the highest pixel drawn so far.
    for x in 160 {
        let side = (x - 79.5) / focal;
        let dir_x = fwd_x + right_x * side;
        let dir_y = fwd_y + right_y * side;
        var ymin = 100;
        var z = 1.0;
        while z < far && ymin > 0 {
            let mx = cam_x + dir_x * z;
            let my = cam_y + dir_y * z;
            let h = height_at(mx, my) * scale;
            let top = horizon + (cam_h - h) / z * focal;
            let sy = clamp(floor(top), 0.0, 100.0) as i64;
            if sy < ymin {
                let ci = cell(floor(mx) as i64, floor(my) as i64) * 3;
                let fog = smoothstep(0.25, 1.0, z / far);
                // Water gets a faint shine, and nothing shows from beyond the fog.
                let r = mix(colours[ci] as f64, 196.0, fog);
                let g = mix(colours[ci + 1] as f64, 218.0, fog);
                let b = mix(colours[ci + 2] as f64, 236.0, fog);
                for y in ymin - sy {
                    put_rgb(pixels[..], x, sy + y, r, g, b);
                }
                ymin = sy;
            }
            // Take bigger steps as the ground gets further away and smaller on screen.
            z = z + 0.35 + z * 0.025;
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
