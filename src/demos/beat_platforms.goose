namespace beat_platforms_lesson;
import stage;
import std;
import math;

// All bridges read one beat clock. A phase offset delays a bridge
// without starting another timer that could drift out of step.
export "beat-platforms" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let beats = t*number_control("bpm", 100)/60;
    let offset = number_control("offset", 0.5);
    let frac = beats%1;
    grad_rect(0, 0, 160, 100, "#1b1044", "#683575");
    ell(80, 46, 26 + 4*(1 - frac), 26 + 4*(1 - frac), "#ff684f");
    for i in 10 { rect(44, 40 + i*3.4, 72, 0.5 + i*0.19, "#542961"); }
    for j in 17 {
        let x = j*10.0;
        let h = 8 + scenic_seed(j)*24;
        rect(x, 75 - h, 9, h, "#241339");
        for i in 6 { rect(x + 2, 74 - h + i*3, 2, 1, "#f6a26b"); }
    }
    rect(0, 74, 160, 26, "#100e2e");
    for j in 16 { line_w(j*12 - 16, 100, 80 + (j*12 - 96)*0.35, 74, "#4c296b", 0.55); }
    for j in 4 { rect(0, 74 + 1.6*j*j, 160, 0.45, "#583276"); }
    for i in 7 {
        let u = (beats + 8 - i*offset)%2;
        let height = 0.5 + 0.5*cos(PI*u);
        let y = 67 - 29*height;
        let x = 4 + i*22.0;
        rect(x, y, 19, 7, INK);
        rect(x, y, 19, 3, if u < 1 { "#ffad4f" } else { "#65eaff" });
        for k in 4 { rect(x + 3 + k*4, y + 4, 2, 1.2, "#ffffff99"); }
        if i == 3 { tiny_bot(x + 9, y, 0, WHITE); }
    }
    for j in 8 {
        let lit = floor(beats)%8 == j;
        let radius = if lit { 4.0 } else { 1.8 };
        ell(38 + j*12, 13, radius, radius, if lit { WHITE } else { "#ff948c" });
    }
}
