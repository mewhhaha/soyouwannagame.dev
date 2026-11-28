namespace mode_seven_lesson;
import stage;
import std;
import math;

var pixels: u8[64000] = [0;64000];

export "mode-seven" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    load_texture("ridge");
    let steer = if hover { (px - 80) / 45 } else { sin(time * 0.45) * 0.6 };
    let horizon = number_control("horizon", 32) as i64;
    let cs = cos(steer);
    let sn = sin(steer);
    for y in 100 {
        for x in 160 {
            if y <= horizon {
                let sky = texel(x, y * 80 / horizon);
                put_rgb(pixels[..], x, y, sky[0], sky[1], sky[2]);
                continue;
            }
            let forward = 900.0 / (y - horizon);
            let side = (x - 80) * forward / 86;
            let u = side * cs + forward * sn;
            let v = forward * cs - side * sn + time * 32;
            let lane = abs(u - 9 * sin(v / 38));
            let stripe = (floor(v / 8) as i64) % 2 == 0;
            if lane < 0.45 && stripe { put_rgb(pixels[..], x, y, 235, 216, 159); }
            else if lane < 17 {
                let asphalt = 40 + 5 * sin(u * 17 + floor(v) * 3);
                put_rgb(pixels[..], x, y, asphalt, asphalt + 4, asphalt + 15);
            }
            else if lane < 20 && stripe { put_rgb(pixels[..], x, y, 255, 197, 72); }
            else { let grid = (abs(floor(u / 9) + floor(v / 9)) as i64) % 2;
                put_rgb(pixels[..], x, y, 46, 115 + grid * 27, 109); }
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
