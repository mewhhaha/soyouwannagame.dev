namespace planet_terrain_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

// A lattice of random numbers, 32 cells wide each way, wrapping. Value noise reads eight of them.
let GRID = 32;
var lattice: f64[32768] = [0.0; 32768];
var ready = false;

// Seven craters as unit directions and radii, built once.
var crater_dir: f64[21] = [0.0; 21];
var crater_size: f64[7] = [0.0; 7];

// The settings for this frame, so the height function can be called from anywhere without passing them.
var octaves = 3;
var scale_height = 0.5;
var use_ridges = true;
var use_oceans = true;
var use_craters = true;

fn mix(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }
fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}
fn fract(x: f64) -> f64 { x - floor(x) }

fn setup() {
    for i in 32768 {
        let s = sin(i * 12.9898 + 78.233) * 43758.5453;
        lattice[i] = s - floor(s);
    }
    // Longitude and latitude of each crater, then its size as a straight-line distance on the unit sphere.
    let lon = [0.4, 1.9, 2.8, 4.1, 5.0, 5.9, 3.5];
    let lat = [0.35, -0.3, 0.55, 0.1, -0.5, 0.45, -0.1];
    let size = [0.2, 0.15, 0.12, 0.25, 0.14, 0.11, 0.1];
    for i in 7 {
        crater_dir[i * 3] = cos(lat[i]) * cos(lon[i]);
        crater_dir[i * 3 + 1] = sin(lat[i]);
        crater_dir[i * 3 + 2] = cos(lat[i]) * sin(lon[i]);
        crater_size[i] = size[i];
    }
    ready = true;
}

// Smooth 3D value noise: blend the eight lattice values around the point.
fn noise(x: f64, y: f64, z: f64) -> f64 {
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
    let x0 = ix * 1024;
    let x1 = jx * 1024;
    let y0 = iy * 32;
    let y1 = jy * 32;
    let a = mix(mix(lattice[x0 + y0 + iz], lattice[x1 + y0 + iz], ux), mix(lattice[x0 + y1 + iz], lattice[x1 + y1 + iz], ux), uy);
    let b = mix(mix(lattice[x0 + y0 + jz], lattice[x1 + y0 + jz], ux), mix(lattice[x0 + y1 + jz], lattice[x1 + y1 + jz], ux), uy);
    return mix(a, b, uz);
}

// Continents: layered noise, then pushed away from the middle so there is clearly land and clearly sea.
// Zero is the shoreline. Positive is land.
fn land(x: f64, y: f64, z: f64) -> f64 {
    var sum = 0.0;
    var amp = 0.5;
    var total = 0.0;
    var f = 1.25;
    var i = 0;
    while i < octaves {
        sum = sum + amp * noise(x * f + 5.1, y * f + 2.7, z * f + 9.3);
        total = total + amp;
        amp = amp * 0.5;
        f = f * 2.0;
        i = i + 1;
    }
    return (sum / total - 0.5) * 2.1 + 0.2;
}

// Ridged noise: fold the noise over at its middle value, so its creases become sharp ridge lines.
fn ridges(x: f64, y: f64, z: f64) -> f64 {
    var sum = 0.0;
    var amp = 0.6;
    var total = 0.0;
    var f = 3.4;
    var i = 0;
    while i < octaves {
        let n = 1.0 - abs(2.0 * noise(x * f + 1.3, y * f + 7.9, z * f + 4.4) - 1.0);
        sum = sum + amp * n * n;
        total = total + amp;
        amp = amp * 0.5;
        f = f * 2.0;
        i = i + 1;
    }
    return sum / total;
}

// A bowl with a raised rim, in units of the crater's own size.
fn crater_term(x: f64, y: f64, z: f64) -> f64 {
    var c = 0.0;
    for i in 7 {
        let dx = x - crater_dir[i * 3];
        let dy = y - crater_dir[i * 3 + 1];
        let dz = z - crater_dir[i * 3 + 2];
        let t = sqrt(dx * dx + dy * dy + dz * dz) / crater_size[i];
        if t < 1.8 {
            let bowl = if t < 1.0 { -(1.0 - t * t) } else { 0.0 };
            let rim = 0.55 * exp(-(t - 1.0) * (t - 1.0) * 14.0);
            c = c + (bowl * 0.8 + rim) * crater_size[i];
        }
    }
    return c;
}

// How tall the mountains are before the slider, in the same units as the land value.
fn relief(x: f64, y: f64, z: f64, l: f64) -> f64 {
    var shore = l;
    if use_oceans { shore = max(l, 0.0); }
    var e = shore * 0.5;
    if use_ridges && l > 0.03 {
        e = e + ridges(x, y, z) * smoothstep(0.03, 0.3, l) * 0.42;
    }
    return e;
}

