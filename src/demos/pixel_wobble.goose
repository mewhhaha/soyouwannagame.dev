namespace pixel_wobble_lesson;
import stage;
import sideview;
import pixelhero;
import std;
import math;

// A handheld console with a small screen: 112 by 70 pixels. The game's art is scaled up to fit it.
// Every art pixel is drawn as one raised tile, as wide as the number of screen pixels it got, so
// you can see at a glance which ones came out too wide.
let SCREEN_W = 112;
let SCREEN_H = 70;
let SCREEN_X = 24.0;     // where the screen sits on the stage
let SCREEN_Y = 7.0;

// The pixel art: a 200 by 100 scene, one colour per art pixel. The ground is at row 80.
let ART_W = 200;
let ART_H = 100;
let GROUND = 80;
var art: i64[20000] = [0;20000];
var painted = false;

fn hash(x: i64, y: i64) -> f64 { let s = sin(x * 12.9898 + y * 78.233) * 43758.5453; s - floor(s) }

// Sky in bands, two cloud puffs, a row of hills, then grass and earth.
fn scenery(x: i64, y: i64) -> i64 {
    let band = clamp((y / 14.0 + bayer_threshold(x, y) - 0.5) as i64, 0, 3);
    var rgb = [0x3f9cff, 0x5cb4ff, 0x86ccff, 0xb4e4ff][band];
    for c in [[84.0, 58.0, 9.0], [122.0, 61.0, 8.0], [60.0, 60.0, 9.0]] {
        let dx = (x - c[0]) / c[2];
        let dy = (y - c[1]) / 2.6;
        if dx * dx + dy * dy < 1 || hypot(x - c[0] - 2, y - c[1] + 2) < 3 {
            rgb = if dy > 0.4 { 0xd4e6ff } else { 0xffffff };
        }
    }
    let hill = 70 - 5 * sin(x * 0.075) - 2 * sin(x * 0.19 + 1);
    if y > hill { rgb = if y < hill + 1.5 { 0x9cf08a } else { 0x5fd08a }; }
    if y >= GROUND {
        rgb = if y < GROUND + 2 { if (x + y) % 3 == 0 { 0x9cf060 } else { 0x4fd05a } }
              else if hash(x, y) > 0.82 { 0xb86a4a } else { 0xe09462 };
    }
    return rgb;
}

// A striped crate, a picket fence and a chequered flag, all drawn with one-pixel lines.
fn props(x: i64, y: i64, rgb: i64) -> i64 {
    let up = GROUND - y;
    let cx = x - 100;
    if cx >= 0 && cx < 14 && up > 0 && up <= 14 {
        let cy = 14 - up;
        if cx == 0 || cx == 13 || cy == 0 || cy == 13 { return 0x7a3a5c; }
        return if (cx + cy) % 3 == 0 { 0x5a2a6c } else { 0xffd23c };
    }
    if x == 118 && up > 0 && up <= 21 { return 0xf4f0ff; }
    if x > 118 && x <= 127 && up > 14 && up <= 21 { return if (x + y) % 2 == 0 { 0x3a2456 } else { 0xffffff }; }
    if up > 0 && up <= 7 && (x % 2 == 0 && up < 7 || up == 2 || up == 5) { return 0xfff4dc; }
    return rgb;
}

fn paint() {
    for y in ART_H {
        for x in ART_W {
            let hero = hero_rgb(x - 80, y - (GROUND - 16), false);
            art[y * ART_W + x] = if hero >= 0 { hero } else { props(x, y, scenery(x, y)) };
        }
    }
    painted = true;
}

// Nearest-neighbour: the art pixel under the centre of a screen pixel, along one axis.
// `start` is the art coordinate at the screen's left (or top) edge, and may fall between art pixels.
fn art_pixel(screen: i64, start: f64, scale: f64) -> i64 {
    return floor(start + (screen + 0.5) / scale) as i64;
}

// Walk along one axis of the screen and note where each new art pixel begins and how many
// screen pixels it got.
struct Run { at: i64 = 0, size: i64 = 0, pixel: i64 = 0 }
fn find_runs(out: Run[:], length: i64, start: f64, scale: f64) -> i64 {
    var count = 0;
    for s in length {
        let p = art_pixel(s, start, scale);
        if count > 0 && out[count - 1].pixel == p { out[count - 1].size += 1; }
        else { out[count] = Run { s, 1, p }; count += 1; }
    }
    return count;
}
var columns: Run[112] = [Run {}; 112];
var rows: Run[112] = [Run {}; 112];

