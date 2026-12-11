namespace screen_effects_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// The animated scenic valley is drawn at full 960 x 600 resolution into an offscreen buffer,
// uploaded to the GPU, and passed through a crisp HD WebGL2 post-processing stack.

let GAP = 2.4;   // seconds between boulder impacts

let POST_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_scene;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;   // time, amount, trauma, frame
        vec4 u_shake;  // sx_uv, sy_uv, rot_rad, zoom
        vec4 u_flags;  // aber_on, grain_on, dither_on, vcr_on
    };

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float bayer4(vec2 p) {
        ivec2 c = ivec2(mod(floor(p), 4.0));
        int idx = c.y * 4 + c.x;
        int m = 0;
        if (idx == 0) m = 0;
        else if (idx == 1) m = 8;
        else if (idx == 2) m = 2;
        else if (idx == 3) m = 10;
        else if (idx == 4) m = 12;
        else if (idx == 5) m = 4;
        else if (idx == 6) m = 14;
        else if (idx == 7) m = 6;
        else if (idx == 8) m = 3;
        else if (idx == 9) m = 11;
        else if (idx == 10) m = 1;
        else if (idx == 11) m = 9;
        else if (idx == 12) m = 15;
        else if (idx == 13) m = 7;
        else if (idx == 14) m = 13;
        else m = 5;
        return (float(m) + 0.5) / 16.0;
    }

    vec3 sample_scene(vec2 q) {
        return texture(u_scene, clamp(q, vec2(0.001), vec2(0.999))).rgb;
    }

    void main() {
        float t = u_time.x;
        float amount = u_time.y;
        float trauma = u_time.z;
        float frame = u_time.w;

        bool aber_on = u_flags.x > 0.5;
        bool grain_on = u_flags.y > 0.5;
        bool dither_on = u_flags.z > 0.5;
        bool vcr_on = u_flags.w > 0.5;

        // 1. Camera trauma shake with slight rotational jolt and subtle overscan zoom.
        vec2 p = uv - 0.5;
        float ca = cos(u_shake.z);
        float sa = sin(u_shake.z);
        p = mat2(ca, -sa, sa, ca) * p;
        p /= u_shake.w;
        vec2 base_uv = p + 0.5 - u_shake.xy;

        // 2. VCR tracking band, horizontal row tearing, and gentle tape wow.
        float band = mod(t * 0.24, 1.85) - 0.28;
        float d_band = uv.y - band;
        float band_env = max(0.0, 1.0 - abs(d_band) / 0.085);
        float slide = 0.0;
        float tape_snow = 0.0;

        if (vcr_on && amount > 0.001) {
            float scan_row = floor(uv.y * 150.0);
            float row_n = hash12(vec2(scan_row, frame * 1.7 + 3.0));
            // Rolling tracking bar tears rows horizontally.
            slide += amount * 0.022 * band_env * band_env * (row_n * 2.0 - 0.7);
            // Random horizontal sync glitches across occasional lines.
            float twitch = hash12(vec2(scan_row * 1.37, frame * 2.3 + 9.0));
            if (twitch > 1.0 - 0.028 * amount) {
                float dir = hash12(vec2(scan_row, frame + 17.0)) * 2.0 - 1.0;
                slide += amount * 0.042 * dir;
            }
            // Subtle slow analog tape horizontal drift.
            slide += amount * 0.0028 * sin(uv.y * 34.0 + t * 3.4);
            // Crisp white/grey static snow streaks inside the tracking band.
            float snow_r = hash12(vec2(floor(uv.x * 240.0), scan_row + frame * 13.0));
            tape_snow = band_env * step(1.0 - 0.16 * amount * band_env, snow_r);
        }

        vec2 sample_uv = base_uv - vec2(slide, 0.0);

        // 3. Radial optical chromatic aberration (stronger toward screen edges and on impact).
        vec2 radial = (uv - 0.5) * vec2(1.0, 0.65);
        float split = aber_on ? amount * (0.0045 + 0.022 * trauma) : 0.0;
        vec2 shift = radial * split;

        vec3 col;
        col.r = sample_scene(sample_uv + shift).r;
        col.g = sample_scene(sample_uv).g;
        col.b = sample_scene(sample_uv - shift).b;

        // Subtle secondary spectral softness at high aberration.
        if (aber_on && split > 0.002) {
            col.r = mix(col.r, sample_scene(sample_uv + shift * 1.45).r, 0.25);
            col.b = mix(col.b, sample_scene(sample_uv - shift * 1.45).b, 0.25);
        }

        // 4. VCR chroma smear (YIQ-style colour bleed), crisp scanlines, and tracking haze.
        if (vcr_on && amount > 0.001) {
            float sm = amount * 0.016;
            vec3 lag1 = sample_scene(sample_uv - vec2(sm, 0.0));
            vec3 lag2 = sample_scene(sample_uv - vec2(sm * 2.1, 0.0));
            vec3 chroma_src = mix(lag1, lag2, 0.45);
            float luma = dot(col, vec3(0.299, 0.587, 0.114));
            float lag_luma = dot(chroma_src, vec3(0.299, 0.587, 0.114));
            float bleed_k = clamp(amount * 0.58, 0.0, 0.92);
            // Smear colour difference sideways while keeping sharpness in brightness.
            vec3 smeared = luma + (chroma_src - vec3(lag_luma));
            col = mix(col, smeared, bleed_k);

            // Crisp scanlines at 200-line CRT density.
            float scan = 0.5 + 0.5 * cos(uv.y * 200.0 * 6.2831853);
            float scan_mul = 1.0 - clamp(0.18 * amount, 0.0, 0.42) * scan;
            float haze = max(0.0, 1.0 - abs(d_band) / 0.05) * 0.14 * amount;
            col = col * scan_mul + vec3(haze * 0.95, haze, haze * 1.08);
            col = mix(col, vec3(0.92, 0.95, 1.0), tape_snow * 0.65);
        }

        // 5. Fine animated film grain and smooth optical lens vignette.
        if (grain_on && amount > 0.001) {
            vec2 vd = (uv - 0.5) * vec2(1.9, 1.85);
            float vig = 1.0 - clamp(0.24 * amount * dot(vd, vd), 0.0, 0.82);
            float g1 = hash12(floor(gl_FragCoord.xy / 1.5) + vec2(frame * 17.3, frame * 31.7));
            float g2 = hash12(floor(gl_FragCoord.xy / 1.5) + vec2(frame * 41.1 + 7.0, frame * 11.9));
            float grain = ((g1 + g2) * 0.5 - 0.5) * 0.125 * amount;
            col = col * vig + vec3(grain);
        }

        // 6. Ordered 4x4 Bayer dithering at crisp 2x2 display dot scale.
        if (dither_on && amount > 0.001) {
            float levels = max(6.0, 56.0 - 20.0 * amount - 4.0 * amount * amount);
            float q = levels - 1.0;
            float thresh = bayer4(gl_FragCoord.xy / 2.0);
            col = clamp(col, 0.0, 1.0);
            col = floor(col * q + thresh) / q;
        }

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_time: float4,
    u_shake: float4,
    u_flags: float4,
}

