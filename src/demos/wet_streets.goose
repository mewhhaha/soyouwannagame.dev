namespace wet_streets_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A night alley in the rain. The wet look is four things on the ground: it gets darker, it
// gets shinier, puddles show a sharp mirror of the street, and raindrops ring the puddles.
// The graphics card draws the street twice. First it draws the mirror: the same street from a
// camera as far under the ground as yours is above it. Then it draws the real view, and each
// ground pixel looks up the mirror. Puddles read one spot. Damp stone reads a tall smear.

// Both passes use this description of everything that stands above the ground.
let TOWN = """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 opts;   // time, wetness, ripples on, how far the camera has walked
    };

    const float EYE = 1.35;      // camera height above the road, in metres
    const float HORIZON = 0.43;  // screen height of the horizon, 0 at the top
    const float WALL = 3.7;      // the houses stand this far either side of the middle
    const float SIGNS = 4.0;     // one row of signs every four metres

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }
    float noise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
                   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
    }
    float inside(float x, float low, float high, float soft) {
        return smoothstep(low - soft, low + soft, x) * smoothstep(high + soft, high - soft, x);
    }

    vec3 neon(float pick) {
        if (pick < 0.26) return vec3(1.0, 0.07, 0.42);
        if (pick < 0.48) return vec3(0.04, 0.78, 1.0);
        if (pick < 0.66) return vec3(1.0, 0.42, 0.06);
        if (pick < 0.82) return vec3(1.0, 0.09, 0.07);
        return vec3(0.16, 1.0, 0.52);
    }

    // A made-up character: a few straight strokes in a square, chosen by a seed.
    float glyph(vec2 f, float seed) {
        f = (f - 0.5) * 1.25 + 0.5;
        if (f.x < 0.0 || f.y < 0.0 || f.x > 1.0 || f.y > 1.0) return 0.0;
        float ink = 0.0;
        for (int i = 0; i < 3; i++) {
            float k = float(i);
            float a = hash(vec2(seed, k)), b = hash(vec2(seed, k + 5.0));
            float low = a > 0.6 ? 0.42 : 0.04, high = b > 0.7 ? 0.6 : 0.96;
            ink = max(ink, step(0.22, a) * inside(f.y, 0.14 + 0.36 * k - 0.055, 0.14 + 0.36 * k + 0.055, 0.02) * inside(f.x, low, high, 0.02));
            ink = max(ink, step(0.38, b) * inside(f.x, 0.14 + 0.36 * k - 0.055, 0.14 + 0.36 * k + 0.055, 0.02) * inside(f.y, 1.0 - high, 1.0 - low, 0.02));
        }
        return ink;
    }

    // The hanging sign in row `id` on one side: its low edge, high edge, width and colour pick.
    vec4 sign_at(float id, float side) {
        float a = hash(vec2(id, side + 3.0)), b = hash(vec2(id + 11.0, side + 5.0));
        float low = 2.7 + 1.5 * a;
        return vec4(low, low + 1.5 + 2.4 * b, 0.62 + 0.42 * a, hash(vec2(id * 1.7 + 4.0, side + 8.0)));
    }

    // One house front. z runs down the street, h is the height, both in metres.
    vec3 house(float z, float h, float side) {
        float bay = floor(z / 4.6), x = z - bay * 4.6;
        float seed = hash(vec2(bay, side + 20.0));
        vec3 stone = mix(vec3(0.050, 0.044, 0.070), vec3(0.075, 0.052, 0.055), seed);
        stone *= 0.55 + 0.7 * noise(vec2(z, h) * 2.3) + 0.25 * noise(vec2(z * 9.0, h * 9.0));
        vec3 light = vec3(0.0);
        if (h < 2.95) {
            float open = inside(x, 0.35, 4.25, 0.02);
            float kind = fract(seed * 7.3);
            vec3 warm = mix(vec3(1.0, 0.50, 0.16), vec3(1.0, 0.72, 0.42), fract(seed * 3.1));
            if (kind < 0.42) {
                // A lit shop window with shelves of odd-sized things.
                float pane = open * inside(h, 0.55, 2.35, 0.02);
                float shelf = fract((h - 0.55) / 0.45);
                float thing = floor(x / 0.17);
                float tall = 0.25 + 0.6 * hash(vec2(thing, floor((h - 0.55) / 0.45) + bay));
                vec3 goods = mix(warm, neon(hash(vec2(thing, bay + 2.0))), 0.45) * 0.34;
                light += pane * mix(warm * (0.07 + 0.50 * h / 2.3), goods * 0.7, step(shelf, tall) * step(0.12, fract(x / 0.17)));
                light *= 1.0 - 0.75 * open * inside(fract(x / 1.3), 0.0, 0.045, 0.01);
            } else if (kind < 0.76) {
                // A doorway behind a split curtain, with a bar glowing inside.
                float cloth = open * inside(h, 1.45, 2.35, 0.01) * step(0.035, abs(fract(x / 0.78) - 0.5));
                float glow = open * inside(h, 0.05, 2.35, 0.02);
                float stool = inside(fract(x / 0.65), 0.30, 0.70, 0.02) * inside(h, 0.62, 0.72, 0.01) + inside(fract(x / 0.65), 0.47, 0.53, 0.01) * step(h, 0.65);
                light += glow * warm * (0.05 + 0.52 * smoothstep(0.1, 1.6, h)) * (0.55 + 0.6 * noise(vec2(x * 3.0, h * 2.0)));
                light *= 1.0 - 0.85 * max(stool, open * inside(h, 0.86, 0.96, 0.01));
                vec3 dye = mix(vec3(0.32, 0.03, 0.05), vec3(0.03, 0.07, 0.26), step(0.5, fract(seed * 13.0)));
                float crest = inside(length(vec2(fract(x / 0.78) - 0.5, (h - 1.9) / 0.78)), 0.13, 0.20, 0.02);
                light = mix(light, dye * (0.35 + 0.5 * smoothstep(2.3, 1.5, h)) + crest * 0.30, cloth);
            } else {
                // Two vending machines against a rolled-down shutter.
                stone *= 0.75 + 0.45 * smoothstep(0.2, 0.8, abs(fract(h * 7.0) - 0.5) * 2.0) * open;
                float box_x = fract((x - 0.7) / 1.25), box_id = floor((x - 0.7) / 1.25);
                float on = step(0.7, x) * step(x, 3.2) * inside(box_x, 0.04, 0.92, 0.01) * step(h, 1.95);
                vec3 paint = neon(hash(vec2(bay, box_id + 30.0)));
                float face = inside(box_x, 0.12, 0.84, 0.01) * inside(h, 0.95, 1.78, 0.01);
                float can = inside(fract(box_x * 8.0), 0.2, 0.8, 0.08) * inside(fract(h * 3.6), 0.12, 0.72, 0.05);
                vec3 rows = mix(vec3(0.80, 0.92, 1.0), neon(hash(vec2(floor(box_x * 8.0), floor(h * 3.6) + bay))) * 0.8, can);
                light = mix(light, mix(paint * 0.12, rows * 0.80, face), on);
            }
            // The board over the shop.
            if (kind < 0.76) {
                float board = open * inside(h, 2.42, 2.88, 0.015);
                vec3 hue = neon(fract(seed * 5.7));
                float word = glyph(vec2(fract(x / 0.46), 1.0 - (h - 2.42) / 0.46), floor(x / 0.46) + bay * 7.0) * step(0.25, hash(vec2(floor(x / 0.46), bay)));
                light = mix(light, mix(hue * 0.42, vec3(1.0, 0.93, 0.85) * 1.5, word), board);
            }
        } else {
            // Floors above: windows, some lit, with a ledge under each row and boxes on the wall.
            float storey = (h - 2.95) / 2.7;
            vec2 cell = vec2(floor(x / 1.53), floor(storey));
            vec2 f = vec2(fract(x / 1.53), fract(storey));
            float pick = hash(cell + vec2(bay * 3.0, side * 9.0 + 40.0));
            float pane = inside(f.x, 0.20, 0.80, 0.012) * inside(f.y, 0.30, 0.78, 0.010);
            float bars = max(inside(f.x, 0.485, 0.515, 0.006), inside(f.y, 0.61, 0.63, 0.005));
            vec3 room = mix(vec3(1.0, 0.56, 0.20), vec3(0.45, 0.72, 1.0), step(0.80, fract(pick * 9.0)));
            float lit = step(0.50, pick) * (0.35 + 0.75 * fract(pick * 17.0)) * (0.55 + 0.6 * f.y);
            stone = mix(stone, vec3(0.012, 0.015, 0.026), pane);
            light += room * lit * pane * (1.0 - 0.85 * bars);
            stone *= 1.0 + 1.1 * inside(f.y, 0.235, 0.275, 0.008) - 0.6 * inside(f.y, 0.17, 0.225, 0.02);
            float unit = inside(f.x, 0.28, 0.66, 0.01) * inside(f.y, 0.03, 0.19, 0.01) * step(0.58, fract(pick * 5.0));
            stone = mix(stone, vec3(0.14, 0.14, 0.16) * (0.6 + 0.5 * step(0.5, fract(f.y * 40.0))), unit);
        }
        // Drainpipes between houses.
        stone *= 1.0 + 0.9 * inside(x, 0.10, 0.17, 0.015) - 0.5 * inside(x, 0.17, 0.24, 0.02);
        // The nearest signs colour the wall around them.
        float row = floor(z / SIGNS);
        for (int i = 0; i < 2; i++) {
            float id = row + float(i);
            vec4 s = sign_at(id, side);
            vec2 away = vec2(z - id * SIGNS, h - clamp(h, s.x, s.y));
            light += stone * neon(s.w) * 6.5 * exp(-dot(away, away) * 0.62);
        }
        return stone * (0.35 + 0.9 * exp(-h * 0.35)) + light;
    }

    // ---- the walker ----
    // Somebody walking home under a red umbrella, built from simple solids. figure(p) says how far
    // p is from the nearest one, so a ray can step forward by that much and never pass through.
    // p is in metres: x to the right, y up from the road, z down the street, away from us.
    const vec3 STANDS = vec3(0.62, 0.0, 4.6);
    const vec3 HAND = vec3(0.105, 1.17, 0.17);
    const vec3 POLE = vec3(-0.075, 0.984, -0.160);   // the way the umbrella leans

    float ball(vec3 p, vec3 r) {
        float k = length(p / r);
        return k * (k - 1.0) / max(length(p / (r * r)), 1e-3);
    }
    // A limb from a to b, ra thick at one end and rb at the other.
    float limb(vec3 p, vec3 a, vec3 b, float ra, float rb) {
        vec3 ab = b - a;
        float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
        return length(p - a - ab * t) - mix(ra, rb, t);
    }
    float melt(float a, float b, float k) {
        float h = max(k - abs(a - b), 0.0) / k;
        return min(a, b) - h * h * k * 0.25;
    }
    vec2 nearer(vec2 a, float d, float id) { return d < a.x ? vec2(d, id) : a; }

    // Where a foot is during the walk. For half the cycle it stands still on the road, so it moves
    // back past the body exactly as fast as the body moves forward. Then it swings ahead.
    vec3 foot(float cycle) {
        float u = fract(cycle);
        if (u < 0.5) return vec3(0.0, 0.0, 0.256 - 1.024 * u);
        float s = (u - 0.5) * 2.0;
        return vec3(0.0, 0.13 * sin(3.1416 * s) * (1.15 - 0.5 * s), -0.256 + 0.512 * s * s * (3.0 - 2.0 * s));
    }

    // Umbrella space: y runs along the pole, zero at the top of the canopy.
    vec3 umbrella_space(vec3 p) {
        vec3 right = normalize(cross(POLE, vec3(0.0, 0.0, 1.0)));
        vec3 q = p - HAND - POLE * 0.90;
        return vec3(dot(q, right), dot(q, POLE), dot(q, cross(right, POLE)));
    }

    // The answer is the distance and what is there: 1 coat, 2 legs, 3 boots, 4 hair, 5 scarf,
    // 6 skin, 7 canopy, 8 pole and tip, 9 bag.
    vec2 figure(vec3 p, float time) {
        float cycle = time * 0.75 / 1.024;
        float swing = sin(cycle * 6.2832);
        vec2 hit = vec2(9.0, 0.0);

        for (int i = 0; i < 2; i++) {
            float side = i == 0 ? -1.0 : 1.0;
            vec3 at = foot(cycle + 0.5 * float(i));
            vec3 ankle = vec3(side * 0.072, at.y + 0.085, at.z - 0.02);
            vec3 hip = vec3(side * 0.082, 0.84, 0.0);
            // The leg is two bones of fixed length, so the knee bends forward by whatever is left.
            vec3 mid = 0.5 * (hip + ankle);
            float half_way = 0.5 * length(hip - ankle);
            vec3 knee = mid + vec3(0.0, 0.10, 1.0) * sqrt(max(0.0, 0.153 - half_way * half_way));
            hit = nearer(hit, min(limb(p, hip, knee, 0.078, 0.053), limb(p, knee, ankle, 0.053, 0.038)), 2.0);
            // The heel lifts first when a step begins.
            float pitch = at.y * 4.2 * (at.z < 0.0 ? 1.0 : -0.45);
            vec3 b = p - ankle;
            b.yz = mat2(cos(pitch), -sin(pitch), sin(pitch), cos(pitch)) * b.yz;
            float boot = limb(b, vec3(0.0, 0.17, 0.0), vec3(0.0, 0.0, 0.0), 0.054, 0.041);
            boot = melt(boot, ball(b - vec3(0.0, -0.035, 0.055), vec3(0.051, 0.046, 0.128)), 0.04);
            boot = min(boot, max(limb(b, vec3(0.0, -0.04, -0.03), vec3(0.0, -0.07, -0.03), 0.042, 0.040), -b.y - 0.085));
            hit = nearer(hit, boot, 3.0);
        }

        // Everything above the hips rises and falls a little, twice per cycle.
        p.y -= 0.018 * cos(cycle * 12.566);
        float twist = 0.09 * swing * smoothstep(0.8, 1.3, p.y);
        vec3 q = p;
        q.xz = mat2(cos(twist), -sin(twist), sin(twist), cos(twist)) * q.xz;

        // The coat: an oval tube, narrow at the belt and wide at the hem. Folds deepen on the way down.
        float drop = clamp((0.98 - q.y) / 0.50, 0.0, 1.0);
        float up = clamp((q.y - 0.98) / 0.32, 0.0, 1.0);
        float wide = mix(0.128, 0.225, pow(drop, 0.85)) + 0.040 * up * (2.0 - up);
        vec3 s = q - vec3(0.018 * swing * drop, 0.0, -0.03 * drop);
        float turn = atan(s.x, s.z);
        wide += drop * (0.013 * sin(turn * 7.0 + 0.6 * swing) + 0.007 * sin(turn * 12.0 + 2.0));
        float coat = length(s.xz * vec2(1.0, 1.32)) - wide;
        coat = max(coat, max(0.47 + 0.012 * sin(turn * 3.0 + cycle * 6.28) - q.y, q.y - 1.33));
        coat = melt(coat, limb(q, vec3(-0.135, 1.315, 0.0), vec3(0.135, 1.315, 0.0), 0.062, 0.062), 0.09);
        // A belt, and a vent up the middle of the back.
        coat -= 0.007 * inside(q.y, 0.955, 1.0, 0.006);
        coat += 0.012 * smoothstep(0.016, 0.0, abs(s.x + 0.012 * drop)) * step(s.z, 0.0) * step(q.y, 0.80);
        // One arm swings. The other holds the umbrella up.
        vec3 elbow = vec3(-0.225, 1.075, -0.03 + 0.085 * swing);
        vec3 wrist = vec3(-0.215, 0.845, 0.045 + 0.19 * swing);
        float arm = min(limb(q, vec3(-0.170, 1.305, 0.0), elbow, 0.060, 0.050), limb(q, elbow, wrist, 0.050, 0.043));
        vec3 bend = vec3(0.250, 1.070, 0.035);
        arm = min(arm, min(limb(q, vec3(0.170, 1.305, 0.0), bend, 0.060, 0.052), limb(q, bend, HAND + vec3(0.022, -0.012, -0.02), 0.052, 0.042)));
        coat = melt(coat, arm, 0.035);
        hit = nearer(hit, coat * 0.80, 1.0);
        hit = nearer(hit, min(ball(q - wrist - vec3(0.0, -0.065, 0.01), vec3(0.027, 0.048, 0.033)), ball(q - HAND, vec3(0.034, 0.042, 0.036))), 6.0);

        // Head, a bob of hair, and a scarf with one end hanging down the back.
        vec3 h = p - vec3(0.0, 1.525, 0.012);
        hit = nearer(hit, min(ball(h, vec3(0.076, 0.105, 0.092)), limb(p, vec3(0.0, 1.34, 0.0), vec3(0.0, 1.46, 0.0), 0.05, 0.045)), 6.0);
        float sway = 0.008 * swing;
        float hair = ball(h - vec3(0.0, 0.022, -0.020), vec3(0.100, 0.106, 0.110));
        hair = melt(hair, ball(h - vec3(sway, -0.060, -0.030), vec3(0.108, 0.082, 0.096)), 0.06);
        hair = -melt(-hair, h.y + 0.122, 0.03);
        hair += 0.0011 * sin(atan(h.x, h.z) * 26.0 + 3.0 * h.y);
        hit = nearer(hit, hair * 0.85, 4.0);
        vec3 n = p - vec3(0.0, 1.378 + 0.08 * p.z, 0.0);
        float scarf = length(vec2(length(n.xz * vec2(1.0, 1.1)) - 0.078, n.y * 0.85)) - 0.040 - 0.004 * sin(atan(n.x, n.z) * 9.0 + n.y * 60.0);
        vec3 tail = p - vec3(-0.055 + 0.02 * sin(time * 2.1 + p.y * 7.0), 1.225, -0.152 - 0.015 * sin(time * 2.7 + p.y * 9.0));
        vec3 edge = abs(tail) - vec3(0.038, 0.135, 0.004);
        scarf = min(scarf, length(max(edge, 0.0)) + min(max(edge.x, max(edge.y, edge.z)), 0.0) - 0.010);
        hit = nearer(hit, scarf * 0.85, 5.0);

        // A bag on the hip, with its strap across the back.
        vec3 bag = q - vec3(-0.150, 0.865, -0.105);
        bag.xz = mat2(0.80, -0.60, 0.60, 0.80) * bag.xz;
        edge = abs(bag) - vec3(0.090, 0.065, 0.028);
        float leather = length(max(edge, 0.0)) + min(max(edge.x, max(edge.y, edge.z)), 0.0) - 0.018;
        leather = min(leather, limb(q, vec3(-0.150, 0.925, -0.130), vec3(0.0, 1.17, -0.150), 0.010, 0.010));
        leather = min(leather, limb(q, vec3(0.0, 1.17, -0.150), vec3(0.120, 1.365, -0.058), 0.010, 0.010));
        hit = nearer(hit, leather, 9.0);

        // The umbrella: part of a big thin ball, cut to eight panels that hang in between the ribs.
        vec3 u = umbrella_space(p);
        float around = atan(u.x, u.z) / 0.7854;
        float part = abs(fract(around) - 0.5) * 2.0;      // 1 on a rib, 0 between two
        float r = length(u.xz);
        float sag = (1.0 - part * part) * r * r * 0.085;
        float canopy = abs(length(u + vec3(0.0, 0.80 + sag, 0.0)) - 0.80) - 0.006;
        canopy = max(canopy, r - 0.635 + 0.060 * (1.0 - part * part));
        canopy = max(canopy, -0.45 - u.y);
        hit = nearer(hit, canopy * 0.80, 7.0);
        float pole = limb(u, vec3(0.0, 0.055, 0.0), vec3(0.0, -0.93, 0.0), 0.007, 0.009);
        // The handle ends in a hook.
        vec3 hook = u - vec3(0.0, -0.97, 0.040);
        pole = min(pole, length(vec2(length(hook.yz) - 0.040, hook.x)) - 0.012 + 0.05 * step(0.0, hook.y) * step(0.0, hook.z));
        hit = nearer(hit, pole, 8.0);
        return hit;
    }

    // The walker as seen along a ray. The last number is 1 where the ray hits.
    vec4 walker_at(vec2 dir, float cam) {
        vec3 from = vec3(0.0, cam, 0.0) - STANDS - vec3(0.05 * sin(opts.x * 0.5), 0.0, 0.0);
        vec3 ray = normalize(vec3(dir, 1.0));
        // Most rays go nowhere near. Test against a box first.
        vec3 a = (vec3(-0.80, -0.02, -0.72) - from) / ray, b = (vec3(0.80, 2.22, 0.72) - from) / ray;
        vec3 low = min(a, b), high = max(a, b);
        float t = max(low.x, max(low.y, low.z)), end = min(high.x, min(high.y, high.z));
        if (t > end) return vec4(0.0);
        vec2 hit = vec2(1.0, 0.0);
        for (int i = 0; i < 80 && t < end; i++) {
            hit = figure(from + ray * t, opts.x);
            if (hit.x < 0.0012) break;
            t += hit.x;
        }
        if (hit.x > 0.008) return vec4(0.0);

        vec3 p = from + ray * t;
        // The surface faces the way the distance grows fastest.
        vec3 n = vec3(0.0);
        for (int i = 0; i < 4; i++) {
            vec3 e = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += e * figure(p + e * 0.0025, opts.x).x;
        }
        n = normalize(n);
        int id = int(hit.y + 0.5);

        vec3 u = umbrella_space(p);
        float weave = 0.0, gloss = 0.15;
        vec3 paint = vec3(0.0);
        if (id == 1) {
            paint = vec3(0.60, 0.42, 0.24);
            weave = noise(p.xy * 90.0);
            paint *= 0.88 + 0.18 * weave;
            paint *= 1.0 - 0.45 * inside(p.y, 0.945, 1.012, 0.006) * step(abs(p.x), 0.172);
            paint *= 1.0 - 0.35 * smoothstep(0.60, 0.47, p.y);      // soaked at the hem
        } else if (id == 2) paint = vec3(0.040, 0.042, 0.075);
        else if (id == 3) { paint = mix(vec3(0.24, 0.085, 0.045), vec3(0.50, 0.36, 0.24), smoothstep(0.030, 0.022, p.y - foot(opts.x * 0.75 / 1.024 + (p.x > 0.0 ? 0.5 : 0.0)).y)); gloss = 0.35; }
        else if (id == 4) { paint = vec3(0.045, 0.026, 0.030); gloss = 0.30; }
        else if (id == 5) {
            paint = mix(vec3(0.82, 0.78, 0.70), vec3(0.10, 0.32, 0.42), step(0.55, fract(p.y * 17.0 + 0.3 * p.x)));
            paint *= 0.85 + 0.25 * noise(p.xy * 120.0);
        } else if (id == 6) paint = vec3(0.72, 0.45, 0.34);
        else if (id == 7) { paint = vec3(0.80, 0.020, 0.035); gloss = 0.35; }
        else if (id == 8) { paint = vec3(0.30, 0.24, 0.20); gloss = 0.8; }
        else { paint = vec3(0.17, 0.065, 0.035); gloss = 0.5; }

        // Light comes from the real signs on both sides, so it changes as they pass.
        float under = id == 7 ? 1.0 : 0.62;               // the canopy keeps the sky off
        vec3 light = vec3(0.13, 0.10, 0.21) * (0.65 + 0.5 * n.y) * under;
        light += vec3(0.30, 0.13, 0.17) * max(0.0, 0.35 + 0.65 * n.z);
        light += vec3(0.95, 0.52, 0.27) * 0.23 * pow(max(0.0, abs(n.x)), 1.5);     // shop windows
        light += vec3(0.20, 0.08, 0.17) * max(0.0, -n.y);                          // the wet road
        vec3 shine = vec3(0.0), through = vec3(0.0);
        float row = floor((STANDS.z + opts.w) / SIGNS);
        for (int k = 0; k < 6; k++) {
            float sd = k < 3 ? -1.0 : 1.0, sign_id = row + float(k % 3);
            vec4 sg = sign_at(sign_id, sd);
            vec3 to = vec3(sd * (WALL - 0.6), 0.5 * (sg.x + sg.y), sign_id * SIGNS - opts.w) - STANDS - p;
            float gap = dot(to, to);
            to /= sqrt(gap);
            vec3 hue = mix(neon(sg.w), vec3(0.75, 0.60, 0.62), 0.38) * 14.0 / (3.0 + gap);
            light += hue * max(0.0, 0.18 + 0.82 * dot(n, to)) * 0.62;
            through += hue * max(0.0, -dot(n, to));
            shine += hue * pow(max(0.0, dot(n, normalize(to - ray))), 42.0) * 1.7;
        }
        float facing = max(0.0, -dot(n, ray));
        float rim = pow(1.0 - facing, 3.0);
        // Corners and folds close to other surfaces get less light.
        float open = clamp(0.35 + 0.65 * figure(p + n * 0.07, opts.x).x / 0.056, 0.0, 1.0);
        if (id == 1 && n.y < -0.5) open *= 0.06;                // up inside the coat
        vec3 c = paint * light * open;
        if (id == 7) {
            float around = atan(u.x, u.z) / 0.7854, r = length(u.xz);
            float rib = abs(fract(around) - 0.5) * 2.0;
            float seam = smoothstep(1.0 - 0.020 / max(r, 0.03), 1.0, rib);
            bool inner = dot(n, u + vec3(0.0, 0.80, 0.0)) < 0.0;
            // Thin cloth: the far lights shine through it.
            c += paint * (through * 0.30 + vec3(0.62, 0.30, 0.26) * (0.45 + 0.55 * smoothstep(0.1, 0.6, r)));
            c *= inner ? 0.42 : 1.0;
            c *= 1.0 - 0.45 * seam;
            c += (inner ? vec3(0.22) : vec3(0.0)) * smoothstep(0.985, 1.0, rib) * step(0.05, r);
            c += vec3(0.10, 0.004, 0.006) * smoothstep(0.60, 0.63, r + 0.060 * (1.0 - rib * rib));
            if (!inner) {
                // Beads of water, sliding down toward the hem, and rain bursting on the top.
                vec2 bead = vec2(around * 9.0, r * 34.0 - opts.x * (0.5 + 1.3 * step(0.8, hash(vec2(floor(around * 9.0), 3.0)))));
                vec2 f = fract(bead) - 0.5;
                float drop = step(0.80, hash(floor(bead))) * smoothstep(0.26, 0.05, length(f * vec2(1.0, 0.7))) * smoothstep(0.08, 0.2, r) * step(0.12, opts.y);
                c += drop * (light * 0.22 + 0.05);
                vec2 tap = vec2(u.x, u.z) * 30.0;
                float splash = step(0.972, hash(floor(tap) + floor(opts.x * 13.0))) * smoothstep(0.42, 0.10, length(fract(tap) - 0.5)) * smoothstep(-0.05, 0.3, n.y);
                c += splash * vec3(0.42, 0.38, 0.48) * step(0.12, opts.y);
            }
        }
        float wet_look = 0.45 + 0.55 * opts.y;
        c += shine * gloss * wet_look * open;
        // Backlight from the bright end of the street catches every edge.
        c += (vec3(0.80, 0.28, 0.46) + light * 0.4) * rim * (id == 7 ? 0.22 : 0.42) * open;
        return vec4(c, 1.0);
    }

    // What a ray sees of the street. The camera is at height cam. At minus EYE, the answer is the
    // street as it appears in a mirror lying on the road.
    vec3 street(vec2 dir, float cam) {
        float time = opts.x, shift = opts.w;
        vec3 mist = vec3(0.105, 0.045, 0.140);
        // City glow, and one tower far away at the end of the street.
        vec3 col = mix(vec3(0.30, 0.10, 0.27), vec3(0.012, 0.012, 0.050), clamp(dir.y * 1.9, 0.0, 1.0));
        vec2 t = vec2(dir.x + 0.035, dir.y);
        float width = t.y < 0.30 ? 0.070 : t.y < 0.40 ? 0.050 : 0.008;
        if (abs(t.x) < width && t.y < 0.53) {
            vec2 pane = floor(t * vec2(190.0, 130.0));
            col = mix(vec3(0.10, 0.045, 0.14), vec3(1.0, 0.55, 0.38), 0.26 * step(0.62, hash(pane)) * step(t.y, 0.40));
            col += vec3(1.0, 0.10, 0.25) * inside(t.y, 0.295, 0.302, 0.002) + vec3(0.1, 0.8, 1.0) * inside(t.y, 0.395, 0.402, 0.002);
        }
        col += vec3(1.0, 0.05, 0.10) * 0.00006 / (dot(t - vec2(0.0, 0.53), t - vec2(0.0, 0.53)) + 0.00005) * (0.6 + 0.4 * sin(time * 3.0));

        // The house fronts. A ray that leans sideways meets the wall at one distance.
        float side = dir.x > 0.0 ? 1.0 : -1.0;
        float far = WALL / max(abs(dir.x), 1e-4);
        float h = dir.y * far + cam;
        float roof = 8.0 + 9.0 * hash(vec2(floor((far + shift) / 4.6), side + 60.0));
        if (h > -0.1 && h < roof && far < 75.0) {
            col = mix(house(far + shift, h, side), mist, 1.0 - exp(-far * 0.030));
        } else far = 200.0;

        // Rows of signs and paper lanterns, far ones first so near ones cover them.
        float first = floor(shift / SIGNS) + 1.0;
        for (int k = 14; k >= 0; k--) {
            float id = first + float(k);
            float z = id * SIGNS - shift;
            if (z < 1.2 || z > far + 2.5) continue;
            float clear = exp(-z * 0.030) * smoothstep(1.2, 2.6, z);
            vec2 p = vec2(dir.x * z, dir.y * z + cam);
            for (int j = 0; j < 2; j++) {
                float sd = j == 0 ? -1.0 : 1.0;
                vec4 s = sign_at(id, sd);
                vec3 hue = neon(s.w);
                // Measured from the wall outward and from the bottom of the sign up.
                vec2 q = vec2(WALL - 0.18 - sd * p.x, p.y - s.x);
                vec2 size = vec2(s.z, s.y - s.x);
                vec2 off = abs(q - 0.5 * size) - 0.5 * size;
                float d = max(off.x, off.y);
                float buzz = hash(vec2(id, sd + 70.0)) > 0.82 ? 0.55 + 0.45 * step(0.25, hash(vec2(floor(time * 11.0), id))) : 1.0;
                if (d < 0.0 && z < far + 1.5) {
                    float cell = size.x;
                    float word = glyph(vec2(sd > 0.0 ? 1.0 - q.x / cell : q.x / cell, 1.0 - fract(q.y / cell)), floor(q.y / cell) + id * 13.0) * step(q.y, floor(size.y / cell) * cell);
                    float frame = smoothstep(-0.075, -0.055, d) * smoothstep(-0.012, -0.03, d);
                    bool solid = fract(s.w * 31.0) > 0.45;
                    vec3 face = solid ? mix(hue * 0.80, vec3(1.0, 0.96, 0.9) * 2.0, word) : hue * 0.07 + (hue * 1.6 + 0.35) * word;
                    face += (hue + 0.35) * frame * 1.4;
                    col = mix(col, mix(mist, face * buzz, clear), smoothstep(1.2, 1.8, z));
                }
                // Light spilling into the wet air.
                float spill = length(max(off, 0.0));
                col += hue * buzz * clear * (0.24 * exp(-spill * 3.0) + 0.035 * exp(-spill * 0.9)) * step(z, far + 2.5);
            }
            if (mod(id, 2.0) < 0.5 && abs(p.x) < WALL) {
                float sag = 3.65 + 0.55 * p.x * p.x / (WALL * WALL) + 0.05 * sin(time * 0.9 + p.x + id);
                col = mix(col, vec3(0.01), smoothstep(0.022, 0.010, abs(p.y - sag)) * clear);
                float slot = floor(p.x / 0.92);
                vec2 c = vec2((slot + 0.5) * 0.92 + 0.04 * sin(time * 1.3 + slot + id), 0.0);
                c.y = 3.65 + 0.55 * c.x * c.x / (WALL * WALL) - 0.36;
                vec2 e = (p - c) * vec2(1.0, 0.82);
                float r = length(e);
                float paper = smoothstep(0.245, 0.23, r) * step(abs(p.y - c.y), 0.27);
                vec3 glow = mix(vec3(1.0, 0.13, 0.03), vec3(1.0, 0.62, 0.22), smoothstep(0.24, 0.0, r));
                glow *= 1.15 * (0.82 + 0.18 * sin(p.y * 70.0));
                if (abs(p.y - c.y) > 0.225) glow = vec3(0.02);
                col = mix(col, mix(mist, glow, clear), paper);
                col += vec3(1.0, 0.20, 0.05) * 0.16 * exp(-max(0.0, r - 0.2) * 4.5) * clear;
            }
        }
        // Steam from a kitchen vent drifts across the street.
        float puff = noise(vec2(dir.x * 5.0 + time * 0.12, dir.y * 6.0 - time * 0.35)) * noise(vec2(dir.x * 11.0, dir.y * 9.0 - time * 0.6));
        col += vec3(0.55, 0.26, 0.42) * puff * exp(-pow((dir.x + 0.26) / 0.20, 2.0)) * smoothstep(0.42, 0.05, dir.y) * 0.45;

        vec4 who = walker_at(dir, cam);
        return mix(col, who.rgb, who.a);
    }
""";

