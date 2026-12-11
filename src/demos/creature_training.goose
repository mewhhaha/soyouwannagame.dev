namespace creature_training_lesson;
import stage;
import std;
import math;
import gfx;

// True real-time 3D WebGL2 Black & White-inspired Operant Creature Training engine (2x SSAA).
// Guide a 14-bone rigged 3D Temple Tiger Creature across a sunlit 3D Eden Island with a glowing
// 3D Leash from the sculpted 3D God Hand, watch it pick habits (HELP village, pounce SHEEP,
// hurl ROCK into the 3D bay), and Pet (Click/Space) or Slap (X) while its decaying Eligibility
// Trace (MEMORY) is bright to shift weights and morph it between Angelic Good (floating 3D Halo)
// and Demonic Evil (growing 3D curved obsidian Horns, glowing crimson eyes & stormy sky)!

let LOOP = 24.0;
let STEP = 1.0 / 60.0;
let GRAV = 16.5;

let SS_W = 1920;
let SS_H = 1200;

let WORLD_W = 512;
let WORLD_H = 1145;
let TIGER_W = 512;
let TIGER_H = 205;
let TIGER_VERTS = 20616;

// Submesh vertex ranges inside public/art/blender/bw-world-hand-mesh.png
// (Packed from MIT WebXR anatomical 3D hand + CC0 Quaternius Medieval Village, Nature & Animals packs!)
let SM_TERRAIN_START = 0;       let SM_TERRAIN_CNT = 15390;
let SM_HAND_START = 15390;      let SM_HAND_CNT = 11538;
let SM_BOULDER_START = 26928;   let SM_BOULDER_CNT = 204;
let SM_TREE_START = 27132;      let SM_TREE_CNT = 8664;
let SM_SHEEP_START = 35796;     let SM_SHEEP_CNT = 4296;
let SM_VILL_START = 40092;      let SM_VILL_CNT = 16428;
let SM_COTTAGE_START = 56520;   let SM_COTTAGE_CNT = 17274;
let SM_BUNDLE_START = 73794;    let SM_BUNDLE_CNT = 1464;
let SM_HALO_START = 75258;      let SM_HALO_CNT = 1680;
let SM_COTTAGE2_START = 76938;  let SM_COTTAGE2_CNT = 21486;
let SM_WELL_START = 98424;      let SM_WELL_CNT = 5610;
let SM_PINE_START = 104034;     let SM_PINE_CNT = 5733;
let SM_COW_START = 109767;      let SM_COW_CNT = 7350;

let ACT_HELP = 0;
let ACT_SHEEP = 1;
let ACT_ROCK = 2;

let ST_WALK = 0;
let ST_ACT = 1;
let ST_WAIT = 2;
let ST_PET = 3;
let ST_SLAP = 4;

let FX_MAX = 48;

// Heroic 3D Eden overview camera framing sky + village + meadow + giant 3D Tiger + turquoise bay!
let CAM_EX = 0.55; let CAM_EY = 5.15; let CAM_EZ = 12.2;
let CAM_TX = -0.15; let CAM_TY = 1.65; let CAM_TZ = -0.45;
let CAM_FOV = 38.0 * PI / 180.0;
let CAM_ASP = 1.6;

// ---- PASS 1A: Alignment-Reactive 3D Eden Sky (Angelic Gold <-> Cerulean <-> Stormy Crimson) ----
let SKY_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform SkyU {
        vec4 u_sky; // time, alignment (-1..+1), 0, 0
    };

    float hash21(vec2 p) {
        p = fract(p * vec2(127.1, 311.7));
        p += dot(p, p + 34.5);
        return fract(p.x * p.y);
    }

    float vnoise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
                   mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
    }

    float fbm(vec2 p) {
        float v = 0.0;
        float a = 0.5;
        for (int i = 0; i < 4; i++) {
            v += a * vnoise(p);
            p = p * 2.03 + vec2(17.1, 9.3);
            a *= 0.5;
        }
        return v;
    }

    void main() {
        float t = u_sky.x;
        float align = clamp(u_sky.y, -1.0, 1.0);
        float good = max(0.0, align);
        float evil = max(0.0, -align);

        float h = clamp(1.0 - uv.y / 0.36, 0.0, 1.0);
        vec3 zenith_n = vec3(0.16, 0.49, 0.84);
        vec3 mid_n    = vec3(0.42, 0.74, 0.94);
        vec3 horiz_n  = vec3(0.76, 0.91, 0.96);

        vec3 zenith_g = vec3(0.20, 0.58, 0.94);
        vec3 mid_g    = vec3(0.54, 0.84, 0.98);
        vec3 horiz_g  = vec3(0.98, 0.94, 0.80);

        vec3 zenith_e = vec3(0.14, 0.06, 0.10);
        vec3 mid_e    = vec3(0.38, 0.12, 0.14);
        vec3 horiz_e  = vec3(0.68, 0.28, 0.18);

        vec3 zenith = mix(mix(zenith_n, zenith_g, good), zenith_e, evil);
        vec3 mid_s  = mix(mix(mid_n, mid_g, good), mid_e, evil);
        vec3 horiz  = mix(mix(horiz_n, horiz_g, good), horiz_e, evil);

        vec3 sky = mix(horiz, mid_s, smoothstep(0.0, 0.42, h));
        sky = mix(sky, zenith, smoothstep(0.32, 1.0, h));

        vec2 sun_p = vec2(0.80, 0.09);
        float ds = length((uv - sun_p) * vec2(1.6, 1.0));
        vec3 sun_c = mix(vec3(1.0, 0.95, 0.76), vec3(1.0, 0.36, 0.16), evil);
        sky += sun_c * exp(-ds * 4.2) * (0.45 + 0.25 * good);
        sky += mix(vec3(1.0, 0.99, 0.90), vec3(1.0, 0.55, 0.22), evil) * exp(-ds * 20.0) * 0.80;

        if (uv.y < 0.36) {
            vec2 cp = vec2(uv.x * 5.2 + t * (0.025 + 0.03 * evil), uv.y * 10.5);
            float cl = fbm(cp);
            float c_mask = smoothstep(0.48 - 0.08 * evil, 0.76, cl) * smoothstep(0.34, 0.13, uv.y) * smoothstep(0.0, 0.05, uv.y);
            float cl_lit = smoothstep(0.44, 0.72, fbm(cp + vec2(0.18, -0.18)));
            vec3 c_lo = mix(vec3(0.80, 0.89, 0.96), vec3(0.24, 0.10, 0.12), evil);
            vec3 c_hi = mix(mix(vec3(1.0, 0.98, 0.94), vec3(1.0, 0.97, 0.84), good), vec3(0.76, 0.32, 0.20), evil);
            sky = mix(sky, mix(c_lo, c_hi, cl_lit), c_mask * 0.86);
        }

        if (uv.y > 0.24) {
            vec3 deep_sea = mix(vec3(0.08, 0.48, 0.68), vec3(0.14, 0.14, 0.20), evil);
            sky = mix(sky, deep_sea, smoothstep(0.24, 0.42, uv.y));
        }

        color = vec4(clamp(sky, 0.0, 1.0), 1.0);
    }
    """);

// ---- PASS 1B: SHARED WORLD / PROP / 6-BONE GOD HAND / HALO 3D SHADER ----
let WORLD_VS = embed_shader("vert", """
    #version 450
    layout(set = 0, binding = 0) uniform sampler2D u_mesh;
    layout(set = 1, binding = 0) uniform WorldVertU {
        mat4 u_vp;
        vec4 u_meta;      // x = vtx_offset, y = is_skinned (0 or 1), z = 0, w = 0
        mat4 u_bones[6];
    };

    layout(location = 0) out vec3 v_wpos;
    layout(location = 1) out vec3 v_wnrm;
    layout(location = 2) out vec3 v_col;

    const int H_BAND = 229;

    void main() {
        int vid = gl_VertexIndex + int(u_meta.x + 0.5);
        int tx = vid & 511;
        int ty = vid >> 9;

        vec3 p_hi = texelFetch(u_mesh, ivec2(tx, ty + 0 * H_BAND), 0).rgb;
        vec3 p_lo = texelFetch(u_mesh, ivec2(tx, ty + 1 * H_BAND), 0).rgb;
        vec3 n_c  = texelFetch(u_mesh, ivec2(tx, ty + 2 * H_BAND), 0).rgb;
        vec3 col  = texelFetch(u_mesh, ivec2(tx, ty + 3 * H_BAND), 0).rgb;
        vec3 sk   = texelFetch(u_mesh, ivec2(tx, ty + 4 * H_BAND), 0).rgb;

        vec3 pos_q = floor(p_hi * 255.0 + 0.5) * 256.0 + floor(p_lo * 255.0 + 0.5);
        vec3 pos_b = (pos_q / 65535.0) * 32.0 - 16.0;
        vec3 nrm_b = normalize(n_c * 2.0 - 1.0);

        vec4 wp;
        vec3 wn;
        if (u_meta.y > 0.5) {
            int b0 = min(5, int(floor(sk.r * 255.0 + 0.5)));
            int b1 = min(5, int(floor(sk.g * 255.0 + 0.5)));
            float w0 = sk.b;
            float w1 = 1.0 - w0;
            mat4 m0 = u_bones[b0];
            mat4 m1 = u_bones[b1];
            wp = (m0 * vec4(pos_b, 1.0)) * w0 + (m1 * vec4(pos_b, 1.0)) * w1;
            wn = normalize((mat3(m0) * nrm_b) * w0 + (mat3(m1) * nrm_b) * w1);
        } else {
            mat4 m = u_bones[0];
            wp = m * vec4(pos_b, 1.0);
            wn = normalize(mat3(m) * nrm_b);
        }

        v_wpos = wp.xyz;
        v_wnrm = wn;
        v_col = col;
        gl_Position = u_vp * wp;
    }
    """);

let WORLD_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec3 v_wpos;
    layout(location = 1) in vec3 v_wnrm;
    layout(location = 2) in vec3 v_col;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform WorldFragU {
        vec4 u_flags;   // x = mode (0=prop, 1=terrain, 2=hand, 3=halo), y = align (-1..+1), z = time, w = leash_hi
        vec4 u_cam;     // eye xyz, hand_mode
        vec4 u_sh0;     // tiger_x, tiger_z, 0, radius
        vec4 u_sh1;     // hand_x, hand_z, hand_alt, 1
        vec4 u_sh2;     // rock_x, rock_z, rock_alt, rock_rad
        vec4 u_sh3;     // sheep_x, sheep_z, vill_x, vill_z
    };

    void main() {
        int mode   = int(u_flags.x + 0.5);
        float align = clamp(u_flags.y, -1.0, 1.0);
        float good  = max(0.0, align);
        float evil  = max(0.0, -align);
        float time  = u_flags.z;

        vec3 N = normalize(v_wnrm);
        vec3 V = normalize(u_cam.xyz - v_wpos);
        vec3 L = normalize(vec3(0.58, 0.78, 0.34));
        vec3 H = normalize(L + V);

        if (mode == 3) {
            // Radiant Spinning 3D Angelic Golden Halo above Good Tiger!
            float pulse = 1.05 + 0.22 * sin(time * 4.5);
            vec3 halo_c = mix(vec3(1.0, 0.84, 0.28), vec3(1.0, 0.99, 0.84), clamp(N.y * 0.5 + 0.5, 0.0, 1.0));
            color = vec4(clamp(halo_c * pulse, 0.0, 1.0), 1.0);
            return;
        }

        vec3 albedo = v_col;
        float sh_occ = 1.0;
        vec3 extra = vec3(0.0);

        if (mode == 1) {
            float g1 = sin(v_wpos.x * 3.4 + v_wpos.z * 2.7) * cos(v_wpos.x * 2.1 - v_wpos.z * 3.8);
            albedo *= (1.0 + 0.045 * g1);
            // Subtle moody earth tint when Creature turns Evil!
            albedo = mix(albedo, albedo * vec3(0.76, 0.64, 0.60), evil * 0.45);
            albedo = mix(albedo, albedo * vec3(1.04, 1.06, 0.98), good * 0.25);

            // Static cottage shadows
            vec2 c0 = v_wpos.xz - vec2(-5.2, -1.6);
            vec2 c1 = v_wpos.xz - vec2(-3.0, -3.5);
            vec2 c2 = v_wpos.xz - vec2(-6.3, 0.9);
            sh_occ *= (1.0 - 0.34 * exp(-dot(c0, c0) * 0.42));
            sh_occ *= (1.0 - 0.34 * exp(-dot(c1, c1) * 0.46));
            sh_occ *= (1.0 - 0.32 * exp(-dot(c2, c2) * 0.50));

            // Dynamic 3D Giant Temple Tiger shadow + subtle alignment ground aura!
            vec2 td = v_wpos.xz - u_sh0.xy;
            float td2 = dot(td, td);
            sh_occ *= (1.0 - 0.52 * exp(-td2 * 0.95));
            if (good > 0.20) {
                extra += vec3(1.0, 0.92, 0.55) * exp(-td2 * 0.72) * good * 0.20;
            } else if (evil > 0.20) {
                extra += vec3(0.95, 0.20, 0.12) * exp(-td2 * 0.78) * evil * 0.24;
            }

            // God Hand shadow + subtle golden leash target ring on the ground
            vec2 hd = v_wpos.xz - u_sh1.xy;
            float hd_len = length(hd);
            float h_alt = max(0.0, u_sh1.z);
            float hr = 0.68 + h_alt * 0.14;
            sh_occ *= (1.0 - clamp(0.44 / (1.0 + h_alt * 0.22), 0.10, 0.44) * exp(-(hd_len * hd_len) / (hr * hr * 0.65)));

            // Boulder, Sheep, Villager contact shadows
            if (u_sh2.w > 0.01) {
                vec2 rd = v_wpos.xz - u_sh2.xy;
                float r = u_sh2.w * (1.0 + max(0.0, u_sh2.z) * 0.18);
                sh_occ *= (1.0 - clamp(0.42 / (1.0 + u_sh2.z * 0.28), 0.06, 0.44) * exp(-dot(rd, rd) / max(0.04, r * r * 0.65)));
            }
            vec2 sd = v_wpos.xz - u_sh3.xy;
            vec2 vd = v_wpos.xz - u_sh3.zw;
            sh_occ *= (1.0 - 0.36 * exp(-dot(sd, sd) * 3.8));
            sh_occ *= (1.0 - 0.34 * exp(-dot(vd, vd) * 4.2));
        }

        float wrap_ndl = clamp(dot(N, L) * 0.72 + 0.28, 0.0, 1.0);
        vec3 sky_n = mix(vec3(0.24, 0.34, 0.28), vec3(0.50, 0.72, 0.94), N.y * 0.5 + 0.5);
        vec3 sky_e = mix(vec3(0.22, 0.14, 0.16), vec3(0.46, 0.22, 0.22), N.y * 0.5 + 0.5);
        vec3 sky_amb = mix(sky_n, sky_e, evil * 0.75);
        vec3 sun_col = mix(mix(vec3(1.18, 1.09, 0.90), vec3(1.26, 1.18, 0.96), good), vec3(1.06, 0.68, 0.52), evil * 0.75);

        vec3 lit = albedo * (sky_amb * 0.56 + sun_col * (0.28 + 0.78 * wrap_ndl) * sh_occ);

        if (mode == 2) {
            // Iconic Black & White Alignment-Reactive 3D God Hand!
            // Shifts from radiant ivory/gold (Good) to dark weathered bronze/crimson (Evil)!
            float spec = pow(max(dot(N, H), 0.0), 36.0);
            bool is_gem  = (albedo.b > 0.80 && albedo.r < 0.35);
            bool is_gold = (albedo.r > 0.65 && albedo.g > 0.42 && albedo.b < 0.45);
            if (is_gem) {
                vec3 gc = mix(mix(vec3(0.32, 0.92, 1.0), vec3(1.0, 0.96, 0.55), good), vec3(1.0, 0.18, 0.14), evil);
                lit = gc * (1.28 + 0.25 * sin(time * 5.0));
            } else if (is_gold) {
                lit = mix(lit, lit * vec3(0.85, 0.46, 0.34), evil * 0.55);
                lit += vec3(1.0, 0.88, 0.48) * spec * 0.85;
            } else {
                lit = mix(lit, lit * vec3(0.62, 0.48, 0.46), evil * 0.55);
                float fres = pow(1.0 - max(dot(N, V), 0.0), 2.4);
                vec3 rim_c = mix(vec3(1.0, 0.94, 0.74), vec3(1.0, 0.26, 0.16), evil);
                lit += vec3(1.0, 0.95, 0.82) * spec * 0.32 + rim_c * fres * (0.34 + 0.25 * good + 0.28 * evil);
            }
        } else {
            float fres = pow(1.0 - max(dot(N, V), 0.0), 3.2);
            lit += mix(vec3(0.75, 0.88, 0.95), vec3(0.90, 0.42, 0.30), evil) * fres * 0.14;
            if (mode == 0 && albedo.r > 0.94 && albedo.g > 0.80 && albedo.b < 0.52) {
                lit = vec3(1.32, 1.08, 0.52);
            }
        }

        lit += extra;
        float dist = length(u_cam.xyz - v_wpos);
        float fog = smoothstep(17.0, 44.0, dist);
        vec3 fog_c = mix(mix(vec3(0.68, 0.86, 0.95), vec3(0.88, 0.92, 0.88), good), vec3(0.46, 0.22, 0.20), evil);
        lit = mix(lit, fog_c, fog * 0.55);

        vec3 final_c = lit / (vec3(1.0) + lit * 0.16);
        final_c = pow(max(final_c, 0.0), vec3(0.95));
        color = vec4(clamp(final_c, 0.0, 1.0), 1.0);
    }
    """);

