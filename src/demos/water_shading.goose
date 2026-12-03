namespace water_shading_lesson;
import stage;
import std;
import math;

// A lagoon seen from above and a little to the side. Nothing here is "blue".
// Each water pixel is a mix of three things: the bed seen through the surface,
// the sky reflected in it, and a glint of the sun.

let F = 84.0;      // focal length in pixels
let CP = 0.9553;   // camera pitched down 17 degrees: cos and sin
let SP = 0.2955;
let EYE = 3.0;     // camera height above the water, in metres
let YH = 24.0;     // screen row of the horizon

var pixels: u8[64000] = [0; 64000];
// Small tiles that wrap, baked once.
var rip_x: f32[4096] = [0.0; 4096];   // ripple slope in x
var rip_z: f32[4096] = [0.0; 4096];   // ripple slope in z
var web: f32[4096] = [0.0; 4096];     // bright network of sunlight on the bed
var cloud: f32[4096] = [0.0; 4096];
var grain: f32[4096] = [0.0; 4096];
// How much light survives a trip through water, per colour, by distance travelled.
var lut_r: f32[256] = [0.0; 256];
var lut_g: f32[256] = [0.0; 256];
var lut_b: f32[256] = [0.0; 256];
var shore_row: f32[100] = [0.0; 100];
var top_hill: f32[160] = [0.0; 160];
var top_tree: f32[160] = [0.0; 160];
var top_cliff: f32[160] = [0.0; 160];
var built = false;

// Scratch results, so the per-pixel functions do not allocate.
var cr = 0.0;
var cg = 0.0;
var cb = 0.0;
var bed_d = 0.0;
var sl_x = 0.0;
var sl_z = 0.0;
var sun_x = 108.0;
var sun_y = 8.0;
var sun_wx = 0.0;
var sun_wy = 0.0;
var sun_wz = 1.0;

// x, y, radius x, radius y, height
let ROCKS = [[74.0, 60.0, 8.0, 5.0, 0.6], [97.0, 44.0, 6.0, 3.5, 0.5], [66.0, 89.0, 11.0, 6.0, 0.9],
             [118.0, 86.0, 9.0, 6.0, 1.3], [148.0, 58.0, 6.0, 4.0, 0.9], [41.0, 77.0, 5.0, 3.0, 0.4],
             [88.0, 77.0, 4.0, 2.5, 0.4]];
// centre x, centre y, swing x, swing y, speed, phase, size
let FISH = [[66.0, 50.0, 16.0, 4.0, 0.50, 0.0, 1.0], [71.0, 54.0, 16.0, 4.0, 0.50, 0.45, 0.8],
            [92.0, 68.0, 18.0, 6.0, 0.35, 2.0, 1.2], [46.0, 88.0, 12.0, 3.0, 0.40, 4.0, 0.9]];
// x, y, radius
let TREES = [[8.0, 38.0, 8.0], [17.0, 64.0, 9.0], [7.0, 88.0, 8.0]];

fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}

fn hash(n: f64) -> f64 {
    let s = sin(n * 12.9898) * 43758.5453;
    return s - floor(s);
}

fn lattice(ix: i64, iy: i64, n: i64, o: i64) -> f64 {
    let x = ((ix % n) + n) % n;
    let y = ((iy % n) + n) % n;
    return hash(x * 127.1 + y * 311.7 + o * 74.7);
}

// Value noise on an n by n lattice that wraps.
fn noise(x: f64, y: f64, n: i64, o: i64) -> f64 {
    let fx = floor(x);
    let fy = floor(y);
    let tx = x - fx;
    let ty = y - fy;
    let ux = tx * tx * (3 - 2 * tx);
    let uy = ty * ty * (3 - 2 * ty);
    let ix = fx as i64;
    let iy = fy as i64;
    let a = mix_value(lattice(ix, iy, n, o), lattice(ix + 1, iy, n, o), ux);
    let b = mix_value(lattice(ix, iy + 1, n, o), lattice(ix + 1, iy + 1, n, o), ux);
    return mix_value(a, b, uy);
}

