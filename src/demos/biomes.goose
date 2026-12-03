namespace biomes_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0; 64000];

// Four noise maps, each a 32 x 32 wrapping lattice of random numbers: temperature, moisture, height, jitter.
var lattice: f64[4096] = [0.0; 4096];
var lattice_seed = -1.0;

// Ten biome colours, and the 4 x 4 lookup table (rows: dry to wet, columns: cold to hot).
var pal: f64[30] = [0.0; 30];
var cells: i64[16] = [0; 16];
var ready = false;

// Settings for this frame.
var size = 1.0;
var soft = true;
var use_height = true;
var seed = 0.0;

// What the colour function hands back.
var cr = 0.0;
var cg = 0.0;
var cb = 0.0;
var dom = 0;

fn mix(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }
fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}
fn fract(x: f64) -> f64 { x - floor(x) }

fn setup() {
    let c = [
        236.0, 242.0, 250.0,
        146.0, 160.0, 140.0,
        200.0, 224.0, 226.0,
        47.0, 102.0, 74.0,
        126.0, 186.0, 76.0,
        58.0, 146.0, 62.0,
        196.0, 178.0, 84.0,
        236.0, 208.0, 128.0,
        22.0, 128.0, 70.0,
        200.0, 128.0, 76.0
    ];
    for i in 30 { pal[i] = c[i]; }
    // Rows go from dry to wet, columns from cold to hot.
    let t = [
        1, 4, 7, 7,
        0, 4, 6, 9,
        2, 3, 5, 8,
        2, 3, 8, 8
    ];
    for i in 16 { cells[i] = t[i]; }
    ready = true;
}

fn refill() {
    for i in 4096 {
        let s = sin(i * 12.9898 + seed * 37.719 + 78.233) * 43758.5453;
        lattice[i] = s - floor(s);
    }
    lattice_seed = seed;
}

fn lat(ch: i64, x: i64, y: i64) -> f64 {
    let yy = ((y % 32) + 32) % 32;
    let xx = ((x % 32) + 32) % 32;
    return lattice[ch * 1024 + yy * 32 + xx];
}

// Smooth value noise on one of the four lattices.
fn noise(ch: i64, x: f64, y: f64) -> f64 {
    let fx = floor(x);
    let fy = floor(y);
    let tx = x - fx;
    let ty = y - fy;
    let ux = tx * tx * (3 - 2 * tx);
    let uy = ty * ty * (3 - 2 * ty);
    let ix = fx as i64;
    let iy = fy as i64;
    let a = mix(lat(ch, ix, iy), lat(ch, ix + 1, iy), ux);
    let b = mix(lat(ch, ix, iy + 1), lat(ch, ix + 1, iy + 1), ux);
    return mix(a, b, uy);
}

// Layered noise: each octave is half as strong, twice as fine and turned a little so the grid never shows.
// The result is stretched so it uses the whole 0 to 1 range.
fn fbm(ch: i64, x: f64, y: f64, octaves: i64, gain: f64) -> f64 {
    var sum = 0.0;
    var amp = 0.5;
    var total = 0.0;
    var u = x;
    var v = y;
    var i = 0;
    while i < octaves {
        sum = sum + amp * noise(ch, u, v);
        total = total + amp;
        amp = amp * 0.5;
        let nu = u * 1.6 + v * 1.2 + 11.3;
        let nv = v * 1.6 - u * 1.2 + 5.7;
        u = nu;
        v = nv;
        i = i + 1;
    }
    return clamp((sum / total - 0.5) * gain + 0.5, 0.0, 1.0);
}

// The three big maps, in world pixels. A bigger "size" stretches them.
fn height_at(wx: f64, wy: f64) -> f64 { fbm(2, wx / (36.0 * size), wy / (36.0 * size), 3, 1.7) }
fn temp_at(wx: f64, wy: f64, h: f64) -> f64 {
    var t = fbm(0, wx / (120.0 * size), wy / (120.0 * size), 2, 2.4);
    // Higher ground is colder.
    if use_height { t = t - max(0.0, h - 0.62) * 1.0; }
    return clamp(t, 0.0, 1.0);
}
fn moist_at(wx: f64, wy: f64) -> f64 { fbm(1, wx / (90.0 * size) + 40.0, wy / (90.0 * size) + 40.0, 2, 2.4) }

