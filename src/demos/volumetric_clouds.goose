namespace volumetric_clouds_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];
// One cloud result per marched ray: light (already multiplied by opacity) and opacity.
var cloud_r: f64[4000] = [0.0; 4000];
var cloud_g: f64[4000] = [0.0; 4000];
var cloud_b: f64[4000] = [0.0; 4000];
var cloud_a: f64[4000] = [0.0; 4000];

// A small 32 x 32 x 32 table that wraps around. Two bytes per cell: a Worley value (round puffs) and a plain random value.
var tex: u8[65536] = [0; 65536];
var ready = false;
// Counts frames. Half the rays are marched each frame, in a checkerboard, and the rest keep last frame's result.
var frame = 0;

// Where the horizon sits on screen, and how far the camera "zooms".
let HORIZON = 76.0;
let FOCAL = 80.0;
// The cloud slab: clouds exist only between these two heights above the camera.
let SLAB_LOW = 1.0;
let SLAB_HIGH = 3.4;
let STEPS = 22;
// Clouds are marched on a grid half the screen's size, then stretched back up. Sky, sun and land stay sharp.
let CW = 80;
let CH = 50;

// This frame's settings.
var coverage = 0.5;
var light_march = true;
var wind = 0.0;
var sun_x = 0.0;
var sun_y = 0.5;
var sun_z = 0.8;
// Sun colour and sky colours for this sun height (linear, 0 to 1).
var sun_r = 1.0;
var sun_g = 1.0;
var sun_b = 1.0;
var hz_r = 0.7;
var hz_g = 0.8;
var hz_b = 0.9;
var top_r = 0.2;
var top_g = 0.4;
var top_b = 0.8;

fn mix(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }
fn fract(x: f64) -> f64 { x - floor(x) }
fn hash(i: f64) -> f64 { fract(sin(i * 12.9898 + 4.1414) * 43758.5453) }
fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}

// Build the noise table once. Worley: one random point in every 4 x 4 x 4 block, value = closeness to the nearest point.
fn setup() {
    for i in 32768 {
        tex[i * 2 + 1] = (hash(i) * 255.0) as u8;
    }
    for z in 32 {
        for y in 32 {
            for x in 32 {
                var best = 99.0;
                for dz in 3 {
                    for dy in 3 {
                        for dx in 3 {
                            let bx = (x / 4 + dx + 7) % 8;
                            let by = (y / 4 + dy + 7) % 8;
                            let bz = (z / 4 + dz + 7) % 8;
                            let k = (bz * 8 + by) * 8 + bx + 1000;
                            // Point position in cells, measured from this cell, unwrapped.
                            let px = (x / 4 + dx - 1) * 4 + hash(k) * 4.0 - x;
                            let py = (y / 4 + dy - 1) * 4 + hash(k + 500.0) * 4.0 - y;
                            let pz = (z / 4 + dz - 1) * 4 + hash(k + 900.0) * 4.0 - z;
                            let d = px * px + py * py + pz * pz;
                            if d < best { best = d; }
                        }
                    }
                }
                let v = 1.0 - clamp(sqrt(best) / 3.6, 0.0, 1.0);
                tex[((z * 32 + y) * 32 + x) * 2] = (v * 255.0) as u8;
            }
        }
    }
    ready = true;
}

// Trilinear lookup into the table. ch picks Worley (0) or random value (1).
fn lookup(x: f64, y: f64, z: f64, ch: i64) -> f64 {
    let fx = floor(x);
    let fy = floor(y);
    let fz = floor(z);
    let tx = x - fx;
    let ty = y - fy;
    let tz = z - fz;
    let ux = tx * tx * (3 - 2 * tx);
    let uy = ty * ty * (3 - 2 * ty);
    let uz = tz * tz * (3 - 2 * tz);
    let ix = (fx - 32.0 * floor(fx / 32.0)) as i64;
    let iy = (fy - 32.0 * floor(fy / 32.0)) as i64;
    let iz = (fz - 32.0 * floor(fz / 32.0)) as i64;
    let jx = if ix == 31 { 0 } else { ix + 1 };
    let jy = if iy == 31 { 0 } else { iy + 1 };
    let jz = if iz == 31 { 0 } else { iz + 1 };
    let x0 = ix * 2048;
    let x1 = jx * 2048;
    let y0 = iy * 64;
    let y1 = jy * 64;
    let z0 = iz * 2 + ch;
    let z1 = jz * 2 + ch;
    let a = mix(mix(tex[x0 + y0 + z0], tex[x1 + y0 + z0], ux), mix(tex[x0 + y1 + z0], tex[x1 + y1 + z0], ux), uy);
    let b = mix(mix(tex[x0 + y0 + z1], tex[x1 + y0 + z1], ux), mix(tex[x0 + y1 + z1], tex[x1 + y1 + z1], ux), uy);
    return mix(a, b, uz) * (1.0 / 255.0);
}

