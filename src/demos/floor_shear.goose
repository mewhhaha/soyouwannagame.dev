namespace floor_shear_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let TILE = 20.0;
let NEAR = 64.0;

let DOJO_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_tex_bg;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_a;  // time, cam_x, shear_on, far_speed
        vec4 u_b;  // bg_ready, 0, 0, 0
    };

    const float HORIZON_Y = 0.56;

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float noise2(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 w = f * f * (3.0 - 2.0 * f);
        return mix(
            mix(hash12(i), hash12(i + vec2(1.0, 0.0)), w.x),
            mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), w.x),
            w.y
        );
    }

    // Fallback warm sunset sky only used for the instant before bg/sf2-dojo.webp finishes loading
    vec3 fallback_sky(vec2 q) {
        float t = clamp(q.y / HORIZON_Y, 0.0, 1.0);
        vec3 top_c = vec3(0.24, 0.15, 0.36);
        vec3 mid_c = vec3(0.84, 0.38, 0.22);
        vec3 bot_c = vec3(1.0, 0.72, 0.30);
        return t < 0.55 ? mix(top_c, mid_c, t / 0.55) : mix(mid_c, bot_c, (t - 0.55) / 0.45);
    }

    // Crisp perspective row-sheared Japanese wooden dojo floor
    vec3 eval_dojo_floor(vec2 q, float cam, bool shear, float far_spd) {
        float d = clamp((q.y - HORIZON_Y) / (1.0 - HORIZON_Y), 0.0005, 1.0);
        float s = shear ? mix(far_spd, 1.0, d) : 1.0;

        // Per-row horizontal shear: every row slides by camera pan in its own scaled plank units!
        float phase = cam / 20.0;
        float u = (q.x - 0.5) * (5.2 / s) + phase * 0.85;
        float z = shear ? (1.0 / s) : (1.0 + d * 4.5);

        float col_i = floor(u);
        float col_f = fract(u);
        float stagger = mod(abs(col_i), 2.0) * 0.5 + mod(abs(col_i), 3.0) * 0.17;
        float depth_coord = z * 1.12 + stagger;
        float row_i = floor(depth_coord);
        float row_f = fract(depth_coord);

        // Rich Japanese cedar & honey-oak wood plank shading
        float board_tone = 0.82 + 0.30 * hash12(vec2(col_i, row_i));
        float alt_warm = mod(abs(col_i + row_i), 2.0) < 0.5 ? 1.06 : 0.92;
        float grain = noise2(vec2(u * 14.0 + col_i * 3.1, depth_coord * 2.2)) * 0.65
                    + noise2(vec2(u * 36.0, depth_coord * 5.5)) * 0.35;
        float grain_streak = 0.86 + 0.24 * sin(col_f * 24.0 + grain * 6.5);

        vec3 honey = vec3(0.70, 0.43, 0.21);
        vec3 cedar = vec3(0.50, 0.27, 0.13);
        vec3 wood = mix(cedar, honey, clamp(0.45 + 0.45 * grain, 0.0, 1.0)) * board_tone * alt_warm * grain_streak;

        // Crisp beveled dark plank seams (perspective lines converging to vanishing point!)
        float v_seam_w = clamp(0.032 / max(s, 0.16), 0.028, 0.09);
        float v_seam = 1.0 - smoothstep(v_seam_w * 0.4, v_seam_w, min(col_f, 1.0 - col_f));
        float h_seam_w = clamp(0.030 + 0.035 * (1.0 - d), 0.025, 0.085);
        float h_seam = 1.0 - smoothstep(h_seam_w * 0.4, h_seam_w, min(row_f, 1.0 - row_f));

        // Subtle sunlit highlight lip next to each longitudinal plank groove
        float bevel_hi = smoothstep(v_seam_w, v_seam_w * 2.6, col_f) * (1.0 - smoothstep(v_seam_w * 2.6, v_seam_w * 5.0, col_f));
        wood += vec3(0.14, 0.09, 0.04) * bevel_hi * d;

        // Dark wooden joinery pegs near each cross-board joint
        float peg_y = min(row_f, 1.0 - row_f);
        if (peg_y > 0.06 && peg_y < 0.14) {
            float peg_d = min(length(vec2(col_f - 0.24, peg_y - 0.10)), length(vec2(col_f - 0.76, peg_y - 0.10)));
            wood *= 1.0 - 0.55 * (1.0 - smoothstep(0.015, 0.032, peg_d));
        }

        // Apply crisp dark plank joints
        float seam = max(v_seam, h_seam * 0.85);
        wood = mix(wood, vec3(0.12, 0.065, 0.045), seam * 0.90);

        // Warm golden sunset specular reflection across the polished dojo veranda boards!
        float sun_x = (q.x - (0.44 - cam * 0.0003)) * 2.5;
        float sheen = exp(-sun_x * sun_x * 1.4) * (1.0 - d * 0.45) * (1.0 - seam * 0.8);
        wood += vec3(0.55, 0.28, 0.09) * sheen * (0.42 + 0.28 * grain);

        // Subtle warm sunset mist near horizon + slight foreground vignette depth
        float haze = (1.0 - d) * (1.0 - d) * 0.52;
        vec3 haze_col = vec3(0.26, 0.16, 0.24);
        wood = mix(wood, haze_col, haze);
        wood *= 0.82 + 0.24 * (1.0 - abs(q.x - 0.5) * 0.9);
        return wood;
    }

    void main() {
        float cam = u_a.y;
        bool shear = u_a.z > 0.5;
        float far_spd = u_a.w;
        bool bg_ready = u_b.x > 0.5;

        // Above the wooden dojo deck: painted sunset dojo sky with gentle camera parallax!
        if (uv.y < HORIZON_Y) {
            vec3 sky;
            if (bg_ready) {
                float cam_norm = clamp(cam / 150.0, -1.0, 1.0);
                vec2 bg_uv = vec2(clamp(uv.x * 0.88 + 0.06 + cam_norm * 0.055, 0.002, 0.998), uv.y * 1.04);
                sky = texture(u_tex_bg, bg_uv).rgb;
            } else {
                sky = fallback_sky(uv);
            }
            // Subtle warm mist softening the base of the temple right onto the wooden dojo deck
            float base_mist = exp(-max(HORIZON_Y - uv.y, 0.0) * 28.0);
            sky = mix(sky, vec3(0.18, 0.11, 0.19), base_mist * 0.52);

            // Crisp dark-timber dojo veranda curb beam separating courtyard backdrop & wooden floor
            if (uv.y > HORIZON_Y - 0.015) {
                float beam_t = (uv.y - (HORIZON_Y - 0.015)) / 0.015;
                vec3 beam = mix(vec3(0.28, 0.15, 0.09), vec3(0.11, 0.06, 0.05), beam_t);
                sky = beam;
            }
            color = vec4(clamp(sky, 0.0, 1.0), 1.0);
            return;
        }

        // 4x supersampled GPU row-sheared wooden dojo floor for silky-crisp lines at 960x600!
        vec2 px = vec2(1.0 / 960.0, 1.0 / 600.0);
        vec3 acc = vec3(0.0);
        for (int i = 0; i < 4; i++) {
            vec2 off = i == 0 ? vec2(-0.25, -0.35)
                     : i == 1 ? vec2(0.35, -0.25)
                     : i == 2 ? vec2(-0.35, 0.25)
                     : vec2(0.25, 0.35);
            acc += eval_dojo_floor(uv + off * px, cam, shear, far_spd);
        }
        vec3 col = acc * 0.25;

        // Soft cast shadow lip directly beneath the dojo veranda curb beam
        float curb_sh = exp(-max(uv.y - HORIZON_Y, 0.0) * 48.0);
        col *= 1.0 - curb_sh * 0.45;

        col += (hash12(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    a: float4,
    b: float4,
}

var effect = gfx::Pipeline { 0 };
var bg_tex = gfx::Texture { 0 };
var bg_smp = gfx::Sampler { 0 };
var built = false;
var bg_ready = false;

fn camera(time: f64) -> f64 { 150.0 * sin(time * 0.75) }

fn draw_arrow(x: f64, y: f64, length: f64, col: const u8[:]) {
    line_w(x, y, x + length, y, col, 0.85);
    let dir = if length < 0.0 { 1.0 } else { -1.0 };
    if abs(length) > 2.5 {
        line_w(x + length, y, x + length + dir * 2.4, y - 1.8, col, 0.85);
        line_w(x + length, y, x + length + dir * 2.4, y + 1.8, col, 0.85);
    }
}

fn draw_sf2_hud(time: f64) {
    // Classic Street Fighter II arcade health bars & timer at the top!
    let bar_y = 4.2;
    let bar_h = 4.2;
    let bar_w = 56.0;

    // Subtle dark backing strip for crisp arcade readability
    opacity(0.62);
    round_rect(8.5, 3.2, 143.0, 6.2, 1.2, "#0b0816");
    opacity(1.0);

    // Left (VALE) health bar
    rect(10.0, bar_y, bar_w, bar_h, "#b81d2a");
    let vale_hp = 0.84;
    rect(10.0 + bar_w * (1.0 - vale_hp), bar_y, bar_w * vale_hp, bar_h, "#ffd633");
    box(10.0, bar_y, bar_w, bar_h, WHITE);

    // Right (JO) health bar
    rect(94.0, bar_y, bar_w, bar_h, "#b81d2a");
    let jo_hp = 0.76;
    rect(94.0, bar_y, bar_w * jo_hp, bar_h, "#ffd633");
    box(94.0, bar_y, bar_w, bar_h, WHITE);

    // Center KO emblem & arcade countdown timer
    round_rect(72.0, 2.8, 16.0, 7.0, 1.2, "#1c1230");
    box(72.0, 2.8, 16.0, 7.0, SUN);
    label("KO", 80.0, 4.1, SUN, 4.4, 1.0);

    let sec = 99.0 - floor((time * 0.4) % 40.0);
    label("VALE", 10.5, 10.2, WHITE, 3.6);
    label("JO", 149.5, 10.2, SUN, 3.6, 2.0);
    label_number(sec, 0, 80.0, 10.4, WHITE, 4.2, 1.0);
}

export "floor-shear" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(DOJO_FS);
        bg_tex = gfx::texture2d(960, 600);
        bg_smp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    if !bg_ready {
        bg_ready = gpu_upload_art(bg_tex.id, "bg/sf2-dojo.webp");
    }

    let shear = toggle("shear");
    let far = number_control("far", 0.12);
    let cam = camera(time);

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, bg_tex, bg_smp);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { time as f32, cam as f32, if shear { 1.0 } else { 0.0 }, far as f32 },
        float4 { if bg_ready { 1.0 } else { 0.0 }, 0.0, 0.0, 0.0 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    // Animated martial artists (Vale & Jo) in lively Street Fighter II breathing/fighting stances!
    let foot_y = 89.0;
    let stance_shift = sin(time * 2.2) * 1.6;
    let vale_x = 56.0 + stance_shift;
    let jo_x = 104.0 - stance_shift;

    let vale_bob = sin(time * 5.2);
    let jo_bob = sin(time * 5.2 + 1.9);
    let vale_sy = 1.0 + 0.032 * vale_bob;
    let jo_sy = 1.0 + 0.032 * jo_bob;

    // Ground contact shadows anchored onto the wooden dojo floorboards
    ell(vale_x, foot_y - 1.2, 14.5, 3.0, "rgba(12, 8, 20, 0.48)");
    ell(jo_x, foot_y - 1.2, 14.5, 3.0, "rgba(12, 8, 20, 0.48)");

    // Draw Vale (left, facing right, aspect 0.974) with breathing squash-and-stretch anchored at feet
    save();
    translate(vale_x, foot_y);
    scale(1.0 / sqrt(vale_sy), vale_sy);
    actor(0, 0, STAND, 3.65, "base", "boxer");
    restore();

    // Draw Jo (right, facing left, aspect 0.7865) with breathing squash-and-stretch anchored at feet
    save();
    translate(jo_x, foot_y);
    scale(1.0 / sqrt(jo_sy), jo_sy);
    actor(0, 0, STAND, 3.65, "base", "challenger", true);
    restore();

    // Classic arcade health bars & timer HUD
    draw_sf2_hud(time);

    // Pedagogical row-velocity arrows comparing far (horizon) vs near (bottom) row shear speed!
    let velocity = 150.0 * 0.75 * cos(time * 0.75) / TILE;
    let top_spd = if shear { far } else { 1.0 };

    opacity(0.68);
    round_rect(2.5, 57.5, 34.0, 8.2, 1.2, "#0c0a18");
    round_rect(2.5, 89.2, 34.0, 8.2, 1.2, "#0c0a18");
    opacity(1.0);

    label("far", 4.2, 59.6, WHITE, 3.8);
    draw_arrow(23.0, 61.6, clamp(-velocity * NEAR * top_spd * 0.055, -11.5, 11.5), "#7ae8ff");

    label("near", 4.2, 91.3, WHITE, 3.8);
    draw_arrow(23.0, 93.3, clamp(-velocity * NEAR * 0.055, -11.5, 11.5), SUN);
}
