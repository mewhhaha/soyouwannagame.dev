namespace light_shafts_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// LIMBO-style atmospheric monochrome forest rendered at 960x600 on the GPU.
// Layered dark pine silhouettes, gnarled branches, misty clearing, a silhouetted boy
// with tiny glowing eyes, and screen-space radial volumetric light shafts with occlusion.

// The shafts ask the same question over and over: how much moonlight gets through here? The trees
// and the boy are slow to work out, so answer it once for every spot, on a small picture. A shaft
// then only has to read that picture along its way.
let OPEN_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;   // time, light x, light y, 24fps frame
        vec4 u_ctl;    // length, strength, fog, grain
    };

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float hash11(float p) {
        p = fract(p * 0.1031);
        p *= p + 33.33;
        p *= p + p;
        return fract(p);
    }

    float vnoise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(
            mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
            mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x),
            u.y
        );
    }

    float fbm(vec2 p) {
        float v = 0.0;
        float a = 0.5;
        mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);
        for (int i = 0; i < 4; i++) {
            v += a * vnoise(p);
            p = rot * p * 2.03 + vec2(13.1, 7.7);
            a *= 0.5;
        }
        return v;
    }

    // Distance to a tapered segment from a to b with radii ra..rb.
    float sd_taper(vec2 p, vec2 a, vec2 b, float ra, float rb) {
        vec2 pa = p - a;
        vec2 ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
        return length(pa - ba * h) - mix(ra, rb, h);
    }

    // Irregular bark wobble for tree trunks.
    float trunk_sd(vec2 p, float bx, float w, float gnd, float lean, float seed) {
        float h = clamp((gnd - p.y) / max(gnd + 8.0, 1.0), 0.0, 1.0);
        float cx = bx + lean * h + 0.55 * sin(p.y * 0.11 + seed) + 0.25 * sin(p.y * 0.29 + seed * 2.3);
        float halfw = w * mix(0.62, 0.34, h) * (1.0 + 0.12 * sin(p.y * 0.45 + seed * 4.1));
        // Root flare near ground.
        halfw += w * 0.28 * pow(max(1.0 - h * 5.0, 0.0), 2.0);
        float dx = abs(p.x - cx) - halfw;
        float dy = p.y - gnd - 2.0;
        return max(dx, dy);
    }

    // Ground contour helpers.
    float far_gnd(float x) {
        return 68.5 - 2.4 * sin(x * 0.025 + 0.4) - 1.2 * sin(x * 0.07 - 1.1);
    }
    float mid_gnd(float x) {
        return 75.5 - 2.2 * sin(x * 0.032 - 0.5) + 1.1 * sin(x * 0.085 + 2.0);
    }
    float near_gnd(float x) {
        return 85.2 - 1.4 * sin(x * 0.028 + 1.2) + 0.7 * sin(x * 0.09 - 0.4) + 0.25 * sin(x * 0.27);
    }

    // Far forest layer SDF (< 0 means solid).
    float sd_far(vec2 p) {
        float d = far_gnd(p.x) - p.y;
        float xs[7] = float[7](7.0, 30.0, 54.0, 79.0, 105.0, 129.0, 152.0);
        for (int i = 0; i < 7; i++) {
            float fi = float(i);
            float bx = xs[i] + 2.0 * sin(fi * 2.3);
            float ln = 2.4 * sin(fi * 1.7);
            float g = far_gnd(bx);
            d = min(d, trunk_sd(p, bx, 3.6 + 0.5 * sin(fi * 3.1), g, ln, fi * 5.7));
            // High conifer boughs.
            for (int b = 0; b < 2; b++) {
                float by = 14.0 + fi * 3.2 + float(b) * 14.0;
                float side = (mod(fi + float(b), 2.0) < 0.5) ? 1.0 : -1.0;
                vec2 a = vec2(bx + ln * (1.0 - by / g), by);
                vec2 e = a + vec2(side * (9.0 + 3.0 * sin(fi + float(b))), -4.5 + float(b) * 2.5);
                d = min(d, sd_taper(p, a, e, 0.9, 0.2));
            }
        }
        return d;
    }

    // Mid forest layer SDF (< 0 means solid).
    float sd_mid(vec2 p) {
        float d = mid_gnd(p.x) - p.y;
        float xs[5] = float[5](18.0, 48.0, 88.0, 117.0, 141.0);
        for (int i = 0; i < 5; i++) {
            float fi = float(i);
            float bx = xs[i];
            float ln = 3.2 * sin(fi * 2.9 + 0.5);
            float g = mid_gnd(bx);
            float tw = 6.2 + 1.2 * sin(fi * 2.1);
            d = min(d, trunk_sd(p, bx, tw, g, ln, fi * 9.3 + 2.0));
            // Twisted branches.
            float side = (mod(fi, 2.0) < 0.5) ? 1.0 : -1.0;
            float by1 = 24.0 + 7.5 * mod(fi, 3.0);
            vec2 a1 = vec2(bx + ln * (1.0 - by1 / g), by1);
            vec2 m1 = a1 + vec2(side * 8.0, -3.5);
            vec2 e1 = m1 + vec2(side * 7.5, -5.0);
            d = min(d, sd_taper(p, a1, m1, 1.5, 0.85));
            d = min(d, sd_taper(p, m1, e1, 0.85, 0.25));
            // Secondary fork twig.
            vec2 e2 = m1 + vec2(side * 5.0, 2.2);
            d = min(d, sd_taper(p, m1, e2, 0.65, 0.18));
        }
        // Overhead tangled canopy silhouette along top edge.
        float canopy = p.y - (4.5 + 3.5 * sin(p.x * 0.08 + 0.7) + 2.2 * sin(p.x * 0.21) + 1.2 * sin(p.x * 0.48));
        d = min(d, canopy);
        return d;
    }

    // Near foreground layer SDF (< 0 means solid).
    float sd_near(vec2 p, float t) {
        float g = near_gnd(p.x);
        float d = g - p.y;
        // Three dramatic foreground trunks.
        d = min(d, trunk_sd(p, 5.0, 12.5, 102.0, -1.2, 1.1));
        d = min(d, trunk_sd(p, 67.5, 8.2, 102.0, 1.8, 4.7));
        d = min(d, trunk_sd(p, 152.0, 13.5, 102.0, 0.8, 8.3));
        // Overhanging gnarled branches from hero mid-left trunk & right trunk.
        d = min(d, sd_taper(p, vec2(68.2, 23.0), vec2(77.0, 17.5), 1.9, 1.0));
        d = min(d, sd_taper(p, vec2(77.0, 17.5), vec2(86.0, 11.5), 1.0, 0.3));
        d = min(d, sd_taper(p, vec2(74.5, 19.0), vec2(80.5, 22.0), 0.75, 0.2));
        d = min(d, sd_taper(p, vec2(67.8, 39.0), vec2(59.0, 34.5), 1.5, 0.7));
        d = min(d, sd_taper(p, vec2(59.0, 34.5), vec2(51.5, 30.5), 0.7, 0.22));
        d = min(d, sd_taper(p, vec2(150.0, 18.0), vec2(137.0, 14.5), 2.3, 1.0));
        d = min(d, sd_taper(p, vec2(137.0, 14.5), vec2(126.5, 11.0), 1.0, 0.28));
        d = min(d, sd_taper(p, vec2(7.0, 26.0), vec2(18.0, 20.5), 2.0, 0.45));
        // Swaying silhouetted grass tufts along the foreground path.
        if (p.y > g - 9.0 && p.y < g + 2.0) {
            float cell = floor(p.x / 2.2);
            for (int k = -1; k <= 1; k++) {
                float id = cell + float(k);
                float gx = (id + 0.5) * 2.2 + (hash11(id * 3.7) - 0.5) * 1.4;
                float gh = 2.0 + 4.8 * hash11(id * 7.1 + 1.3);
                float sway = (hash11(id * 5.3 + 2.1) - 0.5) * 2.6 + 1.1 * sin(t * 1.4 + id * 0.9);
                float gy = near_gnd(gx);
                d = min(d, sd_taper(p, vec2(gx, gy + 0.5), vec2(gx + sway, gy - gh), 0.36, 0.05));
            }
        }
        return d;
    }

    // LIMBO boy silhouette SDF (walking left to right across the foreground path).
    // Returns vec2(body_sd, eye_glow).
    vec2 sd_boy(vec2 p, float t) {
        float bx = -14.0 + mod(t * 8.0, 190.0);
        float gy = near_gnd(bx) + 0.4;
        float wp = t * 5.4;
        float stride = sin(wp);
        float bob = abs(cos(wp)) * 0.75;
        vec2 hip = vec2(bx, gy - 6.8 - bob);
        vec2 shoulder = vec2(bx + 0.55, gy - 12.6 - bob);
        vec2 head_c = vec2(bx + 0.95, gy - 16.0 - bob);

        float d = 999.0;
        // Head (iconic slightly large Playdead silhouette).
        d = min(d, length((p - head_c) * vec2(1.0, 0.94)) - 2.65);
        // Messy spiky hair tufts on crown & back of head.
        d = min(d, sd_taper(p, head_c + vec2(-1.6, -1.5), head_c + vec2(-3.3, -2.5), 0.9, 0.12));
        d = min(d, sd_taper(p, head_c + vec2(-0.5, -2.1), head_c + vec2(-1.5, -3.6), 0.85, 0.1));
        d = min(d, sd_taper(p, head_c + vec2(0.8, -2.0), head_c + vec2(1.5, -3.3), 0.75, 0.1));
        d = min(d, sd_taper(p, head_c + vec2(-2.1, -0.3), head_c + vec2(-3.4, -0.5), 0.7, 0.12));
        // Neck & hunched tunic torso.
        d = min(d, sd_taper(p, head_c + vec2(-0.2, 2.2), shoulder, 0.85, 1.1));
        d = min(d, sd_taper(p, shoulder + vec2(-0.1, 0.2), hip + vec2(-0.2, -0.4), 1.85, 2.15));
        // Legs (two-segment stride).
        float l1 = stride * 3.1;
        float lift1 = max(0.0, cos(wp)) * 1.1;
        vec2 knee1 = hip + vec2(l1 * 0.55 + 0.45, 3.2 - lift1 * 0.4);
        vec2 foot1 = vec2(bx + l1, gy - lift1);
        d = min(d, sd_taper(p, hip, knee1, 1.05, 0.78));
        d = min(d, sd_taper(p, knee1, foot1, 0.75, 0.52));

        float l2 = -stride * 3.1;
        float lift2 = max(0.0, -cos(wp)) * 1.1;
        vec2 knee2 = hip + vec2(l2 * 0.55 + 0.45, 3.2 - lift2 * 0.4);
        vec2 foot2 = vec2(bx + l2, gy - lift2);
        d = min(d, sd_taper(p, hip, knee2, 1.05, 0.78));
        d = min(d, sd_taper(p, knee2, foot2, 0.75, 0.52));

        // Swinging arms.
        vec2 hand1 = shoulder + vec2(-stride * 2.4 + 0.3, 4.9 - abs(stride) * 0.4);
        vec2 hand2 = shoulder + vec2(stride * 2.4 + 0.5, 4.7 - abs(stride) * 0.4);
        d = min(d, sd_taper(p, shoulder, hand1, 0.72, 0.45));
        d = min(d, sd_taper(p, shoulder, hand2, 0.72, 0.45));

        // Tiny glowing white eyes (facing right).
        vec2 e_far = head_c + vec2(1.55, -0.15);
        vec2 e_near = head_c + vec2(0.75, -0.05);
        float de1 = length((p - e_far) * vec2(1.25, 1.0));
        float de2 = length((p - e_near) * vec2(1.2, 1.0));
        float eye = smoothstep(0.42, 0.14, de1) * 0.92 + smoothstep(0.45, 0.15, de2);
        eye += 0.25 * exp(-de1 * de1 * 2.2) + 0.28 * exp(-de2 * de2 * 2.0);
        return vec2(d, clamp(eye, 0.0, 1.2));
    }

    // Fast occlusion transmittance at stage point q (0 = blocked, 1 = open bright sky).
    float sky_open(vec2 q, float t) {
        if (q.x < -5.0 || q.x > 165.0 || q.y < -5.0 || q.y > 105.0) return 0.0;
        float o_near = smoothstep(-0.25, 0.35, sd_near(q, t));
        if (o_near < 0.02) return 0.0;
        float o_mid = smoothstep(-0.25, 0.4, sd_mid(q));
        float o_far = smoothstep(-0.3, 0.5, sd_far(q));
        float o_boy = smoothstep(-0.15, 0.25, sd_boy(q, t).x);
        // Near & mid trunks block rays strongly; far trunks filter partially through haze.
        return o_near * o_boy * (0.08 + 0.92 * o_mid) * (0.35 + 0.65 * o_far);
    }

    void main() {
        color = vec4(vec3(sky_open(uv * vec2(160.0, 100.0), u_time.x)), 1.0);
    }
    """);

let SHAFTS_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D open_sky;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;   // time, light x, light y, 24fps frame
        vec4 u_ctl;    // length, strength, fog, grain
    };

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float hash11(float p) {
        p = fract(p * 0.1031);
        p *= p + 33.33;
        p *= p + p;
        return fract(p);
    }

    float vnoise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(
            mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
            mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x),
            u.y
        );
    }

    float fbm(vec2 p) {
        float v = 0.0;
        float a = 0.5;
        mat2 rot = mat2(0.8, 0.6, -0.6, 0.8);
        for (int i = 0; i < 4; i++) {
            v += a * vnoise(p);
            p = rot * p * 2.03 + vec2(13.1, 7.7);
            a *= 0.5;
        }
        return v;
    }

    // Distance to a tapered segment from a to b with radii ra..rb.
    float sd_taper(vec2 p, vec2 a, vec2 b, float ra, float rb) {
        vec2 pa = p - a;
        vec2 ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
        return length(pa - ba * h) - mix(ra, rb, h);
    }

    // Irregular bark wobble for tree trunks.
    float trunk_sd(vec2 p, float bx, float w, float gnd, float lean, float seed) {
        float h = clamp((gnd - p.y) / max(gnd + 8.0, 1.0), 0.0, 1.0);
        float cx = bx + lean * h + 0.55 * sin(p.y * 0.11 + seed) + 0.25 * sin(p.y * 0.29 + seed * 2.3);
        float halfw = w * mix(0.62, 0.34, h) * (1.0 + 0.12 * sin(p.y * 0.45 + seed * 4.1));
        // Root flare near ground.
        halfw += w * 0.28 * pow(max(1.0 - h * 5.0, 0.0), 2.0);
        float dx = abs(p.x - cx) - halfw;
        float dy = p.y - gnd - 2.0;
        return max(dx, dy);
    }

    // Ground contour helpers.
    float far_gnd(float x) {
        return 68.5 - 2.4 * sin(x * 0.025 + 0.4) - 1.2 * sin(x * 0.07 - 1.1);
    }
    float mid_gnd(float x) {
        return 75.5 - 2.2 * sin(x * 0.032 - 0.5) + 1.1 * sin(x * 0.085 + 2.0);
    }
    float near_gnd(float x) {
        return 85.2 - 1.4 * sin(x * 0.028 + 1.2) + 0.7 * sin(x * 0.09 - 0.4) + 0.25 * sin(x * 0.27);
    }

    // Far forest layer SDF (< 0 means solid).
    float sd_far(vec2 p) {
        float d = far_gnd(p.x) - p.y;
        float xs[7] = float[7](7.0, 30.0, 54.0, 79.0, 105.0, 129.0, 152.0);
        for (int i = 0; i < 7; i++) {
            float fi = float(i);
            float bx = xs[i] + 2.0 * sin(fi * 2.3);
            float ln = 2.4 * sin(fi * 1.7);
            float g = far_gnd(bx);
            d = min(d, trunk_sd(p, bx, 3.6 + 0.5 * sin(fi * 3.1), g, ln, fi * 5.7));
            // High conifer boughs.
            for (int b = 0; b < 2; b++) {
                float by = 14.0 + fi * 3.2 + float(b) * 14.0;
                float side = (mod(fi + float(b), 2.0) < 0.5) ? 1.0 : -1.0;
                vec2 a = vec2(bx + ln * (1.0 - by / g), by);
                vec2 e = a + vec2(side * (9.0 + 3.0 * sin(fi + float(b))), -4.5 + float(b) * 2.5);
                d = min(d, sd_taper(p, a, e, 0.9, 0.2));
            }
        }
        return d;
    }

    // Mid forest layer SDF (< 0 means solid).
    float sd_mid(vec2 p) {
        float d = mid_gnd(p.x) - p.y;
        float xs[5] = float[5](18.0, 48.0, 88.0, 117.0, 141.0);
        for (int i = 0; i < 5; i++) {
            float fi = float(i);
            float bx = xs[i];
            float ln = 3.2 * sin(fi * 2.9 + 0.5);
            float g = mid_gnd(bx);
            float tw = 6.2 + 1.2 * sin(fi * 2.1);
            d = min(d, trunk_sd(p, bx, tw, g, ln, fi * 9.3 + 2.0));
            // Twisted branches.
            float side = (mod(fi, 2.0) < 0.5) ? 1.0 : -1.0;
            float by1 = 24.0 + 7.5 * mod(fi, 3.0);
            vec2 a1 = vec2(bx + ln * (1.0 - by1 / g), by1);
            vec2 m1 = a1 + vec2(side * 8.0, -3.5);
            vec2 e1 = m1 + vec2(side * 7.5, -5.0);
            d = min(d, sd_taper(p, a1, m1, 1.5, 0.85));
            d = min(d, sd_taper(p, m1, e1, 0.85, 0.25));
            // Secondary fork twig.
            vec2 e2 = m1 + vec2(side * 5.0, 2.2);
            d = min(d, sd_taper(p, m1, e2, 0.65, 0.18));
        }
        // Overhead tangled canopy silhouette along top edge.
        float canopy = p.y - (4.5 + 3.5 * sin(p.x * 0.08 + 0.7) + 2.2 * sin(p.x * 0.21) + 1.2 * sin(p.x * 0.48));
        d = min(d, canopy);
        return d;
    }

    // Near foreground layer SDF (< 0 means solid).
    float sd_near(vec2 p, float t) {
        float g = near_gnd(p.x);
        float d = g - p.y;
        // Three dramatic foreground trunks.
        d = min(d, trunk_sd(p, 5.0, 12.5, 102.0, -1.2, 1.1));
        d = min(d, trunk_sd(p, 67.5, 8.2, 102.0, 1.8, 4.7));
        d = min(d, trunk_sd(p, 152.0, 13.5, 102.0, 0.8, 8.3));
        // Overhanging gnarled branches from hero mid-left trunk & right trunk.
        d = min(d, sd_taper(p, vec2(68.2, 23.0), vec2(77.0, 17.5), 1.9, 1.0));
        d = min(d, sd_taper(p, vec2(77.0, 17.5), vec2(86.0, 11.5), 1.0, 0.3));
        d = min(d, sd_taper(p, vec2(74.5, 19.0), vec2(80.5, 22.0), 0.75, 0.2));
        d = min(d, sd_taper(p, vec2(67.8, 39.0), vec2(59.0, 34.5), 1.5, 0.7));
        d = min(d, sd_taper(p, vec2(59.0, 34.5), vec2(51.5, 30.5), 0.7, 0.22));
        d = min(d, sd_taper(p, vec2(150.0, 18.0), vec2(137.0, 14.5), 2.3, 1.0));
        d = min(d, sd_taper(p, vec2(137.0, 14.5), vec2(126.5, 11.0), 1.0, 0.28));
        d = min(d, sd_taper(p, vec2(7.0, 26.0), vec2(18.0, 20.5), 2.0, 0.45));
        // Swaying silhouetted grass tufts along the foreground path.
        if (p.y > g - 9.0 && p.y < g + 2.0) {
            float cell = floor(p.x / 2.2);
            for (int k = -1; k <= 1; k++) {
                float id = cell + float(k);
                float gx = (id + 0.5) * 2.2 + (hash11(id * 3.7) - 0.5) * 1.4;
                float gh = 2.0 + 4.8 * hash11(id * 7.1 + 1.3);
                float sway = (hash11(id * 5.3 + 2.1) - 0.5) * 2.6 + 1.1 * sin(t * 1.4 + id * 0.9);
                float gy = near_gnd(gx);
                d = min(d, sd_taper(p, vec2(gx, gy + 0.5), vec2(gx + sway, gy - gh), 0.36, 0.05));
            }
        }
        return d;
    }

    // LIMBO boy silhouette SDF (walking left to right across the foreground path).
    // Returns vec2(body_sd, eye_glow).
    vec2 sd_boy(vec2 p, float t) {
        float bx = -14.0 + mod(t * 8.0, 190.0);
        float gy = near_gnd(bx) + 0.4;
        float wp = t * 5.4;
        float stride = sin(wp);
        float bob = abs(cos(wp)) * 0.75;
        vec2 hip = vec2(bx, gy - 6.8 - bob);
        vec2 shoulder = vec2(bx + 0.55, gy - 12.6 - bob);
        vec2 head_c = vec2(bx + 0.95, gy - 16.0 - bob);

        float d = 999.0;
        // Head (iconic slightly large Playdead silhouette).
        d = min(d, length((p - head_c) * vec2(1.0, 0.94)) - 2.65);
        // Messy spiky hair tufts on crown & back of head.
        d = min(d, sd_taper(p, head_c + vec2(-1.6, -1.5), head_c + vec2(-3.3, -2.5), 0.9, 0.12));
        d = min(d, sd_taper(p, head_c + vec2(-0.5, -2.1), head_c + vec2(-1.5, -3.6), 0.85, 0.1));
        d = min(d, sd_taper(p, head_c + vec2(0.8, -2.0), head_c + vec2(1.5, -3.3), 0.75, 0.1));
        d = min(d, sd_taper(p, head_c + vec2(-2.1, -0.3), head_c + vec2(-3.4, -0.5), 0.7, 0.12));
        // Neck & hunched tunic torso.
        d = min(d, sd_taper(p, head_c + vec2(-0.2, 2.2), shoulder, 0.85, 1.1));
        d = min(d, sd_taper(p, shoulder + vec2(-0.1, 0.2), hip + vec2(-0.2, -0.4), 1.85, 2.15));
        // Legs (two-segment stride).
        float l1 = stride * 3.1;
        float lift1 = max(0.0, cos(wp)) * 1.1;
        vec2 knee1 = hip + vec2(l1 * 0.55 + 0.45, 3.2 - lift1 * 0.4);
        vec2 foot1 = vec2(bx + l1, gy - lift1);
        d = min(d, sd_taper(p, hip, knee1, 1.05, 0.78));
        d = min(d, sd_taper(p, knee1, foot1, 0.75, 0.52));

        float l2 = -stride * 3.1;
        float lift2 = max(0.0, -cos(wp)) * 1.1;
        vec2 knee2 = hip + vec2(l2 * 0.55 + 0.45, 3.2 - lift2 * 0.4);
        vec2 foot2 = vec2(bx + l2, gy - lift2);
        d = min(d, sd_taper(p, hip, knee2, 1.05, 0.78));
        d = min(d, sd_taper(p, knee2, foot2, 0.75, 0.52));

        // Swinging arms.
        vec2 hand1 = shoulder + vec2(-stride * 2.4 + 0.3, 4.9 - abs(stride) * 0.4);
        vec2 hand2 = shoulder + vec2(stride * 2.4 + 0.5, 4.7 - abs(stride) * 0.4);
        d = min(d, sd_taper(p, shoulder, hand1, 0.72, 0.45));
        d = min(d, sd_taper(p, shoulder, hand2, 0.72, 0.45));

        // Tiny glowing white eyes (facing right).
        vec2 e_far = head_c + vec2(1.55, -0.15);
        vec2 e_near = head_c + vec2(0.75, -0.05);
        float de1 = length((p - e_far) * vec2(1.25, 1.0));
        float de2 = length((p - e_near) * vec2(1.2, 1.0));
        float eye = smoothstep(0.42, 0.14, de1) * 0.92 + smoothstep(0.45, 0.15, de2);
        eye += 0.25 * exp(-de1 * de1 * 2.2) + 0.28 * exp(-de2 * de2 * 2.0);
        return vec2(d, clamp(eye, 0.0, 1.2));
    }

    // Drifting backlit dust motes in the clearing.
    float dust_motes(vec2 p, float t) {
        float acc = 0.0;
        for (int layer = 0; layer < 2; layer++) {
            float sc = layer == 0 ? 11.0 : 18.0;
            vec2 sp = p + vec2(-t * (1.8 - float(layer) * 0.7), t * (0.55 + float(layer) * 0.35));
            vec2 cell = floor(sp / sc);
            vec2 local = fract(sp / sc) * sc;
            float h = hash12(cell + float(layer) * 41.0);
            if (h > 0.55) {
                vec2 ctr = vec2(hash12(cell + 13.7), hash12(cell + 29.3)) * (sc - 3.0) + 1.5;
                ctr += vec2(sin(t * 0.9 + h * 19.0), cos(t * 0.7 + h * 13.0)) * 1.1;
                float r = 0.22 + 0.25 * hash12(cell + 7.1);
                float dm = length(local - ctr);
                float twinkle = 0.55 + 0.45 * sin(t * 2.2 + h * 31.0);
                acc += smoothstep(r * 2.6, r * 0.2, dm) * twinkle * (layer == 0 ? 0.55 : 0.35);
            }
        }
        return acc;
    }

    void main() {
        float t = u_time.x;
        vec2 light = u_time.yz;
        float frame = u_time.w;
        float shaft_len = u_ctl.x;
        float strength = u_ctl.y;
        float fog = u_ctl.z;
        float grain = u_ctl.w;

        vec2 p = uv * vec2(160.0, 100.0);

        // 1. Moonlit misty clearing sky.
        float sky_grad = smoothstep(0.0, 72.0, p.y);
        float cloud = fbm(vec2(p.x * 0.032 - t * 0.04, p.y * 0.048));
        float g = mix(0.20, 0.52, sky_grad) * (0.86 + 0.24 * cloud);
        // Atmospheric moon halo & bright clearing core.
        float dist_l = length((p - light) * vec2(0.88, 1.0));
        float moon_core = exp(-dist_l * dist_l / 38.0) * 0.95;
        float moon_halo = exp(-dist_l / (22.0 + 18.0 * fog)) * (0.42 + 0.32 * fog);
        g += moon_core + moon_halo;
        // Subtle crisp moon disc through mist.
        g += smoothstep(4.2, 2.2, dist_l) * 0.55;

        // 2. Far pine silhouettes + misty veil.
        float d_far = sd_far(p);
        float far_cov = 1.0 - smoothstep(-0.35, 0.45, d_far);
        float mist1 = fbm(vec2(p.x * 0.025 + t * 0.05, p.y * 0.04));
        float far_tone = mix(0.065, 0.36 + 0.14 * mist1, fog * (0.45 + 0.55 * smoothstep(25.0, 75.0, p.y)));
        g = mix(g, far_tone, far_cov);

        // Low-lying valley fog between far and mid planes.
        float valley_fog = fog * (0.28 + 0.52 * smoothstep(32.0, 82.0, p.y)) * (0.78 + 0.32 * mist1);
        g = mix(g, 0.62 + 0.25 * moon_halo, clamp(valley_fog, 0.0, 0.78));

        // 3. Mid forest silhouettes + nearer drifting mist.
        float d_mid = sd_mid(p);
        float mid_cov = 1.0 - smoothstep(-0.22, 0.30, d_mid);
        float mist2 = fbm(vec2(p.x * 0.035 - t * 0.07 + 7.0, p.y * 0.055));
        float mid_tone = mix(0.032, 0.19 + 0.08 * mist2, fog * (0.35 + 0.65 * smoothstep(45.0, 84.0, p.y)));
        g = mix(g, mid_tone, mid_cov);

        float near_mist = fog * (0.14 + 0.38 * smoothstep(52.0, 90.0, p.y)) * (0.75 + 0.35 * mist2);
        g = mix(g, 0.55 + 0.22 * moon_halo, clamp(near_mist, 0.0, 0.58));

        // 4. Foreground silhouettes (trunks, tangled branches, grass) & walking LIMBO boy.
        float d_near = sd_near(p, t);
        float near_cov = 1.0 - smoothstep(-0.18, 0.22, d_near);
        vec2 boy = sd_boy(p, t);
        float boy_cov = 1.0 - smoothstep(-0.14, 0.18, boy.x);
        // Subtle backlit rim on boy silhouette facing the light.
        float boy_rim = smoothstep(-0.55, 0.05, boy.x) * boy_cov * exp(-dist_l / 65.0) * (0.25 + 0.35 * fog);
        float fg_cov = max(near_cov, boy_cov);

        float g_scene = mix(g, 0.015, near_cov);
        g_scene = mix(g_scene, 0.012 + boy_rim, boy_cov);

        // 5. Screen-space radial crepuscular light shafts with real trunk & boy occlusion.
        // Fog is the scattering medium: at fog = 0 the beams almost disappear, and bringing fog
        // back illuminates the shafts dramatically.
        const int STEPS = 36;
        vec2 to_light = light - p;
        float jitter = hash12(gl_FragCoord.xy + vec2(frame * 1.7, frame * 2.9));
        float acc = 0.0;
        float norm = 0.0;
        float weight = 1.0;
        for (int s = 0; s < STEPS; s++) {
            float f = shaft_len * (float(s) + jitter) / float(STEPS);
            vec2 q = p + to_light * f;
            float open_k = textureLod(open_sky, q / vec2(160.0, 100.0), 0.0).r;
            float ql = length((q - light) * vec2(0.88, 1.0));
            float src = exp(-ql / 36.0) * 1.15 + 0.28 * smoothstep(10.0, 62.0, q.y);
            acc += open_k * src * weight;
            norm += weight;
            weight *= 0.962;
        }
        float medium = pow(max(fog, 0.0), 0.88);
        float raw_shaft = acc / max(norm, 0.001);
        float shaft = (1.0 - exp(-6.2 * strength * raw_shaft * medium));
        // Angular softness & distance attenuation from light source.
        shaft *= exp(-dist_l / 155.0);

        // Silhouettes stay velvety black; mist and open clearing take the volumetric shafts fully.
        float take = mix(0.07 + 0.93 * clamp(g * 2.4, 0.0, 1.0), 0.08, fg_cov);
        float out_g = g_scene * 0.88 + shaft * 0.78 * take;

        // 6. Drifting backlit dust motes catching the volumetric beams.
        float motes = dust_motes(p, t) * (1.0 - fg_cov * 0.85);
        out_g += motes * (0.08 + 0.72 * shaft) * (0.25 + 0.75 * fog);

        // 7. LIMBO boy's glowing tiny white eyes shine cleanly through the gloom.
        out_g = mix(out_g, 1.08, clamp(boy.y * boy_cov, 0.0, 1.0));
        out_g += boy.y * 0.18 * (1.0 - boy_cov);

        // 8. Cinema vignette, 24fps film grain & subtle projector flicker.
        vec2 vig_p = (p - vec2(80.0, 50.0)) / vec2(90.0, 62.0);
        float vig = clamp(1.06 - 0.56 * dot(vig_p, vig_p), 0.10, 1.0);
        out_g *= vig;

        float gn = hash12(floor(gl_FragCoord.xy * 0.5) + vec2(frame * 19.7, frame * 37.3)) - 0.5;
        out_g += gn * 0.16 * grain * (0.30 + out_g);
        out_g *= 1.0 + 0.022 * grain * sin(frame * 1.9 + 0.7 * sin(frame * 0.63));

        // Soft filmic roll-off & monochrome silver-slate palette.
        out_g = clamp(out_g / (1.0 + 0.22 * max(out_g, 0.0)), 0.0, 1.0);
        vec3 col = out_g * vec3(0.92, 0.94, 0.98);
        // Subtle dark-tone blue-grey depth.
        col += vec3(0.008, 0.011, 0.015) * (1.0 - out_g) * fog;
        col += (hash12(gl_FragCoord.xy + 11.3) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_time: float4,
    u_ctl: float4,
}

var open_pass = gfx::Pipeline { 0 };
var effect = gfx::Pipeline { 0 };
var open_sky = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;
var lx = 96.0;
var ly = 22.0;

export "light-shafts" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        open_pass = screen_shader(OPEN_FS);
        effect = screen_shader(SHAFTS_FS);
        open_sky = gfx::texture2d(480, 300, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }

    let length = number_control("length", 0.85);
    let strength = number_control("strength", 1.0);
    let fog = number_control("fog", 0.6);
    let grain = number_control("grain", 0.5);

    // The light drifts on its own; pointing moves it, eased so it never jumps.
    let tx = if hover { px } else { 92.0 + 34.0 * sin(time * 0.35) };
    let ty = if hover { py } else { 14.0 + 5.0 * sin(time * 0.6 + 1.0) };
    let k = min(1.0, max(dt, 0.016) * 9.0);
    lx += (tx - lx) * k;
    ly += (ty - ly) * k;

    let frame = floor(time * 24.0);
    let numbers = Numbers {
        float4 { time as f32, lx as f32, ly as f32, frame as f32 },
        float4 { length as f32, strength as f32, fog as f32, grain as f32 },
    };
    var small = gfx::PassDesc { .. };
    small.color[0] = open_sky;
    gfx::begin_pass(small);
    gfx::bind(open_pass);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    gfx::end_pass();

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, open_sky, linear);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
