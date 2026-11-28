import std;
import math;

// Browser drawing primitives use a 160 × 100 logical canvas.
let W = 160.0;
let H = 100.0;
let GY = 78.0;
let MY = 44.0;
let BG = "#0a0a0a";
let BG2 = "#171717";
let LINE = "#333333";
let INK = "#0e0f26";
let WHITE = "#f3f4ff";
let MAG = "#ff2bd6";
let SUN = "#ffd447";
let MOSS = "#3ed598";
let SKY = "#6fa8ff";
let RED = "#ff5d6c";
let DIRT = "#9a6348";
let DIRT2 = "#7c4c3a";
let STONE = "#8d93b8";
let STONE2 = "#6d7299";
let LEAF = "#2aa877";
let WATER = "#3f7fe0";
let SKY_BG = "#5d6fd6";
let MINT = "#8ae2cf";
let PINK = "#ff769d";
let GOLD = "#ffda83";

extern fn artwork(name: const u8[:], x: f64 = 0, y: f64 = 0, w: f64 = 160, h: f64 = 100);
extern fn draw_prop(name: const u8[:], x: f64, y: f64, w: f64, h: f64);
extern fn read_art(name: const u8[:], dest: u8[:]);
extern fn rect(x: f64, y: f64, w: f64, h: f64, color: const u8[:]);
extern fn box(x: f64, y: f64, w: f64, h: f64, color: const u8[:]);
extern fn ell(x: f64, y: f64, rx: f64, ry: f64, color: const u8[:]);
extern fn line(x: f64, y: f64, ex: f64, ey: f64, color: const u8[:], dash: f64 = 0.0, gap: f64 = 0.0);
extern fn ring(x: f64, y: f64, radius: f64, color: const u8[:], dash: f64 = 0.0, gap: f64 = 0.0);
extern fn cross(x: f64, y: f64, color: const u8[:], radius: f64);
extern fn quad(ax: f64, ay: f64, bx: f64, by: f64, cx: f64, cy: f64, dx: f64, dy: f64, color: const u8[:]);
extern fn save();
extern fn restore();
extern fn scale(x: f64, y: f64);
extern fn translate(x: f64, y: f64);
extern fn rotate(angle: f64);
extern fn matrix(a: f64, b: f64, c: f64, d: f64, x: f64, y: f64);
extern fn opacity(value: f64);
extern fn smooth(enabled: bool);
extern fn additive(enabled: bool);
extern fn clip_out_quad(ax: f64, ay: f64, bx: f64, by: f64, cx: f64, cy: f64, dx: f64, dy: f64);
extern fn clip_sector(x: f64, y: f64, angle: f64, width: f64, radius: f64);
extern fn checker(x: f64, y: f64, w: f64, h: f64, size: f64);
extern fn ground(y: f64 = 78.0);
extern fn tree(x: f64, y: f64, size: f64);
extern fn ledge(x: f64, y: f64, w: f64, h: f64);
extern fn signal_jump(active: bool);
extern fn tiles(w: f64 = 160.0, h: f64 = 100.0);
extern fn cabinet(x: f64, y: f64, w: f64, h: f64);
extern fn courier_boot(lift: f64);
extern fn courier_leg(hip_y: f64, heel_x: f64, heel_y: f64, lift: f64);
extern fn courier_torso();
extern fn key(x: f64, y: f64, lit: bool);
extern fn beam(x: f64, y: f64, angle: f64, width: f64, reach: f64);
extern fn tile_image(kind: f64, x: f64, y: f64, size: f64);
extern fn grid(alpha: f64);
extern fn draw_map(count: f64, highlight: f64);
extern fn sprite(frame: f64, x: f64, y: f64, sx: f64, sy: f64, palette: const u8[:], costume: const u8[:], angle: f64, ox: f64, oy: f64, flip: bool);
extern fn world(y: f64, left: f64, right: f64);
extern fn lit_scene();
extern fn darkness(amount: f64, x: f64, y: f64, radius: f64);
extern fn lit_floor(x: f64, y: f64);
extern fn lamp(x: f64, y: f64);
extern fn draw_block(x: f64, y: f64, w: f64, h: f64);
extern fn cast_shadow(x: f64, y: f64, w: f64, h: f64, lx: f64, ly: f64, col: const u8[:]);
extern fn view_start(cam: f64, y: f64);
extern fn dash_box(x: f64, y: f64, w: f64, h: f64, color: const u8[:], dash: f64 = 3.0);
extern fn number_control(name: const u8[:], fallback: f64) -> f64;
extern fn toggle(name: const u8[:]) -> bool;
extern fn random_unit() -> f64;
extern fn cell_count() -> i32;
extern fn cell_x(index: f64) -> i32;
extern fn cell_y(index: f64) -> i32;
extern fn cell_kind(index: f64) -> i32;
extern fn tile_at(x: f64, y: f64) -> i32;
extern fn swatch(palette: const u8[:], index: f64, x: f64, y: f64);
extern fn glow(x: f64, y: f64, radius: f64, r: f64, g: f64, b: f64);
extern fn buffer_start(w: f64, h: f64, factor: f64);
extern fn buffer_end();
extern fn buffer_draw(x: f64, y: f64, w: f64, h: f64);
extern fn pixel_buffer(ptr: const u8[:], w: i32, h: i32);
extern fn panel_slice(sx: f64, sy: f64, sw: f64, sh: f64, x: f64, y: f64, w: f64, h: f64);
extern fn mix_square(x: f64, y: f64, size: f64, angle: f64, fraction: f64);
struct CourierLeg { hip_y: f64, heel_x: f64, heel_y: f64, lift: f64 }