// Pass one: the street seen from under the road, for every pixel where the road will be.
let MIRROR = embed_shader("frag", TOWN, """
    void main() {
        vec2 dir = vec2((uv.x - 0.5) * 1.6, uv.y - HORIZON);
        vec3 c = dir.y > -0.02 ? street(dir, -EYE) : vec3(0.0);
        // The picture stores 0 to 1. The square root keeps room for lights up to 4.
        color = vec4(sqrt(clamp(c * 0.25, 0.0, 1.0)), 1.0);
    }
    """);

// Pass two: the real view.
let GROUND = embed_shader("frag", TOWN, """
    layout(set = 2, binding = 0) uniform sampler2D mirror;

    vec3 mirrored(vec2 at) {
        vec3 c = texture(mirror, vec2(clamp(at.x, 0.002, 0.998), clamp(at.y, HORIZON + 0.002, 0.998))).rgb;
        return c * c * 4.0;
    }

    // Ground space is split into cells. Each cell has one drop that lands over and over: a
    // ring grows from the landing spot and fades. The return value is the slope of the water.
    vec2 rings(vec2 g, float time) {
        vec2 total = vec2(0.0);
        vec2 base = floor(g / 0.55);
        for (int j = -1; j <= 1; j++) {
            for (int i = -1; i <= 1; i++) {
                vec2 id = base + vec2(float(i), float(j));
                float h = hash(id);
                vec2 centre = (id + 0.2 + 0.6 * vec2(h, hash(id + 7.0))) * 0.55;
                float age = fract(time * 0.9 + h * 3.7 + hash(id + 3.0));
                vec2 d = g - centre;
                float dist = length(d);
                float x = dist - age * 0.34;
                float fade = exp(-x * x / 0.0007) * (1.0 - age) * (1.0 - age);
                total += d / (dist + 0.001) * -sin(x * 90.0) * fade;
            }
        }
        return total;
    }

    float streaks(vec2 p, float size) {
        p = vec2(p.x + p.y * 0.05, p.y) * size;
        float column = floor(p.x * 13.0);
        float y = p.y * 0.8 - opts.x * 4.2 * (0.8 + 0.4 * hash(vec2(column, 2.0))) + 9.0 * hash(vec2(column, size));
        return step(0.70, hash(vec2(column, floor(y)))) * smoothstep(0.09, 0.0, abs(fract(p.x * 13.0) - 0.5))
            * smoothstep(0.35, 1.0, fract(y)) * smoothstep(1.0, 0.94, fract(y));
    }

    void main() {
        float time = opts.x, wet = opts.y;
        vec2 dir = vec2((uv.x - 0.5) * 1.6, HORIZON - uv.y);
        vec3 col = vec3(0.0);
        float z = EYE / max(-dir.y, 1e-4);
        vec2 g = vec2(dir.x * z, z + opts.w);
        if (dir.y >= 0.0 || abs(g.x) > WALL) {
            col = street(dir, EYE);
        } else {
            // Stone setts, laid in rows with every other row shifted, and a gutter on each side.
            vec2 brick = vec2(g.x / 0.42 + 0.5 * mod(floor(g.y / 0.24), 2.0), g.y / 0.24);
            vec2 f = abs(fract(brick) - 0.5);
            float detail = exp(-z * 0.13);
            float joint = max(smoothstep(0.42, 0.49, f.x), smoothstep(0.38, 0.48, f.y)) * detail;
            float tone = hash(floor(brick));
            vec3 stone = vec3(0.105, 0.100, 0.118) * (0.62 + 0.62 * mix(0.5, tone, detail) + 0.35 * noise(g * 7.0));
            stone *= 1.0 - 0.65 * joint;
            stone = mix(stone, vec3(0.19, 0.18, 0.20) * (0.7 + 0.4 * noise(g * 5.0)), inside(abs(g.x), 2.78, 2.95, 0.02));

            // Puddles gather where the ground dips. More rain raises the cut-off, so they grow.
            float dip = 0.62 * noise(g * vec2(0.85, 0.50) + 4.0) + 0.28 * noise(g * vec2(2.3, 1.5) + 11.0) + 0.10 * tone * (1.0 - joint);
            float cut = 1.02 - wet * 0.62;
            float puddle = smoothstep(cut - 0.035, cut + 0.035, dip + 0.05 * joint) * step(0.02, wet);
            // Water in the pores swallows light, so wet stone is darker.
            stone *= 1.0 - 0.55 * wet;
            stone *= 1.0 - 0.55 * puddle;

            // Signs and shops light the ground in their own colours.
            vec3 pools = vec3(0.10, 0.07, 0.15);
            float first = floor(opts.w / SIGNS);
            for (int k = 0; k < 9; k++) {
                float id = first + float(k);
                for (int j = 0; j < 2; j++) {
                    float sd = j == 0 ? -1.0 : 1.0;
                    vec4 s = sign_at(id, sd);
                    vec2 away = g - vec2(sd * (WALL - 0.6), id * SIGNS);
                    pools += neon(s.w) * 1.5 / (1.0 + dot(away, away) * 0.55);
                }
            }
            pools += vec3(1.0, 0.52, 0.22) * 1.3 * exp((abs(g.x) - WALL) * 1.1);
            col = stone * pools;
            // The walker's shadow.
            col *= 1.0 - 0.6 * exp(-dot((g - vec2(0.62, 4.6 + opts.w)) * vec2(2.6, 1.7), (g - vec2(0.62, 4.6 + opts.w)) * vec2(2.6, 1.7)));

            // Look up the mirror. A drop's ring tilts the water, and the tilt moves the look-up.
            vec2 tilt = vec2(noise(g * 3.0 + time * 0.8) - 0.5, noise(g * 3.4 - time * 0.7) - 0.5) * 0.006;
            float ring_light = 0.0;
            if (opts.z > 0.5 && wet > 0.02) {
                vec2 r = rings(g, time) * smoothstep(0.0, 0.3, wet) * exp(-z * 0.10);
                tilt += r * vec2(0.030, 0.045) * (0.15 + 0.85 * puddle);
                ring_light = max(0.0, r.y) * puddle;
            }
            vec3 sharp = mirrored(uv + tilt);
            // Damp stone is a rough mirror: average a tall column of the picture instead of one spot.
            vec3 smear = vec3(0.0);
            float jitter = hash(gl_FragCoord.xy), total = 0.0;
            float bump = (tone - 0.5) * 0.05 * detail;
            for (int i = 0; i < 9; i++) {
                float a = (float(i) + jitter) / 9.0;
                float weight = 1.0 - 0.75 * a;
                vec2 at = vec2(uv.x + bump * 0.35 + (hash(vec2(jitter, a)) - 0.5) * 0.014, HORIZON + (uv.y - HORIZON) * (0.55 + 1.5 * a) + bump);
                smear += mirrored(at) * weight;
                total += weight;
            }
            smear /= total;
            // Fresnel: water mirrors far more at a shallow angle than straight down.
            float fresnel = 0.05 + 0.95 * pow(1.0 - EYE / sqrt(EYE * EYE + z * z), 2.6);
            col += smear * wet * (1.0 - puddle) * (0.16 + 0.55 * fresnel) * (1.0 - 0.7 * joint);
            col = mix(col, sharp * (0.42 + 0.58 * fresnel) + col * 0.5, puddle);
            col += (sharp + 0.08) * ring_light * 1.1;
            col = mix(col, vec3(0.115, 0.055, 0.150), 1.0 - exp(-z * 0.018));
            vec4 who = walker_at(dir, EYE);
            col = mix(col, who.rgb, who.a);
        }
        // Rain, lit by the street behind it.
        float rain = (streaks(uv * vec2(1.6, 1.0), 1.6) * 0.8 + streaks(uv * vec2(1.6, 1.0) + 5.0, 2.7) * 0.6 + streaks(uv * vec2(1.6, 1.0) + 9.0, 4.3) * 0.45) * smoothstep(0.0, 0.25, wet);
        col += (col * 0.9 + vec3(0.10, 0.09, 0.15)) * rain * 0.55;

        vec2 c = uv - 0.5;
        col *= 1.14 - 0.95 * dot(c, c);
        col = (col * (2.35 * col + 0.05)) / (col * (2.2 * col + 0.62) + 0.13);
        col = pow(clamp(col, 0.0, 1.0), vec3(0.66));
        color = vec4(col + (hash(gl_FragCoord.xy + 17.0) - 0.5) / 200.0, 1.0);
    }
    """);

struct Numbers { opts: float4 }

var mirror_pass = gfx::Pipeline { 0 };
var ground_pass = gfx::Pipeline { 0 };
var mirror_picture = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;

export "wet-streets" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        mirror_pass = screen_shader(MIRROR);
        ground_pass = screen_shader(GROUND);
        mirror_picture = gfx::texture2d(960, 600, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    let numbers = Numbers { float4 {
        time as f32, number_control("wetness", 0.75) as f32, if toggle("ripples") { 1.0 } else { 0.0 }, (time * 0.75) as f32,
    } };
    // Draw the street from under the road, into a picture that is never shown.
    var pass = gfx::PassDesc { .. };
    pass.color[0] = mirror_picture;
    gfx::begin_pass(pass);
    gfx::bind(mirror_pass);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    gfx::end_pass();
    // Draw the real view, handing it that picture.
    smooth_begin();
    gfx::bind(ground_pass);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::bind_texture(gfx::FRAGMENT, 0, mirror_picture, linear);
    gfx::draw(3);
    smooth_end();
}
