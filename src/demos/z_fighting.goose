namespace z_fighting_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];
// The depth buffer: one stored depth per pixel, smaller is nearer.
var depth: f64[16000] = [0.0;16000];

let FAR = 400.0;
let FOCAL = 96.0;
let PITCH = 0.2;
let HAZE = [236.0, 150.0, 122.0];

struct Camera { eye: f64[3], fwd: f64[3], up: f64[3], right: f64[3], near: f64, reversed: bool }
// A flat rectangle: one corner and its two edges. The road markings lie 4 mm above the
// asphalt and the posters 8 mm in front of the wall.
struct Quad { o: f64[3], u: f64[3], v: f64[3], kind: i64 }
let GROUND = 0; let PAINT = 1; let WALL = 2;
let POSTER = 3; let POLE = 4; let LAMP = 5;

fn dot(a: f64[3], b: f64[3]) -> f64 { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }
fn cross(a: f64[3], b: f64[3]) -> f64[3] {
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
}
fn mix3(a: f64[3], b: f64[3], t: f64) -> f64[3] { a + (b - a) * t }

// What a 16-bit depth buffer keeps for a point z metres in front of the camera.
// The usual buffer stores (1/near − 1/z) / (1/near − 1/far) in 65 535 even steps, so most of
// them are spent in the first few metres. Reversed-Z stores near / z in a 16-bit float, whose
// steps shrink with the value, so every distance gets the same share of precision.
// Either way the result is negated as needed so that smaller means nearer.
fn stored_depth(z: f64, near: f64, reversed: bool) -> f64 {
    if reversed { return -half_float(near / z); }
    return round(65535 * (1 / near - 1 / z) / (1 / near - 1 / FAR));
}

// Round to the nearest number a 16-bit float can hold: 11 significant bits.
fn half_float(v: f64) -> f64 {
    var scale = 2048.0;
    while v * scale < 1024 { scale *= 2; }
    return round(v * scale) / scale;
}

// Draw a rectangle the way a GPU does. On screen, 1/z of a flat surface changes evenly, so each
// pixel gets its depth by straight interpolation, and it is kept only if the depth test passes.
fn rasterise(cam: Camera, q: Quad) {
    let n = cross(q.u, q.v);
    let k = dot(n, q.o) - dot(n, cam.eye);
    let a0 = dot(n, cam.fwd) / k;
    let ax = dot(n, cam.right) / k;
    let ay = dot(n, cam.up) / k;
    let uu = dot(q.u, q.u);
    let vv = dot(q.v, q.v);
    let x0, x1, y0, y1 = bounds(cam, q);
    for y in y0..y1 {
        let b = (49.5 - y) / FOCAL;
        for x in x0..x1 {
            let a = (x - 79.5) / FOCAL;
            let inverse_z = a0 + ax * a + ay * b;
            if inverse_z * cam.near >= 1 || inverse_z * FAR <= 1 { continue; }  // near and far clipping
            let z = 1 / inverse_z;
            let p = cam.eye + (cam.fwd + cam.right * a + cam.up * b) * z;
            let s = dot(p - q.o, q.u) / uu;
            let t = dot(p - q.o, q.v) / vv;
            if s < 0 || s >= 1 || t < 0 || t >= 1 { continue; }
            let i = y * 160 + x;
            let d = stored_depth(z, cam.near, cam.reversed);
            if d >= depth[i] { continue; }
            let rgb, opaque = paint(q.kind, p);
            if !opaque { continue; }
            depth[i] = d;
            let c = mix3(rgb, HAZE, 1 - exp(-z / 150));
            put_rgb(pixels[..], x, y, c[0], c[1], c[2]);
        }
    }
}

// The screen rectangle a quad can cover; the whole screen if it reaches behind the camera.
fn bounds(cam: Camera, q: Quad) -> i64, i64, i64, i64 {
    var x0 = 160.0; var x1 = 0.0; var y0 = 100.0; var y1 = 0.0;
    for corner in [q.o, q.o + q.u, q.o + q.v, q.o + q.u + q.v] {
        let r = corner - cam.eye;
        let z = dot(r, cam.fwd);
        if z < 0.01 { return 0, 160, 0, 100; }
        let sx = 80 + FOCAL * dot(r, cam.right) / z;
        let sy = 50 - FOCAL * dot(r, cam.up) / z;
        x0 = min(x0, sx); x1 = max(x1, sx); y0 = min(y0, sy); y1 = max(y1, sy);
    }
    return clamp(floor(x0), 0.0, 160.0) as i64, clamp(ceil(x1), 0.0, 160.0) as i64,
           clamp(floor(y0), 0.0, 100.0) as i64, clamp(ceil(y1), 0.0, 100.0) as i64;
}

fn fract(x: f64) -> f64 { x - floor(x) }
fn hash(a: f64, b: f64) -> f64 { fract(sin(a * 12.9898 + b * 78.233) * 43758.5453) }

// Warm pools under the street lamps, which stand every 15 m on the left kerb.
fn lamplight(p: f64[3]) -> f64 {
    let dz = p[2] - 8 - 15 * round((p[2] - 8) / 15);
    let dx = p[0] + 4.2;
    return 0.7 + 0.6 * max(0.0, 1 - (dx * dx + dz * dz) / 30);
}

