namespace gamma_blending_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let GAMMA_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctl;   // x: linear_flag (0/1), y: time, z: 0, w: 0
        vec4 u_lamps; // x: warm_x, y: warm_y, z: cool_x, w: cool_y (stage units 160x100)
    };

    float hash21(vec2 p) {
        p = fract(p * vec2(127.1, 311.7));
        p += dot(p, p + 34.23);
        return fract(p.x * p.y);
    }

    float vnoise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(
            mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
            mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
            u.y
        );
    }

    // Exact sRGB EOTF (stored value -> physical linear light).
    vec3 to_linear(vec3 s) {
        vec3 v = clamp(s, 0.0, 1.0);
        return mix(v / 12.92, pow(max((v + 0.055) / 1.055, vec3(0.0)), vec3(2.4)), step(0.04045, v));
    }

    // Exact sRGB OETF (physical linear light -> stored value).
    vec3 to_srgb(vec3 l) {
        vec3 v = clamp(l, 0.0, 1.0);
        return mix(12.92 * v, 1.055 * pow(max(v, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, v));
    }

    // Blend two sRGB colours either directly in stored sRGB space or physically in linear light.
    vec3 blend_colors(vec3 a_srgb, vec3 b_srgb, float t, bool is_lin) {
        if (is_lin) {
            return to_srgb(mix(to_linear(a_srgb), to_linear(b_srgb), t));
        }
        return mix(a_srgb, b_srgb, t);
    }

    float sd_round_box(vec2 p, vec2 b, float r) {
        vec2 q = abs(p) - b + vec2(r);
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    }

    float light_pool(vec2 p, vec2 center, float reach) {
        vec2 d = (p - center) * vec2(1.0, 1.18) / reach;
        float k = max(0.0, 1.0 - dot(d, d));
        return k * k;
    }

    void main() {
        bool is_lin = u_ctl.x > 0.5;
        vec2 p = uv * vec2(160.0, 100.0);
        float scene_y = 47.0;

        // Top section: three razor-sharp gradient bars demonstrating sRGB muddy middle vs linear.
        if (p.y < scene_y) {
            vec3 col = vec3(0.055, 0.060, 0.112);

            // Three classic complementary pairs: Red->Green, Blue->Yellow, Magenta->Cyan.
            vec3 c_left[3];
            vec3 c_right[3];
            c_left[0]  = vec3(0.92, 0.12, 0.16);  c_right[0] = vec3(0.14, 0.84, 0.24);
            c_left[1]  = vec3(0.14, 0.28, 0.94);  c_right[1] = vec3(0.98, 0.86, 0.14);
            c_left[2]  = vec3(0.94, 0.14, 0.72);  c_right[2] = vec3(0.10, 0.84, 0.94);

            for (int g = 0; g < 3; g++) {
                float cy = 11.2 + 12.6 * float(g);
                vec2 center = vec2(80.0, cy);
                vec2 half_sz = vec2(72.0, 4.9);
                float d = sd_round_box(p - center, half_sz, 1.4);
                if (d < 0.8) {
                    float t = clamp((p.x - 8.0) / 144.0, 0.0, 1.0);
                    vec3 bar = blend_colors(c_left[g], c_right[g], t, is_lin);
                    // Crisp subtle top bevel highlight and outer rim.
                    float rim = smoothstep(-0.45, 0.15, d);
                    bar = mix(bar, vec3(0.24, 0.28, 0.42), rim * 0.45);
                    float mask = 1.0 - smoothstep(-0.18, 0.18, d);
                    col = mix(col, bar, mask);
                }
            }

            // Crisp white midpoint chevron notches at x = 80 (top and bottom of gradient stack).
            float top_tri = max(abs(p.x - 80.0) - max(0.0, 4.4 - p.y) * 1.15, max(2.2 - p.y, p.y - 4.4));
            float bot_tri = max(abs(p.x - 80.0) - max(0.0, p.y - 42.6) * 1.15, max(42.6 - p.y, p.y - 44.8));
            float notch = 1.0 - smoothstep(-0.18, 0.18, min(top_tri, bot_tri));
            col = mix(col, vec3(0.95, 0.96, 1.0), notch);

            // Clean divider border right above the wall scene.
            float sep = 1.0 - smoothstep(0.0, 0.85, abs(p.y - (scene_y - 0.5)));
            col = mix(col, vec3(0.20, 0.25, 0.38), sep);

            color = vec4(clamp(col, 0.0, 1.0), 1.0);
            return;
        }

        // Bottom section: dark textured stone wall lit by overlapping red and blue spotlights.
        vec2 wp = vec2(p.x, p.y - scene_y);
        float row = floor(wp.y / 6.5);
        float shift = mod(row, 2.0) * 7.5;
        vec2 block_uv = vec2((wp.x + shift) / 15.0, wp.y / 6.5);
        vec2 bid = floor(block_uv);
        vec2 bf = fract(block_uv);

        float mx = smoothstep(0.025, 0.075, bf.x) * smoothstep(0.025, 0.075, 1.0 - bf.x);
        float my = smoothstep(0.045, 0.125, bf.y) * smoothstep(0.045, 0.125, 1.0 - bf.y);
        float seam = mx * my;
        float grain = vnoise(wp * 0.95) * 0.6 + vnoise(wp * 2.4 + 9.2) * 0.4;
        float stone_var = hash21(bid * vec2(3.7, 5.1));

        // Neutral light-mid stone reflectance in sRGB so the lamps drive the colour cleanly.
        float surf_v = (0.64 + 0.12 * stone_var + 0.10 * grain) * mix(0.50, 1.0, seam);
        vec3 wall_srgb = vec3(surf_v * 0.96, surf_v * 0.98, surf_v * 1.03);

        // Two overlapping soft radial spotlights (red-warm on left, blue-cool on right/pointer).
        vec2 w_pos = u_lamps.xy;
        vec2 c_pos = u_lamps.zw;
        float fw = light_pool(p, w_pos, 46.0);
        float fc = light_pool(p, c_pos, 46.0);

        vec3 warm_srgb = vec3(1.0, 0.22, 0.12);
        vec3 cool_srgb = vec3(0.12, 0.47, 1.0);

        // Identical attenuation & ambient in both modes: only the blending colour space changes.
        vec3 lit;
        if (is_lin) {
            vec3 surf_lin = to_linear(wall_srgb);
            vec3 light_lin = vec3(0.012) + to_linear(warm_srgb) * fw + to_linear(cool_srgb) * fc;
            lit = to_srgb(surf_lin * light_lin);
        } else {
            vec3 light_srgb = vec3(0.012) + warm_srgb * fw + cool_srgb * fc;
            lit = clamp(wall_srgb * light_srgb, 0.0, 1.0);
        }

        // Crisp glowing lamp sconces at both spotlight centres.
        for (int k = 0; k < 2; k++) {
            vec2 lp = k == 0 ? w_pos : c_pos;
            vec3 bulb_col = k == 0 ? vec3(1.0, 0.72, 0.58) : vec3(0.66, 0.82, 1.0);
            float d = length(p - lp);
            float shd = 1.0 - smoothstep(1.8, 4.0, length(p - (lp + vec2(0.8, 1.2))));
            lit *= 1.0 - shd * 0.45;
            float ring_m = 1.0 - smoothstep(2.5, 2.9, d);
            float core_m = 1.0 - smoothstep(1.6, 2.0, d);
            float spec_m = 1.0 - smoothstep(0.45, 0.85, length(p - (lp - vec2(0.55, 0.55))));
            lit = mix(lit, vec3(0.16, 0.14, 0.16), ring_m);
            lit = mix(lit, bulb_col, core_m);
            lit = mix(lit, vec3(1.0), spec_m * 0.9);
        }

        color = vec4(clamp(lit, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers { u_ctl: float4, u_lamps: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

let SCENE_Y = 47.0;

export "gamma-blending" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(GAMMA_FS);
        built = true;
    }

    let linear = toggle("linear");
    let wx = 58.0;
    let wy = 74.0;
    let cx = if hover && py > SCENE_Y { clamp(px, 6.0, 154.0) } else { 102.0 + 10.0 * sin(time * 0.7) };
    let cy = if hover && py > SCENE_Y { clamp(py, SCENE_Y + 4.0, 96.0) } else { 74.0 + 6.0 * sin(time * 1.1) };

    fill_screen(effect, Numbers {
        float4 { if linear { 1.0 } else { 0.0 }, time as f32, 0.0, 0.0 },
        float4 { wx as f32, wy as f32, cx as f32, cy as f32 },
    });

    // Crisp mode badge in bottom-right corner.
    opacity(0.76);
    round_rect(114.0, 89.5, 43.0, 7.6, 2.0, "#090b16");
    opacity(1.0);
    if linear {
        label("LINEAR LIGHT", 154.5, 91.4, MOSS, 3.6, 2.0);
    } else {
        label("sRGB (MUDDY)", 154.5, 91.4, RED, 3.6, 2.0);
    }
}
