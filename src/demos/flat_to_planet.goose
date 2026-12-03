namespace flat_to_planet_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0; 64000];

// The world is one flat 256 x 256 colour map that wraps at every edge. Nothing about it is round.
// Gameplay would run on this grid. The planet is only a way of drawing it.
var colours: u8[196608] = [0; 196608];
var heights: u8[65536] = [0; 65536];
var stars: u8[16000] = [0; 16000];
var ready = false;

let SIZE = 256;
let SEA = 0.45;
// Map cells per unit of planet radius. Zoomed out the planet is 80 cells in radius, so its visible half
// is narrower than the 256-cell map and the map never needs to close up. Close up we use a much bigger
// planet (300 cells), which is why the ground looks flat there. One continuous change of scale joins them.
let FAR_K = 80.0;
let NEAR_K = 300.0;
let NEAR_FOCAL = 52.0;   // wide lens close up, to see more map; narrower when zoomed out
let FAR_FOCAL = 90.0;
let NEAR_PITCH = 1.0;  // how far down the close-up camera looks, in radians
let NEAR_DIST = 0.035;  // close-up distance from the focus, in planet radii
let FAR_DIST = 1.5;    // zoomed-out distance: the whole near half of the planet fits in frame
// The sun, as a direction fixed on screen: from the upper left, a little towards the camera.
let SUN_X = -0.52;
let SUN_Y = 0.34;
let SUN_Z = 0.79;

// Where on the map we are looking. The camera stays put and the map slides under it.
var focus_x = 70.0;
var focus_y = 120.0;
var manual = false;
var last_zoom = -1.0;
var K = 80.0;

fn mix(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }
fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}

// ---- building the map ----
fn lattice(ix: i64, iy: i64, n: i64, octave: i64) -> f64 {
    let x = ((ix % n) + n) % n;
    let y = ((iy % n) + n) % n;
    let s = sin(x * 127.1 + y * 311.7 + octave * 74.7 + 13.37) * 43758.5453;
    return s - floor(s);
}

// Value noise on an n x n lattice that wraps, so the map tiles.
fn noise(x: f64, y: f64, n: i64, octave: i64) -> f64 {
    let fx = floor(x);
    let fy = floor(y);
    let tx = x - fx;
    let ty = y - fy;
    let ux = tx * tx * (3 - 2 * tx);
    let uy = ty * ty * (3 - 2 * ty);
    let ix = fx as i64;
    let iy = fy as i64;
    let a = mix(lattice(ix, iy, n, octave), lattice(ix + 1, iy, n, octave), ux);
    let b = mix(lattice(ix, iy + 1, n, octave), lattice(ix + 1, iy + 1, n, octave), ux);
    return mix(a, b, uy);
}

fn terrain(x: i64, y: i64) -> f64 {
    var sum = 0.0;
    var amp = 0.5;
    var total = 0.0;
    var n = 4;
    for o in 5 {
        let s = n / 256.0;
        sum = sum + amp * noise(x * s, y * s, n, o);
        total = total + amp;
        amp = amp * 0.52;
        n = n * 2;
    }
    return clamp((sum / total - 0.5) * 2.2 + 0.5, 0.0, 1.0);
}

fn cell(x: i64, y: i64) -> i64 { (((y % SIZE) + SIZE) % SIZE) * SIZE + ((x % SIZE) + SIZE) % SIZE }

