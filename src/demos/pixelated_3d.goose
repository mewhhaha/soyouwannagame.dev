namespace pixelated_3d_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Pixel art from a 3D model. Dead Cells' artists modelled and animated characters in 3D, then
// rendered them very small and without smoothing, with a simple toon shader. This is that
// pipeline in one shader. Both halves draw the same 3D figure. The left half is the render at
// full size. The right half renders only a few pixels, and every pixel is one hard colour.

let FIGURE = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 view;   // time, yaw, rows of pixels on the right, width over height of one half
        vec4 opts;   // toon steps on, smooth upscaling on
    };

    vec2 rot(vec2 p, float a) {
        float c = cos(a), s = sin(a);
        return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
    }
    // Distance to a capsule (a thick line) and to a rounded box.
    float cap(vec3 p, vec3 a, vec3 b, float r) {
        vec3 pa = p - a, ba = b - a;
        float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
        return length(pa - ba * h) - r;
    }
    float rbox(vec3 p, vec3 b, float r) {
        vec3 q = abs(p) - b;
        return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
    }
    // Keep whichever shape is nearer. x is the distance, y says which material it is.
    vec2 near(vec2 a, vec2 b) {
        return a.x < b.x ? a : b;
    }

    // The figure: a round little traveller made of a few shapes, walking in place.
    // Materials: 0 skin, 1 coat, 2 scarf, 3 boots and eyes, 4 trousers.
    vec2 figure(vec3 p) {
        float t = view.x;
        float ph = t * 4.5;
        float bob = 0.05 * cos(2.0 * ph);
        p.xz = rot(p.xz, view.y);
        vec2 d = vec2(rbox(p - vec3(0.0, 1.2 + bob, 0.0), vec3(0.24, 0.3, 0.15), 0.1), 1.0);
        // Head, with eyes on the front, and a bobble on top.
        vec3 hc = vec3(0.0, 1.88 + bob, 0.0);
        d = near(d, vec2(length(p - hc) - 0.34, 0.0));
        d = near(d, vec2(length(p - hc - vec3(0.12, 0.04, 0.3)) - 0.055, 3.0));
        d = near(d, vec2(length(p - hc - vec3(-0.12, 0.04, 0.3)) - 0.055, 3.0));
        d = near(d, vec2(length(p - hc - vec3(0.0, 0.42, -0.04)) - 0.11, 2.0));
        // Legs and arms swing against each other, like a walk.
        for (int i = 0; i < 2; i++) {
            float side = i == 0 ? 1.0 : -1.0;
            float sw = sin(ph + (i == 0 ? 0.0 : 3.14159));
            vec3 hip = vec3(0.16 * side, 0.82 + bob, 0.0);
            vec3 foot = hip + vec3(0.0, -0.66 + 0.1 * max(0.0, cos(ph + (i == 0 ? 0.0 : 3.14159))), 0.0) + vec3(0.0, 0.0, 0.5 * sw);
            d = near(d, vec2(cap(p, hip, foot, 0.115), 4.0));
            d = near(d, vec2(length(p - foot - vec3(0.0, -0.04, 0.07)) - 0.15, 3.0));
            vec3 sh = vec3(0.34 * side, 1.4 + bob, 0.0);
            vec3 hand = sh + vec3(0.07 * side, -0.5, -0.45 * sw);
            d = near(d, vec2(cap(p, sh, hand, 0.09), 1.0));
            d = near(d, vec2(length(p - hand) - 0.11, 0.0));
        }
        // A scarf: a collar and a tail that streams behind and flutters.
        d = near(d, vec2(cap(p, vec3(-0.24, 1.58 + bob, 0.02), vec3(0.24, 1.58 + bob, 0.02), 0.1), 2.0));
        vec3 prev = vec3(0.18, 1.56 + bob, -0.12);
        for (int i = 1; i < 5; i++) {
            float fi = float(i);
            vec3 cur = vec3(0.18 + 0.1 * sin(t * 6.0 + fi * 1.3) * fi * 0.4, 1.56 + bob - 0.05 * fi + 0.05 * sin(t * 7.0 + fi), -0.12 - 0.2 * fi);
            d = near(d, vec2(cap(p, prev, cur, 0.075 - 0.008 * fi), 2.0));
            prev = cur;
        }
        return d;
    }

    vec3 base_colour(float m) {
        if (m < 0.5) return vec3(0.96, 0.76, 0.6);
        if (m < 1.5) return vec3(0.2, 0.6, 0.72);
        if (m < 2.5) return vec3(0.96, 0.48, 0.2);
        if (m < 3.5) return vec3(0.16, 0.14, 0.24);
        return vec3(0.34, 0.32, 0.62);
    }

    vec3 normal_at(vec3 p) {
        vec2 e = vec2(1.0, -1.0) * 0.0015;
        return normalize(e.xyy * figure(p + e.xyy).x + e.yyx * figure(p + e.yyx).x +
                         e.yxy * figure(p + e.yxy).x + e.xxx * figure(p + e.xxx).x);
    }

    // The colour of one pixel, for a spot p on the half of the screen: (0, 0) top left, (1, 1) bottom right.
    // With toon on, the light is cut into three flat steps. Each step is a picked colour, not a blend.
    vec3 render(vec2 p, float toon) {
        vec2 s = vec2((p.x - 0.5) * view.w, 0.5 - p.y);
        vec3 ro = vec3(0.0, 1.9, 5.6);
        vec3 fw = normalize(vec3(0.0, 1.2, 0.0) - ro);
        vec3 rt = normalize(cross(fw, vec3(0.0, 1.0, 0.0)));
        vec3 up = cross(rt, fw);
        vec3 rd = normalize(fw * 1.55 + rt * s.x + up * s.y);

        // Sky and floor behind the figure.
        float k = clamp(rd.y * 1.6 + 0.35, 0.0, 1.0);
        vec3 col = mix(vec3(0.42, 0.52, 0.78), vec3(0.12, 0.15, 0.34), k);
        if (toon > 0.5) col = mix(vec3(0.42, 0.52, 0.78), vec3(0.12, 0.15, 0.34), floor(k * 4.0 + 0.5) / 4.0);
        if (rd.y < -0.01) {
            vec3 gp = ro + rd * (-ro.y / rd.y);
            float sh = 1.0 - smoothstep(0.25, 1.0, length(gp.xz * vec2(1.0, 1.25)));
            if (toon > 0.5) sh = step(0.5, sh);
            col = mix(vec3(0.3, 0.42, 0.48), vec3(0.17, 0.25, 0.34), sh);
        }

        // March toward the figure. Skip it all if the ray misses a ball around the figure.
        vec3 oc = ro - vec3(0.0, 1.2, 0.0);
        float b = dot(oc, rd);
        if (b * b - dot(oc, oc) + 2.6 * 2.6 > 0.0) {
            float t = 0.0;
            float mat = -1.0;
            for (int i = 0; i < 64; i++) {
                vec2 h = figure(ro + rd * t);
                if (h.x < 0.001) { mat = h.y; break; }
                t += h.x;
                if (t > 9.0) break;
            }
            if (mat >= 0.0) {
                vec3 pos = ro + rd * t;
                vec3 n = normal_at(pos);
                float lit = dot(n, normalize(vec3(0.55, 0.75, 0.5)));
                vec3 base = base_colour(mat);
                // Shadows lean blue and purple, lights lean warm. That is how pixel artists ramp colour.
                vec3 dark = base * vec3(0.5, 0.5, 0.72);
                vec3 mid = base * vec3(0.82, 0.82, 0.92);
                vec3 light = base * 1.06 + vec3(0.05, 0.035, 0.0);
                if (toon > 0.5) {
                    col = lit > 0.55 ? light : (lit > 0.05 ? mid : dark);
                } else {
                    col = mix(dark, mid, smoothstep(-0.3, 0.3, lit));
                    col = mix(col, light, smoothstep(0.2, 0.9, lit));
                }
            }
        }
        return col;
    }

    void main() {
        float toon = opts.x;
        bool left = uv.x < 0.5;
        vec2 p = vec2(left ? uv.x * 2.0 : (uv.x - 0.5) * 2.0, uv.y);
        vec3 col;
        if (left) {
            // Full size, with four samples per pixel so the edges are smooth.
            vec2 px = vec2(1.0 / 640.0, 1.0 / 800.0);
            col = (render(p + px * vec2(-0.25, -0.25), 0.0) + render(p + px * vec2(0.25, -0.25), 0.0) +
                   render(p + px * vec2(-0.25, 0.25), 0.0) + render(p + px * vec2(0.25, 0.25), 0.0)) * 0.25;
        } else {
            // A small grid. Each cell is rendered once, at its centre, with no anti-aliasing.
            float rows = floor(view.z + 0.5);
            vec2 cells = vec2(floor(rows * view.w + 0.5), rows);
            if (opts.y > 0.5) {
                // Smooth upscaling: blend the four nearest cells. This is what a filtered texture does.
                vec2 g = p * cells - 0.5;
                vec2 f = fract(g);
                vec2 c0 = floor(g) + 0.5;
                vec3 a = render(clamp((c0) / cells, 0.0, 1.0), toon);
                vec3 b = render(clamp((c0 + vec2(1.0, 0.0)) / cells, 0.0, 1.0), toon);
                vec3 c = render(clamp((c0 + vec2(0.0, 1.0)) / cells, 0.0, 1.0), toon);
                vec3 d = render(clamp((c0 + vec2(1.0, 1.0)) / cells, 0.0, 1.0), toon);
                col = mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
            } else {
                col = render((floor(p * cells) + 0.5) / cells, toon);
            }
        }
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { view: float4, opts: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

// A 3 x 5 pixel font, so labels need no text support.
let CHARS = "FULRESPX0123456789 ";
let FONT = [31140, 23407, 18727, 27565, 31143, 14478, 27556, 23213, 31599, 11415, 25255, 25230, 23497, 31118, 14831, 29330, 31727, 31694, 0];

fn write(text: const u8[:], x: f64, y: f64, color: const u8[:]) {
    for n in 0..text.len {
        for k in 0..CHARS.len {
            if CHARS[k] == text[n] {
                for dot in 15 {
                    if (FONT[k] / (1 << (14 - dot))) % 2 == 1 {
                        rect(x + n * 4 + (dot % 3), y + (dot / 3), 1, 1, color);
                    }
                }
            }
        }
    }
}

fn number(value: i64, x: f64, y: f64, color: const u8[:]) {
    let digits = "0123456789";
    var v = value;
    let count = if value >= 100 { 3 } else if value >= 10 { 2 } else { 1 };
    for i in count {
        let k = (v % 10) as i64;
        for dot in 15 {
            if (FONT[8 + k] / (1 << (14 - dot))) % 2 == 1 {
                rect(x + (count - 1 - i) * 4 + (dot % 3), y + (dot / 3), 1, 1, color);
            }
        }
        v = v / 10;
    }
}

export "pixelated-3d" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(FIGURE);
        built = true;
    }
    let rows = clamp(round(number_control("rows", 56)), 16.0, 160.0);
    // The figure turns slowly on the spot. The pointer turns it by hand.
    var yaw = 0.5 + time * 0.55;
    if hover { yaw = (px - 80) / 80 * 3.14159; }
    fill_screen(effect, Numbers {
        float4 { time as f32, yaw as f32, rows as f32, 0.8 },
        float4 { if toggle("toon") { 1.0 } else { 0.0 }, if toggle("smooth") { 1.0 } else { 0.0 }, 0.0, 0.0 },
    });
    rect(79.5, 0, 1, 100, "#0a0a0a");
    opacity(0.7);
    rect(3, 3, 28, 7, "#000000");
    rect(83, 3, 28, 7, "#000000");
    opacity(1);
    write("FULL RES", 5, 5, "#f3f4ff");
    number(rows as i64, 85, 5, "#ffd447");
    write("PX", 97 + (if rows >= 100 { 4 } else { 0 }), 5, "#f3f4ff");
}
