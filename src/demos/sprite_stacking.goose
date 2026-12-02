namespace sprite_stacking_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];
var covered: bool[16000] = [false;16000];

// Seven flat drawings of the car seen from above, one per height band. The front is on the right.
// k tyre, g bumper, d underside, r paint, w stripe, l tail light, y headlight, b glass, s seats.
let WHEELS = ["..kk.....kk...", "..kk.....kk...", "..............", "..............",
              "..............", "..............", "..kk.....kk...", "..kk.....kk..."];
let CHASSIS = ["..kk.....kk...", "gddddddddddddg", "gddddddddddddg", "gddddddddddddg",
               "gddddddddddddg", "gddddddddddddg", "gddddddddddddg", "..kk.....kk..."];
let BODY = [".rrrrrrrrrrrr.", "lrrrrrrrrrrrry", "rrrrrrrrrrrrrr", "rrrrrrrrrrrrrr",
            "rrrrrrrrrrrrrr", "rrrrrrrrrrrrrr", "lrrrrrrrrrrrry", ".rrrrrrrrrrrr."];
let HOOD = [".rrrrrrrrrrrr.", "lrrrrrrrrrrrry", "rrrrrrrrrrrrrr", "wwwwwwwwwwwwww",
            "wwwwwwwwwwwwww", "rrrrrrrrrrrrrr", "lrrrrrrrrrrrry", ".rrrrrrrrrrrr."];
let CABIN = ["..............", "...rbbbbbbbr..", "...bssssssbb..", "...bssssssbb..",
             "...bssssssbb..", "...bssssssbb..", "...rbbbbbbbr..", ".............."];
let CABIN_TOP = ["..............", "..............", "....bbbbbbb...", "....bsssssb...",
                 "....bsssssb...", "....bbbbbbb...", "..............", ".............."];
let ROOF = ["..............", "..............", "....rrrrrr....", "....wwwwww....",
            "....wwwwww....", "....rrrrrr....", "..............", ".............."];
let SLICES = 12;
let SIZE = 2.5;   // screen pixels per slice pixel

// Which drawing each slice uses, from the ground up.
fn slice(i: i64) -> const u8[:][8] {
    return match i { 0, 1 => WHEELS, 2 => CHASSIS, 3..6 => BODY, 6 => HOOD, 7, 8 => CABIN, 9 => CABIN_TOP, _ => ROOF };
}

fn paint(c: u8) -> f64[3] {
    return match c {
        'k' => [34.0, 32.0, 40.0], 'g' => [190.0, 194.0, 206.0], 'd' => [120.0, 32.0, 48.0],
        'r' => [226.0, 62.0, 74.0], 'l' => [255.0, 60.0, 70.0], 'y' => [255.0, 236.0, 150.0],
        'b' => [110.0, 196.0, 236.0], 's' => [60.0, 52.0, 70.0], _ => [246.0, 240.0, 228.0],
    };
}

// The car follows a figure of eight, so it turns both ways. Pointing parks it and steers by hand.
fn car_at(time: f64, px: f64, hover: bool) -> f64[3] {
    if hover { return [80.0, 56.0, (px / 160 - 0.5) * 2 * PI]; }
    let t = time * 0.55;
    return [80 + 50 * sin(t), 56 + 18 * sin(2 * t), atan2(36 * cos(2 * t), 50 * cos(t))];
}

fn darken(x: i64, y: i64, amount: f64) {
    guard x >= 0 && x < 160 && y >= 0 && y < 100 else { return; }
    let i = (y * 160 + x) * 4;
    for c in 3 { pixels[i + c] = (pixels[i + c] * (1 - amount)) as u8; }
}

// Ground, tyre tracks from the last second of driving, and a soft shadow under the car.
fn paint_ground(time: f64, car: f64[3], hover: bool) {
    for y in 100 {
        for x in 160 {
            let rgb = texel(x, y);
            let dx = x - car[0] - 2;
            let dy = y - car[1] - 3;
            let u = (dx * cos(car[2]) + dy * sin(car[2])) / 18;
            let v = (-dx * sin(car[2]) + dy * cos(car[2])) / 11;
            let shade = 1 - 0.55 * clamp(2.4 - 2 * sqrt(u * u + v * v), 0.0, 1.0);
            put_rgb(pixels[..], x, y, rgb[0] * shade, rgb[1] * shade, rgb[2] * shade);
        }
    }
    guard !hover else { return; }
    for k in 4..50 {
        let past = car_at(time - k * 0.025, 0, false);
        for side in [-7.0, 7.0] {
            darken((past[0] - 11 * cos(past[2]) - side * sin(past[2])) as i64,
                   (past[1] - 11 * sin(past[2]) + side * cos(past[2])) as i64, 0.25 * (1 - k / 50.0));
        }
    }
}

export "sprite-stacking" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    load_texture("clearing");
    let spacing = number_control("spacing", 1);
    let car = car_at(time, px, hover);
    let c = cos(car[2]);
    let s = sin(car[2]);
    paint_ground(time, car, hover);
    for &k in covered { k = false; }
    // Sprite stacking: draw every slice turned to the heading, each one `spacing` pixels
    // higher than the one below. Each screen pixel is turned back into the slice's own grid.
    for i in SLICES {
        let grid = slice(i);
        let lift = i * spacing;
        let light = 0.6 + 0.4 * i / (SLICES - 1);
        for y in max(0, (car[1] - lift - 20) as i64)..min(100, (car[1] - lift + 20) as i64) {
            for x in max(0, (car[0] - 20) as i64)..min(160, (car[0] + 20) as i64) {
                let dx = (x + 0.5 - car[0]) / SIZE;
                let dy = (y + 0.5 - car[1] + lift) / SIZE;
                let u = floor(dx * c + dy * s + 7) as i64;
                let v = floor(-dx * s + dy * c + 4) as i64;
                guard u >= 0 && u < 14 && v >= 0 && v < 8 else { continue; }
                let cell = grid[v][u];
                guard cell != '.' else { continue; }
                let rgb = paint(cell);
                put_rgb(pixels[..], x, y, rgb[0] * light, rgb[1] * light, rgb[2] * light);
                covered[y * 160 + x] = true;
            }
        }
    }
    // A dark outline wherever the car meets the ground keeps it readable on the grass.
    for y in 1..99 {
        for x in 1..159 {
            let i = y * 160 + x;
            if !covered[i] && (covered[i - 1] || covered[i + 1] || covered[i - 160] || covered[i + 160]) {
                darken(x, y, 0.6);
            }
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
