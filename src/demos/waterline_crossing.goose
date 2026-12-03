namespace waterline_crossing_lesson;
import stage;
import std;
import math;

// A swimmer's eye view in a lagoon. Both worlds are drawn for every pixel (air above the water,
// blue-green below it) and a per-pixel test picks which one each pixel gets.

let S = 0.0165;      // how far one screen pixel tilts the view ray
let K = 0.0016;      // height of the lens per screen row, in metres
let PITCH = 0.27;    // the swimmer looks a little upwards
let LOOP = 13.0;     // seconds for one dip and surfacing
let LEAD = 1.2;      // the loop starts just after surfacing
let BED = 2.5;       // the sea bed is 2.5 m down
let SUNX = 0.30;
let SUNY = 0.34;

var pixels: u8[64000] = [0; 64000];
var under_mask: u8[16000] = [0; 16000];

var manual = false;
var last_slider = 0.0;
var last_time = 0.0;
var was_below = false;
var emerge_t = -100.0;
var sub_t = -100.0;

// Fish and drips are worked out once a frame, then tested per pixel.
var fish_u: f64[6] = [0.0; 6];
var fish_v: f64[6] = [0.0; 6];
var fish_len: f64[6] = [0.0; 6];
var fish_dir: f64[6] = [1.0; 6];
var fish_trans: f64[6] = [1.0; 6];
var drop_x: f64[16] = [0.0; 16];
var drop_y: f64[16] = [0.0; 16];
var drop_top: f64[16] = [0.0; 16];
var drop_r: f64[16] = [0.0; 16];

// A cheap sine (a parabola), good enough for ripples and called thousands of times a frame.
fn sn(x: f64) -> f64 {
    let t = x * 0.15915494;
    let p = t - floor(t);
    if p < 0.5 { return 16.0 * p * (0.5 - p); }
    return -16.0 * (p - 0.5) * (1.0 - p);
}

fn hash(n: f64) -> f64 {
    var p = n * 0.1031;
    p = p - floor(p);
    p = p * (p + 33.33);
    p = p * (p + p);
    return p - floor(p);
}

// The surface height at a point across the lens: two small waves, in metres.
fn wave(ru: f64, tm: f64) -> f64 {
    return 0.0022 * sn(ru * 0.09 + tm * 1.3) + 0.0012 * sn(ru * 0.23 - tm * 1.8 + 1.0);
}

fn island_h(az: f64) -> f64 {
    let edge = clamp(min(az - 0.14, 1.25 - az) * 7.0, 0.0, 1.0);
    return edge * (0.07 + 0.035 * sn(az * 5.3 + 1.0) + 0.018 * sn(az * 14.0));
}

