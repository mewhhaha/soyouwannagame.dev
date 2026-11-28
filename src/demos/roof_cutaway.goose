namespace roof_cutaway_lesson;
import stage;
import std;
import math;

const fade_seconds = 0.55;
const left = 52.0;
const right = 126.0;
var roof_alpha = 1.0;
var last_time = -1.0;
var last_target = 1.0;
var painted = false;

fn paint_roof() {
    // Composite the tiles once so their seams fade along with the roof.
    buffer_start(160, 100, 1);
    rect(left, 23, right - left, 52, "#53415a");
    for row in 6 {
        let y = 24 + row * 8;
        line(53, y, 124, y, PINK);
        var rx = 59 + (row % 2) * 8;
        while rx < 125 {
            line(rx, y, rx, y + 6, "#94627a");
            rx += 16;
        }
    }
    buffer_end();
}

export "roof-cutaway" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let phase = (time / 4.0) % 2.0;
    let x = if hover { px } else { 20 + 136 * pingpong(phase) };
    let cut = toggle("cut");
    let inside = x >= left && x <= right;
    let target = if cut && inside { 0.0 } else { 1.0 };
    if last_time < 0 || (dt == 0 && time != last_time) {
        // When scrubbing the automatic walk, recover time since the last crossing.
        roof_alpha = target;
        if cut && !hover {
            let entry = if phase < 1 { left } else { right };
            let exit_edge = if phase < 1 { right } else { left };
            let distance = if inside { abs(x - entry) } else { abs(x - exit_edge) };
            let progress = clamp(distance / (34 * fade_seconds), 0.0, 1.0);
            roof_alpha = mix_value(1 - target, target, progress);
        }
    } else if dt == 0 && target != last_target {
        roof_alpha = target;
    } else {
        let step = dt / fade_seconds;
        roof_alpha += clamp(target - roof_alpha, -step, step);
    }
    last_target = target;
    last_time = time;
    tiles();
    rect(left, 23, right - left, 52, "#65475b");
    rect(67, 43, 39, 23, "#956776");
    cabinet(99, 26, 19, 10);
    courier(x, 55, 0, 0, sin(time * 9) * 2);
    if !painted {
        paint_roof();
        painted = true;
    }
    save();
    opacity(roof_alpha);
    buffer_draw(0, 0, W, H);
    restore();
}
