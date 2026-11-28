namespace draw_order_lesson;
import stage;
import std;
import math;

export "draw-order" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    artwork("draft");
    let offset = (time / 1.4) as i64 % 3;
    for layer in 3 {
        let i = (layer + offset) % 3;
        let x = 38 + i * 20;
        let y = 20 + i * 13;
        rect(x + 3, y + 3, 46, 34, "rgba(14,15,38,.5)");
        rect(x, y, 46, 34, match i { 0 => SUN, 1 => MOSS, _ => SKY });
        artwork(match i { 0 => "coast", 1 => "reef", _ => "valley" }, x + 2, y + 2, 42, 26);
        box(x, y, 46, 34, INK);
        for p in 0..layer + 1 {
            rect(x + 4 + p * 6, y + 29, 3, 3, INK);
        }
    }
}
