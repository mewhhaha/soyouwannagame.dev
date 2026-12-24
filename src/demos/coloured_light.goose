namespace coloured_light_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// One hallway, one child, two lamps. Nothing changes between the four moods except the colour
// and strength of those two lamps.
let HALLWAY = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D places;
    layout(set = 2, binding = 1) uniform sampler2D lights;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 lamp;     // the hanging lamp, time
        vec4 key;      // its colour, haze
        vec4 second;   // the colour from the open door, which pass this is
        vec4 shade;    // the colour left in the shadows
    };

    const vec3 DOOR = vec3(3.15, 1.75, 2.75);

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

    // A child in a raincoat, holding a bear by the arm.
    vec2 child(vec3 p) {
        p -= vec3(-0.30, 0.0, 1.75);
        p.xz = turn(0.75) * p.xz;
        float far = length(p - vec3(0.0, 0.55, 0.0));
        if (far > 1.15) return vec2(far - 0.8, 10.0);
        vec3 m = vec3(abs(p.x), p.yz);
        float k = clamp((0.80 - p.y) / 0.5, 0.0, 1.0);
        float d = max(length(p.xz * vec2(1.0, 1.15)) - mix(0.115, 0.215, k) - 0.008 * k * sin(atan(p.z, p.x) * 8.0), max(p.y - 0.80, 0.30 - p.y)) * 0.85;
        d = blend(d, limb(m, vec3(0.04, 0.77, 0.0), vec3(0.12, 0.73, 0.0), 0.06, 0.055), 0.06);
        d = blend(d, limb(m, vec3(0.135, 0.72, 0.0), vec3(0.205, 0.47, -0.03), 0.055, 0.052), 0.03);
        vec3 h = p - vec3(0.0, 0.97, 0.0);
        // The hood, open at the front.
        float hood = egg(h - vec3(0.0, 0.01, 0.02), vec3(0.175, 0.19, 0.18));
        hood = blend(hood, limb(h, vec3(0.0, 0.12, 0.06), vec3(0.0, 0.22, 0.13), 0.08, 0.025), 0.07);
        hood = max(hood, -egg(h - vec3(0.0, -0.01, -0.14), vec3(0.122, 0.135, 0.13)));
        d = blend(d, hood, 0.02);
        vec2 hit = vec2(d, 10.0);
        d = egg(h - vec3(0.0, -0.005, -0.015), vec3(0.128, 0.142, 0.132));
        d = min(d, length(h - vec3(0.0, -0.025, -0.148)) - 0.016);
        d = min(d, length(m - vec3(0.21, 0.43, -0.035)) - 0.038);
        if (d < hit.x) hit = vec2(d, length(vec2(abs(h.x) - 0.048, h.y - 0.008)) < 0.017 && h.z < -0.08 ? 13.0 : 11.0);
        // A fringe of hair.
        d = max(egg(h - vec3(0.0, 0.0, -0.008), vec3(0.137, 0.150, 0.140)), 0.055 + 0.018 * sin(h.x * 60.0) - h.y);
        if (d < hit.x) hit = vec2(d, 12.0);
        d = limb(m, vec3(0.07, 0.34, 0.0), vec3(0.07, 0.10, 0.0), 0.05, 0.045);
        if (d < hit.x) hit = vec2(d, 14.0);
        d = blend(limb(m, vec3(0.075, 0.20, 0.0), vec3(0.075, 0.06, 0.0), 0.066, 0.062), limb(m, vec3(0.075, 0.05, 0.0), vec3(0.08, 0.045, -0.09), 0.055, 0.05), 0.04);
        d = max(d, -p.y);
        if (d < hit.x) hit = vec2(d, 15.0);
        // The bear hangs from one paw.
        vec3 b = p - vec3(-0.27, 0.23, -0.05);
        b.xy = turn(-0.18) * b.xy;
        vec3 c = vec3(abs(b.x), b.yz);
        d = egg(b, vec3(0.062, 0.082, 0.055));
        d = blend(d, length(b - vec3(0.0, 0.12, -0.005)) - 0.058, 0.015);
        d = min(d, length(c - vec3(0.045, 0.165, 0.0)) - 0.022);
        d = min(d, limb(b, vec3(0.05, 0.05, 0.0), vec3(0.075, 0.18, 0.01), 0.022, 0.02));
        d = min(d, limb(b, vec3(-0.05, 0.04, 0.0), vec3(-0.095, -0.03, 0.0), 0.022, 0.02));
        d = min(d, limb(c, vec3(0.032, -0.06, 0.0), vec3(0.05, -0.135, -0.015), 0.026, 0.026));
        if (d < hit.x) hit = vec2(d, 16.0);
        return hit;
    }

    // What is nearest: 1 floor, 2 wall, 3 white wood, 4 ceiling, 5 door, 6 metal, 7 picture,
    // 8 window, 9 the room next door, 10 to 16 the child, 17 ball, 18 rug.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y, 1.0);
        // The right-hand wall is thick and has a doorway in it.
        float gap = max(abs(p.z - 2.9) - 0.52, p.y - 2.08);
        float d = min(p.x + 1.35, max(max(1.35 - p.x, p.x - 1.52), -gap));
        d = min(d, 6.6 - p.z);
        if (d < hit.x) hit = vec2(d, 2.0);
        if (p.x > 1.5) {
            d = min(4.1 - p.x, min(4.6 - p.z, p.z - 0.6));
            if (d < hit.x) hit = vec2(d, 9.0);
        }
        d = 2.72 - p.y;
        if (d < hit.x) hit = vec2(d, 4.0);

        // Skirting, panel rail and cornice run along the walls, but not across the doorway.
        float side = min(p.x + 1.35, max(1.35 - p.x, 0.06 - gap));
        side = min(max(side, -1.0), 6.6 - p.z);
        d = max(side - 0.035, abs(p.y - 0.09) - 0.09);
        d = min(d, max(side - 0.045, abs(p.y - 0.98) - 0.025));
        d = min(d, max(side - 0.06 - 0.5 * max(p.y - 2.62, 0.0), 2.62 - p.y));
        // Frames round the open doorway, the closed door on the left and the one at the end.
        d = min(d, max(abs(gap - 0.045) - 0.05, abs(p.x - 1.43) - 0.125));
        float left = max(abs(p.z - 3.7) - 0.46, p.y - 2.05);
        d = min(d, max(abs(left - 0.045) - 0.05, abs(p.x + 1.35) - 0.05));
        float end = max(abs(p.x) - 0.52, abs(p.y - 1.62) - 0.62);
        d = min(d, max(abs(end - 0.04) - 0.05, abs(p.z - 6.6) - 0.07));
        d = min(d, max(min(abs(p.x) - 0.018, abs(p.y - 1.62) - 0.018), max(end, abs(p.z - 6.57) - 0.03)));
        if (d < hit.x) hit = vec2(d * 0.9, 3.0);
        d = max(end, abs(p.z - 6.6) - 0.012);
        if (d < hit.x) hit = vec2(d, 8.0);

        // Doors: one shut, one standing open into the lit room.
        vec3 q = vec3(p.z - 3.7, p.y - 1.02, p.x + 1.35);
        d = box(q, vec3(0.45, 1.02, 0.03), 0.004);
        vec2 e = abs(vec2(abs(q.x) - 0.215, abs(q.y - 0.08) - 0.44)) - vec2(0.13, 0.32);
        d = max(d, -max(max(e.x, e.y), 0.018 - q.z));
        q = p - vec3(1.52, 1.02, 3.40);
        q.xz = turn(0.35) * q.xz;
        d = min(d, box(q - vec3(0.45, 0.0, 0.0), vec3(0.45, 1.01, 0.022), 0.004));
        if (d < hit.x) hit = vec2(d, 5.0);
        d = length(p - vec3(-1.27, 1.0, 3.34)) - 0.034;

        // A cast-iron radiator.
        q = p - vec3(-1.24, 0.42, 1.75);
        if (abs(q.z) < 0.9) {
            float rib = (fract(q.z / 0.105) - 0.5) * 0.105;
            float iron = max(box(vec3(q.x, q.y, rib), vec3(0.055, 0.29, 0.036), 0.034), abs(q.z) - 0.52);
            d = min(d, iron * 0.9);
            d = min(d, limb(q, vec3(0.0, -0.20, 0.5), vec3(0.0, -0.20, 0.68), 0.016, 0.016));
        } else d = min(d, abs(q.z) - 0.6);
        if (d < hit.x) hit = vec2(d, 6.0);

        // Pictures on both walls.
        q = vec3(p.z - 0.55, p.y - 1.62, p.x + 1.34);
        d = box(q, vec3(0.27, 0.34, 0.022), 0.006);
        q = vec3(p.z - 2.55, p.y - 1.70, p.x + 1.34);
        d = min(d, box(q, vec3(0.21, 0.26, 0.022), 0.006));
        q = vec3(p.z - 1.35, p.y - 1.62, 1.34 - p.x);
        d = min(d, box(q, vec3(0.30, 0.24, 0.022), 0.006));
        if (d < hit.x) hit = vec2(d, 7.0);

        // A ball that has rolled away, and a long rug.
        d = length(p - vec3(0.55, 0.125, 3.3)) - 0.125;
        if (d < hit.x) hit = vec2(d, 17.0);
        d = box(p - vec3(-0.05, 0.0, 2.9), vec3(0.55, 0.012, 2.6), 0.008);
        if (d < hit.x) hit = vec2(d, 18.0);

        vec2 c = child(p);
        return c.x < hit.x ? c : hit;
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
        // Shadows that are kept can afford smaller steps.
        bool still = second.w < 1.5;
        float open = 1.0, t = 0.03;
        for (int i = 0; i < (still ? 80 : 36); i++) {
            float h = scene(p + l * t).x;
            open = min(open, 0.5 + 0.5 * hard * h / t);
            if (open < 0.0 || t > far) break;
            t += still ? clamp(h * 0.5, 0.008 + 0.012 * t, 0.2) : clamp(h, 0.015 + 0.03 * t, 0.5);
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

    vec3 paint_of(float kind, vec3 p) {
        if (kind < 1.5) {
            // Black and white tiles.
            vec2 q = vec2(p.x + p.z, p.x - p.z) * 1.75;
            vec2 f = abs(fract(q) - 0.5);
            float tone = mod(floor(q.x) + floor(q.y), 2.0);
            return mix(vec3(0.075), vec3(0.60, 0.58, 0.54), tone) * (0.85 + 0.25 * fbm(p.xz * 5.0)) * smoothstep(0.5, 0.485, max(f.x, f.y));
        }
        if (kind < 2.5) {
            float along = abs(p.x) > 1.3 ? p.z : p.x;
            if (p.y < 0.98) {
                float groove = smoothstep(0.0, 0.05, abs(fract(along / 0.13) - 0.5) * 2.0);
                return vec3(0.52, 0.50, 0.46) * (0.55 + 0.45 * groove);
            }
            // Wallpaper: soft stripes with a small leaf between them.
            float stripe = smoothstep(0.42, 0.46, abs(fract(along / 0.26) - 0.5));
            vec2 q = vec2(fract(along / 0.26) - 0.5, fract(p.y / 0.26 + 0.5 * mod(floor(along / 0.26), 2.0)) - 0.5);
            q.x = abs(q.x);
            float leaf = smoothstep(0.02, 0.0, length(q - vec2(-0.10, 0.0)) - 0.20);
            return mix(vec3(0.50, 0.47, 0.42), vec3(0.34, 0.33, 0.31), max(stripe, leaf * 0.8)) * (0.85 + 0.2 * fbm(vec2(along, p.y) * 2.0));
        }
        if (kind < 3.5) return vec3(0.66, 0.64, 0.60);
        if (kind < 4.5) return vec3(0.55, 0.54, 0.52);
        if (kind < 5.5) return vec3(0.50, 0.46, 0.40);
        if (kind < 6.5) return vec3(0.40, 0.40, 0.40);
        if (kind < 7.5) {
            // Frame, mount and a dark shape in the middle.
            vec3 q = p.x > 0.0 ? vec3(p.z - 1.35, p.y - 1.62, 0.8) : p.z < 1.6 ? vec3(p.z - 0.55, p.y - 1.62, 1.0) : vec3(p.z - 2.55, p.y - 1.70, 0.75);
            vec2 size = p.x > 0.0 ? vec2(0.30, 0.24) : p.z < 1.6 ? vec2(0.27, 0.34) : vec2(0.21, 0.26);
            vec2 e = size - abs(q.xy);
            float edge = min(e.x, e.y);
            if (edge < 0.03) return vec3(0.12, 0.07, 0.04);
            if (edge < 0.075) return vec3(0.68, 0.66, 0.60);
            float head = min(length(q.xy - vec2(0.0, 0.06)) - 0.062, length((q.xy + vec2(0.0, 0.17)) * vec2(1.0, 0.8)) - 0.125);
            return head < 0.0 ? vec3(0.09, 0.08, 0.08) : vec3(0.36, 0.34, 0.30);
        }
        if (kind < 8.5) return vec3(0.05);
        if (kind < 9.5) return vec3(0.70);
        if (kind < 10.5) return vec3(0.78, 0.62, 0.22);
        if (kind < 11.5) return vec3(0.74, 0.52, 0.42);
        if (kind < 12.5) return vec3(0.10, 0.055, 0.035);
        if (kind < 13.5) return vec3(0.01);
        if (kind < 14.5) return vec3(0.16, 0.18, 0.26);
        if (kind < 15.5) return vec3(0.55, 0.14, 0.11);
        if (kind < 16.5) return vec3(0.44, 0.27, 0.15) * (0.8 + 0.4 * vnoise(p.xy * 90.0));
        if (kind < 17.5) return abs(p.y - 0.125 + 0.4 * (p.x - 0.55)) < 0.028 ? vec3(0.75) : vec3(0.62, 0.12, 0.10);
        float border = min(0.55 - abs(p.x + 0.05), 2.6 - abs(p.z - 2.9));
        vec3 rug = mix(vec3(0.34, 0.13, 0.12), vec3(0.50, 0.42, 0.32), step(0.06, border) * step(border, 0.085));
        vec2 g = vec2(abs(p.x + 0.05), abs(fract(p.z / 0.8) - 0.5) * 0.8);
        if (abs(g.x + g.y - 0.27) < 0.022 && border > 0.1) rug = vec3(0.50, 0.42, 0.32);
        return rug * (0.8 + 0.35 * vnoise(p.xz * 80.0));
    }

    // The glow a lamp leaves in the air along a ray.
    float halo(vec3 o, vec3 d, float far, vec3 at) {
        vec3 q = o - at;
        float b = dot(d, q), c = 1.0 / sqrt(max(dot(q, q) - b * b, 0.0) + 0.02);
        return c * (atan((far + b) * c) - atan(b * c));
    }

    // Does light from the next room reach this spot in the air? Only through the doorway.
    float doorway(vec3 p) {
        if (p.x > 1.45) return 1.0;
        vec3 q = p + (DOOR - p) * (1.45 - p.x) / (DOOR.x - p.x);
        return smoothstep(0.06, -0.06, max(abs(q.z - 2.9) - 0.52, q.y - 2.08));
    }

    void main() {
        // Rays are aimed through the middle of a stored pixel, so every pass agrees on them.
        vec2 at = (floor(uv * vec2(960.0, 601.0)) + 0.5) / vec2(960.0, 601.0);
        vec3 o = vec3(0.10, 1.12, -1.55);
        vec2 s = (at - 0.5) * vec2(1.6, -1.0);
        vec3 d = normalize(vec3(s.x - 0.03, s.y - 0.01, 1.12));
        if (second.w < 0.5) {
            vec2 met = march(o, d, 12.0);
            vec3 q = o + d * met.x;
            color = keep_place(met.x, 12.0, met.y, corners(q, facing(q, 0.002)));
            return;
        }
        vec4 hit = kept_place(at, 12.0);
        vec3 p = o + d * hit.x;
        vec3 out_there = DOOR - p;
        float away = length(out_there);
        if (second.w < 1.5) {
            // Light from the open door never moves, so its shadows are kept.
            vec3 m = facing(p, 0.002);
            float open = dot(m, out_there) > 0.0 ? shadow(p + m * 0.012, out_there / away, away - 0.1, 13.0) : 0.0;
            color = keep_light(m, open);
            return;
        }
        vec4 kept_here = kept_light(at);
        vec3 n = kept_here.xyz;
        float kind = hit.y, ao = hit.z;
        vec3 paint = paint_of(kind, p);
        vec3 plain = n;
        if (kind > 1.5 && kind < 2.5 || kind > 3.5 && kind < 4.5) {
            vec2 a = kind > 3.0 ? p.xz * 5.0 : vec2(p.x + p.z, p.y) * 9.0;
            float b = fbm(a);
            n = normalize(n + 0.18 * vec3(fbm(a + vec2(0.2, 0.0)) - b, fbm(a + vec2(0.0, 0.2)) - b, 0.0));
        }

        // Lamp one hangs in the hall and swings.
        vec3 to = lamp.xyz - p;
        float far = length(to);
        vec3 l = to / far;
        float near = 1.0 / (0.25 + far * far);
        float open = dot(plain, l) > 0.0 && kind != 8.0 ? shadow(p + plain * 0.012, l, far - 0.18, 13.0) : 0.0;
        // Its metal shade keeps most light off the ceiling.
        open *= mix(0.10, 1.0, smoothstep(0.12, -0.10, p.y - lamp.y));
        vec3 col = paint * key.rgb * 1.35 * near * max(dot(n, l), 0.0) * open;

        // Lamp two is in the next room.
        vec3 r = out_there / away;
        float reach = kept_here.w * 1.0 / (0.25 + 0.16 * away * away);
        col += paint * second.rgb * 2.0 * reach * max(dot(n, r), 0.0);

        // What is left in the shadows is never black: it holds a little of both.
        col += paint * (shade.rgb * (0.65 + 0.35 * n.y) + key.rgb * 0.030 * (0.6 - 0.4 * n.y)) * ao;
        vec3 spill = vec3(1.2, 0.7, 2.6) - p;
        col += paint * second.rgb * 0.085 * max(dot(n, normalize(spill)) * 0.6 + 0.4, 0.0) * ao / (0.5 + dot(spill, spill));

        float edge = pow(1.0 - max(dot(n, -d), 0.0), 4.0);
        if (kind < 1.5) {
            // Polished tiles mirror the doorway and the lamp.
            vec3 b = reflect(d, normalize(vec3(0.0, 1.0, 0.0) + 0.02 * vec3(vnoise(p.xz * 9.0) - 0.5, 0.0, vnoise(p.xz * 9.0 + 7.0) - 0.5)));
            float mirror = 0.05 + 0.6 * edge;
            if (b.x > 0.01) {
                vec3 q = p + b * (1.42 - p.x) / b.x;
                col += second.rgb * 0.55 * mirror * smoothstep(0.08, -0.08, max(abs(q.z - 2.9) - 0.5, q.y - 2.05));
            }
            vec3 q = p + b * (6.6 - p.z) / max(b.z, 0.01);
            col += shade.rgb * 3.0 * mirror * smoothstep(0.05, -0.05, max(abs(q.x) - 0.52, abs(q.y - 1.62) - 0.62));
            col += key.rgb * near * 0.35 * shine(n, -d, l, 0.28) * open;
        } else if (kind > 9.5 && kind < 10.5 || kind > 14.5 && kind < 15.5 || kind > 16.5 && kind < 17.5) {
            // Wet raincoat, rubber boots, shiny ball: both colours show up side by side.
            col += (key.rgb * near * shine(n, -d, l, 0.34) * open + second.rgb * 0.45 * reach * shine(n, -d, r, 0.34)) * 0.28;
            col += second.rgb * 0.20 * edge * smoothstep(0.0, 0.8, dot(n, r) + 0.5) + shade.rgb * edge;
        } else if (kind > 2.5 && kind < 3.5 || kind > 4.5 && kind < 7.5) {
            col += (key.rgb * near * shine(n, -d, l, 0.42) * open + second.rgb * 0.45 * reach * shine(n, -d, r, 0.42)) * 0.12;
        }
        if (kind > 7.5 && kind < 8.5) col = shade.rgb * (2.2 + 1.6 * smoothstep(1.2, 2.2, p.y)) + 0.6 * shade.rgb * smoothstep(0.55, 0.7, fbm(p.xy * vec2(3.0, 5.0) + lamp.w * 0.05));
        if (kind > 8.5 && kind < 9.5) col = second.rgb * (0.40 + 0.9 / (0.4 + away * away));

        // The lamp itself is drawn here, because it moves.
        vec3 rel = lamp.xyz + vec3(0.0, 0.09, 0.0) - o;
        float t = dot(rel, d) - 0.35;
        for (int i = 0; i < 30; i++) {
            vec3 q = o + d * t - lamp.xyz;
            float cone = max(abs(dot(vec2(length(q.xz), q.y - 0.17), vec2(0.62, 0.78))) - 0.006, max(q.y - 0.15, -0.02 - q.y));
            float bulb = length(q) - 0.052;
            vec3 a = vec3(0.0, 2.72, lamp.z) - lamp.xyz;
            float cord = limb(q, vec3(0.0, 0.13, 0.0), a, 0.010, 0.010);
            float e = min(min(cone, bulb), cord);
            if (e < 0.002 && t < hit.x) {
                bool inside = dot(vec2(length(q.xz), q.y - 0.17), vec2(0.62, 0.78)) < 0.0;
                col = bulb < 0.003 ? key.rgb * 5.0 + 0.5 : cone < 0.003 && inside ? key.rgb * 1.3 : vec3(0.015) + shade.rgb * 0.2;
                hit.x = t;
                break;
            }
            t += e * 0.9;
        }

        // Haze takes the colour of whichever lamp is nearer.
        if (key.a > 0.0) {
            float beam = 0.0, jitter = hash21(gl_FragCoord.xy);
            for (int i = 0; i < 16; i++) {
                vec3 q = o + d * hit.x * (float(i) + jitter) / 16.0;
                vec3 a = DOOR - q;
                beam += doorway(q) / (0.4 + 0.5 * dot(a, a)) * (0.6 + 0.8 * vnoise(q.xy * 2.0 + vec2(lamp.w * 0.1, q.z * 1.5)));
            }
            col += second.rgb * beam * hit.x / 16.0 * 0.085 * key.a;
            col += key.rgb * halo(o, d, hit.x, lamp.xyz) * 0.018 * key.a;
        }

        col = film(col * 1.25);
        col *= 1.0 - 0.6 * dot(s, s);
        color = vec4(col + (hash21(gl_FragCoord.xy + 5.0) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { lamp: float4, key: float4, second: float4, shade: float4 }

// Each mood is three colours: the lamp in the hall, the light from the open door, the shadows.
let MOODS = [
    // Home: warm on warm, with a soft evening blue left in the shadows.
    1.60, 0.92, 0.42,   1.25, 0.62, 0.30,   0.055, 0.060, 0.090,
    // Dread: a sickly green lamp, and red where the child has to go.
    0.20, 0.50, 0.15,   2.70, 0.09, 0.05,   0.008, 0.026, 0.020,
    // Dream: pink against cyan, far apart on the colour wheel and equally strong.
    1.70, 0.34, 1.20,   0.12, 1.15, 1.70,   0.070, 0.040, 0.150,
    // Lonely: nearly everything blue, and one warm light out of reach.
    0.09, 0.19, 0.50,   1.90, 0.78, 0.20,   0.014, 0.030, 0.085,
];

var effect = gfx::Pipeline { 0 };
var built = false;
var lamp_x = 0.0;
var lamp_z = 0.0;

export "coloured-light" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    let picked = floor(number_control("mood", 0.0) + 0.5);
    let strength = number_control("strength", 1.0);
    let power = number_control("second", 1.0);

    // Mood 0 plays all four, with a short fade between them.
    let clock = (time % 16.0) / 4.0;
    let from = if picked > 0.0 { (picked - 1.0) as i64 } else { floor(clock) as i64 };
    let next = if picked > 0.0 { from } else { (from + 1) % 4 };
    let late = clamp((clock - floor(clock) - 0.82) / 0.18, 0.0, 1.0);
    let fade = late * late * (3.0 - 2.0 * late);
    var c = [0.0; 9];
    for i in 9 { c[i] = MOODS[from * 9 + i] * (1.0 - fade) + MOODS[next * 9 + i] * fade; }
    // Take the colour out but keep the brightness.
    for i in 3 {
        let grey = c[i * 3] * 0.30 + c[i * 3 + 1] * 0.59 + c[i * 3 + 2] * 0.11;
        for j in 3 { c[i * 3 + j] = grey + (c[i * 3 + j] - grey) * strength; }
    }

    // The lamp swings on its cord. Pointing pulls it aside.
    let to_x = if hover { (px / 160.0 - 0.5) * 1.5 } else { 0.16 * sin(time * 1.1) };
    let to_z = if hover { 0.75 + (100.0 - py) / 100.0 * 1.6 } else { 1.15 };
    let k = if dt == 0.0 { 1.0 } else { min(1.0, dt * 5.0) };
    lamp_x += (to_x - lamp_x) * k;
    lamp_z += (to_z - lamp_z) * k;
    let haze = if toggle("haze") { 1.0 } else { 0.0 };
    var numbers = Numbers {
        float4 { lamp_x as f32, (2.12 + 0.12 * lamp_x * lamp_x) as f32, lamp_z as f32, time as f32 },
        float4 { c[0] as f32, c[1] as f32, c[2] as f32, haze as f32 },
        float4 { (c[3] * power) as f32, (c[4] * power) as f32, (c[5] * power) as f32, 0.0 },
        float4 { c[6] as f32, c[7] as f32, c[8] as f32, 0.0 },
    };
    // The hallway stands still, so its shapes and the shadows from the door are worked out once.
    if !built {
        effect = screen_shader(HALLWAY);
        keep_pass(effect, 0, numbers);
        numbers.second.w = 1.0;
        keep_pass(effect, 1, numbers);
        built = true;
    }
    numbers.second.w = 2.0;
    keep_finish(effect, numbers);

    let shown = if fade > 0.5 { next } else { from };
    if strength < 0.05 { chip("WHITE LIGHT", 36.0); }
    else if shown == 0 { chip("HOME", 18.0); }
    else if shown == 1 { chip("DREAD", 20.0); }
    else if shown == 2 { chip("DREAM", 20.0); }
    else { chip("LONELY", 23.0); }
}

fn chip(text: const u8[:], w: f64) {
    opacity(0.75);
    round_rect(3.0, 3.0, w, 7.6, 2.0, "#0b0d18");
    opacity(1.0);
    label(text, 3.0 + w / 2.0, 4.9, "#ffffff", 3.7, 1.0);
}