var effect = gfx::Pipeline { 0 };
var scene_tex = gfx::Texture { 0 };
var linear_smp = gfx::Sampler { 0 };
var built = false;

fn hash(x: f64, y: f64) -> f64 {
    let s = sin(x * 127.1 + y * 311.7) * 43758.5453;
    return s - floor(s);
}

fn draw_boulder(bx: f64, by: f64) {
    // Grounded boulder body with faceted stone shading and rim highlight.
    ell(bx, by, 7.6, 7.2, "#242742");
    ell(bx, by - 0.2, 7.0, 6.6, "#494f78");
    ell(bx - 1.4, by - 1.6, 5.2, 4.6, "#676f9e");
    ell(bx - 2.3, by - 2.5, 2.9, 2.2, "#9ea6d6");
    ell(bx - 2.9, by - 3.0, 1.2, 0.9, "#d6dcf7");
    // Subtle dark rock pockets.
    ell(bx + 2.4, by + 1.8, 1.8, 1.3, "#34395c");
    ell(bx - 1.8, by + 2.8, 1.4, 0.9, "#34395c");
}

fn paint_scene(time: f64, px: f64, hover: bool) {
    buffer_start(960, 600, 6);
    draw_image("bg/windmill.webp");

    // Scenic stone/grass platform ledges framing the lush valley.
    ledge(4, 62, 28, 5, "moss");
    ledge(124, 58, 32, 5, "moss");
    ledge(0, 88, 160, 12, "moss");

    // Warm glowing lantern post on the right cliff ledge for aberration & grain bite.
    rect(134, 46, 2, 12, "#2e3148");
    rect(131, 45, 8, 2, "#3f4463");
    radial_glow(135, 49, 14, "#ffd44755", "#ffd44700");
    round_rect(132.5, 47, 5, 5.5, 1.2, "#ffe68a");
    round_rect(133.5, 48, 3, 3.5, 0.8, "#fffaf0");

    // Explorer walking across the valley trail with grounded contact shadow.
    let walker = if hover { clamp(px, 12.0, 148.0) } else { 80.0 + 46.0 * sin(time * 0.5) };
    let facing = if hover { px < 80.0 } else { cos(time * 0.5) < 0.0 };
    opacity(0.38);
    ell(walker, 88.5, 7.2, 2.1, "#0b1022");
    opacity(1.0);
    actor(walker, 88.0, walk(time * 0.75), 2.0, "base", "rogue", facing);

    // Heavy boulder drops every GAP seconds and slams down with dust plumes & debris.
    let t = time % GAP;
    let n = floor(time / GAP);
    let bx = 32.0 + 96.0 * hash(n, 3.0);

    if t < 0.25 {
        let fall = t / 0.25;
        let by = -10.0 + 92.0 * fall * fall;
        opacity(0.15 + 0.35 * fall);
        ell(bx, 88.5, 3.5 + 5.5 * fall, 1.1 + 1.5 * fall, "#0a0d1c");
        opacity(1.0);
        // Subtle vertical motion trail behind the plummeting boulder.
        opacity(0.22 * fall);
        ell(bx, by - 6.0 * fall, 5.6, 8.5, "#9ea6d6");
        opacity(1.0);
        draw_boulder(bx, by);
    } else if t < 0.72 {
        let age = (t - 0.25) / 0.47;
        let ease = 1.0 - (1.0 - age) * (1.0 - age);
        let bounce = if age < 0.25 { -2.4 * sin(age / 0.25 * PI) } else { 0.0 };
        opacity(0.42);
        ell(bx, 88.5, 8.8, 2.5, "#0a0d1c");
        opacity(1.0);
        // Expanding low dust cloud and bright impact flash ring.
        opacity(max(0.0, (1.0 - age) * 0.85));
        ell(bx - 6.0 - 16.0 * ease, 86.5 - 3.0 * ease, 6.0 + 9.0 * ease, 3.2 + 3.6 * ease, "#dfd4bc");
        ell(bx + 6.0 + 16.0 * ease, 86.5 - 3.0 * ease, 6.0 + 9.0 * ease, 3.2 + 3.6 * ease, "#dfd4bc");
        ell(bx, 86.0 - 1.5 * ease, 10.0 + 22.0 * ease, 2.8 + 4.4 * ease, "#e8dfca");
        opacity(max(0.0, (1.0 - age * 1.45)));
        ell(bx, 84.5, 7.0 + 14.0 * ease, 3.2 + 4.5 * ease, "#f7f8ff");
        // Flying rock chips.
        for k in 6 {
            let dir = (k - 2.5) * 0.52;
            let spd = 16.0 + 10.0 * hash(n * 7.0 + k, 5.0);
            let cx = bx + sin(dir) * spd * age;
            let cy = 84.0 - cos(dir) * spd * 0.85 * age + 42.0 * age * age;
            ell(cx, cy, 1.3 * (1.0 - age * 0.5), 1.1 * (1.0 - age * 0.5), "#59608c");
        }
        opacity(1.0);
        draw_boulder(bx, 82.0 + bounce);
    } else {
        opacity(0.42);
        ell(bx, 88.5, 8.4, 2.4, "#0a0d1c");
        opacity(1.0);
        draw_boulder(bx, 82.0);
    }

    // Bright neon sign in the upper left so colour fringes, VCR bleed, and vignette really bite.
    radial_glow(19, 9.5, 18, "#ff2bd655", "#ff2bd600");
    round_rect(5.5, 5.5, 27.0, 8.0, 1.6, "#1a102b");
    round_rect(6.5, 6.5, 25.0, 6.0, 1.2, "#ff2bd6");
    round_rect(7.6, 7.6, 22.8, 3.8, 0.8, "#ffd6f6");
    rect(9.0, 8.8, 5.0, 1.4, "#ffffff");
    rect(16.0, 8.8, 12.5, 1.4, "#74f9ff");

    buffer_end();
    gpu_upload_buffer(scene_tex.id);
}

