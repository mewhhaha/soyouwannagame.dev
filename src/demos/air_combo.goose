namespace air_combo_lesson;
import stage;
import std;
import math;

// The counter belongs to one trip through the air. Only a floor contact
// ends the chain. Rewards sum 1 + 2 + ... for each run of uninterrupted hits.
export "air-combo" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    grad_rect(0, 0, 160, 100, "#120e26", "#532043");
    for j in 2 {
        for i in 12 {
            let x = j*145 - 4.0;
            rect(x, i*9, 19, 8.5, "#713853");
            rect(x, i*9, 15, 7, "#39203a");
            rect(x + 15, i*9, 1, 8, RED);
        }
    }
    for i in 65 { ell(scenic_seed(i)*160, 100 - (scenic_seed(i + 76)*100 + t*7)%100, 0.35, 0.72, "#f6ae8577"); }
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
            rect(x - 9, y, 18, 4, WHITE);
            rect(x - 8, y + 4, 16, 4, "#b04c71");
            if i <= beat { combo = 0; }
        } else if i > beat {
            radial_glow(x, y + 3, 11, "#ef3c6699", "#ef3c6600");
            ell(x, y + 3, 6, 4.6, RED);
            ell(x, y + 2, 3.3, 2.6, WHITE);
            ell(x - 1, y + 1, 1.8, 1.8, INK);
        } else {
            combo += 1;
            score += combo;
            if beat == i {
                for j in 9 {
                    let a = j*2.4;
                    ell(x + cos(a)*u*14, y + sin(a)*u*14, 1.4 - u, 1.4 - u, GOLD);
                }
            }
        }
    }
    tiny_bot(25 + min(time, 5.0)*21, 32 + min(time, 5.0)*10 - 40*u*(1 - u), t*13, WHITE);
    label("CHAIN", 87, 6, PINK, 5);
    label_number(combo, 0, 107, 5, WHITE, 7);
    label("PTS", 119, 6, GOLD, 5);
    label_number(score, 0, 133, 5, WHITE, 7);
}
