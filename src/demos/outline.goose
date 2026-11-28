namespace outline_lesson;
import stage;
import std;
import math;

export "outline" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let frame = (time * 6) as i64 % 4;
    artwork("clearing");
    let x = (if hover { px } else { 80 + sin(time * 0.8) * 36 }) - 24;
    let y = (if hover { py } else { 50.0 }) - 24;
    if toggle("on") {
        for delta in [[-4, 0], [4, 0], [0, -4], [0, 4]] {
            image(frame, x + delta[0], y + delta[1], 4, "white");
        }
    }
    image(frame, x, y, 4, "moss");
}
