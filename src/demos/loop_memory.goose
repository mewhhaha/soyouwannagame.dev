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
    scene3(t, -0.14 + angle3(), 0.91, 0.98, "#1e2a53", "#174249", 80, 54, 2, 480);
    shape3(BLOCK, 80, 50, -7, 340, 330, 14, "#306651", GRAIN);
    shape3(BLOCK, 80, 68, 0, 137, 14, 0.8, "#f1bc72", GRAIN);
    shape3(BLOCK, 45, 46, 0, 14, 46, 0.75, "#f1bc72", GRAIN);
    for j in 210 {
        let u = scenic_seed(j)*220 - 30;
        let v = scenic_seed(j + 210)*158 - 27;
        if abs(v - 68) < 19 || (abs(u - 45) < 13 && v > 9) { continue; }
        pine3(u, v, 0, 0.52 + scenic_seed(j + 550));
    }
    lodge3(10, 64, 0, 1.68, "#da4d35");
    if !has_key {
        push3(45, 29, 10 + sin(t*2), 0.3*sin(t), 1);
        hoop3(0, -2, 0, 3.8, 1, GOLD, NEON);
        rod3(0, 2, 0, 0, 10, 0, 1, GOLD, NEON);
        shape3(BLOCK, 1, 9, 0, 4, 2, 2, GOLD, NEON);
        pop3();
    }
    for j in 2 { shape3(BLOCK, 90, 58 + j*20, 7, 5, 5, 14, "#733d38", GRAIN); }
    if !has_key {
        shape3(BLOCK, 90, 68, 6, 3, 16, 12, "#c14b37");
        shape3(BLOCK, 90, 68, 12, 4, 5, 4, GOLD, METAL);
    }
    // The branch is 39 units high. A round trip adds 78 units.
    let path = age*44;
    let extra = if kept { 0.0 } else { 78.0 };
    let x = if path < 29 { 16 + path } else { clamp(16 + path - extra, 45, 142) };
    let y = if kept { 68.0 } else { 68 - max(0, 39 - abs(path - 68)) };
    shape3(GEM, 142, 68, 11 + sin(t*3), 14, 14, 24, if x >= 138 { GOLD } else { MINT }, METAL, t);
    push3(x, y, 0.5, -0.58);
    bot3(if x >= 142 { 0.0 } else { t*14 }, WHITE);
    pop3();
    finish3();
    round_rect(4, 3, 152, 11, 3, "#112237dd");
    label("TRIP", 8, 6, WHITE, 5);
    label_number(lap + 1, 0, 26, 6, GOLD, 5);
    rect(42, 7, 78, 3, INK);
    rect(42, 7, 78*(1 - age/limit), 3, GOLD);
    if has_key { key(135, 9, true); }
}
