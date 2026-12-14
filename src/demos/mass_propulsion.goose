namespace mass_propulsion_lesson;
import stage;
import std;
import math;

// A pulse splits off a fixed fraction. Momentum before and after the
// split must agree, so recoil depends on the expelled mass.
fn cell(x: f64, y: f64, r: f64, c: const u8[:], t: f64, z: f64 = 0) {
    shape3(BALL, x, y, z, 2*r, 2*r, 2*r, c, CELL);
    for j in 11 {
        let a = j*2.4 + t*0.44;
        let u = r*(0.6 + 0.25*sin(t*0.63 + j));
        let v = sqrt(r*r - u*u);
        shape3(BALL, x + u*cos(a), y + u*sin(a), z + v, 0.13*r, 0.13*r, 0.13*r, c, NEON);
    }
}

export "mass-propulsion" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, 0, 1.46 + angle3(), 1, "#110b28", "#052c4d", 80, 50, 0, 640);
    stars3(t);
    for j in 9 {
        let y = if j%2 == 0 { 14 + 6*sin(t + j) } else { 88 + 4*cos(t + j) };
        cell(scenic_seed(j)*160, y, 3 + scenic_seed(j + 14)*8, "#673889", t, -28);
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
    finish3();
    round_rect(x - 7, 45, 14, 10, 4, "#0c1537cc");
    label_number(mass*100, 0, x, 47, WHITE, 6, 1);
    round_rect(4, 4, 23, 8, 2, "#10152cce");
    label("MASS %", 7, 6, MINT, 4);
    label("SPEED", 117, 6, MINT, 4);
    label_number(speed, 1, 138, 5, WHITE, 5);
}