// The same lookup flattened to one layer of the table, for the 2D weather map: four reads instead of eight.
fn lookup2(x: f64, z: f64) -> f64 {
    let fx = floor(x);
    let fz = floor(z);
    let tx = x - fx;
    let tz = z - fz;
    let ux = tx * tx * (3 - 2 * tx);
    let uz = tz * tz * (3 - 2 * tz);
    let ix = (fx - 32.0 * floor(fx / 32.0)) as i64;
    let iz = (fz - 32.0 * floor(fz / 32.0)) as i64;
    let jx = if ix == 31 { 0 } else { ix + 1 };
    let jz = if iz == 31 { 0 } else { iz + 1 };
    let a = mix(tex[ix * 2048 + iz * 2 + 1], tex[jx * 2048 + iz * 2 + 1], ux);
    let b = mix(tex[ix * 2048 + jz * 2 + 1], tex[jx * 2048 + jz * 2 + 1], ux);
    return mix(a, b, uz) * (1.0 / 255.0);
}

// The weather map: a slow 2D pattern that says where there is cloud at all. Coverage pushes it up or down.
fn weather(x: f64, z: f64) -> f64 {
    let big = 0.7 * lookup2(x * 0.12, z * 0.12);
    // If even the best case for the second layer of noise leaves the sky empty, stop here.
    if big + 0.3 - 0.72 + coverage * 0.62 < 0.0 { return 0.0; }
    let w = big + 0.3 * lookup2(x * 0.31 + 9.0, z * 0.31);
    return clamp((w - 0.72 + coverage * 0.62) * 3.2, 0.0, 1.0);
}

// Height gradient: flat round bottom, fat top. h is 0 at the bottom of the slab and 1 at the top, cov sets how tall a cloud grows.
fn gradient(h: f64, cov: f64) -> f64 {
    let bottom = smoothstep(0.0, 0.1, h);
    let top = 1.0 - smoothstep(cov * 0.45, cov * 0.45 + 0.5, h);
    return bottom * top;
}

// The big shape: round Worley puffs blended with smooth noise, shaped by height and cut by coverage.
fn shape(x: f64, y: f64, z: f64, h: f64, cov: f64) -> f64 {
    let n = 0.8 * lookup(x * 1.6, y * 1.6, z * 1.6, 0) + 0.2 * lookup(x * 0.7 + 5.0, y * 0.7, z * 0.7 + 3.0, 1);
    return n * gradient(h, cov) * 1.7 - 0.46 + cov * 0.1;
}

// Fast stand-in for exp(-x): the host's exp is a call out of Wasm, too slow to use per sample.
fn fall(x: f64) -> f64 { 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x) }

// Henyey-Greenstein: how much light scatters towards the viewer. g near 1 is a tight forward lobe (the silver lining).
fn phase(c: f64, g: f64) -> f64 {
    let g2 = g * g;
    let d = 1.0 + g2 - 2.0 * g * c;
    return (1.0 - g2) / (d * sqrt(d)) * 0.0796;
}

