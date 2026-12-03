namespace underwater_look_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

// The dive repeats: sunlit shallows, down to the dark, and back up.
let LOOP = 22.0;
let SPEED = 32.0;           // how fast the sub moves along the seabed, world units per second
let SPAN = 700.0;           // the world repeats every SPAN units, so the dive loops
let TURN = 2 * PI / SPAN;

// Three layers of scenery behind the sub: far, middle and near.
let SCALE = [0.22, 0.5, 1.0];       // parallax: how far each layer slides on screen per world unit
let DIST = [95.0, 40.0, 13.0];      // water between the camera and the layer
let PHASE = [2.1, 1.0, 0.0];        // each layer has its own hills
let DEEPER = [70.0, 22.0, 0.0];     // and sits deeper
let LAMP_REACH = [0.0, 0.6, 1.0];   // the lamp lights the near layer, only dimly the middle one, never the far one
let WRECK_AT = 589.0;
let TOWER_AT = 440.0;

// Water eats red fastest, then green, then blue. These are per-unit rates for the red, green and blue channels.
let LIGHT_LOSS = [0.030, 0.020, 0.015];   // sunlight lost per unit of depth
let FOG_LOSS = [0.060, 0.026, 0.012];     // light lost per unit of distance through the water
let WATER = [25.0, 160.0, 175.0];         // the colour of the water itself at the surface
let LAMP = [1.0, 0.92, 0.78];
let RAYS = [40.0, 100.0, 95.0];
let FLAT_TINT = [0.42, 0.7, 0.95];        // the naive version: one blue multiply for everything

var floor_y: f64[480] = [0.0; 480];       // screen row where each layer's seabed starts, per column
var top_y: f64[480] = [0.0; 480];         // top of the coral in each column
var coral: f64[1440] = [0.0; 1440];       // coral colour per column
var local_x: f64[480] = [0.0; 480];       // distance from the landmark, in the layer's own units
var sun: f64[1200] = [0.0; 1200];         // sunlight colour at each row of each layer
var water: f64[300] = [0.0; 300];         // water colour at each row
var ray_row: f64[100] = [0.0; 100];
var ray_line: f64[260] = [0.0; 260];
var fog: f64[9] = [0.0; 9];

var lamp_x = 0.0;
var lamp_y = 0.0;
var lamp_dx = 1.0;
var lamp_dy = 0.0;
var lamp_on = true;

fn fract(x: f64) -> f64 { x - floor(x) }
fn hash(n: f64) -> f64 { fract(sin(n * 12.9898 + 78.233) * 43758.5453) }
fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

// The seabed: a slope that dives and climbs back once per loop, with bumps.
fn seabed(u: f64, phase: f64) -> f64 {
    let a = u * TURN + phase;
    return 30 + 70 * (1 - cos(a)) + 4 * sin(a * 5 + 1.3) + 2 * sin(a * 13 + 0.4);
}

// How much sunlight is left at this depth, per channel. Red goes first.
fn sun_at(h: f64, c: i64) -> f64 { exp(-LIGHT_LOSS[c] * max(h, 0.0)) }

// The headlamp: a cone from the nose that fades with distance.
fn lamp_at(x: f64, y: f64) -> f64 {
    if !lamp_on { return 0.0; }
    let vx = x - lamp_x;
    let vy = y - lamp_y;
    let along = vx * lamp_dx + vy * lamp_dy;
    if along <= 0 || along > 80 { return 0.0; }
    let perp = abs(vy * lamp_dx - vx * lamp_dy);
    let w = 2.0 + 0.26 * along;
    let edge = clamp((w - perp) / (0.45 * w + 1.0), 0.0, 1.0);
    let r = 1.0 - along / 80;
    return edge * r * r;
}

