namespace xray_silhouette_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Torchlight-style dungeon archway & sandstone pillars rendered at crisp 960 x 600 on the GPU.
// The scene, hero mask, and foreground occluder mask are rasterized at 6x stage scale into
// offscreen buffers and uploaded directly to WebGL2 textures so any occluded portion of the
// explorer shines cleanly through stone pillars and crates as a rim-lit electric cyan X-ray.

let SPEED = 40.0;

struct Wall { x: f64, base: f64, w: f64, tall: f64, crate: bool = false }
let WALLS = [
    Wall { 0, 20, 160, 15 },          // back stone wall & dungeon archway
    Wall { 30, 56, 15, 30 },          // left stone pillar
    Wall { 64, 56, 40, 14 },          // low broken dungeon wall (head peeks above)
    Wall { 118, 56, 15, 30 },         // right stone pillar
    Wall { 74, 92, 16, 16, true },    // wooden crate along the front path
];
let BRICKS = ["#a8865f", "#b39470", "#9c7a56", "#8f7150"];

let XRAY_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_scene;
    layout(set = 2, binding = 1) uniform sampler2D u_hero;
    layout(set = 2, binding = 2) uniform sampler2D u_fg;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctrl;   // time, silhouette_on, 0, 0
    };

    void main() {
        float t = u_ctrl.x;
        bool xray_on = u_ctrl.y > 0.5;

        vec3 col = texture(u_scene, uv).rgb;
        vec2 p = uv * vec2(160.0, 100.0);

        // 1. Moody Torchlight dungeon lighting: cool blue-slate shadows + warm flickering pillar lanterns.
        vec2 lamp1 = vec2(37.5, 17.5);
        vec2 lamp2 = vec2(125.5, 17.5);
        float flk1 = 1.0 + 0.06 * sin(t * 17.0 + 1.1) + 0.04 * sin(t * 29.0 + 0.4);
        float flk2 = 1.0 + 0.06 * sin(t * 19.0 + 4.3) + 0.04 * sin(t * 31.0 + 2.1);

        float d1 = length((p - lamp1) * vec2(1.0, 1.12));
        float d2 = length((p - lamp2) * vec2(1.0, 1.12));
        float pool1 = exp(-d1 * d1 / (780.0 * flk1));
        float pool2 = exp(-d2 * d2 / (780.0 * flk2));
        float core1 = exp(-d1 * d1 / (26.0 * flk1));
        float core2 = exp(-d2 * d2 / (26.0 * flk2));

        // Ambient dungeon mood grade + warm golden torchlight illumination.
        vec3 amb = vec3(0.66, 0.72, 0.88);
        vec3 torch_tint = vec3(1.18, 0.84, 0.50);
        float light_pool = clamp(pool1 + pool2, 0.0, 1.35);
        col = col * (amb + torch_tint * light_pool * 0.58);
        // Additive incandescent lantern flame halos.
        col += vec3(1.00, 0.62, 0.24) * (pool1 + pool2) * 0.16;
        col += vec3(1.00, 0.90, 0.62) * (core1 + core2) * 0.55;

        // Subtle atmospheric dungeon corner vignette.
        vec2 vd = (uv - vec2(0.5, 0.52)) * vec2(1.55, 1.45);
        col *= 1.0 - 0.30 * clamp(dot(vd, vd), 0.0, 1.0);

        // 2. Electric cyan-blue rim-lit X-ray silhouette where the explorer is behind stone or wood.
        if (xray_on) {
            float hero_a = texture(u_hero, uv).a;
            float fg_a = texture(u_fg, uv).a;
            float fg_mask = smoothstep(0.18, 0.58, fg_a);
            float hero_mask = smoothstep(0.18, 0.58, hero_a);
            float occluded = hero_mask * fg_mask;

            // Multi-radius 8-tap sampling at crisp 960 x 600 pixel scale for razor-sharp rim & glow.
            vec2 px = vec2(1.0 / 960.0, 1.0 / 600.0);
            float min_inner = 1.0;
            float max_outer = 0.0;
            float halo_sum = 0.0;
            for (int k = 0; k < 8; k++) {
                float a = float(k) * 0.78539816;
                vec2 dir = vec2(cos(a), sin(a));
                float a_in = texture(u_hero, clamp(uv + dir * px * 2.8, vec2(0.001), vec2(0.999))).a;
                float a_mid = texture(u_hero, clamp(uv + dir * px * 5.2, vec2(0.001), vec2(0.999))).a;
                float a_out = texture(u_hero, clamp(uv + dir * px * 9.0, vec2(0.001), vec2(0.999))).a;
                min_inner = min(min_inner, a_in);
                max_outer = max(max_outer, a_mid);
                halo_sum += a_mid * 0.6 + a_out * 0.4;
            }
            halo_sum /= 8.0;

            // Outer soft electric cyan aura bleeding lightly onto the occluding stone.
            float outer_glow = max(0.0, halo_sum - hero_mask * 0.7) * fg_mask;
            col += vec3(0.08, 0.62, 1.00) * outer_glow * 0.65;

            if (occluded > 0.005) {
                // Crisp Fresnel-style glowing cyan-white outline right along the hero's silhouette edge.
                float rim = clamp((1.0 - smoothstep(0.20, 0.75, min_inner)) * 1.15, 0.0, 1.0);
                // Subtle animated holographic X-ray scanline shimmer across the interior silhouette.
                float scan = 0.88 + 0.12 * sin(gl_FragCoord.y * 0.65 - t * 6.5);
                float pulse = 0.92 + 0.08 * sin(t * 4.2);

                vec3 core_cyan = vec3(0.14, 0.66, 1.00) * scan * pulse;
                vec3 rim_cyan = vec3(0.76, 0.97, 1.00) * (1.05 + 0.12 * pulse);

                // Translucent core lets faint stone texture read beneath while rim pops vividly!
                vec3 xray_fill = mix(col * 0.48 + core_cyan * 0.72, rim_cyan, rim);
                float blend_a = clamp(occluded * mix(0.76, 0.98, rim), 0.0, 1.0);
                col = mix(col, xray_fill, blend_a);
            }
            // Faint crisp exterior edge kiss right outside the silhouette on stone.
            float outer_rim = clamp(max_outer - hero_mask, 0.0, 1.0) * fg_mask;
            col += vec3(0.28, 0.84, 1.00) * outer_rim * 0.35;
        }

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers { u_ctrl: float4 }

var effect = gfx::Pipeline { 0 };
var scene_tex = gfx::Texture { 0 };
var hero_tex = gfx::Texture { 0 };
var fg_tex = gfx::Texture { 0 };
var linear_smp = gfx::Sampler { 0 };
var built = false;

fn is_pillar(b: Wall) -> bool { b.w < 20.0 && !b.crate }

fn hash(n: f64) -> f64 {
    let s = sin(n * 127.1 + 311.7) * 43758.5453;
    return s - floor(s);
}

fn draw_archway_recess() {
    // Ornate carved stone dungeon archway built into the center of the back wall.
    let cx = 80.0;
    rect(cx - 16.0, 3.0, 32.0, 17.0, "#3a2e25");
    ell(cx, 12.0, 12.5, 9.0, "#121524");
    rect(cx - 12.5, 11.0, 25.0, 9.0, "#121524");
    // Recessed stone arch voussoirs & iron dungeon portcullis bars.
    arc_stroke(cx, 12.0, 13.5, PI, 2.0 * PI, "#c8ae88", 1.8);
    arc_stroke(cx, 12.0, 12.4, PI, 2.0 * PI, "#5a4636", 0.7);
    for i in 5 {
        let bx = cx - 9.0 + i * 4.5;
        rect(bx - 0.45, 4.5, 0.9, 15.5, "#2b3244");
    }
    rect(cx - 12.0, 11.5, 24.0, 0.9, "#2b3244");
    rect(cx - 12.0, 16.0, 24.0, 0.9, "#2b3244");
}

fn draw_wall(b: Wall, shadow: bool) {
    let top = b.base - b.tall;
    if shadow {
        opacity(0.48);
        quad(b.x, b.base, b.x + b.w, b.base, b.x + b.w + 9.0, b.base + 5.5, b.x + 9.0, b.base + 5.5, "#050712");
        opacity(1.0);
    }
    if b.crate {
        draw_prop("crate", b.x, top, b.w, b.tall);
        opacity(0.28);
        rect(b.x, top, b.w, b.tall, "#180f20");
        opacity(1.0);
        rect(b.x + 0.8, top - 6.0, b.w - 1.6, 6.0, "#a87c45");
        rect(b.x + 0.8, top - 1.0, b.w - 1.6, 1.0, "#dab378");
        return;
    }

    // Sandstone brick courses, staggered half a brick every row.
    rect(b.x, top, b.w, b.tall, "#4a382c");
    for row in ceil(b.tall / 5.0) as i64 {
        let y = top + 5.0 * row;
        for col in (b.w / 10.0) as i64 + 2 {
            let start = b.x + 10.0 * col - 5.0 * (row % 2);
            let left = max(b.x, start);
            let right = min(b.x + b.w, start + 10.0);
            if right - left > 1.0 {
                let bh = min(4.1, b.base - y - 0.9);
                if bh > 0.2 {
                    rect(left + 0.8, y + 0.8, right - left - 0.8, bh, BRICKS[(hash(b.x + row * 13.0 + col * 7.0) * 4.0) as i64]);
                    rect(left + 0.8, y + 0.8, right - left - 0.8, 0.8, "#ccae8c");
                }
            }
        }
    }

    // Back wall carries the central dungeon archway recess.
    if b.w > 100.0 && shadow {
        draw_archway_recess();
    }

    // Base darkening toward the floor, carved stone capital top slab & creeping dungeon moss.
    opacity(0.38);
    rect(b.x, b.base - 6.0, b.w, 6.0, "#140e1c");
    opacity(1.0);
    if is_pillar(b) {
        // Carved overhanging pillar plinth & stone capital trim.
        rect(b.x - 1.2, b.base - 2.2, b.w + 2.4, 2.2, "#8f7559");
        rect(b.x - 1.4, top - 6.8, b.w + 2.8, 6.8, "#d9c29e");
        rect(b.x - 1.4, top - 1.2, b.w + 2.8, 1.2, "#f5e7c8");
    } else {
        rect(b.x, top - 6.0, b.w, 6.0, "#d6bf9a");
        rect(b.x, top - 1.0, b.w, 1.0, "#f2e3c2");
    }

    for k in (b.w / 9.0) as i64 {
        let mx = b.x + 9.0 * k + 5.5 * hash(b.x + k);
        rect(mx, top - 5.8 + 2.8 * hash(k + b.base), 3.0 + 3.0 * hash(k * 3.3), 1.8, "#638f3d");
    }
    if is_pillar(b) {
        draw_prop("lantern", b.x + b.w / 2.0 - 3.2, top - 15.5, 6.4, 11.4);
    }
}

// Deterministic patrol behind the pillars & broken wall, then back along the front row behind the crate.
fn route(s: f64) -> f64[3] {
    let corners = [[18.0, 50.0], [142.0, 50.0], [142.0, 82.0], [18.0, 82.0]];
    var d = s % 312.0;
    for i in 4 {
        let a = corners[i];
        let b = corners[(i + 1) % 4];
        let length = abs(b[0] - a[0]) + abs(b[1] - a[1]);
        if d < length {
            let u = d / length;
            let facing = if i < 2 { 1.0 } else { -1.0 };
            return [mix_value(a[0], b[0], u), mix_value(a[1], b[1], u), facing];
        }
        d -= length;
    }
    return [18.0, 50.0, 1.0];
}

export "xray-silhouette" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(XRAY_FS);
        scene_tex = gfx::texture2d(960, 600);
        hero_tex = gfx::texture2d(960, 600);
        fg_tex = gfx::texture2d(960, 600);
        linear_smp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }

    let p = route(time * SPEED);
    let hx = p[0];
    let hy = p[1];
    let flip = p[2] < 0.0;
    let frame = walk(time * 0.9);
    let show_xray = if toggle("silhouette") { 1.0 } else { 0.0 };

    // Pass 1: full depth-sorted dungeon scene at 960 x 600.
    buffer_start(960, 600, 6);
    artwork("slate");
    opacity(0.36);
    rect(0, 0, 160, 100, "#090d1f");
    opacity(1.0);
    for b in WALLS { if b.base <= hy { draw_wall(b, true); } }
    opacity(0.45);
    ell(hx, hy + 0.5, 6.8, 2.2, "#060814");
    opacity(1.0);
    actor(hx, hy, frame, 2.0, "base", "rogue", flip);
    for b in WALLS { if b.base > hy { draw_wall(b, true); } }
    buffer_end();
    gpu_upload_buffer(scene_tex.id);

    // Pass 2: hero mask alone at 960 x 600.
    buffer_start(960, 600, 6);
    actor(hx, hy, frame, 2.0, "base", "rogue", flip);
    buffer_end();
    gpu_upload_buffer(hero_tex.id);

    // Pass 3: foreground occluder pillars/walls/crates alone at 960 x 600.
    buffer_start(960, 600, 6);
    for b in WALLS { if b.base > hy { draw_wall(b, false); } }
    buffer_end();
    gpu_upload_buffer(fg_tex.id);

    // Pass 4: 960 x 600 GPU Torchlight lighting + electric cyan-blue rim-lit X-ray silhouette!
    let pack = Numbers { float4 { time as f32, show_xray, 0.0, 0.0 } };
    gfx::begin_screen(float4 { 0.04, 0.05, 0.09, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, scene_tex, linear_smp);
    gfx::bind_texture(gfx::FRAGMENT, 1, hero_tex, linear_smp);
    gfx::bind_texture(gfx::FRAGMENT, 2, fg_tex, linear_smp);
    gfx::uniforms(gfx::FRAGMENT, 0, pack);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