fn build() {
    // Ripples: a handful of crossing waves. Each tile stores the slope of the surface.
    let wi = [3.0, -2.0, 5.0, 1.0, 6.0, -4.0, 7.0, 2.0, -6.0];
    let wj = [1.0, 4.0, -2.0, -5.0, 3.0, -3.0, -1.0, 6.0, 2.0];
    let wa = [1.0, 0.8, 0.6, 0.7, 0.4, 0.55, 0.3, 0.35, 0.4];
    let wp = [0.3, 1.7, 2.9, 4.1, 0.9, 5.2, 3.3, 1.1, 2.2];
    for j in 64 {
        for i in 64 {
            let u = i / 64.0;
            let v = j / 64.0;
            var gx = 0.0;
            var gz = 0.0;
            for k in 9 {
                let m = sqrt(wi[k] * wi[k] + wj[k] * wj[k]);
                let c = cos(2 * PI * (wi[k] * u + wj[k] * v) + wp[k]);
                gx = gx + wa[k] * c * wi[k] / m;
                gz = gz + wa[k] * c * wj[k] / m;
            }
            rip_x[j * 64 + i] = (gx * 0.32) as f32;
            rip_z[j * 64 + i] = (gz * 0.32) as f32;
            // Caustics: lines where several waves cancel out.
            let s = (sin(2 * PI * (3 * u + 2 * v) + 0.4) + sin(2 * PI * (-2 * u + 4 * v) + 1.3)
                + sin(2 * PI * (5 * u - v) + 2.6) + sin(2 * PI * (u + 5 * v) + 4.0)) / 4;
            let w = clamp(1 - abs(s) * 3.5, 0.0, 1.0);
            web[j * 64 + i] = (w * w) as f32;
            cloud[j * 64 + i] = (0.6 * noise(u * 8, v * 8, 8, 1) + 0.4 * noise(u * 16, v * 16, 16, 2)) as f32;
            grain[j * 64 + i] = hash(i * 7.3 + j * 91.7) as f32;
        }
    }
    for i in 256 {
        let d = i / 42.5;
        lut_r[i] = exp(-0.7 * d) as f32;
        lut_g[i] = exp(-0.26 * d) as f32;
        lut_b[i] = exp(-0.15 * d) as f32;
    }
    for y in 100 {
        shore_row[y] = (14.0 + (y - 24.0) * 0.35 + 3.0 * sin(y * 0.21)) as f32;
    }
    // The far shore: pale hills, a tree line and one cliff.
    for x in 160 {
        top_hill[x] = (14.0 + 3.5 * sin(x * 0.035 + 2) + 2 * sin(x * 0.09)) as f32;
        top_tree[x] = (19.5 - 2.5 * sin(x * 0.07 + 0.5) - 1.5 * sin(x * 0.21) - 1.6 * hash(x * 1.7)) as f32;
        let d = if x < 134 { (134.0 - x) * 1.5 } else { x - 134.0 };
        top_cliff[x] = (if d < 18 { 8.5 + 11.0 * (d / 18.0) * (d / 18.0) + 1.6 * hash(x * 3.1) } else { 99.0 }) as f32;
    }
    built = true;
}

// Bilinear lookup in a wrapping 64 by 64 tile.
fn samp(a: f32[:], u: f64, v: f64) -> f64 {
    let x = u * 64.0;
    let y = v * 64.0;
    let fx = floor(x);
    let fy = floor(y);
    let tx = x - fx;
    let ty = y - fy;
    let x0 = (((fx as i64) % 64) + 64) % 64;
    let y0 = (((fy as i64) % 64) + 64) % 64;
    let x1 = (x0 + 1) % 64;
    let y1 = (y0 + 1) % 64;
    let top = mix_value(a[y0 * 64 + x0] as f64, a[y0 * 64 + x1] as f64, tx);
    let bot = mix_value(a[y1 * 64 + x0] as f64, a[y1 * 64 + x1] as f64, tx);
    return mix_value(top, bot, ty);
}

