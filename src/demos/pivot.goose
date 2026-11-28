namespace pivot_lesson;
import stage;
import std;
import math;

export "pivot" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    artwork("hall", 0, 0, W, 125);
    ground();
    let feet = toggle("feet");
    let y = if feet { GY } else { GY - 24 };
    let origin_y = if feet { 12 } else { 6 };
    sprite(0, 80, y, 4, 4, "base", "plain", sin(time * 2.2) * 0.7, 6, origin_y, false);
    ring(80, y, 6, MAG);
    cross(80, y, MAG, 4);
}
