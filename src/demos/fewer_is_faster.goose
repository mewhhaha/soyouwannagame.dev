namespace fewer_is_faster_lesson;
import stage;
import std;
import math;

// The speed-up as the rack thins out was never written as a rule. The machine moved ONE
// invader per frame, one after another, and drew it. A full rack of 55 takes 55 frames to
// get everyone one step along. With a few left, the same pass is over in a few frames.
// The designer kept the side effect, and it became the way the game builds tension.

let FPS = 60.0;
let LOOP = 40.0;
let COLS = 11;
let ROWS = 5;
let DX = 2.0;            // one step sideways
let DROP = 4.0;          // one step down at the edge
let LEFT = 6.0;
let RIGHT = 154.0;
let FLOOR = 83.0;
let ROW_COLOUR = ["#3ed598", "#3ed598", "#6fa8ff", "#c58cff", "#ff769d"];

struct Rack {
    x: f64[55] = [0.0; 55], y: f64[55] = [0.0; 55],
    legs: i64[55] = [0; 55],           // which of the two walking poses it shows
    moved: i64[55] = [-99; 55],        // the frame it last moved on
    frame: i64 = 0,
    cursor: i64 = 0,                   // the next invader in line
    last: i64 = 0,                     // the one that moved this frame
    dir: f64 = 1,
    dropping: bool = false,
    edge: bool = false,
    left: i64 = 55, constant: bool = false, ready: bool = false,
}
var rack = Rack {};

// Invaders thin out in a fixed order, the outer columns first.
fn alive(i: i64, left: i64) -> bool {
    let c = i % COLS;
    let order = if c >= 5 { 2 * (c - 5) } else { 2 * (5 - c) - 1 };
    return order * ROWS + i / COLS < left;
}

fn reset_rack(left: i64, constant: bool) {
    rack = Rack {};
    rack.left = left;
    rack.constant = constant;
    rack.ready = true;
    for i in 55 {
        rack.x[i] = 15.0 + (i % COLS) * 11;
        rack.y[i] = 18.0 + (ROWS - 1 - i / COLS) * 9;
    }
}

// The original: one invader per frame, taken in order. The ones that are gone cost nothing,
// so a thin rack gets through its turns faster.
fn step_one_per_frame() {
    var i = rack.cursor;
    while i < 55 && !alive(i, rack.left) { i += 1; }
    if i >= 55 {
        // Everyone has had a turn: a new pass starts. After a wall hit it goes down and turns.
        if rack.edge {
            rack.dir = -rack.dir;
            rack.dropping = true;
            rack.edge = false;
        } else {
            rack.dropping = false;
        }
        i = 0;
        while i < 55 && !alive(i, rack.left) { i += 1; }
    }
    if rack.dropping {
        rack.y[i] = rack.y[i] + DROP;
    } else {
        rack.x[i] = rack.x[i] + rack.dir * DX;
    }
    if rack.x[i] < LEFT || rack.x[i] + 8 > RIGHT { rack.edge = true; }
    rack.legs[i] = 1 - rack.legs[i];
    rack.moved[i] = rack.frame;
    rack.last = i;
    rack.cursor = i + 1;
}

// The other way: everyone moves a little every frame, so the speed never changes.
fn step_constant() {
    var wall = false;
    for i in 55 {
        if !alive(i, rack.left) { continue; }
        rack.x[i] = rack.x[i] + rack.dir * DX / 55;
        if rack.x[i] < LEFT || rack.x[i] + 8 > RIGHT { wall = true; }
        rack.legs[i] = (rack.frame / 28) % 2;
    }
    if wall {
        rack.dir = -rack.dir;
        for i in 55 { rack.y[i] = rack.y[i] + DROP; rack.x[i] = rack.x[i] + rack.dir * 0.5; }
    }
}

fn lowest() -> f64 {
    var low = 0.0;
    for i in 55 {
        if alive(i, rack.left) && rack.y[i] > low { low = rack.y[i]; }
    }
    return low;
}

// ---- the picture ----
// x and y are the left and back edges of an invader's 8 by 6 space on the ground.
fn invader(x: f64, y: f64, row: i64, legs: i64, hop: f64, color: const u8[:]) {
    push3(x + 4, y + 3, hop, 0, 0, 0, 1);
    shape3(ROUND, 0, 0, 4.4, 7.6, 4.6, 5, color);
    for k in 2 {
        let s = k * 2 - 1;
        // Two walking poses: feet together, feet apart.
        shape3(ROUND, s * (if legs == 0 { 1.7 } else { 3.2 }), 0.3, 1, 2, 2.6, 2.2, color);
        shape3(BLOCK, s * 1.7, 2.35, 5, 1.7, 0.4, 2, "#ffffff", NEON);
        shape3(BLOCK, s * 1.5, 2.6, 4.8, 0.8, 0.3, 1.1, "#141833");
        // Each row wears something different on top.
        if row >= 3 {
            rod3(s * 1.8, 0, 6.4, s * 3, 0, 9, 0.36, color);
            shape3(BALL, s * 3, 0, 9.3, 1.3, 1.3, 1.3, "#fff2b0", NEON);
        } else if row < 2 {
            shape3(ROUND, s * 4.2, 0, 4.6, 1.5, 2, 3, color);
        }
    }
    if row == 2 { shape3(CONE, 0, 0, 8.4, 3.4, 3, 3, "#ffffff"); }
    pop3();
}