// Surface slope at a point, from the two moving ripple tiles.
fn ripple(u: f64, v: f64, weight: f64) {
    let x = u * 64.0;
    let y = v * 64.0;
    let fx = floor(x);
    let fy = floor(y);
    let tx = x - fx;
    let ty = y - fy;
    let x0 = (((fx as i64) % 64) + 64) % 64;
    let y0 = (((fy as i64) % 64) + 64) % 64;
    let x1 = (x0 + 1) % 64;
    let y1 = (y0 + 1) % 64;
    let a = mix_value(rip_x[y0 * 64 + x0] as f64, rip_x[y0 * 64 + x1] as f64, tx);
    let b = mix_value(rip_x[y1 * 64 + x0] as f64, rip_x[y1 * 64 + x1] as f64, tx);
    sl_x = sl_x + weight * mix_value(a, b, ty);
    let c = mix_value(rip_z[y0 * 64 + x0] as f64, rip_z[y0 * 64 + x1] as f64, tx);
    let d = mix_value(rip_z[y1 * 64 + x0] as f64, rip_z[y1 * 64 + x1] as f64, tx);
    sl_z = sl_z + weight * mix_value(c, d, ty);
}

// ---- the sky and the far shore ----
// Used for what you see above the horizon, and again for what the water reflects.
fn far(sx: f64, sy0: f64, time: f64, disc: bool) {
    let sy = clamp(sy0, 0.0, 23.9);
    let ix = clamp(sx, 0.0, 159.0) as i64;
    let s = sy / YH;
    let k = 0.35 * s + 0.65 * s * s;
    var r = mix_value(44.0, 184.0, k);
    var g = mix_value(110.0, 224.0, k);
    var b = mix_value(214.0, 244.0, k);
    // Clouds.
    let c = samp(cloud[..], sx * 0.012 + time * 0.004, sy * 0.05 + 0.3);
    let cl = smoothstep(0.50, 0.70, c) * (1.0 - 0.55 * s);
    r = mix_value(r, 252.0, cl * 0.85);
    g = mix_value(g, 250.0, cl * 0.85);
    b = mix_value(b, 252.0, cl * 0.85);
    // The sun: a hot disc and a warm glow around it.
    let dsx = sx - sun_x;
    let dsy = sy0 - sun_y;
    let r2 = dsx * dsx + dsy * dsy;
    let glow = 1.0 / (1.0 + r2 * 0.03);
    r = r + 90 * glow;
    g = g + 60 * glow;
    b = b + 20 * glow;
    if disc && r2 < 10.0 {
        r = 255.0;
        g = 250.0;
        b = 225.0;
    }
    // Pale hills, then the tree line, then a cliff in front.
    if sy >= top_hill[ix] {
        let t = (sy - top_hill[ix]) / (YH - top_hill[ix]);
        r = mix_value(112.0, 152.0, t);
        g = mix_value(154.0, 192.0, t);
        b = mix_value(170.0, 198.0, t);
    }
    if sy >= top_tree[ix] {
        let t = (sy - top_tree[ix]) / (YH - top_tree[ix]);
        r = mix_value(52.0, 22.0, t) + 10 * grain[ix % 64 + 64 * (sy as i64 % 64)];
        g = mix_value(122.0, 74.0, t) + 12 * grain[ix % 64 + 64 * (sy as i64 % 64)];
        b = mix_value(88.0, 60.0, t);
    }
    if sy >= top_cliff[ix] {
        let streak = 0.82 + 0.3 * grain[ix % 64];
        if sy < top_cliff[ix] + 2.0 {
            r = 58.0;
            g = 118.0;
            b = 70.0;
        } else {
            let lit = streak * (1.05 - 0.3 * (sy - top_cliff[ix]) / 12.0);
            r = 196 * lit;
            g = 166 * lit;
            b = 128 * lit;
        }
    }
    // Haze where the land meets the horizon.
    let hz = smoothstep(20.0, 24.0, sy) * 0.55;
    cr = mix_value(r, 188.0, hz);
    cg = mix_value(g, 226.0, hz);
    cb = mix_value(b, 240.0, hz);
}

