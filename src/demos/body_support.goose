namespace body_support_lesson;
import stage;
import std;
import math;

// Gravity tests the union of occupied cells. The body translates as one.
export "body-support" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    grad_rect(0, 0, 160, 100, "#5374b3", "#f6d5aa");
    ell(119, 22, 12, 12, "#fff3b7");
    for j in 11 {
        let x = (j*31 + t*3)%210 - 20;
        ell(x, 26 + 7*sin(j*1.5), 16, 2, "#ffffff58");
    }
    for j in 7 { tri(j*34 - 52, 81, j*34, 38 + 14*sin(j*2.4), j*34 + 32, 81, "#726d99"); }
    for j in 2 {
        let x = if j == 0 { 6.0 } else { 114.0 };
        rect(x, 60, 60, 40, "#563952");
        for i in 5 { rect(x + i*12, 60, 10, 25 + 12*scenic_seed(i), "#98585b"); }
        rect(x, 60, 60, 6, "#a8dc67");
        rect(x, 59, 60, 2, "#ffffa0");
    }
    let length = number_control("length", 5) as i64;
    let whole = toggle("whole");
    let time = t%5;
    let moves = min(5.0, time*1.7);
    // Head starts at x=60. Its fifth step reaches the opposite bank.
    var last = 0;
    var supported = true;
    while last < 5 && supported {
        last += 1;
        supported = false;
        for i in (if whole { length } else { 1 }) {
            let below = 60 + (last - i)*12;
            if below < 66 || below >= 114 { supported = true; break; }
        }
    }
    let fall = if supported { 0.0 } else { max(0, time - last/1.7) };
    // Once the shape touches water it floats at the surface.
    let y = 53 + min(30 + sin(fall*5), 95*fall*fall);
    let x = 60 + 12*min(moves, last);
    for i in length {
        let u = x - (length - 1 - i)*12;
        let head = i == length - 1;
        round_rect(u - 6.5, y - 7, 13, 14, 4, "#371d50");
        round_rect(u - 5.7, y - 6.2, 11.4, 12, 3, if head { "#ff9660" } else { "#e85c69" });
        ell(u - 2, y - 3, 2.1, 1.1, "#ffbe8e");
        if head {
            for j in 2 { line_w(u + j*5 - 2, y - 5, u + j*7 - 3, y - 10, INK, 1); ell(u + j*7 - 3, y - 10, 1.6, 1.6, GOLD); }
            ell(u + 2, y, 2.4, 2.9, WHITE);
            ell(u + 3, y, 1.3, 1.8, INK);
        } else { rect(u - 2, y, 4, 2, "#af384d"); }
        if (whole || head) && (u < 66 || u >= 114) && y <= 53 { line_w(u - 5, 60, u + 5, 60, "#05ffca", 1.7); }
    }
    for i in 5 { fir_tree(127 + i*7, 60, 1.0 + 0.2*sin(2.0*i)); }
    grad_rect(0, 86, 160, 14, "#7dcfe3", "#4882b8");
    for i in 32 { ell(i*5, 86 + sin(t*3 + i), 3, 1.5, "#b4edf2"); }
}
