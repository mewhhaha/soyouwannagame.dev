namespace dust_motes_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// An attic with one roof window. The dust is not a particle system: each depth in front of the
// camera is a grid, and every cell of the grid holds one speck.
let ATTIC = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 sun;     // direction, time
        vec4 knobs;   // amount, size, only lit in the beam, soft near dust
        vec4 hand;    // pointer x, y, how hard it stirs, drift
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

    vec2 bear(vec3 p) {
        p -= vec3(0.02, 0.60, 1.0);
        p.xz = turn(-0.18) * p.xz;
        float far = length(p - vec3(0.0, 0.28, 0.0));
        if (far > 0.95) return vec2(far - 0.6, 6.0);
        vec3 m = vec3(abs(p.x), p.yz);
        float d = egg(p - vec3(0.0, 0.19, 0.0), vec3(0.165, 0.19, 0.145));
        vec3 h = p - vec3(0.0, 0.475, -0.02);
        h.xy = turn(0.13) * h.xy;
        vec3 e = vec3(abs(h.x), h.yz);
        float head = egg(h, vec3(0.155, 0.138, 0.135));
        head = blend(head, length(vec3(e.x - 0.118, e.y - 0.115, e.z * 1.5)) - 0.056, 0.02);
        d = min(d, head);
        d = min(d, limb(m, vec3(0.145, 0.29, -0.02), vec3(0.215, 0.13, -0.10), 0.062, 0.055));
        d = min(d, limb(m, vec3(0.085, 0.06, -0.06), vec3(0.135, 0.055, -0.24), 0.07, 0.066));
        float kind = 6.0;
        float snout = egg(h - vec3(0.0, -0.035, -0.115), vec3(0.062, 0.05, 0.05));
        if (snout < d) { d = snout; kind = 7.0; }
        // Paler belly, paws and ears.
        if (length(p.xy - vec2(0.0, 0.19)) < 0.105 && p.z < -0.08 || length(m.xy - vec2(0.135, 0.055)) < 0.045 && p.z < -0.26 || length(e.xy - vec2(0.118, 0.115)) < 0.032 && h.z < 0.0) kind = 7.0;
        float dark = length(e - vec3(0.052, 0.022, -0.123)) - 0.0165;
        dark = min(dark, egg(h - vec3(0.0, -0.012, -0.162), vec3(0.02, 0.014, 0.012)));
        if (dark < d) { d = dark; kind = 8.0; }
        // A red bow.
        vec3 b = vec3(abs(p.x), p.y - 0.345, p.z + 0.125);
        float bow = min(length(b) - 0.02, limb(b, vec3(0.015, 0.0, 0.0), vec3(0.068, 0.0, 0.0), 0.008, 0.032));
        if (bow < d) { d = bow; kind = 9.0; }
        return vec2(d, kind);
    }

    // What is nearest: 1 boards, 2 rafters, 3 trunk, 4 brass, 5 leather straps, 6 to 9 the bear,
    // 10 to 13 books, 14 globe, 15 cloth.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y, 1.0);
        // The roof leans in from both sides and the gable closes the end.
        float slope = dot(vec2(-abs(p.x), -p.y), vec2(0.74, 0.67)) + 2.62;

        float d = min(slope, 2.9 - p.z);
        if (d < hit.x) hit = vec2(d, 1.5);
        // Rafters, collar beams and a post.
        float z = abs(mod(p.z + 0.4, 1.15) - 0.575);

        d = max(max(z - 0.055, slope - 0.13), -slope);
        d = min(d, box(vec3(p.x, p.y - 2.35, z), vec3(2.2, 0.075, 0.05), 0.012));
        d = min(d, box(p - vec3(0.0, 2.9, 1.0), vec3(0.07, 0.09, 6.0), 0.01));
        if (d < hit.x) hit = vec2(d, 2.0);

        // A travelling trunk.
        vec3 q = p - vec3(0.0, 0.0, 1.1);
        q.xz = turn(0.1) * q.xz;
        if (length(q - vec3(0.0, 0.3, 0.0)) < 1.3) {
            d = box(q - vec3(0.0, 0.29, 0.0), vec3(0.62, 0.29, 0.38), 0.025);
            float gap = abs(q.y - 0.43) - 0.006;
            d = max(d, -max(gap, -d - 0.02));
            if (d < hit.x) hit = vec2(d, 3.0);
            vec3 m = abs(q - vec3(0.0, 0.29, 0.0)) - vec3(0.62, 0.29, 0.38);
            // Brass strips along the edges.
            d = max(box(q - vec3(0.0, 0.29, 0.0), vec3(0.63, 0.30, 0.39), 0.02), -(max(m.x, m.y) + 0.06));
            d = min(d, box(q - vec3(0.0, 0.42, -0.385), vec3(0.055, 0.07, 0.022), 0.012));
            if (d < hit.x) hit = vec2(d, 4.0);
            d = box(vec3(abs(q.x) - 0.33, q.y - 0.29, q.z), vec3(0.035, 0.302, 0.392), 0.01);
            if (d < hit.x) hit = vec2(d, 5.0);
        } else hit.x = min(hit.x, length(q - vec3(0.0, 0.3, 0.0)) - 0.95);

        vec2 b = bear(p);
        if (b.x < hit.x) hit = b;

        // Books on the floor.
        q = p - vec3(-1.02, 0.0, 0.62);
        if (length(q - vec3(0.0, 0.25, 0.0)) < 1.0) {
            for (int i = 0; i < 5; i++) {
                float f = float(i);
                vec3 c = q - vec3(0.02 * sin(f * 3.0), 0.04 + 0.078 * f, 0.02 * cos(f * 5.0));
                c.xz = turn(0.3 + 0.4 * sin(f * 2.1)) * c.xz;
                d = box(c, vec3(0.24 - 0.012 * f, 0.036, 0.17 - 0.008 * f), 0.008);
                if (d < hit.x) hit = vec2(d, abs(c.y) < 0.026 && c.x > -0.21 ? 13.0 : 10.0 + mod(f, 3.0));
            }
            // One leans against the pile.
            vec3 c = q - vec3(0.36, 0.17, -0.08);
            c.xy = turn(-0.35) * c.xy;
            c.xz = turn(0.2) * c.xz;
            d = box(c, vec3(0.03, 0.19, 0.14), 0.007);
            if (d < hit.x) hit = vec2(d, abs(c.x) < 0.02 && c.z > -0.115 ? 13.0 : 11.0);
        } else hit.x = min(hit.x, length(q - vec3(0.0, 0.25, 0.0)) - 0.65);

        // A globe on a stand.
        q = p - vec3(1.12, 0.0, 0.85);
        if (length(q - vec3(0.0, 0.4, 0.0)) < 1.05) {
            d = length(q - vec3(0.0, 0.52, 0.0)) - 0.25;
            if (d < hit.x) hit = vec2(d, 14.0);
            vec3 g = q - vec3(0.0, 0.52, 0.0);
            g.xy = turn(0.4) * g.xy;
            d = max(length(vec2(length(g.xy) - 0.285, g.z)) - 0.014, -g.x - 0.03);
            d = min(d, limb(g, vec3(0.0, 0.3, 0.0), vec3(0.0, -0.3, 0.0), 0.01, 0.01));
            d = min(d, can(q - vec3(0.0, 0.14, 0.0), 0.022 + 0.02 * cos(q.y * 30.0), 0.11, 0.01));
            if (d < hit.x) hit = vec2(d, 4.0);
            d = can(q - vec3(0.0, 0.02, 0.0), 0.17, 0.022, 0.015);
            if (d < hit.x) hit = vec2(d, 2.0);
        } else hit.x = min(hit.x, length(q - vec3(0.0, 0.4, 0.0)) - 0.65);

        // Something tall under a dust sheet at the back.
        q = p - vec3(-1.0, 0.0, 2.15);
        float fold = 0.03 * sin(atan(q.z, q.x) * 11.0) * smoothstep(1.2, 0.2, q.y);
        d = box(q - vec3(0.0, 0.6, 0.0), vec3(0.42 - 0.08 * q.y, 0.75, 0.3 - 0.05 * q.y), 0.13) - fold;
        if (d * 0.7 < hit.x) hit = vec2(d * 0.7, 15.0);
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

    // Is this point in the beam? Slide it along the light to the roof window and look at the panes.
    float beam(vec3 p, float soft) {
        vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), sun.xyz));
        vec3 up = cross(sun.xyz, side);
        vec3 c = p - vec3(0.02, 0.72, 0.85);
        vec2 q = vec2(dot(c, side), dot(c, up));
        vec2 a = abs(q) - vec2(0.60, 0.68);
        float d = max(max(a.x, a.y), max(0.022 - abs(q.x), 0.022 - abs(q.y - 0.05)));
        return smoothstep(soft, -soft, d);
    }

    vec3 paint_of(float kind, vec3 p) {
        if (kind < 1.2) {
            float row = floor(p.x / 0.21);
            float tone = hash21(vec2(row, floor(p.z * 0.5 + 5.0 * hash21(vec2(row, 2.0)))));
            float gap = smoothstep(0.0, 0.03, fract(p.x / 0.21)) * smoothstep(1.0, 0.97, fract(p.x / 0.21));
            return mix(vec3(0.20, 0.115, 0.06), vec3(0.36, 0.23, 0.13), fbm(vec2(p.x * 30.0, p.z * 2.0 + tone * 20.0)) + 0.3 * (tone - 0.5)) * (0.2 + 0.8 * gap);
        }
        if (kind < 1.8) {
            // Planks run along the roof and up the gable.
            float at = p.z > 2.85 ? p.x / 0.19 : p.y / 0.15;
            float tone = hash21(vec2(floor(at), 4.0));
            float gap = smoothstep(0.0, 0.05, fract(at)) * smoothstep(1.0, 0.95, fract(at));
            vec2 g = p.z > 2.85 ? vec2(p.x * 26.0, p.y * 2.0) : vec2(p.y * 26.0, p.z * 2.0);
            return mix(vec3(0.15, 0.09, 0.055), vec3(0.30, 0.19, 0.115), fbm(g + tone * 20.0) + 0.4 * (tone - 0.5)) * (0.2 + 0.8 * gap);
        }
        if (kind < 2.5) return mix(vec3(0.15, 0.08, 0.04), vec3(0.32, 0.19, 0.10), fbm(vec2((p.x + p.y) * 9.0, p.z * 14.0)));
        if (kind < 3.5) return vec3(0.10, 0.19, 0.19) * (0.7 + 0.6 * fbm(p.xy * 7.0 + p.z * 5.0));
        if (kind < 4.5) return vec3(0.66, 0.42, 0.15) * (0.6 + 0.6 * fbm(p.xy * 12.0 + p.z * 9.0));
        if (kind < 5.5) return vec3(0.30, 0.13, 0.05) * (0.7 + 0.6 * fbm(p.xy * 20.0));
        if (kind < 6.5) return vec3(0.50, 0.25, 0.09) * (0.72 + 0.5 * vnoise(p.xy * 65.0 + p.z * 40.0));
        if (kind < 7.5) return vec3(0.76, 0.56, 0.34) * (0.8 + 0.3 * vnoise(p.xy * 70.0));
        if (kind < 8.5) return vec3(0.015);
        if (kind < 9.5) return vec3(0.62, 0.05, 0.04);
        if (kind < 10.5) return vec3(0.40, 0.08, 0.06);
        if (kind < 11.5) return vec3(0.09, 0.20, 0.16);
        if (kind < 12.5) return vec3(0.16, 0.15, 0.30);
        if (kind < 13.5) return vec3(0.74, 0.65, 0.48) * (0.75 + 0.25 * sin(p.y * 700.0));
        if (kind < 14.5) {
            vec3 q = normalize(p - vec3(1.12, 0.52, 0.85));
            q.xy = turn(0.4) * q.xy;
            q.xz = turn(sun.w * 0.05) * q.xz;
            float map = fbm(q.xy * 2.3 + q.z * 1.7 + 4.0);
            vec3 c = mix(vec3(0.16, 0.34, 0.38), vec3(0.66, 0.50, 0.24), smoothstep(0.47, 0.50, map));
            float lines = min(abs(fract(q.y * 4.0) - 0.5), abs(fract(atan(q.z, q.x) * 1.91) - 0.5) * sqrt(max(1.0 - q.y * q.y, 0.0)));
            return c * (0.75 + 0.25 * smoothstep(0.0, 0.03, lines));
        }
        return vec3(0.62, 0.58, 0.52) * (0.9 + 0.15 * fbm(p.xy * 4.0));
    }

    const float NEAR = 0.55;

    // Specks at ten depths. Each one is a real place in the room, so it can ask whether it is in
    // the beam, whether something hides it, and how far out of focus it is.
    vec3 dust(vec3 o, vec3 d, float far) {
        vec3 sum = vec3(0.0);
        float time = sun.w;
        for (int i = 0; i < 12; i++) {
            float f = float(i);
            float z = NEAR * pow(1.185, f);
            float t = z / d.z;
            if (t > far) break;
            vec3 p = o + d * t;
            // Near specks are few and big on the screen. Cells grow with distance so the count stays even.
            float cell_size = 0.075 + 0.055 * z;
            vec2 q = p.xy;
            // The pointer pushes the air aside.
            vec2 from = (uv - hand.xy) * vec2(1.6, -1.0);
            q -= from * hand.z * 0.30 * exp(-dot(from, from) * 30.0) * z;
            // Slow currents carry everything, and each depth has its own.
            q += hand.w * vec2(0.030 * time + 0.05 * sin(time * 0.31 + f), 0.012 * time + 0.04 * sin(time * 0.23 + f * 2.0));
            q += hand.w * 0.03 * vec2(sin(p.y * 4.0 + time * 0.5 + f), cos(p.x * 4.0 + time * 0.4 + f));
            q = q / cell_size + f * vec2(7.3, 3.9);
            vec2 cell = floor(q);
            float r = hash21(cell + f * 19.0);
            if (r > knobs.x) continue;
            float r2 = fract(r * 77.7), r3 = fract(r * 391.3);
            vec2 at = 0.5 + 0.27 * vec2(sin(r2 * 6.3 + time * 0.4 * hand.w), cos(r3 * 6.3 + time * 0.33 * hand.w));
            float off = length(fract(q) - at) * cell_size;
            // Focus is on the bear. Specks close to the lens spread into soft discs and get fainter.
            float size = (0.0034 + 0.0050 * r2 * r2) * knobs.y;
            float blur = knobs.w * 0.013 * abs(1.0 / z - 1.0 / 2.9) * z + 0.0009 * z;
            float wide = size + blur;
            float dim = min(size * size / (wide * wide) * 3.0, 1.0);
            float disc = smoothstep(wide, max(wide - blur - 0.0006 * z, 0.0) * 0.8, off) * dim;
            // A flake flashes as it tumbles.
            float flash = 0.45 + 0.9 * pow(0.5 + 0.5 * sin(time * (0.8 + r3 * 1.7) + r2 * 40.0), 3.0);
            float lit = mix(0.42, beam(p, 0.05) * 2.6 + 0.012, knobs.z);
            sum += disc * lit * flash;
        }
        return sum * vec3(1.0, 0.83, 0.58);
    }

    void main() {
        float time = sun.w;
        vec3 o = vec3(0.06 * sin(time * 0.17), 1.02, -1.95);
        vec2 s = (uv - 0.5) * vec2(1.6, -1.0);
        vec3 d = normalize(vec3(s.x, s.y - 0.07, 1.28));
        vec2 hit = march(o, d, 9.0);
        vec3 p = o + d * hit.x;
        float kind = hit.y;
        vec3 n = facing(p, 0.0015);
        vec3 paint = paint_of(kind, p);
        vec3 sunlight = vec3(1.0, 0.76, 0.47) * 9.0;

        if (kind < 2.5) {
            vec2 a = p.xz * vec2(24.0, 3.0) + p.y * 11.0;
            float b = fbm(a);
            n = normalize(n + 0.35 * vec3(b - fbm(a + vec2(0.3, 0.0)), 0.0, b - fbm(a + vec2(0.0, 0.3))));
        } else if (kind > 5.5 && kind < 7.5) {
            // Plush: tiny tufts tip the surface every way.
            vec2 a = p.xy * 95.0 + p.z * 60.0;
            n = normalize(n + 0.55 * vec3(vnoise(a) - 0.5, vnoise(a + 31.0) - 0.5, 0.0));
        }
        float lit_here = beam(p, 0.012);
        float open = lit_here > 0.0 ? lit_here * shadow(p + n * 0.01, sun.xyz, 1.6, 30.0) : 0.0;
        float ao = corners(p, n);
        vec3 col = paint * sunlight * max(dot(n, sun.xyz), 0.0) * open;
        // Light spreads from the bright patch on the trunk into the rest of the room.
        vec3 patch_at = vec3(0.0, 0.75, 0.8) - p;
        float near = 1.0 / (0.5 + dot(patch_at, patch_at));
        col += paint * vec3(1.0, 0.62, 0.34) * 0.34 * near * (0.6 + 0.4 * dot(n, normalize(patch_at))) * ao;
        col += paint * vec3(0.10, 0.13, 0.19) * (0.6 + 0.4 * n.y) * ao;
        float edge = pow(1.0 - max(dot(n, -d), 0.0), 3.0);
        if (kind > 5.5 && kind < 7.5) col += paint * edge * (sunlight * 0.45 * lit_here + vec3(0.12, 0.10, 0.09));
        if (kind > 3.5 && kind < 4.5 || kind > 13.5 && kind < 14.5) col += (kind > 13.0 ? vec3(1.0) : paint) * (sunlight * 0.4 * shine(n, -d, sun.xyz, 0.32) * open + vec3(0.30, 0.22, 0.15) * edge * ao);
        if (kind > 7.5 && kind < 8.5) col += vec3(0.9) * smoothstep(0.93, 0.97, dot(n, normalize(vec3(0.35, 0.6, -0.7))));

        // The beam itself: air that is too fine to see as specks.
        float air = 0.0, jitter = hash21(gl_FragCoord.xy);
        for (int i = 0; i < 28; i++) {
            vec3 at = o + d * hit.x * (float(i) + jitter) / 28.0;
            air += beam(at, 0.08) * (0.6 + 0.8 * vnoise(at.xy * 3.0 + vec2(time * 0.10, at.z * 2.0)));
        }
        col += sunlight * air * hit.x / 28.0 * 0.0125;
        col += dust(o, d, hit.x);

        col = film(col * 0.95);
        col *= 1.0 - 0.6 * dot(s, s);
        color = vec4(col + (hash21(gl_FragCoord.xy + 5.0) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { sun: float4, knobs: float4, hand: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;
var hand_x = 80.0;
var hand_y = 50.0;
var stir = 0.0;

export "dust-motes" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(ATTIC);
        built = true;
    }
    // Move the pointer through the air and the dust parts around it, then drifts back.
    let k = min(1.0, dt * 7.0);
    if hover {
        hand_x += (px - hand_x) * k;
        hand_y += (py - hand_y) * k;
    }
    stir += ((if hover { 1.0 } else { 0.0 }) - stir) * min(1.0, dt * 3.0);
    fill_screen_smooth(effect, Numbers {
        float4 { 0.5290, 0.7940, 0.2997, time as f32 },
        float4 {
            number_control("amount", 0.8) as f32,
            number_control("size", 1.0) as f32,
            if toggle("beam") { 1.0 } else { 0.0 },
            if toggle("focus") { 1.0 } else { 0.0 },
        },
        float4 { (hand_x / 160.0) as f32, (hand_y / 100.0) as f32, stir as f32, number_control("drift", 1.0) as f32 },
    });
}