// ---- the bed under the water ----
// Depth in metres. Zero or less means dry land.
fn depth_base(sx: f64, sy: f64) -> f64 {
    let q = sx - shore_row[clamp(sy, 0.0, 99.0) as i64];
    if q <= 0.0 { return q - 0.001; }
    let dx = (sx - 132.0) / 34.0;
    let dy = (sy - 72.0) / 26.0;
    let hole = 1.8 * max(0.0, 1.0 - dx * dx - dy * dy);
    return 0.03 + 5.0 * q / (q + 70.0) + hole;
}

// Sand, rocks, a chest and fish shadows, in their own colours. Sets cr, cg, cb and bed_d.
fn bed(sx: f64, sy: f64, time: f64) {
    var d = max(0.03, depth_base(sx, sy));
    let gi = (clamp(sy, 0.0, 99.0) as i64 % 64) * 64 + (clamp(sx, 0.0, 159.0) as i64 % 64);
    let gr = grain[gi] as f64;
    var r = 214.0 * (0.9 + 0.2 * gr);
    var g = 192.0 * (0.9 + 0.2 * gr);
    var b = 140.0 * (0.9 + 0.2 * gr);
    // Light focused by the ripples dances on the bed, fading with depth.
    let wt = clamp(1.0 - d / 2.4, 0.0, 1.0);
    let caus = samp(web[..], sx * 0.03 + time * 0.02, sy * 0.05 - time * 0.015)
        * samp(web[..], sx * 0.047 - time * 0.017, sy * 0.07 + time * 0.02);
    let lift = 1.0 + 3.2 * caus * wt;
    r = r * lift;
    g = g * lift;
    b = b * lift;
    // Rocks.
    for i in 7 {
        let ex = (sx - ROCKS[i][0]) / ROCKS[i][2];
        let ey = (sy - ROCKS[i][1]) / ROCKS[i][3];
        let e = ex * ex + ey * ey;
        if e < 1.0 {
            let shade = clamp(0.72 + 0.28 * ex - 0.38 * ey, 0.35, 1.2) * (0.85 + 0.3 * gr);
            r = 104 * shade;
            g = 96 * shade;
            b = 88 * shade;
            d = max(0.03, d - sqrt(1.0 - e) * ROCKS[i][4]);
        } else if e < 1.7 {
            let sh = 1.0 - 0.3 * (1.7 - e);
            r = r * sh;
            g = g * sh;
            b = b * sh;
        }
    }
    // A sunken chest.
    let cx = sx - 40.0;
    let cy = sy - 68.0;
    if cx > -7.0 && cx < 7.0 && cy > -4.0 && cy < 3.0 {
        let plank = if (cx + 7.0) % 3.0 < 0.8 { 0.78 } else { 1.0 };
        let lid = cy < -1.0;
        let band = abs(cx) < 1.0 || abs(abs(cx) - 5.0) < 0.5;
        let wood = (if lid { 1.15 } else { 0.9 }) * plank;
        r = if band { 232.0 } else { 128 * wood };
        g = if band { 186.0 } else { 80 * wood };
        b = if band { 64.0 } else { 40 * wood };
        d = max(0.03, d - 0.3);
    } else if cx > -8.0 && cx < 9.0 && cy > -5.0 && cy < 5.0 {
        r = r * 0.78;
        g = g * 0.78;
        b = b * 0.78;
    }
    // Fish shadows swim over the sand.
    for i in 4 {
        let a = time * FISH[i][4] + FISH[i][5];
        let fx = FISH[i][0] + FISH[i][2] * sin(a);
        let fy = FISH[i][1] + FISH[i][3] * cos(a * 0.7);
        let dir = if cos(a) >= 0.0 { 1.0 } else { -1.0 };
        let z = FISH[i][6];
        let ex = (sx - fx) / (4.4 * z);
        let ey = (sy - fy) / (1.6 * z);
        let tx = (sx - (fx - dir * 5.0 * z)) / (2.0 * z);
        let ty = (sy - (fy + sin(time * 9.0 + FISH[i][5]) * 0.8)) / (1.3 * z);
        let e = min(ex * ex + ey * ey, tx * tx + ty * ty);
        if e < 1.0 {
            let dark = 1.0 - 0.55 * clamp((1.0 - e) * 3.0, 0.0, 1.0);
            r = r * dark;
            g = g * dark;
            b = b * dark;
        }
    }
    cr = r;
    cg = g;
    cb = b;
    bed_d = d;
}

