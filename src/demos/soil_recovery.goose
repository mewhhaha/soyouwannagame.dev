namespace soil_recovery_lesson;
import stage;
import std;
import math;

// A tile must pass both stages. The two radii belong to different machines.
export "soil-recovery" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    grad_rect(0, 0, 160, 100, "#ffca91", "#ffeac4");
    ell(127, 17, 11, 11, "#fff4bf");
    for j in 10 { tri(j*21 - 30, 55, j*21, 14 + 9*sin(j*2.7), j*21 + 30, 55, "#c48263"); }
    let clean = number_control("clean", 6);
    let wet = number_control("water", 5);
    let ux = if hover { clamp((px - 8)/9, 1, 15) } else { 10 + 2*sin(t*0.9) };
    let uy = if hover { clamp((py - 33)/6, 0, 10) } else { 5.0 };
    // Test in tile units even though each row is drawn shorter than a column.
    var green = 0;
    for row in 12 {
        for col in 18 {
            let x = col*9.0;
            let y = 30 + row*6.0;
            let soil = hypot(col - 6.0, row - 5.0) <= clean;
            let water = hypot(col - ux, row - uy) <= wet;
            let alive = soil && water;
            if alive { green += 1; }
            rect(x, y, 9, 6, if alive { "#81b854" } else { if soil { "#996042" } else { "#574655" } });
            rect(x, y, 9, 0.45, "#ffeba44d");
            let h = scenic_seed(row*18 + col);
            if alive {
                for j in 3 {
                    let u = x + 2 + j*2;
                    line_w(u, y + 4, u + sin(t*3 + col), y + 1 - h*3, "#417544", 1.3);
                }
                if h > 0.66 { ell(x + 4, y, 1.1, 1.1, "#ffdb68"); }
            } else {
                line_w(x + 2, y + 2 + h, x + 5, y + 4, "#170e2644", 0.8);
                if water { ell(x + 6, y + 3, 1.1, 0.6, "#8acfe2"); }
            }
        }
    }
    let x = ux*9 + 4;
    let y = uy*6 + 33;
    save();
    translate(x, y);
    scale(9, 6);
    ring_w(0, 0, wet, "#a3f4ff", 0.13);
    restore();
    for i in 14 {
        let u = (t*1.5 + i*0.37)%1;
        ell(x + wet*8*cos(i*2.4)*u, y - 6 + wet*5*sin(i*2.4)*u - 10*sin(u*PI), 0.62, 0.9, "#bcfaff");
    }
    round_rect(x - 4, y - 8, 8, 9, 2, INK);
    rect(x - 3, y - 7, 6, 5, "#54c5dc");
    tiny_hut(58, 63, 1.3, "#ca674e");
    line_w(58, 53, 58, 27, "#fff8dd", 2.5);
    for i in 3 {
        let a = t*2 + i*2*PI/3;
        line_w(58, 27, 58 + 14*cos(a), 27 + 14*sin(a), WHITE, 2);
    }
    ell(58, 27, 2, 2, INK);
    label("GREEN TILES", 6, 5, INK, 4);
    label_number(green, 0, 6, 11, INK, 8);
}
