namespace aurora_3d_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// An aurora you can look around in. There is no curtain mesh. Every pixel is a ray into the
// sky, and the ray crosses a stack of flat, invisible sheets. Each sheet carries the same
// wavy stripes, so the stripes line up into tall curtains.
// All of it is one fragment shader: the graphics card runs main() below once per pixel.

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
        float patch_ = smoothstep(0.3, 0.55, noise(p * 0.09 + vec2(time * 0.012, 7.7)));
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

        // Night sky, a little lighter toward the horizon, with stars fixed to the sky.
        float g = clamp(1.0 - d.y * 1.6, 0.0, 1.0);
        vec3 col = mix(vec3(0.02, 0.03, 0.09), vec3(0.09, 0.13, 0.23), g * g);
        vec2 cell = floor(d.xz / (abs(d.y) + 0.35) * 90.0);
        float star = hash(cell);
        vec2 in_cell = fract(d.xz / (abs(d.y) + 0.35) * 90.0) - 0.5;
        if (d.y > 0.0 && star > 0.985) {
            float glint = (star - 0.985) / 0.015 * (0.6 + 0.4 * sin(time * 3.0 + star * 900.0));
            col += vec3(0.8, 0.8, 0.9) * glint * smoothstep(0.35, 0.0, length(in_cell));
        }

        if (d.y > 0.1) {
            // Walk the ray through the sheets, nearest first.
            int sheets = int(view.w);
            vec3 light = vec3(0.0);
            float seen = 0.0;
            // Evenly spaced sheets show up as stripes across a curtain seen side-on. So each pixel
            // slides its whole stack up or down by a random part of one gap: the stripes turn into
            // fine grain, which the eye smooths over. With only a few sheets, leave them in place
            // so the separate slices stay visible.
            float slide = (hash(gl_FragCoord.xy) - 0.5) * smoothstep(6.0, 16.0, view.w);
            for (int i = 0; i < 64; i++) {
                if (i >= sheets || seen > 0.95) break;
                float hf = sheets > 1 ? clamp((float(i) + slide) / float(sheets - 1), 0.0, 1.0) : 0.3;
                // Where the ray crosses a flat sheet at this height: one division.
                float t = mix(1.0, 2.2, hf) / d.y;
                float c = curtain(d.xz * t * 2.6, time);
                // Sharp at the bottom edge, fading away toward the top.
                float shape = smoothstep(0.0, 0.12, hf + 0.02) * smoothstep(1.05, 0.35, hf);
                float a = clamp(c * shape * 9.0 / float(sheets), 0.0, 1.0);
                vec3 tint = vec3(0.27, 1.0, 0.59);
                if (opts.y > 0.5) tint = mix(vec3(0.2, 1.0, 0.55), vec3(0.85, 0.27, 1.0), smoothstep(0.25, 1.0, hf));
                light += tint * (1.0 - seen) * a;
                seen += (1.0 - seen) * a;
            }
            // Fade it out near the horizon, where the sheets would stretch away for ever.
            float fade = smoothstep(0.1, 0.42, d.y);
            col = col * (1.0 - seen * fade * 0.5) + light * fade;
        }

        // A treeline, then snow that takes a little of the sky's green.
        float turn = atan(d.x, d.z);
        float ridge = 0.035 + 0.05 * noise(vec2(turn * 6.0, 3.3))
            + 0.035 * pow(abs(fract(turn * 28.0) - 0.5) * 2.0, 2.0) * noise(vec2(turn * 40.0, 9.1));
        if (d.y < ridge) {
            col = d.y > -0.02 ? vec3(0.015, 0.03, 0.045)
                : mix(vec3(0.05, 0.12, 0.16), vec3(0.12, 0.17, 0.26), clamp(-d.y * 2.2, 0.0, 1.0));
        }
        // The screen stores 256 levels per colour, which shows as steps in a dark, slow gradient.
        // Half a level of random noise hides them.
        col += (hash(gl_FragCoord.xy + 17.0) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { view: float4, opts: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "aurora-3d" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(AURORA);
        built = true;
    }
    let sheets = clamp(number_control("layers", 32) + 0.5, 1.0, 64.0);
    // Look around: slowly on its own, or wherever the pointer is.
    var yaw = sin(time * 0.13) * 0.7;
    var pitch = 0.5 + sin(time * 0.09) * 0.06;
    if hover {
        yaw = (px - 80) / 80 * 1.3;
        pitch = 0.5 + (50 - py) / 50 * 0.35;
    }
    fill_screen(effect, Numbers {
        float4 { time as f32, yaw as f32, pitch as f32, floor(sheets) as f32 },
        float4 { if toggle("warp") { 1.0 } else { 0.0 }, if toggle("colour") { 1.0 } else { 0.0 }, 0.0, 0.0 },
    });
}
