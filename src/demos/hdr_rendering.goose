namespace hdr_rendering_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Photorealistic 960x600 sunlit art gallery interior comparing an 8-bit LDR buffer (left)
// against a floating-point HDR buffer (right) with real multi-pass optical Gaussian bloom,
// live exposure adaptation, and ACES filmic tone mapping.

let GALLERY_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_look;   // time, exposure, bloom threshold, divider x (0..160)
        vec4 u_pass;   // pass_mode (1 = bright extraction pass, 0 = final composite), 0, 0, 0
    };
    layout(set = 2, binding = 0) uniform sampler2D u_bloom;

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
        for (int i = 0; i < 4; i++) {
            v += a * noise(p);
            p = p * 2.03 + vec2(11.7, 5.3);
            a *= 0.5;
        }
        return v;
    }

    float sd_round_box(vec2 p, vec2 b, float r) {
        vec2 q = abs(p) - b + r;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    }

    float sd_box(vec2 p, vec2 b) {
        vec2 q = abs(p) - b;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
    }

    float sd_ellipse(vec2 p, vec2 r) {
        return (length(p / r) - 1.0) * min(r.x, r.y);
    }

    float cov(float d, float aa) {
        return 1.0 - smoothstep(-aa, aa, d);
    }

    // Slanted sunlit window light patch falling across the oak floorboards (with mullion shadows)
    float sun_patch(float wx, vec2 p, float aa) {
        float k = (p.y - 68.0) * 0.92;
        float left_e  = wx - 3.0 - k;
        float right_e = wx + 37.0 - k;
        float x_in = smoothstep(left_e - 1.4, left_e + 1.4, p.x) *
                     (1.0 - smoothstep(right_e - 1.4, right_e + 1.4, p.x));
        float y_in = smoothstep(68.2, 70.0, p.y) * (1.0 - smoothstep(94.5, 97.5, p.y));
        // Mullion shadow bars across the patch
        float vbar = 1.0 - smoothstep(0.6, 1.8, abs(p.x - (wx + 17.0 - k)));
        float hbar1 = 1.0 - smoothstep(0.5, 1.6, abs(p.y - 78.5));
        float hbar2 = 1.0 - smoothstep(0.5, 1.6, abs(p.y - 87.5));
        float bars = max(vbar, max(hbar1, hbar2));
        return x_in * y_in * mix(1.0, 0.16, bars);
    }

    // Blazing exterior sunlit landscape view through a mullioned gallery window (true linear HDR radiance!)
    vec3 outside_view(float wx, vec2 p, float now, float aa) {
        // High-radiance sunlit sky gradient: zenith azure -> glowing golden horizon
        float h = clamp((p.y - 9.0) / 48.0, 0.0, 1.0);
        vec3 sky_top = vec3(0.75, 1.35, 2.55);
        vec3 sky_mid = vec3(1.45, 1.95, 2.75);
        vec3 sky_hor = vec3(2.55, 2.35, 1.95);
        vec3 col = h < 0.55 ? mix(sky_top, sky_mid, h / 0.55)
                            : mix(sky_mid, sky_hor, (h - 0.55) / 0.45);

        // Soft luminous sunlit cumulus clouds
        float cl_n = fbm(vec2((p.x - wx) * 0.11 + now * 0.08, p.y * 0.22));
        float cl = smoothstep(0.52, 0.78, cl_n) * (1.0 - smoothstep(26.0, 44.0, p.y));
        col = mix(col, vec3(3.2, 3.1, 2.95), cl * 0.75);

        // Blinding radiant sun (350+ linear radiance units!) with warm atmospheric solar corona
        vec2 sun_pos = vec2(wx + 24.5 + 2.2 * sin(now * 0.35), 21.5);
        float sd = length(p - sun_pos);
        col += vec3(8.0, 6.2, 3.4) * exp(-sd * 0.22);
        col += vec3(38.0, 30.0, 18.0) * exp(-sd * 0.65);
        float sun_disc = 1.0 - smoothstep(4.2 - aa, 4.2 + aa, sd);
        col = mix(col, vec3(360.0, 330.0, 260.0), sun_disc);

        // Distant misty sunlit blue ridge
        float rx = p.x - wx;
        float ridge_far = 41.5 + 3.2 * sin(rx * 0.14 + 0.8) + 1.6 * sin(rx * 0.31);
        float far_m = smoothstep(ridge_far - aa, ridge_far + aa, p.y);
        col = mix(col, vec3(0.62, 0.92, 1.32), far_m);

        // Rolling sunlit Tuscan cypress hills in warm afternoon sunlight
        float ridge_near = 46.5 + 2.6 * sin(rx * 0.18 + 2.4) + 1.1 * cos(rx * 0.45);
        float near_m = smoothstep(ridge_near - aa, ridge_near + aa, p.y);
        float field_n = fbm(vec2(rx * 0.25, p.y * 0.4));
        vec3 hill_col = mix(vec3(0.45, 0.96, 0.38), vec3(0.95, 1.28, 0.44), field_n);
        // Distant sunlit cypress tree silhouettes along the crest
        float cyp = smoothstep(0.70, 0.88, sin(rx * 1.15) * 0.5 + 0.5) *
                    (1.0 - smoothstep(ridge_near - 2.6, ridge_near + 0.5, p.y)) *
                    smoothstep(ridge_near - 4.2, ridge_near - 2.4, p.y);
        col = mix(col, vec3(0.24, 0.52, 0.24), cyp * 0.75);
        col = mix(col, hill_col, near_m);
        return col;
    }

    // Framed museum landscape painting (painted canvas, mid-tone reflectance < 0.7)
    vec3 painting_canvas(vec2 q, int which, float lit) {
        // q in [0..1] x [0..1]
        vec3 sky_a = which == 0 ? vec3(0.24, 0.42, 0.66) : vec3(0.48, 0.28, 0.42);
        vec3 sky_b = which == 0 ? vec3(0.76, 0.58, 0.36) : vec3(0.84, 0.52, 0.26);
        vec3 col = mix(sky_a, sky_b, pow(max(q.y, 0.0001), 0.9));
        // Painted sun/moon orb
        vec2 orb = which == 0 ? vec2(0.72, 0.28) : vec2(0.32, 0.32);
        col += vec3(0.55, 0.42, 0.20) * exp(-length(q - orb) * 6.5);
        // Distant mountain silhouette
        float mtn = 0.54 - 0.16 * exp(-sq((q.x - (which == 0 ? 0.38 : 0.62)) * 3.8))
                         - 0.09 * sin(q.x * 9.0 + float(which) * 2.0);
        if (q.y > mtn) {
            col = mix(vec3(0.14, 0.20, 0.30), vec3(0.26, 0.28, 0.38), smoothstep(mtn, mtn + 0.12, q.y));
        }
        // Reflective foreground lake & dark pine bank
        float lake = 0.68 + 0.03 * sin(q.x * 11.0);
        if (q.y > lake) {
            vec3 water = mix(sky_b * 0.65, vec3(0.12, 0.22, 0.34), (q.y - lake) / 0.32);
            water += vec3(0.28, 0.22, 0.12) * exp(-abs(q.x - orb.x) * 8.0) * (0.6 + 0.4 * sin(q.y * 90.0));
            col = water;
        }
        float bank = 0.80 + 0.06 * sin(q.x * 6.5 + float(which) * 3.0);
        if (q.y > bank) {
            col = mix(vec3(0.08, 0.18, 0.10), vec3(0.16, 0.28, 0.14), noise(q * 24.0));
        }
        // Subtle canvas linen weave
        float weave = 0.96 + 0.04 * sin(q.x * 120.0) * sin(q.y * 150.0);
        return col * lit * weave * 0.68;
    }

    // Complete gallery scene radiance in true linear physical light units (white plaster ~ 0.92,
    // sunlit floor patches ~ 4.8, pendant lamp filament ~ 13.0, exterior sun ~ 360.0).
    vec3 scene_radiance(vec2 p, float now, float aa) {
        float flick = 1.0 + 0.04 * sin(now * 5.2) + 0.025 * sin(now * 8.9 + 1.2);

        // Room illumination: cool daylight from both windows + warm golden falloff from pendant lamp
        vec2 lamp_pos = vec2(80.0, 31.5);
        float d_lamp = length(p - lamp_pos);
        float lamp_glow = exp(-d_lamp * d_lamp / 950.0) * flick;
        float win_bounce = exp(-sq((p.x - 29.0) / 36.0)) + exp(-sq((p.x - 131.0) / 36.0));
        vec3 wall_light = vec3(0.68, 0.72, 0.78) * (0.72 + 0.24 * win_bounce)
                        + vec3(0.42, 0.28, 0.14) * lamp_glow * 1.15;

        // 1. Warm Venetian Plaster Gallery Back Wall (albedo ~ 0.94 so illuminated wall sits right near 0.90-0.96)
        float plaster = 0.96 + 0.055 * fbm(p * 0.45);
        // Subtle corner & ceiling cornice ambient occlusion
        float corner_ao = 0.84 + 0.16 * smoothstep(0.0, 14.0, min(p.x, 160.0 - p.x));
        float ceil_ao = 0.82 + 0.18 * smoothstep(3.5, 13.0, p.y);
        vec3 col = vec3(0.95, 0.92, 0.87) * wall_light * plaster * corner_ao * ceil_ao;

        // Upper gallery crown molding & subtle plaster reveal shadow
        if (p.y < 5.5) {
            float mold = 1.0 - smoothstep(3.8 - aa, 3.8 + aa, p.y);
            float groove = exp(-sq((p.y - 4.1) / 0.45));
            col = mix(col, vec3(0.86, 0.84, 0.80) * wall_light, mold);
            col *= 1.0 - 0.22 * groove;
        }

        // Architectural skirting baseboard (y: 63.5..68.0)
        if (p.y > 63.0 && p.y < 69.0) {
            float base_m = smoothstep(63.6 - aa, 63.6 + aa, p.y);
            float trim_hi = exp(-sq((p.y - 64.2) / 0.45));
            float floor_ao = exp(-sq((p.y - 67.8) / 0.85));
            vec3 skirt = vec3(0.84, 0.82, 0.78) * wall_light * (0.90 + 0.18 * trim_hi) * (1.0 - 0.30 * floor_ao);
            col = mix(col, skirt, base_m);
        }

        // 2. Perspective Warm Oak Plank Floorboards + Blazing Sunlit Window Patches
        if (p.y > 67.4) {
            float floor_m = smoothstep(67.8 - aa, 67.8 + aa, p.y);
            float persp = 1.0 / max(p.y - 60.5, 0.5);
            float fx = (p.x - 80.0) * persp * 11.5;
            float fz = persp * 34.0;
            float plank_row = floor(fz * 1.4);
            float plank_col = floor((fx + plank_row * 3.7) * 0.26);
            float p_id = hash(vec2(plank_col * 7.3, plank_row * 3.1));

            // Fine oak wood grain fibers running along planks
            float grain = fbm(vec2(fx * 0.45 + p_id * 15.0, fz * 5.2 + sin(fx * 0.2) * 1.5));
            float seam_z = smoothstep(0.45, 0.495, abs(fract(fz * 1.4) - 0.5));
            float seam_x = smoothstep(0.475, 0.498, abs(fract((fx + plank_row * 3.7) * 0.26) - 0.5));
            float seam = max(seam_z, seam_x * 0.85);

            vec3 oak_a = vec3(0.36, 0.21, 0.11);
            vec3 oak_b = vec3(0.54, 0.34, 0.18);
            vec3 oak = mix(oak_a, oak_b, clamp(p_id * 0.55 + grain * 0.55, 0.0, 1.0));
            oak *= 1.0 - 0.42 * seam;

            // Floor ambient light + glossy reflection sheen below windows & lamp
            float floor_ao = 0.65 + 0.35 * smoothstep(67.8, 74.0, p.y);
            vec3 floor_col = oak * (vec3(0.52, 0.48, 0.44) + vec3(0.45, 0.34, 0.20) * lamp_glow * 1.4) * floor_ao;

            // Subtle specular wood varnish glint beneath the two sunlit windows
            float refl_l = exp(-sq((p.x - 28.0) / 18.0)) * smoothstep(68.0, 86.0, p.y);
            float refl_r = exp(-sq((p.x - 132.0) / 18.0)) * smoothstep(68.0, 86.0, p.y);
            floor_col += vec3(0.35, 0.38, 0.42) * max(refl_l, refl_r) * (0.28 + 0.15 * grain);

            // Blazing slanted sunlit patches on oak floorboards (~4.8 linear radiance!)
            float sp = max(sun_patch(10.0, p, aa), sun_patch(114.0, p, aa));
            vec3 sunlit_oak = oak * vec3(9.2, 8.0, 5.8) + vec3(1.1, 0.95, 0.70);
            floor_col = mix(floor_col, sunlit_oak, sp);

            // Soft grounded shadow beneath the gallery console table
            float tbl_sh = 1.0 - smoothstep(-2.0, 6.0, sd_round_box(p - vec2(80.0, 81.5), vec2(25.0, 6.5), 3.0));
            floor_col *= 1.0 - 0.50 * tbl_sh;

            col = mix(col, floor_col, floor_m);
        }

        // 3. Two Ornate Framed Landscape Artworks on the Plaster Wall
        for (int k = 0; k < 2; k++) {
            float x0 = k == 0 ? 55.5 : 88.5;
            vec2 fc = vec2(x0 + 8.0, 26.5);
            vec2 fh = vec2(8.0, 11.2);
            // Soft cast drop shadow on plaster wall
            float sh = 1.0 - smoothstep(-0.5, 2.2, sd_box(p - (fc + vec2(1.1, 1.4)), fh));
            col *= 1.0 - 0.30 * sh * smoothstep(-aa, aa, sd_box(p - fc, fh));

            float d_fr = sd_box(p - fc, fh);
            if (d_fr < aa + 0.5) {
                float fm = cov(d_fr, aa);
                // Carved walnut frame with gilded inner gold fillet
                vec3 wal = vec3(0.16, 0.10, 0.06) * (0.85 + 0.3 * sin((p.x + p.y) * 1.4));
                vec3 frame_col = wal * wall_light;
                float d_gold = sd_box(p - fc, fh - vec2(1.15));
                frame_col = mix(frame_col, vec3(0.68, 0.52, 0.22) * wall_light, cov(d_gold, aa));
                // Museum cream matting
                float d_mat = sd_box(p - fc, fh - vec2(1.55));
                frame_col = mix(frame_col, vec3(0.88, 0.85, 0.79) * wall_light, cov(d_mat, aa));
                // Painted landscape artwork inside matting
                float d_art = sd_box(p - fc, fh - vec2(2.75));
                if (d_art < aa) {
                    vec2 aq = clamp((p - (fc - (fh - vec2(2.75)))) / ((fh - vec2(2.75)) * 2.0), 0.0, 1.0);
                    float p_lit = 0.85 + 0.35 * lamp_glow;
                    frame_col = mix(frame_col, painting_canvas(aq, k, p_lit), cov(d_art, aa));
                }
                col = mix(col, frame_col, fm);
            }
        }

        // 4. Mid-Century Oak Gallery Console Table & Curated Still Life
        if (p.x > 50.0 && p.x < 110.0 && p.y > 36.0 && p.y < 90.0) {
            float t_lit = 0.72 + 0.55 * lamp_glow;
            vec3 wal_wood = vec3(0.34, 0.19, 0.10) * t_lit * (0.92 + 0.14 * noise(p * vec2(0.3, 2.2)));

            // Tapered wooden console legs with soft inner shadow
            float d_leg_l = sd_box(p - vec2(57.2, 74.0), vec2(1.4, 13.0));
            float d_leg_r = sd_box(p - vec2(102.8, 74.0), vec2(1.4, 13.0));
            float d_apron = sd_box(p - vec2(80.0, 62.6), vec2(22.5, 1.4));
            col = mix(col, wal_wood * 0.62, cov(min(min(d_leg_l, d_leg_r), d_apron), aa));

            // Beveled tabletop catching overhead lamp specular highlight
            float d_top = sd_round_box(p - vec2(80.0, 60.0), vec2(26.5, 1.8), 0.5);
            vec3 top_col = wal_wood * (1.15 + 0.35 * exp(-sq((p.x - 80.0) / 14.0)));
            top_col += vec3(0.22, 0.16, 0.10) * (1.0 - smoothstep(58.2, 59.3, p.y)) * lamp_glow;
            col = mix(col, top_col, cov(d_top, aa));

            // Sculpted Glazed Ceramic Vase (left of center, x=64) with realistic 3D cylindrical specular sheen
            vec2 vp = p - vec2(63.5, 52.8);
            float vase_w = 3.8 * (0.72 + 0.45 * exp(-sq((vp.y - 0.8) / 3.4)) - 0.28 * smoothstep(-5.5, -2.2, -vp.y));
            float d_vase = max(abs(vp.x) - vase_w, abs(vp.y) - 5.4);
            float d_neck = sd_round_box(p - vec2(63.5, 46.8), vec2(1.9, 1.2), 0.4);
            float d_v = min(d_vase, d_neck);
            if (d_v < aa) {
                float nx = clamp(vp.x / max(vase_w, 0.5), -1.0, 1.0);
                float nz = sqrt(max(1.0 - nx * nx, 0.01));
                float diff = max(dot(vec3(nx, -0.25, nz), normalize(vec3(-0.5, -0.5, 0.7))), 0.18);
                float spec = pow(max(dot(vec3(nx, -0.2, nz), normalize(vec3(-0.35, -0.4, 0.85))), 0.0001), 28.0);
                vec3 ceramic = vec3(0.66, 0.16, 0.13) * diff * t_lit + vec3(0.95, 0.85, 0.76) * spec * 0.9;
                col = mix(col, ceramic, cov(d_v, aa));
            }

            // Stacked Art Books (x=74)
            float d_bk1 = sd_round_box(p - vec2(74.5, 57.3), vec2(5.2, 0.9), 0.2);
            float d_bk2 = sd_round_box(p - vec2(74.8, 55.6), vec2(4.4, 0.8), 0.2);
            col = mix(col, vec3(0.11, 0.22, 0.42) * t_lit, cov(d_bk1, aa));
            col = mix(col, vec3(0.76, 0.68, 0.50) * t_lit, cov(d_bk2, aa));

            // Crisp White Gallery Porcelain Mug (x=85.5, reflectance ~ 0.92 just like the white wall!)
            float d_mug = sd_round_box(p - vec2(85.5, 55.4), vec2(2.6, 2.8), 0.45);
            if (d_mug < aa) {
                float mx = clamp((p.x - 85.5) / 2.6, -1.0, 1.0);
                float shade_m = 0.76 + 0.28 * sqrt(max(1.0 - mx * mx, 0.01));
                col = mix(col, vec3(0.94, 0.93, 0.90) * shade_m * t_lit, cov(d_mug, aa));
            }

            // Lush Potted Botanical Plant (right side of console, x=98)
            // Terracotta planter pot with 3D cylindrical rim
            float pot_w = mix(2.7, 3.8, clamp((58.2 - p.y) / 6.0, 0.0, 1.0));
            float d_pot = max(abs(p.x - 98.0) - pot_w, abs(p.y - 55.2) - 3.0);
            float d_rim = sd_round_box(p - vec2(98.0, 52.3), vec2(4.1, 0.75), 0.3);
            if (min(d_pot, d_rim) < aa) {
                float px_n = clamp((p.x - 98.0) / 4.0, -1.0, 1.0);
                float p_sh = 0.58 + 0.48 * sqrt(max(1.0 - px_n * px_n, 0.01)) - 0.14 * px_n;
                col = mix(col, vec3(0.58, 0.28, 0.16) * p_sh * t_lit, cov(min(d_pot, d_rim), aa));
            }
            // Layered sculpted fiddle-leaf foliage arches
            for (int lf = 0; lf < 7; lf++) {
                float a = -1.15 + float(lf) * 0.38;
                float reach = (lf % 2 == 0) ? 5.6 : 4.4;
                vec2 lc = vec2(98.0 + sin(a) * reach * 0.95, 51.0 - cos(a) * reach * 1.1);
                vec2 lp = p - lc;
                float cs = cos(-a * 0.65);
                float sn = sin(-a * 0.65);
                vec2 rl = vec2(lp.x * cs - lp.y * sn, lp.x * sn + lp.y * cs);
                float d_leaf = sd_ellipse(rl, vec2(1.85, 3.4));
                if (d_leaf < aa && p.y < 52.0) {
                    float vein = exp(-abs(rl.x) * 3.5);
                    vec3 lcol = mix(vec3(0.06, 0.22, 0.08), vec3(0.16, 0.44, 0.14), float(lf) / 6.0 * 0.65 + 0.35 * (1.0 - smoothstep(-3.0, 3.0, rl.y)));
                    lcol += vec3(0.12, 0.20, 0.06) * vein;
                    col = mix(col, lcol * t_lit, cov(d_leaf, aa));
                }
            }
        }

        // 5. Two Tall Sunlit Mullioned Gallery Windows (left & right so both LDR & HDR show identical architecture!)
        for (int k = 0; k < 2; k++) {
            float wx = k == 0 ? 10.0 : 114.0;
            vec2 wc = vec2(wx + 18.0, 34.0);
            vec2 wh = vec2(18.0, 26.0);
            float d_outer = sd_box(p - wc, wh + vec2(2.4, 2.6));
            if (d_outer < aa + 1.5) {
                // Soft interior wall shadow around window casing
                float casing_sh = 1.0 - smoothstep(0.0, 2.0, d_outer);
                col *= 1.0 - 0.18 * casing_sh * smoothstep(-aa, aa, d_outer);

                float d_glass = sd_box(p - wc, wh);
                vec3 frame_wood = vec3(0.14, 0.11, 0.09) * wall_light;
                // Sunlit beveled window sill along bottom catching blazing sky bounce light
                float sill_m = cov(sd_box(p - vec2(wc.x, 60.8), vec2(21.4, 1.35)), aa);
                vec3 sill_col = vec3(1.15, 1.08, 0.96);

                if (d_glass < aa) {
                    vec3 view = outside_view(wx, p, now, aa);
                    // Slim crisp espresso window mullions (2x3 classic gallery grid)
                    float mv = cov(abs(p.x - (wx + 18.0)) - 0.65, aa);
                    float mh1 = cov(abs(p.y - 25.3) - 0.60, aa);
                    float mh2 = cov(abs(p.y - 42.6) - 0.60, aa);
                    float mull = max(mv, max(mh1, mh2));
                    vec3 pane = mix(view, frame_wood * 0.75, mull);
                    col = mix(col, pane, cov(d_glass, aa));
                } else if (d_outer < aa) {
                    col = mix(col, frame_wood, cov(d_outer, aa));
                }
                col = mix(col, sill_col, sill_m);
            }
        }

        // 6. Warm Hanging Brass & Blown-Glass Pendant Lamp (centered at x=80)
        if (abs(p.x - 80.0) < 10.0 && p.y < 42.0) {
            // Braided black pendant cord
            float d_cord = max(abs(p.x - 80.0) - 0.35, p.y - 22.0);
            col = mix(col, vec3(0.04, 0.04, 0.05), cov(d_cord, aa));
            // Ceiling brass canopy
            float d_can = sd_round_box(p - vec2(80.0, 1.2), vec2(3.6, 1.2), 0.5);
            col = mix(col, vec3(0.58, 0.45, 0.22), cov(d_can, aa));
            // Brushed brass socket collar
            float d_sock = sd_round_box(p - vec2(80.0, 23.0), vec2(2.2, 1.6), 0.5);
            float sx_n = clamp((p.x - 80.0) / 2.2, -1.0, 1.0);
            vec3 brass = vec3(0.72, 0.56, 0.26) * (0.65 + 0.55 * sqrt(max(1.0 - sx_n * sx_n, 0.01)));
            col = mix(col, brass, cov(d_sock, aa));

            // Blown glass bell globe + blazing warm incandescent amber filament core (~14 linear radiance!)
            float d_globe = sd_ellipse(p - vec2(80.0, 31.2), vec2(5.6, 6.8));
            if (d_globe < aa) {
                float gr = length((p - vec2(80.0, 31.2)) / vec2(5.6, 6.8));
                float core = exp(-gr * gr * 3.4);
                float fil = exp(-length((p - vec2(80.0, 31.0)) * vec2(1.4, 0.85)) * 1.1);
                vec3 glass_col = mix(vec3(2.4, 1.35, 0.48), vec3(15.5, 10.2, 3.8), core) * flick;
                glass_col += vec3(24.0, 19.0, 9.5) * fil * flick;
                // Delicate dark glass edge contour
                float rim_g = smoothstep(0.84, 0.99, gr);
                glass_col = mix(glass_col, vec3(0.85, 0.52, 0.22), rim_g * 0.55);
                col = mix(col, glass_col, cov(d_globe, aa));
            }
        }

        return col;
    }

    // ACES Filmic Tone Mapping Curve
    vec3 aces_tone(vec3 x) {
        x = max(x, 0.0);
        return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
    }

    // Linear to sRGB display encoding
    vec3 encode_srgb(vec3 x) {
        vec3 v = clamp(x, 0.0, 1.0);
        return mix(12.92 * v, 1.055 * pow(max(v, vec3(0.00001)), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, v));
    }

    void main() {
        float now = u_look.x;
        float exposure = u_look.y;
        float threshold = u_look.z;
        float divider = u_look.w;

        vec2 p = uv * vec2(160.0, 100.0);
        float aa = u_pass.x > 0.5 ? 0.55 : max(fwidth(p.x), 0.16);
        vec3 rad = scene_radiance(p, now, aa);

        bool is_ldr = p.x < divider;

        // Pass 1: Extract bright-pass light above threshold for optical Gaussian bloom
        if (u_pass.x > 0.5) {
            // Smooth transition across the divider so bloom doesn't pop abruptly
            float left_w = 1.0 - smoothstep(divider - 2.0, divider + 2.0, p.x);
            vec3 ldr_stored = min(rad, vec3(1.0)) * exposure;
            vec3 hdr_stored = rad * exposure;
            vec3 ldr_bright = clamp(ldr_stored - min(threshold, 0.6), 0.0, 12.0);
            vec3 hdr_bright = clamp(hdr_stored - threshold, 0.0, 12.0);
            vec3 bright = mix(hdr_bright, ldr_bright, left_w);
            color = vec4(bright / 12.0, 1.0);
            return;
        }

        // Final Pass: Apply 8-bit LDR clamping on left, true float HDR on right
        vec3 stored = is_ldr ? (min(rad, vec3(1.0)) * exposure) : (rad * exposure);
        vec3 glow = texture(u_bloom, uv).rgb * 12.0;

        vec3 col = encode_srgb(aces_tone(stored + glow * 0.92));

        // Sleek architectural comparison divider line with subtle shadow & center grip diamond
        float dx = abs(p.x - divider);
        float line_sh = 1.0 - smoothstep(0.3, 1.5, dx);
        float line_w = 1.0 - smoothstep(0.18, 0.42, dx);
        col *= 1.0 - 0.35 * line_sh;
        col = mix(col, vec3(0.98, 0.98, 1.0), line_w);

        // Center divider handle ring
        float hd = length(p - vec2(divider, 50.0));
        col = mix(col, vec3(0.08, 0.09, 0.14), (1.0 - smoothstep(2.4, 2.8, hd)) * 0.85);
        col = mix(col, vec3(0.98, 0.98, 1.0), 1.0 - smoothstep(1.9, 2.2, hd) - (1.0 - smoothstep(1.1, 1.4, hd)));

        // Subtle photographic dithering
        col += (hash(gl_FragCoord.xy + 13.0) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

// Separable wide Gaussian blur for silky photographic HDR bloom halation
let BLUR_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_src;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_dir;   // step_x, step_y, 0, 0
    };

    const float weights[10] = float[10](0.1332, 0.1260, 0.1066, 0.0808, 0.0548,
                                        0.0332, 0.0180, 0.0088, 0.0038, 0.0015);

    void main() {
        vec3 sum = texture(u_src, uv).rgb * weights[0];
        for (int k = 1; k <= 9; k++) {
            vec2 off = u_dir.xy * float(k) * 2.1;
            sum += texture(u_src, clamp(uv + off, vec2(0.002), vec2(0.998))).rgb * weights[k];
            sum += texture(u_src, clamp(uv - off, vec2(0.002), vec2(0.998))).rgb * weights[k];
        }
        color = vec4(sum, 1.0);
    }
    """);

struct Numbers {
    u_look: float4,
    u_pass: float4,
}
struct BlurDir {
    u_dir: float4,
}

var effect = gfx::Pipeline { 0 };
var blur_pipe = gfx::Pipeline { 0 };
var bright_tex = gfx::Texture { 0 };
var blur_a = gfx::Texture { 0 };
var blur_b = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;
var manual = false;
var last_exposure = 1.0;
var last_threshold = 2.0;

fn small_target() -> gfx::Texture {
    gfx::texture2d(320, 200, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET)
}

fn run_pass<T>(target: gfx::Texture, pipe: gfx::Pipeline, nums: T, src: gfx::Texture) {
    gfx::begin_pass(target, gfx::Texture { 0 }, float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(pipe);
    gfx::uniforms(gfx::FRAGMENT, 0, nums);
    gfx::bind_texture(gfx::FRAGMENT, 0, src, linear);
    gfx::draw(3);
    gfx::end_pass();
}

export "hdr-rendering" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        bright_tex = small_target();
        blur_a = small_target();
        blur_b = small_target();
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        effect = screen_shader(GALLERY_FS);
        blur_pipe = screen_shader(BLUR_FS);
        built = true;
    }

    let slider = number_control("exposure", 1);
    let threshold = number_control("threshold", 2.0);
    // Exposure drifts up and down by itself until someone touches a slider.
    if (slider != last_exposure || threshold != last_threshold) && time > 0.2 { manual = true; }
    last_exposure = slider;
    last_threshold = threshold;
    let exposure = if manual { slider } else { 0.9 + 0.6 * sin(time * 0.6 + 0.5) };
    let split = if hover { clamp(px, 4.0, 156.0) } else { 80.0 + 26.0 * sin(time * 0.3 + 3.0) };

    let look = float4 { time as f32, exposure as f32, threshold as f32, split as f32 };
    let across = BlurDir { float4 { 1.0 / 320.0, 0.0, 0.0, 0.0 } };
    let down   = BlurDir { float4 { 0.0, 1.0 / 200.0, 0.0, 0.0 } };

    // 1. Bright-pass extraction + 2-iteration separable Gaussian bloom
    run_pass(bright_tex, effect, Numbers { look, float4 { 1.0, 0.0, 0.0, 0.0 } }, blur_b);
    run_pass(blur_a, blur_pipe, across, bright_tex);
    run_pass(blur_b, blur_pipe, down, blur_a);
    run_pass(blur_a, blur_pipe, across, blur_b);
    run_pass(blur_b, blur_pipe, down, blur_a);

    // 2. Full 960x600 gallery composite
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers { look, float4 { 0.0, 0.0, 0.0, 0.0 } });
    gfx::bind_texture(gfx::FRAGMENT, 0, blur_b, linear);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    // Sleek minimal comparison badges beside the divider
    if split > 28.0 {
        opacity(0.72);
        round_rect(3.0, 3.0, 26.0, 7.5, 2.0, "#0b0f1a");
        opacity(1.0);
        label("LDR 8-BIT", 16.0, 4.9, "#f8fafc", 3.4, 1.0);
    }
    if split < 130.0 {
        opacity(0.72);
        round_rect(129.0, 3.0, 28.0, 7.5, 2.0, "#0b0f1a");
        opacity(1.0);
        label("HDR FLOAT", 143.0, 4.9, "#fde68a", 3.4, 1.0);
    }
}
