namespace god_hand_lesson;
import stage;
import std;
import math;
import gfx;

// True real-time 3D WebGL2 Black & White-inspired God Hand physics engine (2x SSAA).
// Hover a sculpted articulated 6-bone 3D God Hand over a sunlit 3D Eden Island surrounded by
// an animated 3D turquoise ocean, cast real-time 3D altitude shadows onto the rolling terrain,
// pluck up 3D boulders, trees, sheep, and villagers on a mass-weighted 3D damped spring,
// and whip-throw them using a 6-frame rolling 3D velocity buffer with real splashes!

let LOOP = 18.0;
let STEP = 1.0 / 60.0;
let GRAV = 16.5;

let SS_W = 1920;
let SS_H = 1200;
let MESH_W = 512;
let MESH_H = 1145;

// Submesh vertex ranges inside public/art/blender/bw-world-hand-mesh.png
// (Packed from MIT WebXR anatomical 3D hand + CC0 Quaternius Medieval Village, Nature & Animals packs!)
let SM_TERRAIN_START = 0;       let SM_TERRAIN_CNT = 15390;
let SM_HAND_START = 15390;      let SM_HAND_CNT = 11538;
let SM_BOULDER_START = 26928;   let SM_BOULDER_CNT = 204;
let SM_TREE_START = 27132;      let SM_TREE_CNT = 8664;
let SM_SHEEP_START = 35796;     let SM_SHEEP_CNT = 4296;
let SM_VILL_START = 40092;      let SM_VILL_CNT = 16428;
let SM_COTTAGE_START = 56520;   let SM_COTTAGE_CNT = 17274;
let SM_COTTAGE2_START = 76938;  let SM_COTTAGE2_CNT = 21486;
let SM_WELL_START = 98424;      let SM_WELL_CNT = 5610;
let SM_PINE_START = 104034;     let SM_PINE_CNT = 5733;
let SM_COW_START = 109767;      let SM_COW_CNT = 7350;

let KIND_BOULDER = 0;
let KIND_TREE = 1;
let KIND_SHEEP = 2;
let KIND_VILLAGER = 3;
let KIND_PINE = 4;
let KIND_COW = 5;

let OBJ_COUNT = 8;
let PART_COUNT = 56;
let TRAIL_LEN = 22;
let HIST_LEN = 6;

// Fixed heroic 3D Eden overview camera (frames sunlit cerulean sky + clouds, 3D village hills, AND turquoise bay!)
let CAM_EX = 0.65; let CAM_EY = 5.35; let CAM_EZ = 12.6;
let CAM_TX = -0.05; let CAM_TY = 1.55; let CAM_TZ = -0.5;
let CAM_FOV = 38.0 * PI / 180.0;
let CAM_ASP = 1.6;

