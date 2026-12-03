namespace light_shafts_lesson;
import stage;
import std;
import math;

var scene: u8[64000] = [0;64000];
var pixels: u8[64000] = [0;64000];

let STEPS = 30;
var lx = 96.0;
var ly = 22.0;

fn noise(n: f64) -> f64 { let s = sin(n * 12.9898) * 43758.5453; s - floor(s) }

// A tree trunk from the top of the screen down to the ground, a little wider at the foot.
fn trunk(x: f64, w: f64, ground: f64, lean: f64, color: const u8[:]) {
    quad(x - w * 0.4 + lean, -2, x + w * 0.4 + lean, -2, x + w * 0.55, ground, x - w * 0.55, ground, color);
}
fn branch(x: f64, y: f64, dx: f64, dy: f64, color: const u8[:]) {
    line(x, y, x + dx, y + dy, color);
    line(x + 1, y, x + 1 + dx, y + dy, color);
}

fn far_layer() {
    let xs = [7.0, 30.0, 55.0, 80.0, 105.0, 129.0, 152.0];
    for i in 7 { trunk(xs[i] + 2 * sin(i * 2.3), 3.5, 72, 1.5 * sin(i * 1.7), "#1a1a1a"); }
    quad(0, 69, 160, 66, 160, 100, 0, 100, "#1a1a1a");
}
fn mid_layer() {
    let xs = [19.0, 51.0, 93.0, 139.0];
    for i in 4 {
        trunk(xs[i], 6.5, 78, 2 * sin(i * 3.1), "#0c0c0c");
        branch(xs[i], 30 + 9 * i, 11 * (if i % 2 == 0 { 1.0 } else { -1.0 }), -8, "#0c0c0c");
    }
    quad(0, 75, 160, 72, 160, 100, 0, 100, "#0c0c0c");
}
fn near_layer(t: f64) {
    trunk(5, 12, 100, 0, "#020202");
    trunk(68, 8, 100, 1, "#020202");
    trunk(151, 13, 100, 0, "#020202");
    branch(68, 22, 14, -9, "#020202");
    branch(68, 40, -12, -7, "#020202");
    branch(151, 18, -18, -6, "#020202");
    quad(0, 85, 160, 84, 160, 100, 0, 100, "#020202");
    for i in 54 {
        let x = i * 3.0 + noise(i) * 2;
        line(x, 85, x + 3 * (noise(i + 9) - 0.5) + 1.5 * sin(t * 1.3 + i), 85 - 2 - 4 * noise(i + 3), "#020202");
    }
}

fn paint_scene(fog: f64, t: f64) {
    buffer_start(160, 100, 1);
    // Pale sky, darker at the top, with a big soft glow around the light.
    rect(0, 0, 160, 100, "#8e8e8e");
    for i in 8 {
        opacity(0.6 * (1 - i / 8.0));
        rect(0, i * 9.0, 160, 9, "#202020");
    }
    opacity(1);
    additive(true);
    opacity(0.9);
    glow(lx, ly, 20, 255, 255, 255);
    glow(lx, ly, 9, 255, 255, 255);
    opacity(1);
    additive(false);
    far_layer();
    // Fog between the layers, thickest low down.
    opacity(0.4 * fog);
    rect(0, 0, 160, 100, "#7a7a7a");
    for i in 4 {
        opacity(0.16 * fog);
        rect(0, 48 + i * 7.0, 160, 60, "#b0b0b0");
    }
    opacity(1);
    mid_layer();
    opacity(0.35 * fog);
    rect(0, 0, 160, 100, "#707070");
    for i in 3 {
        opacity(0.18 * fog);
        rect(0, 60 + i * 6.0, 160, 60, "#a0a0a0");
    }
    opacity(1);
    near_layer(t);
    let x = -14 + (t * 8) % 190;
    actor(x, 87, walk(t * 0.6), 2.2, "shade");
    buffer_end();
    read_buffer(scene[..]);
}

fn grey(x: f64, y: f64) -> f64 {
    if x < 0 || y < 0 || x >= 160 || y >= 100 { return 0.0; }
    let i = ((y as i64) * 160 + (x as i64)) * 4;
    return (scene[i] * 0.3 + scene[i + 1] * 0.59 + scene[i + 2] * 0.11) / 255.0;
}

export "light-shafts" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let length = number_control("length", 0.85);
    let strength = number_control("strength", 1.0);
    let fog = number_control("fog", 0.6);
    let grain = number_control("grain", 0.5);

    // The light drifts on its own; pointing moves it, eased so it never jumps.
    let tx = if hover { px } else { 92 + 34 * sin(time * 0.35) };
    let ty = if hover { py } else { 14 + 5 * sin(time * 0.6 + 1) };
    let k = min(1.0, dt * 9);
    lx += (tx - lx) * k;
    ly += (ty - ly) * k;
    paint_scene(fog, time);

    let frame = floor(time * 24);
    for y in 100 {
        for x in 160 {
            let g0 = grey(x, y);
            // Smear: walk from this pixel towards the light and add up how bright the
            // background is along the way. Anything dark in between (a trunk) blocks it.
            let dx = lx - x;
            let dy = ly - y;
            let jitter = noise(x * 1.7 + y * 3.1 + frame * 0.37);
            var acc = 0.0;
            var norm = 0.0;
            var weight = 1.0;
            for s in STEPS {
                let f = length * (s + jitter) / STEPS;
                let b = max(0.0, (grey(x + dx * f, y + dy * f) - 0.5) * 2.4);
                acc += b * weight;
                norm += weight;
                weight *= 0.965;
            }
            let shaft = 1 - exp(-9 * strength * acc / norm);
            // Silhouettes stay nearly black; haze and sky take the light fully.
            let take = 0.06 + 0.94 * min(1.0, g0 * 3.5);
            var g = g0 * 0.85 + shaft * 0.75 * take;
            // Vignette and film grain.
            let ox = (x - 80) / 92.0;
            let oy = (y - 50) / 64.0;
            g *= clamp(1.05 - 0.6 * (ox * ox + oy * oy), 0.12, 1.0);
            g += (noise(x * 12.9 + y * 78.2 + frame * 19.7) - 0.5) * 0.22 * grain * (0.35 + g);
            g *= 1 + 0.025 * grain * sin(frame * 1.9);
            put_rgb(pixels[..], x, y, 238 * g, 240 * g, 246 * g);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
