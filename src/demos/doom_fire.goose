namespace doom_fire_lesson;
import stage;
import std;
import math;

// Fire from a grid of numbers. Each cell holds a heat from 0 to 36. The bottom row is always
// at full heat. Every step, each cell passes its heat to the cell above it, cooled by a random
// amount and nudged a little sideways. Nothing else: a palette turns the heat into colour.
// The grid is only 128 x 80 on purpose, so every cell shows as a chunky block.

let GW = 128;
let GH = 80;
let TOP = 36;         // the hottest heat, and the number of colours after black
let RATE = 30.0;      // steps per second
let LOOP = 40.0;      // the fire starts over after this long, so scrubbing is repeatable

var heat: i64[10240] = [0; 10240];
var pixels: u8[40960] = [0; 40960];
var palette: u8[111] = [0; 111];
var done = -1;        // how many steps have run since the fire was lit
var rng = 1;
var lit_patches = false;

// Colours for heat 0 to 36: black, then dull red, orange, yellow, and a white-hot tip.
fn make_palette() {
    for h in 37 {
        let t = h / 36.0;
        let r = clamp(t * 3.1, 0.0, 1.0);
        let g = clamp(t * 2.6 - 0.9, 0.0, 1.0);
        let b = clamp(t * 4.2 - 3.2, 0.0, 1.0);
        palette[h * 3] = (14 + 241 * r) as u8;
        palette[h * 3 + 1] = (6 + 249 * g * g) as u8;
        palette[h * 3 + 2] = (6 + 249 * b) as u8;
    }
}

// A small random number generator that always gives the same run, so scrubbing is repeatable.
fn random() -> f64 {
    rng = (rng * 1103515245 + 12345) & 2147483647;
    return ((rng >> 8) % 10000) / 10000.0;
}

// The fuel row. Either lit all the way along, or in six separate patches with gaps between.
fn light(patches: bool) {
    for i in GW * GH { heat[i] = 0; }
    for x in GW {
        let lit = !patches || (x + 4) % 21 < 11;
        heat[(GH - 1) * GW + x] = if lit { TOP } else { 0 };
    }
    rng = 1;
    done = 0;
}

// One step. Every cell hands its heat to the row above it. The cell it lands on is nudged
// sideways, and the heat that arrives is a little lower: that is the cooling.
fn burn(cool: f64, wind: f64) {
    let base = floor(cool * 0.5);
    let chance = cool * 0.5 - base;
    for y in 1..GH {
        for x in GW {
            let below = heat[y * GW + x];
            let drop = base + (if random() < chance { 1.0 } else { 0.0 });
            let nudge = floor(random() * 3) - 1 + floor(wind + random());
            let to = (x + nudge as i64 + GW) % GW;
            heat[(y - 1) * GW + to] = max(0, below - drop as i64);
        }
    }
}

// Raw heat as grey, or the palette's colour for it.
fn colour(raw: bool) {
    for i in GW * GH {
        let h = heat[i];
        if raw {
            let v = (h * 255 / TOP) as u8;
            pixels[i * 4] = v;
            pixels[i * 4 + 1] = v;
            pixels[i * 4 + 2] = v;
        } else {
            pixels[i * 4] = palette[h * 3];
            pixels[i * 4 + 1] = palette[h * 3 + 1];
            pixels[i * 4 + 2] = palette[h * 3 + 2];
        }
        pixels[i * 4 + 3] = 255;
    }
}

// A 3 x 5 pixel font, so labels need no text support.
let CHARS = "HEAT 036";
let FONT = [23533, 31143, 11245, 29842, 0, 31599, 25230, 14831];

fn write(text: const u8[:], x: f64, y: f64, color: const u8[:]) {
    for n in 0..text.len {
        for k in 0..CHARS.len {
            if CHARS[k] == text[n] {
                for dot in 15 {
                    if (FONT[k] / (1 << (14 - dot))) % 2 == 1 {
                        rect(x + n * 4 + (dot % 3), y + (dot / 3), 1, 1, color);
                    }
                }
            }
        }
    }
}

// The key: the 37 heats from 0 to 36 as a strip of cells, in the colour they are drawn with.
fn draw_key(raw: bool) {
    for y in 2..11 {
        for x in 2..44 {
            let i = (y * GW + x) * 4;
            pixels[i] = pixels[i] / 4;
            pixels[i + 1] = pixels[i + 1] / 4;
            pixels[i + 2] = pixels[i + 2] / 4;
        }
    }
    for h in 37 {
        for y in 4..6 {
            let i = (y * GW + 4 + h) * 4;
            if raw {
                let v = (h * 255 / TOP) as u8;
                pixels[i] = v;
                pixels[i + 1] = v;
                pixels[i + 2] = v;
            } else {
                pixels[i] = palette[h * 3];
                pixels[i + 1] = palette[h * 3 + 1];
                pixels[i + 2] = palette[h * 3 + 2];
            }
        }
    }
}

export "doom-fire" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if palette[3] == 0 { make_palette(); }
    let cool = number_control("cool", 1.3);
    let wind = number_control("wind", 0);
    let raw = toggle("raw");
    let target = floor((time % LOOP) * RATE) as i64;
    let patches = toggle("patches");
    if done < 0 || target < done || patches != lit_patches { light(patches); }
    lit_patches = patches;
    while done < target {
        burn(cool, wind);
        done += 1;
    }
    colour(raw);
    draw_key(raw);
    save();
    scale(160.0 / GW, 160.0 / GW);
    pixel_buffer(pixels[..], GW, GH);
    restore();
    write("0", 5, 9, "#c8cce8");
    write("HEAT", 19, 9, "#c8cce8");
    write("36", 44, 9, "#c8cce8");
}
