namespace offscreen_arrows_lesson;
import stage;
import kit;
import std;
import math;

let LOOP = 8.0;
let SPEED = 80.0;
// Where the five flags stand in the world, measured from where the player starts.
let FLAG_X = [110.0, 60.0, -70.0, -110.0, -10.0];
let FLAG_Y = [-20.0, 90.0, 60.0, -50.0, -110.0];
let COLOURS = ["#ffd447", "#ff769d", "#8ae2cf", "#6fa8ff", "#b58cff"];

struct World { x: f64 = 0, y: f64 = 0, found: bool[5] = [false; 5], next: i64 = 0, facing: f64 = 1 }
var w = World {};

// Walk to each flag in turn.
fn replay() -> Input {
    if w.next >= 5 { return Input {}; }
    let dx = FLAG_X[w.next] - w.x;
    let dy = FLAG_Y[w.next] - w.y;
    let len = max(0.001, hypot(dx, dy));
    return Input { x: dx / len, y: dy / len };
}

fn step(ctrl: Pad) {
    var sx = ctrl.x;
    var sy = ctrl.y;
    let m = hypot(sx, sy);
    if m > 1 {
        sx = sx / m;
        sy = sy / m;
    }
    w.x = w.x + sx * SPEED * STEP;
    w.y = w.y + sy * SPEED * STEP;
    if sx > 0.1 { w.facing = 1; } else if sx < -0.1 { w.facing = -1; }
    for i in 5 {
        if !w.found[i] && hypot(FLAG_X[i] - w.x, FLAG_Y[i] - w.y) < 7 { w.found[i] = true; }
    }
    if w.next < 5 && w.found[w.next] { w.next += 1; }
}

fn tuft(ix: i64, iy: i64) -> i64 { abs(ix * 7919 + iy * 104729 + ix * iy * 13) % 100 }

// The trick, in one function. The target is somewhere off the screen. Follow the straight
// line from the centre of the screen toward it, and stop where that line meets the
// screen's edge, pulled in by a margin.
fn edge_point(dx: f64, dy: f64, margin: f64) -> f64, f64 {
    let hx = 80.0 - margin;
    let hy = 50.0 - margin;
    // How far along the line each edge is. Whichever is reached first wins.
    let tx = if abs(dx) > 0.001 { hx / abs(dx) } else { 1000.0 };
    let ty = if abs(dy) > 0.001 { hy / abs(dy) } else { 1000.0 };
    let t = min(tx, ty);
    return 80.0 + dx * t, 50.0 + dy * t;
}

fn arrow(x: f64, y: f64, dx: f64, dy: f64, c: const u8[:]) {
    let len = hypot(dx, dy);
    let ux = dx / len;
    let uy = dy / len;
    let nx = -uy;
    let ny = ux;
    // Dark outline first, so the arrow reads on any ground.
    quad(x + ux * 6.0, y + uy * 6.0, x - ux * 3.5 + nx * 5.0, y - uy * 3.5 + ny * 5.0,
         x - ux * 1.0, y - uy * 1.0, x - ux * 3.5 - nx * 5.0, y - uy * 3.5 - ny * 5.0, INK);
    quad(x + ux * 4.5, y + uy * 4.5, x - ux * 2.5 + nx * 3.4, y - uy * 2.5 + ny * 3.4,
         x - ux * 0.5, y - uy * 0.5, x - ux * 2.5 - nx * 3.4, y - uy * 2.5 - ny * 3.4, c);
}

export "offscreen-arrows" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let arrows = toggle("arrows");
    let margin = number_control("margin", 9);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(if playing() { Input {} } else { replay() }));
    }

    // The ground: a checker and some bushes, so walking shows.
    draw_image("bg/glade.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.54)");
    let cx0 = floor((w.x - 80) / 20.0) as i64;
    let cy0 = floor((w.y - 50) / 20.0) as i64;
    for j in 7 {
        for i in 9 {
            let ix = cx0 + i;
            let iy = cy0 + j;
            let sx = 80 + ix * 20.0 - w.x;
            let sy = 50 + iy * 20.0 - w.y;
            if (ix + iy) % 2 == 0 { rect(sx, sy, 20, 20, "#203530"); }
            let h = tuft(ix, iy);
            if h < 35 {
                let bx = sx + 4 + (h % 7) * 2.0;
                let by = sy + 5 + (h % 5) * 2.5;
                ell(bx, by + 2, 4.5, 2.0, "#14211f");
                ell(bx, by, 4, 3.4, "#2e5a46");
                ell(bx - 1, by - 1, 2.4, 2, "#3b7358");
            }
        }
    }

    // The flags. One in view is drawn where it stands. One out of view gets an arrow.
    var shown = 0;
    for i in 5 {
        if w.found[i] { shown += 1; }
        if !w.found[i] {
            let dx = FLAG_X[i] - w.x;
            let dy = FLAG_Y[i] - w.y;
            let on_screen = abs(dx) < 80.0 - margin && abs(dy) < 50.0 - margin;
            if on_screen {
                let bob = sin(time * 4 + i) * 1.0;
                ell(80 + dx, 50 + dy + 4, 4, 1.6, "#0f1a18");
                line(80 + dx, 50 + dy + 3, 80 + dx, 50 + dy - 8 + bob, "#e8e8f4");
                quad(80 + dx, 50 + dy - 8 + bob, 80 + dx + 7, 50 + dy - 6 + bob, 80 + dx + 7, 50 + dy - 3 + bob, 80 + dx, 50 + dy - 2 + bob, COLOURS[i]);
            } else if arrows {
                let ex, ey = edge_point(dx, dy, margin);
                line(80, 50, ex, ey, COLOURS[i], 1.5, 3);
                arrow(ex, ey, dx, dy, COLOURS[i]);
                // The distance, set a little inward so it stays on the screen.
                let len = hypot(dx, dy);
                let lx = ex - dx / len * 14;
                let ly = ey - dy / len * 9 - 2;
                label_number(len / 8.0, 0, lx, ly, WHITE, 4.5, 1.0);
            }
        }
    }

    // The player: a small blue knight in the middle of the screen.
    ell(80, 56, 5, 2, "#0f1a18");
    ell(80, 50, 5, 5.5, "#2a4a9a");
    ell(80, 49, 4.2, 4.6, SKY);
    ell(80 + 1.5 * w.facing, 47.5, 1.2, 1.6, WHITE);
    ell(80 + 2.0 * w.facing, 47.8, 0.6, 0.9, INK);

    label("FLAGS", 4, 4, "#c8d0e8", 4.5);
    label_number(shown, 0, 28, 4, GOLD, 4.5);
    label("/ 5", 32, 4, "#c8d0e8", 4.5);
}
