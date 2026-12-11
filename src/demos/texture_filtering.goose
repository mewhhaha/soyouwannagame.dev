namespace texture_filtering_lesson;
import stage;
import std;
import math;

export "texture-filtering" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    artwork("draft");
    let frame = (time * 3) as i64 % 4;
    image(frame, 10, 18, 5, "base", "climber");
    label("NEAREST", 40, 83, MINT, 5, 1);
    label("LINEAR", 120, 83, SUN, 5, 1);
    smooth(true);
    image(frame, 90, 18, 5, "base", "climber");
    smooth(false);
    line(80.5, 8, 80.5, 92, LINE, 2, 2);
}
