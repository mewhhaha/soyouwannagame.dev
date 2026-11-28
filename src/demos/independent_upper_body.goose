namespace independent_upper_body_lesson;
import stage;
import std;
import math;

// Aim the torso at the target while the boots keep their travel angle.
fn torso_angle(walking: f64, x: f64, y: f64, target_x: f64, target_y: f64, split: bool) -> f64 {
    if split {
        return atan2(target_y - y, target_x - x);
    }
    return walking;
}

export "independent-upper-body" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let x = 80 + 44 * sin(time);
    let walking = if cos(time) >= 0 { 0.0 } else { PI };
    let tx = if hover { px } else { 84.0 };
    let ty = if hover { py } else { 19.0 };
    let facing = torso_angle(walking, x, 65, tx, ty, toggle("split"));
    tiles();
    line(24, 74, 136, 74, MINT, 2, 4);
    let last = (time * 6) as i64;
    for step in max(0, last - 5)..last {
        rect(80 + 44 * sin(step / 6.0), 65 + (if step % 2 == 1 { 6 } else { -6 }), 4, 2, "#648583");
    }
    ring(tx, ty, 4, PINK);
    beam(x, 65, facing, 0.38, 41);
    save();
    translate(x, 65);
    scale(1.6, 1.6);
    courier(0, 0, walking, facing, sin(time * 12) * 3);
    restore();
}
