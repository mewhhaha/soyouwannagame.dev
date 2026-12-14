namespace orbital_beat_lesson;
import stage;
import std;
import math;

// One straight beat is a half turn. A smaller sweep takes proportionally
// less time when angular speed is constant.
export "orbital-beat" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, -0.09, 1.06 + angle3(), 1.15, "#191532", "#30205b", 80, 50, 1, 345);
    stars3(t);
    let sweep = number_control("sweep", 120)*PI/180;
    let bpm = number_control("bpm", 84);
    // A sweep of PI radians takes 60/bpm seconds.
    let span = 60*sweep/(PI*bpm);
    let phase = (t%span)/span;
    let a = PI + sweep*phase;
    let end = PI + sweep;
    shape3(DRUM, 80, 48, -7, 84, 84, 6, "#46375a", METAL);
    shape3(DRUM, 80, 48, -4, 80, 80, 2, "#191938", GRAIN);
    hoop3(80, 48, -2.8, 39, 0.55, GOLD, METAL);
    hoop3(80, 48, -2.5, 24, 0.37, "#835c68", METAL);
    for j in 72 {
        let u = j*PI/36;
        let outer = if j%3 == 0 { 38.0 } else { 35.6 };
        rod3(80 + 34*cos(u), 48 + 34*sin(u), -2.6, 80 + outer*cos(u), 48 + outer*sin(u), -2.6, 0.45, GOLD, METAL);
        let v = min(end, PI + (j + 1)*PI/36);
        if u + PI < end {
            rod3(80 - 32*cos(u), 48 - 32*sin(u), 0, 80 + 32*cos(v), 48 + 32*sin(v), 0, 0.6, "#ff9251", NEON);
        }
    }
    hoop3(80 + 32*cos(end), 48 + 32*sin(end), 1, 6 + 3*(1 - phase), 0.63, WHITE, NEON);
    hoop3(48, 48, 1, 5, 0.42, "#fb674d", NEON);
    rod3(80, 48, 2, 80 + 32*cos(a), 48 + 32*sin(a), 2, 0.7, GOLD, METAL);
    for i in 23 {
        let u = max(PI, a - i*0.05);
        let r = 6 - i*0.26;
        shape3(BALL, 80 + 32*cos(u), 48 + 32*sin(u), 2, r, r, r, "#ff571b", NEON);
    }
    shape3(BALL, 80, 48, 3, 15, 15, 15, "#48abff", PLANET);
    shape3(BALL, 80 + 32*cos(a), 48 + 32*sin(a), 3, 10, 10, 10, "#ff7839", PLANET);
    finish3();
    label_number(span*1000, 0, 7, 9, WHITE, 8);
    label("ms", 7, 19, GOLD, 5);
    rect(30, 90, 100, 2, "#493c67");
    rect(30, 90, phase*100, 2, "#ff9a50");
}
