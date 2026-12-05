namespace night_vision_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Night vision is a post effect in five small steps, applied to a very dark picture:
//   1. Multiply the brightness (the gain).
//   2. Throw the colour away and paint the result in one green.
//   3. Add grain. A real tube is noisiest when it is amplifying the most.
//   4. Add fine scan lines.
//   5. Darken the edge of the lens.
// Bright lights overflow the gain, so they also get a bloom: the part of the picture above white
// is drawn small, blurred twice, and added back. The scene and the goggles share one fragment
// shader, run twice: once to find the bright part, once for the final picture. A small blur
// shader sits between the two runs.

let NIGHT = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 view;   // time, gain, goggles on, bloom on
        vec4 pass_info;   // 1 for the bright pass, 0 for the final picture
    };
    layout(set = 2, binding = 0) uniform sampler2D glow_image;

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
    float disc(vec2 p, vec2 c, float r) { return 1.0 - smoothstep(r - 0.002, r + 0.002, length((p - c) * vec2(1.6, 1.0))); }

    // A dark yard: a black treeline, a fence, a shed with one lit window, two lamps and a
    // stranger walking by. Everything except the lights is nearly black.
    vec3 scene(vec2 p, float time) {
        vec3 col = vec3(0.004, 0.006, 0.012);
        // A few faint stars.
        vec2 cell = floor(p * vec2(160.0, 100.0));
        col += vec3(0.012) * step(0.998, hash(cell)) * step(p.y, 0.42);
        // Treeline.
        float trees = 0.36 + 0.07 * noise(vec2(p.x * 14.0, 1.0)) + 0.04 * noise(vec2(p.x * 40.0, 3.0));
        if (p.y > trees) col = vec3(0.001, 0.002, 0.002);
        // Ground, in perspective, with a pale path.
        if (p.y > 0.5) {
            float depth = min(1.0 / (p.y - 0.48), 40.0);
            vec2 g = vec2((p.x - 0.5) * depth * 2.0, depth * 0.8);
            col = vec3(0.004, 0.012, 0.006) * (0.3 + 1.2 * noise(g * 3.0) + 0.8 * noise(g * 9.0));
            float path = 1.0 - smoothstep(0.1, 0.4, abs(p.x - 0.5 - 0.1 * sin(depth * 0.3)) * depth * 0.5);
            col += vec3(0.04, 0.042, 0.04) * path;
        }
        // Fence: posts and two rails.
        float post = step(abs(fract(p.x * 12.0) - 0.5), 0.07) * step(0.5, p.y) * step(p.y, 0.58);
        float rail = step(abs(p.y - 0.53), 0.004) + step(abs(p.y - 0.565), 0.004);
        col = mix(col, vec3(0.025, 0.02, 0.015), max(post, rail * step(p.x, 0.97)) * step(p.y, 0.6));
        // Shed with a lit window.
        if (p.x > 0.58 && p.x < 0.8 && p.y > 0.37 && p.y < 0.52) col = vec3(0.03, 0.03, 0.038);
        if (p.x > 0.56 && p.x < 0.82 && p.y > 0.34 && p.y < 0.37) col = vec3(0.012, 0.012, 0.016);
        float lit = step(0.64, p.x) * step(p.x, 0.72) * step(0.42, p.y) * step(p.y, 0.48);
        col = mix(col, vec3(1.0, 0.6, 0.25) * (0.9 + 0.1 * sin(time * 9.0)), lit);
        // Two lamps. The bulbs are far brighter than white.
        for (int i = 0; i < 2; i++) {
            float x = i == 0 ? 0.2 : 0.86;
            float top = i == 0 ? 0.28 : 0.34;
            float pole = step(abs(p.x - x), 0.004) * step(top, p.y) * step(p.y, 0.56);
            col = mix(col, vec3(0.02), pole);
            col += vec3(1.0, 0.92, 0.7) * 6.0 * disc(p, vec2(x, top), 0.016);
            col += vec3(0.8, 0.6, 0.3) * 0.06 * exp(-pow((p.x - x) * 4.0, 2.0)) * step(0.5, p.y);
        }
        // A stranger crossing the path: head, body and two swinging legs.
        float walk = fract(time / 14.0) * 1.3 - 0.15;
        float swing = sin(time * 6.0);
        vec2 f = (p - vec2(walk, 0.74)) * vec2(1.6, 1.0);
        float person = 0.0;
        person = max(person, disc(p, vec2(walk, 0.655 + 0.003 * abs(swing)), 0.022));
        person = max(person, step(abs(f.x), 0.045) * step(abs(f.y + 0.035), 0.05));
        person = max(person, step(abs(f.x - swing * 0.03), 0.015) * step(abs(f.y - 0.075), 0.06));
        person = max(person, step(abs(f.x + swing * 0.03), 0.015) * step(abs(f.y - 0.075), 0.06));
        col = mix(col, vec3(0.1, 0.09, 0.09), person);
        return col;
    }

    // What the goggles show for one spot: amplified brightness, no colour.
    float amplified(vec2 p, float time, float gain) {
        vec3 c = scene(p, time);
        return dot(c, vec3(0.3, 0.59, 0.11)) * gain;
    }

    void main() {
        float time = view.x;
        float gain = view.y;
        // The bright pass: only the part of the amplified picture above white, scaled to fit 8 bits.
        if (pass_info.x > 0.5) {
            color = vec4(vec3(clamp((amplified(uv, time, gain) - 1.0) / 16.0, 0.0, 1.0)), 1.0);
            return;
        }
        vec3 raw = scene(uv, time);
        vec3 col;
        if (view.z < 0.5) {
            // Goggles off: what a person sees. Mostly black, with the lights.
            col = pow(raw, vec3(0.85));
        } else {
            // 1. Gain, 3. grain. Grain grows with the signal, as it does in a real tube.
            float amp = amplified(uv, time, gain);
            float grain = hash(gl_FragCoord.xy + floor(time * 24.0) * 31.7) - 0.5;
            amp += grain * 0.45 * sqrt(amp + 0.02);
            // Bloom: add back the blurred bright part.
            if (view.w > 0.5) amp += texture(glow_image, uv).r * 16.0 * 2.2;

            // 2. Paint in one green. The curve keeps bright lights from clipping to a flat patch.
            float level = 1.0 - exp(-amp * 0.9);
            col = vec3(0.12, 1.0, 0.28) * level + vec3(0.3, 0.1, 0.25) * max(level - 0.85, 0.0) * 2.0;
            // 4. Scan lines, and a faint bar that rolls down the tube.
            col *= 0.86 + 0.14 * sin(uv.y * 1700.0);
            col *= 1.0 + 0.1 * smoothstep(0.9, 1.0, sin(uv.y * 6.0 - time * 1.5));
            // 5. The edge of the lens: dark ring, then black outside the shape.
            vec2 s = (uv - 0.5) * vec2(1.15, 1.0);
            float r = length(s);
            col *= 1.0 - smoothstep(0.3, 0.6, r) * 0.8;
            col *= 1.0 - smoothstep(0.6, 0.64, r);
        }
        color = vec4(col, 1.0);
    }
    """);

// A small separable blur, one direction per run. It works on the 8 bit bright image.
let BLUR = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D source;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 along;   // one pixel of the small image, in the blur direction
    };
    const float weights[10] = float[10](0.1332, 0.1260, 0.1066, 0.0808, 0.0548,
                                        0.0332, 0.0180, 0.0088, 0.0038, 0.0015);

    void main() {
        vec3 sum = vec3(0.0);
        for (int k = -9; k <= 9; k++) {
            sum += texture(source, uv + along.xy * float(k) * 2.5).rgb * weights[abs(k)];
        }
        color = vec4(sum, 1.0);
    }
    """);

