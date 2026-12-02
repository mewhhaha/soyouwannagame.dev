namespace stable_dither_lesson;
import stage;
import std;
import math;

// A ship's hold, ray traced per pixel and printed in Obra Dinn's two inks.
let FOCAL = 120.0;    // pixels: one dither cell covers about one pixel at the centre of the view
let EYE = V { 0, 1.4, -1.6 };
let LANTERNS = [V { 0.35, 1.9, 1.58 }, V { -0.3, 1.9, 7.58 }];
let RIBS = 1.5;       // metres between the hull's frames

// Void-and-cluster blue noise (Ulichney 1993), precomputed offline for a 16 × 16 tile.
let BLUE = [
    143, 15, 159, 103, 67, 7, 237, 172, 125, 196, 253, 140, 208, 4, 41, 247,
    202, 113, 217, 35, 198, 151, 80, 48, 96, 161, 17, 86, 222, 115, 163, 79,
    21, 66, 177, 138, 240, 116, 219, 29, 242, 60, 183, 44, 155, 57, 231, 184,
    100, 254, 3, 84, 51, 19, 182, 129, 203, 107, 227, 132, 194, 94, 25, 134,
    207, 154, 121, 221, 192, 97, 158, 69, 0, 146, 32, 78, 8, 244, 175, 50,
    235, 38, 173, 68, 145, 30, 251, 216, 88, 174, 249, 123, 213, 148, 110, 75,
    142, 93, 18, 243, 106, 204, 55, 120, 40, 195, 64, 166, 37, 58, 199, 14,
    118, 188, 214, 45, 133, 6, 170, 141, 234, 98, 20, 108, 238, 85, 169, 226,
    56, 152, 77, 165, 233, 91, 190, 73, 11, 160, 209, 137, 185, 2, 130, 33,
    89, 241, 24, 114, 63, 215, 34, 246, 112, 223, 46, 71, 220, 101, 252, 206,
    10, 136, 200, 179, 16, 127, 150, 53, 168, 82, 144, 27, 156, 42, 65, 162,
    105, 228, 39, 95, 255, 186, 99, 205, 22, 189, 250, 111, 201, 180, 124, 191,
    49, 72, 167, 147, 47, 76, 9, 239, 122, 62, 5, 90, 236, 23, 81, 245,
    117, 211, 1, 218, 119, 225, 164, 139, 87, 178, 210, 131, 54, 149, 12, 157,
    31, 176, 128, 83, 26, 193, 59, 36, 232, 153, 43, 229, 171, 102, 224, 197,
    92, 230, 52, 248, 181, 135, 104, 212, 13, 70, 109, 28, 74, 187, 126, 61,
];

// The trick. Fixed to the screen, the threshold belongs to the pixel. Stable, it belongs to the
// direction the pixel looks in: longitude and latitude on a sphere around the camera, scaled so
// one cell is one pixel wide at the centre. When the camera turns, the dots turn with the walls.
fn threshold(x: i64, y: i64, ray: V, stable: bool, blue: bool) -> f64 {
    let u = if stable { floor(atan2(ray.x, ray.z) * FOCAL) as i64 } else { x };
    let v = if stable { floor(-asin(ray.y) * FOCAL) as i64 } else { y };
    return if blue { (BLUE[(v % 16) * 16 + u % 16] + 0.5) / 256.0 } else { bayer_threshold(u, v) };
}

struct V { x: f64 = 0, y: f64 = 0, z: f64 = 0 }
fn dot3(a: V, b: V) -> f64 { a.x * b.x + a.y * b.y + a.z * b.z }
fn unit(v: V) -> V { v / sqrt(dot3(v, v)) }

// What a ray struck: distance, surface normal, which object (for outlines) and its material.
let PLANKS = 0;
let WOOD = 1;
let STAVES = 2;
let FRAME = 3;
let LAMP = 4;
struct Hit { t: f64 = 1e9, n: V = V {}, id: i64 = 0, mat: i64 = 0 }

