namespace painted_isometric_lesson;
import stage;
import std;
import math;
import gfx;

// Modern Disco Elysium-inspired painted isometric art pipeline:
//   1. A hand-painted 2D oil-impasto backdrop paired with mathematically aligned Blender
//      world-space normal maps and linear depth/height/wetness G-buffers.
//   2. Real-time deferred 3D lighting (flickering warm streetlamp + moving 3D flashlight),
//      raymarched 3D cast shadows, and glossy wet-cobblestone puddle reflections.
//   3. A REAL 6,012-triangle rigged 3D Detective mesh rendered with the exact same
//      orthographic camera matrix at 2x SSAA, turning freely in 360 degrees, shaded per-pixel
//      by the scene lights, and depth-tested pixel-for-pixel against the painted depth buffer!

let LOOP = 18.0;
let STEP = 1.0 / 60.0;
let SS_W = 1920;
let SS_H = 1200;

let MESH_W = 512;
let MESH_H = 180;
let H_BAND = 36;
let NUM_VERTS = 18036;

// Exact Blender Orthographic Isometric Projection Matrix (from disco_meta.json)
let P0_U = 0.504104;
let P0_V = 0.683055;
let P0_Z = 24.449158;
let DX_U = 0.062541;
let DX_V = 0.043150;
let DX_Z = -0.513391;
let DY_U = 0.048862;
let DY_V = -0.055229;
let DY_Z = 0.657110;
let DZ_V = -0.105890;
let DET = DX_U * DY_V - DY_U * DX_V;

