namespace shared_input_lesson;
import stage;
import std;
import math;

// Both bodies consume the same displacements. Resolve a wall for each
// body separately. Lost motion stays lost after the input reverses.
export "shared-input" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, -0.06, 1.74 + angle3()*0.64, 0.96, "#101a32", "#355972", 80, 50, 0, 485);
    shape3(BLOCK, 80, 50, -23, 255, 170, 9, "#15273e", GRAIN);
    for j in 14 {
        let x = j*15 - 16;
        shape3(BLOCK, x, 52, -16, 11, 113, 4, "#25405b", METAL);
        rod3(x - 6, -10, -12, x - 6, 110, -12, 1.4, "#394a62", METAL);
        for k in 2 {
            shape3(ROUND, x, 11 + 42*k, -13, 7, 1.5, 3, "#8ac9fd", NEON);
            shape3(BLOCK, x, 28 + k*39, -14, 8, 12, 1, "#10182b");
        }
    }
    let barrier = number_control("wall", 87);
    let separate = toggle("local");
    let time = t%5;
    let right = min(80, time*40);
    let back = clamp((time - 2.5)*30, 0, 46);
    var lit = 0;
    for i in 2 {
        let y = 42.0 + i*39;
        let limit = if i == 0 || !separate { barrier - 6 } else { 140.0 };
        let x = max(7, min(limit, 26 + right) - back);
        let plate = if i == 0 { 35.0 } else { 60.0 };
        let on = abs(x - plate) <= 5;
        if on { lit += 1; }
        let tint = if i == 0 { GOLD } else { MINT };
        shape3(BLOCK, 80, y + 4, 0, 206, 8, 25, INK);
        for j in 23 {
            shape3(BLOCK, j*8 - 8, y + 0.92, 0, 7.6, 2.1, 25.3, "#748897", METAL);
            shape3(BLOCK, j*8 - 8, y + 5, 12.5, 5, 1, 0.8, "#3d5a74");
        }
        shape3(ROUND, plate, y, 0, 16, 2, 18, if on { MINT } else { RED }, NEON);
        push3(x, y, 0, 0, PI/2);
        bot3(x*0.44, tint);
        pop3();
    }
    for i in 2 {
        let y = 42 + i*39;
        shape3(BLOCK, 139, y - 11, -2, 32, 25, 16, INK);
        for j in 6 {
            shape3(BLOCK, 139, y - 2 - j*3.4, 6, 25, 2.7, 2, if lit == 2 { MINT } else { "#9a425a" }, if lit == 2 { NEON } else { METAL });
        }
    }
    shape3(BLOCK, barrier + 3.5, 30, 0, 7, 24, 16, INK);
    for j in 4 { shape3(BLOCK, barrier + 3.5, 21 + j*6, 8, 5, 2, 1, "#f28460", NEON); }
    finish3();
    round_rect(124, 6, 28, 10, 3, INK);
    label(if lit == 2 { "OPEN" } else { "SYNC" }, 138, 8.5, WHITE, 5, 1);
}
