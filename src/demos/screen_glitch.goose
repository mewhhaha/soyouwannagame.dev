namespace screen_glitch_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A screen glitch is the finished picture read back wrongly. For every pixel, change WHERE it
// looks before it samples the scene:
//   1. Bands: cut the screen into rows of random height and slide some of them sideways.
//   2. Blocks: cut it into a grid and move a few cells to another place.
//   3. Repeated rows: some bands read one row over and over, which smears it into streaks.
//   4. Colour split: read red, green and blue from slightly different places.
// The pattern is picked from a random number that changes about 18 times a second, and the whole
// thing is only switched on for a short burst every couple of seconds.
// The scene is drawn by a function, so the shader can read it again at any place it likes.

let GLITCH = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 view;   // time, intensity, on a timer, colour split
        vec4 opts;   // repeated rows
    };

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }
    float disc(vec2 p, vec2 c, float r) { return 1.0 - smoothstep(r - 0.002, r + 0.002, length(p - c)); }
    float rounded_box(vec2 p, vec2 c, vec2 half_size, float r) {
        vec2 d = abs(p - c) - half_size + r;
        return 1.0 - smoothstep(-0.002, 0.002, length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r);
    }

    // The picture: a dusk city with a striped sun, lit windows and a figure standing in front.
    vec3 scene(vec2 p, float time) {
        vec2 a = (p - 0.5) * vec2(1.6, 1.0);
        vec3 col = mix(vec3(0.12, 0.05, 0.3), vec3(1.0, 0.45, 0.35), pow(p.y, 1.6));
        // The sun, with dark slits cut across its lower half.
        float sun = disc(a, vec2(0.0, 0.02), 0.27);
        float slits = a.y > 0.02 ? step(0.45, fract(a.y * 26.0 - time * 0.2)) : 1.0;
        col = mix(col, mix(vec3(1.0, 0.85, 0.3), vec3(1.0, 0.3, 0.5), clamp((a.y + 0.25) * 1.8, 0.0, 1.0)), sun * slits);
        // Two rows of buildings. The far row is purple, the near row nearly black.
        for (int layer = 0; layer < 2; layer++) {
            float count = layer == 0 ? 9.0 : 6.0;
            float id = floor(p.x * count + float(layer) * 0.5);
            float h = (layer == 0 ? 0.3 : 0.2) + (layer == 0 ? 0.3 : 0.28) * hash(vec2(id, float(layer) * 7.0));
            if (p.y > 1.0 - h) {
                vec3 wall = layer == 0 ? vec3(0.17, 0.06, 0.3) : vec3(0.03, 0.03, 0.09);
                vec2 w = vec2(p.x * count * 5.0 + float(layer) * 2.5, (p.y - (1.0 - h)) * 40.0);
                vec2 cell = floor(w);
                float lit = step(layer == 0 ? 0.7 : 0.55, hash(cell + float(layer) * 40.0 + floor(time * 0.5) * 0.0));
                float pane = step(abs(fract(w.x) - 0.5), 0.28) * step(abs(fract(w.y) - 0.5), 0.28);
                vec3 glass = hash(cell + 9.0) > 0.5 ? vec3(0.2, 0.9, 1.0) : vec3(1.0, 0.85, 0.3);
                col = wall + glass * lit * pane * (layer == 0 ? 0.55 : 1.0);
                // A bright edge on the left side of each building.
                col += vec3(1.0, 0.5, 0.6) * 0.5 * (1.0 - smoothstep(0.0, 0.004, fract(p.x * count + float(layer) * 0.5)));
            }
        }
        // A strip of road with a neon line.
        if (p.y > 0.9) col = mix(vec3(0.02, 0.02, 0.06), vec3(0.1, 0.9, 1.0), (1.0 - smoothstep(0.0, 0.004, abs(p.y - 0.93))));
        // The figure: body, head and a slowly turning ring, in front of the sun.
        float bob = 0.005 * sin(time * 1.5);
        float body = rounded_box(a, vec2(0.0, 0.2 + bob), vec2(0.045, 0.13), 0.04);
        float head = disc(a, vec2(0.0, 0.04 + bob), 0.04);
        float ring = (1.0 - smoothstep(0.0, 0.004, abs(length((a - vec2(0.0, 0.04 + bob)) * vec2(1.0, 2.6)) - 0.09)));
        col = mix(col, vec3(0.95, 0.95, 1.0), max(body, head));
        col = mix(col, vec3(1.0, 0.6, 0.15), ring * 0.9);
        return col;
    }

    void main() {
        float time = view.x;
        float amount = view.y;
        // The burst: strong for the first part of each cycle, then clean until the next one.
        float cycle = mod(time, 2.6);
        float burst = view.z > 0.5 ? 1.0 - smoothstep(0.5, 0.7, cycle) : 1.0;
        // A short second flicker just before the next burst warns that it is coming.
        if (view.z > 0.5) burst = max(burst, (1.0 - smoothstep(0.0, 0.1, abs(cycle - 2.3))) * 0.5);
        float power = amount * burst;
        float seed = floor(time * 18.0);

        vec2 p = uv;
        float split = 0.0;
        if (power > 0.001) {
            // 1. Bands: rows of random height. A band is hit when its own random number is high enough.
            float bands = floor(mix(6.0, 24.0, hash(vec2(seed, 1.0))));
            float band = floor(p.y * bands);
            float roll = hash(vec2(band, seed));
            if (roll > 1.0 - 0.45 * power) {
                p.x += (hash(vec2(band, seed + 3.0)) - 0.5) * 0.5 * power;
            }
            // Thin bands too, for a finer tear.
            float thin = floor(p.y * 90.0);
            if (hash(vec2(thin, seed + 5.0)) > 1.0 - 0.12 * power) {
                p.x += (hash(vec2(thin, seed + 6.0)) - 0.5) * 0.15 * power;
            }
            // 2. Blocks: a few cells of a grid are moved somewhere else.
            vec2 block = floor(p * vec2(10.0, 7.0));
            float pick = hash(block + seed * 7.0);
            if (pick > 1.0 - 0.16 * power) {
                p += (vec2(hash(block + seed), hash(block + seed + 2.0)) - 0.5) * vec2(0.35, 0.2) * power;
            }
            // 3. Repeated rows: some bands read the same row for their whole height.
            if (opts.x > 0.5) {
                float rows = 18.0;
                float strip = floor(uv.y * rows);
                if (hash(vec2(strip, seed + 11.0)) > 1.0 - 0.18 * power) {
                    p.y = (strip + 0.1) / rows;
                }
            }
            split = view.w * 0.03 * power * (0.4 + hash(vec2(seed, 9.0)));
        }
        p.x = fract(p.x);
        p.y = clamp(p.y, 0.0, 1.0);

        // 4. Colour split: each colour is read from a different place along x.
        vec3 col = vec3(scene(p + vec2(split, 0.0), time).r, scene(p, time).g, scene(p - vec2(split, 0.0), time).b);
        // Now and then a band is flipped to its negative.
        if (power > 0.001) {
            float flip_band = floor(uv.y * 14.0);
            if (hash(vec2(flip_band, seed + 21.0)) > 1.0 - 0.07 * power) col = 1.0 - col;
        }
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { view: float4, opts: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

fn flag(name: const u8[:]) -> f32 {
    return if toggle(name) { 1.0 } else { 0.0 };
}

export "screen-glitch" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(GLITCH);
        built = true;
    }
    fill_screen(effect, Numbers {
        float4 { time as f32, number_control("intensity", 0.8) as f32, flag("timer"), flag("split") },
        float4 { flag("rows"), 0.0, 0.0, 0.0 },
    });
}
