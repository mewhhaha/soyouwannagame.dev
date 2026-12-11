namespace colour_grading_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let GRADE_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D t_scene;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctl; // x: grade_id (0..4), y: before_id (0..4), z: strength (0..1), w: before_strength
        vec4 u_wipe; // x: wipe_uv_x (0..1.1), y: hover_flag, z: time, w: 0
    };

    float luma_of(vec3 c) {
        return dot(c, vec3(0.2126, 0.7152, 0.0722));
    }

    // Smooth filmic S-curve contrast around mid-grey.
    vec3 contrast_curve(vec3 c, float amount) {
        vec3 s = c * c * (3.0 - 2.0 * c);
        vec3 linear_c = clamp((c - 0.5) * amount + 0.5, 0.0, 1.0);
        float blend = clamp((amount - 1.0) * 0.45, 0.0, 0.55);
        return mix(linear_c, mix(c, s, clamp(amount - 0.65, 0.0, 1.0)), blend);
    }

    // Complete LUT-equivalent colour grade: temperature/tint, saturation, contrast, lift/gamma/gain.
    vec3 apply_grade(vec3 c, int g) {
        if (g == 0) return c;

        vec3 shadow_tint = vec3(1.0);
        vec3 mid_tint = vec3(1.0);
        vec3 hi_tint = vec3(1.0);
        vec3 lift = vec3(0.0);
        float sat = 1.0;
        float contr = 1.0;
        float gam = 1.0;

        if (g == 1) {
            // Teal and orange: cool teal shadows, warm amber highlights, punchy cinema contrast.
            shadow_tint = vec3(0.56, 0.96, 1.16);
            mid_tint = vec3(1.03, 0.98, 0.94);
            hi_tint = vec3(1.22, 0.99, 0.64);
            lift = vec3(0.00, 0.025, 0.04);
            sat = 1.16;
            contr = 1.22;
            gam = 1.02;
        } else if (g == 2) {
            // Cold horror: desaturated steel-cyan, crushed midtones, stark chilling contrast.
            shadow_tint = vec3(0.62, 0.92, 1.08);
            mid_tint = vec3(0.76, 0.94, 1.02);
            hi_tint = vec3(0.84, 0.95, 1.04);
            lift = vec3(0.00, 0.012, 0.024);
            sat = 0.32;
            contr = 1.38;
            gam = 1.32;
        } else if (g == 3) {
            // Warm nostalgia: lifted milky golden blacks, soft vintage contrast, warm amber wash.
            shadow_tint = vec3(1.06, 0.92, 0.80);
            mid_tint = vec3(1.08, 0.97, 0.84);
            hi_tint = vec3(1.14, 1.01, 0.78);
            lift = vec3(0.11, 0.082, 0.055);
            sat = 0.78;
            contr = 0.82;
            gam = 0.90;
        } else {
            // Bleach bypass: silver-retention look, severely desaturated with crisp metallic contrast.
            shadow_tint = vec3(0.88, 0.94, 1.02);
            mid_tint = vec3(0.96, 0.98, 1.00);
            hi_tint = vec3(1.04, 1.03, 1.00);
            lift = vec3(0.00, 0.00, 0.008);
            sat = 0.24;
            contr = 1.72;
            gam = 1.14;
        }

        float l = luma_of(c);
        vec3 v = mix(vec3(l), c, sat);
        v = clamp(v, 0.0, 1.0);
        v = contrast_curve(v, contr);
        v = pow(max(v, vec3(0.0)), vec3(gam));

        // 3-zone split tone (shadow / midtone / highlight gain).
        float l2 = luma_of(v);
        float w_hi = smoothstep(0.45, 0.92, l2);
        float w_sh = 1.0 - smoothstep(0.06, 0.55, l2);
        float w_mid = max(0.0, 1.0 - w_hi - w_sh);
        vec3 gain = shadow_tint * w_sh + mid_tint * w_mid + hi_tint * w_hi;
        v = v * gain;

        // Lift blacks without clipping highlights.
        v = lift + v * (1.0 - lift);
        return clamp(v, 0.0, 1.0);
    }

    vec3 graded(vec3 c, int g, float amt) {
        return mix(c, apply_grade(c, g), clamp(amt, 0.0, 1.0));
    }

    // Crisp HSV rainbow swatch for the right portion of the LUT bar.
    vec3 spectrum(float h) {
        vec3 p = abs(fract(vec3(h) + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
        return clamp(p - 1.0, 0.0, 1.0);
    }

    void main() {
        int cur_g = int(floor(u_ctl.x + 0.5));
        int prev_g = int(floor(u_ctl.y + 0.5));
        float amt = u_ctl.z;
        float prev_amt = u_ctl.w;
        float wipe_x = u_wipe.x;

        vec3 base = texture(t_scene, uv).rgb;
        vec3 col = uv.x < wipe_x ? graded(base, cur_g, amt) : graded(base, prev_g, prev_amt);

        // Subtle atmospheric mood vignette on cinematic grades (Horror / Bleach / Teal).
        float vig_amt = (cur_g == 2 ? 0.28 : (cur_g == 4 ? 0.22 : (cur_g == 1 ? 0.14 : (cur_g == 3 ? 0.10 : 0.0))));
        float vig_prev = (prev_g == 2 ? 0.28 : (prev_g == 4 ? 0.22 : (prev_g == 1 ? 0.14 : (prev_g == 3 ? 0.10 : 0.0))));
        float v_str = uv.x < wipe_x ? vig_amt * amt : vig_prev * prev_amt;
        float rad = length((uv - vec2(0.5, 0.45)) * vec2(1.1, 1.0));
        col *= 1.0 - smoothstep(0.42, 0.95, rad) * v_str;

        // Crisp anti-aliased wipe line above the LUT bar.
        if (wipe_x > 0.002 && wipe_x < 0.998 && uv.y < 0.875) {
            float dx = abs(uv.x - wipe_x) * 960.0;
            col = mix(col, vec3(0.04, 0.05, 0.08), (1.0 - smoothstep(1.2, 2.8, dx)) * 0.72);
            col = mix(col, vec3(1.0), 1.0 - smoothstep(0.5, 1.3, dx));
        }

        // Bottom LUT lookup bar: before-and-after luminance ramp + spectrum swatches.
        if (uv.y >= 0.875) {
            vec3 bar = vec3(0.045, 0.048, 0.068);
            // Crisp top separator line.
            float sep = 1.0 - smoothstep(0.0, 1.5, (uv.y - 0.875) * 600.0);
            bar = mix(bar, vec3(0.24, 0.27, 0.38), sep);

            float lx = (uv.x - 0.03) / 0.94;
            float ly = (uv.y - 0.892) / 0.090;
            if (lx >= 0.0 && lx <= 1.0 && ly >= 0.0 && ly <= 1.0) {
                vec3 sample_in;
                if (lx < 0.64) {
                    // Smooth neutral 0..1 grayscale ramp.
                    float t = lx / 0.64;
                    sample_in = vec3(t);
                } else if (lx > 0.655) {
                    // Vibrant colour spectrum ramp to show hue shifts clearly.
                    float h = (lx - 0.655) / 0.345;
                    sample_in = mix(vec3(0.45), spectrum(h), 0.78);
                } else {
                    sample_in = bar;
                }
                if (lx < 0.64 || lx > 0.655) {
                    if (ly < 0.46) {
                        bar = sample_in;
                    } else if (ly > 0.54) {
                        bar = graded(sample_in, cur_g, amt);
                    }
                }
            }
            col = bar;
        }

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers { u_ctl: float4, u_wipe: float4 }

var effect = gfx::Pipeline { 0 };
var scene_tex = gfx::Texture { 0 };
var samp = gfx::Sampler { 0 };
var built = false;

var manual = false;
var last_grade = 1.0;
var last_strength = 1.0;
let PERIOD = 4.0;

fn smooth_t(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

fn paint_scene(time: f64) {
    buffer_start(960, 600, 6);
    artwork("valley");
    draw_prop("fir", 120, 24, 34, 52);
    draw_prop("lantern", 17, 60, 9, 18);
    draw_prop("crate", 108, 67, 13, 13);
    actor(78, 84, walk(time * 0.6), 2.1, "base", "rogue");
    buffer_end();
    gpu_upload_buffer(scene_tex.id);
}

export "colour-grading" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(GRADE_FS);
        scene_tex = gfx::texture2d(960, 600);
        samp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }

    let pick = clamp(number_control("grade", 1.0), 0.0, 4.0) as i64;
    let strength = clamp(number_control("strength", 1.0), 0.0, 1.0);
    if (pick as f64 != last_grade || strength != last_strength) && time > 0.2 { manual = true; }
    last_grade = pick as f64;
    last_strength = strength;

    let step = floor(time / PERIOD) as i64;
    let g = if manual { pick } else { step % 5 };
    let before = if manual || hover { 0 } else { (step + 4) % 5 };
    let amount = if manual { strength } else { 1.0 };
    let before_amount = if hover { 1.0 } else { amount };
    let wipe = if hover { clamp(px, 0.0, 160.0) } else if manual { 165.0 } else { 175.0 * smooth_t(0.0, 1.6, time - step * PERIOD) };

    paint_scene(time);

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, scene_tex, samp);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { g as f32, before as f32, amount as f32, before_amount as f32 },
        float4 { (wipe / 160.0) as f32, if hover { 1.0 } else { 0.0 }, time as f32, 0.0 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    // Crisp grade badge in top-left corner.
    opacity(0.72);
    round_rect(3.0, 3.0, 44.0, 8.0, 2.0, "#0b0d18");
    opacity(1.0);
    if g == 0 {
        label("0 NEUTRAL", 5.5, 5.1, WHITE, 3.8, 0.0);
    } else if g == 1 {
        label("1 TEAL & ORANGE", 5.5, 5.1, GOLD, 3.8, 0.0);
    } else if g == 2 {
        label("2 COLD HORROR", 5.5, 5.1, SKY, 3.8, 0.0);
    } else if g == 3 {
        label("3 WARM NOSTALGIA", 5.5, 5.1, "#ffca96", 3.8, 0.0);
    } else {
        label("4 BLEACH BYPASS", 5.5, 5.1, "#d8dfee", 3.8, 0.0);
    }
    if hover && wipe < 130.0 {
        opacity(0.72);
        round_rect(133.0, 3.0, 24.0, 8.0, 2.0, "#0b0d18");
        opacity(1.0);
        label("ORIGINAL", 154.5, 5.1, STONE, 3.8, 2.0);
    }
}
