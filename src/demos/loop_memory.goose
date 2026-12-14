namespace loop_memory_lesson;
import stage;
import std;
import math;

// The first trip fetches a key. On the next trip the actor starts at
// the same house but can take the shortcut if the inventory survived.
export "loop-memory" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let limit = number_control("seconds", 3);
    let age = t%limit;
    let lap = floor(t/limit) as i64%2;
    let kept = toggle("remember") && lap == 1;
    let has_key = kept || age >= 1.55;
    grad_rect(0, 0, 160, 100, "#213a46", "#112237");
    for i in 160 {
        let x = scenic_seed(i)*160;
        let y = scenic_seed(i + 320)*100;
        rect(x, y, 1.8, 0.8, "#a4dfb152");
    }
    for j in 2 {
        let ink = if j == 0 { "#070f20" } else { "#739885" };
        let w = if j == 0 { 14.0 } else { 10.0 };
        line_w(17, 68, 142, 68, ink, w);
        line_w(45, 68, 45, 29, ink, w);
    }
    for i in 18 {
        let x = i*9.0;
        if abs(x - 45) > 12 { fir_tree(x, 43 + sin(i*1.8)*7, 1.1); }
        fir_tree(x, 98 + sin(i*1.6)*6, 0.8);
    }
    tiny_hut(16, 65, 1.5, "#dc674c");
    if !has_key { key(45, 29, true); radial_glow(45, 29, 12, "#ffe46366", "#00000000"); }
    for i in 2 { rect(88, 53 + i*15, 4, 11, INK); }
    if !has_key { rect(87, 58, 6, 19, "#cc6859"); rect(88, 64, 4, 4, GOLD); }
    // The branch is 39 units high. A round trip adds 78 units.
    let path = age*44;
    let extra = if kept { 0.0 } else { 78.0 };
    let x = if path < 29 { 16 + path } else { clamp(16 + path - extra, 45, 142) };
    let y = if kept { 68.0 } else { 68 - max(0, 39 - abs(path - 68)) };
    radial_glow(142, 62, 18, if x >= 138 { "#ffea7d" } else { "#40cecc61" }, "#00000000");
    quad(142, 49, 149, 59, 142, 69, 135, 59, if x >= 138 { GOLD } else { MINT });
    tiny_bot(x, y, t*13, WHITE);
    label("TRIP", 8, 6, WHITE, 5);
    label_number(lap + 1, 0, 26, 6, GOLD, 5);
    rect(42, 7, 78, 3, INK);
    rect(42, 7, 78*(1 - age/limit), 3, GOLD);
    if has_key { key(135, 9, true); }
}
