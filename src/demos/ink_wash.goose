namespace ink_wash_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

// The scene is a handful of flat regions, found by a function of position:
// 0 sky and paper, 1 sun, 2 far mountains, 3 near mountains, 4 water, 5 rock,
// 6 pine trunk, 7 pine needles, 8 boat hull, 9 sail.
let INK = [24.0, 24.0, 30.0];
let PAPER = [243.0, 235.0, 214.0];
// How firmly the brush draws the edge of each region. The darker shape owns the stroke.
let HOLD = [0.0, 0.0, 0.3, 0.55, 0.0, 0.85, 0.95, 0.9, 0.95, 0.35];
// Needle clumps on the pine: x, y, half width, half height.
let CLUMPS = [[56.0, 52.0, 12.0, 4.5], [47.0, 58.0, 8.0, 3.5], [11.0, 40.0, 11.0, 4.0], [22.0, 33.0, 10.0, 4.0],
              [34.0, 27.0, 9.0, 3.5], [27.0, 45.0, 9.0, 3.5], [42.0, 40.0, 8.0, 3.0]];

fn lattice(x: f64, y: f64) -> f64 {
    let s = sin(x * 127.1 + y * 311.7) * 43758.5453;
    return s - floor(s);
}
fn noise(x: f64, y: f64) -> f64 {
    let ix = floor(x);
    let iy = floor(y);
    let fx = x - ix;
    let fy = y - iy;
    let ux = fx * fx * (3 - 2 * fx);
    let uy = fy * fy * (3 - 2 * fy);
    return mix_value(mix_value(lattice(ix, iy), lattice(ix + 1, iy), ux),
                     mix_value(lattice(ix, iy + 1), lattice(ix + 1, iy + 1), ux), uy);
}
fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}
fn far_ridge(x: f64) -> f64 { return 50 - 9 * sin(x * 0.045 + 1.0) - 5 * sin(x * 0.11 + 2.0) - 2 * sin(x * 0.23); }
fn near_ridge(x: f64) -> f64 { return 63 - 9 * sin(x * 0.03 + 4.2) - 4 * sin(x * 0.085 + 1.0) - 1.5 * sin(x * 0.2); }
fn capsule(x: f64, y: f64, ax: f64, ay: f64, bx: f64, by: f64, r: f64) -> f64 {
    let dx = bx - ax;
    let dy = by - ay;
    let h = clamp(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy), 0.0, 1.0);
    return hypot(x - ax - dx * h, y - ay - dy * h) - r;
}

fn region(x: f64, y: f64, time: f64) -> i64 {
    for i in 7 {
        let c = CLUMPS[i];
        let q = hypot((x - c[0]) / c[2], (y - c[1]) / c[3]);
        if q < 1.0 && (i != 0 || x > 40) { return 7; }
    }
    if capsule(x, y, 23, 100, 29, 68, 2.8) < 0 || capsule(x, y, 29, 68, 33, 26, 1.8) < 0
       || capsule(x, y, 31, 62, 55, 53, 0.9) < 0 || capsule(x, y, 29, 50, 11, 41, 0.9) < 0 { return 6; }
    if hypot((x - 26) / 26, (y - 93) / 8) < 1.0 || hypot((x - 58) / 14, (y - 97) / 5) < 1.0 { return 5; }
    // A small boat drifting across the water.
    let bx = 108 + 18 * sin(time * 0.3);
    if hypot((x - bx) / 7, (y - 86) / 1.8) < 1.0 { return 8; }
    if x > bx - 0.5 && x < bx + 0.5 && y > 71 && y < 85 { return 8; }
    if x > bx + 0.5 && y > 72 && y < 84 && (x - bx) < 7 * (y - 72) / 12 + 0.5 && (x - bx) < 6.5 - (y - 72) * 0.1 { return 9; }
    if y >= 80 { return 4; }
    if y > near_ridge(x) { return 3; }
    if y > far_ridge(x) { return 2; }
    if hypot(x - 116, y - 30 - 1.5 * sin(time * 0.5)) < 9 { return 1; }
    return 0;
}

