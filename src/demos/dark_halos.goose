namespace dark_halos_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

// The sprite: a 40 × 40 star with anti-aliased edges, stored the way an image editor saves it.
// Each texel is red, green, blue and alpha, from 0 to 1, and transparent texels are black.
let SIZE = 40;
let MID = 20.0;
var sprite: f64[6400] = [0.0;6400];
var built = false;

// Signed distance from (x, y) to a five-pointed star centred on the texture: negative inside.
fn star_distance(x: f64, y: f64) -> f64 {
    var inside = false;
    var nearest = 99.0;
    for k in 10 {
        let a = PI * k / 5 - PI / 2;
        let b = PI * (k + 1) / 5 - PI / 2;
        let ra = if k % 2 == 0 { 18.5 } else { 7.6 };
        let rb = if k % 2 == 0 { 7.6 } else { 18.5 };
        let ax = MID + ra * cos(a);
        let ay = MID + ra * sin(a);
        let ex = MID + rb * cos(b) - ax;
        let ey = MID + rb * sin(b) - ay;
        let t = clamp(((x - ax) * ex + (y - ay) * ey) / (ex * ex + ey * ey), 0.0, 1.0);
        nearest = min(nearest, hypot(x - ax - t * ex, y - ay - t * ey));
        if (ay > y) != (ay + ey > y) && x < ax + (y - ay) / ey * ex { inside = !inside; }
    }
    return if inside { -nearest } else { nearest };
}

// Bright gold all the way to the edge: lit and shaded facets, with a pale centre.
fn build_sprite() {
    for y in SIZE {
        for x in SIZE {
            let cx = x + 0.5 - MID;
            let cy = y + 0.5 - MID;
            let i = (y * SIZE + x) * 4;
            let alpha = clamp(0.5 - star_distance(x + 0.5, y + 0.5), 0.0, 1.0);
            guard alpha > 0 else { continue; }
            let lit = (atan2(cy, cx) / (PI / 5) + 10.5) as i64 % 2 == 0;
            let glow = max(0.0, 1 - hypot(cx, cy) / 10);
            sprite[i] = 1.0;
            sprite[i + 1] = mix_value(if lit { 0.94 } else { 0.80 }, 1.0, glow);
            sprite[i + 2] = mix_value(if lit { 0.62 } else { 0.36 }, 0.95, glow);
            sprite[i + 3] = alpha;
        }
    }
}

// One texel as red, green, blue, alpha. Premultiplied, its colour is scaled by its alpha first.
fn fetch(x: i64, y: i64, premultiplied: bool) -> f64[4] {
    guard x >= 0 && x < SIZE && y >= 0 && y < SIZE else { return [0.0;4]; }
    let i = (y * SIZE + x) * 4;
    let k = if premultiplied { sprite[i + 3] } else { 1.0 };
    return [sprite[i] * k, sprite[i + 1] * k, sprite[i + 2] * k, sprite[i + 3]];
}

// Bilinear filtering: blend the four texels around (u, v), every channel the same way.
fn filtered(u: f64, v: f64, premultiplied: bool) -> f64[4] {
    let x0 = floor(u - 0.5) as i64;
    let y0 = floor(v - 0.5) as i64;
    let tx = u - 0.5 - x0;
    let ty = v - 0.5 - y0;
    let a = fetch(x0, y0, premultiplied);
    let b = fetch(x0 + 1, y0, premultiplied);
    let c = fetch(x0, y0 + 1, premultiplied);
    let d = fetch(x0 + 1, y0 + 1, premultiplied);
    var out = [0.0;4];
    for k in 4 { out[k] = mix_value(mix_value(a[k], b[k], tx), mix_value(c[k], d[k], tx), ty); }
    return out;
}

// The filtered sprite at (u, v), laid over the background colour `bg`.
// Straight alpha multiplies by alpha after filtering, but by then an edge texel's gold has
// already been averaged with its black, transparent neighbour: the edge comes out too dark.
// Premultiplied texels were multiplied before filtering, so the transparent ones add nothing.
fn over(u: f64, v: f64, bg: f64[3], premultiplied: bool) -> f64[3] {
    let s = filtered(u, v, premultiplied);
    let a = s[3];
    let k = if premultiplied { 255.0 } else { 255 * a };
    return [s[0] * k + bg[0] * (1 - a), s[1] * k + bg[1] * (1 - a), s[2] * k + bg[2] * (1 - a)];
}

// The valley on a bright, hazy day, or at night.
fn backdrop(x: i64, y: i64, light: bool) -> f64[3] {
    let rgb = texel(x, y);
    if light { return [mix_value(rgb[0], 240, 0.3), mix_value(rgb[1], 246, 0.3), mix_value(rgb[2], 255, 0.3)]; }
    return [rgb[0] * 0.16 + 4, rgb[1] * 0.2 + 6, rgb[2] * 0.38 + 14];
}

// How far the star's edge is from its centre, in texels, looking left across the screen.
fn edge_to_the_left(spin: f64) -> f64 {
    var r = 0.0;
    while r < MID && star_distance(MID - r * cos(spin), MID + r * sin(spin)) < 0 { r += 0.25; }
    return r;
}

// Draw a 12 × 12 patch of the screen four times larger in the top-left corner.
fn magnify(sx: i64, sy: i64) {
    for y in 48 {
        for x in 48 {
            let from = ((sy + y / 4) * 160 + sx + x / 4) * 4;
            let to = ((6 + y) * 160 + 6 + x) * 4;
            for c in 3 { pixels[to + c] = pixels[from + c]; }
        }
    }
}

export "dark-halos" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !built { build_sprite(); built = true; }
    load_texture("valley");
    let premultiplied = toggle("premultiplied");
    let light = toggle("light");
    // The star spins, breathes and bobs. Each screen pixel is turned back into sprite texels.
    let cx = 106.0;
    let cy = 46 + 2 * sin(time * 1.3);
    let size = 1.7 + 0.15 * sin(time * 0.7);
    let spin = time * 0.45;
    let cs = cos(spin) / size;
    let sn = sin(spin) / size;
    for y in 100 {
        for x in 160 {
            let dx = x + 0.5 - cx;
            let dy = y + 0.5 - cy;
            let rgb = over(MID + dx * cs + dy * sn, MID - dx * sn + dy * cs, backdrop(x, y, light), premultiplied);
            put_rgb(pixels[..], x, y, rgb[0], rgb[1], rgb[2]);
        }
    }
    // Magnify the star's left edge, wherever its spin has put it.
    let sx = round(cx - size * edge_to_the_left(spin)) - 6;
    let sy = round(cy) - 6;
    magnify(sx as i64, sy as i64);
    pixel_buffer(pixels[..], 160, 100);
    actor(34, 94, STAND, 2);
    if !light {
        opacity(0.7);
        actor(34, 94, STAND, 2, "shade");
        opacity(1);
    }
    line(sx, sy, 54, 6, "rgba(243,244,255,0.55)");
    line(sx, sy + 12, 54, 54, "rgba(243,244,255,0.55)");
    box(sx, sy, 12, 12, WHITE);
    box(6, 6, 48, 48, WHITE);
}
