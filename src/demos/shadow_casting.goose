namespace shadow_casting_lesson;
import stage;
import std;
import math;

export "shadow-casting" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let blocks = [[38, 22, 18, 18], [100, 16, 14, 28], [66, 62, 30, 12], [24, 64, 12, 12], [126, 62, 14, 14]];
    lit_floor(px, py);
    for b in blocks {
        cast_shadow(b[0], b[1], b[2], b[3], px, py, "rgba(14,15,38,.82)");
    }
    for b in blocks {
        draw_block(b[0], b[1], b[2], b[3]);
    }
    lamp(px, py);
}