// ---- PASS 1A: Sunlit Eden Cerulean Sky + Drifting Cumulus Clouds ----
let SKY_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform SkyU {
        vec4 u_sky; // time, 0, 0, 0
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
        float a = hash21(i);
        float b = hash21(i + vec2(1.0, 0.0));
        float c = hash21(i + vec2(0.0, 1.0));
        float d = hash21(i + vec2(1.0, 1.0));
        return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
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
        // Horizon sits cleanly around uv.y ~ 0.24 from our elevated 3D island camera
        float h = clamp(1.0 - uv.y / 0.34, 0.0, 1.0);
        vec3 zenith = vec3(0.16, 0.49, 0.84);
        vec3 mid_sky = vec3(0.42, 0.74, 0.94);
        vec3 horiz = vec3(0.76, 0.91, 0.96);
        vec3 sky = mix(horiz, mid_sky, smoothstep(0.0, 0.42, h));
        sky = mix(sky, zenith, smoothstep(0.32, 1.0, h));

        // Warm Eden sun glow upper-right
        vec2 sun_p = vec2(0.80, 0.09);
        float ds = length((uv - sun_p) * vec2(1.6, 1.0));
        sky += vec3(1.0, 0.94, 0.74) * exp(-ds * 4.5) * 0.42;
        sky += vec3(1.0, 0.98, 0.88) * exp(-ds * 22.0) * 0.75;

        // Soft drifting sunlit Mediterranean cumulus clouds
        if (uv.y < 0.34) {
            vec2 cp = vec2(uv.x * 5.2 + t * 0.025, uv.y * 10.5);
            float cl = fbm(cp);
            float c_mask = smoothstep(0.50, 0.78, cl) * smoothstep(0.32, 0.14, uv.y) * smoothstep(0.0, 0.06, uv.y);
            float cl_lit = smoothstep(0.44, 0.72, fbm(cp + vec2(0.18, -0.18)));
            vec3 cloud_c = mix(vec3(0.80, 0.89, 0.96), vec3(1.0, 0.98, 0.94), cl_lit);
            sky = mix(sky, cloud_c, c_mask * 0.85);
        }

        // Subtle misty turquoise distant sea-haze below horizon so ocean blends seamlessly
        if (uv.y > 0.22) {
            vec3 deep_sea = vec3(0.08, 0.48, 0.68);
            sky = mix(sky, deep_sea, smoothstep(0.22, 0.40, uv.y));
        }

        color = vec4(clamp(sky, 0.0, 1.0), 1.0);
    }
    """);

// ---- PASS 1B: SHARED 3D MESH VERTEX SHADER (Terrain, Cottages, Props & 6-Bone God Hand!) ----
let MESH_VS = embed_shader("vert", """
    #version 450
    layout(set = 0, binding = 0) uniform sampler2D u_mesh;
    layout(set = 1, binding = 0) uniform MeshVertU {
        mat4 u_vp;
        vec4 u_meta;      // x = vtx_offset, y = is_skinned (0 or 1), z = 0, w = 0
        mat4 u_bones[6];  // bone 0 = model matrix for rigid meshes; bones 0..5 for articulated God Hand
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

let MESH_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec3 v_wpos;
    layout(location = 1) in vec3 v_wnrm;
    layout(location = 2) in vec3 v_col;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform MeshFragU {
        vec4 u_flags;     // x = is_terrain, y = is_hand, z = is_grabbed_hi, w = time
        vec4 u_cam;       // eye xyz, pinching
        vec4 u_hand_sh;   // hx, hz, h_above_ground, show_reticle
        vec4 u_sh[8];     // dynamic 3D ground shadows: x, z, h_above, radius
    };

    void main() {
        bool is_terrain = u_flags.x > 0.5;
        bool is_hand    = u_flags.y > 0.5;
        float hi_glow   = u_flags.z;
        float time      = u_flags.w;

        vec3 N = normalize(v_wnrm);
        vec3 V = normalize(u_cam.xyz - v_wpos);
        vec3 L = normalize(vec3(0.58, 0.78, 0.34));
        vec3 H = normalize(L + V);

        vec3 albedo = v_col;
        if (is_terrain) {
            // Subtle sunlit meadow micro-detail so the 3D hills feel lush & tactile!
            float g1 = sin(v_wpos.x * 3.4 + v_wpos.z * 2.7) * cos(v_wpos.x * 2.1 - v_wpos.z * 3.8);
            float g2 = sin(v_wpos.x * 9.5 - v_wpos.z * 8.2) * 0.5;
            albedo *= (1.0 + 0.045 * g1 + 0.025 * g2);
            // Warm wet shoreline darkening near sea level
            if (v_wpos.y < 0.14 && v_wpos.y > -0.18) {
                float w = 1.0 - abs(v_wpos.y) / 0.18;
                albedo *= (1.0 - 0.18 * w);
            }
        }

        // Bright Eden Hemisphere + Golden Directional Sun Lighting
        float ndl = max(dot(N, L), 0.0);
        float wrap_ndl = clamp(dot(N, L) * 0.72 + 0.28, 0.0, 1.0);
        vec3 sky_amb = mix(vec3(0.24, 0.34, 0.28), vec3(0.50, 0.72, 0.94), N.y * 0.5 + 0.5);
        vec3 sun_col = vec3(1.18, 1.09, 0.90);

        float sh_occ = 1.0;
        vec3 reticle_add = vec3(0.0);

        if (is_terrain) {
            // Soft static contact shadows beneath the 3 hilltop cottages
            vec2 c0 = v_wpos.xz - vec2(-5.2, -1.6);
            vec2 c1 = v_wpos.xz - vec2(-3.0, -3.5);
            vec2 c2 = v_wpos.xz - vec2(-6.3, 0.9);
            sh_occ *= (1.0 - 0.34 * exp(-dot(c0, c0) * 0.42));
            sh_occ *= (1.0 - 0.34 * exp(-dot(c1, c1) * 0.46));
            sh_occ *= (1.0 - 0.32 * exp(-dot(c2, c2) * 0.50));

            // Real-time altitude-responsive 3D shadows for ALL 8 interactive props!
            for (int i = 0; i < 8; i++) {
                float r0 = u_sh[i].w;
                if (r0 <= 0.01) continue;
                float ha = max(0.0, u_sh[i].z);
                float r = r0 * (1.0 + ha * 0.18);
                vec2 d = v_wpos.xz - u_sh[i].xy;
                float d2 = dot(d, d) / max(0.04, r * r);
                float strength = clamp(0.46 / (1.0 + ha * 0.28), 0.06, 0.48);
                sh_occ *= (1.0 - strength * exp(-d2 * 1.65));
            }

            // Iconic Black & White God Hand Ground Altitude Shadow + Golden Target Reticle!
            vec2 hd = v_wpos.xz - u_hand_sh.xy;
            float h_alt = max(0.0, u_hand_sh.z);
            float hr = 0.72 + h_alt * 0.16;
            float hd_len = length(hd);
            float h_str = clamp(0.52 / (1.0 + h_alt * 0.22), 0.10, 0.52);
            sh_occ *= (1.0 - h_str * exp(-(hd_len * hd_len) / (hr * hr * 0.65)));

            // Subtle glowing golden cursor ring projected right onto the 3D grass!
            float ring_r = 0.58 + 0.06 * sin(time * 4.5);
            float ring_w = exp(-pow((hd_len - ring_r) * 14.0, 2.0));
            float pin_col = u_cam.w > 0.5 ? 1.0 : 0.0;
            vec3 rc = mix(vec3(1.0, 0.92, 0.52), vec3(0.45, 0.96, 1.0), pin_col);
            reticle_add += rc * ring_w * (0.45 + 0.25 * pin_col);
        }

        vec3 lit = albedo * (sky_amb * 0.56 + sun_col * (0.28 + 0.78 * wrap_ndl) * sh_occ);

        // Specular sheen & celestial warmth on the sculpted 3D God Hand!
        if (is_hand) {
            float spec = pow(max(dot(N, H), 0.0), 36.0);
            // Detect antique gold cuff vs luminous alabaster vs glowing sapphire gem
            bool is_gem = (albedo.b > 0.80 && albedo.r < 0.35);
            bool is_gold = (albedo.r > 0.65 && albedo.g > 0.42 && albedo.b < 0.45);
            if (is_gem) {
                lit = vec3(0.32, 0.92, 1.0) * (1.25 + 0.30 * sin(time * 5.0));
            } else if (is_gold) {
                lit += vec3(1.0, 0.88, 0.46) * spec * 0.85;
            } else {
                // Warm marble-ivory subsurface rim light so the 3D God Hand glows divinely!
                float fres = pow(1.0 - max(dot(N, V), 0.0), 2.5);
                lit += vec3(1.0, 0.95, 0.82) * spec * 0.35 + vec3(1.0, 0.92, 0.72) * fres * 0.34;
            }
        } else {
            // Subtle warm rim & sunlit cottage window glow
            float fres = pow(1.0 - max(dot(N, V), 0.0), 3.2);
            lit += vec3(0.75, 0.88, 0.95) * fres * 0.14;
            if (!is_terrain && albedo.r > 0.94 && albedo.g > 0.80 && albedo.b < 0.52) {
                lit = vec3(1.32, 1.08, 0.52); // cozy glowing cottage windows!
            }
        }

        // Subtle sunlit hover/grab highlight on the active prop!
        if (hi_glow > 0.01) {
            float fres = pow(1.0 - max(dot(N, V), 0.0), 2.0);
            lit += vec3(1.0, 0.92, 0.55) * (0.14 + 0.42 * fres) * hi_glow;
        }

        lit += reticle_add;

        // Soft sunlit aerial haze toward distant horizons
        float dist = length(u_cam.xyz - v_wpos);
        float fog = smoothstep(17.0, 44.0, dist);
        lit = mix(lit, vec3(0.68, 0.86, 0.95), fog * 0.55);

        // Filmic gentle tone map
        vec3 final_c = lit / (vec3(1.0) + lit * 0.16);
        final_c = pow(max(final_c, 0.0), vec3(0.95));
        color = vec4(clamp(final_c, 0.0, 1.0), 1.0);
    }
    """);

// ---- PASS 1C: ANIMATED 3D TURQUOISE OCEAN PLANE WITH SHORELINE FOAM & SPLASH RIPPLES ----
let OCEAN_VS = embed_shader("vert", """
    #version 450
    layout(set = 1, binding = 0) uniform OceanVertU {
        mat4 u_vp;
    };
    layout(location = 0) out vec3 v_wpos;

    void main() {
        // Large horizontal water quad at y = 0.0 spanning [-75, +75]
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
        vec4 u_time;    // time, 0, 0, 0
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
        vec2 p = v_wpos.xz;
        float h = island_height(p.x, p.y);
        float depth = max(0.0, -h);

        // Dual animated Mediterranean ripple normals
        float w1 = sin(p.x * 1.45 + p.y * 0.85 + t * 2.1);
        float w2 = cos(p.x * 2.35 - p.y * 1.95 - t * 2.7);
        float w3 = sin(p.x * 4.8 + p.y * 3.9 + t * 3.6);
        vec3 N = normalize(vec3((w1 * 0.045 + w2 * 0.032 + w3 * 0.016), 1.0, (w2 * 0.042 - w1 * 0.030)));

        vec3 V = normalize(u_cam.xyz - v_wpos);
        vec3 L = normalize(vec3(0.58, 0.78, 0.34));
        vec3 H = normalize(L + V);

        vec3 shallow_c = vec3(0.14, 0.76, 0.80);
        vec3 mid_c     = vec3(0.07, 0.56, 0.76);
        vec3 deep_c    = vec3(0.05, 0.36, 0.62);
        vec3 water = mix(shallow_c, mid_c, smoothstep(0.05, 0.55, depth));
        water = mix(water, deep_c, smoothstep(0.55, 1.30, depth));

        // Sky reflection + sparkling sunlit sea glints!
        float fres = pow(1.0 - max(dot(N, V), 0.0), 3.2);
        water = mix(water, vec3(0.64, 0.86, 0.96), fres * 0.48);
        float spec = pow(max(dot(N, H), 0.0), 72.0);
        water += vec3(1.0, 0.97, 0.84) * spec * 0.95;

        // Animated lapping white foam along the curving golden sandy beach!
        float wave_lap = sin(depth * 22.0 - t * 3.4 + w1 * 1.5);
        float shore_band = smoothstep(0.24, 0.01, depth);
        float foam_line = smoothstep(0.16, 0.02, depth) * (0.55 + 0.45 * smoothstep(0.2, 0.85, wave_lap));
        float foam_crest = smoothstep(0.65, 0.95, wave_lap) * shore_band * 0.65;
        float foam = clamp(foam_line + foam_crest, 0.0, 1.0);
        water = mix(water, vec3(0.95, 0.99, 1.0), foam * 0.85);

        // Expanding 3D turquoise/white splash rings on bay impact!
        if (u_splash.w > 0.5) {
            float sd = length(p - u_splash.xy);
            float age = u_splash.z;
            float fade = clamp(1.0 - age / 1.8, 0.0, 1.0);
            float r1 = 0.25 + age * 2.1;
            float r2 = 0.10 + age * 1.35;
            float ring1 = exp(-pow((sd - r1) * 4.5, 2.0));
            float ring2 = exp(-pow((sd - r2) * 5.2, 2.0));
            float sp_foam = (ring1 + ring2 * 0.7) * fade;
            water = mix(water, vec3(0.96, 1.0, 1.0), clamp(sp_foam, 0.0, 0.92));
        }

        // Smooth atmospheric horizon blend so ocean runs seamlessly into sky!
        float dist = length(u_cam.xyz - v_wpos);
        float hfog = smoothstep(22.0, 62.0, dist);
        water = mix(water, vec3(0.72, 0.89, 0.96), hfog * 0.92);

        // Crystal-clear translucent shallow edge over submerged golden sandbar, opaque deep sea!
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
        float vig = 1.0 - 0.10 * dot(uv - 0.5, uv - 0.5) * 2.0;
        color = vec4(clamp(c * vig, 0.0, 1.0), 1.0);
    }
    """);

struct SkyU { u_sky: float4 }
struct MeshVertU {
    u_vp: gfx::mat4,
    u_meta: float4,
    u_bones: gfx::mat4[6],
}
struct MeshFragU {
    u_flags: float4,
    u_cam: float4,
    u_hand_sh: float4,
    u_sh: float4[8],
}
struct OceanVertU { u_vp: gfx::mat4 }
struct OceanFragU {
    u_time: float4,
    u_cam: float4,
    u_splash: float4,
}

struct Prop {
    kind: i64 = 0,
    x: f64 = 0.0,
    y: f64 = 0.0,
    z: f64 = 0.0,
    vx: f64 = 0.0,
    vy: f64 = 0.0,
    vz: f64 = 0.0,
    home_x: f64 = 0.0,
    home_z: f64 = 0.0,
    mass: f64 = 1.0,
    scale: f64 = 1.0,
    yaw: f64 = 0.0,
    pitch: f64 = 0.0,
    roll: f64 = 0.0,
    spin_x: f64 = 0.0,
    spin_z: f64 = 0.0,
    splash_t: f64 = 0.0,
    shout_t: f64 = 0.0,
    phase: f64 = 0.0,
}

struct Particle {
    active: bool = false,
    kind: i64 = 0, // 0=dust, 1=water, 2=leaf
    x: f64 = 0.0,
    y: f64 = 0.0,
    z: f64 = 0.0,
    vx: f64 = 0.0,
    vy: f64 = 0.0,
    vz: f64 = 0.0,
    life: f64 = 0.0,
    max_life: f64 = 0.6,
    size: f64 = 1.5,
}

var gpu_built = false;
var mesh_loaded = false;
var mesh_tex = gfx::Texture { 0 };
var ssaa_color = gfx::Texture { 0 };
var ssaa_depth = gfx::Texture { 0 };
var smp_near = gfx::Sampler { 0 };
var smp_lin = gfx::Sampler { 0 };
var sky_pipe = gfx::Pipeline { 0 };
var mesh_pipe = gfx::Pipeline { 0 };
var ocean_pipe = gfx::Pipeline { 0 };
var blit_pipe = gfx::Pipeline { 0 };

var props: Prop[8] = [Prop {}; 8];
var parts: Particle[56] = [Particle {}; 56];

// 3D God Hand position & articulation state (world Y-up!)
var hx = 0.0;
var hy = 3.2;
var hz = 1.0;
var hand_vx = 0.0;
var hand_vy = 0.0;
var hand_vz = 0.0;
var hand_pinch = 0.0;
var hand_tilt_x = 0.0;
var hand_tilt_z = 0.0;
var grab_idx: i64 = -1;
var pinching = false;
var was_user_down = false;
var user_active = false;

// 6-frame rolling 3D velocity buffer (keeps flick whip despite release hesitation!)
var hist_vx: f64[6] = [0.0; 6];
var hist_vy: f64[6] = [0.0; 6];
var hist_vz: f64[6] = [0.0; 6];
var hist_head: i64 = 0;
var last_throw_speed = 0.0;

// 3D Flight trail for thrown prop
var trail_x: f64[22] = [0.0; 22];
var trail_y: f64[22] = [0.0; 22];
var trail_z: f64[22] = [0.0; 22];
var trail_n: i64 = 0;
var trail_idx: i64 = -1;

// Active 3D ocean splash ripple
var sp_x = 5.5;
var sp_z = 0.5;
var sp_age = 9.0;
var sp_on = false;

var sim_tick: i64 = 0;
var inited = false;
var last_spring = true;
var last_history = true;
var rng_state = 1.0;

fn rand01() -> f64 {
    rng_state += 1.0;
    let v = sin(rng_state * 127.1 + 311.7) * 43758.5453;
    return v - floor(v);
}

fn lerp(a: f64, b: f64, u: f64) -> f64 { return a + (b - a) * u; }
fn smooth01(u: f64) -> f64 {
    let c = clamp(u, 0.0, 1.0);
    return c * c * (3.0 - 2.0 * c);
}

fn m_tr(x: f64, y: f64, z: f64) -> gfx::mat4 { return gfx::translate(float3 { x as f32, y as f32, z as f32 }); }
fn m_sc(s: f64) -> gfx::mat4 { return gfx::scale(float3 { s as f32, s as f32, s as f32 }); }
fn m_rx(a: f64) -> gfx::mat4 { return gfx::rotate(float3 { 1.0, 0.0, 0.0 }, a as f32); }
fn m_ry(a: f64) -> gfx::mat4 { return gfx::rotate(float3 { 0.0, 1.0, 0.0 }, a as f32); }
fn m_rz(a: f64) -> gfx::mat4 { return gfx::rotate(float3 { 0.0, 0.0, 1.0 }, a as f32); }
fn piv_rot(px: f64, py: f64, pz: f64, r: gfx::mat4) -> gfx::mat4 {
    return gfx::mul(m_tr(px, py, pz), gfx::mul(r, m_tr(-px, -py, -pz)));
}

// EXACT analytical Eden Island height matching Blender mesh & Ocean GLSL!
fn island_height(x: f64, z: f64) -> f64 {
    let dx = (x + 2.2) / 7.8;
    let dz = (z + 0.5) / 6.8;
    let r2 = dx * dx + dz * dz;
    let cx = (x - 4.4) / 3.4;
    let cz = (z - 0.5) / 4.2;
    let cove = 0.72 * exp(-(cx * cx + cz * cz));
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

fn surface_y(x: f64, z: f64) -> f64 {
    return max(0.0, island_height(x, z));
}

fn in_water(x: f64, z: f64) -> bool {
    return island_height(x, z) < 0.04;
}

// Exact 3D Camera Ray -> Terrain/Ocean intersection for interactive mouse picking!
fn screen_to_world(sx: f64, sy: f64) -> f64, f64, f64 {
    let fx = CAM_TX - CAM_EX; let fy = CAM_TY - CAM_EY; let fz = CAM_TZ - CAM_EZ;
    let fl = sqrt(fx * fx + fy * fy + fz * fz);
    let dx0 = fx / fl; let dy0 = fy / fl; let dz0 = fz / fl;
    // right = normalize(cross(fwd, (0,1,0))) = normalize((-dz0, 0, dx0))
    let rl = max(0.0001, hypot(dz0, dx0));
    let rx = -dz0 / rl; let ry = 0.0; let rz = dx0 / rl;
    // up = cross(right, fwd)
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

    // Raymarch forward to hit terrain or water plane y = 0
    var t_lo = 1.0;
    var t_hi = 34.0;
    var hit = false;
    var t = 2.0;
    for step in 48 {
        let px = CAM_EX + vx * t;
        let py = CAM_EY + vy * t;
        let pz = CAM_EZ + vz * t;
        let sy_h = surface_y(px, pz);
        if py <= sy_h {
            t_hi = t;
            hit = true;
            break;
        }
        t_lo = t;
        t += 0.65;
    }
    if hit {
        for b in 10 {
            let tm = 0.5 * (t_lo + t_hi);
            let px = CAM_EX + vx * tm;
            let py = CAM_EY + vy * tm;
            let pz = CAM_EZ + vz * tm;
            if py <= surface_y(px, pz) { t_hi = tm; } else { t_lo = tm; }
        }
        let tf = 0.5 * (t_lo + t_hi);
        let wx = clamp(CAM_EX + vx * tf, -6.5, 7.5);
        let wz = clamp(CAM_EZ + vz * tf, -5.0, 4.5);
        return wx, surface_y(wx, wz), wz;
    }
    // Fallback flat plane y = 0.8
    let tf = clamp((0.8 - CAM_EY) / min(-0.05, vy), 3.0, 28.0);
    let wx = clamp(CAM_EX + vx * tf, -6.5, 7.5);
    let wz = clamp(CAM_EZ + vz * tf, -5.0, 4.5);
    return wx, surface_y(wx, wz), wz;
}

// Project 3D world point to 2D stage coordinates [0..160, 0..100]
fn project_stage(vp: gfx::mat4, x: f64, y: f64, z: f64) -> f64, f64, bool {
    let c = gfx::mul(vp, float4 { x as f32, y as f32, z as f32, 1.0 });
    if c.w <= 0.1 { return -50.0, -50.0, false; }
    let sx = ((c.x / c.w) as f64 * 0.5 + 0.5) * 160.0;
    let sy = (0.5 - (c.y / c.w) as f64 * 0.5) * 100.0;
    return sx, sy, true;
}

fn spawn_part(kind: i64, x: f64, y: f64, z: f64, vx: f64, vy: f64, vz: f64, life: f64, size: f64) {
    for i in PART_COUNT {
        if !parts[i].active {
            parts[i] = Particle { true, kind, x, y, z, vx, vy, vz, life, life, size };
            return;
        }
    }
}

fn spawn_dust(x: f64, y: f64, z: f64, count: i64) {
    for k in count {
        let a = rand01() * 2.0 * PI;
        let sp = 1.0 + rand01() * 2.4;
        spawn_part(0, x, y + 0.12, z, cos(a) * sp, 1.2 + rand01() * 2.2, sin(a) * sp, 0.45 + rand01() * 0.3, 1.3 + rand01() * 1.1);
    }
}

fn spawn_leaves(x: f64, y: f64, z: f64, count: i64) {
    for k in count {
        let a = rand01() * 2.0 * PI;
        let sp = 0.8 + rand01() * 2.6;
        spawn_part(2, x + (rand01() - 0.5) * 0.8, y + 0.9 + rand01() * 0.8, z + (rand01() - 0.5) * 0.8,
                   cos(a) * sp, 1.5 + rand01() * 2.2, sin(a) * sp, 0.75 + rand01() * 0.45, 1.2 + rand01() * 0.7);
    }
}

fn spawn_splash(x: f64, z: f64) {
    sp_x = x;
    sp_z = z;
    sp_age = 0.0;
    sp_on = true;
    for k in 18 {
        let a = rand01() * 2.0 * PI;
        let sp = 1.4 + rand01() * 3.8;
        spawn_part(1, x, 0.1, z, cos(a) * sp, 3.8 + rand01() * 4.5, sin(a) * sp, 0.55 + rand01() * 0.35, 1.4 + rand01() * 1.1);
    }
}

fn reset_world() {
    rng_state = 1.0;
    sim_tick = 0;
    grab_idx = -1;
    pinching = false;
    hand_pinch = 0.0;
    hand_tilt_x = 0.0;
    hand_tilt_z = 0.0;
    hx = -0.8; hz = 1.6; hy = island_height(hx, hz) + 2.4;
    hand_vx = 0.0; hand_vy = 0.0; hand_vz = 0.0;
    for i in HIST_LEN { hist_vx[i] = 0.0; hist_vy[i] = 0.0; hist_vz[i] = 0.0; }
    hist_head = 0;
    last_throw_speed = 0.0;
    trail_n = 0;
    trail_idx = -1;
    sp_on = false;
    sp_age = 9.0;
    for i in PART_COUNT { parts[i].active = false; }

    // 8 lively 3D interactive CC0 Eden props spread across the sunlit meadow!
    // 0: Hero CC0 mossy granite boulder (front-center — thrown first!)
    props[0] = Prop { KIND_BOULDER, -0.4, island_height(-0.4, 1.15), 1.15, 0.0, 0.0, 0.0, -0.4, 1.15, 3.2, 0.96, 0.3, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.2 };
    // 1: Second CC0 mossy boulder near cove
    props[1] = Prop { KIND_BOULDER, 2.0, island_height(2.0, -0.35), -0.35, 0.0, 0.0, 0.0, 2.0, -0.35, 3.0, 0.84, 1.8, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.4 };
    // 2: Hero uprootable CC0 pine tree (mid-left — thrown second!)
    props[2] = Prop { KIND_PINE, -2.15, island_height(-2.15, -0.75), -0.75, 0.0, 0.0, 0.0, -2.15, -0.75, 2.0, 0.96, 0.6, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.5 };
    // 3: CC0 stylized oak tree on back meadow
    props[3] = Prop { KIND_TREE, 0.95, island_height(0.95, -2.45), -2.45, 0.0, 0.0, 0.0, 0.95, -2.45, 2.0, 0.98, 2.4, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 2.2 };
    // 4: CC0 grazing pasture cow (front-right meadow!)
    props[4] = Prop { KIND_COW, 1.25, island_height(1.25, 1.95), 1.95, 0.0, 0.0, 0.0, 1.25, 1.95, 1.45, 1.00, 0.35, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.8 };
    // 5: Fluffy white grazing sheep (left meadow!)
    props[5] = Prop { KIND_SHEEP, -2.75, island_height(-2.75, 2.15), 2.15, 0.0, 0.0, 0.0, -2.75, 2.15, 0.72, 1.00, -0.6, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 3.5 };
    // 6: Hero CC0 medieval farmer villager (village clearing — lifted third!)
    props[6] = Prop { KIND_VILLAGER, -1.75, island_height(-1.75, 1.45), 1.45, 0.0, 0.0, 0.0, -1.75, 1.45, 0.82, 1.00, 0.25, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.9 };
    // 7: Second CC0 farmer villager near the stone wishing well!
    props[7] = Prop { KIND_VILLAGER, -3.15, island_height(-3.15, 0.25), 0.25, 0.0, 0.0, 0.0, -3.15, 0.25, 0.82, 0.98, 0.65, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 4.1 };
}

fn find_nearest_prop(x: f64, z: f64) -> i64 {
    var best: i64 = -1;
    var best_d = 1.65;
    for i in OBJ_COUNT {
        if props[i].splash_t > 0.0 { continue; }
        let d = hypot(props[i].x - x, props[i].z - z);
        if d < best_d {
            best_d = d;
            best = i;
        }
    }
    return best;
}

fn start_grab(idx: i64) {
    if idx < 0 || idx >= OBJ_COUNT { return; }
    grab_idx = idx;
    pinching = true;
    trail_n = 0;
    trail_idx = -1;
    if props[idx].kind == KIND_TREE || props[idx].kind == KIND_PINE {
        spawn_leaves(props[idx].x, props[idx].y, props[idx].z, 10);
        spawn_dust(props[idx].x, props[idx].y, props[idx].z, 7);
    } else if props[idx].kind == KIND_BOULDER {
        spawn_dust(props[idx].x, props[idx].y, props[idx].z, 8);
    } else {
        props[idx].shout_t = 1.1;
    }
}

fn compute_release_vel(use_history: bool) -> f64, f64, f64 {
    if !use_history {
        return hand_vx * 0.85, max(0.4, hand_vy * 0.75 + 0.8), hand_vz * 0.85;
    }
    // Weighted 6-frame rolling velocity buffer (peaks during recent whip before finger release pause!)
    var sx = 0.0; var sy = 0.0; var sz = 0.0; var sw = 0.0;
    for i in HIST_LEN {
        let idx = (hist_head - 1 - i + HIST_LEN * 4) % HIST_LEN;
        let w = if i == 0 { 0.45 } else if i <= 3 { 1.35 } else { 0.85 };
        sx += hist_vx[idx] * w;
        sy += hist_vy[idx] * w;
        sz += hist_vz[idx] * w;
        sw += w;
    }
    let vx = (sx / sw) * 1.48;
    let vz = (sz / sw) * 1.48;
    let spd = hypot(vx, vz);
    let vy = clamp((sy / sw) * 0.90 + 3.1 + spd * 0.36, 2.2, 12.5);
    return vx, vy, vz;
}

fn release_grab(use_history: bool) {
    if grab_idx < 0 { pinching = false; return; }
    let idx = grab_idx;
    let vx, vy, vz = compute_release_vel(use_history);
    let inv_m = 1.0 / (0.72 + props[idx].mass * 0.14);
    props[idx].vx = vx * inv_m;
    props[idx].vy = vy * inv_m;
    props[idx].vz = vz * inv_m;
    let spd = sqrt(props[idx].vx * props[idx].vx + props[idx].vz * props[idx].vz);
    last_throw_speed = spd;
    props[idx].spin_x = clamp(props[idx].vz * 0.45, -4.5, 4.5);
    props[idx].spin_z = clamp(-props[idx].vx * 0.45, -4.5, 4.5);
    if props[idx].kind >= KIND_SHEEP { props[idx].shout_t = 1.6; }
    trail_n = 0;
    trail_idx = idx;
    grab_idx = -1;
    pinching = false;
}

// Scripted 3D autopilot demonstrating all 3 iconic Black & White grab-and-throw tricks!
fn autopilot_target(t: f64) -> f64, f64, f64, bool, i64 {
    if t < 5.6 {
        // ACT 1: Pluck heavy mossy 3D boulder -> spring lag -> whip-flick across bay -> SPLASH!
        let bx = props[0].home_x; let bz = props[0].home_z; let bg = island_height(bx, bz);
        if t < 0.70 {
            let u = smooth01(t / 0.70);
            return lerp(-2.2, bx, u), bg + lerp(2.8, 1.35, u), lerp(2.0, bz, u), false, -1;
        } else if t < 1.15 {
            let u = smooth01((t - 0.70) / 0.45);
            return bx, bg + lerp(1.35, 0.78, u), bz, u > 0.65, 0;
        } else if t < 2.10 {
            let u = smooth01((t - 1.15) / 0.95);
            return lerp(bx, bx - 1.15, u), bg + lerp(0.78, 3.05, u), lerp(bz, bz + 0.55, u), true, 0;
        } else if t < 2.62 {
            // Fast powerful rightward 3D whip across the meadow!
            let u = (t - 2.10) / 0.52;
            let e = u * u * (1.8 - 0.8 * u);
            return lerp(bx - 1.15, 2.75, e), bg + lerp(3.05, 3.55, e), lerp(bz + 0.55, 0.35, e), true, 0;
        } else if t < 2.72 {
            // Authentic 100ms human finger release hesitation! (Exposes why 6-frame buffer matters!)
            return 2.78, bg + 3.52, 0.34, true, 0;
        } else if t < 4.50 {
            let u = smooth01((t - 2.72) / 1.78);
            return lerp(2.78, 1.85, u), bg + lerp(3.52, 2.55, u), lerp(0.34, 0.25, u), false, -1;
        } else {
            let u = smooth01((t - 4.50) / 1.10);
            return lerp(1.85, props[2].home_x, u), island_height(props[2].home_x, props[2].home_z) + lerp(2.8, 2.15, u), lerp(0.25, props[2].home_z, u), false, -1;
        }
    } else if t < 11.6 {
        // ACT 2: Uproot gnarled 3D oak tree -> leaf burst -> whip-throw spinning into the bay!
        let lt = t - 5.6;
        let tx = props[2].home_x; let tz = props[2].home_z; let tg = island_height(tx, tz);
        if lt < 0.65 {
            let u = smooth01(lt / 0.65);
            return tx, tg + lerp(2.15, 1.15, u), tz, u > 0.65, 2;
        } else if lt < 1.85 {
            let u = smooth01((lt - 0.65) / 1.20);
            return lerp(tx, tx - 0.95, u), tg + lerp(1.15, 3.45, u), lerp(tz, tz + 0.4, u), true, 2;
        } else if lt < 2.38 {
            let u = (lt - 1.85) / 0.53;
            let e = u * u * (1.7 - 0.7 * u);
            return lerp(tx - 0.95, 2.55, e), tg + lerp(3.45, 3.85, e), lerp(tz + 0.4, -0.35, e), true, 2;
        } else if lt < 2.48 {
            return 2.58, tg + 3.82, -0.36, true, 2;
        } else if lt < 4.55 {
            let u = smooth01((lt - 2.48) / 2.07);
            return lerp(2.58, 0.5, u), island_height(0.5, 0.5) + lerp(3.6, 2.5, u), lerp(-0.36, 0.75, u), false, -1;
        } else {
            let u = smooth01((lt - 4.55) / 1.45);
            let vx = props[6].home_x; let vz = props[6].home_z;
            return lerp(0.5, vx, u), island_height(vx, vz) + lerp(2.5, 1.9, u), lerp(0.75, vz, u), false, -1;
        }
    } else {
        // ACT 3: Gently pluck lightweight 3D villager -> playful arc across meadow -> soft bounce!
        let lt = t - 11.6;
        let vx = props[6].home_x; let vz = props[6].home_z; let vg = island_height(vx, vz);
        if lt < 0.70 {
            let u = smooth01(lt / 0.70);
            return vx, vg + lerp(1.9, 0.95, u), vz, u > 0.62, 6;
        } else if lt < 2.15 {
            let u = smooth01((lt - 0.70) / 1.45);
            return lerp(vx, 0.25, u), island_height(0.25, 0.75) + lerp(0.95, 3.15, u), lerp(vz, 0.75, u), true, 6;
        } else if lt < 2.65 {
            let u = (lt - 2.15) / 0.50;
            return lerp(0.25, 1.45, u), island_height(1.45, 1.15) + lerp(3.15, 2.75, u), lerp(0.75, 1.15, u), true, 6;
        } else if lt < 2.74 {
            return 1.47, island_height(1.45, 1.15) + 2.74, 1.15, true, 6;
        } else {
            let u = smooth01((lt - 2.74) / 3.66);
            return lerp(1.47, -1.6, u), island_height(-1.6, 1.6) + lerp(2.74, 2.65, u), lerp(1.15, 1.6, u), false, -1;
        }
    }
}

fn step_sim(t: f64, hover: bool, px: f64, py: f64, use_spring: bool, use_history: bool) {
    let user_down = (hover && pointer_down()) || pad_jump() || pad_action();
    if hover || user_down { user_active = true; }

    var tgt_x = hx;
    var tgt_y = hy;
    var tgt_z = hz;

    if user_active && hover {
        let wx, wy, wz = screen_to_world(px, py);
        tgt_x = wx;
        tgt_z = wz;
        let h_off = if grab_idx >= 0 { 2.55 } else if user_down { 0.85 } else { 2.05 };
        tgt_y = wy + h_off;

        if user_down && !was_user_down {
            let near = find_nearest_prop(tgt_x, tgt_z);
            if near >= 0 { start_grab(near); } else { pinching = true; }
        } else if !user_down && was_user_down {
            if grab_idx >= 0 { release_grab(use_history); }
            pinching = false;
        }
    } else {
        user_active = false;
        let ax, ay, az, want_grab, target_id = autopilot_target(t);
        tgt_x = ax; tgt_y = ay; tgt_z = az;
        if want_grab && grab_idx < 0 && target_id >= 0 {
            if props[target_id].splash_t <= 0.0 { start_grab(target_id); }
        } else if !want_grab && grab_idx >= 0 {
            release_grab(use_history);
        }
    }
    was_user_down = user_down;

    // Smooth responsive 3D God Hand tracking & velocity ring buffer update
    let prev_x = hx; let prev_y = hy; let prev_z = hz;
    let follow = if user_active { 0.42 } else { 0.48 };
    hx += (tgt_x - hx) * follow;
    hy += (tgt_y - hy) * follow;
    hz += (tgt_z - hz) * follow;
    hand_vx = (hx - prev_x) / STEP;
    hand_vy = (hy - prev_y) / STEP;
    hand_vz = (hz - prev_z) / STEP;

    hist_vx[hist_head] = hand_vx;
    hist_vy[hist_head] = hand_vy;
    hist_vz[hist_head] = hand_vz;
    hist_head = (hist_head + 1) % HIST_LEN;

    // Smoothly articulate 5 fingers & hand wrist bank into motion!
    let want_p = if pinching || grab_idx >= 0 { 1.0 } else { 0.0 };
    hand_pinch += (want_p - hand_pinch) * 0.28;
    hand_tilt_z += (clamp(-hand_vx * 0.045, -0.42, 0.42) - hand_tilt_z) * 0.22;
    hand_tilt_x += (clamp(hand_vz * 0.035, -0.32, 0.32) - hand_tilt_x) * 0.22;

    // Update all 8 interactive 3D props!
    for i in OBJ_COUNT {
        if i == grab_idx {
            let hang = if props[i].kind == KIND_TREE || props[i].kind == KIND_PINE { 1.72 } else if props[i].kind == KIND_BOULDER { 1.05 } else { 1.28 };
            let goal_x = hx;
            let goal_y = max(surface_y(hx, hz) + 0.08, hy - hang);
            let goal_z = hz;
            if use_spring {
                // Mass-weighted damped 3D spring: sheep snap lightly, boulders lag heavily underneath!
                let k = 105.0 / props[i].mass;
                let damp = 14.0 / sqrt(props[i].mass);
                let ax = (goal_x - props[i].x) * k - props[i].vx * damp;
                let ay = (goal_y - props[i].y) * k - props[i].vy * damp;
                let az = (goal_z - props[i].z) * k - props[i].vz * damp;
                props[i].vx += ax * STEP;
                props[i].vy += ay * STEP;
                props[i].vz += az * STEP;
                props[i].x += props[i].vx * STEP;
                props[i].y += props[i].vy * STEP;
                props[i].z += props[i].vz * STEP;
                let ground_here = surface_y(props[i].x, props[i].z);
                if props[i].y < ground_here {
                    props[i].y = ground_here;
                    if props[i].vy < 0.0 { props[i].vy = 0.0; }
                }
                // Tactile pendulum tilt lagging behind hand acceleration!
                props[i].roll += (clamp((props[i].x - hx) * 0.45, -0.58, 0.58) - props[i].roll) * 0.24;
                props[i].pitch += (clamp(-(props[i].z - hz) * 0.45, -0.52, 0.52) - props[i].pitch) * 0.24;
            } else {
                // Rigid cursor glue when Spring carry is OFF!
                props[i].vx = hand_vx;
                props[i].vy = hand_vy;
                props[i].vz = hand_vz;
                props[i].x = goal_x;
                props[i].y = goal_y;
                props[i].z = goal_z;
                props[i].roll *= 0.82;
                props[i].pitch *= 0.82;
            }
            continue;
        }

        if props[i].splash_t > 0.0 {
            props[i].splash_t -= STEP;
            if props[i].splash_t <= 0.0 {
                // Smoothly respawn thrown prop back on the sunlit meadow!
                props[i].x = props[i].home_x;
                props[i].z = props[i].home_z;
                props[i].y = island_height(props[i].x, props[i].z) + 0.15;
                props[i].vx = 0.0; props[i].vy = 0.0; props[i].vz = 0.0;
                props[i].pitch = 0.0; props[i].roll = 0.0;
                props[i].spin_x = 0.0; props[i].spin_z = 0.0;
                spawn_dust(props[i].x, props[i].y, props[i].z, 5);
            }
            continue;
        }

        if props[i].shout_t > 0.0 { props[i].shout_t = max(0.0, props[i].shout_t - STEP); }

        let gh = surface_y(props[i].x, props[i].z);
        let airborne = props[i].y > gh + 0.05 || props[i].vy > 0.1 || hypot(props[i].vx, props[i].vz) > 0.18;
        if airborne {
            props[i].vy -= GRAV * STEP;
            props[i].x += props[i].vx * STEP;
            props[i].y += props[i].vy * STEP;
            props[i].z += props[i].vz * STEP;
            props[i].pitch += props[i].spin_x * STEP;
            props[i].roll += props[i].spin_z * STEP;

            if i == trail_idx && (sim_tick % 2 == 0) && trail_n < TRAIL_LEN {
                trail_x[trail_n] = props[i].x;
                trail_y[trail_n] = props[i].y + 0.45;
                trail_z[trail_n] = props[i].z;
                trail_n += 1;
            }

            let gh2 = surface_y(props[i].x, props[i].z);
            if props[i].y <= gh2 {
                if in_water(props[i].x, props[i].z) {
                    spawn_splash(props[i].x, props[i].z);
                    props[i].splash_t = 2.1;
                    props[i].vx = 0.0; props[i].vy = 0.0; props[i].vz = 0.0;
                    if i == trail_idx { trail_idx = -1; }
                } else {
                    props[i].y = gh2;
                    let impact = abs(props[i].vy);
                    if impact > 2.4 {
                        spawn_dust(props[i].x, gh2, props[i].z, 7);
                        if props[i].kind == KIND_TREE || props[i].kind == KIND_PINE { spawn_leaves(props[i].x, gh2, props[i].z, 6); }
                    }
                    let rest = if props[i].kind == KIND_BOULDER { 0.34 } else if props[i].kind == KIND_TREE || props[i].kind == KIND_PINE { 0.22 } else { 0.42 };
                    if impact > 1.8 {
                        props[i].vy = impact * rest;
                        props[i].vx *= 0.58;
                        props[i].vz *= 0.58;
                        props[i].spin_x *= 0.5;
                        props[i].spin_z *= 0.5;
                    } else {
                        props[i].vy = 0.0;
                        props[i].vx *= 0.72;
                        props[i].vz *= 0.72;
                        props[i].spin_x = 0.0;
                        props[i].spin_z = 0.0;
                        props[i].pitch *= 0.78;
                        props[i].roll *= 0.78;
                        if i == trail_idx { trail_idx = -1; }
                    }
                }
            }
            // Keep wild user throws within visible sea basin
            if props[i].x > 11.5 || props[i].x < -10.5 || props[i].z > 7.5 || props[i].z < -8.5 {
                spawn_splash(clamp(props[i].x, -8.0, 9.5), clamp(props[i].z, -6.0, 6.0));
                props[i].splash_t = 1.6;
            }
        } else {
            // Grounded life: sheep gently wander & hop, villagers wave/cheer, upright settle!
            props[i].pitch *= 0.85;
            props[i].roll *= 0.85;
            if props[i].kind == KIND_SHEEP || props[i].kind == KIND_COW {
                let spd_p = if props[i].kind == KIND_COW { 0.95 } else { 1.5 };
                props[i].phase += STEP * spd_p;
                let wx = props[i].home_x + sin(props[i].phase * 0.55) * 0.55;
                let wz = props[i].home_z + cos(props[i].phase * 0.42) * 0.42;
                let dx = wx - props[i].x; let dz = wz - props[i].z;
                if hypot(dx, dz) > 0.01 {
                    props[i].yaw = atan2(-dz, dx);
                    props[i].x += dx * 0.025;
                    props[i].z += dz * 0.025;
                }
                let bob_a = if props[i].kind == KIND_COW { 0.02 } else { 0.05 };
                props[i].y = island_height(props[i].x, props[i].z) + max(0.0, sin(props[i].phase * 3.8)) * bob_a;
            } else if props[i].kind == KIND_VILLAGER {
                props[i].phase += STEP * 2.2;
                let hop = if props[i].shout_t > 0.0 { abs(sin(props[i].phase * 5.0)) * 0.16 } else { 0.0 };
                props[i].y = island_height(props[i].x, props[i].z) + hop;
            } else {
                props[i].y = island_height(props[i].x, props[i].z);
            }
        }
    }

    if sp_on {
        sp_age += STEP;
        if sp_age > 1.85 { sp_on = false; }
    }

    // Update 3D particles
    for i in PART_COUNT {
        if !parts[i].active { continue; }
        parts[i].life -= STEP;
        if parts[i].life <= 0.0 { parts[i].active = false; continue; }
        let g_fac = if parts[i].kind == 2 { 0.16 } else if parts[i].kind == 1 { 0.88 } else { 0.25 };
        parts[i].vy -= GRAV * g_fac * STEP;
        parts[i].x += parts[i].vx * STEP;
        parts[i].y += parts[i].vy * STEP;
        parts[i].z += parts[i].vz * STEP;
        if parts[i].kind == 2 {
            parts[i].vx += sin(t * 7.0 + i as f64) * 0.15;
        }
    }

    sim_tick += 1;
}

// Compute 6-bone articulated MIT WebXR anatomical 3D God Hand skeleton!
fn build_hand_bones(time: f64) -> gfx::mat4[6] {
    // Orient anatomical 3D right hand in crisp 3/4 profile showing sculpted fingers, thumb & antique gold cuff!
    let hover_bob = 0.06 * sin(time * 2.8);
    let base_pitch = -0.24 - hand_pinch * 0.15 + hand_tilt_x;
    let base_yaw = 1.26;
    let base_roll = 0.06 + hand_tilt_z;
    let m_root = gfx::mul(
        m_tr(hx, hy + hover_bob, hz),
        gfx::mul(m_ry(base_yaw), gfx::mul(m_rx(base_pitch), gfx::mul(m_rz(base_roll), m_sc(1.46)))),
    );

    // Exact MIT WebXR knuckle pivots: relaxed poised hover -> cupped palm-ward pinching grasp!
    let p = hand_pinch;
    let idle = 0.045 * sin(time * 3.1);
    let m_thumb = gfx::mul(m_root, piv_rot(-0.175, -0.154, 0.086, gfx::mul(m_ry(-p * 0.28), gfx::mul(m_rz(0.04 + p * 0.34), m_rx(-0.04 - p * 0.24)))));
    let m_idx   = gfx::mul(m_root, piv_rot(-0.170, -0.049, -0.289, m_rx(-0.08 - idle - p * 0.56)));
    let m_mid   = gfx::mul(m_root, piv_rot(-0.020,  0.005, -0.316, m_rx(-0.07 - idle * 0.8 - p * 0.60)));
    let m_ring  = gfx::mul(m_root, piv_rot( 0.123, -0.010, -0.273, m_rx(-0.09 - idle * 0.5 - p * 0.58)));
    let m_pinky = gfx::mul(m_root, piv_rot( 0.258, -0.049, -0.204, m_rx(-0.11 + idle * 0.4 - p * 0.52)));

    return [m_root, m_thumb, m_idx, m_mid, m_ring, m_pinky];
}

fn rigid_bones(m: gfx::mat4) -> gfx::mat4[6] {
    return [m, gfx::mat4_identity, gfx::mat4_identity, gfx::mat4_identity, gfx::mat4_identity, gfx::mat4_identity];
}

fn draw_3d_overlays(vp: gfx::mat4, use_spring: bool, use_history: bool, show_guide: bool) {
    // 1. Elastic golden spring tether linking 3D God Hand palm to suspended heavy 3D prop!
    if grab_idx >= 0 && use_spring {
        let i = grab_idx;
        let hsx, hsy, hok = project_stage(vp, hx, hy - 0.15, hz);
        let psx, psy, pok = project_stage(vp, props[i].x, props[i].y + 0.55, props[i].z);
        if hok && pok {
            let stretch = hypot(psx - hsx, psy - hsy);
            if stretch > 2.2 {
                line_w(hsx, hsy, psx, psy, "rgba(255,232,128,0.88)", 0.55, 1.8, 1.3);
                ell(psx, psy, 0.95, 0.95, "#ffe888");
            }
        }
    }

    // 2. Live 3D Parabolic Throw-Arc Preview Dots + Predicted Water/Ground Landing Ring!
    if show_guide && grab_idx >= 0 {
        let i = grab_idx;
        let rvx, rvy, rvz = compute_release_vel(use_history);
        let inv_m = 1.0 / (0.72 + props[i].mass * 0.14);
        let vx = rvx * inv_m;
        let vy = rvy * inv_m;
        let vz = rvz * inv_m;
        let spd = hypot(vx, vz);
        if spd > 1.2 {
            var land_x = props[i].x;
            var land_y = props[i].y;
            var land_z = props[i].z;
            var landed = false;
            for k in 14 {
                let dt_s = (k + 1) as f64 * 0.11;
                let tx = props[i].x + vx * dt_s;
                let ty = props[i].y + 0.45 + vy * dt_s - 0.5 * GRAV * dt_s * dt_s;
                let tz = props[i].z + vz * dt_s;
                let sy_h = surface_y(tx, tz);
                if ty <= sy_h {
                    land_x = tx; land_y = sy_h; land_z = tz; landed = true;
                    break;
                }
                let sx, sy, ok = project_stage(vp, tx, ty, tz);
                if ok {
                    let rad = max(0.45, 1.05 - k as f64 * 0.045);
                    ell(sx, sy, rad, rad, if use_history { "rgba(255,238,145,0.86)" } else { "rgba(255,142,126,0.80)" });
                }
            }
            if landed {
                let lsx, lsy, lok = project_stage(vp, land_x, land_y + 0.06, land_z);
                if lok {
                    let ring_c = if in_water(land_x, land_z) { "#74f0ff" } else { "#ffe47a" };
                    ring_w(lsx, lsy, 3.0, ring_c, 0.55);
                    cross(lsx, lsy, ring_c, 1.3);
                }
            }
        }
    }

    // 3. Crisp 3D flight trail behind recently flung object!
    if show_guide && trail_n > 1 {
        for k in trail_n {
            let sx, sy, ok = project_stage(vp, trail_x[k], trail_y[k], trail_z[k]);
            if ok {
                let fade = (k + 1) as f64 / trail_n as f64;
                let rr = 0.42 + fade * 0.58;
                ell(sx, sy, rr, rr, if use_history { "rgba(255,244,185,0.72)" } else { "rgba(255,152,136,0.68)" });
            }
        }
    }

    // 4. 3D Particles (soil dust puffs, fluttering oak leaves, turquoise bay splash droplets!)
    for i in PART_COUNT {
        if !parts[i].active { continue; }
        let sx, sy, ok = project_stage(vp, parts[i].x, parts[i].y, parts[i].z);
        if !ok { continue; }
        let a = clamp(parts[i].life / parts[i].max_life, 0.0, 1.0);
        let r = parts[i].size * (0.4 + 0.6 * a);
        if parts[i].kind == 0 {
            ell(sx, sy, r, r, "rgba(224,204,162,0.72)");
        } else if parts[i].kind == 1 {
            ell(sx, sy, r, r, "rgba(182,248,255,0.92)");
        } else {
            ell(sx, sy, r * 0.85, r * 0.85, "rgba(116,216,84,0.92)");
        }
    }
}

fn draw_hud(use_spring: bool, use_history: bool) {
    // Clean bottom-left telemetry pill (never overlaps top-right PLAYABLE badge!)
    let bx = 3.5;
    let by = 78.5;
    let bw = 54.0;
    let bh = 18.0;
    round_rect(bx, by, bw, bh, 2.2, "rgba(12,24,36,0.82)");

    var status = "OPEN 3D HAND";
    var scol = "#e2f2ff";
    if grab_idx >= 0 {
        let k = props[grab_idx].kind;
        if k == KIND_BOULDER { status = "HOLD: BOULDER (HEAVY)"; scol = "#ffd875"; }
        else if k == KIND_PINE { status = "HOLD: PINE TREE (MED)"; scol = "#9cf288"; }
        else if k == KIND_TREE { status = "HOLD: OAK TREE (MED)"; scol = "#9cf288"; }
        else if k == KIND_COW { status = "HOLD: COW (MED)"; scol = "#f5d8a8"; }
        else if k == KIND_SHEEP { status = "HOLD: SHEEP (LIGHT)"; scol = "#ffffff"; }
        else { status = "HOLD: VILLAGER (LIGHT)"; scol = "#9ed8ff"; }
    } else if last_throw_speed > 0.4 {
        status = if use_history { "FLICK: 6-FRAME WHIP" } else { "FLICK: 1-FRAME DROP" };
        scol = if use_history { "#76f2c8" } else { "#ff988c" };
    }
    label(status, bx + 3.0, by + 2.2, scol, 2.7);
    label(if use_spring { "SPRING CARRY: MASS LAG" } else { "SPRING CARRY: RIGID" },
          bx + 3.0, by + 7.4, if use_spring { "#ffd472" } else { "#a6b8c8" }, 2.35);
    label(if use_history { "VELOCITY BUFFER: 6 FRAMES" } else { "VELOCITY BUFFER: OFF" },
          bx + 3.0, by + 12.2, if use_history { "#7ee8ff" } else { "#ff8c80" }, 2.35);
}

export "god-hand" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }

    let use_spring = toggle("spring");
    let use_history = toggle("history");
    let show_guide = toggle("guide");

    if !gpu_built {
        mesh_tex = gfx::texture2d(MESH_W, MESH_H);
        ssaa_color = gfx::texture2d(SS_W, SS_H, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        ssaa_depth = gfx::depth_target(SS_W, SS_H);
        smp_near = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
        smp_lin = gfx::sampler(gfx::LINEAR, gfx::CLAMP);

        sky_pipe = gfx::pipeline(SCREEN_VS, SKY_FS, gfx::PipelineDesc {
            depth_test: false,
            depth_write: false,
            ..
        });
        mesh_pipe = gfx::pipeline(MESH_VS, MESH_FS, gfx::PipelineDesc {
            cull: gfx::CULL_BACK,
            depth_test: true,
            depth_write: true,
            depth_compare: gfx::COMPARE_LESS,
            ..
        });
        ocean_pipe = gfx::pipeline(OCEAN_VS, OCEAN_FS, gfx::PipelineDesc {
            cull: gfx::CULL_NONE,
            depth_test: true,
            depth_write: false,
            depth_compare: gfx::COMPARE_LESS,
            blend: gfx::BLEND_ALPHA,
            ..
        });
        blit_pipe = gfx::pipeline(SCREEN_VS, BLIT_FS, gfx::PipelineDesc {
            depth_test: false,
            depth_write: false,
            ..
        });
        if sky_pipe.id == 0 || mesh_pipe.id == 0 || ocean_pipe.id == 0 || blit_pipe.id == 0 {
            gpu_complain();
        }
        gpu_built = true;
    }

    if !mesh_loaded {
        mesh_loaded = gpu_upload_art(mesh_tex.id, "blender/bw-world-hand-mesh.png");
    }

    let target = time % LOOP;
    let toggles_changed = (use_spring != last_spring) || (use_history != last_history);
    if !inited || target < sim_tick * STEP - 0.08 || (toggles_changed && !user_active) {
        inited = true;
        last_spring = use_spring;
        last_history = use_history;
        reset_world();
    } else {
        last_spring = use_spring;
        last_history = use_history;
    }

    let behind = floor((target - sim_tick * STEP) / STEP) as i64;
    let cap = if dt == 0.0 { 1200 } else { 5 };
    for n in min(max(behind, 0), cap) {
        step_sim(sim_tick * STEP, hover, px, py, use_spring, use_history);
    }

    // Build 3D perspective camera matrices!
    let cam_pos = float3 { CAM_EX as f32, CAM_EY as f32, CAM_EZ as f32 };
    let cam_tgt = float3 { CAM_TX as f32, CAM_TY as f32, CAM_TZ as f32 };
    let view = gfx::look_at(cam_pos, cam_tgt, float3 { 0.0, 1.0, 0.0 });
    let proj = gfx::perspective(CAM_FOV as f32, CAM_ASP as f32, 0.5, 140.0);
    let vp = gfx::mul(proj, view);

    // Pack real-time 3D shadow array for all 8 props!
    var sh_arr = [float4 { 0.0, 0.0, 0.0, 0.0 }; 8];
    for i in OBJ_COUNT {
        if props[i].splash_t > 0.0 { continue; }
        let gh = surface_y(props[i].x, props[i].z);
        let rad = if props[i].kind == KIND_TREE || props[i].kind == KIND_PINE { 0.92 } else if props[i].kind == KIND_BOULDER || props[i].kind == KIND_COW { 0.65 } else { 0.42 };
        sh_arr[i] = float4 { props[i].x as f32, props[i].z as f32, max(0.0, props[i].y - gh) as f32, rad as f32 };
    }
    let hand_alt = max(0.0, hy - surface_y(hx, hz));
    let hand_sh = float4 { hx as f32, hz as f32, hand_alt as f32, 1.0 };
    let cam_u = float4 { cam_pos.x, cam_pos.y, cam_pos.z, if pinching || grab_idx >= 0 { 1.0 } else { 0.0 } };

    // ---- PASS 1: 2x SSAA True 3D World ----
    gfx::begin_pass(ssaa_color, ssaa_depth, float4 { 0.34, 0.68, 0.90, 1.0 });

    // 1A. Sunlit Eden Sky + Clouds
    gfx::bind(sky_pipe);
    gfx::uniforms(gfx::FRAGMENT, 0, SkyU { float4 { time as f32, 0.0, 0.0, 0.0 } });
    gfx::draw(3);

    if mesh_loaded {
        gfx::bind(mesh_pipe);
        gfx::bind_texture(gfx::VERTEX, 0, mesh_tex, smp_near);

        // 1B-1. Lush 3D Eden Island Terrain (receiving real-time God Hand + prop shadows!)
        gfx::uniforms(gfx::VERTEX, 0, MeshVertU {
            vp,
            float4 { SM_TERRAIN_START as f32, 0.0, 0.0, 0.0 },
            rigid_bones(gfx::mat4_identity),
        });
        gfx::uniforms(gfx::FRAGMENT, 0, MeshFragU {
            float4 { 1.0, 0.0, 0.0, time as f32 },
            cam_u,
            hand_sh,
            sh_arr,
        });
        gfx::draw(SM_TERRAIN_CNT);

        // 1B-2. Quaternius CC0 Storybook Half-Timbered Medieval Village (House_1, House_2 + Stone Wishing Well!)
        let c_xs = [-5.2, -2.9, -6.3];
        let c_zs = [-1.6, -3.5, 0.9];
        let c_ys = [0.42, -0.24, 0.78];
        let c_ss = [0.95, 0.90, 0.85];
        for c in 3 {
            let cy = island_height(c_xs[c], c_zs[c]) - 0.14;
            let mc = gfx::mul(m_tr(c_xs[c], cy, c_zs[c]), gfx::mul(m_ry(c_ys[c]), m_sc(c_ss[c])));
            let c_st = if c == 1 { SM_COTTAGE2_START } else { SM_COTTAGE_START };
            let c_cn = if c == 1 { SM_COTTAGE2_CNT } else { SM_COTTAGE_CNT };
            gfx::uniforms(gfx::VERTEX, 0, MeshVertU {
                vp,
                float4 { c_st as f32, 0.0, 0.0, 0.0 },
                rigid_bones(mc),
            });
            gfx::uniforms(gfx::FRAGMENT, 0, MeshFragU {
                float4 { 0.0, 0.0, 0.0, time as f32 },
                cam_u,
                hand_sh,
                sh_arr,
            });
            gfx::draw(c_cn);
        }

        // Quaternius CC0 Stone Wishing Well in the village square!
        let well_y = island_height(-3.75, -0.65) - 0.04;
        let m_well = gfx::mul(m_tr(-3.75, well_y, -0.65), gfx::mul(m_ry(0.35), m_sc(0.92)));
        gfx::uniforms(gfx::VERTEX, 0, MeshVertU { vp, float4 { SM_WELL_START as f32, 0.0, 0.0, 0.0 }, rigid_bones(m_well) });
        gfx::uniforms(gfx::FRAGMENT, 0, MeshFragU { float4 { 0.0, 0.0, 0.0, time as f32 }, cam_u, hand_sh, sh_arr });
        gfx::draw(SM_WELL_CNT);

        // Background scenic hillside Pines & Oaks flanking the medieval village
        let bg_tx = [-6.6, -1.0, -4.6];
        let bg_tz = [-3.6, -4.6, -4.4];
        let bg_ts = [1.10, 0.96, 1.06];
        for bt in 3 {
            let by = island_height(bg_tx[bt], bg_tz[bt]) - 0.08;
            let mt = gfx::mul(m_tr(bg_tx[bt], by, bg_tz[bt]), gfx::mul(m_ry(bt as f64 * 1.7), m_sc(bg_ts[bt])));
            let t_st = if bt == 1 { SM_TREE_START } else { SM_PINE_START };
            let t_cn = if bt == 1 { SM_TREE_CNT } else { SM_PINE_CNT };
            gfx::uniforms(gfx::VERTEX, 0, MeshVertU {
                vp,
                float4 { t_st as f32, 0.0, 0.0, 0.0 },
                rigid_bones(mt),
            });
            gfx::uniforms(gfx::FRAGMENT, 0, MeshFragU {
                float4 { 0.0, 0.0, 0.0, time as f32 },
                cam_u,
                hand_sh,
                sh_arr,
            });
            gfx::draw(t_cn);
        }

        // 1B-3. All 8 Interactive 3D Physics Props (CC0 Boulders, Pine & Oak Trees, Cow, Sheep, Farmers!)
        let hover_near = if grab_idx < 0 { find_nearest_prop(hx, hz) } else { -1 };
        for i in OBJ_COUNT {
            if props[i].splash_t > 0.0 { continue; }
            let sm_start = if props[i].kind == KIND_BOULDER { SM_BOULDER_START }
                           else if props[i].kind == KIND_PINE { SM_PINE_START }
                           else if props[i].kind == KIND_TREE { SM_TREE_START }
                           else if props[i].kind == KIND_COW { SM_COW_START }
                           else if props[i].kind == KIND_SHEEP { SM_SHEEP_START }
                           else { SM_VILL_START };
            let sm_cnt = if props[i].kind == KIND_BOULDER { SM_BOULDER_CNT }
                         else if props[i].kind == KIND_PINE { SM_PINE_CNT }
                         else if props[i].kind == KIND_TREE { SM_TREE_CNT }
                         else if props[i].kind == KIND_COW { SM_COW_CNT }
                         else if props[i].kind == KIND_SHEEP { SM_SHEEP_CNT }
                         else { SM_VILL_CNT };

            let mp = gfx::mul(
                m_tr(props[i].x, props[i].y, props[i].z),
                gfx::mul(m_ry(props[i].yaw), gfx::mul(m_rx(props[i].pitch), gfx::mul(m_rz(props[i].roll), m_sc(props[i].scale)))),
            );
            let hi = if i == grab_idx { 0.85 } else if i == hover_near { 0.45 } else { 0.0 };
            gfx::uniforms(gfx::VERTEX, 0, MeshVertU {
                vp,
                float4 { sm_start as f32, 0.0, 0.0, 0.0 },
                rigid_bones(mp),
            });
            gfx::uniforms(gfx::FRAGMENT, 0, MeshFragU {
                float4 { 0.0, 0.0, hi as f32, time as f32 },
                cam_u,
                hand_sh,
                sh_arr,
            });
            gfx::draw(sm_cnt);
        }

        // 1B-4. Articulated 6-Bone Sculpted 3D God Hand!
        let hand_bones = build_hand_bones(time);
        gfx::uniforms(gfx::VERTEX, 0, MeshVertU {
            vp,
            float4 { SM_HAND_START as f32, 1.0, 0.0, 0.0 },
            hand_bones,
        });
        gfx::uniforms(gfx::FRAGMENT, 0, MeshFragU {
            float4 { 0.0, 1.0, 0.0, time as f32 },
            cam_u,
            hand_sh,
            sh_arr,
        });
        gfx::draw(SM_HAND_CNT);
    }

    // 1C. Translucent Animated 3D Turquoise Ocean Plane (hardware Z-tested against beach!)
    gfx::bind(ocean_pipe);
    gfx::uniforms(gfx::VERTEX, 0, OceanVertU { vp });
    gfx::uniforms(gfx::FRAGMENT, 0, OceanFragU {
        float4 { time as f32, 0.0, 0.0, 0.0 },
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

    // Crisp 3D-projected physics overlays (spring tether, parabolic throw arc, 3D splashes) + HUD!
    draw_3d_overlays(vp, use_spring, use_history, show_guide);
    draw_hud(use_spring, use_history);
}
