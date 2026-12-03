namespace aurora_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Aurora curtains, drawn by the graphics card in two passes. The first pass paints only the
// sky: gradient, stars and the curtains, into a picture. The second pass puts the land in
// front of that picture and flips it into the lake. Each pass is a fragment shader, a small
// program the graphics card runs once for every pixel.

let SKY = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 frame;   // time, curtains, fold, ray detail
        vec4 style;   // height, colour by height, additive glow
        vec4 touch;   // stir strength, time of the last touch, pointer x, pointer y
    };
    // This frame's settings, unpacked at the start of main().
    float now, fold, detail, heights, stir, stir_x, stir_y;
    int count, stir_c;
    bool by_height, additive;

    // Per curtain: where its base line sits, how far it folds, how fast it drifts, its phase,
    // how tall and bright it is, and how far its colours shift up or down.
    const vec3 BASE = vec3(47.0, 34.0, 56.0), AMP = vec3(1.0, 0.7, 1.25);
    const vec3 SPEED = vec3(1.0, 0.7, 1.3), PHASE = vec3(0.0, 2.1, 4.3);
    const vec3 TALL = vec3(1.0, 1.25, 0.8), BRIGHT = vec3(0.8, 0.5, 0.7), SHIFT = vec3(0.0, 0.18, -0.08);
    // A random number from 0 to 1 for each whole number, and smooth noise between them.
    float hash(float i) { i = fract(i * 0.1031); i *= i + 33.33; i *= i + i; return fract(i); }
    float noise(float x) { return mix(hash(floor(x)), hash(floor(x) + 1.0), smoothstep(0.0, 1.0, fract(x))); }

    // One curtain's base line across the sky: three slow sine waves of different size and speed.
    float base_line(int c, float x, float time) {
        float w = sin(x * 0.034 + time * 0.16 * SPEED[c] + PHASE[c]) * 8.0;
        w += sin(x * 0.071 - time * 0.23 * SPEED[c] + PHASE[c] * 1.7) * 4.5;
        w += sin(x * 0.15 + time * 0.42 * SPEED[c] + PHASE[c] * 2.3) * 1.8;
        return BASE[c] + fold * AMP[c] * w;
    }
    // The same line, pulled toward the pointer if this is the curtain it is bending.
    float curtain_line(int c, float x) {
        float y = base_line(c, x, now), dx = (x - stir_x) / 22.0;
        return c == stir_c ? y + (stir_y - y) * 0.7 * stir * exp(-dx * dx) : y;
    }
    // Green at the base, teal, then violet, then pink at the top. u runs 0 to 1.
    vec3 ramp(float u) {
        if (!by_height) return vec3(0.22, 1.0, 0.45);
        vec3 col = mix(vec3(0.22, 1.0, 0.4), vec3(0.1, 0.9, 0.7), clamp(u / 0.3, 0.0, 1.0));
        col = mix(col, vec3(0.5, 0.35, 0.95), clamp((u - 0.3) / 0.35, 0.0, 1.0));
        return mix(col, vec3(1.0, 0.3, 0.65), clamp((u - 0.65) / 0.35, 0.0, 1.0));
    }
    // One possible star in every square of the sky: a soft dot that twinkles.
    vec3 stars(vec2 p) {
        vec2 cell = floor(p);
        float h = hash(cell.x + cell.y * 173.0);
        if (h < 0.991) return vec3(0.0);
        float spark = 1.0 - smoothstep(0.25, 0.5, length(fract(p) - 0.5));
        float twinkle = 0.55 + 0.45 * sin(now * 2.2 + cell.x * 3.1 + cell.y);
        return vec3(1.0, 1.0, 1.05) * (90.0 + 160.0 * (h - 0.991) * 110.0) / 255.0 * twinkle * spark;
    }

    // The night sky at p: a gradient, stars, and every curtain on top.
    vec3 sky(vec2 p) {
        float g = clamp(p.y / 78.0, 0.0, 1.0), fall = clamp(1.0 - p.y / 90.0, 0.2, 1.0);
        vec3 light = vec3(mix(2.0, 12.0, g * g), mix(4.0, 26.0, g * g), mix(14.0, 46.0, g)) / 255.0 + stars(p);
        for (int c = 0; c < 3; c++) {
            if (c >= count) break;
            float dir = c == 1 ? -1.0 : 1.0, k = float(c);
            // Fine rays: three scales of noise sliding sideways at different speeds.
            float ray = 0.5 * noise(p.x * 0.33 + now * 0.9 * dir + k * 31.0);
            ray += 0.35 * noise(p.x * 0.85 - now * 1.4 * dir + k * 11.0) + 0.15 * noise(p.x * 2.3 + now * 2.1 * dir + k * 5.0);
            ray = clamp((ray - 0.5) * 2.0 + 0.5, 0.0, 1.0);
            // Slow patches along the curtain, and brighter where the fold turns edge-on to the viewer.
            float slope = (base_line(c, p.x + 1.0, now) - base_line(c, p.x - 1.0, now)) * 0.5;
            float gain = (0.45 + noise(p.x * 0.03 + now * 0.12 + k * 7.0)) * (0.6 + 0.9 * clamp(abs(slope) * 2.5, 0.0, 1.6));
            // Height above the base line. The ray noise changes how far up each streak reaches.
            float h = curtain_line(c, p.x) - p.y, span = heights * 10.0 * TALL[c];
            float reach = span * (1.0 + detail * (ray - 0.5) * 1.3);
            // Brightest at the line: a sharp edge below it, a long fade above, and a faint wide glow.
            float core = h >= 0.0 ? exp(-h / reach) : exp(h);
            float wide = 0.2 * (h >= 0.0 ? exp(-h / (reach * 1.9)) : exp(h / 7.0));
            float amount = (core * (1.0 - detail * 0.8 + detail * 1.6 * ray) + wide) * gain * BRIGHT[c] * fall;
            vec3 tint = ramp(clamp(h / (span * 2.4) + SHIFT[c], 0.0, 1.0));
            // Added light piles up, so curtains that cross get brighter. Blended light only covers what is behind it.
            if (additive) light += amount * tint;
            else light = mix(light, tint * 0.7, clamp(amount * 0.9, 0.0, 0.85));
        }
        // Added light can pass white, so squash it softly.
        return additive ? 1.0 - exp(-light * 1.5) : clamp(light, 0.0, 1.0);
    }

    void main() {
        now = frame.x; count = int(frame.y + 0.5); fold = frame.z; detail = frame.w;
        heights = style.x; by_height = style.y > 0.5; additive = style.z > 0.5;
        stir = touch.x; stir_x = touch.z; stir_y = touch.w;
        // The pointer bends whichever curtain's base line was nearest to it when it last touched the sky.
        float nearest = 1000.0;
        for (int c = 0; c < 3; c++) {
            if (c >= count) break;
            float d = abs(base_line(c, stir_x, touch.y) - stir_y);
            if (d < nearest) { nearest = d; stir_c = c; }
        }
        // Only the sky above the shore is ever seen, directly or in the lake.
        vec2 p = uv * vec2(160.0, 100.0);
        vec3 col = p.y < 82.0 ? sky(p) : vec3(0.0);
        // A hair of noise hides the bands in the dark gradient.
        color = vec4(col + (hash(gl_FragCoord.x + gl_FragCoord.y * 641.0) - 0.5) / 255.0, 1.0);
    }
    """);

let SCENE = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 world;   // time, reflection on
    };
    layout(set = 2, binding = 0) uniform sampler2D night;   // the sky, drawn by the first pass

    // Work in the stage's units, 160 by 100 with y down. The shore line splits land from lake.
    const float SHORE = 80.0;

    // Read the sky picture at a point in stage units.
    vec3 sky(vec2 p) { return texture(night, p / vec2(160.0, 100.0)).rgb; }

    // A random number from 0 to 1 for each whole number.
    float hash(float i) { i = fract(i * 0.1031); i *= i + 33.33; i *= i + i; return fract(i); }

    // The top of the far ridge at column x.
    float ridge_height(float x) {
        float a = sin(x * 0.045 + 1.0) * 5.0 + sin(x * 0.11 + 2.0) * 3.0 + sin(x * 0.27) * 1.4;
        return 72.0 - abs(sin(x * 0.065 + 0.4)) * 4.8 - a * 0.6;
    }

    // The top of the pines at column x: triangles with a notched edge, at hashed spots along the shore.
    float pine_top(float x) {
        float top = 200.0, first = floor(x / 5.6);
        // Only the few pines near this column can reach it.
        for (int k = -1; k <= 2; k++) {
            float i = first + float(k);
            if (i < 0.0 || i > 29.0) continue;
            float cx = i * 5.6 + hash(i) * 4.0 - 2.0, tall = 7.0 + hash(i + 40.0) * 9.0;
            float wide = 2.2 + tall * 0.2, d = abs(x - cx);
            float t = SHORE - tall * (1.0 - d / wide);
            if (d < wide) top = min(top, t + 1.4 * fract((SHORE - t) * 0.3));
        }
        return top;
    }

    // The land above the shore. px is the size of one screen pixel in stage units, to soften edges.
    vec3 land(vec2 p, float px) {
        float ridge = ridge_height(p.x);
        vec3 col = sky(p);
        if (p.y > ridge - px) {
            // Far mountains: dark, with a rim of snow catching the sky.
            vec3 rock = mix(vec3(9.0, 16.0, 30.0), vec3(3.0, 6.0, 13.0), clamp((p.y - ridge) / 14.0, 0.0, 1.0)) / 255.0;
            float rim = 0.35 * clamp(1.0 - (p.y - ridge) / 2.5, 0.0, 1.0);
            rock += (sky(vec2(p.x, ridge - 3.0)) + vec3(14.0, 18.0, 28.0) / 255.0) * rim;
            // The pines stand in front of the mountains.
            float top = pine_top(p.x);
            rock = mix(rock, vec3(2.0, 5.0, 9.0) / 255.0, smoothstep(top - px, top + px, p.y));
            col = mix(col, rock, smoothstep(ridge - px, ridge + px, p.y));
        }
        return col;
    }

    // The frozen lake: dark, with the sky flipped around the shore line and rippled.
    vec3 lake(vec2 p, float px) {
        float time = world.x, depth = (p.y - SHORE) / 20.0;
        vec3 col = mix(vec3(10.0, 18.0, 32.0), vec3(4.0, 9.0, 18.0), depth) / 255.0;
        if (world.y > 0.5) {
            // Sliding each row sideways makes the ripples.
            float x = p.x + sin(p.y * 1.9 + time * 0.9) * 0.9 + sin(p.y * 0.6 - p.x * 0.12 + time * 0.5);
            float fade = clamp(1.0 - depth * 0.4, 0.4, 1.0) * (0.78 + 0.22 * sin(p.y * 2.7 + p.x * 0.25 + time * 0.7));
            col += sky(vec2(x, 2.0 * SHORE - p.y - 22.0)) * 0.7 * fade;
        }
        // A pale strip of ice along the shore.
        return mix(vec3(36.0, 52.0, 78.0) / 255.0, col, smoothstep(SHORE + 1.5 - px, SHORE + 1.5 + px, p.y));
    }

    void main() {
        vec2 p = uv * vec2(160.0, 100.0);
        float px = 100.0 * fwidth(uv.y);
        vec3 col = p.y < SHORE ? land(p, px) : lake(p, px);
        color = vec4(col, 1.0);
    }
    """);

