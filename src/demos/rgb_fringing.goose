namespace rgb_fringing_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

export "rgb-fringing" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let offset = number_control("offset", 3) as i64;
    let sun_x = if hover { px } else { 78 + 28 * sin(time * 0.55) };
    for y in 100 {
        for x in 160 {
            var rgb = signal_rgb(x, y, sun_x);
            let red = signal_rgb(max(0, x - offset), y, sun_x);
            let blue = signal_rgb(min(159, x + offset), y, sun_x);
            put_rgb(pixels[..], x, y, red[0], rgb[1], blue[2]);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
