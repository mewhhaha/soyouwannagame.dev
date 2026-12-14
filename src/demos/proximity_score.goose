namespace proximity_score_lesson;
import stage;
import std;
import math;

// Measure on the island, after intersecting the camera ray with the ground.
let X = [40.0, 56, 48, 92, 124, 111, 118, 69, 82, 33, 90, 104];
let Y = [39.0, 60, 78, 82, 60, 26, 44, 19, 53, 54, 23, 71];

export "proximity-score" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, -0.22 + angle3(), 0.72, 1.04, "#89cfdb", "#c5e8ce", 80, 50, 1);
    shore3(t);
    let radius = number_control("reach", 33);
    let x = if hover { clamp(pick3(0, px, py), 31, 129) } else { 80 + 35*cos(t*0.84) };
    let y = if hover { clamp(pick3(1, px, py), 26, 74) } else { 54 + 16*sin(t*1.68) };
    let cost = toggle("crowding");
    hoop3(x, y, 0.6, radius, 0.52, "#fff7a1", NEON);
    var points = 0;
    for i in 12 {
        let rival = i%4 == 3;
        let value = if rival { if cost { -5 } else { 0 } } else { 2 };
        if hypot(X[i] - x, Y[i] - y) <= radius {
            points += value;
            rod3(x, y, 0.4, X[i], Y[i], 0.4, 0.32, if value < 0 { "#df3a42" } else { "#24794b" });
        }
        if rival { lodge3(X[i], Y[i], 0, 0.95, "#df5034"); }
        else { pine3(X[i], Y[i], 0, 1.1 + 0.18*sin(i*1.0)); pine3(X[i] + 5, Y[i] + 2, 0, 0.69); }
    }
    lodge3(x, y, 0, 1.42, "#2455af");
    for i in 5 {
        let p = (t*0.4 + i*0.2)%1;
        let r = 1.8 + 4*p;
        shape3(ROCK, x + 4 + 7*p, y - 3, 19 + 10*p, r, r, r, "#fff9e4");
    }
    finish3();
    for i in 12 {
        let rival = i%4 == 3;
        if (cost || !rival) && hypot(X[i] - x, Y[i] - y) <= radius {
            let u = screen3(0, X[i], Y[i], 19);
            let v = max(4, screen3(1, X[i], Y[i], 19));
            round_rect(u - 5, v - 3, 10, 6, 2, if rival { "#aa3540" } else { "#196648" });
            label(if rival { "-5" } else { "+2" }, u, v - 2.4, WHITE, 4.3, 1);
        }
    }
    round_rect(4, 4, 42, 11, 4, "#142844");
    label("SCORE", 8, 6.8, "#a9ded5", 5);
    label_number(points, 0, 41, 5.5, GOLD, 7, 2);
}
