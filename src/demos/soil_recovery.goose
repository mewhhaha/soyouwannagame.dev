namespace soil_recovery_lesson;
import stage;
import std;
import math;

// A tile must pass both stages. The two radii belong to different machines.
export "soil-recovery" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, -0.21 + angle3(), 0.82, 0.89, "#ffca91", "#ffeac4", 80, 54, 4, 540);
    shape3(BLOCK, 80, 50, -13, 420, 420, 8, "#9c5551", GRAIN);
    for j in 125 {
        let x = scenic_seed(j)*280 - 60;
        let y = scenic_seed(j + 130)*230 - 65;
        if x < 0 || x > 160 || y < -4 || y > 115 {
            shape3(ROCK, x, y, -10, 28, 29, 14 + 31*scenic_seed(j + 120), "#b66a56", GRAIN, j*1.5);
        }
    }
    let clean = number_control("clean", 6);
    let wet = number_control("water", 5);
    let ux = if hover { clamp((pick3(0, px, py) - 12)/8, 1, 15) } else { 10 + 2*sin(t*0.9) };
    let uy = if hover { clamp((pick3(1, px, py) - 6)/8, 0, 10) } else { 5.0 };
    // Test in tile units even though each row is drawn shorter than a column.
    var green = 0;
    for row in 12 {
        for col in 18 {
            let x = 12 + col*8.0;
            let y = 6 + row*8.0;
            let soil = hypot(col - 6.0, row - 5.0) <= clean;
            let water = hypot(col - ux, row - uy) <= wet;
            let alive = soil && water;
            if alive { green += 1; }
            let h = scenic_seed(row*18 + col);
            let c = if alive { "#84c657" } else { if soil { "#ad643a" } else { "#60445c" } };
            shape3(BLOCK, x, y, -5, 7.94, 7.94, 10, c, GRAIN);
            if alive {
                for j in 5 {
                    let u = x + 2.4*sin(j*2.4 + h*5);
                    let v = y + 2.4*cos(j*2.4 + h*5);
                    shape3(CONE, u, v, 1.1, 1.85, 1.7, 3 + h*3, "#2d9145", 0, 0, sin(t*3 + x)*0.22);
                }
                if h > 0.74 { pine3(x, y, 0, 0.56); }
                else { shape3(ROCK, x, y, 2, 1.7, 1.7, 2, GOLD); }
            } else {
                shape3(ROCK, x + h*3, y - 2, 0, 3, 2, 2, if soil { "#723d2a" } else { "#322735" });
                if water { shape3(BALL, x - 2, y + 1, 0.6, 2.4, 2.4, 2.5, "#7bebff", METAL); }
            }
        }
    }
    let x = 12 + ux*8;
    let y = 6 + uy*8;
    hoop3(x, y, 0.9, wet*8, 0.47, "#9cffff", NEON);
    for i in 45 {
        let u = (t*1.23 + i*0.37)%1;
        shape3(BALL, x + wet*8*cos(i*2.4)*u, y + wet*8*sin(i*2.4)*u, 6*(1 - u) + 10*sin(u*PI), 1, 1, 1.6, "#74eaff", NEON);
    }
    shape3(ROUND, x, y, 3, 8, 8, 6, INK);
    shape3(DRUM, x, y, 6, 7, 7, 2, "#7adcff", NEON);
    lodge3(60, 46, 0, 1.25, "#b84e34");
    rod3(60, 46, 6, 60, 46, 32, 1.4, WHITE);
    for j in 3 {
        let a = t*2 + j*2*PI/3;
        rod3(60, 48, 32, 60 + 13*cos(a), 48, 32 + 13*sin(a), 1.2, WHITE);
    }
    shape3(BALL, 60, 49, 32, 4, 4, 4, INK);
    finish3();
    round_rect(3, 3, 35, 18, 3, "#ffedcc");
    label("GREEN TILES", 6, 5, INK, 4);
    label_number(green, 0, 6, 11, INK, 8);
}
