namespace flat_to_finished_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// One forest shrine, lit in six layers. The shapes and paint never change, only the light does.
let SHRINE = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D places;
    layout(set = 2, binding = 1) uniform sampler2D lights;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 first;   // key light, fill, materials, fog: how far each layer is faded in
        vec4 second;  // dust, grade, time, divider
        vec4 job;     // which pass this is
    };

    const vec3 SUN = vec3(0.4767, 0.5932, 0.6488);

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

    float ground(vec2 p) {
        return 0.16 * vnoise(p * 0.8) + 0.45 * smoothstep(1.3, 5.0, abs(p.x)) - 0.08;
    }

    // A fox sits on the path and looks at the gate.
    vec2 fox(vec3 p) {
        p -= vec3(-0.52, 0.06, -1.9);
        p.xz = turn(-0.65) * p.xz;
        float d = length(p - vec3(0.1, 0.35, 0.0));
        if (d > 0.85) return vec2(d - 0.7, 5.0);
        float body = blend(egg(p - vec3(-0.06, 0.17, 0.0), vec3(0.19, 0.18, 0.15)), limb(p, vec3(-0.02, 0.22, 0.0), vec3(0.12, 0.45, 0.0), 0.15, 0.09), 0.1);
        vec3 m = vec3(p.xy, abs(p.z));
        body = blend(body, limb(m, vec3(0.13, 0.34, 0.05), vec3(0.17, 0.03, 0.055), 0.05, 0.032), 0.05);
        vec3 h = p - vec3(0.19, 0.6, 0.0);
        float head = blend(egg(h, vec3(0.12, 0.105, 0.115)), limb(h, vec3(0.06, -0.02, 0.0), vec3(0.22, -0.055, 0.0), 0.06, 0.018), 0.05);
        vec3 e = vec3(h.xy, abs(h.z));
        float ear = max(limb(e, vec3(-0.03, 0.06, 0.065), vec3(-0.05, 0.22, 0.095), 0.052, 0.006), -(e.x + 0.02) - 0.07);
        head = blend(head, ear, 0.02);
        body = blend(body, head, 0.06);
        float tail = limb(p, vec3(-0.2, 0.08, 0.02), vec3(-0.42, 0.09, 0.16), 0.055, 0.1);
        tail = blend(tail, limb(p, vec3(-0.42, 0.09, 0.16), vec3(-0.5, 0.13, 0.42), 0.1, 0.03), 0.06);
        float kind = 5.0;
        // White cheeks, a white bib that narrows downwards, and a white tail tip.
        float bib = length((p - vec3(0.2, 0.43, 0.0)) / vec3(0.12, 0.17, 0.085));
        if (h.y < -0.03 - 0.25 * abs(h.x - 0.12) && h.x > 0.02 && h.y > -0.13 || bib < 1.0 || p.z > 0.3 && p.x < -0.3) kind = 6.0;
        if (h.x > 0.205 || p.y < 0.15 && p.x > 0.08 || h.y > 0.155 || length(e - vec3(0.085, 0.025, 0.085)) < 0.021) kind = 7.0;
        return vec2(min(body, tail), kind);
    }

    // What is nearest: 1 earth, 2 stone, 3 bark, 4 red paint, 5 to 7 fox, 8 lamp, 9 black lacquer.
    vec2 scene(vec3 p) {
        vec2 hit = vec2((p.y - ground(p.xz)) * 0.8, 1.0);

        // Stepping stones up the path.
        float row = clamp(floor(p.z / 0.85 + 0.5), -6.0, 4.0);
        vec3 q = p - vec3(0.13 * sin(row * 2.4), 0.05, row * 0.85);
        q.xz = turn(0.12 * sin(row * 5.1)) * q.xz;
        float d = box(q, vec3(0.62 + 0.08 * sin(row * 3.3), 0.08, 0.35), 0.05);
        if (d < hit.x) hit = vec2(d, 2.0);

        // Two stone lanterns.
        q = vec3(abs(p.x) - 1.55, p.y, p.z - 0.3);
        if (length(q - vec3(0.0, 0.7, 0.0)) < 1.4) {
            d = box(q - vec3(0.0, 0.14, 0.0), vec3(0.25, 0.1, 0.25), 0.03);
            d = min(d, can(q - vec3(0.0, 0.48, 0.0), 0.10 + 0.03 * cos(q.y * 9.0), 0.3, 0.02));
            d = min(d, box(q - vec3(0.0, 0.8, 0.0), vec3(0.23, 0.05, 0.23), 0.02));
            vec3 c = abs(q - vec3(0.0, 0.97, 0.0));
            d = min(d, box(vec3(c.x - 0.14, c.y, c.z - 0.14), vec3(0.035, 0.14, 0.035), 0.01));
            float roof = max(max(c.x, c.z) * 0.62 + (q.y - 1.33) * 0.78, 1.1 + 0.25 * max(c.x, c.z) * max(c.x, c.z) - q.y);
            d = min(d, max(roof, max(c.x, c.z) - 0.33));
            d = min(d, length(q - vec3(0.0, 1.34, 0.0)) - 0.065);
            if (d < hit.x) hit = vec2(d, 2.0);
            d = box(q - vec3(0.0, 0.97, 0.0), vec3(0.09, 0.11, 0.09), 0.03);
            if (d < hit.x) hit = vec2(d, 8.0);
        } else hit.x = min(hit.x, length(q - vec3(0.0, 0.7, 0.0)) - 1.0);

        // The gate.
        q = p - vec3(0.0, 0.0, 1.9);
        float lift = 0.05 * q.x * q.x;
        vec3 side = vec3(abs(q.x), q.yz);
        d = limb(side, vec3(1.22, 0.0, 0.0), vec3(1.1, 2.5, 0.0), 0.15, 0.12);
        d = min(d, box(q - vec3(0.0, 2.08, 0.0), vec3(1.5, 0.09, 0.06), 0.015));
        d = min(d, box(q - vec3(0.0, 2.58 + lift, 0.0), vec3(1.75, 0.09, 0.12), 0.02) * 0.9);
        d = min(d, box(q - vec3(0.0, 2.32, 0.0), vec3(0.15, 0.17, 0.05), 0.01));
        if (d < hit.x) hit = vec2(d, 4.0);
        d = box(q - vec3(0.0, 2.73 + lift, 0.0), vec3(1.9, 0.055, 0.2), 0.02) * 0.9;
        d = min(d, can(side - vec3(1.215, 0.16, 0.0), 0.185, 0.16, 0.02));
        if (d < hit.x) hit = vec2(d, 9.0);

        // Big cedars close by, then rows of them further back.
        vec3 trees[7] = vec3[7](vec3(-2.75, -1.0, 0.36), vec3(3.1, -0.3, 0.42), vec3(-3.5, 2.6, 0.5), vec3(2.9, 3.6, 0.40), vec3(-1.9, 5.2, 0.34), vec3(1.6, 6.4, 0.38), vec3(4.9, 1.8, 0.4));
        for (int i = 0; i < 7; i++) {
            vec2 c = p.xz - trees[i].xy - 0.05 * p.y * vec2(sin(float(i) * 2.0), 0.3);
            float r = length(c), a = atan(c.y, c.x);
            float wide = trees[i].z * (1.0 + 0.7 * exp(-2.2 * max(p.y, 0.0)) * (1.0 + 0.3 * sin(a * 5.0 + float(i))));
            d = (r - wide - 0.018 * sin(a * 13.0 + 1.5 * sin(p.y * 1.3 + float(i)))) * 0.8;
            if (d < hit.x) hit = vec2(d, 3.0);
        }
        if (p.z > 6.0) {
            vec2 cell = floor(p.xz / 2.4);
            vec2 c = (fract(p.xz / 2.4) - 0.5) * 2.4 - 0.55 * (vec2(hash21(cell), hash21(cell + 7.0)) - 0.5);
            d = abs(cell.x + 0.5) < 1.0 && cell.y < 5.0 || cell.y > 5.0 ? 9.0 : (length(c) - 0.16 - 0.16 * hash21(cell + 3.0)) * 0.8;
            // Never step past the edge of a cell without looking at the tree in the next one.
            vec2 rim = 0.5 - abs(fract(p.xz / 2.4) - 0.5);
            hit.x = min(hit.x, min(rim.x, rim.y) * 2.4 + 0.12);
            if (d < hit.x) hit = vec2(d, 3.0);
        } else hit.x = min(hit.x, 6.3 - p.z + 0.2);

        // Mossy boulders.
        d = egg(p - vec3(1.35, 0.1, -2.2), vec3(0.42, 0.3, 0.34));
        d = min(d, egg(p - vec3(-1.75, 0.12, -0.9), vec3(0.4, 0.26, 0.3)));
        d = min(d, egg(p - vec3(1.0, 0.05, -2.75), vec3(0.2, 0.15, 0.2)));
        if (d < hit.x) hit = vec2(d * 0.9, 2.5);

        vec2 f = fox(p);
        return f.x < hit.x ? f : hit;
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

    // Leaves overhead let the sun through in patches.
    // Every point on one sunbeam gets the same answer, so the patches become shafts in the fog.
    float canopy(vec3 p) {
        vec2 q = vec2(dot(p, normalize(cross(SUN, vec3(0.0, 1.0, 0.0)))), dot(p, normalize(cross(SUN, vec3(0.8, 0.0, -0.6)))));
        float sway = 0.05 * sin(second.z * 0.7);
        float gap = vnoise(q * 1.15 + vec2(3.2 + sway, 1.4)) * 0.65 + vnoise(q * 3.1 + sway * 3.0) * 0.35;
        // One wide opening lights the fox.
        vec2 f = q - vec2(dot(vec3(-0.5, 0.4, -1.9), normalize(cross(SUN, vec3(0.0, 1.0, 0.0)))), dot(vec3(-0.5, 0.4, -1.9), normalize(cross(SUN, vec3(0.8, 0.0, -0.6)))));
        gap += 0.35 * exp(-3.5 * dot(f, f));
        return smoothstep(0.47, 0.60, gap);
    }

    vec3 paint_of(float kind, vec3 p) {
        if (kind < 1.5) return mix(vec3(0.13, 0.17, 0.05), vec3(0.20, 0.13, 0.07), smoothstep(0.45, 0.65, fbm(p.xz * 1.7)));
        if (kind < 2.2) return vec3(0.33, 0.33, 0.31);
        if (kind < 2.8) return vec3(0.24, 0.28, 0.18);
        if (kind < 3.5) return vec3(0.22, 0.13, 0.085);
        if (kind < 4.5) return vec3(0.68, 0.09, 0.035);
        if (kind < 5.5) return vec3(0.82, 0.27, 0.05);
        if (kind < 6.5) return vec3(0.85, 0.78, 0.68);
        if (kind < 7.5) return vec3(0.05, 0.035, 0.03);
        if (kind < 8.5) return vec3(0.9, 0.75, 0.5);
        return vec3(0.035, 0.03, 0.035);
    }

    // Small bumps: bark ridges, pitted stone, clumps of moss.
    float relief(float kind, vec3 p) {
        if (kind < 1.5) return 0.05 * fbm(p.xz * 9.0) + 0.02 * vnoise(p.xz * 45.0);
        if (kind < 2.8) return 0.014 * fbm(p.xz * 11.0 + p.y * 9.0) + 0.006 * vnoise(p.xy * 40.0 + p.z * 31.0);
        if (kind < 3.5) return 0.05 * fbm(vec2(atan(p.z, p.x) * 3.0 + (p.x + p.z) * 9.0, p.y * 1.8));
        if (kind < 4.5) return 0.004 * fbm(vec2((p.x + p.z) * 22.0, p.y * 3.0));
        if (kind < 7.5) return 0.007 * vnoise(vec2(p.x * 60.0 + p.z * 40.0, p.y * 28.0));
        return 0.0;
    }

    // Dust drifts at several depths. Each depth is a grid with one speck in every cell.
    vec3 dust(vec3 o, vec3 d, float far) {
        vec3 sum = vec3(0.0);
        for (int i = 0; i < 9; i++) {
            float z = 0.9 + 0.62 * float(i);
            float t = z / d.z;
            if (t > far) break;
            vec3 p = o + d * t;
            vec2 q = p.xy / 0.42 + vec2(second.z * 0.05 + float(i) * 3.7, -second.z * 0.03 + float(i) * 1.9);
            vec2 cell = floor(q);
            float r = hash21(cell + float(i) * 17.0);
            vec2 at = vec2(0.5) + 0.32 * vec2(sin(r * 60.0 + second.z * 0.5), cos(r * 91.0 + second.z * 0.4));
            float off = length(fract(q) - at) * 0.42;
            float size = 0.007 + 0.009 * r;
            sum += smoothstep(size, size * 0.2, off) * (0.05 + 1.5 * canopy(p)) * step(0.3, r);
        }
        return sum * vec3(1.0, 0.72, 0.38);
    }

    void main() {
        // Rays are aimed through the middle of a stored pixel, so every pass agrees on them.
        vec2 at = (floor(uv * vec2(960.0, 601.0)) + 0.5) / vec2(960.0, 601.0);
        float time = second.z;
        // Left of the divider every layer is off.
        float on = step(second.w, uv.x * 160.0);
        float key = first.x * on, fill = first.y * on, stuff = first.z * on, fog = first.w * on;
        float motes = second.x * on, grade = second.y * on;

        vec3 o = vec3(0.28, 1.12, -5.4);
        vec2 s = (at - 0.5) * vec2(1.6, -1.0);
        vec3 d = normalize(vec3(s.x - 0.02, s.y + 0.09, 1.12));

        if (job.x < 0.5) {
            vec2 met = march(o, d, 26.0);
            vec3 q = o + d * met.x;
            color = keep_place(met.x, 26.0, met.y, met.y > 0.5 ? corners(q, facing(q, 0.002 + 0.0008 * met.x)) : 1.0);
            return;
        }
        vec4 hit = kept_place(at, 26.0);
        vec3 p = o + d * hit.x;
        float kind = hit.y;
        if (job.x < 1.5) {
            vec3 m = facing(p, 0.002 + 0.0008 * hit.x);
            color = keep_light(m, kind > 0.5 ? shadow(p + m * 0.015, SUN, 9.0, 14.0) : 1.0);
            return;
        }
        vec4 light_here = kept_light(at);
        vec3 sunlight = vec3(1.0, 0.66, 0.34) * 7.5;

        // Behind the trees: gaps in the leaves.
        float leaves = fbm(d.xy * 9.0 + 3.0);
        vec3 flat_col = vec3(0.42, 0.52, 0.45);
        vec3 col = mix(vec3(0.42, 0.52, 0.45), mix(vec3(0.03, 0.05, 0.03), vec3(0.9, 0.85, 0.5), smoothstep(0.45, 0.7, leaves)), max(key, fill));

        if (kind > 0.5) {
            vec3 n = light_here.xyz;
            vec3 plain = n;
            vec3 paint = paint_of(kind, p);
            // Before: one grey light from the camera, the same everywhere.
            flat_col = paint * (0.75 + 0.35 * max(dot(n, normalize(vec3(-0.3, 0.6, -0.7))), 0.0)) * 1.25;

            // Materials: bumps, uneven colour and uneven shine.
            float rough = 0.75;
            float gloss = 0.0;
            if (stuff > 0.0) {
                float here = relief(kind, p);
                vec3 slope = vec3(relief(kind, p + vec3(0.006, 0.0, 0.0)), relief(kind, p + vec3(0.0, 0.006, 0.0)), relief(kind, p + vec3(0.0, 0.0, 0.006))) - here;
                slope /= 0.006;
                n = normalize(n - stuff * 1.1 * (slope - n * dot(slope, n)));
                float worn = fbm(p.xy * 5.0 + p.z * 4.0);
                paint = mix(paint, paint * (0.55 + 0.9 * worn), stuff);
                float moss = smoothstep(0.35, 0.8, plain.y + 0.7 * (worn - 0.5));
                if (kind > 1.6 && kind < 2.8) paint = mix(paint, vec3(0.13, 0.2, 0.035) * (0.7 + worn), stuff * moss * (kind > 2.2 ? 1.0 : 0.55));
                if (kind > 2.8 && kind < 3.5) paint = mix(paint, vec3(0.10, 0.17, 0.035), stuff * smoothstep(1.3, 0.1, p.y + worn));
                gloss = stuff * (kind > 3.5 && kind < 4.5 || kind > 8.5 ? 1.0 : kind > 1.6 && kind < 2.2 ? 0.9 : 0.35);
                rough = kind > 8.5 ? 0.25 : kind > 3.5 && kind < 4.5 ? mix(0.28, 0.6, worn) : kind < 2.2 && kind > 1.6 ? mix(0.3, 0.75, worn) : 0.7;
            }

            float open = light_here.w * canopy(p);
            float sun = max(dot(n, SUN), 0.0) * open;
            float ao = hit.z;
            vec3 lit = paint * sunlight * sun * key;
            // The sky fills the shadows with blue, and sunlit ground throws some warmth back up.
            vec3 sky = mix(vec3(0.16), vec3(0.16, 0.27, 0.36) * (0.7 + 0.6 * n.y) + vec3(0.20, 0.13, 0.05) * max(0.4 - n.y, 0.0), fill);
            lit += paint * sky * mix(1.0, ao, fill) * mix(1.0, 1.5, fill);
            // Fur and leaves catch light round their edges.
            float edge = pow(1.0 - max(dot(n, -d), 0.0), 3.0);
            lit += sunlight * gloss * 0.6 * shine(n, -d, SUN, rough) * open * key;
            lit += gloss * edge * ao * vec3(0.20, 0.27, 0.30) * (1.0 - 0.6 * rough);
            if (kind > 4.5 && kind < 7.5) lit += paint * sunlight * edge * 0.6 * stuff * key * max(0.3, open) * max(dot(plain, SUN) + 0.6, 0.0);
            // The lanterns are real lights once the fill comes on.
            if (kind > 7.5 && kind < 8.5) lit += vec3(3.4, 1.5, 0.4) * max(fill, 0.15);
            vec3 lamp = vec3(sign(p.x) * 1.55, 0.97, 0.3) - p;
            lit += paint * vec3(1.0, 0.42, 0.10) * fill * 0.22 * max(dot(n, normalize(lamp)), 0.0) / (0.12 + dot(lamp, lamp));

            float any = max(max(key, fill), max(stuff, max(fog, max(motes, grade))));
            col = mix(flat_col, lit, clamp(max(key, fill), 0.0, 1.0));
            if (key + fill < 0.01) col = flat_col * mix(1.0, 0.9, any);
        }

        // Fog: far things fade, and the air itself is bright wherever a sunbeam crosses it.
        if (fog > 0.0) {
            float reach = min(hit.x, 16.0);
            float beam = 0.0;
            float jitter = hash21(gl_FragCoord.xy);
            for (int i = 0; i < 22; i++) {
                vec3 at = o + d * reach * (float(i) + jitter) / 22.0;
                beam += canopy(at) * exp(-0.35 * max(at.y - 0.4, 0.0));
            }
            beam *= reach / 22.0;
            float toward = pow(max(dot(d, SUN), 0.0), 3.0);
            float thick = 1.0 - exp(-0.0065 * hit.x * hit.x);
            vec3 air = mix(vec3(0.075, 0.135, 0.15), vec3(0.36, 0.33, 0.25), toward);
            col = mix(col, air, thick * fog * 0.92);
            col += vec3(1.0, 0.70, 0.42) * beam * (0.028 + 0.10 * toward) * fog * max(key, 0.15);
        }
        if (motes > 0.0) col += dust(o, d, hit.x) * motes * 1.1;

        // Grade: a film curve, warm lights against cool shadows, and darker corners.
        vec3 plain_out = pow(clamp(col, 0.0, 1.0), vec3(1.0 / 2.2));
        vec3 graded = col * 0.95;
        float light = dot(graded, vec3(0.3, 0.6, 0.1));
        graded = mix(graded * vec3(0.84, 1.0, 1.14), graded * vec3(1.07, 1.0, 0.92), smoothstep(0.02, 0.5, light));
        graded = film(graded);
        graded = mix(vec3(dot(graded, vec3(0.3, 0.6, 0.1))), graded, 1.12);
        graded *= 1.0 - 0.55 * dot(s, s);
        col = mix(plain_out, graded, grade);
        color = vec4(col + (hash21(gl_FragCoord.xy + 3.0) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { first: float4, second: float4, job: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;
var kept_ready = false;

// Layer number `i` fades in when its turn comes. Its switch can hold it back.
fn layer(i: f64, on: bool, time: f64) -> f64 {
    if !on { return 0.0; }
    let k = clamp((time - 1.2 - i * 1.8) / 0.9, 0.0, 1.0);
    return k * k * (3.0 - 2.0 * k);
}

export "flat-to-finished" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(SHRINE);
        built = true;
    }
    // Pointing at the picture shows every layer at once, with the flat version left of the divider.
    let clock = if hover { 99.0 } else { time % 18.0 };
    let split = if hover { clamp(px, 2.0, 158.0) } else { -1.0 };
    var numbers = Numbers {
        float4 {
            layer(0.0, toggle("key"), clock) as f32,
            layer(1.0, toggle("fill"), clock) as f32,
            layer(2.0, toggle("materials"), clock) as f32,
            layer(3.0, toggle("fog"), clock) as f32,
        },
        float4 {
            layer(4.0, toggle("dust"), clock) as f32,
            layer(5.0, toggle("grade"), clock) as f32,
            time as f32,
            split as f32,
        },
        float4 { 0.0, 0.0, 0.0, 0.0 },
    };
    // Nothing in the shrine moves, so its shapes and shadows are worked out once.
    if !kept_ready {
        keep_pass(effect, 0, numbers);
        numbers.job.x = 1.0;
        keep_pass(effect, 1, numbers);
        kept_ready = true;
    }
    numbers.job.x = 2.0;
    keep_finish(effect, numbers);

    if hover {
        rect(split - 0.2, 0.0, 0.4, 100.0, "#ffffff");
        if split > 24.0 { chip("FLAT", 3.0, 18.0); }
        if split < 126.0 { chip("FINISHED", 129.0, 28.0); }
        return;
    }
    let step = floor((clock - 1.2) / 1.8);
    if clock < 1.2 { chip("FLAT", 3.0, 18.0); }
    else if step == 0.0 { chip("KEY LIGHT", 3.0, 31.0); }
    else if step == 1.0 { chip("+ FILL", 3.0, 23.0); }
    else if step == 2.0 { chip("+ MATERIALS", 3.0, 36.0); }
    else if step == 3.0 { chip("+ FOG", 3.0, 20.0); }
    else if step == 4.0 { chip("+ DUST", 3.0, 23.0); }
    else if step == 5.0 { chip("+ GRADE", 3.0, 26.0); }
}

fn chip(text: const u8[:], x: f64, w: f64) {
    opacity(0.75);
    round_rect(x, 3.0, w, 7.6, 2.0, "#0b0d18");
    opacity(1.0);
    label(text, x + w / 2.0, 4.9, "#ffffff", 3.7, 1.0);
}
