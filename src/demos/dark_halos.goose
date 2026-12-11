namespace dark_halos_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let HALO_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D t_bg;
    layout(set = 2, binding = 1) uniform sampler2D t_star;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctl;   // x: premultiplied (0/1), y: light_bg (0/1), z: time, w: 0
        vec4 u_star;  // x: cx, y: cy, z: cos(spin)/size, w: sin(spin)/size
        vec4 u_loupe; // x: sx, y: sy (src box top-left in stage coords), z: box_size (12.0), w: 0
    };

    vec3 sample_backdrop(vec2 stage_p, bool bright) {
        vec2 bg_uv = clamp(stage_p / vec2(160.0, 100.0), vec2(0.001), vec2(0.999));
        vec3 rgb = texture(t_bg, bg_uv).rgb;
        if (bright) {
            return mix(rgb, vec3(0.94, 0.96, 1.0), 0.34);
        }
        return rgb * vec3(0.16, 0.20, 0.38) + vec3(0.016, 0.024, 0.055);
    }

    // Composite the GPU hardware-bilinearly-filtered 40x40 star over the backdrop.
    // Straight alpha filters gold texels against transparent black (0,0,0,0), then multiplies by alpha
    // a second time -> dark grey halo! Premultiplied alpha stores (RGB*A, A) before filtering -> spotless edge!
    vec3 composite_star(vec2 stage_p, bool premul, bool bright, bool show_grid) {
        vec3 bg = sample_backdrop(stage_p, bright);
        vec2 d = stage_p - u_star.xy;
        float cs = u_star.z;
        float sn = u_star.w;
        vec2 texel = vec2(20.0 + d.x * cs + d.y * sn, 20.0 - d.x * sn + d.y * cs);
        vec2 suv = texel / 40.0;

        vec4 s = vec4(0.0);
        if (suv.x >= 0.0 && suv.x <= 1.0 && suv.y >= 0.0 && suv.y <= 1.0) {
            s = texture(t_star, suv);
        }

        vec3 star_rgb = premul ? s.rgb : s.rgb * s.a;
        vec3 out_col = star_rgb + bg * (1.0 - s.a);

        // Subtle texel grid inside the magnifying loupe so edge blending across pixels is crystal clear.
        if (show_grid && suv.x >= 0.0 && suv.x <= 1.0 && suv.y >= 0.0 && suv.y <= 1.0) {
            vec2 tf = abs(fract(texel) - 0.5);
            float grid_line = smoothstep(0.45, 0.495, max(tf.x, tf.y));
            vec3 grid_tint = bright ? vec3(0.25, 0.32, 0.45) : vec3(0.75, 0.85, 1.0);
            out_col = mix(out_col, grid_tint, grid_line * 0.16);
        }
        return out_col;
    }

    void main() {
        bool premul = u_ctl.x > 0.5;
        bool bright = u_ctl.y > 0.5;
        vec2 p = uv * vec2(160.0, 100.0);

        // Main scenic scene with spinning golden star.
        vec3 col = composite_star(p, premul, bright, false);

        // Subtle golden radiance around the star core (kept outside the edge halo comparison).
        vec2 sd = p - u_star.xy;
        float aura = exp(-dot(sd, sd) / 720.0) * (bright ? 0.07 : 0.18);
        col += vec3(1.0, 0.86, 0.42) * aura;

        // Razor-sharp 4.2x magnifying loupe inset in the top-left corner: [5..55, 5..55].
        vec2 lp_lo = vec2(5.0, 5.0);
        vec2 lp_sz = vec2(50.0, 50.0);
        vec2 lp_hi = lp_lo + lp_sz;

        // Soft drop shadow behind the loupe card.
        vec2 sh_d = max(abs(p - (lp_lo + lp_sz * 0.5 + vec2(1.0, 1.3))) - lp_sz * 0.5, 0.0);
        float shadow = exp(-dot(sh_d, sh_d) * 0.55) * 0.42;
        col *= 1.0 - shadow;

        if (p.x >= lp_lo.x && p.x <= lp_hi.x && p.y >= lp_lo.y && p.y <= lp_hi.y) {
            vec2 rel = (p - lp_lo) / lp_sz;
            vec2 src_p = u_loupe.xy + rel * u_loupe.z;
            col = composite_star(src_p, premul, bright, true);

            // Crisp dark-then-white frame rim around the loupe.
            float edge_px = min(min(p.x - lp_lo.x, lp_hi.x - p.x), min(p.y - lp_lo.y, lp_hi.y - p.y)) * 6.0;
            col = mix(vec3(0.06, 0.08, 0.14), col, smoothstep(1.8, 3.2, edge_px));
            col = mix(vec3(0.96, 0.97, 1.0), col, smoothstep(1.0, 1.8, edge_px));
        }

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers { u_ctl: float4, u_star: float4, u_loupe: float4 }

let SIZE = 40;
let MID = 20.0;

var effect = gfx::Pipeline { 0 };
var valley_tex = gfx::Texture { 0 };
var star_straight_tex = gfx::Texture { 0 };
var star_premul_tex = gfx::Texture { 0 };
var samp = gfx::Sampler { 0 };
var built = false;
var valley_loaded = false;

var straight_bytes: u8[6400] = [0; 6400];
var premul_bytes: u8[6400] = [0; 6400];

// Signed distance from (x, y) to a five-pointed star centred on the 40x40 texture (negative inside).
fn star_distance(x: f64, y: f64) -> f64 {
    var inside = false;
    var nearest = 99.0;
    for k in 10 {
        let a = PI * k / 5.0 - PI / 2.0;
        let b = PI * (k + 1) / 5.0 - PI / 2.0;
        let ra = if k % 2 == 0 { 18.2 } else { 7.5 };
        let rb = if k % 2 == 0 { 7.5 } else { 18.2 };
        let ax = MID + ra * cos(a);
        let ay = MID + ra * sin(a);
        let ex = MID + rb * cos(b) - ax;
        let ey = MID + rb * sin(b) - ay;
        let t = clamp(((x - ax) * ex + (y - ay) * ey) / (ex * ex + ey * ey), 0.0, 1.0);
        nearest = min(nearest, hypot(x - ax - t * ex, y - ay - t * ey));
        if (ay > y) != (ay + ey > y) && x < ax + (y - ay) / ey * ex { inside = !inside; }
    }
    return if inside { -nearest } else { nearest };
}

// Build both 40x40 RGBA8 sprite textures once:
//   - straight_bytes: transparent texels are (0, 0, 0, 0), edge texels store unpremultiplied gold + alpha
//   - premul_bytes:   every texel stores (R*A, G*A, B*A, A) before GPU bilinear filtering
fn build_star_textures() {
    for y in SIZE {
        for x in SIZE {
            let cx = x + 0.5 - MID;
            let cy = y + 0.5 - MID;
            let i = (y * SIZE + x) * 4;
            let alpha = clamp(0.5 - star_distance(x + 0.5, y + 0.5), 0.0, 1.0);
            if alpha <= 0.0 {
                straight_bytes[i] = 0;
                straight_bytes[i + 1] = 0;
                straight_bytes[i + 2] = 0;
                straight_bytes[i + 3] = 0;
                premul_bytes[i] = 0;
                premul_bytes[i + 1] = 0;
                premul_bytes[i + 2] = 0;
                premul_bytes[i + 3] = 0;
                continue;
            }
            let lit = ((atan2(cy, cx) / (PI / 5.0) + 10.5) as i64) % 2 == 0;
            let glow = max(0.0, 1.0 - hypot(cx, cy) / 10.5);
            let r = 1.0;
            let g = mix_value(if lit { 0.94 } else { 0.80 }, 1.0, glow);
            let b = mix_value(if lit { 0.62 } else { 0.36 }, 0.94, glow);

            straight_bytes[i] = clamp(r * 255.0 + 0.5, 0.0, 255.0) as u8;
            straight_bytes[i + 1] = clamp(g * 255.0 + 0.5, 0.0, 255.0) as u8;
            straight_bytes[i + 2] = clamp(b * 255.0 + 0.5, 0.0, 255.0) as u8;
            straight_bytes[i + 3] = clamp(alpha * 255.0 + 0.5, 0.0, 255.0) as u8;

            premul_bytes[i] = clamp(r * alpha * 255.0 + 0.5, 0.0, 255.0) as u8;
            premul_bytes[i + 1] = clamp(g * alpha * 255.0 + 0.5, 0.0, 255.0) as u8;
            premul_bytes[i + 2] = clamp(b * alpha * 255.0 + 0.5, 0.0, 255.0) as u8;
            premul_bytes[i + 3] = clamp(alpha * 255.0 + 0.5, 0.0, 255.0) as u8;
        }
    }
    gfx::update_texture(star_straight_tex, straight_bytes[..]);
    gfx::update_texture(star_premul_tex, premul_bytes[..]);
}

// Track the star's left edge as it spins so the magnifying loupe stays locked onto a clean edge.
fn edge_to_the_left(spin: f64) -> f64 {
    var r = 0.0;
    while r < MID && star_distance(MID - r * cos(spin), MID + r * sin(spin)) < 0.0 { r += 0.25; }
    return r;
}

export "dark-halos" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(HALO_FS);
        valley_tex = gfx::texture2d(480, 300);
        star_straight_tex = gfx::texture2d(SIZE, SIZE);
        star_premul_tex = gfx::texture2d(SIZE, SIZE);
        samp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        build_star_textures();
        built = true;
    }
    if !valley_loaded {
        valley_loaded = gpu_upload_art(valley_tex.id, "valley");
    }

    let premultiplied = toggle("premultiplied");
    let light = toggle("light");

    let cx = 107.0;
    let cy = 46.0 + 2.0 * sin(time * 1.3);
    let size = 1.72 + 0.14 * sin(time * 0.7);
    let spin = time * 0.45;
    let cs = cos(spin) / size;
    let sn = sin(spin) / size;

    let box_sz = 12.0;
    let sx = cx - size * edge_to_the_left(spin) - box_sz * 0.5;
    let sy = cy - box_sz * 0.5;

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, valley_tex, samp);
    gfx::bind_texture(gfx::FRAGMENT, 1, if premultiplied { star_premul_tex } else { star_straight_tex }, samp);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { if premultiplied { 1.0 } else { 0.0 }, if light { 1.0 } else { 0.0 }, time as f32, 0.0 },
        float4 { cx as f32, cy as f32, cs as f32, sn as f32 },
        float4 { sx as f32, sy as f32, box_sz as f32, 0.0 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    // Explorer standing on the valley meadow below the loupe.
    actor(34, 94, STAND, 2, "base", "acrobat");
    if !light {
        opacity(0.7);
        actor(34, 94, STAND, 2, "shade", "acrobat");
        opacity(1.0);
    }

    // Leader lines & source capture reticle connecting the star edge to the loupe.
    line(sx, sy, 55.0, 5.0, "rgba(243,244,255,0.65)");
    line(sx, sy + box_sz, 55.0, 55.0, "rgba(243,244,255,0.65)");
    box(sx, sy, box_sz, box_sz, WHITE);

    // Crisp status label tucked cleanly inside the bottom of the loupe.
    opacity(0.78);
    round_rect(7.0, 46.2, 46.0, 6.8, 1.5, "#0a0c18");
    opacity(1.0);
    if premultiplied {
        label("PREMULTIPLIED", 30.0, 47.9, MOSS, 3.3, 1.0);
    } else {
        label("STRAIGHT ALPHA", 30.0, 47.9, RED, 3.3, 1.0);
    }
}