// The lookup: temperature and moisture in, a biome colour out. Soft mode blends the four nearest cells of the table.
fn lookup(t: f64, m: f64) {
    var i0 = clamp(floor(t * 4), 0.0, 3.0) as i64;
    var j0 = clamp(floor(m * 4), 0.0, 3.0) as i64;
    var i1 = i0;
    var j1 = j0;
    var fx = 0.0;
    var fy = 0.0;
    if soft {
        let u = t * 4 - 0.5;
        let v = m * 4 - 0.5;
        let fu = floor(u);
        let fv = floor(v);
        i0 = clamp(fu, 0.0, 3.0) as i64;
        i1 = clamp(fu + 1, 0.0, 3.0) as i64;
        j0 = clamp(fv, 0.0, 3.0) as i64;
        j1 = clamp(fv + 1, 0.0, 3.0) as i64;
        fx = smoothstep(0.3, 0.7, u - fu);
        fy = smoothstep(0.3, 0.7, v - fv);
    }
    let a = cells[j0 * 4 + i0] * 3;
    let b = cells[j0 * 4 + i1] * 3;
    let c = cells[j1 * 4 + i0] * 3;
    let d = cells[j1 * 4 + i1] * 3;
    cr = mix(mix(pal[a], pal[b], fx), mix(pal[c], pal[d], fx), fy);
    cg = mix(mix(pal[a + 1], pal[b + 1], fx), mix(pal[c + 1], pal[d + 1], fx), fy);
    cb = mix(mix(pal[a + 2], pal[b + 2], fx), mix(pal[c + 2], pal[d + 2], fx), fy);
    let ni = if fx < 0.5 { i0 } else { i1 };
    let nj = if fy < 0.5 { j0 } else { j1 };
    dom = cells[nj * 4 + ni];
}

fn put(x: i64, y: i64, r: f64, g: f64, b: f64) {
    let i = 4 * (160 * y + x);
    pixels[i] = clamp(r, 0.0, 255.0) as u8;
    pixels[i + 1] = clamp(g, 0.0, 255.0) as u8;
    pixels[i + 2] = clamp(b, 0.0, 255.0) as u8;
    pixels[i + 3] = 255;
}

fn tree_density(b: i64) -> f64 {
    if b == 2 || b == 3 || b == 5 { return 0.14; }
    if b == 8 { return 0.24; }
    if b == 6 { return 0.04; }
    if b == 4 { return 0.025; }
    return 0.0;
}

