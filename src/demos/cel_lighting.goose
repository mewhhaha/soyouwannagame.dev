namespace cel_lighting_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

export "cel-lighting" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    load_texture("studio");
    let angle = if hover { (px / 160 - 0.5) * PI } else { sin(time * 0.7) };
    let lx = sin(angle) * 0.8;
    let lz = cos(angle) * 0.8;
    let bands = number_control("bands", 3);
    for y in 100 {
        for x in 160 {
            let n = sphere_surface(x, y);
            if n.radius == 0 {
                let backdrop = studio_colour(x, y);
                put_rgb(pixels[..], x, y, backdrop[0], backdrop[1], backdrop[2]);
                continue;
            }
            let lambert = clamp(n.nx * lx + n.ny * 0.6 + n.nz * lz, 0.0, 1.0);
            let level = floor(lambert * (bands - 1) + 0.5) / (bands - 1);
            let v = 0.19 + 0.81 * level;
            put_rgb(pixels[..], x, y, 243 * v, 82 + 109 * level, 105 - 45 * level);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
