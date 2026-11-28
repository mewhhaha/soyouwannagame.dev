namespace moving_platform_lesson;
import stage;
import std;
import math;

// The platform completes a smooth out-and-back trip in four seconds.
fn platform_offset(time: f64) -> f64 {
    40.0 * (1.0 - cos(time * 1.5707963267948966))
}

export "moving-platform" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    artwork("cave");
    let t = time % 4.0;
    let dx = platform_offset(t);
    rect(32, 75, 92, 2, "#586376");
    ledge(18 + dx, 67, 40, 8);
    let carry = toggle("on");
    let lost_at = acos(0.5) / (PI / 2.0);
    let fall = if carry { 0.0 } else { max(0.0, t - lost_at) };
    actor(38 + (if carry { dx } else { 0.0 }), 67 + 85 * fall * fall, 0, 2, "base", "runner");
}