// The plain version: one flat colour per region, no texture at all.
fn plain(id: i64) -> f64[3] {
    if id == 1 { return [214.0, 48.0, 40.0]; }
    if id == 2 { return [150.0, 172.0, 200.0]; }
    if id == 3 { return [84.0, 108.0, 146.0]; }
    if id == 4 { return [112.0, 168.0, 208.0]; }
    if id == 5 { return [110.0, 106.0, 112.0]; }
    if id == 6 { return [100.0, 70.0, 48.0]; }
    if id == 7 { return [44.0, 110.0, 68.0]; }
    if id == 8 { return [60.0, 44.0, 36.0]; }
    if id == 9 { return [250.0, 244.0, 230.0]; }
    return [196.0, 224.0, 240.0];
}

// How much light each region lets through to the paper, per channel: 1 is bare paper. Washes
// fade out toward the mist, so the pigment is thickest at the top edge of a shape.
fn wash(id: i64, x: f64, y: f64, time: f64) -> f64[3] {
    let mottle = 0.93 + 0.14 * noise(x / 5.0, y / 5.0);
    if id == 0 {
        let haze = 0.16 * smoothstep(24.0, 50.0, y) * (0.7 + 0.6 * noise(x / 30.0 + time * 0.05, y / 6.0));
        return [1 - 0.5 * haze, 1 - 0.35 * haze, 1 - 0.3 * haze];
    }
    if id == 1 { return [0.9 * mottle, 0.22 * mottle, 0.17 * mottle]; }
    if id == 2 {
        let k = 1 - smoothstep(0.0, 24.0, y - far_ridge(x));
        let d = 0.12 + 0.3 * k;
        return [(1 - d * 0.9) * mottle, (1 - d * 0.7) * mottle, (1 - d * 0.5) * mottle];
    }
    if id == 3 {
        let k = 1 - smoothstep(0.0, 18.0, y - near_ridge(x));
        let d = 0.15 + 0.5 * k;
        return [(1 - d * 0.95) * mottle, (1 - d * 0.85) * mottle, (1 - d * 0.7) * mottle];
    }
    if id == 4 {
        // Water: pale wash with long streaks of bare paper left in it, drifting slowly.
        let streak = smoothstep(0.35, 0.55, noise(x / 20.0 - time * 0.8, y * 1.4));
        let d = 0.2 * streak * (1 - 0.5 * smoothstep(80.0, 100.0, y));
        return [(1 - d * 0.9) * mottle, (1 - d * 0.5) * mottle, (1 - d * 0.35) * mottle];
    }
    // Rock, pine and boat are dark ink laid on with a dry brush: the hairs leave streaks of paper.
    let dry = smoothstep(0.1, 0.4, noise(x * 0.6, y * 1.6 + 3));
    if id == 5 { let d = (0.55 + 0.2 * smoothstep(84.0, 100.0, y)) * dry; return [1 - d, 1 - d * 0.98, 1 - d * 0.92]; }
    if id == 6 { let d = 0.8 * dry; return [1 - d * 0.9, 1 - d, 1 - d]; }
    if id == 7 { let dn = smoothstep(0.2, 0.5, noise(x * 1.2, y * 0.8 + 9)); let d = 0.92 * (0.5 + 0.5 * dn); return [1 - d, 1 - d * 0.97, 1 - d * 0.95]; }
    if id == 8 { return [0.15, 0.15, 0.17]; }
    return [0.97, 0.96, 0.93];
}