// Sea, sand, grass, forest, rock and snow by height.
fn band(h: f64, grain: f64) -> f64[3] {
    var r = 0.0;
    var g = 0.0;
    var b = 0.0;
    if h < SEA {
        let deep = clamp((SEA - h) / 0.22, 0.0, 1.0);
        r = mix(70.0, 14.0, deep);
        g = mix(176.0, 70.0, deep);
        b = mix(208.0, 150.0, deep);
    } else if h < SEA + 0.03 {
        r = 226.0; g = 208.0; b = 150.0;
    } else if h < 0.72 {
        let t = (h - SEA - 0.03) / 0.19;
        r = mix(112.0, 78.0, t) + grain * 14;
        g = mix(176.0, 142.0, t) + grain * 16;
        b = mix(70.0, 56.0, t);
    } else if h < 0.82 {
        let t = (h - 0.72) / 0.1;
        r = mix(52.0, 92.0, t) + grain * 10;
        g = mix(112.0, 98.0, t) + grain * 10;
        b = mix(54.0, 70.0, t);
    } else if h < 0.94 {
        r = 128.0 + grain * 22; g = 118.0 + grain * 20; b = 108.0 + grain * 18;
    } else {
        r = 244.0; g = 246.0; b = 252.0;
    }
    return [r, g, b];
}

// A small village: a bright block with a red roof, easy to follow by eye.
fn put_village(cx: i64, cy: i64) {
    for dy in 4 {
        for dx in 4 {
            let i = cell(cx + dx - 2, cy + dy - 2) * 3;
            let edge = dx == 0 || dx == 3 || dy == 0 || dy == 3;
            colours[i] = if edge { 250 } else { 232 };
            colours[i + 1] = if edge { 238 } else { 62 };
            colours[i + 2] = if edge { 196 } else { 52 };
        }
    }
}

fn build_map() {
    for y in SIZE {
        for x in SIZE { heights[cell(x, y)] = (terrain(x, y) * 255) as u8; }
    }
    for y in SIZE {
        for x in SIZE {
            let h = heights[cell(x, y)] as f64 / 255.0;
            // Relief is baked in: light from the upper left, so slopes facing it are brighter.
            let slope = heights[cell(x - 1, y - 1)] as f64 / 255.0 - heights[cell(x + 1, y + 1)] as f64 / 255.0;
            var shade = 1.0;
            if h >= SEA { shade = clamp(1 + slope * 9, 0.6, 1.4); }
            let c = band(h, lattice(x, y, SIZE, 9));
            let i = cell(x, y) * 3;
            colours[i] = clamp(c[0] * shade, 0.0, 255.0) as u8;
            colours[i + 1] = clamp(c[1] * shade, 0.0, 255.0) as u8;
            colours[i + 2] = clamp(c[2] * shade, 0.0, 255.0) as u8;
        }
    }
    // Villages on grass, kept apart, plus a road tying the first few together.
    var vx: i64[12] = [0; 12];
    var vy: i64[12] = [0; 12];
    var placed = 0;
    for i in 400 {
        let x = (lattice(i, 1, SIZE, 41) * SIZE) as i64;
        let y = (lattice(i, 2, SIZE, 42) * SIZE) as i64;
        let h = heights[cell(x, y)] as f64 / 255.0;
        var clear = true;
        for j in placed {
            let dx = abs(x - vx[j]);
            let dy = abs(y - vy[j]);
            let wx = min(dx, SIZE - dx);
            let wy = min(dy, SIZE - dy);
            if wx * wx + wy * wy < 38 * 38 { clear = false; }
        }
        if placed < 12 && clear && h > SEA + 0.06 && h < 0.68 {
            vx[placed] = x;
            vy[placed] = y;
            placed = placed + 1;
        }
    }
    for i in placed { put_village(vx[i], vy[i]); }
    // Start beside the village with the most grassland around it.
    var best = 0;
    var best_score = -1;
    for i in placed {
        var score = 0;
        for dy in 21 {
            for dx in 21 {
                let h = heights[cell(vx[i] + dx * 2 - 20, vy[i] + dy * 2 - 20)] as f64 / 255.0;
                if h > SEA + 0.04 && h < 0.7 { score = score + 1; }
            }
        }
        if score > best_score { best_score = score; best = i; }
    }
    focus_x = vx[best] - 10.0;
    focus_y = vy[best] + 8.0;
    for i in 16000 {
        let s = sin(i * 12.9898 + 4.1) * 43758.5453;
        let f = s - floor(s);
        stars[i] = if f > 0.985 { (120 + (f - 0.985) * 9000) as u8 } else { 0 };
    }
}

