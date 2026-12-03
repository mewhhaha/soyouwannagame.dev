namespace battle_transition_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A screen wipe that is just one grey-scale image and one number.
// Every pixel has a value from 0 (dark) to 1 (light) in the gradient image. The wipe has a
// threshold that rises from 0 to 1. A pixel is black once the threshold passes its value.
// So the shape of the gradient decides the order in which the screen goes black, and the
// threshold decides how far along the wipe is. A new look is just a new gradient.

let WIPE = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 wipe;   // threshold, pattern 0 to 3, block size in pixels, show gradient
    };
    const float TAU = 6.2831853;

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }
    float noise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
                   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
    }
    float cover(float d) { return 1.0 - smoothstep(-0.002, 0.002, d); }

    // ---------- the picture being wiped away: a meadow, and two creatures about to fight ----------
    vec3 creature(vec3 col, vec2 p, vec2 at, float size, vec3 body, vec3 belly, float flip) {
        vec2 q = (p - at) / size;
        // Shadow, body, belly, ears and eyes.
        col = mix(col, col * 0.7, cover(length((q - vec2(0.0, 0.95)) / vec2(1.0, 0.25)) - 1.0) * 0.8);
        col = mix(col, body, cover(length(q / vec2(1.0, 0.9)) - 1.0));
        col = mix(col, body, cover(length((q - vec2(-0.7, -0.8)) / vec2(0.28, 0.5)) - 1.0));
        col = mix(col, body, cover(length((q - vec2(0.7, -0.8)) / vec2(0.28, 0.5)) - 1.0));
        col = mix(col, belly, cover(length((q - vec2(0.0, 0.3)) / vec2(0.6, 0.5)) - 1.0));
        col = mix(col, vec3(1.0), cover(length(q - vec2(flip * 0.1 - 0.35, -0.2)) - 0.2));
        col = mix(col, vec3(1.0), cover(length(q - vec2(flip * 0.1 + 0.35, -0.2)) - 0.2));
        col = mix(col, vec3(0.1, 0.1, 0.18), cover(length(q - vec2(flip * 0.2 - 0.33, -0.2)) - 0.09));
        col = mix(col, vec3(0.1, 0.1, 0.18), cover(length(q - vec2(flip * 0.2 + 0.37, -0.2)) - 0.09));
        return col;
    }
    vec3 meadow(vec2 p) {
        vec3 col = mix(vec3(0.42, 0.7, 0.95), vec3(0.85, 0.94, 1.0), smoothstep(0.0, 0.5, p.y));
        col = mix(col, vec3(1.0), smoothstep(0.62, 0.8, noise(vec2(p.x * 2.4, p.y * 7.0))) * 0.8 * (1.0 - smoothstep(0.1, 0.35, p.y)));
        col = mix(col, vec3(1.0, 0.97, 0.8), cover(length(p - vec2(1.25, 0.14)) - 0.06));
        // Two rolling hills, and the meadow in front.
        float far = 0.46 + 0.05 * sin(p.x * 3.2 + 1.0);
        col = mix(col, vec3(0.45, 0.72, 0.5), smoothstep(far - 0.002, far + 0.002, p.y));
        float near = 0.55 + 0.04 * sin(p.x * 2.4 + 4.0);
        col = mix(col, vec3(0.38, 0.72, 0.38), smoothstep(near - 0.002, near + 0.002, p.y));
        vec3 grass = mix(vec3(0.33, 0.66, 0.3), vec3(0.4, 0.74, 0.34), noise(p * vec2(30.0, 14.0)));
        col = mix(col, grass, smoothstep(0.63, 0.632, p.y));
        // A path.
        float path_x = 0.8 + 0.25 * sin(p.y * 6.0) * (p.y - 0.6);
        col = mix(col, vec3(0.88, 0.78, 0.55), (1.0 - smoothstep(0.1, 0.12, abs(p.x - path_x) / max(p.y - 0.6, 0.01) * 0.45)) * step(0.63, p.y));
        // Flowers.
        vec2 cell = floor(p * vec2(22.0, 14.0));
        vec2 f = fract(p * vec2(22.0, 14.0)) - 0.5;
        float on = step(0.8, hash(cell)) * step(0.66, p.y);
        vec3 petal = hash(cell + 3.0) < 0.5 ? vec3(1.0, 0.5, 0.65) : vec3(1.0, 0.9, 0.3);
        col = mix(col, petal, on * (1.0 - smoothstep(0.1, 0.16, length(f))));
        // Two creatures, facing each other.
        col = creature(col, p, vec2(0.5, 0.84), 0.11, vec3(0.3, 0.45, 0.85), vec3(0.8, 0.9, 1.0), 1.0);
        col = creature(col, p, vec2(1.12, 0.7), 0.085, vec3(0.9, 0.4, 0.25), vec3(1.0, 0.85, 0.6), -1.0);
        return col;
    }

    // ---------- the gradient images: 0 goes black first, 1 goes black last ----------
    float gradient(vec2 p, int pattern) {
        vec2 c = p - vec2(0.8, 0.5);
        if (pattern == 0) {
            // Spiral: black closes in from the edge, three arms turning toward the middle.
            float ring = clamp(length(c) / 1.0, 0.0, 1.0);
            float turn = fract(atan(c.y, c.x) / TAU * 3.0 + ring * 2.5);
            return 0.6 * (1.0 - ring) + 0.4 * turn;
        }
        if (pattern == 1) {
            // Bars: rows take turns going from the left and from the right.
            float row = floor(p.y * 8.0);
            float x = p.x / 1.6;
            return 0.02 + 0.96 * (mod(row, 2.0) < 1.0 ? x : 1.0 - x);
        }
        if (pattern == 2) {
            // Diamonds: each tile has a diamond growing from its middle, in a scattered order.
            vec2 cell = floor(p / 0.2);
            vec2 f = fract(p / 0.2) - 0.5;
            return 0.8 * (abs(f.x) + abs(f.y)) + 0.2 * hash(cell);
        }
        // Wipe: a slanting sweep with a ragged edge.
        return clamp(0.9 * (p.x / 1.6 * 0.75 + p.y * 0.25) + 0.1 * hash(floor(p * vec2(24.0, 14.0))), 0.0, 1.0);
    }

    void main() {
        vec2 p = vec2(uv.x * 1.6, uv.y);
        // Look the gradient up per block, so the wipe goes black in chunky squares.
        float block = wipe.z / 400.0;
        vec2 q = block > 0.003 ? (floor(p / block) + 0.5) * block : p;
        float value = gradient(q, int(wipe.y + 0.5));
        // Black once the threshold has passed this pixel's value. The short ramp only softens
        // the edge when blocks are one pixel.
        float visible = smoothstep(wipe.x, wipe.x + 0.004, value);
        vec3 col = wipe.w > 0.5 ? vec3(value) : meadow(p);
        color = vec4(col * visible, 1.0);
    }
    """);

struct Numbers { wipe: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

// The threshold over a 7 second loop: wait, close, stay black, open, wait.
fn threshold(time: f64) -> f64 {
    let t = time % 7.0;
    if t < 0.8 { return 0.0; }
    if t < 3.2 { return (t - 0.8) / 2.4; }
    if t < 4.0 { return 1.0; }
    if t < 6.2 { return 1 - (t - 4.0) / 2.2; }
    return 0.0;
}

export "battle-transition" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(WIPE);
        built = true;
    }
    // Pointing takes over: the left edge is 0, the right edge is 1.
    var level = threshold(time);
    if hover { level = clamp(px / 160, 0.0, 1.0); }
    let show = toggle("gradient");
    fill_screen(effect, Numbers {
        float4 { (level * 1.004) as f32, number_control("pattern", 0) as f32, number_control("blocks", 4) as f32, if show { 1.0 } else { 0.0 } },
    });
    if show {
        // A bar for the threshold, so the gradient can be read against it.
        rect(40, 94, 80, 2, "#00000099");
        rect(40, 94, 80 * level, 2, "#ffffff");
    }
}
