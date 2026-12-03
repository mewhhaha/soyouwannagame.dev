namespace anime_3d_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

// A character made of spheres. Each one is nine numbers: centre x y z, radius, material, normal
// kind (0 own, 1 aim from a point, 2 sweep along an axis) and the point or axis for kinds 1 and 2.
let CAP = 192;
var sp: f64[1728] = [0.0; 1728];
var count = 0;
var ca = 1.0;
var sa = 0.0;
let OX = 82.0;
let OY = 50.0;
let BIAS = 1.5;
let EDGE = 1.3;

// Per material: lit colour, then shadow colour. Shadows are a different hue, never plain black.
// 0 skin, 1 hair, 2 coat, 3 steel, 4 eye, 5 scarf, 6 trousers, 7 skin in shade, 8 gold trim, 9 red scarf.
let LIT = [[255.0, 224.0, 200.0], [255.0, 140.0, 72.0], [70.0, 96.0, 214.0], [240.0, 248.0, 255.0],
           [30.0, 22.0, 52.0], [255.0, 244.0, 222.0], [92.0, 100.0, 150.0], [214.0, 130.0, 142.0],
           [255.0, 212.0, 90.0], [238.0, 64.0, 84.0]];
let DARK = [[222.0, 146.0, 156.0], [168.0, 52.0, 76.0], [30.0, 34.0, 112.0], [112.0, 134.0, 214.0],
            [30.0, 22.0, 52.0], [184.0, 150.0, 204.0], [40.0, 38.0, 88.0], [214.0, 130.0, 142.0],
            [176.0, 108.0, 62.0], [132.0, 30.0, 84.0]];

fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}
fn ease(t: f64) -> f64 { return t * t * (3 - 2 * t); }

fn add(x: f64, y: f64, z: f64, r: f64, mat: f64, kind: f64, gx: f64, gy: f64, gz: f64) {
    let i = count * 9;
    sp[i] = OX + x * ca + z * sa;
    sp[i + 1] = OY + y;
    sp[i + 2] = z * ca - x * sa;
    sp[i + 3] = r;
    sp[i + 4] = mat;
    sp[i + 5] = kind;
    if kind == 1 {
        sp[i + 6] = OX + gx * ca + gz * sa;
        sp[i + 7] = OY + gy;
        sp[i + 8] = gz * ca - gx * sa;
    } else {
        sp[i + 6] = gx * ca + gz * sa;
        sp[i + 7] = gy;
        sp[i + 8] = gz * ca - gx * sa;
    }
    count = count + 1;
}

// A tube of spheres from one point to another, radius easing from r1 to r2.
fn limb(sx: f64, sy: f64, sz: f64, ex: f64, ey: f64, ez: f64, r1: f64, r2: f64, mat: f64, n: i64) {
    let dx = ex - sx;
    let dy = ey - sy;
    let dz = ez - sz;
    let l = max(0.001, hypot(hypot(dx, dy), dz));
    for i in n {
        let t = (i * 1.0) / (n * 1.0);
        add(sx + dx * t, sy + dy * t, sz + dz * t, r1 + (r2 - r1) * t, mat, 2, dx / l, dy / l, dz / l);
    }
}

// Where the sword is, as an angle from "down". Wind up slowly, cut fast, recover.
fn swing_angle(pt: f64) -> f64 {
    let ph = pt % 2.0;
    if ph < 0.9 { return 0.3 + 2.0 * ease(ph / 0.9); }
    if ph < 1.15 { return 2.3 - 3.9 * ease((ph - 0.9) / 0.25); }
    return -1.6 + 1.9 * ease((ph - 1.15) / 0.85);
}

fn arm(side: f64, hx: f64, hy: f64, hz: f64) {
    let sx = side * 12.5;
    let sy = -19.0;
    let mx = (sx + hx) / 2 + side * 3;
    let my = (sy + hy) / 2 + 7;
    let mz = (hz) / 2 + 2;
    limb(sx, sy, 0, mx, my, mz, 4.6, 4.0, 5, 3);
    add(mx, my, mz, 4.2, 5, 0, 0, 0, 0);
    limb(mx, my, mz, hx, hy, hz, 4.0, 3.6, 5, 3);
    add(hx, hy, hz, 3.6, 8, 0, 0, 0, 0);
    add(hx, hy, hz + 0.5, 3.1, 0, 0, 0, 0, 0);
}

