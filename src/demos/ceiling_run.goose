namespace ceiling_run_lesson;
import stage;
import std;
import math;

// Integrate a constant loss of speed along the ceiling. At zero speed
// contact breaks and gravity takes over.
export "ceiling-run" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    grad_rect(0, 0, 160, 100, "#45366f", "#fd9367");
    ell(115, 59, 23, 23, "#ffe7a4");
    for i in 22 {
        let x = i*8.0;
        let y = 53 + scenic_seed(i)*26;
        rect(x, y, 9, 100 - y, "#593858");
        for j in 4 { rect(x + 2, y + 4 + j*5, 4, 1.3, "#fdb67e80"); }
    }
    for i in 11 {
        let x = i*15.0;
        rect(x, 0, 15, 17, INK);
        tri(x, 16, x + 6, 21 + scenic_seed(i)*11, x + 10, 16, INK);
        rect(x, 16, 15, 2, "#f8aa66");
    }
    rect(136, 30, 24, 70, INK);
    rect(136, 29, 24, 2, GOLD);
    let loss = number_control("loss", 22);
    let start = number_control("speed", 70);
    let age = t%4.5;
    let stop = start/loss;
    let time = min(age, stop);
    let x = 15 + start*time - 0.5*loss*time*time;
    let reached = x >= 139;
    let y = 18 + 70*max(0, age - stop)*max(0, age - stop);
    for j in 24 {
        let u = 15 + j*5.0;
        let swept = u < x;
        let drift = max(0, x - u)*0.4;
        if !swept || drift < 13 {
            let v = 20 + scenic_seed(j)*4 + drift;
            ell(u + sin(j*3.1)*drift*0.4, v, 2.4 - drift*0.1, 1.8, if swept { WHITE } else { "#dc9474" });
        }
    }
    save(); translate(min(x, 145), if reached { 29.0 } else { y });
    if !reached { scale(1, -1); }
    tiny_bot(0, 0, x*0.5, MINT);
    restore();
    round_rect(8, 81, 120, 12, 4, INK);
    label(if reached { "ACROSS" } else { if time >= stop { "FALL" } else { "SPEED" } }, 13, 84.5, WHITE, 4.6);
    rect(41, 85, 80, 4, "#3d365c");
    rect(41, 85, max(0, start - loss*time)*0.8, 4, if reached { MINT } else { GOLD });
}
