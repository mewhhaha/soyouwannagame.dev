namespace trail_lesson;
import stage;
import std;
import math;

var history: f64[2][16] = [[0.0, 0.0];16];
var next = 0;
var count = 0;
fn sample(t: f64, hover: bool, x: f64, y: f64) {
    history[next] = if hover { [x, y] } else { [80 + cos(t * 2) * 54, 50 + sin(t * 3.1) * 30] };
    next = (next + 1) % 16;
    count = min(count + 1, 16);
}

export "trail" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    artwork("draft");
    if dt > 0 {
        sample(time, hover, px, py);
    }
    else if count == 0 {
        for i in 16 {
            sample(time - (16 - i) * 0.016, hover, px, py);
        }
    }
    for i in count {
        let p = history[(next - count + i + 16) % 16];
        let k = i / (count as f64);
        opacity(k * 0.7);
        rect(p[0] - 2 - k * 3, p[1] - 2 - k * 3, 4 + k * 6, 4 + k * 6, if k > 0.6 { SUN } else { MAG });
    }
    opacity(1);
    let latest = history[(next + 15) % 16];
    image(0, latest[0] - 6, latest[1] - 6, 1, "base", "runner");
}
