namespace autotile_lesson;
import stage;
import std;
import math;

export "autotile" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let enabled = toggle("on");
    let t = time * 0.6;
    draw_image("bg/windmill.webp");
    rect(0, 0, W, H, "rgba(26,43,55,0.43)");
    for i in 20 {
        var height = 4 + 2 * sin(i * 0.6 + t) + 1.5 * sin(i * 0.23 - t * 0.7);
        if hover {
            height += max(0.0, 4.0 - abs(i - px / 8.0)) * (1 - py / H) * 2;
        }
        let rows = clamp(floor(height + 0.5), 1.0, 11.0) as i64;
        for j in rows {
            let kind = if enabled && j == rows - 1 { 0 } else { 1 };
            tile_image(kind, i * 8, H - 8 - j * 8, 1);
        }
    }
}