export "biomes" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !ready { setup(); }
    size = clamp(number_control("size", 1.0), 0.4, 2.5);
    soft = toggle("blend");
    use_height = toggle("height");
    seed = floor(number_control("seed", 7));
    let show_t = toggle("show_temp");
    let show_m = toggle("show_moist");
    if seed != lattice_seed { refill(); }

    // The camera drifts across an endless world; nothing is stored, every pixel is worked out from its world position.
    let sx = floor(time * 5.0) + seed * 311.0;
    let sy = floor(time * 1.5) + seed * 173.0;
    let sea = 0.37;

    for y in 100 {
        for x in 160 {
            let wx = x + sx;
            let wy = y + sy;
            let h = height_at(wx, wy);
            var t = temp_at(wx, wy, h);
            var m = moist_at(wx, wy);
            var r = 0.0;
            var g = 0.0;
            var b = 0.0;
            if show_t || show_m {
                // The raw maps: red for temperature, blue for moisture.
                if show_t && show_m {
                    r = 40.0 + 215.0 * t; g = 40.0 + 60.0 * (1.0 - abs(t - m)); b = 40.0 + 215.0 * m;
                } else if show_t {
                    r = mix(30.0, 255.0, t); g = mix(60.0, 170.0, 1.0 - abs(t - 0.5) * 2.0); b = mix(220.0, 30.0, t);
                } else {
                    r = mix(214.0, 20.0, m); g = mix(180.0, 80.0, m); b = mix(120.0, 220.0, m);
                }
            } else {
                // A little fine noise nudges the climate before the lookup, so borders wander instead of following the smooth maps.
                if soft {
                    t = t + (noise(3, wx / 5.0, wy / 5.0) - 0.5) * 0.14;
                    m = m + (noise(3, wx / 5.0 + 50.0, wy / 5.0 + 50.0) - 0.5) * 0.14;
                }
                lookup(t, m);
                r = cr; g = cg; b = cb;
                let hh = hash_pixel(wx, wy);
                // Per-biome touches: trees, dunes, speckle.
                if hh < tree_density(dom) {
                    r = r * 0.62; g = g * 0.66; b = b * 0.66;
                } else if dom == 7 || dom == 9 {
                    let d = sin((wx + wy * 0.5) * 0.45 + noise(3, wx / 9.0, wy / 9.0) * 7.0);
                    let k = 1.0 + 0.07 * d;
                    r = r * k; g = g * k; b = b * k;
                } else {
                    let k = 0.96 + 0.08 * hh;
                    r = r * k; g = g * k; b = b * k;
                }
                if use_height {
                    if h < sea {
                        let d = clamp((sea - h) / 0.18, 0.0, 1.0);
                        r = mix(66.0, 22.0, d); g = mix(150.0, 62.0, d); b = mix(206.0, 138.0, d);
                        let w = sin((wx * 0.7 + wy * 0.4) + time * 2.2 + noise(3, wx / 7.0, wy / 7.0) * 9.0);
                        if w > 0.9 && d < 0.8 { r = r + 40.0; g = g + 44.0; b = b + 34.0; }
                    } else if h < sea + 0.028 {
                        r = 238.0; g = 222.0; b = 160.0;
                    } else if h > 0.77 {
                        // Bare rock above the trees, white where it is high enough to stay frozen.
                        let rock = smoothstep(0.77, 0.82, h);
                        let ridge = 0.92 + 0.16 * hh;
                        r = mix(r, 126.0 * ridge, rock); g = mix(g, 118.0 * ridge, rock); b = mix(b, 112.0 * ridge, rock);
                        let cap = smoothstep(0.9, 0.95, h);
                        r = mix(r, 246.0, cap); g = mix(g, 248.0, cap); b = mix(b, 255.0, cap);
                    }
                }
            }
            put(x, y, r, g, b);
        }
    }

    // The point being read: under the pointer, or the middle of the picture.
    var qx = 80.0;
    var qy = 50.0;
    if hover { qx = clamp(floor(px), 0.0, 159.0); qy = clamp(floor(py), 0.0, 99.0); }
    let qh = height_at(qx + sx, qy + sy);
    let qt = temp_at(qx + sx, qy + sy, qh);
    let qm = moist_at(qx + sx, qy + sy);

    // Crosshair on the map.
    let ci = qx as i64;
    let cj = qy as i64;
    for d in 3 {
        let o = 2 + d;
        if ci - o >= 0 { put(ci - o, cj, 255.0, 255.0, 255.0); }
        if ci + o < 160 { put(ci + o, cj, 255.0, 255.0, 255.0); }
        if cj - o >= 0 { put(ci, cj - o, 255.0, 255.0, 255.0); }
        if cj + o < 100 { put(ci, cj + o, 255.0, 255.0, 255.0); }
    }

    // The lookup table in the corner: temperature across, moisture up. The same function that colours the map.
    let ix = 131;
    let iy = 69;
    let n = 26;
    for y in 28 {
        for x in 28 {
            let ox = ix - 1 + x;
            let oy = iy - 1 + y;
            if x == 0 || y == 0 || x == 27 || y == 27 {
                put(ox, oy, 12.0, 14.0, 24.0);
            } else {
                lookup((x - 1 + 0.5) / n, 1.0 - (y - 1 + 0.5) / n);
                put(ox, oy, cr, cg, cb);
            }
        }
    }
    // Marker where this spot's climate lands in the table.
    let mx = (ix + clamp(qt, 0.1, 0.9) * n) as i64;
    let my = (iy + (1.0 - clamp(qm, 0.1, 0.9)) * n) as i64;
    for dy in 5 {
        for dx in 5 {
            let ex = abs(dx - 2) == 2 || abs(dy - 2) == 2;
            if ex { put(mx - 2 + dx, my - 2 + dy, 14.0, 16.0, 30.0); } else { put(mx - 2 + dx, my - 2 + dy, 255.0, 255.0, 255.0); }
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}

fn hash_pixel(x: f64, y: f64) -> f64 {
    let s = sin(x * 127.1 + y * 311.7 + seed * 17.3) * 43758.5453;
    return s - floor(s);
}
