namespace air_combo_lesson;
import stage;
import std;
import math;

// The counter belongs to one trip through the air. Only a floor contact
// ends the chain. Rewards sum 1 + 2 + ... for each run of uninterrupted hits.
export "air-combo" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, 0.03, 1.72 + angle3(), 0.93, "#20102e", "#702842", 80, 50, 0, 425);
    for j in 2 {
        for k in 15 {
            let x = j*153 + 3;
            shape3(BLOCK, x, k*9 - 5, 0, 21, 8.8, 24, "#652844", GRAIN);
            shape3(BLOCK, x, k*9 - 5, 12, 16, 6.8, 2, "#381633");
            shape3(BLOCK, x + 9 - j*18, k*9 - 5, 11, 1, 8.5, 2, RED, NEON);
        }
        rod3(48 + 63*j, -55, -36, 48 + 63*j, 155, -36, 4, "#43203a", METAL);
    }
    for i in 95 {
        let y = 120 - (scenic_seed(i + 76)*160 + t*9)%160;
        shape3(GEM, scenic_seed(i)*170, y, -56 + 62*scenic_seed(i + 7), 0.7, 1.6, 0.8, "#ff9558", NEON);
    }
    let land = toggle("rest");
    let time = (t*number_control("tempo", 1.5))%6;
    let beat = floor(time) as i64;
    let u = time - beat;
    var combo = 0;
    var score = 0;
    for i in 6 {
        let x = 25 + i*21.0;
        let y = 32 + i*10.0;
        let floor_tile = land && i == 2;
        if floor_tile {
            shape3(BLOCK, x, y + 4, 0, 18, 7, 15, "#b04c71");
            shape3(BLOCK, x, y + 1, 0, 18, 2, 15, WHITE, NEON);
            if i <= beat { combo = 0; }
        } else if i > beat {
            shape3(BALL, x, y + 5, 0, 13, 10, 11, "#ff2954");
            shape3(BALL, x, y + 4, 4, 8, 7, 5, WHITE);
            shape3(BALL, x - 1, y + 3, 6, 4, 4.5, 2, INK);
            hoop3(x, y + 5, 0, 7, 0.5, RED, NEON);
        } else {
            combo += 1;
            score += combo;
            if beat == i {
                for j in 18 {
                    let a = j*2.4;
                    let r = 2.6*(1 - u);
                    shape3(GEM, x + cos(a)*u*14, y + sin(a)*u*14 + u*u*6, u*15*cos(a*3), r, r, r*2, GOLD, NEON, a, t*4);
                }
            }
        }
    }
    push3(25 + min(time, 5.0)*21, 32 + min(time, 5.0)*10 - 40*u*(1 - u), 0, 0, PI/2);
    bot3(t*13, WHITE);
    pop3();
    finish3();
    round_rect(84, 3, 60, 11, 3, "#180d28e8");
    label("CHAIN", 87, 6, PINK, 5);
    label_number(combo, 0, 107, 5, WHITE, 7);
    label("PTS", 119, 6, GOLD, 5);
    label_number(score, 0, 133, 5, WHITE, 7);
}
