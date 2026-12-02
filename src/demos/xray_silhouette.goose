namespace xray_silhouette_lesson;
import stage;
import std;
import math;

// Masks are rendered offscreen at twice the stage resolution.
let BW = 320;
let BH = 200;
var hero_mask: u8[256000] = [0; 256000];
var wall_mask: u8[256000] = [0; 256000];
var overlay: u8[256000] = [0; 256000];

let SPEED = 40.0;

// A block of sandstone seen from above and in front. It stands on the floor at `base`,
// its front face rises `tall` pixels, and its top is 6 pixels deep.
struct Wall { x: f64, base: f64, w: f64, tall: f64, crate: bool = false }
let WALLS = [
    Wall { 0, 20, 160, 15 },          // the back of the hall
    Wall { 30, 56, 15, 30 },          // pillar
    Wall { 64, 56, 40, 14 },          // broken wall, low enough to show a head
    Wall { 118, 56, 15, 30 },         // pillar
    Wall { 74, 92, 16, 16, true },    // a crate in front of the lower path
];
let BRICKS = ["#a8865f", "#b39470", "#9c7a56", "#8f7150"];

fn is_pillar(b: Wall) -> bool { b.w < 20 && !b.crate }

// A repeatable pseudo-random value in 0..1.
fn hash(n: f64) -> f64 {
    let s = sin(n * 127.1 + 311.7) * 43758.5453;
    return s - floor(s);
}

fn draw_wall(b: Wall, shadow: bool) {
    let top = b.base - b.tall;
    if shadow {
        opacity(0.45);
        quad(b.x, b.base, b.x + b.w, b.base, b.x + b.w + 8, b.base + 5, b.x + 8, b.base + 5, "#050814");
        opacity(1);
    }
    if b.crate {
        draw_prop("crate", b.x, top, b.w, b.tall);
        opacity(0.3);
        rect(b.x, top, b.w, b.tall, "#1a1020");
        opacity(1);
        rect(b.x + 1, top - 6, b.w - 2, 6, "#a87c45");
        rect(b.x + 1, top - 1, b.w - 2, 1, "#d8b073");
        return;
    }
    // The front face: courses of bricks, every other course shifted by half a brick.
    rect(b.x, top, b.w, b.tall, "#4f3d30");
    for row in ceil(b.tall / 5) as i64 {
        let y = top + 5 * row;
        for col in (b.w / 10) as i64 + 2 {
            let start = b.x + 10 * col - 5 * (row % 2);
            let left = max(b.x, start);
            let right = min(b.x + b.w, start + 10);
            if right - left > 1 {
                rect(left + 1, y + 1, right - left - 1, min(4.0, b.base - y - 1), BRICKS[(hash(b.x + row * 13 + col * 7) * 4) as i64]);
                rect(left + 1, y + 1, right - left - 1, 1, "#c8a986");
            }
        }
    }
    // Darker towards the floor, then the lit top slab with a little moss.
    opacity(0.35);
    rect(b.x, b.base - 6, b.w, 6, "#1a1020");
    opacity(1);
    rect(b.x, top - 6, b.w, 6, "#d6bf9a");
    rect(b.x, top - 1, b.w, 1, "#f2e3c2");
    for k in (b.w / 9) as i64 {
        let mx = b.x + 9 * k + 6 * hash(b.x + k);
        rect(mx, top - 6 + 3 * hash(k + b.base), 3 + 3 * hash(k * 3.3), 2, "#6f9a45");
    }
    if is_pillar(b) {
        draw_prop("lantern", b.x + b.w / 2 - 3, top - 15, 6, 11);
    }
}

// Each pillar carries a lantern that lights the hall around it.
fn lantern_light(time: f64) {
    additive(true);
    for b in WALLS {
        if is_pillar(b) {
            let flicker = 1 + 0.06 * sin(time * 19 + b.x) + 0.04 * sin(time * 31 + b.x);
            opacity(0.3);
            glow(b.x + b.w / 2, b.base - b.tall - 9, 30 * flicker, 255, 170, 80);
            opacity(0.5);
            glow(b.x + b.w / 2, b.base - b.tall - 9, 5 * flicker, 255, 220, 150);
        }
    }
    opacity(1);
    additive(false);
}

// The patrol: right along the back row behind the pillars, then back along the front row.
fn route(s: f64) -> f64[3] {
    let corners = [[18.0, 50.0], [142.0, 50.0], [142.0, 82.0], [18.0, 82.0]];
    var d = s % 312.0;
    for i in 4 {
        let a = corners[i];
        let b = corners[(i + 1) % 4];
        let length = abs(b[0] - a[0]) + abs(b[1] - a[1]);
        if d < length {
            let u = d / length;
            let facing = if i < 2 { 1.0 } else { -1.0 };   // right on the way out, left on the way back
            return [mix_value(a[0], b[0], u), mix_value(a[1], b[1], u), facing];
        }
        d -= length;
    }
    return [18.0, 50.0, 1.0];
}

let SHOWN = 0;
let HIDDEN = 1;
let OUTLINE = 2;

// The second pass. A pixel where the hero's mask and the mask of the walls in front of it
// overlap is a hidden part of the hero. Hidden pixels at the hero's edge become its outline.
fn hidden(x: i64, y: i64) -> i64 {
    let i = 4 * (y * BW + x);
    if hero_mask[i + 3] < 128 || wall_mask[i + 3] < 128 { return SHOWN; }
    for d in 4 {
        let j = 4 * (clamp(y + [0, 0, 1, -1][d], 0, BH - 1) * BW + clamp(x + [1, -1, 0, 0][d], 0, BW - 1));
        if hero_mask[j + 3] < 128 { return OUTLINE; }
    }
    return HIDDEN;
}

export "xray-silhouette" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let p = route(time * SPEED);
    let hx = p[0];
    let hy = p[1];
    let flip = p[2] < 0;
    let frame = walk(time * 0.9);

    // Painter's order: walls standing behind the hero's feet first, then the hero, then the rest.
    artwork("slate");
    opacity(0.4);
    rect(0, 0, 160, 100, "#0b1022");
    opacity(1);
    for b in WALLS { if b.base <= hy { draw_wall(b, true); } }
    actor(hx, hy, frame, 2, "base", "runner", flip);
    for b in WALLS { if b.base > hy { draw_wall(b, true); } }
    lantern_light(time);

    // Render the hero alone, then the walls in front of it alone, and compare them pixel by pixel.
    guard toggle("silhouette") else { return; }
    buffer_start(BW, BH, 2);
    actor(hx, hy, frame, 2, "base", "runner", flip);
    buffer_end();
    read_buffer(hero_mask[..]);
    buffer_start(BW, BH, 2);
    for b in WALLS { if b.base > hy { draw_wall(b, false); } }
    buffer_end();
    read_buffer(wall_mask[..]);

    for y in BH {
        for x in BW {
            let i = 4 * (y * BW + x);
            let kind = hidden(x, y);
            let edge = kind == OUTLINE;
            overlay[i] = if edge { 214 } else { 111 };
            overlay[i + 1] = if edge { 236 } else { 168 };
            overlay[i + 2] = 255;
            overlay[i + 3] = if edge { 255 } else if kind == HIDDEN { 170 } else { 0 };
        }
    }
    save();
    scale(0.5, 0.5);
    pixel_buffer(overlay[..], BW, BH);
    restore();
}
