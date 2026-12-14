namespace thrust_vector_lesson;
import stage;
import std;
import math;

// Rebuild the short flight from the same initial conditions on every seek.
// Orange is the nose. Blue is the velocity left over from earlier thrust.
export "thrust-vector" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, 0, 1.78 + angle3()*0.7, 0.95, "#ee7758", "#ffe79c", 80, 50, 0, 470);
    shape3(BALL, 46, 45, -84, 38, 38, 38, "#ffdc90", NEON);
    for j in 19 {
        let x = (scenic_seed(j)*250 + 250 - (t*5)%250)%250 - 45;
        if j < 8 {
            let y = 18 + scenic_seed(j + 50)*46;
            for k in 6 {
                shape3(BALL, x + 5*k, y - 2*sin(k*0.6), -66, 16, 2 + 5*sin(k*0.6), 8, "#ffeab8", GHOST);
            }
        }
        shape3(CONE, j*16 - 65, 95, -56, 63, 38, 36 + scenic_seed(j)*51, "#914752", GRAIN, 0, PI/2);
    }
    shape3(BLOCK, 80, 97, 0, 280, 20, 155, "#643d62", WAVES);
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
        if i%4 == 0 { shape3(BALL, x, y, 0, 1.28, 1.28, 1.28, "#4b2948", GHOST); }
    }
    // Bank into the turn around the fuselage axis.
    push3(x, y, 0, h, 0.65 + 0.33*sin(t*2), 0, 1.12);
    shape3(BALL, 0, 0, 0, 19, 4.7, 4.7, "#345579", METAL);
    shape3(BALL, 2, 0, 1.45, 7, 3.7, 3, "#66d8eb", METAL);
    shape3(BALL, 7, 0, 0, 5, 4, 4, "#ed4620");
    for j in 2 {
        let s = j*2 - 1;
        shape3(BLOCK, -1.7, s*5, 0, 4.6, 11, 0.74, "#2c3958", METAL, s*0.42);
        shape3(BLOCK, -3.9, s*10, 0, 4.5, 1.5, 0.8, "#ff5028", 0, s*0.42);
        shape3(BLOCK, -7.2, s*2.65, 0, 2.4, 6, 0.8, "#28334f", 0, s*0.33);
    }
    shape3(WEDGE, -7, 0, 2, 5, 7, 0.76, "#e63b26", 0, 0, PI/2);
    if power > 0 {
        shape3(CONE, -8 - power*0.32, 0, 0, 3, 3, power*0.62 + 2 + sin(t*43), "#ff8624", NEON, 0, 0, -PI/2);
    }
    pop3();
    rod3(x, y, 7, x + vx*0.45, y + vy*0.45, 7, 0.73, "#04789c", GHOST);
    shape3(BALL, x + vx*0.45, y + vy*0.45, 7, 3.8, 3.8, 3.8, "#006587", GHOST);
    rod3(x + cos(h)*12, y + sin(h)*12, 2, x + cos(h)*20, y + sin(h)*20, 2, 0.9, "#ec3d18", GHOST);
    finish3();
    round_rect(4, 85, 144, 11, 3, "#231832d9");
    label("NOSE", 7, 88, "#ff9b60", 5);
    label("VELOCITY", 94, 88, "#8beaff", 5);
}
