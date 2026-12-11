namespace biomes_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// High-resolution 960x600 procedural biome world map:
// Smooth relief-shaded continents driven by temperature, moisture & elevation FBM noise,
// crisp coastline & elevation contours, animated climate crosshair, and a live Whittaker diagram inset.

let BIOMES_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_world;   // scroll_x, scroll_y, size, seed
        vec4 u_flags;   // blend, use_height, show_temp, show_moist
        vec4 u_query;   // query_x (0..160), query_y (0..100), time, 0
    };

    float sq(float x) { return x * x; }

    // High-quality 2D hash & smooth value noise seeded per channel & world seed
    float hash2(vec2 p, float ch) {
        vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973) + vec3(ch * 17.13 + u_world.w * 3.71));
        q += dot(q, q.yzx + 33.33);
        return fract((q.x + q.y) * q.z);
    }

    float vnoise(vec2 p, float ch) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
        float a = hash2(i, ch);
        float b = hash2(i + vec2(1.0, 0.0), ch);
        float c = hash2(i + vec2(0.0, 1.0), ch);
        float d = hash2(i + vec2(1.0, 1.0), ch);
        return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
    }

    float fbm_val(vec2 p, float ch, int octaves, float gain) {
        float sum = 0.0;
        float amp = 0.5;
        float tot = 0.0;
        mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);
        for (int i = 0; i < 5; i++) {
            if (i >= octaves) break;
            sum += amp * vnoise(p, ch);
            tot += amp;
            p = rot * p * 2.04 + vec2(11.3, 5.7);
            amp *= 0.5;
        }
        return clamp((sum / tot - 0.5) * gain + 0.5, 0.0, 1.0);
    }

    // Continental height map with fine alpine ridge character
    float height_at(vec2 w) {
        float sz = u_world.z;
        float base_h = fbm_val(w / (38.0 * sz), 2.0, 5, 1.75);
        float ridge = 1.0 - abs(vnoise(w / (24.0 * sz) + vec2(19.0, 7.0), 4.0) * 2.0 - 1.0);
        return clamp(base_h + smoothstep(0.62, 0.92, base_h) * ridge * 0.14, 0.0, 1.0);
    }

    float temp_at(vec2 w, float h) {
        float sz = u_world.z;
        float t = fbm_val(w / (115.0 * sz), 0.0, 3, 2.35);
        if (u_flags.y > 0.5) {
            t -= max(0.0, h - 0.60) * 0.95;
        }
        return clamp(t, 0.0, 1.0);
    }

    float moist_at(vec2 w) {
        float sz = u_world.z;
        return fbm_val(w / (90.0 * sz) + vec2(40.0, 40.0), 1.0, 3, 2.35);
    }

    // 10 crisp Minecraft-inspired cartographic biome colours
    vec3 biome_color(int id) {
        if (id == 0) return vec3(0.92, 0.95, 0.99); // Snowy Plains
        if (id == 1) return vec3(0.56, 0.63, 0.56); // Cold Tundra
        if (id == 2) return vec3(0.66, 0.83, 0.84); // Snowy Taiga
        if (id == 3) return vec3(0.14, 0.37, 0.26); // Dark Taiga
        if (id == 4) return vec3(0.47, 0.74, 0.28); // Emerald Plains
        if (id == 5) return vec3(0.19, 0.55, 0.23); // Temperate Forest
        if (id == 6) return vec3(0.77, 0.69, 0.31); // Savanna
        if (id == 7) return vec3(0.93, 0.81, 0.47); // Golden Desert
        if (id == 8) return vec3(0.08, 0.50, 0.24); // Lush Jungle
        return vec3(0.80, 0.47, 0.27);              // Red Mesa / Badlands
    }

    // 4x4 Whittaker lookup table (row = dry->wet, col = cold->hot)
    int table_id(int ci, int cj) {
        int idx = cj * 4 + ci;
        if (idx == 0) return 1;
        if (idx == 1) return 4;
        if (idx == 2) return 7;
        if (idx == 3) return 7;
        if (idx == 4) return 0;
        if (idx == 5) return 4;
        if (idx == 6) return 6;
        if (idx == 7) return 9;
        if (idx == 8) return 2;
        if (idx == 9) return 3;
        if (idx == 10) return 5;
        if (idx == 11) return 8;
        if (idx == 12) return 2;
        if (idx == 13) return 3;
        if (idx == 14) return 8;
        return 8;
    }

    vec3 lookup_biome(float t, float m, bool soft_blend, out int dom_id) {
        int i0 = int(clamp(floor(t * 4.0), 0.0, 3.0));
        int j0 = int(clamp(floor(m * 4.0), 0.0, 3.0));
        int i1 = i0;
        int j1 = j0;
        float fx = 0.0;
        float fy = 0.0;
        if (soft_blend) {
            float su = t * 4.0 - 0.5;
            float sv = m * 4.0 - 0.5;
            float fu = floor(su);
            float fv = floor(sv);
            i0 = int(clamp(fu, 0.0, 3.0));
            i1 = int(clamp(fu + 1.0, 0.0, 3.0));
            j0 = int(clamp(fv, 0.0, 3.0));
            j1 = int(clamp(fv + 1.0, 0.0, 3.0));
            fx = smoothstep(0.25, 0.75, su - fu);
            fy = smoothstep(0.25, 0.75, sv - fv);
        }
        vec3 c00 = biome_color(table_id(i0, j0));
        vec3 c10 = biome_color(table_id(i1, j0));
        vec3 c01 = biome_color(table_id(i0, j1));
        vec3 c11 = biome_color(table_id(i1, j1));
        int ni = fx < 0.5 ? i0 : i1;
        int nj = fy < 0.5 ? j0 : j1;
        dom_id = table_id(ni, nj);
        return mix(mix(c00, c10, fx), mix(c01, c11, fx), fy);
    }

    float sd_round_box(vec2 p, vec2 b, float r) {
        vec2 q = abs(p) - b + r;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    }

    void main() {
        vec2 p = uv * vec2(160.0, 100.0);
        vec2 w = p + u_world.xy;
        float now = u_query.z;
        bool soft_blend = u_flags.x > 0.5;
        bool use_height = u_flags.y > 0.5;
        bool show_t = u_flags.z > 0.5;
        bool show_m = u_flags.w > 0.5;

        float sea = 0.39;
        float h = height_at(w);
        float t = temp_at(w, h);
        float m = moist_at(w);

        vec3 col;

        if (show_t || show_m) {
            // Vivid cartographic climate noise debug views with smooth isoline contours
            if (show_t && show_m) {
                col = vec3(0.14 + 0.84 * t, 0.16 + 0.30 * (1.0 - abs(t - m)), 0.16 + 0.82 * m);
                float iso_t = smoothstep(0.45, 0.50, abs(fract(t * 8.0) - 0.5));
                float iso_m = smoothstep(0.45, 0.50, abs(fract(m * 8.0) - 0.5));
                col = mix(col, col * 1.25 + 0.08, max(iso_t, iso_m) * 0.25);
            } else if (show_t) {
                // Thermal map: arctic indigo -> glacier cyan -> warm amber -> crimson
                vec3 c_cold = vec3(0.10, 0.24, 0.72);
                vec3 c_cool = vec3(0.18, 0.72, 0.82);
                vec3 c_warm = vec3(0.98, 0.78, 0.22);
                vec3 c_hot  = vec3(0.92, 0.18, 0.14);
                col = t < 0.33 ? mix(c_cold, c_cool, t / 0.33) :
                      (t < 0.67 ? mix(c_cool, c_warm, (t - 0.33) / 0.34) :
                                  mix(c_warm, c_hot, (t - 0.67) / 0.33));
                float iso = smoothstep(0.44, 0.50, abs(fract(t * 10.0) - 0.5));
                col *= 1.0 - 0.16 * iso;
            } else {
                // Moisture map: desert parchment -> olive -> lush teal -> deep cobalt
                vec3 c_dry = vec3(0.86, 0.72, 0.44);
                vec3 c_mid = vec3(0.45, 0.72, 0.55);
                vec3 c_wet = vec3(0.08, 0.34, 0.76);
                col = m < 0.5 ? mix(c_dry, c_mid, m * 2.0) : mix(c_mid, c_wet, (m - 0.5) * 2.0);
                float iso = smoothstep(0.44, 0.50, abs(fract(m * 10.0) - 0.5));
                col *= 1.0 - 0.16 * iso;
            }
            if (use_height && h < sea) {
                col = mix(col, col * 0.55, 0.45);
                float coast = exp(-abs(h - sea) * 95.0);
                col = mix(col, vec3(1.0), coast * 0.4);
            }
        } else {
            // Fine border warp when blend is ON so biome edges meander naturally
            float tb = t;
            float mb = m;
            if (soft_blend) {
                tb = clamp(tb + (vnoise(w / 6.0, 3.0) - 0.5) * 0.14, 0.0, 1.0);
                mb = clamp(mb + (vnoise(w / 6.0 + vec2(50.0, 50.0), 3.0) - 0.5) * 0.14, 0.0, 1.0);
            }
            int dom_id;
            col = lookup_biome(tb, mb, soft_blend, dom_id);

            // Topographic relief hillshading from terrain elevation gradient
            float eps = 0.55;
            float hx = height_at(w + vec2(eps, 0.0)) - height_at(w - vec2(eps, 0.0));
            float hy = height_at(w + vec2(0.0, eps)) - height_at(w - vec2(0.0, eps));
            vec3 nrm = normalize(vec3(-hx * 16.0, -hy * 16.0, 1.0));
            vec3 sun_dir = normalize(vec3(-0.65, -0.55, 0.52));
            float shade = clamp(dot(nrm, sun_dir), 0.0, 1.0);
            float relief = use_height ? mix(0.68, 1.24, shade) : (0.94 + 0.12 * shade);

            // Per-biome procedural high-resolution micro-detail
            float detail_n = vnoise(w * 0.85, 5.0);
            if (dom_id == 3 || dom_id == 5 || dom_id == 8 || dom_id == 2) {
                // Forest / Dark Taiga / Lush Jungle / Snowy Taiga: crisp tree canopy clusters
                float freq_c = dom_id == 8 ? 1.45 : (dom_id == 3 ? 1.25 : 1.05);
                float canopy = vnoise(w * freq_c, 6.0);
                float canopy_sh = vnoise((w - vec2(0.45, 0.45)) * freq_c, 6.0);
                float trees = smoothstep(0.54, 0.72, canopy);
                float t_shadow = smoothstep(0.54, 0.72, canopy_sh) * (1.0 - trees);
                col *= 1.0 - 0.24 * t_shadow;
                col = mix(col, col * (dom_id == 2 ? 1.08 : 0.78), trees * 0.65);
            } else if (dom_id == 7 || dom_id == 9) {
                // Golden Desert & Badlands: sculpted wind-rippled sand dunes / mesa terraces
                float dune = sin((w.x * 0.55 + w.y * 0.28) + vnoise(w * 0.12, 7.0) * 6.5);
                col *= 0.93 + 0.10 * dune;
                if (dom_id == 9) {
                    float band = sin(h * 70.0) * 0.5 + 0.5;
                    col = mix(col, vec3(0.92, 0.64, 0.36), band * 0.30);
                }
            } else if (dom_id == 6 || dom_id == 4) {
                // Plains & Savanna: gentle grass tufts & sparse acacia clusters
                float speck = smoothstep(0.78, 0.88, vnoise(w * 1.1, 6.0));
                col *= 0.96 + 0.08 * detail_n;
                col = mix(col, col * 0.74, speck * (dom_id == 6 ? 0.45 : 0.18));
            } else {
                col *= 0.95 + 0.08 * detail_n;
            }

            if (use_height) {
                if (h < sea) {
                    // Deep ocean -> marine blue -> glowing turquoise coastal shallows
                    float depth = clamp((sea - h) / 0.26, 0.0, 1.0);
                    vec3 shallow = vec3(0.22, 0.74, 0.78);
                    vec3 mid_sea = vec3(0.11, 0.44, 0.72);
                    vec3 deep_sea = vec3(0.05, 0.17, 0.42);
                    col = depth < 0.32 ? mix(shallow, mid_sea, depth / 0.32)
                                       : mix(mid_sea, deep_sea, (depth - 0.32) / 0.68);
                    // Bathymetry depth contour rings
                    float bathy = smoothstep(0.44, 0.50, abs(fract(depth * 5.0) - 0.5));
                    col *= 1.0 - 0.09 * bathy * (1.0 - depth * 0.5);
                    // Subtle animated coastal foam & wave glints
                    float wave = sin(w.x * 0.55 + w.y * 0.32 + now * 2.1 + vnoise(w * 0.18, 8.0) * 7.0);
                    float glint = smoothstep(0.86, 0.99, wave) * (1.0 - depth * 0.75);
                    col += vec3(0.28, 0.36, 0.34) * glint;
                    // Gentle foam edge right along shoreline
                    float foam = (1.0 - smoothstep(0.0, 0.025, sea - h)) * (0.55 + 0.45 * sin(now * 2.8 + w.x * 0.4));
                    col = mix(col, vec3(0.84, 0.96, 0.98), foam * 0.55);
                } else {
                    // Golden sandy beach strip along coast
                    float beach = 1.0 - smoothstep(sea + 0.015, sea + 0.042, h);
                    vec3 sand = vec3(0.93, 0.85, 0.58);
                    col = mix(col, sand, beach * (dom_id == 0 || dom_id == 2 ? 0.25 : 0.85));

                    // Apply crisp topographic relief hillshading to all land
                    col *= relief;

                    // Subtle warm cartographic elevation contour lines
                    float elev_c = smoothstep(0.45, 0.50, abs(fract((h - sea) * 14.0) - 0.5));
                    col *= 1.0 - 0.11 * elev_c * smoothstep(sea + 0.03, sea + 0.12, h);

                    // Alpine grey-slate rock faces and gleaming snow-capped peaks
                    float rock_m = smoothstep(0.73, 0.80, h);
                    vec3 rock_col = vec3(0.45, 0.44, 0.47) * relief * (0.90 + 0.18 * detail_n);
                    col = mix(col, rock_col, rock_m);

                    float snow_m = smoothstep(0.83, 0.89, h);
                    vec3 snow_col = mix(vec3(0.76, 0.84, 0.94), vec3(0.99, 0.99, 1.0), clamp(shade * 1.15, 0.0, 1.0));
                    col = mix(col, snow_col, snow_m);
                }
                // Crisp dark cartographic shoreline ink contour right at sea level
                float shore_line = exp(-abs(h - sea) * 160.0);
                col = mix(col, vec3(0.06, 0.12, 0.20), shore_line * 0.62);
            } else {
                col *= relief;
            }
        }

        // Compute exact climate sample at the crosshair point for the Whittaker diagram inset
        vec2 q_world = u_query.xy + u_world.xy;
        float qh = height_at(q_world);
        float qt = temp_at(q_world, qh);
        float qm = moist_at(q_world);

        // Animated sampling crosshair on the map
        vec2 dp = p - u_query.xy;
        float r_ch = length(dp);
        float pulse_r = 3.8 + 0.65 * sin(now * 4.0);
        float ch_ring = exp(-sq((r_ch - pulse_r) / 0.35));
        float tick_h = (1.0 - smoothstep(0.25, 0.45, abs(dp.y))) *
                       smoothstep(2.0, 2.3, abs(dp.x)) * (1.0 - smoothstep(5.8, 6.2, abs(dp.x)));
        float tick_v = (1.0 - smoothstep(0.25, 0.45, abs(dp.x))) *
                       smoothstep(2.0, 2.3, abs(dp.y)) * (1.0 - smoothstep(5.8, 6.2, abs(dp.y)));
        float tick_outline = (1.0 - smoothstep(0.55, 0.85, abs(dp.y))) *
                             smoothstep(1.7, 2.0, abs(dp.x)) * (1.0 - smoothstep(6.1, 6.5, abs(dp.x))) +
                             (1.0 - smoothstep(0.55, 0.85, abs(dp.x))) *
                             smoothstep(1.7, 2.0, abs(dp.y)) * (1.0 - smoothstep(6.1, 6.5, abs(dp.y)));
        float center_dot = 1.0 - smoothstep(0.5, 0.85, r_ch);
        col = mix(col, vec3(0.04, 0.06, 0.12), clamp(tick_outline, 0.0, 1.0) * 0.75);
        col = mix(col, vec3(1.0, 1.0, 1.0), clamp(max(max(tick_h, tick_v), max(ch_ring * 0.85, center_dot)), 0.0, 1.0));

        // Sleek Whittaker Biome Diagram Inset (bottom-right card)
        vec2 card_c = vec2(138.0, 77.5);
        vec2 card_half = vec2(18.5, 19.0);
        float d_card = sd_round_box(p - card_c, card_half, 2.0);
        float d_sh = sd_round_box(p - (card_c + vec2(0.8, 1.0)), card_half, 2.0);
        // Drop shadow
        col *= 1.0 - 0.45 * (1.0 - smoothstep(-0.2, 2.4, d_sh)) * smoothstep(-0.2, 0.2, d_card);

        if (d_card < 0.3) {
            float card_m = 1.0 - smoothstep(-0.2, 0.2, d_card);
            // Dark frosted cartographic panel backdrop
            vec3 panel = mix(col * 0.25, vec3(0.05, 0.07, 0.13), 0.88);
            // Subtle crisp border rim
            float rim = smoothstep(-0.75, -0.15, d_card);
            panel = mix(panel, vec3(0.42, 0.50, 0.66), rim * 0.7);

            // Inner 28x28 diagram plot: x in [125..153], y in [61..89]
            vec2 plot_min = vec2(125.0, 61.5);
            vec2 plot_size = vec2(28.0, 28.0);
            vec2 pq = (p - plot_min) / plot_size;
            if (pq.x >= 0.0 && pq.x <= 1.0 && pq.y >= 0.0 && pq.y <= 1.0) {
                float wt = pq.x;
                float wm = 1.0 - pq.y;
                int wdom;
                vec3 wcol = lookup_biome(wt, wm, soft_blend, wdom);
                // Crisp subtle 4x4 Whittaker table divider lines
                vec2 g = abs(fract(pq * 4.0) - 0.5);
                float grid_line = smoothstep(0.46, 0.50, max(g.x, g.y));
                wcol = mix(wcol, vec3(0.06, 0.08, 0.14), grid_line * 0.32);

                // Guide hairlines from live marker (qt, qm) to diagram axes
                vec2 mpos = vec2(clamp(qt, 0.04, 0.96), 1.0 - clamp(qm, 0.04, 0.96));
                float guide = max(1.0 - smoothstep(0.008, 0.018, abs(pq.x - mpos.x)),
                                  1.0 - smoothstep(0.008, 0.018, abs(pq.y - mpos.y)));
                wcol = mix(wcol, vec3(1.0), guide * 0.32);

                // Live climate marker dot inside the Whittaker table
                float md = length((pq - mpos) * plot_size);
                float m_outer = 1.0 - smoothstep(2.0, 2.4, md);
                float m_inner = 1.0 - smoothstep(1.1, 1.5, md);
                wcol = mix(wcol, vec3(0.05, 0.07, 0.14), m_outer);
                wcol = mix(wcol, vec3(1.0, 0.98, 0.92), m_inner);

                // Crisp plot frame border
                float p_edge = max(1.0 - smoothstep(0.0, 0.025, min(pq.x, 1.0 - pq.x)),
                                   1.0 - smoothstep(0.0, 0.025, min(pq.y, 1.0 - pq.y)));
                wcol = mix(wcol, vec3(0.15, 0.20, 0.32), p_edge * 0.8);
                panel = wcol;
            }
            col = mix(col, panel, card_m);
        }

        // Subtle cartographic edge vignette
        vec2 vig = (uv - 0.5) * vec2(1.08, 1.0);
        col *= 1.0 - dot(vig, vig) * 0.16;

        color = vec4(col, 1.0);
    }
    """);

struct Numbers {
    u_world: float4,
    u_flags: float4,
    u_query: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

export "biomes" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let size = clamp(number_control("size", 1.0), 0.4, 2.5);
    let soft = toggle("blend");
    let use_height = toggle("height");
    let seed = floor(number_control("seed", 7));
    let show_t = toggle("show_temp");
    let show_m = toggle("show_moist");

    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(BIOMES_FS);
        built = true;
    }

    // Smooth continuous drift across the endless procedural world
    let sx = time * 5.0 + seed * 311.0;
    let sy = time * 1.5 + seed * 173.0;

    var qx = 80.0;
    var qy = 50.0;
    if hover {
        qx = clamp(px, 2.0, 158.0);
        qy = clamp(py, 2.0, 98.0);
    }

    fill_screen(effect, Numbers {
        float4 { sx as f32, sy as f32, size as f32, seed as f32 },
        float4 { if soft { 1.0 } else { 0.0 }, if use_height { 1.0 } else { 0.0 },
                 if show_t { 1.0 } else { 0.0 }, if show_m { 1.0 } else { 0.0 } },
        float4 { qx as f32, qy as f32, time as f32, 0.0 },
    });

    // Crisp cartographic axis labels on the Whittaker inset
    label("TEMP", 139.0, 91.0, "#cbd5e1", 3.1, 1.0);
    label("W", 121.0, 62.5, "#7dd3fc", 2.9, 0.0);
    label("D", 121.0, 86.0, "#fde68a", 2.9, 0.0);
}
