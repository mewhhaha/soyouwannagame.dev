namespace point_light_lesson;
import stage;
import std;
import math;

export "point-light" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    lit_scene();
    let radius = 44 + sin(time * 13) * 1.5;
    darkness(0.93, px, py, radius);
}
