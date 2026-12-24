namespace warm_cool_light_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A white-walled alley. White paint takes on the colour of whatever light reaches it, so the
// sun, the sky and the light bouncing off the ground can each be seen on their own.
let ALLEY = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D places;
    layout(set = 2, binding = 1) uniform sampler2D lights;
    layout(set = 2, binding = 2) uniform sampler2D bounced;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 sun;     // direction, time
        vec4 knobs;   // warm sun, cool shadows, bounce, which pass this is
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

    // A cat sits at the edge of the light.
    vec2 cat(vec3 p) {
        p -= vec3(0.74, 0.0, -1.35);
        p.xz = turn(0.75) * p.xz;
        float far = length(p - vec3(0.0, 0.3, 0.0));
        if (far > 0.85) return vec2(far - 0.5, 8.0);
        float d = blend(egg(p - vec3(0.0, 0.16, 0.05), vec3(0.155, 0.17, 0.18)), limb(p, vec3(0.0, 0.2, 0.03), vec3(0.0, 0.38, -0.05), 0.13, 0.075), 0.08);
        vec3 m = vec3(abs(p.x), p.yz);
        d = blend(d, limb(m, vec3(0.045, 0.28, -0.09), vec3(0.05, 0.03, -0.13), 0.045, 0.034), 0.04);
        vec3 h = m - vec3(0.0, 0.5, -0.09);
        float head = egg(h, vec3(0.115, 0.1, 0.1));
        head = blend(head, egg(h - vec3(0.025, -0.035, -0.08), vec3(0.04, 0.03, 0.035)), 0.03);
        head = blend(head, limb(h, vec3(0.062, 0.06, 0.0), vec3(0.085, 0.145, 0.005), 0.045, 0.005), 0.02);
        d = blend(d, head, 0.05);
        d = blend(d, limb(p, vec3(0.1, 0.05, 0.15), vec3(0.28, 0.04, -0.02), 0.045, 0.04), 0.04);
        d = blend(d, limb(p, vec3(0.28, 0.04, -0.02), vec3(0.24, 0.04, -0.22), 0.04, 0.028), 0.03);
        float kind = 8.0;
        if (h.y < -0.02 && h.z < -0.07 && h.y > -0.09 || p.y < 0.075 && p.z < -0.06 || length(p.xy - vec2(0.0, 0.3)) < 0.075 && p.z < -0.08) kind = 8.5;
        if (length(h - vec3(0.042, 0.012, -0.094)) < 0.02) kind = 9.0;
        return vec2(d, kind);
    }

    // One flower pot with a leafy ball in it. kind 5 is clay, 6 leaves.
    vec2 pot(vec3 p, float size, float leaves) {
        p /= size;
        float r = 0.17 + 0.09 * clamp(p.y / 0.36, 0.0, 1.0);
        float d = max(abs(p.y - 0.18) - 0.18, length(p.xz) - r) * 0.9;
        d = min(d, can(p - vec3(0.0, 0.36, 0.0), 0.285, 0.035, 0.015));
        vec3 q = p - vec3(0.0, 0.36 + leaves * 0.75, 0.0);
        float bush = length(q) - leaves;
        if (bush < 0.3) bush += smoothstep(0.3, 0.0, bush) * (0.055 * sin(q.x * 17.0) * sin(q.y * 19.0) * sin(q.z * 18.0) + 0.035 * sin(q.x * 31.0 + 1.0) * sin(q.y * 29.0) * sin(q.z * 33.0));
        bush *= 0.6;
        return bush < d ? vec2(bush * size, 6.0) : vec2(d * size, 5.0);
    }

    // What is nearest: 1 paving, 2 white plaster, 3 blue wood, 4 roof tile, 5 clay, 6 leaves,
    // 7 pink flowers, 8 and 8.5 cat, 9 dark things, 10 to 12 washing.
    vec2 scene(vec3 p) {
        // The alley climbs in steps behind the cat.
        float climb = clamp(floor((p.z - 0.6) / 0.6) + 1.0, 0.0, 9.0) * 0.16;
        float edge = p.z < 0.6 ? 0.6 - p.z : 0.6 - mod(p.z - 0.6, 0.6);
        // The next step up is a corner: its front is `edge` away and its top is one step higher.
        vec2 corner = vec2(climb < 1.43 ? edge : 9.0, p.y - climb - 0.16);
        float d = min(p.y - climb, length(max(corner, 0.0)) + min(max(corner.x, corner.y), 0.0));
        vec2 hit = vec2(d, 1.0);

        // Walls on both sides, with a wobble because they were plastered by hand.
        float wave = 0.03 * sin(p.y * 1.7 + p.z) + 0.02 * sin(p.z * 2.3 + p.y * 2.0);
        float left = p.x + 1.75 + wave;
        float right = 1.75 - p.x + wave;
        // Openings: a door and window on the left, a door on the right.
        left = max(left, -box(p - vec3(-1.8, 0.95, 0.0), vec3(0.22, 1.0, 0.44), 0.05));
        left = max(left, -box(p - vec3(-1.8, 2.75, 0.1), vec3(0.2, 0.48, 0.36), 0.03));
        right = max(right, -box(p - vec3(1.8, 1.25, 1.35), vec3(0.22, 0.98, 0.42), 0.04));
        right = max(right, -box(p - vec3(1.8, 3.0, -0.35), vec3(0.2, 0.5, 0.38), 0.03));
        left = max(left, p.y - 4.3);
        right = max(right, p.y - 4.9 + 0.9 * step(2.6, p.z));
        d = min(left, right);
        // The arch.
        vec3 q = p - vec3(0.0, 2.55, 3.6);
        float arch = box(q - vec3(0.0, 0.75, 0.0), vec3(2.2, 1.45, 0.42), 0.04);
        arch = max(arch, -max(min(length(q.xy) - 1.12, max(abs(q.x) - 1.12, q.y)), abs(q.z) - 1.0));
        d = min(d, arch);
        // A house closes the view.
        d = min(d, box(p - vec3(1.5, 3.0, 8.4), vec3(2.6, 3.0, 0.6), 0.05));
        d = min(d, can(p - vec3(-1.2, 3.8, 10.5), 1.3, 3.2, 0.05));
        // A plaster bench and window sills.
        d = min(d, box(p - vec3(1.55, 0.2, -1.05), vec3(0.3, 0.22, 0.75), 0.06));
        d = min(d, box(p - vec3(-1.72, 2.24, 0.1), vec3(0.14, 0.04, 0.44), 0.02));
        if (d < hit.x) hit = vec2(d, 2.0);

        // Doors and shutters.
        d = box(p - vec3(-1.93, 0.95, 0.0), vec3(0.05, 1.0, 0.45), 0.01);
        d = min(d, box(p - vec3(1.93, 1.25, 1.35), vec3(0.05, 1.0, 0.45), 0.01));
        d = min(d, box(p - vec3(-1.70, 2.75, 0.68), vec3(0.03, 0.48, 0.2), 0.01));
        d = min(d, box(p - vec3(-1.70, 2.75, -0.48), vec3(0.03, 0.48, 0.2), 0.01));
        d = min(d, box(p - vec3(1.70, 3.0, 0.24), vec3(0.03, 0.5, 0.2), 0.01));
        d = min(d, box(p - vec3(1.70, 3.0, -0.94), vec3(0.03, 0.5, 0.2), 0.01));
        d = min(d, box(p - vec3(0.4, 1.9, 7.78), vec3(0.4, 0.75, 0.04), 0.01));
        // The dome.
        d = min(d, length(p - vec3(-1.2, 7.0, 10.5)) - 1.25);
        if (d < hit.x) hit = vec2(d, 3.0);

        // Tiles along the top of the left wall and the arch.
        q = p - vec3(-1.78, 4.34, 0.0);
        d = box(q, vec3(0.28, 0.05, 6.0), 0.02) - 0.03 * abs(sin(p.z * 14.0));
        q = p - vec3(0.0, 4.78, 3.6);
        d = min(d, box(q, vec3(2.2, 0.05, 0.55), 0.02) - 0.03 * abs(sin(p.x * 14.0)));
        if (d < hit.x) hit = vec2(d * 0.7, 4.0);

        // Pots.
        vec2 c = pot(p - vec3(-1.4, 0.0, -1.0), 1.0, 0.30);
        if (c.x < hit.x) hit = c;
        c = pot(p - vec3(-1.45, 0.0, -1.65), 0.7, 0.22);
        if (c.x < hit.x) hit = c;
        c = pot(p - vec3(1.42, 0.42, -1.45), 0.6, 0.28);
        if (c.x < hit.x) hit = c;
        c = pot(p - vec3(1.35, 0.32, 1.95), 0.8, 0.3);
        if (c.x < hit.x) hit = c;

        // Pink flowers pour over the left wall.
        q = p - vec3(-1.5, 3.55, 1.35);
        d = egg(q, vec3(0.42, 0.85, 0.75));
        d = blend(d, egg(q - vec3(0.12, 0.65, -0.75), vec3(0.42, 0.4, 0.8)), 0.3);
        d = blend(d, egg(q - vec3(-0.02, -0.85, 0.15), vec3(0.24, 0.6, 0.35)), 0.3);
        if (d < 0.25) d += 0.10 * sin(q.x * 14.0 + 1.0) * sin(q.y * 13.0) * sin(q.z * 15.0) + 0.05 * sin(q.x * 27.0) * sin(q.y * 29.0) * sin(q.z * 31.0);
        d *= 0.55;
        if (d < hit.x) hit = vec2(d, 7.0);

        // Washing on a line across the alley.
        if (abs(p.z - 2.3) < 0.7) {
            float sag = 3.72 + 0.07 * p.x * p.x;
            d = length(vec2(p.y - sag, p.z - 2.3)) - 0.012;
            if (d < hit.x) hit = vec2(d, 9.0);
            for (int i = 0; i < 3; i++) {
                float x = -0.72 + 0.72 * float(i);
                float tall = i == 1 ? 0.36 : 0.27;
                float drop = sag - p.y;
                float blow = 0.12 * drop * sin(float(i) * 1.7 + p.x * 2.0) + 0.03 * sin(p.x * 16.0);
                d = box(vec3(p.x - x, p.y - sag + tall, p.z - 2.3 - blow), vec3(0.27, tall, 0.012), 0.008) * 0.7;
                if (d < hit.x) hit = vec2(d, 10.0 + float(i));
            }
        } else hit.x = min(hit.x, abs(p.z - 2.3) - 0.4);

        c = cat(p);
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

    // Bounce: ask whether the ground below and the wall opposite are in the sun, and borrow
    // their colour. Three short looks are enough for a soft glow.
    vec3 bounce(vec3 p, vec3 n) {
        vec3 borrowed = vec3(0.0);
        vec3 spots[3] = vec3[3](vec3(p.x * 0.4, 0.04, p.z - 0.3), vec3(1.65, clamp(p.y, 0.5, 3.0), p.z - 0.2), vec3(-0.3, 0.04, p.z + 0.4));
        spots[0].y += clamp(floor((spots[0].z - 0.6) / 0.6) + 1.0, 0.0, 9.0) * 0.16;
        spots[2].y += clamp(floor((spots[2].z - 0.6) / 0.6) + 1.0, 0.0, 9.0) * 0.16;
        for (int i = 0; i < 3; i++) {
            vec3 way = spots[i] - p;
            vec3 from = i == 1 ? vec3(-1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
            vec3 tint = i == 1 ? vec3(0.86, 0.80, 0.72) : vec3(0.72, 0.42, 0.24);
            float sunny = max(dot(from, sun.xyz), 0.0) * shadow(spots[i] + from * 0.03, sun.xyz, 9.0, 5.0);
            float meets = max(dot(n, normalize(way)) * 0.7 + 0.3, 0.0);
            borrowed += tint * sunny * meets / (1.0 + 0.55 * dot(way, way));
        }
        return borrowed;
    }

    vec3 paint_of(float kind, vec3 p) {
        if (kind < 1.5) {
            // Rounded paving stones with pale joints.
            vec2 q = p.xz * 2.1;
            float row = floor(q.y);
            q.x += 0.5 * mod(row, 2.0) + 0.2 * sin(row * 3.0);
            vec2 f = abs(fract(q) - 0.5);
            float joint = smoothstep(0.40, 0.46, max(f.x, f.y) + 0.05 * vnoise(p.xz * 14.0));
            vec3 stone = vec3(0.50, 0.37, 0.26) * (0.7 + 0.5 * hash21(floor(q))) * (0.8 + 0.4 * fbm(p.xz * 6.0));
            return mix(stone, vec3(0.62, 0.55, 0.46), joint);
        }
        if (kind < 2.5) {
            float stain = fbm(p.zy * 1.3 + p.x);
            vec3 white = vec3(0.86, 0.84, 0.80) * (0.88 + 0.22 * stain);
            return white;
        }
        if (kind < 3.5) return vec3(0.045, 0.20, 0.42) * (0.75 + 0.5 * vnoise(vec2((p.x + p.z) * 40.0, p.y * 2.0))) * (0.7 + 0.3 * smoothstep(0.03, 0.08, abs(fract((p.z + p.x) * 4.5) - 0.5)));
        if (kind < 4.5) return vec3(0.62, 0.22, 0.10) * (0.7 + 0.5 * vnoise(p.xz * 5.0));
        if (kind < 5.5) return vec3(0.66, 0.27, 0.13) * (0.8 + 0.4 * fbm(p.xy * 9.0 + p.z));
        if (kind < 6.5) return mix(vec3(0.05, 0.13, 0.03), vec3(0.18, 0.30, 0.07), vnoise(p.xy * 16.0 + p.z * 13.0));
        if (kind < 7.5) return mix(vec3(0.72, 0.05, 0.26), vec3(0.08, 0.17, 0.04), smoothstep(0.55, 0.72, vnoise(p.zy * 9.0 + p.x * 6.0)));
        if (kind < 8.2) return mix(vec3(0.70, 0.32, 0.10), vec3(0.42, 0.16, 0.05), smoothstep(0.2, 0.7, sin(p.y * 44.0 + 3.0 * sin(p.x * 9.0))));
        if (kind < 8.8) return vec3(0.85, 0.78, 0.68);
        if (kind < 9.5) return vec3(0.03);
        if (kind < 10.5) return vec3(0.82, 0.80, 0.74);
        if (kind < 11.5) return vec3(0.82, 0.42, 0.10);
        return mix(vec3(0.80, 0.78, 0.72), vec3(0.10, 0.25, 0.48), step(0.5, fract(p.y * 7.0)));
    }

    void main() {
        // Rays are aimed through the middle of a stored pixel, so every pass agrees on them.
        vec2 at = (floor(uv * vec2(960.0, 601.0)) + 0.5) / vec2(960.0, 601.0);
        vec3 o = vec3(-0.12, 1.35, -5.2);
        vec2 s = (at - 0.5) * vec2(1.6, -1.0);
        vec3 d = normalize(vec3(s.x + 0.02, s.y + 0.09, 1.14));

        // Same brightness, different colour: that is the whole trick.
        vec3 sun_col = mix(vec3(0.76), vec3(1.0, 0.72, 0.42), knobs.x) * 5.2;
        vec3 sky_col = mix(vec3(0.47), vec3(0.23, 0.46, 0.98), knobs.y) * 0.8;

        if (knobs.w < 0.5) {
            vec2 met = march(o, d, 22.0);
            vec3 q = o + d * met.x;
            color = keep_place(met.x, 22.0, met.y, met.y > 0.5 ? corners(q, facing(q, 0.003)) : 1.0);
            return;
        }
        vec4 hit = kept_place(at, 22.0);
        vec3 p = o + d * hit.x;
        if (knobs.w < 1.5) {
            vec3 m = facing(p, 0.003);
            float lit = 0.0;
            if (hit.y > 0.5 && dot(m, sun.xyz) > 0.0) lit = shadow(p + m * 0.02, sun.xyz, 9.0, 26.0);
            // Petals and cloth in their own shade: ask from their far side instead.
            else if (hit.y > 5.5 && hit.y < 7.5 || hit.y > 9.5) lit = shadow(p + sun.xyz * 0.35, sun.xyz, 8.0, 12.0);
            color = keep_light(m, lit);
            return;
        }
        if (knobs.w < 2.5) {
            color = vec4(bounce(p, facing(p, 0.01)), 1.0);
            return;
        }
        vec4 light_here = kept_light(at);
        vec3 col = mix(mix(vec3(0.62), vec3(0.52, 0.72, 0.92), knobs.y), mix(vec3(0.42), vec3(0.12, 0.33, 0.75), knobs.y), clamp(d.y * 1.7, 0.0, 1.0));
        if (hit.y > 0.5) {
            vec3 n = light_here.xyz;
            vec3 paint = paint_of(hit.y, p);
            if (hit.y < 2.5) {
                // Trowel marks and worn stone.
                vec2 a = hit.y < 1.5 ? p.xz * 5.0 : abs(n.x) > 0.6 ? p.zy * 2.5 : p.xy * 2.5;
                float b = fbm(a);
                vec2 tilt = vec2(fbm(a + vec2(0.06, 0.0)), fbm(a + vec2(0.0, 0.06))) - b;
                n = normalize(n + (hit.y < 1.5 ? vec3(-tilt.x, 0.0, -tilt.y) : abs(n.x) > 0.6 ? vec3(0.0, -tilt.y, -tilt.x) : vec3(-tilt, 0.0)) * 1.6);
            }
            float open = light_here.w;
            float direct = max(dot(n, sun.xyz), 0.0) * open;
            float ao = hit.z;
            vec3 lit = paint * sun_col * direct;

            // The sky is a huge soft blue lamp overhead. Deep in the alley less of it is visible.
            float above = clamp(0.35 + p.y * 0.17, 0.0, 1.0);
            lit += paint * sky_col * (0.55 + 0.45 * n.y) * above * (0.25 + 0.75 * ao);

            lit += paint * sun_col * textureLod(bounced, uv, 0.0).rgb * 0.25 * knobs.z * (0.4 + 0.6 * ao);

            if (hit.y > 2.5 && hit.y < 3.5 || hit.y > 4.5 && hit.y < 5.5) {
                lit += sun_col * 0.06 * shine(n, -d, sun.xyz, 0.45) * open;
                lit += sky_col * 0.12 * pow(1.0 - max(dot(n, -d), 0.0), 4.0) * ao;
            }
            // Petals, leaves and cloth glow when the sun is behind them.
            if (hit.y > 5.5 && hit.y < 7.5 || hit.y > 9.5) lit += paint * sun_col * 0.22 * max(-dot(n, sun.xyz) + 0.2, 0.0) * open;
            col = mix(lit, mix(vec3(0.5), vec3(0.50, 0.62, 0.82), knobs.y), 1.0 - exp(-0.012 * hit.x));
        }
        col = film(col * 0.66);
        col *= 1.0 - 0.28 * dot(s, s);
        color = vec4(col + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { sun: float4, knobs: float4 }

var effect = gfx::Pipeline { 0 };
var bounced = gfx::Texture { 0 };
var soft = gfx::Sampler { 0 };
var built = false;
var swing = 0.0;
var kept_swing = 99.0;
var kept_height = 99.0;

export "warm-cool-light" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    // The sun drifts along the alley by itself. Pointing left or right moves it.
    let aim = if hover { (px / 160.0 - 0.5) * 1.5 } else { 0.25 * sin(time * 0.16) };
    if dt == 0.0 { swing = aim; }
    swing += (aim - swing) * min(1.0, dt * 6.0);
    let height = number_control("height", 47.0) * PI / 180.0;
    let around = -0.62 + swing;
    var numbers = Numbers {
        float4 { (cos(height) * sin(around)) as f32, sin(height) as f32, (-cos(height) * cos(around)) as f32, time as f32 },
        float4 {
            number_control("warm", 1.0) as f32,
            number_control("cool", 1.0) as f32,
            number_control("bounce", 1.0) as f32,
            0.0,
        },
    };
    if !built {
        effect = screen_shader(ALLEY);
        bounced = gfx::texture2d(240, 150, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        soft = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        // The alley stands still, so its shapes are worked out once.
        keep_pass(effect, 0, numbers, 3);
        built = true;
    }
    // Shadows and bounced light only change when the sun has moved.
    if abs(swing - kept_swing) > 0.003 || height != kept_height {
        kept_swing = swing;
        kept_height = height;
        numbers.knobs.w = 1.0;
        keep_pass(effect, 1, numbers, 3);
        numbers.knobs.w = 2.0;
        var pass = gfx::PassDesc { .. };
        pass.color[0] = bounced;
        gfx::begin_pass(pass);
        gfx::bind(effect);
        gfx::bind_texture(gfx::FRAGMENT, 0, kept.places, kept.exact);
        gfx::bind_texture(gfx::FRAGMENT, 1, kept.lights, kept.exact);
        gfx::bind_texture(gfx::FRAGMENT, 2, kept.lights, kept.exact);
        gfx::uniforms(gfx::FRAGMENT, 0, numbers);
        gfx::draw(3);
        gfx::end_pass();
    }
    numbers.knobs.w = 3.0;
    smooth_begin();
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, kept.places, kept.exact);
    gfx::bind_texture(gfx::FRAGMENT, 1, kept.lights, kept.exact);
    gfx::bind_texture(gfx::FRAGMENT, 2, bounced, soft);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    smooth_end();
}
