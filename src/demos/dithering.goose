namespace dithering_lesson;
import stage;
import std;
import math;

var painted = false;

export "dithering" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !painted {
        let bayer = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
        buffer_start(160, 100, 1);
        for row in 50 {
            for col in 80 {
                let value = col / 80.0;
                let threshold = if row < 25 { 0.5 } else { (bayer[(row % 4) * 4 + col % 4] + 0.5) / 16 };
                rect(col * 2, row * 2, 2, 2, if value > threshold { SUN } else { "#3a2a7a" });
            }
        }
        buffer_end();
        painted = true;
    }
    buffer_draw(0, 0, W, H);
    rect(0, 49, W, 2, INK);
    rect(floor(px + 0.5), 0, 1, H, MAG);
}