// Everything above the water: sky, sun, a palm island, a pier and a sailing boat on the horizon.
// az is the sideways direction (-1 to 1), el the height of the ray above the horizon.
fn sky(az: f64, el0: f64, tm: f64) -> f64[3] {
    let el = max(el0, 0.0);
    let g = sqrt(clamp(el * 1.7, 0.0, 1.0));
    var r = 0.80 - 0.67 * g;
    var gr = 0.91 - 0.49 * g;
    var b = 0.98 - 0.12 * g;
    // A few soft clouds drifting by.
    var cw = 0.0;
    for i in 4 {
        let ca = -0.9 + 0.7 * i + 0.012 * tm + 0.1 * sn(i * 4.0);
        let cx = (az - ca + 2.4) % 2.8 - 1.4;
        let cy = (el - 0.38 - 0.11 * (i % 3)) / 0.03;
        let cxx = cx / (0.2 + 0.05 * (i % 2));
        let puff = 1.0 - (cxx * cxx + cy * cy) + 0.25 * sn(cx * 40.0 + i);
        cw = max(cw, clamp(puff * 1.8, 0.0, 0.85));
    }
    r = r + (1.0 - r) * cw;
    gr = gr + (1.0 - gr) * cw;
    b = b + (1.0 - b) * cw;
    // The sun: a glow and a hard white disc.
    let da = az - SUNX;
    let de = el - SUNY;
    let d2 = da * da + de * de;
    let glow = 0.5 / (1.0 + d2 * 60.0);
    r = r + glow;
    gr = gr + glow * 0.85;
    b = b + glow * 0.45;
    if d2 < 0.0024 { r = 1.0; gr = 0.98; b = 0.86; }
    // Things standing on the horizon.
    if el < 0.4 {
        let haze = 0.2;
        var hit = false;
        var or = 0.0;
        var og = 0.0;
        var ob = 0.0;
        if az > 0.1 {
            let ih = island_h(az);
            if el < ih {
                hit = true;
                or = 0.10; og = 0.30; ob = 0.18;
                if el < 0.007 { or = 0.80; og = 0.72; ob = 0.52; }
            }
            for i in 4 {
                let pa = 0.34 + 0.2 * i + 0.03 * sn(i * 5.0);
                let lean = if i % 2 == 0 { -0.12 } else { 0.1 };
                let base = island_h(pa);
                let tall = 0.24 + 0.03 * (i % 3);
                let k = clamp((el - base) / tall, 0.0, 1.0);
                let da2 = az - pa - lean * k * tall;
                if el > base && el < base + tall && abs(da2) < 0.01 {
                    hit = true;
                    or = 0.28; og = 0.19; ob = 0.11;
                }
                // Fronds are arches over the top of the trunk.
                let fx = az - pa - lean * tall;
                let top = base + tall;
                if abs(fx) < 0.14 {
                    let arch1 = top + 0.045 - 2.2 * fx * fx;
                    let arch2 = top + 0.07 - 5.5 * fx * fx;
                    if abs(el - arch1) < 0.017 || abs(el - arch2) < 0.011 {
                        hit = true;
                        or = 0.07; og = 0.38 + 0.12 * (el - top) * 10.0; ob = 0.17;
                    }
                }
            }
        }
        if az < -0.18 {
            // A pier: planks on posts, with a lamp at the end.
            if el > 0.05 && el < 0.075 {
                hit = true;
                let plank = 0.5 + 0.5 * sn(az * 90.0);
                or = 0.40 + 0.08 * plank; og = 0.29 + 0.06 * plank; ob = 0.20;
                if el > 0.07 { or = 0.62; og = 0.48; ob = 0.34; }
            }
            let pf = (az + 1.4) * 8.0;
            if el < 0.05 && pf - floor(pf) < 0.2 {
                hit = true;
                or = 0.20; og = 0.14; ob = 0.10;
            }
            if abs(az + 0.26) < 0.008 && el < 0.16 {
                hit = true;
                or = 0.2; og = 0.15; ob = 0.1;
            }
            if abs(az + 0.26) < 0.02 && el > 0.15 && el < 0.18 {
                hit = true;
                or = 1.0; og = 0.9; ob = 0.55;
            }
        }
        // The boat: a hull, a mast and a sail.
        let ba = az + 0.01;
        if el < 0.028 && abs(ba) < 0.07 + (el - 0.014) * 2.0 {
            hit = true;
            if el < 0.011 { or = 0.74; og = 0.2; ob = 0.18; } else { or = 0.96; og = 0.95; ob = 0.9; }
        }
        if abs(ba) < 0.004 && el < 0.19 {
            hit = true;
            or = 0.3; og = 0.26; ob = 0.22;
        }
        let sa = ba - 0.005;
        if sa > 0.0 && el > 0.03 && el < 0.18 && sa < 0.1 * (1.0 - (el - 0.03) / 0.15) {
            hit = true;
            let sh = 0.92 + 0.08 * sn(sa * 60.0);
            or = 0.98 * sh; og = 0.96 * sh; ob = 0.9 * sh;
        }
        if hit {
            r = or + (r - or) * haze;
            gr = og + (gr - og) * haze;
            b = ob + (b - ob) * haze;
        }
    }
    return [r, gr, b];
}

