namespace water_reflection_lesson;
import stage;
import std;
import math;

// The scene is drawn offscreen at twice the stage resolution so the water can copy its rows.
let BW = 320;
let BH = 200;
var scene: u8[256000] = [0; 256000];
var water: u8[256000] = [0; 256000];

let SHORE = 62.0;   // the waterline, in stage pixels
let LOOP = 8.0;

// A lantern at (x, y): a warm pool of light, the lantern itself, and a bright flame.
fn lantern(x: f64, y: f64, flicker: f64) {
    additive(true);
    opacity(0.2);
    for k in 3 {
        glow(x + 2.5, y + 6, (10 + 11 * k) * flicker, 255, 150, 60);
    }
    additive(false);
    opacity(1);
    draw_prop("lantern", x, y, 5, 9);
    additive(true);
    opacity(0.7);
    glow(x + 2.5, y + 5.5, 3 * flicker, 255, 230, 150);
    opacity(1);
    additive(false);
}

fn fireflies(t: f64) {
    additive(true);
    for k in 7 {
        let x = (23 * k + 9 * t + 6 * sin(t * 0.9 + k)) % 170 - 5;
        let y = SHORE - 8 - 10 * abs(sin(k * 1.7)) + 3 * sin(t * 1.3 + k * 2.1);
        opacity(0.3 + 0.3 * sin(t * 3 + k * 1.9));
        glow(x, y, 1.6, 255, 230, 120);
    }
    opacity(1);
    additive(false);
}

// Everything above the waterline: dusk over the ridge, firs on the bank, and a lantern bearer.
fn scenery(t: f64) {
    artwork("ridge");
    for i in 7 {
        tree(6 + 25 * i + 7 * sin(i * 2.7), SHORE - 1.5, 1.35 + 0.6 * abs(sin(i * 1.9)));
    }
    ledge(0, SHORE - 3, 160, 3);
    let x = -12 + 184 * t / LOOP;
    actor(x, SHORE - 2, walk(t * 0.8), 2, "base", "runner");
    // Dusk: everything sinks towards deep blue, so the lantern carries the picture.
    opacity(0.45);
    rect(0, 0, 160, 100, "#0c1030");
    rect(0, SHORE - 3, 160, 3, "#0c1030");
    opacity(1);
    lantern(x + 8, SHORE - 18 + abs(sin(t * 6.4)), 1 + 0.08 * sin(t * 23) + 0.05 * sin(t * 37));
    fireflies(t);
}

// The reflection. A water row `depth` pixels below the shore copies the row `depth` pixels above it,
// shifted sideways by a drifting sine wave. Rows further from the shore wobble more.
fn ripple_offset(depth: f64, time: f64, ripple: f64) -> f64 {
    let wobble = ripple * (0.35 + depth / 38);
    return wobble * sin(depth * 0.45 - time * 2.4) + 0.4 * wobble * sin(depth * 1.3 + time * 3.1);
}

export "water-reflection" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let t = time % LOOP;
    let ripple = number_control("ripple", 1.5);
    let tint = number_control("tint", 0.35);

    scenery(t);
    buffer_start(BW, BH, 2);
    scenery(t);
    buffer_end();
    read_buffer(scene[..]);

    let shore = (SHORE * 2) as i64;
    for y in BH {
        for x in BW {
            let i = 4 * (y * BW + x);
            if y < shore {
                water[i + 3] = 0;
                continue;
            }
            let depth = (y - shore) / 2.0;
            let sx = clamp(x + (2 * ripple_offset(depth, time, ripple)) as i64, 0, BW - 1);
            let sy = clamp(shore - 1 - (y - shore), 0, BH - 1);
            let j = 4 * (sy * BW + sx);
            // Darker and bluer with depth, by the tint amount. Wave faces tilted to the sky shine a little.
            let deep = tint * (0.6 + 0.4 * depth / 38);
            let shine = 1 + 0.05 * ripple * cos(depth * 0.45 - time * 2.4);
            water[i] = clamp(mix_value(scene[j] as f64, 8.0, deep) * shine, 0.0, 255.0) as u8;
            water[i + 1] = clamp(mix_value(scene[j + 1] as f64, 22.0, deep) * shine, 0.0, 255.0) as u8;
            water[i + 2] = clamp(mix_value(scene[j + 2] as f64, 52.0, deep) * shine, 0.0, 255.0) as u8;
            water[i + 3] = 255;
        }
    }
    save();
    scale(0.5, 0.5);
    pixel_buffer(water[..], BW, BH);
    restore();
}
