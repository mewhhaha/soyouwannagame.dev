namespace aurora_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

// Per-column work, done once per frame for each curtain: where its base line is, how strong its fine rays are, how bright it is.
var base_y: f64[480] = [0.0; 480];
var ray_v: f64[480] = [0.0; 480];
var gain_v: f64[480] = [0.0; 480];
// The landscape never moves: the top of the far ridge and of the pines, per column.
var ridge_y: f64[160] = [0.0; 160];
var pine_y: f64[160] = [0.0; 160];
var ready = false;

// The shore line: lake below, land above. The reflection mirrors around it.
let SHORE = 80.0;

// This frame's settings and the colour the last sky lookup produced (0 to 255).
var count = 2;
var heights = 1.0;
var detail = 0.7;
var by_height = true;
var use_add = true;
var out_r = 0.0;
var out_g = 0.0;
var out_b = 0.0;
// A colour ramp result, 0 to 1.
var cr = 0.0;
var cg = 0.0;
var cb = 0.0;
// Pointer stirring: which curtain is bent, towards where, and by how much.
var stir = 0.0;
var stir_c = 0;
var stir_x = 80.0;
var stir_y = 40.0;

fn mix(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }
fn fract(x: f64) -> f64 { x - floor(x) }
fn hash(i: f64) -> f64 { fract(sin(i * 12.9898 + 4.1414) * 43758.5453) }

// Smooth 1D noise: blend random values at the two whole numbers around x.
fn vn(x: f64) -> f64 {
    let f = floor(x);
    let t = x - f;
    let u = t * t * (3 - 2 * t);
    return mix(hash(f), hash(f + 1.0), u);
}

fn ridge_height(x: f64) -> f64 {
    let a = sin(x * 0.045 + 1.0) * 5.0 + sin(x * 0.11 + 2.0) * 3.0 + sin(x * 0.27) * 1.4;
    let peaks = abs(sin(x * 0.065 + 0.4)) * 6.0;
    return 72.0 - peaks * 0.8 - a * 0.6;
}

fn setup() {
    for x in 160 {
        ridge_y[x] = ridge_height(x);
        pine_y[x] = 200.0;
    }
    // Pines: a triangle with a notched edge, at hashed positions along the shore.
    for i in 30 {
        let cx = i * 5.6 + hash(i) * 4.0 - 2.0;
        let tall = 7.0 + hash(i + 40.0) * 9.0;
        let wide = 2.2 + tall * 0.2;
        for x in 160 {
            let d = abs(x - cx);
            if d < wide {
                var top = SHORE - tall * (1.0 - d / wide);
                top = top + 1.4 * fract((SHORE - top) * 0.3);
                if top < pine_y[x] { pine_y[x] = top; }
            }
        }
    }
    ready = true;
}

// The shape of one curtain's base line across the sky: three slow sine waves of different size and speed.
fn base_line(c: i64, x: f64, t: f64, fold: f64) -> f64 {
    let base = [47.0, 34.0, 56.0];
    let amp = [1.0, 0.7, 1.25];
    let speed = [1.0, 0.7, 1.3];
    let ph = [0.0, 2.1, 4.3];
    let s = speed[c];
    let p = ph[c];
    let w = sin(x * 0.034 + t * 0.16 * s + p) * 8.0 + sin(x * 0.071 - t * 0.23 * s + p * 1.7) * 4.5 + sin(x * 0.15 + t * 0.42 * s + p * 2.3) * 1.8;
    return base[c] + fold * amp[c] * w;
}

// Green at the base, teal, then violet, then pink at the top. u runs 0 to 1.
fn ramp(u: f64) {
    if !by_height {
        cr = 0.22; cg = 1.0; cb = 0.45;
    } else if u < 0.3 {
        let f = u / 0.3;
        cr = mix(0.22, 0.1, f); cg = mix(1.0, 0.9, f); cb = mix(0.4, 0.7, f);
    } else if u < 0.65 {
        let f = (u - 0.3) / 0.35;
        cr = mix(0.1, 0.5, f); cg = mix(0.9, 0.35, f); cb = mix(0.7, 0.95, f);
    } else {
        let f = clamp((u - 0.65) / 0.35, 0.0, 1.0);
        cr = mix(0.5, 1.0, f); cg = mix(0.35, 0.3, f); cb = mix(0.95, 0.65, f);
    }
}

