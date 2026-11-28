namespace screen_dither_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

export "screen-dither" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let levels = number_control("levels", 4) - 1.0;
    let sun_x = if hover { px } else { 78 + 28 * sin(time * 0.55) };
    for y in 100 {
        for x in 160 {
            var rgb = signal_rgb(x, y, sun_x);
            let threshold = bayer_threshold(x, y);
            for c in 3 { rgb[c] = floor(rgb[c] / 255 * levels + threshold) * 255 / levels; }
            put_rgb(pixels[..], x, y, rgb[0], rgb[1], rgb[2]);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
