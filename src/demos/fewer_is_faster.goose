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

// ---- drawing ----

let FONT_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 .:-/";
let FONT = [11245, 27566, 14627, 27502, 31143, 31140, 14699, 23533, 29847, 4714, 23469, 18727, 24557, 27501, 11114, 27556, 11123, 27565, 14478, 29842, 23407, 23402, 23549, 23213, 23186, 29351, 31599, 11415, 25255, 25230, 23497, 31118, 14831, 29330, 31727, 31694, 0, 2, 1040, 448, 4772];

fn glyph(code: u8, x: f64, y: f64, color: const u8[:]) {
    for k in 0..FONT_CHARS.len {
        if FONT_CHARS[k] == code {
            for dot in 15 {
                if (FONT[k] / (1 << (14 - dot))) % 2 == 1 {
                    rect(x + dot % 3, y + dot / 3, 1, 1, color);
                }
            }
        }
    }
}

fn write(text: const u8[:], x: f64, y: f64, color: const u8[:]) {
    for n in 0..text.len { glyph(text[n], x + n * 4, y, color); }
}

// A whole number, then the same value as hundredths: 37 -> 0.37.
fn hundredths(v: i64, x: f64, y: f64, color: const u8[:]) {
    let digits = "0123456789";
    glyph(digits[(v / 100) % 10], x, y, color);
    glyph(46, x + 4, y, color);
    glyph(digits[(v / 10) % 10], x + 8, y, color);
    glyph(digits[v % 10], x + 12, y, color);
}

fn number(value: i64, x: f64, y: f64, color: const u8[:]) {
    let digits = "0123456789";
    var v = value;
    var count = 1;
    if v >= 10 { count = 2; }
    for i in count {
        glyph(digits[v % 10], x + (count - 1 - i) * 4, y, color);
        v = v / 10;
    }
}

fn invader(x: f64, y: f64, row: i64, legs: i64, color: const u8[:]) {
    rect(x + 1, y, 6, 1, color);
    rect(x, y + 1, 8, 3, color);
    rect(x + 2, y + 2, 1, 1, INK);
    rect(x + 5, y + 2, 1, 1, INK);
    // Plain blocks with two eyes and two feet; the rows differ by colour and a bump on top.
    if row >= 3 { rect(x + 3, y - 1, 2, 1, color); }
    if row == 2 { rect(x + 2, y - 1, 4, 1, color); }
    if legs == 0 {
        rect(x + 1, y + 4, 2, 2, color);
        rect(x + 5, y + 4, 2, 2, color);
    } else {
        rect(x, y + 4, 2, 2, color);
        rect(x + 6, y + 4, 2, 2, color);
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

    draw_image("bg/cosmos.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.54)");
    rect(0, 88, 160, 1, "#2a3070");

    // A little cannon on a fixed sweep, for company.
    let cx = 80 + 50 * sin(time * 0.6);
    rect(cx - 5, 84, 10, 3, MOSS);
    rect(cx - 1, 82, 2, 2, MOSS);

    for i in 55 {
        if !alive(i, left) { continue; }
        let row = i / COLS;
        if !constant && rack.frame - rack.moved[i] < 6 && rack.moved[i] >= 0 {
            // Recent turns glow and fade, so the sweep shows as a wave.
            opacity(0.55 - (rack.frame - rack.moved[i]) * 0.09);
            rect(rack.x[i] - 2, rack.y[i] - 3, 12, 11, MINT);
            opacity(1);
        }
        invader(rack.x[i], rack.y[i], row, rack.legs[i], ROW_COLOUR[row]);
    }
    if !constant {
        // The cursor: the one invader allowed to move this frame.
        let j = rack.last;
        box(rack.x[j] - 3, rack.y[j] - 3, 14, 12, WHITE);
    }

    write("LEFT", 4, 92, "#8d93b8");
    number(left, 22, 92, WHITE);
    if constant {
        write("EVERYONE MOVES EVERY FRAME", 44, 92, SUN);
    } else {
        write("EACH MOVES EVERY", 44, 92, MINT);
        hundredths(left * 100 / 60, 112, 92, WHITE);
        write("S", 130, 92, MINT);
    }
}
