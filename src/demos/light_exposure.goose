namespace light_exposure_lesson;
import stage;
import std;
import math;

// Integrate time outside safe water. Replaying a route from the same
// starting value lets the player compare two paths at any point in time.
fn route(u: f64, offset: f64) -> f64, f64 {
    return 10 + 140*u, 64 - offset*sin(PI*u);
}

fn lit(x: f64, y: f64, r: f64) -> bool {
    return hypot(x - 46, y - 32) < r || hypot(x - 113, y - 38) < r;
}

export "light-exposure" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, -0.13 + angle3(), 0.76, 0.98, "#081324", "#294050", 80, 47, 3, 480);
    shape3(BLOCK, 80, 50, -4, 420, 420, 8, "#0a384f", WAVES);
    let radius = number_control("radius", 25);
    let offset = if hover { clamp(70 - py, 0, 43) } else { number_control("bend", 22) };
    for i in 2 {
        let x = 46 + i*67.0;
        let y = 32 + i*6.0;
        light3(x, y, 9, radius*1.35);
        hoop3(x, y, 0.4, radius, 0.37, "#ffdf95", NEON);
        push3(x, y, 0);
        for j in 12 {
            let a = j*2.4;
            shape3(ROCK, 7*cos(a), 5*sin(a), 0, 8, 7, 5 + 6*scenic_seed(j), "#283749", GRAIN, a);
        }
        shape3(DRUM, 0, 0, 9, 7, 7, 17, "#ffdcac", GRAIN);
        shape3(DRUM, 0, 0, 11, 7.2, 7.2, 4, "#bf3733");
        shape3(DRUM, 0, 0, 18, 10, 10, 2, INK);
        shape3(DRUM, 0, 0, 21, 6, 6, 5, "#ffce55", NEON);
        shape3(CONE, 0, 0, 26, 10, 10, 6, "#bf3733");
        for j in 5 {
            let a = j*2*PI/5;
            rod3(3*cos(a), 3*sin(a), 18, 3*cos(a), 3*sin(a), 24, 0.34, INK);
        }
        // A rotating fan of light sweeps the water inside the fixed safe zone.
        let a = t*0.8 + i*PI;
        for j in 8 {
            let b = a + j*0.034;
            rod3(0, 0, 21, radius*cos(b), radius*sin(b), 0.2, 0.17, "#ffcf6a", NEON);
        }
        pop3();
    }
    let trip = (t%7)/7;
    var fear = 22.0;
    for i in 210 {
        let x, y = route(i/210.0, offset);
        let safe = lit(x, y, radius);
        if i < trip*210 { fear = clamp(fear + (if safe { -0.26 } else { 0.48 }), 0, 100); }
        if i%4 == 0 { shape3(BALL, x, y, 0.85, 1.52, 1.52, 1.52, if safe { GOLD } else { PINK }, NEON); }
    }
    let x, y = route(trip, offset);
    light3(x, y, 4, 14);
    push3(x, y, 1 + 0.48*sin(t*5), atan2(-PI*offset*cos(PI*trip), 140), 0.08*sin(t*4));
    shape3(ROCK, 0, 0, 0, 22, 10, 7, "#813a2a", GRAIN);
    shape3(ROUND, 0, 0, 2, 16, 7, 2, "#dc944a", GRAIN);
    shape3(BLOCK, 1, 0, 5, 7, 6, 5, "#fbde97");
    shape3(BLOCK, 1, 0, 6, 7.2, 6.2, 2, GOLD, NEON);
    shape3(BLOCK, 1, 0, 8, 8, 7, 1.5, "#842833");
    shape3(DRUM, -4, 0, 7, 3, 3, 9, INK);
    for j in 16 {
        let p = (t + j/16.0)%1;
        let s = j%2*2 - 1;
        shape3(BALL, -4 - p*23, s*(4 + p*6), -0.55, 3, 1.1, 1.5, "#8cb9c9");
    }
    pop3();
    finish3();
    round_rect(5, 84, 150, 12, 3, "#061524dc");
    label("DREAD", 9, 87, WHITE, 5);
    rect(36, 87, 99, 5, INK); rect(37, 88, fear*0.97, 3, if fear > 60 { RED } else { GOLD });
    label_number(fear, 0, 151, 87, WHITE, 5, 2);
}
