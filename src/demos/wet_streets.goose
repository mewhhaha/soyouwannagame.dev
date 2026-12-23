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

    // Somebody walking home under a red umbrella. p is metres across and metres up.
    vec4 walker(vec2 p, float time) {
        float step_phase = time * 4.6;
        p.y -= 0.025 * abs(sin(step_phase));
        // Legs, coat, head.
        float body = 0.0;
        for (int i = 0; i < 2; i++) {
            float swing = sin(step_phase + 3.1416 * float(i));
            float foot_x = (i == 0 ? -0.085 : 0.085);
            float lift = 0.10 * max(0.0, swing);
            body = max(body, inside(p.x, foot_x - 0.055, foot_x + 0.055, 0.01) * inside(p.y, lift, 0.75, 0.01));
        }
        float flare = 0.17 + 0.10 * smoothstep(1.45, 0.55, p.y);
        body = max(body, inside(p.x, -flare, flare, 0.012) * inside(p.y, 0.56, 1.36, 0.02));
        body = max(body, smoothstep(0.215, 0.195, length((p - vec2(0.0, 1.30)) * vec2(1.0, 1.35))));
        body = max(body, smoothstep(0.125, 0.105, length((p - vec2(0.0, 1.56)) * vec2(1.05, 0.9))));
        vec3 c = vec3(0.012, 0.012, 0.022);
        c += vec3(1.0, 0.08, 0.40) * 0.34 * smoothstep(0.76, 1.0, -p.x / flare) + vec3(0.05, 0.6, 1.0) * 0.30 * smoothstep(0.76, 1.0, p.x / flare);
        // The umbrella glows: the street lights it from the far side.
        vec2 u = p - vec2(0.03, 1.50);
        float dome = u.y - 0.40 * sqrt(max(0.0, 1.0 - u.x * u.x / 0.49));
        float hem = 0.040 * abs(sin(u.x * 11.0)) - 0.02;
        float cloth = smoothstep(0.01, -0.01, dome) * smoothstep(-0.01, 0.01, u.y - hem) * step(abs(u.x), 0.70);
        float rib = 0.0;
        for (int i = -2; i <= 2; i++) {
            float curve = u.x - float(i) * 0.285 * sqrt(max(0.0, 1.0 - u.y * u.y / 0.17));
            rib = max(rib, smoothstep(0.014, 0.004, abs(curve)));
        }
        vec3 silk = vec3(1.0, 0.035, 0.045) * (0.42 + 1.0 * smoothstep(0.42, 0.0, u.y)) * (1.0 - 0.55 * rib);
        silk += vec3(1.0, 0.45, 0.35) * smoothstep(-0.05, 0.0, dome) * 0.55;
        c = mix(c, silk, cloth);
        body = max(body, inside(u.x, -0.012, 0.012, 0.004) * inside(u.y, -0.2, 0.47, 0.01));
        return vec4(c, max(body, cloth));
    }

    // They stay a few steps ahead of the camera.
    vec4 walker_at(vec2 dir, float cam) {
        return walker(vec2(dir.x * 4.6 - 0.62 - 0.05 * sin(opts.x * 0.5), dir.y * 4.6 + cam), opts.x);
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