fn flag(name: const u8[:]) -> f32 {
    return if toggle(name) { 1.0 } else { 0.0 };
}

export "screen-effects" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(POST_FS);
        scene_tex = gfx::texture2d(960, 600);
        linear_smp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }

    let amount = number_control("amount", 0.5);
    let shake_on = toggle("shake");
    let aber_on = flag("aberration");
    let grain_on = flag("grain");
    let dither_on = flag("dither");
    let vcr_on = flag("vcr");

    paint_scene(time, px, hover);

    // Trauma jumps to 1 on impact and decays exponentially; shake and colour split both ride it.
    let since = time % GAP - 0.25;
    let trauma = if since >= 0.0 { exp(-since * 5.0) } else { 0.0 };
    var sx = 0.0;
    var sy = 0.0;
    var rot = 0.0;
    var zoom = 1.0;
    if shake_on && amount > 0.001 {
        let kick = trauma * trauma * amount;
        let tick = floor(time * 42.0);
        sx = kick * 0.044 * (hash(tick, 1.0) * 2.0 - 1.0);
        sy = kick * 0.068 * (hash(tick, 2.0) * 2.0 - 1.0);
        rot = kick * 0.032 * (hash(tick, 4.0) * 2.0 - 1.0);
        zoom = 1.0 + clamp(kick * 0.08, 0.0, 0.16);
    }

    let frame = floor(time * 18.0);
    let pack = Numbers {
        float4 { time as f32, amount as f32, trauma as f32, frame as f32 },
        float4 { sx as f32, sy as f32, rot as f32, zoom as f32 },
        float4 { aber_on, grain_on, dither_on, vcr_on },
    };

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, scene_tex, linear_smp);
    gfx::uniforms(gfx::FRAGMENT, 0, pack);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
