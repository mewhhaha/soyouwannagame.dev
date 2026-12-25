namespace looping_hallway_lesson;
import stage;
import std;
import math;

// The hallway is one short piece, 20 units long. The player walks into the door at the end,
// and at the moment the screen is black they are put back at the start. Nothing is built twice.
let L = 20.0;            // hallway length
let SPEED = 4.0;         // walking speed, units per second
let WALK = L / SPEED;    // seconds from the start to the end door
let LOOP = WALK + 0.2;   // plus a short moment in the dark where the swap happens

// ---- The hallway, built once from miniatures. ----
// We look along -y, so something d units down the hall stands at y = -10 * d.

let HALF = 15.0;         // from the middle to a wall
let TALL = 32.0;
let EYE = 17.0;
fn away(d: f64) -> f64 { return -10 * d; }

let PAPER = ["#4fb8c8", "#5aa8c8", "#7a94d0", "#9a7ad0", "#b05cb8", "#b8407c"];
let STRIPE = ["#6fd0d8", "#78bcd8", "#94a8dc", "#b290dc", "#c878c8", "#cc5c8c"];

fn shell(level: i64) {
    let mid = away(L / 2);
    shape3(BLOCK, 80, mid, -1, HALF * 2, 208, 2, "#c87a4a");
    for i in 26 { shape3(CUBE, 80, away(i * 0.8), 0.02, HALF * 2, 0.4, 0.1, "#9a5636"); }
    shape3(BLOCK, 80, mid, 0.2, 15, 200, 0.5, "#ffd23c");
    shape3(BLOCK, 80, mid, 0.35, 12.6, 200, 0.5, "#ff4a6e");
    for i in 13 { shape3(CUBE, 80, away(0.8 + i * 1.5), 0.62, 4.4, 4.4, 0.1, "#ff8aa0", 0, PI / 4); }
    // The ceiling gives out its own colour, so that it does not put the hall in shadow.
    shape3(CUBE, 80, mid, TALL + 1, HALF * 2, 208, 2, "#4a3478", NEON);
    for s in 2 {
        let side = s * 2 - 1.0;
        let x = 80 + side * HALF;
        shape3(CUBE, x + side, mid, TALL / 2, 2, 208, TALL, PAPER[level]);
        for i in 26 { shape3(CUBE, x - side * 0.05, away(0.2 + i * 0.8), TALL / 2 + 4, 0.3, 3.6, TALL - 9, STRIPE[level]); }
        // Panels along the bottom.
        shape3(CUBE, x - side * 0.3, mid, 4.6, 0.8, 208, 9.2, "#fff0d8");
        shape3(BLOCK, x - side * 0.7, mid, 9.6, 1.6, 208, 1.2, "#ffffff");
        shape3(BLOCK, x - side * 0.7, mid, 0.9, 1.4, 208, 1.8, "#e8c8a0");
        for i in 17 { shape3(BLOCK, x - side * 0.8, away(0.6 + i * 1.2), 5.2, 0.5, 8, 5, "#ffe2bc"); }
        shape3(BLOCK, x - side * 0.8, mid, TALL - 1, 1.8, 208, 2, "#fff0d8");
    }
}

// Stand something against a wall, facing into the hall. side is -1 for left and 1 for right.
fn on_wall(side: f64, d: f64, z: f64, tilt: f64) {
    push3(80 + side * (HALF - 0.4), away(d), z, side * PI / 2);
    push3(0, 0, 0, 0, 0, tilt);
}
fn off_wall() { pop3(); pop3(); }

