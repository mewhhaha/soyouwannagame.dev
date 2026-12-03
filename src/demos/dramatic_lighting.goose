namespace dramatic_lighting_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

// World: x is the screen x, z is depth towards the viewer, height goes up from the floor.
// A point at depth z and height h lands on screen row FLOOR + z * SLOPE - h.
let FLOOR = 66.0;
let SLOPE = 0.45;
let FAR = 80.0;

// Occluders and surfaces: x, depth, radius, height, kind (0 round pillar, 1 crate front).
let OX = [20.0, 64.0, 108.0, 150.0, 44.0, 126.0, 96.0, 10.0];
let OZ = [3.0, 3.0, 3.0, 3.0, 40.0, 40.0, 52.0, 48.0];
let OR = [5.0, 5.0, 5.0, 5.0, 6.5, 7.0, 7.0, 6.0];
let OH = [140.0, 140.0, 140.0, 140.0, 140.0, 140.0, 10.0, 8.0];
let OK = [0, 0, 0, 0, 0, 0, 1, 1];
let NOBJ = 8;

var fig_x = 80.0;
var fig_z = 24.0;
var lamp_x = 40.0;
var lamp_y = 10.0;

fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}
fn hash(x: f64, y: f64) -> f64 {
    let s = sin(x * 127.1 + y * 311.7) * 43758.5453;
    return s - floor(s);
}

// Is the segment from p to the lamp blocked? Pillars and the figure are vertical cylinders.
fn blocked(px: f64, ph: f64, pz: f64, kx: f64, kh: f64, kz: f64) -> f64 {
    let dx = kx - px;
    let dz = kz - pz;
    let dh = kh - ph;
    let a = dx * dx + dz * dz;
    if a < 0.0001 { return 0.0; }
    for i in 9 {
        var cx = fig_x;
        var cz = fig_z;
        var r = 5.0;
        var top = 36.0;
        if i < NOBJ { cx = OX[i]; cz = OZ[i]; r = OR[i]; top = OH[i]; }
        let ox = px - cx;
        let oz = pz - cz;
        let b = ox * dx + oz * dz;
        let c = ox * ox + oz * oz - r * r;
        let disc = b * b - a * c;
        if disc > 0.0 {
            let sq = sqrt(disc);
            let t = (-b - sq) / a;
            if t > 0.04 && t < 1.0 {
                let hh = ph + dh * t;
                if hh > 0.0 && hh < top { return 1.0; }
            }
        }
    }
    return 0.0;
}

fn spot(px: f64, ph: f64, pz: f64, kx: f64, kh: f64, kz: f64, ax: f64, ah: f64, az: f64) -> f64 {
    let vx = px - kx;
    let vh = ph - kh;
    let vz = pz - kz;
    let vl = max(0.001, hypot(hypot(vx, vh), vz));
    let wx = ax - kx;
    let wh = ah - kh;
    let wz = az - kz;
    let wl = hypot(hypot(wx, wh), wz);
    let c = (vx * wx + vh * wh + vz * wz) / (vl * wl);
    return smoothstep(0.62, 0.86, c) / (1.0 + (vl / 75.0) * (vl / 75.0));
}

// The figure as a few round parts at depth fig_z. Returns coverage, normal (nx, nh, nz),
// material (1 skin, 2 shirt, 3 trousers, 4 hair) packed in one array.
fn part(x: f64, y: f64, ax: f64, ay: f64, bx: f64, by: f64, r: f64) -> f64[3] {
    let dx = bx - ax;
    let dy = by - ay;
    let l2 = dx * dx + dy * dy;
    var h = 0.0;
    if l2 > 0.0001 { h = clamp(((x - ax) * dx + (y - ay) * dy) / l2, 0.0, 1.0); }
    let qx = x - ax - dx * h;
    let qy = y - ay - dy * h;
    let d2 = qx * qx + qy * qy;
    if d2 >= r * r { return [0.0, 0.0, 0.0]; }
    return [qx / r, -qy / r, sqrt(1.0 - d2 / (r * r))];
}