// The sea bed: rippled sand, rocks and moving caustic light.
fn bed(wx: f64, wz: f64, t: f64, tm: f64) -> f64[3] {
    let near = 1.0 / (1.0 + t * 0.3);
    let rip = sn(wz * 3.4 + sn(wx * 1.3) * 1.7);
    var r = 0.90 + 0.07 * rip * near;
    var g = 0.80 + 0.06 * rip * near;
    var b = 0.56 + 0.05 * rip * near;
    let cx = floor(wx / 1.7);
    let cz = floor(wz / 1.7);
    let hc = hash(cx * 17.0 + cz * 131.0);
    if hc > 0.5 {
        let ox = (cx + 0.25 + 0.5 * hash(hc * 91.0)) * 1.7;
        let oz = (cz + 0.25 + 0.5 * hash(hc * 53.0)) * 1.7;
        let rad = 0.3 + 0.5 * (hc - 0.5);
        let ddx = wx - ox;
        let ddz = wz - oz;
        let d = sqrt(ddx * ddx + ddz * ddz) / rad;
        if d < 1.0 {
            let shade = 0.5 + 0.5 * (1.0 - d * d) - 0.18 * ddx / rad;
            let moss = hash(hc * 7.0);
            r = (0.40 - 0.12 * moss) * shade;
            g = (0.43 + 0.04 * moss) * shade;
            b = (0.45 - 0.14 * moss) * shade;
        } else if d < 1.3 {
            r = r * 0.78; g = g * 0.78; b = b * 0.8;
        }
    }
    let ca = max(0.0, 1.0 - abs(sn(wx * 2.1 + tm * 0.9 + sn(wz * 1.7 + tm * 0.4) * 1.6)) * 2.6);
    let cb = max(0.0, 1.0 - abs(sn(wz * 2.5 - tm * 0.7 + sn(wx * 1.4 - tm * 0.5) * 1.6)) * 2.6);
    let cau = (ca * ca + cb * cb) * 0.3 * near;
    return [r + cau, g + cau, b + cau * 0.9];
}

// Below the line. dx, dy, dz is the view ray (dy up). depth is how far under the surface the
// lens point is. Water eats red first, then green, so far things turn blue-green.
fn under(dx: f64, dy: f64, dz: f64, depth: f64, tm: f64) -> f64[3] {
    let hm = sqrt(dx * dx + dz * dz) + 0.000001;
    let az = dx / hm;
    let up = clamp(dy * 1.2 + 0.35, 0.0, 1.0);
    let fr = 0.02 + 0.13 * up;
    let fg = 0.28 + 0.30 * up;
    let fb = 0.38 + 0.26 * up;
    var r = fr;
    var g = fg;
    var b = fb;
    if dy < 0.0 {
        let t = (depth + BED) / (0.0 - dy);
        let c = bed(dx * t, dz * t, t, tm);
        let tr = 1.0 / (1.0 + 0.17 * t);
        let tg = tr * tr;
        let tb = tg * tr;
        r = fr + (c[0] - fr) * tb * tr;
        g = fg + (c[1] - fg) * tg * tr;
        b = fb + (c[2] - fb) * tr * 0.9;
    } else {
        // The surface seen from below. Wobble its normal a little.
        let dyp = clamp(dy + 0.03 * sn(dx * 26.0 + tm * 2.2) + 0.025 * sn(dz * 21.0 - tm * 1.7 + dx * 6.0), 0.03, 1.0);
        // Snell's window: rays steeper than about 41 degrees from level leave the water.
        let s2 = (1.0 - dyp * dyp) * 1.769;
        // Beyond the window the surface is a mirror of the sea bed.
        let t = (BED + depth) / dyp;
        let m = bed(dx * t, dz * t, t, tm);
        let tr = 1.0 / (1.0 + 0.17 * t);
        let mr = fr + (m[0] * 0.8 - fr) * tr * tr * tr;
        let mg = fg + (m[1] * 0.8 - fg) * tr * tr;
        let mb = fb + (m[2] * 0.8 - fb) * tr;
        let lift = clamp(dy * 10.0, 0.0, 1.0);
        r = mr + 0.04 * lift; g = mg + 0.08 * lift; b = mb + 0.1 * lift;
        if s2 < 1.0 {
            // Inside the window: the whole sky is squeezed into a circle, bent by the ripples.
            let sk = sky(az, sqrt(1.0 - s2), tm);
            let w = clamp((1.0 - s2) * 7.0, 0.0, 1.0);
            let w2 = w * w * (3.0 - 2.0 * w);
            r = r + (sk[0] * 0.95 - r) * w2;
            g = g + (sk[1] * 1.0 - g) * w2;
            b = b + (sk[2] * 1.0 - b) * w2;
            // A bright rim right at the edge of the window.
            let rim = clamp(1.0 - abs(s2 - 0.97) * 14.0, 0.0, 1.0) * 0.25;
            r = r + rim * 0.6; g = g + rim; b = b + rim;
        }
    }
    // Light shafts fall through the surface.
    let sh = 0.5 + 0.5 * sn(az * 16.0 + dy * 6.0 + tm * 0.35);
    let sh2 = 0.5 + 0.5 * sn(az * 37.0 - dy * 3.0 - tm * 0.2);
    let shaft = sh * sh * sh2 * clamp(dy + 0.45, 0.0, 1.0) * 0.17;
    return [r + shaft * 0.6, g + shaft, b + shaft * 0.9];
}

