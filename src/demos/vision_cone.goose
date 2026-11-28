namespace vision_cone_lesson;
import stage;
import std;
import math;

fn room() {
    tiles();
    cabinet(23, 20, 20, 12);
    cabinet(94, 32, 18, 10);
    cabinet(78, 74, 23, 12);
}

export "vision-cone" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let aim = if hover { atan2(py - 52.0, px - 55.0) } else { sin(time * 0.9) * 0.85 };
    // The static room remains visible outside the cone.
    room();
    rect(0, 0, W, H, "rgba(10,12,28,0.42)");
    save();
    clip_sector(55, 52, aim, number_control("width", 66) * PI / 180.0, 68);
    room();
    let phase = time * 0.65;
    let facing = atan2(24 * cos(phase), -12 * sin(phase));
    courier(92 + 12 * cos(phase), 52 + 24 * sin(phase), facing, facing, sin(time * 7));
    restore();
    courier(55, 52, aim, aim);
}