fn console(time: f64) {
    side3(time, 0.1, "#ff9ac8", "#ffd9a0");
    shape3(BLOCK, 80, -20, 50, 220, 4, 150, "#ffb04a");
    for i in 45 { shape3(DRUM, (i % 9) * 21.0 - 4, -17.6, (i / 9) * 24.0 + (i % 2) * 12, 9, 9, 1.4, if i % 2 == 0 { "#ffc266" } else { "#ff9f3c" }, 0, 0, PI / 2); }
    // The case, with a lighter face and a dark bezel round the screen.
    shape3(ROUND, 80, -10, 50, 160, 14, 101, "#7a5cf0");
    shape3(ROUND, 80, -7, 50, 155, 12, 96, "#957cff");
    shape3(ROUND, 80, -2, 51.6, 121, 5, 90, "#35246e");
    // Direction pad and two buttons.
    shape3(ROUND, 11, 0, 52, 14, 5, 5, "#35246e");
    shape3(ROUND, 11, 0, 52, 5, 5, 14, "#35246e");
    for k in 2 {
        let press = 0.8 * max(0.0, sin(time * 3 + k * 2.4));
        shape3(DRUM, 149, 1 - press, 44 + k * 15, 9.6, 9.6, 5, if k == 0 { "#ff4a6e" } else { "#ffd23c" }, 0, 0, PI / 2);
    }
    for k in 4 { shape3(ROUND, 145 + k * 3, -0.6, 17, 1.4, 1, 10, "#6a4ce0"); }
    for k in 2 { shape3(ROUND, 7 + k * 7.4, -0.4, 18, 5.4, 2, 2.4, "#6a4ce0", 0, 0, 0, -0.5); }
    shape3(BALL, 11, -0.6, 84, 2.6, 2, 2.6, "#7dff9c", NEON);
}

export "pixel-wobble" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !painted { paint(); }
    var scale = number_control("scale", 2.5);
    let pan = if hover { 101 + (px - 80) / 4 } else { 101 + 4 * sin(time * 0.8) };
    var left = pan - SCREEN_W / 2 / scale;
    var top = GROUND - 56 / scale;
    // Straight to the screen at 2.5, some art pixels cover two screen pixels and some three.
    // As `left` slides, which ones are wide moves through the art, and it ripples.
    // Pixel-perfect: a whole-number scale and a camera that stops on whole art pixels. That gives
    // the same picture as drawing a low-resolution frame and then blowing it up.
    if toggle("integer") {
        scale = max(1.0, round(scale));
        left = round(pan - SCREEN_W / 2 / scale);
        top = round(GROUND - 56 / scale);
    }
    let across = find_runs(columns[..], SCREEN_W, left, scale);
    let down = find_runs(rows[..], SCREEN_H, top, scale);

    console(time);
    for j in down {
        let row = rows[j];
        for i in across {
            let col = columns[i];
            let c = art[clamp(row.pixel, 0, ART_H - 1) * ART_W + clamp(col.pixel, 0, ART_W - 1)];
            // A thin gap round every tile, unless the tiles are only one screen pixel across.
            let gap = if scale < 1.5 { 0.0 } else { 0.24 };
            shape3(CUBE, SCREEN_X + col.at + col.size / 2.0, 1, high(SCREEN_Y + row.at + row.size / 2.0), col.size - gap, 2.4, row.size - gap, hex_of(c, 1.08));
        }
    }
    // The ruler: one block per art column. The widest ones stand up in red.
    var widest = 0;
    var thinnest = 99;
    for i in 1..across - 1 {
        widest = max(widest, columns[i].size);
        thinnest = min(thinnest, columns[i].size);
    }
    for i in across {
        let col = columns[i];
        let wide = col.size == widest && widest > thinnest;
        let tall = if wide { 7.0 } else { 4.0 };
        shape3(CUBE, SCREEN_X + col.at + col.size / 2.0, 2, high(88) + tall / 2, col.size - (if scale < 1.5 { 0.0 } else { 0.3 }), 4, tall, if wide { "#ff4a6e" } else if col.pixel % 2 == 0 { "#7dffd8" } else { "#38c8b0" });
    }
    finish_side3();

    round_rect(48, 89.6, 64, 7.6, 2.6, "rgba(44,26,110,0.94)");
    if widest > thinnest {
        label("COLUMNS", 52, 91.2, "#d9ccff", 4);
        label_number(thinnest, 0, 79, 91.2, "#7dffd8", 4.2);
        label("OR", 84, 91.2, "#d9ccff", 4);
        label_number(widest, 0, 92, 91.2, "#ff8aa4", 4.2);
        label("WIDE", 98, 91.2, "#d9ccff", 4);
    } else {
        label("ALL COLUMNS", 54, 91.2, "#d9ccff", 4);
        label_number(widest, 0, 88, 91.2, "#7dffd8", 4.2);
        label("WIDE", 94, 91.2, "#d9ccff", 4);
    }
}