// The hold from inside: round sides under a flat deck, closed by a bulkhead at each end.
fn hit_hull(o: V, d: V, h: Hit&) {
    let oy = o.y - 1.0;
    let a = d.x * d.x + d.y * d.y;
    let b = o.x * d.x + oy * d.y;
    let side = (-b + sqrt(b * b - a * (o.x * o.x + oy * oy - 6.25))) / a;
    h = Hit { side, V { -(o.x + d.x * side) / 2.5, -(oy + d.y * side) / 2.5, 0 }, 101, PLANKS };
    let below = -o.y / d.y;
    if below > 0 && below < h.t { h = Hit { below, V { 0, 1, 0 }, 102, PLANKS }; }
    let above = (2.4 - o.y) / d.y;
    if above > 0 && above < h.t { h = Hit { above, V { 0, -1, 0 }, 103, PLANKS }; }
    let end = ((if d.z > 0 { 9.6 } else { -3.0 }) - o.z) / d.z;
    if end < h.t { h = Hit { end, V { 0, 0, -sign(d.z) }, 104, PLANKS }; }
    // Frames run up each side and across the deckhead every few metres.
    let z = o.z + d.z * h.t;
    if h.id != 102 && h.id != 104 && z % RIBS < 0.16 { h.id = 110 + floor(z / RIBS) as i64; h.mat = FRAME; }
}

fn hit_box(o: V, d: V, lo: V, hi: V, id: i64, mat: i64, h: Hit&) {
    let a = (lo - o) / d;
    let b = (hi - o) / d;
    let near = max(max(min(a.x, b.x), min(a.y, b.y)), min(a.z, b.z));
    let far = min(min(max(a.x, b.x), max(a.y, b.y)), max(a.z, b.z));
    guard near < far && near > 0.001 && near < h.t else { return; }
    let n = if near == min(a.x, b.x) { V { -sign(d.x), 0, 0 } }
        else if near == min(a.y, b.y) { V { 0, -sign(d.y), 0 } } else { V { 0, 0, -sign(d.z) } };
    h = Hit { near, n, id, mat };
}

// An upright cylinder with a lid, for barrels, the mast and the lanterns.
fn hit_post(o: V, d: V, cx: f64, cz: f64, r: f64, y0: f64, y1: f64, id: i64, mat: i64, h: Hit&) {
    let ox = o.x - cx;
    let oz = o.z - cz;
    let a = d.x * d.x + d.z * d.z;
    let b = ox * d.x + oz * d.z;
    let disc = b * b - a * (ox * ox + oz * oz - r * r);
    guard disc > 0 else { return; }
    let t = (-b - sqrt(disc)) / a;
    let y = o.y + d.y * t;
    if t > 0.001 && t < h.t && y > y0 && y < y1 {
        h = Hit { t, V { (ox + d.x * t) / r, 0, (oz + d.z * t) / r }, id, mat };
        return;
    }
    let lid = (y1 - o.y) / d.y;
    let lx = ox + d.x * lid;
    let lz = oz + d.z * lid;
    if lid > 0.001 && lid < h.t && lx * lx + lz * lz < r * r { h = Hit { lid, V { 0, 1, 0 }, id, mat }; }
}

// Cargo: everything that casts a shadow.
fn props(o: V, d: V, h: Hit&) {
    hit_post(o, d, -1.5, 2.7, 0.36, 0, 0.95, 1, STAVES, h);
    hit_post(o, d, -1.55, 3.5, 0.36, 0, 0.95, 2, STAVES, h);
    hit_post(o, d, -0.9, 3.1, 0.3, 0, 0.8, 3, STAVES, h);
    hit_box(o, d, V { 0.95, 0, 4.2 }, V { 1.85, 0.8, 5.1 }, 4, WOOD, h);
    hit_box(o, d, V { 1.1, 0.8, 4.4 }, V { 1.7, 1.35, 4.95 }, 5, WOOD, h);
    hit_post(o, d, 1.4, 8.4, 0.36, 0, 0.95, 6, STAVES, h);
    hit_post(o, d, 0.2, 6.3, 0.32, 0, 2.4, 7, FRAME, h);
}

