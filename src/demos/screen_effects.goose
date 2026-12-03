namespace screen_effects_lesson;
import stage;
import std;
import math;

// The scene is drawn flat into `scene`, then one pass over every pixel adds the whole stack.
var scene: u8[64000] = [0;64000];
var pixels: u8[64000] = [0;64000];

let GAP = 2.4;   // seconds between impacts

fn hash(x: f64, y: f64) -> f64 {
    let s = sin(x * 127.1 + y * 311.7) * 43758.5453;
    return s - floor(s);
}
fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}

fn paint_scene(time: f64, px: f64, hover: bool) {
    buffer_start(160, 100, 1);
    artwork("valley");
    let walker = if hover { px } else { 80 + 46 * sin(time * 0.5) };
    let facing = if hover { px < 80 } else { cos(time * 0.5) < 0 };
    actor(walker, 88, walk(time * 0.7), 2, "base", "runner", facing);
    // A boulder drops every GAP seconds and hits the ground away from the walker.
    let t = time % GAP;
    let n = floor(time / GAP);
    let bx = 30 + 100 * hash(n, 3);
    if t < 0.25 {
        let fall = t / 0.25;
        let y = -10 + 92 * fall * fall;
        ell(bx, y, 7, 7, "#4b4f78");
        ell(bx - 2, y - 2, 3, 3, "#9aa0cf");
    } else if t < 0.55 {
        let age = (t - 0.25) / 0.3;
        ell(bx, 85, 10 + 22 * age, 3 + 5 * age, "#d8ccb0");
        opacity(1 - age);
        ell(bx, 83, 6 + 10 * age, 3 + 3 * age, "#f3f4ff");
        opacity(1);
        ell(bx, 83, 7, 7, "#4b4f78");
        ell(bx - 2, 81, 3, 3, "#9aa0cf");
    } else {
        ell(bx, 82, 7, 7, "#4b4f78");
        ell(bx - 2, 80, 3, 3, "#9aa0cf");
    }
    // Neon sign and bright lamp so the vignette and fringes have something to bite on.
    rect(6, 6, 22, 5, "#ff2bd6");
    rect(7, 7, 20, 3, "#ffd0f4");
    buffer_end();
    read_buffer(scene[..]);
}

fn sample(x: i64, y: i64, c: i64) -> f64 {
    return scene[(clamp(y, 0, 99) * 160 + clamp(x, 0, 159)) * 4 + c] as f64;
}

export "screen-effects" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let amount = number_control("amount", 0.5);
    let shake_on = toggle("shake");
    let aber_on = toggle("aberration");
    let grain_on = toggle("grain");
    let dither_on = toggle("dither");
    let vcr_on = toggle("vcr");
    paint_scene(time, px, hover);

    // Trauma jumps to 1 on the hit and dies away; the shake and the colour split both follow it.
    let since = time % GAP - 0.25;
    let trauma = if since >= 0 { exp(-since * 5) } else { 0.0 };
    var sx = 0.0;
    var sy = 0.0;
    if shake_on {
        let tick = floor(time * 40);
        sx = floor(trauma * trauma * 7 * amount * (hash(tick, 1) * 2 - 1) + 0.5);
        sy = floor(trauma * trauma * 7 * amount * (hash(tick, 2) * 2 - 1) + 0.5);
    }
    let split = if aber_on { amount * (0.7 + 3.5 * trauma) } else { 0.0 };
    let levels = max(8.0, 64 - 22 * amount - 5 * amount * amount);
    let band = (time * 22) % 190 - 30;   // the rolling tracking band, in rows
    let frame = floor(time * 12);

    for y in 100 {
        // VCR: one row at a time slides sideways. The band tears hardest, a few rows twitch at random.
        var slide = 0.0;
        if vcr_on {
            let d = y - band;
            if d > -9 && d < 9 { slide = amount * 3.2 * (1 - abs(d) / 9) * (hash(y, frame) * 2 - 0.6); }
            if hash(y * 1.3, frame) > 1 - 0.035 * amount { slide = slide + amount * 6 * (hash(y, frame + 5) * 2 - 1); }
            slide = slide + amount * 0.5 * sin(y * 0.35 + time * 3);
        }
        for x in 160 {
            let cx = x - sx - floor(slide + 0.5);
            let cy = y - sy;
            // Chromatic aberration: red looks outward, blue inward, more towards the edges.
            let ox = (x - 79.5) / 80 * split;
            let oy = (y - 49.5) / 50 * split * 0.6;
            var r = sample((cx + ox) as i64, (cy + oy) as i64, 0);
            var g = sample(cx as i64, cy as i64, 1);
            var b = sample((cx - ox) as i64, (cy - oy) as i64, 2);
            if vcr_on {
                // Colour bleed: the colour signal is smeared sideways, the brightness stays sharp.
                let sm = amount * 3;
                let lr = sample((cx - sm) as i64, cy as i64, 0);
                let lb = sample((cx - sm) as i64, cy as i64, 2);
                let k = clamp(amount * 0.6, 0.0, 1.0);
                r = mix_value(r, lr, k);
                b = mix_value(b, lb, k);
                // Scanlines, and a faint bright haze inside the tracking band.
                let line = if y % 2 == 0 { 1.0 } else { 1.0 - 0.16 * amount };
                let d = y - band;
                let haze = if d > -5 && d < 5 { 28 * amount * (1 - abs(d) / 5) } else { 0.0 };
                r = r * line + haze;
                g = g * line + haze;
                b = b * line + haze;
            }
            if grain_on {
                let dx = (x - 79.5) / 80;
                let dy = (y - 49.5) / 50;
                let v = 1 - 0.2 * amount * (dx * dx + dy * dy);
                let n = (hash(x + frame * 7, y * 3.1 + frame) - 0.5) * 15 * amount;
                r = r * v + n;
                g = g * v + n;
                b = b * v + n;
            }
            if dither_on {
                let t = bayer_threshold(x, y);
                let q = levels - 1;
                r = floor(r / 255 * q + t) / q * 255;
                g = floor(g / 255 * q + t) / q * 255;
                b = floor(b / 255 * q + t) / q * 255;
            }
            put_rgb(pixels[..], x, y, r, g, b);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
