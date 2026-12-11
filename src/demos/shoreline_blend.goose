namespace shoreline_blend_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Tropical coastline rendered at 960x600 on the GPU.
// Detailed warm golden sand with wet-sand darkening, smooth 3D-shaded coastal boulders
// (plus an interactive pointer-dropped rock), depth-absorbed turquoise-to-deep-teal sea,
// dancing seabed caustics, rolling swash waves, and frothy lacy shoreline foam.

let SHORE_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;   // time, swash, rising, width
        vec4 u_ctl;    // soft, foamy, waves, hover
        vec4 u_ptr;    // px, py, 0, 0
    };

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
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
            p = m * p * 2.03 + vec2(13.7, 5.9);
            a *= 0.5;
        }
        return v;
    }

    // Curving bay waterline in stage coordinates.
    float shore_y(float x) {
        return 46.0 + 11.0 * sin(x * 0.04 + 0.5) + 4.0 * sin(x * 0.115 + 1.0);
    }

    // Height of coastal boulders (4 permanent rocks + interactive pointer rock).
    // Returns vec2(rock_height, rock_id).
    vec2 boulders_h(vec2 p, bool has_ptr, vec2 ptr) {
        const float RX[4] = float[4](36.0, 92.0, 132.0, 58.0);
        const float RO[4] = float[4](11.0, 9.0, 13.0, -9.0);
        const float RR[4] = float[4](11.5, 12.5, 9.5, 7.2);

        float best = 0.0;
        float bid = -1.0;
        for (int i = 0; i < 4; i++) {
            float fi = float(i);
            vec2 c = vec2(RX[i], shore_y(RX[i]) + RO[i]);
            vec2 d = p - c;
            float ang = atan(d.y, d.x);
            float wobble = 1.0 + 0.16 * sin(ang * 3.0 + fi * 2.4) + 0.09 * cos(ang * 5.0 - fi * 1.7)
                         + 0.08 * (vnoise(d * 0.16 + fi * 7.0) - 0.5);
            float r = length(d) / (RR[i] * wobble);
            if (r < 1.0) {
                // Smooth domed coastal boulder profile with terraced ridges.
                float dome = sqrt(max(1.0 - r * r, 0.0));
                float facet = 0.06 * fbm(p * 0.25 + fi * 11.0);
                float h = 0.85 * pow(max(dome, 0.0), 0.78) + facet * dome;
                if (h > best) { best = h; bid = fi; }
            }
        }
        if (has_ptr) {
            vec2 d = p - ptr;
            float ang = atan(d.y, d.x);
            float wobble = 1.0 + 0.13 * sin(ang * 3.0 + 1.1) + 0.07 * cos(ang * 4.0 - 0.8);
            float r = length(d) / (8.5 * wobble);
            if (r < 1.0) {
                float dome = sqrt(max(1.0 - r * r, 0.0));
                float h = 0.72 * pow(max(dome, 0.0), 0.82) + 0.05 * fbm(p * 0.28 + 31.0) * dome;
                if (h > best) { best = h; bid = 4.0; }
            }
        }
        return vec2(best, bid);
    }

    // Continuous beach & seabed elevation (0 is calm sea level; negative is underwater).
    float terrain_z(vec2 p, bool has_ptr, vec2 ptr) {
        float dy = p.y - shore_y(p.x);
        float z = (dy > 0.0) ? -(0.014 * dy + 0.00045 * dy * dy) : (-0.02 * dy);
        // Subtle sand bars & seabed ripples.
        z += 0.011 * sin(p.x * 0.34 + p.y * 0.13 + 1.4 * vnoise(p * 0.06))
           + 0.009 * (vnoise(p * 0.12) - 0.5);
        return z + boulders_h(p, has_ptr, ptr).x;
    }

    // Animated shallow-water Voronoi/interference caustics.
    float caustics_val(vec2 p, float t) {
        vec2 q1 = p * 0.28 + vec2(t * 0.32, -t * 0.24);
        vec2 q2 = p * 0.36 + vec2(-t * 0.26, t * 0.30);
        float w1 = sin(q1.x * 2.1 + 1.6 * sin(q1.y * 1.9 + t * 0.7));
        float w2 = sin(q2.y * 2.3 + 1.5 * sin(q2.x * 2.0 - t * 0.6));
        float net = 1.0 - abs(w1 * 0.5 + w2 * 0.5);
        return pow(max(net, 0.0), 4.2);
    }

    void main() {
        float t = u_time.x;
        float swash = u_time.y;
        float rising = u_time.z;
        float width = u_time.w;

        bool soft = u_ctl.x > 0.5;
        bool foamy = u_ctl.y > 0.5;
        bool waves = u_ctl.z > 0.5;
        bool has_ptr = u_ctl.w > 0.5;
        vec2 ptr = u_ptr.xy;

        vec2 p = uv * vec2(160.0, 100.0);

        // Evaluate terrain height and rock presence.
        vec2 rock_info = boulders_h(p, has_ptr, ptr);
        float rock_h = rock_info.x;
        float dy = p.y - shore_y(p.x);
        float base_z = (dy > 0.0) ? -(0.014 * dy + 0.00045 * dy * dy) : (-0.02 * dy);
        base_z += 0.011 * sin(p.x * 0.34 + p.y * 0.13 + 1.4 * vnoise(p * 0.06))
                + 0.009 * (vnoise(p * 0.12) - 0.5);
        float z = base_z + rock_h;

        // Water surface elevation & depth at this pixel (depth > 0 means submerged).
        float surf_wave = waves ? (0.014 * sin(t * 1.35 + p.x * 0.075) + 0.005 * sin(t * 2.4 - p.x * 0.16)) : 0.0;
        float level = swash + surf_wave;
        float depth = level - z;

        // Wetness band on sand & rock collars just above the receding swash.
        float wet = 0.0;
        if (waves) {
            float band = 0.09 + 0.20 * clamp(-rising * 4.2, 0.0, 1.0);
            wet = clamp(1.0 - (z - level) / band, 0.0, 1.0);
            wet = wet * wet * (3.0 - 2.0 * wet);
        }
        float wet_surf = (depth > 0.0) ? 1.0 : wet;

        // 1. Detailed warm golden sand with ripples, footprints, shells, pebbles & boulder shadows.
        float grain_fine = hash12(floor(gl_FragCoord.xy * 0.5)) * 0.5 + 0.5 * vnoise(p * 2.8);
        float sand_rip = 0.5 + 0.5 * sin(p.y * 0.92 + 2.4 * vnoise(p * 0.085));
        float sand_macro = fbm(p * 0.06);
        vec3 col = vec3(0.92, 0.81, 0.60) * (0.90 + 0.08 * grain_fine + 0.045 * sand_rip + 0.04 * (sand_macro - 0.5));

        // Footprints walking along the dry curving beach.
        if (rock_h < 0.02 && dy < -3.0 && dy > -26.0) {
            float k_idx = clamp(floor((p.x - 4.0) / 11.0), 0.0, 14.0);
            float fx = 10.0 + k_idx * 11.0 + 2.0 * sin(k_idx * 2.0);
            float fy = shore_y(fx) - 14.5 - 4.0 * sin(k_idx * 0.7);
            float side = (mod(k_idx, 2.0) < 0.5) ? -1.4 : 1.4;
            vec2 fp = (p - vec2(fx + side, fy)) / vec2(0.85, 1.55);
            float f_d = length(fp);
            float fp_dent = smoothstep(1.15, 0.45, f_d);
            // Shaded foot impression (dark bottom-right edge, subtle warm sunlit upper-left rim).
            float fp_rim = smoothstep(1.3, 0.85, f_d) * smoothstep(0.4, 0.9, f_d) * clamp(-(fp.x + fp.y) * 0.5, 0.0, 1.0);
            col *= (1.0 - 0.28 * fp_dent);
            col += vec3(0.10, 0.08, 0.04) * fp_rim;
        }

        // Tiny scattered shells & smooth pebbles on the dry beach.
        if (rock_h < 0.02 && dy < -2.0) {
            vec2 pcell = floor(p / 13.0);
            vec2 ploc = fract(p / 13.0) * 13.0;
            float ph = hash12(pcell + 19.3);
            if (ph > 0.55) {
                vec2 pc = vec2(hash12(pcell + 3.1), hash12(pcell + 7.7)) * 9.0 + 2.0;
                float pr = 0.45 + 0.45 * hash12(pcell + 11.5);
                float pd = length(ploc - pc);
                float p_cov = smoothstep(pr + 0.2, pr - 0.15, pd);
                vec3 p_col = (ph > 0.76) ? vec3(0.98, 0.90, 0.84) : vec3(0.56, 0.52, 0.48);
                float p_sh = 0.72 + 0.35 * clamp(-((ploc.x - pc.x) + (ploc.y - pc.y)) / max(pr, 0.1), -0.5, 1.0);
                col = mix(col, p_col * p_sh, p_cov);
            }
        }

        // Soft cast shadows from coastal boulders onto sand & shallow seabed.
        float sh_h = boulders_h(p - vec2(3.4, 3.8), has_ptr, ptr).x;
        float cast_sh = smoothstep(0.05, 0.32, sh_h) * (1.0 - smoothstep(0.01, 0.05, rock_h));
        col *= mix(vec3(1.0), vec3(0.68, 0.71, 0.78), cast_sh * 0.75);

        // Wet-sand darkening, increased warmth/saturation, and subtle glossy sky sheen!
        float dark_w = 1.0 - 0.40 * wet_surf;
        col = vec3(col.r * dark_w, col.g * dark_w * (1.0 - 0.05 * wet_surf), col.b * dark_w * (1.0 - 0.08 * wet_surf));
        if (depth <= 0.0 && wet > 0.02) {
            // Wet sand reflects a soft bright tropical sky sheen before drying.
            col += vec3(0.11, 0.15, 0.17) * wet * wet * (0.65 + 0.35 * sand_rip);
        }

        // 2. Smooth 3D-shaded coastal boulders (analytic finite-difference normals).
        if (rock_h > 0.015) {
            float eps = 0.35;
            float hx1 = boulders_h(p + vec2(eps, 0.0), has_ptr, ptr).x;
            float hx0 = boulders_h(p - vec2(eps, 0.0), has_ptr, ptr).x;
            float hy1 = boulders_h(p + vec2(0.0, eps), has_ptr, ptr).x;
            float hy0 = boulders_h(p - vec2(0.0, eps), has_ptr, ptr).x;
            vec3 rn = normalize(vec3(-(hx1 - hx0) * 6.5, -(hy1 - hy0) * 6.5, 1.0));

            vec3 sun_d = normalize(vec3(-0.62, -0.56, 0.55));
            float ndl = max(dot(rn, sun_d), 0.0);
            vec3 hvec = normalize(sun_d + vec3(0.0, 0.0, 1.0));
            float rspec = pow(max(dot(rn, hvec), 0.0), 22.0) * (0.08 + 0.28 * wet_surf);

            float rtex = fbm(p * 0.38 + rock_info.y * 5.0);
            float strata = 0.90 + 0.14 * sin(rock_h * 22.0 + rtex * 6.0);
            vec3 r_albedo = mix(vec3(0.42, 0.40, 0.37), vec3(0.62, 0.58, 0.53), rtex) * strata;
            // Subtle mossy/wet patina near base of boulders.
            r_albedo = mix(r_albedo, vec3(0.24, 0.30, 0.25), smoothstep(0.32, 0.04, rock_h) * 0.45);
            vec3 r_col = r_albedo * (vec3(0.30, 0.36, 0.42) + vec3(0.95, 0.88, 0.76) * ndl * 0.95);
            r_col += vec3(0.85, 0.92, 0.96) * rspec;
            // Darken wet rock collar.
            r_col *= (1.0 - 0.32 * wet_surf);

            float r_cov = smoothstep(0.015, 0.055, rock_h);
            col = mix(col, r_col, r_cov);
        }

        // 3. Depth-absorbed tropical sea + seabed caustics + surface specular ripples.
        if (depth > 0.0) {
            if (!soft) {
                // Hard naive flat water sheet cutting abruptly through the sand & rocks.
                vec3 hard_water = vec3(0.13, 0.38, 0.66);
                col = mix(col, hard_water, 0.90);
            } else {
                // Animated seabed caustics refracted onto shallow sand and rock bases.
                float caus = caustics_val(p + vec2(depth * 2.5, -depth * 2.0), t);
                float caus_fade = smoothstep(0.01, 0.14, depth) * exp(-depth * 1.45);
                col += vec3(0.38, 0.52, 0.46) * caus * caus_fade * 0.65;

                // Beer-Lambert color absorption: crystal turquoise shallows -> deep ocean teal.
                float dt_k = smoothstep(0.0, 1.35, depth);
                vec3 shallow_c = vec3(0.26, 0.84, 0.78);
                vec3 mid_c = vec3(0.08, 0.56, 0.66);
                vec3 deep_c = vec3(0.04, 0.26, 0.48);
                vec3 w_col = mix(shallow_c, mid_c, smoothstep(0.0, 0.55, dt_k));
                w_col = mix(w_col, deep_c, smoothstep(0.45, 1.0, dt_k));

                // Smooth depth opacity fade: dissolves completely to 0 right at the waterline!
                float s_op = clamp(depth / 0.32, 0.0, 1.0);
                float alpha = 0.94 * (1.0 - pow(1.0 - s_op, 3.0));
                col = mix(col, w_col, alpha);

                // Subtle animated surface wavelets & tropical sun glints.
                float w_rip = sin(p.x * 0.24 + p.y * 0.42 - t * 2.1 + 1.5 * vnoise(p * 0.15 + t * 0.2));
                float w_rip2 = sin(p.x * 0.48 - p.y * 0.30 + t * 1.6);
                float glint = pow(max(w_rip * 0.55 + w_rip2 * 0.45, 0.0), 10.0) * smoothstep(0.05, 0.35, depth);
                col += vec3(0.70, 0.94, 0.98) * glint * 0.24;
            }
        }

        // 4. Frothy lacy shoreline foam (naturally rings both beach AND every rock!).
        if (foamy) {
            float d_foam = depth + 0.014;
            float foam = 0.0;
            // Multi-octave organic lacy seafoam texture.
            float f1 = fbm(vec2(p.x * 0.22 + t * 0.22, p.y * 0.22 - t * 0.18));
            float f2 = vnoise(vec2(p.x * 0.68 - t * 0.28, p.y * 0.68 + t * 0.16));
            float f3 = vnoise(vec2(p.x * 1.65 + t * 0.15, p.y * 1.65 - t * 0.22));
            float lace = 0.52 * f1 + 0.32 * f2 + 0.16 * f3;

            if (d_foam > 0.0 && d_foam < width) {
                float k = 1.0 - d_foam / max(width, 0.001);
                // Crisp outer leading foam edge + delicate lacy trailing foam web.
                float edge_lip = smoothstep(0.0, 0.16, k) * (1.0 - smoothstep(0.18, 0.35, k)) * 0.25;
                foam = clamp(((k * 1.68 + edge_lip) - lace * 0.84) * 3.4, 0.0, 1.0);
                foam *= smoothstep(0.0, 0.012, d_foam);
            }
            if (waves && d_foam > 0.0) {
                // Rolling whitecap foam bands riding inward toward the shore.
                float ph = fract(d_foam * 6.4 + t * 0.40);
                float band = smoothstep(0.56, 0.84, ph) * smoothstep(1.0, 0.88, ph);
                float near_k = smoothstep(0.46, 0.04, d_foam);
                float wave_f = clamp((band * near_k * 1.72 - lace * 0.72) * 3.2, 0.0, 0.88);
                foam = max(foam, wave_f);
            }
            // Subtle shadow rim beneath the foam + bright sunlit ivory-white seafoam.
            float foam_sh = smoothstep(0.08, 0.45, foam) * (1.0 - smoothstep(0.45, 0.85, foam));
            col *= (1.0 - 0.14 * foam_sh);
            vec3 foam_col = mix(vec3(0.84, 0.95, 0.96), vec3(0.98, 0.99, 0.99), smoothstep(0.25, 0.8, foam));
            col = mix(col, foam_col, foam * 0.94);
        }

        // Anti-banding dither.
        col += (hash12(gl_FragCoord.xy + 7.3) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_time: float4,
    u_ctl: float4,
    u_ptr: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

export "shoreline-blend" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(SHORE_FS);
        built = true;
    }

    let soft = toggle("soft");
    let foamy = toggle("foam");
    let waves = toggle("waves");
    let width = number_control("width", 0.14);

    let swash = if waves { 0.14 * sin(time * 0.9) + 0.03 * sin(time * 2.3 + 1.0) } else { 0.0 };
    let rising = if waves { 0.14 * 0.9 * cos(time * 0.9) + 0.03 * 2.3 * cos(time * 2.3 + 1.0) } else { 0.0 };

    fill_screen(effect, Numbers {
        float4 { time as f32, swash as f32, rising as f32, width as f32 },
        float4 {
            if soft { 1.0 } else { 0.0 },
            if foamy { 1.0 } else { 0.0 },
            if waves { 1.0 } else { 0.0 },
            if hover { 1.0 } else { 0.0 },
        },
        float4 { px as f32, py as f32, 0.0, 0.0 },
    });
}
