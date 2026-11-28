namespace ambient_light_lesson;
import stage;
import std;
import math;

export "ambient-light" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let ambient = number_control("ambient", 0.3);
    lit_scene();
    draw_prop("lantern", 100, MY + 4, 8, 16);
    darkness(0.95 * (1 - ambient), 104, MY + 12, 30 + sin(time * 11) * 1.5);
}
