namespace block_light_lesson;
import stage;
import std;
import math;

// Light in a block world is a whole number from 0 to 15 stored on every block.
// A torch puts out 14. Each step to a neighbouring open block loses one, and stone stops it.
// No rays: the number simply spreads like water, so it bends round corners for free.
// A block can be drawn with its own number (flat), or by blending the numbers at its four
// corners (smooth).

let GW = 20;
let GH = 12;
let CELLS = 240;
let LOOP = 24.0;

let AIR = 0;
let STONE = 1;
let ORE = 2;

// The mine as built. # is stone, o is stone with crystals in it.
let MINE =
    "o###o#########o###o#####o#########o####o#......#o##.......o##......####.......###..##..o###..#....###..##..####.......#o#......##o#.......##o..#########..####o##..#o######o..#####o#.............o######............##o####o#####o#o#######o###";

var cave: u8[240] = [0; 240];      // the mine right now, after digging and placing
var torch: u8[240] = [0; 240];
var level: i64[240] = [0; 240];    // the light number of each open block

// What the mole does: at this time, do this at this block.
// 0 puts a torch down, 1 picks it up, 2 digs the block out, 3 places stone.
struct Edit { t: f64, kind: i64, x: i64, y: i64 }
let EDITS = [
    Edit { 0.5, 0, 3, 6 },
    Edit { 3.0, 0, 8, 9 },
    Edit { 5.5, 0, 16, 3 },
    Edit { 8.0, 2, 10, 4 }, Edit { 8.5, 2, 9, 4 }, Edit { 9.0, 2, 8, 4 },
    Edit { 12.5, 1, 16, 3 },
    Edit { 14.0, 3, 9, 4 },
    Edit { 16.0, 0, 11, 10 },
    Edit { 19.0, 0, 4, 2 },
    Edit { 21.5, 2, 9, 4 },
];

// Where the mole stands at each moment. It walks in straight lines in between.
struct Stop { t: f64, x: f64, y: f64 }
let WALK = [
    Stop { 0.0, 1, 6 }, Stop { 0.4, 2, 6 }, Stop { 0.9, 2, 6 }, Stop { 1.7, 2, 9 }, Stop { 2.8, 7, 9 }, Stop { 3.2, 7, 9 },
    Stop { 3.4, 7, 10 }, Stop { 3.9, 10, 10 }, Stop { 4.4, 12, 9 }, Stop { 4.9, 12, 5 }, Stop { 5.3, 15, 3 }, Stop { 6.6, 15, 3 },
    Stop { 7.6, 11, 4 }, Stop { 8.1, 11, 4 }, Stop { 8.3, 10, 4 }, Stop { 8.6, 10, 4 }, Stop { 8.8, 9, 4 }, Stop { 9.1, 9, 4 },
    Stop { 10.0, 6, 4 }, Stop { 10.6, 6, 4 }, Stop { 12.2, 15, 3 }, Stop { 12.7, 15, 3 }, Stop { 13.7, 10, 4 }, Stop { 14.2, 10, 4 },
    Stop { 14.6, 12, 5 }, Stop { 15.2, 12, 9 }, Stop { 15.7, 12, 10 }, Stop { 16.2, 12, 10 }, Stop { 16.5, 11, 9 }, Stop { 16.9, 9, 9 },
    Stop { 17.1, 8, 10 }, Stop { 17.4, 6, 10 }, Stop { 18.0, 2, 9 }, Stop { 18.4, 2, 6 }, Stop { 18.8, 3, 2 }, Stop { 19.3, 3, 2 },
    Stop { 19.7, 3, 3 }, Stop { 20.6, 8, 4 }, Stop { 21.6, 8, 4 }, Stop { 22.8, 13, 4 }, Stop { 24.0, 15, 5 },
];

fn apply_edits(t: f64) {
    for i in CELLS {
        cave[i] = if MINE[i] == '.' { AIR } else if MINE[i] == 'o' { ORE } else { STONE };
        torch[i] = 0;
    }
    for e in EDITS {
        if e.t > t { continue; }
        let i = e.y * GW + e.x;
        if e.kind == 0 { torch[i] = 1; }
        if e.kind == 1 { torch[i] = 0; }
        if e.kind == 2 { cave[i] = AIR; }
        if e.kind == 3 { cave[i] = STONE; torch[i] = 0; }
    }
}

fn is_open(i: i64) -> bool { cave[i] == AIR }

// The whole trick. Torches start at their own level, then the light spreads one level at a time:
// every block holding level n gives n - 1 to each open neighbour that has less.
fn spread(source: i64) {
    for i in CELLS { level[i] = 0; }
    for i in CELLS {
        if torch[i] == 1 && is_open(i) { level[i] = source; }
    }
    var n = source;
    while n > 1 {
        for i in CELLS {
            if level[i] != n { continue; }
            let x = i % GW;
            let y = i / GW;
            if x > 0 && is_open(i - 1) && level[i - 1] < n - 1 { level[i - 1] = n - 1; }
            if x < GW - 1 && is_open(i + 1) && level[i + 1] < n - 1 { level[i + 1] = n - 1; }
            if y > 0 && is_open(i - GW) && level[i - GW] < n - 1 { level[i - GW] = n - 1; }
            if y < GH - 1 && is_open(i + GW) && level[i + GW] < n - 1 { level[i + GW] = n - 1; }
        }
        n = n - 1;
    }
}