// ---- PASS 1C: 14-BONE RIGGED 3D TEMPLE TIGER CREATURE SHADER (WITH GROWING EVIL HORNS!) ----
let TIGER_VS = embed_shader("vert", """
    #version 450
    layout(set = 0, binding = 0) uniform sampler2D u_tiger;
    layout(set = 1, binding = 0) uniform TigerVertU {
        mat4 u_vp;
        mat4 u_bones[14];
    };

    layout(location = 0) out vec3 v_wpos;
    layout(location = 1) out vec3 v_wnrm;
    layout(location = 2) out vec3 v_col;
    layout(location = 3) out float v_bone;

    const int H_BAND = 41;

    void main() {
        int vid = gl_VertexIndex;
        int tx = vid & 511;
        int ty = vid >> 9;

        vec3 p_hi = texelFetch(u_tiger, ivec2(tx, ty + 0 * H_BAND), 0).rgb;
        vec3 p_lo = texelFetch(u_tiger, ivec2(tx, ty + 1 * H_BAND), 0).rgb;
        vec3 n_c  = texelFetch(u_tiger, ivec2(tx, ty + 2 * H_BAND), 0).rgb;
        vec3 col  = texelFetch(u_tiger, ivec2(tx, ty + 3 * H_BAND), 0).rgb;
        vec3 sk   = texelFetch(u_tiger, ivec2(tx, ty + 4 * H_BAND), 0).rgb;

        vec3 pos_q = floor(p_hi * 255.0 + 0.5) * 256.0 + floor(p_lo * 255.0 + 0.5);
        vec3 pos_b = (pos_q / 65535.0) * 8.0 - 4.0;
        vec3 nrm_b = normalize(n_c * 2.0 - 1.0);

        int b0 = min(13, int(floor(sk.r * 255.0 + 0.5)));
        int b1 = min(13, int(floor(sk.g * 255.0 + 0.5)));
        float w0 = sk.b;
        float w1 = 1.0 - w0;

        mat4 m0 = u_bones[b0];
        mat4 m1 = u_bones[b1];
        vec4 wp = (m0 * vec4(pos_b, 1.0)) * w0 + (m1 * vec4(pos_b, 1.0)) * w1;
        vec3 wn = normalize((mat3(m0) * nrm_b) * w0 + (mat3(m1) * nrm_b) * w1);

        v_wpos = wp.xyz;
        v_wnrm = wn;
        v_col = col;
        v_bone = float(b0);
        gl_Position = u_vp * wp;
    }
    """);

