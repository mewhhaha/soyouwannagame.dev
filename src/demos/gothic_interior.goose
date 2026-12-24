namespace gothic_interior_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A castle hall at night. Cold moonlight comes from far behind, warm candles stand close by,
// and everything between them is allowed to stay dark.
let HALL = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D places;
    layout(set = 2, binding = 1) uniform sampler2D lights;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 lamp;    // the lantern being carried, time
        vec4 knobs;   // flat ambient, moonlight, candles, haze
        vec4 job;     // which pass this is, lantern strength
    };

    const vec3 MOON = vec3(0.1961, 0.4707, 0.8602);
    const float BAY = 2.6;
    const float END = 9.4;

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

    // A pointed arch is two circles leaning on each other. Negative inside the opening.
    float pointed(vec2 p, float half_width, float lean) {
        float side = length(vec2(abs(p.x) + lean, max(p.y, 0.0))) - half_width - lean;
        return side;
    }

    // Three tall windows in the end wall. Negative where there is glass.
    float glass(vec2 p) {
        float a = pointed(vec2(p.x, p.y - 4.35), 0.42, 0.42);
        float b = pointed(vec2(abs(p.x) - 1.12, p.y - 3.65), 0.34, 0.36);
        return max(min(a, b), 1.75 - p.y);
    }
    // Stone bars and lead lines that hold the glass.
    float panes(vec2 p) {
        float x = abs(p.x) < 0.62 ? p.x : abs(p.x) - 1.12;
        float bars = min(abs(x) - 0.020, abs(fract(p.y / 0.62) - 0.5) * 0.62 - 0.018);
        vec2 q = vec2(x + p.y * 0.62, x - p.y * 0.62) / 0.23;
        float lead = min(abs(fract(q.x) - 0.5), abs(fract(q.y) - 0.5)) * 0.23 - 0.004;
        return max(glass(p), -min(bars, lead));
    }

    // The keeper of the castle: a hooded cloak and a raised lantern.
    vec2 keeper(vec3 p) {
        p -= vec3(lamp.x - 0.30, 0.0, lamp.z + 0.06);
        float k = clamp(1.0 - p.y / 1.12, 0.0, 1.0);
        float sway = 0.03 * sin(lamp.w * 1.2 + p.y * 3.0) * k;
        vec3 c = vec3(p.x - sway, p.yz);
        float folds = 0.022 * k * sin(atan(c.z, c.x) * 11.0 + 1.5 * sin(p.y * 3.0));
        float d = max(length(c.xz * vec2(1.0, 1.2)) - mix(0.13, 0.36, k * k) - folds, max(c.y - 1.12, 0.015 - c.y)) * 0.72;
        d = blend(d, limb(vec3(abs(p.x), p.yz), vec3(0.02, 1.10, 0.0), vec3(0.155, 1.0, 0.0), 0.09, 0.08), 0.09);
        // The hood comes to a soft point at the back.
        float hood = blend(egg(p - vec3(0.0, 1.27, 0.0), vec3(0.135, 0.165, 0.145)), limb(p, vec3(0.0, 1.35, 0.03), vec3(0.0, 1.43, 0.15), 0.08, 0.018), 0.08);
        d = blend(d, hood, 0.06);
        d = blend(d, limb(p, vec3(0.14, 1.0, 0.0), vec3(0.25, 0.86, -0.06), 0.075, 0.075), 0.05);
        d = blend(d, limb(p, vec3(0.25, 0.86, -0.06), vec3(0.30, 1.0, -0.08), 0.07, 0.05), 0.04);
        vec2 hit = vec2(d, 10.0);
        // Lantern: a cage with a flame in it.
        vec3 l = p - vec3(0.30, lamp.y, -0.06);
        d = can(l + vec3(0.0, 0.085, 0.0), 0.062, 0.010, 0.004);
        d = min(d, max(dot(vec2(length(l.xz), l.y - 0.145), vec2(0.62, 0.78)), 0.08 - l.y));
        d = min(d, length(vec2(length(l.xy - vec2(0.0, 0.165)) - 0.035, l.z)) - 0.006);
        vec2 post = abs(l.xz) - 0.042;
        d = min(d, max(length(post) - 0.006, abs(l.y) - 0.085));
        if (d < hit.x) hit = vec2(d, 7.0);
        d = egg(l + vec3(0.0, 0.01, 0.0), vec3(0.026, 0.055, 0.026));
        return d < hit.x ? vec2(d, 8.0) : hit;
    }

    // What is nearest: 1 floor, 2 stone, 3 carpet, 4 glass, 5 banner, 6 wax, 7 iron, 8 flame, 9 wood and gold.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y, 1.0);
        float d = box(p - vec3(0.0, 0.0, 3.0), vec3(0.62, 0.012, 9.0), 0.008);
        if (d < hit.x) hit = vec2(d, 3.0);

        // Fold the hall in half and into equal bays, so that one column makes all of them.
        float x = abs(p.x);
        float z = p.z - BAY * clamp(floor(p.z / BAY + 0.5), -2.0, 3.0);
        vec3 q = vec3(x - 1.95, p.y, z);
        // A bundle of shafts on a stepped base.
        d = length(q.xz) - 0.20;
        vec2 s = abs(q.xz);
        d = min(d, length(s.x > s.y ? s - vec2(0.22, 0.0) : s - vec2(0.0, 0.22)) - 0.075);
        d = min(d, length(s - 0.155) - 0.05);
        d = min(d, box(q - vec3(0.0, 0.10, 0.0), vec3(0.36, 0.12, 0.36), 0.03));
        d = min(d, can(q - vec3(0.0, 0.27, 0.0), 0.33, 0.045, 0.04));
        d = min(d, can(q - vec3(0.0, 2.62, 0.0), 0.27 + 0.5 * max(q.y - 2.56, 0.0), 0.12, 0.03));
        d = min(d, box(q - vec3(0.0, 2.78, 0.0), vec3(0.37, 0.045, 0.37), 0.015));

        // The wall above the columns, cut by a pointed arch in every bay.
        float bay = abs(z) - BAY * 0.5;
        float arch = pointed(vec2(bay, p.y - 2.82), 0.98, 0.75);
        float wall = max(abs(x - 1.98) - 0.20, 2.80 - p.y);
        d = min(d, max(wall, -arch));
        // A rounded moulding follows each arch.
        d = min(d, max(length(vec2(arch - 0.05, x - 1.76)) - 0.055, 2.8 - p.y));
        // A ledge, and small openings above it.
        d = min(d, box(vec3(x - 1.80, p.y - 4.62, 0.0), vec3(0.09, 0.05, 1.0), 0.02));

        // The vault: a long pointed arch, with ribs across and along the diagonals.
        float roof = -pointed(vec2(p.x, p.y - 4.9), 1.80, 1.05);
        float across = abs(z) - 0.09;
        float slant = abs(x * 1.3 - abs(abs(z) - 1.3) * 1.80) * 0.45 - 0.055;
        float ribs = max(roof - 0.10, min(across, slant));
        roof = min(roof, ribs * 0.8);
        if (p.y > 4.7) d = min(d, roof);
        else d = min(d, max(roof, 4.7 - p.y) + 0.0);
        // Shafts climb from the capitals to the ribs.
        d = min(d, max(length(vec2(x - 1.77, z)) - 0.075, 2.8 - p.y));
        // Side aisles are low and dark.
        d = min(d, 3.9 - x);
        if (x > 2.1) d = min(d, 4.1 - p.y);

        // The end wall.
        float end = END - p.z;
        vec2 e = p.xy;
        float hole = glass(e);
        d = min(d, max(end, -max(hole, end - 9.0)) * 0.9);
        d = min(d, max(abs(hole - 0.05) - 0.05, abs(end + 0.02) - 0.09));
        // Steps up to the throne.
        d = min(d, box(p - vec3(0.0, 0.06, 8.5), vec3(1.45, 0.08, 1.05), 0.015));
        d = min(d, box(p - vec3(0.0, 0.20, 8.7), vec3(1.15, 0.08, 0.80), 0.015));
        if (d < hit.x) hit = vec2(d, 2.0);

        d = max(panes(e), abs(p.z - END - 0.10) - 0.02);
        if (d < hit.x) hit = vec2(d, 4.0);
        d = max(max(hole, -panes(e)), abs(p.z - END - 0.08) - 0.05) * 0.8;
        if (d < hit.x) hit = vec2(d, 7.0);

        // The throne.
        q = p - vec3(0.0, 0.28, 8.72);
        if (length(q - vec3(0.0, 0.8, 0.0)) < 1.6) {
            float a = abs(q.x);
            d = box(q - vec3(0.0, 0.26, 0.0), vec3(0.34, 0.26, 0.30), 0.02);
            d = min(d, max(max(pointed(vec2(q.x, q.y - 1.25), 0.36, 0.30), -q.y), abs(q.z - 0.27) - 0.05));
            d = min(d, box(vec3(a - 0.36, q.y - 0.36, q.z), vec3(0.05, 0.36, 0.30), 0.02));
            d = min(d, limb(vec3(a, q.yz), vec3(0.37, 1.1, 0.27), vec3(0.37, 1.78, 0.27), 0.05, 0.006));
            if (d < hit.x) hit = vec2(d, 9.0);
            d = max(pointed(vec2(q.x, q.y - 1.2), 0.24, 0.24), max(0.62 - q.y, abs(q.z - 0.215) - 0.02));
            d = min(d, box(q - vec3(0.0, 0.55, -0.02), vec3(0.28, 0.05, 0.26), 0.04));
            if (d < hit.x) hit = vec2(d, 5.0);
        } else hit.x = min(hit.x, length(q - vec3(0.0, 0.8, 0.0)) - 1.25);

        // Long banners hang in front of the columns.
        d = max(box(vec3(x - 1.60 + 0.015 * sin(z * 24.0), p.y - 3.65, z), vec3(0.012, 0.92, 0.27), 0.006), 2.98 - p.y - 0.75 * (abs(z) - 0.27) - 0.2) * 0.7;
        if (d < hit.x) hit = vec2(d, 5.0);

        // Candle stands with three arms.
        q = vec3(x - 1.28, p.y, z);
        if (p.z > -1.0 && p.z < 7.0) {
            float far = max(length(q.xz) - 0.32, q.y - 1.75);
            if (far < 0.25) {
                float arm = min(abs(abs(q.z) - 0.19), abs(q.z));
                d = max(length(q.xz) - 0.016, q.y - 1.34);
                d = min(d, can(q - vec3(0.0, 0.03, 0.0), 0.15 - 0.5 * max(q.y, 0.0), 0.03, 0.01));
                d = min(d, length(q - vec3(0.0, 0.75, 0.0)) - 0.035);
                d = min(d, max(length(vec2(length(q.yz - vec2(1.34, 0.0)) - 0.19, q.x)) - 0.013, q.y - 1.34));
                float up = abs(q.z) < 0.095 ? 0.10 : 0.0;
                vec3 c = vec3(q.x, q.y - 1.36 - up, arm);
                d = min(d, can(c, 0.045, 0.012, 0.006));
                d = min(d, max(length(q.xz) - 0.013, abs(q.y - 1.4) - 0.07));
                if (d < hit.x) hit = vec2(d, 7.0);
                d = can(c - vec3(0.0, 0.075, 0.0), 0.022, 0.07, 0.008);
                if (d < hit.x) hit = vec2(d, 6.0);
                d = egg(c - vec3(0.0, 0.182, 0.0), vec3(0.013, 0.034, 0.013));
                if (d < hit.x) hit = vec2(d, 8.0);
            } else hit.x = min(hit.x, far);
        } else hit.x = min(hit.x, max(max(-1.0 - p.z, p.z - 7.0), 0.15));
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

    // Follow the moonlight back to the end wall. Did it come through a pane?
    float moonlit(vec3 p, float soft) {
        vec3 q = p + MOON * (END - p.z) / MOON.z;
        return smoothstep(soft, -soft, soft > 0.05 ? glass(q.xy) : panes(q.xy));
    }

    // Light from a small flame, and the glow it leaves in the air between here and `far`.
    vec3 flame(vec3 p, vec3 n, vec3 at) {
        vec3 to = at - p;
        float d2 = dot(to, to);
        return vec3(max(dot(n, to) / sqrt(d2), 0.0) / ((0.10 + d2) * (1.0 + 0.22 * d2)));
    }
    float halo(vec3 o, vec3 d, float far, vec3 at) {
        vec3 q = o - at;
        float b = dot(d, q), c = 1.0 / sqrt(max(dot(q, q) - b * b, 0.0) + 0.012);
        return c * (atan((far + b) * c) - atan(b * c));
    }

    vec3 paint_of(float kind, vec3 p, vec3 n) {
        if (kind < 1.5) {
            // Worn slabs, laid as diamonds.
            vec2 q = vec2(p.x + p.z, p.x - p.z) * 0.85;
            vec2 f = abs(fract(q) - 0.5);
            float tone = hash21(floor(q));
            return vec3(0.21, 0.20, 0.20) * (0.55 + 0.7 * tone) * (0.7 + 0.5 * fbm(p.xz * 4.0)) * smoothstep(0.5, 0.485, max(f.x, f.y));
        }
        if (kind < 2.5) {
            // Blocks of stone with uneven courses.
            vec2 q = abs(n.y) > 0.7 ? p.xz * 1.6 : vec2(p.x + p.z, p.y * 1.7) * 1.5;
            q.x += 0.5 * mod(floor(q.y), 2.0);
            vec2 f = abs(fract(q) - 0.5);
            float joint = smoothstep(0.5, 0.47, max(f.x * 0.98, f.y));
            return vec3(0.33, 0.30, 0.27) * (0.72 + 0.4 * hash21(floor(q))) * (0.6 + 0.7 * fbm((p.xy + p.z) * 3.0)) * (0.55 + 0.45 * joint);
        }
        if (kind < 3.5) return abs(abs(p.x) - 0.52) < 0.025 ? vec3(0.55, 0.36, 0.10) : vec3(0.34, 0.018, 0.022) * (0.75 + 0.45 * vnoise(p.xz * 50.0));
        if (kind < 5.5) {
            // Dark red cloth with a gold border and a crescent.
            float z = p.z - BAY * floor(p.z / BAY + 0.5);
            float gold = step(0.225, abs(z)) * step(abs(z), 0.245);
            vec2 q = vec2(z, p.y - 3.75);
            gold = max(gold, step(length(q), 0.13) * step(0.115, length(q - vec2(0.055, 0.03))));
            return mix(vec3(0.30, 0.014, 0.028), vec3(0.60, 0.38, 0.11), p.z > 8.0 ? 0.0 : gold);
        }
        if (kind < 6.5) return vec3(0.80, 0.70, 0.52);
        if (kind < 7.5) return vec3(0.045, 0.042, 0.045);
        if (kind < 9.5) return vec3(0.17, 0.09, 0.04);
        return vec3(0.055, 0.045, 0.060);
    }

    void main() {
        // Rays are aimed through the middle of a stored pixel, so every pass agrees on them.
        vec2 at = (floor(uv * vec2(960.0, 601.0)) + 0.5) / vec2(960.0, 601.0);
        vec3 o = vec3(0.42, 1.18, -3.9);
        vec2 s = (at - 0.5) * vec2(1.6, -1.0);
        vec3 look = normalize(vec3(-0.075, 0.125, 1.0));
        vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), look));
        vec3 d = normalize(look * 1.02 + side * s.x + cross(look, side) * s.y);

        if (job.x < 0.5) {
            vec2 met = march(o, d, 18.0);
            vec3 q = o + d * met.x;
            color = keep_place(met.x, 18.0, met.y, met.y > 0.5 ? corners(q, facing(q, 0.002)) : 1.0);
            return;
        }
        vec4 hit = kept_place(at, 18.0);
        vec3 p = o + d * hit.x;
        if (job.x < 1.5) {
            vec3 m = facing(p, 0.002 + 0.0004 * hit.x);
            float open = moonlit(p, 0.012) * step(0.0, dot(m, MOON));
            // Stop short of the end wall: the window itself is already accounted for.
            if (open > 0.0) open *= shadow(p + m * 0.02, MOON, (END - 0.35 - p.z) / MOON.z, 24.0);
            color = keep_light(m, open);
            return;
        }
        vec4 kept_here = kept_light(at);

        // The keeper moves, so they are looked for in every frame, near their own spot only.
        vec3 middle = vec3(lamp.x - 0.2, 0.75, lamp.z) - o;
        float along = dot(middle, d);
        if (along > 0.0 && length(middle - d * along) < 0.92) {
            float t = max(along - 0.95, 0.05);
            for (int i = 0; i < 56; i++) {
                vec2 met = keeper(o + d * t);
                if (met.x < 0.003) {
                    if (t < hit.x) {
                        p = o + d * t;
                        vec3 m = vec3(0.0);
                        for (int j = 0; j < 4; j++) {
                            vec3 k = 0.5773 * (2.0 * vec3(float(((j + 3) >> 1) & 1), float((j >> 1) & 1), float(j & 1)) - 1.0);
                            m += k * keeper(p + k * 0.004).x;
                        }
                        kept_here = vec4(normalize(m), moonlit(p, 0.08));
                        hit = vec4(t, met.y, 0.8, 0.0);
                    }
                    break;
                }
                t += met.x * 0.9;
                if (t > along + 1.0) break;
            }
        }

        float kind = hit.y, ao = hit.z;
        vec3 n = kept_here.xyz;
        vec3 smooth_n = n;
        vec3 paint = paint_of(kind, p, n);
        if (kind < 2.5) {
            vec2 a = kind < 1.5 ? p.xz * 7.0 : vec2(p.x + p.z, p.y) * 7.0;
            float b = fbm(a);
            vec2 tilt = vec2(fbm(a + vec2(0.12, 0.0)), fbm(a + vec2(0.0, 0.12))) - b;
            n = normalize(n - (kind < 1.5 ? vec3(tilt.x, 0.0, tilt.y) * 0.7 : vec3(tilt.x, tilt.y, tilt.x) * 1.6));
        }

        vec3 moon = vec3(0.42, 0.62, 1.0) * knobs.y;
        vec3 fire = vec3(1.0, 0.46, 0.14);
        // Flat ambient: the easy fix that kills the mood.
        vec3 col = paint * vec3(1.0, 0.98, 0.95) * knobs.x * 1.1;
        // Even a dark hall has a trace of blue in it, so shapes can still be guessed.
        col += paint * vec3(0.035, 0.050, 0.085) * ao * (0.7 + 0.3 * n.y) * (0.35 + 0.65 * knobs.y);
        col += paint * moon * 7.0 * max(dot(n, MOON), 0.0) * kept_here.w;
        // The window is large, so stone facing it gets a soft cold edge.
        vec3 to_window = vec3(0.0, 3.6, END) - p;
        float away = length(to_window);
        col += paint * moon * 2.8 * max(dot(n, to_window / away), 0.0) * ao / (1.2 + 0.16 * away * away);

        // Candles: small, warm and low, each with its own flicker.
        float glow = 0.0;
        if (knobs.z > 0.0) {
            vec3 sum = vec3(0.0);
            for (int i = 0; i < 6; i++) {
                float z = BAY * float(i / 2);
                vec3 c = vec3(i % 2 == 0 ? -1.28 : 1.28, 1.66, z);
                float t = lamp.w * 6.0 + float(i) * 17.0;
                float alive = 0.88 + 0.12 * sin(t) * sin(t * 0.53 + 1.0) + 0.06 * sin(t * 2.3);
                sum += flame(p, n, c) * alive;
                glow += halo(o, d, hit.x, c) * alive;
            }
            col += paint * fire * sum * 0.36 * (0.35 + 0.65 * ao) * knobs.z;
        }

        // The lantern casts real shadows, so the columns sweep across the walls as it moves.
        vec3 to = lamp.xyz - p;
        float far = length(to);
        vec3 l = to / far;
        float reach = job.y / (0.12 + far * far);
        float open = 1.0;
        if (kind < 9.5 && reach > 0.012 && dot(smooth_n, l) > 0.0) open = shadow(p + smooth_n * 0.02, l, far - 0.12, 16.0);
        col += paint * fire * 1.9 * reach * max(dot(n, l), 0.0) * open;

        // Polished slabs, iron and gold pick up long streaks of light.
        float edge = pow(1.0 - max(dot(n, -d), 0.0), 4.0);
        if (kind < 1.5) {
            float wet = 0.35 + 0.65 * smoothstep(0.4, 0.65, fbm(p.xz * 1.3));
            vec3 r = reflect(d, normalize(mix(vec3(0.0, 1.0, 0.0), n, 0.35)));
            // Follow the reflection to the window and to the candles.
            if (r.z > 0.05) {
                vec3 q = p + r * (END - p.z) / r.z;
                col += moon * smoothstep(0.5, -0.25, glass(q.xy)) * (0.06 + 0.55 * edge) * wet;
            }
            col += fire * 0.06 * reach * shine(n, -d, l, 0.4) * open * 3.0;
            col += fire * knobs.z * 0.006 * halo(p, r, 9.0, vec3(sign(p.x) * 1.28, 1.6, BAY * clamp(floor(p.z / BAY + 1.0), 0.0, 2.0))) * wet;
        } else if (kind > 6.5 && kind < 9.5) {
            col += (moon * 0.35 + fire * reach * 1.5 * open) * edge + fire * 0.25 * reach * shine(n, -d, l, 0.35) * open;
        } else if (kind > 9.5) {
            // Rim: the window behind draws the outline of the cloak.
            col += moon * 0.55 * pow(1.0 - max(dot(n, -d), 0.0), 2.5) * smoothstep(-0.2, 0.6, n.y + n.z);
        }
        if (kind > 3.5 && kind < 4.5) {
            float tone = hash21(floor(vec2(p.x + p.y * 0.62, p.x - p.y * 0.62) / 0.23 + 0.5));
            col = (moon * (1.0 + 0.9 * tone) * (0.75 + 0.12 * (p.y - 2.0)) + vec3(0.02, 0.025, 0.04)) + knobs.x * 0.4;
        }
        if (kind > 5.5 && kind < 6.5) col += vec3(1.0, 0.50, 0.18) * 0.9 * knobs.z * smoothstep(1.36, 1.62, p.y);
        if (kind > 7.5 && kind < 8.5) col = vec3(6.0, 3.0, 0.9) * (length(p - lamp.xyz) < 0.3 ? 1.0 : max(knobs.z, 0.03));

        // Haze joins it all up: shafts from the window, and a halo round every flame.
        if (knobs.w > 0.0) {
            float beam = 0.0, jitter = hash21(gl_FragCoord.xy);
            float walk = min(hit.x, 13.5);
            for (int i = 0; i < 20; i++) {
                vec3 q = o + d * walk * (float(i) + jitter) / 20.0;
                beam += moonlit(q, 0.07) * (0.55 + 0.9 * vnoise(q.xy * 1.4 + vec2(lamp.w * 0.07, q.z * 0.8)));
            }
            float toward = max(dot(d, MOON), 0.0);
            col += moon * beam * walk / 20.0 * (0.030 + 0.13 * toward * toward) * knobs.w;
            col += fire * (glow * 0.0045 * knobs.z + halo(o, d, hit.x, lamp.xyz) * 0.012 * job.y) * knobs.w;
            col = mix(col, moon * 0.05 + vec3(0.004, 0.005, 0.008), 0.55 * knobs.w * (1.0 - exp(-0.006 * hit.x * hit.x)) * (kind > 3.5 && kind < 4.5 ? 0.2 : 1.0));
        }

        col = film(col * 1.25);
        col *= 1.0 - 0.55 * dot(s, s);
        color = vec4(col + (hash21(gl_FragCoord.xy + 5.0) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { lamp: float4, knobs: float4, job: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;
var lamp_x = 0.0;
var lamp_z = 0.0;

fn on(name: const u8[:]) -> f32 { if toggle(name) { 1.0 } else { 0.0 } }

export "gothic-interior" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    // The keeper paces the carpet. Pointing sends them left and right, closer and further away.
    let to_x = if hover { clamp((px / 160.0 - 0.5) * 2.6, -0.85, 0.95) } else { 0.22 + 0.30 * sin(time * 0.31) };
    let to_z = if hover { clamp(4.6 - (py - 45.0) / 55.0 * 6.0, -1.3, 5.2) } else { 1.3 + 1.7 * sin(time * 0.21) };
    let k = if dt == 0.0 { 1.0 } else { min(1.0, dt * 2.2) };
    lamp_x += (to_x - lamp_x) * k;
    lamp_z += (to_z - lamp_z) * k;
    let alive = 1.0 + 0.06 * sin(time * 9.0) * sin(time * 5.3) + 0.03 * sin(time * 17.0);
    var numbers = Numbers {
        float4 { lamp_x as f32, (1.02 + 0.012 * sin(time * 2.4)) as f32, lamp_z as f32, time as f32 },
        float4 { number_control("ambient", 0.0) as f32, on("moon"), on("candles"), on("haze") },
        float4 { 0.0, if toggle("lantern") { alive as f32 } else { 0.0 }, 0.0, 0.0 },
    };
    // The hall and the moon stand still, so their shapes and shadows are worked out once.
    if !built {
        effect = screen_shader(HALL);
        keep_pass(effect, 0, numbers);
        numbers.job.x = 1.0;
        keep_pass(effect, 1, numbers);
        built = true;
    }
    numbers.job.x = 2.0;
    keep_finish(effect, numbers);
}
