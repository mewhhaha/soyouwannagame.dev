namespace snow_depth_lesson;
import stage;
import std;
import math;

let LOOP = 60.0;        // the settlement starts over every minute
let STEP = 1.0 / 30.0;  // the snow rules run 30 times a second, whatever the frame rate
let GX = 80.0;          // the generator
let GY = 50.0;
let WALKERS = 17;       // 13 on fixed routes, then 4 strays that keep picking new ones
let FIXED = 13;
let NODES = 11;

// The map: one number per ground cell. 0 is bare ground, 1 is a full layer of snow.
var snow: f32[16000] = [0.0; 16000];
var heat: f32[16000] = [0.0; 16000];   // how much depth the generator melts from each cell per step
var hb: f32[16000] = [0.0; 16000];     // snow depth plus a little wind drift, only for shading
// Things that never change, painted once.
var grit: u8[16000] = [0; 16000];      // ground speckle
var spark: u8[16000] = [0; 16000];     // which snow cells can glint
var drift: u8[16000] = [0; 16000];     // faint wind ripples in the surface
var kind: u8[16000] = [0; 16000];      // 0 snow, 1 + n roof of building n, 11 + n front wall of building n
var shadow: u8[16000] = [0; 16000];    // 255 where a building blocks the sky light
var roof_noise: u8[16000] = [0; 16000];
var warm_gen: u8[16000] = [0; 16000];  // orange light from the generator
var warm_win: u8[16000] = [0; 16000];  // orange light from the windows
var pixels: u8[64000] = [0; 64000];

var roof_snow: f64[5] = [0.0; 5];
var heat_radius = -1.0;
var seed = 1;
var tick = 0;
var ready = false;
var built = false;
var aim_x = 0.0;
var aim_y = 0.0;
var aiming = false;

// Walkers: each goes back and forth between two nodes.
var wa: f64[17] = [0.0; 17];
var wb: f64[17] = [0.0; 17];
var wt: f64[17] = [0.0; 17];     // how far along the route, 0 to 1
var wdir: f64[17] = [1.0; 17];
var wwait: f64[17] = [0.0; 17];
var wspeed: f64[17] = [14.0; 17];
var wside: f64[17] = [0.0; 17];  // sideways offset so walkers do not stack exactly
var wlegs: f64[17] = [0.0; 17];  // how many legs a stray has walked on this route
var wx: f64[17] = [0.0; 17];
var wy: f64[17] = [0.0; 17];
var wmoving: f64[17] = [0.0; 17];

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

fn hash2(x: f64, y: f64) -> f64 {
    let s = sin(x * 127.1 + y * 311.7) * 43758.5453;
    return s - floor(s);
}

// Where a route can start or end: building doors, the generator's two doors, the resource piles.
fn node_x(n: i64) -> f64 {
    let xs = [33.0, 124.0, 32.0, 127.0, 75.0, 71.0, 89.0, 16.0, 144.0, 60.0, 102.0];
    return xs[n];
}
fn node_y(n: i64) -> f64 {
    let ys = [38.0, 36.0, 78.0, 78.0, 28.0, 62.0, 62.0, 47.0, 45.0, 88.0, 88.0];
    return ys[n];
}
fn route_a(r: i64) -> i64 {
    let a = [7, 0, 8, 1, 7, 9, 9, 10, 10, 4, 4, 0, 1];
    return a[r];
}
fn route_b(r: i64) -> i64 {
    let b = [0, 5, 1, 6, 5, 2, 5, 3, 6, 0, 1, 5, 6];
    return b[r];
}

// A route is fine if its straight line stays clear of the generator.
fn clear_of_generator(a: i64, b: i64) -> bool {
    let ax = node_x(a);
    let ay = node_y(a);
    let dx = node_x(b) - ax;
    let dy = node_y(b) - ay;
    let len2 = dx * dx + dy * dy;
    if len2 < 900 { return false; }
    let u = clamp(((GX - ax) * dx + (GY - ay) * dy) / len2, 0.0, 1.0);
    return hypot(ax + dx * u - GX, ay + dy * u - GY) > 10;
}

// A stray starts at node `from` and picks a random other node to walk to.
fn new_stray_route(i: i64, from: i64) {
    wa[i] = from;
    wb[i] = (from + 1) % NODES;
    for tries in 24 {
        let b = floor(rnd() * NODES) as i64;
        if b != from && clear_of_generator(from, b) {
            wb[i] = b;
            break;
        }
    }
    wt[i] = 0;
    wdir[i] = 1;
    wlegs[i] = 0;
}

