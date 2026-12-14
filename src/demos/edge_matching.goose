namespace edge_matching_lesson;
import stage;
import std;
import math;

// Side zero points east. A neighbour presents its opposite side.
let LAND = ["#80af58", "#e7ad4a", "#4597bb"];
let EDGES = [0, 0, 2, 1, 2, 1];
fn tile(x: f64, y: f64, side: i64, spin: i64) {
    for layer in 2 {
        for j in 6 {
            let a = (j - 0.5)*PI/3;
            let b = a + PI/3;
            let sy = y + 3*(1 - layer);
            let terrain = if side < 0 { EDGES[(j + 6 - spin)%6] } else { EDGES[side] };
            tri(x, sy, x + 17*cos(a), sy + 13*sin(a), x + 17*cos(b), sy + 13*sin(b),
                if layer == 0 { "#865947" } else { LAND[terrain] });
        }
    }
    if side < 0 { tiny_hut(x, y + 4, 0.82, "#b04732"); return; }
    match EDGES[side] {
        0 => {
            fir_tree(x - 4, y + 2, 0.9);
            fir_tree(x + 3, y + 5, 1.2);
        },
        1 => {
            for i in 5 { line_w(x - 9, y - 4 + i*2.5, x + 9, y - 4 + i*2.5, "#b57236", 0.8); }
            tiny_hut(x, y, 0.74, "#a33c32");
        },
        _ => {
            for i in 4 { line_w(x - 9 + i*3, y + i*2, x - 3 + i*3, y + i*2, "#a4e8df", 0.65); }
            tri(x - 5, y - 1, x + 1, y - 9, x + 1, y - 1, WHITE);
            tri(x + 2, y - 1, x + 2, y - 7, x + 6, y - 1, GOLD);
            line_w(x - 5, y, x + 5, y, INK, 1.5);
        }
    };
}

export "edge-matching" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    grad_rect(0, 0, 160, 100, "#193550", "#416764");
    for i in 58 { ell(scenic_seed(i)*160, scenic_seed(i + 83)*100, 1 + sin(i + t), 0.38, "#bbfff83b"); }
    let turns = number_control("turns", 1) as i64;
    let spin = if hover { min(5, floor(px*6/160) as i64) } else { turns };
    let gap = if toggle("separate") { 43.0 } else { 31.0 };
    var score = 0;
    for j in 6 {
        let a = j*PI/3;
        tile(80 + gap*cos(a), 54 + gap*13/17*sin(a), j, 0);
    }
    tile(80, 54, -1, spin);
    for j in 6 {
        let a = (j - 0.5)*PI/3;
        let b = a + PI/3;
        let ok = EDGES[(j + 6 - spin)%6] == EDGES[j];
        if ok { score += 1; }
        let tint = if ok { "#adffba" } else { "#ff5767" };
        line_w(80 + 17*cos(a), 54 + 13*sin(a), 80 + 17*cos(b), 54 + 13*sin(b), tint, 1.65);
    }
    label("MATCHES", 6, 6, "#b4d9d3", 4);
    label_number(score, 0, 7, 12, WHITE, 10);
    label("/ 6", 15, 15, GOLD, 6);
}
