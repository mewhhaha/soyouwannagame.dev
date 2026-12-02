namespace palette_cycling_lesson;
import stage;
import std;
import math;

// An 8-bit painting: every pixel stores a palette slot (0–95), and the palette maps slots to colours.
var image: u8[16000] = [0;16000];
var palette: f64[288] = [0.0;288];
var pixels: u8[64000] = [0;64000];
var painted = false;

// The ranges of slots that rotate. The pixels never change; these colours move along them.
struct Cycle { start: i64, len: i64 }
let STARS = Cycle { 16, 4 };
let FALL = Cycle { 48, 12 };
let RIVER = Cycle { 60, 12 };
let FOAM = Cycle { 72, 8 };
let FIRE = Cycle { 80, 6 };
let CYCLES = [STARS, FALL, RIVER, FOAM, FIRE];

fn hash(x: f64, y: f64) -> f64 { let s = sin(x * 127.1 + y * 311.7) * 43758.5453; s - floor(s) }
// Smooth value noise in 0..1.
fn noise(x: f64, y: f64) -> f64 {
    let ix = floor(x);
    let iy = floor(y);
    let fx = (x - ix) * (x - ix) * (3 - 2 * (x - ix));
    let fy = (y - iy) * (y - iy) * (3 - 2 * (y - iy));
    let top = mix_value(hash(ix, iy), hash(ix + 1, iy), fx);
    return mix_value(top, mix_value(hash(ix, iy + 1), hash(ix + 1, iy + 1), fx), fy);
}

fn colour(slot: i64, rgb: i64) {
    palette[slot * 3] = (rgb >> 16) & 255;
    palette[slot * 3 + 1] = (rgb >> 8) & 255;
    palette[slot * 3 + 2] = rgb & 255;
}
// Fill slots first..first+count with a straight blend between two colours.
fn ramp(first: i64, count: i64, from: i64, to: i64) {
    colour(first, from);
    colour(first + count - 1, to);
    for i in 1..count - 1 {
        for c in 3 {
            palette[(first + i) * 3 + c] = mix_value(palette[first * 3 + c], palette[(first + count - 1) * 3 + c], i / (count - 1.0));
        }
    }
}

fn make_palette() {
    ramp(0, 6, 0x15163f, 0x4a2c78);              // sky, top down
    ramp(6, 5, 0x5a3080, 0xc65a7e);
    ramp(11, 5, 0xd86a78, 0xffc47e);
    for c, i in [0xffffff, 0xb9bde8, 0x6e72b0, 0xb9bde8] { colour(STARS.start + i, c); }
    colour(20, 0xfff3d1);                         // moon
    ramp(22, 4, 0x9a6a9e, 0x5a4278);              // far ridge, lit edge first
    ramp(26, 8, 0xd98a62, 0x231a36);              // cliffs, rim light to shadow
    ramp(34, 4, 0x46573e, 0x17211f);              // grass at dusk
    colour(38, 0x121624);                         // silhouettes
    ramp(40, 2, 0x6e5a36, 0x4f5a38);              // firelit grass
    colour(42, 0x3a2418);                         // logs
    for c, i in [0xffffff, 0xdff4ff, 0xb5e2f4, 0x8ccbe8, 0x6cb1da, 0x5897c8, 0x4a82b8, 0x5897c8,
                 0x6cb1da, 0x8ccbe8, 0xb5e2f4, 0xdff4ff] { colour(FALL.start + i, c); }
    for c, i in [0x23356a, 0x2a4078, 0x324d88, 0x3c5e98, 0x4b74a8, 0x6a8fb8, 0x9fb0d0, 0xd6c0d8,
                 0x6a8fb8, 0x4b74a8, 0x3c5e98, 0x2a4078] { colour(RIVER.start + i, c); }
    for c, i in [0xffffff, 0xe3f2fb, 0xc2e0f0, 0x9fcbe6, 0x82b6d8, 0x9fcbe6, 0xc2e0f0, 0xe3f2fb] { colour(FOAM.start + i, c); }
    for c, i in [0xfff6b0, 0xffd04a, 0xff982a, 0xe8541c, 0xa82a18, 0xff982a] { colour(FIRE.start + i, c); }
}

fn cliff_top(x: f64) -> f64 {
    let rough = 4 * noise(x * 0.15, 3);
    if x < 68 { return 36 + x * 0.17 + rough; }
    if x > 90 { return 50 - (x - 90) * 0.16 + rough; }
    return 50.0;
}
// A fir in silhouette: tiers that widen downward, each with a sawtooth edge.
fn in_fir(x: f64, y: f64, cx: f64, top: f64) -> bool {
    let d = y - top;
    return d > 0 && abs(x - cx) < d * 0.22 + (d % 6) * 0.5 + 0.5;
}
fn shade(first: i64, count: i64, value: f64, x: i64, y: i64) -> i64 {
    return first + clamp(floor(value * count + bayer_threshold(x, y) - 0.5) as i64, 0, count - 1);
}

