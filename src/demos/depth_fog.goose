namespace depth_fog_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

export "depth-fog" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    load_texture("hall");
    let density = number_control("density", 0.21);
    let drift = if hover { (px - 80) / 6 } else { 12 * sin(time * 0.4) };
    for y in 100 {
        for x in 160 {
            // Project sets of columns at three depths. The nearest covering layer wins.
            var depth = 15.0;
            var stone = 0.20;
            for layer in 3 {
                let z = [8.0, 4.0, 2.0][layer];
                let col = (x + 190 + drift / z + layer * 12) % (110 / z);
                let base = 54 + 42 / z;
                if (col < 16 / z && y < base) || y >= base {
                    depth = z;
                    stone = if y >= base { 0.30 } else { 0.13 };
                }
            }
            let iron = texel(x, y);
            stone += iron[1] / 270.0;
            let air = 1.0 - exp(-depth * density);
            put_rgb(pixels[..], x, y, mix_value(94 * stone, 105 + iron[0] * 0.24, air),
                mix_value(120 * stone, 136 + iron[1] * 0.22, air), mix_value(132 * stone, 150 + iron[2] * 0.22, air));
        }
    }
    pixel_buffer(pixels[..], 160, 100);
    actor(65 + drift / 2, 78, walk(time), 1.65, "base", "runner");
}
