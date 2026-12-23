namespace tone_mapping_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let TONE_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctl; // x: time, y: exposure, z: curve_kind (0..3), w: split_x (0..160)
    };

    float hash21(vec2 p) {
        p = fract(p * vec2(123.34, 456.21));
        p += dot(p, p + 45.32);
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

    float fbm(vec2 p) {
        return vnoise(p) * 0.55 + vnoise(p * 2.13 + 7.1) * 0.30 + vnoise(p * 4.41 + 19.3) * 0.15;
    }

    float luma_of(vec3 c) {
        return dot(c, vec3(0.2126, 0.7152, 0.0722));
    }

    // Linear light to sRGB display value.
    vec3 encode_srgb(vec3 x) {
        vec3 v = clamp(x, 0.0, 1.0);
        return mix(12.92 * v, 1.055 * pow(max(v, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, v));
    }

    float curve_scalar(float x, int kind) {
        float v = max(0.0, x);
        if (kind == 0) return min(1.0, v);
        if (kind == 1) {
            // Extended Reinhard with white point at 4.0.
            return min(1.0, v * (1.0 + v / 16.0) / (1.0 + v));
        }
        if (kind == 2) {
            // ACES Filmic fit.
            return clamp((v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14), 0.0, 1.0);
        }
        // AgX-like log-stop S-curve.
        float t = clamp((log2(max(v, 0.00001)) + 7.0) / 10.0, 0.0, 1.0);
        float s = t * t * (3.0 - 2.0 * t);
        return pow(max(s, 0.0), 2.2);
    }

    vec3 apply_tonemap(vec3 hdr, int kind) {
        vec3 c = max(hdr, vec3(0.0));
        if (kind == 3) {
            // AgX-like highlight desaturation: hot saturated primaries gracefully desaturate toward cream/white.
            float peak = max(c.r, max(c.g, c.b));
            float l = luma_of(c);
            float w = 0.85 * peak / (peak + 1.5);
            vec3 d = mix(c, vec3(l), w);
            return encode_srgb(vec3(curve_scalar(d.r, 3), curve_scalar(d.g, 3), curve_scalar(d.b, 3)));
        }
        return encode_srgb(vec3(curve_scalar(c.r, kind), curve_scalar(c.g, kind), curve_scalar(c.b, kind)));
    }

    // ---- the scene: four lamps over a wet floor ----
    // The lamps hang in a row. Their light is far above 1.0: a screen cannot show it as it is.
    vec3 lamp_at(int i) {
        float f = float(i);
        return vec3(-3.3 + 2.2 * f, 2.35 + 0.35 * float(i % 2) + 0.05 * sin(u_ctl.x * 1.3 + f), 0.4 + 0.16 * sin(u_ctl.x * 0.9 + f * 1.7));
    }
    vec3 lamp_light(int i) {
        vec3 c = i == 0 ? vec3(28.0, 2.6, 0.4) : i == 1 ? vec3(0.8, 6.5, 24.0) : i == 2 ? vec3(24.0, 10.5, 0.9) : vec3(15.0, 1.4, 24.0);
        return c * (1.0 + 0.06 * sin(u_ctl.x * (3.0 + float(i)) + float(i) * 2.0));
    }

    float round_box(vec3 p, vec3 b, float r) {
        vec3 q = abs(p) - b;
        return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
    }

    // Distance to the nearest thing, and which thing it is: 1 floor, 2 wall, 3 white clay,
    // 4 lamp frame, 5 gold, 10 and up the lamps themselves.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y, 1.0);
        float wall = 2.6 - p.z;
        if (wall < hit.x) hit = vec2(wall, 2.0);
        // A clay shape stands under every lamp.
        float a = length(p - vec3(-3.3, 0.62, 0.2)) - 0.62;
        vec3 q = p - vec3(-1.1, 0.52, 0.5);
        q.xz = mat2(0.80, -0.60, 0.60, 0.80) * q.xz;
        a = min(a, round_box(q, vec3(0.42), 0.09));
        q = p - vec3(1.1, 0.72, 0.2);
        q.xz = mat2(0.88, 0.47, -0.47, 0.88) * q.xz;
        a = min(a, length(vec2(length(q.xy) - 0.52, q.z)) - 0.20);
        q = p - vec3(3.3, 0.0, 0.4);
        a = min(a, max(dot(vec2(length(q.xz), q.y - 1.5), vec2(0.88, 0.47)), -q.y) - 0.03);
        if (a < hit.x) hit = vec2(a, 3.0);
        float g = length(p - vec3(2.2, 0.26, -0.75)) - 0.26;
        g = min(g, length(p - vec3(-2.15, 0.20, -0.8)) - 0.20);
        g = min(g, length(p - vec3(0.1, 0.16, -0.9)) - 0.16);
        if (g < hit.x) hit = vec2(g, 5.0);
        for (int i = 0; i < 4; i++) {
            vec3 l = p - lamp_at(i);
            if (abs(l.x) > 1.0) continue;
            float ball = length(l) - 0.36;
            if (ball < hit.x) hit = vec2(ball, 10.0 + float(i));
            float frame = max(length(l.xz) - 0.20, abs(l.y - 0.38) - 0.08);
            frame = min(frame, max(length(l.xz) - 0.018, 0.38 - l.y));
            for (int k = 0; k < 2; k++) {
                vec2 h = k == 0 ? vec2(length(l.xy), l.z) : vec2(length(l.zy), l.x);
                frame = min(frame, length(vec2(h.x - 0.40, h.y)) - 0.018);
            }
            if (frame < hit.x) hit = vec2(frame, 4.0);
        }
        return hit;
    }

    vec3 facing(vec3 p) {
        vec2 e = vec2(0.002, 0.0);
        return normalize(vec3(scene(p + e.xyy).x - scene(p - e.xyy).x, scene(p + e.yxy).x - scene(p - e.yxy).x, scene(p + e.yyx).x - scene(p - e.yyx).x));
    }

    // March along a ray. Returns the distance and the thing.
    vec2 march(vec3 o, vec3 d, int steps) {
        float t = 0.01;
        for (int i = 0; i < 80; i++) {
            if (i >= steps || t > 16.0) break;
            vec2 hit = scene(o + d * t);
            if (hit.x < 0.002 * (1.0 + t * 0.3)) return vec2(t, hit.y);
            t += hit.x * 0.92;
        }
        return vec2(t, 0.0);
    }

    // Light leaving a surface towards us, in real units: nothing is cut off here.
    vec3 shade(vec3 p, vec3 d, float id) {
        if (id > 9.5) {
            int i = int(id - 9.5);
            float f = max(dot(normalize(p - lamp_at(i)), -d), 0.0);
            return lamp_light(i) * (0.16 + 1.5 * pow(f, 3.0)) + vec3(1.5) * pow(f, 9.0) * 2.0;
        }
        vec3 n = facing(p);
        vec3 paint = vec3(0.80, 0.78, 0.74);
        float gloss = 0.25;
        if (id < 1.5) {
            // Dark tiles.
            vec2 f = abs(fract(p.xz * 0.9) - 0.5);
            paint = vec3(0.13, 0.14, 0.17) * (0.8 + 0.4 * hash21(floor(p.xz * 0.9))) * smoothstep(0.5, 0.485, max(f.x, f.y));
            gloss = 0.6;
        } else if (id < 2.5) {
            // Bricks.
            vec2 b = vec2(p.x * 1.15, p.y * 2.9);
            b.x += 0.5 * mod(floor(b.y), 2.0);
            vec2 f = abs(fract(b) - 0.5);
            float brick = smoothstep(0.49, 0.455, f.x) * smoothstep(0.48, 0.41, f.y);
            float rough = fbm(p.xy * 6.0);
            paint = mix(vec3(0.10), vec3(0.42, 0.34, 0.30) * (0.65 + 0.5 * hash21(floor(b)) + 0.4 * (rough - 0.5)), brick);
            n = normalize(n + vec3((fbm(p.xy * 6.0 + vec2(0.1, 0.0)) - rough) * 1.6, (fbm(p.xy * 6.0 + vec2(0.0, 0.1)) - rough) * 1.6, 0.0));
            gloss = 0.05;
        } else if (id < 4.5 && id > 3.5) {
            paint = vec3(0.05);
        } else if (id > 4.5) {
            paint = vec3(0.9, 0.55, 0.16);
            gloss = 1.0;
        }
        vec3 light = paint * vec3(0.018, 0.024, 0.045);
        for (int i = 0; i < 4; i++) {
            vec3 to = lamp_at(i) - p;
            float far = length(to);
            to /= far;
            vec3 power = lamp_light(i) * 0.30 / (0.25 + far * far);
            light += paint * power * max(dot(n, to), 0.0);
            light += power * gloss * 2.4 * pow(max(dot(n, normalize(to - d)), 0.0), 40.0);
        }
        // Corners get less light.
        float near = clamp(scene(p + n * 0.22).x / 0.22, 0.0, 1.0);
        return light * (0.35 + 0.65 * near);
    }

    vec3 scene_radiance(vec2 p) {
        vec3 o = vec3(0.35 * sin(u_ctl.x * 0.25), 1.75, -7.6);
        vec3 d = normalize(vec3((p.x - 80.0) / 72.0, (50.0 - p.y) / 72.0 - 0.02, 1.52));
        vec2 hit = march(o, d, 80);
        vec3 col = vec3(0.0);
        if (hit.y > 0.5) {
            vec3 at = o + d * hit.x;
            col = shade(at, d, hit.y);
            if (hit.y < 1.5 || (hit.y > 4.5 && hit.y < 5.5)) {
                // The wet floor and the gold balls mirror the room.
                vec3 n = facing(at);
                if (hit.y < 1.5) n = normalize(n + vec3(vnoise(at.xz * 5.0) - 0.5, 0.0, vnoise(at.xz * 5.0 + 20.0) - 0.5) * 0.05);
                vec3 r = reflect(d, n);
                vec2 back = march(at + n * 0.02, r, 40);
                float edge = pow(1.0 - max(dot(n, -d), 0.0), 4.0);
                vec3 tint = hit.y < 1.5 ? vec3(0.10 + 0.6 * edge) : vec3(0.75, 0.45, 0.13);
                if (back.y > 0.5) col += tint * shade(at + r * back.x, r, back.y);
            }
        }
        // Haze round the lamps.
        for (int i = 0; i < 4; i++) {
            vec3 l = lamp_at(i) - o;
            float off = length(l - d * dot(l, d));
            col += lamp_light(i) * (0.010 * exp(-off * 1.7) + 0.05 * exp(-off * off * 9.0));
        }
        return col;
    }

    void main() {
        float exposure = u_ctl.y;
        int kind = int(floor(u_ctl.z + 0.5));
        float split = u_ctl.w;
        vec2 p = uv * vec2(160.0, 100.0);

        vec3 hdr = scene_radiance(p) * exposure;
        vec3 col = p.x < split ? apply_tonemap(hdr, 0) : apply_tonemap(hdr, kind);

        // Crisp anti-aliased split divider with dark contrast edge.
        float div_px = abs(p.x - split) * 6.0;
        col = mix(col, vec3(0.04, 0.05, 0.08), (1.0 - smoothstep(1.4, 3.2, div_px)) * 0.72);
        col = mix(col, vec3(1.0), 1.0 - smoothstep(0.6, 1.5, div_px));

        // Live HDR tone-curve graph overlay card in the bottom-right corner.
        vec2 card_lo = vec2(111.0, 61.0);
        vec2 card_hi = vec2(156.5, 96.5);
        if (p.x >= card_lo.x && p.x <= card_hi.x && p.y >= card_lo.y && p.y <= card_hi.y) {
            vec3 card = mix(col * 0.18, vec3(0.045, 0.050, 0.075), 0.88);
            vec2 pad_lo = card_lo + vec2(3.0, 3.5);
            vec2 pad_hi = card_hi - vec2(2.5, 3.0);
            vec2 g = (p - pad_lo) / (pad_hi - pad_lo);

            // Crisp card border.
            float b_dist = min(min(p.x - card_lo.x, card_hi.x - p.x), min(p.y - card_lo.y, card_hi.y - p.y)) * 6.0;
            card = mix(vec3(0.32, 0.36, 0.48), card, smoothstep(0.8, 1.8, b_dist));

            if (g.x >= 0.0 && g.x <= 1.0 && g.y >= 0.0 && g.y <= 1.0) {
                float u_in = g.x * 6.0;       // Linear input 0..6
                float v_out = 1.0 - g.y;      // Display output 0..1

                // Subtle chart gridlines.
                float gx = abs(fract(u_in) - 0.5);
                float gy = abs(fract(v_out * 4.0) - 0.5);
                if (gx > 0.47 || gy > 0.46) card = mix(card, vec3(0.18, 0.20, 0.28), 0.55);

                // Dashed reference line at display ceiling y = 1.0 and input x = 1.0.
                float x1_dist = abs(u_in - 1.0) * 6.0 * (pad_hi.x - pad_lo.x) / 6.0;
                if (x1_dist < 1.0 && mod(floor(p.y * 3.0), 2.0) < 0.5) {
                    card = mix(card, vec3(0.38, 0.42, 0.56), 0.7);
                }

                // Clip curve (coral-red) with slope-corrected constant thickness.
                float y_clip = curve_scalar(u_in, 0);
                float s_clip = u_in < 1.0 ? 6.0 : 0.0;
                float d_clip = abs(v_out - y_clip) / sqrt(1.0 + s_clip * s_clip * 0.22);
                card = mix(card, vec3(1.0, 0.30, 0.36), (1.0 - smoothstep(0.015, 0.032, d_clip)) * 0.92);

                // Selected tone curve (luminous gold) with finite-difference slope correction.
                float y_cur = curve_scalar(u_in, kind);
                float y_cur2 = curve_scalar(u_in + 0.05, kind);
                float s_cur = (y_cur2 - y_cur) / 0.05;
                float d_cur = abs(v_out - y_cur) / sqrt(1.0 + s_cur * s_cur * 0.22);
                card = mix(card, vec3(1.0, 0.90, 0.34), 1.0 - smoothstep(0.016, 0.034, d_cur));

                // Glowing live exposure operating-point dot on the active curve.
                float ex_u = clamp(exposure, 0.05, 5.9);
                float ex_y = curve_scalar(ex_u, kind);
                vec2 dot_d = vec2((u_in - ex_u) * 0.22, v_out - ex_y);
                float d_dot = length(dot_d);
                card = mix(card, vec3(1.0, 1.0, 0.95), 1.0 - smoothstep(0.032, 0.052, d_dot));
            }
            col = card;
        }

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers { u_ctl: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;
var manual = false;
var last_exposure = 1.0;
var last_curve = 2.0;

export "tone-mapping" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(TONE_FS);
        built = true;
    }

    let slider = clamp(number_control("exposure", 1.0), 0.25, 4.0);
    let kind = clamp(number_control("curve", 2.0), 0.0, 3.0) as i64;
    if (slider != last_exposure || kind as f64 != last_curve) && time > 0.2 { manual = true; }
    last_exposure = slider;
    last_curve = kind as f64;
    let exposure = if manual { slider } else { 1.3 + 0.8 * sin(time * 0.7) };
    let split = if hover { clamp(px, 4.0, 156.0) } else { 80.0 + 50.0 * sin(time * 0.35) };

    fill_screen(effect, Numbers {
        float4 { time as f32, exposure as f32, kind as f32, split as f32 },
    });

    // Crisp side labels where space permits.
    if split > 28.0 {
        opacity(0.72);
        round_rect(3.0, 3.0, 23.0, 7.6, 2.0, "#0b0d18");
        opacity(1.0);
        label("CLIPPED", 5.2, 4.9, RED, 3.7, 0.0);
    }
    if split < 126.0 {
        opacity(0.72);
        round_rect(128.0, 3.0, 29.0, 7.6, 2.0, "#0b0d18");
        opacity(1.0);
        if kind == 0 {
            label("CLIP", 154.5, 4.9, RED, 3.7, 2.0);
        } else if kind == 1 {
            label("REINHARD", 154.5, 4.9, GOLD, 3.7, 2.0);
        } else if kind == 2 {
            label("ACES", 154.5, 4.9, GOLD, 3.7, 2.0);
        } else {
            label("AgX-LIKE", 154.5, 4.9, GOLD, 3.7, 2.0);
        }
    }
}