struct Numbers { view: float4, pass_info: float4 }
struct Direction { along: float4 }

var effect = gfx::Pipeline { 0 };
var blur = gfx::Pipeline { 0 };
var bright_image = gfx::Texture { 0 };
var blur_a = gfx::Texture { 0 };
var blur_b = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;

fn flag(name: const u8[:]) -> f32 {
    return if toggle(name) { 1.0 } else { 0.0 };
}

fn small_image() -> gfx::Texture {
    gfx::texture2d(320, 200, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET)
}

// Run a shader over every pixel of a small image, reading another image.
fn run_pass<T>(target: gfx::Texture, pipeline: gfx::Pipeline, numbers: T, source: gfx::Texture) {
    gfx::begin_pass(target, gfx::Texture { 0 }, float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(pipeline);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::bind_texture(gfx::FRAGMENT, 0, source, linear);
    gfx::draw(3);
    gfx::end_pass();
}

export "night-vision" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        bright_image = small_image();
        blur_a = small_image();
        blur_b = small_image();
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        effect = screen_shader(NIGHT);
        blur = screen_shader(BLUR);
        built = true;
    }
    let gain = number_control("gain", 14) as f32;
    let view = float4 { time as f32, gain, flag("goggles"), flag("bloom") };
    let across = Direction { float4 { 1.0 / 320.0, 0.0, 0.0, 0.0 } };
    let down = Direction { float4 { 0.0, 1.0 / 200.0, 0.0, 0.0 } };

    // Bright part, then blur along x and y, twice. blur_b ends up holding the glow.
    run_pass(bright_image, effect, Numbers { view, float4 { 1.0, 0.0, 0.0, 0.0 } }, blur_b);
    run_pass(blur_a, blur, across, bright_image);
    run_pass(blur_b, blur, down, blur_a);
    run_pass(blur_a, blur, across, blur_b);
    run_pass(blur_b, blur, down, blur_a);

    // The picture itself, to the screen.
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers { view, float4 { 0.0, 0.0, 0.0, 0.0 } });
    gfx::bind_texture(gfx::FRAGMENT, 0, blur_b, linear);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
