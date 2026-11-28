namespace shadow_lesson;
import stage;
import std;
import math;

export "shadow" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    rect(0, 0, W, H, "#3a3f8c");
    let height = abs(sin(time * 2.5)) * 24;
    ell(40, 82, 11 - height * 0.2, 3.5 - height * 0.06, "rgba(14,15,38,.55)");
    actor(40, 84 - height);
    actor(120, 84 - height);
    line(80.5, 8, 80.5, 92, LINE, 2, 2);
}