// Distance is measured along the travel axis in unscaled sprite units. On the
// support portion of a stride the heel retreats exactly as far as the body moves.
fn courier(x: f64, y: f64, travel: f64, aim: f64, distance: f64 = -1.0, stance: f64 = 0.0, step_length: f64 = 7.5) {
    let sideways = abs(sin(stance));
    save();
    translate(x, y);
    rotate(travel + stance);
    let cycle = distance / (2 * step_length) + 0.04;
    let weight = if distance >= 0 { -sin(2 * PI * cycle) } else { 0.0 };
    var legs = [CourierLeg { 0.0, 0.0, 0.0, 0.0 }; 2];
    for i in 2 {
        let side = if i == 0 { -1.0 } else { 1.0 };
        var reach = 0.0;
        var lift = 0.0;
        if distance >= 0 {
            let phase = (cycle + 0.5 * i) % 1.0;
            let swing = clamp((phase - 0.58) / 0.42, 0.0, 1.0);
            let transfer = swing * swing * (3.0 - 2.0 * swing);
            reach = step_length * (0.58 - 2 * phase + 2 * transfer);
            lift = sin(PI * swing) * sin(PI * swing);
        }
        let heel_x = -5.45 + side * 0.85 * sideways + cos(stance) * reach + 0.85 * lift;
        let heel_y = side * (2.15 + 0.8 * sideways) - sin(stance) * reach;
        legs[i] = CourierLeg { hip_y: side * 1.65 + 0.72 * weight, heel_x: heel_x, heel_y: heel_y, lift: lift };
        save();
        translate(heel_x, heel_y);
        rotate(side * (0.12 + 0.10 * lift));
        courier_boot(lift);
        restore();
    }
    // Both boots sit below both trouser legs, even when the feet cross.
    for leg in legs {
        courier_leg(leg.hip_y, leg.heel_x, leg.heel_y, leg.lift);
    }
    translate(0.35, 0.85 * weight);
    rotate(aim - travel - stance);
    courier_torso();
    restore();
}