fn build(pt: f64) {
    let a = 0.3 + 0.15 * sin(pt * 0.8);
    ca = cos(a);
    sa = sin(a);
    count = 0;
    let th = swing_angle(pt);
    let dl = hypot(hypot(sin(th), cos(th)), 0.2);
    let dx = sin(th) / dl;
    let dy = cos(th) / dl;
    let dz = 0.2 / dl;
    // Hair streams behind and the scarf and coat tails lag the body, so a held pose is easy to spot.
    for i in 6 {
        let w = 3.0 * sin(pt * 5 - i * 0.9);
        add(4 + 4.2 * i, -33 + 1.8 * i + w, -9 - i, 4.4 - 0.5 * i, 1, 2, 1, 0.3, 0);
    }
    for i in 9 {
        let w = 3.5 * sin(pt * 6 - i * 0.9);
        add(-4 - 4.2 * i, -21 + 2.2 * i + w, -3 - 0.3 * i, 3.8 - 0.22 * i, 9, 2, -1, 0.3, 0);
    }
    for i in 4 {
        let sw = 2.5 * sin(pt * 4 - i * 0.7) * i / 3;
        add(-7 + sw, 10 + 4.5 * i, -5 - i, 5.2, 2, 2, 0, 1, 0);
        add(7 + sw, 10 + 4.5 * i, -5 - i, 5.2, 2, 2, 0, 1, 0);
    }
    // Legs and trousers, cut off at the knees by the frame.
    limb(-6, 10, 0, -10, 26, 1, 5.8, 5.0, 6, 5);
    limb(-10, 26, 1, -17, 60, 2, 5.0, 4.6, 6, 8);
    limb(6, 10, 0, 11, 26, 2, 5.8, 5.0, 6, 5);
    limb(11, 26, 2, 19, 60, 3, 5.0, 4.6, 6, 8);
    // Torso: wide chest, narrow waist.
    add(0, 8, 0, 9, 2, 2, 0, 1, 0);
    add(0, 0, 0, 7, 2, 2, 0, 1, 0);
    add(0, -13, 0, 11, 2, 1, 0, -13, 0);
    add(0, -8, 8.2, 3.0, 8, 0, 0, 0, 0);
    add(-12.5, -19, 0, 6, 2, 0, 0, 0, 0);
    add(12.5, -19, 0, 6, 2, 0, 0, 0, 0);
    // Neck stays in shadow under the chin.
    add(0, -23, 0, 4.4, 7, 0, 0, 0, 0);
    // Head, face and hair.
    add(0, -31, 0, 9, 0, 0, 0, 0, 0);
    add(-4.0, -30, 7.7, 2.1, 4, 0, 0, 0, 0);
    add(4.0, -30, 7.7, 2.1, 4, 0, 0, 0, 0);
    add(-2.9, -31.2, 9.8, 0.8, 3, 0, 0, 0, 0);
    add(4.5, -31.2, 9.8, 0.8, 3, 0, 0, 0, 0);
    add(0, -26, 9, 1.0, 0, 0, 0, 0, 0);
    add(0, -36, -1, 9.5, 1, 1, 0, -31, 0);
    add(-6, -39, 2.5, 5.0, 1, 1, 0, -31, 0);
    add(1, -41, 3.5, 4.6, 1, 1, 0, -31, 0);
    add(7, -39, 2.5, 4.6, 1, 1, 0, -31, 0);
    add(-9, -29, 0, 4.5, 1, 1, 0, -31, 0);
    add(9, -29, 0, 4.5, 1, 1, 0, -31, 0);
    // Both hands grip the sword; the elbows bend outward.
    let hx = 0 + 18 * sin(th);
    let hy = -6 + 16 * cos(th);
    // The grip is held well in front of the chest, so nothing passes through the body.
    let hz = 17.0;
    arm(1, hx, hy, hz);
    arm(-1, hx - dx * 7, hy - dy * 7, hz - dz * 7);
    // Sword: pommel, grip, guard and a long blade.
    add(hx - dx * 11, hy - dy * 11, hz - dz * 11, 2.2, 8, 0, 0, 0, 0);
    limb(hx - dx * 10, hy - dy * 10, hz - dz * 10, hx + dx * 4, hy + dy * 4, hz + dz * 4, 1.9, 1.9, 6, 4);
    let gx = hx + dx * 5;
    let gy = hy + dy * 5;
    let gz = hz + dz * 5;
    add(gx - dy * 5, gy + dx * 5, gz, 2.2, 8, 0, 0, 0, 0);
    add(gx + dy * 5, gy - dx * 5, gz, 2.2, 8, 0, 0, 0, 0);
    for i in 21 { add(gx + dx * (2 + 2.1 * i), gy + dy * (2 + 2.1 * i), gz + dz * (2 + 2.1 * i), 2.4 - 0.035 * i, 3, 2, dx, dy, dz); }
}

fn lumps(nx: f64, ny: f64, nz: f64, i: f64) -> f64[3] {
    return [sin(nx * 11 + ny * 6 + i * 1.7), sin(ny * 10 + nz * 7 + i * 2.3), sin(nz * 11 + nx * 8 + i * 3.1)];
}

fn backdrop(x: f64, y: f64) -> f64[3] {
    let k = y / 100.0;
    var r = 36 + 34 * k;
    var g = 22 + 16 * k;
    var b = 78 + 30 * k;
    let d = hypot(x - 80, (y - 46) * 1.2);
    if d < 50 { r = r + 22; g = g + 12; b = b + 26; }
    // Flat speed lines fanning out from behind the fighter.
    let ang = atan2(y - 46, x - 80);
    if sin(ang * 17 + 0.4) > 0.72 && d > 30 { r = r + 24; g = g + 16; b = b + 30; }
    return [r, g, b];
}

