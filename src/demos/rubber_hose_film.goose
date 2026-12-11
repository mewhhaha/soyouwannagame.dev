namespace rubber_hose_film_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// 1930s Cuphead-style rubber-hose animation staged at 960 x 600 using the lush hand-painted
// watercolor backdrop and pie-eyed cartoon hero, then finished in a GPU 1930s Technicolor
// film post-processing shader (line boil, gate weave, halation bloom, vintage tint, grain,
// organic scratches/hairs, and spotlight vignette).

let FILM_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_scene;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;   // time, boil, grain, frame24
        vec4 u_opts;   // tint_on, dust_on, vig_on, bloom_on
        vec4 u_ptr;    // vig_cx_uv, vig_cy_uv, boil_step, held12
    };

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float hash13(vec3 p3) {
        p3 = fract(p3 * 0.1031);
        p3 += dot(p3, p3.zyx + 31.32);
        return fract((p3.x + p3.y) * p3.z);
    }

    float vnoise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
                   mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
    }

    vec3 sample_scene(vec2 q) {
        return texture(u_scene, clamp(q, vec2(0.002), vec2(0.998))).rgb;
    }

    float luma(vec3 c) {
        return dot(c, vec3(0.299, 0.587, 0.114));
    }

    void main() {
        float t = u_time.x;
        float boil = u_time.y;
        float grain_amt = u_time.z;
        float frame24 = u_time.w;

        bool tint_on = u_opts.x > 0.5;
        bool dust_on = u_opts.y > 0.5;
        bool vig_on = u_opts.z > 0.5;
        bool bloom_on = u_opts.w > 0.5;

        float boil_step = u_ptr.z;   // cycles 0, 1, 2 at 8 fps (three hand-inked redraws)
        float held12 = u_ptr.w;

        // 1. Subtle 1930s film projector gate weave (gentle physical film-frame sway).
        vec2 weave = vec2(
            (hash12(vec2(frame24, 1.3)) - 0.5) * 0.0014 + 0.0008 * sin(t * 2.7),
            (hash12(vec2(frame24, 5.7)) - 0.5) * 0.0022 + 0.0011 * cos(t * 3.1)
        ) * clamp(0.35 + 0.35 * grain_amt + 0.25 * boil, 0.0, 1.35);

        vec2 base_uv = uv + weave;

        // 2. Hand-drawn cel line boil (3-frame 8fps ink redraw shimmer, strongest near inked lines).
        vec2 px_step = vec2(1.0 / 960.0, 1.0 / 600.0);
        if (boil > 0.001) {
            float l_l = luma(sample_scene(base_uv - vec2(px_step.x * 2.0, 0.0)));
            float l_r = luma(sample_scene(base_uv + vec2(px_step.x * 2.0, 0.0)));
            float l_u = luma(sample_scene(base_uv - vec2(0.0, px_step.y * 2.0)));
            float l_d = luma(sample_scene(base_uv + vec2(0.0, px_step.y * 2.0)));
            float edge = clamp((abs(l_r - l_l) + abs(l_d - l_u)) * 3.8, 0.0, 1.0);
            vec2 seed = vec2(boil_step * 27.3, boil_step * 14.9);
            vec2 coarse = vec2(
                vnoise(uv * vec2(19.0, 12.0) + seed) - 0.5,
                vnoise(uv * vec2(19.0, 12.0) + seed + vec2(31.7, 17.3)) - 0.5
            );
            vec2 fine = vec2(
                vnoise(uv * vec2(52.0, 34.0) + seed + vec2(7.1, 41.2)) - 0.5,
                vnoise(uv * vec2(52.0, 34.0) + seed + vec2(59.4, 23.8)) - 0.5
            );
            // Ink contours shimmer noticeably while open watercolor fills stay gently organic.
            float amp = boil * (0.0016 + 0.0038 * edge);
            base_uv += (coarse * 0.65 + fine * 0.35) * amp * vec2(1.0, 1.6);
        }

        vec3 col = sample_scene(base_uv);

        // 3. Soft 1930s optical lens blur, warm highlight bloom & subtle red/cyan Technicolor halation.
        if (bloom_on) {
            vec3 blur_sum = vec3(0.0);
            for (int k = 0; k < 12; k++) {
                float a = float(k) * 0.52359877 + 0.13;
                float r = (k % 2 == 0) ? 0.0065 : 0.0155;
                vec2 off = vec2(cos(a) * r, sin(a) * r * 1.6);
                blur_sum += sample_scene(base_uv + off);
            }
            blur_sum /= 12.0;
            float bl = luma(blur_sum);
            float spill = max(0.0, bl - 0.54) * 0.72;
            col = mix(col, blur_sum, 0.26) + vec3(spill * 1.06, spill * 0.96, spill * 0.78);

            // Subtle 2-strip/3-strip Technicolor red-orange / cyan registration halation.
            float hal_r = sample_scene(base_uv + vec2(0.0022, 0.0005)).r;
            float hal_b = sample_scene(base_uv - vec2(0.0022, 0.0005)).b;
            col.r = mix(col.r, hal_r, 0.32);
            col.b = mix(col.b, hal_b, 0.28);
        }

        // 4. Warm vintage 1930s Technicolor color grade & gently lifted sepia blacks.
        if (tint_on) {
            float l = luma(col);
            // Classic warm cream highlights, terracotta reds, soft turquoise greens.
            vec3 tech = vec3(
                col.r * 1.06 + col.g * 0.06 - col.b * 0.02,
                col.r * 0.05 + col.g * 0.96 + col.b * 0.04,
                col.r * 0.02 + col.g * 0.09 + col.b * 0.79
            );
            vec3 sepia = vec3(l * 1.15, l * 0.98, l * 0.74);
            col = mix(tech, sepia, 0.34);
            col = vec3(0.055, 0.044, 0.030) + col * 0.90;
        }

        // 5. Soft celluloid film grain (fine + medium silver halide) and arc-lamp flicker.
        if (grain_amt > 0.001) {
            vec2 g_coord = floor(gl_FragCoord.xy / 1.4);
            float g_fine = hash13(vec3(g_coord, frame24 * 1.7 + 3.0)) - 0.5;
            float g_med = vnoise(uv * vec2(260.0, 165.0) + vec2(frame24 * 13.7, frame24 * 29.1)) - 0.5;
            float lum_w = 0.65 + 0.55 * (1.0 - abs(luma(col) * 2.0 - 1.0));
            float g = (g_fine * 0.62 + g_med * 0.38) * 0.16 * grain_amt * lum_w;
            float flicker = 1.0 + (hash12(vec2(frame24, 7.13)) - 0.5) * 0.09 * grain_amt;
            col = (col + vec3(g, g * 0.96, g * 0.88)) * flicker;
        }

        // 6. Organic vertical film scratches, projector gate hairs, and celluloid dust specks.
        if (dust_on) {
            // Vertical organic scratches wavering down the print.
            for (int s = 0; s < 3; s++) {
                float fs = float(s);
                float show = hash13(vec3(held12, fs, 14.0));
                if (show < 0.72) {
                    float sx = hash13(vec3(held12, fs, 11.0));
                    float top_y = hash13(vec3(held12, fs, 12.0)) * 0.45;
                    float len_y = 0.25 + hash13(vec3(held12, fs, 13.0)) * 0.75;
                    float sway = 0.005 * sin(uv.y * 13.0 + fs * 2.4 + held12);
                    float dx = abs(uv.x - sx - sway);
                    float w = 0.0009 + 0.0008 * hash13(vec3(held12, fs, 15.0));
                    if (uv.y > top_y && uv.y < top_y + len_y && dx < w * 2.2) {
                        float line_a = 1.0 - smoothstep(w * 0.4, w * 2.0, dx);
                        bool bright = hash13(vec3(held12, fs, 16.0)) > 0.35;
                        vec3 sc = bright ? vec3(0.97, 0.93, 0.84) : vec3(0.14, 0.11, 0.09);
                        col = mix(col, sc, line_a * (bright ? 0.52 : 0.45));
                    }
                }
            }
            // Emulsion dust specks (dark blotches & bright pinholes).
            for (int d = 0; d < 9; d++) {
                float fd = float(d);
                vec2 pos = vec2(hash13(vec3(held12, fd, 21.0)), hash13(vec3(held12, fd, 22.0)));
                float rad = 0.0022 + hash13(vec3(held12, fd, 23.0)) * 0.0045;
                vec2 dd = (uv - pos) * vec2(1.6, 1.0);
                // Slightly irregular organic speck shape.
                float ang = atan(dd.y, dd.x);
                float r_eff = rad * (0.82 + 0.32 * sin(ang * 3.0 + fd * 4.1));
                float dist = length(dd);
                if (dist < r_eff) {
                    float a = 1.0 - smoothstep(r_eff * 0.45, r_eff, dist);
                    bool dark = hash13(vec3(held12, fd, 24.0)) < 0.7;
                    vec3 sp = dark ? vec3(0.08, 0.06, 0.05) : vec3(0.98, 0.96, 0.88);
                    col = mix(col, sp, a * 0.78);
                }
            }
            // Occasional tiny curved projector hair near a corner.
            if (hash12(vec2(held12, 53.0)) < 0.45) {
                vec2 hc = vec2(
                    mix(0.06, 0.94, step(0.5, hash12(vec2(held12, 54.0)))),
                    0.12 + 0.76 * hash12(vec2(held12, 55.0))
                );
                vec2 hd = (uv - hc) * vec2(1.6, 1.0);
                float ring_d = abs(length(hd) - 0.032);
                float ang = atan(hd.y, hd.x);
                if (ring_d < 0.0025 && ang > -0.6 && ang < 1.1) {
                    float ha = 1.0 - smoothstep(0.0006, 0.0024, ring_d);
                    col = mix(col, vec3(0.09, 0.07, 0.06), ha * 0.65);
                }
            }
        }

        // 7. Smooth vintage cinema spotlight & corner vignette (tracks pointer on hover).
        if (vig_on) {
            vec2 vd = (uv - u_ptr.xy) * vec2(1.38, 1.28);
            float v = 1.0 - 0.72 * smoothstep(0.38, 1.18, length(vd));
            // Subtle rounded 1930s film-gate frame corners.
            vec2 corner = max(abs(uv - 0.5) - vec2(0.455, 0.445), vec2(0.0));
            float gate = 1.0 - smoothstep(0.038, 0.052, length(corner * vec2(1.6, 1.0)));
            col *= v * mix(0.28, 1.0, gate);
        }

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_time: float4,
    u_opts: float4,
    u_ptr: float4,
}

