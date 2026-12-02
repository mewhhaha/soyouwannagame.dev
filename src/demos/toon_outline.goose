namespace toon_outline_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];
// What the post-process reads back for every pixel: depth, surface direction and object.
// Depth is stored as 3 / distance, like a depth buffer: it is 1 at three units away, 0 at
// the sky, and it changes evenly across flat ground, so only real jumps stand out.
var depth: f64[16000] = [0.0;16000];
var normal: f64[48000] = [0.0;48000];
var object: i64[16000] = [0;16000];

let FAR = 14.0;
let SUN = [-0.32, 0.65, 0.69];  // unit vector toward the sun
let INK = [40.0, 24.0, 32.0];

struct Ray { ox: f64, oy: f64, oz: f64, dx: f64, dy: f64, dz: f64 }
struct Hit { t: f64 = 1e9, nx: f64 = 0, ny: f64 = 0, nz: f64 = 0, id: i64 = 0, part: i64 = 0, v: f64 = 0 }

// Remember a hit if it is the nearest one so far along the ray.
fn keep(best: Hit&, t: f64, nx: f64, ny: f64, nz: f64, id: i64, part: i64, v: f64) {
    if t > 0.001 && t < best.t { best = Hit { t: t, nx: nx, ny: ny, nz: nz, id: id, part: part, v: v }; }
}

fn sphere(r: Ray, cx: f64, cy: f64, cz: f64, radius: f64, id: i64, best: Hit&) {
    let ox = r.ox - cx;
    let oy = r.oy - cy;
    let oz = r.oz - cz;
    let b = ox * r.dx + oy * r.dy + oz * r.dz;
    let h = b * b - (ox * ox + oy * oy + oz * oz - radius * radius);
    if h < 0 { return; }
    let t = -b - sqrt(h);
    keep(best, t, (ox + t * r.dx) / radius, (oy + t * r.dy) / radius, (oz + t * r.dz) / radius, id, 0, r.oy + t * r.dy);
}

// An upright cylinder from height base to top, with a flat lid.
fn cylinder(r: Ray, cx: f64, cz: f64, radius: f64, base: f64, top: f64, id: i64, best: Hit&) {
    let ox = r.ox - cx;
    let oz = r.oz - cz;
    let a = r.dx * r.dx + r.dz * r.dz;
    let b = ox * r.dx + oz * r.dz;
    let h = b * b - a * (ox * ox + oz * oz - radius * radius);
    if h < 0 { return; }
    let t = (-b - sqrt(h)) / a;
    let y = r.oy + t * r.dy;
    if y > base && y < top { keep(best, t, (ox + t * r.dx) / radius, 0, (oz + t * r.dz) / radius, id, 0, y); }
    let lid = (top - r.oy) / r.dy;
    let lx = ox + lid * r.dx;
    let lz = oz + lid * r.dz;
    if lx * lx + lz * lz < radius * radius { keep(best, lid, 0, 1, 0, id, 1, sqrt(lx * lx + lz * lz) / radius); }
}

// A crate resting on the ground, turned about its upright axis by the angle whose cosine is c and sine is s.
fn crate(r: Ray, cx: f64, cz: f64, half: f64, c: f64, s: f64, id: i64, best: Hit&) {
    let ox = (r.ox - cx) * c + (r.oz - cz) * s;
    let oz = (r.oz - cz) * c - (r.ox - cx) * s;
    let oy = r.oy - half;
    let dx = r.dx * c + r.dz * s;
    let dz = r.dz * c - r.dx * s;
    let tx = (-copysign(half, dx) - ox) / dx;
    let ty = (-copysign(half, r.dy) - oy) / r.dy;
    let tz = (-copysign(half, dz) - oz) / dz;
    let t = max(tx, max(ty, tz));
    let far = min((copysign(half, dx) - ox) / dx, min((copysign(half, r.dy) - oy) / r.dy, (copysign(half, dz) - oz) / dz));
    if t > far { return; }
    let lx = if t == tx { -copysign(1.0, dx) } else { 0.0 };
    let lz = if t == tz { -copysign(1.0, dz) } else { 0.0 };
    // Plank seams run across each face, so v measures height on the sides and depth on the lid.
    let v = if t == ty { (oz + t * dz) / half } else { (oy + t * r.dy) / half };
    keep(best, t, lx * c - lz * s, if t == ty { 1.0 } else { 0.0 }, lx * s + lz * c, id, if t == ty { 1 } else { 0 }, v);
}