export "dramatic-lighting" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let amb = number_control("ambient", 0.08);
    let key_on = toggle("key");
    let rim_on = toggle("rim");
    let fog_on = toggle("fog");

    // The figure walks back and forth. The lamp hangs up and to its left, and pointing moves it.
    let walk = time * 0.22;
    fig_x = 80 + 42 * sin(walk);
    let dir = if cos(walk) >= 0 { 1.0 } else { -1.0 };
    let phase = time * 6.0;
    let y0 = FLOOR + fig_z * SLOPE;
    let tx = if hover { px } else { fig_x - 30 + 10 * sin(time * 0.5) };
    let ty = if hover { py } else { 9 + 3 * sin(time * 0.7) };
    lamp_x = lamp_x + (tx - lamp_x) * min(1.0, dt * 8);
    lamp_y = lamp_y + (ty - lamp_y) * min(1.0, dt * 8);
    let kx = lamp_x;
    let kz = 27.0;
    let kh = FLOOR + kz * SLOPE - lamp_y;
    let ax = fig_x;
    let ah = 10.0;
    let az = fig_z;

    // Figure geometry, screen space.
    let sw = 4.2 * sin(phase);
    let hip = y0 - 14.5;
    let neck = y0 - 25;

    for y in 100 {
        for x in 160 {
            // 1. Find the nearest surface along the view ray.
            var z = 0.0;
            var h = 0.0;
            var nx = 0.0;
            var nh = 0.0;
            var nz = 1.0;
            var kind = 0;
            var u = x * 1.0;
            var v = y * 1.0;
            if y >= FLOOR {
                z = (y - FLOOR) / SLOPE;
                nh = 1.0;
                nz = 0.0;
                kind = 1;
            } else {
                h = FLOOR - y;
            }
            var albedo = [0.0, 0.0, 0.0];
            for i in NOBJ {
                let dx = x - OX[i];
                if abs(dx) < OR[i] {
                    if OK[i] == 0 {
                        let cn = sqrt(1.0 - (dx / OR[i]) * (dx / OR[i]));
                        let zz = OZ[i] + cn * OR[i];
                        let hh = FLOOR + zz * SLOPE - y;
                        if hh > 0.0 && hh < OH[i] && zz > z {
                            z = zz; h = hh; nx = dx / OR[i]; nh = 0.0; nz = cn; kind = 2;
                            u = dx; v = hh;
                        }
                    } else {
                        let zz = OZ[i] + OR[i];
                        let hh = FLOOR + zz * SLOPE - y;
                        if hh > 0.0 && hh < OH[i] && zz > z {
                            z = zz; h = hh; nx = 0.0; nh = 0.0; nz = 1.0; kind = 3;
                            if abs(dx) > OR[i] - 1.5 { nx = dx / OR[i]; nz = 0.7; }
                            u = dx; v = hh;
                        }
                    }
                }
            }
            // The figure, built from round parts. Material picks the colour.
            var fm = 0;
            var f = part(x, y, fig_x, neck - 1, fig_x, hip + 1, 5.6);
            if f[2] > 0.0 { fm = 2; }
            var g = part(x, y, fig_x - 2.1, hip, fig_x - 2.1 + sw, y0 - 1, 2.8);
            if g[2] > 0.0 && g[2] > f[2] * 0.0 && fm == 0 { f = g; fm = 3; }
            g = part(x, y, fig_x + 2.1, hip, fig_x + 2.1 - sw, y0 - 1, 2.8);
            if g[2] > 0.0 && fm == 0 { f = g; fm = 3; }
            g = part(x, y, fig_x, y0 - 31.5, fig_x, y0 - 31.5, 4.9);
            if g[2] > 0.0 {
                f = g;
                fm = 1;
                if y < y0 - 32.5 || (x - fig_x) * dir < -1.0 { fm = 4; }
            }
            g = part(x, y, fig_x + dir * 0.5, neck + 1, fig_x + dir * 0.5 - 0.4 * sw, hip + 2, 2.3);
            if g[2] > 0.0 && g[2] > 0.0 && fm == 2 && g[2] > 0.0 { f = g; }
            let fz = fig_z + f[2] * 5.0;
            if fm > 0 && fz > z {
                z = fz;
                nx = f[0]; nh = f[1]; nz = f[2];
                h = y0 - y;
                kind = 4;
            }
            if kind == 0 { u = x; v = h; }

            // 2. Albedo: muted greys and greens, with one accent, the red shirt.
            var tex = 1.0;
            if kind == 0 {
                let row = floor(h / 12.0);
                tex = 0.86 + 0.14 * hash(floor((x + 6 * (row % 2)) / 12.0), row);
                if (h % 12.0) < 1.0 { tex = tex * 0.7; }
                albedo = [0.40 * tex, 0.44 * tex, 0.42 * tex];
            } else if kind == 1 {
                let plank = floor(x / 9.0);
                tex = 0.84 + 0.16 * hash(plank, floor(z / 14.0));
                if (x % 9.0) < 1.0 { tex = tex * 0.7; }
                albedo = [0.34 * tex, 0.32 * tex, 0.30 * tex];
            } else if kind == 2 {
                tex = 0.9 + 0.1 * sin(h * 0.8 + u * 0.3);
                albedo = [0.50 * tex, 0.48 * tex, 0.44 * tex];
            } else if kind == 3 {
                tex = 0.9 + 0.1 * hash(floor(u / 4.0), floor(v / 3.0));
                albedo = [0.55 * tex, 0.45 * tex, 0.34 * tex];
            } else {
                if fm == 1 { albedo = [0.55, 0.42, 0.34]; }
                else if fm == 2 { albedo = [0.85, 0.14, 0.12]; }
                else if fm == 3 { albedo = [0.14, 0.14, 0.17]; }
                else { albedo = [0.07, 0.06, 0.06]; }
            }
            let sy = FLOOR + z * SLOPE - h;
            let ph = if kind == 1 { 0.0 } else { h };

            // 3. Light. Ambient is the same everywhere, which is what makes a scene look flat.
            var lr = 0.75 * amb;
            var lg = 0.85 * amb;
            var lb = 1.0 * amb;
            if key_on {
                let lx = kx - x;
                let lh = kh - ph;
                let lz = kz - z;
                let ll = max(0.001, hypot(hypot(lx, lh), lz));
                let dif = max(0.0, (nx * lx + nh * lh + nz * lz) / ll);
                let s = spot(x, ph, z, kx, kh, kz, ax, ah, az);
                var lit = dif * s * 3.2;
                if lit > 0.001 { lit = lit * (1.0 - blocked(x, ph + 0.5, z, kx, kh, kz)); }
                lr = lr + lit * 1.0;
                lg = lg + lit * 0.74;
                lb = lb + lit * 0.42;
            }
            var cr = albedo[0] * lr;
            var cg = albedo[1] * lg;
            var cb = albedo[2] * lb;
            if rim_on && (kind >= 2) {
                // A light behind the subject: only grazing surfaces catch it, on every edge.
                let edge = pow(1.0 - clamp(nz, 0.0, 1.0), 1.7);
                let top = 0.6 + 0.4 * clamp(nh + 0.3, 0.0, 1.0);
                let rim = edge * top * 1.5;
                cr = cr + rim * (0.34 + 0.5 * albedo[0]);
                cg = cg + rim * (0.52 + 0.4 * albedo[1]);
                cb = cb + rim * (0.66 + 0.3 * albedo[2]);
            }

            // 4. Fog: march from the surface towards the viewer and collect light that lands in the air.
            if fog_on {
                let steps = 20;
                let span = FAR - z;
                let step = span / steps;
                let jitter = hash(x * 1.3, y * 1.7);
                var sum = 0.0;
                if key_on {
                    for s in steps {
                        let sz = z + (s + jitter) * step;
                        let sh = FLOOR + sz * SLOPE - y;
                        if sh > 0.0 {
                            let sp = spot(x, sh, sz, kx, kh, kz, ax, ah, az);
                            if sp > 0.001 { sum = sum + sp * (1.0 - blocked(x, sh, sz, kx, kh, kz)); }
                        }
                    }
                }
                let haze = 1.0 - exp(-0.006 * span);
                let beam = sum * step * 0.010;
                cr = cr * (1.0 - haze * 0.4) + haze * 0.10 * (0.04 + amb) + beam * 1.0;
                cg = cg * (1.0 - haze * 0.4) + haze * 0.13 * (0.04 + amb) + beam * 0.78;
                cb = cb * (1.0 - haze * 0.4) + haze * 0.17 * (0.04 + amb) + beam * 0.5;
            }
            // The lamp itself, if nothing is in front of it.
            if key_on {
                let gx = x - kx;
                let gy = y - lamp_y;
                let gd = gx * gx + gy * gy;
                if kz > z {
                    let bulb = exp(-gd / 5.0) * 2.4 + (if fog_on { exp(-gd / 90.0) * 0.5 } else { 0.0 });
                    cr = cr + bulb;
                    cg = cg + bulb * 0.86;
                    cb = cb + bulb * 0.6;
                }
            }
            // Tone map and vignette.
            let vx = (x - 80) / 100.0;
            let vy = (y - 50) / 70.0;
            let vig = clamp(1.1 - 0.5 * (vx * vx + vy * vy), 0.3, 1.0);
            cr = cr * vig;
            cg = cg * vig;
            cb = cb * vig;
            cr = cr / (1.0 + 0.5 * cr);
            cg = cg / (1.0 + 0.5 * cg);
            cb = cb / (1.0 + 0.5 * cb);
            put_rgb(pixels[..], x, y, 255.0 * pow(cr, 0.8), 255.0 * pow(cg, 0.8), 255.0 * pow(cb, 0.8));
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
