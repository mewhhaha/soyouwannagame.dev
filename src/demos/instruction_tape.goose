namespace instruction_tape_lesson;
import stage;
import std;
import math;

// Tick 0 picks up on the left. Tick 2 is the handoff. The second arm
// can only carry the crystal if its grab instruction overlaps the release.
fn socket(x: f64, y: f64, r: f64) {
    shape3(DRUM, x, y, 4, 2*r, 2*r, 6, "#a46239", METAL);
    shape3(DRUM, x, y, 7, 2*r - 2, 2*r - 2, 1.3, "#45354a", METAL);
    shape3(HEX, x, y, 8, r, r, 2, GOLD, METAL);
    hoop3(x, y, 7, r - 0.6, 0.5, GOLD, METAL);
}

fn arm(x: f64, a: f64, c: const u8[:]) {
    let u = x + 29*cos(a);
    let v = 46 + 29*sin(a);
    shape3(BLOCK, (x + u)*0.5, (v + 46)*0.5, 4, 29, 6, 5, c, METAL, a);
    rod3(x, 46, 6.6, u, v, 6.6, 0.7, GOLD, METAL);
    socket(x, 46, 9);
    socket(u, v, 5);
    for j in 8 {
        let b = j*PI/4 + a;
        shape3(HEX, x + 6*cos(b), 46 + 6*sin(b), 8, 1.8, 1.8, 1, GOLD, METAL, b);
    }
}

export "instruction-tape" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, -0.05, 1.15 + angle3(), 1.03, "#342737", "#65382e", 80, 54, 4, 410);
    shape3(BLOCK, 80, 50, -7, 300, 300, 10, "#462c2d", GRAIN);
    let shift = number_control("offset", 0) as i64;
    let tick = (t*number_control("rate", 2))%7;
    let grab = 2 + shift;
    let a = PI + PI*ease_in_out(min(1, tick/2));
    let b = PI - PI*ease_in_out(clamp((tick - grab)/2, 0, 1));
    for i in 2 {
        let x = 51 + i*58.0;
        shape3(DRUM, x, 46, -1, 65, 65, 2, "#273141", METAL);
        hoop3(x, 46, 0, 31, 0.5, "#db9753", METAL);
        hoop3(x, 46, 0, 24, 0.33, "#ac692f", METAL);
        for j in 24 {
            let a = j*PI/12;
            rod3(x + 25*cos(a), 46 + 25*sin(a), 0, x + 30*cos(a), 46 + 30*sin(a), 0, 0.42, GOLD, METAL);
            shape3(BLOCK, x + 12*cos(a), 46 + 12*sin(a), 0.4, 6, 2, 2, "#cf8e47", METAL, a);
        }
    }
    shape3(BLOCK, 80, 74, 1, 18, 4, 5, "#b88352", METAL);
    arm(51, a, "#c89254");
    arm(109, b, "#4fb7bd");
    let success = grab == 2;
    var x = 51 + 29*cos(a);
    var y = 46 + 29*sin(a);
    if tick >= 2 {
        if success {
            x = 109 + 29*cos(b);
            y = 46 + 29*sin(b);
        } else {
            // The missed crystal drops into the tray below the centre.
            y = 46 + min(25, 60*(tick - 2)*(tick - 2));
        }
    }
    let h = if success { 13.0 } else { 13 - max(0, y - 46)*0.38 };
    shape3(GEM, x, y, h, 12, 15, 12, "#4ffff1", METAL, t*2);
    hoop3(x, y, h, 6.6, 0.45, MINT, NEON);
    finish3();
    round_rect(3, 78, 154, 20, 3, "#181220e8");
    for row in 2 {
        for j in 7 {
            let hit = if row == 0 { j == 2 } else { j == grab };
            let u = 31 + j*16.0;
            let v = 81 + row*8.0;
            round_rect(u, v, 14, 6, 1, if hit { if row == 0 { GOLD } else { MINT } } else { "#160f22" });
            if floor(tick) == j { box(u, v, 14, 6, WHITE); }
        }
        label(if row == 0 { "DROP" } else { "GRAB" }, 6, 81.5 + row*8, WHITE, 4.4);
    }
}