// ---- PASS 1A: Deferred 3D-Lit Hand-Painted Oil Backdrop ----
let BG_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform Params {
        vec4 scn;     // time, normals_on, shadows_on, buffers_on
        vec4 actor;   // char_wx, char_wy, heading, walk_phase
        vec4 torch;   // torch_wx, torch_wy, torch_wz, hover_active
    };

    layout(set = 2, binding = 0) uniform sampler2D albedo_tex;
    layout(set = 2, binding = 1) uniform sampler2D normal_tex;
    layout(set = 2, binding = 2) uniform sampler2D gbuf_tex;

    const vec3 P0 = vec3(0.504104, 0.683055, 24.449158);
    const vec3 DX = vec3(0.062541, 0.043150, -0.513391);
    const vec3 DY = vec3(0.048862, -0.055229, 0.657110);
    const vec3 DZ = vec3(0.0, -0.105890, -0.551937);
    const float DET = 0.062541 * (-0.055229) - 0.048862 * 0.043150;
    const float H_MAX = 5.5;
    const vec3 LAMP_POS = vec3(0.75, 0.35, 3.35);
    const vec3 VIEW_DIR = normalize(vec3(0.513, -0.657, 0.552));

    vec3 project_world(vec3 w) {
        return P0 + DX * w.x + DY * w.y + DZ * w.z;
    }

    vec3 reconstruct_world(vec2 p, float h_world) {
        vec2 d = p - P0.xy - DZ.xy * h_world;
        float wx = ( DY.y * d.x - DY.x * d.y) / DET;
        float wy = (-DX.y * d.x + DX.x * d.y) / DET;
        return vec3(wx, wy, h_world);
    }

    float luma(vec3 c) {
        return dot(c, vec3(0.299, 0.587, 0.114));
    }

    float trace_shadow(vec3 wp, vec3 lpos) {
        vec3 delta = lpos - wp;
        float dist = length(delta);
        if (dist < 0.18) return 1.0;
        float sh = 1.0;
        for (int i = 1; i <= 14; i++) {
            float t = (float(i) / 15.0) * 0.88;
            vec3 sp = wp + delta * t;
            vec3 proj = project_world(sp);
            if (proj.x < 0.01 || proj.x > 0.99 || proj.y < 0.01 || proj.y > 0.99) break;
            float map_h = textureLod(gbuf_tex, proj.xy, 0.0).g * H_MAX;
            float occ = map_h - (sp.z + 0.16);
            if (occ > 0.0) {
                float pen = 1.0 - smoothstep(0.0, 0.32, occ);
                sh = min(sh, mix(0.20, 1.0, pen));
            }
        }
        return sh;
    }

    void main() {
        float time = scn.x;
        bool normals_on = scn.y > 0.5;
        bool shadows_on = scn.z > 0.5;
        bool buffers_on = scn.w > 0.5;

        vec3 albedo = textureLod(albedo_tex, uv, 0.0).rgb;
        vec3 n_raw = textureLod(normal_tex, uv, 0.0).rgb;
        vec4 gb = textureLod(gbuf_tex, uv, 0.0);

        float scene_depth = gb.r;
        float h_world = gb.g * H_MAX;
        float wetness = gb.b;
        float emissive = gb.a;

        vec3 n_world = normalize(n_raw * 2.0 - 1.0);
        vec2 texel = vec2(1.0 / 960.0, 1.0 / 600.0);
        float gx = luma(textureLod(albedo_tex, uv + vec2(texel.x, 0.0), 0.0).rgb)
                 - luma(textureLod(albedo_tex, uv - vec2(texel.x, 0.0), 0.0).rgb);
        float gy = luma(textureLod(albedo_tex, uv + vec2(0.0, texel.y), 0.0).rgb)
                 - luma(textureLod(albedo_tex, uv - vec2(0.0, texel.y), 0.0).rgb);
        vec3 brush_n = vec3(-gx * 0.55, gy * 0.55, 0.0);
        if (wetness > 0.55) {
            float rip = sin(uv.x * 160.0 + time * 4.5) * cos(uv.y * 120.0 - time * 3.8);
            brush_n += vec3(rip * 0.04, -rip * 0.04, 0.0);
        }
        vec3 N = normals_on ? normalize(n_world + brush_n) : VIEW_DIR;
        vec3 wp = reconstruct_world(uv, h_world);

        // Cool overcast Revachol dusk ambient
        vec3 amb = mix(vec3(0.12, 0.11, 0.13), vec3(0.16, 0.23, 0.31), clamp(N.z * 0.5 + 0.5, 0.0, 1.0));
        vec3 lit = albedo * amb * 1.35;

        // Light A: Flickering Warm Sodium Streetlamp
        vec3 to_lamp = LAMP_POS - wp;
        float d_lamp = length(to_lamp);
        vec3 L_lamp = to_lamp / max(d_lamp, 0.001);
        float att_lamp = 1.0 / (1.0 + 0.10 * d_lamp + 0.055 * d_lamp * d_lamp);
        float flicker = 0.94 + 0.06 * sin(time * 7.3) + 0.03 * sin(time * 19.7);
        float ndl_lamp = normals_on ? clamp(dot(N, L_lamp), 0.0, 1.0) : 0.72;
        float sh_lamp = shadows_on ? trace_shadow(wp, LAMP_POS) : 1.0;
        lit += albedo * vec3(1.0, 0.68, 0.32) * 2.55 * flicker * ndl_lamp * att_lamp * sh_lamp;

        vec3 H_lamp = normalize(L_lamp + VIEW_DIR);
        float spec_pow = wetness > 0.55 ? 44.0 : 14.0;
        float spec_str = wetness > 0.55 ? 1.15 : (0.14 + wetness * 0.25);
        lit += vec3(1.0, 0.78, 0.44) * pow(max(dot(N, H_lamp), 0.0), spec_pow) * spec_str * att_lamp * sh_lamp * (normals_on ? 1.0 : 0.15);

        // Light B: Moving 3D Detective Brass Flashlight / Interactive Cursor Light
        vec3 torch_pos = torch.xyz;
        vec3 to_torch = torch_pos - wp;
        float d_torch = length(to_torch);
        vec3 L_torch = to_torch / max(d_torch, 0.001);
        float att_torch = 1.0 / (1.0 + 0.12 * d_torch + 0.075 * d_torch * d_torch);
        float ndl_torch = normals_on ? clamp(dot(N, L_torch), 0.0, 1.0) : 0.76;
        float sh_torch = shadows_on ? trace_shadow(wp, torch_pos) : 1.0;
        lit += albedo * vec3(1.0, 0.92, 0.74) * 3.15 * ndl_torch * att_torch * sh_torch;

        vec3 H_torch = normalize(L_torch + VIEW_DIR);
        lit += vec3(1.0, 0.94, 0.80) * pow(max(dot(N, H_torch), 0.0), spec_pow) * spec_str * 1.25 * att_torch * sh_torch * (normals_on ? 1.0 : 0.15);

        if (emissive > 0.08) {
            lit = mix(lit, albedo * 1.35 + vec3(0.45, 0.26, 0.06), clamp(emissive, 0.0, 1.0));
        }

        // Soft warm atmospheric streetlamp halo
        vec3 lamp_proj = project_world(LAMP_POS);
        float dl_uv = length((uv - lamp_proj.xy) * vec2(1.6, 1.0));
        lit += vec3(1.0, 0.68, 0.30) * exp(-dl_uv * dl_uv * 48.0) * 0.34 * flicker;

        // Soft ground contact shadow directly beneath the 3D Detective's shoes on the street!
        vec3 char_proj = project_world(vec3(actor.xy, 0.0));
        float char_depth = clamp((char_proj.z - 14.0) / 20.0, 0.0, 1.0);
        vec2 sd = (uv - char_proj.xy) * vec2(1.6, 2.7);
        float sdist = length(sd);
        if (sdist < 0.065 && (!shadows_on || char_depth <= scene_depth + 0.018)) {
            lit *= (1.0 - smoothstep(0.065, 0.014, sdist) * 0.56);
        }

        // Subtle atmospheric diagonal Martinaise rain streaks
        float rain_x = uv.x * 130.0 + uv.y * 22.0;
        float rain_y = uv.y * 18.0 - time * 11.0;
        float drop = fract(sin(floor(rain_x) * 91.7) * 43758.54);
        float streak = smoothstep(0.955, 1.0, fract(rain_x)) * smoothstep(0.75, 1.0, fract(rain_y + drop * 13.0));
        float rain_vis = clamp(att_lamp * 0.75 + att_torch * 0.65, 0.05, 0.85);
        lit += vec3(0.72, 0.84, 0.94) * streak * rain_vis * 0.22;

        vec3 final_col = lit / (vec3(1.0) + lit * 0.28);
        final_col = pow(max(final_col, 0.0), vec3(0.96));

        vec3 out_col = final_col;
        if (buffers_on) {
            if (uv.x < 0.25) out_col = albedo;
            else if (uv.x < 0.50) out_col = n_world * 0.5 + 0.5;
            else if (uv.x < 0.75) {
                float d_vis = clamp(1.0 - scene_depth, 0.0, 1.0);
                vec3 dep_c = mix(vec3(0.06, 0.10, 0.20), vec3(0.95, 0.86, 0.58), d_vis);
                out_col = mix(dep_c, vec3(0.28, 0.88, 0.96), gb.g * 0.55);
            }
        }

        color = vec4(clamp(out_col, 0.0, 1.0), 1.0);
    }
    """);

// ---- PASS 1B: REAL 3D RIGGED DETECTIVE MESH (projected through the EXACT Blender Ortho Matrix!) ----
let CHAR_VS = embed_shader("vert", """
    #version 450
    layout(set = 0, binding = 0) uniform sampler2D u_mesh;
    layout(set = 1, binding = 0) uniform CharVertU {
        mat4 u_bones[12];
    };

    layout(location = 0) out vec3 v_world_pos;
    layout(location = 1) out vec3 v_world_n;
    layout(location = 2) out vec3 v_col;
    layout(location = 3) out vec3 v_uv_depth; // screen_u, screen_v (top-down), linear_depth_01

    const vec3 P0 = vec3(0.504104, 0.683055, 24.449158);
    const vec3 DX = vec3(0.062541, 0.043150, -0.513391);
    const vec3 DY = vec3(0.048862, -0.055229, 0.657110);
    const vec3 DZ = vec3(0.0, -0.105890, -0.551937);
    const int H_BAND = 36;

    void main() {
        int vid = gl_VertexIndex;
        int tx = vid & 511;
        int ty = vid >> 9;

        vec3 p_hi = texelFetch(u_mesh, ivec2(tx, ty + 0 * H_BAND), 0).rgb;
        vec3 p_lo = texelFetch(u_mesh, ivec2(tx, ty + 1 * H_BAND), 0).rgb;
        vec3 n_c  = texelFetch(u_mesh, ivec2(tx, ty + 2 * H_BAND), 0).rgb;
        vec3 col  = texelFetch(u_mesh, ivec2(tx, ty + 3 * H_BAND), 0).rgb;
        vec3 sk   = texelFetch(u_mesh, ivec2(tx, ty + 4 * H_BAND), 0).rgb;

        vec3 pos_q = floor(p_hi * 255.0 + 0.5) * 256.0 + floor(p_lo * 255.0 + 0.5);
        vec3 pos_b = (pos_q / 65535.0) * 4.0 - 2.0;
        vec3 nrm_b = normalize(n_c * 2.0 - 1.0);

        int b0 = int(floor(sk.r * 255.0 + 0.5));
        int b1 = int(floor(sk.g * 255.0 + 0.5));
        float w0 = sk.b;
        float w1 = 1.0 - w0;

        mat4 m0 = u_bones[b0];
        mat4 m1 = u_bones[b1];
        vec4 wp = (m0 * vec4(pos_b, 1.0)) * w0 + (m1 * vec4(pos_b, 1.0)) * w1;
        vec3 wn = normalize((mat3(m0) * nrm_b) * w0 + (mat3(m1) * nrm_b) * w1);

        // Project skinned 3D vertex using the EXACT Blender orthographic camera matrix!
        vec3 pr = P0 + DX * wp.x + DY * wp.y + DZ * wp.z;
        float depth01 = clamp((pr.z - 14.0) / 20.0, 0.0, 1.0);

        v_world_pos = wp.xyz;
        v_world_n = wn;
        v_col = col;
        v_uv_depth = vec3(pr.x, pr.y, depth01);

        gl_Position = vec4(pr.x * 2.0 - 1.0, 1.0 - pr.y * 2.0, depth01, 1.0);
    }
    """);

let CHAR_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec3 v_world_pos;
    layout(location = 1) in vec3 v_world_n;
    layout(location = 2) in vec3 v_col;
    layout(location = 3) in vec3 v_uv_depth;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform CharFragU {
        vec4 scn;   // time, normals_on, shadows_on, buffers_on
        vec4 torch; // torch_wx, torch_wy, torch_wz, hover
    };
    layout(set = 2, binding = 0) uniform sampler2D gbuf_tex;

    const vec3 LAMP_POS = vec3(0.75, 0.35, 3.35);
    const vec3 VIEW_DIR = normalize(vec3(0.513, -0.657, 0.552));

    void main() {
        float time = scn.x;
        bool normals_on = scn.y > 0.5;
        bool shadows_on = scn.z > 0.5;
        bool buffers_on = scn.w > 0.5;

        vec2 suv = v_uv_depth.xy;
        float my_depth = v_uv_depth.z;
        vec4 gb = textureLod(gbuf_tex, suv, 0.0);

        // TRUE 3D PER-PIXEL DEPTH OCCLUSION AGAINST THE HAND-PAINTED 2D BACKDROP!
        if (shadows_on && my_depth > gb.r + 0.006) {
            discard;
        }

        vec3 N = normalize(v_world_n);
        vec3 wp = v_world_pos;
        // Painterly Disco Elysium 3D shading matching the exact streetlamp & flashlight!
        float canvas_grain = sin(wp.x * 26.0 + wp.z * 22.0) * cos(wp.y * 24.0 - wp.z * 19.0) * 0.055;
        vec3 albedo = clamp(v_col * (0.94 + canvas_grain), 0.0, 1.0);
        vec3 amb = mix(vec3(0.14, 0.13, 0.18), vec3(0.24, 0.31, 0.42), clamp(N.z * 0.5 + 0.5, 0.0, 1.0));
        vec3 lit = albedo * amb * 1.28;

        // Warm flickering streetlamp lighting on the 3D Detective mesh
        vec3 to_l = LAMP_POS - wp;
        float dl = length(to_l);
        vec3 L1 = to_l / max(dl, 0.001);
        float att1 = 1.0 / (1.0 + 0.10 * dl + 0.05 * dl * dl);
        float flick = 0.94 + 0.06 * sin(time * 7.3) + 0.03 * sin(time * 19.7);
        float ndl1 = normals_on ? clamp(dot(N, L1) * 0.78 + 0.22, 0.0, 1.0) : 0.78;
        lit += albedo * vec3(1.0, 0.70, 0.36) * 2.25 * flick * ndl1 * att1;

        // Moving 3D flashlight bounce & golden rim highlight
        vec3 to_t = torch.xyz - wp;
        float dt_ = length(to_t);
        vec3 L2 = to_t / max(dt_, 0.001);
        float att2 = 1.0 / (1.0 + 0.14 * dt_ + 0.06 * dt_ * dt_);
        float ndl2 = normals_on ? clamp(dot(N, L2) * 0.8 + 0.2, 0.0, 1.0) : 0.75;
        lit += albedo * vec3(1.0, 0.92, 0.74) * 1.75 * ndl2 * att2;

        // Subtle cool painterly rim light so the 3D Detective silhouette pops crisply in twilight!
        float fres = pow(max(1.0 - clamp(dot(N, VIEW_DIR), 0.0, 1.0), 0.0), 2.8);
        lit += vec3(0.42, 0.56, 0.68) * fres * 0.35;

        // Bright emissive glow on the vintage brass flashlight lens!
        if (albedo.r > 0.92 && albedo.g > 0.88 && albedo.b > 0.68) {
            lit = vec3(1.5, 1.35, 0.95);
        }

        vec3 final_col = lit / (vec3(1.0) + lit * 0.28);
        final_col = pow(max(final_col, 0.0), vec3(0.96));

        vec3 out_col = final_col;
        if (buffers_on) {
            if (suv.x < 0.25) out_col = albedo;
            else if (suv.x < 0.50) out_col = N * 0.5 + 0.5;
            else if (suv.x < 0.75) {
                float d_vis = clamp(1.0 - my_depth, 0.0, 1.0);
                vec3 dep_c = mix(vec3(0.06, 0.10, 0.20), vec3(0.95, 0.86, 0.58), d_vis);
                out_col = mix(dep_c, vec3(0.28, 0.88, 0.96), clamp(wp.z / 5.5, 0.0, 1.0) * 0.55);
            }
        }
        color = vec4(clamp(out_col, 0.0, 1.0), 1.0);
    }
    """);

