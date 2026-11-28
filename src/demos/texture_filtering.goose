namespace texture_filtering_lesson;
import stage;
import std;
import math;

export "texture-filtering" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    artwork("draft");
    let frame = (time * 3) as i64 % 4;
    image(frame, 10, 20, 5);
    smooth(true);
    image(frame, 90, 20, 5);
    smooth(false);
    line(80.5, 8, 80.5, 92, LINE, 2, 2);
}