// A desert still life: a fuel barrel, a crate, a boulder and a saguaro.
fn trace(r: Ray, best: Hit&) {
    if r.dy < 0 { keep(best, -r.oy / r.dy, 0, 1, 0, 1, 0, 0); }
    // Skip the props when the ray misses a sphere of radius 2.7 around all of them.
    let b = r.ox * r.dx + (r.oy - 1) * r.dy + r.oz * r.dz;
    if b * b - (r.ox * r.ox + (r.oy - 1) * (r.oy - 1) + r.oz * r.oz - 2.7 * 2.7) < 0 { return; }
    cylinder(r, -1.0, 0.35, 0.38, 0.0, 1.0, 2, best);
    crate(r, 0.55, -0.15, 0.42, 0.85, 0.52, 3, best);
    sphere(r, 0.55, 0.05, 1.15, 0.48, 4, best);
    sphere(r, 0.98, 0.0, 1.38, 0.3, 4, best);
    // A saguaro: a trunk and one raised arm, each capped with a sphere.
    cylinder(r, -0.6, -1.5, 0.22, 0.0, 2.3, 5, best);
    sphere(r, -0.6, 2.3, -1.5, 0.22, 5, best);
    sphere(r, -0.28, 1.0, -1.5, 0.15, 5, best);
    cylinder(r, -0.28, -1.5, 0.15, 1.0, 1.6, 5, best);
    sphere(r, -0.28, 1.6, -1.5, 0.15, 5, best);
}

// Flat painted colours, with a few hand-drawn details on each prop.
fn paint(h: Hit, x: f64, z: f64) -> f64[3] {
    if h.id == 1 {
        let crack = abs(fract(x * 0.9 + 0.35 * sin(z * 1.7)) - 0.5) < 0.025 && sin(z * 5 + x) > 0.5;
        return if crack { [206.0, 150.0, 98.0] } else { [236.0, 190.0, 124.0] };
    }
    if h.id == 2 {
        if h.part == 1 { return if abs(h.v - 0.7) < 0.08 { [96.0, 92.0, 100.0] } else { [160.0, 154.0, 156.0] }; }
        if abs(h.v - 0.5) < 0.1 { return [248.0, 200.0, 70.0]; }
        return if abs(h.v - 0.25) < 0.035 || abs(h.v - 0.75) < 0.035 { [140.0, 36.0, 36.0] } else { [216.0, 62.0, 48.0] };
    }
    if h.id == 3 { return if abs(fract(h.v * 1.5 + 0.5) - 0.5) < 0.05 { [128.0, 80.0, 48.0] } else { [210.0, 152.0, 90.0] }; }
    if h.id == 4 { return if fract(h.v * 6) < 0.1 { [160.0, 88.0, 72.0] } else { [200.0, 118.0, 88.0] }; }
    let rib = fract(atan2(h.nz, h.nx) * 1.6);
    return if rib < 0.18 { [62.0, 128.0, 70.0] } else { [108.0, 178.0, 92.0] };
}

// The outline test between two neighbouring pixels: a jump in depth is a silhouette,
// and a sharp turn in surface direction on the same object is a crease.
fn edge(i: i64, j: i64, threshold: f64, creases: bool) -> bool {
    if abs(depth[i] - depth[j]) > threshold { return true; }
    let facing = normal[3 * i] * normal[3 * j] + normal[3 * i + 1] * normal[3 * j + 1] + normal[3 * i + 2] * normal[3 * j + 2];
    return creases && object[i] > 0 && object[i] == object[j] && facing < 0.75;
}

fn fract(x: f64) -> f64 { x - floor(x) }
fn mix3(a: f64[3], b: f64[3], t: f64) -> f64[3] {
    return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
}