// Stone holds no light of its own. It shows the brightest number among its open neighbours.
fn shown(x: i64, y: i64) -> f64 {
    let i = clamp(y, 0, GH - 1) * GW + clamp(x, 0, GW - 1);
    if is_open(i) { return level[i]; }
    let u = i % GW;
    let v = i / GW;
    var best = 0;
    if u > 0 && is_open(i - 1) { best = max(best, level[i - 1]); }
    if u < GW - 1 && is_open(i + 1) { best = max(best, level[i + 1]); }
    if v > 0 && is_open(i - GW) { best = max(best, level[i - GW]); }
    if v < GH - 1 && is_open(i + GW) { best = max(best, level[i + GW]); }
    return best;
}

// Smooth lighting: a corner's light is the average of the four blocks that meet there.
fn corner(x: i64, y: i64) -> f64 {
    return (shown(x - 1, y - 1) + shown(x, y - 1) + shown(x - 1, y) + shown(x, y)) / 4;
}

// ---- drawing ----

let SIZE = 8.0;      // stage units per block
let PITCH = 1.12;    // how far the camera looks down
let WALL = 7.0;      // height of a block of stone
let PARTS = 4;       // a smoothly lit block is drawn as this many pieces each way

fn at_x(x: f64) -> f64 { return (x + 0.5) * SIZE; }
fn at_y(y: f64) -> f64 { return 50 + ((y + 0.5) * SIZE + 4.5 - 50) / sin(PITCH); }

// Every colour a block can have, from dark to bright, worked out once: 61 for the floor and
// 61 for stone. Each keeps its own place in memory.
var shades: u8[1024] = [0; 1024];
var painted = false;
let RAMP = [0.0, 5, 9, 12, 15.1];
let FLOOR = [38.0, 28, 100, 112, 46, 138, 214, 84, 104, 255, 158, 62, 255, 232, 150];
let ROCK_TOP = [84.0, 76, 172, 112, 88, 190, 152, 104, 186, 190, 124, 160, 226, 150, 140];

fn paint_shades() {
    let digits = "0123456789abcdef";
    for k in 122 {
        let light = (k % 61) / 4.0;
        var s = 0;
        while s < 3 && light >= RAMP[s + 1] { s += 1; }
        let u = (light - RAMP[s]) / (RAMP[s + 1] - RAMP[s]);
        shades[k * 8] = '#';
        for c in 3 {
            let a = if k < 61 { FLOOR[s * 3 + c] } else { ROCK_TOP[s * 3 + c] };
            let b = if k < 61 { FLOOR[s * 3 + 3 + c] } else { ROCK_TOP[s * 3 + 3 + c] };
            let v = clamp(mix_value(a, b, u) * 1.12, 0.0, 255.0) as i64;
            shades[k * 8 + 1 + c * 2] = digits[v / 16];
            shades[k * 8 + 2 + c * 2] = digits[v % 16];
        }
    }
}
fn shade(light: f64, stone: bool) -> const u8[:] {
    let k = clamp(round(light * 4), 0.0, 60.0) as i64 + (if stone { 61 } else { 0 });
    return shades[k * 8..k * 8 + 7];
}

fn mine(smooth: bool) {
    let deep = SIZE / sin(PITCH);
    for i in CELLS {
        let x = i % GW;
        let y = i / GW;
        let stone = !is_open(i);
        let light = shown(x, y);
        let top = if stone { WALL } else { 0.0 };
        if stone { shape3(CUBE, at_x(x), at_y(y), WALL / 2 - 0.5, SIZE, deep, WALL - 1, shade(light * 0.8, true)); }
        let a = corner(x, y);
        let b = corner(x + 1, y);
        let c = corner(x, y + 1);
        let d = corner(x + 1, y + 1);
        if !smooth || a + b + c + d == 0 {
            shape3(BLOCK, at_x(x), at_y(y), top - 0.5, SIZE - 0.5, deep - 0.5, 1, shade(light, stone));
        } else {
            for k in PARTS * PARTS {
                let u = (k % PARTS + 0.5) / PARTS;
                let v = (k / PARTS + 0.5) / PARTS;
                let mixed = mix_value(mix_value(a, b, u), mix_value(c, d, u), v);
                shape3(CUBE, at_x(x - 0.5 + u), at_y(y - 0.5 + v), top - 0.5, SIZE / PARTS, deep / PARTS, 1, shade(mixed, stone));
            }
        }
        if cave[i] == ORE {
            for k in 3 {
                let c = if i % 3 == 0 { "#4ff0e0" } else if i % 3 == 1 { "#ff7ad0" } else { "#8aa0ff" };
                shape3(GEM, at_x(x) + (k - 1) * 2.1, at_y(y) + (k % 2) * 1.8 - 0.8, WALL + 1.2 + (k % 2), 2, 2, 4.4 + (k % 2) * 1.6, c, METAL, k, 0.3, (k - 1) * 0.3);
            }
        }
    }
}

