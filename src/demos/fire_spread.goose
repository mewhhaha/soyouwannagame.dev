namespace fire_spread_lesson;
import stage;
import std;
import math;

// A field of cells. Each cell holds some fuel and some heat.
// A burning cell warms the cells around it. A cell catches fire when its heat passes a threshold,
// burns while it has fuel, then turns to ash. Wind makes a cell warm the cells downwind more.
// Nothing else is scripted: the shape of the fire comes out of those few rules.

let W = 160;
let H = 100;
let N = 16000;
let STEP = 1.0 / 30.0;
let LOOP = 34.0;

let GRASS = 0;
let TALL = 1;
let BARE = 2;
let WATER = 3;
let TREE = 4;
let ROOF = 5;

let UNBURNT = 0;
let BURNING = 1;
let ASH = 2;

var kind: u8[16000] = [0; 16000];
var fuel: u8[16000] = [0; 16000];
var state: u8[16000] = [0; 16000];
var age: u8[16000] = [0; 16000];   // steps since the cell burned out, so embers can fade
var heat: f64[16000] = [0.0; 16000];
var art: u8[64000] = [0; 64000];   // the unburnt picture of each cell
var pixels: u8[64000] = [0; 64000];

var seed = 1;
var ticks = 0;
var last_time = -1.0;
var built_break = false;
var burning_now = 0;

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

// A fixed random number for a cell, so the picture never shimmers.
fn hash(x: i64, y: i64) -> f64 {
    let h = (x * 374761393 + y * 668265263 + 1274126177) % 1000003;
    return (((h * h) % 1009) as f64) / 1009.0;
}

fn put_art(i: i64, r: i64, g: i64, b: i64) {
    art[i * 4] = clamp(r, 0, 255) as u8;
    art[i * 4 + 1] = clamp(g, 0, 255) as u8;
    art[i * 4 + 2] = clamp(b, 0, 255) as u8;
    art[i * 4 + 3] = 255;
}

fn paint_cell(i: i64, x: i64, y: i64) {
    let k = kind[i];
    let h = hash(x, y);
    let h2 = hash(y + 17, x + 5);
    if k == GRASS {
        let shade = (h * 4) as i64;
        if shade == 0 { put_art(i, 88, 170, 76); }
        else if shade == 1 { put_art(i, 80, 160, 70); }
        else if shade == 2 { put_art(i, 96, 178, 82); }
        else { put_art(i, 74, 150, 66); }
        // Blades: short lighter streaks, and the odd flower.
        if hash(x, y / 2 + 3) > 0.88 { put_art(i, 118, 196, 96); }
        if h2 > 0.992 { put_art(i, 255, 226, 110); }
        if h2 < 0.004 { put_art(i, 250, 246, 240); }
    } else if k == TALL {
        let shade = (h * 3) as i64;
        if shade == 0 { put_art(i, 150, 168, 70); }
        else if shade == 1 { put_art(i, 128, 156, 64); }
        else { put_art(i, 112, 146, 60); }
        if hash(x, y / 3 + 9) > 0.8 { put_art(i, 188, 190, 84); }
    } else if k == BARE {
        let shade = (h * 3) as i64;
        if shade == 0 { put_art(i, 176, 128, 88); }
        else if shade == 1 { put_art(i, 164, 118, 80); }
        else { put_art(i, 186, 138, 96); }
        if y % 3 == 0 { put_art(i, 146, 100, 68); }
    } else if k == WATER {
        put_art(i, 62, 128, 214);
        if hash(x / 2, y) > 0.86 { put_art(i, 128, 186, 244); }
    } else if k == TREE {
        let shade = (h * 3) as i64;
        if shade == 0 { put_art(i, 34, 104, 56); }
        else if shade == 1 { put_art(i, 40, 116, 62); }
        else { put_art(i, 30, 94, 52); }
        if h2 > 0.9 { put_art(i, 66, 142, 78); }
    } else {
        // The roof of a farmhouse: rows of tiles.
        if y % 3 == 0 { put_art(i, 120, 52, 44); } else { put_art(i, 164, 74, 58); }
    }
}

fn set_kind(x: i64, y: i64, k: i64) {
    if x < 0 || y < 0 || x >= W || y >= H { return; }
    kind[y * W + x] = k as u8;
}

fn disc(cx: i64, cy: i64, r: f64, k: i64) {
    let reach = r as i64 + 1;
    for y in cy - reach..cy + reach + 1 {
        for x in cx - reach..cx + reach + 1 {
            let dx = (x - cx) as f64;
            let dy = (y - cy) as f64;
            if dx * dx + dy * dy <= r * r { set_kind(x, y, k); }
        }
    }
}

