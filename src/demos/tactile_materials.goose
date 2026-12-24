namespace tactile_materials_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Five things on a workbench. Each layer below answers a question your fingertips would ask:
// is it rough, is it greasy, is it worn, is it soft?
let BENCH = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 lamp;     // position, time
        vec4 layers;   // bumps, uneven shine, wear, fuzz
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

    const vec3 KETTLE = vec3(-0.62, 0.0, 0.42);
    const vec3 WOOL = vec3(0.50, 0.27, -0.12);
    const vec3 MUG = vec3(0.42, 0.0, 0.78);
    const vec3 BOOK = vec3(-0.42, 0.0, -0.50);

    vec3 in_book(vec3 p) {
        p -= BOOK;
        p.xz = turn(0.32) * p.xz;
        return p;
    }

    // What is nearest: 1 bench, 2 copper, 3 wool, 4 glazed clay, 5 leather, 6 paper, 7 brass, 8 dark wood, 9 coffee.
    vec2 scene(vec3 p) {
        float at = (p.z + 0.35) / 0.62;
        float gap = 0.31 - abs(fract(at) - 0.5) * 0.62;
        vec2 hit = vec2(p.y + 0.02 * smoothstep(0.016, 0.0, gap), 1.0);

        // Copper kettle.
        vec3 q = p - KETTLE;
        if (length(q - vec3(0.0, 0.45, 0.0)) < 1.1) {
            float d = blend(egg(q - vec3(0.0, 0.31, 0.0), vec3(0.42, 0.33, 0.42)), can(q - vec3(0.0, 0.10, 0.0), 0.36, 0.10, 0.03), 0.10);
            d = max(d, -q.y);
            d = blend(d, can(q - vec3(0.0, 0.62, 0.0), 0.20, 0.035, 0.015), 0.05);
            float spout = blend(limb(q, vec3(0.30, 0.26, -0.06), vec3(0.50, 0.38, -0.10), 0.095, 0.06), limb(q, vec3(0.50, 0.38, -0.10), vec3(0.62, 0.58, -0.125), 0.055, 0.04), 0.05);
            d = blend(d, spout, 0.04);
            if (d < hit.x) hit = vec2(d, 2.0);
            // Lid, knob and handle posts.
            d = egg(q - vec3(0.0, 0.655, 0.0), vec3(0.185, 0.06, 0.185));
            d = min(d, can(q - vec3(0.0, 0.725, 0.0), 0.018, 0.03, 0.005));
            vec3 m = vec3(abs(q.x), q.yz);
            d = min(d, limb(m, vec3(0.24, 0.56, 0.0), vec3(0.265, 0.80, 0.0), 0.02, 0.016));
            if (d < hit.x) hit = vec2(d, 7.0);
            d = length(q - vec3(0.0, 0.775, 0.0)) - 0.042;
            // The handle is half a ring.
            vec3 r = q - vec3(0.0, 0.79, 0.0);
            d = min(d, max(length(vec2(length(r.xy * vec2(1.0, 1.25)) - 0.265, r.z)) - 0.031, -r.y) * 0.8);
            if (d < hit.x) hit = vec2(d, 8.0);
        } else hit.x = min(hit.x, length(q - vec3(0.0, 0.45, 0.0)) - 0.75);

        // A ball of wool and its loose end.
        float d = length(p - WOOL) - 0.27;
        vec2 yarn = vec2(p.z + 0.44 + 0.07 * sin(p.x * 7.0) + 0.05 * sin(p.x * 3.1 + 1.0), p.y - 0.017);
        d = min(d, max(length(yarn) - 0.017, max(0.12 - p.x, p.x - 1.7)) * 0.8);
        if (d < hit.x) hit = vec2(d, 3.0);

        // A thrown mug, never quite round.
        q = p - MUG;
        if (length(q - vec3(0.0, 0.25, 0.0)) < 0.8) {
            float r = 0.215 + 0.012 * sin(q.y * 11.0 + 0.6) + 0.004 * sin(atan(q.z, q.x) * 3.0);
            d = max(length(q.xz) - r, abs(q.y - 0.24) - 0.24);
            d = max(d, -max(length(q.xz) - r + 0.026, 0.05 - q.y)) - 0.006;
            float ring = length(vec2(length((q.xy - vec2(0.225, 0.25)) * vec2(1.0, 0.85)) - 0.115, q.z)) - 0.026;
            d = blend(d, max(ring, -(length(q.xz) - 0.205)), 0.03) * 0.9;
            if (d < hit.x) hit = vec2(d, 4.0);
            d = can(q - vec3(0.0, 0.38, 0.0), 0.19, 0.01, 0.002);
            if (d < hit.x) hit = vec2(d, 9.0);
        } else hit.x = min(hit.x, length(q - vec3(0.0, 0.25, 0.0)) - 0.45);

        // A leather journal with a strap.
        q = in_book(p);
        if (length(q) < 0.95) {
            float puff = 0.006 * smoothstep(0.40, 0.2, abs(q.x)) * smoothstep(0.28, 0.1, abs(q.z));
            d = box(vec3(q.x, abs(q.y - 0.083) - 0.068 - puff, q.z), vec3(0.42, 0.014, 0.29), 0.012);
            d = min(d, max(length(vec2(q.x + 0.385, (q.y - 0.083) * 0.95)) - 0.079, abs(q.z) - 0.288));
            float strap = box(q - vec3(0.24, 0.085, 0.0), vec3(0.032, 0.098, 0.302), 0.012);
            d = min(d, strap);
            if (d < hit.x) hit = vec2(d, 5.0);
            d = box(q - vec3(0.0, 0.083, 0.0), vec3(0.395, 0.06, 0.268), 0.004);
            if (d < hit.x) hit = vec2(d, 6.0);
            d = box(q - vec3(0.24, 0.186, -0.05), vec3(0.047, 0.008, 0.052), 0.006);
            if (d < hit.x) hit = vec2(d, 7.0);
        } else hit.x = min(hit.x, length(q) - 0.6);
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

    // Distance to the nearest of many scattered points, for hammer marks and leather grain.
    vec2 cells(vec2 p) {
        vec2 i = floor(p), f = fract(p);
        float a = 9.0, b = 9.0;
        for (int k = 0; k < 9; k++) {
            vec2 c = vec2(float(k % 3) - 1.0, float(k / 3) - 1.0);
            float r = hash21(i + c);
            float d = length(c + 0.5 + 0.38 * vec2(sin(r * 40.0), cos(r * 67.0)) - f);
            if (d < a) { b = a; a = d; } else b = min(b, d);
        }
        return vec2(a, b - a);
    }

    // Yarn lies in bundles, each wound round the ball at its own angle. x is the strand height,
    // y tells neighbouring strands apart.
    vec2 yarn_at(vec3 q) {
        float best = -1.0, id = 0.0;
        for (int i = 0; i < 6; i++) {
            float f = float(i);
            vec3 axis = normalize(vec3(sin(f * 2.4 + 0.5), cos(f * 1.7), sin(f * 3.9 + 1.0)));
            float s = dot(normalize(q), axis);
            float wide = 0.34 - 0.02 * f;
            float inside = 1.0 - smoothstep(wide * 0.9, wide, abs(s - 0.12 * sin(f * 5.0)));
            float strand = s * 27.0;
            float h = sqrt(max(1.0 - pow(2.0 * fract(strand) - 1.0, 2.0), 0.0));
            if (inside > 0.5) { best = h; id = floor(strand) + f * 40.0; }
        }
        if (best < 0.0) { float s = normalize(q).y * 27.0; best = sqrt(max(1.0 - pow(2.0 * fract(s) - 1.0, 2.0), 0.0)); id = floor(s); }
        return vec2(best, id);
    }

    // The height of the fine surface detail, in metres.
    float relief(float kind, vec3 p) {
        if (kind < 1.5) {
            float row = floor((p.z + 0.35) / 0.62);
            vec2 g = vec2(p.x * 1.4 + row * 7.0, p.z * 9.0);
            g.y += 1.4 * fbm(vec2(p.x * 1.1 + row * 3.0, p.z * 2.4));
            return 0.0030 * fbm(g * vec2(1.6, 7.0)) + 0.0045 * vnoise(vec2(g.x, g.y * 1.6)) - 0.004 * smoothstep(0.80, 0.86, vnoise(vec2(p.x * 5.0 + p.z * 3.0, (p.z - p.x * 0.6) * 60.0)) * vnoise(p.xz * 4.0) * 1.5);
        }
        if (kind < 2.5) {
            vec3 q = p - KETTLE;
            // Hammer marks sit side by side all the way round.
            vec2 c = cells(vec2(atan(q.z, q.x) * 7.0, atan(q.y - 0.31, length(q.xz)) * 8.0));
            return 0.007 * c.x * c.x;
        }
        if (kind < 3.5) {
            if (length(p - WOOL) > 0.30) return 0.006 * sin(p.x * 260.0 + p.z * 200.0);
            vec3 q = p - WOOL;
            vec2 y = yarn_at(q);
            return 0.016 * y.x + 0.0022 * sin(atan(q.y, q.x) * 90.0 + q.z * 210.0 + y.y * 2.0);
        }
        if (kind < 4.5) {
            vec3 q = p - MUG;
            return 0.0022 * sin(q.y * 85.0 + 2.0 * vnoise(q.xy * 4.0)) + 0.0014 * vnoise(p.xy * 70.0 + p.z * 50.0);
        }
        if (kind < 5.5) {
            vec3 q = in_book(p);
            vec2 c = cells(q.xz * 75.0 + q.y * 60.0);
            float h = 0.0013 * smoothstep(0.0, 0.4, c.y) + 0.004 * fbm(q.xz * 9.0);
            // A pressed line and a row of stitches follow the edge.
            vec2 e = vec2(0.42, 0.29) - abs(q.xz);
            float in_from_edge = min(e.x, e.y);
            float step_along = e.x < e.y ? q.z : q.x;
            h -= 0.005 * smoothstep(0.008, 0.0, abs(in_from_edge - 0.035));
            h += 0.008 * smoothstep(0.006, 0.002, abs(in_from_edge - 0.035)) * smoothstep(0.34, 0.24, abs(fract(step_along * 30.0) - 0.5));
            return h;
        }
        if (kind < 6.5) return 0.003 * sin(p.y * 900.0);
        if (kind < 7.5) return 0.0008 * fbm(p.xz * 60.0 + p.y * 50.0);
        if (kind < 8.5) return 0.002 * fbm(vec2(p.x * 10.0, p.y * 60.0 + p.z * 60.0));
        return 0.0;
    }

    // What a surface sees when it reflects the room: a warm lamp, a tall window and dark corners.
    vec3 room(vec3 r, float rough) {
        vec3 c = mix(vec3(0.085, 0.055, 0.035), vec3(0.16, 0.17, 0.20), smoothstep(-0.3, 0.8, r.y));
        float soft = 0.03 + 0.7 * rough;
        vec2 w = abs(vec2(r.x + 0.62, r.y - 0.48)) - vec2(0.20, 0.27);
        float pane = smoothstep(soft, -soft, max(w.x, w.y)) * step(r.z, 0.5);
        float bars = mix(smoothstep(0.0, 0.03, abs(r.x + 0.62)) * smoothstep(0.0, 0.03, abs(r.y - 0.48)), 1.0, min(rough * 4.0, 1.0));
        return c + vec3(1.5, 1.8, 2.3) * pane * bars / (1.0 + 5.0 * rough);
    }

    void main() {
        float bumps = layers.x, uneven = layers.y, worn = layers.z, fuzz = layers.w;
        vec3 o = vec3(0.05 + 0.05 * sin(lamp.w * 0.2), 1.18, -2.25);
        vec3 look = normalize(vec3(0.02, 0.34, 0.12) - o);
        vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), look));
        vec2 s = (uv - 0.5) * vec2(1.6, -1.0);
        vec3 d = normalize(look * 1.48 + side * s.x + cross(look, side) * s.y);
        vec2 hit = march(o, d, 9.0);
        vec3 p = o + d * hit.x;
        float kind = hit.y;
        if (kind < 0.5) { color = vec4(0.03, 0.025, 0.02, 1.0); return; }
        vec3 smooth_n = facing(p, 0.0015);
        vec3 n = smooth_n;

        // 1. Bumps. Tilt the surface by the slope of the detail.
        float here = relief(kind, p);
        if (bumps > 0.0) {
            float e = 0.0013;
            vec3 slope = (vec3(relief(kind, p + vec3(e, 0.0, 0.0)), relief(kind, p + vec3(0.0, e, 0.0)), relief(kind, p + vec3(0.0, 0.0, e))) - here) / e;
            slope -= n * dot(slope, n);
            n = normalize(n - bumps * min(1.0, 1.3 / max(length(slope), 0.001)) * slope);
        }

        // Paint for each thing, and one shine for all of them: this is the plastic version.
        vec3 paint = vec3(0.36, 0.19, 0.09);
        if (kind > 1.5) paint = vec3(0.86, 0.40, 0.22);
        if (kind > 2.5) paint = vec3(0.78, 0.13, 0.09);
        if (kind > 3.5) paint = vec3(0.10, 0.27, 0.33);
        if (kind > 4.5) paint = vec3(0.27, 0.115, 0.05);
        if (kind > 5.5) paint = vec3(0.76, 0.66, 0.48);
        if (kind > 6.5) paint = vec3(0.86, 0.60, 0.24);
        if (kind > 7.5) paint = vec3(0.13, 0.06, 0.03);
        if (kind > 8.5) paint = vec3(0.05, 0.02, 0.01);
        float rough = 0.36, metal = 0.0, shiny = 0.045;

        // 2. Uneven shine. Smears, polish and dry patches: roughness is a texture, not a number.
        float smear = fbm(p.xz * 4.5 + p.y * 5.0 + 3.0);
        float fine = fbm(p.xy * 26.0 + p.z * 21.0);
        if (uneven > 0.0) {
            float r = 0.62;
            if (kind < 1.5) {
                float grain = vnoise(vec2(p.x * 2.0, p.z * 60.0));
                r = mix(0.36, 0.72, smoothstep(0.35, 0.65, smear + 0.25 * (grain - 0.5)));
                // The ring a wet mug left behind.
                float ring = abs(length(p.xz - vec2(1.02, 0.22)) - 0.205);
                r = mix(r, 0.16, smoothstep(0.018, 0.006, ring + 0.012 * fine));
                paint = mix(paint * (0.6 + 0.75 * fbm(vec2(p.x * 1.6 + 7.0 * floor((p.z + 0.35) / 0.62), p.z * 26.0 + 2.0 * vnoise(p.xz * 2.0)))), paint * 0.42, smoothstep(0.018, 0.006, ring + 0.012 * fine));
            } else if (kind < 2.5) { metal = 1.0; r = 0.17 + 0.42 * smoothstep(0.42, 0.68, smear); }
            else if (kind < 3.5) r = 0.95;
            else if (kind < 4.5) {
                // Shiny glaze runs down over bare clay.
                vec3 q = p - MUG;
                float a = atan(q.z, q.x);
                float line = 0.13 + 0.035 * sin(a * 5.0) + 0.03 * sin(a * 11.0 + 1.0);
                float bare = smoothstep(line + 0.004, line - 0.004, q.y);
                r = mix(0.10 + 0.10 * smear, 0.85, bare);
                paint = mix(paint * (0.65 + 0.8 * fbm(vec2(a * 5.0, q.y * 5.0))) + vec3(0.10, 0.08, 0.05) * smoothstep(0.42, 0.48, q.y), vec3(0.46, 0.31, 0.21) * (0.8 + 0.4 * fine), bare);
            } else if (kind < 5.5) r = mix(0.30, 0.68, smoothstep(0.35, 0.62, smear));
            else if (kind < 6.5) r = 0.9;
            else if (kind < 7.5) { metal = 1.0; r = 0.16 + 0.3 * smear; }
            else if (kind < 8.5) r = 0.28 + 0.25 * smear;
            else r = 0.05;
            rough = mix(rough, r, uneven);
        }

        // 3. Wear. Hands rub the high edges and dirt collects in the low places.
        float ao = corners(p, smooth_n);
        if (worn > 0.0) {
            float bulge = clamp((scene(p - smooth_n * 0.011).x + 0.011) * 170.0, 0.0, 1.0);
            float rub = smoothstep(0.25, 0.8, bulge + 0.7 * (smear - 0.5) + 0.4 * (fine - 0.5));
            float dirt = (1.0 - ao) * (0.5 + fine);
            if (kind > 1.5 && kind < 2.5) {
                // Copper turns brown and green where nobody polishes it.
                float age = clamp(dirt * 1.5 + smoothstep(0.50, 0.72, smear) * 0.75, 0.0, 1.0);
                paint = mix(paint, vec3(0.30, 0.13, 0.08), age * 0.8);
                float green = smoothstep(0.62, 0.95, dirt + 0.5 * fine) + smoothstep(0.62, 0.72, fbm(p.xy * 9.0 + 2.0)) * smoothstep(0.24, 0.02, p.y);
                paint = mix(paint, vec3(0.22, 0.46, 0.38), min(green, 1.0) * 0.8);
                metal *= 1.0 - 0.8 * min(green, 1.0);
                rough = mix(rough, 0.7, min(green + age * 0.3, 1.0));
            } else if (kind > 4.5 && kind < 5.5) {
                paint = mix(paint * (0.75 + 0.5 * smear), vec3(0.56, 0.33, 0.17), rub * 0.8);
                rough = mix(rough, 0.72, rub);
                float line = smoothstep(0.35, 0.0, cells(in_book(p).xz * 75.0 + p.y * 60.0).y);
                paint *= 1.0 - 0.45 * line * bumps;
            } else if (kind > 6.5 && kind < 7.5) paint = mix(paint * 0.62, paint, clamp(rub + 0.3, 0.0, 1.0));
            else if (kind < 1.5) {
                float gap = 0.31 - abs(fract((p.z + 0.35) / 0.62) - 0.5) * 0.62;
                paint = mix(paint, paint * 1.55 + 0.02, smoothstep(0.035, 0.012, gap) * smoothstep(0.004, 0.012, gap) * fine * 1.4);
                paint *= 1.0 - 0.75 * smoothstep(0.012, 0.0, gap);
            } else if (kind > 3.5 && kind < 4.5) paint = mix(paint, vec3(0.50, 0.34, 0.23), rub * 0.6 * smoothstep(0.44, 0.47, p.y));
            paint *= 1.0 - 0.5 * clamp(dirt, 0.0, 1.0);
        }
        if (kind > 2.5 && kind < 3.5 && bumps > 0.0) {
            vec2 y = yarn_at(p - WOOL);
            paint *= mix(1.0, (0.28 + 0.72 * smoothstep(0.0, 0.7, y.x)) * (0.85 + 0.3 * hash21(vec2(y.y, 1.0))), bumps * step(length(p - WOOL), 0.30));
        }
        if (kind > 4.5 && kind < 5.5 && bumps > 0.0) {
            vec2 e = vec2(0.42, 0.29) - abs(in_book(p).xz);
            float q = min(e.x, e.y);
            float along = e.x < e.y ? in_book(p).z : in_book(p).x;
            if (in_book(p).y > 0.12) paint = mix(paint, vec3(0.72, 0.55, 0.32), smoothstep(0.006, 0.003, abs(q - 0.035)) * smoothstep(0.34, 0.26, abs(fract(along * 30.0) - 0.5)));
        }

        // The lamp hangs over the bench. Move it and every surface answers in its own way.
        vec3 to = lamp.xyz - p;
        float far = length(to);
        to /= far;
        vec3 power = vec3(1.0, 0.76, 0.50) * 13.0 / (0.6 + far * far);
        float open = shadow(p + smooth_n * 0.008, to, far, 14.0);
        vec3 v = -d;
        float edge = pow(1.0 - max(dot(n, v), 0.0), 5.0);
        vec3 mirror = mix(vec3(shiny), paint, metal);
        vec3 col = paint * (1.0 - metal) * power * 0.32 * max(dot(n, to), 0.0) * open;
        col += mirror * power * shine(n, v, to, max(rough, 0.09)) * open;
        vec3 seen = room(reflect(d, n), rough);
        // Things standing on the bench block the lower half of the reflection.
        float block = mix(ao, 1.0, 0.25) * smoothstep(-0.55, 0.15, reflect(d, n).y + 0.4 * rough);
        col += (mirror + (1.0 - rough) * edge * (1.0 - mirror)) * seen * block * (metal > 0.5 ? 1.7 : 1.0);
        if (metal > 0.5) col += mirror * vec3(0.22, 0.12, 0.06) * (1.0 - block);
        col += paint * (1.0 - metal) * mix(vec3(0.075, 0.05, 0.035), vec3(0.14, 0.15, 0.18), 0.5 + 0.5 * n.y) * ao;

        // 4. Fuzz. Loose fibres stick out past the edge of soft things and catch the light there.
        if (fuzz > 0.0 && kind > 2.5 && kind < 3.5) {
            float rim = 1.0 - max(dot(smooth_n, v), 0.0);
            col += vec3(1.0, 0.45, 0.32) * fuzz * (0.6 * pow(rim, 2.0)) * (power * 0.22 * open + 0.10) * (0.6 + 0.8 * fine);
        }
        if (fuzz > 0.0) {
            vec3 c = WOOL - o;
            float along = dot(c, d);
            vec3 near = o + d * along - WOOL;
            float off = length(near) - 0.274;
            if (off > 0.0 && off < 0.07 && along < hit.x + 0.2) {
                // Hairs: thin curved lines that thin out with height.
                float a = atan(dot(near, cross(look, side)), dot(near, side));
                float hair = 0.0;
                for (int i = 0; i < 3; i++) {
                    float f = float(i);
                    float g = a * (19.0 + 7.0 * f) + (0.9 + 0.5 * f) * sin(off * (38.0 + 9.0 * f) + f * 2.0 + 3.0 * sin(a * 5.0));
                    float r = hash21(vec2(floor(g), f + 3.0));
                    float tall = 0.012 + 0.055 * r * r;
                    hair += smoothstep(0.15, 0.03, abs(fract(g) - 0.5)) * smoothstep(tall, tall * 0.5, off);
                }
                vec3 l = normalize(lamp.xyz - WOOL);
                float lit = 0.35 + 0.9 * max(dot(normalize(near), l) + 0.35, 0.0);
                col = mix(col, vec3(1.0, 0.42, 0.28) * lit * 0.75, min(hair, 1.0) * 0.6 * fuzz);
            }
        }

        col = mix(vec3(0.03, 0.025, 0.02), col, exp(-0.035 * max(hit.x - 2.8, 0.0) * hit.x * hit.x));
        col = film(col * 1.05);
        col *= 1.0 - 0.6 * dot(s, s);
        color = vec4(col + (hash21(gl_FragCoord.xy + 5.0) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { lamp: float4, layers: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;
var lamp_x = 0.0;
var lamp_z = 0.0;

fn on(name: const u8[:]) -> f32 { if toggle(name) { 1.0 } else { 0.0 } }

export "tactile-materials" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(BENCH);
        built = true;
    }
    // The lamp swings over the bench by itself, or follows the pointer.
    let to_x = if hover { (px / 160.0 - 0.5) * 3.4 } else { 0.35 + 1.0 * sin(time * 0.55) };
    let to_z = if hover { (0.5 - py / 100.0) * 2.4 } else { -0.55 + 0.45 * cos(time * 0.4) };
    let k = if dt == 0.0 { 1.0 } else { min(1.0, dt * 8.0) };
    lamp_x += (to_x - lamp_x) * k;
    lamp_z += (to_z - lamp_z) * k;
    fill_screen_smooth(effect, Numbers {
        float4 { lamp_x as f32, 1.75, lamp_z as f32, time as f32 },
        float4 { on("bumps"), on("uneven"), on("wear"), on("fuzz") },
    });
}
