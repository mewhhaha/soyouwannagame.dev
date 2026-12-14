namespace edge_matching_lesson;
import stage;
import std;
import math;

// Side zero points east. A neighbour presents its opposite side.
let LAND = ["#80af58", "#e7ad4a", "#4597bb"];
let EDGES = [0, 0, 2, 1, 2, 1];
fn tile(x: f64, y: f64, side: i64, spin: i64, t: f64) {
    push3(x, y, 0);
    shape3(HEX, 0, 0, -4, 34, 34, 7, "#a66140", GRAIN);
    shape3(HEX, 0, 0, -0.7, 34, 34, 1, "#ffcc7b");
    for j in 6 {
        let a = j*PI/3;
        let terrain = if side < 0 { EDGES[(j + 6 - spin)%6] } else { EDGES[side] };
        // Six equilateral prisms fit exactly between the centre and the rim.
        shape3(WEDGE, 9.815*cos(a), 9.815*sin(a), 0, 19.63, 19.63, 1, LAND[terrain], if terrain == 2 { WAVES } else { GRAIN }, a + PI);
    }
    if side < 0 { lodge3(0, 0, 0.5, 0.86, "#d14e36"); }
    else if EDGES[side] == 0 {
        for j in 9 { pine3(9*cos(j*2.4), 9*sin(j*2.4), 0.5, 0.43 + scenic_seed(j)*0.43); }
        pine3(0, 0, 0.5, 1.15);
    } else if EDGES[side] == 1 {
        for j in 9 {
            shape3(BLOCK, 0, j*2.5 - 10, 0.7, 23 - abs(j - 4)*1.6, 1.4, 0.7, "#ffc649", GRAIN);
        }
        lodge3(-1, -1, 1, 0.82, "#c64728");
    } else {
        push3(0, 0, 1 + 0.45*sin(t*3 + x), -0.42, 0.08*sin(t*2));
        shape3(ROCK, 0, 0, 0, 14, 5, 4, "#79412f");
        rod3(0, 0, 1, 0, 0, 12, 0.36, INK);
        shape3(WEDGE, -2.5, 0, 5.8, 9, 8, 0.6, WHITE, 0, 0, PI/2);
        shape3(WEDGE, 2.5, 0, 4.8, 6, 7, 0.6, GOLD, 0, 0, PI/2);
        pop3();
    }
    pop3();
}

export "edge-matching" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let apart = toggle("separate");
    scene3(t, -0.17 + angle3(), 0.96, if apart { 0.93 } else { 1.07 }, "#214561", "#214561", 80, 50, 1, 470);
    shape3(BLOCK, 80, 50, -12, 400, 400, 5, "#1e5364", WAVES);
    let turns = number_control("turns", 1) as i64;
    let spin = if hover { min(5, floor(px*6/160) as i64) } else { turns };
    let gap = if apart { 40.0 } else { 31.0 };
    var score = 0;
    for j in 6 {
        let a = j*PI/3;
        tile(80 + gap*cos(a), 50 + gap*sin(a), j, 0, t);
    }
    tile(80, 50, -1, spin, t);
    for j in 6 {
        let a = (j - 0.5)*PI/3;
        let b = a + PI/3;
        let ok = EDGES[(j + 6 - spin)%6] == EDGES[j];
        if ok { score += 1; }
        let tint = if ok { "#adffba" } else { "#ff5767" };
        rod3(80 + 17*cos(a), 50 + 17*sin(a), 1.1, 80 + 17*cos(b), 50 + 17*sin(b), 1.1, 0.94, tint, NEON);
    }
    finish3();
    label("MATCHES", 6, 6, "#b4d9d3", 4);
    label_number(score, 0, 7, 12, WHITE, 10);
    label("/ 6", 15, 15, GOLD, 6);
}
