namespace log_rolling_lesson;
import stage;
import std;
import math;

// The log occupies two cells. A broadside push repeats the same move
// until the next footprint would overlap the rock.
export "log-rolling" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, -0.26 + angle3(), 0.74, 1.02, "#8acfe1", "#fbe9bf", 80, 49, 1);
    shore3(t);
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
            shape3(BLOCK, 31 + j*14, 44 + k*14, 0.6, 13.4, 13.4, 1.3, if j < stop { "#e5ef91" } else { "#92bb50" }, GRAIN);
        }
    }
    for i in 12 { pine3(34 + i*8, 23 + sin(i*1.6)*6, 0, 0.69 + 0.53*scenic_seed(i)); }
    shape3(ROCK, 31 + stop*14, 45, 6, 14, 16, 16, "#72808a", GRAIN, 1.6);
    push3(18 + min(u, 1)*6, 48, 0, -0.9);
    bot3(min(u, 1)*PI, GOLD);
    pop3();
    // A turn through one radian moves a rolling cylinder one radius.
    let x = 31 + 14*u;
    push3(if side { x } else { x + 7 }, if side { 51.0 } else { 44.0 }, 7.6, if side { 0.0 } else { PI/2 }, 0, if side { u*14/6.4 } else { 0.0 });
    rod3(0, -13, 0, 0, 13, 0, 6.4, "#9f532a", GRAIN);
    for j in 14 {
        let a = j*PI/7;
        let v = 6.15*cos(a);
        let w = 6.15*sin(a);
        rod3(v, -12, w, v, 12, w, 0.56, if j%3 == 0 { "#e69240" } else { "#793c2c" });
    }
    for j in 2 {
        let s = j*2 - 1;
        for k in 5 {
            let y = s*(13 + k*0.08);
            rod3(0, y, 0, 0, y + s*0.1, 0, 5.3 - k, if k%2 == 0 { "#ffce7b" } else { "#db8546" });
        }
    }
    pop3();
    finish3();
    round_rect(50, 84, 60, 10, 3, "#214f4b");
    label(if side { "ROLL" } else { "NUDGE" }, 55, 86.5, WHITE, 5);
    label_number(steps, 0, 87, 86, GOLD, 6); label(if steps == 1 { "tile" } else { "tiles" }, 94, 86.5, WHITE, 4.5);
}
