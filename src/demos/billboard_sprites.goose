namespace billboard_sprites_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Authentic Populous: The Beginning (1998) Hybrid 3D + 2D Billboard Sprite Engine (2x SSAA):
//   1. Curved 3D planetary terrain raymarched with real depth writing.
//   2. TRUE 3D polygonal Populous tribal huts, warrior lodge, and reincarnation stone circle
//      that rotate in full 3D perspective as you orbit the village and write hardware depth.
//   3. Pre-rendered multi-frame 8-direction animated 2D sprite sheets (Blue Tribe Braves,
//      horned-headdress Shaman with glowing staff, tribal trees, and campfire flames) mounted
//      on camera-facing billboard cards with grounded blob shadows and hardware depth occlusion!

let WATER_LEVEL = 0.28;
let CX = 64.0;
let CY = 64.0;
let FOCAL = 80.0;
let HORIZON = 10.0;
let CURVE = 0.0028;
let HEIGHT_SCALE = 24.0;
let FOLLOWERS = 14;
let FAR_Z = 120.0;

let SS_W = 1920;
let SS_H = 1200;

let BLDG_W = 512;
let BLDG_H = 64;
let SM_HUT_START = 0;      let SM_HUT_CNT = 2064;
let SM_LODGE_START = 2064; let SM_LODGE_CNT = 2736;
let SM_SHRINE_START = 4800; let SM_SHRINE_CNT = 3120;