// Heat: the generator melts snow within `radius`, and less and less beyond it.
fn build_heat(radius: f64) {
    let reach = 0.6 * radius + 3.0;
    for y in 100 {
        for x in 160 {
            let d = hypot(x - GX, y - GY);
            let t = clamp(1 - (d - radius) / reach, 0.0, 1.0);
            heat[y * 160 + x] = (0.05 * t * t) as f32;
        }
    }
    heat_radius = radius;
}

// Light that falls off with the square of distance, as a byte.
fn light_at(x: f64, y: f64, cx: f64, cy: f64, radius: f64) -> f64 {
    let d2 = ((x - cx) * (x - cx) + (y - cy) * (y - cy)) / (radius * radius);
    let t = max(0.0, 1 - d2);
    return t * t;
}

fn building_x(b: i64) -> f64 { let v = [22.0, 112.0, 22.0, 116.0, 66.0]; return v[b]; }
fn building_y(b: i64) -> f64 { let v = [22.0, 20.0, 62.0, 62.0, 14.0]; return v[b]; }
fn building_w(b: i64) -> f64 { let v = [22.0, 24.0, 20.0, 22.0, 18.0]; return v[b]; }
fn building_h(b: i64) -> f64 { let v = [11.0, 11.0, 10.0, 10.0, 9.0]; return v[b]; }

// Everything that is the same every run: ground speckle, wind ripples, buildings, lamplight.
fn paint_static() {
    for y in 100 {
        for x in 160 {
            let i = y * 160 + x;
            grit[i] = (hash2(x, y) * 255) as u8;
            spark[i] = (hash2(x * 1.7 + 9, y * 2.3 + 4) * 255) as u8;
            let ripple = 0.5 + 0.25 * sin(x * 0.11 + 2 * sin(y * 0.07)) + 0.25 * sin(y * 0.19 + x * 0.05 + 1.0);
            drift[i] = (clamp(ripple, 0.0, 1.0) * 255) as u8;
            let blob = 0.5 + 0.5 * sin(x * 0.7 + 3 * sin(y * 0.5));
            roof_noise[i] = (clamp(0.6 * hash2(x + 3, y + 7) + 0.4 * blob, 0.0, 1.0) * 255) as u8;
            kind[i] = 0;
            shadow[i] = 0;
            let g = light_at(x, y, GX, GY, 50);
            warm_gen[i] = (g * 255) as u8;
        }
    }
    // Light shadow first (a block to the lower right of each roof), then the buildings over it.
    for b in 5 {
        let bx = building_x(b) as i64;
        let by = building_y(b) as i64;
        let bw = building_w(b) as i64;
        let bh = building_h(b) as i64;
        for y in by + 2..by + bh + 8 {
            for x in bx + 3..bx + bw + 5 {
                shadow[y * 160 + x] = 255;
            }
        }
    }
    for b in 5 {
        let bx = building_x(b) as i64;
        let by = building_y(b) as i64;
        let bw = building_w(b) as i64;
        let bh = building_h(b) as i64;
        for y in by..by + bh + 4 {
            for x in bx..bx + bw {
                kind[y * 160 + x] = (if y < by + bh { 1 + b } else { 11 + b }) as u8;
                shadow[y * 160 + x] = 0;
            }
        }
    }
    for y in 100 {
        for x in 160 {
            var w = 0.0;
            for b in 5 {
                let bx = building_x(b);
                let by = building_y(b);
                let bw = building_w(b);
                let bh = building_h(b);
                w = max(w, light_at(x, y, bx + bw * 0.5, by + bh + 3, 17));
            }
            warm_win[y * 160 + x] = (w * 255) as u8;
        }
    }
}

fn build_world() {
    seed = 11;
    tick = 0;
    built = true;
    for y in 100 {
        for x in 160 {
            snow[y * 160 + x] = (0.93 + 0.07 * hash2(x * 0.5, y * 0.5)) as f32;
        }
    }
    for b in 5 { roof_snow[b] = 0.3 + 0.05 * b; }
    for i in WALKERS {
        if i < FIXED {
            wa[i] = route_a(i);
            wb[i] = route_b(i);
            wt[i] = 0;
            wdir[i] = if i % 2 == 0 { 1.0 } else { -1.0 };
            wt[i] = if wdir[i] > 0 { 0.0 } else { 1.0 };
            wwait[i] = 0.35 * i;
            wspeed[i] = 12 + 5 * rnd();
        } else {
            new_stray_route(i, (i * 3) % NODES);
            wwait[i] = 4 + 5 * (i - FIXED);
            wspeed[i] = 15 + 4 * rnd();
        }
        wside[i] = rnd() - 0.5;
        wx[i] = node_x(wa[i] as i64);
        wy[i] = node_y(wa[i] as i64);
        wmoving[i] = 0;
    }
}

