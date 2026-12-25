namespace eyes_at_night_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A country lane at night, seen twice. The first shader works out how much light really arrives
// from every direction. The second one is the eye: it decides what you get to see of it.
let LANE = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D places;
    layout(set = 2, binding = 1) uniform sampler2D lights;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 job;     // which pass this is, time
        vec4 power;   // porch lamp, headlights, moon
        vec4 car;     // where the car is, and the way it points (x, z, dx, dz)
    };

    const vec3 MOON = vec3(-0.5267, 0.6584, -0.5377);
    const vec3 LAMP = vec3(-1.06, 1.93, 3.72);
    const float FAR = 70.0;

    float hash21(vec2 p) {
        vec3 q = fract(vec3(p.xyx) * 0.1031);
        q += dot(q, q.yzx + 33.33);
        return fract((q.x + q.y) * q.z);
    }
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

    float box(vec3 p, vec3 size, float round_by) {
        vec3 q = abs(p) - size + round_by;
        return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - round_by;
    }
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
    float blend(float a, float b, float k) {
        float h = max(k - abs(a - b), 0.0) / k;
        return min(a, b) - h * h * k * 0.25;
    }

    // The middle of the lane, further and further away.
    float lane(float z) { return 1.9 + sin(z * 0.09); }

    float deer(vec3 p) {
        // It stands side-on and has turned its head to look at you.
        float d = egg(p - vec3(0.0, 0.92, 0.0), vec3(0.46, 0.215, 0.17));
        d = blend(d, egg(p - vec3(-0.27, 0.95, 0.0), vec3(0.22, 0.24, 0.165)), 0.10);
        d = blend(d, egg(p - vec3(0.33, 0.93, 0.0), vec3(0.20, 0.23, 0.165)), 0.10);
        d = blend(d, limb(p, vec3(-0.36, 1.02, 0.0), vec3(-0.53, 1.42, -0.03), 0.125, 0.065), 0.12);
        d = blend(d, limb(p, vec3(-0.53, 1.47, 0.0), vec3(-0.55, 1.39, -0.21), 0.080, 0.036), 0.04);
        // Ears, out to the sides.
        vec3 e = vec3(abs(p.x + 0.53), p.y, p.z);
        d = min(d, egg(vec3(e.x - 0.135, e.y - 1.56 - 0.35 * (e.x - 0.135), e.z - 0.02), vec3(0.085, 0.040, 0.022)) * 0.8);
        // Small antlers.
        d = min(d, limb(e, vec3(0.03, 1.53, 0.0), vec3(0.09, 1.74, 0.05), 0.014, 0.010));
        d = min(d, limb(e, vec3(0.09, 1.74, 0.05), vec3(0.06, 1.90, 0.0), 0.010, 0.005));
        d = min(d, limb(e, vec3(0.08, 1.70, 0.04), vec3(0.14, 1.80, -0.05), 0.009, 0.004));
        vec3 q = vec3(p.x, p.y, abs(p.z) - 0.085);
        // Legs: thick at the top, thin below the knee, with one hoof a little ahead.
        float step_by = p.z > 0.0 ? 0.07 : -0.02;
        float l = limb(q, vec3(-0.30, 0.85, 0.0), vec3(-0.30 + step_by, 0.44, 0.0), 0.085, 0.036);
        l = min(l, limb(q, vec3(-0.30 + step_by, 0.44, 0.0), vec3(-0.31 + step_by, 0.02, 0.0), 0.034, 0.024));
        l = min(l, limb(q, vec3(0.38, 0.88, 0.0), vec3(0.34 + step_by, 0.52, 0.0), 0.115, 0.042));
        l = min(l, limb(q, vec3(0.34 + step_by, 0.52, 0.0), vec3(0.43 + step_by, 0.42, 0.0), 0.042, 0.032));
        l = min(l, limb(q, vec3(0.43 + step_by, 0.42, 0.0), vec3(0.40 + step_by, 0.02, 0.0), 0.030, 0.024));
        d = blend(d, l, 0.05);
        return min(d, egg(p - vec3(0.54, 0.98, 0.0), vec3(0.045, 0.10, 0.05)));
    }

    // A clump of leaves.
    float leaves(vec3 p, vec3 r) {
        float bumps = sin(p.x * 5.3 + 1.0) * sin(p.y * 6.1) * sin(p.z * 5.7 + 2.0) + 0.5 * sin(p.x * 13.0) * sin(p.y * 12.0 + 1.0) * sin(p.z * 14.0);
        return (egg(p, r) + 0.16 * bumps) * 0.6;
    }

    // What is nearest: 1 grass, 2 lane, 3 fence, 4 letter box, 5 leaves, 6 bark, 7 deer, 8 iron,
    // 9 lamp glass, 10 poppy, 11 cornflower, 12 stem, 13 car, 14 car glass, 15 white paint.
    vec2 scene(vec3 p, bool fine) {
        float edge = abs(p.x - lane(p.z)) - 1.25;
        float bank = 0.10 * smoothstep(0.0, 1.0, edge) + 0.05 * sin(p.x * 0.9) * sin(p.z * 0.7) * smoothstep(0.0, 2.0, edge);
        // Two ruts worn by wheels.
        bank -= 0.035 * smoothstep(0.35, 0.0, abs(abs(p.x - lane(p.z)) - 0.68));
        vec2 hit = vec2((p.y - bank) * 0.9, edge > 0.12 * sin(p.z * 5.0) * sin(p.x * 7.0) ? 1.0 : 2.0);
        float d;
        vec3 q;

        if (fine && edge > 0.02 && p.y < 0.75 && p.z < 16.0) {
            // Blades of grass: one leaning cone in every small square, near enough to see.
            for (int layer = 0; layer < 2; layer++) {
                float cell = layer == 0 ? 0.085 : 0.13;
                vec2 at = p.xz / cell + float(layer) * 7.3;
                vec2 id = floor(at);
                vec2 f = (at - id - 0.5) * cell;
                float tall = (0.07 + 0.16 * hash21(id)) * smoothstep(0.0, 0.5, edge) * (0.5 + vnoise(p.xz * 1.7));
                vec2 lean = (vec2(hash21(id + 3.1), hash21(id + 5.7)) - 0.5) * 0.34;
                float up = p.y - bank;
                float body = length(f - lean * up) - 0.010 * (1.0 - up / max(tall, 0.01));
                d = max(body, up - tall) * 0.55;
                if (d < hit.x) hit = vec2(d, 1.0);
            }
            // Flowers grow along the edge of the lane.
            if (p.x > -2.6 && p.x < 0.9 && p.z > 1.9 && p.z < 5.6) {
                vec2 id = floor(p.xz / 0.29);
                float h = hash21(id + 1.7);
                vec2 f = (fract(p.xz / 0.29) - 0.5) * 0.29 - (vec2(hash21(id + 9.0), hash21(id + 4.0)) - 0.5) * 0.10;
                if (h < 0.72) {
                    float tall = bank + 0.30 + 0.22 * hash21(id + 2.0);
                    q = vec3(f.x, p.y - tall, f.y);
                    d = max(length(f) - 0.006, p.y - tall) * 0.7;
                    if (d < hit.x) hit = vec2(d, 12.0);
                    bool red = h < 0.36;
                    float a = atan(q.z, q.x);
                    if (red) d = max(egg(q, vec3(0.062 + 0.006 * sin(a * 4.0), 0.045, 0.062)), -egg(q - vec3(0.0, 0.035, 0.0), vec3(0.05, 0.04, 0.05)));
                    else d = egg(q, vec3(0.056 + 0.012 * sin(a * 8.0), 0.030, 0.056 + 0.012 * sin(a * 8.0)));
                    d *= 0.6;
                    if (d < hit.x) hit = vec2(d, red ? 10.0 : 11.0);
                }
            }
        }

        // The letter box under the lamp.
        q = p - vec3(-0.96, 0.0, 4.35);
        d = can(q - vec3(0.0, 0.66, 0.0), 0.215, 0.60, 0.01);
        d = min(d, can(q - vec3(0.0, 1.27, 0.0), 0.255, 0.035, 0.03));
        d = min(d, max(egg(q - vec3(0.0, 1.29, 0.0), vec3(0.235, 0.115, 0.235)), 1.28 - q.y));
        d = max(d, -box(q - vec3(0.0, 1.10, -0.22), vec3(0.115, 0.017, 0.07), 0.004));
        if (d < hit.x) hit = vec2(d, 4.0);
        d = can(q - vec3(0.0, 0.10, 0.0), 0.245, 0.10, 0.02);
        if (d < hit.x) hit = vec2(d, 8.0);
        d = box(q - vec3(0.0, 0.86, -0.213), vec3(0.085, 0.11, 0.008), 0.003);
        if (d < hit.x) hit = vec2(d, 15.0);

        // The lamp post, with a lantern on its arm.
        d = can(p - vec3(-1.52, 1.20, 3.80), 0.045, 1.22, 0.01);
        d = min(d, limb(p, vec3(-1.52, 2.32, 3.80), vec3(LAMP.x, 2.32, LAMP.z), 0.020, 0.020));
        d = min(d, limb(p, vec3(-1.52, 2.02, 3.80), vec3(-1.30, 2.31, 3.76), 0.014, 0.014));
        q = p - LAMP;
        d = min(d, max(dot(vec2(length(q.xz), q.y - 0.265), vec2(0.72, 0.69)), 0.13 - q.y));
        d = min(d, limb(q, vec3(0.0, 0.22, 0.0), vec3(0.0, 0.40, 0.0), 0.012, 0.012));
        d = min(d, can(q + vec3(0.0, 0.145, 0.0), 0.095, 0.014, 0.005));
        vec2 post = abs(q.xz) - 0.078;
        d = min(d, max(length(post) - 0.008, abs(q.y) - 0.145));
        if (d < hit.x) hit = vec2(d, 8.0);
        d = can(q, 0.060, 0.12, 0.03);
        if (d < hit.x) hit = vec2(d, 9.0);

        // A blue picket gate, then a plain fence that follows the field.
        q = p - vec3(-2.62, 0.0, 4.55);
        float slat = q.x - 0.21 * clamp(floor(q.x / 0.21 + 0.5), -4.0, 4.0);
        d = box(vec3(slat, q.y - 0.60, q.z), vec3(0.072, 0.52, 0.016), 0.008);
        d = max(d, (q.y - 1.16 + abs(slat)) * 0.7);
        d = min(d, box(q - vec3(0.0, 0.36, 0.035), vec3(0.95, 0.045, 0.02), 0.005));
        d = min(d, box(q - vec3(0.0, 0.88, 0.035), vec3(0.95, 0.045, 0.02), 0.005));
        if (d < hit.x) hit = vec2(d, 3.0);
        float along = p.z - 2.4 * clamp(floor(p.z / 2.4 + 0.5), 1.0, 14.0);
        float side = p.x - lane(p.z) - 2.25;
        d = box(vec3(side, p.y - 0.55, along), vec3(0.055, 0.62, 0.055), 0.015);
        d = min(d, max(box(vec3(side + 0.05, abs(p.y - 0.75) - 0.22, 0.0), vec3(0.016, 0.055, 1.0), 0.005), p.z - 33.6));
        if (d * 0.85 < hit.x) hit = vec2(d * 0.85, 6.0);

        // The deer, in the field ahead.
        q = p - vec3(-0.35, 0.08, 8.6);
        d = length(q - vec3(0.0, 0.95, 0.0)) - 1.15;
        if (d < 0.2) d = deer(q);
        if (d < hit.x) hit = vec2(d, 7.0);

        // An old oak on the right.
        q = p - vec3(6.1, 0.0, 10.5);
        d = length(q - vec3(0.0, 3.6, 0.0)) - 4.6;
        if (d < 0.4) {
            d = limb(q, vec3(0.0, -0.2, 0.0), vec3(-0.15, 2.6, 0.0), 0.42 + 0.03 * sin(atan(q.z, q.x) * 9.0), 0.24);
            d = blend(d, limb(q, vec3(-0.12, 1.9, 0.0), vec3(-1.7, 3.5, -0.4), 0.17, 0.08), 0.2);
            d = blend(d, limb(q, vec3(-0.1, 2.2, 0.0), vec3(1.3, 3.8, 0.0), 0.17, 0.08), 0.2) * 0.8;
            if (d < hit.x) hit = vec2(d, 6.0);
            d = leaves(q - vec3(-1.9, 3.8, -0.5), vec3(1.5, 0.95, 1.4));
            d = min(d, leaves(q - vec3(-0.3, 4.9, 0.0), vec3(1.9, 1.35, 1.7)));
            d = min(d, leaves(q - vec3(1.7, 4.1, 0.2), vec3(1.7, 1.1, 1.5)));
            d = min(d, leaves(q - vec3(-0.6, 3.6, -1.3), vec3(1.1, 0.7, 0.9)));
        }
        if (d < hit.x) hit = vec2(d, 5.0);

        // Rows of trees at the end of the fields. The lane passes through a gap.
        if (p.z > 14.0) {
            for (int row = 0; row < 2; row++) {
                float z = 30.0 + 9.0 * float(row);
                float id = floor(p.x / 3.4 + 0.5 * float(row));
                float h = hash21(vec2(id, float(row) + 3.0));
                float x = (id + 0.5 - 0.5 * float(row)) * 3.4 + (h - 0.5) * 1.0;
                if (abs(x - lane(z)) < 3.0) { hit.x = min(hit.x, max(1.4 - abs(p.x - x) + 1.0, 0.6)); continue; }
                q = p - vec3(x, 0.0, z + 2.0 * h);
                float tall = 2.6 + 2.2 * h;
                d = h > 0.55 ? leaves(q - vec3(0.0, tall, 0.0), vec3(1.55, tall * 0.85, 1.5))
                    : max(dot(vec2(length(q.xz) + 0.16 * sin(q.y * 5.0), q.y - tall * 2.1), vec2(0.95, 0.30)), 0.5 - q.y) * 0.7;
                if (d < hit.x) hit = vec2(d, 5.0);
            }
        } else hit.x = min(hit.x, max(14.6 - p.z, 0.3));
        return hit;
    }

    vec2 march(vec3 o, vec3 d) {
        float t = 0.05;
        vec2 hit = vec2(0.0);
        for (int i = 0; i < 260; i++) {
            hit = scene(o + d * t, true);
            if (hit.x < 0.0009 * t) break;
            t += hit.x * 0.85;
            if (t > FAR) return vec2(FAR, 0.0);
        }
        return vec2(t, hit.y);
    }
    vec3 facing(vec3 p, float e) {
        vec3 n = vec3(0.0);
        for (int i = 0; i < 4; i++) {
            vec3 k = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += k * scene(p + k * e, true).x;
        }
        return normalize(n + vec3(0.0, 1e-7, 0.0));
    }
    float shadow(vec3 p, vec3 l, float far, float hard, int steps) {
        float open = 1.0, t = 0.04;
        for (int i = 0; i < steps; i++) {
            float h = scene(p + l * t, false).x;
            open = min(open, 0.5 + 0.5 * hard * h / t);
            if (open < 0.0 || t > far) break;
            t += clamp(h, 0.02 + 0.03 * t, 1.6);
        }
        open = clamp(open, 0.0, 1.0);
        return open * open * (3.0 - 2.0 * open);
    }
    float corners(vec3 p, vec3 n) {
        float hidden = 0.0, w = 1.0;
        for (int i = 1; i < 5; i++) {
            float h = 0.06 * float(i);
            hidden += (h - scene(p + n * h, true).x) * w;
            w *= 0.75;
        }
        return clamp(1.0 - 1.7 * hidden, 0.12, 1.0);
    }

    // The field stands still, so it is worked out once and stored in two pictures.
    vec4 keep_place(float t, float kind, float ao) {
        float d = floor(clamp(t / FAR, 0.0, 1.0) * 65535.0);
        return vec4(floor(d / 256.0), mod(d, 256.0), kind * 10.0, ao * 255.0) / 255.0;
    }
    vec3 kept_place(vec2 at) {
        vec4 k = floor(textureLod(places, at, 0.0) * 255.0 + 0.5);
        return vec3((k.x * 256.0 + k.y) / 65535.0 * FAR, k.z / 10.0, k.w / 255.0);
    }
    // Sixteen steps for the shadow of the moon and sixteen for the shadow of the lamp.
    vec4 keep_light(vec3 n, float moon, float lamp) {
        vec2 q = n.xy / (abs(n.x) + abs(n.y) + abs(n.z));
        if (n.z < 0.0) q = (1.0 - abs(q.yx)) * vec2(q.x < 0.0 ? -1.0 : 1.0, q.y < 0.0 ? -1.0 : 1.0);
        q = floor((q * 0.5 + 0.5) * 4095.0 + 0.5);
        float both = floor(moon * 15.0 + 0.5) * 16.0 + floor(lamp * 15.0 + 0.5);
        return vec4(floor(q.x / 16.0), mod(q.x, 16.0) * 16.0 + floor(q.y / 256.0), mod(q.y, 256.0), both) / 255.0;
    }
    vec3 kept_light(vec2 at, out vec2 open) {
        vec4 k = floor(textureLod(lights, at, 0.0) * 255.0 + 0.5);
        vec2 q = vec2(k.x * 16.0 + floor(k.y / 16.0), mod(k.y, 16.0) * 256.0 + k.z) / 4095.0 * 2.0 - 1.0;
        vec3 n = vec3(q, 1.0 - abs(q.x) - abs(q.y));
        if (n.z < 0.0) n.xy = (1.0 - abs(n.yx)) * vec2(n.x < 0.0 ? -1.0 : 1.0, n.y < 0.0 ? -1.0 : 1.0);
        open = vec2(floor(k.w / 16.0), mod(k.w, 16.0)) / 15.0;
        return normalize(n);
    }

    vec3 paint_of(float kind, vec3 p) {
        if (kind < 1.5) return mix(vec3(0.045, 0.095, 0.022), vec3(0.17, 0.19, 0.055), fbm(p.xz * 1.6)) * (0.35 + 0.65 * smoothstep(0.0, 0.22, p.y)) * (p.z > 16.0 ? 0.8 : 1.35);
        if (kind < 2.5) return vec3(0.24, 0.185, 0.13) * (0.45 + 0.9 * fbm(p.xz * vec2(5.0, 4.0))) * (0.8 + 0.4 * vnoise(p.xz * 34.0));
        // Under a lamp the blue gate and the red letter box look about as bright as each other.
        if (kind < 3.5) return vec3(0.050, 0.150, 0.560) * (0.85 + 0.25 * vnoise(vec2(p.x * 40.0, p.y * 5.0)));
        if (kind < 4.5) return vec3(0.640, 0.036, 0.028);
        if (kind < 5.5) return vec3(0.050, 0.090, 0.028) * (0.55 + 0.9 * vnoise(p.xy * 5.0 + p.z));
        if (kind < 6.5) return vec3(0.16, 0.115, 0.075) * (0.6 + 0.7 * vnoise(vec2((p.x + p.z) * 18.0, p.y * 4.0)));
        if (kind < 7.5) {
            float belly = smoothstep(0.92, 0.72, p.y) * smoothstep(0.60, 0.74, p.y);
            return mix(vec3(0.42, 0.27, 0.14), vec3(0.75, 0.68, 0.55), 0.75 * belly);
        }
        if (kind < 8.5) return vec3(0.022);
        if (kind < 9.5) return vec3(0.6);
        if (kind < 10.5) return vec3(0.720, 0.030, 0.018);
        if (kind < 11.5) return vec3(0.075, 0.160, 0.740);
        if (kind < 12.5) return vec3(0.07, 0.15, 0.03);
        if (kind < 13.5) return vec3(0.25, 0.27, 0.30);
        if (kind < 14.5) return vec3(0.015);
        return vec3(0.7, 0.68, 0.62) * (abs(fract(p.y * 24.0) - 0.5) < 0.16 && abs(p.x + 0.96) < 0.06 ? 0.15 : 1.0);
    }

    // The car moves, so it is looked for in every frame.
    vec3 to_car(vec3 p) {
        vec2 q = p.xz - car.xy;
        return vec3(dot(q, vec2(-car.w, car.z)), p.y, -dot(q, car.zw));
    }
    vec2 motor(vec3 p) {
        // The nose is at zero and the rest stretches out behind it.
        float d = box(p - vec3(0.0, 0.62, 2.0), vec3(0.82, 0.27, 2.0), 0.14);
        float cabin = box(vec3(p.x, p.y - 1.08, p.z - 2.35) + vec3(0.0, 0.0, 0.5 * (p.y - 1.08) * sign(2.35 - p.z)), vec3(0.66, 0.32, 1.05), 0.12);
        vec2 hit = vec2(blend(d, cabin, 0.05), cabin < d && p.y > 0.95 && p.y < 1.30 ? 14.0 : 13.0);
        vec3 w = vec3(abs(p.x) - 0.76, p.y - 0.31, abs(p.z - 2.0) - 1.25);
        d = max(length(w.yz) - 0.31, abs(w.x) - 0.11);
        return d < hit.x ? vec2(d, 14.0) : hit;
    }
    vec3 beam(vec3 p, vec3 n, float side, out vec3 l) {
        vec3 at = vec3(car.x - car.w * side, 0.70, car.y + car.z * side);
        vec3 to = at - p;
        float d2 = dot(to, to);
        l = to / sqrt(d2);
        float ahead = dot(-l.xz, car.zw);
        float cone = smoothstep(0.55, 0.985, ahead) * smoothstep(0.34, -0.02, -l.y - 0.02);
        return vec3(1.0, 0.95, 0.86) * power.y * cone * max(dot(n, l), 0.0) / (d2 + 6.0);
    }

    vec3 sky(vec3 d) {
        float up = max(d.y, 0.0);
        vec3 col = mix(vec3(0.00120, 0.00112, 0.00105), vec3(0.00034, 0.00036, 0.00042), smoothstep(0.0, 0.42, up));
        // The Milky Way, then the brighter stars.
        float band = exp(-pow((d.x * 0.75 - up * 0.9 + 0.12) * 4.2, 2.0));
        col += vec3(0.0011, 0.00105, 0.0010) * band * smoothstep(0.25, 0.75, fbm(d.xy * 9.0)) * smoothstep(0.03, 0.2, up);
        vec2 s = d.xy / d.z * 62.0;
        vec2 id = floor(s);
        float h = hash21(id);
        vec2 at = fract(s) - 0.5 - 0.6 * (vec2(hash21(id + 7.0), hash21(id + 13.0)) - 0.5);
        col += vec3(1.0, 0.95, 0.9) * step(0.86, h) * 0.055 * pow((h - 0.86) / 0.14, 5.0) * smoothstep(0.14, 0.03, length(at)) * smoothstep(0.02, 0.12, up);
        col += vec3(0.010) * step(0.80, hash21(id + 31.0)) * smoothstep(0.11, 0.02, length(at)) * smoothstep(0.02, 0.12, up) * (0.3 + band);
        return col * power.z;
    }

    // Light runs from 0.0003 to over 100 here. One shared exponent lets eight-bit colour hold it.
    vec4 pack_light(vec3 c) {
        float top = max(max(c.r, c.g), max(c.b, 1e-6));
        float e = clamp(ceil(log2(top) * 8.0), -127.0, 127.0);
        return vec4(sqrt(c / exp2(e / 8.0)), (e + 128.0) / 255.0);
    }

    void main() {
        vec2 at = (floor(uv * vec2(960.0, 601.0)) + 0.5) / vec2(960.0, 601.0);
        vec3 o = vec3(0.0, 1.55, 0.0);
        vec2 s = (at - 0.5) * vec2(1.6, -1.0);
        vec3 look = normalize(vec3(-0.015, -0.050, 1.0));
        vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), look));
        vec3 d = normalize(look * 1.05 + side * s.x + cross(look, side) * s.y);

        if (job.x < 0.5) {
            vec2 met = march(o, d);
            vec3 q = o + d * met.x;
            color = keep_place(met.x, met.y, met.y > 0.5 && met.x < 22.0 ? corners(q, facing(q, 0.003)) : 1.0);
            return;
        }
        vec3 hit = kept_place(at);
        vec3 p = o + d * hit.x;
        if (job.x < 1.5) {
            if (hit.y < 0.5) { color = keep_light(vec3(0.0, 1.0, 0.0), 1.0, 0.0); return; }
            vec3 n = facing(p, 0.0015 + 0.0006 * hit.x);
            float moon = dot(n, MOON) > 0.0 ? shadow(p + n * 0.02, MOON, 9.0, 14.0, 60) : 0.0;
            vec3 to = LAMP - p;
            float far = length(to);
            float lamp = dot(n, to) > 0.0 && far < 14.0 ? shadow(p + n * 0.02, to / far, far - 0.16, 9.0, 50) : 0.0;
            color = keep_light(n, moon, lamp);
            return;
        }

        vec2 open;
        vec3 n = kept_light(at, open);
        float kind = hit.y;
        vec3 inside = vec3(0.0);
        if (power.y > 0.0) {
            // Only rays that pass close to the car need to look for it.
            vec3 oc = to_car(o), dc = to_car(o + d) - oc;
            vec3 m = oc - vec3(0.0, 0.8, 2.0);
            float b = dot(m, dc);
            if (dot(m, m) - b * b < 5.6 && b < 2.0) {
                float t = max(-b - 2.4, 0.05);
                for (int i = 0; i < 48 && t < hit.x; i++) {
                    vec2 met = motor(oc + dc * t);
                    if (met.x < 0.004 + 0.0006 * t) {
                        hit = vec3(t, met.y, 0.8);
                        kind = met.y;
                        p = o + d * t;
                        inside = oc + dc * t;
                        vec3 e = vec3(0.01, 0.0, 0.0);
                        vec3 m = normalize(vec3(motor(inside + e.xyy).x, motor(inside + e.yxy).x, motor(inside + e.yyx).x) - met.x);
                        n = vec3(-car.w * m.x - car.z * m.z, m.y, car.z * m.x - car.w * m.z);
                        open = vec2(1.0, 0.0);
                        break;
                    }
                    t += met.x * 0.9;
                    if (t > -b + 2.6) break;
                }
            }
        }

        vec3 col;
        if (kind < 0.5) col = sky(d);
        else {
            vec3 paint = paint_of(kind, kind > 6.5 && kind < 7.5 ? p - vec3(0.0, 0.08, 0.0) : p);
            // Moonlight is sunlight off a grey rock. It is not blue at all.
            vec3 moon = vec3(1.0, 0.93, 0.84) * 0.0165 * power.z;
            col = paint * moon * (max(dot(n, MOON), 0.0) * open.x + (0.14 + 0.10 * n.y) * hit.z);
            // Air between here and the trees.
            col = mix(col, vec3(0.00125, 0.00118, 0.0011) * power.z, 1.0 - exp(-0.016 * hit.x));

            vec3 to = LAMP - p;
            float d2 = dot(to, to);
            vec3 lamp = vec3(1.0, 0.62, 0.30) * 3.4 * power.x / ((0.25 + d2) * (1.0 + 0.07 * d2));
            col += paint * lamp * (max(dot(n, to) / sqrt(d2), 0.0) * open.y + 0.035 * hit.z);
            if (kind > 8.5 && kind < 9.5) col += vec3(1.0, 0.66, 0.34) * 34.0 * power.x;

            if (power.y > 0.0 && kind < 12.5) {
                vec3 l, l2;
                vec3 one = beam(p, n, 0.58, l), two = beam(p, n, -0.58, l2);
                float bright = max(one.r + two.r, 0.0);
                if (bright > 0.0004) {
                    vec3 middle = vec3(car.x, 0.70, car.y) - p;
                    float far = length(middle);
                    col += paint * (one + two) * shadow(p + n * 0.03, middle / far, far - 0.4, 10.0, 34) * (0.4 + 0.6 * hit.z);
                }
                // A deer's eyes send the light straight back.
                if (kind > 6.5 && kind < 7.5) {
                    vec3 e = p - vec3(-0.35 - 0.54, 0.08 + 1.475, 8.6 - 0.10);
                    float eye = smoothstep(0.030, 0.012, length(vec2(abs(e.x) - 0.050, e.y))) * step(e.z, 0.02);
                    col += vec3(0.55, 1.0, 0.62) * eye * power.y * 0.010;
                }
            }
            if (kind > 12.5 && kind < 14.5) {
                float bulb = smoothstep(0.135, 0.09, length(vec2(abs(inside.x) - 0.58, inside.y - 0.70))) * step(inside.z, 0.3);
                col += vec3(1.0, 0.95, 0.86) * bulb * power.y * 0.5;
                col += vec3(0.02) * exp(-3.0 * abs(inside.y - 0.4)) * step(inside.z, 0.2) * step(0.0, power.y);
            }
        }
        // Light that hangs in the damp air around the lamp and in front of the car.
        vec3 q = o - LAMP;
        float b = dot(d, q), c = 1.0 / sqrt(max(dot(q, q) - b * b, 0.0) + 0.02);
        col += vec3(1.0, 0.62, 0.30) * power.x * 0.010 * c * (atan((min(hit.x, 30.0) + b) * c) - atan(b * c));
        color = pack_light(max(col, vec3(0.0)));
    }
    """);

let EYE = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D light;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 cones;    // how much light they are used to, are the real eyes on, squint, time
        vec4 rods;     // sensitivity, gain in the brain, grain, colour fades
        vec4 gaze;     // where the eye points, glare on
        vec4 bulbs[3]; // each lamp in view: x, y, strength, size of its halo
        vec4 burns[12]; // tired patches: x and y from the gaze, strength, size
    };

    vec3 unpack(vec4 k) { return k.rgb * k.rgb * exp2((k.a * 255.0 - 128.0) / 8.0); }
    float hash31(vec3 p) {
        p = fract(p * 0.1031);
        p += dot(p, p.zyx + 31.32);
        return fract((p.x + p.y) * p.z);
    }
    // Random numbers spread like a bell curve, about -2 to 2.
    float speck(vec2 cell, float frame) {
        return (hash31(vec3(cell, frame)) + hash31(vec3(cell + 71.0, frame)) + hash31(vec3(cell + 37.0, frame + 9.0)) - 1.5) * 2.0;
    }
    float specks(vec2 p, float frame) {
        vec2 i = floor(p), f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        return mix(mix(speck(i, frame), speck(i + vec2(1.0, 0.0), frame), f.x),
                   mix(speck(i + vec2(0.0, 1.0), frame), speck(i + vec2(1.0, 1.0), frame), f.x), f.y);
    }
    // Rods add light up over about a tenth of a second, so the grain melts from one pattern into the next.
    float grain(vec2 p, float time) {
        float t = time * 17.0, k = fract(t), n = mod(floor(t), 997.0);
        float a = specks(p / 1.7, n) * 0.95 + specks(p / 4.6 + 19.0, n) * 0.40;
        float b = specks(p / 1.7, n + 1.0) * 0.95 + specks(p / 4.6 + 19.0, n + 1.0) * 0.40;
        return mix(a, b, k) / sqrt(k * k + (1.0 - k) * (1.0 - k));
    }
    vec3 show(vec3 c) { return pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2)); }

    void main() {
        vec2 s = (uv - 0.5) * vec2(1.6, 1.0);
        vec2 px = 1.0 / vec2(textureSize(light, 0));
        if (cones.y < 0.5) {
            // The shortcut: the same scene through a camera that only turns its brightness up.
            vec3 sum = vec3(0.0);
            for (int i = 0; i < 4; i++) {
                vec3 c = unpack(texture(light, uv + px * 0.5 * (vec2(float(i & 1), float(i >> 1)) * 2.0 - 1.0)));
                c *= rods.w;
                sum += c / (1.0 + 0.6 * c);
            }
            color = vec4(show(sum * 0.25), 1.0);
            return;
        }

        // In the dark many rods report as one. That catches more light and loses the fine detail.
        float sleepy = smoothstep(0.45, 0.17, cones.x);
        float wide = mix(0.0006, 0.0046, sleepy);
        vec3 sharp = vec3(0.0);
        float seen = 0.0, total = 0.0;
        float turn = 6.2832 * hash31(vec3(gl_FragCoord.xy, 3.0));
        for (int i = 0; i < 13; i++) {
            float r = sqrt(float(i) / 12.0), a = float(i) * 2.39996 + turn * sleepy;
            vec3 c = unpack(texture(light, uv + vec2(cos(a), 1.6 * sin(a)) * r * wide * vec2(1.0, 1.0)));
            // Cones: each one compresses what it gets against the light it is used to.
            vec3 x = max(2.2 * c / cones.x - 0.022, 0.0);
            sharp += x * x / (x * (x + 0.55) + 0.05);
            // Rods: blue-green counts most and red hardly at all.
            float w = exp(-3.0 * r * r);
            seen += w * min(dot(c, vec3(0.02, 0.45, 0.53)), 0.05);
            total += w;
        }
        sharp /= 13.0;
        seen /= total;

        // Glare: bright light scatters inside the eye and lays a veil over everything near it.
        vec3 veil = vec3(0.0);
        for (int i = 0; i < 3; i++) {
            if (bulbs[i].z <= 0.0) continue;
            vec2 q = s - bulbs[i].xy;
            float r2 = dot(q, q), a = atan(q.y, q.x);
            float hair = 0.55 + 0.45 * sin(a * 23.0 + 3.0 * sin(a * 7.0)) * sin(a * 41.0 + 1.0);
            float ring = exp(-pow((sqrt(r2) - 0.15) * 26.0, 2.0));
            vec3 tint = i == 0 ? vec3(1.0, 0.66, 0.36) : vec3(1.0, 0.95, 0.88);
            veil += tint * bulbs[i].z * (0.0016 / (r2 + bulbs[i].w) + 0.0005 * hair / (r2 + 0.006) + (i == 0 ? 0.004 : 0.004 + 0.003 / (r2 + 0.10)));
            veil += vec3(1.0, 0.55, 0.30) * bulbs[i].z * 0.003 * ring;
        }
        // Eyes that were used to the dark are swamped first, and then settle.
        vec3 v = veil * gaze.z / cones.x * (1.0 + 3.0 * cones.z);
        v *= v / (v + 0.8);
        vec3 day = sharp + v * 1.1;
        day = 1.0 - exp(-day * 1.25);
        // Cones that are about to give up lose colour first.
        float grey = dot(day, vec3(0.25, 0.60, 0.15));
        day = mix(vec3(grey), day, mix(1.0, max(smoothstep(0.02, 0.16, grey), smoothstep(0.2, 0.5, cones.x)), rods.w));

        // Patches of the retina that stared at a lamp are used up for a while.
        vec2 q = s - gaze.xy;
        float worn = 0.0, rest = 1.0;
        for (int i = 0; i < 12; i++) {
            vec2 e = q - burns[i].xy;
            float at = burns[i].z * exp(-dot(e, e) / (burns[i].w * burns[i].w));
            worn += at;
            rest *= 1.0 - 0.9 * min(at, 1.0);
        }
        float ghost = 1.0 - rest;

        // Rods: too bright and they are blinded, too dark and only noise is left.
        // The centre of the retina has none. The brain fills the gap with what lies around it, so a
        // faint thing you look straight at melts into its background.
        float centre = 0.80 * exp(-dot(q, q) / 0.0016);
        if (centre > 0.02) {
            float round_it = 0.0;
            for (int i = 0; i < 12; i++) {
                float a = float(i) * 0.5236;
                vec2 at = gaze.xy + vec2(cos(a), sin(a)) * (0.065 + 0.02 * float(i % 2));
                round_it += min(dot(unpack(texture(light, at / vec2(1.6, 1.0) + 0.5)), vec3(0.02, 0.45, 0.53)), 0.05) / 12.0;
            }
            seen = mix(seen, round_it, centre);
        }
        float caught = seen * rods.x * exp(-1.6 * worn);
        float hiss = sqrt(caught * 0.000024 + 5.0e-9) * grain(s * 600.0, cones.w) * rods.z;
        float night = max((caught + hiss) * rods.y, 0.0);
        night = night / (1.0 + night);
        night = pow(night, 1.35) * 0.25 * smoothstep(0.50, 0.20, cones.x);
        // Rods cannot tell colours apart. The brain reads their signal as a slightly blue grey.
        vec3 dark = night * mix(vec3(1.0), vec3(0.84, 0.97, 1.16), rods.w);
        // Moonlight is just enough for the cones to add a hint of colour.
        vec3 c = unpack(texture(light, uv));
        dark *= mix(vec3(1.0), c / max(dot(c, vec3(0.25, 0.60, 0.15)), 1e-6), rods.w < 0.5 ? 0.8 : 0.13);
        // Closed eyes in a dark room do not see black. They see this.
        dark += vec3(0.0052, 0.0052, 0.0066) * (1.0 + 0.16 * rods.z * grain(s * 420.0 + 50.0, cones.w * 0.7)) * (0.35 + 0.65 * sleepy);

        // The afterimage drifts through colours as each kind of cone recovers.
        vec3 hue = mix(vec3(0.20, 0.22, 0.36), mix(vec3(0.46, 0.26, 0.40), vec3(0.44, 0.66, 0.50), smoothstep(0.45, 0.8, ghost)), smoothstep(0.08, 0.40, ghost));
        vec3 after = hue * smoothstep(0.02, 0.9, ghost) * 0.085 * gaze.z;

        vec3 col = day + (dark + after * smoothstep(6.0, 1.0, cones.x)) * (1.0 - day);
        // Lids: a flash makes you squint before you can think about it.
        float lid = abs(s.y + 0.05 * s.x * s.x) - mix(0.75, 0.42, cones.z);
        col *= mix(1.0, smoothstep(0.16, -0.10, lid), step(0.001, cones.z)) ;
        color = vec4(show(col) + (hash31(vec3(gl_FragCoord.xy, 1.0)) - 0.5) / 255.0, 1.0);
    }
    """);

