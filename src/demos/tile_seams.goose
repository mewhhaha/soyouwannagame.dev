namespace tile_seams_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

// The level, one character per 8 × 8 tile. It repeats to the right.
let LEVEL = [
    "................................................",
    "................................................",
    "........................................qq......",
    "..............qqq...............................",
    "...ss...................................sss.....",
    "......pppp...........bbbbbb.......pppp..........",
    "................................................",
    "................................................",
    "................................................",
    "GGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGG",
    "dddddddddddddddddddddssdddddddddddddddddddddsddd",
    "ddddddddsddddddddddddsddddddddddddsddddddddddddd",
    "dddddddddddddddddddddddddddddddddddddddssddddddd",
    "dddddddddddddddddddddddddddddddddddddddddddddddd",
];
let COLS = 48;
let ROWS = 14;

// Where each tile sits in the atlas: four across, two down, packed edge to edge.
let ATLAS_ORDER = "Gbdwqksp";
var plain: f64[1536] = [0.0;1536];     // 32 × 16 texels
var padded: f64[2400] = [0.0;2400];    // 40 × 20 texels: every tile with a 1-texel border
var built = false;

fn hash(x: i64, y: i64) -> f64 { let s = sin(x * 12.9898 + y * 78.233) * 43758.5453; s - floor(s) }

// One texel of one tile's pixel art, x and y from 0 to 7.
fn paint_tile(kind: u8, x: i64, y: i64) -> f64[3] {
    let n = hash(x + kind * 8, y);
    let mortar = y % 4 == 3;
    return match kind {
        // Grass over earth, and plain earth.
        'G' => if y == 0 { [156.0, 226.0, 104.0] }
               else if y < 2 || (y == 2 && n > 0.4) { [84.0, 184.0, 80.0] }
               else { [132.0 - 30 * n, 86.0 - 20 * n, 58.0] },
        'd' => if n > 0.86 { [92.0, 58.0, 44.0] } else { [134.0 - 14 * n, 88.0 - 10 * n, 60.0] },
        // Red brick and grey stone, laid in courses four texels high.
        'b' => if mortar || (x + 2 + 4 * (y / 4)) % 8 == 0 { [232.0, 196.0, 180.0] }
               else { [214.0 - 30 * n, 64.0, 70.0] },
        's' => if mortar || (x + 3 * (y / 4)) % 6 == 0 { [70.0, 74.0, 98.0] }
               else { [156.0 + 24 * n, 162.0 + 24 * n, 186.0 + 20 * n] },
        // Water, a gold block, dark rock and wooden planks.
        'w' => if (x + y * 3) % 8 == 0 { [236.0, 250.0, 255.0] } else { [92.0, 204.0, 236.0] },
        'q' => if x == 0 || y == 0 { [255.0, 238.0, 150.0] }
               else if x == 7 || y == 7 { [176.0, 98.0, 24.0] }
               else { [246.0, 184.0, 54.0] },
        'k' => [40.0 + 14 * n, 30.0 + 10 * n, 58.0 + 12 * n],
        _ => if y % 3 == 2 { [96.0, 52.0, 30.0] } else { [196.0 - 24 * n, 124.0 - 16 * n, 62.0] },
    };
}

fn build_atlases() {
    for y in 16 {
        for x in 32 {
            let rgb = paint_tile(ATLAS_ORDER[(y / 8) * 4 + x / 8], x % 8, y % 8);
            for c in 3 { plain[(y * 32 + x) * 3 + c] = rgb[c]; }
        }
    }
    // Padding: each tile gets a 10 × 10 cell, and its outermost texels are copied one step outward.
    for y in 20 {
        for x in 40 {
            let rgb = paint_tile(ATLAS_ORDER[(y / 10) * 4 + x / 10], clamp(x % 10 - 1, 0, 7), clamp(y % 10 - 1, 0, 7));
            for c in 3 { padded[(y * 40 + x) * 3 + c] = rgb[c]; }
        }
    }
}