fn torch_at(x: f64, y: f64, z: f64, t: f64) {
    rod3(x, y, z, x, y, z + 5, 0.8, "#8a4a2c");
    shape3(DRUM, x, y, z + 5, 2.4, 2.4, 1, "#ffd23c", METAL);
    let flick = 0.6 * sin(t * 13 + x);
    shape3(GEM, x, y, z + 8, 3.6, 3.6, 6 + flick, "#ff8a1e", NEON, t * 3);
    shape3(GEM, x, y, z + 7.6, 2, 2, 3.6 + flick, "#fff6a0", NEON, t * 3);
}

fn mole(t: f64) {
    var k = 0;
    while k < WALK.len - 2 && WALK[k + 1].t <= t { k += 1; }
    let a = WALK[k];
    let b = WALK[k + 1];
    let u = clamp((t - a.t) / (b.t - a.t), 0.0, 1.0);
    let going = hypot(b.x - a.x, b.y - a.y) > 0.1;
    // Look where it walks. When it stands still, look at the block it is about to change.
    var face = atan2(b.y - a.y, b.x - a.x);
    var work = 9.0;
    for e in EDITS {
        let near = abs(e.t - t);
        if near < 0.45 {
            if !going { face = atan2(e.y - a.y, e.x - a.x); }
            work = min(work, near);
        }
    }
    let beat = t * 13;
    let hop = if going { abs(sin(beat)) } else { 0.0 };
    push3(at_x(mix_value(a.x, b.x, u)), at_y(mix_value(a.y, b.y, u)), 0.4, 0, 0.35);
    push3(0, 0, 0, face + 0.4 * cos(face), 0, 0, 0.86);
    for j in 2 {
        let s = j * 2 - 1.0;
        shape3(ROUND, (if going { 1.8 * s * sin(beat) } else { 0.0 }) + 0.6, s * 2, 0.9, 4, 2.8, 1.8, "#ff9fb0");
        // Big paws that swing when it digs.
        let dig = if work < 0.4 { sin(t * 26 + j * PI) * 2.4 } else { 0.0 };
        shape3(BALL, 4 + dig, s * 4, 5 + hop, 4, 3, 3.4, "#ff9fb0");
    }
    shape3(BALL, 0, 0, 5 + hop, 9.4, 9.6, 9, "#7a5ae8");
    shape3(ROUND, -0.4, 0, 3.6 + hop, 9.6, 9.2, 3.6, "#ff7a3c");
    push3(1, 0, 10.6 + hop);
    shape3(BALL, 0, 0, 0, 8.6, 8.8, 7.8, "#8f70f8");
    shape3(BALL, 3.6, 0, -1, 5, 4.6, 3.8, "#d9ccff");
    shape3(BALL, 6.2, 0, -0.8, 2.2, 2.4, 2.2, "#ff5f8a");
    for j in 2 { shape3(DRUM, 3.4, j * 4 - 2, 1.2, 2.8, 2.8, 1, "#241448", 0, 0, 0, PI / 2); shape3(BALL, 4, j * 4 - 1.7, 1.6, 0.8, 1, 1, "#ffffff", NEON); }
    // Hard hat with a lamp.
    shape3(BALL, -0.2, 0, 2.6, 9.4, 9.6, 6.4, "#ffd23c");
    shape3(ROUND, 1, 0, 2, 11, 10, 1.2, "#ffc21e");
    shape3(BALL, 4.4, 0, 4, 2, 3, 3, "#fffbe0", NEON);
    pop3();
    pop3();
    pop3();
}

export "block-light" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !painted { paint_shades(); painted = true; }
    // Everything is worked out from the time, so scrubbing the timeline is safe.
    let t = time % LOOP;
    apply_edits(t);
    // A torch follows the pointer.
    if hover {
        let hx = floor(px / SIZE) as i64;
        let hy = floor((py - 4.5) / SIZE) as i64;
        if hx >= 0 && hy >= 0 && hx < GW && hy < GH && is_open(hy * GW + hx) { torch[hy * GW + hx] = 1; }
    }
    spread(clamp(number_control("torch", 14) as i64, 3, 15));

    scene3(time, 0, PITCH, 1, "#1a1040", "#1a1040", 80, 50, 0, 100000);
    mine(toggle("smooth"));
    for i in CELLS {
        if torch[i] == 1 && is_open(i) { torch_at(at_x(i % GW), at_y(i / GW), 0, time); }
    }
    mole(t);
    finish3();

    if toggle("numbers") {
        for i in CELLS {
            if level[i] == 0 || torch[i] == 1 { continue; }
            let x = at_x(i % GW);
            let y = (i / GW + 0.5) * SIZE + 4.5;
            // Stone in front hides the lower part of a block, so move the number up.
            let up = if i + GW < CELLS && !is_open(i + GW) { 3.2 } else { 2.2 };
            label_number(level[i], 0, x, y - up, if level[i] > 7 { "#4a1440" } else { "#ffffff" }, 4.6, 1);
        }
    }
}
