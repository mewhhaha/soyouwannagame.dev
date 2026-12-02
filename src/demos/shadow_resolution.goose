namespace shadow_resolution_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];
// What the light saw: for each texel, how far its light travelled before hitting the fence or
// the trees. The lawn only receives shadows, so it is left out and cannot shadow itself.
var shadow_map: f64[16384] = [0.0;16384];
let SPAN = 5.2;  // the map covers 5.2 × 5.2 m of the garden

struct Ray { o: f64[3], d: f64[3] }
struct Hit { t: f64 = 1e9, n: f64[3] = [0.0;3], id: i64 = 0 }
// A sun direction, with two axes across the shadow map. Depth is measured from a plane 8 m out.
struct Light { l: f64[3], u: f64[3], v: f64[3] }
let LAWN = 1;
let FENCE = 2;
let BARK = 3;
let LEAVES = 4;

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

fn trunk(r: Ray, cx: f64, cz: f64, radius: f64, top: f64, best: Hit&) {
    let ox = r.o[0] - cx;
    let oz = r.o[2] - cz;
    let a = r.d[0] * r.d[0] + r.d[2] * r.d[2];
    let b = ox * r.d[0] + oz * r.d[2];
    let h = b * b - a * (ox * ox + oz * oz - radius * radius);
    if h < 0 { return; }
    let t = (-b - sqrt(h)) / a;
    let y = r.o[1] + t * r.d[1];
    if y > 0 && y < top { keep(best, t, [(ox + t * r.d[0]) / radius, 0.0, (oz + t * r.d[2]) / radius], BARK); }
}

// A picket fence is one flat cut-out: where the ray crosses its plane, it hits a picket with a
// pointed top, or one of the two rails, or passes through a gap.
fn fence(r: Ray, best: Hit&) {
    let t = (-0.4 - r.o[2]) / r.d[2];
    let x = r.o[0] + t * r.d[0];
    let y = r.o[1] + t * r.d[1];
    if abs(x) > 2.6 || y < 0 { return; }
    let c = fract((x + 2.6) / 0.24) * 0.24;
    let picket = c < 0.09 && y < 0.74 + 0.07 * (1 - abs(c - 0.045) / 0.045);
    let rail = abs(y - 0.22) < 0.04 || abs(y - 0.56) < 0.04;
    if picket || rail { keep(best, t, [0.0, 0.0, -copysign(1.0, r.d[2])], FENCE); }
}

// The fence, a tree behind it and a bush. The camera also sees the lawn.
fn trace(r: Ray, lawn: bool) -> Hit {
    var best = Hit {};
    if lawn && r.d[1] < 0 { keep(best, -r.o[1] / r.d[1], [0.0, 1.0, 0.0], LAWN); }
    fence(r, best);
    trunk(r, -1.3, -1.5, 0.09, 1.2, best);
    sphere(r, [-1.3, 1.45, -1.5], 0.55, LEAVES, best);
    sphere(r, [-1.68, 1.18, -1.38], 0.36, LEAVES, best);
    sphere(r, [-0.95, 1.2, -1.32], 0.34, LEAVES, best);
    sphere(r, [1.6, 0.22, -1.0], 0.32, LEAVES, best);
    return best;
}

// Render the depth picture from the light: one ray per texel centre.
fn render_shadow_map(sun: Light, size: i64) {
    for j in size {
        for i in size {
            let u = ((i + 0.5) / size - 0.5) * SPAN;
            let v = ((j + 0.5) / size - 0.5) * SPAN;
            shadow_map[j * size + i] = trace(Ray { o: sun.u * u + sun.v * v + sun.l * 8, d: sun.l * -1.0 }, false).t;
        }
    }
}

// 1 if the texel's caster is not in front of the point, 0 if it is. Outside the map is lit.
fn texel_lit(i: f64, j: f64, size: i64, depth: f64) -> f64 {
    if i < 0 || j < 0 || i >= size || j >= size { return 1.0; }
    return if depth > shadow_map[(j as i64) * size + (i as i64)] { 0.0 } else { 1.0 };
}