// Dry sand, grass and a few trees on the left.
fn land(sx: f64, sy: f64) {
    let q = sx - shore_row[clamp(sy, 0.0, 99.0) as i64];
    let gr = grain[(clamp(sy, 0.0, 99.0) as i64 % 64) * 64 + (clamp(sx, 0.0, 159.0) as i64 % 64)] as f64;
    var r = 228.0 * (0.93 + 0.14 * gr);
    var g = 208.0 * (0.93 + 0.14 * gr);
    var b = 152.0 * (0.93 + 0.14 * gr);
    if q > -4.0 {
        // Wet sand.
        let w = smoothstep(-4.0, 0.0, q) * 0.3;
        r = r * (1 - w * 1.2);
        g = g * (1 - w * 1.3);
        b = b * (1 - w * 1.3);
    }
    let low = samp(cloud[..], sx * 0.02, sy * 0.02);
    if q < -18.0 - 12.0 * low {
        r = 92.0 + 30 * gr;
        g = 146.0 + 26 * gr;
        b = 66.0 + 12 * gr;
    }
    for i in 3 {
        let ex = (sx - TREES[i][0]) / TREES[i][2];
        let ey = (sy - TREES[i][1]) / (TREES[i][2] * 0.9);
        let e = ex * ex + ey * ey;
        let sh = ((sx - TREES[i][0] + 4.0) / TREES[i][2]) * ((sx - TREES[i][0] + 4.0) / TREES[i][2])
            + ((sy - TREES[i][1] - TREES[i][2] * 0.8) / (TREES[i][2] * 0.5)) * ((sy - TREES[i][1] - TREES[i][2] * 0.8) / (TREES[i][2] * 0.5));
        if e < 1.0 {
            let lit = clamp(0.8 + 0.4 * ex - 0.45 * ey, 0.5, 1.3) * (0.85 + 0.3 * gr);
            r = 40 * lit;
            g = 110 * lit;
            b = 62 * lit;
        } else if sh < 1.0 {
            r = r * 0.7;
            g = g * 0.7;
            b = b * 0.7;
        }
    }
    cr = r;
    cg = g;
    cb = b;
}