// Above the line, looking down: the sea seen from the air. Weak reflection when you look
// straight down, a mirror at the horizon.
fn above(dx: f64, dy: f64, dz: f64, height: f64, tm: f64) -> f64[3] {
    let hm = sqrt(dx * dx + dz * dz) + 0.000001;
    let az = dx / hm;
    if dy >= 0.0 { return sky(az, dy, tm); }
    let e = 0.0 - dy;
    let q = (height + 0.05) / (e + 0.02);
    let rx = dx * q;
    let rz = dz * q;
    let amp = clamp(e * 9.0, 0.0, 1.0) * 0.05;
    let rip = amp * (sn(rx * 7.0 + tm * 1.8) + sn(rz * 5.5 - tm * 1.4 + sn(rx * 3.1) * 1.5));
    let refl = sky(az + rip * 0.3, abs(e + rip), tm);
    let f1 = 1.0 - e;
    let f2 = f1 * f1;
    let fres = 0.03 + 0.97 * f2 * f2 * f1;
    let mixe = clamp(e * 2.0, 0.0, 1.0);
    let br = 0.05 + 0.08 * mixe;
    let bg = 0.42 + 0.12 * mixe;
    let bb = 0.50 + 0.04 * mixe;
    return [br + (refl[0] - br) * fres, bg + (refl[1] - bg) * fres, bb + (refl[2] - bb) * fres];
}

