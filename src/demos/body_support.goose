namespace body_support_lesson;
import stage;
import std;
import math;

// Gravity tests the union of occupied cells. The body translates as one.
export "body-support" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, -0.045, 1.81 + angle3()*0.72, 0.96, "#76b8dd", "#ffe2a1", 80, 50, 0, 410);
    shape3(BALL, 90, 43, -85, 38, 38, 38, "#ffcc7b", NEON);
    for j in 17 {
        shape3(CONE, j*15 - 45, 97, -53, 67, 48, 54 + 43*scenic_seed(j), "#767fa7", GRAIN, 0, PI/2);
    }
    shape3(BLOCK, 80, 98, 0, 280, 22, 138, "#359bc9", WAVES);
    for j in 2 {
        let c = if j == 0 { 60.0 } else { 120.0 };
        let s = j*2 - 1;
        for i in 8 {
            let u = c + 12*i*s;
            shape3(BLOCK, u, 81, 0, 12, 39, 26 + scenic_seed(i)*5, "#995452", GRAIN);
            shape3(BLOCK, u, 63, 0, 12, 6, 30, "#a4d853", GRAIN);
            if j == 1 || i > 3 {
                push3(u, 60, -11, 0, PI/2);
                pine3(0, 0, 0, 0.78 + scenic_seed(i)*0.45);
                pop3();
            }
        }
    }
    let length = number_control("length", 5) as i64;
    let whole = toggle("whole");
    let time = t%5;
    let moves = min(5.0, time*1.7);
    // Head starts at x=60. Its fifth step reaches the opposite bank.
    var last = 0;
    var supported = true;
    while last < 5 && supported {
        last += 1;
        supported = false;
        for i in (if whole { length } else { 1 }) {
            let below = 60 + (last - i)*12;
            if below < 66 || below >= 114 { supported = true; break; }
        }
    }
    let fall = if supported { 0.0 } else { max(0, time - last/1.7) };
    // Once the shape touches water it floats at the surface.
    let y = 53 + min(30 + sin(fall*5), 95*fall*fall);
    let x = 60 + 12*min(moves, last);
    for i in length {
        let u = x - (length - 1 - i)*12;
        let head = i == length - 1;
        shape3(ROUND, u, y, 0, 12, 14, 13, if head { "#ff9945" } else { "#ed4764" });
        shape3(ROUND, u, y + 3, 6.45, 7, 3, 1, "#ffab69");
        if head {
            for j in 2 {
                let w = j*8 - 4;
                rod3(u, y - 6, w, u - 2, y - 11, w, 0.55, INK);
                shape3(BALL, u - 2, y - 11, w, 3, 3, 3, GOLD);
            }
            shape3(BALL, u + 2, y - 1, 6, 6, 7, 4, WHITE);
            shape3(BALL, u + 3, y - 1, 7.5, 3.8, 4.7, 2, INK);
            shape3(BALL, u + 3.6, y - 2, 8.5, 1.2, 1.2, 1, WHITE, NEON);
        } else {
            shape3(ROCK, u, y - 7, 0, 4, 5, 4, "#ba3059");
        }
        if (whole || head) && (u < 66 || u >= 114) && y <= 53 {
            shape3(BLOCK, u, 60, 1, 10, 1.65, 14, "#17ffb5", NEON);
        }
    }
    for j in 25 {
        shape3(BALL, j*7, 87, 9 + 2*sin(j + t*3), 9, 2, 3, "#a3edf1");
    }
    finish3();
}
