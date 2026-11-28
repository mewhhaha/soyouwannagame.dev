namespace alpha_lesson;
import stage;
import std;
import math;

export "alpha" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let alpha = number_control("alpha", 0.5);
    artwork("valley");
    rect(0, 0, W, H, "rgba(26,43,55,0.43)");
    draw_map(cell_count(), -1);
    tree(60, MY + 32, 2);
    let x = if hover { px } else { 48 + sin(time) * 22 };
    opacity(alpha);
    actor(x, MY + 40, walk(time), 3);
    opacity(1);
    checker(118, 8, 34, 12, 6);
    opacity(alpha);
    rect(118, 8, 34, 12, SUN);
    opacity(1);
    box(118, 8, 34, 12, INK);
}
