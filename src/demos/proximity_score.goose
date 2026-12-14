namespace proximity_score_lesson;
import stage;
import std;
import math;

// Measure on the island, then compress the vertical axis for the camera.
let X = [40.0, 56, 48, 92, 124, 111, 118, 69, 82, 33, 90, 104];
let Y = [39.0, 60, 78, 82, 60, 26, 44, 19, 53, 54, 23, 71];

export "proximity-score" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    sea_ripples(t);
    islet(80, 54, 68, 38);
    let radius = number_control("reach", 33);
    let x = if hover { clamp(px, 31, 129) } else { 80 + 35*cos(t*0.84) };
    let y = if hover { clamp(50 + (py - 54)/0.65, 26, 74) } else { 54 + 16*sin(t*1.68) };
    let v = 54 + (y - 50)*0.65;
    let cost = toggle("crowding");
    ell(x, v, radius, radius*0.65, "#ffe9a052");
    save();
    translate(x, v);
    scale(1, 0.65);
    ring_w(0, 0, radius, "#fffcd4", 1);
    restore();
    var points = 0;
    for i in 12 {
        let u = 54 + (Y[i] - 50)*0.65;
        let rival = i%4 == 3;
        let value = if rival { if cost { -5 } else { 0 } } else { 2 };
        let inside = hypot(X[i] - x, Y[i] - y) <= radius;
        if inside {
            points += value;
            line_w(x, v, X[i], u, if value < 0 { "#a03639" } else { "#367339" }, 0.8, 2, 1);
        }
        if rival { tiny_hut(X[i], u, 1, "#be5042"); }
        else { fir_tree(X[i], u, 1 + 0.22*sin(i*1.0)); fir_tree(X[i] + 5, u + 2, 0.7); }
        if inside && value != 0 {
            let colour = if value < 0 { "#aa3540" } else { "#196648" };
            round_rect(X[i] - 5, u - 21, 10, 6, 2, colour);
            label(if rival { "-5" } else { "+2" }, X[i], u - 20.4, WHITE, 4.3, 1);
        }
    }
    tiny_hut(x, v, 1.45, "#274470");
    for i in 4 {
        let z = (t + i*0.64)%2.56;
        ell(x + 4 + z*2, v - 19 - z*4, 1 + z, 1 + z, "#fff9ec88");
    }
    round_rect(4, 4, 42, 11, 4, "#142844");
    label("SCORE", 8, 6.8, "#a9ded5", 5);
    label_number(points, 0, 41, 5.5, GOLD, 7, 2);
}
