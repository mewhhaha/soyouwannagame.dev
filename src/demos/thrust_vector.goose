namespace thrust_vector_lesson;
import stage;
import std;
import math;

// Rebuild the short flight from the same initial conditions on every seek.
// Orange is the nose. Blue is the velocity left over from earlier thrust.
export "thrust-vector" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    grad_rect(0, 0, 160, 100, "#eb8862", "#fff0a5");
    ell(34, 24, 16, 16, "#fff1c1");
    for j in 18 {
        let x = (scenic_seed(j)*200 + 200 - (t*4)%200)%200 - 20;
        ell(x, 8 + scenic_seed(j + 50)*46, 10 + scenic_seed(j + 40)*18, 1.8, "#fff7cf73");
    }
    for i in 13 {
        let x = i*16 - 15.0;
        tri(x - 22, 84, x, 51 + scenic_seed(i)*28, x + 22, 84, "#8c5157");
    }
    grad_rect(0, 81, 160, 20, "#725264", "#342942");
    for i in 52 {
        let x = scenic_seed(i)*160;
        let y = 82 + scenic_seed(i + 110)*19;
        line_w(x, y, x + sin(t*3 + i)*3 + 4, y, "#ffdf9255", 0.7);
    }
    let steer = if hover { (-150 + px*0.75)*PI/180 } else { number_control("turn", -110)*PI/180 };
    let power = number_control("power", 14);
    var x = 17.0;
    var y = 54.0;
    var vx = 22.0;
    var vy = -11.0;
    var h = 0.0;
    let dtick = 1.0/60;
    // Freeze the last pose briefly so the two directions are easy to compare.
    for i in floor(min(t%3.5, 2.7)*60) as i64 {
        h = steer*ease_in_out(clamp((i - 24)/66.0, 0, 1));
        vx += cos(h)*power*dtick;
        vy += (sin(h)*power + 10)*dtick;
        x += vx*dtick;
        y += vy*dtick;
        if i%4 == 0 { ell(x, y, 0.72, 0.72, "#563346"); }
    }
    line_w(x, y, x + vx*0.44, y + vy*0.44, "#126789", 1.3);
    ell(x + vx*0.44, y + vy*0.44, 1.8, 1.8, "#136486");
    save();
    translate(x, y);
    rotate(h);
    if power > 0 { tri(-5, -1.7, -8 - power*0.5 + sin(t*45), 0, -5, 1.7, "#ff602a"); }
    tri(-8, -2, 9, 0, -8, 2, INK);
    quad(-2, -1, -6, -9, -3, -9, 4, 0, INK);
    quad(-2, 1, -6, 9, -3, 9, 4, 0, INK);
    tri(-9, -5, -5, 0, -9, 1, INK);
    ell(1, -0.5, 3, 1.6, "#317191");
    ell(7, 0, 2, 1.5, "#f44524");
    line_w(10, 0, 17, 0, "#e64021", 1.5);
    restore();
    label("NOSE", 7, 88, "#ff9b60", 5);
    label("VELOCITY", 94, 88, "#8beaff", 5);
}