// A sunken ship in local units. 1 hull, 2 cabin, 3 porthole, 4 mast, 0 nothing.
fn wreck(lx0: f64, ly0: f64) -> i64 {
    let lx = lx0 * 0.7;
    let ly = ly0 * 0.7;
    let a = lx * 0.99 + ly * 0.14;
    let b = ly * 0.99 - lx * 0.14 + 4;
    let top = 13 + max(0.0, a - 24) * 0.5;
    let bottom = max(0.0, abs(a) - 30) * 0.6;
    if a > 17 && a < 20 && b > 13 && b < 46 { return 4; }
    if a > -26 && a < -8 && b > 13 && b < 22 - max(0.0, a + 14) * 0.4 { return 2; }
    if a > -20 && a < -15 && b > 22 && b < 32 { return 2; }
    if abs(a) < 36 && b > bottom && b < top {
        if a > -3 && a < 7 && b > 7 { return 0; }
        if b > 6 && b < 9 && (a + 40) % 9 < 2.4 && (a < -6 || a > 9) { return 3; }
        return 1;
    }
    return 0;
}

// A sunken platform on legs, huge and far away: the landmark you steer by.
fn tower(lx: f64, h: f64) -> bool {
    let w = abs(lx);
    if h > 22 && h < 44 && w < 120 { return true; }
    if h >= 44 && ((w > 88 && w < 108) || w < 10) { return true; }
    if h > 2 && h <= 22 && w < 4 + 22 * (h - 2) / 20 { return true; }
    return false;
}

// Per column and layer: where the seabed and coral are, in screen rows.
fn lay_out_scenery(camx: f64, depth: f64) {
    let base1 = seabed(WRECK_AT, PHASE[1]) + DEEPER[1];
    for l in 3 {
        for x in 160 {
            let i = l * 160 + x;
            let u = camx + (x - 70) / SCALE[l];
            var f = seabed(u, PHASE[l]) + DEEPER[l];
            var d = 0.0;
            if l > 0 {
                let at = if l == 1 { WRECK_AT } else { TOWER_AT };
                d = u - at;
            }
            if l == 0 { d = u - TOWER_AT; }
            d = d - SPAN * floor(d / SPAN + 0.5);
            local_x[i] = d;
            // Flatten the ground under the wreck so it sits level.
            if l == 1 { f = f + (base1 - f) * (1 - smoothstep(30.0, 55.0, abs(d))); }
            let fy = 50 + (f - depth) * SCALE[l];
            floor_y[i] = fy;
            top_y[i] = 999.0;
            if l > 0 {
                let size = if l == 2 { 8.0 } else { 11.0 };
                let cell = floor(u / size);
                let fx = u / size - cell;
                let kind = hash(cell * 1.7 + l * 31);
                if kind < 0.72 && !(l == 1 && abs(d) < 60) {
                    let tall = 4 + 12 * hash(cell * 2.3 + l);
                    var shape = sqrt(max(0.0, 1 - (2 * fx - 1) * (2 * fx - 1)));
                    var rise = tall;
                    if kind < 0.28 {
                        // Spires instead of domes.
                        shape = max(0.0, 1 - abs(2 * fx - 1) * 1.1);
                        rise = tall * 1.5;
                    }
                    top_y[i] = fy - rise * shape * SCALE[l];
                    // Reds, yellows and oranges first, a few pinks, purples and greens.
                    let pick = hash(cell * 3.1 + 7);
                    var r = 225.0;
                    var g = 50.0;
                    var b = 60.0;
                    if pick > 0.2 { r = 245; g = 205; b = 50; }
                    if pick > 0.4 { r = 240; g = 120; b = 40; }
                    if pick > 0.6 { r = 230; g = 90; b = 150; }
                    if pick > 0.75 { r = 150; g = 70; b = 185; }
                    if pick > 0.88 { r = 60; g = 175; b = 95; }
                    coral[i * 3] = r;
                    coral[i * 3 + 1] = g;
                    coral[i * 3 + 2] = b;
                }
            }
        }
    }
}

