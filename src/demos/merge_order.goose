namespace merge_order_lesson;
import stage;
import std;
import math;

// The last section of track is shared. Reserve the front place for the
// earlier arrival, breaking an exact tie in favour of coach 1.
fn point(u: f64, lane: f64) -> f64, f64 {
    return 84 + u*40, 52 + lane*24*ease_in_out(clamp(-u/1.1, 0, 1));
}

fn coach(x: f64, y: f64, i: i64) {
    let c = if i == 1 { "#e45242" } else { "#2262a1" };
    round_rect(x - 9, y - 9, 18, 14, 2, INK);
    round_rect(x - 8, y - 8, 16, 10, 1.5, c);
    rect(x - 7, y - 7, 14, 1.4, "#ffffff66");
    for j in 2 { ell(x - 5 + j*10, y + 4, 2.4, 2.4, INK); ell(x - 5 + j*10, y + 4, 1, 1, GOLD); }
    label_number(i, 0, x, y - 6, WHITE, 6, 1);
}

export "merge-order" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    grad_rect(0, 0, 160, 100, "#fbd995", "#cf864c");
    for i in 95 {
        let x = scenic_seed(i)*160;
        let y = scenic_seed(144 + i)*95;
        ell(x, y, 1.8, 0.65, "#af612944");
        if y < 16 || y > 85 { fir_tree(x, y, 0.8); }
    }
    tiny_hut(119, 31, 1.5, "#963f33");
    for j in 2 {
        let lane = 2.0*j - 1;
        for pass in 2 {
            for i in 49 {
                let u = i*0.07 - 2;
                let x, y = point(u, lane);
                let a, b = point(u + 0.07, lane);
                if pass == 0 { line_w(x, y - 5, x, y + 5, "#744036", 1.3); }
                else { for k in 2 { let o = k*5 - 2.5; line_w(x, y + o, a, b + o, "#333349", 1.3); } }
            }
        }
    }
    let time = (t*number_control("speed", 1))%5;
    let first = 1.7;
    let second = 1.2 + number_control("wait", 1.1);
    let ok = first <= second;
    let front = min(1.0, time - min(first, second));
    let back = min(front - 0.5, time - max(first, second));
    let x, y = point(max(-1.7, if ok { front } else { back }), -1);
    let u, v = point(max(-1.2, if ok { back } else { front }), 1);
    coach(x, y, 1);
    coach(u, v, 2);
    // A brass boiler, cab and paired wheels mark the end of the queue.
    round_rect(134, 44, 23, 11, 3, INK);
    rect(134, 38, 12, 16, INK);
    rect(133, 37, 14, 2, "#f5ba56");
    rect(136, 40, 8, 6, "#ffdd8e");
    rect(139, 40, 1, 6, INK);
    rect(149, 39, 4, 7, INK);
    rect(148, 38, 6, 2, INK);
    rect(146, 46, 9, 5, "#35806c");
    for i in 2 {
        ell(139 + i*12, 55, 3.8, 3.8, INK);
        ell(139 + i*12, 55, 2, 2, GOLD);
    }
    line_w(139, 55, 151, 55, "#e67543", 1.3);
    for i in 4 {
        let p = (t*0.8 + i*0.25)%1;
        ell(151 - 10*p, 35 - p*17, 2 + p*4, 2 + p*3, "#fff4d796");
    }
    round_rect(48, 6, 64, 10, 3, INK);
    let order = if ok { "1  THEN  2" } else { "2  THEN  1" };
    label(if time < min(first, second) { "APPROACHING" } else { order }, 80, 8.5, if ok { MINT } else { PINK }, 5, 1);
}
