namespace day_night_tint_lesson;
import stage;
import std;
import math;

var scene: u8[64000] = [0;64000];
var pixels: u8[64000] = [0;64000];

var manual = false;
var last_slider = 12.0;

let DAY = 30.0;   // seconds for one full day while nobody touches the slider

// The colour ramp. Each row of the scene is multiplied by one of these as the clock moves along.
let HOURS = [0.0, 5.0, 6.5, 8.0, 10.0, 15.0, 17.0, 19.0, 20.5, 22.0, 24.0];
let TR = [0.20, 0.22, 0.95, 1.00, 1.00, 1.00, 1.00, 1.00, 0.45, 0.22, 0.20];
let TG = [0.27, 0.29, 0.58, 0.88, 1.00, 1.00, 0.86, 0.46, 0.34, 0.27, 0.27];
let TB = [0.52, 0.55, 0.60, 0.78, 1.00, 1.00, 0.70, 0.32, 0.58, 0.52, 0.52];

fn tint_at(hour: f64) -> f64[3] {
    var out = [TR[0], TG[0], TB[0]];
    for i in 10 {
        if hour >= HOURS[i] && hour < HOURS[i + 1] {
            let f = (hour - HOURS[i]) / (HOURS[i + 1] - HOURS[i]);
            let u = f * f * (3 - 2 * f);
            out = [mix_value(TR[i], TR[i + 1], u), mix_value(TG[i], TG[i + 1], u), mix_value(TB[i], TB[i + 1], u)];
        }
    }
    return out;
}

fn noise(n: f64) -> f64 { let s = sin(n * 12.9898) * 43758.5453; s - floor(s) }

// Where the lights are: two windows, the doorway, and two lanterns. x, y, radius.
let LIGHTS = [[109.0, 64.0, 15.0], [127.0, 64.0, 15.0], [118.0, 77.0, 12.0], [21.0, 70.0, 18.0], [53.0, 68.0, 14.0]];

// The whole scene, drawn once in daylight colours and never touched again.
fn paint_scene(time: f64) {
    buffer_start(160, 100, 1);
    artwork("valley");
    save();
    translate(0, 8);
    // A cabin: wall, roof, chimney, two windows and a door.
    rect(100, 52, 36, 25, "#a8714a");
    rect(100, 52, 36, 2, "#c98e60");
    quad(95, 52, 141, 52, 133, 38, 103, 38, "#7a3b34");
    quad(95, 52, 141, 52, 139, 50, 97, 50, "#5c2a2a");
    rect(127, 31, 5, 9, "#6d5a52");
    rect(105, 56, 9, 8, "#2b2118");
    rect(106, 57, 7, 6, "#a9c9e6");
    rect(123, 56, 9, 8, "#2b2118");
    rect(124, 57, 7, 6, "#a9c9e6");
    rect(113, 64, 10, 13, "#2b2118");
    rect(114, 65, 8, 12, "#6b4630");
    restore();
    // Lantern on a post by the path, and a lamp by the gate.
    draw_prop("lantern", 17, 61, 9, 18);
    rect(52, 70, 2, 9, "#3a2c22");
    rect(50, 66, 6, 5, "#2b2118");
    rect(51, 67, 4, 3, "#f3d68a");
    actor(80, 88, walk(time * 0.6), 2, "base", "runner");
    buffer_end();
    read_buffer(scene[..]);
}

// How much of the lantern/window light reaches this pixel: 1 at the centre, 0 at the edge.
fn lit(x: f64, y: f64) -> f64 {
    var best = 0.0;
    for i in 5 {
        let l = LIGHTS[i];
        let d = hypot(x - l[0], (y - l[1]) * 1.15) / l[2];
        best = max(best, max(0.0, 1 - d * d));
    }
    return best;
}

export "day-night-tint" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let slider = number_control("hour", 12);
    let lights_on = toggle("lights");
    // The clock runs by itself until the slider is touched; after that, the slider owns it.
    if slider != last_slider && time > 0.2 { manual = true; }
    last_slider = slider;
    let hour = if manual { slider } else { (6 + time * 24 / DAY) % 24 };
    paint_scene(time);

    let tint = tint_at(hour);
    // 0 in full daylight, 1 in the dead of night.
    let night = clamp((1 - (tint[0] + tint[1] + tint[2]) / 3) / 0.6, 0.0, 1.0);
    let flicker = 1 + 0.06 * sin(time * 17) + 0.04 * sin(time * 29);
    for y in 100 {
        for x in 160 {
            let i = (y * 160 + x) * 4;
            // The grade: multiply every pixel by the tint of the hour. Where a light shines, the
            // tint is lifted back toward white so the colours underneath survive.
            let open = if lights_on { lit(x, y) * night * 0.85 * flicker } else { 0.0 };
            var r = scene[i] * mix_value(tint[0], 1.0, min(1.0, open));
            var g = scene[i + 1] * mix_value(tint[1], 1.0, min(1.0, open));
            var b = scene[i + 2] * mix_value(tint[2], 1.0, min(1.0, open));
            // Stars come out in the dark sky.
            if y < 36 && night > 0.7 {
                let star = noise(x * 7.1 + y * 13.7);
                if star > 0.985 { let s = (night - 0.7) * 800 * (0.5 + 0.5 * sin(time * 2 + x)); r += s; g += s; b += s; }
            }
            // A strip along the bottom shows the ramp itself, with a marker at the current hour.
            if y >= 95 {
                let h = x / 160.0 * 24;
                let c = tint_at(h);
                let near = abs(h - hour) < 0.18;
                r = if near { 255.0 } else { c[0] * 255 };
                g = if near { 255.0 } else { c[1] * 255 };
                b = if near { 255.0 } else { c[2] * 255 };
            }
            put_rgb(pixels[..], x, y, r, g, b);
        }
    }
    pixel_buffer(pixels[..], 160, 100);

    // The lights pass: drawn after the grade, so the tint cannot touch it. Additive warm glows.
    if lights_on && night > 0.02 {
        additive(true);
        for i in 5 {
            let l = LIGHTS[i];
            opacity(0.55 * night * flicker);
            glow(l[0], l[1], l[2] * 1.0, 255, 190, 90);
            opacity(0.9 * night);
            glow(l[0], l[1], l[2] * 0.3, 255, 235, 170);
        }
        opacity(1);
        additive(false);
    }
}