// One atlas texel. Reads past the atlas edge stop at the edge.
fn atlas_texel(atlas: const f64[:], width: i64, x: i64, y: i64, c: i64) -> f64 {
    let height = atlas.len / 3 / width;
    return atlas[(clamp(y, 0, height - 1) * width + clamp(x, 0, width - 1)) * 3 + c];
}

// Bilinear filtering: blend the four atlas texels nearest to (ax, ay). Near a tile's edge,
// two of those four belong to whatever tile is packed next to it in the atlas.
fn bilinear(atlas: const f64[:], width: i64, ax: f64, ay: f64) -> f64[3] {
    let x0 = floor(ax - 0.5) as i64;
    let y0 = floor(ay - 0.5) as i64;
    let tx = ax - 0.5 - x0;
    let ty = ay - 0.5 - y0;
    var rgb = [0.0;3];
    for c in 3 {
        let a = atlas_texel(atlas, width, x0, y0, c);
        let b = atlas_texel(atlas, width, x0 + 1, y0, c);
        let d = atlas_texel(atlas, width, x0, y0 + 1, c);
        let e = atlas_texel(atlas, width, x0 + 1, y0 + 1, c);
        rgb[c] = mix_value(mix_value(a, b, tx), mix_value(d, e, tx), ty);
    }
    return rgb;
}

// Draw a 12 × 12 patch of the screen four times larger in the top-right corner.
fn magnify(sx: i64, sy: i64) {
    for y in 48 {
        for x in 48 {
            let from = ((sy + y / 4) * 160 + sx + x / 4) * 4;
            let to = ((4 + y) * 160 + 108 + x) * 4;
            for c in 3 { pixels[to + c] = pixels[from + c]; }
        }
    }
}

export "tile-seams" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !built { build_atlases(); built = true; }
    let padding = toggle("padding");
    let snap = toggle("snap");
    // The camera drifts and is zoomed in slightly, so tile edges fall between screen pixels.
    // A pixel-perfect camera uses a whole-number zoom and stops on whole pixels instead.
    var zoom = 1.07;
    var cam_x = time * 5.3;
    var cam_y = 7 + 2.6 * sin(time * 0.9);
    if snap {
        zoom = 1;
        cam_x = round(cam_x);
        cam_y = round(cam_y);
    }
    load_texture("valley");
    for y in 100 {
        for x in 160 {
            let wx = cam_x + (x + 0.5) / zoom;
            let wy = cam_y + (y + 0.5) / zoom;
            let col = (floor(wx / 8) as i64) % COLS;
            let row = clamp(floor(wy / 8) as i64, 0, ROWS - 1);
            let kind = LEVEL[row][col];
            if kind == '.' {
                let sky = texel(x, y);
                put_rgb(pixels[..], x, y, sky[0], sky[1], sky[2]);
                continue;
            }
            // Each tile shows its own 8 × 8 corner of the atlas. In the padded atlas every tile
            // has a 10 × 10 cell and starts one texel in.
            let slot = position(ATLAS_ORDER, kind);
            let cell = if padding { 10 } else { 8 };
            let start = if padding { 1 } else { 0 };
            let lx = wx - floor(wx / 8) * 8;
            let ly = wy - floor(wy / 8) * 8;
            let rgb = bilinear(if padding { padded[..] } else { plain[..] }, 4 * cell,
                               (slot % 4) * cell + start + lx, (slot / 4) * cell + start + ly);
            put_rgb(pixels[..], x, y, rgb[0], rgb[1], rgb[2]);
        }
    }
    magnify(120, 62);
    pixel_buffer(pixels[..], 160, 100);
    actor(52, (72 - cam_y) * zoom, walk(time * 0.35), 2 * zoom, "base", "courier-tail");
    line(120, 62, 108, 52, "rgba(243,244,255,0.55)");
    line(132, 62, 156, 52, "rgba(243,244,255,0.55)");
    box(120, 62, 12, 12, WHITE);
    box(108, 4, 48, 48, WHITE);
}
