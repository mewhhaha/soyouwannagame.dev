namespace hurt_vignette_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Call of Duty gritty 960x600 FPS damage shader over painted battlefield artwork ("bg/fps-battlefield.webp"):
// Organic arterial crimson blood splatter & branching capillary veins pulsing with a double-thump
// heartbeat, peripheral tunnel-vision blur, radial desaturation, impact flinch & tactical iron-sight reticle.

let HURT_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_view;   // time, health (0..1), desaturate_on, pulse_on
        vec4 u_cfg;    // bg_ready, 0, 0, 0
    };
    layout(set = 2, binding = 0) uniform sampler2D u_bg;

    float sq(float x) { return x * x; }

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }

    float noise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
                   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
    }

    float fbm(vec2 p) {
        float v = 0.0;
        float a = 0.5;
        mat2 r = mat2(0.8, 0.6, -0.6, 0.8);
        for (int i = 0; i < 4; i++) {
            v += a * noise(p);
            p = r * p * 2.04 + vec2(7.3, 13.1);
            a *= 0.5;
        }
        return v;
    }

    // Ridged noise for organic branching crimson capillary veins
    float veins_fbm(vec2 p) {
        float v = 0.0;
        float a = 0.55;
        mat2 r = mat2(0.78, 0.62, -0.62, 0.78);
        for (int i = 0; i < 4; i++) {
            float n = 1.0 - abs(noise(p) * 2.0 - 1.0);
            v += a * pow(max(n, 0.0001), 3.2);
            p = r * p * 2.18 + vec2(11.1, 4.7);
            a *= 0.5;
        }
        return clamp(v, 0.0, 1.0);
    }

    float sd_round_box(vec2 p, vec2 b, float r) {
        vec2 q = abs(p) - b + r;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    }

    vec3 sample_scene(vec2 p, bool bg_ok) {
        if (bg_ok) {
            return texture(u_bg, clamp(p, vec2(0.002), vec2(0.998))).rgb;
        }
        return mix(vec3(0.20, 0.22, 0.24), vec3(0.32, 0.28, 0.24), p.y);
    }

    void main() {
        float now = u_view.x;
        float health = clamp(u_view.y, 0.0, 1.0);
        float damage = 1.0 - health;
        bool desat_on = u_view.z > 0.5;
        bool pulse_on = u_view.w > 0.5;
        bool bg_ok = u_cfg.x > 0.5;

        // Periodic incoming combat hit kick (every 4.5s, fading rapidly as player recovers)
        float since_hit = mod(now - 0.6, 4.5);
        float kick = exp(-since_hit * 3.5);

        // Realistic double-thump cardiac heartbeat (lub-dub), accelerating as health drops
        float beat = 0.45;
        if (pulse_on) {
            float rate = 0.80 + 1.45 * damage;
            float phase = fract(now * rate);
            float lub = exp(-sq((phase - 0.10) / 0.065));
            float dub = 0.62 * exp(-sq((phase - 0.30) / 0.085));
            beat = lub + dub;
        }

        float strength = clamp(damage * (0.72 + 0.28 * beat) + kick * 0.34, 0.0, 1.0);

        // Subtle infantry breathing sway + brief impact flinch shake on hit
        vec2 breath = vec2(sin(now * 1.35) * 0.0032, cos(now * 2.7) * 0.0026);
        vec2 flinch = vec2(sin(now * 58.0), cos(now * 47.0)) * kick * 0.0065;
        // Slight dizzy heartbeat zoom pulse when critically wounded
        float pulse_zoom = 1.0 - (0.012 * damage * beat + 0.018 * kick);
        vec2 cam_uv = (uv - 0.5) * pulse_zoom + 0.5 + breath + flinch;

        // Radial coordinate from center of sight
        vec2 sc = (uv - 0.5) * vec2(1.42, 1.0);
        float edge = length(sc) * 1.28;

        // 1. Peripheral Tunnel-Vision Blur + Impact Chromatic Shock
        float blur_mask = smoothstep(mix(0.85, 0.24, strength), mix(1.20, 0.78, strength), edge);
        float blur_rad = blur_mask * (0.004 + 0.012 * damage + 0.008 * kick);
        vec3 col;
        if (blur_rad > 0.0008 && bg_ok) {
            // 9-tap circular peripheral blur keeps center sights crisp while blurring edges
            vec3 acc = sample_scene(cam_uv, bg_ok) * 0.20;
            for (int i = 0; i < 8; i++) {
                float ang = float(i) * 0.78539816 + now * 0.25;
                vec2 off = vec2(cos(ang) * 0.625, sin(ang)) * blur_rad;
                acc += sample_scene(cam_uv + off, bg_ok) * 0.10;
            }
            // Subtle shockwave red/blue fringe on peripheral impact
            float ca_amt = (0.0025 * damage + 0.007 * kick) * blur_mask;
            vec2 ca_dir = normalize(uv - 0.5 + vec2(0.0001)) * ca_amt;
            col = vec3(
                mix(acc.r, sample_scene(cam_uv + ca_dir, bg_ok).r, 0.55),
                acc.g,
                mix(acc.b, sample_scene(cam_uv - ca_dir, bg_ok).b, 0.55)
            );
        } else {
            col = sample_scene(cam_uv, bg_ok);
        }

        // Subtle animated battlefield fire flicker & drifting ash embers in the ruins
        float fire_dist = length((cam_uv - vec2(0.73, 0.44)) * vec2(1.6, 1.0));
        float fire_flick = 0.75 + 0.25 * sin(now * 14.0) * cos(now * 9.3);
        col += vec3(0.45, 0.16, 0.03) * exp(-fire_dist * 5.2) * fire_flick * 0.55;
        // Drifting warm battlefield embers
        vec2 ep = uv * vec2(18.0, 11.0) + vec2(-now * 0.9, now * 0.55);
        float emb_cell = hash(floor(ep));
        if (emb_cell > 0.88) {
            vec2 ef = fract(ep) - 0.5;
            float ed = length(ef - vec2(sin(now * 2.0 + emb_cell * 20.0) * 0.2, 0.0));
            col += vec3(1.0, 0.52, 0.14) * (1.0 - smoothstep(0.03, 0.09, ed)) * 0.55;
        }

        // 2. Crisp Dark Tactical Rifle Silhouette (unobtrusive low-ready barrel & front sight post at bottom-right)
        vec2 wp = (uv - vec2(0.74, 0.88) - breath * 2.4 - flinch * 2.8) * vec2(1.6, 1.0);
        // Angled barrel pointing toward center reticle
        float ca_w = cos(-0.62);
        float sa_w = sin(-0.62);
        vec2 rw = vec2(wp.x * ca_w - wp.y * sa_w, wp.x * sa_w + wp.y * ca_w);
        float d_receiver = sd_round_box(rw - vec2(0.08, 0.10), vec2(0.28, 0.075), 0.015);
        float d_rail     = sd_round_box(rw - vec2(-0.10, 0.02), vec2(0.18, 0.032), 0.008);
        float d_barrel   = sd_round_box(rw - vec2(-0.26, 0.025), vec2(0.16, 0.015), 0.005);
        float d_sight_l  = sd_round_box(rw - vec2(-0.22, -0.025), vec2(0.012, 0.035), 0.004);
        float d_sight_r  = sd_round_box(rw - vec2(-0.19, -0.020), vec2(0.008, 0.028), 0.003);
        float d_gun = min(min(d_receiver, d_rail), min(d_barrel, min(d_sight_l, d_sight_r)));
        if (d_gun < 0.006) {
            float gm = 1.0 - smoothstep(-0.002, 0.003, d_gun);
            // Dark tactical gunmetal with faint overcast sky rim sheen & picatinny rail notches
            float rim_sheen = smoothstep(-0.018, 0.0, d_gun) * (1.0 - smoothstep(-0.02, 0.08, rw.y));
            float notch = step(0.5, fract(rw.x * 42.0)) * (1.0 - smoothstep(0.01, 0.02, abs(rw.y + 0.01)));
            vec3 gun_col = vec3(0.045, 0.048, 0.056) + vec3(0.14, 0.15, 0.17) * rim_sheen * 0.75 + vec3(0.04) * notch;
            col = mix(col, gun_col, gm);
        }

        // 3. Radial & Global Desaturation as Health Drops (keeps center faintly colored at moderate health)
        if (desat_on) {
            float luma = dot(col, vec3(0.299, 0.587, 0.114));
            // Gritty high-contrast silver-ash tone when drained
            vec3 grey_tone = vec3(pow(max(luma, 0.0001), 1.08)) * vec3(0.95, 0.97, 1.02);
            float radial_drain = clamp(damage * (0.62 + 0.45 * smoothstep(0.25, 1.05, edge)) + kick * 0.22, 0.0, 0.95);
            col = mix(col, grey_tone, radial_drain);
        }

        // 4. Organic Crimson Blood-Splatter & Pulsing Capillary Vein Vignette
        float clear_rad = mix(0.98, 0.26, strength);
        float base_vig = smoothstep(clear_rad, clear_rad + 0.62, edge);

        // Polar stretched coordinates for radial blood streaks & branching veins
        float ang = atan(sc.y, sc.x);
        vec2 radial_p = vec2(ang * 2.4, edge * 4.5);

        // Domain-warped organic blood splatter patches & streaks clinging to periphery
        vec2 warp = vec2(fbm(sc * 4.2 + vec2(1.7, 3.1)), fbm(sc * 4.2 + vec2(8.3, 2.4))) - 0.5;
        float splat_n = fbm(sc * 5.2 + warp * 1.45);
        float streaks = fbm(vec2(ang * 5.5 + warp.x * 1.5, edge * 2.2));
        float splatter = smoothstep(0.36, 0.72, splat_n * 0.65 + streaks * 0.45);

        // Fine dark crimson branching capillary veins creeping inward with heartbeat
        float vein_net = veins_fbm(sc * 5.6 + warp * 1.15 + vec2(0.0, 0.08 * beat));
        float vein_mask = smoothstep(0.42, 0.80, vein_net) * smoothstep(clear_rad * 0.72, clear_rad + 0.42, edge);

        // Tiny scattered blood droplets near the inner fringe of the vignette
        float drop_n = noise(sc * 18.0 + warp * 2.2);
        float droplets = smoothstep(0.79, 0.87, drop_n) * smoothstep(clear_rad * 0.75, clear_rad + 0.25, edge) * strength;

        float blood_cov = clamp(base_vig * (0.58 + 0.75 * splatter) * (0.35 + 1.25 * strength)
                                + vein_mask * strength * 0.72 + droplets * 0.65, 0.0, 1.0);

        // Tunnel-vision darkening at outer corners when critically hurt
        float tunnel_dark = smoothstep(mix(1.05, 0.52, strength), 1.48, edge) * (0.28 + 0.58 * strength);
        col *= 1.0 - tunnel_dark;

        // Arterial glossy crimson -> deep dark coagulated blood towards screen border
        vec3 bright_blood = vec3(0.76, 0.03, 0.035);
        vec3 deep_blood   = vec3(0.28, 0.008, 0.015);
        vec3 blood_col = mix(bright_blood, deep_blood, smoothstep(0.45, 1.25, edge) * 0.72 + vein_mask * 0.35);
        // Subtle wet glossy specular highlight along splatter ridges
        float wet_hi = smoothstep(0.68, 0.86, splat_n) * (1.0 - smoothstep(0.82, 1.25, edge)) * strength;
        blood_col += vec3(0.32, 0.05, 0.04) * wet_hi;

        // Apply blood darkening + rich crimson translucent blend (multiply-feel + crimson glaze)
        col *= 1.0 - blood_cov * 0.48;
        col = mix(col, blood_col, blood_cov * 0.84);

        // Brief bright crimson arterial flash wash across frame on direct hit impact
        col = mix(col, vec3(0.75, 0.04, 0.04), kick * 0.22 * (0.4 + 0.6 * edge));

        // 5. Crisp Tactical Center Reticle & Directional Hit-Indicator Arc
        vec2 rc = (uv - 0.5) * vec2(160.0, 100.0);
        float r_len = length(rc);
        float spread = 2.6 + kick * 2.2 + damage * 0.8;
        float tick_len = 3.4;

        float t_h = (1.0 - smoothstep(0.20, 0.38, abs(rc.y))) *
                    smoothstep(spread - 0.2, spread + 0.1, abs(rc.x)) *
                    (1.0 - smoothstep(spread + tick_len - 0.1, spread + tick_len + 0.2, abs(rc.x)));
        float t_v = (1.0 - smoothstep(0.20, 0.38, abs(rc.x))) *
                    smoothstep(spread - 0.2, spread + 0.1, abs(rc.y)) *
                    (1.0 - smoothstep(spread + tick_len - 0.1, spread + tick_len + 0.2, abs(rc.y)));
        float dot_c = 1.0 - smoothstep(0.45, 0.72, r_len);

        // Dark tactical reticle backdrop outline so sights read crisply against bright clouds or rubble
        float t_out = (1.0 - smoothstep(0.48, 0.75, abs(rc.y))) *
                      smoothstep(spread - 0.45, spread - 0.15, abs(rc.x)) *
                      (1.0 - smoothstep(spread + tick_len + 0.15, spread + tick_len + 0.45, abs(rc.x))) +
                      (1.0 - smoothstep(0.48, 0.75, abs(rc.x))) *
                      smoothstep(spread - 0.45, spread - 0.15, abs(rc.y)) *
                      (1.0 - smoothstep(spread + tick_len + 0.15, spread + tick_len + 0.45, abs(rc.y)));
        float ret_w = clamp(max(max(t_h, t_v), dot_c), 0.0, 1.0);
        col = mix(col, vec3(0.02, 0.02, 0.03), clamp(t_out, 0.0, 1.0) * 0.65);
        col = mix(col, vec3(0.95, 0.98, 0.94), ret_w * 0.88);

        // Call of Duty directional red hit-indicator arc flashing toward incoming fire on impact
        if (kick > 0.03) {
            float arc_r = 11.5;
            float hit_ang = atan(rc.y, rc.x);
            float ang_diff = abs(hit_ang - (-0.65)); // upper-right enemy fire direction
            float arc_band = (1.0 - smoothstep(0.75, 1.55, abs(r_len - arc_r))) *
                             (1.0 - smoothstep(0.25, 0.72, ang_diff));
            col = mix(col, vec3(0.98, 0.10, 0.08), arc_band * clamp(kick * 1.15, 0.0, 0.92));
        }

        // Subtle film grain dithering
        col += (hash(gl_FragCoord.xy + floor(now * 24.0) * 17.0) - 0.5) * (0.016 + 0.024 * damage);
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_view: float4,
    u_cfg: float4,
}

var effect = gfx::Pipeline { 0 };
var bg_tex = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;
var bg_ready = false;

fn flag(name: const u8[:]) -> f32 {
    return if toggle(name) { 1.0 } else { 0.0 };
}

export "hurt-vignette" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(HURT_FS);
        bg_tex = gfx::texture2d(960, 600);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    if !bg_ready {
        bg_ready = gpu_upload_art(bg_tex.id, "bg/fps-battlefield.webp");
    }

    let health = clamp(number_control("health", 30), 0.0, 100.0) / 100.0;
    let nums = Numbers {
        float4 { time as f32, health as f32, flag("desaturate"), flag("pulse") },
        float4 { if bg_ready { 1.0 } else { 0.0 }, 0.0, 0.0, 0.0 },
    };

    gfx::begin_screen(float4 { 0.06, 0.06, 0.07, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, bg_tex, linear);
    gfx::uniforms(gfx::FRAGMENT, 0, nums);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