// Adds light to what is already drawn: used for the marine snow.
fn add_rgb(x: i64, y: i64, r: f64, g: f64, b: f64) {
    if x < 0 || x > 159 || y < 0 || y > 99 { return; }
    let i = 4 * (160 * y + x);
    pixels[i] = clamp(pixels[i] + r, 0.0, 255.0) as u8;
    pixels[i + 1] = clamp(pixels[i + 1] + g, 0.0, 255.0) as u8;
    pixels[i + 2] = clamp(pixels[i + 2] + b, 0.0, 255.0) as u8;
}

export "underwater-look" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let colour = toggle("colour");
    lamp_on = toggle("lamp");
    let drift = toggle("snow");
    let light = toggle("light");
    let clarity = number_control("clarity", 1.0);

    let camx = time * SPEED;
    let depth = 14 + 0.6 * (seabed(camx, 0.0) - 30);
    let bob = sin(time * 1.3) * 0.8;
    let sub_x = 62.0;
    let sub_y = 50 + bob;

    // The lamp sits on the nose. It sweeps slowly, or follows the pointer.
    lamp_x = sub_x + 12;
    lamp_y = sub_y + 0.5;
    var aim_x = cos(0.45 + 0.3 * sin(time * 0.5));
    var aim_y = sin(0.45 + 0.3 * sin(time * 0.5));
    if hover {
        let ax = px - lamp_x;
        let ay = py - lamp_y;
        let len = hypot(ax, ay);
        if len > 4 { aim_x = ax / len; aim_y = ay / len; }
    }
    lamp_dx = aim_x;
    lamp_dy = aim_y;

    lay_out_scenery(camx, depth);

    // Light and water colour for every row. Without colour loss it is one flat blue tint.
    for y in 100 {
        for l in 3 {
            let h = depth + (y - 50) / SCALE[l];
            for c in 3 {
                sun[(l * 100 + y) * 3 + c] = if colour { sun_at(h, c) * 2.0 } else { FLAT_TINT[c] * 1.3 };
            }
        }
        let hb = depth + (y - 50);
        for c in 3 {
            water[y * 3 + c] = if colour { WATER[c] * sun_at(hb, c) } else { [30.0, 100.0, 170.0][c] };
        }
        ray_row[y] = exp(-0.035 * max(hb, 0.0));
    }
    for l in 3 {
        for c in 3 {
            fog[l * 3 + c] = if colour { exp(-FOG_LOSS[c] * DIST[l] / clarity) } else { 1.0 };
        }
    }
    // Light shafts from the surface: slanted bands that scroll slowly as the sub moves.
    for s in 260 {
        let a = s + camx * 0.5;
        let band = 0.5 + 0.5 * sin(a * 0.09 + 1.6 * sin(s * 0.021 + camx * 0.011 + time * 0.25));
        ray_line[s] = band * band * (0.65 + 0.35 * sin(s * 0.23 + time * 0.5));
    }

    for y in 100 {
        let hb = depth + (y - 50);
        for x in 160 {
            // Find the nearest layer that is solid at this pixel.
            var lay = -1;
            var ar = 0.0;
            var ag = 0.0;
            var ab = 0.0;
            var hit_ground = false;
            for l in 3 {
                let i = l * 160 + x;
                let h = depth + (y - 50) / SCALE[l];
                if y >= floor_y[i] {
                    lay = l;
                    hit_ground = true;
                    let k = clamp(1.0 - 0.02 * (y - floor_y[i]), 0.55, 1.0) * (if y < floor_y[i] + 1.5 { 1.2 } else { 1.0 });
                    if l == 2 { ar = 200 * k; ag = 178 * k; ab = 130 * k; }
                    else if l == 1 { ar = 150 * k; ag = 128 * k; ab = 104 * k; }
                    else { ar = 100 * k; ag = 98 * k; ab = 112 * k; }
                } else if y >= top_y[i] {
                    lay = l;
                    hit_ground = true;
                    let k = if y < top_y[i] + 1.5 { 1.18 } else { 1.0 };
                    ar = coral[i * 3] * k;
                    ag = coral[i * 3 + 1] * k;
                    ab = coral[i * 3 + 2] * k;
                } else if l == 1 {
                    let part = wreck(local_x[i], (seabed(WRECK_AT, PHASE[1]) + DEEPER[1]) - h);
                    if part > 0 {
                        lay = 1;
                        hit_ground = false;
                        if part == 1 { ar = 128; ag = 80; ab = 54; }
                        else if part == 2 { ar = 108; ag = 98; ab = 90; }
                        else if part == 3 { ar = 18; ag = 22; ab = 28; }
                        else { ar = 85; ag = 70; ab = 60; }
                    }
                } else if l == 0 {
                    if tower(local_x[i], h) {
                        lay = 0;
                        hit_ground = false;
                        ar = 70; ag = 66; ab = 74;
                    }
                }
            }

            let rv = ray_line[(x + y * 0.4) as i64] * ray_row[y] * (if light { 1.0 } else { 0.0 });
            var r = 0.0;
            var g = 0.0;
            var b = 0.0;
            if lay < 0 {
                // Open water, or the surface seen from below.
                r = water[y * 3];
                g = water[y * 3 + 1];
                b = water[y * 3 + 2];
                if hb < 0 {
                    // The underside of the surface: a bright, rippling ceiling.
                    let wave = 0.5 + 0.5 * sin(y * 0.8 + sin(x * 0.12 + camx * 0.1 + time * 0.8) * 1.4 + time);
                    let v = if colour { 1.0 } else { 0.8 };
                    r = (120 + 70 * wave) * v;
                    g = (200 + 40 * wave) * v;
                    b = (215 + 30 * wave) * v;
                } else {
                    let cone = lamp_at(x, y) * (0.1 + 0.3 * clamp(hb / 80.0, 0.0, 1.0));
                    r = r + cone * 150 + rv * RAYS[0];
                    g = g + cone * 200 + rv * RAYS[1];
                    b = b + cone * 255 + rv * RAYS[2];
                }
            } else {
                let lit = lamp_at(x, y) * LAMP_REACH[lay];
                let cone = lamp_at(x, y) * (0.1 + 0.3 * clamp(hb / 80.0, 0.0, 1.0)) * 0.6;
                var shimmer = 0.0;
                if hit_ground && light {
                    // Caustics: bright lines of focused sunlight that crawl over shallow surfaces.
                    let cu = x + camx * SCALE[lay];
                    let cv = y + depth * SCALE[lay];
                    let ca = 1 - abs(sin(cu * 0.45 + 1.4 * sin(cv * 0.31 + time * 0.8) + time * 1.1));
                    let cb = 1 - abs(sin(cv * 0.5 + 1.3 * sin(cu * 0.27 - time * 0.7) - time * 0.9 + 1.0));
                    shimmer = smoothstep(0.4, 0.95, ca * cb);
                }
                let row = (lay * 100 + y) * 3;
                let t0 = fog[lay * 3];
                let t1 = fog[lay * 3 + 1];
                let t2 = fog[lay * 3 + 2];
                let boost = 1 + 2.4 * shimmer;
                r = (ar * (sun[row] * boost + lit * LAMP[0] * 2.4)) * t0 + water[y * 3] * (1 - t0) + (rv * RAYS[0] + cone * 150) * (1 - t0);
                g = (ag * (sun[row + 1] * boost + lit * LAMP[1] * 2.4)) * t1 + water[y * 3 + 1] * (1 - t1) + (rv * RAYS[1] + cone * 200) * (1 - t1);
                b = (ab * (sun[row + 2] * boost + lit * LAMP[2] * 2.4)) * t2 + water[y * 3 + 2] * (1 - t2) + (rv * RAYS[2] + cone * 255) * (1 - t2);
            }

            // The submarine, in front of everything.
            let dx = x - sub_x;
            let dy = y - sub_y;
            var sr = 0.0;
            var sg = 0.0;
            var sb = 0.0;
            var on_sub = false;
            if (dx / 12) * (dx / 12) + (dy / 5.5) * (dy / 5.5) < 1 || (abs(dx + 2) < 3.2 && dy > -9 && dy < -3) {
                on_sub = true;
                let shade = if dy > 1.5 { 0.7 } else if dy < -3 { 1.15 } else { 1.0 };
                sr = 245 * shade;
                sg = 170 * shade;
                sb = 30 * shade;
            } else if dx > -16 && dx < -11 && abs(dy) < 3.5 {
                on_sub = true;
                sr = 120; sg = 95; sb = 25;
            }
            if on_sub {
                let h = depth;
                let own = if lamp_on { 0.07 } else { 0.03 };
                r = sr * (sun[(2 * 100 + 50) * 3] + own);
                g = sg * (sun[(2 * 100 + 50) * 3 + 1] + own);
                b = sb * (sun[(2 * 100 + 50) * 3 + 2] + own);
                if (dx - 5) * (dx - 5) + (dy + 0.5) * (dy + 0.5) < 4 { r = 150; g = 230; b = 240; }
                if lamp_on && dx > 10.5 && dx < 13 && abs(dy - 0.5) < 1.3 { r = 255; g = 245; b = 215; }
            }
            put_rgb(pixels[..], x, y, r, g, b);
        }
    }

    // Marine snow: specks that drift past in three layers, nearer ones faster and larger.
    // They slide against the sub's motion, which is how you can tell you are moving.
    if drift {
        for layer in 3 {
            let count = [14, 36, 64][layer];
            let speed = [1.6, 0.95, 0.5][layer];
            let alpha = [0.9, 0.7, 0.45][layer];
            let t0 = if colour { exp(-FOG_LOSS[0] * [5.0, 16.0, 40.0][layer] / clarity) } else { 1.0 };
            let t1 = if colour { exp(-FOG_LOSS[1] * [5.0, 16.0, 40.0][layer] / clarity) } else { 1.0 };
            let t2 = if colour { exp(-FOG_LOSS[2] * [5.0, 16.0, 40.0][layer] / clarity) } else { 1.0 };
            for i in count {
                let hx = hash(i * 1.31 + layer * 17.7);
                let hy = hash(i * 2.17 + layer * 5.3 + 9);
                var sx = hx * 220 - camx * speed + sin(time * 0.6 + i) * 1.5;
                sx = sx - 220 * floor(sx / 220) - 30;
                var sy = hy * 130 + time * 1.4 * speed - depth * speed * 0.6;
                sy = sy - 130 * floor(sy / 130) - 15;
                let ix = sx as i64;
                let iy = sy as i64;
                if ix >= 0 && ix < 160 && iy >= 0 && iy < 100 {
                    let h = depth + (sy - 50);
                    let row = (200 + iy) * 3;
                    let lit = lamp_at(sx, sy) * [1.0, 0.8, 0.5][layer];
                    let big = if layer == 0 { 1 } else { 0 };
                    let a = alpha * 235;
                    let cr = a * (sun[row] + lit * LAMP[0] * 1.6) * t0;
                    let cg = a * (sun[row + 1] + lit * LAMP[1] * 1.6) * t1;
                    let cb = a * (sun[row + 2] + lit * LAMP[2] * 1.6) * t2;
                    add_rgb(ix, iy, cr, cg, cb);
                    if big == 1 {
                        add_rgb(ix + 1, iy, cr * 0.7, cg * 0.7, cb * 0.7);
                        add_rgb(ix, iy + 1, cr * 0.7, cg * 0.7, cb * 0.7);
                        add_rgb(ix + 1, iy + 1, cr * 0.5, cg * 0.5, cb * 0.5);
                    }
                }
            }
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
