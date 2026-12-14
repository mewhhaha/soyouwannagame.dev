namespace log_rolling_lesson;
import stage;
import std;
import math;

// The log occupies two cells. A broadside push repeats the same move
// until the next footprint would overlap the rock.
export "log-rolling" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    sea_ripples(t);
    islet(80, 52, 68, 39);
    let side = toggle("broadside");
    let stop = number_control("rock", 6) as i64;
    var steps = 0;
    let width = if side { 1 } else { 2 };
    while steps + width < stop {
        steps += 1;
        if !side { break; }
    }
    let u = clamp((t%3.5 - 0.48)*2.65, 0, steps);
    for j in 8 {
        for k in 2 {
            round_rect(24 + j*14, 37 + k*14, 13.3, 13.3, 1.1, if j < stop { "#dfee8c" } else { "#94bb5e" });
        }
    }
    for i in 7 { fir_tree(44 + i*12, 32 + sin(i*1.6)*3, 0.9); }
    let bx = 31 + stop*14;
    ell(bx, 48, 8, 6, "#4c5852");
    tri(bx - 7, 48, bx - 3, 36, bx + 7, 46, "#8d9297");
    tri(bx - 3, 36, bx + 8, 40, bx + 7, 46, "#d1d1b3");
    tiny_bot(19 + min(u, 1)*6, 49 + abs(sin(t*4)), t*8, GOLD);
    let x = 31 + 14*u;
    save();
    translate(x, 44);
    if side { rotate(PI/2); }
    round_rect(-6, -6, 26, 13, 4, "#683a2d");
    round_rect(-6, -5, 25, 9, 3, "#b26937");
    for i in 3 {
        let y = sin(u*PI + i*2.1);
        line_w(-4, y*4, 15, y*4, "#f8af59", 1);
    }
    ell(17, 0, 3.8, 6, "#76432e");
    ell(17, 0, 3, 5, "#ffd484");
    ell(17, 0, 1.4, 2.5, "#b96736");
    restore();
    round_rect(50, 72, 60, 10, 3, "#214f4b");
    label(if side { "ROLL" } else { "NUDGE" }, 55, 74.5, WHITE, 5);
    label_number(steps, 0, 87, 74, GOLD, 6); label(if steps == 1 { "tile" } else { "tiles" }, 94, 74.5, WHITE, 4.5);
}
