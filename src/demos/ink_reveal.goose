namespace ink_reveal_lesson;
import stage;
import std;
import math;

export "ink-reveal" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, -0.28 + angle3(), 0.45, 1.42, "#fff9ec", "#fff9ec", 0, 0, 17, 235);
    let radius = number_control("size", 15);
    let count = number_control("drops", 8) as i64;
    let progress = (t*2.7)%(count + 3);
    let X = [22.0, -24, 0, -12, 28, 14, -26, 22, -36, 38, -14, 48, 4, -43];
    let Y = [24.0, 12, 6, 19, -6, 9, 31, 34, 2, 18, -6, 1, 18, 4];
    let total = min(count, 1 + floor(progress) as i64);
    // Place spherical splashes in world space. Intersect the pointer ray with the facade.
    for i in total {
        let x = if i == 0 && hover { pick3(0, px, py, 6, true) } else { X[i] };
        let z = if i == 0 && hover { pick3(2, px, py, 6, true) } else { Y[i] };
        drop3(x, 6, z, radius);
    }
    shape3(BLOCK, 0, 0, -2, 380, 390, 4, "#475e93", PAINT);
    for j in 2 {
        let x = j*44 - 22;
        shape3(DRUM, x, 0, 14, 17, 17, 28, "#233566", PAINT);
        shape3(DRUM, x, 0, 28, 20, 20, 3, "#15152f", PAINT);
        shape3(CONE, x, 0, 37, 21, 21, 17, "#1b1641", PAINT);
        shape3(BLOCK, x, 8, 20, 3, 1.8, 7, "#090721", PAINT);
        for k in 7 {
            shape3(DRUM, x, 0, 2 + k*3.8, 17.4, 17.4, 0.4, "#1d2241", PAINT);
        }
        shape3(BLOCK, (j*2 - 1)*12, 0, 9, 14, 10, 18, "#232549", PAINT);
    }
    // A real opening under the arch lets the painted courtyard show through.
    for i in 20 {
        let x = i*0.5 - 4.75;
        let h = 7 + sqrt(25 - x*x);
        shape3(BLOCK, x, 0, (18 + h)*0.5, 0.52, 10, 18 - h, "#19193a", PAINT);
    }
    for i in 10 { shape3(BLOCK, i*3 - 13.5, 3, 19, 1.85, 4, 3, "#15152d", PAINT); }
    finish3();
    label("INK", 6, 6, INK, 4);
    label_number(total, 0, 6, 12, "#be4631", 8);
}