// Bilinear colour lookup at a map position that wraps.
fn sample(u: f64, v: f64) -> f64[3] {
    let fx = floor(u);
    let fy = floor(v);
    // Mostly nearest-cell, with a one-pixel soft edge, so the map keeps a crisp tile look.
    let tx = smoothstep(0.35, 0.65, u - fx);
    let ty = smoothstep(0.35, 0.65, v - fy);
    let ix = fx as i64;
    let iy = fy as i64;
    let a = cell(ix, iy) * 3;
    let b = cell(ix + 1, iy) * 3;
    let c = cell(ix, iy + 1) * 3;
    let d = cell(ix + 1, iy + 1) * 3;
    var out = [0.0; 3];
    for k in 3 {
        let top = mix(colours[a + k] as f64, colours[b + k] as f64, tx);
        let bottom = mix(colours[c + k] as f64, colours[d + k] as f64, tx);
        out[k] = mix(top, bottom, ty);
    }
    return out;
}

// The zoom, 0 close to the ground and 1 far out. It cycles by itself, pausing at each end,
// until someone touches the slider.
fn auto_zoom(time: f64) -> f64 {
    let t = time % 16.0;
    if t < 3.0 { return 0.0; }
    if t < 8.0 { return smoothstep(0.0, 1.0, (t - 3.0) / 5.0); }
    if t < 11.0 { return 1.0; }
    return 1 - smoothstep(0.0, 1.0, (t - 11.0) / 5.0);
}

