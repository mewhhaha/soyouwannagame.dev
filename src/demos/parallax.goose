namespace parallax_lesson;
import stage;
import std;
import math;

fn wrap(x: f64, period: f64) -> f64 { (x % period + period) % period }

export "parallax" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let enabled = toggle("on");
    let scroll = time * 46;
    rect(0, 0, W, H, "#353a85");
    for i in 4 {
        let x = wrap(i * 80 - scroll * (if enabled { 0.12 } else { 1.0 }), 320) - 80;
        quad(x, GY, x + 44, 22 + (i % 2) * 12, x + 96, GY, x, GY, "#454b9c");
    }
    for i in 5 {
        let x = wrap(i * 56 - scroll * (if enabled { 0.4 } else { 1.0 }), 280) - 50;
        ell(x, GY + 2, 36, 20 + (i % 3) * 4, "#5560c0");
    }
    for i in 3 {
        tree(wrap(i * 90 - scroll, 270) - 30, GY, 2);
    }
    for i in 22 {
        let x = floor(i * 8 - wrap(scroll, 8) + 0.5);
        tile_image(0, x, GY, 1);
        tile_image(1, x, GY + 8, 1);
        tile_image(1, x, GY + 16, 1);
    }
    actor(60, GY, walk(time));
}
