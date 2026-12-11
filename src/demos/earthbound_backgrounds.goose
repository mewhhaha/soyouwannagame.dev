namespace earthbound_backgrounds_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Authentic SNES EarthBound (Mother 2) psychedelic battle background rendered in crisp 960x600 HD:
// dual-layer HDMA per-scanline sinusoidal warp, alternating-row interlace mode, vibrant looping
// SNES palette cycling, classic black-bordered white-trimmed battle frame & bobbing alien silhouette.

let EB_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_cfg;    // time, amplitude, frequency, interlace
    };

    // Smoothly cycle through an 8-entry vibrant SNES warm palette (violet -> magenta -> coral -> gold)
    vec3 warm_palette(float idx) {
        float w = fract(idx / 8.0) * 8.0;
        int i0 = int(floor(w)) % 8;
        int i1 = (i0 + 1) % 8;
        float f = fract(w);
        // Slight quantization keeps the authentic retro SNES indexed-color richness
        f = smoothstep(0.18, 0.82, f);

        vec3 pal[8];
        pal[0] = vec3(0.14, 0.03, 0.30); // deep cosmic indigo
        pal[1] = vec3(0.36, 0.06, 0.52); // royal violet
        pal[2] = vec3(0.68, 0.10, 0.60); // vibrant orchid magenta
        pal[3] = vec3(0.92, 0.20, 0.48); // neon raspberry
        pal[4] = vec3(1.00, 0.46, 0.24); // tangerine coral
        pal[5] = vec3(1.00, 0.82, 0.28); // golden amber
        pal[6] = vec3(0.96, 0.36, 0.42); // hot coral-pink
        pal[7] = vec3(0.56, 0.08, 0.58); // electric purple
        return mix(pal[i0], pal[i1], f);
    }

    // Second SNES layer palette: dark translucent slots + glowing cyan/turquoise bands
    vec3 cool_palette(float idx) {
        float w = fract(idx / 8.0) * 8.0;
        int i0 = int(floor(w)) % 8;
        int i1 = (i0 + 1) % 8;
        float f = smoothstep(0.2, 0.8, fract(w));

        vec3 pal[8];
        pal[0] = vec3(0.00, 0.00, 0.02);
        pal[1] = vec3(0.00, 0.04, 0.14);
        pal[2] = vec3(0.00, 0.16, 0.34);
        pal[3] = vec3(0.00, 0.42, 0.58);
        pal[4] = vec3(0.10, 0.78, 0.84);
        pal[5] = vec3(0.02, 0.46, 0.64);
        pal[6] = vec3(0.00, 0.18, 0.36);
        pal[7] = vec3(0.00, 0.02, 0.08);
        return mix(pal[i0], pal[i1], f);
    }

    // Layer 1 pattern: ornate nested diamonds on a 32x32 repeating tile grid
    float diamonds_pat(vec2 p) {
        vec2 t = mod(p, 32.0) - 16.0;
        float manh = abs(t.x) + abs(t.y);
        // Subtle inner facet jewel accent
        float star = max(abs(t.x), abs(t.y)) * 0.35 + manh * 0.65;
        return floor(star / 2.0) + fract(star / 2.0) * 0.35;
    }

    // Layer 2 pattern: classic EarthBound nested concentric checkerboard medallions (24x24)
    float checks_pat(vec2 p) {
        vec2 cell = floor(p / 24.0);
        vec2 t = mod(p, 24.0) - 12.0;
        float odd = mod(cell.x + cell.y, 2.0);
        float sq = max(abs(t.x), abs(t.y));
        return floor(sq / 3.0) + 4.0 * odd;
    }

    float sd_round_box(vec2 p, vec2 b, float r) {
        vec2 q = abs(p) - b + r;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    }

    float sd_ellipse(vec2 p, vec2 r) {
        return (length(p / r) - 1.0) * min(r.x, r.y);
    }

    float sd_segment(vec2 p, vec2 a, vec2 b) {
        vec2 pa = p - a;
        vec2 ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
        return length(pa - ba * h);
    }

    // Classic EarthBound black-filled double white-trimmed battle window box
    vec3 draw_eb_box(vec3 col, vec2 p, vec2 center, vec2 half_sz) {
        float aa = 0.22;
        float d_outer = sd_round_box(p - center, half_sz, 2.2);
        float d_white = sd_round_box(p - center, half_sz - vec2(0.7), 1.6);
        float d_teal  = sd_round_box(p - center, half_sz - vec2(1.45), 1.0);
        float d_inner = sd_round_box(p - center, half_sz - vec2(2.0), 0.7);

        // Soft drop shadow behind box
        float d_sh = sd_round_box(p - (center + vec2(0.8, 1.1)), half_sz, 2.2);
        col *= 1.0 - 0.55 * (1.0 - smoothstep(-0.2, 2.0, d_sh)) * smoothstep(-aa, aa, d_outer);

        // Outer crisp black border
        col = mix(col, vec3(0.03, 0.03, 0.07), 1.0 - smoothstep(-aa, aa, d_outer));
        // Classic bright white trim
        col = mix(col, vec3(0.96, 0.97, 1.00), 1.0 - smoothstep(-aa, aa, d_white));
        // Subtle SNES mint-slate inner accent rim
        col = mix(col, vec3(0.36, 0.58, 0.68), 1.0 - smoothstep(-aa, aa, d_teal));
        // Deep jet-black dialog interior
        col = mix(col, vec3(0.04, 0.04, 0.09), 1.0 - smoothstep(-aa, aa, d_inner));
        return col;
    }

    void main() {
        float t = u_cfg.x;
        float amp = u_cfg.y;
        float freq = u_cfg.z;
        bool interlace = u_cfg.w > 0.5;

        // Logical 160x100 stage coordinates + authentic 224-line SNES scanline index
        vec2 p = uv * vec2(160.0, 100.0);
        float scan_row = floor(uv.y * 224.0);
        float odd_row = mod(scan_row, 2.0);
        float row_sign = (interlace && odd_row > 0.5) ? -1.0 : 1.0;

        // Subtle HDMA horizontal oscillation per scanline (authentic EarthBound Mode 0/1 trick!)
        float y_wave = p.y;
        float x1 = amp * sin(y_wave * freq + t * 2.0) * row_sign;
        float x2 = -amp * sin(y_wave * freq * 1.3 + t * 1.6) * row_sign;

        // Gentle vertical compression ripple proportional to amplitude for extra psychedelic flow
        float y_comp = (amp * 0.16) * cos(y_wave * freq * 0.85 - t * 1.35);

        float cycle = t * 7.5;
        float drift = t * 10.0;

        vec2 p1 = vec2(p.x + x1, p.y - drift + y_comp);
        vec2 p2 = vec2(p.x + x2 + drift, p.y + drift * 0.5 - y_comp);

        float d1 = diamonds_pat(p1);
        float d2 = checks_pat(p2);

        vec3 warm = warm_palette(d1 + cycle);
        vec3 cool = cool_palette(d2 - cycle * 0.9);

        // SNES color math additive/screen blend: cool layer's black slots reveal warm layer beneath
        vec3 col = warm * 0.88 + cool * 0.98;
        // Subtle iridescent center glow behind the floating enemy
        float center_glow = exp(-dot((p - vec2(80.0, 50.0)) / vec2(44.0, 32.0), (p - vec2(80.0, 50.0)) / vec2(44.0, 32.0)));
        col += vec3(0.24, 0.08, 0.30) * center_glow * 0.45;
        col = clamp(col, 0.0, 1.0);

        // Fine authentic SNES CRT scanlines
        float scanline = 0.91 + 0.09 * sin(uv.y * 224.0 * 6.2831853);
        col *= scanline;

        // Subtle corner CRT vignette
        vec2 vig = (uv - 0.5) * vec2(1.15, 1.0);
        col *= 1.0 - dot(vig, vig) * 0.35;

        // Quirky EarthBound silhouetted enemy bobbing smoothly at center stage
        float bob = 2.4 * sin(t * 2.4);
        vec2 ep = p - vec2(80.0, 48.0 + bob);
        // Subtle psychic floating shadow beneath the enemy
        float sh = 1.0 - smoothstep(0.2, 1.0, length((p - vec2(80.0, 72.5)) / vec2(13.0 - bob * 0.4, 3.0)));
        col *= 1.0 - sh * 0.48;



        // Classic EarthBound black-bordered white-trimmed battle frame around viewport edges
        float border_outer = 1.0 - (smoothstep(1.2, 1.6, p.x) * (1.0 - smoothstep(158.4, 158.8, p.x)) *
                                    smoothstep(1.2, 1.6, p.y) * (1.0 - smoothstep(98.4, 98.8, p.y)));
        float border_line = 1.0 - (smoothstep(2.0, 2.35, p.x) * (1.0 - smoothstep(157.65, 158.0, p.x)) *
                                   smoothstep(2.0, 2.35, p.y) * (1.0 - smoothstep(97.65, 98.0, p.y)));
        col = mix(col, vec3(0.92, 0.95, 1.0), border_line * 0.85);
        col = mix(col, vec3(0.03, 0.03, 0.06), border_outer);

        // Top EarthBound battle message box & bottom compact HP/PP status card
        col = draw_eb_box(col, p, vec2(80.0, 10.0), vec2(52.0, 6.2));
        col = draw_eb_box(col, p, vec2(80.0, 88.5), vec2(27.0, 7.6));

        // Teal accent bar inside the bottom status card under hero name
        float bar = (1.0 - smoothstep(-0.2, 0.2, sd_round_box(p - vec2(80.0, 86.2), vec2(23.0, 0.45), 0.2)));
        col = mix(col, vec3(0.28, 0.72, 0.78), bar * 0.75);

        color = vec4(col, 1.0);
    }
    """);

struct Numbers { u_cfg: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "earthbound-backgrounds" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let amplitude = number_control("amplitude", 6);
    let frequency = number_control("frequency", 0.08);
    let interlace = toggle("interlace");

    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(EB_FS);
        built = true;
    }

    fill_screen(effect, Numbers {
        float4 { time as f32, amplitude as f32, frequency as f32, if interlace { 1.0 } else { 0.0 } },
    });

    draw_frame("sprites/radio.webp", 3, 0, 4, 1, 57, 24 + 2 * sin(time * 3), 46, 46);
    // Crisp SNES EarthBound-style battle captions inside the framed dialog & HP/PP boxes
    label("STATIC TUNED IN!", 80.0, 7.8, WHITE, 4.3, 1.0);
    label("PIP", 80.0, 82.0, "#7ce8f5", 3.5, 1.0);
    label("HP 248  PP 064", 80.0, 88.3, WHITE, 3.8, 1.0);
}
