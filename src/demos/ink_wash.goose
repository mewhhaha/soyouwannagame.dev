namespace ink_wash_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Okami-inspired sumi-e calligraphy painting shader rendered at 960 x 600 on the GPU.
// Flat regions are warped by a wandering brush hand, tinted with fading watercolour washes
// that bleed slightly across boundaries, outlined with pressure-sensitive dry-brush calligraphy
// strokes, and multiplied onto fibrous warm washi rice paper.

let SUMIE_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctrl;   // time, wobble, ink weight, colour bleed
        vec4 u_opts;   // paper on, brush on, hover on, 0
        vec4 u_ptr;    // px, py (in 160x100 stage units), 0, 0
    };

    const vec3 INK_COL = vec3(0.082, 0.082, 0.105);
    const vec3 PAPER_COL = vec3(0.958, 0.924, 0.842);

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float vnoise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
                   mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
    }

    float fbm(vec2 p) {
        float v = 0.0;
        float a = 0.55;
        mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);
        for (int i = 0; i < 4; i++) {
            v += a * vnoise(p);
            p = rot * p * 2.03 + vec2(11.3, 7.1);
            a *= 0.5;
        }
        return v;
    }

    float sd_capsule(vec2 p, vec2 a, vec2 b, float r0, float r1) {
        vec2 pa = p - a;
        vec2 ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
        return length(pa - ba * h) - mix(r0, r1, h);
    }

    float sq(float v) { return v * v; }

    // Expressive Japanese calligraphy mountain ridge silhouettes.
    float far_ridge(float x) {
        float peak1 = 15.0 * exp(-sq((x - 74.0) / 28.0));
        float peak2 = 12.5 * exp(-sq((x - 134.0) / 30.0));
        return 54.0 - peak1 - peak2 - 3.5 * sin(x * 0.055 + 1.1) - 1.8 * sin(x * 0.14 + 2.3) - 0.7 * sin(x * 0.31);
    }

    float near_ridge(float x) {
        float peak1 = 14.0 * exp(-sq((x - 46.0) / 24.0));
        float peak2 = 11.0 * exp(-sq((x - 102.0) / 25.0));
        float peak3 = 7.0 * exp(-sq((x - 150.0) / 22.0));
        return 68.0 - peak1 - peak2 - peak3 - 2.6 * sin(x * 0.048 + 4.1) - 1.4 * sin(x * 0.15 + 0.7);
    }

    // Sculpted scalloped bonsai pine needle fan.
    float pine_clump(vec2 p, vec2 c, vec2 rad, float seed) {
        vec2 q = (p - c) / rad;
        float ang = atan(q.y, q.x);
        float scallop = 1.0 + 0.14 * sin(ang * 5.0 + seed) + 0.08 * sin(ang * 9.0 - seed * 1.7);
        // Slightly flatter underside, billowy top like classic sumi-e pine canopies.
        if (q.y > 0.1) q.y *= 1.32;
        return length(q) - scallop;
    }

    // Regions:
    // 0 sky/paper, 1 vermilion sun, 2 far mountain, 3 near mountain, 4 misty river,
    // 5 craggy rock, 6 bonsai trunk/boughs, 7 bonsai needles, 8 sampan hull/oarsman, 9 sail, 10 cranes.
    int region_id(vec2 p, float t) {
        // Pine needle canopies (in front of trunk and sky).
        if (pine_clump(p, vec2(57.0, 49.5), vec2(12.5, 4.4), 1.0) < 0.0 && p.x > 41.0) return 7;
        if (pine_clump(p, vec2(46.0, 56.0), vec2(9.2, 3.6), 2.3) < 0.0) return 7;
        if (pine_clump(p, vec2(13.0, 39.0), vec2(11.5, 4.0), 3.7) < 0.0) return 7;
        if (pine_clump(p, vec2(23.5, 31.5), vec2(11.0, 4.0), 5.1) < 0.0) return 7;
        if (pine_clump(p, vec2(36.0, 25.0), vec2(10.0, 3.6), 6.4) < 0.0) return 7;
        if (pine_clump(p, vec2(28.0, 44.0), vec2(9.5, 3.4), 7.8) < 0.0) return 7;
        if (pine_clump(p, vec2(44.0, 38.0), vec2(9.0, 3.2), 9.2) < 0.0) return 7;

        // Gnarled calligraphic bonsai pine trunk and sweeping branches.
        float tr = sd_capsule(p, vec2(22.0, 96.0), vec2(27.0, 74.0), 3.2, 2.3);
        tr = min(tr, sd_capsule(p, vec2(27.0, 74.0), vec2(25.5, 55.0), 2.3, 1.8));
        tr = min(tr, sd_capsule(p, vec2(25.5, 55.0), vec2(33.5, 26.5), 1.8, 1.1));
        tr = min(tr, sd_capsule(p, vec2(26.5, 62.0), vec2(44.0, 55.5), 1.3, 0.8));
        tr = min(tr, sd_capsule(p, vec2(44.0, 55.5), vec2(57.5, 50.0), 0.85, 0.5));
        tr = min(tr, sd_capsule(p, vec2(26.0, 49.0), vec2(11.5, 40.0), 1.1, 0.55));
        tr = min(tr, sd_capsule(p, vec2(29.0, 41.0), vec2(43.5, 38.5), 0.9, 0.45));
        if (tr < 0.0) return 6;

        // Foreground craggy river rock promontory on the left.
        float rock_top = 87.5 + 3.0 * sin(p.x * 0.14 + 0.4) + 1.8 * sin(p.x * 0.36);
        vec2 r1 = vec2((p.x - 24.0) / 29.0, (p.y - 94.5) / 9.5);
        vec2 r2 = vec2((p.x - 56.0) / 14.5, (p.y - 97.5) / 5.2);
        if ((length(r1) < 1.0 && p.y > rock_top - 3.5) || length(r2) < 1.0) return 5;

        // Lone traditional sampan boat gliding smoothly on the misty silver river.
        float bx = 109.0 + 17.5 * sin(t * 0.28);
        float bob = 0.45 * sin(t * 1.4);
        float by = 85.8 + bob;
        // Curved sampan hull with upturned prow and stern.
        float hx = p.x - bx;
        float hy = p.y - by;
        float hull_top = -0.35 - 0.022 * hx * hx;
        float hull_bot = 1.95 - 0.016 * hx * hx;
        if (abs(hx) < 9.5 && hy > hull_top && hy < hull_bot) return 8;
        // Arched wooden boat canopy & lone rower silhouette.
        if (length(vec2((hx + 3.2) / 2.6, (hy + 1.5) / 2.0)) < 1.0 && hy < 0.2) return 8;
        if (sd_capsule(vec2(hx, hy), vec2(-6.5, -1.6), vec2(-9.8, 2.2), 0.28, 0.2) < 0.0) return 8;
        // Mast.
        if (abs(hx - 0.4) < 0.38 && hy > -15.5 && hy < 0.0) return 8;
        // Billowing calligraphic junk sail.
        float sy = hy + 14.2;
        if (sy > 0.0 && sy < 12.2) {
            float sail_left = 0.7 + 0.6 * sin(sy / 12.2 * 3.14159);
            float sail_right = 1.4 + 6.4 * smoothstep(0.0, 10.0, sy) - 0.14 * max(0.0, sy - 8.5) * max(0.0, sy - 8.5);
            if (hx > sail_left && hx < sail_right) return 9;
        }

        // Misty river water plane.
        if (p.y >= 78.5) return 4;
        // Near craggy mountains.
        if (p.y > near_ridge(p.x)) return 3;
        // Far misty mountains.
        if (p.y > far_ridge(p.x)) return 2;

        // Distant gliding cranes in the sky.
        for (int i = 0; i < 3; i++) {
            float fi = float(i);
            float cx = mod(168.0 - t * (3.2 + 0.4 * fi) + fi * 13.0, 180.0) - 10.0;
            float cy = 22.0 + fi * 5.2 + 1.4 * sin(t * 2.2 + fi * 1.9);
            vec2 dp = p - vec2(cx, cy);
            float wing = sin(t * 5.5 + fi * 2.1) * 0.7;
            if (abs(dp.x) < 2.6) {
                float wy = -abs(dp.x) * (0.38 + 0.18 * wing) + 0.12 * dp.x * dp.x;
                if (abs(dp.y - wy) < 0.34) return 10;
            }
        }

        // Vivid vermilion red sun disc.
        float sun_y = 27.0 + 1.2 * sin(t * 0.45);
        if (length(p - vec2(119.0, sun_y)) < 9.6) return 1;

        return 0;
    }

    // Brush stroke hold weight per region (darker/nearer silhouettes own the calligraphy edge).
    float region_hold(int id) {
        if (id == 2) return 0.38;
        if (id == 3) return 0.68;
        if (id == 5) return 0.88;
        if (id == 6) return 0.96;
        if (id == 7) return 0.92;
        if (id == 8) return 0.95;
        if (id == 9) return 0.42;
        if (id == 10) return 0.75;
        return 0.0;
    }

    // Plain flat-colour regions (shown when brush is off or inside pointer inspection lens).
    vec3 plain_col(int id) {
        if (id == 1) return vec3(0.84, 0.19, 0.16);
        if (id == 2) return vec3(0.58, 0.67, 0.78);
        if (id == 3) return vec3(0.32, 0.41, 0.56);
        if (id == 4) return vec3(0.45, 0.66, 0.81);
        if (id == 5) return vec3(0.42, 0.41, 0.44);
        if (id == 6) return vec3(0.38, 0.26, 0.18);
        if (id == 7) return vec3(0.18, 0.43, 0.27);
        if (id == 8) return vec3(0.24, 0.18, 0.15);
        if (id == 9) return vec3(0.98, 0.96, 0.90);
        if (id == 10) return vec3(0.16, 0.17, 0.22);
        return vec3(0.77, 0.88, 0.94);
    }

    // Sumi-e watercolour wash transmittance (1.0 = bare paper; pigment darkest at top/crest edges).
    vec3 wash_col(int id, vec2 p, float t) {
        float mottle = 0.92 + 0.16 * fbm(p * 0.16);
        if (id == 0) {
            // Soft drifting mountain sky haze.
            float mist = 0.18 * smoothstep(22.0, 56.0, p.y) * (0.65 + 0.7 * fbm(vec2(p.x * 0.032 + t * 0.03, p.y * 0.12)));
            // Subtle warm vermilion sun halo bleeding gently into the paper.
            float sun_d = length(p - vec2(119.0, 27.0 + 1.2 * sin(t * 0.45)));
            float halo = 0.08 * exp(-max(0.0, sun_d - 9.2) * 0.22);
            vec3 sky = vec3(1.0 - 0.42 * mist, 1.0 - 0.34 * mist, 1.0 - 0.26 * mist);
            return sky * vec3(1.0, 1.0 - halo * 0.75, 1.0 - halo * 0.85);
        }
        if (id == 1) {
            // Vivid vermilion red sun with stamped hanko-seal mottling & crisp edge pigment pooling.
            float sun_d = length(p - vec2(119.0, 27.0 + 1.2 * sin(t * 0.45)));
            float stamp = 0.88 + 0.24 * fbm(p * 0.55 + 4.0);
            float rim_pool = 1.0 - 0.14 * smoothstep(6.5, 9.5, sun_d);
            return clamp(vec3(0.90, 0.19, 0.14) * stamp * rim_pool, 0.0, 1.0);
        }
        if (id == 2) {
            // Far misty calligraphy mountains: darkest along the crest, dissolving into valley fog.
            float dy = max(0.0, p.y - far_ridge(p.x));
            float k = 1.0 - smoothstep(0.0, 24.0, dy);
            float dry = 0.75 + 0.25 * smoothstep(0.25, 0.72, fbm(vec2(p.x * 0.12, p.y * 0.42)));
            float d = (0.08 + 0.36 * k * k) * dry;
            return vec3(1.0 - d * 0.92, 1.0 - d * 0.80, 1.0 - d * 0.66) * mottle;
        }
        if (id == 3) {
            // Near bold sumi-e ridge with dry-brush slope streaks fading into river mist.
            float dy = max(0.0, p.y - near_ridge(p.x));
            float k = 1.0 - smoothstep(0.0, 18.0, dy);
            float slope_stroke = smoothstep(0.22, 0.68, fbm(vec2(p.x * 0.16 + dy * 0.18, p.y * 0.52)));
            float d = (0.14 + 0.58 * pow(max(k, 0.0), 1.35)) * (0.72 + 0.38 * slope_stroke);
            return vec3(1.0 - d * 0.96, 1.0 - d * 0.91, 1.0 - d * 0.82) * mottle;
        }
        if (id == 4) {
            // Misty silver river with horizontal dry-brush water streaks & shimmering reflections.
            float streak = smoothstep(0.34, 0.62, fbm(vec2(p.x * 0.055 - t * 0.32, p.y * 0.95)));
            float bank = 1.0 - 0.52 * smoothstep(78.5, 99.0, p.y);
            float d = 0.22 * streak * bank;
            vec3 water = vec3(1.0 - d * 0.95, 1.0 - d * 0.66, 1.0 - d * 0.52) * mottle;
            // Subtle vermilion sun reflection ripples across the silver water.
            float sun_ref = exp(-sq((p.x - 119.0) / 10.0)) * smoothstep(79.0, 84.0, p.y) * (1.0 - smoothstep(88.0, 99.0, p.y));
            float ripple = smoothstep(0.45, 0.72, vnoise(vec2(p.x * 0.15 + t * 0.6, p.y * 2.2)));
            water = mix(water, vec3(0.92, 0.36, 0.28), sun_ref * ripple * 0.42);
            // Soft dark ink reflection beneath the drifting sampan boat.
            float bx = 109.0 + 17.5 * sin(t * 0.28);
            float boat_ref = exp(-sq((p.x - bx) / 8.0)) * smoothstep(86.5, 88.5, p.y) * (1.0 - smoothstep(89.5, 96.5, p.y));
            water *= 1.0 - 0.35 * boat_ref * (0.5 + 0.5 * sin(p.y * 3.8 + t * 2.5));
            return water;
        }
        // Craggy rock, bonsai pine and sampan: dark calligraphic ink with dry-brush bristle grain.
        float dry_rock = smoothstep(0.14, 0.52, fbm(vec2(p.x * 0.45, p.y * 1.15 + 3.0)));
        if (id == 5) {
            float d = (0.56 + 0.26 * smoothstep(85.0, 99.0, p.y)) * (0.45 + 0.62 * dry_rock);
            return clamp(vec3(1.0 - d, 1.0 - d * 0.98, 1.0 - d * 0.93), 0.08, 1.0);
        }
        if (id == 6) {
            float bark = smoothstep(0.15, 0.55, vnoise(vec2(p.x * 0.95, p.y * 0.35 + 2.0)));
            float d = 0.84 * (0.68 + 0.36 * bark);
            return clamp(vec3(1.0 - d * 0.95, 1.0 - d, 1.0 - d * 0.98), 0.07, 1.0);
        }
        if (id == 7) {
            float needle = smoothstep(0.18, 0.62, fbm(vec2(p.x * 0.95, p.y * 0.65 + 9.0)));
            float d = 0.91 * (0.58 + 0.46 * needle);
            return clamp(vec3(1.0 - d, 1.0 - d * 0.95, 1.0 - d * 0.94), 0.07, 1.0);
        }
        if (id == 8) return vec3(0.13, 0.13, 0.16);
        if (id == 10) return vec3(0.14, 0.14, 0.18);
        // Sampan sail: warm parchment wash with faint bamboo batten ribs.
        float rib = 1.0 - 0.12 * smoothstep(0.86, 0.98, sin(p.y * 2.2));
        return vec3(0.97, 0.95, 0.91) * rib;
    }

    // Warm fibrous washi rice paper texture.
    vec3 washi_paper(vec2 p) {
        // Long horizontal/wavy mulberry fibers + fine laid paper tooth.
        float f_long = vnoise(vec2(p.x * 0.28 + 1.2 * vnoise(p * 0.18), p.y * 2.4));
        float f_cross = vnoise(vec2(p.x * 1.9, p.y * 0.42 + 1.1 * vnoise(p * 0.22 + 5.0)));
        float tooth = fbm(p * 1.35 + 13.0);
        float fleck = step(0.945, hash12(floor(p * 2.8)));
        float grain = 0.88 + 0.08 * f_long + 0.05 * f_cross + 0.07 * tooth - 0.055 * fleck;
        // Gentle warm aged parchment vignette around the scroll edges.
        vec2 edge = (p / vec2(160.0, 100.0) - 0.5) * 2.0;
        float warm_edge = 1.0 - 0.065 * dot(edge, edge);
        return PAPER_COL * grain * vec3(1.0, 0.992, 0.975 * warm_edge);
    }

    void main() {
        float t = u_ctrl.x;
        float wobble = u_ctrl.y;
        float weight = u_ctrl.z;
        float bleed = u_ctrl.w;
        bool paper_on = u_opts.x > 0.5;
        bool brush_on = u_opts.y > 0.5;
        bool hover_on = u_opts.z > 0.5;

        vec2 p = uv * vec2(160.0, 100.0);
        float ptr_d = length(p - u_ptr.xy);
        bool in_lens = hover_on && ptr_d < 20.0;

        if (!brush_on || in_lens) {
            // Crisp 2x2 sub-pixel anti-aliased plain regions.
            vec3 flat_c = vec3(0.0);
            vec2 step_p = vec2(160.0 / 960.0, 100.0 / 600.0) * 0.5;
            flat_c += plain_col(region_id(p + vec2(-step_p.x, -step_p.y), t));
            flat_c += plain_col(region_id(p + vec2(step_p.x, -step_p.y), t));
            flat_c += plain_col(region_id(p + vec2(-step_p.x, step_p.y), t));
            flat_c += plain_col(region_id(p + vec2(step_p.x, step_p.y), t));
            flat_c *= 0.25;

            if (brush_on && in_lens) {
                float ring_w = 0.65 + 0.35 * vnoise(p * 0.6);
                float ring = 1.0 - smoothstep(0.0, ring_w, abs(ptr_d - 19.3));
                flat_c = mix(flat_c, INK_COL, ring * 0.95);
            }
            color = vec4(flat_c, 1.0);
            return;
        }

        // 1. Wandering hand warp: shifts where this pixel looks into the scene.
        vec2 hand = vec2(
            fbm(p / 14.0) - 0.5,
            fbm(p / 14.0 + vec2(41.3, 17.7)) - 0.5
        ) * 5.0 * wobble;
        vec2 wp = p + hand;

        // 2. Watercolour wash with pigment slip and bleed past the brush stroke.
        float rad = bleed * (0.45 + 0.95 * vnoise(p / 4.2));
        vec2 slip = vec2(-0.75 * bleed, 0.55 * bleed);
        vec3 col = vec3(0.0);
        for (int k = 0; k < 9; k++) {
            vec2 off = vec2(0.0);
            if (k > 0) {
                float ang = float(k - 1) * 0.78539816;
                off = vec2(cos(ang), sin(ang)) * rad;
            }
            vec2 qp = wp + off + slip;
            col += wash_col(region_id(qp, t), qp, t);
        }
        col /= 9.0;

        // 3. Expressive calligraphy ink strokes with variable pressure & dry-brush bristles.
        int here = region_id(wp, t);
        float hold_here = region_hold(here);
        float press = fbm(wp / 12.5 + vec2(3.1, 31.7));
        float stroke_r = weight * (0.45 + 1.55 * press);
        float stroke = 0.0;

        if (weight > 0.01) {
            for (int k = 0; k < 8; k++) {
                float ang = float(k) * 0.78539816;
                vec2 off = vec2(cos(ang), sin(ang)) * stroke_r;
                int there = region_id(wp + off, t);
                bool shore = (here == 4 && there == 3) || (here == 3 && there == 4);
                if (there != here && !shore && hold_here >= region_hold(there)) {
                    stroke = max(stroke, hold_here);
                }
            }
            // Extra calligraphic crest accents sweeping smoothly along the mountain ridges.
            if (here == 3) {
                float dy = wp.y - near_ridge(wp.x);
                float crest = (1.0 - smoothstep(0.0, 1.8 * weight * (0.6 + press), dy)) * smoothstep(0.28, 0.65, press);
                stroke = max(stroke, crest * 0.85);
            }
            // Organic dry-brush bristle split when pressure is light.
            float ink_a = stroke * smoothstep(0.10, 0.34, press);
            float bristle = vnoise(vec2(p.x * 0.85, p.y * 1.45 + 12.0));
            float dry_cut = smoothstep(0.18, 0.56 - 0.38 * press, bristle);
            ink_a *= mix(0.28, 1.0, dry_cut);
            col = mix(col, INK_COL, clamp(ink_a, 0.0, 0.96));
        }

        // 4. Multiply ink wash onto warm fibrous washi rice paper.
        if (paper_on) {
            col *= washi_paper(p);
        }

        // Clean crisp dark brush ring on outside border of hover lens too.
        if (hover_on) {
            float ring_w = 0.65 + 0.35 * vnoise(p * 0.6);
            float ring = 1.0 - smoothstep(0.0, ring_w, abs(ptr_d - 20.0));
            col = mix(col, INK_COL, ring * 0.95);
        }

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_ctrl: float4,
    u_opts: float4,
    u_ptr: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

fn flag(name: const u8[:]) -> f32 {
    return if toggle(name) { 1.0 } else { 0.0 };
}

export "ink-wash" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(SUMIE_FS);
        built = true;
    }

    let wobble = number_control("wobble", 1.0);
    let weight = number_control("ink", 1.0);
    let bleed = number_control("bleed", 1.5);
    let paper = flag("paper");
    let brush = flag("brush");

    let pack = Numbers {
        float4 { time as f32, wobble as f32, weight as f32, bleed as f32 },
        float4 { paper, brush, if hover { 1.0 } else { 0.0 }, 0.0 },
        float4 { px as f32, py as f32, 0.0, 0.0 },
    };

    fill_screen(effect, pack);
}