let TIGER_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec3 v_wpos;
    layout(location = 1) in vec3 v_wnrm;
    layout(location = 2) in vec3 v_col;
    layout(location = 3) in float v_bone;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform TigerFragU {
        vec4 u_tf;  // time, alignment (-1..+1), pet_glow, slap_flash
        vec4 u_cam; // eye xyz, 0
    };

    void main() {
        float time  = u_tf.x;
        float align = clamp(u_tf.y, -1.0, 1.0);
        float good  = max(0.0, align);
        float evil  = max(0.0, -align);
        float pet_g = u_tf.z;
        float slp_f = u_tf.w;

        vec3 N = normalize(v_wnrm);
        vec3 V = normalize(u_cam.xyz - v_wpos);
        vec3 L = normalize(vec3(0.58, 0.78, 0.34));
        vec3 H = normalize(L + V);

        bool is_horn = v_bone > 12.5;
        bool is_eye  = (v_bone > 1.5 && v_bone < 2.5 && v_col.r > 0.90 && v_col.g > 0.72 && v_col.b < 0.25);

        // Real-time Black & White Good <-> Evil Creature Fur Transformation!
        vec3 albedo = v_col;
        if (!is_horn && !is_eye) {
            // Good: fur brightens into warm sunlit golden-cream angelic tiger coat!
            vec3 good_fur = mix(albedo, vec3(0.99, 0.92, 0.74), 0.34);
            // Evil: fur chars into smoldering volcanic obsidian-crimson coat with glowing dark stripes!
            vec3 evil_fur = vec3(albedo.r * 0.42 + 0.08, albedo.g * 0.22 + 0.03, albedo.b * 0.20 + 0.04);
            albedo = mix(mix(albedo, good_fur, good), evil_fur, evil);
        }

        float wrap_ndl = clamp(dot(N, L) * 0.72 + 0.28, 0.0, 1.0);
        vec3 sky_amb = mix(vec3(0.32, 0.44, 0.54), vec3(0.38, 0.16, 0.16), evil);
        vec3 sun_col = mix(vec3(1.18, 1.08, 0.90), vec3(1.10, 0.64, 0.46), evil * 0.72);
        vec3 lit = albedo * (sky_amb * 0.56 + sun_col * (0.28 + 0.78 * wrap_ndl));

        float fres = pow(1.0 - max(dot(N, V), 0.0), 2.3);
        if (is_horn) {
            // Obsidian sculpted Evil Horns gleam with fiery inner magma veins!
            float spec = pow(max(dot(N, H), 0.0), 28.0);
            lit += vec3(0.95, 0.32, 0.18) * fres * 0.65 + vec3(1.0, 0.72, 0.55) * spec * 0.55;
        } else if (is_eye) {
            // Expressive amber eyes -> blazing Demon crimson when Evil!
            vec3 eye_g = mix(vec3(1.15, 0.92, 0.22), vec3(1.75, 0.16, 0.08), evil);
            lit = eye_g * (1.0 + 0.20 * evil * sin(time * 8.0));
        } else {
            // Angelic golden rim light when Good / fiery crimson rim when Evil!
            lit += vec3(1.0, 0.94, 0.62) * fres * (0.24 + 0.62 * good);
            lit += vec3(1.0, 0.22, 0.10) * fres * (0.72 * evil);
            // Warm golden praise shimmer when petted / sharp red flash when slapped!
            lit += vec3(1.0, 0.92, 0.55) * pet_g * (0.25 + 0.45 * fres);
            lit += vec3(1.0, 0.22, 0.16) * slp_f * (0.35 + 0.40 * fres);
        }

        vec3 final_c = lit / (vec3(1.0) + lit * 0.16);
        final_c = pow(max(final_c, 0.0), vec3(0.95));
        color = vec4(clamp(final_c, 0.0, 1.0), 1.0);
    }
    """);

// ---- PASS 1D: ALIGNMENT-REACTIVE ANIMATED 3D TURQUOISE OCEAN PLANE ----
let OCEAN_VS = embed_shader("vert", """
    #version 450
    layout(set = 1, binding = 0) uniform OceanVertU { mat4 u_vp; };
    layout(location = 0) out vec3 v_wpos;
    void main() {
        vec2 corners[6] = vec2[6](
            vec2(-75.0, -75.0), vec2(75.0, -75.0), vec2(75.0, 75.0),
            vec2(-75.0, -75.0), vec2(75.0, 75.0), vec2(-75.0, 75.0)
        );
        vec2 xz = corners[gl_VertexIndex];
        vec3 wp = vec3(xz.x, 0.0, xz.y);
        v_wpos = wp;
        gl_Position = u_vp * vec4(wp, 1.0);
    }
    """);

let OCEAN_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec3 v_wpos;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform OceanFragU {
        vec4 u_time;    // time, alignment, 0, 0
        vec4 u_cam;     // eye xyz, 0
        vec4 u_splash;  // sx, sz, age, active
    };

    float island_height(float x, float z) {
        float dx = (x + 2.2) / 7.8;
        float dz = (z + 0.5) / 6.8;
        float r2 = dx * dx + dz * dz;
        float cx = (x - 4.4) / 3.4;
        float cz = (z - 0.5) / 4.2;
        float cove = 0.72 * exp(-(cx * cx + cz * cz));
        float lobe = 0.08 * sin(x * 0.48 + 0.5) * cos(z * 0.52 - 0.2);
        float base = 1.48 * exp(-r2 * 1.25) - 0.42 - cove + lobe * exp(-r2 * 0.6);
        float h1x = (x + 5.8) / 4.0; float h1z = (z + 4.8) / 3.4;
        float h2x = (x + 0.8) / 3.4; float h2z = (z + 5.5) / 2.8;
        float h3x = (x + 6.6) / 3.2; float h3z = (z - 1.2) / 3.2;
        float hill1 = 2.05 * exp(-(h1x * h1x + h1z * h1z));
        float hill2 = 1.20 * exp(-(h2x * h2x + h2z * h2z));
        float hill3 = 0.75 * exp(-(h3x * h3x + h3z * h3z));
        return max(-1.35, base + hill1 + hill2 + hill3);
    }

    void main() {
        float t = u_time.x;
        float align = clamp(u_time.y, -1.0, 1.0);
        float good = max(0.0, align);
        float evil = max(0.0, -align);

        vec2 p = v_wpos.xz;
        float h = island_height(p.x, p.y);
        float depth = max(0.0, -h);

        float w1 = sin(p.x * 1.45 + p.y * 0.85 + t * 2.1);
        float w2 = cos(p.x * 2.35 - p.y * 1.95 - t * 2.7);
        vec3 N = normalize(vec3((w1 * 0.045 + w2 * 0.032), 1.0, (w2 * 0.042 - w1 * 0.030)));

        vec3 V = normalize(u_cam.xyz - v_wpos);
        vec3 L = normalize(vec3(0.58, 0.78, 0.34));
        vec3 H = normalize(L + V);

        vec3 shallow_c = mix(vec3(0.14, 0.76, 0.80), vec3(0.24, 0.24, 0.30), evil * 0.72);
        vec3 mid_c     = mix(vec3(0.07, 0.56, 0.76), vec3(0.16, 0.14, 0.22), evil * 0.75);
        vec3 deep_c    = mix(vec3(0.05, 0.36, 0.62), vec3(0.10, 0.08, 0.14), evil * 0.78);
        vec3 water = mix(shallow_c, mid_c, smoothstep(0.05, 0.55, depth));
        water = mix(water, deep_c, smoothstep(0.55, 1.30, depth));

        float fres = pow(1.0 - max(dot(N, V), 0.0), 3.2);
        vec3 refl_c = mix(mix(vec3(0.64, 0.86, 0.96), vec3(0.88, 0.92, 0.84), good), vec3(0.56, 0.22, 0.18), evil);
        water = mix(water, refl_c, fres * 0.48);
        float spec = pow(max(dot(N, H), 0.0), 68.0);
        water += mix(vec3(1.0, 0.97, 0.84), vec3(1.0, 0.42, 0.22), evil) * spec * 0.92;

        float wave_lap = sin(depth * 22.0 - t * 3.4 + w1 * 1.5);
        float shore_band = smoothstep(0.24, 0.01, depth);
        float foam = clamp(smoothstep(0.16, 0.02, depth) * (0.55 + 0.45 * smoothstep(0.2, 0.85, wave_lap))
                           + smoothstep(0.65, 0.95, wave_lap) * shore_band * 0.65, 0.0, 1.0);
        water = mix(water, mix(vec3(0.95, 0.99, 1.0), vec3(0.76, 0.68, 0.68), evil * 0.5), foam * 0.85);

        if (u_splash.w > 0.5) {
            float sd = length(p - u_splash.xy);
            float age = u_splash.z;
            float fade = clamp(1.0 - age / 1.8, 0.0, 1.0);
            float ring1 = exp(-pow((sd - (0.25 + age * 2.1)) * 4.5, 2.0));
            float ring2 = exp(-pow((sd - (0.10 + age * 1.35)) * 5.2, 2.0));
            water = mix(water, vec3(0.96, 1.0, 1.0), clamp((ring1 + ring2 * 0.7) * fade, 0.0, 0.92));
        }

        float dist = length(u_cam.xyz - v_wpos);
        float hfog = smoothstep(22.0, 62.0, dist);
        vec3 fog_c = mix(mix(vec3(0.72, 0.89, 0.96), vec3(0.94, 0.92, 0.82), good), vec3(0.58, 0.24, 0.18), evil);
        water = mix(water, fog_c, hfog * 0.92);

        float alpha = clamp(smoothstep(0.0, 0.24, depth) * 0.99 + foam * 0.65 + hfog * 0.5, 0.0, 1.0);
        color = vec4(clamp(water, 0.0, 1.0), alpha);
    }
    """);

