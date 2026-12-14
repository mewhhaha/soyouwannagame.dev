namespace nested_rooms_lesson;
import stage;
import std;
import math;

// Every room uses local coordinates. Only the transform changes with depth.
recursive fn room(level: i64, limit: i64, s: f64, t: f64) {
    let wall = ["#107d88", "#ad483a", "#7d52b0"];
    let edge = ["#67f9d6", "#ffb65f", "#e5a5ff"];
    let k = level%3;
    shape3(BLOCK, 0, 0, -6, 104, 80, 7, "#232440", GRAIN);
    for j in 2 {
        let sgn = j*2 - 1;
        shape3(BLOCK, sgn*49, 0, 1, 6, 80, 13, wall[k]);
        shape3(BLOCK, 0, sgn*37, 1, 99, 6, 13, wall[k]);
        shape3(BLOCK, sgn*47, 0, 7.5, 1, 70, 1, edge[k], NEON);
        shape3(BLOCK, 0, sgn*35, 7.5, 95, 1, 1, edge[k], NEON);
    }
    for j in 8 { shape3(BLOCK, -40 + 11.4*j, 28, 1, 10.8, 11, 11, wall[k]); }
    let u = (t*0.22 + level*0.16)%1;
    push3(-32 + 7*sin(u*2*PI), 22.5, 2, 0, PI/2);
    bot3(t*9, edge[k]);
    pop3();
    for j in 4 {
        shape3(GEM, -35 + j*17, -29 + 1.3*cos(j + t*2), 3, 7, 9, 7, GOLD, METAL, 0, t*2);
    }
    if level + 1 < limit {
        push3(12, 1, 4, 0, 0, 0, s);
        room(level + 1, limit, s, t);
        pop3();
    } else {
        hoop3(12, 1, 0, 12, 0.85, edge[k], NEON);
        for j in 3 {
            let a = t + j*2*PI/3;
            shape3(BALL, 12 + 12*cos(a), 1 + 12*sin(a), 1, 5, 5, 5, WHITE, NEON);
        }
    }
}

export "nested-rooms" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, -0.08 + angle3()*0.42, 1.18, 1.13, "#17132b", "#432766", 80, 50, 0, 470);
    stars3(t);
    let depth = number_control("depth", 4) as i64;
    let ratio = if hover { 0.32 + 0.32*px/160 } else { number_control("ratio", 0.6) };
    push3(80, 50, 0);
    room(0, depth, ratio, t);
    pop3();
    finish3();
}
