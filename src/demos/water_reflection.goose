namespace water_reflection_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Kingdom-style twilight lakeside rendered at 960x600 on the GPU.
// Crisp twilight sky, crescent moon, misty mountains, layered conifer silhouettes,
// wooden pier, walking lantern-bearer (uploaded at 960x600 from vector art),
// fireflies, and realistic rippling wave-distorted mirror water with warm lantern shimmer.

let REFLECT_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;   // time, loop_t, explorer_x, flicker
        vec4 u_ctl;    // ripple, tint, lantern_x, lantern_y
    };
    layout(set = 2, binding = 0) uniform sampler2D s_spr;

    const float SHORE = 62.0;

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float hash11(float p) {
        p = fract(p * 0.1031);
        p *= p + 33.33;
        p *= p + p;
        return fract(p);
    }

    float vnoise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(
            mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
            mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x),
            u.y
        );
    }

    float fbm(vec2 p) {
        float v = 0.0;
        float a = 0.5;
        mat2 m = mat2(0.8, 0.6, -0.6, 0.8);
        for (int i = 0; i < 4; i++) {
            v += a * vnoise(p);
            p = m * p * 2.03 + vec2(7.3, 11.7);
            a *= 0.5;
        }
        return v;
    }

    // Feathered pine tree silhouette SDF (< 0 inside tree).
    float pine_cov(vec2 p, float cx, float base_y, float h, float w, float seed) {
        float dy = base_y - p.y;
        if (dy < -1.0 || dy > h + 2.0) return 0.0;
        float dx = abs(p.x - cx);
        if (dx > w + 2.0) return 0.0;
        float frac = clamp(dy / max(h, 1.0), 0.0, 1.0);
        // Trunk near base.
        float trunk = smoothstep(w * 0.14 + 0.25, w * 0.14 - 0.15, dx) * step(0.0, dy) * step(dy, h * 0.25);
        // Tiered conifer branches.
        float tiers = 6.0 + floor(seed * 3.0);
        float tf = fract(frac * tiers + 0.15);
        float branch_w = w * (1.0 - frac * 0.88) * (0.48 + 0.62 * (1.0 - tf));
        // Subtle ragged pine-needle contour.
        branch_w *= 0.88 + 0.22 * sin(p.y * 2.2 + seed * 19.0 + sign(p.x - cx) * 1.3);
        float boughs = smoothstep(branch_w + 0.35, branch_w - 0.35, dx) * smoothstep(0.08, 0.16, frac) * smoothstep(1.03, 0.96, frac);
        return max(trunk, boughs);
    }

    // Renders the complete Kingdom twilight scene above the waterline at stage coord p.
    vec3 render_above(vec2 p, float t, float loop_t, vec2 lamp_p, float flicker) {
        // 1. Dusky violet-orange twilight mountain sky.
        float h = clamp(p.y / SHORE, 0.0, 1.0);
        vec3 zenith = vec3(0.035, 0.045, 0.14);
        vec3 mid_violet = vec3(0.16, 0.10, 0.27);
        vec3 dusk_rose = vec3(0.48, 0.21, 0.29);
        vec3 horizon_gold = vec3(0.92, 0.48, 0.24);

        vec3 col = mix(zenith, mid_violet, smoothstep(0.0, 0.46, h));
        col = mix(col, dusk_rose, smoothstep(0.40, 0.78, h));
        col = mix(col, horizon_gold, smoothstep(0.72, 1.0, h) * 0.82);

        // Soft glowing sunset radiance behind the central valley.
        vec2 sun_d = (p - vec2(102.0, 58.0)) / vec2(62.0, 26.0);
        col += vec3(0.55, 0.24, 0.12) * exp(-dot(sun_d, sun_d)) * 0.55;

        // Crisp twinkling stars in the upper twilight sky.
        if (p.y < 36.0) {
            vec2 sg = floor(p * 1.4);
            vec2 sf = fract(p * 1.4) - 0.5;
            float sh = hash12(sg + 19.7);
            if (sh > 0.962) {
                float tw = 0.55 + 0.45 * sin(t * (2.2 + sh * 4.0) + sh * 50.0);
                float star = smoothstep(0.35, 0.04, length(sf)) * tw * smoothstep(36.0, 6.0, p.y);
                col += vec3(0.95, 0.92, 1.0) * star * 0.85;
            }
        }

        // Delicate crescent moon high on the left.
        vec2 moon_c = vec2(28.0, 14.5);
        float dm1 = length(p - moon_c);
        float dm2 = length(p - (moon_c + vec2(1.55, -0.75)));
        float crescent = smoothstep(3.15, 2.75, dm1) * smoothstep(2.45, 2.95, dm2);
        col += vec3(1.0, 0.94, 0.82) * crescent * 0.92;
        col += vec3(0.45, 0.42, 0.62) * exp(-dm1 * 0.14) * 0.22;

        // Soft drifting dusky twilight clouds lit amber along their undersides.
        float cl_n = fbm(vec2(p.x * 0.032 - t * 0.018, p.y * 0.09));
        float cl_mask = smoothstep(0.48, 0.74, cl_n) * smoothstep(4.0, 18.0, p.y) * smoothstep(48.0, 26.0, p.y);
        vec3 cl_col = mix(vec3(0.24, 0.16, 0.32), vec3(0.84, 0.46, 0.32), smoothstep(14.0, 42.0, p.y));
        col = mix(col, cl_col, cl_mask * 0.52);

        // 2. Distant jagged twilight mountain range (two parallax atmospheric ridges).
        float m_far = 36.5 - 10.5 * sin(p.x * 0.038 + 0.7) - 5.2 * sin(p.x * 0.095 - 1.2)
                    - 2.4 * fbm(vec2(p.x * 0.11, 2.1));
        float far_m_cov = smoothstep(m_far - 0.35, m_far + 0.35, p.y);
        vec3 far_m_col = mix(vec3(0.15, 0.12, 0.26), vec3(0.29, 0.19, 0.30), smoothstep(24.0, 56.0, p.y));
        col = mix(col, far_m_col, far_m_cov);

        float m_mid = 45.5 - 6.8 * sin(p.x * 0.048 - 0.9) - 3.6 * sin(p.x * 0.12 + 0.6)
                    - 1.8 * fbm(vec2(p.x * 0.15 + 5.0, 4.3));
        float mid_m_cov = smoothstep(m_mid - 0.3, m_mid + 0.3, p.y);
        vec3 mid_m_col = mix(vec3(0.085, 0.085, 0.19), vec3(0.16, 0.12, 0.24), smoothstep(38.0, 60.0, p.y));
        col = mix(col, mid_m_col, mid_m_cov);

        // Subtle twilight mist band hovering over the far lakeshore.
        float lake_mist = exp(-pow((p.y - 54.0) / 8.5, 2.0)) * (0.20 + 0.14 * vnoise(vec2(p.x * 0.05 + t * 0.05, 1.5)));
        col = mix(col, vec3(0.55, 0.36, 0.42), lake_mist);

        // 3. Lush layered pine forest silhouettes along the shore (back row + hero row).
        float back_pines = 0.0;
        for (int i = 0; i < 11; i++) {
            float fi = float(i);
            float tx = 4.0 + fi * 15.2 + 4.5 * sin(fi * 3.1 + 0.4);
            float th = 16.0 + 9.0 * hash11(fi * 7.3 + 1.1);
            float tw = 4.8 + 2.2 * hash11(fi * 4.9 + 2.7);
            back_pines = max(back_pines, pine_cov(p, tx, SHORE - 2.0, th, tw, hash11(fi * 9.1)));
        }
        vec3 back_pine_col = vec3(0.055, 0.065, 0.14);
        // Subtle warm bounce from the lantern onto nearby back pines.
        float d_lamp_bp = length((p - lamp_p) * vec2(0.85, 1.0));
        back_pine_col += vec3(0.32, 0.15, 0.05) * exp(-d_lamp_bp * 0.055) * flicker;
        col = mix(col, back_pine_col, back_pines);

        float near_pines = 0.0;
        for (int i = 0; i < 7; i++) {
            float fi = float(i);
            float tx = 6.0 + fi * 25.0 + 7.0 * sin(fi * 2.7);
            float th = 22.0 + 11.0 * abs(sin(fi * 1.9 + 0.3));
            float tw = 6.5 + 2.8 * abs(sin(fi * 2.3));
            near_pines = max(near_pines, pine_cov(p, tx, SHORE - 1.5, th, tw, hash11(fi * 5.7 + 3.0)));
        }
        vec3 near_pine_col = vec3(0.025, 0.035, 0.085);
        float d_lamp_np = length((p - lamp_p) * vec2(0.9, 1.0));
        near_pine_col += vec3(0.55, 0.28, 0.09) * exp(-d_lamp_np * 0.065) * flicker;
        col = mix(col, near_pine_col, near_pines);

        // 4. Wooden lakeside pier & embankment along SHORE - 3.4 .. SHORE.
        if (p.y > SHORE - 5.5 && p.y <= SHORE) {
            // Grass/reed tufts peeking along the embankment edge.
            float reed_id = floor(p.x / 2.4);
            float rx = (reed_id + 0.5) * 2.4 + (hash11(reed_id * 5.1) - 0.5) * 1.4;
            float rh = 1.4 + 2.6 * hash11(reed_id * 8.7);
            float rsway = 0.5 * sin(t * 1.8 + reed_id * 0.7);
            if (p.y > SHORE - 3.2 - rh && p.y < SHORE - 2.6) {
                float frac = clamp((SHORE - 2.8 - p.y) / max(rh, 0.5), 0.0, 1.0);
                float rd = abs(p.x - (rx + rsway * frac));
                float rcov = smoothstep(0.32, 0.08, rd);
                col = mix(col, vec3(0.03, 0.045, 0.09), rcov);
            }
            // Timber pier deck (SHORE - 3.1 .. SHORE - 1.1) and dark pilings down to SHORE.
            float deck = smoothstep(SHORE - 3.3, SHORE - 2.9, p.y) * (1.0 - smoothstep(SHORE - 1.2, SHORE - 0.9, p.y));
            float plank_x = fract(p.x / 4.2);
            float plank_gap = smoothstep(0.04, 0.11, plank_x) * smoothstep(0.96, 0.89, plank_x);
            float wood_g = 0.82 + 0.25 * hash11(floor(p.x / 4.2) * 3.7);
            vec3 wood_col = vec3(0.11, 0.085, 0.11) * wood_g * (0.65 + 0.35 * plank_gap);
            // Warm lantern light glowing brightly across the pier planks right beneath the explorer!
            float pier_lit = exp(-pow((p.x - lamp_p.x) / 20.0, 2.0)) * flicker;
            wood_col += vec3(0.72, 0.42, 0.16) * pier_lit * smoothstep(SHORE - 1.2, SHORE - 3.1, p.y);
            col = mix(col, wood_col, deck);

            // Wooden pier pilings & under-shadow dipping to the waterline.
            float under = smoothstep(SHORE - 1.15, SHORE - 0.85, p.y);
            float post = smoothstep(1.2, 0.7, abs(mod(p.x + 8.0, 18.0) - 9.0));
            vec3 under_col = mix(vec3(0.02, 0.025, 0.06), vec3(0.065, 0.05, 0.075) + vec3(0.28, 0.14, 0.05) * pier_lit, post);
            col = mix(col, under_col, under);
        }

        // 5. Crisp 960x600 explorer & lantern sprite uploaded from offscreen vector buffer!
        vec2 suv = clamp(p / vec2(160.0, 100.0), vec2(0.001), vec2(0.999));
        vec4 spr = texture(s_spr, suv);
        if (spr.a > 0.01) {
            // Un-premultiply safely & apply Kingdom dusk tint + warm lantern front-light!
            vec3 sc = spr.rgb;
            vec3 dusk_sc = mix(sc * vec3(0.55, 0.58, 0.80), vec3(0.05, 0.06, 0.16), 0.32);
            float dl_s = length(p - lamp_p);
            float warm_k = exp(-dl_s * 0.095) * flicker;
            vec3 lit_sc = mix(dusk_sc, sc * vec3(1.18, 0.96, 0.72) + vec3(0.28, 0.15, 0.04), clamp(warm_k * 1.15, 0.0, 1.0));
            col = mix(col, lit_sc, spr.a);
        }

        // 6. Glowing warm flickering lantern flame & atmospheric bloom.
        float dl = length(p - lamp_p);
        float core = exp(-dl * dl / 4.2) * 1.45 * flicker;
        float halo1 = exp(-dl * dl / 110.0) * 0.55 * flicker;
        float halo2 = exp(-dl / 22.0) * 0.30 * flicker;
        col += vec3(1.0, 0.94, 0.72) * core;
        col += vec3(1.0, 0.62, 0.22) * halo1;
        col += vec3(0.85, 0.38, 0.12) * halo2;

        // 7. Drifting golden fireflies above the shore.
        for (int k = 0; k < 7; k++) {
            float fk = float(k);
            float fx = mod(23.0 * fk + 9.0 * loop_t + 6.0 * sin(loop_t * 0.9 + fk), 170.0) - 5.0;
            float fy = SHORE - 8.0 - 10.0 * abs(sin(fk * 1.7)) + 3.0 * sin(loop_t * 1.3 + fk * 2.1);
            float fd = length(p - vec2(fx, fy));
            float pulse = 0.35 + 0.65 * (0.5 + 0.5 * sin(t * 3.1 + fk * 1.9));
            col += vec3(1.0, 0.90, 0.45) * (exp(-fd * fd * 1.6) * 1.1 + exp(-fd * 0.65) * 0.25) * pulse;
        }

        return col;
    }

    void main() {
        float t = u_time.x;
        float loop_t = u_time.y;
        float flicker = u_time.w;
        float ripple = u_ctl.x;
        float tint = u_ctl.y;
        vec2 lamp_p = u_ctl.zw;

        vec2 p = uv * vec2(160.0, 100.0);
        vec3 col;

        if (p.y < SHORE) {
            col = render_above(p, t, loop_t, lamp_p, flicker);
        } else {
            // Below the waterline: mirrored lakeside shifted by travelling horizontal ripples.
            float depth = p.y - SHORE;
            float wobble = ripple * (0.30 + depth / 34.0);
            float wave1 = sin(depth * 0.46 - t * 2.45);
            float wave2 = sin(depth * 1.28 + t * 3.10 + p.x * 0.05);
            float wave3 = sin(depth * 2.55 - t * 4.20 - p.x * 0.09);
            float dx_off = wobble * (wave1 + 0.40 * wave2 + 0.16 * wave3);
            float dy_off = ripple * (0.08 + depth * 0.004) * cos(depth * 0.55 - t * 2.45);

            vec2 ref_p = vec2(clamp(p.x + dx_off, 0.2, 159.8), clamp(SHORE - depth + dy_off, 0.2, SHORE - 0.1));
            vec3 refl = render_above(ref_p, t, loop_t, lamp_p, flicker);

            // Water depth absorption tint (deep twilight indigo-blue).
            float deep = clamp(tint * (0.56 + 0.44 * depth / 38.0), 0.0, 0.98);
            vec3 water_col = mix(vec3(0.035, 0.085, 0.20), vec3(0.015, 0.045, 0.13), depth / 38.0);
            // Wave slopes tilted toward the twilight sky catch subtle highlights.
            float slope = cos(depth * 0.46 - t * 2.45) + 0.35 * cos(depth * 1.28 + t * 3.10 + p.x * 0.05);
            float shine = 1.0 + 0.065 * min(ripple, 3.0) * slope;
            col = mix(refl, water_col, deep) * shine;

            // Kingdom warm golden lantern shimmer dancing on wave crests below the lantern!
            float lx_d = abs(p.x - lamp_p.x);
            float spread = 4.5 + depth * (0.12 + 0.09 * ripple);
            float col_env = exp(-pow(lx_d / spread, 2.0)) * exp(-depth * 0.045);
            float crest = smoothstep(0.32, 0.96, slope * 0.5 + 0.5);
            float shimmer_k = smoothstep(0.0, 0.5, ripple);
            col += vec3(1.0, 0.72, 0.32) * col_env * crest * shimmer_k * 0.58 * flicker * (1.0 - deep * 0.4);

            // Subtle crisp twilight meniscus glint right along the shoreline contact.
            float shore_line = exp(-depth * 2.4);
            col = mix(col, vec3(0.06, 0.09, 0.18) + vec3(0.45, 0.28, 0.12) * exp(-pow(lx_d / 18.0, 2.0)) * flicker, shore_line * 0.65);
        }

        // Subtle atmospheric filmic finish & anti-banding dither.
        col = col / (1.0 + 0.22 * col);
        col += (hash12(gl_FragCoord.xy + 13.7) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_time: float4,
    u_ctl: float4,
}

let SHORE = 62.0;
let LOOP = 8.0;

var effect = gfx::Pipeline { 0 };
var spr_tex = gfx::Texture { 0 };
var spr_samp = gfx::Sampler { 0 };
var built = false;

export "water-reflection" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(REFLECT_FS);
        spr_tex = gfx::texture2d(960, 600);
        spr_samp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }

    let t = time % LOOP;
    let ripple = number_control("ripple", 1.5);
    let tint = number_control("tint", 0.35);

    let x = -12.0 + 184.0 * t / LOOP;
    let lx = x + 8.0;
    let ly = SHORE - 18.0 + abs(sin(t * 6.4));
    let flicker = 1.0 + 0.08 * sin(time * 23.0) + 0.05 * sin(time * 37.0);

    // Draw the crisp vector explorer + lantern at full 960x600 on a transparent canvas,
    // then upload straight to the GPU so both the shore and its rippling reflection stay razor sharp.
    buffer_start(960, 600, 6);
    actor(x, SHORE - 2.0, walk(t * 0.8), 2.0, "base", "rogue");
    draw_prop("lantern", lx, ly, 5.0, 9.0);
    buffer_end();
    gpu_upload_buffer(spr_tex.id);

    let pack = Numbers {
        float4 { time as f32, t as f32, x as f32, flicker as f32 },
        float4 { ripple as f32, tint as f32, (lx + 2.5) as f32, (ly + 5.5) as f32 },
    };

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, spr_tex, spr_samp);
    gfx::uniforms(gfx::FRAGMENT, 0, pack);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
