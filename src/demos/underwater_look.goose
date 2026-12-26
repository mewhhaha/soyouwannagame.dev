namespace underwater_look_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// A little yellow submarine follows a reef down into the deep. The whole sea is one distance field.
// Sunlight loses red, then green, on its way down to each surface and again on its way to the camera.
// The lamp's light only has a short way to go, so it brings the colours back.

let SPEED = 2.3;      // metres each second
let SPAN = 50.6;      // the sea floor repeats after this many metres, which takes 22 seconds
let TURN = 2.0 * PI / SPAN;

let OCEAN_FS = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;   // time, camx, depth, clarity
        vec4 u_lamp;   // aim x, aim y, aim z, how high the floor is under the submarine
        vec4 u_flags;  // colour, lamp_on, snow, light
    };
    const float TURN = 0.12417363;
    const vec3 LOSS = vec3(0.070, 0.030, 0.019);   // light lost for every metre
    const vec3 LAMP_AT = vec3(1.22, -0.22, 0.0);
    """, sculpt::TOOLS, sculpt::NATURE, """
    float slope_at(float x) { return -4.6 * (1.0 - cos(x * TURN)); }
    // Positions are measured from the submarine. The world slides past under it.
    float bed(vec2 q) {
        float x = q.x + u_time.y;
        float h = slope_at(x) - u_lamp.w - 1.75;
        h += 0.34 * sin(x * TURN * 7.0 + 1.0) * sin(q.y * 0.7 + 2.0) + 0.22 * sin(x * TURN * 12.0) * cos(q.y * 0.9);
        h += smoothstep(2.2, 8.0, q.y) * (1.5 + 1.5 * sin(x * TURN * 4.0 + 0.6 * q.y));
        return h;
    }

    // The submarine: 1 yellow paint, 2 red paint, 3 glass, 4 brass, 5 dark, 6 lamp glass.
    void submarine(inout vec2 hit, vec3 p) {
        float d = length(p - vec3(-0.1, 0.1, 0.0)) - 1.75;
        if (d > 0.3) { near(hit, d, 1.0); return; }
        float x = p.x < 0.0 ? p.x * 0.78 : p.x;
        d = egg(vec3(x, p.y, p.z), vec3(1.05, 0.52, 0.50));
        d = blend(d, box(p - vec3(-0.05, 0.56, 0.0), vec3(0.34, 0.24, 0.17), 0.14), 0.12);
        float glass = length(p - vec3(0.72, 0.03, 0.0)) - 0.43;
        near(hit, d, 1.0);
        near(hit, glass, 3.0);
        near(hit, length(vec2(length(p.yz - vec2(0.03, 0.0)) - 0.415, p.x - 0.62)) - 0.045, 4.0);
        // Seams with rivets, and the rail on the tower.
        vec3 q = p;
        for (int i = 0; i < 2; i++) {
            float at = i == 0 ? 0.18 : -0.62, r = i == 0 ? 0.515 : 0.455;
            near(hit, length(vec2(length(p.yz * vec2(0.96, 1.0)) - r, p.x - at)) - 0.022, 4.0);
        }
        near(hit, hoop(p - vec3(-0.05, 0.80, 0.0), 0.2, 0.03), 4.0);
        near(hit, limb(p, vec3(-0.05, 0.7, 0.0), vec3(-0.05, 1.18, 0.0), 0.04, 0.04), 4.0);
        near(hit, limb(p, vec3(-0.05, 1.18, 0.0), vec3(0.16, 1.18, 0.0), 0.05, 0.06), 4.0);
        // Portholes.
        q = vec3(abs(p.x + 0.22) - 0.26, p.y - 0.03, abs(p.z) - 0.49);
        d = length(q.xy);
        near(hit, max(abs(length(vec2(d - 0.13, q.z)) - 0.0) - 0.035, -1.0), 4.0);
        near(hit, max(d - 0.12, abs(q.z) - 0.02), 7.0);
        // Fins and rudder.
        q = vec3(p.x + 1.12, p.y, abs(p.z));
        near(hit, max(box(q - vec3(0.0, 0.0, 0.34), vec3(0.2, 0.025, 0.3), 0.02), q.x + q.z * 0.5 - 0.34), 2.0);
        q = vec3(p.x + 1.14, abs(p.y), p.z);
        near(hit, max(box(q - vec3(0.0, 0.34, 0.0), vec3(0.2, 0.32, 0.025), 0.02), q.x + q.y * 0.5 - 0.36), 2.0);
        near(hit, box(vec3(p.x, p.y + 0.56, abs(p.z) - 0.24), vec3(0.62, 0.035, 0.05), 0.03), 2.0);
        near(hit, limb(vec3(abs(p.x) - 0.35, p.y, abs(p.z)), vec3(0.0, -0.4, 0.2), vec3(0.0, -0.56, 0.24), 0.03, 0.03), 5.0);
        // Propeller in its ring.
        q = p - vec3(-1.5, 0.0, 0.0);
        near(hit, length(vec2(length(q.yz) - 0.3, q.x)) - 0.03, 4.0);
        near(hit, limb(p, vec3(-1.2, 0.0, 0.0), vec3(-1.56, 0.0, 0.0), 0.08, 0.05), 5.0);
        q.yz = turn(u_time.x * 9.0) * q.yz;
        float a = atan(q.z, q.y), wedge = 2.0943951;
        a = mod(a + wedge * 0.5, wedge) - wedge * 0.5;
        vec2 l = length(q.yz) * vec2(cos(a), sin(a));
        near(hit, max(egg(vec3(l.x - 0.14, l.y, q.x + l.y * 0.5), vec3(0.15, 0.075, 0.03)), -1.0) * 0.7, 4.0);
        // The headlamp under the chin.
        near(hit, limb(p, vec3(0.9, -0.28, 0.0), LAMP_AT - vec3(0.10, 0.0, 0.0), 0.09, 0.12), 5.0);
        near(hit, length(p - LAMP_AT) - 0.1, 6.0);
    }

    vec2 scene(vec3 p) {
        // 10 sand, 11 rock, 12 pink, 13 orange, 14 purple, 15 teal, 16 kelp, 17 yellow fish, 18 old stone, 19 wreck.
        float ground = bed(p.xz);
        vec2 hit = vec2((p.y - ground) * 0.75, 10.0);
        submarine(hit, p);
        float wx = p.x + u_time.y;
        // Rows of growing things. Each square of sea floor has one of them.
        if (p.y < ground + 3.6) {
            vec2 cell = vec2(1.6866667, 2.0);
            vec2 at = vec2(wx, p.z + 0.4), id = floor(at / cell);
            vec2 local = at - (id + 0.5) * cell;
            float who = hash21(mod(id.x, 30.0) * vec2(1.0, 3.0) + id.y * 17.0 + 3.0), more = fract(who * 37.0);
            vec3 q = vec3(local.x - 0.3 * (more - 0.5), 0.0, local.y - 0.5 * (fract(who * 91.0) - 0.5));
            vec2 middle = vec2(p.x - q.x, p.z - q.z);
            q.y = p.y - bed(middle) + 0.08;
            float edge = min(cell.x * 0.5 - abs(local.x), cell.y * 0.5 - abs(local.y)) + 0.12;
            float d = 1e5, kind = 11.0;
            if (id.y > -2.0 && id.y < 4.0 && !(id.y < 0.0 && who > 0.5)) {
                float reach = length(q.xz) - 0.75;
                if (reach > 0.5) d = reach;
                else {
                if (id.y < 0.0) q *= 1.7;
                if (who < 0.24) { d = staghorn(q, 0.30 + 0.14 * more, 0.07); kind = more < 0.33 ? 12.0 : more < 0.66 ? 13.0 : 15.0; }
                else if (who < 0.40) {
                    d = egg(q, vec3(0.62, 0.5 + 0.4 * more, 0.55));
                    if (d < 0.4) d += 0.07 * sin(q.x * 8.0) * sin(q.y * 7.0 + 1.0) * sin(q.z * 9.0);
                    d *= 0.7;
                    near(hit, d, 11.0);
                    vec3 c = q - vec3(-0.1, 0.45 + 0.4 * more, -0.1);
                    d = staghorn(c, 0.18, 0.045); kind = more < 0.5 ? 14.0 : 13.0;
                } else if (who < 0.52) {
                    for (int i = 0; i < 4; i++) {
                        float fi = float(i);
                        vec3 c = q - vec3(0.24 * sin(fi * 2.3 + more * 6.0), 0.3 + 0.1 * fi, 0.2 * cos(fi * 2.9));
                        c.xy = turn(0.2 * sin(fi * 4.0)) * c.xy;
                        d = min(d, max(can(c, 0.11 + 0.03 * c.y, 0.5, 0.05), -limb(c, vec3(0.0, 0.2, 0.0), vec3(0.0, 0.9, 0.0), 0.06, 0.09)));
                    }
                    kind = more < 0.6 ? 14.0 : 13.0; d *= 0.85;
                } else if (who < 0.80) {
                    // Kelp: tall ribbons that lean with the swell, more the higher they get.
                    for (int i = 0; i < 3; i++) {
                        float fi = float(i), tall = 2.0 + 1.4 * fract(more * 7.0 + fi * 0.37);
                        float k = clamp(q.y / tall, 0.0, 1.0);
                        vec3 c = q - vec3(0.26 * (fi - 1.0) + 0.5 * k * k * sin(u_time.x * 0.8 + wx * 0.0 + id.x * 1.7 + fi) + 0.07 * sin(q.y * 4.0 - u_time.x * 1.5 + fi * 2.0), 0.0, 0.16 * sin(fi * 5.0));
                        float wide = 0.13 * sqrt(max(1.0 - k, 0.0)) * (0.75 + 0.25 * sin(q.y * 9.0 + fi));
                        d = min(d, max(length(vec2(max(abs(c.x) - wide, 0.0), c.z)) - 0.02, q.y - tall) * 0.55);
                    }
                    kind = 16.0;
                } else if (who < 0.9) { d = egg(q, vec3(0.42, 0.3, 0.4)) + 0.02 * sin(atan(q.z, q.x) * 14.0); kind = 15.0; d *= 0.8; }
                if (id.y < 0.0) d /= 1.7;
                }
            }
            near(hit, min(d, max(edge, 0.12)), d < edge ? kind : 0.0);
        }
        // Landmarks: broken columns in the deep, and the ribs of a wreck on the way back up.
        float lx = mod(wx - 25.3 + 25.3, 50.6) - 25.3;
        vec3 q = vec3(lx, p.y - (slope_at(25.3) - u_lamp.w - 1.75), p.z - 5.4);
        if (abs(lx) < 9.0) {
            float d = 1e5;
            for (int i = 0; i < 4; i++) {
                float fi = float(i), tall = i == 0 ? 5.2 : i == 1 ? 5.2 : i == 2 ? 2.6 : 4.1;
                vec3 c = q - vec3(-4.2 + 2.7 * fi, 1.0, 0.0);
                d = min(d, can(c - vec3(0.0, tall * 0.5, 0.0), 0.46 - 0.05 * clamp(c.y / tall, 0.0, 1.0) + 0.03 * abs(sin(atan(c.z, c.x) * 7.0)), tall * 0.5, 0.05));
                d = min(d, box(c - vec3(0.0, tall + 0.12, 0.0), vec3(0.66, 0.16, 0.66), 0.04));
            }
            d = min(d, box(q - vec3(-2.85, 6.55, 0.0), vec3(2.2, 0.28, 0.6), 0.05));
            vec3 h = q - vec3(-2.85, 6.8, 0.0);
            d = min(d, max(h.y * 0.9 + abs(h.x) * 0.36 - 0.85, max(-h.y, abs(h.z) - 0.55)));
            near(hit, d * 0.85, 18.0);
        } else near(hit, abs(lx) - 7.5, 0.0);
        lx = mod(wx - 40.0 + 25.3, 50.6) - 25.3;
        q = vec3(lx, p.y - (slope_at(40.0) - u_lamp.w - 1.75) - 1.6, p.z - 5.6);
        if (abs(lx) < 7.0) {
            q.xy = turn(0.16) * q.xy;
            q.yz = turn(0.35) * q.yz;
            float f = clamp(q.x / 4.4, -1.0, 1.0), wide = 1.35 * sqrt(max(1.0 - f * f, 0.0)) + 0.05;
            float hull = length(vec2(q.z / wide, (q.y - 1.0) / 2.0)) - 1.0;
            float skin = max(abs(hull) * wide * 0.5 - 0.06, q.y - 1.0 - 0.7 * f * f);
            float ribs = abs(mod(q.x, 0.62) - 0.31) - 0.09;
            float planks = max(skin, min(q.y + 0.1 - 0.4 * sin(q.x * 2.3), 9.0));
            float d = min(max(skin, ribs), planks);
            d = max(d, abs(q.x) - 4.4);
            d = min(d, limb(q, vec3(0.4, -0.5, 0.0), vec3(-0.9, 4.2, 0.5), 0.15, 0.08));
            d = min(d, limb(q, vec3(-1.9, 2.7, -0.7), vec3(0.7, 3.2, 1.3), 0.07, 0.07));
            near(hit, d * 0.6, 19.0);
        } else near(hit, abs(lx) - 5.8, 0.0);
        // A school that circles the reef.
        q = p - vec3(2.6 * sin(u_time.x * 0.23), 0.9 + 0.3 * sin(u_time.x * 0.4), 3.4);
        float side = cos(u_time.x * 0.23) > 0.0 ? 1.0 : -1.0, d = box(q, vec3(1.9, 0.75, 0.85), 0.0);
        if (d > 0.3) near(hit, d, 0.0);
        else {
            vec3 cell = vec3(0.72, 0.5, 0.7), id = clamp(floor(q / cell + 0.5), vec3(-2.0, -1.0, -1.0), vec3(2.0, 1.0, 1.0));
            q -= id * cell;
            float h = hash21(id.xy * 7.0 + id.z * 31.0);
            q -= 0.46 * (vec3(h, fract(h * 17.0), fract(h * 41.0)) - 0.5);
            q.x *= side;
            near(hit, fish(q * 1.9, u_time.x * 9.0 + h * 20.0, 0.14) / 1.9 * 0.6, 17.0);
        }
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 paint_of(float kind, vec3 p, vec3 n) {
        float wx = p.x + u_time.y;
        if (kind < 1.5) return vec3(1.0, 0.62, 0.03);
        if (kind < 2.5) return vec3(0.82, 0.05, 0.03);
        if (kind < 3.5) return vec3(0.08, 0.20, 0.24);
        if (kind < 4.5) return vec3(0.95, 0.62, 0.24);
        if (kind < 5.5) return vec3(0.10, 0.09, 0.09);
        if (kind < 10.5) return mix(vec3(0.74, 0.62, 0.42), vec3(0.34, 0.28, 0.20), smoothstep(0.35, 0.65, fbm(vec2(wx, p.z) * 0.8))) * (0.85 + 0.3 * sin(wx * 9.0 + 3.0 * sin(p.z * 2.0)) * 0.3);
        if (kind < 11.5) return mix(vec3(0.20, 0.14, 0.13), vec3(0.46, 0.18, 0.24), vnoise(vec2(wx, p.y) * 5.0));
        if (kind < 12.5) return vec3(1.0, 0.20, 0.38);
        if (kind < 13.5) return vec3(1.0, 0.42, 0.06);
        if (kind < 14.5) return vec3(0.60, 0.20, 0.90);
        if (kind < 15.5) return vec3(0.10, 0.72, 0.56);
        if (kind < 16.5) return vec3(0.24, 0.44, 0.06);
        if (kind < 17.5) return vec3(1.0, 0.76, 0.08);
        if (kind < 18.5) return mix(vec3(0.62, 0.57, 0.46), vec3(0.20, 0.34, 0.18), smoothstep(0.42, 0.68, fbm(vec2(wx + p.z, p.y) * 1.8)));
        return mix(vec3(0.34, 0.20, 0.11), vec3(0.16, 0.26, 0.14), smoothstep(0.45, 0.7, fbm(vec2(wx, p.y) * 2.2)));
    }
    // The colour open water has in this direction, at this depth.
    vec3 open_water(vec3 d, vec3 daylight) {
        return daylight * mix(vec3(0.015, 0.14, 0.22), vec3(0.10, 0.62, 0.72), smoothstep(-0.7, 0.75, d.y));
    }
    float cone(vec3 way) { return smoothstep(0.900, 0.975, dot(way, u_lamp.xyz)); }

    void main() {
        float when = u_time.x, clear = max(u_time.w, 0.1);
        bool true_colour = u_flags.x > 0.5, lamp_on = u_flags.y > 0.5, drift = u_flags.z > 0.5, rays_on = u_flags.w > 0.5;
        vec2 s = (uv - 0.5) * vec2(1.6, -1.0);
        vec3 o = vec3(0.55, 0.75, -5.6);
        vec3 d = normalize(vec3(s.x, s.y - 0.10, 0.92));
        d.xz = turn(0.05) * d.xz;
        float deep = u_time.z;                        // metres down to the submarine
        vec3 loss = LOSS / clear;
        vec3 to_sun = normalize(vec3(-0.30, 0.86, -0.42));
        vec3 daylight = true_colour ? exp(-loss * max(deep - 3.0, 0.0) * vec3(1.0, 1.25, 1.35)) * 0.95 : vec3(1.0);

        float roof = d.y > 0.0 ? (deep - o.y) / d.y : 1e5;
        vec2 hit = march(o, d, 2.0, min(roof, 26.0), 120);
        vec3 back_water = open_water(d, daylight), col = back_water;
        if (hit.y > 0.5) {
            vec3 p = o + d * hit.x, n = facing(p, 0.0025 * hit.x);
            vec3 paint = paint_of(hit.y, p, n);
            float open = (dot(n, to_sun) > 0.0 ? shadow(p + n * 0.03, to_sun, 4.0, 7.0) : 0.0), ao = corners(p, n, 0.09);
            float below = deep - p.y;
            vec3 sun_left = true_colour ? exp(-loss * max(below - 3.0, 0.0) * vec3(1.0, 1.2, 1.3)) : vec3(1.0);
            float net = rays_on ? 0.5 + 1.8 * caustic((vec2(p.x + u_time.y, p.z) + vec2(0.35, 0.5) * p.y) * 0.13, when * 0.5) * exp(-below * 0.035) : 0.8;
            vec3 lit = sun_left * (vec3(2.5, 2.3, 1.9) * net * open * max(dot(n, to_sun), 0.0) + vec3(0.30, 0.42, 0.50) * ao * (0.65 + 0.35 * n.y));
            if (hit.y > 15.5 && hit.y < 16.5) lit += sun_left * vec3(0.7, 0.8, 0.4) * max(-dot(n, to_sun), 0.0);
            col = paint * lit;
            vec3 mirror = reflect(d, n);
            if (hit.y < 4.5) {
                float gloss = hit.y > 2.5 && hit.y < 3.5 ? 1.0 : 0.35;
                float fres = 0.05 + 0.95 * pow(1.0 - max(dot(n, -d), 0.0), 5.0);
                col += gloss * daylight * (open_water(mirror, vec3(1.0)) * (fres + 0.05) * 1.6 + vec3(1.6) * shine(n, -d, to_sun, 0.22) * 0.35);
            }
            // The cabin is lit from inside.
            if (hit.y > 2.5 && hit.y < 3.5) col += vec3(1.0, 0.60, 0.22) * (0.30 + 0.5 * smoothstep(0.3, 0.0, length(p.xy - vec2(0.78, -0.02))));
            if (hit.y > 6.5 && hit.y < 7.5) col = vec3(1.7, 1.05, 0.42);
            if (hit.y > 5.5 && hit.y < 6.5) col = lamp_on ? vec3(6.0, 5.4, 4.2) : vec3(0.4);
            if (lamp_on) {
                vec3 way = p - LAMP_AT;
                float far = length(way);
                way /= far;
                float beam = cone(way) * max(dot(n, -way), 0.0) * 24.0 / (1.0 + far * far) * shadow(p + n * 0.03, -way, far - 0.3, 14.0);
                // Out and back, a few metres each: hardly any red is lost.
                col += paint * vec3(1.0, 0.90, 0.72) * beam * (true_colour ? exp(-loss * far) : vec3(1.0));
            }
            if (true_colour) {
                vec3 lets = exp(-(loss * 0.8 + 0.050 / clear) * max(hit.x - 5.2, 0.0));
                col = mix(back_water, col, lets);
            }
        } else if (roof < 60.0) {
            // The surface, seen from below.
            vec3 p = o + d * roof;
            vec2 w = vec2(p.x + u_time.y, p.z) * 0.8;
            float gleam = vnoise(w * vec2(1.0, 2.0) + when * 0.6) * vnoise(w * vec2(2.3, 3.1) - when * 0.5);
            float net = pow(1.0 - abs(2.0 * vnoise(w * 1.6 + 1.4 * vnoise(w * 1.2 + when * 0.3) + when * 0.2) - 1.0), 7.0);
            vec3 top = mix(vec3(0.05, 0.48, 0.62), vec3(0.75, 1.0, 0.98), smoothstep(0.12, 0.55, gleam) * 0.8 + net * 0.5);
            col = mix(back_water, top * 1.1, exp(-(true_colour ? 0.065 : 0.02) * roof / clear));
        }

        // Soft beams from above, and the lamp's own beam, both added up along the ray.
        float near_by = min(hit.x, 13.0), jitter = 0.35 + 0.3 * fract(52.98 * fract(dot(gl_FragCoord.xy, vec2(0.0671, 0.00584))));
        float beams = 0.0, glow_sum = 0.0;
        for (int i = 0; i < 14; i++) {
            vec3 p = o + d * near_by * (float(i) + jitter) / 14.0;
            if (rays_on) {
                vec2 q = vec2(p.x + u_time.y + 0.35 * p.y, p.z + 0.5 * p.y);
                float v = vnoise(q * 0.75 + vec2(when * 0.10, 0.0)) * vnoise(q * 1.9 - vec2(0.0, when * 0.13));
                beams += smoothstep(0.20, 0.60, v) * exp(0.10 * min(p.y - 3.0, 0.0));
            }
        }
        col += daylight * vec3(0.32, 0.85, 0.80) * beams / 14.0 * (true_colour ? 0.45 : 0.3) * smoothstep(75.0, 8.0, deep);
        if (lamp_on) {
            for (int i = 0; i < 14; i++) {
                float t = 3.4 + 5.4 * (float(i) + jitter) / 14.0;
                if (t > hit.x) break;
                vec3 way = o + d * t - LAMP_AT;
                float far = length(way);
                glow_sum += cone(way / far) / (0.5 + far * far * 0.55) * exp(-far * 0.18);
            }
            col += vec3(0.62, 0.92, 0.95) * glow_sum * 0.055;
            vec3 to_lamp = LAMP_AT - o;
            float off = length(cross(d, to_lamp));
            col += vec3(1.0, 0.92, 0.72) * (0.05 / (0.02 + off * off * 5.0)) * 0.35;
        }

        // Marine snow: a few sheets of specks at different distances, all left behind by the submarine.
        if (drift) {
            for (int i = 0; i < 5; i++) {
                float fi = float(i), z = 2.2 + 1.7 * fi;
                if (z > hit.x * d.z) break;
                vec3 p = o + d * z / d.z;
                vec2 q = vec2(p.x + u_time.y + 0.25 * sin(when * 0.5 + fi), p.y + u_lamp.w + when * 0.10 + 0.15 * sin(when * 0.7 + fi * 2.0)) * (2.0 - 0.14 * fi) + fi * 9.7;
                vec2 id = floor(q), f = fract(q) - 0.5;
                float h = hash21(id + fi * 31.0);
                f -= 0.6 * (vec2(fract(h * 23.0), fract(h * 57.0)) - 0.5);
                float speck = smoothstep(0.055 + 0.03 * fract(h * 71.0), 0.0, length(f)) * step(h, 0.62);
                vec3 way = p - LAMP_AT;
                float far = length(way), caught = lamp_on ? cone(way / far) * 5.0 / (1.0 + far * far * 0.5) : 0.0;
                col += speck * (daylight * vec3(0.30, 0.50, 0.50) + vec3(0.05, 0.09, 0.10) + vec3(1.0, 0.92, 0.76) * caught);
            }
        }
        if (!true_colour) col *= vec3(0.42, 0.70, 0.95);
        col = film(vivid(col * 1.1, 1.18));
        color = vec4(col + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers {
    u_time: float4,
    u_lamp: float4,
    u_flags: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

export "underwater-look" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(OCEAN_FS);
        built = true;
    }

    let colour = toggle("colour");
    let lamp_on = toggle("lamp");
    let drift = toggle("snow");
    let light = toggle("light");
    let clarity = number_control("clarity", 1.0);

    let camx = time * SPEED;
    let fall = 1.0 - cos(camx * TURN);        // 0 in the shallows, 2 at the bottom of the dive
    let depth = 4.6 + 27.0 * fall;

    // The headlamp sweeps slowly, or follows the pointer.
    var ax = cos(0.42 + 0.26 * sin(time * 0.5));
    var ay = 0.0 - sin(0.42 + 0.26 * sin(time * 0.5));
    if hover {
        let dx = px - 90.0;
        let dy = py - 59.0;
        let len = hypot(dx, dy);
        if len > 4.0 {
            ax = dx / len;
            ay = 0 - dy / len;
        }
    }
    let az = 0.42;
    let len = sqrt(1.0 + az * az);

    fill_screen_smooth(effect, Numbers {
        float4 { time as f32, camx as f32, depth as f32, clarity as f32 },
        float4 { (ax / len) as f32, (ay / len) as f32, (az / len) as f32, (-4.6 * fall) as f32 },
        float4 {
            if colour { 1.0 } else { 0.0 },
            if lamp_on { 1.0 } else { 0.0 },
            if drift { 1.0 } else { 0.0 },
            if light { 1.0 } else { 0.0 },
        },
    });
}
