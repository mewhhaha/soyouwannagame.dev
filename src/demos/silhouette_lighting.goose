namespace silhouette_lighting_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

export "silhouette-lighting" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let fill = number_control("fill", 0.12);
    let beam_x = if hover { px } else { 86 + 26 * sin(time * 0.5) };
    for y in 100 {
        for x in 160 {
            let shaft = max(0.0, 1.0 - abs(x - beam_x + (y - 45) * 0.32) / (11 + y * 0.24));
            var light = 0.28 + 0.55 * shaft;
            if x % 46 < 6 { light *= 0.67; }
            if y >= 78 { light = 0.12 + shaft * 0.32; }
            // A foreground figure and strut interrupt the lit haze behind them.
            let head = (x - 77) * (x - 77) + (y - 55) * (y - 55) < 15;
            let torso = x >= 73 && x <= 80 && y >= 58 && y <= 69;
            let legs = y >= 69 && y < 79 && (abs(x - 74) < 2 || abs(x - 80) < 2);
            if head || torso || legs || (x > 123 && x < 132) { light = 0.055 + fill * 0.62; }
            put_rgb(pixels[..], x, y, 167 * light, 201 * light, 214 * light);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
