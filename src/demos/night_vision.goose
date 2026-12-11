namespace night_vision_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Splinter Cell authentic 960x600 binocular NVG goggles shader:
// Multi-pass real optical halation bloom + crisp dual-circle binocular tube mask over a
// high-detail dark tactical warehouse interior (crates, catwalks, security lamps & armed guards),
// complete with phosphor-green response curve, high-ISO tube grain, CRT scanlines & HUD readout.

let NVG_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_view;   // time, gain (1..40), goggles_on (0/1), bloom_on (0/1)
        vec4 u_pass;   // pass_mode (1 = bright extraction, 0 = final screen), 0, 0, 0
    };
    layout(set = 2, binding = 0) uniform sampler2D u_glow;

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

    float sd_box(vec2 p, vec2 b) {
        vec2 q = abs(p) - b;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
    }

    float sd_seg(vec2 p, vec2 a, vec2 b) {
        vec2 pa = p - a;
        vec2 ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
        return length(pa - ba * h);
    }

    float cov(float d, float aa) {
        return 1.0 - smoothstep(-aa, aa, d);
    }

    // Articulated armed guard silhouette (helmet, tactical vest, rifle, walking stride)
    float guard_silhouette(vec2 p, vec2 feet, float scale_g, float stride, float dir) {
        vec2 q = (p - feet) * vec2(1.6, 1.0) / scale_g;
        q.x *= dir; // +x is facing direction
        float bob = 0.008 * abs(stride);
        float d = 99.0;

        // Tactical helmeted head
        d = min(d, length((q - vec2(0.006, -0.225 + bob)) / vec2(0.025, 0.028)) - 1.0);
        // Helmet brim visor
        d = min(d, sd_box(q - vec2(0.022, -0.232 + bob), vec2(0.018, 0.006)));
        // Broad tactical vest torso
        d = min(d, sd_box(q - vec2(0.0, -0.145 + bob), vec2(0.036, 0.056)) - 0.008);
        // Backpack / gear pouch
        d = min(d, sd_box(q - vec2(-0.042, -0.148 + bob), vec2(0.015, 0.038)) - 0.004);
        // Striding legs (front & back knees/boots)
        float leg1 = sd_seg(q, vec2(0.005, -0.095 + bob), vec2(stride * 0.055, -0.005)) - 0.016;
        float leg2 = sd_seg(q, vec2(-0.005, -0.095 + bob), vec2(-stride * 0.055, -0.005)) - 0.016;
        d = min(d, min(leg1, leg2));
        // Arms holding assault rifle at low-ready
        float arm = sd_seg(q, vec2(0.015, -0.175 + bob), vec2(0.068, -0.135 + bob)) - 0.013;
        float rifle = sd_seg(q, vec2(-0.015, -0.155 + bob), vec2(0.118, -0.115 + bob)) - 0.0075;
        float mag = sd_seg(q, vec2(0.060, -0.132 + bob), vec2(0.065, -0.105 + bob)) - 0.0055;
        d = min(d, min(arm, min(rifle, mag)));

        return 1.0 - smoothstep(-0.004, 0.004, d);
    }

    // Dark tactical warehouse interior: crates, steel girders, mezzanine catwalk, glowing security
    // lamps & patrolling armed guards. Calibrated dark so goggles OFF is near-black except lamps!
    vec3 warehouse_scene(vec2 p, float now) {
        float aa = 0.0022;
        vec3 col = vec3(0.0025, 0.0035, 0.005);

        // 1. Rear Corrugated Steel Warehouse Wall & Roll-Up Loading Bay Door (y < 0.56)
        if (p.y < 0.565) {
            float corr = 0.72 + 0.28 * sin(p.x * 260.0);
            float grime = 0.65 + 0.55 * noise(p * vec2(18.0, 26.0));
            col = vec3(0.010, 0.013, 0.016) * corr * grime * (0.45 + 0.55 * smoothstep(0.05, 0.52, p.y));

            // Overhead steel ceiling trusses & ventilation ductwork (y < 0.16)
            if (p.y < 0.16) {
                float beam = step(abs(p.y - 0.11), 0.012);
                float truss = step(abs(fract(p.x * 10.0 + p.y * 12.0) - 0.5), 0.06) * step(0.02, p.y) * step(p.y, 0.11);
                float duct = cov(sd_box(p - vec2(0.50, 0.055), vec2(0.36, 0.026)), aa);
                col = mix(col, vec3(0.022, 0.025, 0.028), max(beam, max(truss * 0.7, duct * 0.8)));
            }

            // Large ribbed steel loading-bay roll-up door at rear center (x: 0.36..0.64, y: 0.37..0.56)
            float d_bay = sd_box(p - vec2(0.50, 0.465), vec2(0.14, 0.095));
            if (d_bay < aa) {
                float ribs = 0.55 + 0.45 * sin(p.y * 420.0);
                float frame = smoothstep(-0.012, 0.0, d_bay);
                vec3 door_c = mix(vec3(0.020, 0.024, 0.026) * ribs, vec3(0.008, 0.010, 0.012), frame);
                col = mix(col, door_c, cov(d_bay, aa));
            }

            // Structural vertical I-beam steel columns receding in depth
            float col_l = cov(sd_box(p - vec2(0.16, 0.34), vec2(0.022, 0.24)), aa);
            float col_r = cov(sd_box(p - vec2(0.84, 0.34), vec2(0.022, 0.24)), aa);
            float col_ml = cov(sd_box(p - vec2(0.34, 0.36), vec2(0.012, 0.21)), aa);
            float col_mr = cov(sd_box(p - vec2(0.66, 0.36), vec2(0.012, 0.21)), aa);
            float cols = max(max(col_l, col_r), max(col_ml, col_mr));
            float rivet = 0.85 + 0.3 * sin(p.y * 160.0);
            col = mix(col, vec3(0.024, 0.028, 0.032) * rivet, cols);

            // Side receding perspective warehouse walls
            if (p.x < 0.14 || p.x > 0.86) {
                float side_d = p.x < 0.14 ? (0.14 - p.x) : (p.x - 0.86);
                float panel = 0.75 + 0.25 * sin(side_d * 180.0);
                col = mix(col, vec3(0.014, 0.017, 0.020) * panel, smoothstep(0.0, 0.02, side_d));
            }
        }

        // 2. Concrete Warehouse Floor in 1-Point Perspective (y >= 0.56)
        if (p.y >= 0.558) {
            float depth = min(1.0 / max(p.y - 0.52, 0.02), 36.0);
            vec2 fp = vec2((p.x - 0.5) * depth * 2.2, depth * 0.9);
            float conc = 0.65 + 0.45 * noise(fp * 2.6) + 0.25 * noise(fp * 8.5);
            // Concrete expansion slab joints
            vec2 slab = abs(fract(fp * vec2(0.55, 0.7)) - 0.5);
            float seam = smoothstep(0.47, 0.495, max(slab.x, slab.y));
            vec3 floor_c = vec3(0.018, 0.022, 0.022) * conc * (1.0 - 0.55 * seam);

            // Painted industrial aisle lane markings & hazard stripes
            float lane_l = 1.0 - smoothstep(0.02, 0.055, abs(abs(fp.x) - 0.95));
            floor_c += vec3(0.032, 0.030, 0.014) * lane_l;
            // Center floor drainage grate
            float grate = (1.0 - smoothstep(0.09, 0.13, abs(fp.x))) * step(0.5, fract(fp.y * 8.0));
            floor_c = mix(floor_c, vec3(0.008, 0.010, 0.010), grate * 0.7);

            col = mix(col, floor_c, smoothstep(0.558, 0.563, p.y));
        }

        // 3. Upper Steel Mezzanine Catwalk (y ~ 0.31..0.35) + Patrolling Upper Guard + Access Ladder
        // Upper patrolling guard behind the catwalk safety rail
        float walk_hi = 0.22 + 0.56 * (0.5 + 0.5 * sin(now * 0.34 + 1.2));
        float dir_hi = cos(now * 0.34 + 1.2) >= 0.0 ? 1.0 : -1.0;
        float guard_hi = guard_silhouette(p, vec2(walk_hi, 0.322), 0.38, sin(now * 5.2), dir_hi);
        col = mix(col, vec3(0.032, 0.038, 0.036), guard_hi);

        // Catwalk steel I-beam deck, diagonal truss & handrails
        float deck = cov(sd_box(p - vec2(0.50, 0.332), vec2(0.46, 0.012)), aa);
        float top_rail = cov(sd_box(p - vec2(0.50, 0.275), vec2(0.46, 0.0032)), aa);
        float mid_rail = cov(sd_box(p - vec2(0.50, 0.302), vec2(0.46, 0.0025)), aa);
        float rail_post = step(abs(fract(p.x * 16.0) - 0.5), 0.045) * step(0.275, p.y) * step(p.y, 0.332) * step(0.04, p.x) * step(p.x, 0.96);
        float catwalk_m = max(deck, max(max(top_rail, mid_rail), rail_post));
        col = mix(col, vec3(0.030, 0.036, 0.038), catwalk_m);

        // Vertical steel ladder climbing up to the catwalk at x = 0.245
        float lad_rails = max(cov(abs(p.x - 0.232) - 0.003, aa), cov(abs(p.x - 0.258) - 0.003, aa)) * step(0.325, p.y) * step(p.y, 0.585);
        float lad_rungs = step(abs(fract(p.y * 34.0) - 0.5), 0.12) * step(0.232, p.x) * step(p.x, 0.258) * step(0.33, p.y) * step(p.y, 0.58);
        col = mix(col, vec3(0.032, 0.038, 0.038), max(lad_rails, lad_rungs));

        // 4. Stacked Tactical Cargo Crates, Shipping Pallets & Oil Drums
        // Left foreground cargo crate stack (two stacked crates with wooden slats & cross-braces)
        for (int c = 0; c < 3; c++) {
            vec2 cc = c == 0 ? vec2(0.14, 0.65) : (c == 1 ? vec2(0.255, 0.61) : vec2(0.155, 0.525));
            vec2 ch = c == 0 ? vec2(0.078, 0.095) : (c == 1 ? vec2(0.052, 0.068) : vec2(0.052, 0.045));
            float dc = sd_box(p - cc, ch);
            if (dc < aa) {
                vec2 cp = (p - cc) / ch; // -1..1
                float slats = 0.78 + 0.22 * sin(cp.y * 22.0);
                float border = smoothstep(0.78, 0.92, max(abs(cp.x), abs(cp.y)));
                float diag = 1.0 - smoothstep(0.10, 0.18, abs(cp.x - cp.y));
                float metal = max(border, diag * 0.75);
                vec3 crate_c = mix(vec3(0.030, 0.028, 0.022) * slats, vec3(0.044, 0.046, 0.042), metal);
                // Side shadow depth
                crate_c *= 0.75 + 0.35 * smoothstep(-1.0, 0.8, -cp.y);
                col = mix(col, crate_c, cov(dc, aa));
            }
        }
        // Right side heavy military crate + twin ribbed steel oil drums
        float d_rc = sd_box(p - vec2(0.84, 0.64), vec2(0.075, 0.092));
        if (d_rc < aa) {
            vec2 cp = (p - vec2(0.84, 0.64)) / vec2(0.075, 0.092);
            float border = smoothstep(0.80, 0.94, max(abs(cp.x), abs(cp.y)));
            float diag = 1.0 - smoothstep(0.10, 0.18, abs(cp.x + cp.y));
            vec3 rc_col = mix(vec3(0.026, 0.032, 0.026), vec3(0.045, 0.050, 0.045), max(border, diag * 0.7));
            col = mix(col, rc_col, cov(d_rc, aa));
        }
        for (int dr = 0; dr < 2; dr++) {
            vec2 dc_pos = dr == 0 ? vec2(0.735, 0.635) : vec2(0.688, 0.618);
            vec2 dh = dr == 0 ? vec2(0.026, 0.058) : vec2(0.022, 0.048);
            float dd = sd_box(p - dc_pos, dh) - 0.005;
            if (dd < aa) {
                float dx = clamp((p.x - dc_pos.x) / dh.x, -1.0, 1.0);
                float cyl = 0.45 + 0.65 * sqrt(max(1.0 - dx * dx, 0.01));
                float ribs = 1.0 + 0.35 * exp(-sq(abs(p.y - dc_pos.y) - dh.y * 0.36) / 0.00008);
                col = mix(col, vec3(0.032, 0.036, 0.040) * cyl * ribs, cov(dd, aa));
            }
        }

        // 5. Primary Patrolling Armed Guard Crossing the Lower Warehouse Aisle
        float walk_lo = fract(now / 12.5) * 1.18 - 0.09;
        float stride_lo = sin(now * 6.4);
        // Subtle rifle tactical flashlight beam sweeping ahead of the patrolling guard
        vec2 gun_tip = vec2(walk_lo + 0.065, 0.715);
        vec2 fp_g = p - gun_tip;
        if (fp_g.x > 0.0 && fp_g.x < 0.28) {
            float cone_w = 0.015 + fp_g.x * 0.32;
            float beam_g = exp(-sq((fp_g.y - fp_g.x * 0.14) / cone_w)) *
                           smoothstep(0.0, 0.03, fp_g.x) * (1.0 - smoothstep(0.08, 0.28, fp_g.x));
            col += vec3(0.11, 0.11, 0.09) * beam_g;
        }
        // Grounded shadow beneath guard
        float g_sh = 1.0 - smoothstep(0.015, 0.065, length((p - vec2(walk_lo, 0.825)) * vec2(1.0, 3.8)));
        col *= 1.0 - 0.65 * g_sh;
        float guard_lo = guard_silhouette(p, vec2(walk_lo, 0.825), 0.78, stride_lo, 1.0);
        // Guard stands out sharply when NVG amplifies, yet stays stealthy dark without goggles
        col = mix(col, vec3(0.046, 0.052, 0.048), guard_lo);

        // 6. Intensely Glowing Security Lamps & Volumetric Cones (bloom strongly in NVG!)
        for (int i = 0; i < 3; i++) {
            vec2 lp = i == 0 ? vec2(0.28, 0.185) : (i == 1 ? vec2(0.72, 0.185) : vec2(0.50, 0.365));
            float rad = i < 2 ? 0.018 : 0.013;
            float power = i < 2 ? 7.5 : 5.5;
            // Overhead lamp housing & hanging stem
            if (i < 2) {
                float stem = cov(sd_box(p - vec2(lp.x, lp.y * 0.5), vec2(0.003, lp.y * 0.5)), aa);
                float hood = cov(sd_box(p - vec2(lp.x, lp.y - 0.014), vec2(0.026, 0.008)), aa);
                col = mix(col, vec3(0.02, 0.022, 0.024), max(stem, hood));
            }
            // Bright incandescent / sodium security lamp bulb (far above 1.0 -> triggers real NVG halation!)
            float d_bulb = length((p - lp) * vec2(1.6, 1.0));
            float bulb = 1.0 - smoothstep(rad * 0.65, rad * 1.15, d_bulb);
            col += vec3(1.0, 0.92, 0.72) * power * bulb;
            // Subtle volumetric downward light cone & bright pool on warehouse floor
            if (p.y > lp.y) {
                float dy = p.y - lp.y;
                float spread = 0.035 + dy * 0.52;
                float cone = exp(-sq((p.x - lp.x) / spread)) * exp(-dy * 2.4);
                col += vec3(0.85, 0.78, 0.62) * (i < 2 ? 0.055 : 0.04) * cone;
            }
            // Floor light pool directly underneath lamps
            if (p.y > 0.56 && i < 2) {
                float pool = exp(-sq((p.x - lp.x) / 0.16)) * exp(-sq((p.y - 0.68) / 0.16));
                col += vec3(0.08, 0.075, 0.06) * pool;
            }
        }

        // Faint blinking red security camera LED on right structural girder (x=0.83, y=0.25)
        float cam_blink = step(0.5, fract(now * 0.9));
        float led = 1.0 - smoothstep(0.004, 0.009, length((p - vec2(0.822, 0.245)) * vec2(1.6, 1.0)));
        col += vec3(3.2, 0.25, 0.15) * led * cam_blink;

        return col;
    }

    float amplified_luma(vec2 p, float now, float gain) {
        vec3 c = warehouse_scene(p, now);
        return dot(c, vec3(0.28, 0.60, 0.12)) * gain;
    }

    void main() {
        float now = u_view.x;
        float gain = u_view.y;
        bool goggles = u_view.z > 0.5;
        bool bloom_on = u_view.w > 0.5;

        // Slight barrel lens curvature inside NVG goggles for authentic optics
        vec2 sample_uv = uv;
        if (goggles) {
            vec2 dc = uv - 0.5;
            sample_uv = 0.5 + dc * (0.985 + 0.06 * dot(dc, dc));
        }

        // Pass 1: Bright pass extraction (intensifier tube overflow above 1.0, scaled linearly)
        if (u_pass.x > 0.5) {
            float amp = amplified_luma(sample_uv, now, gain);
            float over = clamp((amp - 0.95) / 18.0, 0.0, 1.0);
            color = vec4(vec3(over), 1.0);
            return;
        }

        // Goggles OFF: nearly pitch-black night warehouse; only security lamps & dim light pools stand out
        if (!goggles) {
            vec3 raw = warehouse_scene(uv, now);
            vec3 dark_col = pow(max(raw, vec3(0.00001)), vec3(0.88));
            // Subtle night eye vignette
            vec2 dv = (uv - 0.5) * vec2(1.1, 1.0);
            dark_col *= 1.0 - dot(dv, dv) * 0.28;
            color = vec4(clamp(dark_col, 0.0, 1.0), 1.0);
            return;
        }

        // Goggles ON: Splinter Cell Binocular NVG Post-Processing Chain
        // 1. Gain amplification + real optical halation bloom
        float amp = amplified_luma(sample_uv, now, gain);
        if (bloom_on) {
            amp += texture(u_glow, uv).r * 18.0 * 2.4;
        }

        // 2. Live High-ISO Electronic Intensifier Tube Grain (grows with signal & gain)
        float frame_seed = floor(now * 28.0) * 37.3;
        float g1 = hash(gl_FragCoord.xy + frame_seed) - 0.5;
        float g2 = hash(floor(gl_FragCoord.xy * 0.5) + frame_seed + 11.7) - 0.5;
        float grain = (g1 * 0.72 + g2 * 0.28) * (0.30 + 0.011 * gain) * sqrt(amp + 0.03);
        amp = max(amp + grain, 0.0);

        // 3. Military P43 Phosphor-Green Tone Curve (soft white-mint highlight rollover)
        float level = 1.0 - exp(-amp * 0.92);
        vec3 phosphor = vec3(0.09, 1.00, 0.28) * level;
        // Overdriven incandescent security lamps bloom toward glowing pale mint-white
        phosphor += vec3(0.68, 0.24, 0.56) * pow(max(level - 0.78, 0.0001), 1.6) * 2.8;

        // 4. Fine CRT Micro-Channel Scanlines & Slow Drifting Phosphor Refresh Bar
        float scan = 0.87 + 0.13 * sin(uv.y * 1550.0);
        float refresh = 1.0 + 0.08 * smoothstep(0.88, 1.0, sin(uv.y * 6.5 - now * 1.6));
        phosphor *= scan * refresh;

        // 5. Crisp Dual-Circle Binocular Optical Goggle Mask
        // Two overlapping circular military intensifier tubes (aspect-corrected 1.6 : 1.0)
        vec2 aspect_uv = vec2((uv.x - 0.5) * 1.6, uv.y - 0.5);
        float d_left  = length(aspect_uv - vec2(-0.275, 0.0));
        float d_right = length(aspect_uv - vec2( 0.275, 0.0));
        float d_tube = min(d_left, d_right);
        float tube_r = 0.455;

        // Optical tube lens darkening toward each circular rim + crisp hard binocular aperture edge
        float lens_vig = 1.0 - smoothstep(0.24, tube_r, d_tube) * 0.62;
        float aperture = 1.0 - smoothstep(tube_r - 0.012, tube_r + 0.005, d_tube);

        // Faint luminous green internal optical bezel reflection ring right inside each tube rim
        float bezel_ring = exp(-sq((d_tube - (tube_r - 0.014)) / 0.006));
        phosphor = phosphor * lens_vig + vec3(0.14, 0.55, 0.22) * bezel_ring * 0.35;

        // Subtle tactical NVG optical reticle ticks (hairline center cross + top compass ticks)
        vec2 rc = (uv - 0.5) * vec2(160.0, 100.0);
        float ret_h = (1.0 - smoothstep(0.16, 0.30, abs(rc.y))) *
                      smoothstep(2.5, 2.8, abs(rc.x)) * (1.0 - smoothstep(6.2, 6.5, abs(rc.x)));
        float ret_v = (1.0 - smoothstep(0.16, 0.30, abs(rc.x))) *
                      smoothstep(2.5, 2.8, abs(rc.y)) * (1.0 - smoothstep(6.2, 6.5, abs(rc.y)));
        float compass = (1.0 - smoothstep(0.15, 0.28, abs(fract(uv.x * 24.0) - 0.5))) *
                        step(0.11, uv.y) * step(uv.y, 0.128) *
                        smoothstep(0.32, 0.36, uv.x) * (1.0 - smoothstep(0.64, 0.68, uv.x));
        phosphor += vec3(0.18, 0.85, 0.32) * clamp(max(max(ret_h, ret_v), compass), 0.0, 1.0) * 0.42;

        // Pitch-black matte rubber binocular housing outside the dual optical tubes
        vec3 housing = vec3(0.008, 0.012, 0.010);
        vec3 col = mix(housing, phosphor, aperture);

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

// Separable wide Gaussian blur for realistic NVG phosphor halation bloom
let BLUR_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_src;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_along;   // step_x, step_y, 0, 0
    };
    const float weights[10] = float[10](0.1332, 0.1260, 0.1066, 0.0808, 0.0548,
                                        0.0332, 0.0180, 0.0088, 0.0038, 0.0015);

    void main() {
        vec3 sum = texture(u_src, uv).rgb * weights[0];
        for (int k = 1; k <= 9; k++) {
            vec2 off = u_along.xy * float(k) * 2.4;
            sum += texture(u_src, clamp(uv + off, vec2(0.002), vec2(0.998))).rgb * weights[k];
            sum += texture(u_src, clamp(uv - off, vec2(0.002), vec2(0.998))).rgb * weights[k];
        }
        color = vec4(sum, 1.0);
    }
    """);

struct Numbers {
    u_view: float4,
    u_pass: float4,
}
struct Direction {
    u_along: float4,
}

var effect = gfx::Pipeline { 0 };
var blur = gfx::Pipeline { 0 };
var bright_image = gfx::Texture { 0 };
var blur_a = gfx::Texture { 0 };
var blur_b = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;

fn flag(name: const u8[:]) -> f32 {
    return if toggle(name) { 1.0 } else { 0.0 };
}

fn small_image() -> gfx::Texture {
    gfx::texture2d(320, 200, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET)
}

fn run_pass<T>(target: gfx::Texture, pipeline: gfx::Pipeline, numbers: T, source: gfx::Texture) {
    gfx::begin_pass(target, gfx::Texture { 0 }, float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(pipeline);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::bind_texture(gfx::FRAGMENT, 0, source, linear);
    gfx::draw(3);
    gfx::end_pass();
}

export "night-vision" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        bright_image = small_image();
        blur_a = small_image();
        blur_b = small_image();
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        effect = screen_shader(NVG_FS);
        blur = screen_shader(BLUR_FS);
        built = true;
    }

    let gain = number_control("gain", 14);
    let goggles_on = toggle("goggles");
    let view = float4 { time as f32, gain as f32, if goggles_on { 1.0 } else { 0.0 }, flag("bloom") };
    let across = Direction { float4 { 1.0 / 320.0, 0.0, 0.0, 0.0 } };
    let down   = Direction { float4 { 0.0, 1.0 / 200.0, 0.0, 0.0 } };

    // Bright pass extraction -> 2-iteration separable Gaussian halation blur
    run_pass(bright_image, effect, Numbers { view, float4 { 1.0, 0.0, 0.0, 0.0 } }, blur_b);
    run_pass(blur_a, blur, across, bright_image);
    run_pass(blur_b, blur, down, blur_a);
    run_pass(blur_a, blur, across, blur_b);
    run_pass(blur_b, blur, down, blur_a);

    // Final 960x600 binocular NVG pass
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers { view, float4 { 0.0, 0.0, 0.0, 0.0 } });
    gfx::bind_texture(gfx::FRAGMENT, 0, blur_b, linear);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    // Tactical phosphor-green battery & gain HUD readout tucked cleanly inside the binocular optics
    if goggles_on {
        opacity(0.78);
        // Bottom-left tube: Gain readout
        label("NVG  GAIN", 32.0, 82.0, "#6dff92", 3.2, 0.0);
        label_number(gain, 0, 54.0, 82.0, "#b8ffc8", 3.2, 0.0);
        label("X", if gain >= 9.5 { 59.0 } else { 56.5 }, 82.0, "#6dff92", 3.2, 0.0);

        // Bottom-right tube: Tactical battery indicator
        let bx = 104.0;
        let by = 82.2;
        box(bx, by, 10.5, 4.0, "#6dff92");
        rect(bx + 10.5, by + 1.0, 1.1, 2.0, "#6dff92");
        for seg in 4 {
            rect(bx + 1.1 + seg * 2.2, by + 0.9, 1.6, 2.2, "#8cffaa");
        }
        label("94%", bx + 13.5, 82.0, "#6dff92", 3.2, 0.0);
        opacity(1.0);
    }
}