// Press a walker's feet into the map: a soft round dent, and a small ridge pushed up at the sides.
// Each stamp only digs part of the way, so a path walked often ends up deeper than one walked once.
fn stamp(cx: f64, cy: f64, r: f64, press: f64) {
    let x0 = max(floor(cx - r * 1.8) as i64, 0);
    let x1 = min(ceil(cx + r * 1.8) as i64, 159);
    let y0 = max(floor(cy - r * 1.8) as i64, 0);
    let y1 = min(ceil(cy + r * 1.8) as i64, 99);
    for y in y0..y1 + 1 {
        for x in x0..x1 + 1 {
            let q = ((x - cx) * (x - cx) + (y - cy) * (y - cy)) / (r * r);
            let i = y * 160 + x;
            let d = snow[i];
            if q < 1 {
                let bottom = 0.06 + 0.4 * q;
                if d > bottom { snow[i] = (d - (d - bottom) * press * (1 - q)) as f32; }
            } else if q < 3.2 && d > 0.6 {
                let u = (q - 1) / 2.2;
                snow[i] = min(1.14, d + 0.003 * 4 * u * (1 - u)) as f32;
            }
        }
    }
}

fn walk(i: i64) {
    wmoving[i] = 0;
    if wwait[i] > 0 {
        wwait[i] = wwait[i] - STEP;
        return;
    }
    let ax = node_x(wa[i] as i64);
    let ay = node_y(wa[i] as i64);
    let dx = node_x(wb[i] as i64) - ax;
    let dy = node_y(wb[i] as i64) - ay;
    let len = max(hypot(dx, dy), 1.0);
    wt[i] = wt[i] + wdir[i] * wspeed[i] * STEP / len;
    if wt[i] >= 1 || wt[i] <= 0 {
        wt[i] = clamp(wt[i], 0.0, 1.0);
        wdir[i] = -wdir[i];
        wwait[i] = 0.5 + 1.2 * rnd();
        wlegs[i] = wlegs[i] + 1;
        // A stray walks its route there and back twice, then heads somewhere new.
        if i >= FIXED && wlegs[i] >= 4 {
            var best = 0;
            var near = 1000000.0;
            for n in NODES {
                let dd = hypot(node_x(n) - wx[i], node_y(n) - wy[i]);
                if dd < near { near = dd; best = n; }
            }
            new_stray_route(i, best);
        }
        return;
    }
    let nx = -dy / len;
    let ny = dx / len;
    wx[i] = ax + dx * wt[i] + nx * wside[i];
    wy[i] = ay + dy * wt[i] + ny * wside[i];
    wmoving[i] = 1;
    stamp(wx[i], wy[i], 2.5, 0.13);
}

// One step of the whole world.
fn world_step(fall: f64) {
    for i in WALKERS { walk(i); }
    if aiming { stamp(aim_x, aim_y, 3.0, 0.3); }
    // Snowfall adds a little everywhere, heat takes some away, and a ridge that is too high settles.
    for i in 16000 {
        var v = snow[i] as f64;
        if v < 1 { v = min(1.0, v + fall); } else if v > 1 { v = v - 0.0006; }
        v = v - heat[i];
        if v < 0 { v = 0.0; }
        snow[i] = v as f32;
    }
    // Roofs collect snow too, and the generator's heat thins it on roofs it can reach.
    for b in 5 {
        let cx = (building_x(b) + building_w(b) * 0.5) as i64;
        let cy = (building_y(b) + building_h(b) * 0.5) as i64;
        let melt = heat[cy * 160 + cx] * 30.0;
        roof_snow[b] = clamp(roof_snow[b] + fall * 1.2 - melt, 0.0, 1.3);
    }
    tick += 1;
}