fn actor(x: f64, feet: f64, frame: f64 = 0.0, size: f64 = 2.0,
         pal: const u8[:] = "base", costume: const u8[:] = "plain", flip: bool = false) {
    let origin = if flip { 6.0 } else { -6.0 };
    sprite(frame, x + origin * size, feet - 12.0 * size, size, size, pal, costume, 0, 0, 0, flip);
}
fn image(frame: f64, x: f64, y: f64, size: f64, pal: const u8[:] = "base", costume: const u8[:] = "plain") {
    sprite(frame, x, y, size, size, pal, costume, 0, 0, 0, false);
}
fn rise(t: f64, speed: f64, gravity: f64) -> f64 { speed * t - gravity * t * t / 2.0 }
fn mix_value(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }
fn walk(t: f64) -> f64 { (((t * 16.0) as i64 % 8) as f64) / 2.0 }
fn pingpong(t: f64) -> f64 { let p = t % 2.0; if p < 1.0 { p } else { 2.0 - p } }
fn ease_in_out(t: f64) -> f64 {
    if t < 0.5 {
        return 2.0 * t * t;
    }
    let tail = 2.0 - 2.0 * t;
    return 1.0 - tail * tail / 2.0;
}

// Orthographic view of two spheres. Their front surfaces satisfy x² + y² + z² = r².
struct Surface {
    nx: f64, ny: f64, nz: f64, radius: f64,
}
fn sphere_surface(x: i64, y: i64) -> Surface {
    let small = x >= 99;
    let radius = if small { 17.0 } else { 31.0 };
    let cx = if small { 120 } else { 63 };
    let nx = (x - cx) / radius;
    let cy = if small { 59 } else { 45 };
    let ny = (cy - y) / radius;
    let z2 = 1.0 - nx * nx - ny * ny;
    return Surface { nx: nx, ny: ny, nz: sqrt(max(0.0, z2)), radius: if z2 >= 0.0 { radius } else { 0.0 } };
}
// Sample the lesson's image in Goose so post-processing and lighting act on the artwork.
var source_pixels: u8[64000] = [0;64000];
var texture_ready = false;
fn load_texture(name: const u8[:]) {
    if !texture_ready {
        read_art(name, source_pixels[..]);
        texture_ready = true;
    }
}
fn texel(x: i64, y: i64) -> f64[3] {
    let i = (clamp(y, 0, 99) * 160 + clamp(x, 0, 159)) * 4;
    return [source_pixels[i] as f64, source_pixels[i + 1] as f64, source_pixels[i + 2] as f64];
}
fn contact_shadow(x: i64, y: i64, cx: f64, width: f64) -> f64 {
    let dx = (x - cx) / width;
    let dy = (y - 76) / 3.8;
    return max(0.0, 1 - dx * dx - dy * dy);
}
fn studio_colour(x: i64, y: i64) -> f64[3] {
    let rgb = texel(x, y);
    let shade = 1 - 0.7 * max(contact_shadow(x, y, 63, 24), contact_shadow(x, y, 120, 13));
    return [rgb[0] * shade, rgb[1] * shade, rgb[2] * shade];
}
fn put_rgb(buf: u8[:], x: i64, y: i64, r: f64, g: f64, b: f64) {
    let i = 4 * (160 * y + x);
    buf[i] = clamp(r, 0.0, 255.0) as u8;
    buf[i + 1] = clamp(g, 0.0, 255.0) as u8;
    buf[i + 2] = clamp(b, 0.0, 255.0) as u8;
    buf[i + 3] = 255;
}
fn bayer_threshold(x: i64, y: i64) -> f64 {
    let ranks = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
    return (ranks[(y % 4) * 4 + x % 4] + 0.5) / 16.0;
}
// Pan across the coast while the shader's coordinates stay fixed to the screen.
fn coast_sample(x: i64, y: i64, pan: f64) -> f64[3] {
    return texel((x * 0.85 + pan * 0.15) as i64, y);
}
