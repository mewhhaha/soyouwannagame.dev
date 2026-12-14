namespace light_exposure_lesson;
import stage;
import std;
import math;

// Integrate time outside safe water. Replaying a route from the same
// starting value lets the player compare two paths at any point in time.
fn route(u: f64, offset: f64) -> f64, f64 {
    return 10 + 140*u, 64 - offset*sin(PI*u);
}

fn lit(x: f64, y: f64, r: f64) -> bool {
    return hypot(x - 46, y - 32) < r || hypot(x - 113, y - 38) < r;
}

export "light-exposure" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    grad_rect(0, 0, 160, 100, "#071627", "#17404b");
    for i in 165 {
        let x = scenic_seed(i)*160;
        let y = scenic_seed(i + 210)*100;
        line_w(x, y, x + 2 + sin(t + i)*1.5, y, "#6efae13f", 0.5);
    }
    let radius = number_control("radius", 25);
    let offset = if hover { clamp(70 - py, 0, 43) } else { number_control("bend", 22) };
    for i in 2 {
        let x = 46 + i*67.0;
        let y = 32 + i*6.0;
        radial_glow(x, y, radius, "#f7d98099", "#ffd87f00");
        ring_w(x, y, radius, "#ffecaf68", 0.5);
        let a = t*0.8 + i*PI;
        tri(x, y - 9, x + radius*cos(a), y - 9 + radius*sin(a), x + radius*cos(a + 0.5), y - 9 + radius*sin(a + 0.5), "#fcdb8b55");
        ell(x, y + 4, 10, 5, "#10212c");
        quad(x - 3, y + 3, x - 1.5, y - 9, x + 1.5, y - 9, x + 3, y + 3, "#c3895e");
        rect(x - 2, y - 10, 4, 3, "#fff6b8");
        tri(x - 4, y - 10, x, y - 14, x + 4, y - 10, INK);
        radial_glow(x, y - 9, 9, "#ffcc6a", "#ffe67900");
    }
    let trip = (t%7)/7;
    var fear = 22.0;
    for i in 210 {
        let x, y = route(i/210.0, offset);
        let safe = lit(x, y, radius);
        if i < trip*210 { fear = clamp(fear + (if safe { -0.26 } else { 0.48 }), 0, 100); }
        if i%4 == 0 { ell(x, y, 0.64, 0.64, if safe { GOLD } else { PINK }); }
    }
    let x, y = route(trip, offset);
    save();
    translate(x, y);
    rotate(atan2(-PI*offset*cos(PI*trip), 140));
    tri(-8, 0, -22, -5, -22, 5, "#97ffea3a");
    ell(0, 0, 9, 4, INK);
    rect(-6, -2, 10, 4, "#9f644a");
    rect(-1, -3, 3, 6, GOLD);
    radial_glow(3, 0, 8, "#ffe2a38e", "#00000000");
    restore();
    label("DREAD", 9, 87, WHITE, 5);
    rect(36, 87, 99, 5, INK); rect(37, 88, fear*0.97, 3, if fear > 60 { RED } else { GOLD });
    label_number(fear, 0, 151, 87, WHITE, 5, 2);
}