// March one ray through the slab. Light (premultiplied) goes into the cloud arrays at index i.
fn march(i: i64, dx: f64, dy: f64, dz: f64) {
    let c = dx * sun_x + dy * sun_y + dz * sun_z;
    let t0 = SLAB_LOW / dy;
    let t1 = min(SLAB_HIGH / dy, t0 + 16.0);
    let step = (t1 - t0) / STEPS;
    // A fixed scatter of offsets per ray turns the banding between steps into fine grain.
    var t = t0 + step * (fract(52.98 * fract(0.0671 * (i % 80) + 0.00584 * (i / 80))) * 0.9 + 0.05);
    var trans = 1.0;
    var cr = 0.0;
    var cg = 0.0;
    var cb = 0.0;
    // A sun near the horizon shines along the slab, so thin it out a little or everything goes black.
    let beer_k = 0.3 + 0.35 * min(1.0, sun_y * 3.0);
    let hg = 0.5 * phase(c, 0.6) + 0.5 * phase(c, -0.15);
    var s = 0;
    while s < STEPS {
        s = s + 1;
        let sx = dx * t + wind;
        let sy = dy * t;
        let sz = dz * t + wind * 0.55;
        let h = (sy - SLAB_LOW) / (SLAB_HIGH - SLAB_LOW);
        // Cheap test first: skip the detail where the weather map says there is nothing.
        let cov = weather(sx, sz);
        if cov > 0.02 {
            var d = shape(sx, sy, sz, h, cov);
            if d > -0.1 {
                // Erode the edges with finer noise.
                let fine = lookup(sx * 4.2 + 2.0, sy * 4.2, sz * 4.2, 0);
                d = d - (1.0 - fine) * 0.34 * (1.0 - d);
                d = clamp(d * 6.0, 0.0, 1.0);
                if d > 0.01 {
                    let a = 1.0 - fall(d * step * 1.2);
                    var lit = 0.36;
                    var amb = 0.4;
                    if light_march {
                        // A few steps towards the sun, adding up the big-shape density in the way.
                        var depth = 0.0;
                        var len = 0.3;
                        var qx = sx;
                        var qy = sy;
                        var qz = sz;
                        for k in 3 {
                            qx = qx + sun_x * len;
                            qy = qy + sun_y * len;
                            qz = qz + sun_z * len;
                            let qh = (qy - SLAB_LOW) / (SLAB_HIGH - SLAB_LOW);
                            if qh < 1.0 {
                                depth = depth + max(0.0, shape(qx, qy, qz, qh, cov)) * 6.0 * len;
                            }
                            len = len * 1.9;
                        }
                        let beer = fall(depth * beer_k);
                        // Powder: thin edges facing the sun look darker, so take a little away where the density is low.
                        let powder = 1.0 - 0.7 * fall(d * 6.0 - 0.3) * beer;
                        lit = beer * powder * (0.3 + hg * 1.3);
                        amb = 0.1 + 0.55 * h;
                    }
                    let sr = lit * sun_r * 2.3 + amb * mix(hz_r, top_r, 0.5);
                    let sg = lit * sun_g * 2.3 + amb * mix(hz_g, top_g, 0.5);
                    let sb = lit * sun_b * 2.3 + amb * mix(hz_b, top_b, 0.5);
                    cr = cr + trans * a * sr;
                    cg = cg + trans * a * sg;
                    cb = cb + trans * a * sb;
                    trans = trans * (1.0 - a);
                    if trans < 0.03 { break; }
                }
            }
        }
        // Empty sky: jump ahead an extra step.
        if cov < 0.02 { t = t + step; s = s + 1; }
        t = t + step;
    }
    // Distant clouds melt into the haze.
    let haze = 1.0 - fall(t0 * 0.03);
    let seen = 1.0 - trans;
    cloud_r[i] = mix(cr, hz_r * seen, haze);
    cloud_g[i] = mix(cg, hz_g * seen, haze);
    cloud_b[i] = mix(cb, hz_b * seen, haze);
    cloud_a[i] = seen;
}

// Sky colours that depend on how high the sun is.
fn set_sky(height: f64) {
    let up = smoothstep(0.0, 0.6, height);
    sun_r = 1.0; sun_g = mix(0.42, 0.97, up); sun_b = mix(0.18, 0.9, up);
    hz_r = mix(1.0, 0.72, up); hz_g = mix(0.55, 0.82, up); hz_b = mix(0.38, 0.95, up);
    top_r = mix(0.1, 0.16, up); top_g = mix(0.15, 0.38, up); top_b = mix(0.38, 0.85, up);
}

// The land: a thin dark strip of rolling hills at the bottom, tinted by the horizon colour.
fn ridge(x: f64) -> f64 {
    return 91.0 + sin(x * 0.05 + 1.0) * 2.5 + sin(x * 0.13 + 4.0) * 1.6 + sin(x * 0.31) * 0.7;
}

// Squash very bright light so the sun and sunlit tops do not clip, then use a square root as a cheap stand-in for gamma.
fn screen(v: f64) -> f64 {
    let x = max(v, 0.0);
    return clamp(sqrt(x / (1.0 + 0.3 * x) * 1.3), 0.0, 1.0);
}

fn put(x: i64, y: i64, r: f64, g: f64, b: f64) {
    let i = 4 * (160 * y + x);
    pixels[i] = (screen(r) * 255.0) as u8;
    pixels[i + 1] = (screen(g) * 255.0) as u8;
    pixels[i + 2] = (screen(b) * 255.0) as u8;
    pixels[i + 3] = 255;
}