export "flat-to-planet" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !ready {
        build_map();
        ready = true;
    }
    let bend = toggle("bend");
    let show_edge = toggle("edge");
    let slider = number_control("zoom", 0);
    if slider != last_zoom && last_zoom >= 0 { manual = true; }
    last_zoom = slider;
    let zoom = if manual { slider } else { auto_zoom(time) };

    // Moving the focus is the whole interaction: the map slides, and on the planet that reads as spinning.
    var vx = 3.0 + 2.0 * sin(time * 0.21);
    var vy = 1.2 * cos(time * 0.13);
    if hover {
        vx = (px - 80) / 80 * 16;
        vy = (py - 50) / 50 * 16;
    }
    focus_x = (focus_x + vx * dt + SIZE) % SIZE;
    focus_y = (focus_y + vy * dt + SIZE) % SIZE;

    // The camera looks at the focus point. Zooming out backs it away and tips it from a slant to straight down.
    // The focus point is (0, 0, 1) on a planet of radius 1: x is east, y is north, z is straight up.
    let pitch = mix(NEAR_PITCH, PI / 2, smoothstep(0.1, 0.9, zoom));
    let focal = mix(NEAR_FOCAL, FAR_FOCAL, smoothstep(0.0, 1.0, zoom));
    K = NEAR_K * pow(FAR_K / NEAR_K, smoothstep(0.0, 1.0, zoom));
    let dist = NEAR_DIST * pow(FAR_DIST / NEAR_DIST, zoom);
    let fy = cos(pitch);
    let fz = -sin(pitch);
    let uy = sin(pitch);
    let uz = cos(pitch);
    let cam_y = -fy * dist;
    let cam_z = 1 - fz * dist;
    let cc = cam_y * cam_y + cam_z * cam_z;
    let cam_len = sqrt(cc);
    let altitude = cam_len - 1;
    // Where the horizon sits, as the height of the view direction along the camera's up.
    let horizon = -sqrt(max(1 - 1 / cc, 0.0));
    let haze_amount = 1 - smoothstep(0.25, 1.0, altitude);
    let sun_len = sqrt(SUN_X * SUN_X + SUN_Y * SUN_Y + SUN_Z * SUN_Z);
    let sx = SUN_X / sun_len;
    let sy = SUN_Y / sun_len;
    let sz = SUN_Z / sun_len;

    for y in 100 {
        for x in 160 {
            let rx = (x + 0.5 - 80) / focal;
            let ry = (50 - (y + 0.5)) / focal;
            // The ray through this pixel: forward plus a bit right plus a bit up.
            var dx = rx;
            var dy = fy + uy * ry;
            var dz = fz + uz * ry;
            let inv = 1 / sqrt(dx * dx + dy * dy + dz * dz);
            dx = dx * inv;
            dy = dy * inv;
            dz = dz * inv;

            var r = 0.0;
            var g = 0.0;
            var b = 0.0;
            var hit = false;
            var u = 0.0;
            var v = 0.0;
            var nx = 0.0;
            var ny = 0.0;
            var nz = 1.0;
            var along = 0.0;
            if bend {
                // Ray against the planet: the nearest point where |camera + t * dir| = 1.
                let bb = cam_y * dy + cam_z * dz;
                let disc = bb * bb - (cc - 1);
                if disc > 0 && bb < 0 {
                    let t = -bb - sqrt(disc);
                    nx = dx * t;
                    ny = cam_y + dy * t;
                    nz = cam_z + dz * t;
                    // How far round the planet this point is from the focus, and which way.
                    // That arc length, in map cells, is how far to step away from the focus on the flat map.
                    let s = sqrt(nx * nx + ny * ny);
                    let arc = atan2(s, nz) * K;
                    let scale = if s > 0.000001 { arc / s } else { K };
                    u = focus_x + nx * scale;
                    v = focus_y - ny * scale;
                    hit = true;
                    along = t;
                }
            } else {
                // The same map as a flat plane touching the planet at the focus: it never curves away.
                if dz < -0.0001 {
                    let t = (1 - cam_z) / dz;
                    u = focus_x + dx * t * K;
                    v = focus_y - (cam_y + dy * t) * K;
                    hit = true;
                    along = t;
                }
            }

            // Light the sun hits this spot with. Flat: the normal is straight up everywhere.
            if hit {
                let tex = sample(u, v);
                var edge_tint = 0.0;
                if show_edge {
                    // The map's own edge, where the numbers wrap round: a thin line, wider far away so it still shows.
                    let w = 0.4 + 0.3 * along * K / 40.0;
                    let wu = u - SIZE * floor(u / SIZE);
                    let wv = v - SIZE * floor(v / SIZE);
                    if wu < w || wu > SIZE - w || wv < w || wv > SIZE - w { edge_tint = 1.0; }
                }
                let ndl = nx * sx + ny * sy + nz * sz;
                let day = smoothstep(-0.22, 0.32, ndl);
                let lit = 0.1 + 0.95 * day * (0.6 + 0.4 * clamp(ndl, 0.0, 1.0));
                // The terminator picks up a little warm light.
                let dusk = day * (1 - day) * 4;
                r = tex[0] * lit + 40 * dusk * day + 2;
                g = tex[1] * lit + 14 * dusk * day + 4;
                b = tex[2] * lit + 6 * dusk * day + 12;
                // Sun glint on open water.
                let hi = heights[cell(floor(u + 0.5) as i64, floor(v + 0.5) as i64)] as f64 / 255.0;
                if hi < SEA {
                    let hx = sx - dx;
                    let hy = sy - dy;
                    let hz = sz - dz;
                    let hl = sqrt(hx * hx + hy * hy + hz * hz);
                    var spec = clamp((nx * hx + ny * hy + nz * hz) / hl, 0.0, 1.0);
                    spec = spec * spec;
                    spec = spec * spec;
                    spec = spec * spec;
                    spec = spec * spec;
                    spec = spec * spec;
                    r = r + 80 * spec * day;
                    g = g + 76 * spec * day;
                    b = b + 64 * spec * day;
                }
                // Atmosphere seen through at a grazing angle: a blue rim on the limb, a haze toward the horizon.
                let facing = clamp(-(nx * dx + ny * dy + nz * dz), 0.0, 1.0);
                let rim0 = 1 - facing;
                let rim = rim0 * rim0 * rim0;
                let glow = rim * (0.2 + 0.8 * day);
                r = mix(r, 96.0, glow * 0.6);
                g = mix(g, 160.0, glow * 0.6);
                b = mix(b, 255.0, glow * 0.6);
                if edge_tint > 0 { r = 255.0; g = 120.0; b = 30.0; }
            } else {
                // No ground here: space with fixed stars, and the planet's air around it.
                let star = stars[y * 160 + x] as f64;
                r = 4 + star;
                g = 6 + star;
                b = 14 + star * 1.1;
                var air = 0.0;
                var lit = 1.0;
                if bend {
                    // Closest the ray comes to the planet's centre. Rays that pass just outside it glow.
                    let bb = cam_y * dy + cam_z * dz;
                    var near = cc;
                    if bb < 0 { near = cc - bb * bb; }
                    let gap = (sqrt(max(near, 1.0)) - 1) / 0.045;
                    air = 1 / (1 + gap * gap);
                    air = air * air;
                    // Only the sunlit side of the rim glows.
                    var qx = 0.0;
                    var qy = cam_y;
                    var qz = cam_z;
                    if bb < 0 { qx = -dx * bb; qy = cam_y - dy * bb; qz = cam_z - dz * bb; }
                    let ql = sqrt(qx * qx + qy * qy + qz * qz);
                    lit = clamp(0.2 + 1.3 * (qx * sx + qy * sy + qz * sz) / ql, 0.0, 1.0);
                    air = air * lit;
                } else {
                    let h = clamp(dz / 0.4, 0.0, 1.0);
                    air = (1 - h) * (1 - h);
                }
                // Close to the ground the sky is a blue gradient: bright at the horizon, deep blue overhead.
                var sky = 0.0;
                if haze_amount > 0 {
                    let elevation = if bend { (dy * cam_y + dz * cam_z) / cam_len } else { dz };
                    let from = if bend { horizon } else { 0.0 };
                    let k = 1 - clamp((elevation - from) / 0.7, 0.0, 1.0);
                    sky = k * k * haze_amount;
                }
                let a = max(air, sky);
                r = mix(r, mix(30.0, 120.0, a), a) * 1.0 + 0;
                g = mix(g, mix(70.0, 180.0, a), a);
                b = mix(b, mix(160.0, 255.0, a), a);
            }
            put_rgb(pixels[..], x, y, r, g, b);
        }
    }

    // The flat map in the corner, with the focus and how much of it is in view.
    let ring = K * acos(1 / cam_len);
    for iy in 36 {
        for ix in 36 {
            let mx = (ix + 0.5) * SIZE / 36;
            let my = (iy + 0.5) * SIZE / 36;
            let c = cell(floor(mx) as i64, floor(my) as i64) * 3;
            var r = colours[c] as f64 * 0.8;
            var g = colours[c + 1] as f64 * 0.8;
            var b = colours[c + 2] as f64 * 0.8;
            // Distance to the focus, taking the short way round the wrap.
            let ddx = ((mx - focus_x + 1.5 * SIZE) % SIZE) - SIZE / 2;
            let ddy = ((my - focus_y + 1.5 * SIZE) % SIZE) - SIZE / 2;
            let d = sqrt(ddx * ddx + ddy * ddy);
            if abs(d - ring) < 4 { r = 255.0; g = 255.0; b = 255.0; }
            if d < 7 { r = 255.0; g = 60.0; b = 70.0; }
            let border = ix == 0 || iy == 0 || ix == 35 || iy == 35;
            if border { r = 20.0; g = 20.0; b = 30.0; }
            put_rgb(pixels[..], 3 + ix, 61 + iy, r, g, b);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
