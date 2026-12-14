namespace merge_order_lesson;
import stage;
import std;
import math;

// The last section of track is shared. Reserve the front place for the
// earlier arrival, breaking an exact tie in favour of coach 1.
fn point(u: f64, lane: f64) -> f64, f64 {
    return 84 + u*40, 52 + lane*24*ease_in_out(clamp(-u/1.1, 0, 1));
}

fn coach(u: f64, lane: f64, i: i64) {
    let x, y = point(u, lane);
    let a, b = point(u + 0.02, lane);
    let c = if i == 1 { "#e43b2a" } else { "#236ac8" };
    push3(x, y, 1, atan2(b - y, a - x));
    shape3(BLOCK, 0, 0, 3.8, 19, 10, 2, INK);
    shape3(ROUND, 0, 0, 8.5, 17, 10, 9, c);
    shape3(ROUND, 0, 0, 13, 18, 11, 1.3, c);
    for j in 2 {
        let s = j*2 - 1;
        for k in 2 {
            let v = k*10 - 5;
            rod3(v, 0, 2.4, v, 4.7*s, 2.4, 2.4, INK);
            rod3(v, 4.7*s, 2.4, v, 5*s, 2.4, 1.32, GOLD, METAL);
        }
        shape3(BLOCK, 0, s*5, 7, 17, 0.3, 0.6, GOLD);
        for k in 4 { shape3(BLOCK, k*3.6 - 5.4, s*5, 10, 2.9, 0.4, 3, "#ffeab1", NEON); }
    }
    pop3();
}

fn number(u: f64, lane: f64, id: f64) {
    let x, y = point(u, lane);
    let a = screen3(0, x, y, 15);
    let b = screen3(1, x, y, 15);
    round_rect(a - 4, b - 4, 8, 8, 2, INK);
    label_number(id, 0, a, b - 3, WHITE, 6, 1);
}

export "merge-order" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, -0.16 + angle3(), 0.74, 0.94, "#fcc58d", "#ffe6af", 80, 54, 4, 510);
    shape3(BLOCK, 80, 50, -5, 360, 360, 10, "#d8a355", GRAIN);
    for i in 190 {
        let x = scenic_seed(i)*210 - 25;
        let y = scenic_seed(i + 270)*190 - 45;
        if y < 16 || y > 96 || (x > 108 && y < 27) {
            pine3(x, y, 0, 0.7 + scenic_seed(i + 650)*0.82);
        } else {
            shape3(ROCK, x, y, 0, 3, 1, 0.5, "#f6c95d", 0, i*1.1);
        }
    }
    lodge3(119, 28, 0, 1.6, "#93362c");
    for j in 2 {
        let lane = 2.0*j - 1;
        for i in (if j == 0 { 94 } else { 51 }) {
            let u = (i - 51)*0.06;
            let x, y = point(u, lane);
            let a, b = point(u + 0.06, lane);
            shape3(BLOCK, x, y, 0.36, 1.4, 11, 0.72, "#774233", GRAIN, atan2(b - y, a - x));
            for k in 2 {
                let v = k*6 - 3;
                rod3(x, y + v, 1, a, b + v, 1, 0.55, "#444758", METAL);
            }
        }
    }
    let time = (t*number_control("speed", 1))%5;
    let first = 1.7;
    let second = 1.2 + number_control("wait", 1.1);
    let ok = first <= second;
    let front = min(1.0, time - min(first, second));
    let back = min(front - 0.5, time - max(first, second));
    let one = max(-1.7, if ok { front } else { back });
    let two = max(-1.2, if ok { back } else { front });
    coach(one, -1, 1);
    coach(two, 1, 2);
    // Boiler, cab and connecting rods on the waiting locomotive.
    push3(146, 52, 1);
    shape3(BLOCK, 0, 0, 4, 24, 11, 3, INK);
    shape3(BLOCK, -6, 0, 10, 11, 11, 12, "#15494a");
    shape3(BLOCK, -6, 0, 13, 8, 11.3, 4, GOLD, NEON);
    shape3(ROUND, -6, 0, 16, 13, 13, 2, "#963429");
    rod3(-1, 0, 9, 11, 0, 9, 4.7, "#19766a", METAL);
    rod3(10, 0, 9, 12, 0, 9, 4.2, GOLD, METAL);
    for i in 2 {
        let x = i*13 - 7;
        rod3(x, -6, 3, x, 6, 3, 3.4, INK);
        rod3(x, 6, 3, x, 6.4, 3, 2, GOLD, METAL);
        shape3(DRUM, 7, 0, 14 + i*4, 4 + i*2, 4 + i*2, 7 - i*5, INK);
    }
    rod3(-7, 6.6, 3, 6, 6.6, 3, 0.75, "#ed5838");
    for i in 7 {
        let p = (t*0.52 + i/7.0)%1;
        let r = 2 + p*6;
        shape3(ROCK, 7 - 14*p, 0, 20 + p*19, r, r, r, "#fff8df");
    }
    pop3();
    finish3();
    number(one, -1, 1);
    number(two, 1, 2);
    round_rect(48, 6, 64, 10, 3, INK);
    let order = if ok { "1  THEN  2" } else { "2  THEN  1" };
    label(if time < min(first, second) { "APPROACHING" } else { order }, 80, 8.5, if ok { MINT } else { PINK }, 5, 1);
}