// Family portraits. Every loop they hang a little more crooked, and from loop 3 they watch you.
fn portrait(k: i64, side: f64, d: f64, level: i64, walked: f64) {
    let tilt = [0.09, -0.11, 0.1, -0.08][k] * level;
    on_wall(side, d, 19.5, tilt);
    let watch = level >= 3;
    shape3(ROUND, 0, 0.5, 0, 12, 1.6, 12.6, "#ffc23c", METAL);
    shape3(ROUND, 0, 1.2, 0, 9.8, 1, 10.4, if watch { "#5a1f6a" } else { ["#8fe0ff", "#ffc8dc", "#c8f0a0", "#ffe0a0"][k] });
    let fur = ["#ff9a3c", "#f4f0ff", "#b07848", "#8a94b8"][k];
    shape3(BALL, 0, 1.6, -4, 8, 1.6, 5, ["#4a5ad8", "#ff5f8a", "#35b87a", "#8a5cf0"][k]);
    shape3(BALL, 0, 2.2, 0.4, 6.8, 2.6, 6.4, fur);
    shape3(BALL, 0, 3.3, -0.9, 3, 1.4, 2.2, "#fff6ea");
    shape3(BALL, 0, 3.9, -0.3, 1.1, 0.7, 0.8, "#3a1c3c");
    for j in 2 {
        let s = j * 2 - 1.0;
        if k == 1 { shape3(BALL, s * 1.5, 1.8, 4.6, 1.8, 1.4, 5, fur); }
        else if k == 2 { shape3(BALL, s * 2.8, 1.8, 3.2, 2.4, 1.4, 2.4, fur); }
        else { shape3(CONE, s * 2.3, 1.8, 3.9, 2.4, 1.4, 3, fur, 0, 0, 0, s * 0.2); }
        if watch {
            // Wide eyes that turn toward you as you go by.
            let look = clamp((walked - d) * 0.4, -0.7, 0.7) * side;
            shape3(BALL, s * 1.6, 3.2, 1.2, 2.6, 1.4, 2.6, "#fff27a", NEON);
            shape3(BALL, s * 1.6 + look, 3.9, 1.2, 1, 0.8, 1.2, "#3a0c2c");
        } else {
            shape3(BALL, s * 1.5, 3.4, 1.1, 1, 0.8, 1.4, "#2a1448");
        }
    }
    if watch { for j in 4 { shape3(CONE, -1.2 + j * 0.8, 4, -2, 0.8, 0.6, 1, "#ffffff", 0, 0, 0, PI); } }
    off_wall();
}

// A side door. It opens a little more each loop, and something looks out.
fn side_door(d: f64, open: f64, t: f64) {
    on_wall(1, d, 0, 0);
    shape3(ROUND, 0, 0.4, 12.5, 15, 1.6, 26, "#fff0d8");
    if open > 0 {
        shape3(CUBE, 0, 1.3, 11.5, 11.6, 0.3, 22.6, "#1a0c38", NEON);
        let blink = if (t * 0.7) % 1 < 0.06 { 0.2 } else { 1.0 };
        for j in 2 { shape3(BALL, 2.4 + j * 2.6, 1.8, 15, 1.8, 0.8, 2.6 * blink, "#ffe84a", NEON); }
        for j in 2 { shape3(BALL, 2.5 + j * 2.6, 2.3, 15, 0.7, 0.6, 1.5 * blink, "#3a0c2c"); }
    }
    push3(-5.8, 1.4, 0, open);
    shape3(ROUND, 5.8, 0, 11.5, 11.6, 1.2, 22.6, "#ff8a4a");
    for j in 2 { shape3(ROUND, 5.8, 0.6, 6.4 + j * 10, 8, 0.6, 8, "#ffa86a"); }
    shape3(BALL, 10.2, 1.2, 11, 1.8, 1.8, 1.8, "#ffd23c", METAL);
    pop3();
    off_wall();
}

