namespace aurora_3d_lesson;
import stage;
import std;
import math;

// An aurora you can look around in. There is no curtain mesh. Every pixel is a ray into the
// sky, and the ray crosses a stack of flat, invisible sheets. Each sheet carries the same
// wavy stripes, so the stripes line up into tall curtains.

var pixels: u8[64000] = [0; 64000];

// A 64 x 64 table of random numbers that wraps, read with smooth blending between entries.
var table: f64[4096] = [0.0; 4096];
// A bigger table for the stars.
var stars: f64[65536] = [0.0; 65536];
var ready = false;

fn build() {
    for i in 4096 {
        let s = sin(i * 12.9898 + 4.1) * 43758.5453;
        table[i] = s - floor(s);
    }
    for i in 65536 {
        let s = sin(i * 78.233 + 1.7) * 24634.6345;
        stars[i] = s - floor(s);
    }
    ready = true;
}

fn mix(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }
fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}

// Smooth noise between 0 and 1. The +1000 keeps the numbers positive so a cast rounds down.
fn noise(x: f64, y: f64) -> f64 {
    let px = x + 1000.0;
    let py = y + 1000.0;
    let ix = px as i64;
    let iy = py as i64;
    let tx = px - ix;
    let ty = py - iy;
    let ux = tx * tx * (3 - 2 * tx);
    let uy = ty * ty * (3 - 2 * ty);
    let x0 = ix % 64;
    let x1 = (ix + 1) % 64;
    let y0 = (iy % 64) * 64;
    let y1 = ((iy + 1) % 64) * 64;
    let a = table[y0 + x0] + (table[y0 + x1] - table[y0 + x0]) * ux;
    let b = table[y1 + x0] + (table[y1 + x1] - table[y1 + x0]) * ux;
    return a + (b - a) * uy;
}

// Narrow bright lines, one per whole number of x.
fn stripe(x: f64, width: f64) -> f64 {
    let f = x + 1000.0;
    let s = f - (f as i64);
    let tri = 1 - abs(s * 2 - 1);
    return smoothstep(1 - width, 1.0, tri);
}

// How bright the aurora is above one spot on the map. Height is not an input: the same
// pattern at every height is what turns a line on the map into a curtain in the sky.
fn curtain(x: f64, z: f64, time: f64, warp: f64) -> f64 {
    // Only some of the sky has aurora at all.
    let patch = smoothstep(0.3, 0.55, noise(x * 0.09 + time * 0.012, z * 0.09 + 7.7));
    if patch <= 0.0 { return 0.0; }
    // Push the spot sideways by a slow noise field, so straight stripes become winding ones.
    let fx = (noise(x * 0.11 + time * 0.03, z * 0.11) - 0.5) * 7.0 * warp;
    let fz = (noise(x * 0.11 + 31.4, z * 0.11 - time * 0.03) - 0.5) * 7.0 * warp;
    let qx = x + fx;
    let qz = z + fz;
    let a = stripe(qx * 0.3, 0.34);
    let b = stripe(qx * 0.51 + 0.4, 0.22) * 0.7;
    let band = max(a, b);
    if band <= 0.0 { return 0.0; }
    // Fine streaks along the curtain. They are fixed on the map, so they run straight up.
    let rays = 0.45 + 0.55 * noise(qx * 0.4 + time * 0.2, qz * 3.1);
    return band * patch * rays;
}