fn roof_pixel(x: i64, y: i64, b: i64, amt: f64, flat: bool, amb: f64) {
    let i = y * 160 + x;
    let bx = building_x(b);
    let by = building_y(b);
    let bw = building_w(b);
    let bh = building_h(b);
    let ridge = by + bh * 0.45;
    let upper = y < ridge;
    let edge = x < bx + 1 || x >= bx + bw - 1 || y < by + 1 || y >= by + bh - 1;
    // Snow thins toward the eaves and where the roof is warmed.
    var cover = amt * 1.25 - roof_noise[i] / 255.0 * 0.85;
    if edge { cover = cover - 0.5; }
    if y > ridge - 2 && y < ridge + 1 { cover = cover + 0.15; }
    var r = if upper { 112.0 } else { 62.0 };
    var g = if upper { 78.0 } else { 44.0 };
    var bl = if upper { 70.0 } else { 52.0 };
    if edge { r = r * 0.7; g = g * 0.7; bl = bl * 0.75; }
    if cover > 0.2 {
        if flat {
            r = 200.0;
            g = 210.0;
            bl = 232.0;
        } else if upper {
            r = 222.0;
            g = 234.0;
            bl = 255.0;
        } else {
            r = 142.0;
            g = 162.0;
            bl = 206.0;
        }
        if cover < 0.35 { r = r * 0.85; g = g * 0.85; bl = bl * 0.9; }
    }
    let w = warm_gen[i] / 255.0 * (0.8 + 0.2 * sin(tick * 0.4));
    let lit = amb * 0.9;
    put_rgb(pixels[..], x, y, r * lit + 120 * w, g * lit + 52 * w, bl * lit + 8 * w);
}

fn wall_pixel(x: i64, y: i64, b: i64) {
    let bx = building_x(b);
    let bw = building_w(b);
    let by = building_y(b) + building_h(b);
    let rel = x - bx;
    var r = 52.0;
    var g = 40.0;
    var bl = 50.0;
    // Two lit windows and a door in the middle.
    let door = abs(x - (bx + bw * 0.5)) < 1.6 && y > by;
    let window = (abs(rel - 4) < 1.6 || abs(rel - (bw - 5)) < 1.6) && y > by && y < by + 3;
    if window {
        r = 255.0;
        g = 190.0;
        bl = 92.0;
    } else if door {
        r = 26.0;
        g = 20.0;
        bl = 28.0;
    } else if y == by + 3 {
        r = 34.0;
        g = 27.0;
        bl = 36.0;
    }
    put_rgb(pixels[..], x, y, r, g, bl);
}