// The displacement along the direction from the centre of the planet.
fn height(x: f64, y: f64, z: f64) -> f64 {
    let l = land(x, y, z);
    var h = relief(x, y, z, l) * 0.3 * scale_height;
    if use_craters { h = h + crater_term(x, y, z) * 1.2 * scale_height; }
    return h;
}

fn put(x: i64, y: i64, r: f64, g: f64, b: f64) {
    let i = 4 * (160 * y + x);
    pixels[i] = clamp(r, 0.0, 255.0) as u8;
    pixels[i + 1] = clamp(g, 0.0, 255.0) as u8;
    pixels[i + 2] = clamp(b, 0.0, 255.0) as u8;
    pixels[i + 3] = 255;
}

// Rotate a world vector into the planet's own frame: undo the tilt, then the spin.
fn to_planet(v: f64[3], spin: f64, tilt: f64) -> f64[3] {
    let ct = cos(tilt);
    let st = sin(tilt);
    let y1 = v[1] * ct + v[2] * st;
    let z1 = v[2] * ct - v[1] * st;
    let cs = cos(spin);
    let ss = sin(spin);
    return [v[0] * cs - z1 * ss, y1, v[0] * ss + z1 * cs];
}

fn unit(v: f64[3]) -> f64[3] { v / sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]) }

