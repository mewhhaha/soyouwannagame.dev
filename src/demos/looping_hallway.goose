namespace looping_hallway_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// The hallway is one short piece, 20 units long. The player walks into the door at the end,
// and at the moment the screen is black they are put back at the start. Nothing is built twice.
let L = 20.0;            // hallway length
let W = 2.4;             // width
let H = 2.8;             // height
let EYE_H = 1.6;
let SPEED = 4.0;         // walking speed, units per second
let WALK = L / SPEED;    // seconds from the start to the end door
let LOOP = WALK + 0.2;   // plus a short moment in the dark where the swap happens

// Photorealistic 960x600 WebGL2 raymarched & analytic 3D P.T. hallway shader.
let PT_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_cam;   // x: walked (0..20), y: level (0..5), z: time, w: bob
        vec4 u_fx;    // x: dark (0..1), y: phase, z: seam_flash, w: unused
    };

    const float HW = 1.24;
    const float HH = 2.84;
    const float HL = 20.0;

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float noise(vec2 p) {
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
        for (int i = 0; i < 4; i++) {
            v += a * noise(p);
            p = p * 2.04 + vec2(13.7, 7.3);
            a *= 0.5;
        }
        return v;
    }

    // Swaying pendant lamp position and flicker intensity for lamp index 0, 1, 2.
    vec3 lamp_pos(int idx, float t, float level) {
        float lz = 3.0 + 6.5 * float(idx);
        float amp = 0.13 + 0.025 * level;
        float ang = amp * sin(t * 1.45 + float(idx) * 2.15);
        float cord = 0.58;
        return vec3(sin(ang) * cord, HH - cos(ang) * cord, lz);
    }

    float lamp_power(int idx, float t, float level) {
        float base = 1.0;
        if (level >= 2.0) {
            float ft = floor(t * 11.0 + float(idx) * 3.7);
            float r = hash12(vec2(ft, float(idx) * 17.3));
            float chance = 0.14 + 0.06 * (level - 2.0);
            if (r < chance) base = 0.12 + 0.25 * fract(r * 37.0);
        }
        return base * (1.0 - 0.06 * level);
    }

    // Distance to a 3D line segment from a to b.
    float sd_capsule(vec3 p, vec3 a, vec3 b, float r) {
        vec3 pa = p - a;
        vec3 ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
        return length(pa - ba * h) - r;
    }

    // SDF for a single hanging pendant lamp (cord + bronze shade + bulb).
    // Returns vec2(dist, mat_id): mat 1 = dark cord/bronze shade, mat 2 = glowing bulb.
    vec2 map_lamp(vec3 p, int idx, float t, float level) {
        float lz = 3.0 + 6.5 * float(idx);
        vec3 top = vec3(0.0, HH, lz);
        vec3 bulb = lamp_pos(idx, t, level);
        vec3 axis = normalize(bulb - top);
        vec3 shade_top = bulb - axis * 0.14;

        float d_cord = sd_capsule(p, top, shade_top, 0.011);

        // Conical flared lampshade around bulb.
        vec3 q = p - shade_top;
        float proj = dot(q, axis);
        float rad = length(q - axis * proj);
        float target_r = mix(0.045, 0.22, clamp(proj / 0.17, 0.0, 1.0));
        float d_shade = max(abs(rad - target_r) - 0.012, max(-proj, proj - 0.17));
        float d_metal = min(d_cord, d_shade);

        float d_bulb = length(p - (bulb + axis * 0.03)) - 0.055;
        if (d_bulb < d_metal) return vec2(d_bulb, 2.0);
        return vec2(d_metal, 1.0);
    }

    vec2 map_lamps(vec3 p, float t, float level) {
        vec2 res = vec2(1e5, 0.0);
        for (int i = 0; i < 3; i++) {
            float lz = 3.0 + 6.5 * float(i);
            if (abs(p.z - lz) < 0.75) {
                vec2 d = map_lamp(p, i, t, level);
                if (d.x < res.x) res = d;
            }
        }
        return res;
    }

    // Rain-streaked gothic window appearance on left wall (z in 7.5..9.1, y in 1.12..2.48).
    vec3 window_glass(vec2 wp, float t, float level, out float rain_spec) {
        // wp.x in [-0.8, 0.8], wp.y in [-0.68, 0.68]
        vec3 sky = mix(vec3(0.03, 0.06, 0.13), vec3(0.11, 0.20, 0.34), clamp(wp.y * 0.7 + 0.55, 0.0, 1.0));
        float clouds = fbm(vec2(wp.x * 2.2 - t * 0.08, wp.y * 2.8));
        sky += vec3(0.08, 0.14, 0.24) * smoothstep(0.45, 0.78, clouds);
        // Cold stormy moon halo upper right of window.
        float moon = exp(-length(wp - vec2(0.24, 0.32)) * 3.8);
        sky += vec3(0.32, 0.48, 0.72) * moon;

        // Animated rain streaks sliding vertically down the window glass.
        vec2 rp = wp * vec2(16.0, 5.5);
        float col_id = floor(rp.x);
        float spd = 1.6 + hash12(vec2(col_id, 4.1)) * 1.4;
        float phase = hash12(vec2(col_id, 9.7)) * 10.0;
        float fy = fract(rp.y + t * spd + phase);
        float fx = fract(rp.x) - 0.5;
        float drop = smoothstep(0.22, 0.04, length(vec2(fx, (fy - 0.18) * 1.8)));
        float trail = smoothstep(0.12, 0.02, abs(fx)) * smoothstep(0.95, 0.18, fy) * step(0.18, fy) * 0.45;
        float droplets = clamp(drop + trail, 0.0, 1.0);

        // Occasional ghostly lightning flash outside on deeper loops.
        float flash = level >= 2.0 ? pow(max(0.0001, sin(t * 2.3) * sin(t * 5.7)), 14.0) * 0.7 : 0.0;
        sky += vec3(0.45, 0.62, 0.90) * flash;

        rain_spec = droplets;
        sky += vec3(0.38, 0.56, 0.80) * droplets * 0.55;
        return sky;
    }

    // Eerie shadowed portrait painted inside wooden frame (u, v in [-1, 1]).
    vec3 portrait_paint(vec2 q, int idx, float level) {
        // Dark vintage sepia/indigo oil painting backdrop.
        vec3 bg = mix(vec3(0.12, 0.10, 0.08), vec3(0.24, 0.20, 0.15), clamp(1.0 - length(q * vec2(0.8, 0.9)), 0.0, 1.0));
        // Eerie human head & shoulders silhouette.
        float head = 1.0 - smoothstep(0.24, 0.29, length((q - vec2(0.0, 0.24)) * vec2(1.25, 0.92)));
        float torso = 1.0 - smoothstep(0.42, 0.48, length((q - vec2(0.0, -0.58)) * vec2(0.95, 0.85)));
        float fig = max(head, torso);
        vec3 skin = level >= 3.0 ? vec3(0.10, 0.09, 0.10) : vec3(0.34, 0.28, 0.22);
        vec3 coat = vec3(0.05, 0.04, 0.05);
        vec3 col = mix(bg, coat, torso);
        col = mix(col, skin, head * 0.82);

        // Hollow shadowed eye sockets (staring back...).
        float le = 1.0 - smoothstep(0.035, 0.065, length(q - vec2(-0.075, 0.27)));
        float re = 1.0 - smoothstep(0.035, 0.065, length(q - vec2(0.075, 0.27)));
        col = mix(col, vec3(0.02, 0.015, 0.02), max(le, re));
        if (level >= 3.0) {
            // Disturbing gouged scratches / dark crimson smudge on higher loops.
            float scratch = smoothstep(0.05, 0.01, abs(q.y - 0.26 - q.x * 0.35)) * step(abs(q.x), 0.35);
            col = mix(col, vec3(0.03, 0.01, 0.01), scratch * 0.9);
            float blood = smoothstep(0.38, 0.08, length(q - vec2(0.06 * float(idx - 1), -0.05)));
            col = mix(col, vec3(0.16, 0.02, 0.02), blood * 0.55);
        }
        return col;
    }

    void main() {
        float walked = u_cam.x;
        float level = u_cam.y;
        float t = u_cam.z;
        float bob = u_cam.w;
        float dark = u_fx.x;

        // Perspective ray matching the hallway framing (horizon slightly high to clear bottom timeline).
        vec2 sc = vec2((uv.x - 0.5) * 1.6, 0.38 - uv.y);
        float sway = 0.026 * sin(t * 4.4);
        vec3 ro = vec3(sway, 1.56 + bob, walked);
        // Subtle eerie breathing pitch & tiny walk-sway roll.
        float roll = 0.008 * sin(t * 4.4);
        mat2 rm = mat2(cos(roll), -sin(roll), sin(roll), cos(roll));
        sc = rm * sc;
        vec3 rd = normalize(vec3(sc.x, sc.y, 0.62));

        // 1. Exact analytic ray intersection with the hallway box (left, right, floor, ceiling, end).
        float t_hit = 1e5;
        int surf = 0; // 1=floor, 2=ceil, 3=left, 4=right, 5=end

        if (rd.y < -0.0001) {
            float ty = (0.0 - ro.y) / rd.y;
            if (ty > 0.02 && ty < t_hit) { t_hit = ty; surf = 1; }
        } else if (rd.y > 0.0001) {
            float ty = (HH - ro.y) / rd.y;
            if (ty > 0.02 && ty < t_hit) { t_hit = ty; surf = 2; }
        }
        if (rd.x < -0.0001) {
            float tx = (-HW - ro.x) / rd.x;
            if (tx > 0.02 && tx < t_hit) { t_hit = tx; surf = 3; }
        } else if (rd.x > 0.0001) {
            float tx = (HW - ro.x) / rd.x;
            if (tx > 0.02 && tx < t_hit) { t_hit = tx; surf = 4; }
        }
        if (rd.z > 0.0001) {
            float tz = (HL - ro.z) / rd.z;
            if (tz > 0.02 && tz < t_hit) { t_hit = tz; surf = 5; }
        }

        // 2. Raymarch 3D swaying ceiling pendant lamps in front of the corridor shell.
        float t_lamp = 0.12;
        int lamp_mat = 0;
        vec3 lamp_hit_p = vec3(0.0);
        if (rd.y > -0.18) {
            for (int step_i = 0; step_i < 42; step_i++) {
                if (t_lamp >= t_hit) break;
                vec3 p = ro + rd * t_lamp;
                if (p.y < HH - 0.92 && rd.y <= 0.0) break;
                vec2 dm = map_lamps(p, t, level);
                if (dm.x < 0.003) {
                    t_hit = t_lamp;
                    lamp_mat = int(dm.y + 0.5);
                    lamp_hit_p = p;
                    surf = 6;
                    break;
                }
                t_lamp += clamp(dm.x, 0.02, 0.65);
            }
        }

        vec3 p = ro + rd * t_hit;
        vec3 N = vec3(0.0, 1.0, 0.0);
        vec3 albedo = vec3(0.3);
        float rough = 0.72;
        float spec_str = 0.18;
        vec3 emissive = vec3(0.0);
        float ao = 1.0;

        // Ambient occlusion along corridor corners & seams.
        float corner_x = smoothstep(0.0, 0.28, HW - abs(p.x));
        float corner_y = smoothstep(0.0, 0.25, p.y) * smoothstep(0.0, 0.28, HH - p.y);
        float corner_z = smoothstep(0.0, 0.35, HL - p.z);

        if (surf == 1) {
            // Hardwood plank floor with grain, seams, damp varnish reflection & horror stains.
            N = vec3(0.0, 1.0, 0.0);
            float plank_x = p.x * 5.2;
            float pid = floor(plank_x);
            float px_f = fract(plank_x);
            float pz_off = hash12(vec2(pid, 1.7)) * 4.0;
            float pz_f = fract((p.z + pz_off) * 0.48);
            float seam_x = smoothstep(0.0, 0.055, px_f) * smoothstep(0.0, 0.055, 1.0 - px_f);
            float seam_z = smoothstep(0.0, 0.022, pz_f) * smoothstep(0.0, 0.022, 1.0 - pz_f);
            float grain = fbm(vec2(p.x * 18.0 + pid * 3.1, p.z * 2.4));
            float tone = 0.78 + 0.28 * hash12(vec2(pid, floor((p.z + pz_off) * 0.48)));
            albedo = mix(vec3(0.11, 0.075, 0.05), vec3(0.24, 0.16, 0.105), grain) * tone;
            albedo *= 0.32 + 0.68 * seam_x * seam_z;
            rough = mix(0.24, 0.48, grain);
            spec_str = 0.55 * seam_x;
            N = normalize(vec3((px_f - 0.5) * (1.0 - seam_x) * 0.6, 1.0, (grain - 0.5) * 0.14));

            // Progressive creeping stains on the floorboards as loops mount.
            for (int i = 0; i < 4; i++) {
                if (float(i) < level) {
                    vec2 sc_pos = vec2((mod(float(i), 2.0) < 0.5 ? 0.34 : -0.34), 4.0 + 4.5 * float(i));
                    float st_n = fbm(p.xz * 4.0 + float(i) * 5.1) * 0.25;
                    float st = 1.0 - smoothstep(0.18, 0.46, length(p.xz - sc_pos) + st_n);
                    albedo = mix(albedo, vec3(0.07, 0.015, 0.015), st * 0.85);
                    rough = mix(rough, 0.12, st * 0.8);
                    spec_str = mix(spec_str, 0.9, st * 0.7);
                }
            }
            ao = (0.45 + 0.55 * corner_x) * (0.55 + 0.45 * corner_z);
        } else if (surf == 2) {
            // Damp stained plaster ceiling with crown cornice shadow.
            N = vec3(0.0, -1.0, 0.0);
            float n = fbm(p.xz * 2.2);
            float damp = smoothstep(0.56, 0.82, fbm(p.xz * 0.9 + vec2(3.1, 1.4)));
            albedo = mix(vec3(0.32, 0.29, 0.24), vec3(0.21, 0.19, 0.16), n);
            albedo *= 1.0 - 0.32 * damp;
            rough = 0.85;
            spec_str = 0.08;
            ao = (0.35 + 0.65 * corner_x) * (0.55 + 0.45 * corner_z);
        } else if (surf == 3 || surf == 4) {
            // Left wall (surf 3) & Right wall (surf 4): wainscoting + peeling plaster + portraits + window + doors.
            float side = surf == 3 ? -1.0 : 1.0;
            N = vec3(-side, 0.0, 0.0);
            float wz = p.z;
            float wy = p.y;

            // Baseboard & dark mahogany carved wainscoting below y = 0.96.
            if (wy < 0.98) {
                float wgrain = fbm(vec2(wz * 3.5, wy * 16.0));
                albedo = mix(vec3(0.13, 0.085, 0.055), vec3(0.23, 0.15, 0.095), wgrain);
                rough = 0.42;
                spec_str = 0.34;
                if (wy > 0.91) {
                    // Chair rail molding ridge.
                    float rail = sin((wy - 0.91) / 0.07 * 3.14159);
                    albedo *= 0.72 + 0.45 * rail;
                    N = normalize(vec3(-side, (wy - 0.945) * 6.0, 0.0));
                } else if (wy < 0.14) {
                    // Dark baseboard plinth.
                    albedo *= 0.62;
                } else {
                    // Recessed wainscot panels every 1.15 units along z.
                    float pz = fract(wz / 1.15) - 0.5;
                    float py = (wy - 0.52) / 0.34;
                    float box_d = max(abs(pz) / 0.36, abs(py) / 0.72);
                    float bevel = smoothstep(0.92, 1.0, box_d) - smoothstep(1.0, 1.12, box_d);
                    if (box_d < 0.96) albedo *= 0.80;
                    albedo += vec3(0.05, 0.035, 0.02) * bevel;
                    N = normalize(vec3(-side, -sign(py) * bevel * 0.45, -sign(pz) * bevel * 0.45));
                }
            } else {
                // Aged damp peeling P.T. hallway plaster (grows colder & more decayed with `level`).
                float pl = fbm(vec2(wz * 1.9, wy * 2.1));
                float fine = noise(vec2(wz * 16.0, wy * 16.0));
                vec3 warm_p = mix(vec3(0.46, 0.40, 0.31), vec3(0.35, 0.31, 0.24), pl);
                vec3 sick_p = mix(vec3(0.28, 0.28, 0.23), vec3(0.19, 0.18, 0.15), pl);
                albedo = mix(warm_p, sick_p, clamp(level * 0.18, 0.0, 0.85));
                // Peeling plaster damp blotches & vertical grime streaks.
                float peel = smoothstep(0.62 - 0.03 * level, 0.72 - 0.03 * level, fbm(vec2(wz * 1.1, wy * 0.7) + 4.3));
                albedo = mix(albedo, vec3(0.17, 0.14, 0.11), peel * 0.55);
                float drip = smoothstep(0.72, 0.92, noise(vec2(wz * 7.0, wy * 0.6))) * smoothstep(1.5, 2.7, wy);
                albedo *= 1.0 - 0.28 * drip;
                rough = 0.82;
                spec_str = 0.10;
                N = normalize(vec3(-side, (fine - 0.5) * 0.16, (pl - 0.5) * 0.18));
                // Crown molding cornice near ceiling.
                if (wy > HH - 0.11) {
                    albedo = vec3(0.14, 0.10, 0.075);
                    N = normalize(vec3(-side, -0.5, 0.0));
                }
            }

            // Left wall features: eerie tilted portraits + rain-streaked gothic window!
            if (surf == 3) {
                // Gothic rain-streaked window at z in [7.55, 9.05], y in [1.14, 2.48].
                vec2 wp = vec2(wz - 8.3, wy - 1.81);
                float arch_top = 0.42 + sqrt(max(0.0, 0.56 - wp.x * wp.x));
                bool in_win = abs(wp.x) < 0.76 && wp.y > -0.66 && wp.y < min(0.67, arch_top - 0.35);
                if (abs(wp.x) < 0.85 && wp.y > -0.74 && wp.y < 0.74) {
                    if (in_win) {
                        // Wooden window mullions (cross bars).
                        float mull = min(abs(wp.x), min(abs(wp.y + 0.06), abs(wp.y - 0.34)));
                        if (mull < 0.035) {
                            albedo = vec3(0.09, 0.065, 0.045);
                            rough = 0.5;
                            N = vec3(1.0, 0.0, 0.0);
                        } else {
                            float rspec = 0.0;
                            vec3 glass = window_glass(wp, t, level, rspec);
                            albedo = vec3(0.02);
                            emissive = glass * 1.15;
                            rough = 0.08;
                            spec_str = 0.85 + rspec * 0.35;
                        }
                    } else {
                        // Carved dark wood window casing.
                        albedo = vec3(0.11, 0.075, 0.05);
                        rough = 0.45;
                        ao *= 0.82;
                    }
                }

                // Three framed eerie shadowed portraits at z = 4.8, 11.6, 17.4.
                for (int i = 0; i < 3; i++) {
                    float pz_c = i == 0 ? 4.8 : (i == 1 ? 11.6 : 17.4);
                    if (abs(wz - pz_c) < 0.72 && abs(wy - 1.72) < 0.65) {
                        float tilt = level < 0.5 ? 0.0 : ((i == 1 ? -0.09 : 0.075) * level);
                        float ct = cos(tilt);
                        float st = sin(tilt);
                        vec2 lp = vec2(wz - pz_c, wy - 1.72);
                        vec2 rp = vec2(lp.x * ct - lp.y * st, lp.x * st + lp.y * ct);
                        // Soft wall drop shadow behind the hanging frame.
                        vec2 sp = rp - vec2(0.03, -0.04);
                        if (abs(sp.x) < 0.52 && abs(sp.y) < 0.43) {
                            ao *= 0.42;
                        }
                        if (abs(rp.x) < 0.48 && abs(rp.y) < 0.39) {
                            if (abs(rp.x) > 0.40 || abs(rp.y) > 0.31) {
                                // Ornate dark mahogany carved frame.
                                float groove = sin((max(abs(rp.x) - 0.40, abs(rp.y) - 0.31)) * 75.0);
                                albedo = vec3(0.15, 0.095, 0.06) * (0.8 + 0.25 * groove);
                                rough = 0.36;
                                spec_str = 0.42;
                                ao = 1.0;
                            } else {
                                // Shadowed oil painting portrait behind glass.
                                vec2 pq = vec2(rp.x / 0.40, rp.y / 0.31);
                                albedo = portrait_paint(pq, i, level);
                                rough = 0.18;
                                spec_str = 0.72;
                                ao = 1.0;
                            }
                        }
                    }
                }
            } else {
                // Right wall: two recessed wooden interior doors (z = 8.0 and z = 15.0) that crack ajar!
                for (int i = 0; i < 2; i++) {
                    float dz_c = 8.0 + 7.0 * float(i);
                    if (abs(wz - dz_c) < 0.66 && wy < 2.26) {
                        float open_amt = (i == 0 && level >= 1.0) ? 0.36 : ((i == 1 && level >= 3.0) ? 0.62 : 0.0);
                        bool in_leaf = abs(wz - dz_c) < 0.54 && wy < 2.16;
                        if (in_leaf) {
                            float rel_z = (wz - (dz_c - 0.54)) / 1.08;
                            if (rel_z < open_amt) {
                                // Eerie pitch-black gap behind the ajar door!
                                albedo = vec3(0.004, 0.003, 0.005);
                                rough = 1.0;
                                spec_str = 0.0;
                                ao = 0.08;
                                // Subtle bone-chilling crimson glow peeking from inside on deep loops.
                                if (level >= 3.0 && i == 0) {
                                    emissive = vec3(0.16, 0.015, 0.015) * smoothstep(0.0, 0.2, rel_z) * smoothstep(2.1, 0.6, wy);
                                }
                            } else {
                                // Four-panel dark stained oak door + brass doorknob.
                                float dg = fbm(vec2(wz * 10.0, wy * 3.0));
                                albedo = mix(vec3(0.16, 0.105, 0.068), vec3(0.24, 0.16, 0.10), dg);
                                float px_p = abs(fract((wz - dz_c + 0.54) * 1.85) - 0.5);
                                float py_p = abs(fract(wy * 0.92) - 0.5);
                                if (px_p < 0.34 && py_p < 0.34 && wy > 0.18 && wy < 2.02) {
                                    albedo *= 0.78;
                                }
                                // Brass doorknob.
                                float knob_d = length(vec2(wz - (dz_c - 0.40 + open_amt * 0.7), wy - 1.02));
                                if (knob_d < 0.045) {
                                    albedo = vec3(0.76, 0.58, 0.26);
                                    rough = 0.16;
                                    spec_str = 0.95;
                                } else {
                                    rough = 0.44;
                                    spec_str = 0.35;
                                }
                            }
                        } else {
                            // Thick wooden door casing frame.
                            albedo = vec3(0.10, 0.065, 0.042);
                            rough = 0.45;
                            ao *= 0.82;
                        }
                    }
                }
            }
            ao *= (0.48 + 0.52 * corner_y) * (0.55 + 0.45 * corner_z);
        } else if (surf == 5) {
            // Far end wall with the dark basement exit doorway we walk directly into.
            N = vec3(0.0, 0.0, -1.0);
            bool in_exit = abs(p.x) < 0.56 && p.y < 2.22;
            bool in_frame = abs(p.x) < 0.68 && p.y < 2.34;
            if (in_exit) {
                // Deep dark stairwell void at the end of the corridor.
                albedo = vec3(0.005, 0.004, 0.007);
                rough = 1.0;
                spec_str = 0.0;
                ao = 0.15;
            } else if (in_frame) {
                albedo = vec3(0.11, 0.07, 0.045);
                rough = 0.45;
                ao = 0.75;
            } else {
                float pl = fbm(p.xy * 2.4);
                albedo = p.y < 0.96 ? vec3(0.14, 0.09, 0.06) : mix(vec3(0.32, 0.28, 0.22), vec3(0.22, 0.19, 0.15), pl);
                rough = 0.8;
                ao = 0.45 + 0.55 * corner_x * corner_y;
            }
        } else if (surf == 6) {
            // 3D raymarched swaying hanging pendant lamp!
            vec2 e = vec2(0.005, 0.0);
            N = normalize(vec3(
                map_lamps(lamp_hit_p + e.xyy, t, level).x - map_lamps(lamp_hit_p - e.xyy, t, level).x,
                map_lamps(lamp_hit_p + e.yxy, t, level).x - map_lamps(lamp_hit_p - e.yxy, t, level).x,
                map_lamps(lamp_hit_p + e.yyx, t, level).x - map_lamps(lamp_hit_p - e.yyx, t, level).x
            ));
            if (lamp_mat == 2) {
                int near_i = int(clamp(floor((lamp_hit_p.z - 3.0) / 6.5 + 0.5), 0.0, 2.0));
                float lp = lamp_power(near_i, t, level);
                vec3 bulb_col = mix(vec3(1.0, 0.84, 0.56), vec3(1.0, 0.28, 0.18), clamp((level - 2.0) * 0.32, 0.0, 0.85));
                emissive = bulb_col * (2.2 * lp + 0.12);
                albedo = vec3(0.2);
            } else {
                // Dark antique brass/iron lampshade catching warm inner light.
                albedo = vec3(0.09, 0.075, 0.06);
                rough = 0.30;
                spec_str = 0.65;
            }
        }

        // 3. Dynamic P.T. Lighting: swaying warm pendant lamps + cold blue window moonlight.
        vec3 V = -rd;
        vec3 lit = albedo * vec3(0.025, 0.030, 0.042) * ao;
        vec3 lamp_tint = mix(vec3(1.0, 0.74, 0.44), vec3(0.95, 0.26, 0.18), clamp((level - 2.0) * 0.30, 0.0, 0.82));

        for (int i = 0; i < 3; i++) {
            vec3 lp = lamp_pos(i, t, level);
            float pwr = lamp_power(i, t, level);
            vec3 Lvec = lp - p;
            float dist = length(Lvec);
            vec3 Ldir = Lvec / max(dist, 0.001);

            // Lampshade directional downward cone + warm bounce onto ceiling.
            vec3 top = vec3(0.0, HH, 3.0 + 6.5 * float(i));
            vec3 shade_dir = normalize(lp - top);
            float cone_cos = dot(-Ldir, shade_dir);
            float shade_mask = smoothstep(-0.15, 0.52, cone_cos);
            // Soft upper bounce so the ceiling around the cord has an authentic conical shadow ring.
            float ceil_bounce = surf == 2 ? (0.28 * smoothstep(0.65, 0.15, length(p.xz - lp.xz))) : 0.0;
            float atten = pwr * (1.85 / (1.0 + 0.48 * dist * dist)) * max(shade_mask, ceil_bounce);

            float diff = max(dot(N, Ldir), 0.0);
            vec3 Hvec = normalize(Ldir + V);
            float shininess = mix(48.0, 8.0, rough);
            float spec = pow(max(dot(N, Hvec), 0.0001), shininess) * spec_str;

            lit += (albedo * diff + vec3(spec)) * lamp_tint * atten * ao;
        }

        // Cold stormy blue moonlight pouring through the left rain-streaked gothic window (z ~ 8.3)!
        vec3 win_c = vec3(-HW + 0.06, 1.85, 8.3);
        vec3 mvec = win_c - p;
        float mdist = length(mvec);
        vec3 mdir = mvec / max(mdist, 0.001);
        float m_atten = 1.45 / (1.0 + 0.36 * mdist * mdist);
        // Project crisp rectangular moonlight beam & mullion shadow onto floor & right wall!
        float m_proj = 1.0;
        if (surf == 1) {
            float tz_w = abs(p.z - 8.3);
            float tx_w = smoothstep(-HW, -HW + 0.35, p.x) * (1.0 - smoothstep(0.85, HW, p.x));
            float pane_z = 1.0 - smoothstep(0.65, 0.92, tz_w);
            float bar_z = smoothstep(0.025, 0.065, tz_w);
            float bar_x = smoothstep(0.03, 0.08, abs(p.x + 0.18));
            m_proj = tx_w * pane_z * (0.35 + 0.65 * bar_z * bar_x) * 2.2;
        } else if (surf == 4) {
            m_proj = (1.0 - smoothstep(0.75, 1.35, abs(p.z - 8.3))) * smoothstep(2.3, 0.4, p.y) * 1.4;
        } else if (surf == 3) {
            m_proj = 0.25;
        }
        float m_diff = max(dot(N, mdir), 0.0);
        vec3 mH = normalize(mdir + V);
        float m_spec = pow(max(dot(N, mH), 0.0001), mix(56.0, 10.0, rough)) * spec_str * 1.25;
        vec3 moon_col = vec3(0.32, 0.56, 0.92);
        lit += (albedo * m_diff + vec3(m_spec)) * moon_col * m_atten * m_proj * ao;

        lit += emissive;

        // 4. Subtle volumetric lamp glow cones & dusty moonlight shaft along the view ray.
        vec3 vol = vec3(0.0);
        for (int i = 0; i < 3; i++) {
            vec3 lp = lamp_pos(i, t, level);
            float pwr = lamp_power(i, t, level);
            float proj = clamp(dot(lp - ro, rd), 0.0, t_hit);
            vec3 closest = ro + rd * proj;
            float d_ray = length(closest - lp);
            float halo = exp(-d_ray * 3.8) * 0.22 + exp(-d_ray * 1.4) * 0.05;
            vol += lamp_tint * halo * pwr;
        }
        // Subtle cold blue volumetric air glow in front of the rainy window.
        float wproj = clamp(dot(vec3(-0.6, 1.35, 8.3) - ro, rd), 0.0, t_hit);
        vec3 wclose = ro + rd * wproj;
        float wd = length((wclose - vec3(-0.6, 1.35, 8.3)) * vec3(0.7, 0.85, 0.9));
        vol += vec3(0.18, 0.34, 0.62) * exp(-wd * 2.1) * 0.14;

        // 5. Distance horror fog, tone mapping, crimson P.T. dread tint, vignette & film grain.
        float fog_k = 1.0 - exp(-t_hit * (0.095 + 0.015 * level));
        vec3 fog_col = mix(vec3(0.016, 0.014, 0.022), vec3(0.045, 0.010, 0.014), clamp((level - 2.0) * 0.35, 0.0, 0.8));
        vec3 col = mix(lit, fog_col, clamp(fog_k, 0.0, 0.96)) + vol;

        // Filmic tone-map for rich dark wood shadows & warm tungsten highlights.
        col = col / (col + vec3(0.68));
        col = pow(max(col, vec3(0.0001)), vec3(0.88));

        // Subtle crimson horror wash at deeper loop counts.
        if (level >= 2.0) {
            col = mix(col, col * vec3(1.22, 0.78, 0.75) + vec3(0.04, 0.0, 0.0), clamp((level - 1.5) * 0.12, 0.0, 0.42));
        }

        // Cinematic dark vignette & subtle analog horror grain.
        vec2 vp = (uv - vec2(0.5, 0.42)) * vec2(1.18, 1.25);
        col *= clamp(1.06 - 0.52 * dot(vp, vp), 0.25, 1.0);
        float grain = (hash12(gl_FragCoord.xy + fract(t * 43.0) * 100.0) - 0.5) * 0.032;
        col += vec3(grain);

        // Seamless fade to black when passing through the end door.
        col *= (1.0 - clamp(dark, 0.0, 1.0));
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_cam: float4,
    u_fx: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

// Crisp minimalist fallback if WebGL2 is unavailable.
fn draw_fallback(walked: f64, level: i64, dark: f64) {
    grad_rect(0, 0, 160, 74, "#141018", "#050308");
    let end_d = max(0.3, L - walked);
    let w = clamp(55.0 * 1.1 / end_d, 6.0, 90.0);
    let h = clamp(55.0 * 2.2 / end_d, 12.0, 72.0);
    rect(80 - w * 0.5, 38 - h * 0.35, w, h, "#020104");
    box(80 - w * 0.5, 38 - h * 0.35, w, h, "#4b382a");
    opacity(dark);
    rect(0, 0, 160, 74, "#000000");
    opacity(1);
}

// The seamless loop-timeline bar at the bottom: one 20-unit hallway piece reused endlessly.
fn top_down(walked: f64, n: i64, show_seam: bool, near_seam: f64) {
    opacity(0.84);
    rect(0, 74, 160, 26, "#08070f");
    opacity(1);
    line_w(0, 74, 160, 74, "#ffffff28", 0.6);

    let x0 = 10.0;
    let k = 140.0 / L;
    // Hallway track bar with recessed inner sheen.
    round_rect(x0, 86.5, 140, 7.5, 1.4, "#232038");
    grad_rect(x0, 86.5, walked * k, 7.5, "#3a4d66", "#5e8aa8", true);
    box(x0, 86.5, 140, 7.5, "#9498d488");

    // Lamp positions & rainy window tick on the schematic corridor.
    for i in 3 {
        let lx = x0 + (3.0 + 6.5 * (i as f64)) * k;
        radial_glow(lx, 88.2, 3.0, "#ffd9a066", "#ffd9a000");
        rect(lx - 1.1, 87.5, 2.2, 1.3, "#ffe4ad");
    }
    // Rainy window marker on top wall edge.
    rect(x0 + 7.55 * k, 86.3, 1.5 * k, 1.1, "#69b0ff");

    // Start door (mint) and end door (coral).
    round_rect(x0 - 2.2, 86.2, 2.4, 8.1, 0.6, "#6fd6c4");
    round_rect(x0 + 139.8, 86.2, 2.4, 8.1, 0.6, "#ff9a8a");

    // Moving player dot with subtle halo.
    let px = x0 + walked * k;
    radial_glow(px, 90.2, 4.2, "#ffffff66", "#ffffff00");
    ell(px, 90.2, 2.2, 2.2, "#ffffff");
    ell(px, 90.2, 0.9, 0.9, "#1c2238");

    if show_seam {
        // The seam: leave through the end door, arrive straight back at the start door.
        line_w(x0 + 141, 85.5, x0 + 141, 78.8, "#ffd447", 0.8);
        line_w(x0 + 141, 78.8, x0 - 1, 78.8, "#ffd447", 0.8, 2.2, 2.0);
        line_w(x0 - 1, 78.8, x0 - 1, 85.5, "#ffd447", 0.8);
        line_w(x0 - 3, 83.2, x0 - 1, 85.5, "#ffd447", 0.8);
        line_w(x0 + 1, 83.2, x0 - 1, 85.5, "#ffd447", 0.8);
        label("the same piece again", 80, 80.5, "#ffd447", 3.9, 1.0);
    }
}

export "looping-hallway" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let change = toggle("change");
    let show_seam = toggle("seam");
    let n = floor(time / LOOP) as i64;
    let phase = time - (n as f64) * LOOP;
    let walked = min(phase * SPEED, L);
    let level = if change { min(n, 5) } else { 0 };
    // Subtle organic footsteps camera bob.
    let bob = 0.036 * abs(sin(phase * 4.4)) - 0.018;

    // Dark at the end door and fading in again at the start. The swap happens in the dark.
    var dark = clamp((walked - (L - 3.0)) / 2.4, 0.0, 1.0);
    if phase > WALK { dark = 1.0; }
    dark = max(dark, 1.0 - clamp(phase / 0.6, 0.0, 1.0));
    let seam_flash = if show_seam && phase < 0.35 { 1.0 - phase / 0.35 } else { 0.0 };

    if gpu_ready() {
        if !built {
            effect = screen_shader(PT_FS);
            built = true;
        }
        fill_screen(effect, Numbers {
            float4 { walked as f32, level as f32, time as f32, bob as f32 },
            float4 { dark as f32, phase as f32, seam_flash as f32, 0.0 },
        });
    } else {
        draw_fallback(walked, level, dark);
    }

    top_down(walked, n, show_seam, dark);

    // Subtle frosted Loop counter badge top-left.
    opacity(0.62);
    round_rect(4.0, 3.8, 36.0, 9.2, 2.0, "#090810");
    opacity(1);
    box(4.0, 3.8, 36.0, 9.2, if level >= 3 { "#ff594d66" } else { "#ffffff33" });
    label("Loop", 7.0, 5.8, "#d4d0e0", 4.6);
    label_number((n + 1) as f64, 0, 29.0, 5.8, if level >= 3 { "#ff8070" } else { "#ffffff" }, 4.6);

    if show_seam && phase < 0.35 {
        opacity(1.0 - phase / 0.35);
        box(1, 1, 158, 72, "#ffd447");
        opacity(1);
    }
}