// The night sky at column x, height y: gradient, stars, and every curtain on top. Result in out_r/g/b.
fn sky(xi: i64, y: f64, time: f64) {
    let x = xi as f64;
    let g = clamp(y / 78.0, 0.0, 1.0);
    var r = mix(2.0, 12.0, g * g);
    var gg = mix(4.0, 26.0, g * g);
    var b = mix(14.0, 46.0, g);
    let star = fract(sin(x * 91.3 + y * 17.7) * 4375.5);
    if star > 0.991 {
        let tw = 0.55 + 0.45 * sin(time * 2.2 + x * 3.1 + y);
        let v = (90.0 + 160.0 * (star - 0.991) * 110.0) * tw;
        r = r + v; gg = gg + v; b = b + v * 1.05;
    }
    var lr = r / 255.0;
    var lg = gg / 255.0;
    var lb = b / 255.0;
    let fall = clamp(1.0 - y / 90.0, 0.2, 1.0);
    for c in 3 {
        if c < count {
            let k = c * 160 + xi;
            let hm = [1.0, 1.25, 0.8];
            let br = [0.8, 0.5, 0.7];
            let shift = [0.0, 0.18, -0.08];
            let hs = heights * 10.0 * hm[c];
            let h = base_y[k] - y;
            let ray = ray_v[k];
            let hc = hs * (1.0 + detail * (ray - 0.5) * 1.3);
            if h > -14.0 && h < hc * 5.0 {
                var core = 0.0;
                var wide = 0.0;
                if h >= 0.0 {
                    core = exp(-h / hc);
                    wide = 0.2 * exp(-h / (hc * 1.9));
                } else {
                    core = exp(h * 1.0);
                    wide = 0.2 * exp(h / 7.0);
                }
                let rays = 1.0 - detail * 0.8 + detail * 1.6 * ray;
                let i = (core * rays + wide) * gain_v[k] * br[c] * fall;
                ramp(clamp(h / (hs * 2.4) + shift[c], 0.0, 1.0));
                if use_add {
                    lr = lr + i * cr; lg = lg + i * cg; lb = lb + i * cb;
                } else {
                    // Alpha-blended: each curtain paints over what is behind it, so it can only cover, never add.
                    let a = clamp(i * 0.9, 0.0, 0.85);
                    lr = mix(lr, cr * 0.7, a); lg = mix(lg, cg * 0.7, a); lb = mix(lb, cb * 0.7, a);
                }
            }
        }
    }
    if use_add {
        out_r = 255.0 * (1.0 - exp(-lr * 1.5));
        out_g = 255.0 * (1.0 - exp(-lg * 1.5));
        out_b = 255.0 * (1.0 - exp(-lb * 1.5));
    } else {
        out_r = clamp(lr * 255.0, 0.0, 255.0);
        out_g = clamp(lg * 255.0, 0.0, 255.0);
        out_b = clamp(lb * 255.0, 0.0, 255.0);
    }
}

fn put(x: i64, y: i64, r: f64, g: f64, b: f64) {
    let i = 4 * (160 * y + x);
    pixels[i] = clamp(r, 0.0, 255.0) as u8;
    pixels[i + 1] = clamp(g, 0.0, 255.0) as u8;
    pixels[i + 2] = clamp(b, 0.0, 255.0) as u8;
    pixels[i + 3] = 255;
}

