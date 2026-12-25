namespace affine_texturing_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// The PlayStation drew every texture as if the surface were flat against the screen. It moved
// through the picture by the same amount for every pixel, although far pixels cover more ground.
// The answer is one division per pixel, by depth. Here you can turn that division on and off.
// Everything is flat, four-sided pieces, each made of two triangles, on a screen of 320 by 200.

// The sky, behind everything.
let BG_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform BgNumbers {
        vec4 u_bg;  // time, how far the camera is turned
    };

    void main() {
        vec2 p = vec2((uv.x - 0.5) * 1.6 + u_bg.y * 1.4, 0.5 - uv.y);
        vec3 col = mix(vec3(0.72, 0.94, 1.0), vec3(0.16, 0.50, 1.0), clamp(p.y * 2.2, 0.0, 1.0));
        // Chunky clouds.
        for (int i = 0; i < 6; i++) {
            float k = float(i);
            vec2 c = vec2(mod(k * 0.47 + u_bg.x * 0.012, 2.6) - 1.3, 0.24 + 0.075 * mod(k * 2.0, 3.0));
            vec2 d = (p - c) * vec2(1.0, 2.1);
            float puff = min(length(d) - 0.10, min(length(d - vec2(0.10, -0.03)) - 0.075, length(d + vec2(0.10, 0.03)) - 0.07));
            if (puff < 0.0) col = d.y < -0.04 ? vec3(0.80, 0.88, 1.0) : vec3(1.0);
        }
        // Hills, and a castle at the end of the road.
        float hill = 0.05 + 0.035 * sin(p.x * 7.0) + 0.02 * sin(p.x * 17.0 + 1.0);
        vec2 c = vec2(abs(p.x - 0.05), p.y);
        if (c.x < 0.12 && c.y < 0.17 + 0.02 * step(0.5, fract(c.x * 25.0))) col = vec3(0.93, 0.62, 0.86);
        if (abs(c.x - 0.13) < 0.035 && c.y < 0.25) col = vec3(1.0, 0.74, 0.92);
        if (abs(c.x - 0.13) < (0.35 - c.y) * 0.5 && c.y > 0.25) col = vec3(0.98, 0.28, 0.46);
        if (c.x < 0.02 && abs(c.y - 0.12) < 0.02) col = vec3(0.45, 0.25, 0.65);
        if (p.y < hill) col = mix(vec3(0.30, 0.78, 0.46), vec3(0.42, 0.88, 0.50), step(0.5, fract(p.x * 9.0 + p.y * 9.0)));
        color = vec4(col, 1.0);
    }
    """);

let PS1_VS = embed_shader("vert", """
    #version 450
    layout(set = 1, binding = 0) uniform QuadVerts {
        vec4 u_p0[64];  // corner 0 xyz (camera space), w = mat_id
        vec4 u_p1[64];  // corner 1 xyz (camera space), w = uv_scale_u
        vec4 u_p2[64];  // corner 2 xyz (camera space), w = uv_scale_v
        vec4 u_p3[64];  // corner 3 xyz (camera space), w = shade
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
        float z_norm = clamp((w - 0.25) / 18.0, 0.0, 1.0);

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
        vec4 u_opt;  // perspective on, how far the road has moved
    };

    void main() {
        int mat = int(v_info.x + 0.5);
        // The two ways to find the place in the texture. PlayStation: straight across the screen.
        // Corrected: the same numbers, weighted by depth.
        vec2 flat_uv = v_uv_w / max(v_w, 0.0001);
        vec2 t = u_opt.x > 0.5 ? v_uv_persp : flat_uv;
        vec2 f = fract(t);
        float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
        vec3 paint = vec3(1.0);

        if (mat == 0) {
            // Walls: big checks with a diamond in each. The road's movement slides them along.
            t.x -= u_opt.y;
            f = fract(t);
            edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
            float check = mod(floor(t.x) + floor(t.y), 2.0);
            paint = check < 0.5 ? vec3(1.0, 0.52, 0.36) : vec3(1.0, 0.90, 0.66);
            float diamond = abs(f.x - 0.5) + abs(f.y - 0.5);
            if (diamond < 0.24) paint = check < 0.5 ? vec3(1.0, 0.84, 0.25) : vec3(0.95, 0.35, 0.50);
            if (edge < 0.05) paint = vec3(0.62, 0.26, 0.42);
        } else if (mat == 1) {
            // The road: a chessboard that comes toward us.
            t.y -= u_opt.y * 0.8;
            float check = mod(floor(t.x) + floor(t.y), 2.0);
            paint = check < 0.5 ? vec3(0.46, 0.34, 0.94) : vec3(0.80, 0.76, 1.0);
        } else if (mat == 2) {
            // The top of the wall.
            paint = vec3(0.45, 0.90, 0.46) * (0.88 + 0.12 * step(0.5, fract(t.x * 2.0 - u_opt.y * 2.0)));
        } else if (mat == 3) {
            // The crate: boards, a frame, a brace across it and a nail in each corner.
            float board = fract(f.y * 5.0);
            paint = mix(vec3(0.94, 0.60, 0.22), vec3(1.0, 0.72, 0.32), mod(floor(f.y * 5.0), 2.0));
            if (board < 0.1) paint = vec3(0.62, 0.30, 0.14);
            float brace = abs(f.x + f.y - 1.0);
            if (brace < 0.15) paint = vec3(1.0, 0.82, 0.44);
            if (abs(brace - 0.15) < 0.02) paint = vec3(0.62, 0.30, 0.14);
            if (edge < 0.15) paint = vec3(1.0, 0.82, 0.44);
            if (abs(edge - 0.15) < 0.02 || edge < 0.02) paint = vec3(0.62, 0.30, 0.14);
            vec2 corner = min(f, 1.0 - f);
            if (length(corner - 0.075) < 0.03) paint = vec3(0.55, 0.62, 0.85);
        } else if (mat == 4) {
            // Fur.
            paint = vec3(1.0, 0.58, 0.20);
        } else if (mat == 5) {
            // The face.
            paint = vec3(1.0, 0.58, 0.20);
            vec2 m = vec2(abs(t.x - 0.5), t.y);
            if (length((m - vec2(0.0, 0.76)) * vec2(1.0, 1.5)) < 0.3) paint = vec3(1.0, 0.92, 0.78);
            if (length((m - vec2(0.21, 0.40)) * vec2(1.4, 1.0)) < 0.2) paint = vec3(1.0);
            if (length((m - vec2(0.17, 0.43)) * vec2(1.5, 1.0)) < 0.11) paint = vec3(0.12, 0.06, 0.22);
            if (length((m - vec2(0.0, 0.63)) * vec2(1.0, 1.4)) < 0.09) paint = vec3(0.20, 0.08, 0.25);
            if (m.y > 0.82 && m.y < 0.90 && m.x < 0.16) paint = vec3(0.72, 0.16, 0.32);
            if (m.y < 0.13) paint = vec3(0.86, 0.38, 0.12);
        } else if (mat == 6) {
            // The shirt, with a star.
            paint = vec3(0.16, 0.56, 1.0);
            vec2 m = t - 0.5;
            if (length(m) < 0.24 + 0.09 * cos(atan(m.y, m.x) * 5.0 + 1.57)) paint = vec3(1.0, 0.88, 0.25);
            if (t.y > 0.84) paint = vec3(0.98, 0.30, 0.42);
        } else if (mat == 7) {
            paint = vec3(0.98, 0.30, 0.42);   // shoes and gloves
        } else {
            paint = vec3(0.24, 0.16, 0.50);   // a shadow on the road
        }

        // Light from the piece's direction, and a pale haze far away.
        vec3 col = paint * v_info.y;
        float haze = clamp((v_cam_pos.z - 4.0) / 16.0, 0.0, 0.7);
        col = mix(col, vec3(0.76, 0.93, 1.0), haze);
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

// Show the small picture with every pixel as a square.
let SHOW_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D small;
    void main() { color = texture(small, uv); }
    """);

struct BgNumbers { bg: float4 }
struct FragNumbers { opt: float4 }
struct QuadVertNumbers {
    p0: float4[64],
    p1: float4[64],
    p2: float4[64],
    p3: float4[64],
}

var sky = gfx::Pipeline { 0 };
var pieces = gfx::Pipeline { 0 };
var show = gfx::Pipeline { 0 };
var small = gfx::Texture { 0 };
var depth = gfx::Texture { 0 };
var nearest = gfx::Sampler { 0 };
var built = false;

// Up to 64 pieces: four corners as the camera sees them, a texture, and how often it repeats.
var q_p0 = [float4 { 0.0, 0.0, 0.0, 0.0 }; 64];
var q_p1 = [float4 { 0.0, 0.0, 0.0, 0.0 }; 64];
var q_p2 = [float4 { 0.0, 0.0, 0.0, 0.0 }; 64];
var q_p3 = [float4 { 0.0, 0.0, 0.0, 0.0 }; 64];
var q_count = 0;

struct Eye { x: f64 = 0, y: f64 = 0, yaw: f64 = 0 }
var eye = Eye {};

// From the world to the camera: x is right, y is up and z is away from us.
fn seen(p: f64[3]) -> f64[3] {
    let dx = p[0] - eye.x;
    return [dx * cos(eye.yaw) + p[2] * sin(eye.yaw), p[1] - eye.y, -dx * sin(eye.yaw) + p[2] * cos(eye.yaw)];
}

fn piece(a: f64[3], b: f64[3], c: f64[3], d: f64[3], texture: f64, su: f64, sv: f64, light: f64) {
    if q_count >= 64 { return; }
    let i = q_count;
    let k = seen(a);
    let l = seen(b);
    let m = seen(c);
    let n = seen(d);
    q_p0[i] = float4 { k[0] as f32, k[1] as f32, k[2] as f32, texture as f32 };
    q_p1[i] = float4 { l[0] as f32, l[1] as f32, l[2] as f32, su as f32 };
    q_p2[i] = float4 { m[0] as f32, m[1] as f32, m[2] as f32, sv as f32 };
    q_p3[i] = float4 { n[0] as f32, n[1] as f32, n[2] as f32, light as f32 };
    q_count += 1;
}

// Turn a point round the up axis, then tip it forward.
fn turned(p: f64[3], yaw: f64, tip: f64) -> f64[3] {
    let x = p[0] * cos(yaw) + p[2] * sin(yaw);
    let z = p[2] * cos(yaw) - p[0] * sin(yaw);
    return [x, p[1] * cos(tip) - z * sin(tip), p[1] * sin(tip) + z * cos(tip)];
}

// A box: its middle, half its size, and where that sits on the thing it belongs to. front is
// the texture of the side that faces us, and rest is for the other five.
fn part(at: f64[3], half: f64[3], base: f64[3], yaw: f64, tip: f64, front: f64, rest: f64) {
    var c: f64[24] = [0.0; 24];
    for i in 8 {
        let sx = if i % 2 == 0 { -1.0 } else { 1.0 };
        let sy = if i / 2 % 2 == 0 { -1.0 } else { 1.0 };
        let sz = if i / 4 == 0 { -1.0 } else { 1.0 };
        let p = turned([at[0] + sx * half[0], at[1] + sy * half[1], at[2] + sz * half[2]], yaw, tip);
        for j in 3 { c[i * 3 + j] = p[j] + base[j]; }
    }
    // The four corners of each side, from its top left, seen from outside.
    let sides = [2, 3, 1, 0, 7, 6, 4, 5, 6, 2, 0, 4, 3, 7, 5, 1, 6, 7, 3, 2, 0, 1, 5, 4];
    let ways = [[0.0, 0.0, -1.0], [0.0, 0.0, 1.0], [-1.0, 0.0, 0.0], [1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, -1.0, 0.0]];
    for s in 6 {
        let n = turned(ways[s], yaw, tip);
        let light = 0.74 + 0.36 * clamp(n[1] * 0.6 - n[2] * 0.55 - n[0] * 0.4, -0.5, 1.0);
        let i = sides[s * 4] * 3;
        let j = sides[s * 4 + 1] * 3;
        let k = sides[s * 4 + 2] * 3;
        let l = sides[s * 4 + 3] * 3;
        piece([c[i], c[i + 1], c[i + 2]], [c[j], c[j + 1], c[j + 2]], [c[k], c[k + 1], c[k + 2]], [c[l], c[l + 1], c[l + 2]],
            if s == 0 { front } else { rest }, 1, 1, light);
    }
}

let GROUND = -0.95;
let NEAR = 0.9;
let FAR = 15.0;
let SIDE = 1.9;

fn road() {
    // One huge piece for the road and one for each wall, as the worst case.
    piece([-SIDE, GROUND, FAR], [SIDE, GROUND, FAR], [SIDE, GROUND, NEAR], [-SIDE, GROUND, NEAR], 1, 6, 14, 1.0);
    for s in 2 {
        let x = if s == 0 { -SIDE } else { SIDE };
        let top = GROUND + 1.0;
        piece([x, top, NEAR], [x, top, FAR], [x, GROUND, FAR], [x, GROUND, NEAR], 0, 12, 2, if s == 0 { 1.0 } else { 0.86 });
        let out = x * 3.6;
        piece([x, top, NEAR], [x, top, FAR], [out, top + 0.1, FAR], [out, top + 0.1, NEAR], 2, 12, 2, 1.0);
    }
}

// A flat shadow under something.
fn shadow(x: f64, z: f64, w: f64, d: f64) {
    let y = GROUND + 0.01;
    piece([x - w, y, z + d], [x + w, y, z + d], [x + w, y, z - d], [x - w, y, z - d], 8, 1, 1, 1.0);
}

// A bear cub made of eight boxes, running toward us and away from the crate.
fn runner(t: f64) {
    let beat = t * 10;
    let hop = 0.10 * abs(sin(beat));
    let base = [-0.62 + 0.08 * sin(t * 1.3), GROUND + hop, 2.75];
    let sway = 0.16 * sin(beat);
    shadow(base[0], base[2], 0.34, 0.26);
    for k in 2 {
        let s = k * 2 - 1.0;
        let swing = sin(beat) * s;
        part([s * 0.13, 0.10 + 0.16 * max(0.0, swing), -0.26 * swing], [0.10, 0.10, 0.16], base, 0, 0, 7, 7);
        part([s * 0.35, 0.56 - 0.12 * swing, 0.26 * swing - 0.06], [0.08, 0.10, 0.10], base, sway, 0, 7, 7);
    }
    part([0.0, 0.44, 0], [0.24, 0.24, 0.17], base, sway, 0, 6, 6);
    part([0.0, 0.96, -0.04], [0.34, 0.29, 0.26], base, -sway * 0.6, 0, 5, 4);
    for k in 2 { part([(k * 2 - 1.0) * 0.22, 1.37, 0.02], [0.10, 0.14, 0.05], base, -sway * 0.6, 0, 4, 4); }
}

export "affine-texturing" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        sky = screen_shader(BG_FS);
        show = screen_shader(SHOW_FS);
        pieces = gfx::pipeline(PS1_VS, PS1_FS, gfx::PipelineDesc {
            depth_test: true,
            depth_write: true,
            depth_compare: gfx::COMPARE_LESS,
            ..
        });
        if pieces.id == 0 { gpu_complain(); }
        small = gfx::texture2d(320, 200, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        depth = gfx::depth_target(320, 200);
        nearest = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
        built = true;
    }
    let correct = toggle("perspective");
    // The pointer swings the camera, which changes how much deeper the far edges are.
    let sway = if hover { px / 80.0 - 1.0 } else { sin(time * 0.65) };
    eye = Eye { x: sway * 0.75, y: 0.12 + 0.05 * sin(time * 0.5), yaw: 0.02 - sway * 0.17 };

    q_count = 0;
    road();
    runner(time);
    // The crate bounces after the bear, turning as it goes.
    let up = 0.62 * abs(sin(time * 2.4));
    shadow(0.72, 3.0, 0.5 - 0.15 * up, 0.45 - 0.15 * up);
    part([0.0, 0, 0], [0.5, 0.5, 0.5], [0.72, GROUND + 0.62 + up, 3.0], 0.55 + time * 0.8, -0.35 - 0.25 * sin(time * 1.1), 3, 3);

    // Everything goes into a small picture first, the size of a PlayStation screen.
    gfx::begin_pass(small, depth, float4 { 0.4, 0.7, 1.0, 1.0 });
    gfx::bind(sky);
    gfx::uniforms(gfx::FRAGMENT, 0, BgNumbers { float4 { time as f32, eye.yaw as f32, 0.0, 0.0 } });
    gfx::draw(3);
    gfx::bind(pieces);
    gfx::uniforms(gfx::VERTEX, 0, QuadVertNumbers { p0: q_p0, p1: q_p1, p2: q_p2, p3: q_p3 });
    gfx::uniforms(gfx::FRAGMENT, 0, FragNumbers { float4 { if correct { 1.0 } else { 0.0 }, (time * 1.6 % 100.0) as f32, 0.0, 0.0 } });
    gfx::draw(q_count * 6);
    gfx::end_pass();

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(show);
    gfx::bind_texture(gfx::FRAGMENT, 0, small, nearest);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    round_rect(3, 87.6, if correct { 73 } else { 77 }, 9.4, 3, if correct { "rgba(14,110,76,0.95)" } else { "rgba(150,24,60,0.95)" });
    label(if correct { "CORRECTED FOR DEPTH" } else { "PLAYSTATION: NO DEPTH" }, 7, 90.2, WHITE, 4.6);
}
