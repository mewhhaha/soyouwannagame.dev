namespace ambient_occlusion_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

let GROUND = 1;
let WALL = 2;
let CRATE = 3;
let CRATE2 = 4;
let BALL = 5;
let PILLAR = 6;
let CRATE3 = 7;
let WALL_Z = 2.5;

// The ball rolls to and fro between the stack and the pillar.
var ball_x = 0.4;

fn dot(a: f64[3], b: f64[3]) -> f64 { a[0] * b[0] + a[1] * b[1] + a[2] * b[2] }
fn cross(a: f64[3], b: f64[3]) -> f64[3] {
    return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
}
fn unit(a: f64[3]) -> f64[3] { a / sqrt(dot(a, a)) }
fn fract(x: f64) -> f64 { x - floor(x) }

// A box with half-sizes h, centred at (cx, cy, cz) and turned about the vertical by angle a.
fn sd_box(p: f64[3], cx: f64, cy: f64, cz: f64, h: f64, a: f64) -> f64 {
    let c = cos(a);
    let s = sin(a);
    let x = abs((p[0] - cx) * c + (p[2] - cz) * s) - h;
    let y = abs(p[1] - cy) - h;
    let z = abs((p[2] - cz) * c - (p[0] - cx) * s) - h;
    return hypot(hypot(max(x, 0.0), max(y, 0.0)), max(z, 0.0)) + min(max(x, max(y, z)), 0.0) - 0.02;
}
fn sd_ball(p: f64[3], cx: f64, cy: f64, cz: f64, r: f64) -> f64 {
    return hypot(hypot(p[0] - cx, p[1] - cy), p[2] - cz) - r;
}
fn sd_pillar(p: f64[3], cx: f64, cz: f64, r: f64, hh: f64) -> f64 {
    let dx = hypot(p[0] - cx, p[2] - cz) - r;
    let dy = abs(p[1] - hh) - hh;
    return min(max(dx, dy), 0.0) + hypot(max(dx, 0.0), max(dy, 0.0)) - 0.02;
}

// Everything that stands on the floor.
fn objects(p: f64[3]) -> f64 {
    var d = sd_box(p, -1.5, 0.5, 0.4, 0.5, 0.3);
    d = min(d, sd_box(p, -1.45, 1.3, 0.45, 0.3, -0.25));
    d = min(d, sd_ball(p, ball_x, 0.55, -0.1, 0.55));
    d = min(d, sd_pillar(p, 2.5, 1.55, 0.38, 0.95));
    d = min(d, sd_box(p, -3.1, 0.4, 1.8, 0.4, 0.1));
    return d;
}
fn scene(p: f64[3]) -> f64 { min(objects(p), min(p[1], WALL_Z - p[2])) }

fn material(p: f64[3]) -> i64 {
    var best = p[1];
    var id = GROUND;
    let w = WALL_Z - p[2];
    if w < best { best = w; id = WALL; }
    let a = sd_box(p, -1.5, 0.5, 0.4, 0.5, 0.3);
    if a < best { best = a; id = CRATE; }
    let b = sd_box(p, -1.45, 1.3, 0.45, 0.3, -0.25);
    if b < best { best = b; id = CRATE2; }
    let c = sd_ball(p, ball_x, 0.55, -0.1, 0.55);
    if c < best { best = c; id = BALL; }
    let d = sd_pillar(p, 2.5, 1.55, 0.38, 0.95);
    if d < best { best = d; id = PILLAR; }
    let e = sd_box(p, -3.1, 0.4, 1.8, 0.4, 0.1);
    if e < best { best = e; id = CRATE3; }
    return id;
}

fn normal(p: f64[3]) -> f64[3] {
    let e = 0.004;
    let d = scene(p);
    return unit([scene([p[0] + e, p[1], p[2]]) - d, scene([p[0], p[1] + e, p[2]]) - d,
                 scene([p[0], p[1], p[2] + e]) - d]);
}

// How much of the sky is hidden around p: look out along the normal and ask how close the
// nearest surface is. Open space returns 0, a crease returns close to 1.
fn occlusion(p: f64[3], n: f64[3], radius: f64) -> f64 {
    var sum = 0.0;
    var weight = 1.0;
    var total = 0.0;
    for i in 5 {
        let h = 0.02 + radius * (i + 1) / 5;
        let q = [p[0] + n[0] * h, p[1] + n[1] * h, p[2] + n[2] * h];
        sum = sum + weight * clamp((h - scene(q)) / h, 0.0, 1.0);
        total = total + weight;
        weight = weight * 0.8;
    }
    return sum / total;
}

