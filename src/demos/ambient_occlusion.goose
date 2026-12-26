namespace ambient_occlusion_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// A quiet corner with a cat in it. Left of the divider the light from all around is the same
// everywhere. Right of it, corners and undersides see less of that light.
let NOOK = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_frame;   // time, x of the ball of yarn, divider, how far it has rolled
        vec4 u_flags;   // occlusion on, contact shadow on, show only the occlusion
        vec4 u_param;   // radius, strength
    };
    """, sculpt::TOOLS, """
    const vec3 YARN = vec3(0.0, 0.34, -1.15);

    // 1 floor, 2 wall, 3 wood, 4 armchair, 5 cushion, 6 books, 7 rug, 8 pot, 9 leaves, 10 cat, 11 yarn, 12 lamp shade,
    // 13 brass, 14 crate, 15 window, 16 mug, 17 curtain, 18 paper.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y, 1.0);
        near(hit, 2.6 - p.z, 2.0);
        near(hit, 4.1 - abs(p.x), 2.0);
        near(hit, min(box(p - vec3(0.0, 0.13, 2.58), vec3(5.0, 0.15, 0.07), 0.02), box(vec3(abs(p.x) - 4.08, p.y - 0.13, p.z), vec3(0.07, 0.15, 5.0), 0.02)), 3.1);
        // A round rug with a thick border.
        vec3 q = p - vec3(0.1, 0.0, -0.1);
        near(hit, can(q - vec3(0.0, 0.03, 0.0), 1.95, 0.035, 0.03), 7.0);
        // The armchair.
        q = p - vec3(0.55, 0.0, 1.15);
        q.xz = turn(-0.22) * q.xz;
        float d = length(q - vec3(0.0, 0.8, 0.0)) - 1.5;
        if (d < 0.5) {
            vec3 m = vec3(abs(q.x), q.y, q.z);
            d = box(q - vec3(0.0, 0.42, 0.0), vec3(0.78, 0.20, 0.72), 0.12);
            vec3 b = q - vec3(0.0, 1.05, 0.62);
            b.yz = turn(0.16) * b.yz;
            float buttons = length(vec2(mod(b.x + 0.16, 0.32) - 0.16, mod(b.y + 0.02, 0.32) - 0.16));
            d = blend(d, box(b, vec3(0.80, 0.80, 0.17), 0.16) + 0.035 * smoothstep(0.10, 0.0, buttons) * step(b.z, 0.0), 0.08);
            d = blend(d, limb(m, vec3(0.80, 0.82, -0.62), vec3(0.80, 0.86, 0.45), 0.17, 0.18), 0.05);
            d = min(d, box(m - vec3(0.80, 0.50, -0.05), vec3(0.13, 0.34, 0.62), 0.09));
            d = blend(d, limb(m, vec3(0.80, 0.86, 0.45), vec3(0.72, 1.55, 0.60), 0.18, 0.15), 0.08);
            near(hit, d, 4.0);
            near(hit, box(q - vec3(0.0, 0.68, -0.08), vec3(0.62, 0.13, 0.62), 0.11), 4.1);
            near(hit, limb(vec3(m.x, q.y, abs(q.z)), vec3(0.62, 0.0, 0.58), vec3(0.62, 0.25, 0.55), 0.045, 0.07), 3.0);
            b = q - vec3(0.24, 1.08, 0.30);
            b.xy = turn(0.35) * b.xy;
            b.yz = turn(0.25) * b.yz;
            near(hit, egg(b, vec3(0.36, 0.34, 0.15)) * 0.8, 5.0);
        } else near(hit, d, 4.0);
        // The cat sleeps curled up on the crates.
        q = p - vec3(-2.55, 0.42, 0.62);
        q.xz = turn(0.28) * q.xz;
        for (int i = 0; i < 2; i++) {
            float s = i == 0 ? 0.42 : 0.30;
            vec3 c = i == 0 ? q : q - vec3(0.86, -0.12, -0.42);
            if (i == 1) c.xz = turn(-0.5) * c.xz;
            float slat = 0.022 * smoothstep(0.06, 0.02, abs(mod(c.y + s, s * 0.667) - s * 0.333) * -1.0 + s * 0.333);
            vec3 m = abs(c);
            near(hit, min(box(c, vec3(s - 0.03), 0.02) + slat, box(vec3(m.x - s + 0.05, c.y, m.z - s + 0.05), vec3(0.06, s, 0.06), 0.015)), 14.0);
        }
        q -= vec3(0.0, 0.42, 0.0);
        d = length(q - vec3(0.0, 0.15, 0.0)) - 0.55;
        if (d < 0.3) {
            float breath = 0.012 * sin(u_frame.x * 1.6);
            float r = length(q.xz * vec2(1.0, 1.15));
            d = length(vec2(r - 0.20, q.y - 0.15)) - 0.145 - breath;
            d = blend(d, egg(q - vec3(0.02, 0.14, 0.05), vec3(0.24, 0.17 + breath, 0.22)), 0.08);
            vec3 h = q - vec3(-0.20, 0.20, -0.20);
            h.xz = turn(0.5) * h.xz;
            vec3 m = vec3(h.xy, abs(h.z));
            d = blend(d, egg(h, vec3(0.145, 0.115, 0.13)), 0.04);
            d = blend(d, limb(m, vec3(0.02, 0.07, 0.075), vec3(0.03, 0.185, 0.105), 0.05, 0.012), 0.02);
            float a = atan(q.z, q.x);
            d = blend(d, length(vec2(r - 0.35, q.y - 0.07)) - 0.055 * smoothstep(1.9, 0.3, abs(a + 0.4)), 0.02);
            near(hit, d * 0.9, 10.0);
        } else near(hit, d, 10.0);
        // The ball of yarn with its loose end.
        q = p - vec3(u_frame.y, YARN.y, YARN.z);
        d = length(q) - 0.34;
        if (d < 0.1) {
            vec3 w = q;
            w.xy = turn(u_frame.w) * w.xy;
            vec3 g = abs(w);
            float k = g.x > g.y && g.x > g.z ? w.y + w.z * 0.6 : g.y > g.z ? w.z + w.x * 0.6 : w.x + w.y * 0.6;
            d += 0.016 * sin(k * 58.0);
        }
        near(hit, d * 0.85, 11.0);
        near(hit, length(vec2(p.y - 0.085, p.z - YARN.z - 0.2 * sin(p.x * 3.0))) * 0.8 - 0.018 + max(p.x - u_frame.y, 0.0), 11.0);
        // Shelves full of books.
        q = p - vec3(-2.35, 1.95, 2.4);
        d = box(q, vec3(1.25, 0.62, 0.36), 0.0);
        if (d < 0.4) {
            vec3 m = vec3(q.x, abs(q.y) - 0.52, q.z);
            near(hit, min(box(m, vec3(1.25, 0.045, 0.34), 0.015), box(vec3(abs(q.x) - 1.05, q.y, q.z), vec3(0.05, 0.6, 0.22), 0.01)), 3.0);
            for (int i = 0; i < 2; i++) {
                float y = q.y + (i == 0 ? 0.475 : -0.565), x = q.x + (i == 0 ? 0.0 : 3.7), id = floor(x / 0.135);
                float h = hash11(id + 13.0), tall = 0.24 + 0.13 * h;
                float gone = step(0.86, hash11(id * 1.7 + 4.0)) + step(1.05, abs((id + 0.5) * 0.135 - (i == 0 ? 0.0 : 3.7)));
                vec3 b = vec3(x - (id + 0.5) * 0.135, y - tall, q.z + 0.02 * h);
                if (gone < 0.5) near(hit, box(b, vec3(0.058, tall, 0.20 + 0.05 * h), 0.018) * 0.85, 6.0);
                else near(hit, max(max(0.0675 - abs(b.x), 0.0) + 0.02, box(vec3(q.x, y - 0.3, q.z), vec3(1.0, 0.36, 0.25), 0.0)), 0.0);
            }
        } else near(hit, d - 0.2, 6.0);
        // A side table with a mug and an open book; a lamp that stands behind.
        q = p - vec3(2.55, 0.0, 0.55);
        near(hit, can(q - vec3(0.0, 0.80, 0.0), 0.50, 0.04, 0.02), 3.0);
        near(hit, can(q - vec3(0.0, 0.42, 0.0), 0.055 + 0.03 * cos(q.y * 9.0), 0.40, 0.02), 3.0);
        near(hit, max(length(vec2(length(q.xz) - 0.10, q.y + 0.02)) - 0.20, -q.y) * 0.9, 3.0);
        near(hit, max(can(q - vec3(-0.18, 0.95, -0.12), 0.095, 0.11, 0.02), -can(q - vec3(-0.18, 1.0, -0.12), 0.075, 0.12, 0.0)), 16.0);
        near(hit, length(vec2(length(q.xy - vec2(-0.29, 0.95)) - 0.055, q.z + 0.12)) - 0.017, 16.0);
        vec3 b = q - vec3(0.17, 0.86, 0.05);
        b.xz = turn(0.4) * b.xz;
        near(hit, box(b - vec3(0.0, 0.03 * sin(min(abs(b.x), 0.2) * 12.0), 0.0), vec3(0.21, 0.018, 0.15), 0.01) * 0.7, 18.0);
        q = p - vec3(2.75, 0.0, 1.85);
        near(hit, min(can(q - vec3(0.0, 0.04, 0.0), 0.32, 0.04, 0.03), can(q - vec3(0.0, 1.2, 0.0), 0.028, 1.2, 0.01)), 13.0);
        near(hit, max(abs(length(q.xz) - 0.52 + 0.42 * (q.y - 2.35)) - 0.015, abs(q.y - 2.5) - 0.28) * 0.8, 12.0);
        // A plant in the far corner.
        q = p - vec3(3.45, 0.0, -0.55);
        near(hit, can(q - vec3(0.0, 0.28, 0.0), 0.24 + 0.16 * q.y, 0.28, 0.04), 8.0);
        near(hit, hoop(q - vec3(0.0, 0.55, 0.0), 0.32, 0.05), 8.0);
        d = length(q - vec3(0.0, 1.15, 0.0)) - 1.05;
        if (d < 0.2) {
            float r = length(q.xz), a = atan(q.z, q.x);
            for (int i = 0; i < 2; i++) {
                float w = 1.0471976, id = floor(a / w + 0.5 * float(i) + 0.5), al = a - (id - 0.5 * float(i)) * w;
                vec2 l = r * vec2(cos(al), sin(al));
                float s = clamp(l.x / 0.9, 0.0, 1.0), up = 0.6 + (1.25 - 0.55 * float(i)) * sin(s * 2.2) * 0.75;
                float wide = 0.20 * sqrt(max(s - 0.25, 0.0) * max(1.0 - s, 0.0)) * 2.8 + 0.014;
                near(hit, max(max(abs(q.y - up + abs(l.y) * 0.25) - 0.014, abs(l.y) - wide), l.x - 0.9) * 0.45, 9.0);
            }
        } else near(hit, d, 9.0);
        // A round window with a frame and two curtains.
        q = p - vec3(0.55, 2.55, 2.6);
        d = length(q.xy);
        near(hit, max(abs(d - 0.66) - 0.08, abs(q.z) - 0.10) - 0.01, 3.1);
        near(hit, max(min(abs(q.x), abs(q.y)) - 0.025, max(d - 0.66, abs(q.z) - 0.06)), 3.1);
        near(hit, max(d - 0.64, abs(q.z) - 0.02), 15.0);
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 paint_of(float kind, vec3 p, vec3 n, out float glow) {
        glow = 0.0;
        if (kind < 1.5) {
            float board = floor(p.x / 0.42), z = p.z + hash11(board + 3.0) * 4.0;
            vec3 c = mix(vec3(0.62, 0.36, 0.19), vec3(0.78, 0.50, 0.28), hash21(vec2(board, floor(z / 2.4)))) * (0.85 + 0.25 * fbm(vec2(p.x * 9.0, z * 0.9)));
            return c * (min(min(fract(p.x / 0.42), 1.0 - fract(p.x / 0.42)) * 0.42, min(fract(z / 2.4), 1.0 - fract(z / 2.4)) * 2.4) < 0.007 ? 0.55 : 1.0);
        }
        if (kind < 2.5) {
            // Sage wallpaper with small sprigs above, panels below.
            vec2 q = vec2(abs(n.x) > 0.5 ? p.z : p.x, p.y);
            if (q.y < 1.02) { vec2 g = abs(fract(vec2(q.x / 0.8, 0.0)) - 0.5); return vec3(0.80, 0.82, 0.76) * (abs(g.x - 0.40) < 0.012 || abs(q.y - 0.97) < 0.02 ? 0.80 : 1.0); }
            vec2 g = q * 2.4;
            g.x += 0.5 * mod(floor(g.y), 2.0);
            g = fract(g) - 0.5;
            float leaf = min(length(vec2(abs(g.x) - 0.09, g.y - 0.04) * vec2(1.0, 1.7)) - 0.07, max(abs(g.x) - 0.012, abs(g.y + 0.05) - 0.14));
            return leaf < 0.0 ? vec3(0.72, 0.76, 0.60) : vec3(0.42, 0.58, 0.52);
        }
        if (kind < 3.05) return vec3(0.52, 0.30, 0.17) * (0.8 + 0.4 * fbm(vec2(p.x * 2.0, p.y * 14.0 + p.z * 9.0)));
        if (kind < 3.5) return vec3(0.90, 0.88, 0.80);
        if (kind < 4.5) return (kind < 4.05 ? vec3(0.86, 0.36, 0.24) : vec3(0.92, 0.44, 0.30)) * (0.94 + 0.12 * vnoise(p.xy * 60.0 + p.z * 40.0));
        if (kind < 5.5) return fract((p.x + p.y) * 6.0) > 0.5 ? vec3(0.97, 0.80, 0.42) : vec3(0.98, 0.94, 0.84);
        if (kind < 6.5) {
            float x = p.x + 2.35 + (p.y < 1.95 ? 0.0 : 3.7), id = floor(x / 0.135), h = hash11(id * 2.3 + 1.0);
            vec3 c = h < 0.2 ? vec3(0.85, 0.33, 0.25) : h < 0.4 ? vec3(0.95, 0.76, 0.38) : h < 0.6 ? vec3(0.22, 0.45, 0.55) : h < 0.8 ? vec3(0.92, 0.88, 0.78) : vec3(0.35, 0.55, 0.38);
            float y = fract((p.y - 1.475) / 1.04) * 1.04;
            return abs(y - 0.12) < 0.02 || abs(y - 0.36) < 0.012 ? c * 0.6 + 0.3 : c;
        }
        if (kind < 7.5) {
            float r = length(p.xz - vec2(0.1, -0.1)), a = atan(p.z + 0.1, p.x - 0.1);
            float petals = 1.0 + 0.16 * cos(a * 12.0);
            vec3 c = r > 1.72 ? vec3(0.20, 0.32, 0.46) : r > 1.55 ? vec3(0.96, 0.90, 0.78) : r * petals > 1.12 ? vec3(0.32, 0.52, 0.62) : r * petals > 0.98 ? vec3(0.96, 0.76, 0.42) : r * petals > 0.52 ? vec3(0.94, 0.88, 0.76) : vec3(0.82, 0.36, 0.28);
            return c * (0.9 + 0.2 * sin(r * 130.0) * 0.5);
        }
        if (kind < 8.5) return abs(p.y - 0.30) < 0.06 ? vec3(0.96, 0.92, 0.84) : vec3(0.30, 0.50, 0.62);
        if (kind < 9.5) return mix(vec3(0.20, 0.45, 0.26), vec3(0.42, 0.68, 0.34), vnoise(p.xz * 12.0));
        if (kind < 10.5) {
            float band = sin(p.x * 22.0 + 4.0 * sin(p.z * 7.0) + p.y * 10.0);
            return band > 0.45 ? vec3(0.78, 0.44, 0.20) : vec3(0.95, 0.66, 0.36);
        }
        if (kind < 11.5) return vec3(0.92, 0.30, 0.42);
        if (kind < 12.5) { glow = 0.55; return vec3(1.0, 0.86, 0.60); }
        if (kind < 13.5) return vec3(0.80, 0.60, 0.30);
        if (kind < 14.5) return vec3(0.80, 0.58, 0.34) * (0.82 + 0.35 * fbm(vec2(p.x + p.z, p.y * 6.0) * 4.0));
        if (kind < 15.5) { glow = 1.0; return mix(vec3(0.98, 0.95, 0.86), vec3(0.62, 0.86, 0.98), smoothstep(2.0, 3.1, p.y)); }
        if (kind < 16.5) return vec3(0.97, 0.94, 0.88);
        return vec3(0.98, 0.95, 0.86) * (abs(fract((p.x + p.z * 0.4) * 28.0) - 0.5) < 0.12 ? 0.8 : 1.0);
    }
    // How much of the surroundings is hidden from this point: walk out along the surface's direction and
    // four slanted ones. Finding something nearer than the distance walked means that it is in the way.
    float hidden(vec3 p, vec3 n, float reach) {
        vec3 a = normalize(cross(n, abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0))), b = cross(n, a);
        float sum = 0.0, all = 0.0;
        for (int i = 0; i < 5; i++) {
            vec3 way = i == 0 ? n : normalize(n + 0.95 * (i == 1 ? a : i == 2 ? -a : i == 3 ? b : -b));
            float ideal = dot(way, n);
            for (int j = 1; j < 4; j++) {
                float h = reach * float(j * j) / 9.0 + 0.012, w = 1.0 / float(j);
                sum += w * clamp(1.0 - scene(p + way * h).x / (h * ideal), 0.0, 1.0);
                all += w;
            }
        }
        return sum / all;
    }
    void main() {
        vec3 o = vec3(0.15, 2.45, -4.7), d = looking(uv, 0.20, 1.02);
        vec2 hit = march(o, d, 2.0, 14.0, 110);
        vec3 p = o + d * hit.x, n = facing(p, 0.003);
        float glow;
        vec3 paint = paint_of(hit.y, p, n, glow);
        // The same soft light from everywhere, a little more of it from the window side. No cast shadows.
        vec3 lit = mix(vec3(0.74, 0.70, 0.72), vec3(1.0, 0.98, 0.94), 0.5 + 0.5 * n.y);
        lit += vec3(0.24, 0.20, 0.12) * max(dot(n, normalize(vec3(-0.45, 0.6, -0.65))), 0.0);
        float occ = 1.0, blob = 1.0;
        if (uv.x >= u_frame.z) {
            if (u_flags.x > 0.5) occ = 1.0 - clamp(u_param.y * hidden(p, n, u_param.x * 1.3), 0.0, 0.94);
            if (u_flags.y > 0.5 && n.y > 0.7 && p.y < 0.09) {
                // The cheap version: a dark blob drawn on the floor under each thing that stands on it.
                vec2 q = p.xz;
                float away = 1.6 * length(q - vec2(u_frame.y, YARN.z - 0.04)) - 0.22;
                away = min(away, max(abs(q.x - 0.55), abs(q.y - 1.15)) * 1.0 - 0.72);
                away = min(away, length((q - vec2(-2.55, 0.62)) / 0.9) - 0.45);
                away = min(away, length((q - vec2(-1.62, 0.45)) / 0.7) - 0.4);
                away = min(away, min(length(q - vec2(2.55, 0.55)), length(q - vec2(2.75, 1.85))) - 0.20);
                away = min(away, length(q - vec2(3.45, -0.55)) - 0.24);
                blob = 1.0 - 0.55 * min(u_param.y, 1.3) * exp(-max(away, 0.0) * 4.2);
            }
        }
        vec3 col;
        // Light that has bounced around in a corner picks up the colours there, so it is not plain grey.
        vec3 tint = pow(vec3(occ * blob), vec3(1.0, 1.12, 1.18));
        if (u_flags.z > 0.5) col = vec3(0.95) * occ * blob;
        else col = mix(paint * lit * tint, paint, glow);
        // A soft bloom round the lamp and the window.
        if (u_flags.z < 0.5) {
            vec3 lamp = vec3(2.75, 2.45, 1.85) - o, pane = vec3(0.55, 2.55, 2.6) - o;
            col += vec3(0.30, 0.19, 0.07) * exp(-3.0 * length(cross(lamp, d))) + vec3(0.12, 0.12, 0.10) * exp(-2.2 * length(cross(pane, d)));
        }
        float bar = abs(uv.x - u_frame.z) * 160.0;
        col = mix(col, vec3(1.0), smoothstep(0.45, 0.25, bar));
        float knob = length((uv - vec2(u_frame.z, 0.93)) * vec2(160.0, 100.0));
        col = mix(col, vec3(0.16, 0.15, 0.2), smoothstep(3.6, 3.3, knob));
        col = mix(col, vec3(1.0), smoothstep(3.0, 2.8, knob));
        vec2 k = (uv - vec2(u_frame.z, 0.93)) * vec2(160.0, 100.0);
        col = mix(col, vec3(0.16, 0.15, 0.2), smoothstep(0.1, -0.1, max(abs(abs(k.x) - 1.2) + abs(k.y) * 0.7 - 0.75, 0.55 - abs(k.x))));
        color = vec4(col + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_frame: float4, u_flags: float4, u_param: float4 }

var effect = gfx::Pipeline { 0 };

export "ambient-occlusion" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(NOOK); }
    // The yarn rolls without slipping: it turns by the distance over its radius.
    let ball = 0.1 + 1.05 * sin(time * 0.7);
    let split = if hover { clamp(px / 160.0, 0.0, 1.0) } else { 0.5 + 0.3125 * sin(time * 0.45 + 0.6) };
    fill_screen_smooth(effect, Numbers {
        float4 { time as f32, ball as f32, split as f32, (0 - ball / 0.34) as f32 },
        float4 {
            if toggle("ao") { 1.0 } else { 0.0 },
            if toggle("contact") { 1.0 } else { 0.0 },
            if toggle("only") { 1.0 } else { 0.0 },
            0.0,
        },
        float4 { number_control("radius", 0.6) as f32, number_control("strength", 1.0) as f32, 0.0, 0.0 },
    });
}
