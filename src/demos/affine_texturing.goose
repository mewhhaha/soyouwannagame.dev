namespace affine_texturing_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let BG_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform BgNumbers {
        vec4 u_bg;  // time, 0, 0, 0
    };

    void main() {
        vec3 top_c = vec3(0.05, 0.055, 0.11);
        vec3 bot_c = vec3(0.09, 0.075, 0.14);
        vec3 col = mix(top_c, bot_c, uv.y);
        vec2 d = (uv - vec2(0.5, 0.5)) * vec2(1.4, 1.0);
        col += vec3(0.14, 0.08, 0.16) * exp(-dot(d, d) * 3.2);
        color = vec4(col, 1.0);
    }
    """);

let PS1_VS = embed_shader("vert", """
    #version 450
    layout(set = 1, binding = 0) uniform QuadVerts {
        vec4 u_p0[18];  // corner 0 xyz (camera space), w = mat_id
        vec4 u_p1[18];  // corner 1 xyz (camera space), w = uv_scale_u
        vec4 u_p2[18];  // corner 2 xyz (camera space), w = uv_scale_v
        vec4 u_p3[18];  // corner 3 xyz (camera space), w = shade
    };
    layout(location = 0) out vec2 v_uv_persp;
    layout(location = 1) out vec2 v_uv_w;
    layout(location = 2) out float v_w;
    layout(location = 3) out vec4 v_info;  // mat_id, shade, uv_scale_u, uv_scale_v
    layout(location = 4) out vec3 v_cam_pos;

    void main() {
        int id = gl_VertexIndex / 6;
        int c = gl_VertexIndex % 6;

        vec4 a0 = u_p0[id];
        vec4 a1 = u_p1[id];
        vec4 a2 = u_p2[id];
        vec4 a3 = u_p3[id];

        float su = a1.w;
        float sv = a2.w;

        vec3 pos;
        vec2 q_uv;
        // Two triangles split cleanly along diagonal (corner 0 -> corner 2)
        if (c == 0) { pos = a0.xyz; q_uv = vec2(0.0, 0.0); }
        else if (c == 1) { pos = a1.xyz; q_uv = vec2(su, 0.0); }
        else if (c == 2) { pos = a2.xyz; q_uv = vec2(su, sv); }
        else if (c == 3) { pos = a0.xyz; q_uv = vec2(0.0, 0.0); }
        else if (c == 4) { pos = a2.xyz; q_uv = vec2(su, sv); }
        else { pos = a3.xyz; q_uv = vec2(0.0, sv); }

        float w = max(pos.z, 0.15);
        float focal = 1.48;
        float x_clip = pos.x * (focal / 1.6);
        float y_clip = pos.y * focal;
        float z_norm = clamp((w - 0.25) / 14.0, 0.0, 1.0);

        v_uv_persp = q_uv;
        // Multiplying by w cancels WebGL's 1/w perspective division -> exact PS1 affine UV!
        v_uv_w = q_uv * w;
        v_w = w;
        v_info = vec4(a0.w, a3.w, su, sv);
        v_cam_pos = pos;

        gl_Position = vec4(x_clip, y_clip, z_norm * w, w);
    }
    """);

let PS1_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 v_uv_persp;
    layout(location = 1) in vec2 v_uv_w;
    layout(location = 2) in float v_w;
    layout(location = 3) in vec4 v_info;
    layout(location = 4) in vec3 v_cam_pos;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform FragOpts {
        vec4 u_opt;  // perspective_on, time, 0, 0
    };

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

    void main() {
        bool persp = u_opt.x > 0.5;
        float now = u_opt.y;
        int mat = int(v_info.x + 0.5);
        float shade = v_info.y;

        // Exact comparison: true 1/z perspective-correct UV vs PS1 screen-space affine UV!
        vec2 uv_aff = v_uv_w / max(v_w, 0.0001);
        vec2 tuv = persp ? v_uv_persp : uv_aff;

        vec3 albedo;
        if (mat == 0) {
            // Iconic PlayStation-era ornate stone & teal-gold checkerboard corridor wall!
            vec2 g = floor(tuv);
            vec2 f = fract(tuv);
            float chk = mod(g.x + g.y, 2.0);
            float seam = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
            float diam = abs(f.x - 0.5) + abs(f.y - 0.5);
            float stone_n = noise2(tuv * 8.0) * 0.65 + noise2(tuv * 22.0) * 0.35;
            vec3 teal = vec3(0.15, 0.44, 0.48) * (0.86 + 0.26 * stone_n);
            vec3 cream = vec3(0.88, 0.78, 0.58) * (0.88 + 0.22 * stone_n);
            vec3 mortar = vec3(0.14, 0.18, 0.21);
            vec3 gold = vec3(0.84, 0.65, 0.30);

            albedo = chk < 0.5 ? teal : cream;
            // Subtle beveled stone tile face
            float bev = smoothstep(0.055, 0.14, f.x) * smoothstep(0.055, 0.14, f.y);
            albedo *= 0.86 + 0.18 * bev;
            // Decorative diamond inlay motif
            float d_line = 1.0 - smoothstep(0.018, 0.042, abs(diam - 0.29));
            albedo = mix(albedo, gold, d_line * 0.85);
            // Crisp dark grout seam between stone tiles
            float s_line = 1.0 - smoothstep(0.035, 0.062, seam);
            albedo = mix(albedo, mortar, s_line);
        } else if (mat == 1) {
            // Corridor stone checkerboard floor
            vec2 g = floor(tuv);
            vec2 f = fract(tuv);
            float chk = mod(g.x + g.y, 2.0);
            float seam = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
            float n = noise2(tuv * 9.0);
            vec3 dark_sq = vec3(0.20, 0.23, 0.30) * (0.86 + 0.24 * n);
            vec3 light_sq = vec3(0.68, 0.62, 0.52) * (0.88 + 0.20 * n);
            albedo = chk < 0.5 ? dark_sq : light_sq;
            float s_line = 1.0 - smoothstep(0.03, 0.058, seam);
            albedo = mix(albedo, vec3(0.09, 0.10, 0.14), s_line);
        } else if (mat == 2) {
            // Vaulted dark castle stone ceiling with timber rafters
            vec2 g = floor(tuv);
            vec2 f = fract(tuv);
            float chk = mod(g.x + g.y, 2.0);
            float seam = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
            float n = noise2(tuv * 7.0);
            albedo = (chk < 0.5 ? vec3(0.18, 0.19, 0.27) : vec3(0.28, 0.27, 0.36)) * (0.85 + 0.25 * n);
            float s_line = 1.0 - smoothstep(0.04, 0.075, seam);
            albedo = mix(albedo, vec3(0.08, 0.08, 0.12), s_line);
        } else if (mat == 3) {
            // Back archway corridor wall with glowing amber-indigo portal depths
            vec2 f = fract(tuv);
            float seam = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
            float n = noise2(tuv * 10.0);
            vec3 brick = vec3(0.28, 0.26, 0.34) * (0.85 + 0.25 * n);
            albedo = mix(brick, vec3(0.10, 0.10, 0.15), 1.0 - smoothstep(0.04, 0.07, seam));
            vec2 norm_u = tuv / max(v_info.zw, vec2(0.01));
            vec2 arch = (norm_u - vec2(0.5, 0.62)) * vec2(1.4, 1.0);
            float ad = length(arch);
            if (ad < 0.34 || (abs(norm_u.x - 0.5) < 0.24 && norm_u.y > 0.62)) {
                float glow = exp(-ad * 3.0);
                albedo = mix(vec3(0.05, 0.06, 0.12), vec3(0.32, 0.24, 0.55), glow);
            }
        } else {
            // Hero 3D Rotating PlayStation Wooden Crate!
            // Crisp framing timber slats + diagonal cross-brace + iron corner rivets + checkerboard inner panel
            vec2 f = clamp(tuv, 0.0, 1.0);
            float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
            float grain_h = 0.86 + 0.18 * noise2(vec2(f.x * 10.0, f.y * 55.0));
            float grain_v = 0.86 + 0.18 * noise2(vec2(f.x * 55.0, f.y * 10.0));

            vec3 wood_light = vec3(0.76, 0.53, 0.27);
            vec3 wood_mid = vec3(0.58, 0.37, 0.17);
            vec3 wood_dark = vec3(0.30, 0.18, 0.09);

            // Inner recessed horizontal planks + subtle PS1 checkerboard cargo stencil
            float plank_f = fract(f.y * 5.0);
            float plank_i = floor(f.y * 5.0);
            float p_chk = mod(floor(f.x * 4.0) + floor(f.y * 4.0), 2.0);
            vec3 inner = mix(wood_mid, wood_light, p_chk * 0.55) * grain_h * (0.88 + 0.20 * hash12(vec2(plank_i, 3.1)));
            if (plank_f < 0.06 || plank_f > 0.94) inner = wood_dark;
            // Subtle inner recessed shadow near frame
            inner *= 0.72 + 0.28 * smoothstep(0.13, 0.24, edge);

            // Diagonal wooden cross-brace plank (makes affine bending jump off the screen!)
            float diag_d = abs((f.x - 0.5) + (f.y - 0.5));
            if (diag_d < 0.115 && edge > 0.11) {
                float d_grain = 0.88 + 0.18 * noise2(vec2((f.x - f.y) * 14.0, (f.x + f.y) * 45.0));
                inner = wood_light * 1.06 * d_grain;
                if (diag_d > 0.095) inner = wood_dark;
            }

            albedo = inner;

            // Thick outer wooden crate frame rails
            if (edge < 0.135) {
                bool is_horiz = min(f.y, 1.0 - f.y) < min(f.x, 1.0 - f.x);
                albedo = wood_light * (is_horiz ? grain_h : grain_v) * 1.04;
                if (edge > 0.120 || edge < 0.018) albedo = wood_dark;
            }

            // Forged dark-iron corner brackets & steel rivets
            vec2 corner_d = min(f, 1.0 - f);
            if (corner_d.x < 0.14 && corner_d.y < 0.14) {
                if (corner_d.x < 0.055 || corner_d.y < 0.055) {
                    albedo = vec3(0.22, 0.25, 0.31);
                }
                float riv = length(corner_d - vec2(0.085, 0.085));
                if (riv < 0.028) {
                    albedo = mix(vec3(0.66, 0.70, 0.78), vec3(0.16, 0.18, 0.24), smoothstep(0.008, 0.028, riv));
                }
            }
        }

        // Warm flickering PlayStation dungeon torchlight + atmospheric depth fog
        float depth = v_cam_pos.z;
        float torch = 0.96 + 0.04 * sin(now * 6.5) + 0.02 * sin(now * 15.0);
        float near_lit = clamp(1.18 - depth * 0.085, 0.36, 1.15);
        vec3 warm = mix(vec3(0.84, 0.88, 1.0), vec3(1.08, 0.96, 0.82), exp(-depth * 0.22));
        vec3 col = albedo * shade * near_lit * warm * torch;

        vec3 fog_c = vec3(0.06, 0.065, 0.12);
        float fog = clamp(1.0 - exp(-max(depth - 2.6, 0.0) * 0.20), 0.0, 0.78);
        col = mix(col, fog_c, fog);

        col += (hash12(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct BgNumbers {
    bg: float4,
}

struct QuadVertNumbers {
    p0: float4[18],
    p1: float4[18],
    p2: float4[18],
    p3: float4[18],
}

struct FragNumbers {
    opt: float4,
}

var bg_pipe = gfx::Pipeline { 0 };
var ps1_pipe = gfx::Pipeline { 0 };
var built = false;

var q_p0 = [float4 { 0.0, 0.0, 0.0, 0.0 }; 18];
var q_p1 = [float4 { 0.0, 0.0, 0.0, 0.0 }; 18];
var q_p2 = [float4 { 0.0, 0.0, 0.0, 0.0 }; 18];
var q_p3 = [float4 { 0.0, 0.0, 0.0, 0.0 }; 18];
var q_count = 0;

// Rotate a world point around the camera Y-axis (yaw) and shift to camera space
fn to_cam(wx: f64, wy: f64, wz: f64, cx: f64, cy: f64, cz: f64, cyaw: f64, syaw: f64) -> f64[3] {
    let dx = wx - cx;
    let dy = wy - cy;
    let dz = wz - cz;
    return [dx * cyaw + dz * syaw, dy, -dx * syaw + dz * cyaw];
}

fn push_quad(a: f64[3], b: f64[3], c: f64[3], d: f64[3], mat: f64, su: f64, sv: f64, shade: f64) {
    if q_count >= 18 { return; }
    q_p0[q_count] = float4 { a[0] as f32, a[1] as f32, a[2] as f32, mat as f32 };
    q_p1[q_count] = float4 { b[0] as f32, b[1] as f32, b[2] as f32, su as f32 };
    q_p2[q_count] = float4 { c[0] as f32, c[1] as f32, c[2] as f32, sv as f32 };
    q_p3[q_count] = float4 { d[0] as f32, d[1] as f32, d[2] as f32, shade as f32 };
    q_count = q_count + 1;
}

// Rotate a local 3D point on the spinning wooden crate
fn rot_crate(lx: f64, ly: f64, lz: f64, ax: f64, ay: f64) -> f64[3] {
    let cy = cos(ay);
    let sy = sin(ay);
    let x1 = lx * cy + lz * sy;
    let z1 = -lx * sy + lz * cy;
    let cx = cos(ax);
    let sx = sin(ax);
    let y2 = ly * cx - z1 * sx;
    let z2 = ly * sx + z1 * cx;
    return [x1, y2, z2];
}

fn add_crate_face(
    center: f64[3],
    a: f64[3], b: f64[3], c: f64[3], d: f64[3],
    norm: f64[3],
    cam_x: f64, cam_y: f64, cam_z: f64, cyaw: f64, syaw: f64
) {
    let wa = [center[0] + a[0], center[1] + a[1], center[2] + a[2]];
    let wb = [center[0] + b[0], center[1] + b[1], center[2] + b[2]];
    let wc = [center[0] + c[0], center[1] + c[1], center[2] + c[2]];
    let wd = [center[0] + d[0], center[1] + d[1], center[2] + d[2]];
    let pa = to_cam(wa[0], wa[1], wa[2], cam_x, cam_y, cam_z, cyaw, syaw);
    let pb = to_cam(wb[0], wb[1], wb[2], cam_x, cam_y, cam_z, cyaw, syaw);
    let pc = to_cam(wc[0], wc[1], wc[2], cam_x, cam_y, cam_z, cyaw, syaw);
    let pd = to_cam(wd[0], wd[1], wd[2], cam_x, cam_y, cam_z, cyaw, syaw);
    // Directional studio-torch lighting on the crate face
    let ndl = clamp(norm[0] * -0.45 + norm[1] * 0.65 + norm[2] * -0.60, 0.0, 1.0);
    let shade = 0.45 + 0.65 * ndl;
    push_quad(pa, pb, pc, pd, 4.0, 1.0, 1.0, shade);
}

export "affine-texturing" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        bg_pipe = screen_shader(BG_FS);
        ps1_pipe = gfx::pipeline(PS1_VS, PS1_FS, gfx::PipelineDesc {
            depth_test: true,
            depth_write: true,
            depth_compare: gfx::COMPARE_LESS,
            ..
        });
        if ps1_pipe.id == 0 { gpu_complain(); }
        built = true;
    }

    let correct = toggle("perspective");

    // Pointer horizontally tilts the receding corridor wall & far-edge depth ratio!
    let sway = if hover { (px / 160.0) * 2.0 - 1.0 } else { sin(time * 0.65) };
    let yaw = 0.14 + sway * 0.26;
    let cam_x = -0.35 + sway * 0.48;
    let cam_y = 0.08 + 0.06 * sin(time * 0.5);
    let cam_z = 0.0;
    let cyaw = cos(yaw);
    let syaw = sin(yaw);

    q_count = 0;

    // 1. PlayStation-era stone & checkerboard corridor (z from 1.45 to 8.2 -> huge ~5.6x depth ratio!)
    let z0 = 1.45;
    let z1 = 8.20;
    let xl = -1.65;
    let xr = 2.05;
    let yt = 1.42;
    let yb = -1.25;

    // Hero left receding checkerboard wall (dramatic affine diagonal warp!)
    push_quad(
        to_cam(xl, yt, z0, cam_x, cam_y, cam_z, cyaw, syaw),
        to_cam(xl, yt, z1, cam_x, cam_y, cam_z, cyaw, syaw),
        to_cam(xl, yb, z1, cam_x, cam_y, cam_z, cyaw, syaw),
        to_cam(xl, yb, z0, cam_x, cam_y, cam_z, cyaw, syaw),
        0.0, 10.0, 5.0, 1.02
    );
    // Right receding stone checkerboard wall
    push_quad(
        to_cam(xr, yt, z1, cam_x, cam_y, cam_z, cyaw, syaw),
        to_cam(xr, yt, z0, cam_x, cam_y, cam_z, cyaw, syaw),
        to_cam(xr, yb, z0, cam_x, cam_y, cam_z, cyaw, syaw),
        to_cam(xr, yb, z1, cam_x, cam_y, cam_z, cyaw, syaw),
        0.0, 10.0, 5.0, 0.82
    );
    // Tiled checkerboard floor (huge near-to-far depth warp!)
    push_quad(
        to_cam(xl, yb, z1, cam_x, cam_y, cam_z, cyaw, syaw),
        to_cam(xr, yb, z1, cam_x, cam_y, cam_z, cyaw, syaw),
        to_cam(xr, yb, z0, cam_x, cam_y, cam_z, cyaw, syaw),
        to_cam(xl, yb, z0, cam_x, cam_y, cam_z, cyaw, syaw),
        1.0, 6.0, 10.0, 0.92
    );
    // Vaulted stone ceiling
    push_quad(
        to_cam(xl, yt, z0, cam_x, cam_y, cam_z, cyaw, syaw),
        to_cam(xr, yt, z0, cam_x, cam_y, cam_z, cyaw, syaw),
        to_cam(xr, yt, z1, cam_x, cam_y, cam_z, cyaw, syaw),
        to_cam(xl, yt, z1, cam_x, cam_y, cam_z, cyaw, syaw),
        2.0, 6.0, 10.0, 0.78
    );
    // Far archway back wall
    push_quad(
        to_cam(xl, yt, z1, cam_x, cam_y, cam_z, cyaw, syaw),
        to_cam(xr, yt, z1, cam_x, cam_y, cam_z, cyaw, syaw),
        to_cam(xr, yb, z1, cam_x, cam_y, cam_z, cyaw, syaw),
        to_cam(xl, yb, z1, cam_x, cam_y, cam_z, cyaw, syaw),
        3.0, 6.0, 5.0, 0.72
    );

    // 2. Hero 3D Rotating PlayStation Wooden Crate floating/spinning cleanly on the right!
    let crate_c = [0.68, -0.26 + 0.08 * sin(time * 1.4), 2.55];
    let ax = 0.38 * sin(time * 0.72) + 0.24;
    let ay = time * 0.78 + sway * 0.55;
    let hs = 0.62;

    let v000 = rot_crate(-hs, -hs, -hs, ax, ay);
    let v100 = rot_crate(hs, -hs, -hs, ax, ay);
    let v110 = rot_crate(hs, hs, -hs, ax, ay);
    let v010 = rot_crate(-hs, hs, -hs, ax, ay);
    let v001 = rot_crate(-hs, -hs, hs, ax, ay);
    let v101 = rot_crate(hs, -hs, hs, ax, ay);
    let v111 = rot_crate(hs, hs, hs, ax, ay);
    let v011 = rot_crate(-hs, hs, hs, ax, ay);

    add_crate_face(crate_c, v010, v110, v100, v000, rot_crate(0.0, 0.0, -1.0, ax, ay), cam_x, cam_y, cam_z, cyaw, syaw);
    add_crate_face(crate_c, v111, v011, v001, v101, rot_crate(0.0, 0.0, 1.0, ax, ay), cam_x, cam_y, cam_z, cyaw, syaw);
    add_crate_face(crate_c, v011, v010, v000, v001, rot_crate(-1.0, 0.0, 0.0, ax, ay), cam_x, cam_y, cam_z, cyaw, syaw);
    add_crate_face(crate_c, v110, v111, v101, v100, rot_crate(1.0, 0.0, 0.0, ax, ay), cam_x, cam_y, cam_z, cyaw, syaw);
    add_crate_face(crate_c, v011, v111, v110, v010, rot_crate(0.0, 1.0, 0.0, ax, ay), cam_x, cam_y, cam_z, cyaw, syaw);
    add_crate_face(crate_c, v000, v100, v101, v001, rot_crate(0.0, -1.0, 0.0, ax, ay), cam_x, cam_y, cam_z, cyaw, syaw);

    gfx::begin_screen(float4 { 0.05, 0.055, 0.10, 1.0 });
    gfx::bind(bg_pipe);
    gfx::uniforms(gfx::FRAGMENT, 0, BgNumbers { float4 { time as f32, 0.0, 0.0, 0.0 } });
    gfx::draw(3);

    gfx::bind(ps1_pipe);
    gfx::uniforms(gfx::VERTEX, 0, QuadVertNumbers { p0: q_p0, p1: q_p1, p2: q_p2, p3: q_p3 });
    gfx::uniforms(gfx::FRAGMENT, 0, FragNumbers { float4 { if correct { 1.0 } else { 0.0 }, time as f32, 0.0, 0.0 } });
    gfx::draw(q_count * 6);
    gfx::end_pass();
    gpu_present();

    // Clean corner badge showing active texturing interpolation math
    if correct {
        label("PERSPECTIVE-CORRECT (1/Z)", 4.0, 92.0, MINT, 3.6);
    } else {
        label("PS1 AFFINE (SCREEN-LINEAR UV)", 4.0, 92.0, PINK, 3.6);
    }
}
