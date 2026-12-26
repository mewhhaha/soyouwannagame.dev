namespace impact_frame_lesson;
import stage;
import sparring;
import std;
import math;
import vec;
import gfx;

// The finish has four beats:
//   1. Impact frames: the picture is cut to pure black and white, and flips to its negative.
//   2. Freeze: the hit is held still while thin lines fly in.
//   3. Zoom: the camera punches in on the contact and eases back out while the loser is thrown.
//   4. The fight carries on.
// It all runs about four times slower than a game would, so that each beat can be read.

let HIT = 1.25;       // game time of the punch landing, in seconds
let FRAME = 1.0 / 15; // length of one impact frame
let FREEZE = 0.42;    // how long the picture holds still after the impact frames
let LOOP = 4.6;       // game time of the whole fight, before it starts again
let FEET = 90.0;
let HIT_X = 90.0;     // where the fist lands, on the stage
let HIT_Y = 32.0;

// The arena and the two fighters are drawn as two ordinary pictures. This shader puts them
// together, and on an impact frame it throws their colours away.
let FINISH = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D arena;
    layout(set = 2, binding = 1) uniform sampler2D cast;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 beat;    // game time, beat (0 fight, 1 impact frame, 2 freeze, 3 after), frame number, zoom
        vec4 more;    // seconds since the hit in the show, shake x, shake y, progress of the freeze
        vec4 focus;   // where the hit lands, seconds since the hit in the game, finish on
    };

    float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
    float noise(float x) { float i = floor(x), f = fract(x); return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f)); }

    // Wedges that burst from the hit. Each has its own width, and starts at its own distance.
    float wedges(vec2 off, float count, float seed, float inner, float thick) {
        float r = length(off);
        float s = atan(off.y, off.x) / 6.283185 * count + 0.5;
        float id = mod(floor(s), count);
        float start = inner * (0.75 + 0.9 * hash(id * 4.7 + seed));
        float wide = thick * (0.12 + 0.88 * hash(id * 2.3 + seed)) * smoothstep(start, start + 0.65, r);
        float across = abs(fract(s) - 0.5);
        float soft = count * 0.0016 / max(r, 0.05);
        return smoothstep(wide + soft, wide - soft, across) * step(start, r);
    }
    vec2 aim(vec2 p) {
        return clamp((p - vec2(0.8, 0.5)) / vec2(1.6, 1.0) + 0.5, 0.001, 0.999);
    }
    float ink(vec2 at) { return texture(cast, at).a; }

    void main() {
        vec2 p = vec2(uv.x * 1.6, uv.y);
        vec2 w = focus.xy + (p - focus.xy) / beat.w + more.yz;
        vec2 off = w - focus.xy, still = p - focus.xy;
        float r = length(off), way = atan(off.y, off.x);
        float since = focus.z;

        // The blow pushes a ripple of bent air outward.
        float front = since * 1.9, ripple = since > 0.0 ? exp(-pow((r - front) * 16.0, 2.0)) * exp(-since * 3.0) : 0.0;
        vec2 at = aim(w - off / max(r, 0.01) * ripple * 0.035);

        // During the zoom the arena streaks toward the hit and the fighters stay sharp.
        vec3 col = vec3(0.0);
        float smear = beat.y > 2.5 ? clamp((beat.w - 1.0) * 0.16, 0.0, 0.10) : 0.0;
        for (int i = 0; i < 9; i++) {
            float k = 1.0 - smear * float(i) / 8.0;
            col += texture(arena, aim(focus.xy + off * k)).rgb / 9.0;
        }
        col = mix(col, texture(arena, at).rgb, exp(-r * 9.0) * step(0.001, smear));
        vec4 who = texture(cast, at);
        vec3 tint = who.rgb / max(who.a, 0.001);

        // Power flares around both of them. It is their own outline, looked up a little lower.
        float halo = 0.0;
        for (int i = 0; i < 9; i++) {
            float k = float(i + 1) / 9.0;
            float lick = (noise(w.x * 34.0 + float(i) * 3.1 + beat.x * 9.0) - 0.5) * 0.05 * k;
            halo += ink(at + vec2(lick, k * (0.055 + 0.07 * noise(w.x * 21.0 - beat.x * 7.0)))) * (1.15 - k) / 9.0;
        }
        float whose = focus.x + 0.06 + 0.5 * max(since, 0.0);
        vec3 flame = mix(vec3(1.0, 0.60, 0.14), vec3(0.85, 0.24, 1.0), smoothstep(whose - 0.08, whose + 0.08, w.x));
        float charge = smoothstep(0.1, 1.1, beat.x) * (1.0 - 0.75 * smoothstep(0.2, 1.4, since));
        col += flame * halo * 2.1 * charge;
        col *= 1.0 - 0.32 * smoothstep(0.35, 1.2, length(still)) * charge;
        col = mix(col, tint * (0.95 + 0.25 * charge) + flame * 0.07 * charge, who.a);

        if (since >= 0.0) {
            // Shock ring, and a many-pointed flash.
            col += vec3(1.0, 0.86, 0.55) * ripple * 0.75;
            float size = mix(0.13, 0.30, focus.w) * exp(-since * 3.4);
            float point = 0.22 + 0.78 * pow(abs(cos(way * 4.0 + 0.6)), 7.0) * (0.55 + 0.45 * hash(floor((way + 0.6) * 2.546) + 3.0));
            float star = size * point;
            col += vec3(1.0, 0.50, 0.12) * exp(-r * 8.0) * exp(-since * 4.0) * 0.9;
            col = mix(col, mix(vec3(1.0, 0.72, 0.18), vec3(1.0, 1.0, 0.94), smoothstep(1.0, 0.45, r / max(star, 0.0001))), smoothstep(0.004, -0.004, r - star));
        }

        if (beat.y > 1.5 && beat.y < 2.5) {
            // Freeze: thin lines rush toward the hit, and everything else sinks back.
            float rush = more.w;
            float lines = wedges(still, 90.0, 5.0 + floor(rush * 7.0) * 9.0, 0.42 - 0.10 * rush, 0.34);
            col = mix(col, col * vec3(0.52, 0.38, 0.62), smoothstep(0.28, 0.9, length(still)) * (1.0 - who.a));
            col = mix(col, vec3(1.0, 0.97, 0.88), 0.78 * lines);
        }

        if (beat.y > 0.5 && beat.y < 1.5) {
            // The impact frame. Bright parts of a fighter become paper, dark parts become ink.
            float flip = mod(beat.z, 2.0), seed = 1.0 + beat.z * 7.0;
            float light = dot(tint, vec3(0.30, 0.59, 0.11));
            float body = 1.0 - smoothstep(0.42, 0.46, light);
            // An edge of paper keeps the two figures apart from the lines behind them.
            float rim = 0.0;
            for (int i = 0; i < 12; i++) {
                float a = float(i) * 0.5236;
                rim = max(rim, ink(at + vec2(cos(a), sin(a) * 1.6) * 0.0065));
            }
            float lines = max(wedges(still, 46.0, seed, 0.16, 0.46), wedges(still, 120.0, seed + 19.0, 0.34, 0.36));
            float dark = lines;
            float ring = abs(length(still) - (0.27 + 0.05 * flip) - 0.012 * noise(way * 9.0 + seed));
            dark = max(dark, smoothstep(0.013, 0.009, ring));
            dark = mix(dark, 0.0, smoothstep(0.3, 0.7, rim));
            dark = mix(dark, body, smoothstep(0.45, 0.55, who.a));
            float spike = 0.05 + 0.17 * pow(abs(cos(way * 5.0 + beat.z)), 9.0) + 0.04 * hash(floor(way * 3.18 + beat.z));
            dark = mix(dark, 1.0, smoothstep(0.004, -0.004, length(still) - spike - 0.02));
            dark = mix(dark, 0.0, smoothstep(0.004, -0.004, length(still) - spike));
            col = vec3(0.985, 0.975, 0.95) * abs(1.0 - dark - flip);
            col = mix(col, vec3(0.03, 0.025, 0.05), step(col.g, 0.02));
        }
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { beat: float4, more: float4, focus: float4 }

var effect = gfx::Pipeline { 0 };
var arena = gfx::Texture { 0 };
var fighters = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;

fn ramp(t: f64, from: f64, to: f64) -> f64 { let c = clamp((t - from) / (to - from), 0.0, 1.0); return c * c * (3 - 2 * c); }

fn paint_arena(t: f64) {
    draw_image("bg/monolith.webp", -8, -10, 176, 116);
    grad_rect(0, 0, W, 60, "rgba(70,28,120,0.62)", "rgba(255,108,60,0.28)");
    grad_rect(0, 60, W, 40, "rgba(255,108,60,0.28)", "rgba(40,12,62,0.66)");
    // Gravel lifts off the ground as the punch is charged.
    let pull = ramp(t, 0.1, 1.1) * (1 - ramp(t, 1.5, 2.6));
    for i in 26 {
        let k = scenic_seed(i);
        let x = 4 + scenic_seed(i + 40) * 152;
        let up = pull * (10 + 46 * k) + 1.5 * sin(t * 3 + i);
        let s = 0.8 + 2.2 * scenic_seed(i + 80);
        opacity(min(1.0, pull * 2));
        save();
        translate(x, 88 - up);
        rotate(i + t * (k - 0.5) * 3);
        quad(-s, -s * 0.5, s * 0.6, -s, s, s * 0.5, -s * 0.5, s * 0.9, "#4a2f52");
        quad(-s, -s * 0.5, s * 0.6, -s, s * 0.4, 0, -s * 0.5, 0, "#e79a78");
        restore();
    }
    opacity(1);
}

fn paint_cast(t: f64) {
    let since = t - HIT;
    let idle = (t * 9) as i64 % 8;
    // Wind up, lunge and hold the punch out, then recover.
    let lunge = ramp(t, 0.92, HIT);
    let back = ramp(t, 2.5, 3.5);
    var punch = idle;
    if t > 0.45 && t < HIT { punch = 8 + min(6.0, (t - 0.45) / (HIT - 0.45) * 7) as i64; }
    if since >= 0 { punch = 15 + min(3.0, since * 6) as i64; }
    if since > 1.0 { punch = 19 + min(6.0, (since - 1.0) * 14) as i64; }
    if since > 1.6 { punch = idle; }
    // The other fighter is carried off in an arc, spinning, and comes back on guard for the next round.
    let away = max(since, 0.0);
    let gone = 58 * (1 - exp(-away * 1.5)) + 26 * away;
    let returning = ramp(t, 3.55, 4.2);
    let flying = since >= 0 && returning == 0;
    let hurt = if since < 0 { idle } else { 26 + min(9.0, since * 11) as i64 };
    let x = if flying { 108 + gone } else if since > 0 { 172 - 64 * returning } else { 108.0 };
    let hop = if flying { max(0.0, 92 * away - 62 * away * away) } else { 0.0 };
    save();
    if flying {
        translate(x, FEET - 34 - hop);
        rotate(min(1.35, away * 2.1));
        translate(-x, -(FEET - 34 - hop));
    }
    draw_frame("motion/sable.webp", hurt % 8, hurt / 8, 8, 5, x - 120 * 0.62, FEET - hop - 154 * 0.62, 208 * 0.62, 160 * 0.62, true);
    restore();
    let left = 30 + 9 * lunge * (1 - back) - 6 * ramp(t, 0.3, 0.9) * (1 - lunge);
    draw_frame("motion/rook.webp", punch % 8, punch / 8, 8, 5, left - 88 * 0.62, FEET - 154 * 0.62, 208 * 0.62, 160 * 0.62, false);
}

// One chip in the row that names the current beat.
fn chip(x: f64, name: const u8[:], lit: bool) {
    round_rect(x, 91.2, 29, 6.6, 3.3, if lit { SUN } else { "rgba(14,8,30,0.72)" });
    label(name, x + 14.5, 92.6, if lit { INK } else { "#cfc6e8" }, 4, 1.0);
}

export "impact-frame" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(FINISH);
        arena = gfx::texture2d(960, 600);
        fighters = gfx::texture2d(960, 600);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    let finish = toggle("finish");
    let frames = floor(number_control("frames", 2) + 0.5);
    // How long the picture is held back from the game clock: the impact frames and the freeze.
    let held = if finish { frames * FRAME + FREEZE } else { 0.0 };
    // The whole show is a pure function of the clock, so scrubbing works.
    let t = time % (LOOP + held);
    let into = t - HIT;
    var game = t;
    var beat = 0.0;
    var number = 0.0;
    var zoom = 1.0;
    var hold = 0.0;
    var shake_x = 0.0;
    var shake_y = 0.0;
    if finish && into >= 0 {
        let impact = frames * FRAME;
        if into < impact {
            game = HIT;
            beat = 1.0;
            number = floor(into / FRAME);
        } else if into < held {
            game = HIT;
            beat = 2.0;
            hold = (into - impact) / FREEZE;
            zoom = 1.0 + 0.14 * hold;
        } else {
            let after = into - held;
            game = t - held;
            beat = 3.0;
            // Punch in quickly, then ease back out.
            zoom = if after < 0.12 { 1.14 + 0.46 * ramp(after, 0.0, 0.12) } else { 1.0 + 0.6 * exp(-(after - 0.12) * 2.6) };
            shake_x = 0.016 * sin(after * 90) * exp(-after * 7);
            shake_y = 0.012 * cos(after * 77) * exp(-after * 7);
        }
    }
    buffer_start(960, 600, 6);
    paint_arena(game);
    buffer_end();
    gpu_upload_buffer(arena.id);
    buffer_start(960, 600, 6);
    paint_cast(game);
    buffer_end();
    gpu_upload_buffer(fighters.id);

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, arena, linear);
    gfx::bind_texture(gfx::FRAGMENT, 1, fighters, linear);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { game as f32, beat as f32, number as f32, zoom as f32 },
        float4 { into as f32, shake_x as f32, shake_y as f32, hold as f32 },
        float4 { (HIT_X / 100) as f32, (HIT_Y / 100) as f32, (if into >= 0 { game - HIT } else { -1.0 }) as f32, if finish { 1.0 } else { 0.0 } },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
    if finish {
        chip(33, "impact", beat == 1.0);
        chip(65.5, "freeze", beat == 2.0);
        chip(98, "zoom", beat == 3.0 && into - held < 1.0);
    }
}