export "water-shading" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !built { build(); }
    let layer_depth = toggle("depth");
    let layer_mirror = toggle("mirror");
    let layer_ripples = toggle("ripples");

    // The sun drifts a little, or follows the pointer.
    if hover {
        sun_x = clamp(px, 6.0, 154.0);
        sun_y = clamp(py, 3.0, 19.0);
    } else {
        sun_x = 108.0 + 9.0 * sin(time * 0.1);
        sun_y = 8.0;
    }
    let sdx = (sun_x - 80.0) / F;
    let sdy = (50.0 - sun_y) / F;
    let swy = sdy * CP - SP;
    let swz = sdy * SP + CP;
    let sl = sqrt(sdx * sdx + swy * swy + swz * swz);
    sun_wx = sdx / sl;
    sun_wy = swy / sl;
    sun_wz = swz / sl;

    for y in 100 {
        let yy = y + 0.5;
        // The view ray through this row, tilted down by the camera pitch.
        let dyc = (50.0 - yy) / F;
        let dyw = dyc * CP - SP;
        let dzw = dyc * SP + CP;
        for x in 160 {
            let xx = x + 0.5;
            if yy < YH {
                far(xx, yy, time, true);
                put_rgb(pixels[..], x, y, cr, cg, cb);
                continue;
            }
            let base = depth_base(xx, yy);
            if base <= 0.0 {
                land(xx, yy);
                put_rgb(pixels[..], x, y, cr, cg, cb);
                continue;
            }

            let dx = (xx - 80.0) / F;
            let len = sqrt(dx * dx + dyw * dyw + dzw * dzw);
            let vx = dx / len;
            let vy = dyw / len;
            let vz = dzw / len;

            // Surface slope from two ripple layers moving in different directions.
            sl_x = 0.0;
            sl_z = 0.0;
            if layer_ripples {
                let t = min(EYE / max(-dyw, 0.0006), 300.0);
                var wx = dx * t;
                var wz = dzw * t;
                // Squash the far distance so the ripples do not shrink to noise.
                let k = if wz > 14.0 { (14.0 + (wz - 14.0) * 0.25) / wz } else { 1.0 };
                wx = wx * k;
                wz = wz * k;
                ripple(wx * 0.45 + time * 0.05, wz * 0.45 + time * 0.02, 0.32 * clamp(1.2 - wz * 0.06, 0.05, 1.0));
                ripple((wx * 0.8 + wz * 0.6) * 0.2 - time * 0.02, (wz * 0.8 - wx * 0.6) * 0.2 + time * 0.015,
                    0.3 * clamp(1.4 - wz * 0.02, 0.4, 1.0));
            }
            let nl = 1.0 / sqrt(1.0 + sl_x * sl_x + sl_z * sl_z);
            let nx = -sl_x * nl;
            let ny = nl;
            let nz = -sl_z * nl;
            let vn = vx * nx + vy * ny + vz * nz;
            let cosv = clamp(-vn, 0.02, 1.0);

            // 1. Look through the surface. The ripples bend the lookup, more where it is deeper.
            bed(xx + sl_x * base * 9.0, yy + sl_z * base * 5.0, time);
            var r = cr;
            var g = cg;
            var b = cb;
            if layer_depth {
                // Light is eaten on the way down and back: red first, then green, blue last.
                let lp = bed_d / (0.3 + 0.7 * cosv);
                let i = clamp(lp * 42.5, 0.0, 255.0) as i64;
                let tr = lut_r[i] as f64;
                let tg = lut_g[i] as f64;
                let tb = lut_b[i] as f64;
                let deep = smoothstep(0.2, 3.2, lp);
                let s = (1.0 - tg) * 1.3;
                r = r * tr + mix_value(86.0, 8.0, deep) * s;
                g = g * tg + mix_value(214.0, 66.0, deep) * s;
                b = b * tb + mix_value(186.0, 100.0, deep) * s;
            } else {
                // A flat sheet of blue glass over everything.
                r = r * 0.32 + 40.0 * 0.68;
                g = g * 0.32 + 108.0 * 0.68;
                b = b * 0.32 + 226.0 * 0.68;
            }

            // The reflected ray, bent by the same ripples.
            let rx = vx - 2 * vn * nx;
            let ry = max(vy - 2 * vn * ny, 0.004);
            let rz = vz - 2 * vn * nz;

            // 2. Reflect the sky. Fresnel: little head-on, nearly a mirror at a grazing angle.
            if layer_mirror {
                let m = 1.0 - cosv;
                let m2 = m * m;
                let fres = 0.02 + 0.98 * m2 * m2 * m;
                let zc = max(-ry * SP + rz * CP, 0.05);
                let sx = 80.0 + F * rx / zc;
                let sy = 50.0 - F * (ry * CP + rz * SP) / zc;
                far(sx, sy, time, !layer_ripples);
                r = mix_value(r, cr * 0.94, fres);
                g = mix_value(g, cg * 0.94, fres);
                b = mix_value(b, cb * 0.94, fres);
            }

            // 3. The sun glint: a tight highlight that the small ripples break into sparkles.
            if layer_ripples {
                var d = rx * sun_wx + ry * sun_wy + rz * sun_wz;
                if d > 0.995 {
                    for i in 10 { d = d * d; }
                    r = r + 255 * d * 2.2;
                    g = g + 236 * d * 2.2;
                    b = b + 190 * d * 2.2;
                }
            }
            put_rgb(pixels[..], x, y, r, g, b);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