struct Scene { job: float4, power: float4, car: float4 }
struct Look { cones: float4, rods: float4, gaze: float4, bulbs: float4[3], burns: float4[12] }

// One night, over and over: the lamp goes out at 4 seconds, a car comes round the bend at 16.5
// and the lamp comes back on at 29.
let NIGHT = 32.0;
let OUT = 4.0;
let CAR = 16.5;
let BACK = 29.0;
let SPEED = 12.6;       // of the car, in metres per second
let BURNS = 12;

struct Eye {
    cones: f64 = 0.5,   // the brightness the cones are used to
    pigment: f64 = 0.27,   // how much light-catching pigment the rods have ready, 0 to 1
    gain: f64 = 60,     // how far the brain turns up what the rods send
    squint: f64 = 0,
    pupil: f64 = 3,
    x: f64 = 0, y: f64 = 0,
}
struct Burn { x: f64 = 0, y: f64 = 0, power: f64 = 0 }
struct Field { lamp: f64 = 0, beams: f64 = 0, z: f64 = 0, light: f64 = 0 }

var lane_shader = gfx::Pipeline { 0 };
var eye_shader = gfx::Pipeline { 0 };
var scene_picture = gfx::Texture { 0 };
var exact = gfx::Sampler { 0 };
var built = false;
var eye = Eye {};
var burns: Burn[12] = [Burn {}; 12];
var next_burn = 0;
var burn_wait = 0.0;
var clock = -1.0;
var last_light = 0.0;
var light_since = 0.0;

