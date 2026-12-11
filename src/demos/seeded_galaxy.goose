namespace seeded_galaxy_lesson;
import stage;
import std;
import math;

// Nothing about the galaxy is stored. Every star is worked out from two numbers: the seed and the
// star's index. The same two numbers always give the same star, so you can ask for any star you like.

let STARS = 256;
let TAU = 6.2831853;
let TRIP = 18.0; // one flight to a star lasts this many seconds

// A random number generator in a few lines. `rs` is its whole memory.
var rs = 0;

fn mix(a: i64) -> i64 {
    var x = a & 0xFFFFFFFF;
    x = ((x ^ (x >> 16)) * 0x45D9F3B) & 0xFFFFFFFF;
    x = ((x ^ (x >> 15)) * 0x2C1B3C6D) & 0xFFFFFFFF;
    return x ^ (x >> 16);
}

// Start the sequence from the seed and the star's index.
fn begin(seed: i64, index: i64) { rs = mix(seed * 65599 + index * 40503 + 17); }

// Each call gives the next number of the sequence, between 0 and 1.
fn next() -> f64 {
    rs = mix(rs + 0x9E3779B9);
    return (rs & 0xFFFFFF) / 16777216.0;
}

struct Star { x: f64 = 0, y: f64 = 0, size: f64 = 1, kind: i64 = 0, tech: i64 = 0, parts: i64 = 2, a: i64 = 0, b: i64 = 0, c: i64 = 0 }

// Everything about one star, in a fixed order of draws from the sequence.
fn star(seed: i64, index: i64) -> Star {
    // The galaxy's own shape also comes from the seed: how many arms, and how tightly they wind.
    let arms = 2 + mix(seed) % 3;
    let twist = 2.2 + (mix(seed + 99) % 100) / 40.0;
    begin(seed, index);
    var r = 0.0;
    var a = 0.0;
    if next() < 0.2 {
        r = next() * 0.28;       // a round bulge in the middle
        a = next() * TAU;
    } else {
        r = sqrt(next()) * 0.96;
        a = floor(next() * arms) * TAU / arms + r * twist + (next() - 0.5) * (1.9 - r);
    }
    var s = Star {};
    s.x = cos(a) * r * 100;
    s.y = sin(a) * r * 58;
    s.size = 0.6 + next() * 0.9;
    s.kind = floor(next() * 6) as i64;
    s.tech = 1 + floor(next() * 12) as i64;
    s.parts = 2 + floor(next() * 2) as i64;
    s.a = floor(next() * 18) as i64;
    s.b = floor(next() * 18) as i64;
    s.c = floor(next() * 18) as i64;
    return s;
}

// My own table of syllables. A name is two or three of them glued together.
let SYL = ["ka", "ve", "lu", "dor", "mi", "sa", "tho", "ri", "en", "quo", "za", "bel", "nar", "ix", "om", "ul", "ta", "pe"];
var name: u8[>..] = [];

fn make_name(s: Star) {
    name.clear();
    name.append(SYL[s.a]);
    name.append(SYL[s.b]);
    if s.parts == 3 { name.append(SYL[s.c]); }
    name[0] = (name[0] - 32) as u8;
}

let KIND = ["Farming", "Mining", "Trade hub", "Factories", "Pirate nest", "Research"];
let TINT = ["#7ee08a", "#e0a35c", "#ffd447", "#9aa6c8", "#ff5d6c", "#6fd0ff"];

export "seeded-galaxy" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let seed = number_control("seed", 1984) as i64;
    let names = toggle("names");
    let fly = toggle("fly");
    draw_image("bg/cosmos.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.54)");

    // The camera is a plain function of time, so scrubbing the timeline just works.
    let trip = floor(time / TRIP) as i64;
    let p = (time % TRIP) / TRIP;
    var zoom = 1.0;
    var cx = 0.0;
    var cy = 0.0;
    let target = star(seed, mix(seed + trip * 7) % STARS);
    if fly {
        var k = 0.0;
        if p > 0.18 && p < 0.9 {
            k = if p < 0.4 { ease_in_out((p - 0.18) / 0.22) } else if p < 0.74 { 1.0 } else { 1.0 - ease_in_out((p - 0.74) / 0.16) };
        }
        zoom = 1.0 + 5.0 * k;
        cx = target.x * k;
        cy = target.y * k;
    }
    let scale = 0.72 * zoom;

    // A faint glow where the stars are thick.
    additive(true);
    opacity(0.10);
    ell(80 - cx * scale, 50 - cy * scale, 62 * zoom, 38 * zoom, "#2a2470");
    ell(80 - cx * scale, 50 - cy * scale, 26 * zoom, 16 * zoom, "#5a4090");
    opacity(1.0);

    // Ask for every star in turn. None of them is kept.
    var best = -1;
    var best_d = 6.0;
    for i in STARS {
        let s = star(seed, i);
        let sx = 80 + (s.x - cx) * scale;
        let sy = 50 + (s.y - cy) * scale;
        if sx < -4 || sx > 164 || sy < -4 || sy > 104 { continue; }
        let r = s.size * (0.55 + 0.3 * zoom);
        opacity(0.14);
        ell(sx, sy, r * 2.3, r * 2.3, TINT[s.kind]);
        opacity(1.0);
        ell(sx, sy, r, r, TINT[s.kind]);
        ell(sx, sy, r * 0.45, r * 0.45, "#ffffff");
        if hover {
            let d = hypot(px - sx, py - sy);
            if d < best_d { best_d = d; best = i; }
        }
    }
    additive(false);

    if !names {
        label("seed", 4, 4, "#8d93b8", 4.0);
        label_number(seed, 0, 17, 4, "#f3f4ff", 4.0);
        return;
    }

    // The card: the pointer's star if there is one, otherwise the star the camera flies to.
    var pick = best;
    if pick < 0 && fly { pick = mix(seed + trip * 7) % STARS; }

    // Names appear once you are close enough to read them.
    if zoom > 2.2 {
        for i in STARS {
            let s = star(seed, i);
            let sx = 80 + (s.x - cx) * scale;
            let sy = 50 + (s.y - cy) * scale;
            if sx < 8 || sx > 140 || sy < 6 || sy > 94 || s.size < 1.0 || i == pick { continue; }
            make_name(s);
            label(name[..], sx + 2.5, sy - 2.0, "#b9bfe6", 3.4);
        }
    }

    if pick >= 0 {
        // The card.
        let s = star(seed, pick);
        let sx = 80 + (s.x - cx) * scale;
        let sy = 50 + (s.y - cy) * scale;
        ring(sx, sy, s.size * (0.55 + 0.3 * zoom) + 2.5, "#ffffff");
        rect(4, 66, 62, 30, "#0c0e22");
        box(4, 66, 62, 30, "#2c3157");
        make_name(s);
        label(name[..], 8, 69, "#ffffff", 6.5);
        label(KIND[s.kind], 8, 78, TINT[s.kind], 4.5);
        label("tech", 8, 85, "#8d93b8", 4.0);
        label_number(s.tech, 0, 20, 85, "#f3f4ff", 4.0);
        label("star", 8, 90, "#8d93b8", 4.0);
        label_number(pick, 0, 20, 90, "#f3f4ff", 4.0);
        label("seed", 33, 90, "#8d93b8", 4.0);
        label_number(seed, 0, 46, 90, "#f3f4ff", 4.0);
    }

    label("seed", 4, 4, "#8d93b8", 4.0);
    label_number(seed, 0, 17, 4, "#f3f4ff", 4.0);
    label("256 stars, 0 stored", 156, 4, "#8d93b8", 4.0, 2.0);
}
