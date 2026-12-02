namespace shockwave_lesson;
import stage;
import std;
import math;

var scene: u8[64000] = [0;64000];
var pixels: u8[64000] = [0;64000];

let EVERY = 2.2;    // seconds between blasts
let LIFE = 2.0;     // seconds a ring takes to fade out
let REACH = 115.0;  // radius in pixels when it has faded

// Where the blasts go off while nobody is pointing: by the firs, the lantern, then out on the meadow.
let SPOTS = [[100.0, 74.0], [44.0, 80.0], [76.0, 64.0]];

struct Blast { start: f64 = -99, x: f64 = 0, y: f64 = 0 }
var current = Blast {};
var pointing = false;

// While nobody points, blasts go off on a fixed beat at the spots above.
// Pointing sets one off at once under the pointer, then another every EVERY seconds.
fn blast_at(time: f64, px: f64, py: f64, hover: bool) -> Blast {
    if !hover {
        let k = floor(time / EVERY);
        let spot = SPOTS[(k as i64) % 3];
        current = Blast { k * EVERY, spot[0], spot[1] };
    } else if !pointing || time < current.start || time - current.start >= EVERY {
        current = Blast { time, px, py };
    }
    pointing = hover;
    return current;
}

fn paint_scene() {
    buffer_start(160, 100, 1);
    artwork("valley");
    draw_prop("fir", 112, 22, 40, 58);
    draw_prop("fir", 134, 34, 30, 44);
    draw_prop("lantern", 20, 62, 9, 18);
    actor(70, 88, STAND, 2);
    buffer_end();
    read_buffer(scene[..]);
}

// Read the painted scene between pixels, so a fractional push slides smoothly.
fn sample(x: f64, y: f64, c: i64) -> f64 {
    let fx = clamp(x, 0.0, 158.999);
    let fy = clamp(y, 0.0, 98.999);
    let x0 = floor(fx) as i64;
    let y0 = floor(fy) as i64;
    let tx = fx - x0;
    let ty = fy - y0;
    let i = (y0 * 160 + x0) * 4 + c;
    let top = mix_value(scene[i], scene[i + 4], tx);
    let bottom = mix_value(scene[i + 640], scene[i + 644], tx);
    return mix_value(top, bottom, ty);
}

// 1 on the wavefront, falling smoothly to 0 one ring width either side of it.
fn ring_profile(u: f64) -> f64 {
    if abs(u) >= 1 { return 0.0; }
    let s = 1 - u * u;
    return s * s;
}

export "shockwave" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let strength = number_control("strength", 4);
    let width = number_control("width", 8);
    paint_scene();
    let b = blast_at(time, px, py, hover);
    let t = (time - b.start) / LIFE;
    let fade = max(0.0, 1 - t);
    let radius = REACH * (1 - pow(fade, 1.5));
    let flash = max(0.0, 1 - t * 6);
    for y in 100 {
        for x in 160 {
            let ox = x - b.x;
            let oy = y - b.y;
            let d = max(hypot(ox, oy), 0.001);
            // The shockwave: near the ring, read from a point closer to the centre, so whatever
            // was there appears pushed outward. (No push right at the centre, which has no "outward".)
            let push = strength * fade * ring_profile((d - radius) / width) * min(1.0, d / 6);
            let sx = ox / d * push;
            let sy = oy / d * push;
            // Red is pushed a little further than blue, splitting the colours at the rim,
            // and the squeezed leading edge catches a thin line of light.
            let rim = 1 + 0.1 * strength * fade * ring_profile((d - radius - 0.55 * width) / (0.3 * width + 1))
                      + 0.25 * flash;
            let glow = 300 * flash * exp(-d * d / 120);
            put_rgb(pixels[..], x, y,
                sample(x - sx * 1.2, y - sy * 1.2, 0) * rim + glow,
                sample(x - sx, y - sy, 1) * rim + glow * 0.85,
                sample(x - sx * 0.8, y - sy * 0.8, 2) * rim + glow * 0.6);
        }
    }
    pixel_buffer(pixels[..], 160, 100);
}
