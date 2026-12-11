namespace rgb_fringing_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let FRINGE_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D t_art;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctl; // x: time, y: offset (0..8), z: pan_norm (0..1), w: 0
    };

    vec3 sample_coast(vec2 p, float pan_norm) {
        vec2 q = clamp(p, vec2(0.001), vec2(0.999));
        vec2 img_uv = vec2(q.x * 0.85 + pan_norm * 0.15, q.y);
        return texture(t_art, img_uv).rgb;
    }

    void main() {
        float offset = max(0.0, u_ctl.y);
        float pan_norm = clamp(u_ctl.z, 0.0, 1.0);

        // Optical radial chromatic aberration: razor-sharp at lens center, cleanly separating
        // R, G and B toward the edges where lens curvature bends each wavelength differently.
        vec2 from_center = uv - vec2(0.5, 0.5);
        float r = length(from_center * vec2(1.0, 0.92));
        float radial_gain = 1.05 + 3.4 * r * r;
        vec2 shift = from_center * (offset / 160.0) * radial_gain;

        // Keep green anchored; red bends outward/left and blue bends inward/right.
        vec3 c_r = sample_coast(uv - shift, pan_norm);
        vec3 c_g = sample_coast(uv, pan_norm);
        vec3 c_b = sample_coast(uv + shift, pan_norm);

        // Subtle mid-wavelength taps smooth wide offsets like real multi-element camera glass.
        float spread = smoothstep(3.0, 8.0, offset) * 0.16;
        vec3 c_rg = sample_coast(uv - shift * 0.5, pan_norm);
        vec3 c_gb = sample_coast(uv + shift * 0.5, pan_norm);

        float red = mix(c_r.r, c_r.r * 0.78 + c_rg.r * 0.22, spread);
        float green = mix(c_g.g, c_g.g * 0.76 + (c_rg.g + c_gb.g) * 0.12, spread);
        float blue = mix(c_b.b, c_b.b * 0.78 + c_gb.b * 0.22, spread);
        vec3 col = vec3(red, green, blue);

        // Subtle optical barrel vignette when aberration is active.
        float vig = 1.0 - smoothstep(0.45, 0.95, r) * 0.16 * clamp(offset / 6.0, 0.0, 1.0);
        col *= vig;

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers { u_ctl: float4 }

var effect = gfx::Pipeline { 0 };
var art_tex = gfx::Texture { 0 };
var samp = gfx::Sampler { 0 };
var built = false;
var art_loaded = false;

export "rgb-fringing" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(FRINGE_FS);
        art_tex = gfx::texture2d(480, 300);
        samp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    if !art_loaded {
        art_loaded = gpu_upload_art(art_tex.id, "coast");
    }

    let offset = clamp(number_control("offset", 5.0), 0.0, 8.0);
    let pan = if hover { clamp(px, 0.0, 160.0) } else { 80.0 + 72.0 * sin(time * 0.55) };

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, art_tex, samp);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { time as f32, offset as f32, (pan / 160.0) as f32, 0.0 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