// ---- PASS 1A: Raymarched Curved Populous Planet Terrain ----
let TERRAIN_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_tex_map;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_cam;    // cam_x, cam_y, cam_h, orbit
        vec4 u_dir;    // fwd_x, fwd_y, right_x, right_y
        vec4 u_info;   // time, 0, 0, 0
    };

    const float FOCAL_C = 80.0;
    const float HORIZ_C = 10.0;
    const float CURVE_C = 0.0028;
    const float HSCALE_C = 24.0;
    const float WATER_C = 0.28;
    const float FAR_DEPTH = 120.0;
    const vec2 VILLAGE_C = vec2(64.0, 64.0);

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float noise2(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 w = f * f * (3.0 - 2.0 * f);
        return mix(
            mix(hash12(i), hash12(i + vec2(1.0, 0.0)), w.x),
            mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), w.x),
            w.y
        );
    }

    float sample_h(vec2 wp) {
        return texture(u_tex_map, wp / 128.0).r * HSCALE_C;
    }

    vec3 sky_col(vec2 p, float limb, float orbit, float now) {
        // The world is a small ball, so evening air is only a thin shell above the edge of it.
        float up = max(limb - p.y, 0.0);
        vec3 col = mix(vec3(0.085, 0.050, 0.20), vec3(0.020, 0.018, 0.075), smoothstep(0.0, 30.0, up));
        col += vec3(1.0, 0.42, 0.20) * exp(-up * 0.16) * 0.85 + vec3(0.75, 0.20, 0.42) * exp(-up * 0.07) * 0.42;
        vec2 sp = vec2(p.x + orbit * 82.0, p.y);
        float dust = noise2(sp * 0.05) * 0.6 + noise2(sp * 0.13 + 4.0) * 0.4;
        col += vec3(0.22, 0.10, 0.36) * smoothstep(0.45, 0.85, dust) * 0.7;
        for (int i = 0; i < 2; i++) {
            vec2 g = sp * (0.55 + 0.6 * float(i)), cell = floor(g);
            float h = hash12(cell + float(i) * 17.0);
            vec2 ctr = vec2(hash12(cell + 7.1), hash12(cell + 31.4)) * 0.6 + 0.2;
            float d = length(fract(g) - ctr), tw = 0.6 + 0.4 * sin(now * (1.2 + h * 3.0) + h * 45.0);
            col += mix(vec3(0.76, 0.88, 1.0), vec3(1.0, 0.85, 0.66), fract(h * 19.1)) * step(0.72, h) * exp(-d * d * 220.0) * tw * smoothstep(2.0, 14.0, up);
        }
        // A ringed neighbour hangs in the sky. It moves the other way when the camera turns.
        vec2 q = vec2(mod(sp.x - 40.0, 260.0) - 130.0, p.y - 13.0) / 9.0;
        q = vec2(q.x * 0.94 + q.y * 0.34, -q.x * 0.34 + q.y * 0.94);
        float r = length(q), ring = length(vec2(q.x, q.y * 3.6));
        float bands = smoothstep(1.35, 1.42, ring) * smoothstep(2.05, 1.98, ring) * (0.45 + 0.55 * noise2(vec2(ring * 14.0, 1.0)));
        if (q.y < 0.0 || r > 1.0) { if (q.y < 0.0) col = mix(col, vec3(0.95, 0.72, 0.56), bands * 0.7); }
        if (r < 1.0) {
            vec3 n = vec3(q, sqrt(1.0 - r * r));
            vec3 stripe = mix(vec3(0.85, 0.42, 0.36), vec3(1.0, 0.76, 0.52), noise2(vec2(q.y * 7.0 + noise2(q * 3.0), 3.0)));
            col = mix(col, stripe * (0.10 + 1.0 * clamp(dot(n, normalize(vec3(-0.7, 0.35, 0.5))), 0.0, 1.0)), smoothstep(1.0, 0.97, r));
        }
        if (q.y >= 0.0) col = mix(col, vec3(0.95, 0.72, 0.56), bands * 0.8);
        return col;
    }

    float sun_reaches(vec2 wp, float height, vec3 sun) {
        float open = 1.0;
        for (int i = 1; i < 12; i++) {
            float far = float(i) * 0.75;
            open = min(open, 0.5 + (height + sun.z / length(sun.xy) * far - sample_h(wp + normalize(sun.xy) * far)) * 1.4);
        }
        return smoothstep(0.0, 1.0, open);
    }

    void main() {
        float now = u_info.x;
        vec2 cam = u_cam.xy;
        float cam_h = u_cam.z;
        float orbit = u_cam.w;
        vec2 fwd = u_dir.xy;
        vec2 right = u_dir.zw;

        vec2 p = uv * vec2(160.0, 100.0);
        float side = (p.x - 80.0) / FOCAL_C;
        float down = (p.y - HORIZ_C) / FOCAL_C;
        vec2 ray_dir = fwd + right * side;
        float bend = CURVE_C * (1.0 + side * side);
        float limb = HORIZ_C + 2.0 * sqrt(max(cam_h * bend, 0.0)) * FOCAL_C;
        float far_lim = sqrt(max(cam_h / bend, 1.0)) * 1.04;

        vec3 col = sky_col(p, limb, orbit, now);
        float hit_z = FAR_DEPTH;

        if (down > 0.0) {
            float z = 3.0;
            float prev_z = z;
            bool hit = false;
            for (int i = 0; i < 150; i++) {
                if (z >= far_lim) break;
                vec2 wp = cam + ray_dir * z;
                float ray_y = cam_h - down * z + bend * z * z;
                float th = sample_h(wp);
                if (ray_y <= th) {
                    hit = true;
                    break;
                }
                prev_z = z;
                z += 0.24 + z * 0.018;
            }

            if (hit) {
                float lo = prev_z;
                float hi = z;
                for (int j = 0; j < 5; j++) {
                    float mid = 0.5 * (lo + hi);
                    vec2 wp = cam + ray_dir * mid;
                    float ray_y = cam_h - down * mid + bend * mid * mid;
                    if (ray_y <= sample_h(wp)) hi = mid;
                    else lo = mid;
                }
                hit_z = hi;
                vec2 wp = cam + ray_dir * hit_z;
                vec4 dat = texture(u_tex_map, wp / 128.0);
                float h = dat.r;
                float raw_h = dat.g;
                float village = dat.b;

                float e = 1.0 / 128.0;
                vec2 tc = wp / 128.0;
                float hL = texture(u_tex_map, tc - vec2(e, 0.0)).r;
                float hR = texture(u_tex_map, tc + vec2(e, 0.0)).r;
                float hU = texture(u_tex_map, tc - vec2(0.0, e)).r;
                float hD = texture(u_tex_map, tc + vec2(0.0, e)).r;
                vec3 norm = normalize(vec3((hL - hR) * 16.0, (hU - hD) * 16.0, 1.0));
                vec3 sun = normalize(vec3(-0.62, -0.50, 0.42));
                float ndl = clamp(dot(norm, sun), 0.0, 1.0) * sun_reaches(wp, h * HSCALE_C + 0.2, sun);
                float broad = noise2(wp * 0.33), grain = noise2(wp * 2.2) * 0.6 + noise2(wp * 6.5) * 0.4;
                vec3 lit = vec3(1.25, 0.74, 0.40) * 1.55 * ndl + mix(vec3(0.20, 0.17, 0.34), vec3(0.30, 0.30, 0.50), norm.z);

                vec3 surf;
                if (h <= WATER_C + 0.005) {
                    float deep = clamp((WATER_C - raw_h) * 5.2, 0.0, 1.0);
                    vec2 w = vec2(noise2(wp * 1.3 + now * 0.5) - 0.5, noise2(wp * 1.3 + 9.0 - now * 0.4) - 0.5);
                    surf = mix(vec3(0.12, 0.46, 0.52), vec3(0.03, 0.13, 0.32), deep);
                    vec3 view = normalize(vec3(ray_dir, -down));
                    vec3 back = reflect(view, normalize(vec3(w * 0.55, 1.0)));
                    surf = mix(surf, mix(vec3(0.95, 0.46, 0.34), vec3(0.24, 0.16, 0.42), clamp(back.z * 1.6, 0.0, 1.0)), 0.25 + 0.6 * pow(1.0 - max(back.z, 0.0), 3.0));
                    surf += vec3(1.5, 0.95, 0.5) * pow(max(dot(back, sun), 0.0), 60.0);
                    float line = 0.5 + 0.5 * sin((WATER_C - raw_h) * 150.0 + now * 1.8 + grain * 4.0);
                    surf = mix(surf, vec3(1.0, 0.88, 0.80), exp(-max(WATER_C - raw_h, 0.0) * 42.0) * (0.35 + 0.65 * line));
                } else {
                    vec3 sand = vec3(0.86, 0.66, 0.42) * (0.85 + 0.25 * grain);
                    float ht = clamp((h - 0.34) / 0.5, 0.0, 1.0);
                    vec3 grass = mix(mix(vec3(0.20, 0.40, 0.10), vec3(0.42, 0.52, 0.12), broad), vec3(0.16, 0.32, 0.16), ht);
                    // Tufts: short light strokes, finer near the camera.
                    float blades = noise2(wp * vec2(9.0, 9.0)) * noise2(wp * 23.0);
                    grass *= 0.72 + 1.1 * blades;
                    vec2 cell = floor(wp * 2.6), f = fract(wp * 2.6) - 0.3 - 0.4 * vec2(hash12(cell + 1.0), hash12(cell + 2.0));
                    float bloom = hash12(cell + 4.0);
                    if (bloom > 0.80 && length(f) < 0.12 && noise2(wp * 0.6 + 7.0) > 0.45) grass = bloom > 0.93 ? vec3(1.0, 0.82, 0.30) : bloom > 0.87 ? vec3(0.95, 0.95, 0.92) : vec3(0.95, 0.40, 0.55);
                    // Bare rock shows where it is steep.
                    float steep = smoothstep(0.80, 0.66, norm.z + 0.10 * (grain - 0.5));
                    grass = mix(grass, mix(vec3(0.34, 0.25, 0.24), vec3(0.56, 0.42, 0.36), noise2(vec2(h * 60.0, broad * 4.0))), steep);
                    surf = mix(sand, grass, smoothstep(0.30, 0.37, h + 0.03 * (grain - 0.5)));
                    // Trodden earth in the village, with a path to every hut.
                    vec2 v = mod(wp - VILLAGE_C + 64.0, 128.0) - 64.0;
                    float trod = village;
                    for (int b = 0; b < 3; b++) {
                        float ba = 0.6 + float(b) * 2.1;
                        vec2 to = vec2(cos(ba), sin(ba));
                        float s = dot(v, to);
                        trod = max(trod, smoothstep(1.5, 0.5, abs(dot(v, vec2(-to.y, to.x)) + 0.5 * sin(s * 0.7))) * step(0.0, s) * step(s, 12.5));
                    }
                    surf = mix(surf, vec3(0.56, 0.38, 0.24) * (0.75 + 0.45 * grain), smoothstep(0.25, 0.75, trod + 0.3 * (grain - 0.5)));
                    surf *= lit;
                }

                // Soft grounded ambient occlusion beneath the 3 true-3D Populous village huts!
                vec2 dv = mod(wp - VILLAGE_C + 64.0, 128.0) - 64.0;
                for (int b = 0; b < 3; b++) {
                    float ba = 0.6 + float(b) * 2.1;
                    vec2 bh = vec2(cos(ba), sin(ba)) * 13.0;
                    float bd = length(dv - bh);
                    surf *= (1.0 - 0.38 * exp(-bd * bd / 11.5));
                }

                // Warm flickering campfire light pool on the village clearing
                float vd2 = dot(dv, dv);
                float flick = 0.86 + 0.14 * sin(now * 10.5) + 0.07 * sin(now * 23.0);
                surf += vec3(1.0, 0.48, 0.12) * exp(-vd2 / 44.0) * 0.75 * flick;

                float fog = smoothstep(0.48, 1.0, hit_z / far_lim);
                vec3 fog_col = vec3(0.86, 0.46, 0.40);
                col = mix(surf, fog_col, fog * 0.80);
                col = pow(clamp(col, 0.0, 4.0), vec3(0.92));
            }
        }

        gl_FragDepth = clamp(hit_z / FAR_DEPTH, 0.0, 1.0);
        col += (hash12(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

// ---- PASS 1B: TRUE 3D POLYGONAL POPULOUS BUILDINGS (EXACT CURVED-PLANET PROJECTION & DEPTH!) ----
let BLDG_VS = embed_shader("vert", """
    #version 450
    layout(set = 0, binding = 0) uniform sampler2D u_bldg;
    layout(set = 1, binding = 0) uniform BldgVertU {
        vec4 u_cam;   // cam_x, cam_y, cam_h, 0
        vec4 u_dir;   // fwd_x, fwd_y, right_x, right_y
        vec4 u_inst;  // inst_x, inst_y, inst_ground_h, yaw
        vec4 u_meta;  // vtx_offset, scale, 0, 0
    };

    layout(location = 0) out vec3 v_wpos;   // planet (wx, wy, wh)
    layout(location = 1) out vec3 v_wnrm;   // planet normal (nx, ny, nh)
    layout(location = 2) out vec3 v_col;
    layout(location = 3) out float v_z;

    const int H_BAND = 16;
    const float FOCAL_C = 80.0;
    const float HORIZ_C = 10.0;
    const float CURVE_C = 0.0028;

    void main() {
        int vid = gl_VertexIndex + int(u_meta.x + 0.5);
        int tx = vid & 511;
        int ty = vid >> 9;

        vec3 p_hi = texelFetch(u_bldg, ivec2(tx, ty + 0 * H_BAND), 0).rgb;
        vec3 p_lo = texelFetch(u_bldg, ivec2(tx, ty + 1 * H_BAND), 0).rgb;
        vec3 n_c  = texelFetch(u_bldg, ivec2(tx, ty + 2 * H_BAND), 0).rgb;
        vec3 col  = texelFetch(u_bldg, ivec2(tx, ty + 3 * H_BAND), 0).rgb;

        vec3 pos_q = floor(p_hi * 255.0 + 0.5) * 256.0 + floor(p_lo * 255.0 + 0.5);
        vec3 pos_b = (pos_q / 65535.0) * 16.0 - 8.0;
        vec3 nrm_b = normalize(n_c * 2.0 - 1.0);

        float yaw = u_inst.w;
        float sc  = u_meta.y;
        float cy  = cos(yaw);
        float syr = sin(yaw);

        // Map local right-handed Y-up (x, y_up, z) -> curved Populous planet (wx, wy, wh) preserving CCW!
        vec3 lp = pos_b * sc;
        float wx = u_inst.x + (lp.x * cy - lp.z * syr);
        float wy = u_inst.y + (lp.x * syr + lp.z * cy);
        float wh = u_inst.z + lp.y;

        float nx = nrm_b.x * cy - nrm_b.z * syr;
        float ny = nrm_b.x * syr + nrm_b.z * cy;
        float nh = nrm_b.y;

        vec2 d = vec2(wx - u_cam.x, wy - u_cam.y);
        vec2 fwd = u_dir.xy;
        vec2 right = u_dir.zw;
        float z = dot(d, fwd);
        float s = dot(d, right);
        float r2 = dot(d, d);
        float up = u_cam.z - wh + CURVE_C * r2;

        float zp = max(z, 1.0);
        float ndc_x = s / zp;
        float sy_px = HORIZ_C + (up / zp) * FOCAL_C;
        float ndc_y = 1.0 - sy_px / 50.0;
        float z_clip = clamp((z - 0.15) / 120.0, 0.0005, 0.999);

        v_wpos = vec3(wx, wy, wh);
        v_wnrm = normalize(vec3(nx, ny, nh));
        v_col = col;
        v_z = z;

        // Perspective-correct clip coordinates matching TERRAIN_FS & CARD_VS depth identically!
        gl_Position = vec4(ndc_x * zp, ndc_y * zp, z_clip * zp, zp);
    }
    """);

let BLDG_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec3 v_wpos;
    layout(location = 1) in vec3 v_wnrm;
    layout(location = 2) in vec3 v_col;
    layout(location = 3) in float v_z;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform BldgFragU {
        vec4 u_info; // time, 0, 0, 0
    };

    void main() {
        if (v_z < 2.0) discard;
        float now = u_info.x;
        vec3 N = normalize(v_wnrm);
        vec3 sun = normalize(vec3(-0.62, -0.50, 0.42));
        float ndl = clamp(dot(N, sun), 0.0, 1.0);
        float wrap = clamp(dot(N, sun) * 0.72 + 0.28, 0.0, 1.0);

        vec3 albedo = v_col;
        // Detect warm glowing hut hearth doorways/windows & glowing cyan shrine runes!
        bool is_hearth = (albedo.r > 0.94 && albedo.g > 0.54 && albedo.g < 0.72 && albedo.b < 0.28);
        bool is_rune   = (albedo.b > 0.92 && albedo.g > 0.78 && albedo.r < 0.40);

        vec3 lit;
        if (is_hearth) {
            float flick = 0.88 + 0.12 * sin(now * 11.0 + v_wpos.x);
            lit = vec3(1.28, 0.74, 0.22) * flick;
        } else if (is_rune) {
            float pulse = 0.92 + 0.22 * sin(now * 4.2 + v_wpos.x * 0.5);
            lit = vec3(0.30, 0.90, 1.15) * pulse;
        } else {
            // Crisp Populous sunlit wooden & thatched lighting + cool night-sky hemisphere fill!
            vec3 sky_amb = mix(vec3(0.20, 0.16, 0.28), vec3(0.36, 0.34, 0.56), N.z * 0.5 + 0.5);
            lit = albedo * (sky_amb * 0.68 + vec3(1.30, 0.86, 0.54) * (0.10 + 1.05 * wrap));

            // Warm flickering bounce light from central village campfire onto inward-facing 3D walls!
            vec3 fire_p = vec3(64.0, 64.0, 13.5);
            vec3 to_f = fire_p - v_wpos;
            float fd = length(to_f);
            float f_ndl = max(dot(N, to_f / max(fd, 0.001)), 0.0);
            float flick = 0.86 + 0.14 * sin(now * 10.5) + 0.07 * sin(now * 23.0);
            float att = exp(-fd * fd / 280.0);
            lit += albedo * vec3(1.0, 0.52, 0.18) * f_ndl * att * 0.95 * flick;
        }

        // Match TERRAIN_FS atmospheric horizon fog
        float fog = smoothstep(26.0, 88.0, v_z);
        lit = mix(lit, vec3(0.86, 0.46, 0.40), fog * 0.88);
        vec3 final_c = lit / (vec3(1.0) + lit * 0.14);
        color = vec4(clamp(final_c, 0.0, 1.0), 1.0);
    }
    """);

// ---- PASS 1C: 2D BILLBOARD SPRITE CARDS (Pre-Rendered 8-Dir Animated Braves, Shaman, Trees & Fire!) ----
let CARD_VS = embed_shader("vert", """
    #version 450
    layout(set = 1, binding = 0) uniform Cards {
        vec4 u_rect[128];  // cx, feet_y, half_w, height (stage coords 160x100)
        vec4 u_meta[128];  // z, kind (0 brave, 1 shaman, 2 fire, 3 tree, 4 shadow), param1 (row/variant), param2 (mirror+phase)
    };
    layout(location = 0) out vec2 v_uv;
    layout(location = 1) out vec4 v_meta;

    void main() {
        int id = gl_VertexIndex / 6;
        int c = gl_VertexIndex % 6;
        vec2 corner;
        if (c == 0) corner = vec2(0.0, 0.0);
        else if (c == 1) corner = vec2(1.0, 0.0);
        else if (c == 2) corner = vec2(0.0, 1.0);
        else if (c == 3) corner = vec2(1.0, 0.0);
        else if (c == 4) corner = vec2(1.0, 1.0);
        else corner = vec2(0.0, 1.0);

        vec4 r = u_rect[id];
        vec4 m = u_meta[id];
        float sx = r.x + (corner.x * 2.0 - 1.0) * r.z;
        // Ground sprite feet flush into the blob shadow (accounts for small bottom margin in 128x128 ortho cells)
        float foot_sink = (m.y < 1.5) ? (r.w * 0.085) : ((m.y < 2.5) ? (r.w * 0.14) : (r.w * 0.05));
        float sy = m.y > 3.5
            ? (r.y + (corner.y * 2.0 - 1.0) * r.w)
            : (r.y + foot_sink - (1.0 - corner.y) * r.w);

        v_uv = corner;
        v_meta = m;
        float z_clip = clamp((m.x - 1.25) / 120.0, 0.0005, 0.999);
        gl_Position = vec4(sx / 80.0 - 1.0, 1.0 - sy / 50.0, z_clip, 1.0);
    }
    """);

let CARD_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 v_uv;
    layout(location = 1) in vec4 v_meta;
    layout(location = 0) out vec4 color;

    layout(set = 2, binding = 0) uniform sampler2D u_brave;
    layout(set = 2, binding = 1) uniform sampler2D u_shaman;
    layout(set = 2, binding = 2) uniform sampler2D u_props;

    layout(set = 3, binding = 0) uniform CardScene {
        vec4 u_time;  // time, 0, 0, 0
    };

    void main() {
        float now = u_time.x;
        float z = v_meta.x;
        int kind = int(v_meta.y + 0.5);
        float p1 = v_meta.z;
        float p2 = v_meta.w;

        float fog = smoothstep(28.0, 92.0, z);
        vec3 fog_col = vec3(0.86, 0.46, 0.40);

        // Grounded perspective-foreshortened Blob Shadow card!
        if (kind == 4) {
            vec2 q = v_uv * 2.0 - 1.0;
            float r2 = dot(q, q);
            if (r2 > 1.0) discard;
            float a = exp(-r2 * 3.1) * (1.0 - r2) * 0.56 * (1.0 - fog * 0.72);
            color = vec4(0.03, 0.07, 0.05, a);
            return;
        }

        vec4 tex_c = vec4(0.0);

        if (kind == 0 || kind == 1) {
            // Pre-rendered 5-row x 6-col animated Populous Brave / Shaman sprite sheet!
            // Mirror horizontally when walking right (p2 < 0) since sheet side views walk left.
            float u = (p2 < 0.0) ? (1.0 - v_uv.x) : v_uv.x;
            float v = v_uv.y;
            float row = clamp(floor(p1 + 0.5), 0.0, 4.0);
            float phase = abs(p2);
            float frame = mod(floor(now * 9.5 + phase), 6.0);
            // Inset half-texel inside cell to prevent atlas bleed across frames!
            vec2 cell_uv = vec2((frame + clamp(u, 0.015, 0.985)) / 6.0,
                                (row   + clamp(v, 0.015, 0.985)) / 5.0);
            tex_c = (kind == 1) ? texture(u_shaman, cell_uv) : texture(u_brave, cell_uv);
            if (tex_c.a < 0.08) discard;
            // Warm flickering village firelight bounce on nearby walking followers!
            float flick = 0.88 + 0.12 * sin(now * 10.5);
            tex_c.rgb *= vec3(1.05, 0.88, 0.84);
            tex_c.rgb *= (1.0 + vec3(0.30, 0.13, 0.0) * (1.0 - smoothstep(14.0, 34.0, z)) * flick);
        } else if (kind == 2) {
            // Animated 4-frame roaring Campfire Flames inside the 3D stone firepit!
            float frame = mod(floor(now * 10.0), 4.0);
            vec2 cell_uv = vec2((frame + clamp(v_uv.x, 0.02, 0.98)) / 4.0,
                                (1.0   + clamp(v_uv.y, 0.02, 0.98)) / 2.0);
            tex_c = texture(u_props, cell_uv);
            if (tex_c.a < 0.04) discard;
            // Bright self-luminous fire + soft warm glow
            tex_c.rgb *= 1.18;
            color = vec4(mix(tex_c.rgb, fog_col, fog * 0.45), tex_c.a);
            return;
        } else {
            // Pre-rendered Populous Island Trees (oak, emerald cluster, conifer pine, coastal palm!)
            float variant = mod(floor(p1 + 0.5), 4.0);
            float u = (p2 < 0.0) ? (1.0 - v_uv.x) : v_uv.x;
            vec2 cell_uv = vec2((variant + clamp(u, 0.02, 0.98)) / 4.0,
                                (0.0     + clamp(v_uv.y, 0.02, 0.98)) / 2.0);
            tex_c = texture(u_props, cell_uv);
            if (tex_c.a < 0.12) discard;
            // Evening light: warm on one side of the crown, violet on the other.
            float side = clamp(0.62 - (v_uv.x - 0.5) * 1.1 - (v_uv.y - 0.4) * 0.5, 0.0, 1.0);
            tex_c.rgb *= mix(vec3(0.42, 0.38, 0.66), vec3(1.28, 0.92, 0.56), side);
        }

        tex_c.rgb = mix(tex_c.rgb, fog_col, fog * 0.88);
        color = vec4(clamp(tex_c.rgb, 0.0, 1.0), tex_c.a);
    }
    """);

// ---- PASS 2: Crisp 4-Tap 2x SSAA Downsample Blit ----
let BLIT_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_ssaa;

    void main() {
        vec2 dx = vec2(0.25 / 960.0, 0.0);
        vec2 dy = vec2(0.0, 0.25 / 600.0);
        vec3 c = 0.25 * (
            textureLod(u_ssaa, uv - dx - dy, 0.0).rgb +
            textureLod(u_ssaa, uv + dx - dy, 0.0).rgb +
            textureLod(u_ssaa, uv - dx + dy, 0.0).rgb +
            textureLod(u_ssaa, uv + dx + dy, 0.0).rgb
        );
        color = vec4(clamp(c, 0.0, 1.0), 1.0);
    }
    """);

struct TerrainNumbers {
    cam: float4,
    dir: float4,
    info: float4,
}
struct BldgVertU {
    cam: float4,
    dir: float4,
    inst: float4,
    meta: float4,
}
struct BldgFragU {
    info: float4,
}
struct CardVertNumbers {
    rects: float4[128],
    meta: float4[128],
}
struct CardFragNumbers {
    time: float4,
}

var terrain_pipe = gfx::Pipeline { 0 };
var bldg_pipe = gfx::Pipeline { 0 };
var card_depth_pipe = gfx::Pipeline { 0 };
var card_nodepth_pipe = gfx::Pipeline { 0 };
var blit_pipe = gfx::Pipeline { 0 };

var map_tex = gfx::Texture { 0 };
var bldg_tex = gfx::Texture { 0 };
var brave_tex = gfx::Texture { 0 };
var shaman_tex = gfx::Texture { 0 };
var props_tex = gfx::Texture { 0 };
var ssaa_color = gfx::Texture { 0 };
var ssaa_depth = gfx::Texture { 0 };

var map_smp = gfx::Sampler { 0 };
var near_smp = gfx::Sampler { 0 };
var lin_smp = gfx::Sampler { 0 };

var built = false;
var r_bldg = false;
var r_brave = false;
var r_shaman = false;
var r_props = false;

var heights: f64[16384] = [0.0; 16384];
var map_rgba: u8[65536] = [0; 65536];

// Billboard sprite entities: 0=Brave, 1=Shaman, 2=Campfire flames, 3=Tree
// (Buildings are NO LONGER 2D cards — they are rendered as true 3D polygonal meshes in Pass 1B!)
var kind: i64[64] = [0; 64];
var wx: f64[64] = [0.0; 64];
var wy: f64[64] = [0.0; 64];
var face_x: f64[64] = [1.0; 64];
var face_y: f64[64] = [0.0; 64];
var walk_r: f64[16] = [0.0; 16];
var walk_w: f64[16] = [0.0; 16];
var walk_phase: f64[16] = [0.0; 16];
var seen_z: f64[64] = [0.0; 64];
var seen_x: f64[64] = [0.0; 64];
var seen_y: f64[64] = [0.0; 64];
var seen_ground: f64[64] = [0.0; 64];
var order: i64[64] = [0; 64];
var total = 0;

// True 3D Populous Buildings: 3 tribal huts/lodge ringing the village + 1 central Reincarnation Shrine!
var bldg_x: f64[4] = [0.0; 4];
var bldg_y: f64[4] = [0.0; 4];
var bldg_yaw: f64[4] = [0.0; 4];
var bldg_type: i64[4] = [0; 4]; // 0=hut_small, 1=hut_large, 2=shrine

fn mix(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }
fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

fn lattice(ix: i64, iy: i64, n: i64, octave: i64) -> f64 {
    let x = ((ix % n) + n) % n;
    let y = ((iy % n) + n) % n;
    let s = sin(x * 127.1 + y * 311.7 + octave * 74.7 + 13.37) * 43758.5453;
    return s - floor(s);
}

fn noise(x: f64, y: f64, n: i64, octave: i64) -> f64 {
    let fx = floor(x);
    let fy = floor(y);
    let tx = x - fx;
    let ty = y - fy;
    let ux = tx * tx * (3.0 - 2.0 * tx);
    let uy = ty * ty * (3.0 - 2.0 * ty);
    let ix = fx as i64;
    let iy = fy as i64;
    let a = mix(lattice(ix, iy, n, octave), lattice(ix + 1, iy, n, octave), ux);
    let b = mix(lattice(ix, iy + 1, n, octave), lattice(ix + 1, iy + 1, n, octave), ux);
    return mix(a, b, uy);
}

fn terrain_noise(mx: i64, my: i64) -> f64 {
    var sum = 0.0;
    var amp = 0.5;
    var total_amp = 0.0;
    var n = 4;
    for o in 4 {
        let s = n / 128.0;
        sum = sum + amp * noise(mx * s, my * s, n, o);
        total_amp = total_amp + amp;
        amp = amp * 0.5;
        n = n * 2;
    }
    return sum / total_amp;
}

fn cell(x: i64, y: i64) -> i64 { (((y % 128) + 128) % 128) * 128 + ((x % 128) + 128) % 128 }

fn raw_height(x: i64, y: i64) -> f64 {
    let n = terrain_noise(x, y);
    var h = clamp((n - 0.3) * 1.5 + 0.3, 0.0, 1.0);
    let vx = x - CX;
    let vy = y - CY;
    h = mix(0.5, h, smoothstep(14.5, 27.0, sqrt(vx * vx + vy * vy)));
    let lx = x - (CX + 31.0);
    let ly = y - (CY - 15.0);
    h = mix(0.14, h, smoothstep(6.0, 13.0, sqrt(lx * lx + ly * ly)));
    return h;
}

fn height_at(x: f64, y: f64) -> f64 {
    let fx = floor(x);
    let fy = floor(y);
    let tx = x - fx;
    let ty = y - fy;
    let ix = fx as i64;
    let iy = fy as i64;
    let a = mix(heights[cell(ix, iy)], heights[cell(ix + 1, iy)], tx);
    let b = mix(heights[cell(ix, iy + 1)], heights[cell(ix + 1, iy + 1)], tx);
    return mix(a, b, ty);
}

fn add_object(k: i64, x: f64, y: f64) {
    if total >= 62 { return; }
    kind[total] = k;
    wx[total] = x;
    wy[total] = y;
    total = total + 1;
}

fn build_world() {
    for y in 128 {
        for x in 128 {
            let rh = raw_height(x, y);
            let h = max(rh, WATER_LEVEL);
            let c = cell(x, y);
            heights[c] = h;
            let vx = x - CX;
            let vy = y - CY;
            let village = 1.0 - smoothstep(4.5, 10.5, sqrt(vx * vx + vy * vy));
            let i = c * 4;
            map_rgba[i] = clamp(h * 255.0, 0.0, 255.0) as u8;
            map_rgba[i + 1] = clamp(rh * 255.0, 0.0, 255.0) as u8;
            map_rgba[i + 2] = clamp(village * 255.0, 0.0, 255.0) as u8;
            map_rgba[i + 3] = 255;
        }
    }

    // Place TRUE 3D Populous Tribal Buildings ringing the clearing, doorways facing inward toward firepit!
    for i in 3 {
        let ba = 0.6 + i * 2.1;
        bldg_x[i] = CX + cos(ba) * 13.0;
        bldg_y[i] = CY + sin(ba) * 13.0;
        bldg_yaw[i] = ba + PI; // doorway (+X local) faces inward toward the campfire!
        bldg_type[i] = if i == 1 { 1 } else { 0 }; // 1 Tier-2 Tribal Lodge + 2 Tier-1 Huts!
    }
    // Central 3D Reincarnation Stone Circle & Firepit logs
    bldg_x[3] = CX;
    bldg_y[3] = CY;
    bldg_yaw[3] = 0.0;
    bldg_type[3] = 2;

    total = 0;
    // 14 animated 2D sprite followers (3 Iconic Shamans + 11 Blue Tribe Braves!)
    for i in FOLLOWERS {
        walk_r[i] = if i >= FOLLOWERS - 4 { 21.5 + (i % 2) * 3.0 } else { 5.4 + (i % 5) * 1.15 };
        let dir = if i % 3 == 0 { -1.0 } else { 1.0 };
        walk_w[i] = dir * (1.85 + (i % 4) * 0.25) / walk_r[i];
        walk_phase[i] = i * 2.35;
        let is_shaman = (i == 0 || i == 5 || i == 11);
        add_object(if is_shaman { 1 } else { 0 }, CX, CY);
    }
    // Animated 2D Campfire flame card right inside the 3D stone firepit!
    add_object(2, CX, CY);

    // 24 pre-rendered 2D Populous Trees across the rolling curved hills
    var placed = 0;
    for i in 220 {
        let tx = CX + (lattice(i, i / 128 + 3, 128, 31) - 0.5) * 78.0;
        let ty = CY + (lattice(i, i / 128 + 7, 128, 32) - 0.5) * 78.0;
        let dx = tx - CX;
        let dy = ty - CY;
        let h = height_at(tx, ty);
        if placed < 44 && dx * dx + dy * dy > 19.5 * 19.5 && h > 0.39 {
            add_object(3, tx, ty);
            placed = placed + 1;
        }
    }
}

fn follower_x(i: i64, t: f64) -> f64 {
    let a = walk_phase[i] + walk_w[i] * t;
    return CX + cos(a) * (walk_r[i] + 0.75 * sin(t * 0.6 + i));
}

fn follower_y(i: i64, t: f64) -> f64 {
    let a = walk_phase[i] + walk_w[i] * t;
    return CY + sin(a) * (walk_r[i] + 0.75 * sin(t * 0.6 + i));
}

fn direction_view(fx: f64, fy: f64, dx: f64, dy: f64) -> i64 {
    let len = max(sqrt(dx * dx + dy * dy), 0.0001);
    let along = (fx * dx + fy * dy) / len;
    let across = (fx * -dy + fy * dx) / len;
    let angle = atan2(across, -along);
    return floor(angle / (PI / 4.0) + 0.5) as i64;
}

export "billboard-sprites" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        build_world();
        ssaa_color = gfx::texture2d(SS_W, SS_H, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        ssaa_depth = gfx::depth_target(SS_W, SS_H);
        map_tex = gfx::texture2d(128, 128);
        bldg_tex = gfx::texture2d(BLDG_W, BLDG_H);
        brave_tex = gfx::texture2d(768, 640);
        shaman_tex = gfx::texture2d(768, 640);
        props_tex = gfx::texture2d(512, 256);

        map_smp = gfx::sampler(gfx::LINEAR, gfx::REPEAT);
        near_smp = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
        lin_smp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        gfx::update_texture(map_tex, map_rgba[..]);

        terrain_pipe = gfx::pipeline(SCREEN_VS, TERRAIN_FS, gfx::PipelineDesc {
            depth_test: true,
            depth_write: true,
            depth_compare: gfx::COMPARE_ALWAYS,
            ..
        });
        bldg_pipe = gfx::pipeline(BLDG_VS, BLDG_FS, gfx::PipelineDesc {
            cull: gfx::CULL_BACK,
            depth_test: true,
            depth_write: true,
            depth_compare: gfx::COMPARE_LESS,
            ..
        });
        card_depth_pipe = gfx::pipeline(CARD_VS, CARD_FS, gfx::PipelineDesc {
            depth_test: true,
            depth_write: false,
            depth_compare: gfx::COMPARE_LESS,
            blend: gfx::BLEND_ALPHA,
            ..
        });
        card_nodepth_pipe = gfx::pipeline(CARD_VS, CARD_FS, gfx::PipelineDesc {
            depth_test: false,
            depth_write: false,
            blend: gfx::BLEND_ALPHA,
            ..
        });
        blit_pipe = gfx::pipeline(SCREEN_VS, BLIT_FS, gfx::PipelineDesc {
            depth_test: false,
            depth_write: false,
            ..
        });
        if terrain_pipe.id == 0 || bldg_pipe.id == 0 || card_depth_pipe.id == 0 || card_nodepth_pipe.id == 0 || blit_pipe.id == 0 {
            gpu_complain();
        }
        built = true;
    }

    if !r_bldg   { r_bldg   = gpu_upload_art(bldg_tex.id, "blender/populous-buildings-mesh.png"); }
    if !r_brave  { r_brave  = gpu_upload_art(brave_tex.id, "blender/populous-brave-sheet.png"); }
    if !r_shaman { r_shaman = gpu_upload_art(shaman_tex.id, "blender/populous-shaman-sheet.png"); }
    if !r_props  { r_props  = gpu_upload_art(props_tex.id, "blender/populous-props-sheet.png"); }

    let use_frames = toggle("frames");
    let depth_test = toggle("depth");
    let shadows = toggle("shadows");

    let orbit = if hover { (px - 80.0) / 80.0 * 2.6 + 0.8 } else { time * 0.24 + 0.5 };
    let fwd_x = cos(orbit);
    let fwd_y = sin(orbit);
    let right_x = -fwd_y;
    let right_y = fwd_x;
    let cam_x = CX - fwd_x * 23.0;
    let cam_y = CY - fwd_y * 23.0;
    let cam_h = max(0.5 * HEIGHT_SCALE + 12.0, height_at(cam_x, cam_y) * HEIGHT_SCALE + 5.0);

    // Animate 2D followers & Shamans along their village & hill loops
    for i in FOLLOWERS {
        let x = follower_x(i, time);
        let y = follower_y(i, time);
        let nx = follower_x(i, time + 0.1);
        let ny = follower_y(i, time + 0.1);
        let len = max(sqrt((nx - x) * (nx - x) + (ny - y) * (ny - y)), 0.0001);
        wx[i] = x;
        wy[i] = y;
        face_x[i] = (nx - x) / len;
        face_y[i] = (ny - y) / len;
    }

    // Project all visible 2D billboard cards
    var shown = 0;
    for i in total {
        let dx = wx[i] - cam_x;
        let dy = wy[i] - cam_y;
        let z = dx * fwd_x + dy * fwd_y;
        if z > 7.5 && dx * dx + dy * dy < cam_h / CURVE * 0.94 {
            let g = height_at(wx[i], wy[i]) * HEIGHT_SCALE;
            let up = cam_h - g + CURVE * (dx * dx + dy * dy);
            seen_z[i] = z;
            seen_x[i] = 80.0 + (dx * right_x + dy * right_y) / z * FOCAL;
            seen_y[i] = HORIZON + up / z * FOCAL;
            seen_ground[i] = max(up, 1.0);
            order[shown] = i;
            shown = shown + 1;
        }
    }

    // Sort far-to-near for crisp alpha blending
    for a in shown {
        let cur = order[a];
        var b = a;
        while b > 0 && seen_z[order[b - 1]] < seen_z[cur] {
            order[b] = order[b - 1];
            b = b - 1;
        }
        order[b] = cur;
    }

    // Pack blob shadows first, then sorted 2D billboard sprite cards!
    var rects = [float4 { 0.0, 0.0, 0.0, 0.0 }; 128];
    var metas = [float4 { 0.0, 0.0, 0.0, 0.0 }; 128];
    var card_count = 0;

    if shadows {
        for a in shown {
            if card_count >= 128 { break; }
            let i = order[a];
            let k = kind[i];
            if k == 2 { continue; } // campfire casts light, not a dark blob shadow
            let z = seen_z[i];
            let rad = if k == 3 { 2.5 } else if k == 1 { 1.45 } else { 1.25 };
            let rx = rad * FOCAL / z;
            let ry = max(rad * seen_ground[i] * FOCAL / (z * z) * 0.88, 0.75);
            rects[card_count] = float4 { seen_x[i] as f32, seen_y[i] as f32, rx as f32, ry as f32 };
            metas[card_count] = float4 { (z - 0.1) as f32, 4.0, 0.0, 0.0 };
            card_count = card_count + 1;
        }
    }

    for a in shown {
        if card_count >= 128 { break; }
        let i = order[a];
        let k = kind[i];
        let z = seen_z[i];
        let sc = FOCAL / z;
        var half_w = 2.35 * sc;
        var h_card = 4.70 * sc;
        var p1 = 0.0;
        var p2 = 0.0;
        if k == 0 || k == 1 {
            if k == 1 {
                // Iconic Shaman slightly taller so horned headdress & mana staff read cleanly!
                half_w = 2.65 * sc;
                h_card = 5.30 * sc;
            }
            let base_phase = (i as f64) * 1.37 + 0.5;
            if use_frames {
                let sector = direction_view(face_x[i], face_y[i], wx[i] - cam_x, wy[i] - cam_y);
                p1 = abs(sector) as f64;
                // Sheet side frames walk left; mirror horizontally when walking right (sector > 0)!
                p2 = if sector > 0 { -base_phase } else { base_phase };
            } else {
                p1 = 0.0;
                p2 = base_phase;
            }
        } else if k == 2 {
            // Animated roaring 2D Campfire flames inside the central 3D stone firepit
            half_w = 2.15 * sc;
            h_card = 4.50 * sc;
        } else {
            // Pre-rendered Populous billboard trees (4 distinct variants)
            half_w = 3.25 * sc;
            h_card = 6.50 * sc;
            p1 = (i % 4) as f64;
            p2 = if i % 2 == 0 { 1.0 } else { -1.0 };
        }
        rects[card_count] = float4 { seen_x[i] as f32, seen_y[i] as f32, half_w as f32, h_card as f32 };
        metas[card_count] = float4 { z as f32, k as f32, p1 as f32, p2 as f32 };
        card_count = card_count + 1;
    }

    // ---- PASS 1: 2x SSAA Hybrid 3D Planet + True 3D Populous Buildings + 2D Animated Sprite Cards! ----
    gfx::begin_pass(ssaa_color, ssaa_depth, float4 { 0.02, 0.03, 0.10, 1.0 });

    // 1A. Curved 3D Populous Planet Terrain (writes exact hardware depth!)
    gfx::bind(terrain_pipe);
    gfx::bind_texture(gfx::FRAGMENT, 0, map_tex, map_smp);
    gfx::uniforms(gfx::FRAGMENT, 0, TerrainNumbers {
        float4 { cam_x as f32, cam_y as f32, cam_h as f32, orbit as f32 },
        float4 { fwd_x as f32, fwd_y as f32, right_x as f32, right_y as f32 },
        float4 { time as f32, 0.0, 0.0, 0.0 },
    });
    gfx::draw(3);

    // 1B. TRUE 3D POLYGONAL POPULOUS BUILDINGS (rotate in real 3D & occlude 2D sprites in Z-buffer!)
    if r_bldg {
        gfx::bind(bldg_pipe);
        gfx::bind_texture(gfx::VERTEX, 0, bldg_tex, near_smp);
        gfx::uniforms(gfx::FRAGMENT, 0, BldgFragU { float4 { time as f32, 0.0, 0.0, 0.0 } });

        for b in 4 {
            let bx = bldg_x[b];
            let by = bldg_y[b];
            let dx = bx - cam_x;
            let dy = by - cam_y;
            let z = dx * fwd_x + dy * fwd_y;
            if z < 4.0 { continue; }
            let gh = height_at(bx, by) * HEIGHT_SCALE;
            let bt = bldg_type[b];
            let v_start = if bt == 0 { SM_HUT_START } else if bt == 1 { SM_LODGE_START } else { SM_SHRINE_START };
            let v_cnt   = if bt == 0 { SM_HUT_CNT }   else if bt == 1 { SM_LODGE_CNT }   else { SM_SHRINE_CNT };
            let b_sc    = if bt == 2 { 0.92 } else { 1.18 };

            gfx::uniforms(gfx::VERTEX, 0, BldgVertU {
                float4 { cam_x as f32, cam_y as f32, cam_h as f32, 0.0 },
                float4 { fwd_x as f32, fwd_y as f32, right_x as f32, right_y as f32 },
                float4 { bx as f32, by as f32, gh as f32, bldg_yaw[b] as f32 },
                float4 { v_start as f32, b_sc as f32, 0.0, 0.0 },
            });
            gfx::draw(v_cnt);
        }
    }

    // 1C. Animated 8-Direction 2D Billboard Sprites (Braves, Shamans, Campfire Flames, Trees & Blob Shadows!)
    if card_count > 0 && r_brave && r_shaman && r_props {
        gfx::bind(if depth_test { card_depth_pipe } else { card_nodepth_pipe });
        gfx::bind_texture(gfx::FRAGMENT, 0, brave_tex, lin_smp);
        gfx::bind_texture(gfx::FRAGMENT, 1, shaman_tex, lin_smp);
        gfx::bind_texture(gfx::FRAGMENT, 2, props_tex, lin_smp);
        gfx::uniforms(gfx::VERTEX, 0, CardVertNumbers { rects: rects, meta: metas });
        gfx::uniforms(gfx::FRAGMENT, 0, CardFragNumbers { float4 { time as f32, 0.0, 0.0, 0.0 } });
        gfx::draw(card_count * 6);
    }

    gfx::end_pass();

    // ---- PASS 2: Crisp 2x SSAA Downsample to 960x600 ----
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(blit_pipe);
    gfx::bind_texture(gfx::FRAGMENT, 0, ssaa_color, lin_smp);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
