namespace screen_shake_lesson;
import stage;
import std;
import math;

export "screen-shake" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let strength = number_control("strength", 4);
    let t = time % 1.6;
    let air = 0.8;
    let height = if t < air { 184 * (t / air) * (1 - t / air) } else { 0.0 };
    let amplitude = if t >= air { strength * exp(-(t - air) * 6) } else { 0.0 };
    save();
    translate(floor(sin(time * 91) * amplitude + 0.5), floor(cos(time * 73) * amplitude + 0.5));
    save();
    translate(-130, 0);
    draw_image("bg/badlands.webp", 118, -12, 184, 124);
    ell(210, GY, 13 - height * 0.12, 2.4, "rgba(47,17,26,0.62)");
    actor(210, GY - height, if t < air { air_pose(184 * (1 - 2 * t / air) / air) } else if t < air + 0.12 { LAND } else { STAND }, 3, "base", "pilot");
    if t >= air && t < air + 0.3 {
        let d = (t - air) * 60;
        rect(190 - d, GY - 3, 4, 3, WHITE);
        rect(226 + d, GY - 3, 4, 3, WHITE);
    }
    restore();
    restore();
}