export "aurora" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !ready { setup(); }
    count = clamp(number_control("curtains", 2), 1.0, 3.0) as i64;
    let fold = clamp(number_control("fold", 1.0), 0.0, 2.0);
    detail = clamp(number_control("rays", 0.7), 0.0, 1.0);
    heights = clamp(number_control("height", 1.0), 0.3, 1.8);
    by_height = toggle("colour");
    use_add = toggle("additive");
    let mirror = toggle("reflection");
    let t = time;

    // Pointer: bend the curtain whose base line is nearest to it.
    if hover {
        var best = 1000.0;
        for c in 3 {
            if c < count {
                let d = abs(base_line(c, px, t, fold) - py);
                if d < best { best = d; stir_c = c; }
            }
        }
        stir_x = px; stir_y = py;
        stir = min(1.0, stir + dt * 3.0);
    } else {
        stir = max(0.0, stir - dt * 1.5);
    }

    for c in 3 {
        if c < count {
            let dir = if c == 1 { -1.0 } else { 1.0 };
            for xi in 160 {
                let x = xi as f64;
                var yb = base_line(c, x, t, fold);
                if c == stir_c && stir > 0.0 {
                    let dx = (x - stir_x) / 22.0;
                    yb = yb + (stir_y - yb) * 0.7 * stir * exp(-dx * dx);
                }
                let slope = (base_line(c, x + 1.0, t, fold) - base_line(c, x - 1.0, t, fold)) * 0.5 * fold / max(fold, 0.001);
                let k = c * 160 + xi;
                base_y[k] = yb;
                // Fine rays: two scales of noise sliding sideways at different speeds.
                var ray = 0.55 * vn(x * 0.33 + t * 0.9 * dir + c * 31.0) + 0.45 * vn(x * 0.85 - t * 1.4 * dir + c * 11.0);
                ray = clamp((ray - 0.5) * 2.0 + 0.5, 0.0, 1.0);
                ray_v[k] = ray;
                // Slow patches along the curtain, and brighter where the fold turns edge-on to the viewer.
                let patch = 0.45 + 1.0 * vn(x * 0.03 + t * 0.12 + c * 7.0);
                gain_v[k] = patch * (0.6 + 0.9 * clamp(abs(slope) * 2.5, 0.0, 1.6));
            }
        }
    }

    for y in 100 {
        for x in 160 {
            if y < ridge_y[x] {
                sky(x, y, t);
                put(x, y, out_r, out_g, out_b);
            } else if y < SHORE {
                if y >= pine_y[x] {
                    put(x, y, 2.0, 5.0, 9.0);
                } else {
                    // Far mountains: dark, with a rim of snow catching the sky.
                    let depth = clamp((y - ridge_y[x]) / 14.0, 0.0, 1.0);
                    var r = mix(9.0, 3.0, depth);
                    var g = mix(16.0, 6.0, depth);
                    var b = mix(30.0, 13.0, depth);
                    if y < ridge_y[x] + 2.5 {
                        sky(x, ridge_y[x] - 3.0, t);
                        let rim = 0.35 * (1.0 - (y - ridge_y[x]) / 2.5);
                        r = r + out_r * rim + 14.0 * rim; g = g + out_g * rim + 18.0 * rim; b = b + out_b * rim + 28.0 * rim;
                    }
                    put(x, y, r, g, b);
                }
            } else {
                // Frozen lake.
                let depth = (y - SHORE) / 20.0;
                var r = mix(10.0, 4.0, depth);
                var g = mix(18.0, 9.0, depth);
                var b = mix(32.0, 18.0, depth);
                if y < SHORE + 1.5 {
                    r = 36.0; g = 52.0; b = 78.0;
                } else if mirror {
                    let yy = 2.0 * SHORE - y - 22.0;
                    let xf = clamp(x + sin(y * 1.9 + t * 0.9) * 1.4 + sin(y * 0.6 - x * 0.12 + t * 0.5) * 1.0 + 0.5, 0.0, 159.0);
                    let xs = xf as i64;
                    let fade = clamp(1.0 - depth * 0.4, 0.4, 1.0) * (0.78 + 0.22 * sin(y * 2.7 + x * 0.25 + t * 0.7));
                    if yy >= pine_y[xs] {
                        r = r * 0.6; g = g * 0.6; b = b * 0.6;
                    } else if yy >= ridge_y[xs] {
                        r = r + 6.0 * fade; g = g + 10.0 * fade; b = b + 18.0 * fade;
                    } else {
                        sky(xs, yy, t);
                        r = r + out_r * 0.7 * fade; g = g + out_g * 0.7 * fade; b = b + out_b * 0.7 * fade;
                    }
                }
                put(x, y, r, g, b);
            }
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
