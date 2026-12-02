namespace dissolve_lesson;
import stage;
import std;
import math;

// The sprite is drawn offscreen at twice the stage resolution, then shaded pixel by pixel.
let BW = 320;
let BH = 200;
var sprite: u8[256000] = [0; 256000];
var shaded: u8[256000] = [0; 256000];

let LOOP = 6.0;
let BURN_START = 0.8;
let BURN_TIME = 2.6;
let FORM_START = 4.0;
let FORM_TIME = 1.4;

// A repeatable pseudo-random value in 0..1 for each whole-number grid point.
fn lattice(x: f64, y: f64) -> f64 {
    let s = sin(x * 127.1 + y * 311.7) * 43758.5453;
    return s - floor(s);
}

// Value noise: blend smoothly between the random values at the four grid points around (x, y).
fn value_noise(x: f64, y: f64) -> f64 {
    let ix = floor(x);
    let iy = floor(y);
    let fx = x - ix;
    let fy = y - iy;
    let ux = fx * fx * (3 - 2 * fx);
    let uy = fy * fy * (3 - 2 * fy);
    let top = mix_value(lattice(ix, iy), lattice(ix + 1, iy), ux);
    let bottom = mix_value(lattice(ix, iy + 1), lattice(ix + 1, iy + 1), ux);
    return mix_value(top, bottom, uy);
}

// The fixed pattern every pixel looks up: blobs `scale` pixels wide with finer detail on top.
fn burn_noise(x: f64, y: f64, scale: f64) -> f64 {
    let u = x / scale;
    let v = y / scale;
    let n = 0.65 * value_noise(u, v) + 0.35 * value_noise(2.3 * u + 7.1, 2.3 * v + 3.7);
    return clamp((n - 0.18) / 0.64, 0.0, 1.0);
}

fn mix3(a: f64[3], b: f64[3], t: f64) -> f64[3] {
    return [mix_value(a[0], b[0], t), mix_value(a[1], b[1], t), mix_value(a[2], b[2], t)];
}

// The rim colour: white-hot right at the cut (0), then gold, then red (1).
fn fire(d: f64) -> f64[3] {
    if d < 0.5 { return mix3([255.0, 250.0, 215.0], [255.0, 186.0, 60.0], d * 2); }
    return mix3([255.0, 186.0, 60.0], [205.0, 46.0, 22.0], d * 2 - 1);
}

// The dissolve. A pixel whose noise is below the threshold is thrown away. One a little above
// it is painted with the hot rim colour, and a little further in, the sprite is scorched.
fn dissolve(rgb: f64[3], n: f64, threshold: f64, edge: f64) -> f64[4] {
    if n < threshold { return [0.0, 0.0, 0.0, 0.0]; }
    let d = if edge > 0 { (n - threshold) / edge } else { 9.0 };
    let c = if d < 1 { fire(d) } else if d < 2 { mix3([110.0, 28.0, 18.0], rgb, d - 1) } else { rgb };
    return [c[0], c[1], c[2], 1.0];
}

// How far the burn has got: 0 is whole, 1 is gone. It burns away, then forms again.
fn progress(t: f64) -> f64 {
    if t < BURN_START { return 0.0; }
    if t < BURN_START + BURN_TIME { return (t - BURN_START) / BURN_TIME; }
    if t < FORM_START { return 1.0; }
    if t < FORM_START + FORM_TIME { return 1 - ease_in_out((t - FORM_START) / FORM_TIME); }
    return 0.0;
}

export "dissolve" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let t = time % LOOP;
    let edge = number_control("edge", 0.08);
    let blob = number_control("scale", 3) * 4;   // noise blob size in offscreen pixels
    let p = progress(t);
    // The threshold starts below 0, so no rim shows yet, and ends above 1, so nothing is left.
    let low = -2 * edge;
    let high = 1.01;
    let threshold = mix_value(low, high, p);

    artwork("studio");
    opacity(0.55 * (1 - p));
    ell(80, 90, 20, 3, "#000000");
    opacity(1);

    buffer_start(BW, BH, 2);
    actor(80, 90, STAND, 5, "base", "knight");
    buffer_end();
    read_buffer(sprite[..]);

    for y in BH {
        for x in BW {
            let i = 4 * (y * BW + x);
            let alpha = sprite[i + 3];
            if alpha == 0 {
                shaded[i + 3] = 0;
                continue;
            }
            let rgb = [sprite[i] as f64, sprite[i + 1] as f64, sprite[i + 2] as f64];
            let c = dissolve(rgb, burn_noise(x, y, blob), threshold, edge);
            shaded[i] = c[0] as u8;
            shaded[i + 1] = c[1] as u8;
            shaded[i + 2] = c[2] as u8;
            shaded[i + 3] = (c[3] * alpha) as u8;
        }
    }
    save();
    scale(0.5, 0.5);
    pixel_buffer(shaded[..], BW, BH);
    restore();

    // Embers: fixed points on the sprite that break loose the moment the threshold passes them.
    // They and the warm light belong to the rim, so a zero-width edge burns cold.
    let heat = clamp(edge / 0.08, 0.0, 1.0);
    additive(true);
    let burning = t >= BURN_START && t < FORM_START + 1;
    for k in 110 {
        let ex = 120 + 80 * lattice(k, 1.0);
        let ey = 60 + 120 * lattice(k, 2.0);
        let j = 4 * ((ey as i64) * BW + (ex as i64));
        if !burning || sprite[j + 3] < 128 { continue; }
        let n = burn_noise(ex, ey, blob);
        let lit = BURN_START + BURN_TIME * (n - low) / (high - low);
        let age = t - lit;
        if age < 0 || age > 1.4 { continue; }
        let life = 1 - age / 1.4;
        let x = ex / 2 + 3 * sin(age * 5 + k) * age;
        let y = ey / 2 - 16 * age - 8 * age * age;
        let colour = if life > 0.6 { GOLD } else if life > 0.3 { SUN } else { RED };
        opacity(0.4 * heat * life);
        rect(x - 1, y, 3, 1, colour);
        rect(x, y - 1, 1, 3, colour);
        opacity(heat * life);
        rect(x, y, 1, 1, colour);
    }
    opacity(0.35 * heat * sin(PI * p));
    glow(80, 62, 45, 255, 150, 60);
    opacity(1);
    additive(false);
}
