namespace independent_upper_body_lesson;
import stage;
import std;
import math;

export "independent-upper-body" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let phase = time * 0.55;
    let x = 80 + 36 * sin(phase);
    let tx = if hover { px } else { 84.0 };
    let ty = if hover { py } else { 19.0 };
    let split = toggle("split");
    // The open stance lets either foot lead when the courier changes direction.
    let stance = if split { -PI / 2 } else { -acos(clamp(cos(phase) * 5, -1.0, 1.0)) };
    let facing = if split { atan2(ty - 65, tx - x) } else { stance };
    tiles();
    line(36, 78, 124, 78, MINT, 2, 4);
    for tick in 9 {
        let mark = 44 + 9 * tick;
        line(mark, 77, mark, 79, "#648583");
    }
    ring(tx, ty, 4, PINK);
    beam(x, 65, facing, 0.38, 41);
    save();
    translate(x, 65);
    scale(1.6, 1.6);
    courier(0, 0, 0, facing, (x - 44) / 1.6, stance, if split { 3.75 } else { 7.5 });
    restore();
}
