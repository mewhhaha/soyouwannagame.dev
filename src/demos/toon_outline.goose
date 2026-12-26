namespace toon_outline_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// The outline is found after the scene is drawn. The first pass writes down, for every pixel, how
// far away it is and which way it faces. The second pass compares each pixel with its neighbours,
// inks the jumps, and paints the rest like a comic.
let SCENE = """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_view;   // time, depth threshold, creases on, angle of the camera
    };
    const float FAR = 60.0;
    void camera(vec2 at, out vec3 o, out vec3 d) {
        float a = u_view.w;
        o = vec3(6.3 * sin(a), 1.45, -6.3 * cos(a));
        vec3 f = normalize(vec3(0.15, 1.72, 0.6) - o), r = normalize(vec3(-f.z, 0.0, f.x));
        r = -r;
        vec3 u = cross(f, r);
        vec2 s = (at - 0.5) * vec2(1.6, -1.0);
        d = normalize(f * 1.18 + r * s.x + u * s.y);
    }
    // 1 sand, 2 rock, 3 sheet metal, 4 wood, 5 red barrel, 6 yellow chest, 7 chest glow, 8 black rubber, 9 cactus, 10 tank, 11 sign,
    // 20 up the hunter, 30 their shoulder plate and goggles, 40 the skag.
    float slab(vec3 p, vec3 size, float seed) {
        // A weathered block: a box with chips cut out of it.
        float d = box(p, size, 0.10);
        if (d > 0.6) return d;
        p += seed;
        return d + 0.12 * (abs(sin(p.x * 1.9 + sin(p.y * 1.3))) + abs(sin(p.y * 2.3 + p.z * 1.2)) + abs(sin(p.z * 1.7 + p.x))) - 0.10;
    }
    vec2 scene(vec3 p) {
        vec2 hit = vec2(p.y + 0.10 - 0.16 * vnoise(p.xz * 0.45) - 0.03 * sin(p.x * 3.0 + p.z * 1.2 + sin(p.z * 0.9)), 1.0);
        // Mesas and an arch at the back.
        vec3 q = p - vec3(-10.5, 2.0, 13.0);
        float d = min(slab(q, vec3(3.4, 5.5, 3.0), 1.0), slab(q - vec3(4.6, -2.0, 2.0), vec3(2.0, 3.6, 2.0), 4.0));
        q = p - vec3(8.5, 1.5, 15.0);
        d = min(d, min(slab(q, vec3(1.8, 6.0, 2.0), 7.0), slab(q - vec3(6.8, 0.0, -1.5), vec3(2.4, 6.4, 2.4), 9.0)));
        d = min(d, slab(q - vec3(3.0, 5.4, -0.5), vec3(4.6, 1.0, 1.5), 3.0));
        q = p - vec3(-3.0, 0.2, 2.9);
        d = min(d, slab(q, vec3(0.75, 0.75, 0.6), 2.0));
        d = min(d, slab(p - vec3(3.9, 0.0, -0.4), vec3(0.55, 0.42, 0.45), 5.0));
        near(hit, d * 0.75, 2.0);
        // The hut: corrugated sheets on a wooden frame, with a round window and a bent chimney.
        q = p - vec3(3.0, 1.25, 4.0);
        q.xz = turn(0.32) * q.xz;
        d = box(q, vec3(1.75, 1.35, 1.3), 0.03);
        if (d < 1.6) {
            float wave = 0.03 * sin((abs(q.x) > 1.70 ? q.z : q.x) * 26.0);
            near(hit, max(d + wave, -box(q - vec3(-0.75, -0.35, -1.3), vec3(0.42, 0.95, 0.3), 0.02)) * 0.8, 3.0);
            vec3 r = q - vec3(0.0, 1.45, 0.0);
            r.xy = turn(0.13) * r.xy;
            near(hit, (box(r, vec3(2.1, 0.05, 1.7), 0.02) + 0.03 * sin(q.x * 22.0)) * 0.7, 3.1);
            near(hit, min(box(vec3(abs(q.x) - 1.75, q.y, abs(q.z) - 1.3), vec3(0.10, 1.4, 0.10), 0.02), box(vec3(abs(q.x + 0.75) - 0.48, q.y + 0.35, q.z + 1.36), vec3(0.07, 1.0, 0.07), 0.02)), 4.0);
            near(hit, box(q - vec3(-0.75, 0.68, -1.36), vec3(0.60, 0.08, 0.09), 0.02), 4.0);
            near(hit, hoop((q - vec3(0.72, 0.15, -1.36)).xzy, 0.40, 0.08), 8.0);
            near(hit, length(q - vec3(0.72, 0.15, -1.22)) - 0.36, 7.1);
            near(hit, min(limb(q, vec3(1.1, 1.3, 0.3), vec3(1.1, 2.4, 0.3), 0.14, 0.14), limb(q, vec3(1.1, 2.4, 0.3), vec3(1.5, 2.65, 0.3), 0.14, 0.16)), 3.1);
            r = q - vec3(0.35, 1.85, -1.55);
            r.xy = turn(-0.10) * r.xy;
            near(hit, box(r, vec3(1.0, 0.34, 0.05), 0.03), 11.0);
        } else near(hit, d - 1.2, 3.0);
        // A water tank on legs.
        q = p - vec3(-4.0, 0.0, 6.2);
        d = length(q - vec3(0.0, 2.6, 0.0)) - 3.2;
        if (d < 0.5) {
            near(hit, can(q - vec3(0.0, 4.0, 0.0), 1.15, 0.85, 0.05), 10.0);
            float r = length(q.xz);
            near(hit, max((r + (q.y - 5.55) * 1.4) * 0.58, 4.85 - q.y), 3.1);
            near(hit, min(hoop(q - vec3(0.0, 3.55, 0.0), 1.16, 0.06), hoop(q - vec3(0.0, 4.4, 0.0), 1.16, 0.06)), 8.0);
            vec3 m = vec3(abs(q.x), q.y, abs(q.z));
            near(hit, limb(m, vec3(1.15, 0.0, 1.15), vec3(0.75, 3.2, 0.75), 0.09, 0.09), 4.0);
            near(hit, min(limb(vec3(q.xy, m.z), vec3(-1.05, 0.7, 1.05), vec3(0.85, 2.6, 0.85), 0.05, 0.05), limb(vec3(q.xy, m.z), vec3(1.05, 0.7, 1.05), vec3(-0.85, 2.6, 0.85), 0.05, 0.05)), 4.0);
        } else near(hit, d, 10.0);
        // A cactus with two arms.
        q = p - vec3(-2.75, 0.0, 0.9);
        d = limb(q, vec3(0.0), vec3(0.0, 2.1, 0.0), 0.24, 0.22);
        if (d < 1.2) {
            d = min(d, min(limb(q, vec3(0.0, 1.0, 0.0), vec3(0.52, 1.1, 0.0), 0.15, 0.16), limb(q, vec3(0.52, 1.1, 0.0), vec3(0.55, 1.75, 0.0), 0.16, 0.14)));
            d = min(d, min(limb(q, vec3(0.0, 0.75, 0.0), vec3(-0.45, 0.8, 0.1), 0.13, 0.14), limb(q, vec3(-0.45, 0.8, 0.1), vec3(-0.48, 1.25, 0.1), 0.14, 0.12)));
            near(hit, (d + 0.02 * sin(atan(q.z, q.x) * 9.0)) * 0.85, 9.0);
        } else near(hit, d - 0.6, 9.0);
        // Barrels, and the chest everybody came for.
        for (int i = 0; i < 2; i++) {
            q = p - (i == 0 ? vec3(1.55, 0.55, 1.9) : vec3(-1.75, 0.38, 2.6));
            if (i == 1) { q.xz = turn(0.5) * q.xz; q = q.yxz; }
            near(hit, can(q, 0.38, 0.55, 0.03), 5.0);
            near(hit, min(hoop(vec3(q.x, abs(q.y) - 0.18, q.z), 0.385, 0.035), hoop(vec3(q.x, abs(q.y) - 0.54, q.z), 0.37, 0.04)), 5.1);
        }
        q = p - vec3(-1.45, 0.34, 0.15);
        q.xz = turn(-0.45) * q.xz;
        d = length(q) - 1.1;
        if (d < 0.4) {
            near(hit, max(box(q, vec3(0.62, 0.30, 0.38), 0.06), -box(q - vec3(0.0, 0.25, 0.0), vec3(0.50, 0.2, 0.27), 0.02)), 6.0);
            near(hit, box(q - vec3(0.0, 0.14, 0.0), vec3(0.50, 0.05, 0.27), 0.02), 7.0);
            vec3 l = q - vec3(0.0, 0.32, 0.36);
            l.yz = turn(-1.15) * l.yz;
            near(hit, box(l - vec3(0.0, 0.08, -0.36), vec3(0.64, 0.10, 0.40), 0.06), 6.0);
            near(hit, box(vec3(abs(q.x) - 0.40, q.y, q.z), vec3(0.07, 0.33, 0.42), 0.03), 8.0);
        } else near(hit, d, 6.0);
        // The hunter, gun in hand, coat tails in the wind.
        armed = true;
        q = p - vec3(0.35, 0.02, -1.5);
        q.xz = turn(-0.55) * q.xz;
        q /= 1.12;
        vec2 body = vec2(1e5, 0.0);
        person(body, q, 0.8, 0.62, false, 20.0);
        d = length(q - vec3(0.0, 1.0, 0.0)) - 1.2;
        if (d < 0.3) {
            vec3 m = vec3(q.x, q.y, abs(q.z));
            near(body, max(egg(q - vec3(0.0, 1.40, 0.22), vec3(0.15, 0.13, 0.13)), 1.36 - q.y), 30.0);
            near(body, box(m - vec3(0.15, 1.66, 0.045), vec3(0.03, 0.035, 0.038), 0.015), 31.0);
            near(body, hoop(q - vec3(0.05, 1.665, 0.0), 0.115, 0.018), 32.0);
            // A scarf that flies behind.
            near(body, hoop(q - vec3(0.02, 1.47, 0.0), 0.10, 0.055), 33.0);
            float s = clamp(-q.x / 0.9, 0.0, 1.0);
            near(body, max(box(q - vec3(-0.45, 1.44 + 0.10 * sin(s * 7.0 - u_view.x * 5.0) * s, 0.04 * sin(s * 5.0 - u_view.x * 4.0)), vec3(0.45, 0.07 + 0.05 * s, 0.016), 0.01), 0.0) * 0.7, 33.0);
            near(body, box(q - vec3(-0.02, 0.90, 0.17), vec3(0.09, 0.11, 0.04), 0.02), 32.0);
        }
        near(hit, body.x * 1.12, body.y);
        return hit;
    }
    """;

