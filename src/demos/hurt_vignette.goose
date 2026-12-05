namespace hurt_vignette_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Show damage on the picture itself, not in a health bar. The lower the health, the more of the
// screen edge turns red, the more the colour drains out of the middle, and the faster a heartbeat
// pulses it. A hit adds a short kick on top that fades as you recover. The scene below is just
// something colourful to drain: the effect is the last few lines of main().

let HURT = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 view;   // time, health (0 to 1), desaturate on, pulse on
    };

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
    float disc(vec2 p, float r) { return 1.0 - smoothstep(r - 0.003, r + 0.003, length(p)); }

    // A bright, colourful meadow: sky, clouds, two hills, a path, flowers and two crates.
    vec3 scene(vec2 p, float time) {
        vec3 col = mix(vec3(0.35, 0.65, 1.0), vec3(0.8, 0.92, 1.0), p.y * 1.4);
        col += vec3(1.0, 0.9, 0.6) * disc(p * vec2(1.6, 1.0) - vec2(0.45, 0.2), 0.07);
        float cloud = smoothstep(0.55, 0.8, noise(vec2(p.x * 3.0 - time * 0.05, p.y * 7.0)) * 0.6
            + noise(vec2(p.x * 7.0 - time * 0.08, p.y * 14.0)) * 0.4) * (1.0 - smoothstep(0.1, 0.45, p.y));
        col = mix(col, vec3(1.0), cloud * 0.85);
        float far_hill = 0.5 + 0.05 * sin(p.x * 5.0 + 1.0) + 0.02 * sin(p.x * 13.0);
        float near_hill = 0.58 + 0.04 * sin(p.x * 3.3 + 4.0) + 0.015 * sin(p.x * 9.0);
        if (p.y > far_hill) col = vec3(0.1, 0.5, 0.7);
        if (p.y > near_hill) col = vec3(0.2, 0.75, 0.25);
        if (p.y > 0.66) {
            // The meadow, laid out in perspective: the further down the screen, the closer.
            float depth = 1.0 / (p.y - 0.62);
            vec2 g = vec2((p.x - 0.5) * depth * 3.0, depth * 1.1);
            col = mix(vec3(0.25, 0.85, 0.2), vec3(0.1, 0.62, 0.2), noise(g * 1.5));
            // A winding path.
            float bend = 0.5 + 0.08 * sin(depth * 0.7);
            float on_path = 1.0 - smoothstep(0.7, 0.8, abs(p.x - bend) * depth * 2.0 * 0.5 / (0.3 + 0.1 * depth * 0.2));
            col = mix(col, vec3(0.85, 0.6, 0.35), on_path * 0.9);
            // Flowers: one random cell in five holds one, in a bright colour.
            vec2 cell = floor(g * 1.0);
            float roll = hash(cell);
            vec2 centre = (fract(g) - 0.5) + vec2(sin(time * 1.5 + roll * 20.0) * 0.08, 0.0);
            float r = 0.2 + 0.1 * hash(cell + 3.0);
            float flower = (roll > 0.8 ? 1.0 : 0.0) * (1.0 - smoothstep(r - 0.04, r, length(centre))) * (1.0 - on_path);
            vec3 petals = roll > 0.95 ? vec3(1.0, 0.25, 0.3) : (roll > 0.9 ? vec3(1.0, 0.85, 0.2) : (roll > 0.85 ? vec3(0.75, 0.4, 1.0) : vec3(1.0, 0.55, 0.75)));
            col = mix(col, petals, flower);
        }
        // Two crates on the grass.
        if (abs(p.x - 0.2) < 0.07 && abs(p.y - 0.8) < 0.07) col = vec3(0.95, 0.3, 0.2) * (0.8 + 0.2 * step(0.5, fract(p.y * 24.0)));
        if (abs(p.x - 0.82) < 0.05 && abs(p.y - 0.74) < 0.05) col = vec3(0.2, 0.55, 0.95) * (0.8 + 0.2 * step(0.5, fract(p.y * 30.0)));
        return col;
    }

    void main() {
        float time = view.x;
        float damage = 1.0 - view.y;
        vec3 col = scene(uv, time);

        // A hit lands every few seconds. Its kick is strong at first and fades fast.
        float since_hit = mod(time - 0.6, 4.5);
        float kick = exp(-since_hit * 3.5);

        // A heartbeat, a double thump, faster the lower the health.
        float beat = 0.5;
        if (view.w > 0.5) {
            float phase = fract(time * (0.8 + 1.4 * damage));
            beat = exp(-pow((phase - 0.1) / 0.07, 2.0)) + 0.6 * exp(-pow((phase - 0.32) / 0.09, 2.0));
        }
        float strength = clamp(damage * (0.75 + 0.25 * beat) + kick * 0.3, 0.0, 1.0);

        // Colour drains with damage: the whole picture, not just the edge.
        float grey = dot(col, vec3(0.299, 0.587, 0.114));
        float drain = clamp(damage * 0.8 + kick * 0.15, 0.0, 1.0);
        if (view.z > 0.5) col = mix(col, vec3(grey), drain);

        // The red vignette: distance from the centre, with the clear middle shrinking as strength grows.
        vec2 s = (uv - 0.5) * vec2(1.25, 1.0);
        float edge = length(s) * 1.45;
        float clear = mix(0.9, 0.3, strength);
        float mask = smoothstep(clear, clear + 0.6, edge);
        // Uneven, like blood vessels, instead of a clean gradient.
        mask *= 0.9 + 0.2 * noise(s * 7.0 + time * 0.2);
        mask = clamp(mask * (0.4 + strength * 1.5), 0.0, 1.0);
        col *= 1.0 - mask * 0.5;
        col = mix(col, vec3(0.75, 0.03, 0.04), mask * 0.8);

        col += (hash(gl_FragCoord.xy + 17.0) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { view: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

fn flag(name: const u8[:]) -> f32 {
    return if toggle(name) { 1.0 } else { 0.0 };
}

export "hurt-vignette" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(HURT);
        built = true;
    }
    let health = clamp(number_control("health", 30), 0.0, 100.0) / 100.0;
    fill_screen(effect, Numbers {
        float4 { time as f32, health as f32, flag("desaturate"), flag("pulse") },
    });
}
