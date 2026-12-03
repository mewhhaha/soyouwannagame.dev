namespace colour_grading_lesson;
import stage;
import std;
import math;

var scene: u8[64000] = [0;64000];
var pixels: u8[64000] = [0;64000];

var manual = false;
var last_grade = 1.0;
var last_strength = 1.0;

let PERIOD = 4.0;   // seconds per grade while nobody touches the controls

// One row per grade. How the grade bends the colours:
//   0-2  shadow tint: what the dark parts are multiplied by (red, green, blue)
//   3-5  highlight tint: what the bright parts are multiplied by
//   6    saturation (1 keeps, 0 is black and white)
//   7    contrast (1 keeps)
//   8    gamma (above 1 darkens the middle, below 1 lifts it)
//   9    lift: the colour that pure black is raised to, as a fraction
let GRADES = [
    // neutral
    [1.0, 1.0, 1.0,   1.0, 1.0, 1.0,   1.0, 1.0, 1.0,   0.0],
    // teal and orange
    [0.55, 0.95, 1.15,  1.22, 1.0, 0.62,  1.12, 1.18, 1.0,  0.0],
    // cold horror
    [0.70, 0.95, 1.05,  0.82, 0.95, 1.02,  0.35, 1.3, 1.35,  0.0],
    // warm nostalgia
    [1.05, 0.92, 0.85,  1.12, 1.0, 0.76,  0.8, 0.8, 0.9,  0.09],
    // bleach bypass
    [0.95, 0.98, 1.0,   1.0, 1.0, 1.0,   0.28, 1.75, 1.15,  0.0],
];

fn luma(r: f64, g: f64, b: f64) -> f64 { 0.2126 * r + 0.7152 * g + 0.0722 * b }

fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}

// The whole grade: one function from a colour to a colour. A LUT stores its answers in a table.
fn grade(c: f64[3], g: i64) -> f64[3] {
    let p = GRADES[g];
    let l = luma(c[0], c[1], c[2]);
    var out = [0.0, 0.0, 0.0];
    let w = smoothstep(0.15, 0.85, l);
    for i in 3 {
        var v = mix_value(l, c[i], p[6]);
        v = clamp((v - 0.5) * p[7] + 0.5, 0.0, 1.0);
        v = pow(v, p[8]);
        v = v * mix_value(p[i], p[3 + i], w);
        out[i] = clamp(p[9] + v * (1 - p[9]), 0.0, 1.0);
    }
    return out;
}

fn graded(c: f64[3], g: i64, strength: f64) -> f64[3] {
    let o = grade(c, g);
    return [mix_value(c[0], o[0], strength), mix_value(c[1], o[1], strength), mix_value(c[2], o[2], strength)];
}

// The scene is drawn once, in its own colours. Nothing here knows about the grade.
fn paint_scene(time: f64) {
    buffer_start(160, 100, 1);
    artwork("valley");
    save();
    translate(0, 8);
    rect(100, 52, 36, 25, "#a8714a");
    rect(100, 52, 36, 2, "#c98e60");
    quad(95, 52, 141, 52, 133, 38, 103, 38, "#a8403a");
    quad(95, 52, 141, 52, 139, 50, 97, 50, "#7c2e2c");
    rect(127, 31, 5, 9, "#8a7468");
    rect(105, 56, 9, 8, "#2b2118");
    rect(106, 57, 7, 6, "#bfe0f5");
    rect(123, 56, 9, 8, "#2b2118");
    rect(124, 57, 7, 6, "#bfe0f5");
    rect(113, 64, 10, 13, "#2b2118");
    rect(114, 65, 8, 12, "#7a4e32");
    restore();
    draw_prop("lantern", 17, 61, 9, 18);
    actor(78, 88, walk(time * 0.6), 2, "base", "runner");
    buffer_end();
    read_buffer(scene[..]);
}

export "colour-grading" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let pick = clamp(number_control("grade", 1), 0.0, 4.0) as i64;
    let strength = number_control("strength", 1);
    if (pick as f64 != last_grade || strength != last_strength) && time > 0.2 { manual = true; }
    last_grade = pick as f64;
    last_strength = strength;
    // Untouched, the demo steps through the grades, wiping each one in over the one before it.
    let step = floor(time / PERIOD) as i64;
    let g = if manual { pick } else { step % 5 };
    let before = if manual || hover { 0 } else { (step + 4) % 5 };
    let amount = if manual { strength } else { 1.0 };
    let wipe = if hover { clamp(px, 0.0, 160.0) } else if manual { 160.0 } else { 175.0 * smoothstep(0.0, 1.6, time - step * PERIOD) };
    paint_scene(time);
    for y in 100 {
        for x in 160 {
            let i = (y * 160 + x) * 4;
            let c = [scene[i] / 255.0, scene[i + 1] / 255.0, scene[i + 2] / 255.0];
            var out = if x < wipe { graded(c, g, amount) } else { graded(c, before, if hover { 1.0 } else { amount }) };
            // The wipe line.
            if abs(x - wipe) < 0.6 && wipe < 160 { out = [1.0, 1.0, 1.0]; }
            // The lookup itself, along the bottom: a grey ramp as it goes in, and as it comes out.
            if y >= 89 {
                var q = [0.05, 0.05, 0.07];
                if x >= 6 && x < 154 && y >= 91 && y < 99 {
                    let t = (x - 6) / 147.0;
                    let ramp = [t, t, t];
                    q = if y < 94 { ramp } else { graded(ramp, g, amount) };
                    if y == 94 { q = [0.05, 0.05, 0.07]; }
                }
                out = q;
            }
            put_rgb(pixels[..], x, y, out[0] * 255, out[1] * 255, out[2] * 255);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
