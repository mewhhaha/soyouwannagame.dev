namespace gamma_blending_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let GAMMA_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctl;   // x: linear_flag (0/1), y: time, z: 0, w: 0
        vec4 u_lamps; // x: warm_x, y: warm_y, z: cool_x, w: cool_y (stage units 160x100)
    };

    float hash21(vec2 p) {
        p = fract(p * vec2(127.1, 311.7));
        p += dot(p, p + 34.23);
        return fract(p.x * p.y);
    }

    float vnoise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(
            mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
            mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
            u.y
        );
    }

    // Exact sRGB EOTF (stored value -> physical linear light).
    vec3 to_linear(vec3 s) {
        vec3 v = clamp(s, 0.0, 1.0);
        return mix(v / 12.92, pow(max((v + 0.055) / 1.055, vec3(0.0)), vec3(2.4)), step(0.04045, v));
    }

    // Exact sRGB OETF (physical linear light -> stored value).
    vec3 to_srgb(vec3 l) {
        vec3 v = clamp(l, 0.0, 1.0);
        return mix(12.92 * v, 1.055 * pow(max(v, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, v));
    }

    // Blend two sRGB colours either directly in stored sRGB space or physically in linear light.
    vec3 blend_colors(vec3 a_srgb, vec3 b_srgb, float t, bool is_lin) {
        if (is_lin) {
            return to_srgb(mix(to_linear(a_srgb), to_linear(b_srgb), t));
        }
        return mix(a_srgb, b_srgb, t);
    }

    float sd_round_box(vec2 p, vec2 b, float r) {
        vec2 q = abs(p) - b + vec2(r);
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    }

    // ---- the stage: white statues in front of a white curtain ----
    float statue(vec3 p) {
        // A ball on a column, a leaning ring, and a stack of blocks.
        vec3 q = p - vec3(-2.2, 0.0, 0.2);
        float d = length(vec2(max(length(q.xz) - 0.42, 0.0), max(abs(q.y - 0.5) - 0.5, 0.0))) - 0.04;
        d = min(d, length(q - vec3(0.0, 1.55, 0.0)) - 0.52);
        q = p - vec3(0.0, 1.05, 0.0);
        q.xz = mat2(0.90, 0.43, -0.43, 0.90) * q.xz;
        d = min(d, length(vec2(length(q.xy) - 0.78, q.z)) - 0.27);
        q = p - vec3(2.25, 0.45, 0.3);
        q.xz = mat2(0.83, -0.56, 0.56, 0.83) * q.xz;
        vec3 b = abs(q) - vec3(0.55, 0.40, 0.55);
        d = min(d, length(max(b, 0.0)) + min(max(b.x, max(b.y, b.z)), 0.0) - 0.05);
        q.y -= 0.86;
        q.xz = mat2(0.70, 0.71, -0.71, 0.70) * q.xz;
        b = abs(q) - vec3(0.36, 0.34, 0.36);
        return min(d, length(max(b, 0.0)) + min(max(b.x, max(b.y, b.z)), 0.0) - 0.05);
    }
    float curtain(vec3 p) { return 2.2 - p.z - 0.15 * sin(p.x * 5.0 + 0.6 * sin(p.x * 1.7)) - 0.05 * sin(p.x * 11.0); }
    float scene(vec3 p) { return min(min(statue(p), curtain(p) * 0.7), p.y); }

    // One spotlight: how much of its light reaches this point.
    float spotlight(vec3 p, vec3 n, vec3 lamp, vec3 aim) {
        vec3 to = lamp - p;
        float far = length(to);
        to /= far;
        // The beam is a cone with a soft edge.
        float cone = smoothstep(0.900, 0.985, dot(-to, normalize(aim - lamp)));
        if (cone <= 0.0) return 0.0;
        // Look back at the lamp: a statue in the way makes a shadow.
        float open = 1.0, t = 0.08;
        for (int i = 0; i < 30; i++) {
            float d = statue(p + to * t);
            open = min(open, 9.0 * d / t);
            t += clamp(d, 0.05, 0.5);
            if (open < 0.02 || t > far) break;
        }
        return cone * clamp(open, 0.0, 1.0) * (0.10 + 1.0 * max(dot(n, to), 0.0));
    }

    void main() {
        bool is_lin = u_ctl.x > 0.5;
        vec2 p = uv * vec2(160.0, 100.0);
        float scene_y = 47.0;

        // Top section: three razor-sharp gradient bars demonstrating sRGB muddy middle vs linear.
        if (p.y < scene_y) {
            vec3 col = vec3(0.055, 0.060, 0.112);

            // Three classic complementary pairs: Red->Green, Blue->Yellow, Magenta->Cyan.
            vec3 c_left[3];
            vec3 c_right[3];
            c_left[0]  = vec3(0.92, 0.12, 0.16);  c_right[0] = vec3(0.14, 0.84, 0.24);
            c_left[1]  = vec3(0.14, 0.28, 0.94);  c_right[1] = vec3(0.98, 0.86, 0.14);
            c_left[2]  = vec3(0.94, 0.14, 0.72);  c_right[2] = vec3(0.10, 0.84, 0.94);

            for (int g = 0; g < 3; g++) {
                float cy = 11.2 + 12.6 * float(g);
                vec2 center = vec2(80.0, cy);
                vec2 half_sz = vec2(72.0, 4.9);
                float d = sd_round_box(p - center, half_sz, 1.4);
                if (d < 0.8) {
                    float t = clamp((p.x - 8.0) / 144.0, 0.0, 1.0);
                    vec3 bar = blend_colors(c_left[g], c_right[g], t, is_lin);
                    // Crisp subtle top bevel highlight and outer rim.
                    float rim = smoothstep(-0.45, 0.15, d);
                    bar = mix(bar, vec3(0.24, 0.28, 0.42), rim * 0.45);
                    float mask = 1.0 - smoothstep(-0.18, 0.18, d);
                    col = mix(col, bar, mask);
                }
            }

            // Crisp white midpoint chevron notches at x = 80 (top and bottom of gradient stack).
            float top_tri = max(abs(p.x - 80.0) - max(0.0, 4.4 - p.y) * 1.15, max(2.2 - p.y, p.y - 4.4));
            float bot_tri = max(abs(p.x - 80.0) - max(0.0, p.y - 42.6) * 1.15, max(42.6 - p.y, p.y - 44.8));
            float notch = 1.0 - smoothstep(-0.18, 0.18, min(top_tri, bot_tri));
            col = mix(col, vec3(0.95, 0.96, 1.0), notch);

            // Clean divider border right above the wall scene.
            float sep = 1.0 - smoothstep(0.0, 0.85, abs(p.y - (scene_y - 0.5)));
            col = mix(col, vec3(0.20, 0.25, 0.38), sep);

            color = vec4(clamp(col, 0.0, 1.0), 1.0);
            return;
        }

        // Bottom section: white statues lit by a red and a blue spotlight.
        vec3 o = vec3(0.0, 1.70, -5.6);
        vec3 d = normalize(vec3((p.x - 80.0) / 80.0, (73.0 - p.y) / 80.0 - 0.07, 1.25));
        float t = 3.5;
        for (int i = 0; i < 80; i++) {
            float gap = scene(o + d * t);
            t += gap * 0.9;
            if (gap < 0.002 || t > 14.0) break;
        }
        vec3 at = o + d * t;
        vec2 e = vec2(0.002, 0.0);
        vec3 n = normalize(vec3(scene(at + e.xyy) - scene(at - e.xyy), scene(at + e.yxy) - scene(at - e.yxy), scene(at + e.yyx) - scene(at - e.yyx)));
        float corner = 0.45 + 0.55 * clamp(scene(at + n * 0.3) / 0.3, 0.0, 1.0);

        // Lamp and target of each beam. The target is a spot on the stage, given in the picture.
        vec3 warm_lamp = vec3(-4.6, 5.6, -4.2);
        vec3 cool_lamp = vec3(4.6, 5.6, -4.2);
        vec3 warm_aim = vec3((u_lamps.x - 80.0) * 0.072, 1.6 - (u_lamps.y - 73.0) * 0.06, 0.6);
        vec3 cool_aim = vec3((u_lamps.z - 80.0) * 0.072, 1.6 - (u_lamps.w - 73.0) * 0.06, 0.6);
        float fw = spotlight(at, n, warm_lamp, warm_aim) * corner;
        float fc = spotlight(at, n, cool_lamp, cool_aim) * corner;

        vec3 warm_srgb = vec3(1.0, 0.16, 0.10);
        vec3 cool_srgb = vec3(0.10, 0.42, 1.0);
        vec3 paint = vec3(0.93, 0.92, 0.90);
        float faint = 0.05 * corner;

        // The same two lamps in both modes. Only the numbers that get added up change: the stored
        // values, or the light they stand for.
        vec3 lit;
        if (is_lin) {
            vec3 light = vec3(faint * 0.25) + to_linear(warm_srgb) * fw + to_linear(cool_srgb) * fc;
            lit = to_srgb(to_linear(paint) * light);
        } else {
            // Half of a stored value is only about a fifth of the light, so the edge of each beam
            // goes dark too soon, and the two add up to too little where they meet.
            vec3 light = vec3(faint) + warm_srgb * fw + cool_srgb * fc;
            lit = clamp(paint * light, 0.0, 1.0);
        }

        color = vec4(clamp(lit, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers { u_ctl: float4, u_lamps: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

let SCENE_Y = 47.0;

export "gamma-blending" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(GAMMA_FS);
        built = true;
    }

    let linear = toggle("linear");
    let wx = 58.0;
    let wy = 74.0;
    let cx = if hover && py > SCENE_Y { clamp(px, 6.0, 154.0) } else { 102.0 + 10.0 * sin(time * 0.7) };
    let cy = if hover && py > SCENE_Y { clamp(py, SCENE_Y + 4.0, 96.0) } else { 74.0 + 6.0 * sin(time * 1.1) };

    fill_screen(effect, Numbers {
        float4 { if linear { 1.0 } else { 0.0 }, time as f32, 0.0, 0.0 },
        float4 { wx as f32, wy as f32, cx as f32, cy as f32 },
    });

    // Crisp mode badge in bottom-right corner.
    opacity(0.76);
    round_rect(114.0, 89.5, 43.0, 7.6, 2.0, "#090b16");
    opacity(1.0);
    if linear {
        label("LINEAR LIGHT", 154.5, 91.4, MOSS, 3.6, 2.0);
    } else {
        label("sRGB (MUDDY)", 154.5, 91.4, RED, 3.6, 2.0);
    }
}
