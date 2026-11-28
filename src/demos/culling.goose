namespace culling_lesson;
import stage;
import std;
import math;

export "culling" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let zoom = W / 420;
    let camera = if hover { clamp(px / zoom - 80, 0.0, 260.0) } else { 260 * pingpong(time * 0.22) };
    let left = camera - 8;
    let right = camera + W + 8;
    save();
    translate(0, 14);
    scale(zoom, zoom);
    rect(0, 0, 420, 150, "#2a2d60");
    rect(camera, 0, W, 150, SKY_BG);
    world(110, left, right);
    actor(camera + 80, 110, walk(time), 2, "base", "director");
    restore();
    box(camera * zoom, 14, W * zoom, 150 * zoom, MAG);
    for x, i in [30, 95, 150, 215, 262, 330, 395] {
        rect(50 + i * 9, 84, 6, 6, if x > left && x < right { MOSS } else { LINE });
    }
}
