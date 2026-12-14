namespace shared_input_lesson;
import stage;
import std;
import math;

// Both bodies consume the same displacements. Resolve a wall for each
// body separately. Lost motion stays lost after the input reverses.
export "shared-input" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    grad_rect(0, 0, 160, 100, "#112139", "#214057");
    for j in 12 {
        let x = j*15.0;
        rect(x, 0, 2, 94, "#080f2777");
        line_w(x, 0, x + 6, 21, "#a5eaff1f", 1);
        ell(x + 6, 21, 0.65, 0.65, "#b7fff5");
    }
    let barrier = number_control("wall", 87);
    let separate = toggle("local");
    let time = t%5;
    let right = min(80, time*40);
    let back = clamp((time - 2.5)*30, 0, 46);
    var lit = 0;
    for i in 2 {
        let y = 42.0 + i*39;
        let limit = if i == 0 || !separate { barrier - 6 } else { 140.0 };
        let x = max(7, min(limit, 26 + right) - back);
        let plate = if i == 0 { 35.0 } else { 60.0 };
        let on = abs(x - plate) <= 5;
        if on { lit += 1; }
        let tint = if i == 0 { GOLD } else { MINT };
        radial_glow(x, y - 10, 23, if i == 0 { "#ffca713d" } else { "#61ffda5c" }, "#00000000");
        rect(0, y, 160, 6, "#0c1024");
        rect(0, y, 160, 0.8, "#91b6bf");
        for j in 20 { line_w(j*8, y + 5, j*8 + 3, y + 1, "#28334a", 1.3); }
        round_rect(plate - 8, y - 2, 16, 3, 1, if on { MINT } else { "#fa6677" });
        tiny_bot(x, y, x*0.44, tint);
    }
    rect(barrier, 17, 7, 25, INK);
    for j in 4 { rect(barrier + 1, 19 + j*6, 5, 2, "#f28460"); }
    round_rect(122, 8, 33, 81, 3, "#090d1f");
    for i in 2 {
        rect(126, 19 + i*37, 25, 22, if lit == 2 { "#8cfacc" } else { "#4c2b4a" });
        for k in 6 { rect(126, 20 + i*37 + k*3, 25, 1, "#0d1532aa"); }
    }
    label(if lit == 2 { "OPEN" } else { "SYNC" }, 138, 9, WHITE, 5, 1);
}