// Paint the scene once, as slot numbers. Inside each rotating range the slots climb along
// the direction the colour should travel: down the waterfall, out across the pool, up the flames.
fn paint() {
    for y in 100 {
        for x in 160 {
            let fx: f64 = x;
            let fy: f64 = y;
            var slot = shade(0, 16, fy / 46, x, y);
            if fy < 30 && hash(fx, fy) > 0.982 { slot = STARS.start + (hash(fy, fx) * 4) as i64; }
            if hypot(fx - 128, fy - 13) < 5 && hypot(fx - 126, fy - 11.5) > 4.6 { slot = 20; }
            let far = 34 + 4 * sin(fx * 0.06 + 2) + 6 * noise(fx * 0.07, 1);
            if fy > far { slot = shade(22, 4, (fy - far) / 12, x, y); }
            let top = cliff_top(fx);
            if fy > top {
                // Backlit rock: a warm rim along the top, cool shadow below, cracks and ledges.
                let cracks = noise(fx * 0.35, fy * 0.06);
                let ledges = noise(fx * 0.05, fy * 0.5);
                let gorge = exp(-abs(fx - 79) / 8);
                slot = shade(26, 8, 0.2 + (fy - top) * 0.026 + 0.3 * cracks + 0.2 * ledges + 0.3 * gorge, x, y);
                if fy < top + 1.5 && gorge < 0.4 { slot = shade(34, 4, 0.1 + 0.4 * hash(fx, 1), x, y); }
            }
            // The falls: each column starts its slots at a different number, so the
            // light streaks are staggered instead of moving down as one stripe.
            let half = 7 + (fy - 50) * 0.1 + 0.6 * sin(fy * 0.3);
            if fy >= 49 && fy < 77 && abs(fx - 79) < half {
                let stagger = 9 * noise(fx * 0.6, 2) + 3 * hash(fx, 2);
                slot = FALL.start + (y + stagger as i64) % FALL.len;
            }
            if fy >= 74 {
                let left = 64 - (fy - 74) * 1.6 + 4 * noise(fy * 0.2, 5);
                let right = 94 + (fy - 74) * 1.2 - 4 * noise(fy * 0.2, 6);
                if fx > left && fx < right {
                    let ripple = sqrt(fy - 73) * 6 + 1.5 * sin(fx * 0.25 + fy * 0.3) + 2 * noise(fx * 0.15, fy * 0.5);
                    slot = RIVER.start + (ripple as i64) % RIVER.len;
                    let splash = hypot((fx - 79) / 1.6, (fy - 76) * 1.4) + 2.5 * noise(fx * 0.4, fy * 0.4);
                    if splash < 12 { slot = FOAM.start + (splash as i64) % FOAM.len; }
                } else if fy > 78 + 5 * noise(fx * 0.12, 7) {
                    let firelight = hypot((fx - 136) / 1.8, fy - 90) + 3 * hash(fx, fy);
                    slot = if firelight < 11 { shade(40, 2, firelight / 11, x, y) }
                           else { shade(34, 4, 0.35 + 0.4 * noise(fx * 0.3, fy * 0.3) - (fy - 74) * 0.01, x, y) };
                }
            }
            if in_fir(fx, fy, 6, 44) || in_fir(fx, fy, 19, 64) || in_fir(fx, fy, 156, 50) { slot = 38; }
            if fy >= 91 && fy < 93 && abs(fx - 136) < 5 { slot = 42; }
            // Three tongues of flame, the middle one tallest.
            let flame = 91 - fy;
            let tongues = max(max(1 - abs(fx - 136) / 2.6 - flame / 12, 1 - abs(fx - 132.6) / 1.9 - flame / 8),
                              1 - abs(fx - 139.4) / 1.9 - flame / 7);
            if flame >= 0 && tongues > 0 {
                slot = FIRE.start + (flame as i64 + (hash(fx, 3) * 2) as i64) % FIRE.len;
            }
            image[y * 160 + x] = slot as u8;
        }
    }
}

// Rotate a range by `step`: each slot shows the colour from `step` slots behind it,
// so the pattern travels toward higher slot numbers.
fn cycled(slot: i64, step: i64) -> i64 {
    for c in CYCLES {
        if slot >= c.start && slot < c.start + c.len {
            return c.start + (slot - c.start - step) % c.len;
        }
    }
    return slot;
}

// False colour: a rainbow along each rotating range, everything else in grey.
fn band_colour(slot: i64) -> f64[3] {
    for c in CYCLES {
        if slot >= c.start && slot < c.start + c.len {
            let hue = 2 * PI * (slot - c.start) / c.len;
            return [160 + 95 * cos(hue), 160 + 95 * cos(hue - 2.1), 160 + 95 * cos(hue + 2.1)];
        }
    }
    let grey = 0.12 * palette[slot * 3] + 0.25 * palette[slot * 3 + 1] + 0.05 * palette[slot * 3 + 2];
    return [grey, grey, grey];
}

export "palette-cycling" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !painted {
        make_palette();
        paint();
        painted = true;
    }
    let step = floor(time * number_control("speed", 6)) as i64;
    let bands = toggle("bands");
    for y in 100 {
        for x in 160 {
            let slot: i64 = image[y * 160 + x];
            if bands {
                let rgb = band_colour(slot);
                put_rgb(pixels[..], x, y, rgb[0], rgb[1], rgb[2]);
            } else {
                let shown = cycled(slot, step);
                put_rgb(pixels[..], x, y, palette[shown * 3], palette[shown * 3 + 1], palette[shown * 3 + 2]);
            }
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
