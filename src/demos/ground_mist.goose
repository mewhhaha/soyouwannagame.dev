namespace ground_mist_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A valley at sunrise. The fog is a layer with a height, so hills and rooftops stand out of it.
let VALLEY = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D places;
    layout(set = 2, binding = 1) uniform sampler2D lights;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 sun;     // direction, time
        vec4 knobs;   // fog top, density, sunlight in the fog, even fog
        vec4 job;     // which pass this is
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

    float land(vec2 p) {
        float hills = 2.6 * vnoise(p * 0.105 + vec2(3.7, 1.2)) + 0.9 * vnoise(p * 0.29 + 5.0) + 0.22 * vnoise(p * 0.9);
        // A valley runs away from us, with mountains at the far end.
        float valley = smoothstep(1.0, 9.0, abs(p.x - 1.6 * sin(p.y * 0.12)));
        float h = -1.5 + hills * (0.18 + 0.82 * valley);
        h += 6.5 * smoothstep(26.0, 48.0, p.y) * (0.35 + vnoise(p * 0.13 + 9.0));
        // The knoll the tower stands on.
        vec2 k = p - vec2(2.6, 14.5);
        return max(h, 1.15 - 0.16 * dot(k, k) + 0.12 * vnoise(p * 2.0));
    }

    // The traveller, seen from behind: coat, scarf, pack, hat and a lantern.
    vec2 traveller(vec3 p) {
        p -= vec3(-0.95, 0.86, 3.1);
        p.xz = turn(-0.25) * p.xz;
        float far = length(p - vec3(0.0, 0.4, 0.0));
        if (far > 1.0) return vec2(far - 0.65, 5.0);
        float blow = 0.05 * sin(sun.w * 2.0 + p.y * 6.0);
        // The coat hangs from the shoulders and flares in the wind.
        float k = clamp((0.62 - p.y) / 0.45, 0.0, 1.0);
        vec3 c = vec3(p.x - blow * k * k, p.yz);
        float ripple = 0.012 * k * sin(atan(c.z, c.x) * 9.0);
        float coat = max(length(c.xz * vec2(1.0, 1.35)) - mix(0.105, 0.215, k * k) - ripple, max(c.y - 0.64, 0.14 - c.y)) * 0.7;
        coat = blend(coat, limb(vec3(abs(p.x), p.yz), vec3(0.03, 0.61, 0.0), vec3(0.125, 0.55, 0.0), 0.055, 0.05), 0.06);
        coat = blend(coat, limb(p, vec3(0.13, 0.55, 0.0), vec3(0.23, 0.38, 0.05), 0.05, 0.036), 0.03);
        coat = blend(coat, limb(p, vec3(0.23, 0.38, 0.05), vec3(0.31, 0.46, 0.14), 0.036, 0.03), 0.02);
        vec2 hit = vec2(coat, 5.0);
        vec3 m = vec3(abs(p.x) - 0.065, p.yz);
        float d = limb(m, vec3(0.0, 0.2, 0.0), vec3(0.0, 0.02, 0.0), 0.05, 0.045);
        d = min(d, box(m - vec3(0.0, 0.02, 0.03), vec3(0.045, 0.035, 0.085), 0.03));
        // Pack with a rolled blanket.
        d = min(d, box(p - vec3(0.0, 0.46, -0.15), vec3(0.105, 0.125, 0.06), 0.035));
        if (d < hit.x) hit = vec2(d, 6.0);
        d = limb(p, vec3(-0.12, 0.615, -0.15), vec3(0.12, 0.615, -0.15), 0.043, 0.043);
        if (d < hit.x) hit = vec2(d, 7.0);
        d = length(p - vec3(0.0, 0.755, 0.0)) - 0.085;
        if (d < hit.x) hit = vec2(d, 8.0);
        // Hat.
        vec3 h = p - vec3(0.0, 0.80, 0.0);
        h.yz = turn(0.12) * h.yz;
        d = can(h, 0.165, 0.008, 0.007);
        d = blend(d, egg(h - vec3(0.0, 0.03, 0.0), vec3(0.092, 0.085, 0.092)), 0.03);
        if (d < hit.x) hit = vec2(d * 0.9, 6.0);
        // Red scarf, its loose end flying to the left.
        d = length(vec2(length(p.xz) - 0.075, p.y - 0.665)) - 0.036;
        vec3 f = p - vec3(-0.06, 0.66, -0.04);
        float along = clamp(-f.x / 0.42, 0.0, 1.0);
        f.y -= 0.05 * sin(along * 7.0 - sun.w * 4.0) * along + 0.05 * along;
        f.z += 0.04 * sin(along * 5.0 - sun.w * 3.3) * along;
        d = min(d, box(f + vec3(0.21, 0.0, 0.0), vec3(0.21, 0.034, 0.008), 0.007) * 0.7);
        if (d < hit.x) hit = vec2(d, 7.0);
        // Lantern.
        vec3 l = p - vec3(0.32, 0.31, 0.15);
        d = can(l + vec3(0.0, 0.055, 0.0), 0.042, 0.008, 0.004);
        d = min(d, can(l - vec3(0.0, 0.055, 0.0), 0.045, 0.012, 0.004));
        d = min(d, length(vec2(length(l.xy - vec2(0.0, 0.09)) - 0.045, l.z)) - 0.005);
        if (d < hit.x) hit = vec2(d, 6.0);
        d = can(l, 0.032, 0.046, 0.01);
        return d < hit.x ? vec2(d, 9.0) : hit;
    }

    // What is nearest: 1 land, 2 trees, 3 stone, 4 roof, 5 to 9 the traveller, 10 lit window.
    vec2 scene(vec3 p) {
        float floor_y = land(p.xz);
        vec2 hit = vec2((p.y - floor_y) * 0.62, 1.0);

        // Firs, one to a cell, in clumps.
        if (p.z > 4.5 && p.y < floor_y + 2.3 && p.z < 28.0) {
            vec2 g = p.xz / 1.25;
            vec2 cell = floor(g);
            float r = hash21(cell);
            vec2 at = (cell + 0.5 + 0.28 * vec2(sin(r * 50.0), cos(r * 71.0))) * 1.25;
            vec2 k = at - vec2(2.6, 14.5);
            if (vnoise(at * 0.23 + 2.0) + 0.25 * r > 0.52 && dot(k, k) > 4.0) {
                float tall = 0.9 + 0.95 * fract(r * 17.0);
                vec3 q = vec3(p.x - at.x, p.y - land(at) + 0.05, p.z - at.y);
                float up = q.y / tall;
                // Branches step out in tiers.
                float tier = fract(up * 6.0);
                float wide = 0.31 * tall * (1.0 - up) * (0.72 + 0.4 * (1.0 - tier));
                float a = atan(q.z, q.x);
                float d = max(length(q.xz) - wide * (1.0 + 0.13 * sin(a * 7.0 + floor(up * 6.0) * 2.0)), max(q.y - tall, 0.12 - q.y)) * 0.55;
                d = min(d, max(length(q.xz) - 0.035, q.y - 0.3));
                if (d < hit.x) hit = vec2(d, 2.0);
            }
            vec2 rim = 0.5 - abs(fract(g) - 0.5);
            hit.x = min(hit.x, min(rim.x, rim.y) * 1.25 + 0.10);
        } else if (p.z < 4.5) hit.x = min(hit.x, max(4.7 - p.z, 0.1));
        else if (p.z < 28.0) hit.x = min(hit.x, max((p.y - floor_y - 2.1) * 0.62, 0.22));

        // A watchtower with a chapel roof beside it.
        vec3 q = p - vec3(2.6, 1.0, 14.5);
        if (length(q - vec3(0.0, 1.4, 0.0)) < 3.2) {
            float d = can(q - vec3(0.0, 1.35, 0.0), 0.42 - 0.03 * q.y, 1.45, 0.02);
            d = min(d, can(q - vec3(0.0, 2.72, 0.0), 0.47, 0.15, 0.03));
            d = min(d, box(q - vec3(-0.95, 0.42, 0.1), vec3(0.68, 0.6, 0.42), 0.02));
            d = min(d, box(q - vec3(-1.35, 1.35, 0.1), vec3(0.09, 0.35, 0.09), 0.01));
            if (d < hit.x) hit = vec2(d, 3.0);
            float cone = max(dot(vec2(length(q.xz), q.y - 4.05), vec2(0.90, 0.44)), 2.85 - q.y);
            vec3 r = q - vec3(-0.95, 1.0, 0.1);
            cone = min(cone, max(max(dot(vec2(abs(r.z), r.y - 0.5), vec2(0.72, 0.69)), -r.y), abs(r.x) - 0.74));
            if (cone < hit.x) hit = vec2(cone, 4.0);
            d = box(q - vec3(0.0, 2.25, -0.36), vec3(0.075, 0.15, 0.06), 0.01);
            d = min(d, box(q - vec3(-0.75, 0.55, -0.31), vec3(0.08, 0.13, 0.03), 0.01));
            d = min(d, box(q - vec3(-1.2, 0.55, -0.31), vec3(0.08, 0.13, 0.03), 0.01));
            if (d < hit.x) hit = vec2(d, 10.0);
        } else hit.x = min(hit.x, length(q - vec3(0.0, 1.4, 0.0)) - 2.8);

        // The rock the traveller stands on.
        q = p - vec3(-1.35, -0.1, 3.1);
        if (length(q) < 2.2) {
            float d = box(q, vec3(1.05, 0.95, 0.55), 0.25) - 0.22 * vnoise(q.xy * 1.9 + q.z * 1.3) - 0.07 * vnoise(q.xz * 6.0 + q.y * 5.0) + 0.17;
            if (d * 0.7 < hit.x) hit = vec2(d * 0.7, 3.5);
        } else hit.x = min(hit.x, length(q) - 1.7);
        // The traveller moves, so the pass that keeps the land leaves them out.
        if (job.x < 0.5) return hit;
        vec2 t = traveller(p);
        return t.x < hit.x ? t : hit;
    }

    // Step along a ray until it touches something. Returns the distance and what it touched.
    vec2 march(vec3 o, vec3 d, float far) {
        float t = 0.05;
        vec2 hit = vec2(0.0);
        for (int i = 0; i < 180; i++) {
            hit = scene(o + d * t);
            if (hit.x < 0.0028 * t) break;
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

    // How thick the fog is at a point. Full below the top, then it thins out quickly.
    float mist(vec3 p) {
        vec2 q = p.xz * 0.30 + vec2(sun.w * 0.05, sun.w * 0.02);
        float wisps = vnoise(q + p.y * 0.35) * 0.65 + vnoise(q * 2.7 - vec2(sun.w * 0.06, 0.0) + p.y * 0.9) * 0.35;
        float top = knobs.x + 1.5 * (wisps - 0.5);
        return mix(exp(-3.2 * max(p.y - top, 0.0)) * (0.35 + 1.1 * wisps), 0.13, knobs.w);
    }

    vec3 sky(vec3 d) {
        float c = max(dot(d, sun.xyz), 0.0);
        float up = max(d.y, 0.0);
        vec3 col = mix(vec3(0.80, 0.36, 0.20), vec3(0.16, 0.27, 0.52), smoothstep(-0.02, 0.42, up));
        col = mix(col, vec3(0.10, 0.17, 0.38), smoothstep(0.3, 0.9, up));
        col += vec3(1.0, 0.42, 0.13) * (0.6 * pow(c, 7.0) + 1.6 * pow(c, 90.0));
        col += vec3(1.0, 0.85, 0.55) * 9.0 * smoothstep(0.99955, 0.9998, c);
        // Long thin clouds, lit from below.
        float cloud = fbm(vec2(d.x * 2.2 + sun.w * 0.004, d.y * 13.0) / (0.45 + up));
        return mix(col, vec3(1.15, 0.52, 0.30) + col * 0.3, 0.55 * smoothstep(0.48, 0.75, cloud) * smoothstep(0.02, 0.15, up));
    }

    void main() {
        // Rays are aimed through the middle of a stored pixel, so every pass agrees on them.
        vec2 at = (floor(uv * vec2(960.0, 601.0)) + 0.5) / vec2(960.0, 601.0);
        vec3 o = vec3(0.0, 1.78, 0.0);
        vec2 s = (at - 0.5) * vec2(1.6, -1.0);
        vec3 d = normalize(vec3(s.x, s.y - 0.10, 1.12));
        if (job.x < 0.5) {
            vec2 met = march(o, d, 52.0);
            vec3 q = o + d * met.x;
            color = keep_place(met.x, 52.0, met.y, met.y > 0.5 ? corners(q, facing(q, 0.002 + 0.0012 * met.x)) : 1.0);
            return;
        }
        vec4 hit = kept_place(at, 52.0);
        vec3 p = o + d * hit.x;
        float kind = hit.y;
        if (job.x < 1.5) {
            vec3 m = facing(p, 0.002 + 0.0012 * hit.x);
            color = keep_light(m, kind > 0.5 ? shadow(p + m * 0.02, sun.xyz, 7.0, 9.0) : 1.0);
            return;
        }
        vec4 light_here = kept_light(at);
        // Only rays that pass close by need to look for the traveller.
        vec3 body = vec3(-0.98, 1.26, 3.1) - o;
        float along = dot(body, d);
        if (length(body - d * along) < 0.72) {
            float t = along - 0.72;
            for (int i = 0; i < 48; i++) {
                vec2 met = traveller(o + d * t);
                if (met.x < 0.003) {
                    if (t < hit.x) {
                        hit = vec4(t, met.y, 1.0, 0.0);
                        p = o + d * t;
                        kind = met.y;
                        vec3 m = vec3(0.0);
                        for (int j = 0; j < 4; j++) {
                            vec3 k = 0.5773 * (2.0 * vec3(float(((j + 3) >> 1) & 1), float((j >> 1) & 1), float(j & 1)) - 1.0);
                            m += k * traveller(p + k * 0.004).x;
                        }
                        light_here = vec4(normalize(m), 1.0);
                        hit.z = 0.55 + 0.45 * clamp(traveller(p + light_here.xyz * 0.1).x * 10.0, 0.0, 1.0);
                    }
                    break;
                }
                t += met.x * 0.9;
                if (t > along + 0.8) break;
            }
        }
        vec3 morning = vec3(1.0, 0.56, 0.27) * 4.2;
        vec3 col = sky(d);

        if (kind > 0.5) {
            vec3 n = light_here.xyz;
            vec3 paint = vec3(0.12, 0.15, 0.06) * (0.6 + 0.8 * fbm(p.xz * 2.5));
            if (kind < 1.5) paint = mix(paint, vec3(0.17, 0.15, 0.14), smoothstep(0.80, 0.62, n.y));
            else if (kind < 2.5) paint = vec3(0.030, 0.065, 0.045) * (0.7 + 0.6 * hash21(floor(p.xz / 1.25)));
            else if (kind < 3.2) paint = vec3(0.34, 0.29, 0.25) * (0.75 + 0.45 * vnoise(vec2(p.x + p.z, p.y * 2.2) * 6.0));
            else if (kind < 3.8) {
                float b = fbm(p.xy * 6.0 + p.z * 5.0);
                n = normalize(n + 0.7 * (vec3(fbm(p.xy * 6.0 + p.z * 5.0 + vec2(0.1, 0.0)), fbm(p.xy * 6.0 + p.z * 5.0 + vec2(0.0, 0.1)), b) - b) / 0.1 * 0.25);
                paint = mix(vec3(0.17, 0.16, 0.16), vec3(0.11, 0.14, 0.05), smoothstep(0.55, 0.9, n.y + 0.4 * (b - 0.5)));
            } else if (kind < 4.5) paint = vec3(0.23, 0.085, 0.06) * (0.7 + 0.6 * vnoise(vec2(p.x * 9.0, p.y * 14.0)));
            else if (kind < 5.5) paint = vec3(0.075, 0.115, 0.17);
            else if (kind < 6.5) paint = vec3(0.17, 0.095, 0.05);
            else if (kind < 7.5) paint = vec3(0.62, 0.06, 0.04);
            else if (kind < 8.5) paint = vec3(0.10, 0.06, 0.04);
            float open = light_here.w;
            float ao = hit.z;
            col = paint * morning * max(dot(n, sun.xyz), 0.0) * open;
            col += paint * mix(vec3(0.42, 0.33, 0.36), vec3(0.42, 0.55, 0.85), 0.5 + 0.5 * n.y) * (0.25 + 0.75 * ao);
            float edge = pow(1.0 - max(dot(n, -d), 0.0), 3.0);
            // Low sun behind things draws a bright line round them.
            col += morning * edge * open * 0.30 * smoothstep(-0.5, 0.4, dot(n, sun.xyz)) * (kind > 4.5 || kind > 2.5 && kind < 3.8 ? 1.0 : 0.35);
            vec3 lamp = vec3(-0.61, 1.17, 3.17) - p;
            col += paint * vec3(1.0, 0.5, 0.15) * 0.10 * max(dot(n, normalize(lamp)) + 0.3, 0.0) / (0.03 + dot(lamp, lamp));
            if (kind > 8.5) col = vec3(3.2, 1.6, 0.45) * (0.9 + 0.1 * sin(sun.w * 9.0) * sin(sun.w * 5.3));
        }

        // Walk through the air and add up the fog. Most of it sits low, so the steps are spent
        // where the ray is close to the ground.
        float reach = min(hit.x, 46.0);
        float ceiling = knobs.x + 1.9;
        float from = 0.0;
        if (knobs.w < 0.5) {
            if (d.y < 0.0) from = max((ceiling - o.y) / d.y, 0.0);
            else if (o.y > ceiling) from = reach;
            else reach = min(reach, (ceiling - o.y) / max(d.y, 0.001));
        }
        float through = 1.0;
        vec3 glow = vec3(0.0);
        if (from < reach) {
            float jitter = hash21(gl_FragCoord.xy);
            float c = max(dot(d, sun.xyz), 0.0);
            // Fog throws most light onwards, so it blazes when we look towards the sun.
            vec3 lit = vec3(0.20, 0.27, 0.46) + vec3(1.0, 0.47, 0.20) * knobs.z * (0.20 + 0.55 * pow(c, 4.0) + 1.1 * pow(c, 24.0));
            vec3 shade = vec3(0.10, 0.17, 0.36);
            for (int i = 0; i < 32; i++) {
                float a = (float(i) + jitter) / 32.0;
                float t = from + (reach - from) * a * a;
                float wide = (reach - from) * (2.0 * a) / 32.0;
                vec3 at = o + d * t;
                float thick = mist(at) * knobs.y;
                float keep = exp(-thick * wide);
                // Fog above blocks the sun a little: the top of the layer is bright, the depths are blue.
                float above = exp(-1.1 * max(knobs.x + 0.3 - at.y, 0.0) * knobs.y * (1.0 - knobs.w));
                glow += through * (1.0 - keep) * mix(shade, lit, above);
                through *= keep;
            }
        }
        col = col * through + glow;
        // Clear air far away is still a little blue.
        if (kind > 0.5) col = mix(col, vec3(0.62, 0.45, 0.42), 0.55 * (1.0 - exp(-0.0011 * hit.x * hit.x)) * through);

        col = film(col * 0.72);
        col = mix(vec3(dot(col, vec3(0.3, 0.6, 0.1))), col, 1.1);
        col *= 1.0 - 0.35 * dot(s, s);
        color = vec4(col + (hash21(gl_FragCoord.xy + 5.0) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { sun: float4, knobs: float4, job: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;
var shaped = false;
var kept_swing = 99.0;
var swing = 0.0;

export "ground-mist" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(VALLEY);
        built = true;
    }
    // Pointing left or right moves the sun along the horizon.
    let aim = if hover { (px / 160.0 - 0.5) * 1.2 } else { -0.10 + 0.08 * sin(time * 0.15) };
    let k = if dt == 0.0 { 1.0 } else { min(1.0, dt * 5.0) };
    swing += (aim - swing) * k;
    let height = 0.17;
    // Without a slider in hand the fog rises and falls a little, like breath.
    let top = number_control("top", 0.0) + 0.12 * sin(time * 0.4);
    var numbers = Numbers {
        float4 { (cos(height) * sin(swing)) as f32, sin(height) as f32, (cos(height) * cos(swing)) as f32, time as f32 },
        float4 {
            top as f32,
            number_control("density", 0.6) as f32,
            number_control("glow", 1.0) as f32,
            if toggle("even") { 1.0 } else { 0.0 },
        },
        float4 { 0.0, 0.0, 0.0, 0.0 },
    };
    // The land stands still, so its shapes are worked out once, and its shadows only when the
    // sun has moved. The fog and the traveller are new in every frame.
    if !shaped {
        keep_pass(effect, 0, numbers);
        shaped = true;
    }
    if abs(swing - kept_swing) > 0.004 {
        kept_swing = swing;
        numbers.job.x = 1.0;
        keep_pass(effect, 1, numbers);
    }
    numbers.job.x = 2.0;
    keep_finish(effect, numbers);
}
