namespace nested_rooms_lesson;
import stage;
import std;
import math;

// Every room uses local coordinates. Only the transform changes with depth.
recursive fn room(level: i64, limit: i64, s: f64, t: f64) {
    let wall = ["#107d88", "#ad483a", "#7d52b0"];
    let edge = ["#67f9d6", "#ffb65f", "#e5a5ff"];
    let k = level%3;
    round_rect(-52, -40, 104, 80, 5, "#120e24");
    round_rect(-50, -38, 100, 76, 4, wall[k]);
    round_rect(-48, -36, 96, 72, 3, edge[k]);
    round_rect(-46, -34, 92, 68, 2, "#24233e");
    for j in 8 {
        round_rect(-45 + 11.4*j, 23, 10.6, 10, 1, wall[k]);
    }
    let u = (t*0.22 + level*0.16)%1;
    tiny_bot(-38 + 13*sin(u*2*PI), 22, t*9, edge[k]);
    for j in 4 {
        let x = -37 + j*17;
        let y = -25 + 1.6*cos(j + t*2);
        quad(x - 3, y, x, y - 4, x + 3, y, x, y + 4, GOLD);
    }
    if level + 1 < limit {
        save();
        translate(12, 1);
        scale(s, s);
        room(level + 1, limit, s, t);
        restore();
    } else {
        ring_w(12, 1, 12, edge[k], 1.8);
        for j in 3 {
            let a = t + j*2*PI/3;
            ell(12 + 12*cos(a), 1 + 12*sin(a), 2.6, 2.6, WHITE);
        }
    }
}

export "nested-rooms" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    grad_rect(0, 0, 160, 100, "#14102c", "#422960");
    stage_stars(t);
    let depth = number_control("depth", 4) as i64;
    let ratio = if hover { 0.32 + 0.32*px/160 } else { number_control("ratio", 0.6) };
    save();
    translate(80, 50);
    scale(1.15, 1.15);
    room(0, depth, ratio, t);
    restore();
}