fn albedo(id: i64, p: f64[3]) -> f64[3] {
    if id == GROUND {
        let line = fract(p[0] * 0.5) < 0.04 || fract(p[2] * 0.5) < 0.04;
        let alt = (floor(p[0] * 0.5) + floor(p[2] * 0.5)) % 2 == 0;
        return if line { [196.0, 176.0, 140.0] } else if alt { [234.0, 218.0, 180.0] } else { [226.0, 208.0, 168.0] };
    }
    if id == WALL {
        let row = fract(p[1] * 1.6);
        let col = fract(p[0] * 1.2 + floor(p[1] * 1.6) * 0.5);
        return if row < 0.07 || col < 0.04 { [128.0, 140.0, 190.0] } else { [160.0, 172.0, 218.0] };
    }
    if id == CRATE || id == CRATE2 || id == CRATE3 {
        let plank = fract(p[1] * 4.0 + p[0] * 0.0) < 0.1 || fract((p[0] + p[2]) * 1.3) < 0.04;
        return if plank { [176.0, 108.0, 60.0] } else { [222.0, 156.0, 88.0] };
    }
    if id == BALL { return if fract(p[1] * 2.2 + p[0] * 0.3) < 0.5 { [236.0, 82.0, 88.0] } else { [250.0, 226.0, 120.0] }; }
    return [96.0, 190.0, 168.0];
}

export "ambient-occlusion" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let ao_on = toggle("ao");
    let contact_on = toggle("contact");
    let only = toggle("only");
    let radius = number_control("radius", 0.6);
    let strength = number_control("strength", 1);
    ball_x = 0.35 + 0.75 * sin(time * 0.7);
    // The divider follows the pointer; left of it is the flat render, right of it the lesson's fix.
    let split = if hover { px } else { 80 + 50 * sin(time * 0.45 + 0.6) };

    let eye = [0.0, 3.0, -4.6];
    let fwd = unit([0.0, 0.0, 0.5] - eye);
    let right = unit(cross([0.0, 1.0, 0.0], fwd));
    let up = cross(fwd, right);
    let sun = unit([-0.55, 0.8, -0.4]);
    for y in 100 {
        for x in 160 {
            let rd = unit(fwd + right * ((x - 79.5) / 92) + up * ((49.5 - y) / 92));
            var t = 0.0;
            var hit = false;
            for i in 60 {
                if !hit {
                    let p = [eye[0] + rd[0] * t, eye[1] + rd[1] * t, eye[2] + rd[2] * t];
                    let d = scene(p);
                    if d < 0.003 { hit = true; } else { t = t + d; }
                    if t > 24 { hit = true; }
                }
            }
            var r = 190.0;
            var g = 200.0;
            var b = 235.0;
            if t < 24 {
                let p = [eye[0] + rd[0] * t, eye[1] + rd[1] * t, eye[2] + rd[2] * t];
                let n = normal(p);
                let id = material(p);
                let alb = albedo(id, p);
                // Flat ambient from the whole sky, plus one soft sun. Nothing here knows about contact.
                let sky = 0.62 + 0.18 * n[1];
                let diffuse = 0.42 * max(0.0, dot(n, sun));
                var occ = 1.0;
                var blob = 1.0;
                let fixed = x >= split;
                if fixed {
                    if ao_on { occ = 1 - clamp(strength * occlusion(p, n, radius) * 0.95, 0.0, 1.0); }
                    if contact_on && id == GROUND {
                        let d = objects([p[0], 0.28, p[2]]);
                        blob = 1 - clamp(strength, 0.0, 1.0) * 0.5 * exp(-max(d, 0.0) * 7);
                    }
                }
                let light = (sky * occ + diffuse * (0.35 + 0.65 * occ)) * blob;
                r = alb[0] * light * 1.02;
                g = alb[1] * light;
                b = alb[2] * light * 0.98;
                if only && fixed {
                    let v = 245 * occ * blob;
                    r = v; g = v; b = v;
                }
            }
            // The divider: a thin white line with a darker edge.
            let dx = x - split;
            if abs(dx) < 0.6 { r = 255.0; g = 255.0; b = 255.0; }
            else if abs(dx) < 1.6 { r = r * 0.6; g = g * 0.6; b = b * 0.6; }
            put_rgb(pixels[..], x, y, r, g, b);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
