namespace dither_fade_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Super Mario Odyssey-style screen-door Bayer dither fade rendered at 960x600 on the GPU.
// Sunlit botanical conservatory (`hall`) + running explorer + ornate foreground cast-iron
// & stone pillar wrapped in spiraling ivy and blossoms, rendered at full 960x600 via
// buffer_start(960, 600, 6) + gpu_upload_buffer and composited with a crisp HD Bayer screen-door pass.

let PILLAR_X = 80.0;

var last_x = 80.0;
var facing_left = false;

let DITHER_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctl;   // time, alpha, dither_on, walker_x
    };
    layout(set = 2, binding = 0) uniform sampler2D s_bg;
    layout(set = 2, binding = 1) uniform sampler2D s_fg;

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    // Crisp 4x4 ordered Bayer threshold (0.5/16 .. 15.5/16) in GLSL ES 3.00.
    float bayer4(vec2 cell) {
        int x = int(mod(floor(cell.x), 4.0));
        int y = int(mod(floor(cell.y), 4.0));
        int b0 = (x & 1) ^ (y & 1);
        int b1 = (y & 1);
        int b2 = ((x >> 1) & 1) ^ ((y >> 1) & 1);
        int b3 = ((y >> 1) & 1);
        int rank = (b0 << 3) | (b1 << 2) | (b2 << 1) | b3;
        return (float(rank) + 0.5) / 16.0;
    }

    void main() {
        float t = u_ctl.x;
        float alpha = u_ctl.y;
        bool dither_on = u_ctl.z > 0.5;

        vec2 p = uv * vec2(160.0, 100.0);
        vec4 bg = texture(s_bg, uv);
        vec3 col = bg.rgb;

        // Lush sunlit conservatory sunbeams streaming diagonally through glass panes.
        float beam1 = exp(-pow((p.x - 42.0 - p.y * 0.42) / 16.0, 2.0));
        float beam2 = exp(-pow((p.x - 102.0 - p.y * 0.42) / 19.0, 2.0));
        float sun_ray = (beam1 * 0.72 + beam2 * 0.55) * smoothstep(98.0, 12.0, p.y);
        col += vec3(0.24, 0.20, 0.11) * sun_ray * 0.48;

        // Floating golden sunlit pollen motes in the conservatory air.
        vec2 mp = p + vec2(-t * 1.2, -t * 0.55);
        vec2 mc = floor(mp / 14.0);
        vec2 ml = fract(mp / 14.0) * 14.0;
        float mh = hash12(mc + 23.7);
        if (mh > 0.56) {
            vec2 ctr = vec2(hash12(mc + 4.1), hash12(mc + 11.9)) * 10.0 + 2.0;
            ctr += vec2(sin(t * 1.1 + mh * 19.0), cos(t * 0.9 + mh * 13.0)) * 1.1;
            float dm = length(ml - ctr);
            float mote = smoothstep(0.45, 0.08, dm) * (0.5 + 0.5 * sin(t * 2.6 + mh * 24.0));
            col += vec3(1.0, 0.95, 0.72) * mote * (0.12 + 0.40 * sun_ray);
        }

        if (dither_on) {
            // Sample the solid 960x600 foreground pillar + ivy layer and apply crisp HD
            // screen-door Bayer dithering (2x2 physical pixel cells = 480x300 crisp stipple).
            vec4 fg = texture(s_fg, uv);
            if (fg.a > 0.08) {
                float threshold = bayer4(floor(gl_FragCoord.xy * 0.5));
                if (threshold < alpha) {
                    // Keep the solid pillar pixel cleanly (no overlapping-part transparency bleed!).
                    vec3 p_col = fg.rgb;
                    // Subtle warm conservatory sunlight catch on the left edge of the solid pillar.
                    float rim = smoothstep(82.0, 62.0, p.x) * 0.08 * sun_ray;
                    p_col += vec3(0.32, 0.27, 0.14) * rim;
                    col = mix(col, p_col, fg.a);
                }
            }
        }

        // Gentle warm Mario Odyssey sunlight vignette & anti-banding dither.
        vec2 vp = (p - vec2(80.0, 50.0)) / vec2(106.0, 74.0);
        float vig = clamp(1.04 - 0.16 * dot(vp, vp), 0.76, 1.0);
        col *= vig;
        col += (hash12(gl_FragCoord.xy + 9.3) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_ctl: float4,
}

var effect = gfx::Pipeline { 0 };
var bg_tex = gfx::Texture { 0 };
var fg_tex = gfx::Texture { 0 };
var samp = gfx::Sampler { 0 };
var built = false;

// Ornate sunlit conservatory cast-iron & carved stone pillar wrapped in spiraling ivy and flowers.
// Built from separate overlapping architectural parts so switching off `dither` clearly exposes
// the classic per-part alpha-overlap sorting artifacts!
fn draw_pillar(time: f64) {
    let x = PILLAR_X;
    // Main fluted botanical cast-iron shaft.
    rect(x - 13.0, 0.0, 26.0, 100.0, "#2c5540");
    rect(x - 13.0, 0.0, 11.0, 100.0, "#3f7454");
    rect(x - 10.5, 0.0, 3.2, 100.0, "#63a674");
    rect(x - 9.0, 0.0, 1.2, 100.0, "#8ad096");
    rect(x + 4.5, 0.0, 8.5, 100.0, "#1d3a2b");
    rect(x + 9.5, 0.0, 3.5, 100.0, "#13281d");
    // Classical vertical recessed flutes.
    for k in 4 {
        let fx = x - 6.0 + 4.8 * k;
        rect(fx, 25.0, 1.4, 62.0, "#1a3527");
        rect(fx + 1.4, 25.0, 0.7, 62.0, "#518d64");
    }
    // Decorative brass collar bands.
    rect(x - 14.0, 26.5, 28.0, 2.2, "#c9a452");
    rect(x - 14.0, 26.5, 16.0, 0.9, "#f0d484");
    rect(x - 14.2, 83.5, 28.4, 2.4, "#c9a452");
    rect(x - 14.2, 83.5, 16.0, 0.9, "#f0d484");

    // Flared ornate carved capital.
    quad(x - 13.0, 26.5, x + 13.0, 26.5, x + 20.5, 11.0, x - 20.5, 11.0, "#2c5540");
    quad(x - 13.0, 26.5, x - 1.0, 26.5, x - 2.0, 11.0, x - 20.5, 11.0, "#3d7051");
    for k in 5 {
        let lx = x - 16.0 + 8.0 * k;
        ell(lx, 17.5, 3.4, 6.2, "#4f8a5e");
        ell(lx - 1.0, 15.5, 1.3, 3.8, "#7ec48c");
    }
    rect(x - 21.5, 7.0, 43.0, 4.8, "#3f7454");
    rect(x - 21.5, 7.0, 43.0, 1.3, "#8ad096");
    rect(x - 23.5, 1.5, 47.0, 5.5, "#1d3a2b");
    rect(x - 23.5, 1.5, 26.0, 1.4, "#3f7454");

    // Molded stone & marble pedestal plinth.
    ell(x, 86.5, 16.5, 3.5, "#3f7454");
    ell(x - 2.0, 86.0, 11.0, 2.0, "#63a674");
    rect(x - 18.5, 88.5, 37.0, 11.5, "#c8b28a");
    rect(x - 18.5, 88.5, 37.0, 2.2, "#f3e2be");
    rect(x + 7.5, 90.7, 11.0, 9.3, "#a48d67");
    rect(x - 16.0, 93.0, 20.0, 4.5, "#d8c39b");

    // Woody spiraling vine stem winding up the shaft.
    for i in 19 {
        let y0 = 20.0 + i * 3.6;
        let y1 = y0 + 3.8;
        let x0 = x + 14.5 * sin(i * 0.9 + 0.4);
        let x1 = x + 14.5 * sin((i + 1) * 0.9 + 0.4);
        line_w(x0, y0, x1, y1, "#3b592c", 1.5);
    }

    // Lush swaying ivy leaves and conservatory blossoms spiraling around the pillar.
    for i in 20 {
        let y = 20.0 + i * 3.5;
        let lx = x + 15.8 * sin(i * 0.9 + 0.4);
        let sway = 0.65 * sin(time * 1.4 + i * 0.8);
        save();
        translate(lx + sway, y);
        rotate(0.62 * cos(i * 0.9 + 0.4) + 0.28 + 0.06 * sin(time * 1.6 + i));
        ell(0.0, 0.0, 5.8, 2.8, if i % 3 == 0 { "#8ec95e" } else { "#4f943c" });
        ell(-1.0, -0.7, 3.4, 1.2, "#bde88e");
        line(-4.5, 0.0, 4.5, 0.0, "#3b6e2c");
        restore();
        if i % 4 == 1 {
            let fx = lx + sway + 2.8;
            let fy = y + 1.8;
            let petal = if i % 8 == 1 { "#ffd447" } else { "#ff7aa2" };
            ell(fx, fy, 2.0, 2.0, petal);
            ell(fx - 0.4, fy - 0.4, 0.8, 0.8, "#fff6d6");
        }
    }
}

export "dither-fade" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(DITHER_FS);
        bg_tex = gfx::texture2d(960, 600);
        fg_tex = gfx::texture2d(960, 600);
        samp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }

    let dither = toggle("dither");

    // Walk the explorer across the sunlit conservatory behind the pillar.
    let walker = 18.0 + (px / 160.0) * 124.0;
    if hover {
        if abs(walker - last_x) > 0.05 { facing_left = walker < last_x; }
    } else {
        facing_left = sin(time * 0.7) > 0.0;
    }
    let moving = !hover || abs(walker - last_x) > 0.05;
    last_x = walker;

    // Smooth occlusion fade: down to 20% opacity when the pillar directly covers the player.
    let cover = clamp((27.0 - abs(walker - PILLAR_X)) / 19.0, 0.0, 1.0);
    let alpha = 1.0 - 0.8 * cover * cover * (3.0 - 2.0 * cover);

    // Pass 1: Render sunlit conservatory + explorer at crisp 960x600.
    // When `dither` is OFF, blend the pillar per-part with real transparency to show overlap artifacts.
    buffer_start(960, 600, 6);
    artwork("hall");
    opacity(0.32);
    ell(walker, 83.2, 9.2, 2.2, "#3a2516");
    opacity(1.0);
    actor(walker, 83.0, if moving { walk(time) } else { STAND }, 2.2, "base", "courier-tail", facing_left);
    if !dither {
        opacity(alpha);
        draw_pillar(time);
        opacity(1.0);
    }
    buffer_end();
    gpu_upload_buffer(bg_tex.id);

    // Pass 2: When `dither` is ON, render the solid pillar + ivy at 960x600 for GPU Bayer dithering.
    if dither {
        buffer_start(960, 600, 6);
        draw_pillar(time);
        buffer_end();
        gpu_upload_buffer(fg_tex.id);
    }

    let pack = Numbers {
        float4 { time as f32, alpha as f32, if dither { 1.0 } else { 0.0 }, walker as f32 },
    };

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, bg_tex, samp);
    gfx::bind_texture(gfx::FRAGMENT, 1, fg_tex, samp);
    gfx::uniforms(gfx::FRAGMENT, 0, pack);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