fn paint(time: f64, sloped: bool) {
    // Height for shading: the depth, plus faint ripples in the surface where there is snow.
    for i in 16000 {
        let d = snow[i];
        hb[i] = (d + (drift[i] / 255.0 - 0.5) * 0.16 * min(d * 4, 1.0)) as f32;
    }
    let flick = 0.88 + 0.12 * sin(time * 9.0) * sin(time * 5.3 + 1.0) + 0.04 * sin(time * 23.0);
    let lx = -0.5;
    let ly = -0.55;
    let lz = 0.67;
    for y in 100 {
        let up = max(y - 1, 0) * 160;
        let down = min(y + 1, 99) * 160;
        // Darker toward the crater rim.
        let vy = (y - 50) / 56.0;
        for x in 160 {
            let i = y * 160 + x;
            let vx = (x - 80) / 84.0;
            let rim = clamp((vx * vx + vy * vy - 0.5) / 0.7, 0.0, 1.0);
            let amb = 1 - 0.6 * rim;
            let k = kind[i];
            if k >= 1 && k <= 5 {
                roof_pixel(x, y, k - 1, roof_snow[k - 1], !sloped, amb);
                continue;
            }
            if k >= 11 {
                wall_pixel(x, y, k - 11);
                continue;
            }
            let d = snow[i];
            let wg = warm_gen[i] / 255.0 * flick;
            let ww = warm_win[i] / 255.0;
            let warm = wg * 0.9 + ww * 0.8;
            // Ground: dark and wet, catching the orange light.
            let gr = grit[i] / 255.0;
            var r = (22 + 8 * gr) * amb + 120 * warm * (0.75 + gr * 0.25);
            var g = (22 + 7 * gr) * amb + 62 * warm * (0.75 + gr * 0.25);
            var b = (32 + 8 * gr) * amb + 20 * warm;
            // Snow, where there is depth.
            let cover = if sloped { clamp((d - 0.03) / 0.2, 0.0, 1.0) } else { if d > 0.02 { 1.0 } else { 0.0 } };
            if cover > 0 {
                var sr = 0.0;
                var sg = 0.0;
                var sb = 0.0;
                if sloped {
                    // The slope is how fast the surface rises: compare the cells either side.
                    let l = hb[y * 160 + max(x - 1, 0)];
                    let rr = hb[y * 160 + min(x + 1, 159)];
                    let u = hb[up + x];
                    let dn = hb[down + x];
                    let sx = (rr - l) * 0.5 * 4.6;
                    let sy = (dn - u) * 0.5 * 4.6;
                    let nl = 1.0 / sqrt(sx * sx + sy * sy + 1);
                    let lit = clamp(((-sx) * lx + (-sy) * ly + lz) * nl, 0.0, 1.0);
                    let t = clamp((lit - 0.22) / 0.9, 0.0, 1.0);
                    // Cold shadow to cold light, with the thin edge of the snow a little dirtier.
                    sr = mix_value(34, 196, t * t * 0.4 + t * 0.6);
                    sg = mix_value(50, 218, t * t * 0.4 + t * 0.6);
                    sb = mix_value(104, 255, t);
                    // Inside a trench the sky is mostly blocked.
                    let around = (l + rr + u + dn) * 0.25;
                    let cavity = clamp((around - d) * 3.2, 0.0, 1.0);
                    let thick = 0.72 + 0.28 * min(d, 1.0);
                    let dark = (1 - 0.5 * cavity) * thick * 0.92;
                    sr = sr * dark;
                    sg = sg * dark;
                    sb = sb * (dark + 0.1 * cavity);
                    // A few crystals catch the light.
                    let sp = spark[i];
                    if sp > 246 && lit > 0.55 {
                        let q = sp * 0.37 + floor(time * 4) * 0.618;
                        if q - floor(q) > 0.6 { sr = sr + 90; sg = sg + 90; sb = sb + 90; }
                    }
                } else {
                    sr = 168.0;
                    sg = 182.0;
                    sb = 212.0;
                }
                // Buildings shade the snow beside them.
                let sh = 1 - 0.38 * shadow[i] / 255.0;
                sr = sr * sh * amb;
                sg = sg * sh * amb;
                sb = sb * sh * amb;
                // Warm light tints the snow orange, strongest where it faces the lamp.
                sr = sr + 120 * warm;
                sg = sg + 48 * warm;
                sb = sb - 26 * warm;
                r = mix_value(r, sr, cover);
                g = mix_value(g, sg, cover);
                b = mix_value(b, sb, cover);
            }
            put_rgb(pixels[..], x, y, r, g, b);
        }
    }
}

fn draw_piles() {
    // Resource piles at the rim of the crater: coal, scrap and timber.
    for n in 4 {
        let px = [14.0, 147.0, 58.0, 104.0];
        let py = [46.0, 44.0, 91.0, 91.0];
        let x = px[n];
        let y = py[n];
        ell(x + 1.5, y + 1.5, 7.5, 4, "#10121c");
        if n == 0 || n == 3 {
            ell(x, y, 6.5, 4, "#1c1a24");
            ell(x - 1, y - 1, 4.5, 2.8, "#2a2733");
            ell(x - 2, y - 2, 1.4, 0.9, "#4a4a5e");
        } else if n == 1 {
            ell(x, y, 6.5, 4, "#4a3a30");
            ell(x, y - 1, 4.6, 2.8, "#6a5040");
            rect(x - 5, y - 1, 10, 1, "#33261f");
        } else {
            ell(x, y, 6.5, 4, "#3a3c4a");
            ell(x - 1, y - 1, 4.4, 2.6, "#585c70");
        }
        ell(x - 1.5, y - 2.4, 3.2, 1.1, "#d6e4ff");
    }
}

