namespace battle_transition_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A screen wipe that is just one grey-scale image and one number.
// Every pixel has a value from 0 (dark) to 1 (light) in the gradient image. The wipe has a
// threshold that rises from 0 to 1. A pixel is black once the threshold passes its value.
// So the shape of the gradient decides the order in which the screen goes black, and the
// threshold decides how far along the wipe is. A new look is just a new gradient.

let WIPE_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 2, binding = 0) uniform sampler2D s_bg;
    layout(set = 2, binding = 1) uniform sampler2D s_fg;

    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_wipe;   // x: threshold, y: pattern (0..3), z: block size (1..16), w: show gradient
        vec4 u_meta;   // x: time, y: bg_ready, z: raw_level (0..1), w: unused
    };

    const float TAU = 6.2831853;

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }

    // ---------- the gradient images: 0 goes black first, 1 goes black last ----------
    float gradient_val(vec2 p, int pattern) {
        vec2 c = p - vec2(0.8, 0.5);
        if (pattern == 0) {
            // Iconic Pokémon Swirl / Spiral: black whips inward in 3 sweeping arms toward center.
            float ring = clamp(length(c) / 0.95, 0.0, 1.0);
            float ang = atan(c.y, c.x) / TAU + 0.5;
            float turn = fract(ang * 3.0 + ring * 2.25);
            return clamp(0.62 * (1.0 - ring) + 0.38 * turn, 0.0, 1.0);
        }
        if (pattern == 1) {
            // Iconic Pokémon Horizontal Shutter Bars: alternating slices closing left & right.
            float row = floor(p.y * 10.0);
            float x = p.x / 1.6;
            return 0.02 + 0.96 * (mod(row, 2.0) < 1.0 ? x : 1.0 - x);
        }
        if (pattern == 2) {
            // Iconic Pokémon Diamond / Poké-Tile Grid: crisp staggered diamonds closing over screen.
            float cell_sz = 0.16;
            vec2 cell = floor(p / cell_sz);
            vec2 f = fract(p / cell_sz) - 0.5;
            float radial = clamp(length(c) / 0.98, 0.0, 1.0);
            return clamp(0.68 * (abs(f.x) + abs(f.y)) + 0.20 * (1.0 - radial) + 0.12 * hash(cell), 0.0, 1.0);
        }
        // Pattern 3 — Diagonal Jagged Battle Slash / Iris Sweep.
        float diag = p.x / 1.6 * 0.74 + p.y * 0.26;
        float jag = 0.085 * abs(fract(p.y * 11.0) - 0.5) * 2.0 + 0.05 * hash(floor(p * vec2(30.0, 18.0)));
        return clamp(0.88 * diag + jag, 0.0, 1.0);
    }

    void main() {
        vec2 p = vec2(uv.x * 1.6, uv.y);
        float thresh = u_wipe.x;
        int pat = int(u_wipe.y + 0.5);
        float blk_px = u_wipe.z;
        bool show_grad = u_wipe.w > 0.5;
        bool bg_ok = u_meta.y > 0.5;
        float raw_lv = u_meta.z;

        // Quantize lookup coordinates into crisp pixel blocks when blocks > 1,
        // or keep full razor-sharp 960x600 HD resolution when blocks == 1!
        vec2 q = p;
        if (blk_px > 1.05) {
            // Map 1..16 cleanly onto our 960x600 resolution (blocks=1 sharp, blocks=4 retro crisp, blocks=16 chunky).
            float step_u = (blk_px * 2.2) / 600.0;
            q = (floor(p / step_u) + 0.5) * step_u;
        }
        float val = gradient_val(q, pat);

        // Razor-sharp threshold edge (tiny anti-aliasing ramp only at 1-pixel HD resolution).
        float edge_w = blk_px <= 1.05 ? 0.004 : 0.0005;
        float visible = smoothstep(thresh, thresh + edge_w, val);

        vec3 scene_col;
        if (show_grad) {
            scene_col = vec3(val);
        } else {
            // Painted sunlit Pokémon route background + crisp 960x600 encounter characters layer!
            vec3 bg;
            if (bg_ok) {
                bg = texture(s_bg, uv).rgb;
            } else {
                bg = mix(vec3(0.35, 0.72, 0.96), vec3(0.45, 0.78, 0.36), smoothstep(0.45, 0.65, uv.y));
            }
            vec4 fg = texture(s_fg, uv);
            scene_col = mix(bg, fg.rgb, fg.a);

            // Subtle crisp white pre-battle encounter strobe right as the transition begins!
            float strobe = smoothstep(0.0, 0.025, raw_lv) * (1.0 - smoothstep(0.025, 0.095, raw_lv));
            float pulse = 0.5 + 0.5 * sin(raw_lv * 190.0);
            scene_col = mix(scene_col, vec3(1.0, 0.99, 0.94), strobe * 0.45 * pulse);
        }

        // Crisp glowing high-energy frontier rim right along the advancing black battle wipe!
        vec3 out_col = scene_col * visible;
        if (!show_grad && raw_lv > 0.008 && raw_lv < 0.992) {
            float rim = smoothstep(thresh - 0.004, thresh + 0.012, val) * (1.0 - smoothstep(thresh + 0.012, thresh + 0.036, val));
            out_col += vec3(0.95, 0.98, 1.0) * rim * 0.45;
        }

        color = vec4(clamp(out_col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_wipe: float4,
    u_meta: float4,
}

var effect = gfx::Pipeline { 0 };
var bg_tex = gfx::Texture { 0 };
var fg_tex = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;
var bg_ready = false;

// A travelling scout reacts just before the wipe begins.
fn draw_scout(x: f64, y: f64, time: f64, alert: f64) {
    let ty = y + sin(time * 3.8) * 0.45;
    ell(x, y, 10.1, 2.4, "rgba(36,48,24,0.36)");
    draw_frame("sprites/scout.webp", 0, 0, 1, 1, x - 12, ty - 28, 24, 28);

    if alert > 0.01 {
        let pop = 0.75 + 0.25 * sin(min(1.0, alert * 2.5) * PI * 0.5);
        let bx = x + 1.5;
        let by = ty - 33.0 - 2.2 * alert;
        opacity(clamp(alert, 0.0, 1.0));
        round_rect(bx - 4.8 * pop, by - 5.6 * pop, 9.6 * pop, 10.6 * pop, 2.2, "#ffffff");
        box(bx - 4.8 * pop, by - 5.6 * pop, 9.6 * pop, 10.6 * pop, "#1c1f30");
        tri(bx - 1.5, by + 4.8 * pop, bx + 1.5, by + 4.8 * pop, bx, by + 7.2 * pop, "#ffffff");
        // Bold crimson exclamation mark!
        round_rect(bx - 1.1 * pop, by - 3.8 * pop, 2.2 * pop, 5.2 * pop, 0.7, "#e62e40");
        ell(bx, by + 2.8 * pop, 1.2 * pop, 1.2 * pop, "#e62e40");
        opacity(1);
    }
}

fn draw_wild_creature(x: f64, y: f64, time: f64) {
    let hop = abs(sin(time * 5.2)) * 2.4;
    ell(x, y, 11 - hop, 2.1, "rgba(30,56,24,0.42)");
    draw_frame("sprites/sprout.webp", 0, 0, 1, 1, x - 15, y - 24 - hop, 30, 24, true);
}

// Render the crisp 960x600 encounter actors & tall grass tufts into the offscreen buffer.
fn render_encounter_fg(time: f64, level: f64) {
    buffer_start(960, 600, 6);
    // Alert exclamation bubble pops up right before and during the early wipe!
    let alert = if level < 0.02 { 0.85 } else { clamp(1.0 - level * 2.5, 0.0, 1.0) };
    draw_wild_creature(111.0, 69.0, time);
    draw_scout(46.0, 86.0, time, alert);
    // Subtle sunlit foreground grass blades in lower-right framing the wild encounter.
    let sw = sin(time * 3.1) * 1.2;
    for i in 6 {
        let gx = 122.0 + (i as f64) * 6.4;
        tri(gx - 2.0, 100.0, gx + 2.0, 100.0, gx + sw * 0.8 - 1.2, 87.0 + ((i % 2) as f64) * 3.5, "#1f6e33");
    }
    buffer_end();
    gpu_upload_buffer(fg_tex.id);
}

// The threshold over a 7 second loop: wait, close, stay black, open, wait.
// Phase-shifted so opening a watch page starts mid-swirl rather than on the blackout hold.
fn threshold(time: f64) -> f64 {
    let t = (time + 5.7) % 7.0;
    if t < 0.8 { return 0.0; }
    if t < 3.2 { return (t - 0.8) / 2.4; }
    if t < 4.0 { return 1.0; }
    if t < 6.2 { return 1 - (t - 4.0) / 2.2; }
    return 0.0;
}

export "battle-transition" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(WIPE_FS);
        bg_tex = gfx::texture2d(960, 600);
        fg_tex = gfx::texture2d(960, 600);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    if !bg_ready {
        bg_ready = gpu_upload_art(bg_tex.id, "bg/pokemon-route.webp");
    }

    // Pointing takes over: the left edge is 0, the right edge is 1.
    var level = threshold(time);
    if hover { level = clamp(px / 160, 0.0, 1.0); }
    let show = toggle("gradient");
    let pattern = number_control("pattern", 0);
    let blocks = number_control("blocks", 4);

    if !show {
        render_encounter_fg(time, level);
    }

    let nums = Numbers {
        float4 { (level * 1.004) as f32, pattern as f32, blocks as f32, if show { 1.0 } else { 0.0 } },
        float4 { time as f32, if bg_ready { 1.0 } else { 0.0 }, level as f32, 0.0 },
    };

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, bg_tex, linear);
    gfx::bind_texture(gfx::FRAGMENT, 1, fg_tex, linear);
    gfx::uniforms(gfx::FRAGMENT, 0, nums);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    if show {
        // A crisp bar for the threshold, so the gradient can be read against it.
        opacity(0.8);
        round_rect(38, 92.2, 84, 5.2, 1.6, "#0b0d18");
        opacity(1);
        rect(40, 94, 80, 1.8, "#ffffff33");
        rect(40, 94, 80 * level, 1.8, "#ffe066");
        ell(40 + 80 * level, 94.9, 1.6, 1.6, "#ffffff");
    }
}