export "aurora-3d" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !ready { build(); }
    let layers = clamp(number_control("layers", 12) + 0.5, 1.0, 16.0) as i64;
    let warp = if toggle("warp") { 1.0 } else { 0.0 };
    let by_height = toggle("colour");

    // Look around: slowly on its own, or wherever the pointer is.
    var yaw = sin(time * 0.13) * 0.7;
    var pitch = 0.5 + sin(time * 0.09) * 0.06;
    if hover {
        yaw = (px - 80) / 80 * 1.3;
        pitch = 0.5 + (50 - py) / 50 * 0.35;
    }
    let cp = cos(pitch);
    let sp = sin(pitch);
    let cy = cos(yaw);
    let sy = sin(yaw);
    let focal = 85.0;
    let low = 1.0;       // height of the bottom sheet
    let high = 1.75;     // height of the top sheet

    for y in 100 {
        let v = 49.5 - y;
        // Tilt the ray up by the pitch.
        let up = v * cp + focal * sp;
        let ahead = -v * sp + focal * cp;
        for x in 160 {
            let side = x - 79.5;
            // Turn it by the yaw.
            let dx = side * cy + ahead * sy;
            let dz = -side * sy + ahead * cy;
            let len = sqrt(dx * dx + up * up + dz * dz);
            let ny = up / len;

            // Night sky, a little lighter toward the horizon.
            let g = clamp(1 - ny * 1.6, 0.0, 1.0);
            var r = mix(5.0, 22.0, g * g);
            var gr = mix(8.0, 34.0, g * g);
            var b = mix(22.0, 58.0, g * g);

            if ny > 0.0 {
                // Stars, fixed to the sky so they turn with the view.
                let su = (dx / len * 110 + 128) as i64;
                let sv = (dz / len * 110 + 128) as i64;
                let star = stars[(sv % 256) * 256 + su % 256];
                if star > 0.994 {
                    let glint = (star - 0.994) / 0.006 * (0.6 + 0.4 * sin(time * 3 + star * 900));
                    r = r + 200 * glint;
                    gr = gr + 200 * glint;
                    b = b + 220 * glint;
                }
            }

            if ny > 0.1 {
                // Walk the ray through the sheets, nearest first.
                var ar = 0.0;
                var ag = 0.0;
                var ab = 0.0;
                var seen = 0.0;
                for i in layers {
                    let hf = if layers > 1 { i / (layers - 1.0) } else { 0.3 };
                    let h = mix(low, high, hf);
                    // Where the ray crosses a flat sheet at this height.
                    let t = h / up;
                    let c = curtain(dx * t * 2.6, dz * t * 2.6, time, warp);
                    if c > 0.0 {
                        // Sharp at the bottom edge, fading away toward the top.
                        let shape = smoothstep(0.0, 0.12, hf + 0.02) * smoothstep(1.05, 0.35, hf);
                        let a = clamp(c * shape * 9.0 / layers, 0.0, 1.0);
                        var cr = 70.0;
                        var cg = 255.0;
                        var cb = 150.0;
                        if by_height {
                            let k = smoothstep(0.25, 1.0, hf);
                            cr = mix(50.0, 215.0, k);
                            cg = mix(255.0, 70.0, k);
                            cb = mix(140.0, 255.0, k);
                        }
                        let add = (1 - seen) * a;
                        ar = ar + cr * add;
                        ag = ag + cg * add;
                        ab = ab + cb * add;
                        seen = seen + add;
                        if seen > 0.95 { break; }
                    }
                }
                // Fade it out near the horizon, where the sheets would stretch away for ever.
                let fade = smoothstep(0.1, 0.42, ny);
                r = r * (1 - seen * fade * 0.5) + ar * fade;
                gr = gr * (1 - seen * fade * 0.5) + ag * fade;
                b = b * (1 - seen * fade * 0.5) + ab * fade;
            }

            // A treeline, then snow that takes a little of the sky's green.
            let turn = dx / sqrt(dx * dx + dz * dz + 0.0001);
            let ridge = 0.035 + 0.05 * noise(turn * 9 + (if dz < 0 { 40.0 } else { 0.0 }), 3.3)
                + 0.03 * stripe(turn * 46, 0.9) * noise(turn * 30, 9.1);
            if ny < ridge {
                if ny > -0.02 {
                    r = 4.0; gr = 8.0; b = 12.0;
                } else {
                    let far = clamp(-ny * 2.2, 0.0, 1.0);
                    r = mix(12.0, 30.0, far);
                    gr = mix(30.0, 44.0, far);
                    b = mix(40.0, 66.0, far);
                }
            }
            put_rgb(pixels[..], x, y, min(r, 255.0), min(gr, 255.0), min(b, 255.0));
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
