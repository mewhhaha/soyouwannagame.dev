namespace ascii_render_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Any picture can be shown as text. Cut the screen into a grid of cells. For each cell, average
// the picture under it and work out how bright it is. Pick a glyph from a short list that goes
// from empty to heavy (" .:-=+*#@"), and draw that glyph in the cell, tinted with the cell's colour.
// There is no font here: each glyph is a few lines and dots built in the shader below.
// Move the pointer over the picture to see the original through a round window.

let ASCII = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 ctl;    // time, cell size in pixels, text on, colour on
        vec4 ptr;    // pointer x and y as a fraction of the screen, pointer over the picture
    };

    // The picture behind the text. uv runs from 0 to 1 across the screen.
    // A sunset over a lake, with three glowing balls drifting about.
    vec3 scene(vec2 pos, float time) {
        vec2 p = vec2(pos.x * 1.6, pos.y);
        float h = pos.y;
        vec3 col = mix(vec3(0.07, 0.09, 0.34), vec3(1.0, 0.6, 0.38), smoothstep(0.0, 0.62, h));
        // Streaks of cloud that drift sideways.
        float cloud = sin(p.x * 3.2 + time * 0.15 + sin(p.y * 15.0 + p.x) * 0.9) * 0.5 + 0.5;
        col = mix(col, vec3(1.0, 0.8, 0.78), smoothstep(0.6, 0.85, cloud) * smoothstep(0.08, 0.25, h) * smoothstep(0.6, 0.4, h) * 0.8);
        // The sun, with a glow around it.
        float sun = length(p - vec2(1.12, 0.47));
        col += vec3(1.0, 0.72, 0.4) * 0.5 * exp(-sun * 4.5);
        col = mix(col, vec3(1.0, 0.96, 0.8), 1.0 - smoothstep(0.095, 0.105, sun));
        // Far mountains.
        float ridge = 0.57 - 0.07 * (0.5 + 0.5 * sin(p.x * 3.1 + 1.0)) - 0.035 * (0.5 + 0.5 * sin(p.x * 8.3 + 2.0));
        col = mix(col, mix(vec3(0.36, 0.2, 0.46), vec3(0.2, 0.14, 0.36), (h - ridge) * 5.0), 1.0 - smoothstep(-0.003, 0.003, ridge - h));
        // The lake: dark, with ripples and a bright column of light under the sun.
        float shore = 0.64;
        if (h > shore) {
            float depth = (h - shore) / (1.0 - shore);
            float ripple = sin(depth * 70.0 / (0.25 + depth) + p.x * 4.0 + time * 1.2) * 0.5 + 0.5;
            vec3 water = mix(vec3(0.5, 0.35, 0.55), vec3(0.05, 0.12, 0.3), depth);
            float glitter = exp(-pow((p.x - 1.12) * (2.2 - depth), 2.0) * 9.0) * smoothstep(0.35, 0.9, ripple);
            col = water + vec3(1.0, 0.8, 0.5) * glitter * (1.0 - depth * 0.5) + 0.07 * ripple;
        }
        // A dark headland in front, on the left.
        float land = 0.86 + 0.04 * sin(p.x * 5.0 + 0.5) - 0.2 * exp(-pow(p.x - 0.1, 2.0) * 8.0);
        col = mix(col, mix(vec3(0.07, 0.17, 0.2), vec3(0.02, 0.05, 0.09), h), 1.0 - smoothstep(-0.003, 0.003, land - h));
        // Three shaded balls. A ball is a disc whose brightness follows the way its surface faces.
        for (int i = 0; i < 3; i++) {
            float k = float(i);
            vec2 centre = vec2(0.95 + 0.42 * cos(time * 0.5 + k * 2.1), 0.36 + 0.07 * sin(time * 0.8 + k * 1.9));
            float radius = 0.175 - 0.025 * k;
            vec3 tint = i == 0 ? vec3(1.0, 0.35, 0.3) : (i == 1 ? vec3(0.35, 0.95, 0.7) : vec3(1.0, 0.85, 0.3));
            // The ball's reflection, a soft dark smudge on the lake.
            vec2 under = (p - vec2(centre.x, 0.74 + 0.02 * k)) / vec2(radius * 1.2, 0.02);
            col = mix(col, tint * 0.55, exp(-dot(under, under)) * 0.55);
            vec2 q = (p - centre) / radius;
            float rr = dot(q, q);
            if (rr < 1.0) {
                vec3 n = vec3(q, sqrt(1.0 - rr));
                float lit = max(dot(n, normalize(vec3(-0.5, -0.6, 0.65))), 0.0);
                float shine = pow(max(dot(n, normalize(vec3(-0.35, -0.45, 0.85))), 0.0), 24.0);
                col = tint * (0.42 + 0.7 * lit) + vec3(1.0) * shine * 0.7;
            }
        }
        return col;
    }

    // Distance from point q to the line piece from a to b. Used to draw strokes.
    float stroke(vec2 q, vec2 a, vec2 b) {
        vec2 pa = q - a;
        vec2 ba = b - a;
        float t = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
        return length(pa - ba * t);
    }

    // The glyph list, lightest to heaviest: ' ' . : - = + * # @
    // Returns how much of the pixel is covered by the glyph's ink. q is the spot inside the cell,
    // 0 at the middle, in units of the cell's width. soft is how wide one screen pixel is in those units.
    float glyph(int level, vec2 q, float soft) {
        float d = 1.0;   // distance to the nearest ink, minus the pen width
        if (level == 1) {
            d = length(q - vec2(0.0, -0.45)) - 0.115;
        } else if (level == 2) {
            d = min(length(q - vec2(0.0, -0.4)), length(q - vec2(0.0, 0.1))) - 0.115;
        } else if (level == 3) {
            d = stroke(q, vec2(-0.3, 0.0), vec2(0.3, 0.0)) - 0.085;
        } else if (level == 4) {
            d = min(stroke(q, vec2(-0.3, 0.14), vec2(0.3, 0.14)), stroke(q, vec2(-0.3, -0.14), vec2(0.3, -0.14))) - 0.08;
        } else if (level == 5) {
            d = min(stroke(q, vec2(-0.3, 0.0), vec2(0.3, 0.0)), stroke(q, vec2(0.0, -0.36), vec2(0.0, 0.36))) - 0.085;
        } else if (level == 6) {
            d = min(stroke(q, vec2(0.0, -0.34), vec2(0.0, 0.34)),
                    min(stroke(q, vec2(-0.3, -0.2), vec2(0.3, 0.2)), stroke(q, vec2(-0.3, 0.2), vec2(0.3, -0.2)))) - 0.08;
        } else if (level == 7) {
            d = min(min(stroke(q, vec2(-0.14, -0.5), vec2(-0.14, 0.5)), stroke(q, vec2(0.14, -0.5), vec2(0.14, 0.5))),
                    min(stroke(q, vec2(-0.36, 0.2), vec2(0.36, 0.2)), stroke(q, vec2(-0.36, -0.2), vec2(0.36, -0.2)))) - 0.08;
        } else if (level >= 8) {
            // The heaviest glyph: an almost solid blob with a small hole, like an at sign.
            float ring = length(q * vec2(1.0, 0.8)) - 0.42;
            d = max(ring, 0.1 - length(q - vec2(0.05, 0.0)));
        }
        return 1.0 - smoothstep(-soft, soft, d);
    }

    void main() {
        float time = ctl.x;
        float cell = ctl.y;
        vec2 screen = vec2(640.0, 400.0);
        vec3 plain = scene(uv, time);
        vec3 shown = plain;
        if (ctl.z > 0.5) {
            // Cells are one and a half times as tall as they are wide, like the boxes of a terminal.
            vec2 size = vec2(cell, cell * 1.5);
            vec2 pos = uv * screen;
            vec2 index = floor(pos / size);
            vec2 inside = pos / size - index;
            // The cell's colour: the average of five samples inside it, so it does not flicker.
            vec2 mid = (index + 0.5) * size / screen;
            vec2 hop = size * 0.3 / screen;
            vec3 avg = scene(mid, time) + scene(mid + hop * vec2(1.0, 1.0), time) + scene(mid + hop * vec2(-1.0, 1.0), time)
                     + scene(mid + hop * vec2(1.0, -1.0), time) + scene(mid - hop, time);
            avg *= 0.2;
            float luma = dot(avg, vec3(0.299, 0.587, 0.114));
            // Brightness picks the glyph: nine steps from empty to heavy.
            int level = int(clamp(floor(pow(luma, 0.85) * 10.0), 0.0, 8.0));
            vec2 q = vec2(inside.x - 0.5, (0.5 - inside.y) * 1.5);
            float soft = fwidth(uv.x) * screen.x / cell * 0.7;
            float ink = glyph(level, q, soft);
            // Text colour is the cell's colour, brightened. Without it the text is plain green.
            vec3 hue = avg / max(max(avg.r, avg.g), max(avg.b, 0.05));
            vec3 tint = ctl.w > 0.5 ? hue * (0.65 + 0.35 * luma) : vec3(0.35, 1.0, 0.5);
            vec3 paper = ctl.w > 0.5 ? avg * 0.2 : vec3(0.0, 0.03, 0.02);
            shown = mix(paper, tint, ink);
        }
        // The pointer opens a round window onto the real picture.
        if (ptr.z > 0.5) {
            vec2 off = (uv - ptr.xy) * vec2(1.6, 1.0);
            float r = length(off);
            shown = mix(shown, plain, 1.0 - smoothstep(0.16, 0.165, r));
            shown += vec3(1.0) * (smoothstep(0.155, 0.16, r) - smoothstep(0.165, 0.17, r)) * 0.8;
        }
        color = vec4(shown, 1.0);
    }
    """);

struct Numbers { ctl: float4, ptr: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "ascii-render" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(ASCII);
        built = true;
    }
    let cell = number_control("cell", 7);
    let text = toggle("text");
    fill_screen(effect, Numbers {
        float4 { time as f32, cell as f32, if text { 1.0 } else { 0.0 }, if toggle("colour") { 1.0 } else { 0.0 } },
        float4 { (px / 160) as f32, (py / 100) as f32, if hover { 1.0 } else { 0.0 }, 0.0 },
    });
    if text {
        // The glyph list, shown as plain text.
        rect(3, 91, 63, 7, "rgba(8,8,20,.72)");
        label("dark", 5, 92.2, "#8d93b8", 4.4);
        label(".:-=+*#@", 36, 92.2, WHITE, 4.4, 1.0);
        label("light", 64, 92.2, "#8d93b8", 4.4, 2.0);
    }
}
