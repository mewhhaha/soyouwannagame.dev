namespace bloom_lesson;
import stage;
import std;
import math;

fn emitters() {
    for x, i in [26, 80, 134] { rect(x - 3, 34, 7, 8, if i == 1 { MAG } else { SUN }); }
    rect(118, 10, 8, 8, WHITE);
}

export "bloom" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    artwork("hall", 0, 0, W, 125);
    for i in 16 {
        rect((i * 47) % 160, (i * 29) % 56, 1, 1, WHITE);
    }
    ground();
    if toggle("on") {
        // Downsample bright pixels, then blend enlarged copies into the scene.
        buffer_start(40, 25, 0.25);
        emitters();
        buffer_end();
        save();
        smooth(true);
        additive(true);
        opacity(0.85 + sin(time * 5) * 0.1);
        buffer_draw(-6, -6, W + 12, H + 12);
        buffer_draw(-18, -14, W + 36, H + 28);
        restore();
    }
    for x in [26, 80, 134] {
        rect(x, 42, 1, GY - 42, STONE2);
    }
    emitters();
    actor(54, GY, walk(time));
}
