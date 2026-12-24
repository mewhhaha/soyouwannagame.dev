namespace texture_filtering_lesson;
import stage;
import sideview;
import pixelhero;
import std;
import math;

// The same 16 by 16 sprite, made much bigger twice. Every tile on the two boards stands for a
// spot on the big picture. The only difference is how a spot picks its colour from the sprite.

let BIG = 4.3;           // stage units for one sprite pixel
let FINE = 68;           // the right board is this many tiles across

// One sprite pixel with its opacity: 1 where there is paint, 0 where it is empty.
struct Texel { r: f64 = 0, g: f64 = 0, b: f64 = 0, a: f64 = 0 }

fn texel_at(x: i64, y: i64, stride: bool) -> Texel {
    let c = hero_rgb(x, y, stride);
    if c < 0 { return Texel {}; }
    return Texel { (c >> 16) & 255, (c >> 8) & 255, c & 255, 1 };
}

// Nearest: take the one pixel this spot falls in, and nothing else.
fn nearest(u: f64, v: f64, stride: bool) -> Texel {
    return texel_at(floor(u) as i64, floor(v) as i64, stride);
}

// Linear: find the four closest pixel centres and mix them. The nearer one counts for more.
fn linear(u: f64, v: f64, stride: bool) -> Texel {
    let x = floor(u - 0.5);
    let y = floor(v - 0.5);
    let fx = u - 0.5 - x;
    let fy = v - 0.5 - y;
    var sum = Texel {};
    for k in 4 {
        let right = k % 2;
        let below = k / 2;
        let part = (if right == 1 { fx } else { 1 - fx }) * (if below == 1 { fy } else { 1 - fy });
        let c = texel_at(x as i64 + right, y as i64 + below, stride);
        sum.r += c.r * part;
        sum.g += c.g * part;
        sum.b += c.b * part;
        sum.a += c.a * part;
    }
    return sum;
}

// A tile stands out from the board as far as its colour is opaque, so the soft edges sink in.
fn tile(x: f64, z: f64, size: f64, c: Texel) {
    if c.a < 0.1 { return; }
    let k = 1.08 / c.a;
    let u = 1 - c.a;
    shape3(CUBE, x, c.a * 3, z, size, 6 * c.a, size,
           hex(mix_value(c.r * k, 92, u), mix_value(c.g * k, 74, u), mix_value(c.b * k, 190, u)));
}

fn frame(x: f64, c: const u8[:]) {
    shape3(ROUND, x, -4, 50, 76, 6, 80, c);
    shape3(ROUND, x, -1.6, 50, 71, 4, 75, "#5c4abe");
    for k in 4 { shape3(BALL, x + (k % 2) * 70 - 35, 0, 13 + (k / 2) * 74, 4, 4, 4, "#ffffff", METAL); }
}

export "texture-filtering" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let stride = (time * 4) % 2 >= 1;
    let hop = if stride { 0.0 } else { 0.6 };
    side3(time, 0.12, "#3a2a8c", "#8a5ae0");
    shape3(BLOCK, 80, -14, 50, 200, 4, 140, "#6a52d0", GRAIN);
    for i in 24 { shape3(HEX, (i % 8) * 23.0, -11, 8 + (i / 8) * 42 + (i % 2) * 20, 7, 7, 2, if i % 3 == 0 { "#8a70f0" } else { "#7a62e4" }, 0, 0, PI / 2); }
    frame(41, "#2fd0a8");
    frame(119, "#ffb428");
    let left = 41 - BIG * 8;
    let right = 119 - BIG * 8;
    let top = 50 + BIG * 8 + hop;
    for y in 16 {
        for x in 16 {
            // Each sprite pixel covers one big tile, all of it the same colour.
            tile(left + (x + 0.5) * BIG, top - (y + 0.5) * BIG, BIG - 0.14, nearest(x + 0.5, y + 0.5, stride));
        }
    }
    let step = 16.0 / FINE;
    for y in FINE {
        for x in FINE {
            let u = (x + 0.5) * step;
            let v = (y + 0.5) * step;
            tile(right + u * BIG, top - v * BIG, BIG * step, linear(u, v, stride));
        }
    }
    finish_side3();
    round_rect(22, 88, 38, 9.4, 3, "rgba(44,26,110,0.94)");
    label("NEAREST", 41, 90.4, "#7dffd8", 5, 1);
    round_rect(101, 88, 36, 9.4, 3, "rgba(44,26,110,0.94)");
    label("LINEAR", 119, 90.4, "#ffd76a", 5, 1);
}
