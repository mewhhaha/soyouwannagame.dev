namespace variable_jump_height_lesson;
import stage;
import std;
import math;

// Releasing jump caps the remaining upward speed.
fn held_jump_height(time: f64, release: f64) -> f64 {
    let speed = 145.0;
    let gravity = 205.0;
    let held = min(time, release);
    let height = speed * held - gravity * held * held / 2.0;
    let after = time - held;
    let cut_speed = min(speed - gravity * release, 36.0);
    return height + cut_speed * after - gravity * after * after / 2.0;
}

export "variable-jump-height" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    artwork("valley");
    let t = time % 2.0;
    let release = number_control("hold", 180) / 1000.0;
    ledge(0, 83, 160, 17);
    signal_jump(t < release);
    let height = held_jump_height(t, release);
    let velocity = if t <= release { 145 - 205 * t } else { min(145 - 205 * release, 36.0) - 205 * (t - release) };
    actor(28 + 49 * t, 83 - max(0.0, height), if height > 0 { air_pose(velocity) } else { walk(t) }, 2, "base", "runner");
}