export "ink-wash" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let wobble = number_control("wobble", 1.0);
    let weight = number_control("ink", 1.0);
    let bleed = number_control("bleed", 1.5);
    let paper = toggle("paper");
    let brush = toggle("brush");
    for y in 100 {
        for x in 160 {
            let sx = x + 0.5;
            let sy = y + 0.5;
            var rr = 0.0;
            var gg = 0.0;
            var bb = 0.0;
            if !brush || (hover && hypot(x - px, y - py) < 20) {
                let c = plain(region(sx, sy, time));
                rr = c[0] / 255;
                gg = c[1] / 255;
                bb = c[2] / 255;
                if hover && brush {
                    // A thin brush ring marks the edge of the window.
                    let d = hypot(x - px, y - py);
                    let ring = 1 - smoothstep(0.0, 1.0, abs(d - 19.2));
                    rr = mix_value(rr, INK[0] / 255, ring);
                    gg = mix_value(gg, INK[1] / 255, ring);
                    bb = mix_value(bb, INK[2] / 255, ring);
                }
            } else {
                // The hand: a slow wander that shifts where this pixel looks at the scene.
                let wx = sx + (noise(x / 14.0, y / 14.0) - 0.5) * 5 * wobble;
                let wy = sy + (noise(x / 14.0 + 40, y / 14.0 + 17) - 0.5) * 5 * wobble;
                // Wash: average the pigment from around the point, looking slightly off to one side
                // so the colour slips past the stroke and runs a little inside it.
                let r = bleed * (0.5 + noise(x / 4.0, y / 4.0));
                let slip = 0.8 * bleed;
                var cr = 0.0;
                var cg = 0.0;
                var cb = 0.0;
                for k in 5 {
                    let tx = if k == 1 { r } else if k == 2 { -r } else { 0.0 };
                    let ox = tx - slip;
                    let ty = if k == 3 { r } else if k == 4 { -r } else { 0.0 };
                    let oy = ty + 0.6 * slip;
                    let w = wash(region(wx + ox, wy + oy, time), wx + ox, wy + oy, time);
                    cr = cr + w[0];
                    cg = cg + w[1];
                    cb = cb + w[2];
                }
                rr = cr / 5;
                gg = cg / 5;
                bb = cb / 5;
                let here = region(wx, wy, time);
                // Ink: a stroke where the region changes. A slow noise stands in for pressure, so the
                // stroke swells and thins; where pressure is light the stroke breaks into dry brush.
                let press = noise(wx / 13.0 + 3, wy / 13.0 + 31);
                let t = weight * (0.6 + 1.6 * press);
                var stroke = 0.0;
                for k in 4 {
                    let ox = if k == 0 { t } else if k == 1 { -t } else { 0.0 };
                    let oy = if k == 2 { t } else if k == 3 { -t } else { 0.0 };
                    let there = region(wx + ox, wy + oy, time);
                    let shore = (here == 4 && there == 3) || (here == 3 && there == 4);
                    if there != here && !shore && HOLD[here as i64] >= HOLD[there as i64] {
                        stroke = max(stroke, HOLD[here as i64]);
                    }
                }
                var a = stroke * smoothstep(0.1, 0.3, press);
                let bristle = noise(x * 0.7, y * 1.1 + 12);
                if bristle < 0.5 - 0.45 * press { a = a * 0.25; }
                rr = mix_value(rr, INK[0] / 255, a);
                gg = mix_value(gg, INK[1] / 255, a);
                bb = mix_value(bb, INK[2] / 255, a);
                // Pigment is laid on paper, so multiply by its colour.
                var pr = 1.0;
                var pg = 1.0;
                var pb = 1.0;
                if paper {
                    let fibre = 0.55 * noise(x * 0.35, y * 1.6) + 0.45 * noise(x * 1.3 + 5, y * 1.3);
                    let tooth = 0.9 + 0.17 * fibre;
                    pr = PAPER[0] / 255 * tooth;
                    pg = PAPER[1] / 255 * tooth;
                    pb = PAPER[2] / 255 * tooth;
                }
                put_rgb(pixels[..], x, y, rr * pr * 255, gg * pg * 255, bb * pb * 255); continue;
            }
            put_rgb(pixels[..], x, y, rr * 255, gg * 255, bb * 255);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
