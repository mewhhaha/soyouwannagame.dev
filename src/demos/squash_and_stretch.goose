namespace squash_and_stretch_lesson;
import stage;
import std;
import math;

export "squash-and-stretch" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    draw_image("bg/summit.webp");
    let t = time % 1.0;
    let height = 184 * t * (1 - t);
    let near = min(t, 1.0 - t) / 0.1;
    var stretch = 1.0;
    if toggle("on") {
        stretch = if near < 1 { mix_value(0.6, 1.22, near) } else { mix_value(1.22, 0.96, 1 - abs(1.0 - 2 * t) / 0.8) };
    }
    ledge(0, 83, 160, 17, "snow");
    grad_rect(0, 35, W, 65, "rgba(45,28,93,0)", "rgba(97,36,101,0.27)");
    flurries(time);
    ell(80, 82, 16 * (1 - height / 90), 4 * (1 - height / 90), "rgba(14,15,38,.55)");
    sprite(if near < 0.7 { LAND } else { air_pose(184 * (1 - 2 * t)) }, 80, 83 - height, 3 / stretch, 3 * stretch, "base", "climber", 0, 6, 12, false);
}