var effect = gfx::Pipeline { 0 };
var scene_tex = gfx::Texture { 0 };
var linear_smp = gfx::Sampler { 0 };
var built = false;

fn flag(name: const u8[:]) -> f32 {
    return if toggle(name) { 1.0 } else { 0.0 };
}

fn draw_cartoon_sun(cx: f64, cy: f64, ph: f64) {
    save();
    translate(cx, cy);
    rotate(0.11 * sin(ph * 0.5));
    // Soft golden watercolor sun aura.
    radial_glow(0, 0, 20, "#ffe89666", "#ffe89600");
    // Stylized 1930s swaying wavy sun rays.
    for i in 12 {
        let a = i * PI / 6.0 + 0.06 * sin(ph + i);
        let r0 = 9.2;
        let r1 = if i % 2 == 0 { 13.6 } else { 12.0 };
        line_w(cos(a) * r0, sin(a) * r0, cos(a) * r1, sin(a) * r1, "#4e3927", 2.0);
        line_w(cos(a) * r0, sin(a) * r0, cos(a) * r1, sin(a) * r1, "#ffd866", 1.1);
    }
    // Inked cartoon sun face.
    ell(0, 0, 9.6, 9.6, "#2c2018");
    ell(0, 0, 8.5, 8.5, "#ffd868");
    ell(-1.6, -1.8, 5.2, 4.6, "#ffea9c");
    // Pie-cut eyes & rosy cheeks.
    ell(-3.2, -1.2, 1.2, 1.8, "#221a16");
    ell(3.2, -1.2, 1.2, 1.8, "#221a16");
    ell(-2.7, -1.7, 0.55, 0.65, "#ffd868");
    ell(3.7, -1.7, 0.55, 0.65, "#ffd868");
    opacity(0.45);
    ell(-5.0, 1.2, 1.6, 1.0, "#e86a58");
    ell(5.0, 1.2, 1.6, 1.0, "#e86a58");
    opacity(1.0);
    arc_stroke(0, 0.5, 4.2, 0.25, PI - 0.25, "#221a16", 1.0);
    restore();
}