fn trace(o: V, d: V, h: Hit&) {
    hit_hull(o, d, h);
    for l, k in LANTERNS {
        hit_post(o, d, l.x, l.z, 0.09, l.y - 0.13, l.y + 0.13, 30 + k, LAMP, h);
        hit_post(o, d, l.x, l.z, 0.025, l.y, 2.4, 30 + k, FRAME, h);
    }
    props(o, d, h);
}

// Boards of `width` with a dark seam between them that fades out with distance.
fn boards(u: f64, width: f64, t: f64) -> f64 {
    let seam = u / width - floor(u / width) < 0.1;
    return if seam { 1 - 0.6 * min(1.0, 0.1 * width * FOCAL / t) } else { 1.0 };
}

fn albedo(p: V, h: Hit) -> f64 {
    if h.mat == PLANKS && h.n.y > 0.5 { return boards(p.x, 0.24, h.t); }
    if h.mat == PLANKS { return 0.8; }
    if h.mat == WOOD { return 0.9 * boards(if abs(h.n.y) > 0.5 { p.x } else { p.y }, 0.17, h.t); }
    if h.mat == STAVES {
        let band = p.y % 0.62;
        return if band > 0.12 && band < 0.2 { 0.3 } else { boards(atan2(h.n.z, h.n.x) * 0.36, 0.09, h.t) };
    }
    return 0.6;
}

// Lantern light with shadows, squeezed into a steep curve so much of the hold is ink or paper.
fn lit(o: V, d: V, h: Hit) -> f64 {
    if h.mat == LAMP { return 1.0; }
    let p = o + d * h.t;
    var light = 0.03;
    for lamp in LANTERNS {
        let to = lamp - p;
        let reach = sqrt(dot3(to, to));
        let l = to / reach;
        var shadow = Hit { t: reach - 0.1 };
        props(p, l, shadow);
        if shadow.id == 0 { light += 1.15 * max(0.0, dot3(h.n, l)) / (1 + 0.5 * reach * reach); }
    }
    let c = clamp((albedo(p, h) * light - 0.1) / 0.4, 0.0, 1.0);
    return c * c * (3 - 2 * c);
}

var tone: f64[16000] = [0.0; 16000];
var cut: f64[16000] = [0.0; 16000];
var ids: i64[16000] = [0; 16000];
var depth: f64[16000] = [0.0; 16000];
var pixels: u8[64000] = [0; 64000];

// Obra Dinn outlines every object. The line goes on the nearer side of the boundary, one pixel wide.
fn edge(i: i64, j: i64, ties: bool) -> bool {
    return ids[i] != ids[j] && (depth[i] < depth[j] || (ties && depth[i] == depth[j]));
}

export "stable-dither" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let stable = toggle("stable");
    let blue = toggle("blue");
    let yaw = if hover { (px / 160 - 0.5) * 1.1 } else { 0.4 * sin(time * 0.55) };
    let pitch = -0.06;
    for y in 100 {
        for x in 160 {
            let cy = (49.5 - y) * cos(pitch) + FOCAL * sin(pitch);
            let cz = FOCAL * cos(pitch) - (49.5 - y) * sin(pitch);
            let cx = x - 79.5;
            let d = unit(V { cx * cos(yaw) + cz * sin(yaw), cy, cz * cos(yaw) - cx * sin(yaw) });
            var h = Hit {};
            trace(EYE, d, h);
            let i = y * 160 + x;
            tone[i] = lit(EYE, d, h);
            cut[i] = threshold(x, y, d, stable, blue);
            ids[i] = h.id;
            depth[i] = h.t;
        }
    }
    for y in 100 {
        for x in 160 {
            let i = y * 160 + x;
            var ink = tone[i] <= cut[i];
            let line = (x < 159 && edge(i, i + 1, true)) || (x > 0 && edge(i, i - 1, false))
                || (y < 99 && edge(i, i + 160, true)) || (y > 0 && edge(i, i - 160, false));
            // A line contrasts with the surface under it: pale across shadow, dark across light.
            if line { ink = tone[i] > 0.5; }
            if ink { put_rgb(pixels[..], x, y, 51, 51, 25); } else { put_rgb(pixels[..], x, y, 229, 255, 255); }
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