export "planet-terrain" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !ready { setup(); }
    scale_height = number_control("height", 0.6);
    octaves = clamp(number_control("octaves", 3), 1.0, 5.0) as i64;
    use_ridges = toggle("ridged");
    use_oceans = toggle("oceans");
    use_craters = toggle("craters");
    let air = toggle("atmosphere");

    let spin = time * 0.22 + 0.6;
    let tilt = 0.32;
    // Screen axes expressed in the planet's frame, so a point on the ray is a mix of them.
    let ex = to_planet([1.0, 0.0, 0.0], spin, tilt);
    let ey = to_planet([0.0, 1.0, 0.0], spin, tilt);
    let ez = to_planet([0.0, 0.0, 1.0], spin, tilt);
    // The sun sits to the upper left and in front; pointing swings it around.
    var sun_w = unit([-0.65, 0.35, -0.7]);
    if hover { sun_w = unit([(px - 80) / 50, (50 - py) / 50, -0.45]); }
    let sun = to_planet(sun_w, spin, tilt);

    let radius = 33.0;
    let k = scale_height;
    // The shell the surface can lie in. Rays only march inside it.
    var hi = 1.0 + 0.3 * k * 0.62;
    var lo = 1.0;
    if !use_oceans { lo = 1.0 - 0.3 * k * 0.26; }
    if use_craters { hi = hi + 0.1 * k; lo = lo - 0.1 * k; }
    hi = hi + 0.01;
    lo = lo - 0.01;

    for y in 100 {
        for x in 160 {
            let sx = (x - 79.5) / radius;
            let sy = (49.5 - y) / radius;
            let s2 = sx * sx + sy * sy;
            var r = 3.0;
            var g = 4.0;
            var b = 14.0 + 12.0 * (y / 100.0);
            // Stars, blinking slowly.
            let star = fract(sin(x * 91.3 + y * 17.7) * 4375.5);
            if star > 0.992 {
                let tw = 0.6 + 0.4 * sin(time * 2.0 + x * 3.1 + y);
                let v = 120.0 + 135.0 * (star - 0.992) * 90.0 * tw;
                r = v; g = v; b = v * 1.05;
            }
            var hit = false;
            if s2 < hi * hi {
                let zc = sqrt(hi * hi - s2);
                var z_end = zc;
                if s2 < lo * lo { z_end = -sqrt(lo * lo - s2) + 0.0; }
                // March from the front of the shell toward the back, stopping at the first point under the surface.
                let steps = 24.0;
                let dz = (z_end + zc) / steps;
                var t = -zc;
                var t_prev = t;
                var i = 0;
                while i < 24 && !hit {
                    let ox = sx * ex[0] + sy * ey[0] + t * ez[0];
                    let oy = sx * ex[1] + sy * ey[1] + t * ez[1];
                    let oz = sx * ex[2] + sy * ey[2] + t * ez[2];
                    let len = sqrt(ox * ox + oy * oy + oz * oz);
                    if len < 1.0 + height(ox / len, oy / len, oz / len) { hit = true; } else {
                        t_prev = t;
                        t = t + dz;
                    }
                    i = i + 1;
                }
                // The last step can overshoot the inner sphere; that still counts as a hit if it ended inside.
                if hit {
                    // Bisect between the last point above the surface and the first below.
                    var a = t_prev;
                    var c = t;
                    for j in 4 {
                        let m = (a + c) * 0.5;
                        let ox = sx * ex[0] + sy * ey[0] + m * ez[0];
                        let oy = sx * ex[1] + sy * ey[1] + m * ez[1];
                        let oz = sx * ex[2] + sy * ey[2] + m * ez[2];
                        let len = sqrt(ox * ox + oy * oy + oz * oz);
                        if len < 1.0 + height(ox / len, oy / len, oz / len) { c = m; } else { a = m; }
                    }
                    let px_ = sx * ex[0] + sy * ey[0] + c * ez[0];
                    let py_ = sx * ex[1] + sy * ey[1] + c * ez[1];
                    let pz_ = sx * ex[2] + sy * ey[2] + c * ez[2];
                    let len = sqrt(px_ * px_ + py_ * py_ + pz_ * pz_);
                    let dx = px_ / len;
                    let dy = py_ / len;
                    let dz2 = pz_ / len;
                    let h = len - 1.0;

                    // Normal from the height differences: nudge the direction two ways along the surface.
                    let e = 0.012;
                    var t1x = dy; var t1y = -dx; var t1z = 0.0;
                    if abs(dz2) < 0.9 { t1x = dy; t1y = -dx; t1z = 0.0; } else { t1x = 0.0; t1y = dz2; t1z = -dy; }
                    let tl = sqrt(t1x * t1x + t1y * t1y + t1z * t1z);
                    t1x = t1x / tl; t1y = t1y / tl; t1z = t1z / tl;
                    let t2x = dy * t1z - dz2 * t1y;
                    let t2y = dz2 * t1x - dx * t1z;
                    let t2z = dx * t1y - dy * t1x;
                    let h1 = height(dx + t1x * e, dy + t1y * e, dz2 + t1z * e);
                    let h2 = height(dx + t2x * e, dy + t2y * e, dz2 + t2z * e);
                    let l1 = sqrt((dx + t1x * e) * (dx + t1x * e) + (dy + t1y * e) * (dy + t1y * e) + (dz2 + t1z * e) * (dz2 + t1z * e));
                    let l2 = sqrt((dx + t2x * e) * (dx + t2x * e) + (dy + t2y * e) * (dy + t2y * e) + (dz2 + t2z * e) * (dz2 + t2z * e));
                    let g1 = (h1 - h) / (e / l1) * 1.0;
                    let g2 = (h2 - h) / (e / l2) * 1.0;
                    var nx = dx * (1 + h) - t1x * g1 - t2x * g2;
                    var ny = dy * (1 + h) - t1y * g1 - t2y * g2;
                    var nz = dz2 * (1 + h) - t1z * g1 - t2z * g2;
                    let nl = sqrt(nx * nx + ny * ny + nz * nz);
                    nx = nx / nl; ny = ny / nl; nz = nz / nl;

                    // What the surface is made of: the raw land value, not the scaled one, so the map keeps its colours at height 0.
                    let l = land(dx, dy, dz2);
                    var shore = l;
                    if use_oceans { shore = max(l, 0.0); }
                    var e_raw = shore * 0.5;
                    if use_ridges { e_raw = e_raw + ridges(dx, dy, dz2) * smoothstep(0.03, 0.3, l) * 0.42; }
                    let slope = 1.0 - clamp(nx * dx + ny * dy + nz * dz2, 0.0, 1.0);
                    var cr = 0.0;
                    if use_craters { cr = crater_term(dx, dy, dz2); }

                    var ar = 0.0; var ag = 0.0; var ab = 0.0;
                    var water = false;
                    if l <= 0.0 && use_oceans {
                        water = true;
                        let d = clamp(-l / 0.28, 0.0, 1.0);
                        ar = mix(70.0, 14.0, d); ag = mix(170.0, 50.0, d); ab = mix(190.0, 120.0, d);
                    } else if l <= 0.0 {
                        // No sea: the basins are dry seabed.
                        let d = clamp(-l / 0.28, 0.0, 1.0);
                        ar = mix(176.0, 110.0, d); ag = mix(140.0, 84.0, d); ab = mix(92.0, 66.0, d);
                    } else if e_raw < 0.045 {
                        ar = 224.0; ag = 204.0; ab = 142.0;
                    } else if e_raw < 0.24 {
                        let f = smoothstep(0.045, 0.24, e_raw);
                        ar = mix(88.0, 52.0, f); ag = mix(166.0, 132.0, f); ab = mix(70.0, 62.0, f);
                    } else if e_raw < 0.36 {
                        let f = smoothstep(0.24, 0.36, e_raw);
                        ar = mix(52.0, 134.0, f); ag = mix(132.0, 120.0, f); ab = mix(62.0, 108.0, f);
                    } else {
                        let f = smoothstep(0.38, 0.5, e_raw);
                        ar = mix(134.0, 244.0, f); ag = mix(120.0, 246.0, f); ab = mix(108.0, 252.0, f);
                    }
                    // Steep slopes show bare rock whatever their height.
                    if !water && e_raw > 0.05 {
                        let rock = smoothstep(0.08, 0.22, slope * 3.0);
                        ar = mix(ar, 128.0, rock * 0.7); ag = mix(ag, 116.0, rock * 0.7); ab = mix(ab, 108.0, rock * 0.7);
                    }
                    // Craters: grey rock, darker in the bowl.
                    if use_craters && abs(cr) > 0.002 {
                        let m = clamp(abs(cr) / 0.03, 0.0, 0.75);
                        let dark = if cr < 0.0 { 0.78 } else { 1.0 };
                        ar = mix(ar, 150.0 * dark, m); ag = mix(ag, 142.0 * dark, m); ab = mix(ab, 136.0 * dark, m);
                    }

                    // Lighting: the sun against the surface normal, and a short hop toward the sun to see if a hill is in the way.
                    let lit = nx * sun[0] + ny * sun[1] + nz * sun[2];
                    var shade = 1.0;
                    if k > 0.05 {
                        for j in 2 {
                            let q = 0.035 + 0.05 * j;
                            let qx = px_ + sun[0] * q;
                            let qy = py_ + sun[1] * q;
                            let qz = pz_ + sun[2] * q;
                            let ql = sqrt(qx * qx + qy * qy + qz * qz);
                            if ql < 1.0 + height(qx / ql, qy / ql, qz / ql) - 0.004 { shade = 0.35; }
                        }
                    }
                    let diff = clamp((lit + 0.08) / 1.08, 0.0, 1.0) * shade;
                    // Sun against the smooth ball: this is what decides day and night.
                    let day = smoothstep(-0.12, 0.25, dx * sun[0] + dy * sun[1] + dz2 * sun[2]);
                    let light = diff * (0.35 + 0.65 * day);
                    var cr2 = ar * (0.16 + 1.0 * light);
                    var cg2 = ag * (0.2 + 0.98 * light);
                    var cb2 = ab * (0.36 + 0.9 * light);
                    cr2 = cr2 + ar * 0.16 * light * light; cg2 = cg2 + ag * 0.12 * light * light;
                    if water {
                        // A sun glint on the sea.
                        let vx = -ez[0]; let vy = -ez[1]; let vz = -ez[2];
                        let rd = 2.0 * lit;
                        let rx = nx * rd - sun[0]; let ry = ny * rd - sun[1]; let rz = nz * rd - sun[2];
                        let sp = max(0.0, rx * vx + ry * vy + rz * vz);
                        let glint = pow(sp, 36.0) * day * shade;
                        cr2 = cr2 + 255.0 * glint; cg2 = cg2 + 240.0 * glint; cb2 = cb2 + 210.0 * glint;
                    }
                    if air {
                        // Rim glow: strongest where the surface turns edge-on to the camera, and only on the sunlit side.
                        let facing = clamp(-(dx * ez[0] + dy * ez[1] + dz2 * ez[2]), 0.0, 1.0);
                        let rim = pow(1.0 - facing, 3.0) * (0.15 + 0.85 * day);
                        cr2 = cr2 + 90.0 * rim * 1.1; cg2 = cg2 + 160.0 * rim * 1.1; cb2 = cb2 + 255.0 * rim * 1.1;
                    }
                    r = cr2; g = cg2; b = cb2;
                }
            }
            if !hit && air {
                // Halo behind the planet, brighter toward the sun and hidden by the peaks in front of it.
                let s = sqrt(s2);
                let glow = exp(-max(s - 1.0, 0.0) * 9.0) * 0.8;
                let toward = if s > 0.01 { (sx / s) * sun_w[0] + (sy / s) * sun_w[1] } else { 0.0 };
                let side = clamp(0.3 + 0.7 * toward + 0.3 * (-sun_w[2]), 0.0, 1.0);
                let a = glow * side;
                r = r + 70.0 * a; g = g + 140.0 * a; b = b + 255.0 * a;
            }
            put(x, y, r, g, b);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