// Pass one. Distance takes two bytes and the direction the surface faces takes the other two.
let WRITE = embed_shader("frag", sculpt::HEAD, sculpt::TOOLS, sculpt::PEOPLE, SCENE, sculpt::RAYS, """
    void main() {
        vec3 o, d;
        camera(uv, o, d);
        vec2 hit = march(o, d, 2.0, FAR, 130);
        if (hit.y < 0.5) { color = vec4(0.5, 0.5, 1.0, 1.0); return; }
        vec3 n = facing(o + d * hit.x, 0.0015 * hit.x);
        n /= abs(n.x) + abs(n.y) + abs(n.z);
        vec2 e = n.y >= 0.0 ? n.xz : (1.0 - abs(n.zx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.z >= 0.0 ? 1.0 : -1.0);
        float k = min(hit.x / FAR, 0.9999) * 255.0;
        color = vec4(e * 0.5 + 0.5, floor(k) / 255.0, fract(k));
    }
    """);

// Pass two: ink and paint.
let INK = embed_shader("frag", sculpt::HEAD, """
    layout(set = 2, binding = 0) uniform sampler2D u_kept;
    """, sculpt::TOOLS, sculpt::PEOPLE, SCENE, sculpt::RAYS, """
    void look_up(vec2 at, out float far, out vec3 n) {
        vec4 k = texture(u_kept, at);
        far = (floor(k.b * 255.0 + 0.5) + k.a) / 255.0 * FAR;
        vec2 e = k.rg * 2.0 - 1.0;
        n = vec3(e.x, 1.0 - abs(e.x) - abs(e.y), e.y);
        if (n.y < 0.0) n.xz = (1.0 - abs(n.zx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.z >= 0.0 ? 1.0 : -1.0);
        n = normalize(n);
    }
    // 1 where a pixel is an edge. Both tests compare it with two neighbours on opposite sides.
    float edge(vec2 at, vec2 way, float here, vec3 n) {
        float a, b;
        vec3 na, nb;
        look_up(at + way, a, na);
        look_up(at - way, b, nb);
        // A slope changes depth evenly to both sides, so only a jump counts.
        float jump = abs(a + b - 2.0 * here) / min(here, min(a, b));
        float ink = step(u_view.y * 3.0, jump);
        bool same = max(abs(a - here), abs(b - here)) < 0.12 * here;
        if (u_view.z > 0.5 && here < FAR * 0.95 && same) ink = max(ink, step(min(dot(n, na), dot(n, nb)), 0.72));
        return ink;
    }
    vec3 rust(vec3 c, vec2 q, float much) {
        float r = fbm(q * 2.6) + 0.35 * fbm(q * vec2(9.0, 2.0));
        c = mix(c, vec3(0.52, 0.20, 0.07), smoothstep(0.80 - much, 0.86 - much, r));
        return mix(c, vec3(0.26, 0.09, 0.05), smoothstep(0.93 - much, 0.96 - much, r));
    }
    vec3 paint_of(float kind, vec3 p, vec3 n) {
        vec2 side = abs(n.x) > abs(n.z) ? p.zy : p.xy;
        if (abs(n.y) > 0.75) side = p.xz;
        // Quick strokes of a dry brush over everything.
        float brush = 0.86 + 0.28 * smoothstep(0.35, 0.65, vnoise(side * vec2(5.0, 19.0)));
        vec3 c = vec3(0.5);
        if (kind < 1.5) {
            c = mix(vec3(0.90, 0.68, 0.42), vec3(0.78, 0.50, 0.28), smoothstep(0.42, 0.58, fbm(p.xz * 0.8)));
            if (vnoise(p.xz * 7.0) > 0.86) c *= 0.62;
        }
        else if (kind < 2.5) {
            float band = vnoise(vec2(p.y * 1.7 + 0.6 * vnoise(side * 0.8), 1.0));
            c = mix(vec3(0.68, 0.27, 0.14), vec3(0.92, 0.50, 0.24), smoothstep(0.35, 0.65, band));
            c = mix(c, vec3(0.48, 0.16, 0.13), smoothstep(0.72, 0.78, vnoise(vec2(p.y * 3.6, 5.0))));
        }
        else if (kind < 3.05) c = rust(vec3(0.28, 0.55, 0.56), side, 0.12);
        else if (kind < 3.5) c = rust(vec3(0.62, 0.58, 0.52), side + 3.0, 0.24);
        else if (kind < 4.5) c = vec3(0.50, 0.31, 0.17);
        else if (kind < 5.05) {
            c = rust(vec3(0.86, 0.10, 0.06), side, 0.10);
            if (abs(p.y - 0.55) < 0.10 && p.x > 0.0) c = fract((atan(n.z, n.x) * 0.38 + p.y) * 5.0) > 0.5 ? vec3(0.95, 0.76, 0.12) : vec3(0.10);
        }
        else if (kind < 5.5) c = vec3(0.42, 0.06, 0.06);
        else if (kind < 6.5) c = rust(vec3(0.95, 0.68, 0.10), side + 8.0, 0.08);
        else if (kind < 7.05) c = vec3(0.35, 1.0, 0.45);
        else if (kind < 7.5) c = vec3(1.0, 0.75, 0.25);
        else if (kind < 8.5) c = vec3(0.17, 0.16, 0.19);
        else if (kind < 9.5) c = mix(vec3(0.20, 0.42, 0.16), vec3(0.38, 0.60, 0.20), step(0.5, fract(atan(n.z, n.x) * 9.0 / 6.2831853)));
        else if (kind < 10.5) {
            c = rust(vec3(0.82, 0.78, 0.66), side, 0.14);
            // A painted skull on the tank.
            vec2 q = vec2(p.x + 4.0, p.y - 4.05) / 0.62;
            if (p.z < 6.2) {
                float s = min(length(q - vec2(0.0, 0.12)) - 0.62, max(abs(q.x) - 0.36, abs(q.y + 0.52) - 0.30));
                bool holes = length(vec2(abs(q.x) - 0.25, q.y - 0.05)) < 0.17 || (abs(q.x) < 0.07 && abs(q.y + 0.25) < 0.10) || (q.y < -0.45 && abs(fract(q.x * 4.0) - 0.5) < 0.09);
                if (s < 0.0) c = holes ? c : vec3(0.72, 0.09, 0.07);
            }
        }
        else if (kind < 11.5) {
            c = vec3(0.95, 0.80, 0.42);
            vec3 q = p - vec3(3.0, 1.25, 4.0);
            q.xz = turn(0.32) * q.xz;
            q -= vec3(0.35, 1.85, -1.55);
            q.xy = turn(-0.10) * q.xy;
            // LOOT, in blocks.
            vec2 g = vec2(q.x + 0.84, q.y) / vec2(0.42, 0.40);
            float which = floor(g.x);
            vec2 l = vec2(fract(g.x) - 0.5, g.y) * vec2(1.0, 1.0);
            bool on = which == 0.0 ? (l.x < -0.12 || l.y < -0.26) : which == 3.0 ? (l.y > 0.24 || abs(l.x) < 0.12) : max(abs(l.x) / 0.36, abs(l.y) / 0.5) > 0.42;
            if (which >= 0.0 && which < 4.0 && abs(l.x) < 0.36 && abs(l.y) < 0.5 && on) c = vec3(0.70, 0.10, 0.08);
        }
        else {
            float k = kind - 20.0;
            c = k < 0.5 ? vec3(0.62, 0.34, 0.16) : k < 1.5 ? vec3(0.92, 0.62, 0.44) : k < 2.5 ? vec3(0.26, 0.15, 0.10) : k < 3.5 ? vec3(0.24, 0.32, 0.42) : k < 5.5 ? vec3(0.30, 0.12, 0.08) : vec3(0.20, 0.20, 0.24);
            if (kind > 29.5) c = kind < 30.5 ? vec3(0.70, 0.72, 0.74) : kind < 31.5 ? vec3(0.20, 0.85, 1.0) : kind < 32.5 ? vec3(0.22, 0.13, 0.09) : vec3(0.85, 0.12, 0.10);
        }
        return c * brush;
    }
    vec3 sky(vec3 d) {
        float y = d.y;
        vec3 c = mix(vec3(1.0, 0.80, 0.50), vec3(0.36, 0.72, 0.78), smoothstep(-0.02, 0.24, y));
        c = mix(c, vec3(0.10, 0.36, 0.55), smoothstep(0.2, 0.62, y));
        // The cracked moon, far too close.
        vec3 m = normalize(vec3(-0.02, 0.40, 1.0));
        vec2 q = vec2(dot(d, normalize(cross(vec3(0.0, 1.0, 0.0), m))), dot(d, normalize(cross(m, vec3(1.0, 0.0, 0.0))))) / 0.215;
        float r = length(q);
        if (r < 1.0 && dot(d, m) > 0.0) {
            float pit = fbm(q * 2.5 + 3.0), lit = q.x * -0.6 + q.y * 0.5 + 0.35 * (pit - 0.5);
            vec3 stone = mix(vec3(0.62, 0.72, 0.78), vec3(0.95, 0.93, 0.84), smoothstep(0.40, 0.55, pit));
            stone = mix(mix(c, stone, 0.45), stone, step(-0.12, lit));
            float crack = abs(q.x * 0.5 + q.y + 0.25 * sin(q.x * 5.0) + 0.15 * vnoise(q * 6.0) - 0.1);
            stone = mix(stone, vec3(0.95, 0.35, 0.75), step(crack, 0.035 + 0.05 * (1.0 - r)));
            c = r > 0.965 ? vec3(0.09, 0.05, 0.09) : stone;
        }
        // Flat clouds with a rim, like cut paper.
        float puff = fbm(vec2(atan(d.x, d.z) * 3.2 + u_view.x * 0.012, y * 11.0));
        float band = smoothstep(0.02, 0.10, y) * smoothstep(0.42, 0.22, y);
        float cloud = puff * band;
        if (cloud > 0.50) c = cloud < 0.512 ? vec3(0.45, 0.35, 0.36) : mix(vec3(1.0, 0.92, 0.76), vec3(0.96, 0.72, 0.52), step(fbm(vec2(atan(d.x, d.z) * 3.2 + u_view.x * 0.012, y * 11.0 - 0.22)), 0.54));
        return c;
    }
    void main() {
        vec2 size = vec2(textureSize(u_kept, 0)), px = 1.0 / size, at = (floor(uv * size) + 0.5) * px;
        vec3 o, d, n;
        camera(at, o, d);
        float far;
        look_up(at, far, n);
        vec3 col;
        if (far > FAR * 0.98) col = sky(d);
        else {
            vec3 p = o + d * far, sun = normalize(vec3(-0.62, 0.62, -0.48));
            float kind = scene(p).y;
            vec3 paint = paint_of(kind, p, n);
            float open = (dot(n, sun) > 0.0 ? shadow(p + n * 0.012, sun, 9.0, 24.0) : 0.0), light = dot(n, sun);
            // Two flat steps of light instead of a smooth fade.
            float lit = step(0.10, light) * step(0.5, open), full = lit * step(0.55, light);
            float glow = kind > 6.5 && kind < 7.5 ? 1.0 : 0.0;
            col = paint * mix(vec3(0.42, 0.34, 0.52), vec3(0.98, 0.92, 0.84), lit) * mix(1.0, 1.16, full);
            // Pen strokes in the shade, closer together where it is darkest.
            vec2 s = gl_FragCoord.xy;
            float dark = 1.0 - lit, corner = corners(p, n, 0.10);
            float pen = smoothstep(0.62, 0.86, abs(fract((s.x + s.y * 0.8 + 3.0 * vnoise(s * 0.06)) / 9.0) - 0.5) * 2.0 + 0.25 * (vnoise(s * 0.05) - 0.5));
            float pen2 = smoothstep(0.62, 0.86, abs(fract((s.x * 0.8 - s.y) / 9.0) - 0.5) * 2.0);
            col *= 1.0 - (1.0 - glow) * (0.42 * pen * dark + 0.40 * pen2 * step(corner, 0.62) * dark);
            // The light from the open chest.
            vec3 loot = vec3(-1.45, 0.75, 0.05) - p;
            col += paint * vec3(0.2, 1.0, 0.35) * 0.55 * step(dot(loot, loot), 0.9) * step(0.0, dot(n, loot));
            col = mix(col, paint * 1.25, glow);
            // A white glint on metal.
            if ((kind > 2.9 && kind < 3.5) || (kind > 4.9 && kind < 6.5) || (kind > 9.9 && kind < 10.5) || kind == 30.0) col = mix(col, vec3(1.0, 0.98, 0.9), 0.75 * lit * step(0.93, dot(n, normalize(sun - d))));
            col = mix(col, vec3(0.96, 0.74, 0.52), 0.55 * smoothstep(9.0, 34.0, far));
        }
        // Ink. The line is a little thicker in some places, as from a real pen.
        float wide = (0.9 + 0.7 * vnoise(at * 14.0)) * mix(1.25, 0.8, smoothstep(6.0, 22.0, far));
        float ink = max(edge(at, vec2(px.x * wide, 0.0), far, n), edge(at, vec2(0.0, px.y * wide), far, n));
        ink = max(ink, max(edge(at, px * wide * 0.8, far, n), edge(at, px * vec2(wide, -wide) * 0.8, far, n)));
        col = mix(col, vec3(0.055, 0.03, 0.06), ink);
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { u_view: float4 }

var write = gfx::Pipeline { 0 };
var ink = gfx::Pipeline { 0 };

export "toon-outline" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if write.id == 0 {
        write = screen_shader(WRITE);
        ink = screen_shader(INK);
    }
    let angle = if hover { (80.0 - px) / 80.0 * 0.6 } else { 0.28 * sin(time * 0.38 - 0.6) };
    let numbers = Numbers {
        float4 { time as f32, number_control("threshold", 0.03) as f32, if toggle("creases") { 1.0 } else { 0.0 }, angle as f32 },
    };
    keep_pass(write, 0, numbers, 0);
    smooth_begin();
    gfx::bind(ink);
    gfx::bind_texture(gfx::FRAGMENT, 0, kept.places, kept.exact);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    smooth_end();
}