// How much sun reaches a point. Unfiltered, the single texel it lands in decides, so the edge of
// a shadow is built from whole texels. Percentage-closer filtering repeats the test at nine spots
// a texel apart, each blending the four texels around it, and averages the answers into a soft
// edge. Added up, that weighs the tests of a 4 × 4 patch of texels.
fn sunlight(p: f64[3], bias: f64, sun: Light, size: i64, pcf: bool) -> f64 {
    let u = (dot(p, sun.u) / SPAN + 0.5) * size;
    let v = (dot(p, sun.v) / SPAN + 0.5) * size;
    let depth = 8 - dot(p, sun.l) - bias;
    if !pcf { return texel_lit(floor(u), floor(v), size, depth); }
    let i = floor(u - 1.5);
    let j = floor(v - 1.5);
    let fu = u - 1.5 - i;
    let fv = v - 1.5 - j;
    let across = [1 - fu, 1.0, 1.0, fu];
    let down = [1 - fv, 1.0, 1.0, fv];
    var total = 0.0;
    for b in 4 {
        for a in 4 { total += across[a] * down[b] * texel_lit(i + a, j + b, size, depth); }
    }
    return total / 9;
}

fn albedo(h: Hit, p: f64[3]) -> f64[3] {
    if h.id == LAWN {
        let stripe = fract(p[2] * 0.8) < 0.5;
        let blade = fract(sin(floor(p[0] * 40) * 12.9 + floor(p[2] * 20) * 78.2) * 437.5) * 14;
        return if stripe { [118.0 + blade, 176.0 + blade, 84.0] } else { [104.0 + blade, 162.0 + blade, 78.0] };
    }
    if h.id == FENCE { return if abs(p[1] - 0.22) < 0.04 || abs(p[1] - 0.56) < 0.04 { [222.0, 216.0, 206.0] } else { [248.0, 244.0, 232.0] }; }
    if h.id == BARK { return [120.0, 82.0, 60.0]; }
    let leaf = fract(sin(floor(h.n[0] * 9) * 7.1 + floor(h.n[1] * 9) * 3.7 + floor(h.n[2] * 9) * 5.3) * 917.0) < 0.3;
    return if leaf { [70.0, 140.0, 62.0] } else { [92.0, 168.0, 74.0] };
}

fn sky(d: f64[3]) -> f64[3] {
    let k = clamp(d[1] * 3.5, 0.0, 1.0);
    let hills = d[1] < 0.03 + 0.025 * sin(d[0] * 9 + 1) + 0.012 * sin(d[0] * 23);
    if hills { return [126.0, 150.0, 128.0]; }
    return [255 - 120 * k, 214 - 30 * k, 160 + 72 * k];
}

export "shadow-resolution" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let size = clamp(number_control("resolution", 24), 8.0, 128.0) as i64;
    let pcf = toggle("pcf");
    // A low sun behind the fence swings from left to right, 29° above the horizon.
    let turn = -0.45 + (px - 80) / 80 * 0.35;
    let l = [cos(0.5) * sin(turn), sin(0.5), -cos(0.5) * cos(turn)];
    let across = unit(cross([0.0, 1.0, 0.0], l));
    let sun = Light { l: l, u: across, v: cross(l, across) };
    render_shadow_map(sun, size);
    let texel = SPAN / size;
    let eye = [0.0, 1.8, 3.9];
    let fwd = unit([0.1, 0.4, -0.3] - eye);
    let right = unit(cross(fwd, [0.0, 1.0, 0.0]));
    let up = cross(right, fwd);
    for y in 100 {
        for x in 160 {
            let ray = Ray { o: eye, d: unit(fwd + right * ((x - 79.5) / 118) + up * ((49.5 - y) / 118)) };
            let h = trace(ray, true);
            var c = sky(ray.d);
            if h.id != 0 {
                let p = ray.o + ray.d * h.t;
                let facing = dot(h.n, sun.l);
                // Fence and leaves shadow themselves, so they need a bias that grows as they turn
                // away from the sun (and further when filtering looks at neighbours).
                let slope = sqrt(max(0.0, 1 - facing * facing)) / max(facing, 0.25);
                let bias = if h.id == LAWN { 0.01 } else { texel * (0.5 + slope * (if pcf { 2.2 } else { 1.0 })) };
                let lit = if facing > 0 { sunlight(p, bias, sun, size, pcf) } else { 0.0 };
                let a = albedo(h, p);
                let warm = a * (if facing > 0.5 { [1.12, 1.0, 0.82] } else { [1.02, 0.92, 0.8] });
                let shade = a * [0.5, 0.56, 0.78];
                c = shade + (warm - shade) * lit;
            }
            put_rgb(pixels[..], x, y, c[0], c[1], c[2]);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