fn moon(time: f64) {
    stars3(time);
    shape3(BLOCK, 80, 46, -4, 400, 180, 6, "#7d5fae", GRAIN);
    for i in 26 {
        // Craters: a dark dish with a pale rim.
        let x = -30 + 220 * scenic_seed(i);
        let y = -14 + 122 * scenic_seed(i + 40);
        let r = 3 + 6 * scenic_seed(i + 80);
        shape3(DRUM, x, y, -0.98, r * 2.4, r * 2.4, 0.2, "#9c7dcb", GRAIN);
        shape3(DRUM, x, y, -0.9, r * 2, r * 2, 0.2, "#5d4390", GRAIN);
    }
    shape3(BALL, 128, -120, 40, 50, 50, 50, "#3f8fe0", PLANET, time * 0.03);
    // Shelters in front of the cannon.
    for i in 4 {
        let x = 25 + i * 36.7;
        shape3(ROUND, x, 90, 2, 13, 3.4, 6, "#ff9a4d", GRAIN);
        shape3(BLOCK, x, 91.8, 0.6, 4, 0.5, 3.4, "#40304a");
    }
}

export "fewer-is-faster" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let left = clamp(number_control("left", 22), 1, 55) as i64;
    let constant = toggle("constant");
    // The rack is a pure function of time: change a control, go back in time or pass the end
    // of the loop and it is rebuilt from the start and run forward to now.
    let want = floor((time % LOOP) * FPS) as i64;
    if !rack.ready || want < rack.frame || left != rack.left || constant != rack.constant || lowest() + 8 >= FLOOR {
        reset_rack(left, constant);
    }
    while rack.frame < want {
        rack.frame += 1;
        if constant { step_constant(); } else { step_one_per_frame(); }
        if lowest() + 8 >= FLOOR { reset_rack(left, constant); rack.frame = want; }
    }

    scene3(time, 0.04 * sin(time * 0.3), 0.60, 1.0, "#0b1030", "#a24a9a", 80, 47, 3, 330);
    moon(time);
    // The line they must not reach.
    rod3(3, FLOOR + 1, -0.6, 157, FLOOR + 1, -0.6, 0.35, "#ff4f6a", NEON);
    // A little cannon on a fixed sweep, for company.
    let cx = 80 + 50 * sin(time * 0.6);
    shape3(ROUND, cx, 99, 1, 12, 6, 3.4, "#3ed598");
    shape3(BALL, cx, 98.6, 3, 6, 5, 4.4, "#7bf0c0");
    rod3(cx, 98, 3.4, cx, 92, 5.4, 0.8, "#eafff6", METAL);

    for i in 55 {
        if !alive(i, left) { continue; }
        let row = i / COLS;
        let since = rack.frame - rack.moved[i];
        var hop = 0.0;
        if !constant && since < 9 && rack.moved[i] >= 0 {
            // Recent turns glow and fade, so the sweep shows as a wave.
            let glow = 1 - since / 9.0;
            shape3(BLOCK, rack.x[i] + 4, rack.y[i] + 3, -0.8, 10.4 * glow, 8 * glow, 0.4, "#35f0b8", NEON);
            hop = 2.4 * sin(PI * since / 9.0);
        }
        invader(rack.x[i], rack.y[i], row, rack.legs[i], hop, ROW_COLOUR[row]);
    }
    if !constant {
        // The cursor: the one invader allowed to move this frame.
        let j = rack.last;
        let x = rack.x[j] + 4;
        let y = rack.y[j] + 3;
        for k in 2 {
            let s = k * 2 - 1;
            rod3(x - 5.4, y + s * 4.2, 0, x + 5.4, y + s * 4.2, 0, 0.42, "#ffffff", NEON);
            rod3(x + s * 5.4, y - 4.2, 0, x + s * 5.4, y + 4.2, 0, 0.42, "#ffffff", NEON);
        }
        shape3(CONE, x, y, 16, 4, 4, 5, "#ffffff", NEON, 0, PI);
    }
    finish3();

    opacity(0.86);
    round_rect(3, 3, 154, 9, 2.4, "#0e1230");
    opacity(1);
    label("left", 7, 5.6, "#a6acd8", 3.8);
    label_number(left, 0, 27, 5, WHITE, 5, 2.0);
    if constant {
        label("everyone moves every frame", 153, 5.6, SUN, 3.8, 2.0);
    } else {
        label("each moves every", 112, 5.6, MINT, 3.8, 2.0);
        label_number(left / 60.0, 2, 134, 5, WHITE, 5, 2.0);
        label("s", 137, 5.6, MINT, 3.8);
    }
}
