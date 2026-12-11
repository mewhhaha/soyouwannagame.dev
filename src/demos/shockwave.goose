namespace shockwave_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let SHOCKWAVE_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D t_scene;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctl;   // x: strength (0..8), y: width (2..20), z: radius, w: fade (0..1)
        vec4 u_blast; // x: bx (0..160), y: by (0..100), z: flash (0..1), w: norm_t (0..1)
    };

    // Smooth quartic bell: 1 at the wavefront crest, 0 one ring width either side.
    float ring_profile(float u) {
        float a = abs(u);
        if (a >= 1.0) return 0.0;
        float s = 1.0 - a * a;
        return s * s;
    }

    void main() {
        float strength = max(0.0, u_ctl.x);
        float width = max(1.0, u_ctl.y);
        float radius = u_ctl.z;
        float fade = clamp(u_ctl.w, 0.0, 1.0);
        vec2 center = u_blast.xy;
        float flash = clamp(u_blast.z, 0.0, 1.0);
        float norm_t = clamp(u_blast.w, 0.0, 1.0);

        // Aspect-correct stage coordinates (160 x 100) so shockwaves stay circular.
        vec2 p = uv * vec2(160.0, 100.0);
        vec2 delta = p - center;
        float dist = max(length(delta), 0.001);
        vec2 dir = delta / dist;

        // Primary pressure wavefront + softer trailing ripple wake behind the main blast.
        float centre_taper = min(1.0, dist / 5.5);
        float main_wave = ring_profile((dist - radius) / width);
        float wake_wave = ring_profile((dist - (radius - width * 1.08)) / (width * 0.72)) * 0.30;
        float push = strength * fade * (main_wave - wake_wave * 0.65) * centre_taper;

        // Convert displacement from stage units to normalized UV offsets.
        vec2 shift_uv = (dir * push) / vec2(160.0, 100.0);

        // Prismatic RGB dispersion along the refractive shockfront (red bends furthest, blue least).
        vec2 uv_r = clamp(uv - shift_uv * 1.24, vec2(0.001), vec2(0.999));
        vec2 uv_g = clamp(uv - shift_uv,        vec2(0.001), vec2(0.999));
        vec2 uv_b = clamp(uv - shift_uv * 0.76, vec2(0.001), vec2(0.999));

        vec3 col = vec3(
            texture(t_scene, uv_r).r,
            texture(t_scene, uv_g).g,
            texture(t_scene, uv_b).b
        );

        // Bright specular highlight along the compressed leading crest + subtle shadow trough behind it.
        float lead_rim = ring_profile((dist - (radius + 0.42 * width)) / (0.26 * width + 0.8));
        float trough = ring_profile((dist - (radius - 0.35 * width)) / (0.36 * width + 0.9));
        float strength_n = clamp(strength / 4.0, 0.0, 2.0);
        float spec = lead_rim * fade * strength_n;
        float shade = trough * fade * strength_n * 0.14;

        col *= 1.0 - shade + 0.22 * flash;
        col += vec3(0.92, 0.96, 1.0) * spec * 0.34;
        col += vec3(1.0, 0.95, 0.85) * lead_rim * lead_rim * fade * strength_n * 0.18;

        // Warm explosive core flash + crisp expanding ignition spark ring at detonation.
        float core_glow = flash * exp(-(dist * dist) / 130.0);
        float hot_r = 2.0 + norm_t * 42.0;
        float hot_ring = exp(-((dist - hot_r) * (dist - hot_r)) / 5.5) * flash;
        col += vec3(1.0, 0.88, 0.65) * core_glow * 1.15;
        col += vec3(1.0, 0.94, 0.78) * hot_ring * 0.65;

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers { u_ctl: float4, u_blast: float4 }

var effect = gfx::Pipeline { 0 };
var scene_tex = gfx::Texture { 0 };
var samp = gfx::Sampler { 0 };
var built = false;
var scene_uploads = 0;

let EVERY = 2.2;
let LIFE = 2.0;
let REACH = 115.0;

let SPOTS = [[100.0, 74.0], [44.0, 80.0], [76.0, 64.0]];

struct Blast { start: f64 = -99, x: f64 = 0, y: f64 = 0 }
var current = Blast {};
var pointing = false;

fn blast_at(time: f64, px: f64, py: f64, hover: bool) -> Blast {
    if !hover {
        let k = floor(time / EVERY);
        let spot = SPOTS[(k as i64) % 3];
        current = Blast { k * EVERY, spot[0], spot[1] };
    } else if !pointing || time < current.start || time - current.start >= EVERY {
        current = Blast { time, px, py };
    }
    pointing = hover;
    return current;
}

fn paint_scene() {
    buffer_start(960, 600, 6);
    draw_image("bg/afterglow.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.2)");
    draw_prop("fir", 112, 22, 40, 58);
    draw_prop("fir", 134, 34, 30, 44);
    draw_prop("lantern", 20, 62, 9, 18);
    actor(70, 88, STAND, 2);
    buffer_end();
    gpu_upload_buffer(scene_tex.id);
}

export "shockwave" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(SHOCKWAVE_FS);
        scene_tex = gfx::texture2d(960, 600);
        samp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    if scene_uploads < 2 {
        paint_scene();
        scene_uploads += 1;
    }

    let strength = clamp(number_control("strength", 4.0), 0.0, 8.0);
    let width = clamp(number_control("width", 8.0), 2.0, 20.0);
    let b = blast_at(time, px, py, hover);
    let t = clamp((time - b.start) / LIFE, 0.0, 1.0);
    let fade = max(0.0, 1.0 - t);
    let radius = REACH * (1.0 - pow(fade, 1.55));
    let flash = max(0.0, 1.0 - t * 6.0);

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, scene_tex, samp);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { strength as f32, width as f32, radius as f32, fade as f32 },
        float4 { b.x as f32, b.y as f32, flash as f32, t as f32 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
