namespace soft_shadow_lesson;
import stage;
import std;
import math;

export "soft-shadow" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let soft = toggle("on");
    let x = if hover { px } else { 80 + cos(time * 0.8) * 50 };
    let y = if hover { py } else { 50 + sin(time * 0.8) * 30 };
    lit_floor(x, y);
    if soft {
        for i in 14 {
            cast_shadow(66, 38, 26, 22, x + cos(i * 0.449) * 9, y + sin(i * 0.449) * 9, "rgba(14,15,38,.13)");
        }
    } else { cast_shadow(66, 38, 26, 22, x, y, "rgba(14,15,38,.82)"); }
    draw_block(66, 38, 26, 22);
    let radius = if soft { 9 } else { 2 };
    ell(x, y, radius, radius, SUN);
}
