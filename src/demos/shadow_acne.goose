namespace shadow_acne_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];
// What the light saw: for each texel, how far its light travelled before hitting something.
let MAP = 64;
let SPAN = 2.5;  // the map covers 2.5 × 2.5 m around the plaza
var shadow_map: f64[4096] = [0.0;4096];

struct Ray { o: f64[3], d: f64[3] }
struct Hit { t: f64 = 1e9, n: f64[3] = [0.0;3], id: i64 = 0 }
// A sun direction, with two axes across the shadow map. Depth is measured from a plane 5 m out.
struct Light { l: f64[3], u: f64[3], v: f64[3] }
let PLAZA = 1;
let EDGE = 2;
let WATER = 3;
let CRATE = 4;
let BALL = 5;
let TUNIC = 6;
let SKIN = 7;
let BOOTS = 8;

fn dot(a: f64[3], b: f64[3]) -> f64 { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }
fn cross(a: f64[3], b: f64[3]) -> f64[3] {
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
}
fn unit(a: f64[3]) -> f64[3] { a / sqrt(dot(a, a)) }
fn fract(x: f64) -> f64 { x - floor(x) }
fn keep(best: Hit&, t: f64, n: f64[3], id: i64) { if t > 0.0001 && t < best.t { best = Hit { t: t, n: n, id: id }; } }

fn sphere(r: Ray, c: f64[3], radius: f64, id: i64, best: Hit&) {
    let o = r.o - c;
    let b = dot(o, r.d);
    let h = b * b - dot(o, o) + radius * radius;
    if h < 0 { return; }
    let t = -b - sqrt(h);
    keep(best, t, (o + r.d * t) / radius, id);
}

// An upright cylinder from height base to top, with a flat lid.
fn cylinder(r: Ray, cx: f64, cz: f64, radius: f64, base: f64, top: f64, id: i64, lid_id: i64, best: Hit&) {
    let ox = r.o[0] - cx;
    let oz = r.o[2] - cz;
    let a = r.d[0] * r.d[0] + r.d[2] * r.d[2];
    let b = ox * r.d[0] + oz * r.d[2];
    let h = b * b - a * (ox * ox + oz * oz - radius * radius);
    if h < 0 { return; }
    let t = (-b - sqrt(h)) / a;
    let y = r.o[1] + t * r.d[1];
    if y > base && y < top { keep(best, t, [(ox + t * r.d[0]) / radius, 0.0, (oz + t * r.d[2]) / radius], id); }
    let lid = (top - r.o[1]) / r.d[1];
    let lx = ox + lid * r.d[0];
    let lz = oz + lid * r.d[2];
    if lx * lx + lz * lz < radius * radius { keep(best, lid, [0.0, 1.0, 0.0], lid_id); }
}

// A crate standing on the ground, turned by an angle whose cosine is c and sine is s.
fn crate(r: Ray, cx: f64, cz: f64, half: f64, c: f64, s: f64, best: Hit&) {
    let o = [(r.o[0] - cx) * c + (r.o[2] - cz) * s, r.o[1] - half, (r.o[2] - cz) * c - (r.o[0] - cx) * s];
    let d = [r.d[0] * c + r.d[2] * s, r.d[1], r.d[2] * c - r.d[0] * s];
    var near = -1e9;
    var far = 1e9;
    var axis = 0;
    for k in 3 {
        let t0 = (-copysign(half, d[k]) - o[k]) / d[k];
        let t1 = (copysign(half, d[k]) - o[k]) / d[k];
        if t0 > near { near = t0; axis = k; }
        far = min(far, t1);
    }
    if near > far { return; }
    var n = [0.0;3];
    n[axis] = -copysign(1.0, d[axis]);
    keep(best, near, [n[0] * c - n[2] * s, n[1], n[0] * s + n[2] * c], CRATE);
}

// A stone plaza on the water, with a crate, a ball and a small explorer on thin legs.
fn trace(r: Ray) -> Hit {
    var best = Hit {};
    if r.d[1] < 0 { keep(best, (-0.2 - r.o[1]) / r.d[1], [0.0, 1.0, 0.0], WATER); }
    cylinder(r, 0, 0, 1.1, -0.2, 0, EDGE, PLAZA, best);
    crate(r, -0.38, -0.25, 0.14, cos(0.5), sin(0.5), best);
    sphere(r, [-0.2, 0.09, 0.5], 0.09, BALL, best);
    cylinder(r, 0.215, 0.25, 0.025, 0, 0.2, BOOTS, BOOTS, best);
    cylinder(r, 0.295, 0.25, 0.025, 0, 0.2, BOOTS, BOOTS, best);
    sphere(r, [0.255, 0.3, 0.25], 0.11, TUNIC, best);
    sphere(r, [0.255, 0.48, 0.25], 0.075, SKIN, best);
    return best;
}

