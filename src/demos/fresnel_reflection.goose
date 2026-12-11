namespace fresnel_reflection_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Raytraced glossy ceramic, obsidian, and lacquered spheres resting on a warm polished walnut
// studio table, reflecting a sunlit mullioned studio window via Schlick's Fresnel approximation.
// At low face-on reflectance (0.04), the center shows deep glaze while the grazing rim flashes
// like a mirror; raising reflectance turns the entire surface chrome-like.

let FRESNEL_SHADER = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_frame;  // time, reflectance, window_x, 0
    };

    const float INF = 1e6;

    // Three glossy spheres resting directly on the y = 0 studio table.
    const vec4 SP0 = vec4(-0.56, 0.86,  0.04, 0.86); // Hero teal ceramic glaze
    const vec4 SP1 = vec4( 0.90, 0.54,  0.18, 0.54); // Sleek deep obsidian ceramic
    const vec4 SP2 = vec4( 0.34, 0.30, -0.78, 0.30); // Glossy crimson-lacquered sphere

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

    float fbm(vec2 p) {
        return noise2(p) * 0.55 + noise2(p * 2.13 + 4.7) * 0.30 + noise2(p * 4.31 + 11.2) * 0.15;
    }

    float hit_sphere(vec3 ro, vec3 rd, vec4 sp) {
        vec3 oc = ro - sp.xyz;
        float b = dot(oc, rd);
        float c = dot(oc, oc) - sp.w * sp.w;
        float h = b * b - c;
        if (h < 0.0) return INF;
        float t = -b - sqrt(h);
        return t > 0.001 ? t : INF;
    }

    // Soft analytical sphere occlusion on a surface point (smooth contact & ambient shadows).
    float sphere_ao(vec3 p, vec3 n, vec4 sp) {
        vec3 d = sp.xyz - p;
        float l = length(d);
        float occ = max(0.0, dot(n, d / max(l, 1e-4))) * (sp.w * sp.w) / max(l * l, sp.w * sp.w * 0.55);
        return clamp(1.0 - occ * 1.15, 0.0, 1.0);
    }

    // Soft directional shadow cast by one sphere onto the wood table.
    float sphere_shadow(vec3 p, vec3 ldir, vec4 sp) {
        vec3 oc = p - sp.xyz;
        float b = dot(oc, ldir);
        if (b > 0.0) return 1.0;
        vec3 closest = oc - ldir * b;
        float d = length(closest) - sp.w;
        return smoothstep(-0.08, 0.24, d);
    }

    // Warm polished walnut wood grain for the studio tabletop.
    vec3 wood_table_albedo(vec2 xz) {
        float plank_id = floor(xz.y * 1.45);
        float plank_f = fract(xz.y * 1.45);
        float seam = smoothstep(0.006, 0.022, min(plank_f, 1.0 - plank_f));
        float warp = fbm(vec2(xz.x * 0.65 + plank_id * 3.7, xz.y * 2.4)) * 3.8;
        float rings = 0.5 + 0.5 * sin(xz.y * 19.0 + warp + fbm(xz * 4.0) * 2.2);
        float fine = noise2(vec2(xz.x * 16.0, xz.y * 4.0));
        float tint = hash21(vec2(plank_id, 5.2)) * 0.08;
        vec3 dark_w = vec3(0.28, 0.15, 0.08);
        vec3 warm_w = vec3(0.56, 0.34, 0.18) + vec3(tint, tint * 0.6, tint * 0.3);
        vec3 col = mix(dark_w, warm_w, 0.35 + 0.50 * rings + 0.15 * fine);
        return col * (0.48 + 0.52 * seam);
    }

    // Sunlit artist studio environment: panoramic mullioned daylight window + studio walls + overhead softbox.
    vec3 sample_studio_env(vec3 d, float win_x) {
        vec3 dir = normalize(d);

        // Warm studio room interior gradient (slate-teal upper plaster, warm wood floor bounce below).
        vec3 wall_dark = vec3(0.10, 0.15, 0.21);
        vec3 wall_mid  = vec3(0.18, 0.26, 0.33);
        vec3 ceil_col  = vec3(0.25, 0.32, 0.38);
        vec3 env = mix(wall_dark, wall_mid, smoothstep(-0.15, 0.45, dir.y));
        env = mix(env, ceil_col, smoothstep(0.35, 0.92, dir.y));

        // Lower hemisphere reflects the warm wooden tabletop.
        if (dir.y < 0.0) {
            float t_tab = clamp(-dir.y * 3.2, 0.0, 1.0);
            env = mix(vec3(0.22, 0.16, 0.12), vec3(0.46, 0.28, 0.15), t_tab);
        }

        // Subtle overhead warm studio skylight strip.
        if (dir.y > 0.52) {
            float sx = abs(dir.x) / max(dir.y, 0.1);
            float sz = abs(dir.z - 0.10) / max(dir.y, 0.1);
            float strip = smoothstep(0.58, 0.44, sx) * smoothstep(0.28, 0.16, sz);
            env += vec3(0.62, 0.60, 0.54) * strip;
        }

        // Panoramic azimuth (0 = directly facing front of spheres, +/-PI = grazing behind spheres).
        // Sweeping win_x across [-1, 1] glides the bright mullioned window smoothly from the left
        // grazing mirror rim across the center glaze all the way onto the right grazing mirror rim!
        float az = atan(dir.x, -dir.z);
        float win_center = win_x * 1.85;
        float daz = az - win_center;
        // Wrap angular delta into [-PI, PI].
        daz = mod(daz + 3.14159265, 6.2831853) - 3.14159265;

        vec2 wp = vec2(daz / 0.72, (dir.y - 0.18) / 0.56);
        vec2 half_win = vec2(0.88, 0.78);
        vec2 edge = abs(wp) - half_win;
        float in_win = smoothstep(0.038, -0.014, max(edge.x, edge.y));
        if (in_win > 0.001) {
            // Warm sunlit sky + soft clouds visible through the mullioned glass panes.
            float vh = clamp((wp.y + half_win.y) / (2.0 * half_win.y), 0.0, 1.0);
            vec3 glass = mix(vec3(1.65, 1.46, 1.12), vec3(1.16, 1.42, 1.66), smoothstep(0.18, 0.95, vh));
            float cloud = smoothstep(0.42, 0.72, fbm(wp * 2.2 + vec2(1.4, 0.7)));
            glass = mix(glass, vec3(1.75, 1.70, 1.58), cloud * 0.55);

            // Crisp dark walnut window mullions (3 columns x 2 rows of sunlit panes).
            float v_bar1 = smoothstep(0.024, 0.046, abs(wp.x + 0.30));
            float v_bar2 = smoothstep(0.024, 0.046, abs(wp.x - 0.30));
            float h_bar  = smoothstep(0.028, 0.052, abs(wp.y - 0.02));
            float frame_inner = smoothstep(-0.048, -0.090, max(edge.x, edge.y));
            float pane_mask = v_bar1 * v_bar2 * h_bar * frame_inner;

            vec3 mullion_col = vec3(0.11, 0.09, 0.08);
            vec3 win_col = mix(mullion_col, glass, pane_mask);
            env = mix(env, win_col, in_win);
        }
        // Soft sunlit window halo glow onto adjacent studio wall.
        float glow_d = length(max(edge, vec2(0.0)));
        env += vec3(0.36, 0.29, 0.20) * exp(-glow_d * 3.0);

        // Secondary soft cool-daylight studio gallery rim window behind/beside the spheres
        // so grazing rims always shimmer brightly with Schlick Fresnel even when main window is centered!
        float rim_az = abs(abs(az) - 2.38);
        float rim_win = smoothstep(0.58, 0.32, rim_az) * smoothstep(-0.18, 0.12, dir.y) * smoothstep(0.85, 0.50, dir.y);
        env += vec3(0.76, 0.86, 0.96) * rim_win * 0.78;
        return env;
    }

    vec3 sphere_base_color(int id, vec3 n) {
        if (id == 0) {
            // Rich artisanal teal ceramic glaze with subtle kiln-fired tonal depth.
            float glaze = 0.90 + 0.12 * n.y;
            return vec3(0.055, 0.46, 0.47) * glaze;
        }
        if (id == 1) {
            // Deep smoked obsidian / charcoal glazed porcelain.
            return vec3(0.055, 0.052, 0.072);
        }
        // Glossy crimson-terracotta lacquered ceramic.
        return vec3(0.68, 0.15, 0.13);
    }

    // Non-recursive secondary bounce shading for sphere-to-sphere and tabletop reflections.
    vec3 shade_sphere_bounce(int id, vec3 p, vec3 n, vec3 rd, float f0, float win_x) {
        vec3 v = -rd;
        vec3 key_dir = normalize(vec3(win_x * 1.15 - 0.15, 0.72, -0.82));
        vec3 fill_dir = normalize(vec3(-0.65, 0.45, -0.35));
        float ndotl = max(dot(n, key_dir), 0.0);
        float fill = max(dot(n, fill_dir), 0.0);
        float amb = 0.32 + 0.28 * n.y;
        vec3 base_alb = sphere_base_color(id, n);
        vec3 diffuse = base_alb * (
            vec3(0.46, 0.54, 0.62) * amb +
            vec3(1.18, 1.08, 0.94) * ndotl * 0.92 +
            vec3(0.42, 0.52, 0.60) * fill * 0.32
        );
        vec3 refl_col = sample_studio_env(reflect(rd, n), win_x);
        float m = 1.0 - clamp(dot(n, v), 0.0, 1.0);
        float fresnel = f0 + (1.0 - f0) * (m * m * m * m * m);
        return mix(diffuse, refl_col, clamp(fresnel, 0.0, 1.0));
    }

    // Shade a primary hit on one of the three glossy spheres (with secondary reflections).
    vec3 shade_sphere(int id, vec3 p, vec3 n, vec3 rd, float f0, float win_x) {
        vec3 v = -rd;
        vec3 key_dir = normalize(vec3(win_x * 1.15 - 0.15, 0.72, -0.82));
        vec3 fill_dir = normalize(vec3(-0.65, 0.45, -0.35));

        float ndotl = max(dot(n, key_dir), 0.0);
        float fill = max(dot(n, fill_dir), 0.0);
        float amb = 0.32 + 0.28 * n.y;

        // Subtle mutual ambient occlusion from table & neighboring spheres.
        float ao = smoothstep(-0.18, 0.55, p.y / 0.45) * 0.32 + 0.68;
        if (id != 0) ao *= sphere_ao(p, n, SP0);
        if (id != 1) ao *= sphere_ao(p, n, SP1);
        if (id != 2) ao *= sphere_ao(p, n, SP2);

        vec3 base_alb = sphere_base_color(id, n);
        vec3 diffuse = base_alb * (
            vec3(0.46, 0.54, 0.62) * amb +
            vec3(1.18, 1.08, 0.94) * ndotl * 0.92 +
            vec3(0.42, 0.52, 0.60) * fill * 0.32
        ) * ao;

        // Warm wood table bounce light onto the underside of each sphere.
        float under = clamp(-n.y * 0.7 + 0.25, 0.0, 1.0) * smoothstep(1.3, 0.0, p.y);
        diffuse += base_alb * vec3(0.68, 0.40, 0.20) * under * 0.45;

        // True reflected ray: check neighboring spheres & polished tabletop before studio environment!
        vec3 refl_dir = reflect(rd, n);
        vec3 refl_col = sample_studio_env(refl_dir, win_x);

        {
            float best_rt = INF;
            int hit_id = -1;
            if (id != 0) { float t0 = hit_sphere(p + n * 0.002, refl_dir, SP0); if (t0 < best_rt) { best_rt = t0; hit_id = 0; } }
            if (id != 1) { float t1 = hit_sphere(p + n * 0.002, refl_dir, SP1); if (t1 < best_rt) { best_rt = t1; hit_id = 1; } }
            if (id != 2) { float t2 = hit_sphere(p + n * 0.002, refl_dir, SP2); if (t2 < best_rt) { best_rt = t2; hit_id = 2; } }

            // Check polished wood table reflection on lower side of sphere.
            if (refl_dir.y < -0.002) {
                float tt = -p.y / refl_dir.y;
                if (tt > 0.002 && tt < best_rt && tt < 9.0) {
                    vec3 tp = p + refl_dir * tt;
                    if (tp.z < 3.1) {
                        float sh = sphere_shadow(tp, key_dir, SP0) * sphere_shadow(tp, key_dir, SP1) * sphere_shadow(tp, key_dir, SP2);
                        float tao = sphere_ao(tp, vec3(0.0, 1.0, 0.0), SP0) * sphere_ao(tp, vec3(0.0, 1.0, 0.0), SP1) * sphere_ao(tp, vec3(0.0, 1.0, 0.0), SP2);
                        refl_col = wood_table_albedo(tp.xz) * (0.45 + 0.65 * sh) * tao;
                        best_rt = tt;
                        hit_id = -1;
                    }
                }
            }
            if (hit_id >= 0) {
                vec4 hsp = (hit_id == 0) ? SP0 : (hit_id == 1 ? SP1 : SP2);
                vec3 hp = p + n * 0.002 + refl_dir * best_rt;
                vec3 hn = normalize(hp - hsp.xyz);
                refl_col = shade_sphere_bounce(hit_id, hp, hn, refl_dir, f0, win_x);
            }
        }

        // Exact Schlick Fresnel approximation!
        float ndotv = clamp(dot(n, v), 0.0, 1.0);
        float m = 1.0 - ndotv;
        float fresnel = f0 + (1.0 - f0) * (m * m * m * m * m);

        // Energy-conserving glaze blend: low reflectance keeps center rich while grazing rim becomes a mirror.
        return mix(diffuse, refl_col, clamp(fresnel, 0.0, 1.0));
    }

    vec3 trace_pixel(vec2 sc, float f0, float win_x) {
        vec3 eye = vec3(0.06, 1.38, -3.55);
        vec3 tgt = vec3(0.06, 0.66, 0.0);
        vec3 fwd = normalize(tgt - eye);
        vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
        vec3 up = cross(fwd, right);
        vec3 rd = normalize(fwd * 1.48 + right * sc.x + up * sc.y);

        vec3 key_dir = normalize(vec3(win_x * 1.15 - 0.15, 0.72, -0.82));

        // Intersect all three spheres.
        float best_t = INF;
        int hit_id = -1;
        float t0 = hit_sphere(eye, rd, SP0); if (t0 < best_t) { best_t = t0; hit_id = 0; }
        float t1 = hit_sphere(eye, rd, SP1); if (t1 < best_t) { best_t = t1; hit_id = 1; }
        float t2 = hit_sphere(eye, rd, SP2); if (t2 < best_t) { best_t = t2; hit_id = 2; }

        // Intersect polished walnut table (y = 0, up to z = 2.65).
        float t_table = INF;
        if (rd.y < -0.0005) {
            float tt = -eye.y / rd.y;
            if (tt > 0.01 && tt < best_t) {
                vec3 tp = eye + rd * tt;
                if (tp.z < 2.65) {
                    t_table = tt;
                    best_t = tt;
                    hit_id = 10;
                }
            }
        }

        if (hit_id >= 0 && hit_id <= 2) {
            vec4 sp = (hit_id == 0) ? SP0 : (hit_id == 1 ? SP1 : SP2);
            vec3 p = eye + rd * best_t;
            vec3 n = normalize(p - sp.xyz);
            return shade_sphere(hit_id, p, n, rd, f0, win_x);
        }

        if (hit_id == 10) {
            vec3 p = eye + rd * t_table;
            vec3 n = vec3(0.0, 1.0, 0.0);
            vec3 wood = wood_table_albedo(p.xz);

            // Soft contact shadows + cast directional shadows on the table.
            float sh = sphere_shadow(p, key_dir, SP0) * sphere_shadow(p, key_dir, SP1) * sphere_shadow(p, key_dir, SP2);
            float ao = sphere_ao(p, n, SP0) * sphere_ao(p, n, SP1) * sphere_ao(p, n, SP2);
            // Tight grounded contact darkening directly under each sphere's base point.
            float c0 = 1.0 - 0.58 * exp(-dot(p.xz - SP0.xz, p.xz - SP0.xz) / (SP0.w * SP0.w * 0.28));
            float c1 = 1.0 - 0.58 * exp(-dot(p.xz - SP1.xz, p.xz - SP1.xz) / (SP1.w * SP1.w * 0.28));
            float c2 = 1.0 - 0.56 * exp(-dot(p.xz - SP2.xz, p.xz - SP2.xz) / (SP2.w * SP2.w * 0.30));
            float contact = c0 * c1 * c2;

            vec3 diff = wood * (vec3(0.46, 0.44, 0.48) * ao + vec3(0.95, 0.86, 0.72) * (0.25 + 0.75 * sh)) * contact;

            // Subtle varnished tabletop Fresnel reflection of the spheres & studio light.
            vec3 rdir = reflect(rd, n);
            vec3 tref = sample_studio_env(rdir, win_x) * 0.45;
            float rt = INF;
            int rid = -1;
            float r0 = hit_sphere(p + n * 0.002, rdir, SP0); if (r0 < rt) { rt = r0; rid = 0; }
            float r1 = hit_sphere(p + n * 0.002, rdir, SP1); if (r1 < rt) { rt = r1; rid = 1; }
            float r2 = hit_sphere(p + n * 0.002, rdir, SP2); if (r2 < rt) { rt = r2; rid = 2; }
            if (rid >= 0) {
                vec4 rsp = (rid == 0) ? SP0 : (rid == 1 ? SP1 : SP2);
                vec3 rp = p + n * 0.002 + rdir * rt;
                vec3 rn = normalize(rp - rsp.xyz);
                tref = shade_sphere_bounce(rid, rp, rn, rdir, f0, win_x) * 0.78;
            }
            float m_tab = max(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 0.0);
            float f_tab = 0.04 + 0.32 * pow(m_tab, 4.0);
            // Darken table back edge slightly for depth.
            float back_fade = smoothstep(2.65, 1.9, p.z) * 0.16 + 0.84;
            return mix(diff, tref, f_tab * contact) * back_fade;
        }

        // Warm textured plaster studio backdrop wall behind the wooden table.
        float tz = (2.65 - eye.z) / max(rd.z, 0.05);
        vec3 wp = eye + rd * tz;
        float plaster = fbm(wp.xy * 2.2);
        vec3 wall = mix(vec3(0.16, 0.21, 0.26), vec3(0.26, 0.32, 0.37), clamp(wp.y * 0.35 + 0.15, 0.0, 1.0));
        wall *= (0.92 + 0.12 * plaster);
        // Subtle architectural chair rail & wainscot shadow.
        if (wp.y < 0.78) wall *= 0.84;
        if (abs(wp.y - 0.78) < 0.045) wall *= 1.18;
        // Soft sunlit window light spill gliding across the studio back wall.
        vec2 spill_d = (wp.xy - vec2(-win_x * 1.45, 1.65)) / vec2(1.45, 1.10);
        float spill = exp(-dot(spill_d, spill_d) * 0.85);
        wall += vec3(0.28, 0.24, 0.18) * spill;
        return wall;
    }

    void main() {
        float f0 = clamp(u_frame.y, 0.02, 1.0);
        float win_x = u_frame.z;

        // 2x2 rotated-grid supersampling for razor-sharp silhouettes and window mullions at 960x600.
        vec2 px = vec2(1.6 / 960.0, 1.0 / 600.0);
        vec2 base_sc = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        vec3 col = vec3(0.0);
        col += trace_pixel(base_sc + px * vec2(-0.35, -0.15), f0, win_x);
        col += trace_pixel(base_sc + px * vec2( 0.15, -0.35), f0, win_x);
        col += trace_pixel(base_sc + px * vec2( 0.35,  0.15), f0, win_x);
        col += trace_pixel(base_sc + px * vec2(-0.15,  0.35), f0, win_x);
        col *= 0.25;

        // Smooth ACES-style highlight rolloff so the bright sunlit window reflection gleams richly.
        col = (col * (2.2 * col + 0.14)) / (col * (2.0 * col + 0.58) + 0.06);
        col = clamp(col, 0.0, 1.0);
        col += (hash21(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { u_frame: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "fresnel-reflection" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(FRESNEL_SHADER);
        built = true;
    }
    let reflectance = number_control("reflectance", 0.04);
    let window_x = if hover { px / 80.0 - 1.0 } else { 0.55 * sin(time * 0.55) };

    fill_screen(effect, Numbers {
        float4 { time as f32, reflectance as f32, window_x as f32, 0.0 },
    });
}
