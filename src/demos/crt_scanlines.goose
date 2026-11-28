namespace crt_scanlines_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

export "crt-scanlines" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let strength = number_control("strength", 0.55);
    let sun_x = if hover { px } else { 78 + 28 * sin(time * 0.55) };
    for y in 100 {
        for x in 160 {
            var rgb = signal_rgb(x, y, sun_x);
            let gain = if y % 2 == 0 { 1.0 } else { 1.0 - strength };
            put_rgb(pixels[..], x, y, rgb[0] * gain, rgb[1] * gain, rgb[2] * gain);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
