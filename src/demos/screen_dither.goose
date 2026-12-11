namespace screen_dither_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let DITHER_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D t_art;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctl; // x: time, y: levels (2..16), z: pan_norm (0..1), w: split_x
    };

    const float BAYER4[16] = float[16](
         0.0,  8.0,  2.0, 10.0,
        12.0,  4.0, 14.0,  6.0,
         3.0, 11.0,  1.0,  9.0,
        15.0,  7.0, 13.0,  5.0
    );

    float bayer_threshold(vec2 cell) {
        int bx = int(cell.x + 0.5) & 3;
        int by = int(cell.y + 0.5) & 3;
        return (BAYER4[by * 4 + bx] + 0.5) / 16.0;
    }

    void main() {
        float levels = max(2.0, floor(u_ctl.y + 0.5));
        float steps = levels - 1.0;
        float pan_norm = clamp(u_ctl.z, 0.0, 1.0);
        float split_x = u_ctl.w;

        // Authentic PS1 virtual resolution (320 x 200 -> crisp 3x3 blocks on 960 x 600).
        vec2 ps1_res = vec2(320.0, 200.0);
        vec2 cell = floor(uv * ps1_res);
        vec2 cell_uv = (cell + 0.5) / ps1_res;

        // Pan across the belfry while the Bayer screen-space dither grid stays locked.
        vec2 img_uv = vec2(cell_uv.x * 0.85 + pan_norm * 0.15, cell_uv.y);
        vec3 raw = texture(t_art, clamp(img_uv, vec2(0.001), vec2(0.999))).rgb;

        // Left: 4x4 ordered Bayer dithering. Right: un-dithered posterized quantization.
        float thr = bayer_threshold(cell);
        vec3 dithered = clamp(floor(raw * steps + thr) / steps, 0.0, 1.0);
        vec3 posterized = clamp(floor(raw * steps + 0.5) / steps, 0.0, 1.0);

        // Subtle PlayStation 15-bit (5-bit per channel = 31 steps) hardware ceiling.
        dithered = floor(dithered * 31.0 + 0.5) / 31.0;
        posterized = floor(posterized * 31.0 + 0.5) / 31.0;

        vec3 col = uv.x < split_x ? dithered : posterized;

        // Crisp anti-aliased split divider with dark contrast edge.
        float dx = abs(uv.x - split_x) * 960.0;
        col = mix(col, vec3(0.05, 0.06, 0.09), (1.0 - smoothstep(1.2, 2.8, dx)) * 0.75);
        col = mix(col, vec3(0.96, 0.97, 1.0), 1.0 - smoothstep(0.6, 1.4, dx));

        color = vec4(col, 1.0);
    }
    """);

struct Numbers { u_ctl: float4 }

var effect = gfx::Pipeline { 0 };
var art_tex = gfx::Texture { 0 };
var samp = gfx::Sampler { 0 };
var built = false;
var art_loaded = false;

export "screen-dither" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(DITHER_FS);
        art_tex = gfx::texture2d(480, 300);
        samp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    if !art_loaded {
        art_loaded = gpu_upload_art(art_tex.id, "bg/belfry.webp");
    }

    let levels = clamp(number_control("levels", 4.0), 2.0, 16.0);
    let pan = if hover { clamp(px, 0.0, 160.0) } else { 80.0 + 72.0 * sin(time * 0.55) };
    let split_x = 0.54;

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, art_tex, samp);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { time as f32, levels as f32, (pan / 160.0) as f32, split_x as f32 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    // Clean comparison badges at top corners.
    opacity(0.72);
    round_rect(3.0, 3.0, 44.0, 8.0, 2.0, "#0b0d18");
    round_rect(109.0, 3.0, 48.0, 8.0, 2.0, "#0b0d18");
    opacity(1.0);
    label("4x4 BAYER DITHER", 5.5, 5.1, GOLD, 3.8, 0.0);
    label("NO DITHER (BANDED)", 154.5, 5.1, RED, 3.8, 2.0);
}
