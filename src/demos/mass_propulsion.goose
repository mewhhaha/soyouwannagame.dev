namespace mass_propulsion_lesson;
import stage;
import std;
import math;

// A pulse splits off a fixed fraction. Momentum before and after the
// split must agree, so recoil depends on the expelled mass.
fn cell(x: f64, y: f64, r: f64, c: const u8[:], t: f64) {
    radial_glow(x, y, r*1.6, c, "#00000000");
    ell(x, y, r, r, "#103056c0");
    ring_w(x, y, r, c, 0.65);
    for i in 9 {
        let a = i*2.4 + t*0.44;
        let q = (0.26 + 0.5*scenic_seed(i))*r;
        ell(x + q*cos(a), y + q*sin(a), r*0.075, r*0.075, c);
    }
    arc_stroke(x, y, r*0.88, 3.8, 5.1, "#e2ffffaa", 0.6);
}

export "mass-propulsion" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    grad_rect(0, 0, 160, 100, "#110b28", "#052c4d");
    stage_stars(t);
    for j in 9 {
        let y = if j%2 == 0 { 14 + 6*sin(t + j) } else { 88 + 4*cos(t + j) };
        cell(scenic_seed(j)*160, y, 3 + scenic_seed(j + 14)*10, "#9555c780", t);
    }
    let age = t%4;
    let f = number_control("share", 12)/100;
    let pulses = number_control("pulses", 4) as i64;
    var mass = 1.0;
    var speed = 0.0;
    var x = 42.0;
    for i in pulses {
        let since = age - i*0.56;
        if since < 0 { break; }
        let drop = mass*f;
        let exhaust = speed - 34;
        cell(x + since*exhaust, 50, 21*sqrt(drop), PINK, t);
        mass -= drop;
        speed += 34*drop/mass;
        x += speed*(if i == pulses - 1 { since } else { min(0.56, since) });
    }
    cell(x, 50, 21*sqrt(mass), "#69ebff", t);
    label_number(mass*100, 0, x, 47, WHITE, 6, 1);
    label("MASS %", 7, 6, MINT, 4);
    label("SPEED", 117, 6, MINT, 4);
    label_number(speed, 1, 138, 5, WHITE, 5);
}
