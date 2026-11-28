namespace fresnel_reflection_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

export "fresnel-reflection" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    load_texture("studio");
    let reflectance = number_control("reflectance", 0.04);
    let window_x = if hover { px / 80 - 1 } else { 0.55 * sin(time * 0.55) };
    for y in 100 {
        for x in 160 {
            let n = sphere_surface(x, y);
            if n.radius == 0 {
                let backdrop = studio_colour(x, y);
                put_rgb(pixels[..], x, y, backdrop[0], backdrop[1], backdrop[2]);
                continue;
            }
            // Reflect the view ray around the normal and sample a studio window.
            let rx = 2 * n.nz * n.nx;
            let ry = 2 * n.nz * n.ny;
            let window = abs(rx - window_x) < 0.36 && ry > -0.24;
            let env = if window { 2.2 } else { 0.38 + 0.30 * ry };
            let fresnel = reflectance + (1 - reflectance) * pow(1.0 - n.nz, 5.0);
            let base = 0.32 + 0.63 * max(0.0, n.ny);
            put_rgb(pixels[..], x, y, mix_value(65 * base, 233 * env, fresnel),
                mix_value(135 * base, 244 * env, fresnel), mix_value(144 * base, 255 * env, fresnel));
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