fn furniture(level: i64, walked: f64, t: f64) {
    portrait(0, -1, 4.6, level, walked);
    portrait(1, 1, 7.2, level, walked);
    portrait(2, -1, 11.4, level, walked);
    portrait(3, 1, 15.6, level, walked);
    side_door(4.4, if level >= 1 { 0.5 + 0.12 * level } else { 0.0 }, t);
    side_door(12.4, if level >= 3 { 0.9 } else { 0.0 }, t + 0.6);
    // A window on the left. It is day, then dusk, then something looks in.
    on_wall(-1, 8, 19, 0);
    shape3(ROUND, 0, 0.4, 0, 15, 1.4, 18, "#ffffff");
    shape3(CUBE, 0, 1, 0, 12.6, 0.8, 15.6, ["#8fe4ff", "#ffc890", "#ff8a8a", "#6a4ac0", "#3a2a8c", "#2a1258"][level], NEON);
    if level >= 4 { shape3(BALL, 0, 1.4, 0, 9, 0.8, 9, "#ffe84a", NEON); shape3(BALL, 2 * sin(t), 1.9, 0, 2, 0.8, 7, "#2a0c38"); }
    shape3(BLOCK, 0, 1.8, 0, 0.9, 0.8, 15.6, "#ffffff");
    shape3(BLOCK, 0, 1.8, 0, 12.6, 0.8, 0.9, "#ffffff");
    off_wall();
    // A plant on a table. It wilts, then grows teeth.
    push3(69, away(14.4), 0);
    shape3(DRUM, 0, 0, 4, 1.4, 1.4, 8, "#a85a3c");
    shape3(DRUM, 0, 0, 8.4, 8, 8, 1, "#c87a4a");
    shape3(DRUM, 0, 0, 10.8, 4.6, 4.6, 4, "#4a8cff");
    if level < 3 {
        let droop = 0.35 + level * 0.45;
        for j in 6 { push3(0, 0, 12.4, j * 1.047, 0, droop); shape3(BALL, 0, 0, 3.4, 2.4, 1.6, 7, if level < 2 { "#4fd070" } else { "#a8b050" }); pop3(); }
    } else {
        for j in 4 { shape3(BALL, sin(t * 2 + j * 0.6) * j * 0.5, 0, 13 + j * 1.9, 2, 2, 2.6, "#4fd070"); }
        push3(sin(t * 2 + 2.4) * 2, 0, 21, 0, -0.2);
        shape3(BALL, 0, 0, 0, 8, 7, 6.6, "#c84ae0");
        shape3(BALL, 0, 2.4, -0.4, 5.6, 3.6, 2.6 + sin(t * 6), "#5a0c3c");
        for j in 4 { shape3(CONE, -1.8 + j * 1.2, 4, 0.8, 1, 0.8, 1.4, "#ffffff", 0, 0, 0, PI); }
        pop3();
    }
    pop3();
    // A teddy on the floor. Each loop it sits closer to the start.
    let ted = 17.5 - level * 2.3;
    push3(88.6, away(ted), 0.4, 0.25 + 0.05 * sin(t * 3), 0, 0, 1.1);
    let coat = if level >= 4 { "#9a4ae0" } else { "#d8945a" };
    shape3(BALL, 0, 0, 3.4, 6, 5, 6.4, coat);
    shape3(BALL, 0, 1.6, 3.2, 4, 2.6, 4.4, "#ffe2bc");
    shape3(BALL, 0, 0.4, 8.4, 6.4, 5.6, 5.8, coat);
    shape3(BALL, 0, 3, 7.6, 2.8, 1.6, 2, "#ffe2bc");
    for j in 2 {
        let s = j * 2 - 1.0;
        shape3(BALL, s * 2.5, 0, 11, 2.4, 1.6, 2.4, coat);
        shape3(BALL, s * 2.4, 3.4, 1.2, 2.6, 4.4, 2.6, coat);
        shape3(BALL, s * 3.4, 1.4, 4.4, 2, 2.6, 3.6, coat);
        shape3(BALL, s * 1.4, 3, 9.2, if level >= 3 { 1.7 } else { 0.9 }, 0.8, if level >= 3 { 1.9 } else { 1.1 }, if level >= 3 { "#ff3f6e" } else { "#2a1448" }, if level >= 3 { NEON } else { 0.0 });
    }
    pop3();
}

// Three lamps on cords. They swing more each loop, and start to flicker.
fn lamps(level: i64, t: f64) {
    for i in 3 {
        let d = 3.0 + 6.5 * i;
        var on = true;
        if level >= 2 { on = scenic_seed(floor(t * 11) + i * 31) > 0.06 * level; }
        push3(80, away(d), TALL, 0, 0, (0.03 + 0.05 * level) * sin(t * 1.9 + i * 2));
        rod3(0, 0, 0, 0, 0, -4, 0.3, "#2a1a4c");
        shape3(CONE, 0, 0, -5, 8, 8, 4.6, if level >= 4 { "#c83ae0" } else { "#ffb52e" });
        shape3(BALL, 0, 0, -7.4, 3.4, 3.4, 3.4, if on { "#fff6c0" } else { "#6a5a8c" }, if on { NEON } else { 0.0 });
        pop3();
        if on { light3(80, away(d), TALL - 10, 46 - level * 3); }
    }
}

