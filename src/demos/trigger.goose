namespace trigger_lesson;
import stage;
import std;
import math;

export "trigger" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    artwork("hall", 0, 0, W, 125);
    let x = if hover { px } else { 80 + sin(time * 0.9) * 68 };
    let inside = x > 58 && x < 104;
    ground();
    opacity(if inside { 0.3 } else { 0.1 });
    rect(58, 34, 46, GY - 34, MOSS);
    opacity(1);
    dash_box(58.5, 34.5, 45, GY - 35, MOSS);
    rect(134, 40, 2, GY - 40, STONE2);
    rect(130, 30, 10, 10, if inside { SUN } else { LINE });
    box(130, 30, 10, 10, INK);
    if inside {
        ring(135, 35, 10 + sin(time * 8), SUN, 2, 2);
    }
    actor(x, GY, walk(time), 2, "base", "knight", !hover && cos(time * 0.9) < 0);
}