// Pale desert sky with a row of distant mesas on the horizon.
fn sky(r: Ray) -> f64[3] {
    let k = clamp(r.dy * 2.5, 0.0, 1.0);
    let bearing = atan2(r.dx, r.dz);
    let mesa = 0.03 * clamp(3 * sin(bearing * 3 + 1) - 0.6, 0.0, 1.0) + 0.016 * clamp(3 * sin(bearing * 7), 0.0, 1.0);
    if r.dy < mesa { return [240.0, 204.0, 168.0]; }
    return [250 - 140 * k, 230 - 40 * k, 180 + 46 * k];
}

export "toon-outline" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let threshold = number_control("threshold", 0.03);
    let creases = toggle("creases");
    // Orbit the camera around the props, tilted 0.21 radians down.
    let turn = 0.5 + (px - 80) / 52 * 0.8;
    let ct = cos(turn);
    let st = sin(turn);
    let cp = cos(0.21);
    let sp = sin(0.21);
    let ex = st * 4.6;
    let ey = 1.6;
    let ez = ct * 4.6;
    for y in 100 {
        for x in 160 {
            let sx = (x + 0.5 - 80) / 120;
            let sy = (50 - y - 0.5) / 120;
            let dx = -st * cp + ct * sx - sp * st * sy;
            let dy = -sp + cp * sy;
            let dz = -ct * cp - st * sx - sp * ct * sy;
            let dl = sqrt(dx * dx + dy * dy + dz * dz);
            let ray = Ray { ox: ex, oy: ey, oz: ez, dx: dx / dl, dy: dy / dl, dz: dz / dl };
            var h = Hit {};
            trace(ray, h);
            let i = y * 160 + x;
            depth[i] = if h.id == 0 { 0.0 } else { 3 / h.t };
            normal[3 * i] = h.nx;
            normal[3 * i + 1] = h.ny;
            normal[3 * i + 2] = h.nz;
            object[i] = h.id;
            let haze = clamp((h.t - 6) / (FAR - 6), 0.0, 1.0);
            if haze == 1 {
                let c = sky(ray);
                put_rgb(pixels[..], x, y, c[0], c[1], c[2]);
                continue;
            }
            let hx = ex + ray.dx * h.t;
            let hy = ey + ray.dy * h.t;
            let hz = ez + ray.dz * h.t;
            var light = h.nx * SUN[0] + h.ny * SUN[1] + h.nz * SUN[2];
            if light > 0.15 {
                // A second ray toward the sun finds cast shadows.
                var blocker = Hit {};
                trace(Ray { ox: hx + h.nx * 0.01, oy: hy + h.ny * 0.01, oz: hz + h.nz * 0.01, dx: SUN[0], dy: SUN[1], dz: SUN[2] }, blocker);
                if blocker.t < 1e9 { light = 0; }
            }
            let albedo = mix3(paint(h, hx, hz), [242.0, 214.0, 170.0], haze);
            // Cel shading: three flat tones, with halftone dots in the shadow.
            let tone = if light > 0.8 { 1.1 } else if light > 0.15 { 0.94 } else { 0.0 };
            if tone > 0 {
                put_rgb(pixels[..], x, y, albedo[0] * tone, albedo[1] * tone, albedo[2] * tone);
            } else {
                let dot = y % 2 == 0 && x % 4 == (y % 4);
                let k = if dot { 0.42 } else { 0.62 };
                put_rgb(pixels[..], x, y, albedo[0] * k * 0.9, albedo[1] * k * 0.82, albedo[2] * k * 1.04);
            }
        }
    }
    // Ink every pixel that differs from a neighbour to its side, above or below.
    for y in 1..99 {
        for x in 1..159 {
            let i = y * 160 + x;
            if edge(i, i + 1, threshold, creases) || edge(i, i - 1, threshold, creases)
               || edge(i, i + 160, threshold, creases) || edge(i, i - 160, threshold, creases) {
                put_rgb(pixels[..], x, y, INK[0], INK[1], INK[2]);
            }
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
