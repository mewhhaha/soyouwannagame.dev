namespace waterline_crossing_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Call of Duty-style split-surface swimmer camera crossing the waterline, rendered at 960x600 on the GPU.
// Sunny tropical sky, volumetric cumulus clouds, palm island, wooden pier & sailboat above;
// turquoise caustic-lit sandy seabed, Snell's window, tropical fish & rising bubbles below;
// dynamic curved refractive water meniscus band & realistic glistening droplets running down the glass.

let LOOP = 13.0;
let LEAD = 1.2;

var manual = false;
var last_slider = 0.0;
var last_time = 0.0;
var was_below = false;
var emerge_t = -100.0;
var sub_t = -100.0;

fn wave_cpu(ru: f64, tm: f64) -> f64 {
    return 0.0022 * sin(ru * 0.09 + tm * 1.3) + 0.0012 * sin(ru * 0.23 - tm * 1.8 + 1.0);
}

let WATERLINE_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_cam;   // time, ch, roll, since_emerge
        vec4 u_ctl;   // since_dive, per_pixel, wet, centre_diff
    };

    const float S_RAY = 0.0165;
    const float K_LENS = 0.0016;
    const float PITCH = 0.27;
    const float BED = 2.5;
    const float SUNX = 0.30;
    const float SUNY = 0.34;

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

    float fbm(vec2 p) {
        float v = 0.0;
        float a = 0.5;
        mat2 m = mat2(0.8, 0.6, -0.6, 0.8);
        for (int i = 0; i < 4; i++) {
            v += a * vnoise(p);
            p = m * p * 2.02 + vec2(11.3, 4.7);
            a *= 0.5;
        }
        return v;
    }

    // Dynamic water surface height across the lens, in metres.
    float surf_wave(float ru, float tm) {
        return 0.0022 * sin(ru * 0.09 + tm * 1.3)
             + 0.0012 * sin(ru * 0.23 - tm * 1.8 + 1.0)
             + 0.00045 * sin(ru * 0.47 + tm * 2.6 - 0.5);
    }

    float island_h(float az) {
        float edge = smoothstep(0.12, 0.28, az) * (1.0 - smoothstep(1.10, 1.28, az));
        return edge * (0.072 + 0.036 * sin(az * 5.3 + 1.0) + 0.018 * sin(az * 14.0) + 0.012 * vnoise(vec2(az * 16.0, 2.0)));
    }

    // Tropical sky, fluffy clouds, blazing sun, palm island, wooden pier, and sailing boat.
    vec3 eval_sky(float az, float el0, float tm) {
        float el = max(el0, 0.0);
        float g = sqrt(clamp(el * 1.65, 0.0, 1.0));
        vec3 horizon_c = vec3(0.82, 0.93, 0.99);
        vec3 zenith_c = vec3(0.12, 0.44, 0.86);
        vec3 col = mix(horizon_c, zenith_c, g);

        // Fluffy shaded cumulus clouds drifting gently across the tropical sky.
        if (el > 0.04) {
            vec2 cuv = vec2(az * 2.4 - tm * 0.025, el * 7.5);
            float cn = fbm(cuv + vec2(0.0, 2.1));
            float cn2 = fbm(cuv * 1.8 + vec2(4.2, -1.3));
            float band = smoothstep(0.06, 0.22, el) * (1.0 - smoothstep(0.55, 0.88, el));
            float cloud = smoothstep(0.47, 0.72, cn * 0.72 + cn2 * 0.28) * band;
            // Lit bright white tops facing the sun, soft blue-lavender shaded bases.
            float c_lit = smoothstep(0.42, 0.74, cn + 0.14 * (el - 0.22));
            vec3 c_col = mix(vec3(0.76, 0.84, 0.92), vec3(1.0, 0.99, 0.96), c_lit);
            col = mix(col, c_col, cloud * 0.88);
        }

        // Warm tropical sun halo & bright incandescent solar disc.
        vec2 sd = vec2(az - SUNX, el - SUNY);
        float d2 = dot(sd, sd);
        float halo = 0.55 / (1.0 + d2 * 52.0) + 0.22 / (1.0 + d2 * 8.0);
        col += vec3(1.0, 0.86, 0.52) * halo;
        float disc = smoothstep(0.056, 0.042, sqrt(d2));
        col = mix(col, vec3(1.0, 0.99, 0.90), disc);

        // Horizon scenery: tropical palm island, wooden pier, and distant sailboat.
        if (el < 0.42) {
            float haze = 0.18;
            bool hit = false;
            vec3 obj = vec3(0.0);

            // Palm island on the right.
            if (az > 0.08) {
                float ih = island_h(az);
                if (el < ih) {
                    hit = true;
                    float fol = fbm(vec2(az * 48.0, el * 60.0));
                    obj = mix(vec3(0.08, 0.28, 0.15), vec3(0.18, 0.46, 0.20), fol);
                    // Sunlit ridge & golden sand beach along the waterline.
                    obj *= 0.82 + 0.32 * smoothstep(0.01, ih, el);
                    if (el < 0.012) {
                        obj = mix(vec3(0.86, 0.78, 0.56), obj, smoothstep(0.005, 0.012, el));
                    }
                }
                // Four graceful coconut palms with curving trunks & feathery fronds.
                for (int i = 0; i < 4; i++) {
                    float fi = float(i);
                    float pa = 0.34 + 0.20 * fi + 0.03 * sin(fi * 5.0);
                    float lean = (mod(fi, 2.0) < 0.5 ? -0.11 : 0.10) + 0.012 * sin(tm * 1.1 + fi * 1.7);
                    float base = island_h(pa) - 0.004;
                    float tall = 0.23 + 0.035 * mod(fi, 3.0);
                    float k = clamp((el - base) / tall, 0.0, 1.0);
                    float curve = lean * (k * k * 0.7 + k * 0.3) * tall;
                    float halfw = mix(0.011, 0.005, k);
                    if (el > base && el < base + tall && abs(az - pa - curve) < halfw) {
                        hit = true;
                        float ring = 0.82 + 0.18 * sin(k * 45.0);
                        obj = vec3(0.32, 0.22, 0.13) * ring;
                    }
                    // Arched palm fronds fanning from crown.
                    vec2 crown = vec2(pa + lean * tall, base + tall);
                    float fx = az - crown.x;
                    if (abs(fx) < 0.15) {
                        float sway = 0.005 * sin(tm * 1.7 + fi + fx * 12.0);
                        float a1 = crown.y + 0.042 - 2.1 * fx * fx + sway;
                        float a2 = crown.y + 0.068 - 4.8 * fx * fx + sway * 1.2;
                        float a3 = crown.y + 0.022 - 1.2 * fx * fx - sway * 0.8;
                        float leaf_n = 0.005 * sin(fx * 150.0);
                        bool in_frond = abs(el - a1 + leaf_n) < 0.014 * (1.0 - abs(fx) * 3.5)
                                     || abs(el - a2 + leaf_n) < 0.011 * (1.0 - abs(fx) * 4.5)
                                     || abs(el - a3 + leaf_n) < 0.010 * (1.0 - abs(fx) * 3.8);
                        if (in_frond && el > crown.y - 0.06) {
                            hit = true;
                            float sun_f = smoothstep(-0.04, 0.06, el - crown.y);
                            obj = mix(vec3(0.06, 0.30, 0.14), vec3(0.16, 0.52, 0.21), sun_f);
                        }
                    }
                }
            }

            // Weathered wooden pier on the left with pilings, planks & pier lantern.
            if (az < -0.18) {
                // Wooden pilings dipping into the water.
                float pf = fract((az + 1.4) * 7.5);
                if (el < 0.088 && pf < 0.18) {
                    hit = true;
                    float ps = smoothstep(0.0, 0.18, pf);
                    obj = vec3(0.22, 0.16, 0.11) * (0.72 + 0.45 * ps);
                }
                // Deck planks.
                if (el > 0.052 && el < 0.078) {
                    hit = true;
                    float plank = 0.5 + 0.5 * sin(az * 95.0);
                    obj = vec3(0.42 + 0.08 * plank, 0.30 + 0.06 * plank, 0.20);
                    if (el > 0.071) obj = vec3(0.66, 0.52, 0.36);
                }
                // Rail post & pier lantern at tip of pier.
                if (abs(az + 0.25) < 0.008 && el < 0.165) {
                    hit = true;
                    obj = vec3(0.22, 0.16, 0.12);
                }
                if (abs(az + 0.25) < 0.018 && el > 0.15 && el < 0.185) {
                    hit = true;
                    obj = vec3(1.0, 0.92, 0.58);
                }
            }

            // Crisp sailboat gently bobbing on the center horizon.
            float rock = 0.004 * sin(tm * 1.4);
            float ba = az + 0.01 + rock * el;
            if (el < 0.030 && abs(ba) < 0.072 + (el - 0.015) * 1.9) {
                hit = true;
                obj = (el < 0.012) ? vec3(0.76, 0.19, 0.17) : vec3(0.96, 0.95, 0.91);
            }
            if (abs(ba) < 0.0038 && el < 0.195) {
                hit = true;
                obj = vec3(0.30, 0.25, 0.21);
            }
            // Mainsail (right of mast) & jib sail (left of mast).
            float sa = ba - 0.005;
            if (sa > 0.0 && el > 0.032 && el < 0.185 && sa < 0.105 * (1.0 - (el - 0.032) / 0.155)) {
                hit = true;
                float billow = 0.90 + 0.10 * sin(sa * 42.0);
                obj = vec3(0.98, 0.96, 0.91) * billow;
            }
            float ja = -ba - 0.005;
            if (ja > 0.0 && el > 0.036 && el < 0.155 && ja < 0.055 * (1.0 - (el - 0.036) / 0.12)) {
                hit = true;
                obj = vec3(0.92, 0.92, 0.89);
            }

            if (hit) {
                col = mix(obj, col, haze);
            }
        }
        return col;
    }

    // Rippled sandy lagoon seabed with smooth mossy rocks and dancing Voronoi caustics.
    vec3 eval_bed(vec2 w, float t_dist, float tm) {
        float near_k = 1.0 / (1.0 + t_dist * 0.28);
        float rip = sin(w.y * 3.6 + sin(w.x * 1.35) * 1.65 + 0.5 * vnoise(w * 2.0));
        vec3 col = vec3(0.90, 0.80, 0.57) + vec3(0.07, 0.06, 0.05) * rip * near_k;

        // Smooth mossy rocks scattered on the sand.
        vec2 cid = floor(w / 1.7);
        float hc = hash12(cid + vec2(17.0, 131.0));
        if (hc > 0.48) {
            vec2 rc = (cid + 0.25 + 0.5 * vec2(hash11(hc * 91.0), hash11(hc * 53.0))) * 1.7;
            float rad = 0.28 + 0.52 * (hc - 0.48);
            vec2 dd = w - rc;
            float d = length(dd) / rad;
            if (d < 1.0) {
                float nz = sqrt(max(1.0 - d * d, 0.0));
                float shade = 0.45 + 0.55 * nz - 0.20 * dd.x / rad;
                float moss = hash11(hc * 7.3);
                float rtex = 0.85 + 0.30 * vnoise(w * 7.0);
                col = vec3(0.40 - 0.12 * moss, 0.44 + 0.05 * moss, 0.45 - 0.14 * moss) * shade * rtex;
            } else if (d < 1.32) {
                col *= mix(0.76, 1.0, smoothstep(1.0, 1.32, d));
            }
        }

        // Vivid animated underwater caustic web.
        float c1 = 1.0 - abs(sin(w.x * 2.2 + tm * 0.95 + sin(w.y * 1.8 + tm * 0.45) * 1.65));
        float c2 = 1.0 - abs(sin(w.y * 2.6 - tm * 0.78 + sin(w.x * 1.5 - tm * 0.52) * 1.60 + 0.9));
        float cau = (pow(max(c1, 0.0), 3.6) + pow(max(c2, 0.0), 3.6)) * 0.44 * near_k;
        return col + vec3(cau * 0.95, cau * 1.02, cau * 0.92);
    }

    // Underwater view: Beer-Lambert absorption, seabed caustics, Snell's window & godrays.
    vec3 eval_under(vec3 dir, float depth, float tm) {
        float hm = max(length(dir.xz), 0.0001);
        float az = dir.x / hm;
        float up = clamp(dir.y * 1.2 + 0.35, 0.0, 1.0);
        vec3 fog_c = vec3(0.02 + 0.13 * up, 0.29 + 0.31 * up, 0.39 + 0.26 * up);
        vec3 col = fog_c;

        if (dir.y < 0.0) {
            float t = (depth + BED) / max(-dir.y, 0.001);
            vec3 b = eval_bed(dir.xz * t, t, tm);
            vec3 trans = exp(-vec3(0.36, 0.17, 0.10) * t);
            col = mix(fog_c, b, trans);
        } else {
            // Surface seen from below: refracted sky inside Snell's window, total internal
            // reflection of the caustic-lit seabed outside!
            float wob = 0.028 * sin(dir.x * 26.0 + tm * 2.2) + 0.022 * sin(dir.z * 21.0 - tm * 1.7 + dir.x * 6.0);
            float dyp = clamp(dir.y + wob, 0.03, 1.0);
            float s2 = (1.0 - dyp * dyp) * 1.769; // (1.33)^2 = 1.769 (critical angle ~48.6 deg)

            // Total internal reflection of the seabed.
            float t = (BED + depth) / dyp;
            vec3 m = eval_bed(dir.xz * t, t, tm) * 0.84;
            vec3 trans = exp(-vec3(0.34, 0.16, 0.09) * t);
            vec3 refl = mix(fog_c, m, trans) + vec3(0.04, 0.09, 0.11) * clamp(dir.y * 9.0, 0.0, 1.0);
            col = refl;

            if (s2 < 1.0) {
                vec3 sk = eval_sky(az, sqrt(max(1.0 - s2, 0.0)), tm);
                float win = smoothstep(1.0, 0.84, s2);
                col = mix(col, sk * vec3(0.94, 1.0, 1.0), win);
                // Luminous silvery-cyan rim right at the edge of Snell's window.
                float rim = exp(-pow((s2 - 0.96) * 14.0, 2.0)) * 0.35;
                col += vec3(0.65, 0.98, 1.0) * rim;
            }
        }

        // Volumetric sunbeams filtering down through the lagoon surface.
        float sh1 = 0.5 + 0.5 * sin(az * 16.0 + dir.y * 5.5 + tm * 0.38);
        float sh2 = 0.5 + 0.5 * sin(az * 34.0 - dir.y * 3.0 - tm * 0.24);
        float shaft = sh1 * sh1 * sh2 * clamp(dir.y + 0.48, 0.0, 1.0) * 0.18;
        return col + vec3(0.55, 0.96, 0.90) * shaft;
    }

    // Above-water view: sky above horizon, Fresnel-reflective rippling sea below horizon.
    vec3 eval_above(vec3 dir, float height, float tm) {
        float hm = max(length(dir.xz), 0.0001);
        float az = dir.x / hm;
        if (dir.y >= 0.0) return eval_sky(az, dir.y, tm);

        float e = -dir.y;
        float q = (height + 0.05) / (e + 0.02);
        vec2 wp = dir.xz * q;
        float amp = clamp(e * 8.5, 0.0, 1.0) * 0.048;
        float rip = amp * (sin(wp.x * 7.2 + tm * 1.9) + sin(wp.y * 5.6 - tm * 1.45 + sin(wp.x * 3.1) * 1.45)
                         + 0.45 * sin(wp.x * 13.0 - wp.y * 9.0 + tm * 2.8));
        vec3 refl = eval_sky(az + rip * 0.35, abs(e + rip), tm);
        float f1 = clamp(1.0 - e, 0.0, 1.0);
        float fres = 0.03 + 0.97 * pow(f1, 5.0);

        // Rich tropical turquoise sea absorption color underneath Fresnel reflection.
        float mixe = clamp(e * 2.0, 0.0, 1.0);
        vec3 base_sea = vec3(0.04 + 0.07 * mixe, 0.44 + 0.14 * mixe, 0.52 + 0.06 * mixe);
        vec3 col = mix(base_sea, refl, fres);
        // Sparkling sunlit glitter along the sun azimuth!
        float sun_az = exp(-pow((az - SUNX) * 5.5, 2.0));
        float sparkle = pow(max(0.5 + 0.5 * sin(wp.x * 18.0 + wp.y * 12.0 - tm * 3.2), 0.0), 18.0);
        col += vec3(1.0, 0.96, 0.80) * sun_az * sparkle * 0.85 * (1.0 - smoothstep(0.35, 0.7, e));
        return col;
    }

    void main() {
        float tm = u_cam.x;
        float ch = u_cam.y;
        float roll = u_cam.z;
        float since = u_cam.w;

        float since_dive = u_ctl.x;
        bool per_pixel = u_ctl.y > 0.5;
        bool wet = u_ctl.z > 0.5;
        float centre_diff = u_ctl.w;

        vec2 p = uv * vec2(160.0, 100.0);
        float u = p.x - 80.0;
        float v = 50.0 - p.y;
        float cr = cos(roll);
        float sr = sin(roll);
        float cp = cos(PITCH);
        float sp = sin(PITCH);

        float ru = u * cr - v * sr;
        float rv = v * cr + u * sr;

        // Per-pixel intersection height against the rolling/waving waterline.
        float diff = ch + K_LENS * rv - surf_wave(ru, tm);
        float sd = per_pixel ? (diff / K_LENS) : (centre_diff < 0.0 ? -100.0 : 100.0);
        bool below = sd < 0.0;

        // Wet lens optical distortion: curved meniscus refraction, draining water film & 22 glass droplets.
        vec2 eu_ev = vec2(0.0);
        float shine = 0.0;
        float dark = 1.0;

        if (wet && per_pixel && abs(sd) < 15.0) {
            // Refractive meniscus pulls the image gently across the liquid boundary.
            eu_ev.y += 2.35 * sd / (1.0 + sd * sd * 0.19);
        }

        bool wet_on = wet && since < 2.2;
        if (wet_on && !below) {
            float tc = 0.65 + 1.05 * (p.y / 100.0);
            float film = clamp((tc - since) / 0.55, 0.0, 1.0);
            if (film > 0.0) {
                eu_ev.x += film * 2.1 * sin(p.y * 0.30 + tm * 6.8 + p.x * 0.045);
                eu_ev.y += film * 1.5 * sin(p.x * 0.24 - tm * 5.8 + p.y * 0.11);
                shine += film * 0.055;
            }

            // 22 glistening teardrop glass water droplets running down the lens!
            for (int i = 0; i < 22; i++) {
                float fi = float(i);
                float ts = since - 0.52 * hash11(fi * 3.7 + 0.3);
                float life = 1.05 + 0.72 * hash11(fi * 9.1 + 1.1);
                if (ts > 0.0 && ts < life) {
                    float dx_pos = 5.0 + 150.0 * hash11(fi * 1.9 + 0.5);
                    float y0 = 3.0 + 64.0 * hash11(fi * 5.3 + 0.7);
                    float dy_pos = y0 + 6.5 * ts + 36.0 * ts * ts;
                    float grow = smoothstep(0.0, 0.16, ts);
                    float fade = smoothstep(life, life - 0.32, ts);
                    float r = (1.65 + 2.35 * hash11(fi * 7.7 + 0.2)) * grow * fade;
                    vec2 dd = p - vec2(dx_pos, dy_pos);
                    if (abs(dd.x) < r + 1.0 && dd.y < r * 1.4 && dd.y > y0 - dy_pos - 1.0) {
                        // Teardrop profile: slightly narrower top, plump rounded bottom.
                        float rx = r * (0.76 + 0.12 * clamp(dd.y / max(r, 0.1), -1.0, 1.0));
                        float ry = r * 1.24;
                        float q = (dd.x / rx) * (dd.x / rx) + (dd.y / ry) * (dd.y / ry);
                        if (q < 1.0) {
                            // Inside a droplet: magnified, inverted refraction + glossy rim + bright sun glint.
                            float dome = sqrt(max(1.0 - q, 0.0));
                            eu_ev.x -= dd.x * 1.85;
                            eu_ev.y += dd.y * 1.85;
                            dark *= mix(0.76, 1.0, smoothstep(0.98, 0.58, q));
                            // Upper-left crisp specular glint & soft bottom caustic crescent.
                            vec2 g_off = (dd + vec2(r * 0.24, r * 0.34)) / (r * 0.35);
                            shine += exp(-dot(g_off, g_off) * 1.4) * 0.62 * dome;
                            shine += smoothstep(0.45, 0.92, q) * clamp(dd.y / max(ry, 0.1), 0.0, 1.0) * 0.28;
                        } else if (dd.y < 0.0 && dd.y > y0 - dy_pos && abs(dd.x) < 0.75) {
                            // Thin glistening wet trail behind the sliding droplet.
                            float tw = 1.0 - smoothstep(0.2, 0.75, abs(dd.x));
                            eu_ev.x += dd.x * 1.1 * tw;
                            shine += 0.07 * tw * fade;
                        }
                    }
                }
            }
        }

        float su = u + eu_ev.x;
        float sv = v + eu_ev.y;
        float ru2 = su * cr - sv * sr;
        float rv2 = sv * cr + su * sr;

        // Primary view ray through lens pixel.
        float rx = ru2 * S_RAY;
        float uc = rv2 * S_RAY;
        vec3 dir = normalize(vec3(rx, uc * cp + sp, cp - uc * sp));

        vec3 col;
        if (below) {
            // Underwater gentle refraction wobble.
            dir.x += 0.011 * sin(rv2 * 0.34 + tm * 2.6);
            dir.y += 0.009 * sin(ru2 * 0.29 + tm * 2.1);
            dir = normalize(dir);
            float depth = per_pixel ? max(-diff, 0.0) : max(-centre_diff, 0.0);
            col = eval_under(dir, depth, tm);

            // 6 vibrant tropical reef fish swimming gracefully through the lagoon.
            for (int i = 0; i < 6; i++) {
                float fi = float(i);
                float ang = tm * (0.16 + 0.03 * fi) + fi * 2.1;
                float fx = 2.8 * sin(ang) + 0.4 * fi - 1.0;
                float fz = 3.0 + 0.9 * fi + 1.0 * sin(fi * 3.0);
                float fy = -0.5 - 0.17 * fi + 0.12 * sin(tm * 0.8 + fi) - ch;
                float fc = fz * cp + fy * sp;
                float fuc = fy * cp - fz * sp;
                float fu = fx / (fc * S_RAY);
                float fv = fuc / (fc * S_RAY);
                float flen = (0.85 + 0.20 * mod(fi, 3.0)) / (fc * S_RAY);
                float fdir = (cos(ang) > 0.0) ? 1.0 : -1.0;
                float ftrans = 1.0 / (1.0 + 0.11 * fz);

                vec2 fd = vec2((ru2 - fu) * fdir, rv2 - fv);
                if (abs(fd.y) < flen * 0.34 && abs(fd.x) < flen * 0.82) {
                    float body_d = length(vec2(fd.x / (flen * 0.50), fd.y / (flen * 0.20))) - 1.0;
                    float tail_w = clamp((-fd.x - flen * 0.38) / (flen * 0.36), 0.0, 1.0);
                    float tail_h = flen * (0.045 + tail_w * 0.175);
                    float tail_wag = flen * 0.06 * tail_w * sin(tm * 9.5 + fi);
                    float tail_d = (fd.x < -flen * 0.36 && fd.x > -flen * 0.76) ? (abs(fd.y - tail_wag) - tail_h) : 10.0;
                    float cov = 1.0 - smoothstep(-0.08, 0.08, min(body_d * flen * 0.22, tail_d));
                    if (cov > 0.01) {
                        vec3 fcol = vec3(1.0, 0.54, 0.15);
                        if (mod(fi, 3.0) > 0.5 && mod(fi, 3.0) < 1.5) fcol = vec3(0.98, 0.86, 0.24);
                        if (mod(fi, 3.0) > 1.5) fcol = vec3(0.56, 0.80, 0.94);
                        float shade = 1.0 - 0.32 * clamp(-fd.y / (flen * 0.20), 0.0, 1.0);
                        // Tropical body stripe & dark crisp eye.
                        float stripe = 1.0 - smoothstep(flen * 0.03, flen * 0.06, abs(fd.x - flen * 0.08));
                        fcol = mix(fcol, fcol * 0.38, stripe);
                        float eye = 1.0 - smoothstep(flen * 0.028, flen * 0.042, length(fd - vec2(flen * 0.31, flen * 0.04)));
                        fcol = mix(fcol, vec3(0.05, 0.05, 0.08), eye);
                        col = mix(col, fcol * shade, cov * ftrans);
                    }
                }
            }
        } else {
            float height = per_pixel ? max(diff, 0.02) : max(centre_diff, 0.02);
            col = eval_above(dir, height, tm);
        }

        // Dynamic curved glossy meniscus right along the lens waterline!
        if (wet && per_pixel) {
            float s2 = (sd + 0.65) / 1.05;
            float band = 1.0 / (1.0 + s2 * s2);
            float core_glint = exp(-pow((sd + 0.55) / 0.55, 2.0));
            shine += 0.58 * band + 0.32 * core_glint;
            // Subtle dark total-internal-reflection lip just underneath the curved meniscus.
            float lip_dark = exp(-pow((sd + 2.3) / 0.95, 2.0));
            dark *= (1.0 - 0.26 * lip_dark);
        }

        col = col * dark + (1.0 - col * dark) * vec3(0.88, 0.98, 1.0) * clamp(shine, 0.0, 0.95);

        // Burst of 28 glossy rising bubbles rushing upward across the submerged glass after diving!
        if (wet && below && since_dive < 2.4) {
            for (int i = 0; i < 28; i++) {
                float fi = float(i);
                float ts = since_dive - 0.48 * hash11(fi * 2.3 + 0.1);
                if (ts > 0.0) {
                    float rad = 0.85 + 2.15 * hash11(fi * 6.1 + 0.4);
                    float by = 107.0 - ts * (52.0 + 46.0 * hash11(fi * 4.7 + 0.2));
                    float bx = 7.0 + 146.0 * hash11(fi * 8.3 + 0.6) + 3.0 * sin(by * 0.12 + fi);
                    vec2 bd = p - vec2(bx, by);
                    float d = length(bd) / rad;
                    if (d < 1.15) {
                        float rim = smoothstep(1.08, 0.78, d) * (0.14 + 0.46 * pow(min(d, 1.0), 3.2));
                        float gl = smoothstep(0.42, 0.06, length((bd + vec2(rad * 0.28, rad * 0.28)) / rad)) * 0.82;
                        float fade = clamp(1.0 - (since_dive - 1.6) / 0.8, 0.0, 1.0);
                        float lift = clamp((rim + gl) * fade, 0.0, 0.92);
                        col = mix(col, vec3(0.92, 0.99, 1.0), lift);
                    }
                }
            }
        }

        // Clean anti-banding dither.
        col += (hash12(gl_FragCoord.xy + 5.7) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_cam: float4,
    u_ctl: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

export "waterline-crossing" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(WATERLINE_FS);
        built = true;
    }

    let slider = number_control("height", 0.0);
    let per_pixel = toggle("pixel");
    let wet = toggle("wet");
    if slider != last_slider && time > 0.2 { manual = true; }
    last_slider = slider;

    // Camera height and roll: bobbing by itself, or from the slider, or from the pointer.
    let ph = 6.2831853 * (time + LEAD) / LOOP;
    let s = sin(ph);
    var ch = 0.2 * s * (0.4 + 0.6 * abs(s));
    var roll = 0.07 * sin(time * 0.45 + 1.0);
    let auto = !manual && !hover;
    if hover {
        ch = (50.0 - py) / 50.0 * 0.12;
        roll = (px - 80.0) / 80.0 * 0.3;
    } else if manual {
        ch = slider * 0.2;
    }

    let centre_diff = ch - wave_cpu(0.0, time);
    let below_now = centre_diff < 0.0;
    if time < last_time - 0.001 {
        emerge_t = -100.0;
        sub_t = -100.0;
    } else if was_below && !below_now {
        emerge_t = time;
    } else if !was_below && below_now {
        sub_t = time;
    }
    if auto {
        emerge_t = time - (time + LEAD) % LOOP;
        sub_t = time - (time + LEAD + LOOP * 0.5) % LOOP;
    }
    was_below = below_now;
    last_time = time;
    let since = time - emerge_t;
    let since_dive = time - sub_t;

    fill_screen(effect, Numbers {
        float4 { time as f32, ch as f32, roll as f32, since as f32 },
        float4 {
            since_dive as f32,
            if per_pixel { 1.0 } else { 0.0 },
            if wet { 1.0 } else { 0.0 },
            centre_diff as f32,
        },
    });
}
