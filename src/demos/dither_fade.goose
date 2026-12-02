namespace dither_fade_lesson;
import stage;
import std;
import math;

var layer: u8[64000] = [0;64000];
var last_x = 80.0;
var facing_left = false;

let PILLAR_X = 80.0;

// The foreground pillar is built from overlapping parts: an iron shaft with
// painted shading, a capital, a stone plinth, and a vine wound around it.
fn pillar(time: f64) {
    let x = PILLAR_X;
    rect(x - 13, 0, 26, 100, "#2c5540");
    rect(x - 13, 0, 11, 100, "#3f7454");
    rect(x - 9, 0, 2, 100, "#6db07c");
    rect(x + 5, 0, 8, 100, "#1d3a2b");
    for k in 3 { rect(x - 4 + 6 * k, 0, 1, 100, "#1d3a2b"); }
    quad(x - 13, 26, x + 13, 26, x + 20, 11, x - 20, 11, "#2c5540");
    for k in 5 {
        let lx = x - 16 + 8 * k;
        ell(lx, 17, 3.2, 6, "#4f8a5e");
        ell(lx - 1, 15, 1.2, 3.5, "#6db07c");
    }
    rect(x - 21, 7, 42, 5, "#3f7454");
    rect(x - 21, 7, 42, 1, "#6db07c");
    rect(x - 23, 2, 46, 5, "#1d3a2b");
    ell(x, 87, 16, 3.5, "#3f7454");
    rect(x - 18, 89, 36, 11, "#c8b28a");
    rect(x - 18, 89, 36, 2, "#efdcb4");
    rect(x + 8, 91, 10, 9, "#a8916c");
    // Leaves spiral down the shaft and hang past its edges.
    for i in 18 {
        let y = 22 + i * 3.6;
        let lx = x + 16 * sin(i * 0.9 + 0.4);
        save();
        translate(lx + 0.6 * sin(time * 1.3 + i), y);
        rotate(0.6 * cos(i * 0.9 + 0.4) + 0.3);
        ell(0, 0, 5.5, 2.6, if i % 3 == 0 { "#9bd06a" } else { "#5fa346" });
        ell(-1, -0.6, 3, 1, "#b9e28a");
        restore();
        if i % 4 == 1 { ell(lx + 3, y + 2, 1.7, 1.7, if i % 8 == 1 { "#ffd447" } else { "#ff769d" }); }
    }
}

// Screen-door transparency: keep a pixel of the solid layer only where its place in the
// 4×4 Bayer pattern is below the opacity. Every other pixel lets the scene show through.
fn screen_door(alpha: f64) {
    for y in 100 {
        for x in 160 {
            let a = 4 * (160 * y + x) + 3;
            layer[a] = if layer[a] > 127 && bayer_threshold(x, y) < alpha { 255 } else { 0 };
        }
    }
}

export "dither-fade" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let dither = toggle("dither");
    artwork("hall");
    // Walk the monkey across the hall, behind the pillar.
    let walker = 18 + (px / 160) * 124;
    if hover {
        if abs(walker - last_x) > 0.05 { facing_left = walker < last_x; }
    } else {
        facing_left = sin(time * 0.7) > 0;
    }
    let moving = !hover || abs(walker - last_x) > 0.05;
    last_x = walker;
    opacity(0.3);
    ell(walker, 83, 9, 2.2, "#4a2f1c");
    opacity(1);
    actor(walker, 83, if moving { walk(time) } else { STAND }, 2.2, "base", "runner", facing_left);
    // Fade the pillar as it covers more of the player: down to 20% when fully in front.
    let cover = clamp((27 - abs(walker - PILLAR_X)) / 19, 0.0, 1.0);
    let alpha = 1 - 0.8 * cover * cover * (3 - 2 * cover);
    if dither {
        // Draw the pillar solid into an offscreen layer, punch holes in it, then show it.
        buffer_start(160, 100, 1);
        pillar(time);
        buffer_end();
        read_buffer(layer[..]);
        screen_door(alpha);
        pixel_buffer(layer[..], 160, 100);
    } else {
        // Real transparency blends every part separately, so overlaps add up.
        opacity(alpha);
        pillar(time);
        opacity(1);
    }
}
