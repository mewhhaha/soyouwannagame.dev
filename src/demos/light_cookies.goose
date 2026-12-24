namespace light_cookies_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A quiet corner in the evening. The lamp outside never changes. Only the shapes in front of it do.
let ROOM = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D places;
    layout(set = 2, binding = 1) uniform sampler2D lights;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 sun;      // direction the light comes from, time
        vec4 shapes;   // window frame, leaves, blinds, softness
        vec4 more;     // sway, which pass this is
    };

    float hash21(vec2 p) {
        vec3 q = fract(vec3(p.xyx) * 0.1031);
        q += dot(q, q.yzx + 33.33);
        return fract((q.x + q.y) * q.z);
    }

    // Smooth random hills between 0 and 1.
    float vnoise(vec2 p) {
        vec2 i = floor(p), f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
                   mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
    }

    float fbm(vec2 p) {
        float sum = 0.0, size = 0.5;
        for (int i = 0; i < 4; i++) {
            sum += size * vnoise(p);
            p = mat2(0.8, 0.6, -0.6, 0.8) * p * 2.03 + 11.7;
            size *= 0.5;
        }
        return sum;
    }

    mat2 turn(float a) { return mat2(cos(a), -sin(a), sin(a), cos(a)); }

    // Join two shapes with a soft seam.
    float blend(float a, float b, float k) {
        float h = max(k - abs(a - b), 0.0) / k;
        return min(a, b) - h * h * k * 0.25;
    }

    float box(vec3 p, vec3 size, float round_by) {
        vec3 q = abs(p) - size + round_by;
        return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - round_by;
    }

    // A limb from a to b that is ra thick at one end and rb at the other.
    float limb(vec3 p, vec3 a, vec3 b, float ra, float rb) {
        vec3 pa = p - a, ba = b - a;
        float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
        return length(pa - ba * h) - mix(ra, rb, h);
    }

    float egg(vec3 p, vec3 r) {
        float k = length(p / r);
        return k * (k - 1.0) / max(length(p / (r * r)), 0.0001);
    }

    float can(vec3 p, float r, float h, float round_by) {
        vec2 q = vec2(length(p.xz) - r, abs(p.y) - h) + round_by;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round_by;
    }

    // A cat asleep on the cushion, curled into a ring.
    vec2 cat(vec3 p) {
        float far = length(p);
        if (far > 0.75) return vec2(far - 0.42, 6.0);

        float a = atan(p.z, p.x);
        float ring = length(vec2(length(p.xz * vec2(0.92, 1.1)) - 0.155, p.y - 0.02)) - 0.115 - 0.02 * sin(a);
        vec3 h = p - vec3(-0.15, 0.06, -0.19);
        float head = egg(h, vec3(0.105, 0.08, 0.09));
        vec3 e = vec3(h.x, h.yz);
        head = blend(head, limb(e, vec3(-0.06, 0.05, 0.02), vec3(-0.085, 0.125, 0.02), 0.04, 0.006), 0.02);
        head = blend(head, limb(e, vec3(0.05, 0.055, 0.03), vec3(0.06, 0.13, 0.04), 0.04, 0.006), 0.02);
        float d = blend(ring, head, 0.05);
        d = blend(d, limb(p, vec3(0.2, 0.0, -0.12), vec3(-0.02, -0.03, -0.29), 0.045, 0.035), 0.03);
        float kind = 6.0;
        if (h.z < -0.055 && h.y < 0.0 && abs(h.x) < 0.06 || p.x < 0.05 && p.z < -0.25 && p.y < 0.01) kind = 6.5;
        // Closed eyes.
        if (abs(length(vec2(abs(h.x) - 0.045, h.y - 0.018)) - 0.02) < 0.006 && h.y < 0.018 && h.z < -0.04) kind = 7.0;
        return vec2(d * 0.9, kind);
    }

    // What is nearest: 1 floor, 2 wall, 3 green velvet, 4 wood, 5 cushion, 6 cat, 7 dark,
    // 8 rug, 9 picture, 10 leaves, 11 clay, 12 skirting, 13 to 16 books, 17 brass.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y, 1.0);
        float d = 1.6 - p.z;
        if (d < hit.x) hit = vec2(d, 2.0);
        d = box(p - vec3(0.0, 0.08, 1.6), vec3(9.0, 0.09, 0.035), 0.012);
        if (d < hit.x) hit = vec2(d, 12.0);
        d = can(p - vec3(-0.1, 0.0, -0.1), 1.55, 0.018, 0.012);
        if (d < hit.x) hit = vec2(d, 8.0);

        // The armchair, turned a little towards the window.
        vec3 q = p - vec3(0.35, 0.0, 0.62);
        q.xz = turn(0.28) * q.xz;
        if (length(q - vec3(0.0, 0.55, 0.0)) < 1.5) {
            vec3 m = vec3(abs(q.x), q.yz);
            d = box(q - vec3(0.0, 0.33, 0.0), vec3(0.46, 0.13, 0.42), 0.06);
            // A curved, tufted back.
            vec3 b = q - vec3(0.0, 0.82, 0.36 - 0.18 * q.x * q.x + 0.12 * (q.y - 0.8));
            float back = box(b, vec3(0.50 - 0.08 * smoothstep(0.9, 1.35, q.y), 0.52, 0.09), 0.085);
            vec2 t = vec2(q.x * 5.2, (q.y - 0.55) * 4.6);
            vec2 c = vec2(fract(t.x + 0.5 * mod(floor(t.y), 2.0)) - 0.5, fract(t.y) - 0.5);
            if (q.z < 0.4 && q.y > 0.6 && q.y < 1.22 && abs(q.x) < 0.4) back += 0.022 * exp(-26.0 * dot(c, c));
            d = blend(d, back, 0.05);
            float arm = box(m - vec3(0.50, 0.47, 0.02), vec3(0.095, 0.2, 0.42), 0.085);
            arm = min(arm, limb(m, vec3(0.51, 0.66, -0.36), vec3(0.51, 0.68, 0.3), 0.105, 0.105));
            d = blend(d, arm, 0.04);
            d *= 0.85;
            if (d < hit.x) hit = vec2(d, 3.0);
            d = box(q - vec3(0.0, 0.50, -0.05), vec3(0.39, 0.075, 0.37), 0.07);
            if (d < hit.x) hit = vec2(d, 5.0);
            d = limb(vec3(m.x, m.y, abs(m.z)), vec3(0.42, 0.22, 0.34), vec3(0.47, 0.0, 0.39), 0.035, 0.018);
            if (d < hit.x) hit = vec2(d, 4.0);
            vec2 c2 = cat(q - vec3(0.03, 0.66, -0.12));
            if (c2.x < hit.x) hit = c2;
        } else hit.x = min(hit.x, length(q - vec3(0.0, 0.55, 0.0)) - 1.1);

        // A round table with books, a cup and a lamp that is switched off.
        q = p - vec3(-0.78, 0.0, 0.75);
        if (length(q - vec3(0.0, 0.7, 0.0)) < 1.3) {
            d = can(q - vec3(0.0, 0.60, 0.0), 0.33, 0.02, 0.015);
            d = min(d, can(q - vec3(0.0, 0.3, 0.0), 0.028, 0.3, 0.01));
            float a = mod(atan(q.z, q.x) + 0.5, 2.0944) - 1.0472;
            vec2 leg = length(q.xz) * vec2(cos(a), sin(a));
            d = min(d, limb(vec3(leg.x, q.y, leg.y), vec3(0.0, 0.16, 0.0), vec3(0.24, 0.015, 0.0), 0.022, 0.018));
            if (d < hit.x) hit = vec2(d, 4.0);
            for (int i = 0; i < 3; i++) {
                float f = float(i);
                vec3 b = q - vec3(-0.06 + 0.015 * f, 0.648 + 0.052 * f, -0.05);
                b.xz = turn(0.25 + 0.35 * sin(f * 2.3)) * b.xz;
                d = box(b, vec3(0.13 - 0.01 * f, 0.024, 0.095), 0.006);
                if (d < hit.x) hit = vec2(d, abs(b.y) < 0.016 && b.x > -0.115 ? 16.0 : 13.0 + f);
            }
            d = can(q - vec3(0.12, 0.64, 0.1), 0.085, 0.015, 0.01);
            d = min(d, can(q - vec3(0.12, 0.85, 0.1), 0.012, 0.2, 0.005));
            if (d < hit.x) hit = vec2(d, 17.0);
            vec3 b = q - vec3(0.12, 1.14, 0.1);
            d = max(abs(length(b.xz) - (0.17 - 0.32 * b.y)) - 0.006, abs(b.y) - 0.115) * 0.85;
            if (d < hit.x) hit = vec2(d, 5.0);
        } else hit.x = min(hit.x, length(q - vec3(0.0, 0.7, 0.0)) - 0.95);

        // Two pictures.
        d = box(p - vec3(-0.62, 1.86, 1.58), vec3(0.27, 0.34, 0.03), 0.008);
        d = min(d, box(p - vec3(-1.28, 1.72, 1.58), vec3(0.2, 0.25, 0.03), 0.008));
        if (d < hit.x) {
            vec2 a = abs(p.xy - vec2(-0.62, 1.86)) - vec2(0.24, 0.31), b = abs(p.xy - vec2(-1.28, 1.72)) - vec2(0.17, 0.22);
            hit = vec2(d, min(max(a.x, a.y), max(b.x, b.y)) < 0.0 ? 9.0 : 4.0);
        }

        // A tall plant with arching leaves.
        q = p - vec3(1.5, 0.0, 0.95);
        if (length(q - vec3(0.0, 0.9, 0.0)) < 1.5) {
            d = max(abs(q.y - 0.19) - 0.19, length(q.xz) - 0.15 - 0.14 * q.y) * 0.92;
            d = max(d, -(length(q - vec3(0.0, 0.42, 0.0)) - 0.17));
            if (d < hit.x) hit = vec2(d, 11.0);
            d = 9.0;
            for (int i = 0; i < 9; i++) {
                float f = float(i);
                float a = f * 2.4;
                vec3 b = q - vec3(0.0, 0.3, 0.0);
                b.xz = turn(a) * b.xz;
                float reach = 0.42 + 0.12 * sin(f * 1.9), tall = 0.75 + 0.13 * f;
                // A stalk leans out and a broad blade hangs from its end.
                float k = clamp(b.y / tall, 0.0, 1.0);
                d = min(d, length(vec2(b.x - reach * k * k, b.z)) - 0.010 + max(b.y - tall, 0.0));
                vec3 l = b - vec3(reach + 0.10, tall - 0.02, 0.0);
                l.xy = turn(0.55) * l.xy;
                l.y += 0.9 * l.x * l.x - 0.35 * abs(l.z);
                d = min(d, max(egg(l, vec3(0.24, 0.014, max(0.125 - 0.18 * l.x, 0.03))) * 0.6, length(l) - 0.27));
            }
            d *= 0.8;
            if (d < hit.x) hit = vec2(d, 10.0);
        } else hit.x = min(hit.x, length(q - vec3(0.0, 0.9, 0.0)) - 1.1);
        return hit;
    }

    // Step along a ray until it touches something. Returns the distance and what it touched.
    vec2 march(vec3 o, vec3 d, float far) {
        float t = 0.05;
        vec2 hit = vec2(0.0);
        for (int i = 0; i < 140; i++) {
            hit = scene(o + d * t);
            if (hit.x < 0.0012 * t) break;
            t += hit.x * 0.9;
            if (t > far) return vec2(far, 0.0);
        }
        return vec2(t, hit.y);
    }

    vec3 facing(vec3 p, float e) {
        vec3 n = vec3(0.0);
        for (int i = 0; i < 4; i++) {
            vec3 k = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += k * scene(p + k * e).x;
        }
        return normalize(n + vec3(0.0, 1e-7, 0.0));
    }

    // How much of the light gets here. Near misses leave a soft edge.
    float shadow(vec3 p, vec3 l, float far, float hard) {
        float open = 1.0, t = 0.03;
        for (int i = 0; i < 36; i++) {
            float h = scene(p + l * t).x;
            open = min(open, 0.5 + 0.5 * hard * h / t);
            if (open < 0.0 || t > far) break;
            t += clamp(h, 0.015 + 0.03 * t, 0.5);
        }
        open = clamp(open, 0.0, 1.0);
        return open * open * (3.0 - 2.0 * open);
    }

    // Corners see less of the sky.
    float corners(vec3 p, vec3 n) {
        float hidden = 0.0, w = 1.0;
        for (int i = 1; i < 5; i++) {
            float h = 0.07 * float(i);
            hidden += (h - scene(p + n * h).x) * w;
            w *= 0.75;
        }
        return clamp(1.0 - 1.9 * hidden, 0.0, 1.0);
    }

    // The highlight a light leaves on a surface. Low roughness: small and bright. High: wide and dim.
    float shine(vec3 n, vec3 v, vec3 l, float rough) {
        vec3 h = normalize(v + l);
        float a = rough * rough, a2 = a * a;
        float nh = max(dot(n, h), 0.0), nl = max(dot(n, l), 0.0), nv = max(dot(n, v), 0.05);
        float k = nh * nh * (a2 - 1.0) + 1.0;
        return nl * a2 / (12.6 * k * k * mix(nl * nv, 0.5 * (nl + nv), a) + 0.0001);
    }

    // Fit bright light onto the screen, then encode it for the display.
    vec3 film(vec3 x) {
        x = clamp(x * (2.51 * x + 0.03) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
        return pow(x, vec3(1.0 / 2.2));
    }

    // Things that stand still are only worked out once. The first pass keeps how far each ray went
    // and what it met. The second keeps which way that surface faces and whether the sun reaches it.
    vec4 keep_place(float t, float far, float kind, float ao) {
        float d = floor(clamp(t / far, 0.0, 1.0) * 65535.0);
        return vec4(floor(d / 256.0), mod(d, 256.0), kind * 10.0, ao * 255.0) / 255.0;
    }
    vec4 kept_place(vec2 at, float far) {
        vec4 k = floor(textureLod(places, at, 0.0) * 255.0 + 0.5);
        return vec4((k.x * 256.0 + k.y) / 65535.0 * far, k.z / 10.0, k.w / 255.0, 0.0);
    }
    vec4 keep_light(vec3 n, float open) {
        // Fold the ball of directions flat into a square, then store it with 12 bits each way.
        vec2 q = n.xy / (abs(n.x) + abs(n.y) + abs(n.z));
        if (n.z < 0.0) q = (1.0 - abs(q.yx)) * vec2(q.x < 0.0 ? -1.0 : 1.0, q.y < 0.0 ? -1.0 : 1.0);
        q = floor((q * 0.5 + 0.5) * 4095.0 + 0.5);
        return vec4(floor(q.x / 16.0), mod(q.x, 16.0) * 16.0 + floor(q.y / 256.0), mod(q.y, 256.0), open * 255.0) / 255.0;
    }
    vec4 kept_light(vec2 at) {
        vec4 k = floor(textureLod(lights, at, 0.0) * 255.0 + 0.5);
        vec2 q = vec2(k.x * 16.0 + floor(k.y / 16.0), mod(k.y, 16.0) * 256.0 + k.z) / 4095.0 * 2.0 - 1.0;
        vec3 n = vec3(q, 1.0 - abs(q.x) - abs(q.y));
        if (n.z < 0.0) n.xy = (1.0 - abs(n.yx)) * vec2(n.x < 0.0 ? -1.0 : 1.0, n.y < 0.0 ? -1.0 : 1.0);
        return vec4(normalize(n), k.w / 255.0);
    }

    // One leafy twig hanging in front of the window. Each cell of a grid holds one leaf.
    float leaves(vec2 q, float soft) {
        float hide = 0.0;
        for (int layer = 0; layer < 2; layer++) {
            float f = float(layer);
            vec2 g = turn(0.5 + f * 1.1) * q * (3.4 + f * 1.2) + f * 5.3;
            vec2 cell = floor(g);
            for (int i = 0; i < 9; i++) {
                vec2 c = cell + vec2(float(i % 3) - 1.0, float(i / 3) - 1.0);
                float r = hash21(c + f * 31.0);
                // Clumps of leaves with open sky between them.
                if (vnoise(c * 0.42 + f * 9.0) < 0.43) continue;
                vec2 a = g - c - 0.5 - 0.4 * vec2(sin(r * 40.0), cos(r * 57.0));
                a = turn(r * 6.3 + 0.35 * more.x * sin(sun.w * 1.1 + r * 9.0)) * a;
                // Two circles crossing make a pointed leaf.
                float leaf = length(vec2(a.x, abs(a.y) + 0.42)) - 0.72;
                hide = max(hide, smoothstep(soft * 3.4 + 0.02, -soft * 3.4 - 0.02, leaf));
            }
        }
        return hide;
    }

    // The cookie. Look at the scene from the lamp: where on the cut-out does this point fall?
    float cookie(vec3 p, float soft) {
        vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), sun.xyz));
        vec3 up = cross(sun.xyz, side);
        vec3 c = p - vec3(0.05, 1.0, 1.0);
        vec2 q = vec2(dot(c, side), dot(c, up));
        float light = 1.0;
        if (shapes.x > 0.5) {
            // Two sashes with two by three panes in each.
            vec2 a = abs(q);
            float frame = max(a.x - 1.2, max(q.y - 1.0, -q.y - 1.7));
            frame = max(frame, 0.05 - a.x);
            frame = max(frame, 0.017 - abs(a.x - 0.62));
            frame = max(frame, 0.017 - abs(fract(q.y / 0.68) - 0.5) * 0.68);
            light *= smoothstep(soft + 0.004, -soft - 0.004, frame);
        }
        if (shapes.z > 0.5) {
            float slat = abs(fract(q.y * 7.0) - 0.5) - 0.23;
            light *= smoothstep(-soft * 7.0 - 0.03, soft * 7.0 + 0.03, slat);
        }
        if (shapes.y > 0.5) {
            vec2 wind = more.x * 0.05 * vec2(sin(sun.w * 0.7 + q.y), 0.6 * sin(sun.w * 0.9 + q.x * 1.3));
            light *= 1.0 - 0.94 * leaves(q + wind, soft);
        }
        return light;
    }

    vec3 paint_of(float kind, vec3 p) {
        if (kind < 1.5) {
            // Floorboards.
            float row = floor(p.x / 0.17);
            float along = p.z * 0.7 + 3.7 * hash21(vec2(row, 1.0));
            float tone = hash21(vec2(row, floor(along)));
            float grain = fbm(vec2(p.x * 42.0, p.z * 2.2 + tone * 30.0));
            float gap = smoothstep(0.0, 0.03, min(fract(p.x / 0.17), fract(along) * 3.0));
            return mix(vec3(0.28, 0.13, 0.055), vec3(0.46, 0.24, 0.10), grain * 0.8 + tone * 0.35) * (0.25 + 0.75 * gap);
        }
        if (kind < 2.5) return vec3(0.60, 0.50, 0.41) * (0.93 + 0.12 * fbm(p.xy * 3.0));
        if (kind < 3.5) return vec3(0.035, 0.17, 0.125) * (0.8 + 0.4 * fbm(p.xy * 9.0));
        if (kind < 4.5) return vec3(0.21, 0.09, 0.04) * (0.7 + 0.6 * fbm(vec2(p.x * 6.0 + p.z * 6.0, p.y * 30.0)));
        if (kind < 5.5) return vec3(0.72, 0.56, 0.36);
        if (kind < 6.2) return mix(vec3(0.75, 0.36, 0.12), vec3(0.50, 0.20, 0.06), smoothstep(0.1, 0.7, sin(p.x * 52.0 + 4.0 * vnoise(p.xz * 9.0))));
        if (kind < 6.8) return vec3(0.86, 0.80, 0.70);
        if (kind < 7.5) return vec3(0.03);
        if (kind < 8.5) {
            float r = length(p.xz - vec2(-0.1, -0.1));
            float ring = step(0.5, fract(r * 3.4)) * step(r, 1.42);
            return mix(vec3(0.58, 0.48, 0.36), vec3(0.42, 0.13, 0.08), ring) * (0.8 + 0.35 * vnoise(p.xz * 70.0));
        }
        if (kind < 9.5) {
            // Two small paintings: hills under a sun, and a sail.
            if (p.x > -0.95) {
                vec2 q = p.xy - vec2(-0.62, 1.86);
                vec3 c = mix(vec3(0.85, 0.55, 0.30), vec3(0.75, 0.70, 0.55), smoothstep(-0.1, 0.3, q.y));
                c = mix(c, vec3(0.80, 0.22, 0.08), smoothstep(0.075, 0.07, length(q - vec2(0.06, 0.1))));
                c = mix(c, vec3(0.20, 0.32, 0.30), step(q.y, -0.03 + 0.06 * sin(q.x * 11.0)));
                return mix(c, vec3(0.08, 0.16, 0.16), step(q.y, -0.14 + 0.05 * sin(q.x * 9.0 + 2.0)));
            }
            vec2 q = p.xy - vec2(-1.28, 1.72);
            vec3 c = mix(vec3(0.10, 0.24, 0.34), vec3(0.62, 0.68, 0.62), step(-0.06, q.y));
            return mix(c, vec3(0.85, 0.78, 0.66), step(-0.05, q.y) * step(abs(q.x), (0.13 - q.y) * 0.45));
        }
        if (kind < 10.5) return vec3(0.05, 0.17, 0.045) * (0.8 + 0.5 * vnoise(p.xy * 12.0));
        if (kind < 11.5) return vec3(0.62, 0.52, 0.42);
        if (kind < 12.5) return vec3(0.62, 0.55, 0.47);
        if (kind < 13.5) return vec3(0.45, 0.08, 0.06);
        if (kind < 14.5) return vec3(0.08, 0.16, 0.28);
        if (kind < 15.5) return vec3(0.65, 0.42, 0.10);
        if (kind < 16.5) return vec3(0.78, 0.70, 0.56);
        return vec3(0.75, 0.50, 0.18);
    }

    void main() {
        // Rays are aimed through the middle of a stored pixel, so every pass agrees on them.
        vec2 at = (floor(uv * vec2(960.0, 601.0)) + 0.5) / vec2(960.0, 601.0);
        vec3 o = vec3(-0.12, 1.16, -3.55);
        vec2 s = (at - 0.5) * vec2(1.6, -1.0);
        vec3 d = normalize(vec3(s.x + 0.03, s.y - 0.05, 1.28));
        if (more.y < 0.5) {
            vec2 met = march(o, d, 12.0);
            vec3 q = o + d * met.x;
            color = keep_place(met.x, 12.0, met.y, corners(q, facing(q, 0.002)));
            return;
        }
        vec4 hit = kept_place(at, 12.0);
        vec3 p = o + d * hit.x;
        if (more.y < 1.5) {
            vec3 m = facing(p, 0.002);
            color = keep_light(m, dot(m, sun.xyz) > 0.0 ? shadow(p + m * 0.012, sun.xyz, 4.0, 24.0) : 0.0);
            return;
        }
        vec4 light_here = kept_light(at);
        vec3 n = light_here.xyz;
        vec3 paint = paint_of(hit.y, p);
        float kind = hit.y;
        if (kind < 2.5) {
            vec2 a = kind < 1.5 ? p.xz * vec2(30.0, 3.0) : p.xy * 14.0;
            float b = fbm(a);
            vec2 tilt = vec2(fbm(a + vec2(0.2, 0.0)), fbm(a + vec2(0.0, 0.2))) - b;
            n = normalize(n + (kind < 1.5 ? vec3(-tilt.x, 0.0, -tilt.y) : vec3(-tilt, 0.0)) * 0.22);
        }

        vec3 evening = vec3(1.0, 0.60, 0.27) * 6.0;
        float soft = 0.004 + shapes.w * 0.07;
        float pattern = cookie(p, soft);
        float open = light_here.w * pattern;
        float ao = hit.z;
        vec3 lit = paint * evening * max(dot(n, sun.xyz), 0.0) * open;

        // The rest of the room is lit by light that has already bounced about.
        // Less light through the cookie means less of it to go round.
        float share = 1.0 - 0.12 * shapes.x - 0.25 * shapes.y - 0.22 * shapes.z;
        vec3 room = mix(vec3(0.17, 0.17, 0.25), vec3(0.34, 0.23, 0.17), 0.5 - 0.4 * n.y) * (0.65 + 0.55 * share);
        lit += paint * room * (0.2 + 0.8 * ao);

        float edge = 1.0 - max(dot(n, -d), 0.0);
        if (kind > 2.5 && kind < 3.5) {
            // Velvet shines at its edges instead of in the middle.
            lit += vec3(0.10, 0.34, 0.24) * pow(edge, 2.5) * (0.35 * ao + 2.2 * open * max(dot(n, sun.xyz) + 0.3, 0.0));
        } else if (kind < 1.5 || kind > 3.5 && kind < 4.5 || kind > 10.5 && kind < 11.5) {
            lit += evening * 0.10 * shine(n, -d, sun.xyz, 0.34) * open + vec3(0.30, 0.24, 0.20) * 0.35 * pow(edge, 5.0);
        } else if (kind > 16.5) {
            lit += evening * paint * shine(n, -d, sun.xyz, 0.3) * open + paint * 0.25 * ao;
        } else if (kind > 9.5 && kind < 10.5) {
            lit += evening * 0.06 * shine(n, -d, sun.xyz, 0.3) * open + paint * evening * vec3(0.8, 1.0, 0.3) * 0.35 * max(-dot(n, sun.xyz), 0.0) * pattern;
        } else if (kind > 5.5 && kind < 6.8) {
            lit += paint * evening * 0.35 * pow(edge, 3.0) * open;
        }

        // A breath of haze shows the light on its way in.
        float beam = 0.0, jitter = hash21(gl_FragCoord.xy);
        for (int i = 0; i < 5; i++) beam += cookie(o + d * hit.x * (float(i) + jitter) / 5.0, 0.07 + soft);
        lit += evening * beam / 5.0 * 0.0085;

        vec3 col = film(lit * 0.92);
        col *= 1.0 - 0.5 * dot(s, s);
        color = vec4(col + (hash21(gl_FragCoord.xy + 5.0) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { sun: float4, shapes: float4, more: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;
var shaped = false;
var kept_side = 99.0;
var kept_lift = 99.0;
var side = 0.0;
var lift = 0.0;

export "light-cookies" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(ROOM);
        built = true;
    }
    // The sun creeps along by itself. Pointing moves it, and the pattern slides over everything.
    let aim_side = if hover { (px / 160.0 - 0.5) * 0.9 } else { 0.14 * sin(time * 0.22) };
    let aim_lift = if hover { (py / 100.0 - 0.5) * 0.45 } else { 0.05 * sin(time * 0.17 + 1.0) };
    let k = if dt == 0.0 { 1.0 } else { min(1.0, dt * 6.0) };
    side += (aim_side - side) * k;
    lift += (aim_lift - lift) * k;
    let around = 0.80 - side;
    let height = 0.42 + lift;
    var numbers = Numbers {
        float4 { (-cos(height) * sin(around)) as f32, sin(height) as f32, (-cos(height) * cos(around)) as f32, time as f32 },
        float4 {
            if toggle("window") { 1.0 } else { 0.0 },
            if toggle("leaves") { 1.0 } else { 0.0 },
            if toggle("blinds") { 1.0 } else { 0.0 },
            number_control("soft", 0.2) as f32,
        },
        float4 { number_control("sway", 1.0) as f32, 0.0, 0.0, 0.0 },
    };
    // The furniture stands still, so its shapes are worked out once. The shadows it throws only
    // change when the sun has moved. The cookie is cheap enough to look up in every frame.
    if !shaped {
        keep_pass(effect, 0, numbers);
        shaped = true;
    }
    if abs(side - kept_side) + abs(lift - kept_lift) > 0.003 {
        kept_side = side;
        kept_lift = lift;
        numbers.more.y = 1.0;
        keep_pass(effect, 1, numbers);
    }
    numbers.more.y = 2.0;
    keep_finish(effect, numbers);
}