// Each surface's colour, and whether the pixel is opaque (the paint and poster layers have holes).
fn paint(kind: i64, p: f64[3]) -> f64[3], bool {
    let x = p[0];
    let z = p[2];
    let glow = lamplight(p);
    if kind == GROUND {
        if abs(x) < 3.5 {
            let grit = hash(floor(x * 3), floor(z * 3)) * 8;
            return [54.0 + grit, 56.0 + grit, 76.0 + grit] * glow, true;
        }
        if abs(x) < 5.5 {
            let joint = fract(z / 1.6) < 0.06 || abs(x) < 3.65;
            return (if joint { [92.0, 88.0, 108.0] } else { [126.0, 118.0, 134.0] }) * glow, true;
        }
        return [44.0, 74.0, 66.0 + 10 * hash(floor(x), floor(z))] * glow, true;
    }
    if kind == PAINT {
        let edge = abs(abs(x) - 3.2) < 0.1;
        let centre = abs(x) < 0.09 && fract(z / 6) < 0.45;
        let zebra = fract((z - 4.5) / 20) < 0.15 && abs(x) < 2.9 && fract(x / 1.1) < 0.5;
        if centre { return [250.0, 196.0, 70.0] * glow, true; }
        if x > -3.0 && x < -1.9 && !zebra { return [62.0, 168.0, 108.0] * glow, true; }
        return [236.0, 232.0, 220.0] * glow, edge || zebra;
    }
    if kind == WALL {
        let row = floor(p[1] / 0.3);
        let brick = floor(z / 0.6 + row * 0.5);
        let mortar = fract(p[1] / 0.3) < 0.18 || fract(z / 0.6 + row * 0.5) < 0.08;
        let tint = hash(brick, row) * 22;
        return if mortar { [86.0, 60.0, 76.0] } else { [150.0 + tint, 72.0 + tint / 3, 64.0] }, true;
    }
    if kind == POSTER {
        let s = fract(z / 3.3) * 3.3;
        let k = (floor(z / 3.3) as i64) % 3;
        let h = p[1] - 1.0;
        if s > 3 { return [0.0;3], false; }
        let rim = s < 0.12 || s > 2.88 || h < 0.12 || h > 2.08;
        if rim { return [240.0, 236.0, 222.0], true; }
        if k == 0 {
            let sun = hypot(s - 1.5, h - 1.25) < 0.6;
            let hill = h < 0.7 + 0.35 * sin(s * 2.4);
            return if hill { [36.0, 92.0, 110.0] } else if sun { [255.0, 208.0, 80.0] } else { [70.0, 196.0, 178.0] }, true;
        }
        if k == 1 { return if fract((s + h) / 0.8) < 0.45 { [255.0, 238.0, 230.0] } else { [222.0, 58.0, 132.0] }, true; }
        return if h < 1.7 - abs(s - 1.5) * 1.1 { [255.0, 132.0, 60.0] } else { [48.0, 54.0, 128.0] }, true;
    }
    if kind == POLE { return [40.0, 38.0, 58.0], true; }
    return [255.0, 236.0, 178.0], true;
}

// Dusk sky with a skyline at the end of the street, measured in pixels above the horizon.
fn sky(dir: f64[3]) -> f64[3] {
    let across = FOCAL * dir[0] / dir[2];
    let above = FOCAL * dir[1] / dir[2];
    let roof = 2 + 9 * hash(floor((across + 3) / 7), 3.0);
    if above < roof {
        let window = fract(across / 3) < 0.34 && fract(above / 3) < 0.34 && hash(floor(across / 3), floor(above / 3)) > 0.6;
        return if window { [255.0, 214.0, 140.0] } else { [92.0, 64.0, 104.0] };
    }
    return mix3([250.0, 166.0, 112.0], [44.0, 36.0, 92.0], clamp(above / 32, 0.0, 1.0));
}

export "z-fighting" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    // The camera hovers over the street, drifting and leaning sideways and bobbing a few centimetres.
    let drift = (px - 80) / 80;
    let roll = 0.035 + 0.04 * drift;
    let level_up = [0.0, cos(PITCH), sin(PITCH)];
    let cam = Camera { eye: [0.8 * drift, 3.2 + 0.04 * sin(time * 1.7), 0.0], fwd: [0.0, -sin(PITCH), cos(PITCH)],
                       up: level_up * cos(roll) + [sin(roll), 0.0, 0.0], right: [cos(roll), 0.0, 0.0] - level_up * sin(roll),
                       near: number_control("near", 0.1), reversed: toggle("reversed") };
    for y in 100 {
        for x in 160 {
            let c = sky(cam.fwd + cam.right * ((x - 79.5) / FOCAL) + cam.up * ((49.5 - y) / FOCAL));
            put_rgb(pixels[..], x, y, c[0], c[1], c[2]);
            depth[y * 160 + x] = 1e9;
        }
    }
    // Every surface goes through the same depth test, the paint and posters after what they cover.
    rasterise(cam, Quad { o: [-40.0, 0.0, 0.0], u: [45.0, 0.0, 0.0], v: [0.0, 0.0, 300.0], kind: GROUND });
    rasterise(cam, Quad { o: [5.0, 0.0, 0.0], u: [0.0, 0.0, 300.0], v: [0.0, 7.0, 0.0], kind: WALL });
    for k in 20 {
        let z = 8.0 + 15 * k;
        rasterise(cam, Quad { o: [-4.27, 0.0, z], u: [0.14, 0.0, 0.0], v: [0.0, 5.0, 0.0], kind: POLE });
        rasterise(cam, Quad { o: [-4.6, 5.0, z], u: [0.9, 0.0, 0.0], v: [0.0, 0.25, 0.0], kind: LAMP });
    }
    rasterise(cam, Quad { o: [-3.5, 0.004, 0.0], u: [7.0, 0.0, 0.0], v: [0.0, 0.0, 300.0], kind: PAINT });
    rasterise(cam, Quad { o: [4.992, 1.0, 0.0], u: [0.0, 0.0, 300.0], v: [0.0, 2.2, 0.0], kind: POSTER });
    pixel_buffer(pixels[..], 160, 100);
}
