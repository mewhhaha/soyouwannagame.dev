namespace radial_menu_lesson;
import stage;
import kit;
import std;
import math;

let LOOP = 12.0;
let CX = 80.0;
let CY = 50.0;
let HOLE = 14.0;     // radius of the empty middle of the wheel
let RIM = 36.0;      // outer radius of the wheel
let NAMES = ["BLADE", "BOW", "BOMB", "SLING", "WAND", "SHIELD", "TORCH", "NET"];

struct World {
    open: bool = false, sel: i64 = 0, equipped: i64 = 0,
    wt: f64 = 0, scale: f64 = 1, sx: f64 = 0, sy: f64 = 0, repeat: f64 = 0,
}
var w = World {};

// A stick that sweeps round while the wheel is open, so every sector gets visited.
// While nobody plays, the replay is a pure function of the clock.
fn replay() -> Input {
    let t = sim_time();
    if t >= 1.0 && t < 4.4 {
        var a = 0.0;
        if t > 1.6 { a = min(t - 1.6, 1.8) / 1.8 * 4.2; }
        let m = if t < 1.4 { 0.0 } else { 0.9 };
        return Input { x: sin(a) * m, y: -cos(a) * m, action: true };
    }
    if t >= 7.0 && t < 10.2 {
        var a = 5.4;
        if t > 7.6 { a = 5.4 - min(t - 7.6, 1.6) / 1.6 * 2.6; }
        let m = if t < 7.4 { 0.0 } else { 0.9 };
        return Input { x: sin(a) * m, y: -cos(a) * m, action: true };
    }
    return Input {};
}

// The trick: the angle of the stick picks the sector. Zero degrees is straight up,
// and the sectors run clockwise. Inside the dead zone nothing is picked.
fn sector(x: f64, y: f64, n: i64) -> i64 {
    let a = atan2(x, -y);
    let k = floor(a / (6.2831853 / n) + 0.5) as i64;
    return ((k % n) + n) % n;
}

fn step(ctrl: Pad, wheel: bool, dead: f64, slow: bool) {
    w.sx = ctrl.x;
    w.sy = ctrl.y;
    let m = hypot(ctrl.x, ctrl.y);
    if ctrl.action && !w.open {
        w.open = true;
        w.sel = w.equipped;
        w.repeat = 0;
    }
    if w.open && !ctrl.action {
        w.open = false;
        w.equipped = w.sel;
    }
    if w.open {
        if wheel {
            if m > dead { w.sel = sector(ctrl.x, ctrl.y, 8); }
        } else {
            // A list moves one row at a time, and repeats while the stick is held.
            w.repeat = max(0.0, w.repeat - STEP);
            if abs(ctrl.y) > 0.5 && w.repeat <= 0 {
                w.sel = clamp(w.sel + (if ctrl.y > 0 { 1 } else { -1 }), 0, 7);
                w.repeat = 0.28;
            }
        }
    }
    // While the wheel is open the world slows down.
    let goal = if w.open && slow { 0.12 } else { 1.0 };
    w.scale = approach(w.scale, goal, 6.0 * STEP);
    w.wt += STEP * w.scale;
}

// Small generic icons, drawn from lines and ovals.
fn icon(i: i64, x: f64, y: f64, c: const u8[:]) {
    if i == 0 {
        line(x - 4, y + 4, x + 4, y - 4, c);
        line(x - 3, y - 1, x + 1, y + 3, c);
    } else if i == 1 {
        line(x - 3, y - 5, x - 3, y + 5, c);
        line(x - 3, y - 5, x + 4, y, c);
        line(x - 3, y + 5, x + 4, y, c);
    } else if i == 2 {
        ell(x, y + 1, 3.5, 3.5, c);
        line(x + 2, y - 2, x + 4, y - 5, c);
    } else if i == 3 {
        line(x, y + 5, x, y, c);
        line(x, y, x - 4, y - 5, c);
        line(x, y, x + 4, y - 5, c);
        ell(x, y - 2, 1.2, 1.2, c);
    } else if i == 4 {
        line(x - 4, y + 5, x + 2, y - 1, c);
        cross(x + 3, y - 3, c, 3);
    } else if i == 5 {
        quad(x - 4, y - 4, x + 4, y - 4, x + 3, y + 2, x - 3, y + 2, c);
        quad(x - 3, y + 2, x + 3, y + 2, x, y + 6, x, y + 6, c);
    } else if i == 6 {
        line(x - 1, y + 5, x + 1, y - 1, c);
        ell(x + 1.5, y - 3, 2, 3, c);
    } else {
        ring(x, y, 4, c);
        line(x - 4, y, x + 4, y, c);
        line(x, y - 4, x, y + 4, c);
    }
}