// ---- PASS 2: 4-Tap 2x SSAA Downsample Blit + Crisp G-Buffer Split Hairlines ----
let BLIT_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D ss_tex;
    layout(set = 3, binding = 0) uniform BlitU {
        vec4 u_b; // buffers_on
    };

    void main() {
        vec2 dx = vec2(0.25 / 960.0, 0.0);
        vec2 dy = vec2(0.0, 0.25 / 600.0);
        vec3 c = 0.25 * (
            textureLod(ss_tex, uv - dx - dy, 0.0).rgb +
            textureLod(ss_tex, uv + dx - dy, 0.0).rgb +
            textureLod(ss_tex, uv - dx + dy, 0.0).rgb +
            textureLod(ss_tex, uv + dx + dy, 0.0).rgb
        );
        if (u_b.x > 0.5) {
            float d1 = smoothstep(0.0022, 0.0005, abs(uv.x - 0.25));
            float d2 = smoothstep(0.0022, 0.0005, abs(uv.x - 0.50));
            float d3 = smoothstep(0.0022, 0.0005, abs(uv.x - 0.75));
            c = mix(c, vec3(0.96, 0.94, 0.88), clamp(d1 + d2 + d3, 0.0, 1.0) * 0.92);
        }
        float vig = 1.0 - 0.16 * dot(uv - 0.5, uv - 0.5) * 2.0;
        color = vec4(clamp(c * vig, 0.0, 1.0), 1.0);
    }
    """);

struct BgUniforms {
    scn: float4,
    actor: float4,
    torch: float4,
}
struct CharVertU {
    u_bones: gfx::mat4[12],
}
struct CharFragU {
    scn: float4,
    torch: float4,
}
struct BlitU {
    u_b: float4,
}

var bg_pipe = gfx::Pipeline { 0 };
var char_pipe = gfx::Pipeline { 0 };
var blit_pipe = gfx::Pipeline { 0 };

var albedo_tex = gfx::Texture { 0 };
var normal_tex = gfx::Texture { 0 };
var gbuf_tex = gfx::Texture { 0 };
var mesh_tex = gfx::Texture { 0 };
var ssaa_color = gfx::Texture { 0 };
var ssaa_depth = gfx::Texture { 0 };
var smp_lin = gfx::Sampler { 0 };
var smp_near = gfx::Sampler { 0 };

var gpu_built = false;
var r_albedo = false;
var r_normal = false;
var r_gbuf = false;
var r_mesh = false;

var cx = -1.1;
var cy = -0.8;
var heading = -0.15;
var walk_phase = 0.0;
var torch_x = 0.2;
var torch_y = -0.6;
var torch_z = 1.55;
var sim_tick: i64 = 0;

fn lerp(a: f64, b: f64, u: f64) -> f64 { return a + (b - a) * u; }
fn m_tr(x: f64, y: f64, z: f64) -> gfx::mat4 { return gfx::translate(float3 { x as f32, y as f32, z as f32 }); }
fn m_rx(a: f64) -> gfx::mat4 { return gfx::rotate(float3 { 1.0, 0.0, 0.0 }, a as f32); }
fn m_ry(a: f64) -> gfx::mat4 { return gfx::rotate(float3 { 0.0, 1.0, 0.0 }, a as f32); }
fn m_rz(a: f64) -> gfx::mat4 { return gfx::rotate(float3 { 0.0, 0.0, 1.0 }, a as f32); }
fn piv_rot(px: f64, py: f64, pz: f64, r: gfx::mat4) -> gfx::mat4 {
    return gfx::mul(m_tr(px, py, pz), gfx::mul(r, m_tr(-px, -py, -pz)));
}

fn screen_to_ground(sx: f64, sy: f64) -> f64, f64 {
    let du = sx / 160.0 - P0_U;
    let dv = sy / 100.0 - P0_V;
    return (DY_V * du - DY_U * dv) / DET, (-DX_V * du + DX_U * dv) / DET;
}

fn detective_waypoint(t: f64) -> f64, f64 {
    if t < 3.6 {
        let u = t / 3.6;
        return lerp(-1.35, 0.35, u), lerp(-0.85, -1.15, u);
    } else if t < 8.4 {
        let u = (t - 3.6) / 4.8;
        return lerp(0.35, 2.15, u), lerp(-1.15, -2.05, u);
    } else if t < 13.0 {
        let u = (t - 8.4) / 4.6;
        return lerp(2.15, 1.85, u), lerp(-2.05, 0.55, u);
    } else {
        let u = (t - 13.0) / 5.0;
        return lerp(1.85, -1.35, u), lerp(0.55, -0.85, u);
    }
}

fn step_sim(t: f64, hover: bool, px: f64, py: f64) {
    let tx, ty = detective_waypoint(t);
    let dx = tx - cx;
    let dy = ty - cy;
    let dist = hypot(dx, dy);
    if dist > 0.002 {
        let target_h = atan2(dy, dx);
        let diff = atan2(sin(target_h - heading), cos(target_h - heading));
        heading += diff * 0.14;
        walk_phase += dist * 4.5;
    }
    cx = tx;
    cy = ty;

    if hover {
        let gx, gy = screen_to_ground(px, py);
        let ttx = clamp(gx, -4.5, 4.5);
        let tty = clamp(gy, -4.0, 3.8);
        torch_x += (ttx - torch_x) * 0.35;
        torch_y += (tty - torch_y) * 0.35;
        torch_z = 1.65;
    } else {
        // Flashlight aims naturally ahead of the 3D Detective's hand, sweeping gently side to side!
        let sweep = heading + sin(t * 1.45) * 0.55;
        let ttx = cx + cos(sweep) * 1.65;
        let tty = cy + sin(sweep) * 1.65;
        torch_x += (ttx - torch_x) * 0.16;
        torch_y += (tty - torch_y) * 0.16;
        torch_z = 1.38 + sin(t * 2.2) * 0.18;
    }
    sim_tick += 1;
}

// Compute 12-bone 3D skeletal pose for our walking Disco Elysium Detective!
fn build_detective_bones(time: f64) -> gfx::mat4[12] {
    let ph = walk_phase;
    let bob = -0.045 * cos(2.0 * ph);
    let hip_sway = 0.06 * sin(ph);

    // 0: Pelvis / Root placed in exact Blender courtyard world coordinates!
    let m_root = gfx::mul(m_tr(cx, cy, bob), gfx::mul(m_rz(heading), piv_rot(0.0, 0.0, 0.94, m_rx(hip_sway))));

    // 1: Chest (classic weary Disco Elysium forward hunch + gentle counter-twist!)
    let chest_twist = -0.10 * sin(ph);
    let m_chest = gfx::mul(m_root, piv_rot(0.0, 0.0, 1.06, gfx::mul(m_ry(0.16), m_rz(chest_twist))));

    // 2: Head (looks gently toward where his brass flashlight shines!)
    let look_ang = atan2(torch_y - cy, torch_x - cx);
    let rel_look = clamp(atan2(sin(look_ang - heading), cos(look_ang - heading)), -0.65, 0.65);
    let m_head = gfx::mul(m_chest, piv_rot(0.01, 0.0, 1.54, gfx::mul(m_rz(rel_look * 0.55), m_ry(-0.08))));

    // 3, 4: Left Leg (natural grounded stride — hip pitch + knee bend!)
    let l_hip = 0.42 * sin(ph);
    let l_knee = max(0.0, 0.55 * cos(ph)) + 0.06;
    let m_lt = gfx::mul(m_root, piv_rot(0.0, 0.115, 0.92, m_ry(-l_hip)));
    let m_ls = gfx::mul(m_lt, piv_rot(0.0, 0.115, 0.48, m_ry(l_knee)));

    // 5, 6: Right Leg (180 degrees out of phase!)
    let r_hip = 0.42 * sin(ph + PI);
    let r_knee = max(0.0, 0.55 * cos(ph + PI)) + 0.06;
    let m_rt = gfx::mul(m_root, piv_rot(0.0, -0.115, 0.92, m_ry(-r_hip)));
    let m_rs = gfx::mul(m_rt, piv_rot(0.0, -0.115, 0.48, m_ry(r_knee)));

    // 7, 8: Left Arm (relaxed counter-swinging arm)
    let l_arm = 0.34 * sin(ph + PI);
    let m_lua = gfx::mul(m_chest, piv_rot(0.0, 0.245, 1.44, m_ry(-l_arm)));
    let m_lfa = gfx::mul(m_lua, piv_rot(0.0, 0.265, 1.14, m_ry(-0.28 - max(0.0, l_arm * 0.3))));

    // 9, 10: Right Arm holding his vintage brass flashlight extended ahead toward light target!
    let r_aim_z = rel_look * 0.55;
    let m_rua = gfx::mul(m_chest, piv_rot(0.0, -0.245, 1.44, gfx::mul(m_rz(r_aim_z), m_ry(-0.76 + 0.04 * sin(2.0 * ph)))));
    let m_rfa = gfx::mul(m_rua, piv_rot(0.0, -0.265, 1.14, m_ry(-0.48)));

    // 11: Horrific floral necktie swaying softly with his stride!
    let m_tie = gfx::mul(m_chest, piv_rot(0.185, 0.0, 1.40, gfx::mul(m_ry(-0.14 + 0.06 * sin(2.0 * ph)), m_rx(0.10 * sin(ph)))));

    return [
        m_root, m_chest, m_head,
        m_lt, m_ls, m_rt, m_rs,
        m_lua, m_lfa, m_rua, m_rfa,
        m_tie,
    ];
}

fn draw_hud(normals_on: bool, shadows_on: bool, buffers_on: bool) {
    if buffers_on {
        let by = 89.0;
        let bh = 7.4;
        round_rect(2.0, by, 36.0, bh, 1.5, "rgba(12,16,22,0.86)");
        label("1. OIL ALBEDO", 20.0, by + 2.1, "#f2dec0", 2.7, 1.0);
        round_rect(42.0, by, 36.0, bh, 1.5, "rgba(12,16,22,0.86)");
        label("2. NORMAL MAP", 60.0, by + 2.1, "#a4c8ff", 2.7, 1.0);
        round_rect(82.0, by, 36.0, bh, 1.5, "rgba(12,16,22,0.86)");
        label("3. DEPTH & H", 100.0, by + 2.1, "#7eeeff", 2.7, 1.0);
        round_rect(122.0, by, 36.0, bh, 1.5, "rgba(12,16,22,0.86)");
        label("4. FINAL LIT", 140.0, by + 2.1, "#ffcf78", 2.7, 1.0);
        return;
    }

    let bx = 4.0;
    let by = 80.5;
    let bw = 58.0;
    let bh = 14.5;
    round_rect(bx, by, bw, bh, 2.0, "rgba(12,16,24,0.82)");
    label(if normals_on { "3D NORMALS: ON" } else { "3D NORMALS: FLAT" },
          bx + 3.2, by + 2.3, if normals_on { "#ffd278" } else { "#ff8882" }, 2.8);
    label(if shadows_on { "3D MESH + DEPTH: ON" } else { "DEPTH OCCLUSION: OFF" },
          bx + 3.2, by + 8.2, if shadows_on { "#8ce6ff" } else { "#98a4b2" }, 2.6);
}

export "painted-isometric" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }

    let normals_on = toggle("normals");
    let shadows_on = toggle("shadows");
    let buffers_on = toggle("buffers");

    if !gpu_built {
        albedo_tex = gfx::texture2d(960, 600);
        normal_tex = gfx::texture2d(960, 600);
        gbuf_tex = gfx::texture2d(960, 600);
        mesh_tex = gfx::texture2d(MESH_W, MESH_H);
        ssaa_color = gfx::texture2d(SS_W, SS_H, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        ssaa_depth = gfx::depth_target(SS_W, SS_H);
        smp_lin = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        smp_near = gfx::sampler(gfx::NEAREST, gfx::CLAMP);

        bg_pipe = gfx::pipeline(SCREEN_VS, BG_FS, gfx::PipelineDesc {
            depth_test: false,
            depth_write: false,
            ..
        });
        char_pipe = gfx::pipeline(CHAR_VS, CHAR_FS, gfx::PipelineDesc {
            cull: gfx::CULL_BACK,
            depth_test: true,
            depth_write: true,
            depth_compare: gfx::COMPARE_LESS,
            ..
        });
        blit_pipe = gfx::pipeline(SCREEN_VS, BLIT_FS, gfx::PipelineDesc {
            depth_test: false,
            depth_write: false,
            ..
        });
        if bg_pipe.id == 0 || char_pipe.id == 0 || blit_pipe.id == 0 { gpu_complain(); }
        gpu_built = true;
    }

    if !r_albedo { r_albedo = gpu_upload_art(albedo_tex.id, "bg/disco-albedo.webp"); }
    if !r_normal { r_normal = gpu_upload_art(normal_tex.id, "blender/disco-normal.png"); }
    if !r_gbuf { r_gbuf = gpu_upload_art(gbuf_tex.id, "blender/disco-gbuf.png"); }
    if !r_mesh { r_mesh = gpu_upload_art(mesh_tex.id, "blender/disco-detective-mesh.png"); }

    let target = time % LOOP;
    if target < sim_tick * STEP - 0.08 {
        sim_tick = 0;
        cx = -1.35;
        cy = -0.85;
        heading = -0.15;
        walk_phase = 0.0;
        torch_x = 0.1;
        torch_y = -0.5;
    }

    let behind = floor((target - sim_tick * STEP) / STEP) as i64;
    let cap = if dt == 0.0 { 1200 } else { 5 };
    for n in min(max(behind, 0), cap) {
        step_sim(sim_tick * STEP, hover, px, py);
    }
    if hover && dt == 0.0 {
        let gx, gy = screen_to_ground(px, py);
        torch_x = clamp(gx, -4.5, 4.5);
        torch_y = clamp(gy, -4.0, 3.8);
    }

    let bones = build_detective_bones(time);

    // ---- PASS 1: 2x SSAA Scene (Deferred Oil Backdrop + Real 3D Skinned Detective Mesh!) ----
    gfx::begin_pass(ssaa_color, ssaa_depth, float4 { 0.06, 0.08, 0.12, 1.0 });

    gfx::bind(bg_pipe);
    gfx::bind_texture(gfx::FRAGMENT, 0, albedo_tex, smp_lin);
    gfx::bind_texture(gfx::FRAGMENT, 1, normal_tex, smp_lin);
    gfx::bind_texture(gfx::FRAGMENT, 2, gbuf_tex, smp_near);
    gfx::uniforms(gfx::FRAGMENT, 0, BgUniforms {
        float4 {
            time as f32,
            if normals_on { 1.0 } else { 0.0 },
            if shadows_on { 1.0 } else { 0.0 },
            if buffers_on { 1.0 } else { 0.0 },
        },
        float4 { cx as f32, cy as f32, heading as f32, walk_phase as f32 },
        float4 { torch_x as f32, torch_y as f32, torch_z as f32, if hover { 1.0 } else { 0.0 } },
    });
    gfx::draw(3);

    if r_mesh {
        gfx::bind(char_pipe);
        gfx::bind_texture(gfx::VERTEX, 0, mesh_tex, smp_near);
        gfx::bind_texture(gfx::FRAGMENT, 0, gbuf_tex, smp_near);
        gfx::uniforms(gfx::VERTEX, 0, CharVertU { bones });
        gfx::uniforms(gfx::FRAGMENT, 0, CharFragU {
            float4 {
                time as f32,
                if normals_on { 1.0 } else { 0.0 },
                if shadows_on { 1.0 } else { 0.0 },
                if buffers_on { 1.0 } else { 0.0 },
            },
            float4 { torch_x as f32, torch_y as f32, torch_z as f32, if hover { 1.0 } else { 0.0 } },
        });
        gfx::draw(NUM_VERTS);
    }
    gfx::end_pass();

    // ---- PASS 2: Crisp 4-Tap SSAA Downsample to 960x600 ----
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(blit_pipe);
    gfx::bind_texture(gfx::FRAGMENT, 0, ssaa_color, smp_lin);
    gfx::uniforms(gfx::FRAGMENT, 0, BlitU { float4 { if buffers_on { 1.0 } else { 0.0 }, 0.0, 0.0, 0.0 } });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    draw_hud(normals_on, shadows_on, buffers_on);
}
