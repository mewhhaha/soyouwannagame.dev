namespace outline_lesson;
import stage;
import std;
import math;

export "outline" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let frame = (time * 6) as i64 % 4;
    for j in 7 {
        for i in 10 { tile_image(if (i * 7 + j * 3) % 5 != 0 { 0 } else { 1 }, i * 16, j * 16 - 6, 2); }
    }
    let x = (if hover { px } else { 80 + sin(time * 0.8) * 36 }) - 24;
    let y = (if hover { py } else { 50.0 }) - 24;
    if toggle("on") {
        for delta in [[-4, 0], [4, 0], [0, -4], [0, 4]] {
            image(frame, x + delta[0], y + delta[1], 4, "white");
        }
    }
    image(frame, x, y, 4, "moss");
}
