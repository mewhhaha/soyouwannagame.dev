namespace sprite_stacking_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Sprite stacking rendered in full 960x600 HD: twelve flat 2D cross-section slices of a retro
// red sports coupe, each rotated to the car's heading and stacked upward by `spacing`.

let STACK_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_car;    // car_x, car_y, heading_rad, spacing_px
        vec4 u_cfg;    // time, hover (1=parked), bg_ready, 0
    };
    layout(set = 2, binding = 0) uniform sampler2D u_bg;

    const int SLICES = 12;

    float sqf(float x) { return x * x; }

    float sd_round_box(vec2 p, vec2 b, float r) {
        vec2 q = abs(p) - b + r;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    }

    float sd_box(vec2 p, vec2 b) {
        vec2 q = abs(p) - b;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
    }

    // Figure-of-eight car position at a given time (matches CPU car_at)
    vec3 car_path(float t_raw) {
        float t = t_raw * 0.55;
        return vec3(
            80.0 + 50.0 * sin(t),
            56.0 + 18.0 * sin(2.0 * t),
            atan(36.0 * cos(2.0 * t), 50.0 * cos(t))
        );
    }

    // Evaluate one flat 2D slice of the retro red sports coupe in local car space:
    // +x is front (nose), -x is rear (tail), y is left/right width.
    // Returns vec4(rgb, coverage). Also outputs signed distance for crisp outline/bevel.
    vec4 eval_slice(int idx, vec2 q, float light_dir_dot, out float out_sd) {
        float aa = 0.22;
        vec3 col = vec3(0.0);
        float d = 99.0;

        // Wheel positions (4 sporty wide tires)
        float d_wfl = sd_round_box(q - vec2( 9.2,  8.4), vec2(3.6, 1.9), 0.8);
        float d_wfr = sd_round_box(q - vec2( 9.2, -8.4), vec2(3.6, 1.9), 0.8);
        float d_wrl = sd_round_box(q - vec2(-9.6,  8.6), vec2(3.9, 2.1), 0.8);
        float d_wrr = sd_round_box(q - vec2(-9.6, -8.6), vec2(3.9, 2.1), 0.8);
        float d_wheels = min(min(d_wfl, d_wfr), min(d_wrl, d_wrr));

        // Sleek tapered retro coupe silhouette (slightly narrower nose, muscular rear haunches)
        float taper = 1.0 - 0.11 * smoothstep(3.0, 17.5, q.x);
        vec2 qb = vec2(q.x, q.y / taper);
        float d_chassis = sd_round_box(qb, vec2(16.6, 8.6), 2.8);
        float d_body = sd_round_box(qb, vec2(17.5, 9.2), 3.1);

        // Rear haunch fender flares
        float d_flare_l = sd_round_box(q - vec2(-9.2,  8.2), vec2(5.2, 1.5), 1.0);
        float d_flare_r = sd_round_box(q - vec2(-9.2, -8.2), vec2(5.2, 1.5), 1.0);
        float d_body_full = min(d_body, min(d_flare_l, d_flare_r));

        // Palette
        vec3 tire_col   = vec3(0.11, 0.11, 0.14);
        vec3 tread_col  = vec3(0.19, 0.19, 0.23);
        vec3 rim_col    = vec3(0.76, 0.80, 0.86);
        vec3 under_col  = vec3(0.24, 0.10, 0.13);
        vec3 chrome_col = vec3(0.84, 0.88, 0.94);
        vec3 paint_deep = vec3(0.72, 0.09, 0.15);
        vec3 paint_red  = vec3(0.92, 0.17, 0.21);
        vec3 paint_hi   = vec3(1.00, 0.34, 0.30);
        vec3 stripe_w   = vec3(0.97, 0.95, 0.90);
        vec3 glass_dark = vec3(0.16, 0.34, 0.50);
        vec3 glass_hi   = vec3(0.58, 0.86, 0.98);
        vec3 seat_col   = vec3(0.20, 0.15, 0.19);
        vec3 dash_col   = vec3(0.13, 0.13, 0.16);
        vec3 head_col   = vec3(1.00, 0.96, 0.72);
        vec3 tail_col   = vec3(1.00, 0.16, 0.22);

        // Twin racing stripe mask along center
        float stripe = 1.0 - smoothstep(1.1, 1.35, abs(abs(q.y) - 1.95));
        float stripe_mask = stripe * step(-16.0, q.x) * step(q.x, 16.8);

        if (idx <= 1) {
            // Slices 0-1: Wide rubber wheels & recessed axle underside
            float d_axle = sd_round_box(q, vec2(12.2, 6.2), 1.5);
            d = idx == 0 ? d_wheels : min(d_wheels, d_axle);
            float tread = 0.5 + 0.5 * sin(q.x * 3.8);
            vec3 wcol = mix(tire_col, tread_col, tread * 0.45);
            // Alloy hubcap visible on outer tire edge of slice 1
            if (idx == 1) {
                float hub = smoothstep(8.2, 9.6, abs(q.y)) *
                            max(1.0 - smoothstep(1.2, 1.8, abs(q.x - 9.2)),
                                1.0 - smoothstep(1.2, 1.8, abs(q.x + 9.6)));
                wcol = mix(wcol, rim_col, hub * 0.75);
            }
            col = mix(under_col, wcol, 1.0 - smoothstep(-aa, aa, d_wheels));
        } else if (idx == 2) {
            // Slice 2: Lower chassis, chrome bumpers, exhaust pipes & wheel tops
            float d_bumper_f = sd_round_box(q - vec2( 16.9, 0.0), vec2(1.1, 6.8), 0.7);
            float d_bumper_r = sd_round_box(q - vec2(-16.9, 0.0), vec2(1.1, 7.2), 0.7);
            float d_pipe_l = sd_box(q - vec2(-17.8,  3.8), vec2(1.1, 0.65));
            float d_pipe_r = sd_box(q - vec2(-17.8, -3.8), vec2(1.1, 0.65));
            d = min(min(d_chassis, d_wheels), min(min(d_bumper_f, d_bumper_r), min(d_pipe_l, d_pipe_r)));
            col = paint_deep;
            col = mix(col, tire_col, 1.0 - smoothstep(-aa, aa, d_wheels));
            float is_chrome = 1.0 - smoothstep(-aa, aa, min(min(d_bumper_f, d_bumper_r), min(d_pipe_l, d_pipe_r)));
            col = mix(col, chrome_col * (0.85 + 0.15 * sin(q.y * 0.8)), is_chrome);
            // Side rocker trim line
            float trim = smoothstep(7.8, 8.6, abs(q.y)) * step(abs(q.x), 6.2);
            col = mix(col, chrome_col * 0.8, trim * 0.6);
        } else if (idx >= 3 && idx <= 5) {
            // Slices 3-5: Sculpted coupe body, fenders, grille, headlights & taillights
            d = d_body_full;
            // Subtle glossy body contour gradient
            float sheen = smoothstep(-9.0, 9.0, q.y * 0.4 + q.x * 0.25);
            col = mix(paint_deep, paint_red, 0.55 + 0.45 * sheen);
            if (idx == 5) col = mix(col, paint_hi, 0.28);

            // Front grille & twin headlights
            float is_front = smoothstep(15.2, 16.5, q.x);
            float hl = is_front * (1.0 - smoothstep(1.3, 1.8, abs(abs(q.y) - 5.1)));
            float grille = is_front * (1.0 - smoothstep(3.4, 3.8, abs(q.y))) * step(idx == 3 ? 0.0 : 1.0, 0.5);
            col = mix(col, vec3(0.14, 0.15, 0.19), grille);
            col = mix(col, head_col, hl * (idx >= 4 ? 1.0 : 0.45));

            // Rear quad taillights & license recess
            float is_rear = 1.0 - smoothstep(-16.6, -15.5, q.x);
            float tl = is_rear * (1.0 - smoothstep(1.5, 2.0, abs(abs(q.y) - 5.2)));
            float rear_panel = is_rear * (1.0 - smoothstep(3.2, 3.6, abs(q.y)));
            col = mix(col, vec3(0.18, 0.14, 0.16), rear_panel * 0.7);
            col = mix(col, tail_col, tl * (idx >= 4 ? 1.0 : 0.55));

            // Side door crease & chrome handle on slice 5
            if (idx == 5) {
                float door_seam = 1.0 - smoothstep(0.15, 0.45, abs(q.x - 2.8));
                float handle = (1.0 - smoothstep(0.8, 1.1, abs(q.x + 2.4))) * smoothstep(8.2, 8.9, abs(q.y));
                col *= 1.0 - 0.25 * door_seam * smoothstep(6.0, 8.5, abs(q.y));
                col = mix(col, chrome_col, handle * 0.9);
            }
            // Racing stripes wrap over front nose and rear fascia on slices 4-5
            if (idx >= 4) {
                float wrap = max(smoothstep(13.0, 15.0, q.x), 1.0 - smoothstep(-15.0, -13.0, q.x));
                col = mix(col, stripe_w, stripe_mask * wrap);
            }
        } else if (idx == 6) {
            // Slice 6: Upper deck, sculpted hood, side mirrors, racing stripes & rear spoiler base
            float d_mir_l = sd_round_box(q - vec2(3.6,  9.6), vec2(1.2, 1.3), 0.55);
            float d_mir_r = sd_round_box(q - vec2(3.6, -9.6), vec2(1.2, 1.3), 0.55);
            d = min(d_body_full, min(d_mir_l, d_mir_r));
            col = mix(paint_red, paint_hi, 0.35 + 0.25 * smoothstep(-6.0, 12.0, q.x));
            // Hood power bulge & vents
            float hood_vent = (1.0 - smoothstep(1.2, 1.6, abs(q.x - 10.2))) *
                              (1.0 - smoothstep(0.7, 1.0, abs(abs(q.y) - 4.3)));
            col = mix(col, vec3(0.22, 0.08, 0.10), hood_vent * 0.85);
            // Crisp dual white racing stripes down hood & trunk
            col = mix(col, stripe_w, stripe_mask);
            // Dark cockpit recess opening
            float d_cockpit = sd_round_box(q - vec2(-2.2, 0.0), vec2(7.0, 6.4), 1.6);
            col = mix(col, dash_col, (1.0 - smoothstep(-aa, aa, d_cockpit)) * 0.88);
            // Headlight & taillight top bevels
            float hl_top = smoothstep(15.6, 16.8, q.x) * (1.0 - smoothstep(1.2, 1.7, abs(abs(q.y) - 5.1)));
            col = mix(col, head_col, hl_top * 0.8);
        } else if (idx == 7) {
            // Slice 7: Lower greenhouse glass, interior bucket seats, steering wheel & rear wing
            float d_cab = sd_round_box(q - vec2(-2.4, 0.0), vec2(8.8, 7.2), 2.1);
            float d_wing = sd_round_box(q - vec2(-15.8, 0.0), vec2(1.6, 8.2), 0.6);
            d = min(d_cab, d_wing);

            float d_inner = sd_round_box(q - vec2(-2.6, 0.0), vec2(6.5, 5.7), 1.4);
            // Specular diagonal reflection across the windshield glass
            float glass_sheen = smoothstep(-0.3, 0.6, sin((q.x + q.y) * 0.35));
            vec3 glass = mix(glass_dark, glass_hi, 0.35 + 0.55 * glass_sheen);
            col = glass;

            // A-pillars & C-pillars painted red
            float pillar = (1.0 - smoothstep(0.8, 1.3, abs(q.x - 3.6))) * smoothstep(5.4, 6.6, abs(q.y));
            pillar = max(pillar, (1.0 - smoothstep(1.1, 1.6, abs(q.x + 8.4))) * smoothstep(5.2, 6.4, abs(q.y)));
            col = mix(col, paint_red, pillar);

            // Interior seats & steering wheel inside the greenhouse
            float in_mask = 1.0 - smoothstep(-aa, aa, d_inner);
            vec3 interior = dash_col;
            float seat_l = 1.0 - smoothstep(-aa, aa, sd_round_box(q - vec2(-4.2,  2.8), vec2(2.3, 1.8), 0.7));
            float seat_r = 1.0 - smoothstep(-aa, aa, sd_round_box(q - vec2(-4.2, -2.8), vec2(2.3, 1.8), 0.7));
            float wheel_s = 1.0 - smoothstep(0.4, 0.7, abs(length(q - vec2(1.2, 2.7)) - 1.1));
            interior = mix(interior, seat_col * 1.45, max(seat_l, seat_r));
            interior = mix(interior, vec3(0.45, 0.48, 0.55), wheel_s * 0.7);
            col = mix(col, interior, in_mask * 0.85);

            // Rear racing wing painted red with white stripes
            float w_mask = 1.0 - smoothstep(-aa, aa, d_wing);
            vec3 wing_col = mix(paint_red, stripe_w, stripe * 0.9);
            col = mix(col, wing_col, w_mask);
        } else if (idx == 8 || idx == 9) {
            // Slices 8-9: Tapered wraparound windshield & rear fastback glass
            float shrink = idx == 8 ? 0.0 : 1.1;
            float d_cab = sd_round_box(q - vec2(-2.6, 0.0), vec2(7.6 - shrink * 0.8, 6.5 - shrink * 0.55), 1.9);
            d = d_cab;
            float d_inner = sd_round_box(q - vec2(-2.8, 0.0), vec2(5.4 - shrink * 0.7, 5.0 - shrink * 0.5), 1.2);
            float glass_sheen = smoothstep(-0.2, 0.7, sin((q.x * 0.42 + q.y * 0.28) + 0.5));
            col = mix(glass_dark, glass_hi, 0.42 + 0.52 * glass_sheen);
            // Pillars
            float pillar = (1.0 - smoothstep(0.7, 1.2, abs(q.x - (2.6 - shrink * 0.6)))) * smoothstep(4.6, 5.8, abs(q.y));
            pillar = max(pillar, (1.0 - smoothstep(1.0, 1.5, abs(q.x + (7.6 - shrink * 0.5)))) * smoothstep(4.4, 5.6, abs(q.y)));
            col = mix(col, paint_red, pillar);
            col = mix(col, seat_col, (1.0 - smoothstep(-aa, aa, d_inner)) * 0.65);
        } else {
            // Slices 10-11: Sleek coupe roof panel with glossy highlight & twin racing stripes
            float top_s = idx == 10 ? 0.0 : 0.75;
            d = sd_round_box(q - vec2(-3.0, 0.0), vec2(5.7 - top_s, 5.5 - top_s * 0.85), 1.7);
            col = mix(paint_red, paint_hi, idx == 11 ? 0.55 : 0.30);
            // Sunlit roof specular sheen
            float roof_spec = exp(-sqf((q.x + 1.5 - q.y * 0.35) / 3.4));
            col += vec3(0.28, 0.16, 0.14) * roof_spec * (idx == 11 ? 0.9 : 0.45);
            // Crisp white racing stripes continuing cleanly over the roof
            col = mix(col, stripe_w, stripe * (1.0 - smoothstep(4.8 - top_s, 5.4 - top_s, abs(q.x + 3.0))));
            // Subtle dark sunroof / roof seam detail on top slice
            if (idx == 11) {
                float rim_hi = smoothstep(-1.4, -0.2, d);
                col += vec3(0.18, 0.12, 0.10) * rim_hi * max(light_dir_dot, 0.0);
            }
        }

        // Height-based ambient occlusion + warm sunlight gradient across the stack
        float h_frac = float(idx) / float(SLICES - 1);
        float vertical_light = mix(0.62, 1.12, pow(max(h_frac, 0.0001), 0.75));
        // Subtle directional sun shading across local slice surface
        float dir_shade = 0.92 + 0.14 * clamp(light_dir_dot, -1.0, 1.0);
        col *= vertical_light * dir_shade;

        // Crisp dark micro-bevel along each slice rim so individual stacked plates read clearly
        float border = smoothstep(-0.65, -0.05, d);
        col *= mix(1.0, 0.68, border * 0.65);

        out_sd = d;
        float cov = 1.0 - smoothstep(-aa, aa, d);
        return vec4(col, cov);
    }

    void main() {
        vec2 p = uv * vec2(160.0, 100.0);
        float t = u_cfg.x;
        bool parked = u_cfg.y > 0.5;
        bool bg_ok = u_cfg.z > 0.5;

        // 1. Lush sunlit meadow clearing texture
        vec3 col;
        if (bg_ok) {
            col = texture(u_bg, uv).rgb;
            // Subtle warm golden sunlight warmth & gentle contrast lift
            col = pow(max(col, vec3(0.0001)), vec3(0.96)) * vec3(1.04, 1.03, 0.96);
        } else {
            col = mix(vec3(0.24, 0.52, 0.22), vec3(0.36, 0.65, 0.28), uv.y);
        }

        // Sunlit dappled meadow glow from top-left
        float sun_beam = 1.0 - smoothstep(0.1, 1.3, length((uv - vec2(0.18, 0.12)) * vec2(1.3, 1.0)));
        col += vec3(0.12, 0.11, 0.05) * sun_beam;

        // 2. Curved tire tracks pressed into the meadow grass along the figure-of-eight
        if (!parked) {
            float track_dark = 0.0;
            for (int k = 1; k <= 34; k++) {
                float frac = float(k) / 34.0;
                vec3 past = car_path(t - float(k) * 0.048);
                float pc = cos(past.z);
                float ps = sin(past.z);
                // Left and right rear wheel ground contact points
                vec2 rear = past.xy - vec2(pc, ps) * 8.5;
                vec2 side = vec2(-ps, pc) * 6.8;
                float d1 = length(p - (rear + side));
                float d2 = length(p - (rear - side));
                float tr = max(1.0 - smoothstep(0.9, 2.2, d1), 1.0 - smoothstep(0.9, 2.2, d2));
                track_dark = max(track_dark, tr * (1.0 - frac) * 0.32);
            }
            col *= 1.0 - track_dark;
        }

        // 3. Crisp angled drop shadow + soft ambient contact shadow under the stacked car
        vec2 car_pos = u_car.xy;
        float heading = u_car.z;
        float spacing = u_car.w;
        float cs = cos(heading);
        float sn = sin(heading);
        float scale_inv = 1.0 / 0.85; // slightly generous crisp hero car size

        // Soft cast shadow shifted toward bottom-right (sun from top-left)
        vec2 sh_off = vec2(2.6 + spacing * 1.4, 3.2 + spacing * 0.7);
        vec2 sd_p = (p - car_pos - sh_off) * scale_inv;
        vec2 sq = vec2(sd_p.x * cs + sd_p.y * sn, -sd_p.x * sn + sd_p.y * cs);
        float sh_d = sd_round_box(sq, vec2(17.5, 9.4), 3.4);
        float cast_shadow = 1.0 - smoothstep(-1.0, 4.2, sh_d);

        // Tight dark contact occlusion directly beneath chassis
        vec2 ct_p = (p - car_pos - vec2(0.5, 1.0)) * scale_inv;
        vec2 cq = vec2(ct_p.x * cs + ct_p.y * sn, -ct_p.x * sn + ct_p.y * cs);
        float ct_d = sd_round_box(cq, vec2(17.2, 9.1), 3.0);
        float contact_shadow = 1.0 - smoothstep(-0.5, 2.2, ct_d);

        col *= 1.0 - 0.38 * cast_shadow - 0.28 * contact_shadow;

        // Warm subtle headlight beams cast onto the grass ahead of the car
        vec2 fwd = vec2(cs, sn);
        vec2 perp = vec2(-sn, cs);
        vec2 to_p = p - car_pos;
        float f_dist = dot(to_p, fwd);
        float s_dist = dot(to_p, perp);
        if (f_dist > 11.0 && f_dist < 46.0) {
            float spread = 4.0 + (f_dist - 11.0) * 0.24;
            float beam_l = exp(-sqf((s_dist - 4.2) / spread));
            float beam_r = exp(-sqf((s_dist + 4.2) / spread));
            float falloff = smoothstep(11.0, 16.0, f_dist) * (1.0 - smoothstep(18.0, 46.0, f_dist));
            col += vec3(0.24, 0.22, 0.12) * max(beam_l, beam_r) * falloff * 0.55;
        }

        // 4. Sprite Stacking Loop: draw 12 crisp 2D slices from ground (i=0) to roof (i=11)
        // Track minimum signed distance across all slices to draw a razor-sharp dark silhouette outline
        float min_outline_d = 99.0;
        vec3 car_col = vec3(0.0);
        float car_alpha = 0.0;
        vec2 sun_dir = normalize(vec2(-0.7, -0.7));

        for (int i = 0; i < SLICES; i++) {
            float lift = float(i) * spacing;
            vec2 dp = (p - vec2(car_pos.x, car_pos.y - lift)) * scale_inv;
            // Bounding box early-out for speed
            if (abs(dp.x) > 22.0 || abs(dp.y) > 22.0) continue;

            vec2 q = vec2(dp.x * cs + dp.y * sn, -dp.x * sn + dp.y * cs);
            // Direction of point relative to slice center projected onto sunlight
            float ldot = dot(normalize(dp + vec2(0.001)), sun_dir);
            float slice_sd;
            vec4 sl = eval_slice(i, q, ldot, slice_sd);
            min_outline_d = min(min_outline_d, slice_sd);

            if (sl.a > 0.001) {
                car_col = mix(car_col, sl.rgb, sl.a);
                car_alpha = max(car_alpha, sl.a);
            }
        }

        // Crisp dark comic/pixel-clean silhouette outline around the stacked car
        float outline = (1.0 - smoothstep(0.0, 1.05, min_outline_d)) * (1.0 - car_alpha);
        col = mix(col, vec3(0.06, 0.07, 0.11), outline * 0.78);
        col = mix(col, car_col, car_alpha);

        // Subtle vignette framing the sunlit clearing
        vec2 vig = (uv - 0.5) * vec2(1.1, 1.0);
        col *= 1.0 - dot(vig, vig) * 0.22;

        color = vec4(col, 1.0);
    }
    """);

struct Numbers {
    u_car: float4,
    u_cfg: float4,
}

var effect = gfx::Pipeline { 0 };
var bg_tex = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;
var bg_ready = false;

// The car follows a figure of eight, so it turns both ways. Pointing parks it and steers by hand.
fn car_at(time: f64, px: f64, hover: bool) -> f64[3] {
    if hover { return [80.0, 56.0, (px / 160.0 - 0.5) * 2.0 * PI]; }
    let t = time * 0.55;
    return [80.0 + 50.0 * sin(t), 56.0 + 18.0 * sin(2.0 * t), atan2(36.0 * cos(2.0 * t), 50.0 * cos(t))];
}

export "sprite-stacking" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let spacing = number_control("spacing", 1);
    let car = car_at(time, px, hover);

    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(STACK_FS);
        bg_tex = gfx::texture2d(480, 300);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    if !bg_ready {
        bg_ready = gpu_upload_art(bg_tex.id, "clearing");
    }

    let nums = Numbers {
        float4 { car[0] as f32, car[1] as f32, car[2] as f32, spacing as f32 },
        float4 { time as f32, if hover { 1.0 } else { 0.0 }, if bg_ready { 1.0 } else { 0.0 }, 0.0 },
    };

    gfx::begin_screen(float4 { 0.2, 0.45, 0.2, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, bg_tex, linear);
    gfx::uniforms(gfx::FRAGMENT, 0, nums);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