fn lane_at(z: f64) -> f64 { 1.9 + sin(z * 0.09) }
fn soft(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

// Where a point in the lane lands on the screen, with the same camera as the shader.
fn seen_at(x: f64, y: f64, z: f64) -> f64[2] {
    let depth = max(z - 0.05 * (y - 1.55) - 0.015 * x, 0.05);
    return [1.05 * (x + 0.015 * z) / depth, -1.05 * (y - 1.55 + 0.05 * z) / depth];
}

// How much light there is at one moment. `pick` holds one light on: 1 lamp, 2 dark, 3 headlights.
fn field_at(t: f64, pick: f64) -> Field {
    var f = Field {};
    let now = t % NIGHT;
    if pick == 0 {
        f.lamp = if now < OUT || now >= BACK { 1.0 } else { 0.0 };
        f.z = 62.0 - SPEED * (now - CAR);
        // Its glow reaches the trees before the car does.
        f.beams = if f.z > 0.6 { soft(CAR - 0.7, CAR + 0.5, now) } else { 0.0 };
    } else {
        f.lamp = if pick == 1 { 1.0 } else { 0.0 };
        f.z = 15.0;
        f.beams = if pick == 3 { 1.0 } else { 0.0 };
    }
    f.light = 0.003 + 0.55 * f.lamp + f.beams * 2500.0 / (f.z * f.z + 250.0) * soft(0.2, 3.0, f.z);
    return f;
}

// Eyes never hold still. They jump, rest and jump again.
let LOOKS = [
    [0.0, -0.22, 0.02], [1.7, -0.30, 0.20], [2.9, -0.62, 0.10], [4.4, -0.15, 0.05], [6.2, 0.30, -0.02],
    [8.2, -0.45, 0.10], [10.0, 0.16, 0.00], [12.2, -0.035, 0.015], [14.4, 0.14, 0.12], [16.7, 0.03, -0.01],
    [18.6, 0.18, 0.02], [20.0, 0.34, 0.06], [21.6, 0.05, 0.05], [23.6, -0.30, 0.02], [25.6, 0.20, 0.08], [29.2, -0.24, 0.02],
];
fn glance(t: f64, axis: i64) -> f64 {
    let now = t % NIGHT;
    var value = LOOKS[0][axis];
    for i in 1..16 { value += (LOOKS[i][axis] - LOOKS[i - 1][axis]) * soft(0.0, 0.09, now - LOOKS[i][0]); }
    // Something bright and moving pulls the eye along with it.
    let car = 62.0 - SPEED * (now - CAR);
    if now > CAR + 0.3 && car > 5.0 {
        let at = seen_at(lane_at(car), 0.70, car);
        value += (at[axis - 1] + 0.012 - value) * soft(CAR + 0.3, CAR + 0.4, now);
    }
    // A little drift between jumps.
    return value + 0.004 * sin(t * (1.7 + axis)) + 0.003 * sin(t * 2.9 + axis);
}

// The share of a change that is done after a moment, at so many times a second.
fn settle(dt: f64, rate: f64) -> f64 { 1.0 - exp(-dt * rate) }

// How strong each effect is follows measurements where there are some. Ferwerda and others (1996)
// collected how sharpness, colour and sensitivity change with light. Spencer and others (1995)
// describe glare, and Kellnhofer and others (2015) the noise we see close to the limit of sight.

// Move the eye forward by a moment. Everything it does follows from the light that reaches it.
fn adapt(f: Field, dt: f64, pace: f64) {
    // The pupil and the nerves are quick. They cover the first part of the change.
    let used_to = clamp(f.light, 0.16, 9.0);
    let quick = if used_to > eye.cones { 1.9 } else { 3.0 * pace };
    eye.cones *= exp((log(used_to) - log(eye.cones)) * settle(dt, quick));
    let narrowing = if f.light > 0.05 { 5.0 } else { 0.9 * pace };
    eye.pupil += (clamp(3.6 - 1.5 * log10(max(f.light, 0.001)), 2.0, 7.2) - eye.pupil) * settle(dt, narrowing);
    // The pigment is slow. Bright light bleaches it at once, and only time brings it back.
    eye.pigment += ((1.0 - eye.pigment) * 0.20 * pace - eye.pigment * 1.1 * max(f.light - 0.02, 0.0)) * dt;
    eye.pigment = clamp(eye.pigment, 0.0, 1.0);
    // With little to go on, the brain turns the signal up, and the noise with it.
    let wanted = 0.62 / (0.0012 * sensitivity() + 0.00045);
    let turning = if wanted > eye.gain { 0.9 } else { 1.6 };
    eye.gain += (wanted - eye.gain) * settle(dt, turning);
    let shock = clamp(log(f.light / eye.cones) * 0.45, 0.0, 1.0);
    let reflex = if shock > eye.squint { 14.0 } else { 2.2 };
    eye.squint += (shock - eye.squint) * settle(dt, reflex);
    // Bright lamps burn a patch, where the eye was pointing at the time.
    for i in BURNS { burns[i].power *= exp(-dt * 0.33 * pace); }
    burn_wait -= dt;
    if burn_wait <= 0 {
        burn_wait = 0.16;
        if f.beams > 0.5 && f.z > 6.0 && f.z < 40.0 {
            for side in 2 { stamp(lane_at(f.z) + (side - 0.5) * 1.16, 0.70, f.z, clamp(14.0 / f.z, 0.0, 1.0)); }
        } else if f.lamp > 0.5 {
            stamp(-1.06, 1.93, 3.72, 0.55);
        }
    }
}
// Every tenth of pigment that is missing costs a lot more than a tenth of the sensitivity.
fn sensitivity() -> f64 { exp(-4.6 * (1.0 - eye.pigment)) }
fn stamp(x: f64, y: f64, z: f64, power: f64) {
    let at = seen_at(x, y, z);
    // A patch that is already tired only gets more tired.
    for i in BURNS {
        if burns[i].power > 0.05 && hypot(burns[i].x - at[0] + eye.x, burns[i].y - at[1] + eye.y) < 0.022 {
            burns[i].power = max(burns[i].power, power);
            return;
        }
    }
    // Otherwise it takes the place of the faintest one.
    var weakest = 0;
    for i in BURNS { if burns[i].power < burns[weakest].power { weakest = i; } }
    if burns[weakest].power < power { burns[weakest] = Burn { at[0] - eye.x, at[1] - eye.y, power }; }
}

fn on(name: const u8[:]) -> f64 { if toggle(name) { 1.0 } else { 0.0 } }

export "eyes-at-night" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    let pick = number_control("light", 0.0);
    let pace = number_control("pace", 1.0);

    // Catch up in small steps. After a jump on the timeline, live through this night from its start.
    if clock < 0 || time < clock || time - clock > 0.6 {
        clock = if pick == 0 { floor(time / NIGHT) * NIGHT } else { max(time - 14.0, 0.0) };
        eye = Eye {};
        for i in BURNS { burns[i] = Burn {}; }
        burn_wait = 0.0;
    }
    while clock < time - 0.0001 {
        let moment = min(time - clock, 1.0 / 60.0);
        clock += moment;
        eye.x = if hover && time - clock < 0.5 { (px / 160.0 - 0.5) * 1.6 } else { glance(clock, 1) };
        eye.y = if hover && time - clock < 0.5 { py / 100.0 - 0.5 } else { glance(clock, 2) };
        adapt(field_at(clock, pick), moment, pace);
    }
    if hover { eye.x = (px / 160.0 - 0.5) * 1.6; eye.y = py / 100.0 - 0.5; }
    let f = field_at(time, pick);

    let along = 0.09 * cos(f.z * 0.09);
    let size = sqrt(1.0 + along * along);
    var scene = Scene {
        float4 { 0.0, time as f32, 0.0, 0.0 },
        float4 { f.lamp as f32, (260.0 * f.beams) as f32, 1.0, 0.0 },
        float4 { lane_at(f.z) as f32, f.z as f32, (-along / size) as f32, (-1.0 / size) as f32 },
    };
    if !built {
        lane_shader = screen_shader(LANE);
        eye_shader = screen_shader(EYE);
        scene_picture = gfx::texture2d(960, 600, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        exact = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
        // The field stands still, so its shapes and the shadows of the moon and the lamp are kept.
        keep_pass(lane_shader, 0, scene);
        scene.job.x = 1.0;
        keep_pass(lane_shader, 1, scene);
        built = true;
    }

    // First the light itself.
    scene.job.x = 2.0;
    var pass = gfx::PassDesc { .. };
    pass.color[0] = scene_picture;
    gfx::begin_pass(pass);
    gfx::bind(lane_shader);
    gfx::bind_texture(gfx::FRAGMENT, 0, kept.places, kept.exact);
    gfx::bind_texture(gfx::FRAGMENT, 1, kept.lights, kept.exact);
    gfx::uniforms(gfx::FRAGMENT, 0, scene);
    gfx::draw(3);
    gfx::end_pass();

    // Then what the eye makes of it.
    let real = toggle("eyes");
    var look = Look {
        float4 { eye.cones as f32, if real { 1.0 } else { 0.0 }, (eye.squint * 0.75) as f32, (time % 60.0) as f32 },
        float4 { sensitivity() as f32, eye.gain as f32, on("grain") as f32, on("grey") as f32 },
        float4 { eye.x as f32, eye.y as f32, on("glare") as f32, 0.0 },
        [float4 { 0.0, 0.0, 0.0, 0.01 }; 3],
        [float4 { 0.0, 0.0, 0.0, 0.03 }; 12],
    };
    if !real { look.rods.w = (if f.lamp > 0.5 { 1.0 } else if f.beams > 0.0 { 0.6 } else { 3.0 }) as f32; }
    let lantern = seen_at(-1.06, 1.93, 3.72);
    look.bulbs[0] = float4 { lantern[0] as f32, lantern[1] as f32, (0.75 * f.lamp) as f32, 0.0016 };
    if f.beams > 0 && f.z > 0.8 {
        for side in 2 {
            let at = seen_at(lane_at(f.z) + (side - 0.5) * 1.16, 0.70, f.z);
            // The bend hides the car until it comes through the trees.
            look.bulbs[side + 1] = float4 { at[0] as f32, at[1] as f32, (f.light * 0.8 * f.beams) as f32, (0.0008 + 0.02 / (f.z + 1.0)) as f32 };
        }
    }
    for i in BURNS {
        look.burns[i] = float4 { burns[i].x as f32, burns[i].y as f32, (burns[i].power * on("glare")) as f32, (0.030 + 0.020 * burns[i].power) as f32 };
    }
    smooth_begin();
    gfx::bind(eye_shader);
    gfx::bind_texture(gfx::FRAGMENT, 0, scene_picture, exact);
    gfx::uniforms(gfx::FRAGMENT, 0, look);
    gfx::draw(3);
    smooth_end();

    if real && toggle("spot") {
        opacity(0.45);
        ring_w(80.0 + eye.x * 100.0, 50.0 + eye.y * 100.0, 2.2, "#dfe6f5", 0.35);
        opacity(1.0);
    }
    if toggle("meter") { meter(); }
}

// What the eye is up to: the size of the pupil, and how ready the cones and the rods are.
fn meter() {
    opacity(0.72);
    round_rect(4.0, 80.0, 50.0, 16.0, 2.0, "#0b0d18");
    opacity(1.0);
    ell(12.0, 88.0, 5.6, 5.6, "#7d93a8");
    ell(12.0, 88.0, eye.pupil * 0.66, eye.pupil * 0.66, "#05060a");
    label("Cones", 21.0, 82.6, WHITE, 3.6);
    label("Rods", 21.0, 89.6, WHITE, 3.6);
    let cones = clamp(1.0 - log(eye.cones / 0.16) / log(56.0), 0.0, 1.0);
    round_rect(34.0, 83.4, 17.0, 2.4, 1.2, "#333a4d");
    round_rect(34.0, 90.4, 17.0, 2.4, 1.2, "#333a4d");
    round_rect(34.0, 83.4, 2.4 + 14.6 * cones, 2.4, 1.2, GOLD);
    round_rect(34.0, 90.4, 2.4 + 14.6 * eye.pigment, 2.4, 1.2, "#9fc4ff");
}