fn draw_cloud_puff(cx: f64, cy: f64, s: f64) {
    opacity(0.32);
    ell(cx - 5.5 * s, cy + 1.0 * s, 5.2 * s, 2.8 * s, "#fff7e6");
    ell(cx, cy - 0.8 * s, 6.8 * s, 3.6 * s, "#fffaf0");
    ell(cx + 5.8 * s, cy + 1.1 * s, 4.8 * s, 2.6 * s, "#fff5e0");
    opacity(1.0);
}

fn draw_music_note(x: f64, y: f64, alpha: f64) {
    if alpha <= 0.02 { return; }
    opacity(alpha);
    ell(x, y, 1.6, 1.2, "#1f181a");
    line_w(x + 1.3, y, x + 1.3, y - 5.2, "#1f181a", 0.9);
    line_w(x + 1.3, y - 5.2, x + 3.8, y - 4.0, "#1f181a", 1.1);
    opacity(1.0);
}

fn paint_stage(time: f64) {
    buffer_start(960, 600, 6);

    // Classic 1930s animation on twos (12 poses per second).
    let t12 = floor(time * 12.0) / 12.0;
    let ph = t12 * 6.4;

    // 1. Lush hand-painted 1930s watercolor backdrop.
    draw_image("bg/cuphead-stage.webp", 0.0, 0.0, 160.0, 100.0);

    // 2. Subtle swaying vintage cartoon sun & softly drifting watercolor cloud accents.
    draw_cartoon_sun(78.0, 18.5 + 0.9 * sin(ph * 0.5), ph);
    let drift = (t12 * 2.4) % 195.0;
    draw_cloud_puff(drift - 18.0, 29.0 + 0.6 * sin(ph * 0.3), 1.0);
    draw_cloud_puff(((drift + 98.0) % 195.0) - 18.0, 22.0 + 0.6 * cos(ph * 0.3), 0.78);

    // 3. Jaunty rubber-hose bounce, squash/stretch, and rhythmic foot-tap for our pie-eyed hero!
    let bounce = abs(sin(ph));
    let hop = 3.8 * bounce * bounce;
    let stretch = (bounce - 0.45) * 0.16;
    let sx = 1.0 - stretch * 0.85;
    let sy = 1.0 + stretch;
    let sway_x = 4.2 * sin(ph * 0.5);
    let lean = 0.085 * sin(ph * 0.5);
    let foot_x = 80.0 + sway_x;
    let foot_y = 92.0;

    // Grounded contact shadow on the grassy dirt path (shrinks softly as he hops).
    opacity(0.36 - 0.10 * bounce);
    ell(foot_x, foot_y + 0.6, (16.5 - 3.2 * bounce) * sx, 3.2 - 0.6 * bounce, "#24331d");
    opacity(1.0);

    // Subtle jaunty beat dust puffs on the downbeat tap.
    let tap = max(0.0, 1.0 - bounce * 4.2);
    if tap > 0.05 {
        opacity(0.45 * tap);
        ell(foot_x - 13.0 - 4.0 * (1.0 - tap), foot_y - 0.5, 3.2 * tap, 1.6 * tap, "#f5ead4");
        ell(foot_x + 13.0 + 4.0 * (1.0 - tap), foot_y - 0.5, 3.2 * tap, 1.6 * tap, "#f5ead4");
        opacity(1.0);
    }

    // Draw the 6-frame animated 1930s rubber-hose teacup hero pivoting cleanly at his cartoon shoes!
    let cat_frame = floor(t12 * 10.0) % 4.0;
    let cat_h = 54.0;
    let cat_w = cat_h;
    save();
    translate(foot_x, foot_y - hop);
    rotate(lean);
    scale(sx, sy);
    draw_frame("sprites/newsboy.webp", cat_frame, 0.0, 4.0, 1.0, -cat_w * 0.5, -cat_h + 1.5, cat_w, cat_h, false, 0.0);
    restore();

    // Playful floating 1930s music notes rising to the jazz beat.
    let n1 = (t12 * 0.55) % 1.0;
    let n2 = (t12 * 0.55 + 0.5) % 1.0;
    draw_music_note(foot_x + 21.0 + 4.5 * sin(n1 * 5.0), 54.0 - 20.0 * n1, sin(n1 * PI) * 0.85);
    draw_music_note(foot_x - 22.0 - 4.0 * sin(n2 * 5.0), 58.0 - 18.0 * n2, sin(n2 * PI) * 0.8);

    buffer_end();
    gpu_upload_buffer(scene_tex.id);
}

export "rubber-hose-film" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(FILM_FS);
        scene_tex = gfx::texture2d(960, 600);
        linear_smp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }

    let boil = number_control("boil", 1.0);
    let grain = number_control("grain", 1.0);
    let tint = flag("tint");
    let dust = flag("dust");
    let vignette = flag("vignette");
    let bloom = flag("bloom");

    paint_stage(time);

    let frame24 = floor(time * 24.0);
    let held12 = floor(time * 12.0);
    let boil_step = floor(time * 8.0) % 3.0;
    let cx = if hover { clamp(px / 160.0, 0.0, 1.0) } else { 0.5 };
    let cy = if hover { clamp(py / 100.0, 0.0, 1.0) } else { 0.5 };

    let pack = Numbers {
        float4 { time as f32, boil as f32, grain as f32, frame24 as f32 },
        float4 { tint, dust, vignette, bloom },
        float4 { cx as f32, cy as f32, boil_step as f32, held12 as f32 },
    };

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, scene_tex, linear_smp);
    gfx::uniforms(gfx::FRAGMENT, 0, pack);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
