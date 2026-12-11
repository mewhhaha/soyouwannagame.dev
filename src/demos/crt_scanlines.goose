namespace crt_scanlines_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let CRT_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D t_art;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctl; // x: time, y: strength (0..1), z: pan_norm (0..1), w: 0
    };

    vec3 sample_harbour(vec2 p, float pan_norm) {
        vec2 q = clamp(p, vec2(0.001), vec2(0.999));
        vec2 img_uv = vec2(q.x * 0.85 + pan_norm * 0.15, q.y);
        return texture(t_art, img_uv).rgb;
    }

    void main() {
        float strength = clamp(u_ctl.y, 0.0, 1.0);
        float pan_norm = clamp(u_ctl.z, 0.0, 1.0);

        // Subtle CRT glass barrel curvature, smoothly engaged with strength.
        vec2 centered = uv * 2.0 - 1.0;
        float curv = 0.065 * smoothstep(0.0, 0.8, strength);
        vec2 warped = centered * (1.0 + curv * dot(centered, centered));
        vec2 scr = warped * 0.5 + 0.5;

        // Rounded television bezel mask (flat full frame when strength == 0).
        vec2 edge = abs(warped);
        vec2 corner_v = max(edge - vec2(0.935, 0.92), 0.0);
        float bezel_sdf = length(corner_v) - 0.065;
        float tube_mask = 1.0 - smoothstep(-0.008, 0.008, bezel_sdf);
        tube_mask = mix(1.0, tube_mask, smoothstep(0.0, 0.18, strength));

        // Base harbour sample plus subtle horizontal phosphor bloom on bright sky/sun pixels.
        vec3 base = sample_harbour(scr, pan_norm);
        vec3 h_blur = (
            sample_harbour(scr + vec2(-0.0032, 0.0), pan_norm) * 0.22 +
            base * 0.56 +
            sample_harbour(scr + vec2(0.0032, 0.0), pan_norm) * 0.22
        );
        float luma = dot(base, vec3(0.2126, 0.7152, 0.0722));
        vec3 bloom_tint = max(h_blur - vec3(0.45), vec3(0.0));
        vec3 col = mix(base, base + bloom_tint * 0.42, strength * 0.75);

        // Authentic bloom-widened horizontal scanlines (150 lines across 600px = 4px pitch).
        float line_pos = fract(scr.y * 150.0) - 0.5;
        float beam_w = mix(0.24, 0.40, clamp(luma * 1.15, 0.0, 1.0));
        float beam = exp(-(line_pos * line_pos) / (beam_w * beam_w));
        // Keep average brightness lively as scanline troughs deepen.
        float scan = mix(1.0 - strength * 0.92, 1.0 + strength * 0.34, beam);
        col *= scan;

        // Fine RGB phosphor aperture grille triads across the glass (320 triads across 960px).
        float triad = mod(scr.x * 960.0, 3.0);
        vec3 grille = vec3(
            smoothstep(1.35, 0.35, abs(triad - 0.5)),
            smoothstep(1.35, 0.35, abs(triad - 1.5)),
            smoothstep(1.35, 0.35, abs(triad - 2.5))
        );
        // Subtle vertical slot-mask break on staggered phosphor columns.
        float col_id = floor(scr.x * 320.0);
        float slot = 0.94 + 0.06 * sin((scr.y * 300.0 + mod(col_id, 2.0) * 0.5) * 6.2831853);
        vec3 phosphor = mix(vec3(1.0), (0.76 + 0.54 * grille) * slot, strength * 0.42);
        col *= phosphor;

        // Soft phosphor glow halo + tube corner vignette + delicate top-left glass glint.
        col += bloom_tint * (0.14 * strength * (0.5 + 0.5 * beam));
        float vig = 1.0 - smoothstep(0.55, 1.42, length(warped * vec2(0.95, 1.02))) * 0.34 * strength;
        col *= vig;
        vec2 glint_d = (scr - vec2(0.18, 0.14)) * vec2(1.4, 2.1);
        float glass_glint = exp(-dot(glint_d, glint_d) * 5.0) * 0.045 * strength;
        col += vec3(0.85, 0.92, 1.0) * glass_glint;

        // Dark CRT housing outside the curved tube, with crisp inner bezel rim.
        float rim = smoothstep(-0.025, 0.0, bezel_sdf) * (1.0 - smoothstep(0.0, 0.025, bezel_sdf));
        vec3 housing = vec3(0.028, 0.030, 0.038) + vec3(0.055, 0.060, 0.075) * rim * strength;
        col = mix(housing, clamp(col, 0.0, 1.0), tube_mask);

        color = vec4(col, 1.0);
    }
    """);

struct Numbers { u_ctl: float4 }

var effect = gfx::Pipeline { 0 };
var art_tex = gfx::Texture { 0 };
var samp = gfx::Sampler { 0 };
var built = false;
var art_loaded = false;

export "crt-scanlines" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(CRT_FS);
        art_tex = gfx::texture2d(480, 300);
        samp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    if !art_loaded {
        art_loaded = gpu_upload_art(art_tex.id, "bg/harbour.webp");
    }

    let strength = clamp(number_control("strength", 0.55), 0.0, 1.0);
    let pan = if hover { clamp(px, 0.0, 160.0) } else { 80.0 + 72.0 * sin(time * 0.55) };

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, art_tex, samp);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { time as f32, strength as f32, (pan / 160.0) as f32, 0.0 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
