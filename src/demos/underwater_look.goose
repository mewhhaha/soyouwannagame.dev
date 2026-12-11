namespace underwater_look_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Sub Culture-style atmospheric underwater world rendered at 960x600 on the GPU,
// with crisp sprites/submarine.webp drawn cleanly on top and a volumetric searchlight cone.
// Wavelength-dependent color absorption (red -> green -> blue), shimmering surface waves,
// dancing volumetric sunbeams, animated seabed caustics, swaying kelp & colorful corals,
// sunken wreck & distant abyssal tower landmark, drifting marine snow, and rising bubbles.

let SPEED = 32.0;
let SPAN = 700.0;
let TURN = 2.0 * PI / SPAN;

fn seabed_h(u: f64, phase: f64) -> f64 {
    let a = u * TURN + phase;
    return 30.0 + 70.0 * (1.0 - cos(a)) + 4.0 * sin(a * 5.0 + 1.3) + 2.0 * sin(a * 13.0 + 0.4);
}

let OCEAN_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;   // time, camx, depth, clarity
        vec4 u_lamp;   // lamp_x, lamp_y, aim_x, aim_y
        vec4 u_flags;  // colour, lamp_on, snow, light
        vec4 u_sub;    // sub_x, sub_y, 0, 0
    };

    const float SPAN = 700.0;
    const float TURN = 6.283185307 / 700.0;
    const float WRECK_AT = 589.0;
    const float TOWER_AT = 440.0;

    const vec3 LIGHT_LOSS = vec3(0.030, 0.020, 0.015);
    const vec3 FOG_LOSS = vec3(0.060, 0.026, 0.012);
    const vec3 WATER_SURF = vec3(0.10, 0.64, 0.70);
    const vec3 LAMP_COL = vec3(1.0, 0.93, 0.78);
    const vec3 FLAT_TINT = vec3(0.42, 0.70, 0.95);

    float hash11(float p) {
        p = fract(p * 0.1031);
        p *= p + 33.33;
        p *= p + p;
        return fract(p);
    }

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

    float seabed(float u, float phase) {
        float a = u * TURN + phase;
        return 30.0 + 70.0 * (1.0 - cos(a)) + 4.0 * sin(a * 5.0 + 1.3) + 2.0 * sin(a * 13.0 + 0.4);
    }

    vec3 sun_at(float h) {
        return exp(-LIGHT_LOSS * max(h, 0.0));
    }

    // Volumetric headlamp cone originating from the submarine's nose.
    float lamp_cone(vec2 p, vec2 lpos, vec2 ldir, bool on) {
        if (!on) return 0.0;
        vec2 v = p - lpos;
        float along = dot(v, ldir);
        if (along <= 0.0 || along > 88.0) return 0.0;
        float perp = abs(v.y * ldir.x - v.x * ldir.y);
        float w = 2.0 + 0.27 * along;
        float edge = smoothstep(w, w * 0.42, perp);
        float r = 1.0 - along / 88.0;
        return edge * r * r;
    }

    // Sunken ship wreck in local units (1 hull, 2 cabin, 3 porthole, 4 mast, 0 none).
    int wreck_part(float lx0, float ly0) {
        float lx = lx0 * 0.7;
        float ly = ly0 * 0.7;
        float a = lx * 0.99 + ly * 0.14;
        float b = ly * 0.99 - lx * 0.14 + 4.0;
        float top = 13.0 + max(0.0, a - 24.0) * 0.5;
        float bot = max(0.0, abs(a) - 30.0) * 0.6;
        if (a > 17.0 && a < 20.0 && b > 13.0 && b < 46.0) return 4;
        if (a > 10.0 && a < 27.0 && abs(b - 36.0) < 1.2) return 4; // crossbeam yardarm
        if (a > -26.0 && a < -8.0 && b > 13.0 && b < 22.0 - max(0.0, a + 14.0) * 0.4) return 2;
        if (a > -20.0 && a < -15.0 && b > 22.0 && b < 32.0) return 2;
        if (abs(a) < 36.0 && b > bot && b < top) {
            if (a > -3.0 && a < 7.0 && b > 7.0) return 0; // hull breach
            if (b > 6.0 && b < 9.0 && mod(a + 40.0, 9.0) < 2.4 && (a < -6.0 || a > 9.0)) return 3;
            return 1;
        }
        return 0;
    }

    // Distant colossal offshore abyssal platform landmark.
    bool tower_hit(float lx, float h) {
        float w = abs(lx);
        if (h > 22.0 && h < 44.0 && w < 120.0) return true;
        if (h >= 44.0 && ((w > 88.0 && w < 108.0) || w < 10.0)) return true;
        if (h > 2.0 && h <= 22.0 && w < 4.0 + 22.0 * (h - 2.0) / 20.0) return true;
        return false;
    }

    // Swaying underwater kelp fronds attached to the seabed.
    float kelp_mask(float u, float y, float fy, float sc, float t, float seed) {
        float spacing = 9.5;
        float cid = floor(u / spacing);
        float kh = hash11(cid * 5.7 + seed);
        if (kh < 0.48) return 0.0;
        float cx = (cid + 0.5 + (hash11(cid * 2.3 + seed) - 0.5) * 0.4) * spacing;
        float tall = (11.0 + 18.0 * hash11(cid * 8.1 + seed)) * sc;
        float dy = fy - y;
        if (dy < 0.0 || dy > tall) return 0.0;
        float frac = dy / max(tall, 1.0);
        float sway = (2.2 * sin(t * 1.35 + cid * 1.7 + frac * 3.4) + 1.0 * sin(t * 2.3 + frac * 6.0)) * frac * frac;
        float stem_x = cx + sway / max(sc, 0.2);
        float dx = abs(u - stem_x) * sc;
        // Wavy leaf blades sticking out along the kelp stalk.
        float leaf = 0.65 + 0.75 * abs(sin(dy * 0.65 + cid));
        float blade_w = (1.15 - 0.55 * frac) * leaf * sc;
        return smoothstep(blade_w + 0.3, blade_w - 0.2, dx);
    }

    // Vivid coral cluster palette (bursts red/amber/gold inside the headlamp beam!).
    vec3 coral_palette(float pick) {
        if (pick > 0.88) return vec3(0.24, 0.70, 0.38);
        if (pick > 0.75) return vec3(0.60, 0.28, 0.74);
        if (pick > 0.60) return vec3(0.92, 0.35, 0.60);
        if (pick > 0.40) return vec3(0.96, 0.46, 0.16);
        if (pick > 0.20) return vec3(0.96, 0.80, 0.20);
        return vec3(0.92, 0.20, 0.24);
    }

    void main() {
        float t = u_time.x;
        float camx = u_time.y;
        float depth = u_time.z;
        float clarity = u_time.w;

        vec2 lpos = u_lamp.xy;
        vec2 ldir = u_lamp.zw;
        bool colour_on = u_flags.x > 0.5;
        bool lamp_on = u_flags.y > 0.5;
        bool snow_on = u_flags.z > 0.5;
        bool light_on = u_flags.w > 0.5;
        vec2 sub_p = u_sub.xy;

        vec2 p = uv * vec2(160.0, 100.0);
        float hb = depth + (p.y - 50.0);

        // Background water color at this row.
        vec3 water_bg = colour_on ? (WATER_SURF * sun_at(hb)) : vec3(0.12, 0.39, 0.67);
        // Subtle volumetric depth gradient and organic water haze.
        water_bg *= 0.94 + 0.10 * vnoise(vec2(p.x * 0.03 + camx * 0.008, p.y * 0.04));

        // Slanted volumetric sunbeams / godrays from the surface.
        float ray_val = 0.0;
        if (light_on) {
            float s_coord = p.x + p.y * 0.42 + camx * 0.5;
            float b1 = 0.5 + 0.5 * sin(s_coord * 0.092 + 1.55 * sin(s_coord * 0.022 + t * 0.25));
            float b2 = 0.5 + 0.5 * sin(s_coord * 0.21 - t * 0.42);
            float ray_atten = exp(-0.034 * max(hb, 0.0));
            ray_val = b1 * b1 * (0.62 + 0.38 * b2) * ray_atten;
        }
        vec3 ray_col = colour_on ? vec3(0.18, 0.44, 0.42) : vec3(0.18, 0.38, 0.50);

        // 1. Evaluate 3 parallax underwater terrain/coral/kelp/landmark layers (far -> mid -> near).
        const float SC[3] = float[3](0.22, 0.50, 1.00);
        const float DIST[3] = float[3](95.0, 40.0, 13.0);
        const float PH[3] = float[3](2.1, 1.0, 0.0);
        const float DEEP[3] = float[3](70.0, 22.0, 0.0);
        const float LREACH[3] = float[3](0.0, 0.60, 1.00);

        int hit_lay = -1;
        vec3 alb = vec3(0.0);
        bool hit_ground = false;
        float hit_h = hb;
        float hit_sc = 1.0;
        float hit_dist = 13.0;
        float hit_lreach = 1.0;

        float base1 = seabed(WRECK_AT, PH[1]) + DEEP[1];

        for (int l = 0; l < 3; l++) {
            float sc = SC[l];
            float u = camx + (p.x - 70.0) / sc;
            float f = seabed(u, PH[l]) + DEEP[l];
            float at = (l == 1) ? WRECK_AT : TOWER_AT;
            float d = u - at;
            d -= SPAN * floor(d / SPAN + 0.5);
            if (l == 1) {
                f += (base1 - f) * (1.0 - smoothstep(30.0, 55.0, abs(d)));
            }
            float fy = 50.0 + (f - depth) * sc;
            float h = depth + (p.y - 50.0) / sc;

            // Ground terrain (sandy-rocky ocean floor with ridge shading).
            if (p.y >= fy) {
                hit_lay = l;
                hit_ground = true;
                hit_h = h;
                hit_sc = sc;
                hit_dist = DIST[l];
                hit_lreach = LREACH[l];
                float rim = smoothstep(2.2, 0.0, p.y - fy) * 0.24;
                float rock_n = 0.84 + 0.28 * vnoise(vec2(u * 0.24, h * 0.26));
                float slope_k = clamp(1.0 - 0.018 * (p.y - fy), 0.52, 1.0) * (1.0 + rim) * rock_n;
                if (l == 2) alb = vec3(0.80, 0.71, 0.52) * slope_k;
                else if (l == 1) alb = vec3(0.58, 0.50, 0.42) * slope_k;
                else alb = vec3(0.38, 0.39, 0.45) * slope_k;
                continue;
            }

            // Corals & swaying kelp on mid and near layers.
            if (l > 0) {
                float csize = (l == 2) ? 8.0 : 11.0;
                float cell = floor(u / csize);
                float fx = fract(u / csize);
                float kind = hash11(cell * 1.7 + float(l) * 31.0);
                bool coral_hit = false;
                if (kind < 0.74 && !(l == 1 && abs(d) < 60.0)) {
                    float tall = 4.5 + 12.5 * hash11(cell * 2.3 + float(l));
                    float shape = sqrt(max(0.0, 1.0 - (2.0 * fx - 1.0) * (2.0 * fx - 1.0)));
                    float rise = tall;
                    if (kind < 0.30) {
                        // Branching coral spires.
                        float fork = 0.8 + 0.25 * sin(fx * 18.0 + cell);
                        shape = max(0.0, 1.0 - abs(2.0 * fx - 1.0) * 1.08) * fork;
                        rise = tall * 1.55;
                    }
                    float top_y = fy - rise * shape * sc;
                    if (p.y >= top_y) {
                        hit_lay = l;
                        hit_ground = true;
                        hit_h = h;
                        hit_sc = sc;
                        hit_dist = DIST[l];
                        hit_lreach = LREACH[l];
                        float pick = hash11(cell * 3.1 + 7.0);
                        float c_tex = 0.86 + 0.24 * vnoise(vec2(u * 0.7, p.y * 0.7));
                        float c_rim = 1.0 + 0.22 * smoothstep(2.0, 0.0, p.y - top_y);
                        alb = coral_palette(pick) * c_tex * c_rim;
                        coral_hit = true;
                    }
                }
                if (!coral_hit && !(l == 1 && abs(d) < 55.0)) {
                    float km = kelp_mask(u, p.y, fy, sc, t, float(l) * 19.0);
                    if (km > 0.45) {
                        hit_lay = l;
                        hit_ground = false;
                        hit_h = h;
                        hit_sc = sc;
                        hit_dist = DIST[l];
                        hit_lreach = LREACH[l];
                        float k_grad = clamp((fy - p.y) / (20.0 * sc), 0.0, 1.0);
                        alb = mix(vec3(0.10, 0.32, 0.16), vec3(0.24, 0.62, 0.28), k_grad);
                        continue;
                    }
                }
                if (coral_hit) continue;
            }

            // Sunken shipwreck on layer 1.
            if (l == 1) {
                int part = wreck_part(d, base1 - h);
                if (part > 0) {
                    hit_lay = 1;
                    hit_ground = false;
                    hit_h = h;
                    hit_sc = sc;
                    hit_dist = DIST[1];
                    hit_lreach = LREACH[1];
                    float w_gr = 0.85 + 0.28 * vnoise(vec2(d * 0.35, h * 0.35));
                    if (part == 1) alb = vec3(0.54, 0.32, 0.21) * w_gr;
                    else if (part == 2) alb = vec3(0.45, 0.41, 0.37) * w_gr;
                    else if (part == 3) alb = vec3(0.06, 0.08, 0.11);
                    else alb = vec3(0.34, 0.28, 0.24) * w_gr;
                    continue;
                }
            }

            // Colossal sunken offshore platform landmark on layer 0.
            if (l == 0 && tower_hit(d, h)) {
                hit_lay = 0;
                hit_ground = false;
                hit_h = h;
                hit_sc = sc;
                hit_dist = DIST[0];
                hit_lreach = LREACH[0];
                alb = vec3(0.27, 0.26, 0.30) * (0.85 + 0.25 * vnoise(vec2(d * 0.12, h * 0.15)));
            }
        }

        // 2. Shade hit surface or open water + shimmering surface ceiling overhead.
        float l_cone = lamp_cone(p, lpos, ldir, lamp_on);
        float vol_beam = l_cone * (0.14 + 0.36 * clamp(hb / 75.0, 0.0, 1.0));
        vec3 col;

        if (hit_lay < 0) {
            col = water_bg;
            if (hb < 0.0) {
                // Underside of the shimmering ocean surface overhead.
                float wave1 = sin(p.y * 0.85 + sin(p.x * 0.12 + camx * 0.10 + t * 0.9) * 1.45 + t * 1.1);
                float wave2 = sin(p.x * 0.22 - p.y * 0.55 - t * 1.4);
                float w_pat = 0.5 + 0.35 * wave1 + 0.15 * wave2;
                float spark = pow(max(w_pat, 0.0), 3.0);
                vec3 surf_c = vec3(0.45, 0.80, 0.86) + vec3(0.38, 0.24, 0.18) * w_pat + vec3(0.28, 0.32, 0.28) * spark;
                if (!colour_on) surf_c *= 0.82;
                col = mix(water_bg, surf_c, smoothstep(0.0, -4.5, hb));
            } else {
                // Volumetric searchlight dust haze & surface godrays in open water.
                float beam_dust = 0.85 + 0.30 * vnoise(vec2(p.x * 0.12 + camx * 0.05, p.y * 0.12 - t * 0.2));
                col += vol_beam * beam_dust * vec3(0.62, 0.84, 1.0) + ray_val * ray_col;
            }
        } else {
            vec3 sun_c = colour_on ? (sun_at(hit_h) * 2.05) : (FLAT_TINT * 1.32);
            vec3 trans = colour_on ? exp(-FOG_LOSS * (hit_dist / max(clarity, 0.1))) : vec3(1.0);
            float lit_lamp = l_cone * hit_lreach;

            // Animated dancing seabed caustics!
            float shimmer = 0.0;
            if (hit_ground && light_on) {
                float cu = p.x + camx * hit_sc;
                float cv = p.y + depth * hit_sc;
                float ca = 1.0 - abs(sin(cu * 0.44 + 1.4 * sin(cv * 0.31 + t * 0.85) + t * 1.1));
                float cb = 1.0 - abs(sin(cv * 0.50 + 1.3 * sin(cu * 0.27 - t * 0.72) - t * 0.92 + 1.0));
                shimmer = smoothstep(0.36, 0.94, ca * cb);
            }
            float boost = 1.0 + 2.6 * shimmer;
            vec3 direct = alb * (sun_c * boost + lit_lamp * LAMP_COL * 2.55);
            col = direct * trans + water_bg * (1.0 - trans)
                + (ray_val * ray_col + vol_beam * 0.65 * vec3(0.62, 0.84, 1.0)) * (1.0 - trans);
        }

        // 3. Multi-layer parallax marine snow (drifts opposite the sub's velocity!).
        if (snow_on) {
            const float SPD[3] = float[3](1.60, 0.95, 0.50);
            const float CELL[3] = float[3](22.0, 15.0, 11.0);
            const float DIST_S[3] = float[3](5.0, 16.0, 40.0);
            const float ALP[3] = float[3](0.92, 0.68, 0.42);
            const float LR_S[3] = float[3](1.0, 0.80, 0.50);

            vec3 sun_near = colour_on ? (sun_at(hb) * 1.9) : (FLAT_TINT * 1.25);

            for (int lay = 0; lay < 3; lay++) {
                float sp = SPD[lay];
                float cs = CELL[lay];
                vec2 mp = vec2(p.x + camx * sp, p.y - t * 1.5 * sp + depth * sp * 0.6);
                vec2 cid = floor(mp / cs);
                vec2 loc = fract(mp / cs) * cs;
                float h1 = hash12(cid + float(lay) * 37.3);
                if (h1 > 0.38) {
                    vec2 ctr = vec2(hash12(cid + 11.7), hash12(cid + 23.1)) * (cs - 3.0) + 1.5;
                    ctr.x += sin(t * 0.7 + h1 * 19.0) * 1.1;
                    float r = (lay == 0) ? (0.48 + 0.35 * h1) : (0.28 + 0.24 * h1);
                    float d_m = length(loc - ctr);
                    float speck = smoothstep(r * 1.8, r * 0.15, d_m);
                    if (speck > 0.005) {
                        vec3 tr_s = colour_on ? exp(-FOG_LOSS * (DIST_S[lay] / max(clarity, 0.1))) : vec3(1.0);
                        vec3 sc = ALP[lay] * (sun_near + l_cone * LR_S[lay] * LAMP_COL * 1.85) * tr_s;
                        col += sc * speck * 0.72;
                    }
                }
            }
        }

        // 4. Glossy translucent bubbles streaming gently upward from the submarine's propeller!
        for (int b = 0; b < 10; b++) {
            float fb = float(b);
            float age = fract(t * 0.58 + fb * 0.137 + hash11(fb * 7.1) * 0.4);
            float bx = sub_p.x - 13.0 - age * 28.0 + 1.4 * sin(t * 4.0 + fb * 2.1);
            float by = sub_p.y + 0.5 - age * 26.0 + 0.9 * cos(fb * 3.7);
            float br = (0.42 + 0.58 * hash11(fb * 5.3)) * (0.65 + 0.6 * age);
            vec2 bd = p - vec2(bx, by);
            float bdist = length(bd);
            if (bdist < br * 1.4) {
                float fade = smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.75, 1.0, age));
                float rim = smoothstep(br * 1.15, br * 0.75, bdist) * smoothstep(br * 0.35, br * 0.88, bdist);
                float spec = smoothstep(br * 0.42, br * 0.05, length(bd - vec2(-br * 0.3, -br * 0.32)));
                vec3 b_tint = colour_on ? (sun_at(hb) * 0.6 + vec3(0.28, 0.46, 0.54)) : vec3(0.65, 0.85, 0.98);
                col += (b_tint * rim * 0.55 + vec3(0.95, 1.0, 1.0) * spec * 0.85) * fade;
            }
        }

        // Soft underwater vignette & filmic finish.
        vec2 vp = (p - vec2(80.0, 50.0)) / vec2(96.0, 68.0);
        float vig = clamp(1.08 - 0.34 * dot(vp, vp), 0.45, 1.0);
        col *= vig;
        col = col / (1.0 + 0.16 * col);
        col += (hash12(gl_FragCoord.xy + 19.1) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_time: float4,
    u_lamp: float4,
    u_flags: float4,
    u_sub: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

export "underwater-look" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(OCEAN_FS);
        built = true;
    }

    let colour = toggle("colour");
    let lamp_on = toggle("lamp");
    let drift = toggle("snow");
    let light = toggle("light");
    let clarity = number_control("clarity", 1.0);

    let camx = time * SPEED;
    let depth = 14.0 + 0.6 * (seabed_h(camx, 0.0) - 30.0);
    let bob = sin(time * 1.3) * 0.85;
    let sub_x = 62.0;
    let sub_y = 50.0 + bob;

    // Headlamp sits on the submarine's glass nose; sweeps slowly or tracks the pointer.
    let lamp_x = sub_x + 11.4;
    let lamp_y = sub_y + 1.4;
    var aim_x = cos(0.42 + 0.30 * sin(time * 0.5));
    var aim_y = sin(0.42 + 0.30 * sin(time * 0.5));
    if hover {
        let ax = px - lamp_x;
        let ay = py - lamp_y;
        let len = hypot(ax, ay);
        if len > 4.0 {
            aim_x = ax / len;
            aim_y = ay / len;
        }
    }

    fill_screen(effect, Numbers {
        float4 { time as f32, camx as f32, depth as f32, clarity as f32 },
        float4 { lamp_x as f32, lamp_y as f32, aim_x as f32, aim_y as f32 },
        float4 {
            if colour { 1.0 } else { 0.0 },
            if lamp_on { 1.0 } else { 0.0 },
            if drift { 1.0 } else { 0.0 },
            if light { 1.0 } else { 0.0 },
        },
        float4 { sub_x as f32, sub_y as f32, 0.0, 0.0 },
    });

    // Crisp explorer submarine sprite drawn cleanly on top of the 960x600 GPU underwater world (aspect 2.0211)!
    draw_image("sprites/submarine.webp", sub_x - 15.5, sub_y - 7.7, 31.0, 15.3);

    // Subtle glowing warm searchlight flare right on the submarine's nose when lamp is on.
    if lamp_on {
        let deep_k = clamp(depth / 95.0, 0.0, 1.0);
        additive(true);
        opacity(0.45 + 0.35 * deep_k);
        glow(lamp_x, lamp_y, 5.5, 255, 240, 195);
        opacity(0.18 + 0.16 * deep_k);
        glow(lamp_x + aim_x * 6.0, lamp_y + aim_y * 6.0, 11.0, 180, 235, 255);
        opacity(1.0);
        additive(false);
    }
}
