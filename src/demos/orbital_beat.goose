namespace orbital_beat_lesson;
import stage;
import std;
import math;

// One straight beat is a half turn. A smaller sweep takes proportionally
// less time when angular speed is constant.
export "orbital-beat" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    grad_rect(0, 0, 160, 100, "#241530", "#0c1640", true);
    stage_stars(t);
    let sweep = number_control("sweep", 120)*PI/180;
    let bpm = number_control("bpm", 84);
    // A sweep of PI radians takes 60/bpm seconds.
    let span = 60*sweep/(PI*bpm);
    let phase = (t%span)/span;
    let a = PI + sweep*phase;
    let end = PI + sweep;
    radial_glow(80, 48, 53, "#3a60c160", "#110f3700");
    ring_w(80, 48, 32, "#ffffff28", 0.65);
    for j in 24 {
        let u = j*PI/12;
        line_w(80 + 34*cos(u), 48 + 34*sin(u), 80 + 36*cos(u), 48 + 36*sin(u), "#c9dded77", 0.6);
    }
    arc_stroke(80, 48, 32, PI, end, "#e5825c", 1);
    let x = 80 + 32*cos(end);
    let y = 48 + 32*sin(end);
    ring_w(x, y, 6 + 3*(1 - phase), WHITE, 1);
    ring_w(48, 48, 5, "#f78279", 0.8);
    line_w(80, 48, 80 + 32*cos(a), 48 + 32*sin(a), "#ffc998", 0.7, 1, 2);
    for i in 23 {
        let u = max(PI, a - i*0.05);
        ell(80 + 32*cos(u), 48 + 32*sin(u), 3.7 - i*0.15, 3.7 - i*0.15, "#ff693536");
    }
    radial_glow(80, 48, 17, "#4186ff", "#00000000");
    ell(80, 48, 6, 6, "#74e6ff");
    ell(78, 46, 2, 2, WHITE);
    let rx = 80 + 32*cos(a);
    let ry = 48 + 32*sin(a);
    radial_glow(rx, ry, 14, "#fe5416", "#00000000");
    ell(rx, ry, 5, 5, "#ffa34d");
    ell(rx - 1, ry - 1, 2, 2, WHITE);
    label_number(span*1000, 0, 7, 9, WHITE, 8);
    label("ms", 7, 19, GOLD, 5);
    rect(30, 90, 100, 2, "#493c67");
    rect(30, 90, phase*100, 2, "#ff9a50");
}
