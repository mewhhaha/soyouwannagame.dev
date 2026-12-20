namespace autotile_lesson;
import stage;
import std;
import math;

export "autotile" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let enabled = toggle("on");
    let t = time * 0.6;
    draw_image("bg/windmill.webp");
    rect(0, 0, W, H, "rgba(26,43,55,0.43)");
    var tops: i64[22] = [0; 22];
    for i in 20 {
        var height = 4 + 2*sin(i*0.6 + t) + 1.5*sin(i*0.23 - t*0.7);
        if hover { height += max(0.0, 4.0 - abs(i - px/8.0))*(1 - py/H)*2; }
        tops[i + 1] = clamp(floor(height + 0.5), 1.0, 11.0) as i64;
    }
    // A one-column border of empty cells also exposes the outer edges.
    for i in 20 {
        let x = i*8.0;
        for j in tops[i + 1] {
            let y = H - 8 - j*8;
            let cap = enabled && j + 1 == tops[i + 1];
            let sheet = if cap { "expedition/turf.webp" } else { "expedition/stone.webp" };
            draw_frame(sheet, i%2, if cap { 0 } else { j%2 }, 2, 2, x, y, 8, 8);
            if !enabled { continue; }
            if cap {
                draw_image("expedition/sedge.svg", x - 1, y - 2, 10, 4);
                if i%5 == 1 {
                    line_w(x + 4, y, x + 4, y - 5, "#301931", 1.3);
                    fire_frame(x + 4, y - 7, 11, time*12 + i, false);
                }
            }
            if j >= tops[i] { rect(x, y, 0.6, 8, "#ffe8acaa"); }
            if j >= tops[i + 2] { grad_rect(x + 5, y, 3, 8, "#140f2600", "#100a23df", true); }
        }
    }
}
