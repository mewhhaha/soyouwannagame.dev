namespace blob_shadow_lesson;
import stage;
import std;
import math;

export "blob-shadow" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    artwork("hall", 0, 0, W, 99);
    ground(62);
    let height = if hover { clamp(78.0 - py, 0.0, 44.0) } else { abs(sin(time * 2)) * 40 };
    let size = 1 - height / 70;
    opacity(0.35 + 0.4 * size);
    ell(80, 80, 17 * size, 4.5 * size, INK);
    opacity(1);
    actor(80, 81 - height, if height < 2 { LAND } else if hover { TUCK } else { air_pose(sin(time * 2) * cos(time * 2) * 160) }, 3);
}
