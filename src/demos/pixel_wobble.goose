namespace pixel_wobble_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

// The pixel art: a 200 × 100 scene, three bytes per art pixel. The ground is at row 80.
let ART_W = 200;
let ART_H = 100;
let GROUND = 80;
var art: u8[60000] = [0;60000];
var hero: u8[64000] = [0;64000];
var painted = false;
var hero_in = false;

fn hash(x: i64, y: i64) -> f64 { let s = sin(x * 12.9898 + y * 78.233) * 43758.5453; s - floor(s) }

fn set_art(x: i64, y: i64, rgb: i64) {
    let i = (y * ART_W + x) * 3;
    art[i] = ((rgb >> 16) & 255) as u8;
    art[i + 1] = ((rgb >> 8) & 255) as u8;
    art[i + 2] = (rgb & 255) as u8;
}

// Sky in dithered bands, two cloud puffs, a row of hills, then grass and earth.
fn scenery(x: i64, y: i64) -> i64 {
    let band = clamp((y / 14.0 + bayer_threshold(x, y) - 0.5) as i64, 0, 3);
    var rgb = [0x3c5ed8, 0x5a86ec, 0x7eaaf4, 0xa8cdf6][band];
    for c in [[40.0, 18.0, 14.0], [150.0, 12.0, 11.0]] {
        let dx = (x - c[0]) / c[2];
        let dy = (y - c[1]) / 4.0;
        if dx * dx + dy * dy < 1 || hypot(x - c[0] - 5, y - c[1] + 3) < 5 {
            rgb = if dy > 0.45 { 0xc9d8f2 } else { 0xffffff };
        }
    }
    let hill = 62 - 7 * sin(x * 0.045) - 3 * sin(x * 0.13 + 1);
    if y > hill { rgb = if y < hill + 1.5 { 0x7fc29b } else { 0x5c9e85 }; }
    if y >= GROUND {
        rgb = if y < GROUND + 2 { if (x + y) % 3 == 0 { 0x6fd36a } else { 0x4bb35a } }
              else if hash(x, y) > 0.82 { 0x7a4a34 } else { 0x9c6446 };
    }
    return rgb;
}

// A striped crate, a picket fence and a chequered flag, all drawn with one-pixel lines.
fn props(x: i64, y: i64, rgb: i64) -> i64 {
    let up = GROUND - y;
    let cx = x - 100;
    if cx >= 0 && cx < 16 && up > 0 && up <= 16 {
        let cy = 16 - up;
        if cx == 0 || cx == 15 || cy == 0 || cy == 15 { return 0x4a2a1c; }
        if cx == 1 || cx == 14 || cy == 1 || cy == 14 { return 0xc88a4e; }
        return if (cx + cy) % 3 == 0 { 0x22202c } else { 0xffc843 };
    }
    if up > 0 && up <= 7 && (x % 2 == 0 && up < 7 || up == 2 || up == 5) { return 0xf4ead2; }
    if x == 126 && up > 0 && up <= 26 { return 0x8a8fa8; }
    if x > 126 && x <= 136 && up > 18 && up <= 25 { return if (x + y) % 2 == 0 { 0x22202c } else { 0xffffff }; }
    return rgb;
}

fn paint() {
    for y in ART_H {
        for x in ART_W { set_art(x, y, props(x, y, scenery(x, y))); }
    }
    painted = true;
}

// Copy the explorer in at art size, keeping only its solid pixels. Until its picture has
// loaded, the read comes back empty and this tries again next frame.
fn paste_hero(left: i64, top: i64) {
    buffer_start(160, 100, 1);
    image(STAND, 0, 0, 16 / 12.0);
    buffer_end();
    read_buffer(hero[..]);
    for y in 16 {
        for x in 16 {
            let i = (y * 160 + x) * 4;
            guard hero[i + 3] > 140 else { continue; }
            let a = ((top + y) * ART_W + left + x) * 3;
            for c in 3 { art[a + c] = hero[i + c]; }
            hero_in = true;
        }
    }
}

// Nearest-neighbour: the art pixel under the centre of a screen pixel, along one axis.
// `start` is the art coordinate at the screen's left (or top) edge, and may fall between art pixels.
fn art_pixel(screen: i64, start: f64, scale: f64) -> i64 {
    return floor(start + (screen + 0.5) / scale) as i64;
}

export "pixel-wobble" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !painted { paint(); }
    if !hero_in { paste_hero(82, GROUND - 16); }
    var scale = number_control("scale", 2.5);
    let pan = if hover { 106 + (px - 80) / 4 } else { 106 + 10 * sin(time * 0.35) };
    var left = pan - 80 / scale;
    var top = GROUND - 80 / scale;
    // Straight to the screen at 2.5, some art pixels cover two screen pixels and some three.
    // As `left` slides, which ones are wide moves through the art, and it ripples.
    // Pixel-perfect: a whole-number scale and a camera that stops on whole art pixels. That gives
    // the same picture as drawing a low-resolution frame and then blowing it up.
    if toggle("integer") {
        scale = max(1.0, round(scale));
        left = round(pan - 80 / scale);
        top = round(GROUND - 80 / scale);
    }
    for y in 100 {
        let ay = clamp(art_pixel(y, top, scale), 0, ART_H - 1);
        for x in 160 {
            let ax = clamp(art_pixel(x, left, scale), 0, ART_W - 1);
            let i = (ay * ART_W + ax) * 3;
            put_rgb(pixels[..], x, y, art[i], art[i + 1], art[i + 2]);
        }
    }
    // A ruler along the bottom with one band per art column, so uneven widths are easy to see.
    for x in 160 {
        let shade = if art_pixel(x, left, scale) % 2 == 0 { 236.0 } else { 40.0 };
        put_rgb(pixels[..], x, 96, 20, 22, 34);
        for y in 97..100 { put_rgb(pixels[..], x, y, shade, shade, shade + 14); }
    }
    pixel_buffer(pixels[..], 160, 100);
}
