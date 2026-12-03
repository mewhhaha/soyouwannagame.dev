namespace mipmapping_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

// The floor texture is 32 × 32 texels: two cream and two slate tiles of 16 texels each.
// Its mip levels follow it in the same array, each half as wide as the last, down to 1 × 1.
let SIZE = 32;
let LEVELS = 6;
var texels: f64[4095] = [0.0;4095];
var built = false;

let HORIZON = 30.0;
let EYE = 3.2;      // camera height, in tiles
let LENS = 70.0;    // focal length, in pixels
let TILE = 16.0;    // texels per tile

fn level_size(level: i64) -> i64 { SIZE >> level }
// Where a level's first texel sits in `texels`, three floats per texel.
fn level_start(level: i64) -> i64 {
    var start = 0;
    for k in level { start += level_size(k) * level_size(k) * 3; }
    return start;
}

fn hash(x: i64, y: i64) -> f64 { let s = sin(x * 12.9898 + y * 78.233) * 43758.5453; s - floor(s) }

// Bevelled tiles: a lit top-left rim, a shadowed bottom-right rim, and a gold inlay on the slate.
fn paint_texel(x: i64, y: i64) -> f64[3] {
    let slate = (x / 16 + y / 16) % 2 == 1;
    let lx = x % 16;
    let ly = y % 16;
    let rim = if lx == 15 || ly == 15 { 0.55 } else if lx == 0 || ly == 0 { 1.25 } else { 1.0 };
    let grain = 0.94 + 0.08 * hash(x, y);
    if slate && abs(lx - 7.5) + abs(ly - 7.5) < 3.5 { return [250.0, 204.0, 96.0]; }
    let base = if slate { [44.0, 62.0, 92.0] } else { [236.0, 224.0, 198.0] };
    return [base[0] * rim * grain, base[1] * rim * grain, base[2] * rim * grain];
}

// Each mip level is the one above it shrunk by half: every texel averages a 2 × 2 block.
fn build_mips() {
    for y in SIZE {
        for x in SIZE {
            let rgb = paint_texel(x, y);
            for c in 3 { texels[(y * SIZE + x) * 3 + c] = min(255.0, rgb[c]); }
        }
    }
    for level in 1..LEVELS {
        let size = level_size(level);
        let up = level_start(level - 1);
        let here = level_start(level);
        for y in size {
            for x in size {
                for c in 3 {
                    let i = up + (2 * y * 2 * size + 2 * x) * 3 + c;
                    let sum = texels[i] + texels[i + 3] + texels[i + 6 * size] + texels[i + 6 * size + 3];
                    texels[here + (y * size + x) * 3 + c] = sum / 4;
                }
            }
        }
    }
}

// Point sampling: the one texel of this level under (u, v), measured in full-size texels.
fn fetch(level: i64, u: f64, v: f64) -> f64[3] {
    let size = level_size(level);
    let x = (floor(u) as i64 >> level) % size;
    let y = (floor(v) as i64 >> level) % size;
    let i = level_start(level) + (y * size + x) * 3;
    return [texels[i], texels[i + 1], texels[i + 2]];
}

// Mipmapping: pick the level whose texels are about one screen pixel wide here, so each
// pixel reads an average of everything it covers. Between two levels, blend them.
fn mipmapped(footprint: f64, u: f64, v: f64) -> f64[3] {
    let level = clamp(log2(max(footprint, 1.0)), 0.0, LEVELS - 1.001);
    let near = floor(level) as i64;
    let a = fetch(near, u, v);
    let b = fetch(near + 1, u, v);
    let t = level - near;
    return [mix_value(a[0], b[0], t), mix_value(a[1], b[1], t), mix_value(a[2], b[2], t)];
}

// Anisotropic filtering: on a floor the footprint is long and thin, far deeper than it is wide.
// Plain mipmapping picks its level from the long side and smears the short side with it.
// Here the level comes from the short side, and up to 16 samples are spread along the long one.
fn anisotropic(across: f64, along: f64, u: f64, v: f64, dir_u: f64, dir_v: f64) -> f64[3] {
    let taps = clamp(ceil(along / across), 1.0, 16.0) as i64;
    let width = max(across, along / taps);
    var r = 0.0;
    var g = 0.0;
    var b = 0.0;
    for k in taps {
        let offset = ((k + 0.5) / taps - 0.5) * along;
        let rgb = mipmapped(width, u + dir_u * offset, v + dir_v * offset);
        r = r + rgb[0];
        g = g + rgb[1];
        b = b + rgb[2];
    }
    return [r / taps, g / taps, b / taps];
}

// Lantern posts line the promenade every five tiles, drawn far to near.
fn lanterns(walked: f64, cs: f64, sn: f64) {
    let first = floor(walked / 5) as i64;
    for i in 9 {
        let row = first + 9 - i;
        for u in [-3.2, 3.2] {
            let along = row * 5 - walked;
            let side = u * cs - along * sn;
            let depth = u * sn + along * cs;
            guard depth > 1 else { continue; }
            let scale = LENS / depth;
            draw_prop("lantern", 80 + side * scale - 0.35 * scale, HORIZON + EYE * scale - 1.4 * scale,
                      0.7 * scale, 1.4 * scale);
        }
    }
}

export "mipmapping" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !built { build_mips(); built = true; }
    load_texture("ridge");
    let mips = toggle("mips");
    let aniso = toggle("aniso");
    let yaw = if hover { (px - 80) / 200 } else { 0.22 * sin(time * 0.23) };
    let cs = cos(yaw);
    let sn = sin(yaw);
    let walked = time * 0.9;
    for y in 100 {
        if y < HORIZON {
            for x in 160 {
                let sky = texel(x, (y * 64 / HORIZON) as i64);
                put_rgb(pixels[..], x, y, sky[0], sky[1], sky[2]);
            }
            continue;
        }
        // One row of floor lies at one distance. Stepping a pixel across moves `across` texels
        // over the floor; stepping a row down moves `along` texels. The larger is the footprint.
        let below = y + 0.5 - HORIZON;
        let depth = EYE * LENS / below;
        let across = TILE * depth / LENS;
        let along = TILE * depth * depth / (EYE * LENS);
        let footprint = max(across, along);
        let haze = min(0.4, depth / 260);
        for x in 160 {
            let side = (x + 0.5 - 80) * depth / LENS;
            let u = (side * cs + depth * sn) * TILE;
            let v = (depth * cs - side * sn + walked) * TILE;
            // The long side of the footprint points away from the camera along the floor.
            let reach = sqrt(side * side + depth * depth);
            let dir_u = (side * cs + depth * sn) / reach;
            let dir_v = (depth * cs - side * sn) / reach;
            let rgb = if !mips { fetch(0, u, v) }
                      else if aniso { anisotropic(across, along, u, v, dir_u, dir_v) }
                      else { mipmapped(footprint, u, v) };
            let sky = texel(x, 63);
            put_rgb(pixels[..], x, y, mix_value(rgb[0], sky[0], haze), mix_value(rgb[1], sky[1], haze),
                    mix_value(rgb[2], sky[2], haze));
        }
    }
    pixel_buffer(pixels[..], 160, 100);
    lanterns(walked, cs, sn);
}
