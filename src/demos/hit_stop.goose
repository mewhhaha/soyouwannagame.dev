namespace hit_stop_lesson;
import stage;
import std;
import math;

export "hit-stop" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    draw_image("bg/harbour.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.2)");
    let t = time % 2.4;
    let hold = 0.22;
    let enabled = toggle("on");
    let frozen = enabled && t >= 1 && t < 1 + hold;
    var action = t;
    if enabled && t >= 1 {
        action = max(1.0, t - hold);
    }
    let elapsed = max(0.0, action - 1);
    let x = if action < 1 { 20 + 54 * action * action * action } else { max(58.0, 74 - elapsed * 40) };
    ell(x, GY, 14, 2.4, "rgba(11,7,30,0.6)");
    ell(98 + elapsed * 110, GY, 12, 2, "rgba(11,7,30,0.5)");
    actor(x, GY, if action < 0.8 { STAND } else if action <= 1 { REACH } else { LAND }, 3.5, "base", "boxer");
    actor(98 + elapsed * 110, GY - max(0.0, 70 * elapsed - 120 * elapsed * elapsed), if action < 1 { STAND } else { DESCEND }, 3.5, "base", "challenger", true);
    if frozen {
        additive(true);
        radial_glow(86, GY - 29, 21, "#ff8c35", "#ff360000");
        for i in 12 {
            let a = i * PI / 6;
            let r = if i % 2 == 0 { 17 } else { 10 };
            tri(84, GY - 32, 88, GY - 26, 86 + r * cos(a), GY - 29 + r * sin(a), SUN);
        }
        additive(false);
        cross(86, GY - 29, WHITE, 5);
    }
}
