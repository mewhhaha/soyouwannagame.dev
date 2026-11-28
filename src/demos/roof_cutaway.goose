namespace roof_cutaway_lesson;
import stage;
import std;
import math;

// Hide the roof while the courier is inside the room.
fn show_roof(x: f64, enabled: bool) -> bool {
    let inside = x >= 52.0 && x <= 126.0;
    return !inside || !enabled;
}

export "roof-cutaway" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let x = if hover { px } else { 75 + 59 * sin(time * 0.85) };
    tiles();
    rect(52, 23, 74, 52, "#65475b");
    rect(67, 43, 39, 23, "#956776");
    cabinet(99, 26, 19, 10);
    courier(x, 55, 0, 0, sin(time * 9) * 2);
    if show_roof(x, toggle("cut")) {
        rect(52, 23, 74, 52, "#53415a");
        for row in 6 {
            let y = 24 + row * 8;
            line(53, y, 124, y, PINK);
            var rx = 59 + (row % 2) * 8;
            while rx < 125 {
                line(rx, y, rx, y + 6, "#94627a");
                rx += 16;
            }
        }
    }
}