fn at(deg: f64, r: f64, cx: f64, cy: f64) -> f64, f64 {
    let a = deg * 3.14159265 / 180.0;
    return cx + r * sin(a), cy - r * cos(a);
}

// One wedge of the ring, cut into a few slices so the edges follow the circle.
fn wedge(i: i64, c: const u8[:]) {
    let from = i * 45.0 - 22.5 + 1.0;
    for s in 4 {
        let a0 = from + s * 10.25;
        let a1 = a0 + 10.25;
        let x0, y0 = at(a0, HOLE + 2, CX, CY);
        let x1, y1 = at(a1, HOLE + 2, CX, CY);
        let x2, y2 = at(a1, RIM, CX, CY);
        let x3, y3 = at(a0, RIM, CX, CY);
        quad(x0, y0, x1, y1, x2, y2, x3, y3, c);
    }
}

export "radial-menu" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let wheel = toggle("wheel");
    let slow = toggle("slow");
    let dead = number_control("dead", 0.3);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(if playing() { Input {} } else { replay() }), wheel, dead, slow);
    }

    // The world: red orbs circling a post. Their streaks vanish when time slows.
    let dim = if w.open && slow { 0.55 } else { 1.0 };
    draw_image("bg/noir-alley.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.74)");
    rect(0, 0, 160, 100, "#1a2540");
    ring(CX, CY, 20, "#233156");
    ring(CX, CY, 44, "#233156");
    opacity(dim);
    for o in 5 {
        let r = 22.0 + o * 7.0;
        let speed = 1.1 + o * 0.15;
        for k in 5 {
            let ang = (w.wt - k * 0.05 * w.scale) * speed + o * 1.3;
            opacity(dim * (1.0 - k / 5.0));
            ell(CX + cos(ang) * r * 1.4, CY + sin(ang) * r * 0.9, 2.6 - k * 0.3, 2.6 - k * 0.3, RED);
        }
    }
    opacity(1);

    label("EQUIPPED", 4, 4, "#9aa0c8", 4.0);
    icon(w.equipped, 8, 17, WHITE);
    label(NAMES[w.equipped], 16, 14, WHITE, 5.0);
    label(if w.open && slow { "TIME SLOWED" } else { "TIME NORMAL" }, 156, 4, if w.open && slow { GOLD } else { "#9aa0c8" }, 4.0, 2.0);

    if !w.open {
        label("HOLD X", 80, 90, "#6d7299", 4.5, 1.0);
        return;
    }

    if wheel {
        for i in 8 {
            let c = if i == w.sel { "#4f7fe0" } else { "rgba(14,16,34,0.88)" };
            wedge(i, c);
            let ix, iy = at(i * 45.0, (HOLE + RIM) / 2 + 1, CX, CY);
            icon(i, ix, iy, if i == w.sel { WHITE } else { "#9aa0c8" });
        }
        // The stick: its dot inside the hole, and the dead zone it must leave first.
        ell(CX, CY, HOLE - 1, HOLE - 1, "rgba(14,16,34,0.88)");
        ring(CX, CY, (HOLE - 1) * dead, "#6d7299", 2, 2);
        let m = hypot(w.sx, w.sy);
        let out = m > dead;
        if m > 0.01 { line(CX, CY, CX + w.sx / max(m, 1.0) * (HOLE - 3), CY + w.sy / max(m, 1.0) * (HOLE - 3), if out { GOLD } else { "#6d7299" }); }
        ell(CX + w.sx / max(m, 1.0) * m * (HOLE - 3), CY + w.sy / max(m, 1.0) * m * (HOLE - 3), 1.8, 1.8, if out { GOLD } else { "#6d7299" });
        label(NAMES[w.sel], CX, CY + RIM + 4, WHITE, 5.0, 1.0);
        var deg = atan2(w.sx, -w.sy) * 180.0 / 3.14159265;
        if deg < 0 { deg += 360.0; }
        label("ANGLE", 156, 76, "#9aa0c8", 4.0, 2.0);
        label_number(if out { deg } else { 0.0 }, 0, 156, 82, if out { GOLD } else { "#6d7299" }, 7.0, 2.0);
    } else {
        // The plain list for comparison.
        box(48, 11, 64, 80, "#2a2f48");
        rect(49, 12, 62, 78, "rgba(14,16,34,0.9)");
        for i in 8 {
            let y = 14.0 + i * 9.5;
            if i == w.sel { rect(50, y, 60, 9, "#4f7fe0"); }
            save();
            translate(58, y + 4.5);
            scale(0.6, 0.6);
            icon(i, 0, 0, if i == w.sel { WHITE } else { "#9aa0c8" });
            restore();
            label(NAMES[i], 68, y + 2, if i == w.sel { WHITE } else { "#9aa0c8" }, 4.5);
        }
    }
}
