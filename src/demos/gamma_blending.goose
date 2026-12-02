namespace gamma_blending_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];
var room: u8[64000] = [0;64000];

// Lookup tables for the sRGB curve: a stored byte to linear light, and linear light (0..1 in
// 4096 steps) back to a stored value. Building them once keeps pow() out of the per-pixel loop.
var to_linear: f64[256] = [0.0;256];
var to_stored: f64[4097] = [0.0;4097];
var tables_ready = false;

fn build_tables() {
    for i in 256 {
        let v = i / 255.0;
        to_linear[i] = if v <= 0.04045 { v / 12.92 } else { pow((v + 0.055) / 1.055, 2.4) };
    }
    for i in 4097 {
        let light = i / 4096.0;
        to_stored[i] = 255 * (if light <= 0.0031308 { 12.92 * light } else { 1.055 * pow(light, 1 / 2.4) - 0.055 });
    }
    tables_ready = true;
}

fn decode(stored: f64) -> f64 { to_linear[clamp(stored, 0.0, 255.0) as i64] }
fn encode(light: f64) -> f64 { to_stored[(clamp(light, 0.0, 1.0) * 4096) as i64] }

// The whole lesson in one line each: mix two stored values directly, or decode them to light,
// mix the light, and encode the result again.
fn mix_stored(a: f64, b: f64, t: f64, linear: bool) -> f64 {
    if linear { encode(mix_value(decode(a), decode(b), t)) } else { mix_value(a, b, t) }
}
// Light falling on a surface multiplies its colour. Done on stored values, the dim edge
// of every pool and the sum of two pools both come out too dark.
fn light_stored(surface: f64, light: f64, linear: bool) -> f64 {
    if linear { encode(decode(surface) * light) } else { surface * light }
}

let GRADIENTS = [[230.0, 32.0, 40.0], [40.0, 210.0, 60.0],
                 [40.0, 70.0, 235.0], [250.0, 215.0, 40.0],
                 [235.0, 40.0, 60.0], [50.0, 90.0, 240.0]];
let BAR_X = 8;
let BAR_W = 144;
let SCENE_Y = 46;
// Lamp colours as an artist would pick them, in stored values.
let WARM = [255.0, 60.0, 30.0];
let COOL = [30.0, 120.0, 255.0];
let AMBIENT = 0.01;

fn put(x: i64, y: i64, rgb: f64[3]) { put_rgb(pixels[..], x, y, rgb[0], rgb[1], rgb[2]); }

fn paint_gradients(linear: bool) {
    for y in SCENE_Y { for x in 160 { put(x, y, [14.0, 15.0, 30.0]); } }
    for g in 3 {
        let a = GRADIENTS[2 * g];
        let b = GRADIENTS[2 * g + 1];
        for x in BAR_W {
            let t = x / (BAR_W - 1.0);
            var rgb = [0.0, 0.0, 0.0];
            for c in 3 { rgb[c] = mix_stored(a[c], b[c], t, linear); }
            for y in 10 { put(BAR_X + x, 6 + 13 * g + y, rgb); }
        }
    }
}

// A soft round pool of light: 1 under the lamp, fading to 0 at `reach`.
fn pool(x: f64, y: f64, lx: f64, ly: f64, reach: f64) -> f64 {
    let d2 = ((x - lx) * (x - lx) + (y - ly) * (y - ly) * 1.6) / (reach * reach);
    let f = max(0.0, 1 - d2);
    return f * f;
}

// The unlit room: a slate floor with a cabinet and two crates, painted offscreen.
fn paint_room() {
    buffer_start(160, 100, 1);
    tiles();
    cabinet(64, 49, 32, 9);
    draw_prop("crate", 28, 78, 12, 12);
    draw_prop("crate", 124, 56, 11, 11);
    buffer_end();
    read_buffer(room[..]);
}

// Surface colour under the lamps: the room, lifted and partly drained of colour so the
// lamps decide the hue.
fn surface(x: i64, y: i64) -> f64[3] {
    let i = (y * 160 + x) * 4;
    let rgb = [room[i] as f64, room[i + 1] as f64, room[i + 2] as f64];
    let luma = 0.3 * rgb[0] + 0.59 * rgb[1] + 0.11 * rgb[2];
    var out = rgb;
    for c in 3 { out[c] = 80 + 1.5 * luma + 0.55 * (rgb[c] - luma); }
    return out;
}

fn paint_scene(linear: bool, wx: f64, wy: f64, cx: f64, cy: f64) {
    var warm = [0.0, 0.0, 0.0];
    var cool = [0.0, 0.0, 0.0];
    for c in 3 {
        warm[c] = if linear { decode(WARM[c]) } else { WARM[c] / 255 };
        cool[c] = if linear { decode(COOL[c]) } else { COOL[c] / 255 };
    }
    for y in SCENE_Y..100 {
        for x in 160 {
            let floor = surface(x, y);
            let fw = pool(x, y, wx, wy, 44);
            let fc = pool(x, y, cx, cy, 44);
            var rgb = [0.0, 0.0, 0.0];
            for c in 3 { rgb[c] = light_stored(floor[c], AMBIENT + warm[c] * fw + cool[c] * fc, linear); }
            put(x, y, rgb);
        }
    }
}

fn lamp_post(x: f64, y: f64, color: const u8[:]) {
    ell(x + 1, y + 1.5, 3.5, 2.5, "rgba(0,0,0,0.5)");
    ell(x, y, 3, 3, "#2a2420");
    ell(x, y, 2, 2, color);
    ell(x - 0.5, y - 0.5, 0.8, 0.8, WHITE);
}

export "gamma-blending" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !tables_ready { build_tables(); }
    paint_room();
    let linear = toggle("linear");
    let wx = 58.0;
    let wy = 74.0;
    let cx = if hover && py > SCENE_Y { px } else { 102 + 10 * sin(time * 0.7) };
    let cy = if hover && py > SCENE_Y { py } else { 74 + 6 * sin(time * 1.1) };
    paint_gradients(linear);
    paint_scene(linear, wx, wy, cx, cy);
    pixel_buffer(pixels[..], 160, 100);

    // Notches mark the halfway point of every gradient, where the stored-value mix sags.
    for i in 2 {
        let y = if i == 0 { 3.0 } else { 44.0 };
        let dir = if i == 0 { 1.0 } else { -1.0 };
        quad(78, y - dir, 82, y - dir, 80, y + dir * 1.5, 80, y + dir * 1.5, WHITE);
    }
    rect(0, SCENE_Y - 1, 160, 1, "#2b3550");
    lamp_post(wx, wy, "#ffc0a0");
    lamp_post(cx, cy, "#b0d0ff");
}
