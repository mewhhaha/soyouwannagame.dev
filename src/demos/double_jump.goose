namespace double_jump_lesson;
import stage;
import std;
import math;

// The second impulse resets upward velocity at the current height.
fn double_jump_height(time: f64, second: f64, enabled: bool) -> f64 {
    let speed = 108.0;
    let gravity = 195.0;
    if enabled && time >= second {
        let elapsed = time - second;
        let initial_height = speed * second - gravity * second * second / 2.0;
        return initial_height + speed * elapsed - gravity * elapsed * elapsed / 2.0;
    }
    return speed * time - gravity * time * time / 2.0;
}

export "double-jump" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    artwork("cave");
    let t = time % 2.6;
    let second = 0.65;
    let enabled = toggle("on");
    let x = 19 + 49 * t;
    var feet = 83 - double_jump_height(t, second, enabled);
    if enabled && t >= second && x >= 86 {
        feet = min(59.0, feet);
    }
    ledge(0, 83, 43, 17);
    ledge(86, 59, 74, 41);
    signal_jump(t < 0.1 || (t >= second && t < second + 0.1));
    let since_launch = if enabled && t >= second { t - second } else { t };
    let pose = if enabled && x >= 86 && feet == 59 { walk(t) } else { air_pose(108 - 195 * since_launch) };
    actor(x, feet, pose, 2, "base", "runner");
}