// The door at the end is a black opening, so the screen is dark by itself as we walk in.
fn far_end(level: i64) {
    let y = away(L);
    shape3(CUBE, 80, y - 2, TALL / 2, HALF * 2, 2, TALL, PAPER[level]);
    shape3(CUBE, 80, y - 0.8, 4.6, HALF * 2, 0.8, 9.2, "#fff0d8");
    shape3(ROUND, 80, y - 0.4, 13, 19, 2, 27, "#ffd23c");
    shape3(CUBE, 80, y + 0.7, 12, 14.6, 0.4, 24, "#07030f", NEON);
}

// The map of the hall: one strip, the walker on it, and the jump from the end to the start.
fn map_strip(walked: f64, seam: bool) {
    grad_rect(0, 76, 160, 24, "#2c1a6e", "#22145a");
    rect(0, 76, 160, 0.8, "#5a48b8");
    let x0 = 14.0;
    let k = 132.0 / L;
    round_rect(x0 - 2, 86.4, 136, 9.6, 2, "#17103f");
    round_rect(x0, 88, 132, 6.4, 1, "#ff5f7c");
    rect(x0, 88, walked * k, 6.4, "#ffc23c");
    for i in 3 { ell(x0 + (3 + 6.5 * i) * k, 91.2, 1.2, 1.2, "#fff6c0"); }
    round_rect(x0 - 3, 85.6, 3.4, 11.2, 1, "#4fe0a0");
    round_rect(x0 + 131.6, 85.6, 3.4, 11.2, 1, "#ffffff");
    let px = x0 + walked * k;
    ell(px, 91.2, 3.6, 3.6, "#2c1a6e");
    ell(px, 91.2, 2.8, 2.8, "#ffffff");
    if seam {
        // Leave through the end door, arrive back at the start door.
        line_w(x0 + 133.4, 84.8, x0 + 133.4, 81, "#ffd23c", 0.9);
        line_w(x0 + 133.4, 81, x0 - 1.4, 81, "#ffd23c", 0.9, 2.4, 1.8);
        line_w(x0 - 1.4, 81, x0 - 1.4, 83, "#ffd23c", 0.9);
        tri(x0 - 3.6, 82.6, x0 + 0.8, 82.6, x0 - 1.4, 85.4, "#ffd23c");
        round_rect(50, 78, 60, 6.4, 2, "#2a1868");
        label("BACK TO THE START", 80, 79.2, "#ffe27a", 4.2, 1);
    }
}

export "looping-hallway" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let change = toggle("change");
    let show_seam = toggle("seam");
    let n = floor(time / LOOP) as i64;
    let phase = time - (n as f64) * LOOP;
    let walked = min(phase * SPEED, L);
    let level = if change { min(n, 5) } else { 0 };
    // Subtle organic footsteps camera bob.
    let bob = 0.036 * abs(sin(phase * 4.4)) - 0.018;

    // Dark at the end door and fading in again at the start. The swap happens in the dark.
    var dark = clamp((walked - (L - 3.0)) / 2.4, 0.0, 1.0);
    if phase > WALK { dark = 1.0; }
    dark = max(dark, 1.0 - clamp(phase / 0.6, 0.0, 1.0));
    let seam_flash = if show_seam && phase < 0.35 { 1.0 - phase / 0.35 } else { 0.0 };

    // The camera stands in the hall at eye height and looks a little down.
    scene3(time, 0.012 * sin(time * 2.2), 0.17, 3.8, "#1c0c3c", "#1c0c3c", 80 + 0.4 * sin(time * 4.4), away(walked + 1.9), EYE + bob * 14 - 3.4, 20);
    shell(level);
    far_end(level);
    furniture(level, walked, time);
    lamps(level, time);
    finish3();
    opacity(dark);
    rect(0, 0, 160, 76, "#07030f");
    opacity(1);
    map_strip(walked, show_seam);

    round_rect(3, 3, 32, 9.4, 3, if level >= 3 { "rgba(150,24,60,0.95)" } else { "rgba(44,26,110,0.94)" });
    label("LOOP", 7, 5.6, if level >= 3 { "#ffd0d8" } else { "#c8baff" }, 4.4);
    label_number((n + 1) as f64, 0, 31, 5.4, WHITE, 4.8, 2);

    if seam_flash > 0 {
        opacity(seam_flash);
        for i in 3 { box(1 + i * 0.6, 1 + i * 0.6, 158 - i * 1.2, 74 - i * 1.2, "#ffd23c"); }
        opacity(1);
    }
}
