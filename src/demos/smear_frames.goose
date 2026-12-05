namespace smear_frames_lesson;
import stage;
import std;
import math;

// A quick attack is only a few frames long. At 60 frames a second a swing that takes 50
// milliseconds is three drawings, and each one is far from the last, so the blade seems to jump.
// A smear frame fixes that: the in-between drawing stretches the blade into the arc it crosses,
// and the eye joins the poses into one fast motion.
// The animation below is a plain list of poses, one per frame. Slow it down to see the frames.

let FPS = 60.0;
let LOOP = 40;       // frames in the whole animation
let SWING = 17;      // the swing is frames 17, 18 and 19
let DEG = PI / 180.0;

// Where the blade points in each frame, in degrees from straight up, clockwise.
fn blade_angle(f: i64) -> f64 {
    if f < SWING { return mix_value(-35.0, -55.0, ease_in_out(f / 16.0)); }  // wind up
    if f == 17 { return 5.0; }
    if f == 18 { return 70.0; }
    if f == 19 { return 125.0; }                                                // the hit
    if f < 33 { return mix_value(125.0, 105.0, (f - 19) / 13.0); }              // follow through
    return mix_value(105.0, -35.0, ease_in_out((f - 33) / 7.0));                // come back
}

// A thick line, drawn as a quad.
fn bar(x1: f64, y1: f64, x2: f64, y2: f64, w: f64, col: const u8[:]) {
    let len = max(0.001, hypot(x2 - x1, y2 - y1));
    let nx = -(y2 - y1) / len * w / 2;
    let ny = (x2 - x1) / len * w / 2;
    quad(x1 + nx, y1 + ny, x2 + nx, y2 + ny, x2 - nx, y2 - ny, x1 - nx, y1 - ny, col);
}

// The smear: a crescent that joins the blade's last pose to this one. It is thin and faint where
// the blade came from and wide and bright where it is now, so it points the way it moved.
fn smear(hx: f64, hy: f64, from: f64, to: f64) {
    let slices = 28;
    for i in slices {
        let a0 = mix_value(from, to, i / (slices * 1.0)) * DEG;
        let a1 = mix_value(from, to, (i + 1.0) / slices) * DEG;
        let k = (i + 1.0) / slices;
        let inner = 31 - 20 * pow(k, 0.8);
        let outer = 33;
        opacity(0.12 + 0.78 * k);
        quad(hx + inner * sin(a0), hy - inner * cos(a0), hx + outer * sin(a0), hy - outer * cos(a0),
             hx + outer * sin(a1), hy - outer * cos(a1), hx + inner * sin(a1), hy - inner * cos(a1), "#dff2ff");
    }
    opacity(1);
}

// A stand-in swordsman, drawn with feet at (0, 0) in whatever scale the caller has set.
fn swordsman(f: i64, smeared: bool) {
    let a = blade_angle(f);
    let lean = a * 0.05;
    // Legs and cloak.
    bar(-4, 0, -4 + lean * 0.3, -12, 4.2, "#2a2d5c");
    bar(5, 0, 5 + lean * 0.2, -12, 4.2, "#2a2d5c");
    quad(-9 + lean, -12, 9 + lean, -12, 11 + lean * 0.4, -29, -11 + lean * 0.4, -29, "#2fae92");
    ell(lean * 0.4, -29, 11, 3.2, "#2fae92");
    // Head with a hood, and one eye.
    ell(lean * 0.4 + 1, -35, 6.6, 6.8, "#1f6d62");
    ell(lean * 0.4 + 3, -35, 4.6, 4.2, "#f3d7b6");
    ell(lean * 0.4 + 4.6, -35.4, 0.9, 1.1, "#1b1d3a");
    // The arm and the blade. The arm turns with the blade but not as far.
    let sx = lean * 0.4 + 11;
    let sy = -23.0;
    let arm = (25 + a * 0.4) * DEG;
    let hx = sx + 11 * sin(arm);
    let hy = sy - 11 * cos(arm);
    let r = a * DEG;
    // A smeared frame draws the crescent behind the blade.
    if smeared && (f == 17 || f == 18) { smear(hx, hy, blade_angle(f - 1), a); }
    bar(sx, sy, hx, hy, 3.4, "#1f6d62");
    ell(hx, hy, 2.2, 2.2, "#f3d7b6");
    bar(hx - 3 * cos(r), hy - 3 * sin(r), hx + 3 * cos(r), hy + 3 * sin(r), 1.6, "#ffd447");
    let tx = hx + 32 * sin(r);
    let ty = hy - 32 * cos(r);
    quad(hx + 1.4 * cos(r), hy + 1.4 * sin(r), hx - 1.4 * cos(r), hy - 1.4 * sin(r), tx, ty, tx, ty, "#e8f1ff");
}

export "smear-frames" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let smeared = toggle("smear");
    let speed = number_control("speed", 0.2);
    // The game clock: whole frames only. This is the whole trick of the lesson: there is no
    // frame between 17 and 18 to draw anything else in.
    let frame = (floor(time * speed * FPS) as i64) % LOOP;

    rect(0, 0, W, H, "#121330");
    ell(128, 36, 14, 14, "#262a5c");
    rect(0, 62, W, 38, "#1b1d44");
    rect(0, 62, W, 1, "#34388a");

    save();
    translate(56, 62);
    scale(0.84, 0.84);
    ell(2, 1, 15, 3, "rgba(0,0,0,.35)");
    swordsman(frame, smeared);
    restore();

    // The poses either side of the swing, as a film strip. The current frame has a bright border.
    for i in 5 {
        let f = 16 + i;
        let x = 12 + i * 29.0;
        rect(x, 66, 26, 26, "#0c0d24");
        save();
        translate(x + 10, 90);
        scale(0.31, 0.31);
        swordsman(f, smeared);
        restore();
        if f == frame { box(x - 1, 65, 28, 28, SUN); }
        label_number(f, 0, x + 13, 93.8, if f == frame { "#ffd447" } else { "#8d93b8" }, 3.4, 1.0);
    }

    label("frame", 4, 4, "#8d93b8", 4.5);
    label_number(frame, 0, 24, 4, WHITE, 4.5);
    label("speed", 118, 4, "#8d93b8", 4.5);
    label_number(speed, 2, 156, 4, WHITE, 4.5, 2.0);
}