// ---- PASS 2: 4-Tap 2x SSAA Downsample Blit ----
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
        float vig = 1.0 - 0.11 * dot(uv - 0.5, uv - 0.5) * 2.0;
        color = vec4(clamp(c * vig, 0.0, 1.0), 1.0);
    }
    """);

struct SkyU { u_sky: float4 }
struct WorldVertU {
    u_vp: gfx::mat4,
    u_meta: float4,
    u_bones: gfx::mat4[6],
}
struct WorldFragU {
    u_flags: float4,
    u_cam: float4,
    u_sh0: float4,
    u_sh1: float4,
    u_sh2: float4,
    u_sh3: float4,
}
struct TigerVertU {
    u_vp: gfx::mat4,
    u_bones: gfx::mat4[14],
}
struct TigerFragU {
    u_tf: float4,
    u_cam: float4,
}
struct OceanVertU { u_vp: gfx::mat4 }
struct OceanFragU {
    u_time: float4,
    u_cam: float4,
    u_splash: float4,
}

struct Fx {
    active: bool = false,
    kind: i64 = 0, // 0=gold_sparkle, 1=slap_star, 2=water_splash, 3=dust, 4=evil_ember
    x: f64 = 0.0,
    y: f64 = 0.0,
    z: f64 = 0.0,
    vx: f64 = 0.0,
    vy: f64 = 0.0,
    vz: f64 = 0.0,
    life: f64 = 0.0,
    max_life: f64 = 0.8,
    size: f64 = 1.5,
}

var gpu_built = false;
var r_world = false;
var r_tiger = false;
var world_tex = gfx::Texture { 0 };
var tiger_tex = gfx::Texture { 0 };
var ssaa_color = gfx::Texture { 0 };
var ssaa_depth = gfx::Texture { 0 };
var smp_near = gfx::Sampler { 0 };
var smp_lin = gfx::Sampler { 0 };
var sky_pipe = gfx::Pipeline { 0 };
var world_pipe = gfx::Pipeline { 0 };
var tiger_pipe = gfx::Pipeline { 0 };
var ocean_pipe = gfx::Pipeline { 0 };
var blit_pipe = gfx::Pipeline { 0 };

var fx: Fx[48] = [Fx {}; 48];

// 3D Temple Tiger Creature state
var cx = -0.35;
var cz = 0.45;
var c_yaw = 0.25;
var c_state: i64 = ST_WALK;
var c_timer = 0.0;
var c_walk_phase = 0.0;
var target_x = -2.25;
var target_z = 0.45;
var cur_act: i64 = ACT_HELP;

// Operant conditioning weights & decaying eligibility trace!
var w_act: f64[3] = [0.46, 0.46, 0.46];
var last_act: i64 = -1;
var trace = 0.0;       // 1.0 right after an action, decays exponentially!
var alignment = 0.0;   // -1.0 (Evil Horned) .. +1.0 (Good Angelic Halo)

// Floating 3D popup text (+WEIGHT / -WEIGHT)
var pop_t = 0.0;
var pop_delta = 0.0;
var pop_x = 0.0;
var pop_y = 3.2;
var pop_z = 0.0;

// 3D God Hand & Leash state
var hx = 1.3;
var hy = 3.6;
var hz = 1.0;
var hand_mode: i64 = 0; // 0=leash/open, 1=petting, 2=slapping
var hand_react_t = 0.0;
var slap_swing = 0.0;

// World props reacting in 3D to our Tiger's habits!
var sheep_x = 0.85;
var sheep_z = 2.05;
var sheep_jump_t = 0.0;
var vill_x = -2.65;
var vill_z = 0.35;
var villager_cheer_t = 0.0;

var rock_held = false;
var rock_flying = false;
var rock_x = 2.15;
var rock_y = 0.6;
var rock_z = 0.85;
var rock_vx = 0.0;
var rock_vy = 0.0;
var rock_vz = 0.0;
var rock_pitch = 0.0;
var rock_roll = 0.0;
var rock_respawn_t = 0.0;

// 3D Bay splash ripple
var sp_x = 5.4;
var sp_z = 0.6;
var sp_age = 9.0;
var sp_on = false;

var sim_tick: i64 = 0;
var inited = false;
var rng_s = 11.0;
var cycle_idx: i64 = 0;
var auto_feedback_done = false;
var was_pet_key = false;
var was_slap_key = false;
var last_train = true;
var last_evil = false;
var last_rate = 1.0;

fn rand01() -> f64 {
    rng_s += 1.0;
    let v = sin(rng_s * 127.1 + 311.7) * 43758.5453;
    return v - floor(v);
}

fn lerp(a: f64, b: f64, u: f64) -> f64 { return a + (b - a) * u; }
fn m_tr(x: f64, y: f64, z: f64) -> gfx::mat4 { return gfx::translate(float3 { x as f32, y as f32, z as f32 }); }
fn m_sc(s: f64) -> gfx::mat4 { return gfx::scale(float3 { s as f32, s as f32, s as f32 }); }
fn m_rx(a: f64) -> gfx::mat4 { return gfx::rotate(float3 { 1.0, 0.0, 0.0 }, a as f32); }
fn m_ry(a: f64) -> gfx::mat4 { return gfx::rotate(float3 { 0.0, 1.0, 0.0 }, a as f32); }
fn m_rz(a: f64) -> gfx::mat4 { return gfx::rotate(float3 { 0.0, 0.0, 1.0 }, a as f32); }
fn piv_rot(px: f64, py: f64, pz: f64, r: gfx::mat4) -> gfx::mat4 {
    return gfx::mul(m_tr(px, py, pz), gfx::mul(r, m_tr(-px, -py, -pz)));
}
fn rigid_bones(m: gfx::mat4) -> gfx::mat4[6] {
    return [m, gfx::mat4_identity, gfx::mat4_identity, gfx::mat4_identity, gfx::mat4_identity, gfx::mat4_identity];
}

// EXACT analytical Eden Island height matching Blender mesh & Ocean GLSL!
fn island_height(x: f64, z: f64) -> f64 {
    let dx = (x + 2.2) / 7.8;
    let dz = (z + 0.5) / 6.8;
    let r2 = dx * dx + dz * dz;
    let cx0 = (x - 4.4) / 3.4;
    let cz0 = (z - 0.5) / 4.2;
    let cove = 0.72 * exp(-(cx0 * cx0 + cz0 * cz0));
    let lobe = 0.08 * sin(x * 0.48 + 0.5) * cos(z * 0.52 - 0.2);
    let base = 1.48 * exp(-r2 * 1.25) - 0.42 - cove + lobe * exp(-r2 * 0.6);
    let h1x = (x + 5.8) / 4.0; let h1z = (z + 4.8) / 3.4;
    let h2x = (x + 0.8) / 3.4; let h2z = (z + 5.5) / 2.8;
    let h3x = (x + 6.6) / 3.2; let h3z = (z - 1.2) / 3.2;
    let hill1 = 2.05 * exp(-(h1x * h1x + h1z * h1z));
    let hill2 = 1.20 * exp(-(h2x * h2x + h2z * h2z));
    let hill3 = 0.75 * exp(-(h3x * h3x + h3z * h3z));
    return max(-1.35, base + hill1 + hill2 + hill3);
}

fn surface_y(x: f64, z: f64) -> f64 { return max(0.0, island_height(x, z)); }

fn screen_to_world(sx: f64, sy: f64) -> f64, f64, f64 {
    let fx = CAM_TX - CAM_EX; let fy = CAM_TY - CAM_EY; let fz = CAM_TZ - CAM_EZ;
    let fl = sqrt(fx * fx + fy * fy + fz * fz);
    let dx0 = fx / fl; let dy0 = fy / fl; let dz0 = fz / fl;
    let rl = max(0.0001, hypot(dz0, dx0));
    let rx = -dz0 / rl; let ry = 0.0; let rz = dx0 / rl;
    let ux = ry * dz0 - rz * dy0;
    let uy = rz * dx0 - rx * dz0;
    let uz = rx * dy0 - ry * dx0;

    let nx = (sx / 160.0) * 2.0 - 1.0;
    let ny = 1.0 - (sy / 100.0) * 2.0;
    let th = tan(CAM_FOV * 0.5);
    let rdx = dx0 + rx * (nx * CAM_ASP * th) + ux * (ny * th);
    let rdy = dy0 + ry * (nx * CAM_ASP * th) + uy * (ny * th);
    let rdz = dz0 + rz * (nx * CAM_ASP * th) + uz * (ny * th);
    let rlen = max(0.0001, sqrt(rdx * rdx + rdy * rdy + rdz * rdz));
    let vx = rdx / rlen; let vy = rdy / rlen; let vz = rdz / rlen;

    var t_lo = 1.0; var t_hi = 34.0; var hit = false; var t = 2.0;
    for step in 48 {
        let px0 = CAM_EX + vx * t;
        let py0 = CAM_EY + vy * t;
        let pz0 = CAM_EZ + vz * t;
        if py0 <= surface_y(px0, pz0) { t_hi = t; hit = true; break; }
        t_lo = t; t += 0.65;
    }
    if hit {
        for b in 10 {
            let tm = 0.5 * (t_lo + t_hi);
            if CAM_EY + vy * tm <= surface_y(CAM_EX + vx * tm, CAM_EZ + vz * tm) { t_hi = tm; } else { t_lo = tm; }
        }
        let tf = 0.5 * (t_lo + t_hi);
        let wx = clamp(CAM_EX + vx * tf, -5.0, 5.5);
        let wz = clamp(CAM_EZ + vz * tf, -4.0, 4.0);
        return wx, surface_y(wx, wz), wz;
    }
    let tf = clamp((0.8 - CAM_EY) / min(-0.05, vy), 3.0, 28.0);
    let wx = clamp(CAM_EX + vx * tf, -5.0, 5.5);
    let wz = clamp(CAM_EZ + vz * tf, -4.0, 4.0);
    return wx, surface_y(wx, wz), wz;
}

fn project_stage(vp: gfx::mat4, x: f64, y: f64, z: f64) -> f64, f64, bool {
    let c = gfx::mul(vp, float4 { x as f32, y as f32, z as f32, 1.0 });
    if c.w <= 0.1 { return -50.0, -50.0, false; }
    return ((c.x / c.w) as f64 * 0.5 + 0.5) * 160.0, (0.5 - (c.y / c.w) as f64 * 0.5) * 100.0, true;
}

fn spawn_fx(kind: i64, x: f64, y: f64, z: f64, vx: f64, vy: f64, vz: f64, life: f64, size: f64) {
    for i in FX_MAX {
        if !fx[i].active {
            fx[i] = Fx { true, kind, x, y, z, vx, vy, vz, life, life, size };
            return;
        }
    }
}

fn zone_pos(act: i64) -> f64, f64 {
    if act == ACT_HELP { return -1.85, 0.35; }  // Village clearing near villager & cottages
    if act == ACT_SHEEP { return 0.30, 1.75; }  // Meadow pasture near grazing sheep
    return 1.55, 0.72;                          // Coastal cliff near granite boulder & bay!
}

fn pick_next_action(hover: bool, leash_x: f64, leash_z: f64) -> i64 {
    var b0 = w_act[0];
    var b1 = w_act[1];
    var b2 = w_act[2];

    if hover {
        let zx0, zz0 = zone_pos(ACT_HELP);
        let zx1, zz1 = zone_pos(ACT_SHEEP);
        let zx2, zz2 = zone_pos(ACT_ROCK);
        if hypot(leash_x - zx0, leash_z - zz0) < 2.2 { b0 += 1.6; }
        else if hypot(leash_x - zx1, leash_z - zz1) < 2.2 { b1 += 1.6; }
        else if hypot(leash_x - zx2, leash_z - zz2) < 2.2 { b2 += 1.6; }
    } else if cycle_idx == 0 {
        return ACT_HELP;
    } else if cycle_idx == 1 {
        return ACT_ROCK;
    } else if cycle_idx == 2 {
        return ACT_SHEEP;
    }

    let p0 = exp(b0 * 2.5);
    let p1 = exp(b1 * 2.5);
    let p2 = exp(b2 * 2.5);
    let r = rand01() * (p0 + p1 + p2);
    if r < p0 { return ACT_HELP; }
    if r < p0 + p1 { return ACT_SHEEP; }
    return ACT_ROCK;
}

fn apply_feedback(is_pet: bool, rate: f64) {
    let dir = if is_pet { 1.0 } else { -1.0 };
    let eff = trace * 0.44 * rate;

    if last_act >= 0 && trace > 0.04 {
        w_act[last_act] = clamp(w_act[last_act] + dir * eff, 0.06, 0.98);
        let moral = if last_act == ACT_HELP { 1.0 } else { -1.0 };
        alignment = clamp(alignment + moral * dir * eff * 1.55, -1.0, 1.0);
        pop_delta = dir * eff;
    } else {
        pop_delta = dir * 0.03;
    }
    pop_t = 1.45;
    pop_x = cx;
    pop_y = island_height(cx, cz) + 3.55;
    pop_z = cz;

    hand_mode = if is_pet { 1 } else { 2 };
    hand_react_t = 1.15;
    slap_swing = if is_pet { 0.0 } else { -1.0 };
    c_state = if is_pet { ST_PET } else { ST_SLAP };
    c_timer = 1.15;

    let cy0 = island_height(cx, cz);
    if is_pet {
        for k in 12 {
            let a = rand01() * 2.0 * PI;
            spawn_fx(0, cx + cos(a) * 0.5, cy0 + 2.1 + rand01() * 0.6, cz + sin(a) * 0.5,
                     cos(a) * 1.1, 1.8 + rand01() * 1.8, sin(a) * 1.1, 0.85 + rand01() * 0.35, 1.45);
        }
    } else {
        for k in 10 {
            let a = rand01() * 2.0 * PI;
            spawn_fx(1, cx + cos(a) * 0.4, cy0 + 2.2 + rand01() * 0.4, cz + sin(a) * 0.4,
                     cos(a) * 2.4, 1.6 + rand01() * 2.0, sin(a) * 2.4, 0.65 + rand01() * 0.25, 1.55);
        }
    }
}

fn reset_sim() {
    rng_s = 11.0;
    sim_tick = 0;
    cycle_idx = 0;
    cx = -0.35;
    cz = 0.55;
    c_yaw = -0.5;
    c_state = ST_WALK;
    c_timer = 0.0;
    c_walk_phase = 0.0;
    cur_act = ACT_HELP;
    let tx, tz = zone_pos(cur_act);
    target_x = tx;
    target_z = tz;
    w_act[0] = 0.46;
    w_act[1] = 0.46;
    w_act[2] = 0.46;
    last_act = -1;
    trace = 0.0;
    alignment = 0.0;
    pop_t = 0.0;
    hx = 1.2; hy = 3.6; hz = 0.9;
    hand_mode = 0;
    hand_react_t = 0.0;
    slap_swing = 0.0;
    sheep_jump_t = 0.0;
    villager_cheer_t = 0.0;
    rock_held = false;
    rock_flying = false;
    rock_x = 2.25; rock_z = 0.85; rock_y = island_height(rock_x, rock_z);
    rock_vx = 0.0; rock_vy = 0.0; rock_vz = 0.0;
    rock_pitch = 0.0; rock_roll = 0.0;
    rock_respawn_t = 0.0;
    sp_on = false;
    sp_age = 9.0;
    auto_feedback_done = false;
    for i in FX_MAX { fx[i].active = false; }
}

fn step_sim(t: f64, hover: bool, px: f64, py: f64, train_on: bool, evil_mode: bool, rate: f64) {
    // Exponential eligibility trace decay!
    trace *= exp(-STEP * 0.40);
    if trace < 0.005 { trace = 0.0; }
    if pop_t > 0.0 { pop_t = max(0.0, pop_t - STEP); }
    if sheep_jump_t > 0.0 { sheep_jump_t = max(0.0, sheep_jump_t - STEP); }
    if villager_cheer_t > 0.0 { villager_cheer_t = max(0.0, villager_cheer_t - STEP); }

    var lx_w = cx;
    var ly_w = island_height(cx, cz);
    var lz_w = cz;
    if hover {
        let sxw, syw, szw = screen_to_world(px, py);
        lx_w = sxw;
        ly_w = syw;
        lz_w = szw;
    }

    // Player keyboard / click training
    let pet_now = (hover && pointer_down()) || pad_jump();
    let slap_now = pad_action();
    if pet_now && !was_pet_key { apply_feedback(true, rate); auto_feedback_done = true; }
    else if slap_now && !was_slap_key { apply_feedback(false, rate); auto_feedback_done = true; }
    was_pet_key = pet_now;
    was_slap_key = slap_now;

    // Creature 3D state machine
    if c_state == ST_WALK {
        let dx = target_x - cx;
        let dz = target_z - cz;
        let dist = hypot(dx, dz);
        if dist > 0.14 {
            let spd = 1.95;
            cx += (dx / dist) * min(dist, spd * STEP);
            cz += (dz / dist) * min(dist, spd * STEP);
            let want_yaw = atan2(dx, dz);
            let diff = atan2(sin(want_yaw - c_yaw), cos(want_yaw - c_yaw));
            c_yaw += diff * 0.14;
            c_walk_phase += STEP * 6.8;
        } else {
            c_state = ST_ACT;
            c_timer = 1.20;
            auto_feedback_done = false;
            // Face the prop or bay naturally for the action!
            if cur_act == ACT_HELP { c_yaw = atan2(vill_x - cx, vill_z - cz); }
            else if cur_act == ACT_SHEEP { c_yaw = atan2(sheep_x - cx, sheep_z - cz); }
            else { c_yaw = atan2(5.2 - cx, 0.5 - cz); }

            let cy0 = island_height(cx, cz);
            if cur_act == ACT_HELP {
                villager_cheer_t = 1.65;
                for k in 8 {
                    let a = rand01() * 2.0 * PI;
                    spawn_fx(0, vill_x, island_height(vill_x, vill_z) + 1.0, vill_z, cos(a) * 1.1, 1.8 + rand01() * 1.4, sin(a) * 1.1, 0.75, 1.3);
                }
            } else if cur_act == ACT_SHEEP {
                sheep_jump_t = 1.10;
                for k in 7 {
                    let a = rand01() * 2.0 * PI;
                    spawn_fx(3, sheep_x, island_height(sheep_x, sheep_z) + 0.3, sheep_z, cos(a) * 1.5, 1.2 + rand01() * 1.2, sin(a) * 1.5, 0.65, 1.2);
                }
            } else {
                rock_held = true;
                rock_flying = false;
                rock_respawn_t = 0.0;
            }
        }
    } else if c_state == ST_ACT {
        c_timer -= STEP;
        let cy0 = island_height(cx, cz);
        // Mid-action release: fling the 3D boulder soaring across the beach into the turquoise bay!!
        if cur_act == ACT_ROCK && rock_held && c_timer < 0.52 {
            rock_held = false;
            rock_flying = true;
            rock_x = cx + sin(c_yaw) * 0.55;
            rock_y = cy0 + 2.35;
            rock_z = cz + cos(c_yaw) * 0.55;
            rock_vx = 6.2;
            rock_vy = 5.4;
            rock_vz = -0.35;
        }
        if c_timer <= 0.0 {
            // Action completes -> spike Eligibility Trace (MEMORY = 1.0) & turn expectantly toward God Hand!
            last_act = cur_act;
            trace = 1.0;
            c_state = ST_WAIT;
            c_timer = 1.85;
            let moral_drift = if cur_act == ACT_HELP { 0.09 } else { -0.09 };
            alignment = clamp(alignment + moral_drift, -1.0, 1.0);
        }
    } else if c_state == ST_WAIT {
        c_timer -= STEP;
        // Turn gently toward camera / God Hand so viewer clearly sees his eyes, horns/halo, & expression!
        let want_yaw = atan2(CAM_EX - cx, CAM_EZ - cz) * 0.55;
        let diff = atan2(sin(want_yaw - c_yaw), cos(want_yaw - c_yaw));
        c_yaw += diff * 0.10;

        if train_on && !hover && !auto_feedback_done && c_timer < 1.32 {
            auto_feedback_done = true;
            let want_pet = if evil_mode { (last_act != ACT_HELP) } else { (last_act == ACT_HELP) };
            apply_feedback(want_pet, rate);
        }
        if c_timer <= 0.0 {
            cycle_idx += 1;
            cur_act = pick_next_action(hover, lx_w, lz_w);
            let tx, tz = zone_pos(cur_act);
            target_x = tx;
            target_z = tz;
            c_state = ST_WALK;
        }
    } else if c_state == ST_PET || c_state == ST_SLAP {
        c_timer -= STEP;
        let want_yaw = atan2(CAM_EX - cx, CAM_EZ - cz) * 0.45;
        let diff = atan2(sin(want_yaw - c_yaw), cos(want_yaw - c_yaw));
        c_yaw += diff * 0.12;
        if c_timer <= 0.0 {
            cycle_idx += 1;
            cur_act = pick_next_action(hover, lx_w, lz_w);
            let tx, tz = zone_pos(cur_act);
            target_x = tx;
            target_z = tz;
            c_state = ST_WALK;
        }
    }

    // Smoothly guide 3D God Hand (Leash hover -> Pet stroke over Tiger head -> Slap sweep!)
    let cy_t = island_height(cx, cz);
    if hand_react_t > 0.0 {
        hand_react_t = max(0.0, hand_react_t - STEP);
        if hand_mode == 1 {
            // Gentle stroking back-and-forth cleanly beside/above the Tiger's brow (never clips snout or Halo!)
            let pet_x = cx + 1.25 + sin(t * 11.5) * 0.28;
            let pet_y = cy_t + 3.02 + cos(t * 11.5) * 0.09;
            let pet_z = cz + 0.58;
            hx += (pet_x - hx) * 0.32;
            hy += (pet_y - hy) * 0.32;
            hz += (pet_z - hz) * 0.32;
        } else {
            // Sharp energetic slap swing across the Tiger's snout!
            slap_swing = min(1.0, slap_swing + STEP * 5.2);
            let sw = sin(clamp(slap_swing, -1.0, 1.0) * PI * 0.72);
            let sl_x = cx + 0.85 + sw * 1.15;
            let sl_y = cy_t + 2.45;
            let sl_z = cz + 0.72;
            hx += (sl_x - hx) * 0.45;
            hy += (sl_y - hy) * 0.45;
            hz += (sl_z - hz) * 0.45;
        }
        if hand_react_t <= 0.0 { hand_mode = 0; }
    } else if hover {
        hx += (lx_w - hx) * 0.32;
        hy += (ly_w + 2.55 - hy) * 0.32;
        hz += (lz_w - hz) * 0.32;
    } else {
        // Autopilot God Hand floats heroically to the right of the Tiger holding the glowing 3D Leash!
        let lead_x = lerp(cx, target_x, 0.38) + 1.65;
        let lead_z = lerp(cz, target_z, 0.38) + 0.12;
        let lead_y = surface_y(lead_x, lead_z) + 3.15 + sin(t * 2.2) * 0.20;
        hx += (lead_x - hx) * 0.08;
        hy += (lead_y - hy) * 0.08;
        hz += (lead_z - hz) * 0.08;
    }

    // Update hurled 3D boulder physics & bay splash!
    if rock_held {
        // Carried overhead by the 3D Tiger's two raised paws!
        let lift_u = clamp((1.20 - c_timer) / 0.55, 0.0, 1.0);
        rock_x = cx + sin(c_yaw) * (0.65 - 0.15 * lift_u);
        rock_z = cz + cos(c_yaw) * (0.65 - 0.15 * lift_u);
        rock_y = cy_t + lerp(0.2, 2.35, lift_u);
    } else if rock_flying {
        rock_vy -= GRAV * STEP;
        rock_x += rock_vx * STEP;
        rock_y += rock_vy * STEP;
        rock_z += rock_vz * STEP;
        rock_pitch += 4.2 * STEP;
        rock_roll -= 3.5 * STEP;
        if rock_y <= surface_y(rock_x, rock_z) {
            rock_flying = false;
            rock_respawn_t = 2.4;
            sp_x = rock_x;
            sp_z = rock_z;
            sp_age = 0.0;
            sp_on = true;
            for k in 16 {
                let a = rand01() * 2.0 * PI;
                let sp = 1.4 + rand01() * 3.4;
                spawn_fx(2, rock_x, 0.15, rock_z, cos(a) * sp, 3.6 + rand01() * 3.8, sin(a) * sp, 0.60 + rand01() * 0.25, 1.45);
            }
        }
    } else if rock_respawn_t > 0.0 {
        rock_respawn_t -= STEP;
        if rock_respawn_t <= 0.0 {
            rock_x = 2.25; rock_z = 0.85; rock_y = island_height(rock_x, rock_z);
            rock_pitch = 0.0; rock_roll = 0.0;
        }
    } else {
        rock_y = island_height(rock_x, rock_z);
    }

    if sp_on {
        sp_age += STEP;
        if sp_age > 1.85 { sp_on = false; }
    }

    // Subtle rising crimson embers around the Evil Tiger!
    if alignment < -0.35 && (sim_tick % 6 == 0) {
        let a = rand01() * 2.0 * PI;
        spawn_fx(4, cx + cos(a) * 0.8, cy_t + 0.5 + rand01() * 1.4, cz + sin(a) * 0.8,
                 cos(a) * 0.35, 1.3 + rand01() * 1.1, sin(a) * 0.35, 0.90, 1.15);
    }

    // Update 3D particles
    for i in FX_MAX {
        if !fx[i].active { continue; }
        fx[i].life -= STEP;
        if fx[i].life <= 0.0 { fx[i].active = false; continue; }
        let g_f = if fx[i].kind == 2 { 0.82 } else if fx[i].kind == 0 || fx[i].kind == 4 { -0.06 } else { 0.30 };
        fx[i].vy -= GRAV * g_f * STEP;
        fx[i].x += fx[i].vx * STEP;
        fx[i].y += fx[i].vy * STEP;
        fx[i].z += fx[i].vz * STEP;
    }

    sim_tick += 1;
}

// Compute 14-bone expressive 3D Temple Tiger skeleton (including dynamic growing 3D Evil Horns on Bone 13!)
fn build_tiger_bones(time: f64) -> gfx::mat4[14] {
    let walking = c_state == ST_WALK;
    let ph = c_walk_phase;
    let ground_y = island_height(cx, cz);

    var bounce = if walking { abs(sin(ph)) * 0.08 } else { sin(time * 2.6) * 0.025 };
    var root_pitch = 0.0;
    var root_roll = if walking { sin(ph) * 0.05 } else { 0.0 };
    var chest_pitch = 0.06;
    var chest_yaw = if walking { -sin(ph) * 0.14 } else { 0.0 };
    var head_pitch = -0.04;
    var head_yaw = 0.0;
    var head_roll = 0.0;

    var l_leg = if walking { 0.45 * sin(ph) } else { 0.0 };
    var r_leg = if walking { -0.45 * sin(ph) } else { 0.0 };
    var l_knee = if walking { max(0.0, -0.45 * cos(ph)) } else { 0.04 };
    var r_knee = if walking { max(0.0, 0.45 * cos(ph)) } else { 0.04 };

    var l_arm_x = if walking { -0.38 * sin(ph) } else { -0.10 };
    var r_arm_x = if walking { 0.38 * sin(ph) } else { -0.10 };
    var l_arm_z = -0.08;
    var r_arm_z = 0.08;
    var l_elbow = -0.35;
    var r_elbow = -0.35;

    if c_state == ST_ACT {
        let u = clamp((1.20 - c_timer) / 1.20, 0.0, 1.0);
        if cur_act == ACT_HELP {
            // Cradling golden wheat & firewood gift bundle politely toward villager!
            chest_pitch = 0.24 * sin(u * PI);
            l_arm_x = -0.95; r_arm_x = -0.95;
            l_arm_z = 0.24;  r_arm_z = -0.24;
            l_elbow = -0.65; r_elbow = -0.65;
            head_pitch = 0.18 * sin(u * PI);
        } else if cur_act == ACT_SHEEP {
            // Playful forward pounce lunge!
            bounce = sin(u * PI) * 0.32;
            chest_pitch = 0.42 * sin(u * PI);
            l_arm_x = -1.25 * sin(u * PI);
            r_arm_x = -1.25 * sin(u * PI);
            l_arm_z = -0.25; r_arm_z = 0.25;
        } else {
            // Hoist giant 3D boulder overhead -> wind up -> FLING into the bay!
            if u < 0.56 {
                let hu = clamp(u / 0.52, 0.0, 1.0);
                chest_pitch = lerp(0.32, -0.22, hu);
                l_arm_x = lerp(-0.8, -2.55, hu);
                r_arm_x = lerp(-0.8, -2.55, hu);
                l_arm_z = 0.18; r_arm_z = -0.18;
            } else {
                let tu = clamp((u - 0.56) / 0.22, 0.0, 1.0);
                chest_pitch = lerp(-0.22, 0.38, tu);
                l_arm_x = lerp(-2.55, -0.55, tu);
                r_arm_x = lerp(-2.55, -0.55, tu);
            }
        }
    } else if c_state == ST_PET {
        // Joyful head lean & happy tail wag during gentle God Hand pets!
        bounce = abs(sin(time * 8.0)) * 0.06;
        head_roll = sin(time * 9.5) * 0.24;
        head_pitch = -0.22;
        l_arm_x = -0.55; r_arm_x = -0.55;
        l_arm_z = -0.35; r_arm_z = 0.35;
    } else if c_state == ST_SLAP {
        // Dramatic recoil & shielding paws during God Hand slap!
        let rec = sin(clamp(c_timer / 1.15, 0.0, 1.0) * PI);
        root_pitch = -0.22 * rec;
        chest_pitch = 0.26 * rec;
        head_yaw = 0.48 * rec;
        head_pitch = 0.22 * rec;
        l_arm_x = -1.45 * rec; r_arm_x = -1.35 * rec;
        l_arm_z = 0.32; r_arm_z = -0.32;
        l_elbow = -0.95; r_elbow = -0.95;
    } else if c_state == ST_WAIT {
        // Attentive curious upward gaze waiting for Pet or Slap!
        head_pitch = -0.22 + 0.05 * sin(time * 3.5);
        head_roll = 0.12 * sin(time * 2.2);
    }

    // Heroic giant Creature scale (0.94x -> towers dramatically over villagers & sheep!)
    let m_root = gfx::mul(
        m_tr(cx, ground_y + bounce, cz),
        gfx::mul(m_ry(c_yaw), gfx::mul(m_rx(root_pitch), gfx::mul(m_rz(root_roll), m_sc(0.94)))),
    );
    let m_chest = gfx::mul(m_root, piv_rot(0.0, 1.25, 0.0, gfx::mul(m_ry(chest_yaw), m_rx(chest_pitch))));
    let m_head  = gfx::mul(m_chest, piv_rot(0.0, 2.24, 0.08, gfx::mul(m_ry(head_yaw), gfx::mul(m_rx(head_pitch), m_rz(head_roll)))));

    // Expressive swaying feline tail (wags rapidly when petted or good!)
    let wag_spd = if c_state == ST_PET { 12.0 } else if alignment > 0.2 { 5.0 } else { 3.2 };
    let wag_amp = if c_state == ST_PET { 0.48 } else { 0.24 };
    let m_t1 = gfx::mul(m_root, piv_rot(0.0, 1.12, -0.26, m_ry(sin(time * wag_spd) * wag_amp)));
    let m_t2 = gfx::mul(m_t1,   piv_rot(0.0, 0.90, -0.82, m_ry(sin(time * wag_spd - 0.8) * wag_amp * 1.25)));

    // Legs (Bones 5..8)
    let m_lth = gfx::mul(m_root, piv_rot(-0.23, 1.12, 0.0, m_rx(l_leg)));
    let m_lsh = gfx::mul(m_lth,  piv_rot(-0.26, 0.56, 0.08, m_rx(l_knee)));
    let m_rth = gfx::mul(m_root, piv_rot(0.23, 1.12, 0.0, m_rx(r_leg)));
    let m_rsh = gfx::mul(m_rth,  piv_rot(0.26, 0.56, 0.08, m_rx(r_knee)));

    // Arms (Bones 9..12)
    let m_lua = gfx::mul(m_chest, piv_rot(-0.45, 2.00, 0.04, gfx::mul(m_rz(l_arm_z), m_rx(l_arm_x))));
    let m_lfa = gfx::mul(m_lua,   piv_rot(-0.60, 1.48, 0.06, m_rx(l_elbow)));
    let m_rua = gfx::mul(m_chest, piv_rot(0.45, 2.00, 0.04,  gfx::mul(m_rz(r_arm_z), m_rx(r_arm_x))));
    let m_rfa = gfx::mul(m_rua,   piv_rot(0.60, 1.48, 0.06,  m_rx(r_elbow)));

    // Bone 13: REAL GROWING 3D SCULPTED CURVED OBSIDIAN EVIL HORNS!!
    // Smoothly hidden (scale 0.001) when Neutral/Good -> grows tall & menacing as alignment drops below -0.10!
    let evil_h = clamp((-alignment - 0.08) / 0.72, 0.0, 1.0);
    let h_sc = if evil_h > 0.01 { 0.15 + evil_h * 1.05 } else { 0.001 };
    let m_horns = gfx::mul(m_head, piv_rot(0.0, 2.62, 0.14, m_sc(h_sc)));

    return [
        m_root, m_chest, m_head,
        m_t1, m_t2,
        m_lth, m_lsh, m_rth, m_rsh,
        m_lua, m_lfa, m_rua, m_rfa,
        m_horns,
    ];
}

// Compute 6-bone articulated MIT WebXR anatomical 3D God Hand (Leash Open / Flat Petting Palm / Edge-On Slap!)
fn build_hand_bones(time: f64) -> gfx::mat4[6] {
    var pitch = -0.22;
    var yaw = 1.22;
    var roll = 0.06;
    var curl = 0.12;
    if hand_mode == 1 {
        // Gentle flat palm-down stroke during Pet!
        pitch = -0.08 + 0.08 * sin(time * 11.5);
        yaw = 1.12;
        roll = -0.14 * cos(time * 11.5);
        curl = -0.04;
    } else if hand_mode == 2 {
        // Turned edge-on sweeping briskly during Slap!
        pitch = -0.20;
        yaw = 0.92 - slap_swing * 0.55;
        roll = 0.82;
        curl = 0.02;
    }

    let m_root = gfx::mul(
        m_tr(hx, hy, hz),
        gfx::mul(m_ry(yaw), gfx::mul(m_rx(pitch), gfx::mul(m_rz(roll), m_sc(1.38)))),
    );
    let idle = 0.045 * sin(time * 3.1);
    let m_thumb = gfx::mul(m_root, piv_rot(-0.175, -0.154, 0.086, gfx::mul(m_rz(0.04 + curl * 0.6), m_rx(-0.04 - curl * 0.5))));
    let m_idx   = gfx::mul(m_root, piv_rot(-0.170, -0.049, -0.289, m_rx(-0.06 - idle - curl)));
    let m_mid   = gfx::mul(m_root, piv_rot(-0.020,  0.005, -0.316, m_rx(-0.05 - idle * 0.8 - curl)));
    let m_ring  = gfx::mul(m_root, piv_rot( 0.123, -0.010, -0.273, m_rx(-0.07 - idle * 0.5 - curl)));
    let m_pinky = gfx::mul(m_root, piv_rot( 0.258, -0.049, -0.204, m_rx(-0.09 + idle * 0.4 - curl)));
    return [m_root, m_thumb, m_idx, m_mid, m_ring, m_pinky];
}

fn draw_3d_leash_and_fx(vp: gfx::mat4, time: f64) {
    // 1. Shimmering 3D Celestial Leash connecting 3D God Hand palm -> 3D Tiger's golden collar!
    let cy0 = island_height(cx, cz);
    let ax = hx; let ay = hy - 0.10; let az = hz;
    let bx = cx + sin(c_yaw) * 0.12; let by = cy0 + 2.02; let bz = cz + cos(c_yaw) * 0.12;
    let leash_col = if alignment > 0.25 { "rgba(255,240,145,0.88)" }
                    else if alignment < -0.25 { "rgba(255,108,86,0.88)" }
                    else { "rgba(128,236,255,0.86)" };
    let leash_glow = if alignment > 0.25 { "rgba(255,232,120,0.30)" }
                     else if alignment < -0.25 { "rgba(255,78,60,0.30)" }
                     else { "rgba(96,216,255,0.28)" };

    var prev_x = 0.0; var prev_y = 0.0; var has_prev = false;
    for s in 13 {
        let u = s as f64 / 12.0;
        let sag = sin(u * PI) * 0.48 + sin(u * PI * 2.0 - time * 5.0) * 0.06;
        let wx = lerp(ax, bx, u);
        let wy = lerp(ay, by, u) - sag;
        let wz = lerp(az, bz, u);
        let sx, sy, ok = project_stage(vp, wx, wy, wz);
        if ok {
            if has_prev {
                line_w(prev_x, prev_y, sx, sy, leash_glow, 1.5);
                line_w(prev_x, prev_y, sx, sy, leash_col, 0.55);
            }
            prev_x = sx; prev_y = sy; has_prev = true;
        }
    }

    // 2. 3D Particles (golden pet sparkles, red slap stars, bay water droplets, dust, evil embers!)
    for i in FX_MAX {
        if !fx[i].active { continue; }
        let sx, sy, ok = project_stage(vp, fx[i].x, fx[i].y, fx[i].z);
        if !ok { continue; }
        let a = clamp(fx[i].life / fx[i].max_life, 0.0, 1.0);
        let r = fx[i].size * (0.42 + 0.58 * a);
        if fx[i].kind == 0 {
            ell(sx, sy, r * 1.15, r * 1.15, "rgba(255,244,148,0.92)");
        } else if fx[i].kind == 1 {
            ell(sx, sy, r, r, "rgba(255,94,82,0.95)");
            cross(sx, sy, "#fff0e8", r * 0.9);
        } else if fx[i].kind == 2 {
            ell(sx, sy, r, r, "rgba(182,248,255,0.92)");
        } else if fx[i].kind == 4 {
            ell(sx, sy, r * 0.85, r * 0.85, "rgba(255,108,42,0.88)");
        } else {
            ell(sx, sy, r, r, "rgba(226,208,168,0.72)");
        }
    }

    // 3. Crisp floating 3D reinforcement popup (+PET / -SLAP), kept clear of top-left alignment gauge!
    if pop_t > 0.0 {
        let rise = (1.45 - pop_t) * 0.65;
        let sx, sy, ok = project_stage(vp, pop_x, pop_y + rise, pop_z);
        if ok {
            let px_c = if sy < 23.0 { max(77.0, sx) } else { sx };
            let py_c = clamp(sy, 11.0, 62.0);
            let txt = if pop_delta >= 0.0 { "PET +WEIGHT" } else { "SLAP -WEIGHT" };
            let col = if pop_delta >= 0.0 { "#ffe97a" } else { "#ff7e74" };
            round_rect(px_c - 15.0, py_c - 3.0, 30.0, 6.2, 1.5, "rgba(10,16,26,0.84)");
            label(txt, px_c, py_c - 1.5, col, 2.7, 1.0);
        }
    }
}

fn draw_hud() {
    // 1. Top-Left Moral Alignment Gauge (EVIL <-> GOOD, clear of top-right PLAYABLE badge!)
    let ax = 3.5;
    let ay = 3.5;
    let aw = 56.0;
    let ah = 13.5;
    round_rect(ax, ay, aw, ah, 2.2, "rgba(12,18,28,0.82)");
    label("EVIL", ax + 3.0, ay + 2.0, "#ff7868", 2.5);
    let tag = if alignment > 0.28 { "GOOD (HALO)" } else if alignment < -0.28 { "EVIL (HORNS)" } else { "NEUTRAL" };
    let tcol = if alignment > 0.28 { "#ffe67a" } else if alignment < -0.28 { "#ff7a6a" } else { "#d4e6f5" };
    label(tag, ax + aw * 0.5, ay + 2.0, tcol, 2.4, 1.0);
    label("GOOD", ax + aw - 3.0, ay + 2.0, "#ffe474", 2.5, 2.0);

    let bx = ax + 3.2;
    let by = ay + 7.6;
    let bw = aw - 6.4;
    grad_rect(bx, by, bw, 3.0, "#c83228", "#f6d458", true);
    let mid_x = bx + bw * 0.5;
    rect(mid_x - 0.3, by - 0.5, 0.6, 4.0, "rgba(255,255,255,0.65)");
    let mk_x = bx + clamp((alignment + 1.0) * 0.5, 0.0, 1.0) * bw;
    ell(mk_x, by + 1.5, 2.1, 2.1, "#ffffff");
    ell(mk_x, by + 1.5, 1.3, 1.3, tcol);

    // 2. Bottom-Left Live Creature Habit Weights & Eligibility Trace (MEMORY) Panel!
    let px = 3.5;
    let py = 69.0;
    let pw = 54.0;
    let ph = 27.5;
    round_rect(px, py, pw, ph, 2.2, "rgba(12,18,28,0.84)");
    label("CREATURE HABITS", px + 3.0, py + 2.1, "#d8ecff", 2.45);

    let names = ["HELP", "SHEEP", "ROCK"];
    let cols = ["#68e89a", "#f5c264", "#ff7c6e"];
    for i in 3 {
        let ry = py + 6.8 + i as f64 * 4.8;
        let active = (last_act == i && trace > 0.08) || (cur_act == i && c_state <= ST_ACT);
        label(names[i], px + 3.0, ry, if active { "#ffffff" } else { "#a6b8c8" }, 2.3);
        let bar_x = px + 18.5;
        let bar_w = 32.0;
        round_rect(bar_x, ry + 0.2, bar_w, 2.5, 0.9, "rgba(255,255,255,0.14)");
        round_rect(bar_x, ry + 0.2, max(1.6, bar_w * clamp(w_act[i], 0.04, 1.0)), 2.5, 0.9, cols[i]);
    }

    // Decaying Eligibility Trace ("MEMORY") bar!
    let my = py + 21.8;
    label("MEMORY", px + 3.0, my, if trace > 0.25 { "#78f0ff" } else { "#8fa4b8" }, 2.3);
    let mbx = px + 18.5;
    let mbw = 32.0;
    round_rect(mbx, my + 0.2, mbw, 2.7, 1.0, "rgba(255,255,255,0.14)");
    if trace > 0.01 {
        round_rect(mbx, my + 0.2, max(1.5, mbw * clamp(trace, 0.0, 1.0)), 2.7, 1.0, "#60e8ff");
    }
}

export "creature-training" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }

    let train_on = toggle("train");
    let evil_mode = toggle("evil");
    let rate = number_control("rate", 1.0);

    if !gpu_built {
        world_tex = gfx::texture2d(WORLD_W, WORLD_H);
        tiger_tex = gfx::texture2d(TIGER_W, TIGER_H);
        ssaa_color = gfx::texture2d(SS_W, SS_H, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        ssaa_depth = gfx::depth_target(SS_W, SS_H);
        smp_near = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
        smp_lin = gfx::sampler(gfx::LINEAR, gfx::CLAMP);

        sky_pipe = gfx::pipeline(SCREEN_VS, SKY_FS, gfx::PipelineDesc {
            depth_test: false, depth_write: false, ..
        });
        world_pipe = gfx::pipeline(WORLD_VS, WORLD_FS, gfx::PipelineDesc {
            cull: gfx::CULL_BACK, depth_test: true, depth_write: true, depth_compare: gfx::COMPARE_LESS, ..
        });
        tiger_pipe = gfx::pipeline(TIGER_VS, TIGER_FS, gfx::PipelineDesc {
            cull: gfx::CULL_BACK, depth_test: true, depth_write: true, depth_compare: gfx::COMPARE_LESS, ..
        });
        ocean_pipe = gfx::pipeline(OCEAN_VS, OCEAN_FS, gfx::PipelineDesc {
            cull: gfx::CULL_NONE, depth_test: true, depth_write: false, depth_compare: gfx::COMPARE_LESS,
            blend: gfx::BLEND_ALPHA, ..
        });
        blit_pipe = gfx::pipeline(SCREEN_VS, BLIT_FS, gfx::PipelineDesc {
            depth_test: false, depth_write: false, ..
        });
        if sky_pipe.id == 0 || world_pipe.id == 0 || tiger_pipe.id == 0 || ocean_pipe.id == 0 || blit_pipe.id == 0 {
            gpu_complain();
        }
        gpu_built = true;
    }

    if !r_world { r_world = gpu_upload_art(world_tex.id, "blender/bw-world-hand-mesh.png"); }
    if !r_tiger { r_tiger = gpu_upload_art(tiger_tex.id, "blender/bw-tiger-mesh.png"); }

    let target = time % LOOP;
    let ctrl_changed = (train_on != last_train) || (evil_mode != last_evil) || (abs(rate - last_rate) > 0.01);
    if !inited || target < sim_tick * STEP - 0.08 || (ctrl_changed && !hover) {
        inited = true;
        last_train = train_on;
        last_evil = evil_mode;
        last_rate = rate;
        reset_sim();
    } else {
        last_train = train_on;
        last_evil = evil_mode;
        last_rate = rate;
    }

    let behind = floor((target - sim_tick * STEP) / STEP) as i64;
    let cap = if dt == 0.0 { 1500 } else { 5 };
    for n in min(max(behind, 0), cap) {
        step_sim(sim_tick * STEP, hover, px, py, train_on, evil_mode, rate);
    }

    let cam_pos = float3 { CAM_EX as f32, CAM_EY as f32, CAM_EZ as f32 };
    let cam_tgt = float3 { CAM_TX as f32, CAM_TY as f32, CAM_TZ as f32 };
    let view = gfx::look_at(cam_pos, cam_tgt, float3 { 0.0, 1.0, 0.0 });
    let proj = gfx::perspective(CAM_FOV as f32, CAM_ASP as f32, 0.5, 140.0);
    let vp = gfx::mul(proj, view);

    let cam_u = float4 { cam_pos.x, cam_pos.y, cam_pos.z, hand_mode as f32 };
    let sh0 = float4 { cx as f32, cz as f32, 0.0, 0.95 };
    let sh1 = float4 { hx as f32, hz as f32, max(0.0, hy - surface_y(hx, hz)) as f32, 1.0 };
    let rock_vis = rock_respawn_t <= 0.0;
    let sh2 = float4 { rock_x as f32, rock_z as f32, max(0.0, rock_y - surface_y(rock_x, rock_z)) as f32, if rock_vis { 0.65 } else { 0.0 } };
    let sh3 = float4 { sheep_x as f32, sheep_z as f32, vill_x as f32, vill_z as f32 };

    // ---- PASS 1: 2x SSAA True Real-Time 3D Black & White World ----
    gfx::begin_pass(ssaa_color, ssaa_depth, float4 { 0.30, 0.62, 0.86, 1.0 });

    // 1A. Alignment-Reactive 3D Sky + Clouds
    gfx::bind(sky_pipe);
    gfx::uniforms(gfx::FRAGMENT, 0, SkyU { float4 { time as f32, alignment as f32, 0.0, 0.0 } });
    gfx::draw(3);

    if r_world {
        gfx::bind(world_pipe);
        gfx::bind_texture(gfx::VERTEX, 0, world_tex, smp_near);

        // 1B-1. Lush 3D Eden Island Terrain
        gfx::uniforms(gfx::VERTEX, 0, WorldVertU {
            vp, float4 { SM_TERRAIN_START as f32, 0.0, 0.0, 0.0 }, rigid_bones(gfx::mat4_identity),
        });
        gfx::uniforms(gfx::FRAGMENT, 0, WorldFragU {
            float4 { 1.0, alignment as f32, time as f32, 0.0 }, cam_u, sh0, sh1, sh2, sh3,
        });
        gfx::draw(SM_TERRAIN_CNT);

        // 1B-2. Quaternius CC0 Storybook Half-Timbered Medieval Village (House_1, House_2, Well + Pines & Oaks!)
        let c_xs = [-5.2, -2.9, -6.3];
        let c_zs = [-1.6, -3.5, 0.9];
        let c_ys = [0.42, -0.24, 0.78];
        let c_ss = [0.95, 0.90, 0.85];
        for c in 3 {
            let cy = island_height(c_xs[c], c_zs[c]) - 0.14;
            let mc = gfx::mul(m_tr(c_xs[c], cy, c_zs[c]), gfx::mul(m_ry(c_ys[c]), m_sc(c_ss[c])));
            let c_st = if c == 1 { SM_COTTAGE2_START } else { SM_COTTAGE_START };
            let c_cn = if c == 1 { SM_COTTAGE2_CNT } else { SM_COTTAGE_CNT };
            gfx::uniforms(gfx::VERTEX, 0, WorldVertU { vp, float4 { c_st as f32, 0.0, 0.0, 0.0 }, rigid_bones(mc) });
            gfx::uniforms(gfx::FRAGMENT, 0, WorldFragU { float4 { 0.0, alignment as f32, time as f32, 0.0 }, cam_u, sh0, sh1, sh2, sh3 });
            gfx::draw(c_cn);
        }

        // Quaternius CC0 Stone Wishing Well in the village square!
        let well_y = island_height(-3.75, -0.75) - 0.04;
        let m_well = gfx::mul(m_tr(-3.75, well_y, -0.75), gfx::mul(m_ry(0.35), m_sc(0.92)));
        gfx::uniforms(gfx::VERTEX, 0, WorldVertU { vp, float4 { SM_WELL_START as f32, 0.0, 0.0, 0.0 }, rigid_bones(m_well) });
        gfx::uniforms(gfx::FRAGMENT, 0, WorldFragU { float4 { 0.0, alignment as f32, time as f32, 0.0 }, cam_u, sh0, sh1, sh2, sh3 });
        gfx::draw(SM_WELL_CNT);

        let t_xs = [-6.6, -1.0, -4.5, 1.1];
        let t_zs = [-3.5, -4.4, -4.3, -2.6];
        let t_ss = [1.08, 0.96, 1.04, 0.94];
        for bt in 4 {
            let by = island_height(t_xs[bt], t_zs[bt]) - 0.08;
            let mt = gfx::mul(m_tr(t_xs[bt], by, t_zs[bt]), gfx::mul(m_ry(bt as f64 * 1.5), m_sc(t_ss[bt])));
            let t_st = if bt % 2 == 0 { SM_PINE_START } else { SM_TREE_START };
            let t_cn = if bt % 2 == 0 { SM_PINE_CNT } else { SM_TREE_CNT };
            gfx::uniforms(gfx::VERTEX, 0, WorldVertU { vp, float4 { t_st as f32, 0.0, 0.0, 0.0 }, rigid_bones(mt) });
            gfx::uniforms(gfx::FRAGMENT, 0, WorldFragU { float4 { 0.0, alignment as f32, time as f32, 0.0 }, cam_u, sh0, sh1, sh2, sh3 });
            gfx::draw(t_cn);
        }

        // Peaceful grazing CC0 Pasture Cow on the far pasture slope!
        let cow_x = -2.25 + sin(time * 0.35) * 0.28;
        let cow_z = 2.35 + cos(time * 0.28) * 0.18;
        let m_cow = gfx::mul(m_tr(cow_x, island_height(cow_x, cow_z), cow_z), gfx::mul(m_ry(0.32 + sin(time * 0.35) * 0.20), m_sc(0.95)));
        gfx::uniforms(gfx::VERTEX, 0, WorldVertU { vp, float4 { SM_COW_START as f32, 0.0, 0.0, 0.0 }, rigid_bones(m_cow) });
        gfx::uniforms(gfx::FRAGMENT, 0, WorldFragU { float4 { 0.0, alignment as f32, time as f32, 0.0 }, cam_u, sh0, sh1, sh2, sh3 });
        gfx::draw(SM_COW_CNT);

        // 1B-3. 3D Village Cheering Villager (reacts to HELP!)
        let v_hop = if villager_cheer_t > 0.0 { abs(sin(time * 12.0)) * 0.28 } else { 0.0 };
        let mv = gfx::mul(m_tr(vill_x, island_height(vill_x, vill_z) + v_hop, vill_z), gfx::mul(m_ry(0.55), m_sc(0.96)));
        gfx::uniforms(gfx::VERTEX, 0, WorldVertU { vp, float4 { SM_VILL_START as f32, 0.0, 0.0, 0.0 }, rigid_bones(mv) });
        gfx::uniforms(gfx::FRAGMENT, 0, WorldFragU { float4 { 0.0, alignment as f32, time as f32, 0.0 }, cam_u, sh0, sh1, sh2, sh3 });
        gfx::draw(SM_VILL_CNT);

        // 1B-4. 3D Fluffy Grazing Sheep (jumps startled during SHEEP mischief!)
        let s_hop = if sheep_jump_t > 0.0 { sin(clamp(sheep_jump_t / 1.10, 0.0, 1.0) * PI) * 0.65 } else { max(0.0, sin(time * 3.2)) * 0.04 };
        let ms = gfx::mul(m_tr(sheep_x, island_height(sheep_x, sheep_z) + s_hop, sheep_z), gfx::mul(m_ry(-0.35 + sin(time * 0.7) * 0.15), m_sc(1.02)));
        gfx::uniforms(gfx::VERTEX, 0, WorldVertU { vp, float4 { SM_SHEEP_START as f32, 0.0, 0.0, 0.0 }, rigid_bones(ms) });
        gfx::uniforms(gfx::FRAGMENT, 0, WorldFragU { float4 { 0.0, alignment as f32, time as f32, 0.0 }, cam_u, sh0, sh1, sh2, sh3 });
        gfx::draw(SM_SHEEP_CNT);

        // 1B-5. 3D Coastal Granite Boulder (hoisted & hurled into the bay during ROCK!)
        if rock_vis {
            let mr = gfx::mul(
                m_tr(rock_x, rock_y, rock_z),
                gfx::mul(m_rx(rock_pitch), gfx::mul(m_rz(rock_roll), m_sc(0.88))),
            );
            gfx::uniforms(gfx::VERTEX, 0, WorldVertU { vp, float4 { SM_BOULDER_START as f32, 0.0, 0.0, 0.0 }, rigid_bones(mr) });
            gfx::uniforms(gfx::FRAGMENT, 0, WorldFragU { float4 { 0.0, alignment as f32, time as f32, 0.0 }, cam_u, sh0, sh1, sh2, sh3 });
            gfx::draw(SM_BOULDER_CNT);
        }

        // 1B-6. 3D Rustic Wheat & Firewood Bundle (carried in Tiger's paws when helping the village!)
        if cur_act == ACT_HELP && (c_state == ST_WALK || c_state == ST_ACT) {
            let bx = cx + sin(c_yaw) * 0.56;
            let bz = cz + cos(c_yaw) * 0.56;
            let by = island_height(cx, cz) + 1.25;
            let mb = gfx::mul(m_tr(bx, by, bz), gfx::mul(m_ry(c_yaw), m_sc(0.92)));
            gfx::uniforms(gfx::VERTEX, 0, WorldVertU { vp, float4 { SM_BUNDLE_START as f32, 0.0, 0.0, 0.0 }, rigid_bones(mb) });
            gfx::uniforms(gfx::FRAGMENT, 0, WorldFragU { float4 { 0.0, alignment as f32, time as f32, 0.0 }, cam_u, sh0, sh1, sh2, sh3 });
            gfx::draw(SM_BUNDLE_CNT);
        }

        // 1B-7. Radiant Floating 3D Golden Halo Torus (emerges & spins serenely above Good Tiger!)
        let good_halo = clamp((alignment - 0.14) / 0.55, 0.0, 1.0);
        if good_halo > 0.02 {
            let hy_h = island_height(cx, cz) + 3.18 + sin(time * 3.4) * 0.08;
            let mh = gfx::mul(m_tr(cx, hy_h, cz), gfx::mul(m_ry(time * 1.4), m_sc(0.92 * good_halo)));
            gfx::uniforms(gfx::VERTEX, 0, WorldVertU { vp, float4 { SM_HALO_START as f32, 0.0, 0.0, 0.0 }, rigid_bones(mh) });
            gfx::uniforms(gfx::FRAGMENT, 0, WorldFragU { float4 { 3.0, alignment as f32, time as f32, 0.0 }, cam_u, sh0, sh1, sh2, sh3 });
            gfx::draw(SM_HALO_CNT);
        }

        // 1B-8. Sculpted Articulated 6-Bone 3D God Hand (alignment-reactive!)
        let hand_bones = build_hand_bones(time);
        gfx::uniforms(gfx::VERTEX, 0, WorldVertU { vp, float4 { SM_HAND_START as f32, 1.0, 0.0, 0.0 }, hand_bones });
        gfx::uniforms(gfx::FRAGMENT, 0, WorldFragU { float4 { 2.0, alignment as f32, time as f32, 0.0 }, cam_u, sh0, sh1, sh2, sh3 });
        gfx::draw(SM_HAND_CNT);
    }

    // 1C. HERO 14-BONE RIGGED 3D TEMPLE TIGER CREATURE (WITH GROWING 3D EVIL HORNS!)
    if r_tiger {
        let tb = build_tiger_bones(time);
        let pet_g = if c_state == ST_PET { clamp(c_timer / 1.15, 0.0, 1.0) } else { 0.0 };
        let slp_f = if c_state == ST_SLAP { clamp(c_timer / 0.65, 0.0, 1.0) } else { 0.0 };
        gfx::bind(tiger_pipe);
        gfx::bind_texture(gfx::VERTEX, 0, tiger_tex, smp_near);
        gfx::uniforms(gfx::VERTEX, 0, TigerVertU { vp, tb });
        gfx::uniforms(gfx::FRAGMENT, 0, TigerFragU {
            float4 { time as f32, alignment as f32, pet_g as f32, slp_f as f32 },
            cam_u,
        });
        gfx::draw(TIGER_VERTS);
    }

    // 1D. Alignment-Reactive Animated 3D Turquoise Ocean Plane + Splash Ripples!
    gfx::bind(ocean_pipe);
    gfx::uniforms(gfx::VERTEX, 0, OceanVertU { vp });
    gfx::uniforms(gfx::FRAGMENT, 0, OceanFragU {
        float4 { time as f32, alignment as f32, 0.0, 0.0 },
        cam_u,
        float4 { sp_x as f32, sp_z as f32, sp_age as f32, if sp_on { 1.0 } else { 0.0 } },
    });
    gfx::draw(6);

    gfx::end_pass();

    // ---- PASS 2: Crisp 2x SSAA Downsample to 960x600 ----
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(blit_pipe);
    gfx::bind_texture(gfx::FRAGMENT, 0, ssaa_color, smp_lin);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    // Crisp 3D-projected Leash, particles, floating feedback, and HUD!
    draw_3d_leash_and_fx(vp, time);
    draw_hud();
}