fn build_map(firebreak: bool) {
    seed = 31;
    for i in N {
        let x = i % W;
        let y = i / W;
        // Patches of tall, dry grass.
        let n = sin(x * 0.09 + 1.3) + sin(y * 0.13 + x * 0.05) + sin((x + y) * 0.04);
        let k = if n > 1.15 { TALL } else { GRASS };
        kind[i] = k as u8;
        state[i] = UNBURNT as u8;
        age[i] = 0;
        heat[i] = 0.0;
    }
    // A pond, some rocks, a few trees and a farmhouse.
    disc(128, 72, 13.0, WATER);
    for y in 62..82 { for x in 112..146 { if kind[y * W + x] == WATER && ((x - 128) * (x - 128) / 2 + (y - 72) * (y - 72)) > 150 { kind[y * W + x] = GRASS as u8; } } }
    disc(40, 22, 3.0, BARE);
    disc(60, 78, 2.0, BARE);
    let trees = [[34, 70], [48, 40], [66, 30], [96, 20], [104, 60], [92, 84], [142, 34], [150, 52], [20, 88], [58, 58], [120, 12]];
    for t in trees { disc(t[0], t[1], 4.5, TREE); }
    for y in 24..34 { for x in 108..124 { set_kind(x, y, ROOF); } }
    // The firebreak: a strip of ploughed earth right across the field.
    if firebreak {
        for y in 0..H { for x in 80..88 { set_kind(x, y, BARE); } }
    }
    for i in N {
        let k = kind[i];
        let burnable = k == GRASS || k == TALL || k == TREE || k == ROOF;
        fuel[i] = (if burnable { 255 } else { 0 }) as u8;
        paint_cell(i, i % W, i / W);
    }
    ticks = 0;
    burning_now = 0;
}

// How fast each kind burns, and how easily it catches.
fn burn_rate(k: i64) -> i64 {
    if k == TALL { return 7; }
    if k == TREE { return 3; }
    if k == ROOF { return 2; }
    return 9;
}

fn catch_level(k: i64) -> f64 {
    if k == TALL { return 0.8; }
    if k == TREE { return 1.5; }
    if k == ROOF { return 1.9; }
    return 1.0;
}

fn ignite(i: i64) {
    if state[i] == UNBURNT && fuel[i] > 0 {
        state[i] = BURNING as u8;
        heat[i] = 0.0;
    }
}

// One step of the fire.
fn fire_step() {
    let wind = number_control("wind", 0.6);
    let wet = toggle("wet");
    let wetness = if wet { 1.6 } else { 1.0 };
    // Every burning cell warms its neighbours up to three cells away.
    var burning = 0;
    for i in N {
        if state[i] != BURNING { continue; }
        burning = burning + 1;
        let x = i % W;
        let y = i / W;
        let power = if kind[i] == TREE { 0.04 } else if kind[i] == ROOF { 0.045 } else { 0.027 };
        for dy in -3..4 {
            for dx in -3..4 {
                if dx == 0 && dy == 0 { continue; }
                if dx * dx + dy * dy > 10 { continue; }
                let nx = x + dx;
                let ny = y + dy;
                if nx < 0 || ny < 0 || nx >= W || ny >= H { continue; }
                let n = ny * W + nx;
                if state[n] != UNBURNT || fuel[n] == 0 { continue; }
                let d2 = (dx * dx + dy * dy) as f64;
                // Closer cells get more. The wind adds heat downwind and takes it away upwind.
                let along = dx / sqrt(d2);
                let push = clamp(1.0 + 2.4 * wind * along, 0.1, 3.4);
                heat[n] = heat[n] + power * push / (d2 * 0.55 + 0.45);
            }
        }
        // Strong wind carries sparks a long way, sometimes over the firebreak.
        if rnd() < 0.0012 + 0.006 * wind * wind {
            let reach = 3.0 + 12.0 * abs(wind) * rnd();
            let sx = x + (if wind < 0 { -reach } else { reach }) as i64;
            let sy = y + ((rnd() - 0.5) * 5.0) as i64;
            if sx >= 0 && sy >= 0 && sx < W && sy < H { heat[sy * W + sx] = heat[sy * W + sx] + 0.9; }
        }
    }
    burning_now = burning;
    for i in N {
        if state[i] == UNBURNT {
            if fuel[i] > 0 {
                let need = catch_level(kind[i]) * wetness * (0.75 + 0.5 * hash(i % W, i / W));
                if heat[i] > need { ignite(i); }
                heat[i] = heat[i] * 0.93;
            }
        } else if state[i] == BURNING {
            let left = fuel[i] as i64 - burn_rate(kind[i]);
            if left <= 0 {
                fuel[i] = 0;
                state[i] = ASH as u8;
                age[i] = 0;
            } else {
                fuel[i] = left as u8;
            }
        } else if age[i] < 250 {
            age[i] = age[i] + 1;
        }
    }
}

