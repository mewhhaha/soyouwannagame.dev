namespace planet_terrain_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let PLANET_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_a;      // time, height, octaves, radius
        vec4 u_b;      // ridged, oceans, craters, atmosphere
        vec4 u_ex;     // planet-space right axis
        vec4 u_ey;     // planet-space up axis
        vec4 u_ez;     // planet-space forward axis (+z into screen)
        vec4 u_sun;    // sun direction in planet space
        vec4 u_sun_w;  // sun direction in world/screen space
    };

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float hash13(vec3 p) {
        p = fract(p * 0.1031);
        p += dot(p, p.zyx + 31.32);
        return fract((p.x + p.y) * p.z);
    }

    float noise3(vec3 p) {
        vec3 i = floor(p);
        vec3 f = fract(p);
        vec3 u = f * f * (3.0 - 2.0 * f);
        float a = mix(
            mix(hash13(i + vec3(0.0, 0.0, 0.0)), hash13(i + vec3(1.0, 0.0, 0.0)), u.x),
            mix(hash13(i + vec3(0.0, 1.0, 0.0)), hash13(i + vec3(1.0, 1.0, 0.0)), u.x),
            u.y
        );
        float b = mix(
            mix(hash13(i + vec3(0.0, 0.0, 1.0)), hash13(i + vec3(1.0, 0.0, 1.0)), u.x),
            mix(hash13(i + vec3(0.0, 1.0, 1.0)), hash13(i + vec3(1.0, 1.0, 1.0)), u.x),
            u.y
        );
        return mix(a, b, u.z);
    }

    vec4 get_crater(int idx) {
        if (idx == 0) return vec4(0.8655, 0.3429, 0.3658, 0.21);
        if (idx == 1) return vec4(-0.3088, -0.2955, 0.9041, 0.16);
        if (idx == 2) return vec4(-0.8031, 0.5227, 0.2856, 0.13);
        if (idx == 3) return vec4(-0.5719, 0.0998, -0.8142, 0.24);
        if (idx == 4) return vec4(0.2489, -0.4794, -0.8415, 0.15);
        if (idx == 5) return vec4(0.8350, 0.4350, -0.3368, 0.12);
        return vec4(-0.9318, -0.0998, -0.3490, 0.11);
    }

    float land_val(vec3 d, int octs) {
        float sum = 0.0;
        float amp = 0.5;
        float total = 0.0;
        float freq = 1.65;
        for (int i = 0; i < 5; i++) {
            if (i >= octs) break;
            sum += amp * noise3(d * freq + vec3(5.1, 2.7, 9.3));
            total += amp;
            amp *= 0.5;
            freq *= 2.04;
        }
        return (sum / max(total, 0.001) - 0.5) * 2.15 + 0.14;
    }

    float ridge_val(vec3 d, int octs) {
        float sum = 0.0;
        float amp = 0.6;
        float total = 0.0;
        float freq = 3.5;
        float weight = 1.0;
        for (int i = 0; i < 5; i++) {
            if (i >= octs) break;
            float n = 1.0 - abs(2.0 * noise3(d * freq + vec3(1.3, 7.9, 4.4)) - 1.0);
            n = n * n * weight;
            weight = clamp(n * 1.6, 0.25, 1.0);
            sum += amp * n;
            total += amp;
            amp *= 0.5;
            freq *= 2.1;
        }
        return sum / max(total, 0.001);
    }

    float crater_val(vec3 d) {
        float c = 0.0;
        for (int i = 0; i < 7; i++) {
            vec4 cr = get_crater(i);
            float t = length(d - cr.xyz) / cr.w;
            if (t < 1.85) {
                float bowl = t < 1.0 ? -(1.0 - t * t) : 0.0;
                float rim = 0.58 * exp(-(t - 1.0) * (t - 1.0) * 14.0);
                c += (bowl * 0.82 + rim) * cr.w;
            }
        }
        return c;
    }

    float eval_relief(vec3 d, float l, int octs) {
        float shore = u_b.y > 0.5 ? max(l, 0.0) : l;
        float e = shore * 0.5;
        if (u_b.x > 0.5 && l > 0.02) {
            e += ridge_val(d, octs) * smoothstep(0.02, 0.28, l) * 0.46;
        }
        return e;
    }

    float eval_height(vec3 d, int octs) {
        float l = land_val(d, octs);
        float h = eval_relief(d, l, octs) * 0.30 * u_a.y;
        if (u_b.z > 0.5) {
            h += crater_val(d) * 1.15 * u_a.y;
        }
        return h;
    }

    float cloud_density(vec3 d, float now) {
        float ca = cos(now * 0.055);
        float sa = sin(now * 0.055);
        vec3 p = vec3(d.x * ca - d.z * sa, d.y, d.x * sa + d.z * ca);
        // Gentle latitudinal swirl
        float swirl = noise3(p * 2.2 + vec3(0.0, now * 0.02, 3.1)) * 0.55;
        vec3 q = p + vec3(swirl * 0.35, 0.0, -swirl * 0.25);
        float f = noise3(q * 3.1 + vec3(11.0, 4.2, 7.8)) * 0.52
                + noise3(q * 6.5 + vec3(3.4, 9.1, 2.3)) * 0.28
                + noise3(q * 13.0 + vec3(7.1, 1.8, 5.5)) * 0.14
                + noise3(q * 24.0) * 0.06;
        float bands = 0.85 + 0.15 * sin(p.y * 9.0 + swirl * 3.0);
        return smoothstep(0.55, 0.78, f * bands);
    }

    vec3 space_bg(vec2 p, vec2 sc, float now) {
        vec3 col = mix(vec3(0.010, 0.015, 0.042), vec3(0.024, 0.032, 0.082), uv.y);
        // Subtle cosmic nebula wisp
        float neb1 = noise3(vec3(sc * 1.15, 1.4));
        float neb2 = noise3(vec3(sc * 2.4 + vec2(3.1, -1.7), 2.8));
        float neb = smoothstep(0.45, 0.88, neb1 * 0.65 + neb2 * 0.35);
        col += vec3(0.035, 0.022, 0.075) * neb * 0.9;
        col += vec3(0.012, 0.045, 0.068) * smoothstep(0.52, 0.86, neb2) * 0.6;

        // Crisp multi-layer twinkling stars
        for (int layer = 0; layer < 2; layer++) {
            float scale = layer == 0 ? 180.0 : 95.0;
            vec2 g = p * (scale / 160.0) + vec2(float(layer) * 41.7, float(layer) * 19.3);
            vec2 cell = floor(g);
            vec2 f = fract(g);
            float h = hash12(cell + float(layer) * 17.1);
            if (h > (layer == 0 ? 0.972 : 0.986)) {
                vec2 center = vec2(hash12(cell + 13.7), hash12(cell + 57.3)) * 0.6 + 0.2;
                float dist = length(f - center);
                float tw = 0.68 + 0.32 * sin(now * (1.8 + fract(h * 97.0) * 2.6) + h * 62.8);
                float sz = layer == 0 ? 0.11 : 0.16;
                float star = exp(-dist * dist / (sz * sz)) * tw;
                float core = smoothstep(sz * 0.9, 0.0, dist) * tw;
                vec3 tint = mix(vec3(0.75, 0.86, 1.0), vec3(1.0, 0.90, 0.72), fract(h * 31.3));
                col += tint * (star * 0.75 + core * 0.85) * (layer == 0 ? 0.75 : 1.05);
            }
        }
        return col;
    }

    void main() {
        float now = u_a.x;
        float k = u_a.y;
        int octs = int(u_a.z + 0.5);
        float radius = u_a.w;
        bool use_ridges = u_b.x > 0.5;
        bool use_oceans = u_b.y > 0.5;
        bool use_craters = u_b.z > 0.5;
        bool use_air = u_b.w > 0.5;

        vec2 p = uv * vec2(160.0, 100.0);
        vec2 sc = vec2(p.x - 80.0, 50.0 - p.y) / radius;
        float s2 = dot(sc, sc);
        float s_dist = sqrt(s2);

        vec3 col = space_bg(p, sc, now);

        vec3 ex = u_ex.xyz;
        vec3 ey = u_ey.xyz;
        vec3 ez = u_ez.xyz;
        vec3 sun = normalize(u_sun.xyz);
        vec3 sun_w = normalize(u_sun_w.xyz);

        // Bounding shell for terrain displacement
        float hi = 1.0 + 0.30 * k * 0.68;
        float lo = 1.0;
        if (!use_oceans) lo = 1.0 - 0.30 * k * 0.30;
        if (use_craters) {
            hi += 0.12 * k;
            lo -= 0.12 * k;
        }
        hi += 0.015;
        lo = max(0.55, lo - 0.015);

        bool hit = false;
        float hit_t = 10.0;
        vec3 hit_pos = vec3(0.0);

        if (s2 < hi * hi) {
            float zc = sqrt(hi * hi - s2);
            float z_end = s2 < lo * lo ? -sqrt(lo * lo - s2) : zc;
            const int STEPS = 44;
            float dz = (z_end + zc) / float(STEPS);
            float t = -zc;
            float t_prev = t;
            for (int i = 0; i < STEPS; i++) {
                vec3 op = sc.x * ex + sc.y * ey + t * ez;
                float len = length(op);
                float surf = 1.0 + eval_height(op / len, octs);
                if (len < surf) {
                    hit = true;
                    break;
                }
                t_prev = t;
                t += dz;
            }
            if (hit) {
                float a = t_prev;
                float b = t;
                for (int j = 0; j < 6; j++) {
                    float m = 0.5 * (a + b);
                    vec3 op = sc.x * ex + sc.y * ey + m * ez;
                    float len = length(op);
                    if (len < 1.0 + eval_height(op / len, octs)) b = m;
                    else a = m;
                }
                hit_t = b;
                hit_pos = sc.x * ex + sc.y * ey + b * ez;
            }
        }

        if (hit) {
            float len = length(hit_pos);
            vec3 d = hit_pos / len;
            float h = len - 1.0;

            // Tangent basis for crisp finite-difference normal
            vec3 t1 = abs(d.z) < 0.9 ? normalize(vec3(d.y, -d.x, 0.0)) : normalize(vec3(0.0, d.z, -d.y));
            vec3 t2 = cross(d, t1);
            float eps = 0.0055;
            vec3 d1 = normalize(d + t1 * eps);
            vec3 d2 = normalize(d + t2 * eps);
            float h1 = eval_height(d1, octs);
            float h2 = eval_height(d2, octs);
            float g1 = (h1 - h) / eps;
            float g2 = (h2 - h) / eps;
            vec3 n = normalize(d * (1.0 + h) - t1 * g1 - t2 * g2);

            // Raw geological classification (keeps clear biomes even at height = 0)
            float l = land_val(d, octs);
            float e_raw = eval_relief(d, l, octs);
            float slope = 1.0 - clamp(dot(n, d), 0.0, 1.0);
            float cr = use_craters ? crater_val(d) : 0.0;
            float micro = noise3(d * 26.0 + vec3(4.0, 2.0, 8.0));
            float pole = abs(d.y);

            bool is_water = (l <= 0.0) && use_oceans;
            vec3 albedo;
            if (is_water) {
                float deep = clamp(-l / 0.30, 0.0, 1.0);
                vec3 shallow_c = vec3(0.14, 0.62, 0.72);
                vec3 mid_c = vec3(0.05, 0.27, 0.56);
                vec3 abyss_c = vec3(0.02, 0.11, 0.32);
                albedo = deep < 0.35 ? mix(shallow_c, mid_c, deep / 0.35) : mix(mid_c, abyss_c, (deep - 0.35) / 0.65);
                // Subtle turquoise coastal shelf shimmer
                albedo += vec3(0.08, 0.16, 0.14) * exp(-max(-l, 0.0) * 34.0);
            } else if (l <= 0.0) {
                // Dry ocean basins when oceans are switched off
                float deep = clamp(-l / 0.30, 0.0, 1.0);
                albedo = mix(vec3(0.68, 0.53, 0.35), vec3(0.38, 0.28, 0.21), deep);
                albedo *= 0.90 + 0.18 * micro;
            } else if (e_raw < 0.038) {
                // Golden sandy beach
                albedo = mix(vec3(0.88, 0.79, 0.54), vec3(0.76, 0.72, 0.45), smoothstep(0.0, 0.038, e_raw));
            } else if (e_raw < 0.23) {
                // Emerald lowlands to deep conifer forests
                float f = smoothstep(0.038, 0.23, e_raw);
                vec3 meadow = vec3(0.30, 0.64, 0.26);
                vec3 forest = vec3(0.14, 0.42, 0.20);
                albedo = mix(meadow, forest, f) * (0.88 + 0.22 * micro);
            } else if (e_raw < 0.36) {
                // Alpine highlands transitioning to rocky ridges
                float f = smoothstep(0.23, 0.36, e_raw);
                albedo = mix(vec3(0.20, 0.42, 0.22), vec3(0.50, 0.45, 0.40), f) * (0.90 + 0.20 * micro);
            } else {
                // High alpine rock & glistening snowcaps
                float f = smoothstep(0.37, 0.50, e_raw);
                albedo = mix(vec3(0.52, 0.47, 0.43), vec3(0.95, 0.97, 1.0), f);
            }

            // Steep slopes expose bare cliff rock
            if (!is_water && e_raw > 0.04) {
                float rock_mask = smoothstep(0.06, 0.22, slope * 3.2);
                vec3 cliff = vec3(0.47, 0.43, 0.40) * (0.85 + 0.28 * micro);
                albedo = mix(albedo, cliff, rock_mask * 0.75);
            }

            // Polar snow caps (subtle & natural)
            if (!is_water) {
                float ice = smoothstep(0.78, 0.92, pole + micro * 0.08 - slope * 0.4);
                albedo = mix(albedo, vec3(0.92, 0.96, 1.0), ice * 0.78);
            }

            // Crater rocky ejecta and darker impact bowls
            if (use_craters && abs(cr) > 0.002) {
                float cm = clamp(abs(cr) / 0.030, 0.0, 0.78);
                float bowl_dark = cr < 0.0 ? 0.74 : 1.06;
                albedo = mix(albedo, vec3(0.58, 0.54, 0.51) * bowl_dark, cm);
            }

            // Ocean micro-ripples for sparkling specular highlights
            vec3 n_shade = n;
            if (is_water) {
                vec3 wp = d * 34.0 + vec3(now * 0.35, -now * 0.18, now * 0.22);
                float r1 = noise3(wp) - 0.5;
                float r2 = noise3(wp * 1.9 + vec3(7.3, 2.1, 4.9)) - 0.5;
                n_shade = normalize(n + (t1 * r1 + t2 * r2) * 0.065);
            }

            // Self-shadowing along the sun ray when terrain has height
            float shadow = 1.0;
            if (k > 0.05) {
                for (int j = 0; j < 4; j++) {
                    float q = 0.025 + 0.036 * float(j);
                    vec3 qp = hit_pos + sun * q;
                    float ql = length(qp);
                    if (ql < 1.0 + eval_height(qp / ql, octs) - 0.003) {
                        shadow = min(shadow, 0.34);
                    }
                }
            }

            // Cloud shadow cast onto the surface when atmosphere is on
            float cl_shadow = 1.0;
            if (use_air) {
                vec3 sh_d = normalize(d + sun * 0.045);
                float c_sh = cloud_density(sh_d, now);
                cl_shadow = 1.0 - c_sh * 0.36;
            }

            float ndl = dot(n_shade, sun);
            float sphere_ndl = dot(d, sun);
            float day = smoothstep(-0.14, 0.24, sphere_ndl);
            float tw_t = (sphere_ndl + 0.02) / 0.14;
            float twilight = exp(-tw_t * tw_t);
            float diff = clamp((ndl + 0.06) / 1.06, 0.0, 1.0) * shadow * cl_shadow;
            float light = diff * (0.28 + 0.72 * day);

            vec3 ambient = vec3(0.035, 0.055, 0.125) * (0.65 + 0.35 * (1.0 - day));
            vec3 sun_col = mix(vec3(1.0, 0.52, 0.26), vec3(1.05, 1.01, 0.94), smoothstep(-0.04, 0.32, sphere_ndl));
            vec3 surf_col = albedo * (ambient + sun_col * light * 1.12);
            // Warm terminator bounce
            surf_col += albedo * vec3(0.26, 0.09, 0.04) * twilight * diff * 0.45;

            if (is_water) {
                vec3 view_dir = -ez;
                vec3 half_v = normalize(sun + view_dir);
                float spec_broad = pow(max(dot(n_shade, half_v), 0.0), 28.0);
                float spec_sharp = pow(max(dot(n_shade, half_v), 0.0), 140.0);
                vec3 glint_col = mix(vec3(1.0, 0.62, 0.32), vec3(1.0, 0.96, 0.86), day);
                surf_col += glint_col * (spec_broad * 0.28 + spec_sharp * 1.25) * day * shadow * cl_shadow;
                // Subtle ocean Fresnel sky tint
                float fres = pow(max(1.0 - clamp(dot(n_shade, view_dir), 0.0, 1.0), 0.0), 4.0);
                surf_col = mix(surf_col, vec3(0.24, 0.52, 0.88) * (0.2 + 0.8 * day), fres * 0.35);
            }

            // Drifting translucent cloud layer floating slightly above the planet
            if (use_air) {
                float r_cl = 1.0 + 0.025 + 0.06 * k;
                if (s2 < r_cl * r_cl) {
                    float t_cl = -sqrt(r_cl * r_cl - s2);
                    if (t_cl < hit_t) {
                        vec3 cp = sc.x * ex + sc.y * ey + t_cl * ez;
                        vec3 cd = normalize(cp);
                        float dens = cloud_density(cd, now);
                        float cl_ndl = dot(cd, sun);
                        float cl_day = smoothstep(-0.16, 0.22, cl_ndl);
                        float cl_tw_t = (cl_ndl + 0.02) / 0.16;
                        float cl_twi = exp(-cl_tw_t * cl_tw_t);
                        vec3 cl_col = mix(vec3(0.06, 0.09, 0.18), vec3(0.98, 0.99, 1.0), cl_day);
                        cl_col += vec3(0.85, 0.36, 0.14) * cl_twi * 0.45;
                        float cl_alpha = dens * 0.72 * (0.25 + 0.75 * cl_day);
                        surf_col = mix(surf_col, cl_col, cl_alpha);
                    }
                }

                // Rayleigh atmospheric rim scattering on the sunlit hemisphere
                float facing = clamp(-dot(d, ez), 0.0, 1.0);
                float rim = pow(max(1.0 - facing, 0.0), 3.0);
                float rim_wide = pow(max(1.0 - facing, 0.0), 1.6);
                vec3 rayleigh = mix(vec3(0.22, 0.56, 1.0), vec3(0.55, 0.82, 1.0), rim);
                vec3 sunset_rim = vec3(1.0, 0.44, 0.20) * twilight * rim * 0.48;
                surf_col += rayleigh * (rim * 0.88 + rim_wide * 0.14) * (0.12 + 0.88 * day) + sunset_rim;
            }

            col = surf_col;
        } else if (use_air) {
            // Outer Rayleigh atmospheric halo hugging the planet silhouette
            float gap = max(s_dist - 1.0, 0.0);
            float glow = exp(-gap * 10.5) * 0.95 + exp(-gap * 3.8) * 0.20;
            float toward = s_dist > 0.001 ? dot(sc / s_dist, sun_w.xy) : 0.0;
            float lit_side = clamp(0.25 + 0.75 * toward + 0.28 * (-sun_w.z), 0.0, 1.0);
            vec3 halo_col = mix(vec3(0.16, 0.48, 1.0), vec3(0.52, 0.84, 1.0), exp(-gap * 16.0));
            col += halo_col * glow * lit_side;
        }

        // Gentle filmic highlight rolloff & subtle dithering
        col = col / (1.0 + col * 0.18);
        col = pow(max(col, vec3(0.0)), vec3(0.95));
        col += (hash12(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    a: float4,
    b: float4,
    ex: float4,
    ey: float4,
    ez: float4,
    sun: float4,
    sun_w: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

fn to_planet(v: f64[3], spin: f64, tilt: f64) -> f64[3] {
    let ct = cos(tilt);
    let st = sin(tilt);
    let y1 = v[1] * ct + v[2] * st;
    let z1 = v[2] * ct - v[1] * st;
    let cs = cos(spin);
    let ss = sin(spin);
    return [v[0] * cs - z1 * ss, y1, v[0] * ss + z1 * cs];
}

fn unit(v: f64[3]) -> f64[3] {
    let l = sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]);
    return [v[0] / l, v[1] / l, v[2] / l];
}

export "planet-terrain" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(PLANET_FS);
        built = true;
    }

    let scale_height = number_control("height", 0.6);
    let octaves = clamp(number_control("octaves", 3), 1.0, 5.0);
    let use_ridges = if toggle("ridged") { 1.0 } else { 0.0 };
    let use_oceans = if toggle("oceans") { 1.0 } else { 0.0 };
    let use_craters = if toggle("craters") { 1.0 } else { 0.0 };
    let use_air = if toggle("atmosphere") { 1.0 } else { 0.0 };

    let spin = time * 0.22 + 0.6;
    let tilt = 0.32;
    let ex = to_planet([1.0, 0.0, 0.0], spin, tilt);
    let ey = to_planet([0.0, 1.0, 0.0], spin, tilt);
    let ez = to_planet([0.0, 0.0, 1.0], spin, tilt);

    var sun_w = unit([-0.65, 0.35, -0.7]);
    if hover { sun_w = unit([(px - 80.0) / 50.0, (50.0 - py) / 50.0, -0.45]); }
    let sun = to_planet(sun_w, spin, tilt);

    fill_screen(effect, Numbers {
        float4 { time as f32, scale_height as f32, octaves as f32, 34.5 },
        float4 { use_ridges as f32, use_oceans as f32, use_craters as f32, use_air as f32 },
        float4 { ex[0] as f32, ex[1] as f32, ex[2] as f32, 0.0 },
        float4 { ey[0] as f32, ey[1] as f32, ey[2] as f32, 0.0 },
        float4 { ez[0] as f32, ez[1] as f32, ez[2] as f32, 0.0 },
        float4 { sun[0] as f32, sun[1] as f32, sun[2] as f32, 0.0 },
        float4 { sun_w[0] as f32, sun_w[1] as f32, sun_w[2] as f32, 0.0 },
    });
}
