namespace cel_lighting_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A Wind Waker-inspired Great Sea island scene demonstrating cel-shaded lighting.
// Smooth diffuse lighting is quantized into `bands` crisp flat tones with anti-aliased
// terminators, cool cerulean sky shadows, warm ocean bounce, hard white specular dots,
// and bright grazing rim highlights.

let CEL_SHADER = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_frame;  // time, angle, bands, 0
    };

    const float MAX_DIST = 34.0;

    // Material IDs
    const int MAT_ROCK   = 1;
    const int MAT_GRASS  = 2;
    const int MAT_ORB1   = 3;
    const int MAT_ORB2   = 4;
    const int MAT_TRUNK  = 5;
    const int MAT_CANOPY = 6;
    const int MAT_PILLAR = 7;

    float hash21(vec2 p) {
        p = fract(p * vec2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
    }

    float noise2(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
                   mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
    }

    float smin(float a, float b, float k) {
        float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
        return mix(b, a, h) - k * h * (1.0 - h);
    }

    float sd_capsule(vec3 p, vec3 a, vec3 b, float r) {
        vec3 pa = p - a;
        vec3 ba = b - a;
        float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
        return length(pa - ba * h) - r;
    }

    float sd_cyl(vec3 p, vec2 c, float y0, float y1, float r, float bev) {
        float hh = 0.5 * (y1 - y0);
        float ym = 0.5 * (y0 + y1);
        vec2 d = vec2(length(p.xz - c) - (r - bev), abs(p.y - ym) - (hh - bev));
        return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - bev;
    }

    // Sculpted stylized Wind Waker island rock + grassy hilltop cap.
    float sd_island_rock(vec3 p) {
        float ang = atan(p.z, p.x);
        float rad = 1.92 + 0.14 * sin(ang * 3.0 + 0.6) + 0.08 * cos(ang * 5.0 - 0.4);
        // Slightly tapered cliff walls rising from the ocean to y = 0.42.
        float r_at_y = rad - clamp(p.y, -0.4, 0.5) * 0.34;
        vec2 d = vec2(length(p.xz - vec2(0.05, 0.0)) - r_at_y, p.y - 0.36);
        float cliff = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - 0.07;
        // Secondary small coastal rock stack jutting on the far right.
        float rock2 = length((p - vec3(2.25, 0.10, -0.55)) * vec3(0.9, 1.35, 1.0)) - 0.52;
        return smin(cliff, rock2, 0.18);
    }

    float sd_island_grass(vec3 p) {
        float ang = atan(p.z, p.x);
        float rad = 1.72 + 0.12 * sin(ang * 3.0 + 0.6) + 0.06 * cos(ang * 5.0 - 0.4);
        float dome = 0.44 + 0.05 * cos(length(p.xz) * 1.4);
        vec2 d = vec2(length(p.xz - vec2(0.05, 0.0)) - rad, abs(p.y - (dome - 0.04)) - 0.06);
        return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - 0.055;
    }

    // Returns (distance, material_id).
    vec2 map_scene(vec3 p) {
        // Large hero painted Wind Waker enamel sphere (front left-center).
        float d_orb1 = length(p - vec3(-0.34, 1.15, 0.08)) - 0.68;
        vec2 res = vec2(d_orb1, float(MAT_ORB1));

        // Second smooth painted sphere (front right).
        float d_orb2 = length(p - vec3(0.76, 0.87, 0.28)) - 0.41;
        if (d_orb2 < res.x) res = vec2(d_orb2, float(MAT_ORB2));

        // Island grass hilltop & coastal cliff rock.
        float d_grass = sd_island_grass(p);
        if (d_grass < res.x) res = vec2(d_grass, float(MAT_GRASS));

        float d_rock = sd_island_rock(p);
        if (d_rock < res.x) res = vec2(d_rock, float(MAT_ROCK));

        // Carved Wind Waker seaside stone relic pedestal behind the right sphere.
        float d_pil = sd_cyl(p, vec2(1.18, -0.82), 0.42, 1.18, 0.21, 0.03);
        d_pil = min(d_pil, sd_cyl(p, vec2(1.18, -0.82), 1.14, 1.24, 0.27, 0.025));
        if (d_pil < res.x) res = vec2(d_pil, float(MAT_PILLAR));

        // Stylized Wind Waker curved island tree on the far back-left.
        float d_trunk = sd_capsule(p, vec3(-1.38, 0.42, -0.78), vec3(-1.58, 1.38, -0.74), 0.11);
        if (d_trunk < res.x) res = vec2(d_trunk, float(MAT_TRUNK));

        float c1 = length(p - vec3(-1.60, 1.72, -0.72)) - 0.46;
        float c2 = length(p - vec3(-1.98, 1.50, -0.68)) - 0.32;
        float c3 = length(p - vec3(-1.26, 1.54, -0.86)) - 0.31;
        float d_can = smin(c1, smin(c2, c3, 0.14), 0.14);
        if (d_can < res.x) res = vec2(d_can, float(MAT_CANOPY));

        return res;
    }

    vec3 calc_normal(vec3 p) {
        vec2 e = vec2(0.0022, -0.0022);
        return normalize(
            e.xyy * map_scene(p + e.xyy).x +
            e.yyx * map_scene(p + e.yyx).x +
            e.yxy * map_scene(p + e.yxy).x +
            e.xxx * map_scene(p + e.xxx).x
        );
    }

    // Crisp hard cel shadow ray (short 24-step SDF trace toward the sun).
    float cel_shadow(vec3 ro, vec3 rd) {
        float t = 0.05;
        for (int i = 0; i < 26; i++) {
            float d = map_scene(ro + rd * t).x;
            if (d < 0.004) return 0.0;
            t += d;
            if (t > 6.5) break;
        }
        return 1.0;
    }

    // Exact anti-aliased N-band cel quantization!
    float quantize_cel(float x, float bands) {
        float n = max(bands - 1.0, 1.0);
        float s = clamp(x, 0.0, 1.0) * n;
        float k = floor(s);
        float f = s - k;
        float fw = clamp(fwidth(s) * 0.9, 0.006, 0.10);
        float step_aa = smoothstep(0.5 - fw, 0.5 + fw, f);
        return clamp((k + step_aa) / n, 0.0, 1.0);
    }

    // Bright Wind Waker cerulean sky with swirled flat-cel clouds.
    vec3 eval_sky(vec3 rd, vec3 sun_l, float now) {
        float h = clamp(rd.y * 2.1, 0.0, 1.0);
        vec3 horiz = vec3(0.68, 0.93, 1.00);
        vec3 mid = vec3(0.24, 0.68, 0.98);
        vec3 zen = vec3(0.09, 0.44, 0.88);
        vec3 col = mix(horiz, mid, smoothstep(0.0, 0.35, h));
        col = mix(col, zen, smoothstep(0.28, 1.0, h));

        // Stylized Wind Waker flat cel-shaded puffy clouds.
        if (rd.y > 0.015) {
            vec2 cuv = rd.xz / (rd.y + 0.24) * 0.55 + vec2(now * 0.025, 0.0);
            float n1 = noise2(cuv * 1.45);
            float n2 = noise2(cuv * 3.1 + vec2(4.2, 1.9));
            float puff = n1 * 0.68 + n2 * 0.32;
            float fade = smoothstep(0.02, 0.14, rd.y) * smoothstep(0.88, 0.26, rd.y);
            float mask = smoothstep(0.54, 0.57, puff) * fade;
            // Subtle second lower sample gives crisp two-tone cloud belly shading!
            float puff_hi = noise2((cuv + vec2(0.0, 0.10)) * 1.45) * 0.68 + n2 * 0.32;
            float lit_cloud = smoothstep(0.52, 0.56, puff_hi);
            vec3 c_col = mix(vec3(0.76, 0.89, 0.98), vec3(1.00, 0.99, 0.96), lit_cloud);
            col = mix(col, c_col, mask * 0.94);
        }

        // Distant stylized island silhouette on the horizon.
        float isl_d1 = (rd.x + 0.52) * 8.5;
        float isl_d2 = (rd.x - 0.68) * 11.0;
        float isl = 0.032 * exp(-(isl_d1 * isl_d1)) + 0.022 * exp(-(isl_d2 * isl_d2));
        if (rd.y > 0.0 && rd.y < isl) {
            col = vec3(0.42, 0.72, 0.92);
        }

        // Cheerful sun glow in the sky.
        float sd = max(dot(rd, sun_l), 0.0);
        col += vec3(0.24, 0.20, 0.08) * pow(sd, 9.0);
        return col;
    }

    // Vibrant Wind Waker Great Sea ocean with animated stylized white foam crests!
    vec3 eval_ocean(vec3 p, vec3 rd, vec3 sun_l, float now) {
        float dist = length(p.xz);
        // Turquoise shallow water glow ringing the rocky island, deepening to rich Wind Waker azure.
        float shallow = exp(-max(dist - 1.9, 0.0) * 0.78);
        vec3 deep_sea = vec3(0.05, 0.43, 0.86);
        vec3 mid_sea  = vec3(0.08, 0.58, 0.94);
        vec3 shoal    = vec3(0.18, 0.82, 0.86);
        float wave_band = smoothstep(-0.08, 0.08, sin(p.z * 1.6 + sin(p.x * 1.1) * 0.8 - now * 1.4));
        vec3 sea = mix(deep_sea, mid_sea, wave_band * 0.65);
        sea = mix(sea, shoal, shallow * 0.75);

        // Crisp stylized Wind Waker white foam ribbon lines drifting across the Great Sea.
        vec2 wuv = p.xz * vec2(0.55, 0.72) + vec2(now * 0.14, -now * 0.22);
        float w_noise = noise2(wuv * 2.2) * 0.6 + noise2(wuv * 4.8 + 3.1) * 0.4;
        float crest = abs(w_noise - 0.56);
        float fade_dist = smoothstep(26.0, 4.5, dist);
        float foam_line = smoothstep(0.032, 0.018, crest) * fade_dist;
        sea = mix(sea, vec3(0.95, 0.99, 1.00), foam_line * 0.88);

        // Animated cel-shaded shoreline foam collar hugging the island base!
        float island_d = sd_island_rock(vec3(p.x, 0.02, p.z));
        float pulse = 0.05 * sin(now * 2.4 - island_d * 8.0);
        float shore1 = smoothstep(0.24 + pulse, 0.19 + pulse, island_d);
        float shore2 = smoothstep(0.46 + pulse, 0.42 + pulse, island_d) * smoothstep(0.32 + pulse, 0.36 + pulse, island_d);
        float shore_foam = clamp(shore1 + shore2 * 0.75, 0.0, 1.0);
        sea = mix(sea, vec3(0.97, 0.99, 1.0), shore_foam * 0.94);

        // Blend distant ocean cleanly into bright horizon sky.
        float hfog = clamp((dist - 11.0) / 26.0, 0.0, 1.0);
        sea = mix(sea, vec3(0.62, 0.90, 0.99), hfog * hfog);
        return sea;
    }

    vec3 surface_pigment(int mat, vec3 p, vec3 n, out float spec_str) {
        spec_str = 0.0;
        if (mat == MAT_ORB1) {
            // Hero teal-and-cream painted enamel sphere with warm gold equatorial inlay band.
            vec3 ln = normalize(p - vec3(-0.34, 1.15, 0.08));
            float band = abs(ln.y + 0.18 + 0.10 * ln.x);
            spec_str = 1.0;
            if (band < 0.048) return vec3(0.96, 0.76, 0.32); // gold trim
            if (band < 0.175) return vec3(0.98, 0.88, 0.68); // cream enamel
            // Subtle stylized swirl decal dot on the upper turquoise hemisphere.
            return vec3(0.14, 0.72, 0.68);
        }
        if (mat == MAT_ORB2) {
            // Warm ivory-and-coral ceramic sphere.
            vec3 ln = normalize(p - vec3(0.76, 0.87, 0.28));
            float stripe = abs(ln.y - 0.12 - 0.08 * ln.z);
            spec_str = 1.0;
            if (stripe < 0.05) return vec3(0.98, 0.82, 0.36);
            if (stripe < 0.20) return vec3(0.95, 0.42, 0.34);
            return vec3(0.98, 0.91, 0.76);
        }
        if (mat == MAT_GRASS) {
            float tuft = noise2(p.xz * 4.5);
            return mix(vec3(0.32, 0.76, 0.24), vec3(0.46, 0.84, 0.26), smoothstep(0.45, 0.58, tuft));
        }
        if (mat == MAT_ROCK) {
            float strata = smoothstep(0.45, 0.55, fract(p.y * 4.2 + noise2(p.xz * 2.0) * 0.3));
            return mix(vec3(0.78, 0.64, 0.46), vec3(0.88, 0.76, 0.58), strata);
        }
        if (mat == MAT_PILLAR) {
            float band = smoothstep(0.46, 0.54, fract(p.y * 5.0));
            return mix(vec3(0.84, 0.80, 0.70), vec3(0.92, 0.88, 0.78), band);
        }
        if (mat == MAT_TRUNK) return vec3(0.58, 0.38, 0.22);
        // Stylized lush green tree canopy.
        return vec3(0.24, 0.72, 0.32);
    }

    void main() {
        float now = u_frame.x;
        float angle = u_frame.y;
        float bands = clamp(u_frame.z, 2.0, 8.0);

        // Rotating key sun direction.
        vec3 sun_l = normalize(vec3(sin(angle) * 0.84, 0.62, cos(angle) * 0.84));

        vec2 sc = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        vec3 eye = vec3(0.05, 1.72, 4.15);
        vec3 tgt = vec3(-0.02, 0.82, 0.0);
        vec3 fwd = normalize(tgt - eye);
        vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
        vec3 up = cross(right, fwd);
        vec3 rd = normalize(fwd * 1.32 + right * sc.x + up * sc.y);

        // Raymarch island & props (early-exit at ocean plane y = 0).
        float t_ocean = rd.y < -0.001 ? (-eye.y / rd.y) : MAX_DIST;
        float t = 0.2;
        float closest_ang = 1.0;
        vec2 hit = vec2(1.0, 0.0);
        bool hit_solid = false;

        for (int i = 0; i < 64; i++) {
            vec3 p = eye + rd * t;
            hit = map_scene(p);
            if (hit.x / t < closest_ang) closest_ang = hit.x / t;
            if (hit.x < 0.002) { hit_solid = true; break; }
            t += hit.x;
            if (t > min(t_ocean + 0.05, MAX_DIST)) break;
        }

        vec3 col;
        if (hit_solid && t <= t_ocean + 0.02) {
            vec3 p = eye + rd * t;
            vec3 n = calc_normal(p);
            int mat = int(hit.y + 0.5);
            float spec_str = 0.0;
            vec3 pigment = surface_pigment(mat, p, n, spec_str);

            // Smooth diffuse -> cast cel shadow -> N-band crisp cel quantization!
            float ndotl = clamp(dot(n, sun_l), 0.0, 1.0);
            float vis = (ndotl > 0.02) ? cel_shadow(p + n * 0.015, sun_l) : 0.0;
            float lambert = ndotl * vis;
            float level = quantize_cel(lambert, bands);

            // Vibrant Wind Waker palette: cool azure-indigo sky shadow -> warm golden sunlit bands.
            vec3 shadow_col = pigment * vec3(0.36, 0.48, 0.76) + vec3(0.04, 0.08, 0.16);
            vec3 lit_col = pigment * vec3(1.12, 1.06, 0.90) + vec3(0.03, 0.03, 0.01);
            col = mix(shadow_col, lit_col, level);

            // Subtle warm sky-and-turquoise ocean bounce on downward-facing surfaces in shadow.
            float sea_bounce = clamp(-n.y * 0.6 + 0.25, 0.0, 1.0) * (1.0 - level);
            col += pigment * vec3(0.14, 0.42, 0.48) * sea_bounce * 0.55;

            // Crisp hard-edged white Wind Waker cel specular dot on glossy orbs!
            if (spec_str > 0.5 && level > 0.45) {
                vec3 hvec = normalize(sun_l - rd);
                float sp = dot(n, hvec);
                float sp_dot = smoothstep(0.954, 0.964, sp);
                col = mix(col, vec3(1.0, 0.99, 0.95), sp_dot * 0.92);
            }

            // Bright crisp Wind Waker rim light along the sun-facing grazing edge.
            float ndotv = clamp(dot(n, -rd), 0.0, 1.0);
            float rim_raw = pow(max(1.0 - ndotv, 0.0), 2.4) * (0.28 + 0.72 * smoothstep(-0.1, 0.55, dot(n, sun_l)));
            float rim_band = smoothstep(0.34, 0.39, rim_raw);
            col += vec3(0.34, 0.40, 0.38) * rim_band * (0.45 + 0.55 * level);

            // Clean crisp dark-navy cel silhouette rim.
            float sil = smoothstep(0.19, 0.11, ndotv);
            col = mix(col, col * vec3(0.28, 0.30, 0.44), sil * 0.78);
        } else if (rd.y < -0.001) {
            vec3 op = eye + rd * t_ocean;
            col = eval_ocean(op, rd, sun_l, now);
        } else {
            col = eval_sky(rd, sun_l, now);
        }

        col = clamp(col, 0.0, 1.0);
        col += (hash21(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { u_frame: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "cel-lighting" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(CEL_SHADER);
        built = true;
    }
    let angle = if hover { (px / 160.0 - 0.5) * PI } else { sin(time * 0.7) };
    let bands = number_control("bands", 3.0);

    fill_screen(effect, Numbers {
        float4 { time as f32, angle as f32, bands as f32, 0.0 },
    });
}