export "waterline-crossing" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let slider = number_control("height", 0.0);
    let per_pixel = toggle("pixel");
    let wet = toggle("wet");
    if slider != last_slider && time > 0.2 { manual = true; }
    last_slider = slider;

    // Camera height and roll: bobbing by itself, or from the slider, or from the pointer.
    let ph = 6.2831853 * (time + LEAD) / LOOP;
    let s = sin(ph);
    var ch = 0.2 * s * (0.4 + 0.6 * abs(s));
    var roll = 0.07 * sin(time * 0.45 + 1.0);
    let auto = !manual && !hover;
    if hover {
        ch = (50.0 - py) / 50.0 * 0.12;
        roll = (px - 80.0) / 80.0 * 0.3;
    } else if manual {
        ch = slider * 0.2;
    }
    let cr = cos(roll);
    let sr = sin(roll);
    let cp = cos(PITCH);
    let sp = sin(PITCH);

    // Which side of the water is the centre of the lens on? That is all the naive version knows.
    let centre_diff = ch - wave(0.0, time);
    let below_now = centre_diff < 0.0;
    if time < last_time - 0.001 {
        emerge_t = -100.0;
        sub_t = -100.0;
    } else if was_below && !below_now {
        emerge_t = time;
    } else if !was_below && below_now {
        sub_t = time;
    }
    if auto {
        emerge_t = time - (time + LEAD) % LOOP;
        sub_t = time - (time + LEAD + LOOP * 0.5) % LOOP;
    }
    was_below = below_now;
    last_time = time;
    let since = time - emerge_t;       // seconds since the lens came out
    let since_dive = time - sub_t;     // seconds since it went under
    let wet_on = wet && since < 2.0;

    // Fish, projected onto the screen (in the same tilted frame as the water).
    for i in 6 {
        let fi = i as f64;
        let ang = time * (0.16 + 0.03 * fi) + fi * 2.1;
        let fx = 2.8 * sin(ang) + 0.4 * fi - 1.0;
        let fz = 3.0 + 0.9 * fi + 1.0 * sin(fi * 3.0);
        let fy = -0.5 - 0.17 * fi + 0.12 * sin(time * 0.8 + fi) - ch;
        let fc = fz * cp + fy * sp;
        let uc = fy * cp - fz * sp;
        fish_u[i] = fx / (fc * S);
        fish_v[i] = uc / (fc * S);
        fish_len[i] = (0.85 + 0.2 * (i % 3)) / (fc * S);
        fish_dir[i] = if cos(ang) > 0.0 { 1.0 } else { -1.0 };
        fish_trans[i] = 1.0 / (1.0 + 0.1 * fz);
    }

    // Drips run down the lens after surfacing: where each one is, from the time since.
    for i in 16 {
        let fi = i as f64;
        let ts = since - 0.5 * hash(fi * 3.7);
        let life = 1.0 + 0.7 * hash(fi * 9.1);
        let y0 = 4.0 + 62.0 * hash(fi * 5.3);
        drop_x[i] = 6.0 + 148.0 * hash(fi * 1.9 + 0.5);
        drop_top[i] = y0;
        drop_r[i] = 0.0;
        drop_y[i] = y0;
        if ts > 0.0 && ts < life {
            drop_y[i] = y0 + 6.0 * ts + 38.0 * ts * ts;
            let grow = clamp(ts * 6.0, 0.0, 1.0);
            let fade = clamp((life - ts) / 0.3, 0.0, 1.0);
            drop_r[i] = (1.7 + 2.3 * hash(fi * 7.7)) * grow * fade;
        }
    }

    for y in 100 {
        for x in 160 {
            let fx = x as f64;
            let fy2 = y as f64;
            let u = fx - 79.5;
            let v = 49.5 - fy2;
            let ru = u * cr - v * sr;
            let rv = v * cr + u * sr;

            // The test: how high is this pixel's spot on the lens above the water there?
            let diff = ch + K * rv - wave(ru, time);
            var sd = diff / K;
            if !per_pixel { sd = if centre_diff < 0.0 { -100.0 } else { 100.0 }; }
            let below = sd < 0.0;

            // Water on the lens bends what is behind it.
            var eu = 0.0;
            var ev = 0.0;
            var shine = 0.0;
            var dark = 1.0;
            if wet && per_pixel && abs(sd) < 14.0 {
                ev = ev + 2.0 * sd / (1.0 + sd * sd * 0.2);
            }
            if wet_on {
                let tc = 0.6 + 1.0 * fy2 / 100.0;
                let film = clamp((tc - since) / 0.5, 0.0, 1.0);
                if film > 0.0 {
                    eu = eu + film * 2.2 * sn(fy2 * 0.31 + time * 7.0 + fx * 0.04);
                    ev = ev + film * 1.6 * sn(fx * 0.23 - time * 6.0 + fy2 * 0.1);
                    shine = shine + film * 0.05;
                }
                for i in 16 {
                    let r = drop_r[i];
                    if r > 0.0 {
                        let ddx = fx - drop_x[i];
                        if abs(ddx) < r + 1.0 {
                            let ddy = fy2 - drop_y[i];
                            let q = (ddx / (0.78 * r)) * (ddx / (0.78 * r)) + (ddy / (1.25 * r)) * (ddy / (1.25 * r));
                            if q < 1.0 {
                                // Inside a drop the picture is magnified and upside down.
                                eu = eu - ddx * 1.6;
                                ev = ev + ddy * 1.6;
                                if q > 0.6 { dark = 0.78; }
                                if ddx < -0.2 * r && ddy < -0.2 * r && q < 0.7 { shine = shine + 0.4; }
                            } else if ddy < 0.0 && ddy > drop_top[i] - drop_y[i] && abs(ddx) < 0.7 {
                                // The thin wet trail the drop leaves behind.
                                eu = eu + ddx * 0.9;
                                shine = shine + 0.05;
                            }
                        }
                    }
                }
            }
            let su = u + eu;
            let sv = v + ev;
            let ru2 = su * cr - sv * sr;
            let rv2 = sv * cr + su * sr;

            // The view ray through this pixel.
            let rx = ru2 * S;
            let uc = rv2 * S;
            let len = sqrt(1.0 + rx * rx + uc * uc);
            var dx = rx / len;
            var dy = (uc * cp + sp) / len;
            let dz = (cp - uc * sp) / len;

            var col = [0.0, 0.0, 0.0];
            if below {
                // Underwater, the picture wobbles.
                dx = dx + 0.012 * sn(rv2 * 0.35 + time * 2.6);
                dy = dy + 0.01 * sn(ru2 * 0.3 + time * 2.1);
                let depth = if per_pixel { max(0.0 - diff, 0.0) } else { max(0.0 - centre_diff, 0.0) };
                col = under(dx, dy, dz, depth, time);
                for i in 6 {
                    let L = fish_len[i];
                    let ddx = (ru2 - fish_u[i]) * fish_dir[i];
                    let ddy = rv2 - fish_v[i];
                    if abs(ddy) < L * 0.3 && abs(ddx) < L * 0.8 {
                        let a = ddx / (L * 0.5);
                        let bb = ddy / (L * 0.2);
                        var inside = a * a + bb * bb < 1.0;
                        if !inside && ddx < -L * 0.4 && ddx > -L * 0.75 {
                            let w = (0.0 - ddx - L * 0.4) / (L * 0.35);
                            let hh = L * 0.05 + w * L * 0.17;
                            inside = abs(ddy - L * 0.06 * w * sn(time * 9.0 + i)) < hh;
                        }
                        if inside {
                            var fr = 1.0;
                            var fg = 0.55;
                            var fb = 0.15;
                            if i % 3 == 1 { fr = 0.98; fg = 0.85; fb = 0.25; }
                            if i % 3 == 2 { fr = 0.6; fg = 0.78; fb = 0.92; }
                            let shade = 1.0 - 0.3 * clamp(ddy / (L * 0.2), 0.0, 1.0);
                            if abs(ddx - L * 0.1) < L * 0.05 { fr = fr * 0.5; fg = fg * 0.5; fb = fb * 0.6; }
                            if abs(ddx - L * 0.32) < L * 0.035 && abs(ddy + L * 0.04) < L * 0.035 { fr = 0.05; fg = 0.05; fb = 0.08; }
                            let t = fish_trans[i];
                            col = [col[0] + (fr * shade - col[0]) * t, col[1] + (fg * shade - col[1]) * t, col[2] + (fb * shade - col[2]) * t];
                        }
                    }
                }
            } else {
                let height = if per_pixel { max(diff, 0.02) } else { max(centre_diff, 0.02) };
                col = above(dx, dy, dz, height, time);
            }

            // The meniscus: water clings to the lens along the line, a bright band with a dark edge.
            if wet && per_pixel {
                let s2 = (sd + 0.7) / 1.0;
                let a = 1.0 / (1.0 + s2 * s2);
                shine = shine + 0.65 * a;
                if sd < -1.8 && sd > -3.2 { dark = dark * 0.8; }
            }
            let r = col[0] * dark + (1.0 - col[0] * dark) * shine * 0.9;
            let g = col[1] * dark + (1.0 - col[1] * dark) * shine;
            let b = col[2] * dark + (1.0 - col[2] * dark) * shine;
            under_mask[y * 160 + x] = if below { 1 } else { 0 };
            put_rgb(pixels[..], x, y, r * 255.0, g * 255.0, b * 255.0);
        }
    }

    // Bubbles rush up the lens just after it goes under.
    if wet && since_dive < 2.2 {
        for i in 26 {
            let fi = i as f64;
            let ts = since_dive - 0.45 * hash(fi * 2.3);
            if ts > 0.0 {
                let rad = 0.9 + 2.1 * hash(fi * 6.1);
                let by = 106.0 - ts * (55.0 + 45.0 * hash(fi * 4.7));
                let bx = 8.0 + 144.0 * hash(fi * 8.3) + 3.0 * sn(by * 0.12 + fi);
                for oy in 9 {
                    for ox in 9 {
                        let pxl = (bx as i64) + ox - 4;
                        let pyl = (by as i64) + oy - 4;
                        if pxl >= 0 && pxl < 160 && pyl >= 0 && pyl < 100 && under_mask[pyl * 160 + pxl] == 1 {
                            let ddx = pxl as f64 - bx;
                            let ddy = pyl as f64 - by;
                            let d = sqrt(ddx * ddx + ddy * ddy) / rad;
                            let i4 = 4 * (pyl * 160 + pxl);
                            var lift = 0.0;
                            if d < 1.0 { lift = 0.12 + 0.35 * d * d * d * d; }
                            if d < 0.45 && ddx < 0.0 && ddy < 0.0 { lift = 0.7; }
                            if lift > 0.0 {
                                for c in 3 {
                                    let old = pixels[i4 + c] as f64;
                                    pixels[i4 + c] = (old + (255.0 - old) * lift) as u8;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