// Render the depth picture from the light: one ray per texel centre.
fn render_shadow_map(sun: Light) {
    for j in MAP {
        for i in MAP {
            let u = ((i + 0.5) / MAP - 0.5) * SPAN;
            let v = ((j + 0.5) / MAP - 0.5) * SPAN;
            shadow_map[j * MAP + i] = trace(Ray { o: sun.u * u + sun.v * v + sun.l * 5, d: sun.l * -1.0 }).t;
        }
    }
}

// The shadow test. The light kept one depth per texel, measured at the texel's centre, but a
// slanted surface spreads across the texel at many depths, and the half that sits behind the
// centre shadows itself. A small bias forgives that; too much, and the shadows of thin things
// near the ground come loose from them.
fn in_shadow(p: f64[3], sun: Light, bias: f64) -> bool {
    let i = floor((dot(p, sun.u) / SPAN + 0.5) * MAP) as i64;
    let j = floor((dot(p, sun.v) / SPAN + 0.5) * MAP) as i64;
    if i < 0 || j < 0 || i >= MAP || j >= MAP { return false; }
    return 5 - dot(p, sun.l) - bias > shadow_map[j * MAP + i];
}

fn albedo(h: Hit, p: f64[3]) -> f64[3] {
    if h.id == PLAZA {
        let grout = fract(p[0] * 4.4) < 0.07 || fract(p[2] * 4.4) < 0.07;
        let tint = 12 * fract(sin(floor(p[0] * 4.4) * 12.9 + floor(p[2] * 4.4) * 78.2) * 437.5);
        return if grout { [186.0, 146.0, 112.0] } else { [232.0 + tint, 196.0 + tint, 146.0 + tint] };
    }
    if h.id == EDGE { return [176.0, 134.0, 104.0]; }
    if h.id == CRATE {
        let plank = if abs(h.n[1]) > 0.5 { fract((p[0] - p[2]) * 8.6) < 0.12 } else { fract(p[1] * 10.7) < 0.12 };
        return if plank { [140.0, 86.0, 50.0] } else { [206.0, 142.0, 80.0] };
    }
    if h.id == BALL { return if abs(h.n[1]) < 0.2 { [252.0, 220.0, 96.0] } else { [222.0, 72.0, 74.0] }; }
    if h.id == TUNIC { return if h.n[1] < -0.55 { [92.0, 64.0, 44.0] } else { [84.0, 180.0, 96.0] }; }
    if h.id == SKIN {
        let eye = h.n[2] > 0.75 && abs(abs(h.n[0]) - 0.32) < 0.12 && abs(h.n[1] - 0.05) < 0.14;
        return if h.n[1] > 0.45 { [150.0, 86.0, 52.0] } else if eye { [40.0, 30.0, 40.0] } else { [246.0, 196.0, 160.0] };
    }
    return [110.0, 78.0, 56.0];
}

fn sky(d: f64[3], sun: Light) -> f64[3] {
    let k = clamp(d[1] * 3, 0.0, 1.0);
    let glow = max(0.0, dot(d, sun.l));
    return [255 - 130 * k + 40 * glow, 196 - 40 * k + 30 * glow, 150 + 70 * k];
}

// The sea mirrors more of the sky towards the horizon.
fn water(ray: Ray, sun: Light) -> f64[3] {
    let mirror = sky([ray.d[0], -ray.d[1], ray.d[2]], sun);
    return [34.0, 84.0, 140.0] + mirror * (0.2 + 0.25 * clamp(1 + ray.d[1] * 4, 0.0, 1.0));
}

export "shadow-acne" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let bias = number_control("bias", 0);
    // The sun swings around the right side of the plaza, 32° above the horizon.
    let turn = 1.6 + (px - 80) / 80 * 0.5;
    let l = [cos(0.56) * sin(turn), sin(0.56), -cos(0.56) * cos(turn)];
    let across = unit(cross([0.0, 1.0, 0.0], l));
    let sun = Light { l: l, u: across, v: cross(l, across) };
    render_shadow_map(sun);
    let eye = [0.07, 0.63, 1.37];
    let fwd = unit([0.0, 0.21, 0.0] - eye);
    let right = unit(cross(fwd, [0.0, 1.0, 0.0]));
    let up = cross(right, fwd);
    for y in 100 {
        for x in 160 {
            let ray = Ray { o: eye, d: unit(fwd + right * ((x - 79.5) / 118) + up * ((49.5 - y) / 118)) };
            let h = trace(ray);
            var c = sky(ray.d, sun);
            if h.id != 0 {
                let p = ray.o + ray.d * h.t;
                let facing = dot(h.n, sun.l);
                let lit = facing > 0.1 && (h.id == WATER || !in_shadow(p, sun, bias));
                let a = if h.id == WATER { water(ray, sun) } else { albedo(h, p) };
                c = if lit { a * (if facing > 0.55 { [1.08, 1.0, 0.86] } else { [0.96, 0.88, 0.78] }) }
                    else { a * [0.5, 0.52, 0.7] };
            }
            put_rgb(pixels[..], x, y, c[0], c[1], c[2]);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