// The autopilot's spark: a small patch lights on the left of the field.
fn lightning() {
    for dy in -1..2 {
        for dx in -1..2 { ignite((52 + dy) * W + 22 + dx); }
    }
}

fn advance(time: f64, firebreak: bool) {
    let t = time % LOOP;
    if t != last_time {
        if last_time < 0.0 || t < last_time || t - last_time > 0.5 || firebreak != built_break {
            build_map(firebreak);
            built_break = firebreak;
        }
        let target = floor(t / STEP) as i64;
        while ticks < target {
            if ticks == 24 { lightning(); }
            fire_step();
            ticks = ticks + 1;
        }
        last_time = t;
    }
}

// ---- drawing ----

fn set_px(i: i64, r: f64, g: f64, b: f64) {
    pixels[i * 4] = clamp(r, 0.0, 255.0) as u8;
    pixels[i * 4 + 1] = clamp(g, 0.0, 255.0) as u8;
    pixels[i * 4 + 2] = clamp(b, 0.0, 255.0) as u8;
    pixels[i * 4 + 3] = 255;
}

fn render(time: f64) {
    let wet = toggle("wet");
    let frame = (time * 30) as i64;
    for i in N {
        let s = state[i];
        let x = i % W;
        let y = i / W;
        if s == UNBURNT {
            var r = art[i * 4] as f64;
            var g = art[i * 4 + 1] as f64;
            var b = art[i * 4 + 2] as f64;
            if wet && kind[i] != WATER {
                r = r * 0.72;
                g = g * 0.82;
                b = b * 0.92 + 14;
            }
            // Cells that are warming up glow before they catch.
            let h = min(heat[i], 1.0);
            if h > 0.25 {
                r = r + (255 - r) * h * 0.55;
                g = g + (150 - g) * h * 0.3;
                b = b - b * h * 0.4;
            }
            set_px(i, r, g, b);
        } else if s == BURNING {
            // Flames: the colour follows how much fuel is left, with a flicker.
            let flick = (hash(x + frame * 3, y + frame) * 3) as i64;
            let left = fuel[i] as i64;
            let step = clamp((255 - left) / 60 + flick - 1, 0, 4);
            if step == 0 { set_px(i, 255.0, 240.0, 160.0); }
            else if step == 1 { set_px(i, 255.0, 206.0, 70.0); }
            else if step == 2 { set_px(i, 255.0, 146.0, 38.0); }
            else if step == 3 { set_px(i, 232.0, 84.0, 24.0); }
            else { set_px(i, 168.0, 44.0, 20.0); }
        } else {
            // Ash and dying embers.
            let a = age[i] as f64;
            let d = hash(x, y) * 16.0 + (if hash(x + 3, y + 8) > 0.96 { 38.0 } else { 0.0 });
            let glow = max(0.0, 90.0 - a * 2.0);
            set_px(i, 52 + d + glow * 1.6, 46 + d + glow * 0.5, 44 + d);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}

export "fire-spread" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    advance(time, toggle("break"));
    // The pointer is a match.
    if hover {
        let cx = floor(px) as i64;
        let cy = floor(py) as i64;
        for dy in -1..2 {
            for dx in -1..2 {
                if cx + dx >= 0 && cy + dy >= 0 && cx + dx < W && cy + dy < H { ignite((cy + dy) * W + cx + dx); }
            }
        }
    }
    render(time);

    // Wind: streaks drifting across the field. Longer and faster in stronger wind.
    let wind = number_control("wind", 0.6);
    for k in 14 {
        let seedy = (k * 37 % 100) as f64;
        let speed = 40.0 + 30.0 * hash(k, 3);
        var wx = (time * speed * wind + k * 53) % 200 - 20;
        if wind < 0 { wx = 180 - ((time * speed * -wind + k * 53) % 200); }
        opacity(0.35);
        line(wx, seedy, wx + wind * 12, seedy, "#ffffff");
        opacity(1.0);
    }
    if toggle("wet") {
        // Rain.
        for k in 40 {
            let rx = (hash(k, 7) * 160 + time * 8) % 160;
            let ry = (hash(k, 9) * 100 + time * 120) % 100;
            opacity(0.55);
            line(rx, ry, rx - 1, ry + 3, "#bcd8ff");
            opacity(1.0);
        }
    }
}