struct SkyNumbers { frame: float4, style: float4, touch: float4 }
struct SceneNumbers { world: float4 }

var sky_pass = gfx::Pipeline { 0 };
var scene_pass = gfx::Pipeline { 0 };
var sky_picture = gfx::Texture { 0 };
var smooth = gfx::Sampler { 0 };
var built = false;

// Pointer stirring: how strongly a curtain is bent, towards where, and when the pointer last touched the sky.
var stir = 0.0;
var stir_x = 80.0;
var stir_y = 40.0;
var stir_time = 0.0;

fn on(setting: bool) -> f32 { if setting { 1.0 } else { 0.0 } }

export "aurora" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        sky_pass = screen_shader(SKY);
        scene_pass = screen_shader(SCENE);
        // The sky picture is as big as the screen, so the second pass reads it one to one.
        let size = gfx::screen_size();
        sky_picture = gfx::texture2d(size.x, size.y, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        smooth = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    let curtains = floor(clamp(number_control("curtains", 2), 1.0, 3.0));
    let fold = clamp(number_control("fold", 1.0), 0.0, 2.0);
    let rays = clamp(number_control("rays", 0.7), 0.0, 1.0);
    let height = clamp(number_control("height", 1.0), 0.3, 1.8);

    // Pointer: bend the curtain whose base line is nearest to it. The sky shader picks that curtain.
    if hover {
        stir_x = px;
        stir_y = py;
        stir_time = time;
        stir = min(1.0, stir + dt * 3.0);
    } else {
        stir = max(0.0, stir - dt * 1.5);
    }

    // Pass one: the sky, into the picture.
    gfx::begin_pass(sky_picture, gfx::Texture { 0 }, float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(sky_pass);
    gfx::uniforms(gfx::FRAGMENT, 0, SkyNumbers {
        float4 { time as f32, curtains as f32, fold as f32, rays as f32 },
        float4 { height as f32, on(toggle("colour")), on(toggle("additive")), 0.0 },
        float4 { stir as f32, stir_time as f32, stir_x as f32, stir_y as f32 },
    });
    gfx::draw(3);
    gfx::end_pass();

    // Pass two: the land and the lake, reading the sky picture.
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(scene_pass);
    gfx::bind_texture(gfx::FRAGMENT, 0, sky_picture, smooth);
    gfx::uniforms(gfx::FRAGMENT, 0, SceneNumbers { float4 { time as f32, on(toggle("reflection")), 0.0, 0.0 } });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