export "volumetric-clouds" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !ready { setup(); }
    coverage = clamp(number_control("coverage", 0.4), 0.0, 1.0);
    let height = clamp(number_control("sun", 0.4), 0.0, 1.0);
    light_march = toggle("light");
    wind = time * 0.9;

    // Sun direction: height sets the angle above the horizon, the pointer swings it left and right.
    let az = if hover { (px / 160.0 - 0.5) * 1.8 } else { 0.35 };
    let el = 0.02 + height * 1.0;
    sun_x = cos(el) * sin(az);
    sun_y = sin(el);
    sun_z = cos(el) * cos(az);
    set_sky(height);
    let glow_pow = 1.0 + 3.0 * (1.0 - height);

    // March a ray for every second pixel, above the horizon only. Only half of them per frame: the camera is still and the wind is slow, so last frame's answer is nearly as good.
    frame = frame + 1;
    for cy in 38 {
        let ys = (HORIZON - (cy * 2 + 1.0)) / FOCAL;
        for cx in CW {
            let xs = (cx * 2 + 1.0 - 80.0) / FOCAL;
            let inv = 1.0 / sqrt(xs * xs + ys * ys + 1.0);
            if (cx + cy + frame) % 2 == 0 || frame < 3 {
                march(cy * CW + cx, xs * inv, ys * inv, inv);
            }
        }
    }

    for y in 100 {
        let ys = (HORIZON - y) / FOCAL;
        // Which two cloud rows this pixel blends, and how much of each.
        let gy = clamp((y - 0.5) * 0.5 - 0.5, 0.0, 37.0);
        let y0 = floor(gy) as i64;
        let y1 = min(y0 + 1, 37);
        let wy = gy - y0;
        for x in 160 {
            let xs = (x + 0.5 - 80.0) / FOCAL;
            let inv = 1.0 / sqrt(xs * xs + ys * ys + 1.0);
            let dx = xs * inv;
            let dy = ys * inv;
            let dz = inv;
            let c = dx * sun_x + dy * sun_y + dz * sun_z;

            // Sky: horizon haze up to deep blue, and a glow around the sun.
            let sk = sqrt(clamp(dy * 2.2, 0.0, 1.0));
            var r = mix(hz_r, top_r, sk);
            var g = mix(hz_g, top_g, sk);
            var b = mix(hz_b, top_b, sk);
            let near = max(c, 0.0);
            let n2 = near * near;
            let n4 = n2 * n2;
            let n16 = n4 * n4 * n4 * n4;
            let n256 = n16 * n16 * n16 * n16 * n16 * n16 * n16 * n16 * n16 * n16 * n16 * n16 * n16 * n16 * n16 * n16;
            let halo = n16 * 0.12 * glow_pow + n256 * 0.9;
            r = r + halo * sun_r; g = g + halo * sun_g; b = b + halo * sun_b;
            let disc = smoothstep(0.99935, 0.99975, c) * 3.0;
            r = r + disc * sun_r; g = g + disc * sun_g; b = b + disc * sun_b;

            if dy > 0.0 {
                let gx = clamp((x - 0.5) * 0.5 - 0.5, 0.0, 78.0);
                let x0 = floor(gx) as i64;
                let wx = gx - x0;
                let i00 = y0 * CW + x0;
                let i10 = i00 + 1;
                let i01 = y1 * CW + x0;
                let i11 = i01 + 1;
                let a = mix(mix(cloud_a[i00], cloud_a[i10], wx), mix(cloud_a[i01], cloud_a[i11], wx), wy);
                if a > 0.001 {
                    let cr = mix(mix(cloud_r[i00], cloud_r[i10], wx), mix(cloud_r[i01], cloud_r[i11], wx), wy);
                    let cg = mix(mix(cloud_g[i00], cloud_g[i10], wx), mix(cloud_g[i01], cloud_g[i11], wx), wy);
                    let cb = mix(mix(cloud_b[i00], cloud_b[i10], wx), mix(cloud_b[i01], cloud_b[i11], wx), wy);
                    r = r * (1.0 - a) + cr;
                    g = g * (1.0 - a) + cg;
                    b = b * (1.0 - a) + cb;
                }
            } else {
                // Flat ground below the horizon: hazy in the distance, dark close up.
                let near_ground = smoothstep(0.0, 0.2, -dy);
                r = mix(hz_r * 0.6, 0.03, near_ground); g = mix(hz_g * 0.55, 0.045, near_ground); b = mix(hz_b * 0.55, 0.06, near_ground);
            }
            if y >= ridge(x) {
                let deep = clamp((y - ridge(x)) / 9.0, 0.0, 1.0);
                r = mix(0.05 + hz_r * 0.07, 0.01, deep);
                g = mix(0.05 + hz_g * 0.07, 0.015, deep);
                b = mix(0.06 + hz_b * 0.08, 0.02, deep);
            }
            put(x, y, r, g, b);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
