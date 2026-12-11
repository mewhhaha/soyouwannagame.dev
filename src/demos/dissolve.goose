namespace dissolve_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let DISSOLVE_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D t_bg;
    layout(set = 2, binding = 1) uniform sampler2D t_sprite;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctl; // x: time_loop, y: progress (0..1), z: threshold, w: edge
        vec4 u_cfg; // x: scale (1..8), y: burning (0/1), z: total_time, w: 0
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

    // 4-octave rotated FBM noise for crisp, organic burning tendrils without grid artefacts.
    float burn_fbm(vec2 p_uv, float scale) {
        vec2 q = p_uv * vec2(1.6, 1.0) * (24.0 / max(scale, 0.5));
        mat2 rot = mat2(0.80, -0.60, 0.60, 0.80);
        float sum = 0.0;
        float amp = 0.52;
        for (int i = 0; i < 4; i++) {
            sum += amp * vnoise(q);
            q = rot * q * 2.08 + vec2(7.3, 11.7);
            amp *= 0.50;
        }
        return clamp((sum - 0.16) / 0.68, 0.0, 1.0);
    }

    // Soft ACES rolloff so super-bright burning embers feel genuinely incandescent.
    vec3 soft_hdr(vec3 c) {
        c = max(c, vec3(0.0));
        return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), 0.0, 1.0);
    }

    // Searing fire gradient: white-hot cut (0) -> blazing gold -> molten crimson (1).
    vec3 fire_ramp(float d) {
        vec3 white_hot = vec3(2.8, 2.5, 1.8);
        vec3 gold_hot  = vec3(2.2, 0.88, 0.14);
        vec3 molten    = vec3(1.15, 0.14, 0.03);
        if (d < 0.45) return mix(white_hot, gold_hot, d / 0.45);
        return mix(gold_hot, molten, (d - 0.45) / 0.55);
    }

    void main() {
        float prog = u_ctl.y;
        float threshold = u_ctl.z;
        float edge = u_ctl.w;
        float scale = u_cfg.x;
        bool burning = u_cfg.y > 0.5;
        float now = u_cfg.z;

        float heat = clamp(edge / 0.08, 0.0, 1.0);
        float burn_activity = sin(3.14159265 * clamp(prog, 0.0, 1.0));

        // Eclipsed sky + grounded shadow fading as the rogue disintegrates.
        vec3 bg = texture(t_bg, uv).rgb;
        vec2 sh_d = (uv - vec2(0.50, 0.90)) / vec2(0.125, 0.030);
        float shadow = exp(-dot(sh_d, sh_d) * 1.45) * 0.58 * (1.0 - prog);
        bg *= 1.0 - shadow;

        // Warm orange ambient firelight cast onto the background during active burn.
        vec2 glow_d = (uv - vec2(0.50, 0.60)) * vec2(1.45, 1.0);
        float backdrop_fire = exp(-dot(glow_d, glow_d) * 5.2) * heat * burn_activity * 0.45;
        bg += vec3(1.0, 0.46, 0.12) * backdrop_fire;

        vec4 sp = texture(t_sprite, uv);
        float n = burn_fbm(uv, scale);

        vec3 col = bg;

        // Subtle fiery halo bleeding off the active burn frontier onto the backdrop behind the rogue.
        if (heat > 0.01 && burn_activity > 0.01 && uv.x > 0.28 && uv.x < 0.72 && uv.y > 0.15 && uv.y < 0.96) {
            float cut_d = (n - threshold) / max(edge * 1.4, 0.03);
            float near_cut = exp(-(cut_d * cut_d));
            // Check slightly wider silhouette support so the halo hugs the rogue's burning rim.
            float halo_a = max(sp.a, max(
                max(texture(t_sprite, uv + vec2(0.008, 0.0)).a, texture(t_sprite, uv - vec2(0.008, 0.0)).a),
                max(texture(t_sprite, uv + vec2(0.0, 0.012)).a, texture(t_sprite, uv - vec2(0.0, 0.012)).a)
            ));
            col += vec3(1.15, 0.42, 0.08) * near_cut * halo_a * heat * 0.45;
        }

        // Dissolve the rogue sprite itself with incandescent rim and charred inner edge.
        if (sp.a > 0.005) {
            // Soft micro-AA on the dissolve cut so the burning silhouette stays silky at 960x600.
            float keep = smoothstep(threshold - 0.004, threshold + 0.004, n);
            if (keep > 0.001) {
                vec3 sc = sp.rgb;
                if (edge > 0.0005) {
                    float d = (n - threshold) / edge;
                    float flicker = 0.88 + 0.12 * sin(now * 18.0 + n * 24.0);
                    if (d < 1.0) {
                        sc = soft_hdr(fire_ramp(clamp(d, 0.0, 1.0)) * flicker);
                    } else if (d < 2.15) {
                        float t_char = smoothstep(1.0, 2.15, d);
                        vec3 char_col = mix(vec3(0.16, 0.05, 0.03), sp.rgb * 0.28, 0.4);
                        sc = mix(char_col, sp.rgb, t_char);
                    }
                }
                col = mix(col, sc, sp.a * keep);
            }
        }

        // Rising glowing embers breaking loose from just-burned rogue pixels!
        if (heat > 0.01 && burning && uv.x > 0.24 && uv.x < 0.76 && uv.y > 0.04 && uv.y < 0.94) {
            vec3 embers = vec3(0.0);
            for (int layer = 0; layer < 4; layer++) {
                float fl = float(layer);
                float rise = 0.035 + fl * 0.058;
                float speed = 0.24 + fl * 0.07;
                float sway = sin(now * (2.8 + fl * 0.9) + uv.y * 16.0 + fl * 2.1) * (0.010 + fl * 0.005);

                // Look back down to where an ember at uv would have spawned on the rogue.
                vec2 src = uv + vec2(-sway, rise);
                if (src.y < 0.96) {
                    float src_a = texture(t_sprite, src).a;
                    if (src_a > 0.35) {
                        float n_src = burn_fbm(src, scale);
                        // Spawned strictly right after the burn threshold swept across src.
                        float burned_ago = threshold - n_src;
                        float life_band = smoothstep(-0.02, 0.04, burned_ago) * (1.0 - smoothstep(0.08 + fl * 0.06, 0.24 + fl * 0.09, burned_ago));
                        if (life_band > 0.01) {
                            vec2 grid_p = vec2(uv.x - sway, uv.y + now * speed) * vec2(52.0, 34.0) + vec2(fl * 13.7, fl * 7.3);
                            vec2 cell = floor(grid_p);
                            vec2 f = fract(grid_p) - 0.5;
                            float r = hash21(cell + fl * 31.0);
                            if (r > 0.76) {
                                vec2 jitter = (vec2(hash21(cell + 5.1), hash21(cell + 19.7)) - 0.5) * 0.56;
                                vec2 dp = (f - jitter) * vec2(1.0, 0.65);
                                float sz = mix(0.08, 0.17, fract(r * 23.0)) * (1.0 - fl * 0.14);
                                float spark = exp(-dot(dp, dp) / (sz * sz));
                                float halo = exp(-dot(dp, dp) / (sz * sz * 7.0)) * 0.35;
                                vec3 e_col = mix(vec3(1.0, 0.92, 0.45), vec3(1.0, 0.32, 0.08), fl / 3.2);
                                embers += e_col * (spark * 1.45 + halo) * life_band;
                            }
                        }
                    }
                }
            }
            col += embers * heat;
        }

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers { u_ctl: float4, u_cfg: float4 }

var effect = gfx::Pipeline { 0 };
var bg_tex = gfx::Texture { 0 };
var sprite_tex = gfx::Texture { 0 };
var samp = gfx::Sampler { 0 };
var built = false;
var bg_loaded = false;
var sprite_uploads = 0;

let LOOP = 6.0;
let BURN_START = 0.8;
let BURN_TIME = 2.6;
let FORM_START = 4.0;
let FORM_TIME = 1.4;

fn progress(t: f64) -> f64 {
    if t < BURN_START { return 0.0; }
    if t < BURN_START + BURN_TIME { return (t - BURN_START) / BURN_TIME; }
    if t < FORM_START { return 1.0; }
    if t < FORM_START + FORM_TIME { return 1.0 - ease_in_out((t - FORM_START) / FORM_TIME); }
    return 0.0;
}

export "dissolve" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(DISSOLVE_FS);
        bg_tex = gfx::texture2d(480, 300);
        sprite_tex = gfx::texture2d(960, 600);
        samp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    if !bg_loaded {
        bg_loaded = gpu_upload_art(bg_tex.id, "bg/eclipse.webp");
    }
    if sprite_uploads < 2 {
        buffer_start(960, 600, 6);
        actor(80, 90, STAND, 5, "base", "rogue");
        buffer_end();
        gpu_upload_buffer(sprite_tex.id);
        sprite_uploads += 1;
    }

    let t = time % LOOP;
    let edge = clamp(number_control("edge", 0.08), 0.0, 0.25);
    let scale = clamp(number_control("scale", 3.0), 1.0, 8.0);
    let p = progress(t);
    let low = -2.2 * edge;
    let high = 1.02;
    let threshold = mix_value(low, high, p);
    let burning = t >= BURN_START && t < FORM_START + 0.6;

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, bg_tex, samp);
    gfx::bind_texture(gfx::FRAGMENT, 1, sprite_tex, samp);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { t as f32, p as f32, threshold as f32, edge as f32 },
        float4 { scale as f32, if burning { 1.0 } else { 0.0 }, time as f32, 0.0 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
