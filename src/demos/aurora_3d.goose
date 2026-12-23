namespace aurora_3d_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// An aurora you can look around in. There is no curtain mesh. Every pixel is a ray into the
// sky, and the ray crosses a stack of flat, invisible sheets. Each sheet carries the same
// wavy stripes, so the stripes line up into tall curtains.
// The graphics card runs main() below once per pixel. An aurora is soft, so that happens on a picture
// with half the width and height, and a second shader stretches it over the sharp stars, mountains
// and lake.

let AURORA = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 view;   // time, yaw, pitch, number of sheets
        vec4 opts;   // winding on, colour by height on
    };

    // A random number for a grid point, and smooth noise between grid points.
    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }
    float noise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
                   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
    }

    // Narrow bright lines, one per whole number of x.
    float stripe(float x, float width) {
        float tri = 1.0 - abs(fract(x) * 2.0 - 1.0);
        return smoothstep(1.0 - width, 1.0, tri);
    }

    // How bright the aurora is above one spot on the map. Height is not an input: the same
    // pattern at every height is what turns a line on the map into a curtain in the sky.
    float curtain(vec2 p, float time) {
        // Only some of the sky has aurora at all.
        float patch_ = smoothstep(0.18, 0.42, noise(p * 0.09 + vec2(time * 0.012, 7.7)));
        if (patch_ <= 0.0) return 0.0;
        // Push the spot sideways by a slow noise field, so straight stripes become winding ones.
        vec2 flow = vec2(noise(p * 0.11 + vec2(time * 0.03, 0.0)),
                         noise(p * 0.11 + vec2(31.4, -time * 0.03))) - 0.5;
        vec2 q = p + flow * 7.0 * opts.x;
        float band = max(stripe(q.x * 0.3, 0.34), stripe(q.x * 0.51 + 0.4, 0.22) * 0.7);
        // Fine streaks along the curtain. They are fixed on the map, so they run straight up.
        float rays = 0.4 + 0.6 * noise(vec2(q.x * 0.4 + time * 0.2, q.y * 5.0));
        return band * patch_ * rays;
    }

    void main() {
        float time = view.x;
        // The ray through this pixel: tilt it up by the pitch, then turn it by the yaw.
        vec2 s = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        float cp = cos(view.z), sp = sin(view.z), cy = cos(view.y), sy = sin(view.y);
        float up = s.y * cp + 0.85 * sp;
        float ahead = -s.y * sp + 0.85 * cp;
        vec3 d = normalize(vec3(s.x * cy + ahead * sy, up, -s.x * sy + ahead * cy));
        // Below the shore is the lake. A flat mirror shows the ray that goes up instead of down.
        d.y = abs(d.y + 0.035);

        vec3 light = vec3(0.0);
        float seen = 0.0;
        if (d.y > 0.06) {
            // Walk the ray through the sheets, nearest first.
            int sheets = int(view.w);
            // Evenly spaced sheets show up as stripes across a curtain seen side-on. So each pixel
            // slides its whole stack up or down by a random part of one gap: the stripes turn into
            // fine grain, which the eye smooths over. With only a few sheets, leave them in place
            // so the separate slices stay visible.
            float slide = (hash(gl_FragCoord.xy) - 0.5) * smoothstep(6.0, 16.0, view.w);
            for (int i = 0; i < 64; i++) {
                if (i >= sheets || seen > 0.95) break;
                float hf = sheets > 1 ? clamp((float(i) + slide) / float(sheets - 1), 0.0, 1.0) : 0.3;
                // Where the ray crosses a flat sheet at this height: one division.
                float t = mix(1.0, 3.0, hf) / d.y;
                float c = curtain(d.xz * t * 1.7, time);
                // Sharp at the bottom edge, fading away toward the top.
                float shape = smoothstep(0.0, 0.12, hf + 0.02) * smoothstep(1.05, 0.35, hf);
                // Two or three sheets alone would be too faint to see.
                shape = max(shape, 0.16 * smoothstep(8.0, 3.0, view.w));
                float a = clamp(c * shape * 15.0 / float(sheets), 0.0, 1.0);
                vec3 tint = vec3(0.27, 1.0, 0.59);
                if (opts.y > 0.5) tint = mix(vec3(0.16, 1.0, 0.55), vec3(0.95, 0.25, 1.0), smoothstep(0.15, 0.85, hf));
                light += tint * (1.0 - seen) * a;
                seen += (1.0 - seen) * a;
            }
            // Fade it out near the horizon, where the sheets would stretch away for ever.
            float fade = smoothstep(0.05, 0.24, d.y);
            light *= fade;
            seen *= fade;
        }
        color = vec4(light, seen);
    }
    """);

// The rest of the picture: stars, mountains, pines, a cabin, and all of it again in the lake.
let SCENE = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D aurora;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 view;   // time, yaw, pitch, number of sheets
        vec4 opts;
    };

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }
    float noise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
                   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
    }

    // The aurora picture is half size. Four reads around the spot hide its pixels and its grain.
    vec4 glow(vec2 at) {
        vec2 o = vec2(0.8 / 480.0, 0.8 / 300.0);
        return 0.25 * (texture(aurora, at + o) + texture(aurora, at - o)
            + texture(aurora, at + vec2(o.x, -o.y)) + texture(aurora, at + vec2(-o.x, o.y)));
    }

    // How high the mountains stand in each direction.
    float ridge(float turn) {
        float h = 0.0;
        float size = 0.13;
        float f = 3.2;
        for (int i = 0; i < 4; i++) {
            // Folding the noise makes sharp peaks where it crosses the middle.
            h += size * (1.0 - abs(noise(vec2(turn * f + 40.0, float(i) * 7.3)) * 2.0 - 1.0));
            size *= 0.42;
            f *= 2.3;
        }
        return h - 0.03;
    }

    // One row of pines: a tree in every cell, each with its own height and place.
    float pines(float turn, float y, float count, float tall, float seed) {
        float x = turn * count;
        float covered = 0.0;
        for (int k = -1; k <= 1; k++) {
            float id = floor(x) + float(k);
            float top = tall * (0.45 + 0.55 * hash(vec2(id + 200.0, seed)));
            float mid = id + 0.5 + 0.5 * (hash(vec2(id + 90.0, seed + 3.0)) - 0.5);
            float v = y / top;
            // Boughs: the outline widens and snaps back in, five times on the way down.
            float wide = (1.0 - v) * (0.55 + 0.45 * fract(-v * 5.0)) * top * count * 0.34;
            covered = max(covered, step(v, 1.0) * smoothstep(0.03, -0.03, abs(x - mid) - wide));
        }
        return covered;
    }

    void main() {
        float time = view.x;
        vec2 s = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        float cp = cos(view.z), sp = sin(view.z), cy = cos(view.y), sy = sin(view.y);
        float up = s.y * cp + 0.85 * sp;
        float ahead = -s.y * sp + 0.85 * cp;
        vec3 d = normalize(vec3(s.x * cy + ahead * sy, up, -s.x * sy + ahead * cy));

        // Height above the shore. The lake shows the same things upside down, shaken by ripples.
        float y = d.y + 0.035;
        bool lake = y < 0.0;
        float turn = atan(d.x, d.z);
        float shake = 0.0;
        if (lake) {
            shake = noise(vec2(turn * 30.0, 6.0 / (0.02 - y) + time * 0.7)) - 0.5;
            turn += shake * 0.03 * smoothstep(0.0, -0.2, y);
            y = -y + shake * 0.02;
            y = max(y, 0.0);
        }
        vec4 light = glow(uv + vec2(shake * 0.03, 0.0));

        // Night sky, a little lighter toward the horizon, with stars fixed to the sky.
        float g = clamp(1.0 - y * 1.7, 0.0, 1.0);
        vec3 col = mix(vec3(0.015, 0.025, 0.10), vec3(0.07, 0.17, 0.30), g * g);
        vec2 at = d.xz / (abs(d.y) + 0.35) * 70.0;
        float star = hash(floor(at));
        if (!lake && star > 0.975) {
            float glint = (star - 0.975) / 0.025;
            float r = length(fract(at) - 0.5);
            float twinkle = 0.65 + 0.35 * sin(time * 3.0 + star * 900.0);
            col += vec3(0.85, 0.9, 1.0) * twinkle * glint * (smoothstep(0.26, 0.02, r) + 0.3 * smoothstep(0.5, 0.0, r));
        }
        col = col * (1.0 - light.a * 0.55) + light.rgb;

        // What the sky throws on the snow: the aurora a little higher up in this direction.
        vec3 cast_ = vec3(0.10, 0.16, 0.30) + 0.55 * glow(vec2(uv.x, lake ? 0.45 : uv.y - 0.32)).rgb;
        // Mountains. Slopes that lean left catch the light, and the creases are noise pulled downhill.
        float top = ridge(turn);
        if (y < top) {
            float lean = (ridge(turn + 0.012) - ridge(turn - 0.012)) / 0.024;
            float depth = top - y;
            float crease = noise(vec2(turn * 34.0 + depth * 26.0 * sign(lean), depth * 16.0));
            float lit = clamp(0.45 + lean * 0.9 + (crease - 0.5) * 1.1, 0.08, 1.0);
            float snow = smoothstep(0.17, 0.02, depth + (crease - 0.5) * 0.10);
            col = mix(vec3(0.035, 0.06, 0.13), cast_ * 1.7 + 0.06, snow * lit + 0.12 * lit);
            // Cold mist lies along the shore.
            col = mix(col, vec3(0.10, 0.24, 0.34) + 0.2 * cast_, 0.75 * smoothstep(0.09, 0.0, y));
        }
        // Two rows of pines, the nearer one darker.
        col = mix(col, vec3(0.03, 0.085, 0.13), pines(turn, y, 42.0, 0.055, 2.0));
        col = mix(col, vec3(0.012, 0.035, 0.065), pines(turn, y, 23.0, 0.10, 5.0) * step(0.075, abs(turn - 0.30)));

        // The cabin, in its own units: one unit is half its width.
        vec2 h = vec2(turn - 0.30, y) / 0.042;
        float smoke_x = h.x - 0.62 - 0.35 * sin(h.y * 1.1 - time * 0.9) * smoothstep(2.0, 5.0, h.y) - 0.10 * (h.y - 2.0);
        if (h.y > 1.9 && h.y < 6.5) {
            float puff = noise(vec2(smoke_x * 2.5, h.y * 1.6 - time * 1.4));
            col += vec3(0.16, 0.22, 0.28) * smoothstep(0.55, 0.0, abs(smoke_x) / (0.4 + 0.16 * h.y)) * puff * smoothstep(6.5, 3.0, h.y);
        }
        float roof = 1.75 - 0.85 * abs(h.x);
        if (abs(h.x) < 1.0 && h.y < 0.95) {
            col = vec3(0.15, 0.075, 0.05) * (0.75 + 0.35 * step(0.35, fract(h.y * 6.0)));
            vec2 w = abs(vec2(abs(h.x) - 0.52, h.y - 0.52)) - vec2(0.22, 0.20);
            if (max(w.x, w.y) < 0.0) col = min(abs(w.x + 0.22), abs(w.y + 0.20)) < 0.03 ? vec3(0.3, 0.14, 0.05) : vec3(1.0, 0.74, 0.32);
            if (abs(h.x) < 0.16 && h.y < 0.72) col = vec3(0.42, 0.18, 0.09);
        }
        if (abs(h.x - 0.62) < 0.13 && h.y > 1.0 && h.y < 1.95) col = vec3(0.16, 0.12, 0.13);
        if (abs(h.x) < 1.28 && h.y > roof - 0.36 && h.y < roof && h.y > 0.55) col = cast_ * 1.5 + 0.16;
        // Warm light spills from the windows.
        col += vec3(1.0, 0.55, 0.18) * 0.30 * exp(-1.4 * length(h - vec2(0.0, 0.5)));

        if (lake) {
            // Water keeps some of the light, more where you look straight down into it.
            float deep = smoothstep(0.0, 0.5, y);
            col = mix(col * 0.9, vec3(0.01, 0.05, 0.11), 0.15 + 0.3 * deep);
            col += vec3(0.25, 0.4, 0.45) * smoothstep(0.006, 0.0, y);
        }
        // The screen stores 256 levels per colour, which shows as steps in a dark, slow gradient.
        // Half a level of random noise hides them.
        col += (hash(gl_FragCoord.xy + 17.0) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { view: float4, opts: float4 }

var curtains = gfx::Pipeline { 0 };
var scene = gfx::Pipeline { 0 };
var soft = gfx::Texture { 0 };
var soft_sampler = gfx::Sampler { 0 };
var built = false;

export "aurora-3d" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        curtains = screen_shader(AURORA);
        scene = screen_shader(SCENE);
        soft = gfx::texture2d(480, 300, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        soft_sampler = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    let sheets = clamp(number_control("layers", 32) + 0.5, 1.0, 64.0);
    // Look around: slowly on its own, or wherever the pointer is.
    var yaw = 0.1 + sin(time * 0.13) * 0.45;
    var pitch = 0.30 + sin(time * 0.09) * 0.04;
    if hover {
        yaw = (px - 80) / 80 * 1.3;
        pitch = 0.32 + (50 - py) / 50 * 0.30;
    }
    let numbers = Numbers {
        float4 { time as f32, yaw as f32, pitch as f32, floor(sheets) as f32 },
        float4 { if toggle("warp") { 1.0 } else { 0.0 }, if toggle("colour") { 1.0 } else { 0.0 }, 0.0, 0.0 },
    };

    // The curtains, on the small picture.
    var pass = gfx::PassDesc { .. };
    pass.color[0] = soft;
    gfx::begin_pass(pass);
    gfx::bind(curtains);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    gfx::end_pass();

    // Everything else, on the screen.
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(scene);
    gfx::bind_texture(gfx::FRAGMENT, 0, soft, soft_sampler);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
