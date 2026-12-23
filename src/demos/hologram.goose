namespace hologram_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A holographic display hanging over a projector on a ship's bridge. The room is drawn first and
// the display is added on top of it, so its light brightens whatever is behind and never covers it.
// Scan lines, flicker, a glowing edge and parallax each add one more hint that it is made of light.

let BRIDGE = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 opts;   // time, additive, scan lines, flicker
        vec4 more;   // edge glow, camera x for the room, camera x for the display, camera height
    };

    const vec3 GLOBE = vec3(0.0, 1.62, 0.0);
    const float GLOBE_R = 0.60;
    const vec3 CYAN = vec3(0.10, 0.72, 1.0);
    const vec3 AMBER = vec3(1.0, 0.48, 0.08);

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
    float stroke(float d, float w) { return smoothstep(w + 0.004, w - 0.001, abs(d)); }

    // ---- the room ----
    // The view out of the window depends only on the direction, as if it were infinitely far away.
    vec3 space(vec3 rd) {
        vec3 c = vec3(0.004, 0.006, 0.014);
        vec2 s = rd.xy / -rd.z;
        vec2 cell = floor(s * 95.0);
        float star = hash(cell);
        vec2 f = fract(s * 95.0) - 0.5;
        c += vec3(0.8, 0.9, 1.0) * step(0.972, star) * smoothstep(0.32, 0.0, length(f)) * fract(star * 91.0) * 1.3;
        float drift = noise(s * 2.4 + 3.0) * noise(s * 5.0 + 8.0);
        c += vec3(0.14, 0.05, 0.20) * drift;
        // A planet fills the lower right, lit from the left.
        vec2 p = s - vec2(0.55, -0.50);
        float r = length(p) / 0.72;
        if (r < 1.0) {
            vec3 n = vec3(p / 0.72, sqrt(1.0 - r * r));
            float day = smoothstep(-0.12, 0.65, dot(n, normalize(vec3(-0.75, 0.62, 0.25))));
            float bands = noise(vec2(n.y * 9.0 + 0.8 * noise(n.xy * 5.0), n.x * 1.5)) * 0.6 + 0.4 * noise(n.xy * 16.0);
            c = mix(vec3(0.16, 0.035, 0.05), vec3(0.62, 0.23, 0.11), smoothstep(0.2, 0.8, bands)) * day * 0.62;
        }
        c += vec3(1.0, 0.45, 0.20) * exp(-abs(r - 1.0) * 30.0) * smoothstep(0.1, -0.7, dot(p, vec2(0.75, -0.62))) * 0.75;
        return c;
    }

    // How strongly the display lights a surface at p that faces n.
    vec3 spill(vec3 p, vec3 n) {
        vec3 to = GLOBE - p;
        float d2 = dot(to, to);
        float hum = opts.w > 0.5 ? 0.94 + 0.06 * sin(opts.x * 47.0) : 1.0;
        return CYAN * hum * more.x * max(0.0, dot(n, to) / sqrt(d2)) * 2.6 / (0.6 + d2);
    }

    vec3 room(vec3 ro, vec3 rd, out float reach, out vec3 n) {
        vec3 low = vec3(-3.6, 0.0, -4.6), high = vec3(3.6, 3.35, 7.0);
        vec3 t3 = max((low - ro) / rd, (high - ro) / rd);
        reach = min(t3.x, min(t3.y, t3.z));
        vec3 p = ro + rd * reach;
        vec3 metal = vec3(0.060, 0.068, 0.085), light = vec3(0.0);
        if (reach == t3.z) {
            // The back wall is a wide window with slanted frames.
            n = vec3(0.0, 0.0, 1.0);
            float slant = p.x + sign(p.x) * (p.y - 2.0) * 0.16;
            float post = min(abs(fract(slant / 1.7) - 0.5) * 1.7, 2.0);
            float glass = smoothstep(0.075, 0.085, post) * inside(p.y, 0.95, 2.85, 0.012);
            metal *= 0.8 + 0.5 * inside(p.y, 0.88, 0.95, 0.01);
            light += AMBER * 1.5 * inside(p.y, 0.70, 0.725, 0.004) * step(0.06, post);
            vec3 out_there = space(rd) + spill(p, n) * 0.02;
            return mix(metal * (vec3(0.25, 0.27, 0.33) + spill(p, n)) + light, out_there, glass);
        }
        if (reach == t3.x) {
            // Side walls: ribs, consoles with blinking lights, one long lamp.
            n = vec3(-sign(rd.x), 0.0, 0.0);
            float rib = abs(fract(p.z / 1.5) - 0.5) * 1.5;
            metal *= 0.55 + 0.75 * smoothstep(0.56, 0.62, rib) + 0.25 * noise(p.zy * 6.0);
            vec2 cell = floor(vec2(p.z / 0.075, p.y / 0.075));
            float lamp = inside(p.y, 0.92, 1.36, 0.01) * step(rib, 0.52) * step(0.72, hash(cell + 3.0));
            float dot_ = smoothstep(0.36, 0.22, length(fract(vec2(p.z / 0.075, p.y / 0.075)) - 0.5));
            float blink = step(0.35, hash(cell + floor(opts.x * 1.4 + hash(cell) * 9.0)));
            light += mix(CYAN, AMBER, step(0.62, hash(cell + 8.0))) * lamp * dot_ * blink * 0.8;
            light += vec3(0.55, 0.75, 1.0) * 0.9 * inside(p.y, 2.70, 2.75, 0.006) * step(rib, 0.54);
        } else if (rd.y > 0.0) {
            n = vec3(0.0, -1.0, 0.0);
            metal *= 0.5 + 0.5 * step(0.05, abs(fract(p.z / 1.5) - 0.5));
            light += vec3(0.55, 0.75, 1.0) * 1.1 * inside(abs(p.x), 1.42, 1.50, 0.01) * step(abs(fract(p.z / 1.5) - 0.5), 0.42);
        } else {
            n = vec3(0.0, 1.0, 0.0);
            vec2 f = abs(fract(p.xz / 0.9 + 0.5) - 0.5);
            metal = vec3(0.050, 0.056, 0.070) * (1.0 - 0.75 * smoothstep(0.482, 0.492, max(f.x, f.y))) * (0.8 + 0.4 * noise(p.xz * 5.0));
            float ring_ = abs(length(p.xz) - 1.28);
            light += CYAN * 0.55 * smoothstep(0.022, 0.008, ring_);
        }
        vec3 ambient = vec3(0.30, 0.34, 0.46) + vec3(0.55, 0.30, 0.16) * smoothstep(1.0, -4.0, p.z) * 0.8;
        return metal * (ambient + spill(p, n) * 1.2) + light;
    }

    // The projector: a drum with a lit rim and a bright lens on top.
    float drum(vec3 ro, vec3 rd, float r, float low, float high, out vec3 n) {
        float a = dot(rd.xz, rd.xz), b = dot(ro.xz, rd.xz), c = dot(ro.xz, ro.xz) - r * r;
        float h = b * b - a * c;
        float t = (high - ro.y) / rd.y;
        if (t > 0.0 && length(ro.xz + rd.xz * t) < r) { n = vec3(0.0, 1.0, 0.0); return t; }
        if (h < 0.0) return 1e4;
        t = (-b - sqrt(h)) / a;
        float y = ro.y + rd.y * t;
        if (t < 0.0 || y < low || y > high) return 1e4;
        n = vec3((ro.xz + rd.xz * t) / r, 0.0).xzy;
        return t;
    }
    vec3 projector(vec3 ro, vec3 rd, inout float reach, vec3 behind) {
        vec3 n, m;
        float t = drum(ro, rd, 0.62, 0.10, 0.62, n);
        float base = drum(ro, rd, 0.86, 0.0, 0.12, m);
        if (base < t) { t = base; n = m; }
        if (t > reach) return behind;
        reach = t;
        vec3 p = ro + rd * t;
        float around = atan(p.x, p.z);
        vec3 c = vec3(0.075, 0.085, 0.105) * (0.35 + 0.5 * max(0.0, n.z) + 0.4 * max(0.0, -n.x));
        c += vec3(0.05, 0.10, 0.13) * pow(max(0.0, n.x * 0.6 + n.z * 0.5), 6.0);
        if (n.y < 0.5) {
            c *= 0.65 + 0.35 * step(0.06, abs(fract(around * 4.0) - 0.5));
            c += CYAN * 1.5 * inside(p.y, 0.545, 0.570, 0.003) + CYAN * 0.35 * inside(p.y, 0.46, 0.57, 0.05);
            c += AMBER * 0.9 * inside(p.y, 0.28, 0.33, 0.004) * step(0.8, fract(around * 4.0 + 0.4)) * step(t, base);
        } else if (p.y > 0.5) {
            float r = length(p.xz);
            c += CYAN * (1.7 * smoothstep(0.30, 0.0, r) + 0.9 * stroke(r - 0.40, 0.010) + 0.7 * stroke(r - 0.55, 0.018) * step(0.3, fract(around * 6.0 + opts.x * 0.4)));
            c += vec3(0.8, 0.95, 1.0) * 1.6 * smoothstep(0.13, 0.03, r);
        } else c += CYAN * 0.10 * smoothstep(0.86, 0.62, length(p.xz));
        return c;
    }

    // ---- the display ----
    // Rows of tiny made-up writing.
    float writing(vec2 p, float seed) {
        vec2 cell = floor(p / vec2(0.020, 0.040));
        vec2 f = fract(p / vec2(0.020, 0.040));
        float on = step(0.24, hash(vec2(floor(cell.x / 5.0) + seed, cell.y * 3.0))) * step(0.12, hash(cell + seed));
        vec2 bit = floor(f * vec2(3.4, 5.6));
        return on * step(bit.x, 2.0) * step(bit.y, 3.0) * step(0.42, hash(cell * 7.0 + bit + seed));
    }

    // One flat panel. p runs from -1 to 1 across and up. The answer is how bright the picture is,
    // and how far outside its border p lies.
    float panel(vec2 p, float which, out float outside) {
        vec2 size = vec2(0.46, 0.56);
        vec2 q = abs(p) - size + 0.05;
        float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.05;
        outside = max(d, 0.0);
        float ink = stroke(d + 0.004, 0.0045) * 1.5 + 0.045 * step(d, 0.0);
        // Heavier corner brackets.
        ink += stroke(d - 0.022, 0.006) * step(0.40, abs(p.x)) * step(0.50, abs(p.y)) * 1.4;
        if (d > -0.015) return ink;
        float t = opts.x;
        vec2 a = p + size;           // from the lower left corner
        ink += inside(a.x, 0.06, 0.46, 0.002) * inside(a.y, 1.025, 1.060, 0.002) * step(0.18, hash(vec2(floor(a.x / 0.028), which))) * 1.1;
        ink += inside(a.x, 0.06, 0.86, 0.002) * stroke(a.y - 0.995, 0.0025) * 0.8;
        if (which < 0.5) {
            // Left: a sweeping radar over a table of figures.
            vec2 c = a - vec2(0.46, 0.68);
            float r = length(c), turn = atan(c.y, c.x);
            ink += stroke(r - 0.26, 0.004) + 0.45 * stroke(r - 0.17, 0.002) + 0.45 * stroke(r - 0.08, 0.002);
            ink += 0.35 * step(r, 0.26) * (stroke(c.x, 0.0015) + stroke(c.y, 0.0015));
            ink += stroke(r - 0.285, 0.008) * step(0.5, fract(turn * 9.5493)) * 0.7;
            float sweep = fract((turn + t * 1.5) / 6.2832);
            ink += step(r, 0.26) * pow(1.0 - sweep, 5.0) * 0.8;
            for (int i = 0; i < 4; i++) {
                float k = float(i);
                vec2 at = 0.21 * hash(vec2(k, 5.0)) * vec2(cos(k * 2.3), sin(k * 2.3)) + 0.03;
                float seen = fract((atan(at.y, at.x) + t * 1.5) / 6.2832);
                ink += 2.0 * smoothstep(0.018, 0.008, length(c - at)) * (1.0 - seen);
            }
            ink += writing(a, 3.0) * inside(a.x, 0.06, 0.84, 0.001) * inside(a.y, 0.075, 0.355, 0.001) * 0.85;
        } else {
            // Right: a moving trace, a bar chart and writing.
            float wave = 0.84 + 0.045 * sin(a.x * 26.0 - t * 4.0) * sin(a.x * 7.0 + t) + 0.03 * noise(vec2(a.x * 40.0 - t * 9.0, 2.0));
            float in_x = inside(a.x, 0.06, 0.86, 0.002);
            ink += in_x * (stroke(a.y - wave, 0.0045) * 1.5 + 0.20 * step(a.y, wave) * step(0.72, a.y) * step(0.5, fract(a.y * 90.0)));
            float bar = floor((a.x - 0.06) / 0.08);
            float tall = 0.06 + 0.23 * noise(vec2(bar * 3.7, t * 0.7 + bar));
            ink += in_x * inside(fract((a.x - 0.06) / 0.08), 0.12, 0.80, 0.02) * step(0.38, a.y) * step(a.y, 0.38 + tall) * (0.35 + 0.65 * step(0.38 + tall - 0.014, a.y));
            ink += in_x * stroke(a.y - 0.37, 0.0025) * 0.7;
            ink += writing(a, 9.0) * inside(a.x, 0.06, 0.84, 0.001) * inside(a.y, 0.075, 0.315, 0.001) * 0.85;
        }
        return ink;
    }

    // A globe drawn as grid lines and dots of land, on whichever side n faces.
    float globe(vec3 n) {
        float spin = opts.x * 0.28;
        vec3 m = vec3(n.x * cos(spin) + n.z * sin(spin), n.y, n.z * cos(spin) - n.x * sin(spin));
        float lat = asin(clamp(m.y, -1.0, 1.0)), lon = atan(m.x, m.z);
        float grid = max(smoothstep(0.055, 0.02, abs(fract(lat * 5.7296 / 1.5) - 0.5) * 0.52),
                         smoothstep(0.05, 0.02, abs(fract(lon * 5.7296 / 3.0) - 0.5) * cos(lat)));
        float land = noise(m.xy * 2.1 + m.z * 1.7 + 4.0) * 0.6 + noise(m.yz * 4.6 + m.x * 2.0) * 0.4;
        vec2 dots = vec2(lon * cos(floor(lat * 24.0) / 24.0) * 24.0, lat * 24.0);
        float speck = smoothstep(0.42, 0.26, length(fract(dots) - 0.5));
        return grid * 0.26 + smoothstep(0.48, 0.53, land) * (speck * 1.15 + 0.10);
    }

    // The scan lines and the rolling band, by height above the projector.
    float beam(float y) {
        if (opts.z < 0.5) return 1.0;
        float line = 0.66 + 0.34 * smoothstep(0.25, 0.6, abs(fract(y * 62.0 + opts.x * 0.7) - 0.5) * 2.0);
        float roll = fract(y * 0.55 - opts.x * 0.23);
        return line * (1.0 + 0.95 * exp(-roll * 13.0));
    }

    // Everything the projector draws along one ray. rgb is its light and a is how much of the
    // picture it would cover if it were painted instead of added.
    vec4 display(vec3 ro, vec3 rd) {
        float t = opts.x;
        float power = 1.0, tear = 0.0;
        if (opts.w > 0.5) {
            // A constant hum, and now and then a dropout where a few rows slip sideways.
            power = 0.95 + 0.05 * sin(t * 47.0) * sin(t * 31.0);
            float slot = floor(t * 9.0);
            float bad = step(0.90, hash(vec2(slot, 6.0)));
            power *= 1.0 - 0.45 * bad;
            float row = floor((ro.y + rd.y * ro.z / -rd.z) * 16.0);
            tear = bad * step(0.68, hash(vec2(row, slot))) * (hash(vec2(row, slot + 4.0)) - 0.5) * 0.24;
        }
        ro.x += tear;
        vec3 light = vec3(0.0);
        float cover = 0.0, halo = 0.0;
        // Two panels, turned to face the middle.
        for (int i = 0; i < 2; i++) {
            float sd = i == 0 ? -1.0 : 1.0;
            vec3 mid = vec3(sd * 1.28, 1.66, 0.22 + 0.02 * sin(t * 0.8 + sd));
            float a = -sd * 0.42;
            vec3 across = vec3(cos(a), 0.0, -sin(a)), normal = vec3(sin(a), 0.0, cos(a));
            float d = dot(mid - ro, normal) / dot(rd, normal);
            vec3 p = ro + rd * d - mid;
            float outside;
            float ink = panel(vec2(dot(p, across), p.y), float(i), outside);
            light += (i == 0 ? CYAN : mix(CYAN, vec3(0.15, 1.0, 0.75), 0.45)) * ink * beam(p.y + mid.y);
            cover = max(cover, step(outside, 0.0));
            halo += exp(-outside * 13.0) * 0.13 + exp(-outside * 3.6) * 0.028;
        }
        // The globe. The ray meets the ball twice, and both sides show because light adds up.
        vec3 o = ro - GLOBE;
        float b = dot(o, rd), h = b * b - dot(o, o) + GLOBE_R * GLOBE_R;
        float miss = sqrt(max(0.0, dot(o, o) - b * b)) - GLOBE_R;
        if (h > 0.0) {
            vec3 front = (o + rd * (-b - sqrt(h))) / GLOBE_R, back = (o + rd * (-b + sqrt(h))) / GLOBE_R;
            light += CYAN * globe(front) * beam(front.y * GLOBE_R + GLOBE.y);
            light += CYAN * globe(back) * beam(back.y * GLOBE_R + GLOBE.y) * 0.28;
            float rim = 1.0 - sqrt(h) / GLOBE_R;
            light += CYAN * (0.05 + 0.85 * pow(rim, 5.0));
            cover = 1.0;
        }
        halo += exp(-max(miss, 0.0) * 10.0) * 0.16 + exp(-max(miss, 0.0) * 3.0) * 0.05;
        // A tilted ring with a marker running around it.
        vec3 axis = normalize(vec3(0.26, 1.0, 0.16));
        float rt = -dot(o, axis) / dot(rd, axis);
        vec3 rp = o + rd * rt;
        float r = length(rp), turn = atan(rp.x, rp.z);
        bool hidden = h > 0.0 && rt > -b;
        float dim = hidden ? 0.25 : 1.0;
        light += AMBER * dim * (stroke(r - 0.80, 0.005) * 1.1 + stroke(r - 0.845, 0.016) * step(0.72, fract(turn * 11.459)) * 0.8);
        float run = fract((turn - t * 0.9) / 6.2832);
        light += AMBER * dim * stroke(r - 0.80, 0.020) * pow(run, 9.0) * 2.2;
        // Light climbing out of the lens. It is brightest where the ray passes near the axis.
        float near_t = -dot(ro.xz, rd.xz) / dot(rd.xz, rd.xz);
        vec3 q = ro + rd * near_t;
        float wide = 0.10 + 0.52 * clamp((q.y - 0.62) / 0.75, 0.0, 1.0);
                float across_x = dot(q.xz, vec2(rd.z, -rd.x)) / length(rd.xz) / wide;
        float shaft = smoothstep(1.0, 0.2, abs(across_x)) * inside(q.y, 0.63, 1.5, 0.01) * smoothstep(1.35, 0.62, q.y);
        light += CYAN * shaft * (0.30 + 0.45 * noise(vec2(across_x * 7.0, t * 0.7)) * noise(vec2(across_x * 17.0, t)));
        light += CYAN * halo * more.x;
        return vec4(light * power, cover);
    }

    // An officer at the rail, seen from behind. Below zero inside the body.
    float limb(vec2 p, vec2 a, vec2 b, float r0, float r1) {
        vec2 pa = p - a, ba = b - a;
        float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
        return length(pa - ba * h) - mix(r0, r1, h);
    }
    float join(float a, float b, float k) {
        float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
        return mix(b, a, h) - k * h * (1.0 - h);
    }
    float officer(vec2 p) {
        float breathe = 0.006 * sin(opts.x * 1.6);
        p.y -= breathe;
        float d = limb(p, vec2(0.0, 0.2), vec2(0.0, 1.12), 0.20, 0.175);
        d = join(d, limb(p, vec2(-0.17, 1.27), vec2(0.17, 1.27), 0.090, 0.090), 0.10);
        // Shoulder plates, a high collar and a helmet with an antenna.
        d = min(d, max(limb(p, vec2(-0.27, 1.27), vec2(-0.19, 1.37), 0.075, 0.045), 1.22 - p.y));
        d = min(d, max(limb(p, vec2(0.27, 1.27), vec2(0.19, 1.37), 0.075, 0.045), 1.22 - p.y));
        d = join(d, limb(p, vec2(0.0, 1.34), vec2(0.0, 1.40), 0.095, 0.085), 0.04);
        vec2 q = abs(p - vec2(0.01, 1.535)) - vec2(0.045, 0.050);
        d = min(d, length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.078);
        d = min(d, limb(p, vec2(-0.125, 1.50), vec2(-0.135, 1.70), 0.012, 0.004));
        d = min(d, limb(p, vec2(-0.21, 1.27), vec2(-0.27, 0.92), 0.070, 0.055));
        // The right hand is up, touching the display.
        float reach_ = 0.03 * sin(opts.x * 0.9);
        vec2 elbow = vec2(0.40, 1.10), hand = vec2(0.56 + reach_, 1.36 + reach_);
        d = join(d, limb(p, vec2(0.20, 1.28), elbow, 0.070, 0.052), 0.03);
        d = min(d, limb(p, elbow, hand, 0.050, 0.034));
        d = min(d, limb(p, hand, hand + vec2(0.055, 0.075), 0.026, 0.012));
        return d;
    }

    void main() {
        vec3 fwd = normalize(vec3(0.0, 1.44 - more.w, -4.3));
        vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
        vec3 up = cross(right, fwd);
        vec2 s = (uv - 0.5) * vec2(1.6, -1.0);
        vec3 aim = normalize(fwd * 1.38 + right * s.x + up * s.y);
        vec3 ro = vec3(more.y, more.w, 4.3);
        // Turn a little as the camera slides, to keep the globe in the middle.
        float a = more.y * 0.19;
        vec3 rd = vec3(aim.x * cos(a) + aim.z * sin(a), aim.y, aim.z * cos(a) - aim.x * sin(a));

        float reach, skip;
        vec3 n;
        vec3 col = room(ro, rd, reach, n);
        vec3 p = ro + rd * reach;
        if (n.y > 0.5) {
            // The deck is polished. It mirrors the room and the display.
            vec3 up_ray = vec3(rd.x, -rd.y, rd.z), m;
            float fres = 0.10 + 0.75 * pow(1.0 - abs(rd.y), 4.0);
            vec3 seen = room(p, up_ray, skip, m);
            seen = projector(p + vec3(0.0, 0.001, 0.0), up_ray, skip, seen);
            col += (seen + display(p, up_ray).rgb * 0.8) * fres;
        }
        col = projector(ro, rd, reach, col);

        // With parallax off, the display ignores where the camera is and sticks to the screen.
        vec3 eye = vec3(more.z, more.w, 4.3);
        float b = more.z * 0.19;
        vec3 ray = vec3(aim.x * cos(b) + aim.z * sin(b), aim.y, aim.z * cos(b) - aim.x * sin(b));
        vec4 image = display(eye, ray);
        if (opts.y > 0.5) col += image.rgb * 1.25;
        else col = mix(col, vec3(0.008, 0.040, 0.060), image.a * 0.94) + image.rgb * mix(0.25, 0.8, image.a);

        // The officer stands between us and the display.
        float who = 2.55 / -rd.z;
        vec2 q = (ro + rd * who).xy - vec2(-1.28, 0.0);
        float d = officer(q);
        if (d < 0.006) {
            vec2 e = vec2(0.012, 0.0);
            vec2 g = vec2(officer(q + e) - officer(q - e), officer(q + e.yx) - officer(q - e.yx)) / 0.024;
            float edge = smoothstep(-0.050, 0.0, d);
            vec3 suit = vec3(0.010, 0.013, 0.020);
            suit += CYAN * edge * edge * max(0.0, dot(g, normalize(vec2(0.95, 0.3)))) * 1.0 * (0.2 + 0.8 * more.x);
            suit += AMBER * edge * edge * max(0.0, dot(g, vec2(-0.9, 0.3))) * 0.18;
            suit += CYAN * 0.9 * stroke(q.x, 0.005) * inside(q.y, 0.80, 1.20, 0.01) * step(0.4, fract(q.y * 14.0));
            col = mix(suit, col, smoothstep(-0.002, 0.005, d));
        }

        vec2 c = uv - 0.5;
        col *= 1.15 - 1.0 * dot(c, c);
        col = (col * (2.45 * col + 0.05)) / (col * (2.35 * col + 0.60) + 0.12);
        col = pow(clamp(col, 0.0, 1.0), vec3(0.62));
        color = vec4(col + (hash(gl_FragCoord.xy + 17.0) - 0.5) / 200.0, 1.0);
    }
    """);

struct Numbers { opts: float4, more: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

fn on(name: const u8[:]) -> f32 { return if toggle(name) { 1.0 } else { 0.0 }; }

export "hologram" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(BRIDGE);
        built = true;
    }
    // The pointer slides the camera. Left alone, it drifts from side to side.
    let x = if hover { (px / 80 - 1) * 1.5 } else { 0.85 * sin(time * 0.45) };
    let height = if hover { 1.35 + 0.9 * py / 100 } else { 1.72 + 0.12 * sin(time * 0.31) };
    fill_screen_smooth(effect, Numbers {
        float4 { time as f32, on("additive"), on("scan"), on("flicker") },
        float4 { on("glow"), x as f32, (if toggle("parallax") { x } else { 0.0 }) as f32, height as f32 },
    });
}