fn draw_generator(time: f64, wind: f64) {
    ell(GX + 1, GY + 3, 10, 6.5, "#0e1018");
    ell(GX, GY + 1, 9, 6, "#2c2a38");
    ell(GX, GY, 7.5, 5, "#3a3646");
    ell(GX, GY - 2, 5.5, 3.6, "#241f2c");
    additive(true);
    let pulse = 0.85 + 0.15 * sin(time * 6.0) * sin(time * 3.7);
    glow(GX, GY - 1, 17 * pulse, 255, 120, 30);
    ell(GX, GY - 1, 3.4, 2.2, "#7a3a10");
    additive(false);
    ell(GX, GY - 1, 2.4, 1.5, "#ff9a3a");
    ell(GX, GY - 1.3, 1.2, 0.8, "#fff0b0");
    // Two chimneys.
    rect(GX - 6, GY - 9, 3, 7, "#4a4658");
    rect(GX + 3, GY - 11, 3, 9, "#4a4658");
    rect(GX - 6, GY - 9, 3, 1, "#6a667a");
    rect(GX + 3, GY - 11, 3, 1, "#6a667a");
    // Steam: puffs rise from the chimneys, grow and thin out as they go, and lean with the wind.
    for n in 8 {
        let cx = if n % 2 == 0 { GX - 4.5 } else { GX + 4.5 };
        let top = if n % 2 == 0 { GY - 9.0 } else { GY - 11.0 };
        let u = ((time * 0.35 + n * 0.37) % 1.0);
        save();
        opacity((1 - u) * (1 - u) * 0.45);
        ell(cx + wind * u * 1.3 + 2 * sin(n * 2.1 + time * 1.3), top - u * 24, 1.6 + u * 4.2, 1.4 + u * 3.4, "#c4cee6");
        restore();
    }
}

fn draw_walkers(time: f64) {
    for i in WALKERS {
        let x = wx[i];
        let y = wy[i];
        let bob = if wmoving[i] > 0 { 0.35 * sin(time * 13 + i * 2.0) } else { 0.0 };
        let c = i % 4;
        let coat = if c == 0 { "#2a3048" } else if c == 1 { "#7a3a2c" } else if c == 2 { "#38485e" } else { "#4c3a50" };
        ell(x + 0.8, y + 0.9, 2.1, 1.3, "#0c0e18");
        ell(x, y + bob * 0.3, 1.9, 1.5, coat);
        ell(x, y - 0.8 + bob, 1.0, 1.0, "#e2c9a8");
        ell(x, y - 1.3 + bob, 1.05, 0.7, "#141622");
    }
    if aiming {
        let x = aim_x;
        let y = aim_y;
        ell(x + 1, y + 1.4, 4.5, 2.6, "#0c0e18");
        ell(x, y, 4, 2.4, "#4a5068");
        ell(x, y - 0.6, 2.6, 1.4, "#6a7090");
        additive(true);
        glow(x, y, 4, 255, 170, 70);
        additive(false);
    }
}

// Flakes: three layers drifting down and sideways on the wind. Nearer layers are bigger and faster.
fn draw_flakes(time: f64, wind: f64, amount: f64) {
    let count = clamp(18 + 120 * amount, 0.0, 190.0) as i64;
    for n in count {
        let layer = n % 3;
        let speed = 9 + 7 * layer;
        let size = 0.5 + 0.3 * layer;
        let hx = hash2(n * 1.3, 4.1);
        let hy = hash2(n * 2.9, 8.3);
        let sway = 2.5 * sin(time * (0.8 + hx) + n);
        let x = (hx * 160 + (wind * (0.6 + 0.35 * layer)) * time + sway + 1600.0) % 160.0;
        let y = (hy * 100 + speed * time) % 100.0;
        save();
        opacity(0.3 + 0.15 * layer);
        rect(x, y, size, size, "#eef4ff");
        restore();
    }
}

export "snow-depth" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let amount = number_control("snowfall", 1.0);
    let radius = number_control("heat", 13.0);
    let sloped = toggle("slope");
    aiming = hover;
    aim_x = px;
    aim_y = py;
    if !ready {
        paint_static();
        ready = true;
        heat_radius = -1;
    }
    if abs(radius - heat_radius) > 0.01 { build_heat(radius); }

    // Follow the timeline: start over when it loops or jumps back, and catch up when it jumps ahead.
    let target = time % LOOP;
    if !built || target < tick * STEP - 0.05 { build_world(); }
    let behind = floor((target - tick * STEP) / STEP) as i64;
    let cap = if dt == 0 { 2000 } else { 90 };
    let fall = 0.0008 * amount;
    for n in min(behind, cap) { world_step(fall); }

    paint(time, sloped);
    pixel_buffer(pixels[..], 160, 100);
    draw_piles();
    draw_generator(time, 5 + 3 * sin(time * 0.4));
    draw_walkers(time);
    draw_flakes(time, 5 + 3 * sin(time * 0.4), amount);
}
