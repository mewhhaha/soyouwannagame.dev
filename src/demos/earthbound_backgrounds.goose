namespace earthbound_backgrounds_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

// Two small looping palettes. Each layer stores a colour number per pixel and the numbers
// rotate through these lists over time, like the SNES palette cycling EarthBound pairs with the waves.
let WARM = [0x2a0a4a, 0x5a1478, 0x9c1f8c, 0xe0397a, 0xff7a4a, 0xffc94a, 0xff7a4a, 0x9c1f8c];
let COOL = [0x000000, 0x000000, 0x001830, 0x004868, 0x007c98, 0x004868, 0x001830, 0x000000];

fn rgb(hex: i64) -> f64[3] {
    return [((hex >> 16) & 255) as f64, ((hex >> 8) & 255) as f64, (hex & 255) as f64];
}

// Layer 1: 32 × 32 tiles of nested diamonds, two pixels per colour number.
fn diamonds(x: i64, y: i64) -> i64 {
    let tx = x % 32 - 16;
    let ty = y % 32 - 16;
    return (abs(tx) + abs(ty)) / 2;
}

// Layer 2: a 24 × 24 checkerboard whose squares are numbered from the middle out.
fn checks(x: i64, y: i64) -> i64 {
    let tx = x % 24 - 12;
    let ty = y % 24 - 12;
    let odd = (div_euclid(x, 24) + div_euclid(y, 24)) % 2;
    return max(abs(tx), abs(ty)) / 3 + 4 * odd;
}

// The whole trick: every scanline reads its layer from a sideways-shifted position.
fn shift(y: i64, time: f64, amplitude: f64, frequency: f64, speed: f64, interlace: bool) -> i64 {
    let offset = amplitude * sin(y * frequency + time * speed);
    return (if interlace && y % 2 == 1 { -offset } else { offset }) as i64;
}

export "earthbound-backgrounds" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let amplitude = number_control("amplitude", 6);
    let frequency = number_control("frequency", 0.08);
    let interlace = toggle("interlace");
    let cycle = floor(time * 8) as i64;
    let drift = floor(time * 10) as i64;
    for y in 100 {
        // Layer 1 drifts down and waves one way; layer 2 drifts sideways and waves the other.
        let x1 = shift(y, time, amplitude, frequency, 2.0, interlace);
        let x2 = shift(y, time, -amplitude, frequency * 1.3, 1.6, interlace) + drift;
        for x in 160 {
            let warm = rgb(WARM[(diamonds(x + x1, y - drift) + cycle) % 8]);
            let cool = rgb(COOL[(checks(x + x2, y + drift / 2) - cycle) % 8]);
            // Blend the layers: the second one is added on top, so its dark slots let the first show through.
            put_rgb(pixels[..], x, y, warm[0] * 0.85 + cool[0], warm[1] * 0.85 + cool[1], warm[2] * 0.85 + cool[2]);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
    // An enemy in silhouette, bobbing in front of the background.
    actor(80, 84 + 2 * sin(time * 2.4), STAND, 3, "shade");
}
