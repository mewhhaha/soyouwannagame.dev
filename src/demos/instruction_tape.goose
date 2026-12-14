namespace instruction_tape_lesson;
import stage;
import std;
import math;

// Tick 0 picks up on the left. Tick 2 is the handoff. The second arm
// can only carry the crystal if its grab instruction overlaps the release.
fn socket(x: f64, y: f64, r: f64) {
    ell(x, y, r + 1, r + 1, "#0f1321");
    ell(x, y, r, r, "#b88352");
    ell(x, y, r - 1.5, r - 1.5, "#493239");
    ring_w(x, y, r - 2, "#ffcf76", 0.55);
}

fn arm(x: f64, a: f64, c: const u8[:]) {
    let u = x + 29*cos(a);
    let v = 46 + 29*sin(a);
    line_w(x, 46, u, v, INK, 7);
    line_w(x, 46, u, v, c, 4);
    line_w(x, 45, u, v - 1, "#ffffd797", 0.75);
    socket(x, 46, 8);
    socket(u, v, 5);
    for i in 6 {
        let b = a + i*PI/3;
        ell(x + 6*cos(b), 46 + 6*sin(b), 0.8, 0.8, WHITE);
    }
}

export "instruction-tape" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    grad_rect(0, 0, 160, 100, "#1b1929", "#492c36");
    let shift = number_control("offset", 0) as i64;
    let tick = (t*number_control("rate", 2))%7;
    let grab = 2 + shift;
    let a = PI + PI*ease_in_out(min(1, tick/2));
    let b = PI - PI*ease_in_out(clamp((tick - grab)/2, 0, 1));
    for i in 2 {
        let x = 51 + i*58.0;
        for j in 24 {
            let angle = j*PI/12;
            line_w(x + 25*cos(angle), 46 + 25*sin(angle), x + 30*cos(angle), 46 + 30*sin(angle), "#dda97150", 0.6);
        }
        ring_w(x, 46, 29, "#edcb7955", 0.65);
    }
    round_rect(71, 73, 18, 3, 1, "#b88352");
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
    radial_glow(x, y, 15, "#68fce69c", "#00000000");
    quad(x - 4, y, x, y - 6, x + 4, y, x, y + 6, MINT);
    tri(x - 4, y, x, y - 6, x, y + 5, WHITE);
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
