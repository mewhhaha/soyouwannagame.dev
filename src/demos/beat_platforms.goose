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
    scene3(t, 0.055, 1.89 + angle3()*0.65, 0.97, "#200e49", "#b14179", 80, 50, 0, 345);
    skyline3(t, true);
    shape3(BLOCK, 80, 93, -20, 270, 9, 125, "#150f2d");
    for j in 20 {
        let x = j*12 - 35;
        rod3(x, 88, -85, x, 88, 42, 0.34, "#ab4caf", NEON);
        rod3(-35, 88, j*8 - 80, 200, 88, j*8 - 80, 0.3, "#63357c", NEON);
    }
    for i in 7 {
        let u = (beats + 8 - i*offset)%2;
        let height = 0.5 + 0.5*cos(PI*u);
        let y = 67 - 29*height;
        let x = 14 + i*22.0;
        let c = if u < 1 { "#ff9f3f" } else { "#5cffff" };
        shape3(BLOCK, x, y + 4, 0, 19, 8, 18, "#242343", METAL);
        shape3(BLOCK, x, y + 0.9, 0, 19.5, 2.2, 18.5, c, NEON);
        for k in 4 { shape3(BLOCK, x - 6 + k*4, y + 5, 9, 2, 1, 0.5, c, NEON); }
        rod3(x, y + 7, 0, x, 88, 0, 3, "#4c4886", METAL);
        if i == 3 {
            push3(x, y, 0, 0, PI/2);
            bot3(0, WHITE);
            pop3();
        }
    }
    finish3();
    round_rect(31, 7, 98, 12, 5, "#160e33bd");
    for j in 8 {
        let lit = floor(beats)%8 == j;
        let radius = if lit { 4.0 } else { 1.8 };
        ell(38 + j*12, 13, radius, radius, if lit { WHITE } else { "#ff948c" });
    }
}