export "anime-3d" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let two_tone = toggle("tone");
    let tidy = toggle("normals");
    let outline = toggle("outline");
    let hold = toggle("hold");
    // Held poses: the whole character is only re-posed about nine times a second.
    let pt = if hold { floor(time * 9) / 9 } else { time };
    build(pt);
    let lx0 = if hover { (px / 160 - 0.5) * 1.6 } else { -0.7 + 0.5 * sin(pt * 0.7) };
    let ly0 = if hover { (py / 100 - 0.5) * 1.6 - 0.2 } else { -0.55 };
    let ll = hypot(hypot(lx0, ly0), 0.4);
    let lx = lx0 / ll;
    let ly = ly0 / ll;
    let lz = 0.4 / ll;
    for y in 100 {
        for x in 160 {
            var best = -1000.0;
            var bi = -1;
            var hull = -1000.0;
            for i in count {
                let o = i * 9;
                let dx = x - sp[o];
                let dy = y - sp[o + 1];
                let d2 = dx * dx + dy * dy;
                let r = sp[o + 3];
                if d2 < r * r {
                    let z = sp[o + 2] + sqrt(r * r - d2);
                    if z > best { best = z; bi = i; }
                }
                let rh = r + EDGE;
                if d2 < rh * rh && r > 1.5 && sp[o + 4] != 4 {
                    let zb = sp[o + 2] - sqrt(rh * rh - d2);
                    if zb > hull { hull = zb; }
                }
            }
            if bi < 0 {
                if outline && hull > -999.0 {
                    put_rgb(pixels[..], x, y, 22, 12, 36);
                } else {
                    let c = backdrop(x, y);
                    put_rgb(pixels[..], x, y, c[0], c[1], c[2]);
                }
                continue;
            }
            if outline && hull + BIAS > best {
                put_rgb(pixels[..], x, y, 22, 12, 36);
                continue;
            }
            let o = bi * 9;
            let r = sp[o + 3];
            let mat = sp[o + 4] as i64;
            var nx = (x - sp[o]) / r;
            var ny = (y - sp[o + 1]) / r;
            var nz = (best - sp[o + 2]) / r;
            if tidy {
                let kind = sp[o + 5];
                if kind == 1 {
                    let vx = x - sp[o + 6];
                    let vy = y - sp[o + 7];
                    let vz = best - sp[o + 8];
                    let vl = hypot(hypot(vx, vy), vz);
                    nx = vx / vl;
                    ny = vy / vl;
                    nz = vz / vl;
                } else if kind == 2 {
                    let along = nx * sp[o + 6] + ny * sp[o + 7] + nz * sp[o + 8];
                    nx = nx - sp[o + 6] * along;
                    ny = ny - sp[o + 7] * along;
                    nz = nz - sp[o + 8] * along;
                    let nl = max(0.001, hypot(hypot(nx, ny), nz));
                    nx = nx / nl;
                    ny = ny / nl;
                    nz = nz / nl;
                }
            } else {
                // Normals as the mesh happens to have them: every part with its own lumps.
                let mx = nx * ca - nz * sa;
                let mz = nx * sa + nz * ca;
                let wob = lumps(mx, ny, mz, bi);
                nx = nx + 0.75 * wob[0];
                ny = ny + 0.75 * wob[1];
                nz = nz + 0.75 * wob[2];
                let nl = hypot(hypot(nx, ny), nz);
                nx = nx / nl;
                ny = ny / nl;
                nz = nz / nl;
            }
            let l = nx * lx + ny * ly + nz * lz;
            var t = 0.0;
            if two_tone { t = smoothstep(0.26, 0.32, l); }
            else { t = clamp((l + 0.35) / 1.2, 0.0, 1.0); }
            let lit = LIT[mat];
            let dark = DARK[mat];
            var cr = dark[0] + (lit[0] - dark[0]) * t;
            var cg = dark[1] + (lit[1] - dark[1]) * t;
            var cb = dark[2] + (lit[2] - dark[2]) * t;
            if !two_tone && mat != 4 {
                // A plain smooth ramp dims the dark side instead of switching to a shadow colour.
                cr = cr * (0.55 + 0.45 * t);
                cg = cg * (0.55 + 0.45 * t);
                cb = cb * (0.55 + 0.45 * t);
            }
            if mat == 3 || mat == 1 {
                let hl = hypot(hypot(lx, ly), lz + 1.0);
                let sh = (nx * lx + ny * ly + nz * (lz + 1.0)) / hl;
                if sh > (if mat == 3 { 0.97 } else { 0.985 }) && t > 0.5 { cr = 255.0; cg = 252.0; cb = 240.0; }
            }
            if mat == 4 && l > 0.7 && nz > 0.3 { cr = 255.0; cg = 255.0; cb = 255.0; }
            put_rgb(pixels[..], x, y, cr, cg, cb);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
