namespace waterline_crossing_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// A swimmer's camera at the surface of a lagoon. Both worlds are real 3D scenes made of distance fields:
// an island with stilt huts above, a reef with fish and a turtle below. Each pixel decides on its own
// which of the two it is in, and that is what draws the waterline across the lens.

let LOOP = 13.0;
let LEAD = 1.2;

var manual = false;
var last_slider = 0.0;
var last_time = 0.0;
var was_below = false;
var emerge_t = -100.0;
var sub_t = -100.0;

fn wave_cpu(ru: f64, tm: f64) -> f64 {
    return 0.0022 * sin(ru * 0.09 + tm * 1.3) + 0.0012 * sin(ru * 0.23 - tm * 1.8 + 1.0);
}

let WATERLINE_FS = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_cam;   // time, ch, roll, since_emerge
        vec4 u_ctl;   // since_dive, per_pixel, wet, centre_diff
    };
    const float S_RAY = 0.0165;
    const float K_LENS = 0.0016;
    const float PITCH = 0.16;
    const float BED = 2.6;
    const vec3 TO_SUN = vec3(-0.443, 0.739, 0.507);
    """, sculpt::TOOLS, sculpt::NATURE, """
    bool diving = false;  // which of the two worlds the rays are in

    // Dynamic water surface height across the lens, in metres.
    float surf_wave(float ru, float tm) {
        return 0.0022 * sin(ru * 0.09 + tm * 1.3)
             + 0.0012 * sin(ru * 0.23 - tm * 1.8 + 1.0)
             + 0.00045 * sin(ru * 0.47 + tm * 2.6 - 0.5);
    }

    // ---- above ----
    // A hut on stilts: 13 planks, 14 thatch, 15 warm window, 16 white wall.
    void hut(inout vec2 hit, vec3 p) {
        float near_by = box(p - vec3(0.0, 1.8, 0.0), vec3(2.3, 2.6, 2.0), 0.0);
        if (near_by > 0.5) { near(hit, near_by, 13.0); return; }
        near(hit, box(p - vec3(0.0, 0.72, 0.0), vec3(2.0, 0.07, 1.7), 0.02), 13.0);
        vec3 q = vec3(abs(p.x) - 1.7, p.y + 0.6, abs(p.z) - 1.4);
        near(hit, max(length(q.xz) - 0.09, abs(q.y) - 1.35), 13.0);
        near(hit, box(vec3(abs(p.x) - 1.93, p.y - 1.15, p.z), vec3(0.03, 0.03, 1.6), 0.01), 13.0);
        near(hit, box(p - vec3(0.0, 1.45, 0.15), vec3(1.35, 0.75, 1.1), 0.03), 16.0);
        near(hit, box(vec3(abs(p.x) - 0.62, p.y - 1.52, p.z + 0.96), vec3(0.3, 0.34, 0.03), 0.02), 15.0);
        near(hit, box(vec3(abs(abs(p.x) - 0.62), p.y - 1.52, p.z + 1.0), vec3(0.025, 0.36, 0.03), 0.01), 13.0);
        q = p - vec3(0.0, 2.0, 0.1);
        float slope = max(abs(q.x) * 0.62, abs(q.z) * 0.72) * 0.86 + q.y * 0.62 - 0.98;
        slope += 0.018 * sin(q.x * 31.0 + q.z * 9.0) * sin(q.z * 33.0) + 0.03 * abs(fract(q.y * 2.6) - 0.5);
        near(hit, max(slope, -q.y) * 0.8, 14.0);
    }

    // A small wooden sailing boat: 13 planks, 17 sail, 18 red paint.
    void sloop(inout vec2 hit, vec3 p) {
        float near_by = length(p - vec3(0.0, 2.0, 0.0)) - 3.3;
        if (near_by > 0.5) { near(hit, near_by, 13.0); return; }
        p.xy = turn(0.035 * sin(u_cam.x * 1.1)) * p.xy;
        float along = clamp(p.x / 1.9, -1.0, 1.0), wide = 0.55 * (1.0 - along * along * (along > 0.0 ? 1.0 : 0.45));
        float rail = 0.42 + 0.22 * along * along;
        float d = max(length(vec2(p.z / max(wide, 0.05), (p.y - rail) / 0.75)) - 1.0, p.y - rail) * 0.4;
        d = max(d, abs(p.x) - 1.9);
        near(hit, d, p.y > rail - 0.13 ? 13.0 : 18.0);
        near(hit, limb(p, vec3(0.2, 0.3, 0.0), vec3(0.2, 4.4, 0.0), 0.05, 0.03), 13.0);
        near(hit, limb(p, vec3(0.2, 0.95, 0.0), vec3(-1.7, 0.9, 0.0), 0.035, 0.03), 13.0);
        float up = clamp((p.y - 1.0) / 3.2, 0.0, 1.0);
        float belly = 0.28 * sin(up * 3.0) * smoothstep(0.1, -0.8, p.x);
        d = max(abs(p.z - belly) - 0.02, max(p.x - 0.15, max(1.0 - p.y, -(p.x - 0.15) - 1.75 * pow(1.0 - up, 0.75))));
        near(hit, d * 0.7, 17.0);
        up = clamp((p.y - 0.8) / 2.9, 0.0, 1.0);
        d = max(abs(p.z - 0.2 * sin(up * 3.0)) - 0.02, max(0.25 - p.x, max(0.8 - p.y, p.x - 0.25 - 1.45 * (1.0 - up))));
        near(hit, d * 0.7, 17.0);
    }

    float island(vec2 p) {
        vec2 q = p - vec2(13.0, 25.0);
        float r = length(q * vec2(0.8, 1.0));
        return -0.7 + 2.1 * smoothstep(10.5, 3.0, r) + 0.12 * sin(p.x * 1.1) * sin(p.y * 0.9) * smoothstep(9.0, 5.0, r);
    }

    vec2 dry(vec3 p) {
        vec2 hit = vec2(1e5, 0.0);
        // The island: 1 sand, 2 bushes, 3 rock.
        near(hit, (p.y - island(p.xz)) * 0.8, 1.0);
        vec3 q = p - vec3(15.0, 1.0, 29.0);
        float d = blend(egg(q, vec3(6.0, 2.6, 3.0)), egg(q - vec3(4.0, 1.0, 3.0), vec3(5.0, 3.6, 3.0)), 1.0);
        if (d < 1.0) d += 0.32 * sin(p.x * 2.1) * sin(p.y * 2.6 + 1.0) * sin(p.z * 2.3) + 0.13 * sin(p.x * 5.7) * sin(p.y * 5.1) * sin(p.z * 6.1);
        near(hit, d * 0.6, 2.0);
        q = p - vec3(5.4, -0.1, 19.0);
        d = blend(egg(q, vec3(1.3, 1.0, 1.0)), egg(q - vec3(1.5, -0.1, 0.4), vec3(1.0, 0.6, 0.8)), 0.4);
        if (d < 0.5) d += 0.07 * sin(q.x * 4.0 + q.y * 3.0) * sin(q.z * 5.0 + q.y * 4.0);
        near(hit, d * 0.8, 3.0);
        palm(hit, p - vec3(8.4, 0.4, 19.5), 5.2, -2.0, 0.1, u_cam.x);
        palm(hit, p - vec3(11.0, 0.8, 21.5), 6.6, -1.1, 0.7, u_cam.x);
        palm(hit, p - vec3(13.4, 0.8, 20.5), 5.4, 1.5, 0.4, u_cam.x);
        // Huts and the walkway that joins them.
        q = p - vec3(-9.0, 0.0, 14.5);
        q.xz = turn(-0.42) * q.xz;
        hut(hit, q);
        q = p - vec3(-7.3, 0.0, 22.5);
        q.xz = turn(-0.3) * q.xz;
        hut(hit, q);
        q = p - vec3(-14.5, 0.72, 18.5);
        near(hit, box(q, vec3(10.0, 0.06, 0.55), 0.01), 13.0);
        q.x = mod(q.x, 1.8) - 0.9;
        q.z = abs(q.z) - 0.5;
        near(hit, max(length(q.xz) - 0.07, max(abs(p.y) - 1.35, p.x + 4.6)), 13.0);
        sloop(hit, p - vec3(-1.6, 0.03 * sin(u_cam.x * 1.4), 19.0));
        return hit;
    }

    // ---- below ----
    float seabed(vec2 p) {
        return -BED + 0.18 * sin(p.x * 0.6 + 1.0) * sin(p.y * 0.5) + 0.022 * sin(p.y * 9.0 + 2.2 * sin(p.x * 1.1)) + 0.5 * smoothstep(8.0, 20.0, p.y);
    }

    // 30 shell, 31 skin.
    void turtle(inout vec2 hit, vec3 p) {
        float near_by = length(p) - 1.0;
        if (near_by > 0.3) { near(hit, near_by, 30.0); return; }
        float flap = sin(u_cam.x * 1.7);
        vec3 m = vec3(p.x, p.y, abs(p.z));
        near(hit, max(egg(p, vec3(0.5, 0.2, 0.4)), -p.y - 0.06), 30.0);
        float d = egg(p + vec3(0.0, 0.05, 0.0), vec3(0.46, 0.1, 0.36));
        d = blend(d, limb(p, vec3(0.4, 0.02, 0.0), vec3(0.62, 0.07, 0.0), 0.075, 0.095), 0.05);
        vec3 f = m - vec3(0.26, 0.0, 0.28);
        f.yz = turn(flap * 0.55 - 0.1) * f.yz;
        f.xz = turn(0.55) * f.xz;
        d = blend(d, egg(f - vec3(0.0, 0.0, 0.34), vec3(0.12, 0.028, 0.4)), 0.05);
        f = m - vec3(-0.4, -0.02, 0.22);
        f.xz = turn(0.9 + 0.2 * flap) * f.xz;
        d = blend(d, egg(f - vec3(0.0, 0.0, 0.14), vec3(0.08, 0.025, 0.18)), 0.04);
        near(hit, d * 0.8, 31.0);
    }

    vec2 wet_world(vec3 p) {
        // 20 sand, 21 reef rock, 22 pink coral, 23 cream table coral, 24 brain coral, 25 purple tubes,
        // 27 orange fish, 28 yellow school, 29 blue fish, 30 and 31 the turtle, 32 golden staghorn.
        vec2 hit = vec2((p.y - seabed(p.xz)) * 0.8, 20.0);
        vec3 q;
        float d;
        if (p.y < -0.55) {
            // Two outcrops with a sandy lane between them.
            q = p - vec3(-3.3, -2.5, 4.6);
            d = blend(egg(q, vec3(1.7, 1.15, 1.2)), egg(q - vec3(-1.6, 0.2, 1.2), vec3(1.6, 1.6, 1.3)), 0.5);
            q = p - vec3(3.6, -2.6, 5.4);
            d = min(d, blend(egg(q, vec3(1.6, 1.0, 1.2)), egg(q - vec3(1.7, 0.3, 1.0), vec3(1.5, 1.7, 1.4)), 0.5));
            d = min(d, egg(p - vec3(0.6, -2.75, 9.5), vec3(2.4, 1.1, 1.3)));
            if (d < 0.5) d += 0.10 * sin(p.x * 4.1) * sin(p.y * 4.7 + 1.0) * sin(p.z * 4.3) + 0.04 * sin(p.x * 11.0) * sin(p.y * 9.0) * sin(p.z * 12.0);
            near(hit, d * 0.65, 21.0);
            if (d < 1.4) {
                near(hit, staghorn(p - vec3(-2.75, -1.62, 3.9), 0.26, 0.05), 22.0);
                near(hit, staghorn(p - vec3(2.7, -1.85, 4.7), 0.28, 0.055), 32.0);
                near(hit, staghorn(p - vec3(0.2, -1.8, 9.0), 0.3, 0.06), 22.0);
                q = p - vec3(-3.9, -1.18, 4.4);
                near(hit, min(can(q, 0.62 + 0.03 * sin(atan(q.z, q.x) * 9.0), 0.035, 0.03), limb(q, vec3(0.0, -0.6, 0.0), vec3(0.0), 0.08, 0.16)) * 0.8, 23.0);
                q = p - vec3(4.0, -1.45, 5.2);
                near(hit, min(can(q, 0.72 + 0.03 * sin(atan(q.z, q.x) * 11.0), 0.035, 0.03), limb(q, vec3(0.0, -0.6, 0.0), vec3(0.0), 0.08, 0.18)) * 0.8, 23.0);
                q = p - vec3(-1.7, -2.35, 3.9);
                d = length(q) - 0.46;
                if (d < 0.2) d += 0.025 * sin(q.x * 26.0 + 5.0 * sin(q.y * 8.0)) * sin(q.z * 14.0 + 4.0 * sin(q.x * 7.0));
                near(hit, d * 0.7, 24.0);
                // More growth, so that little bare rock is left.
                near(hit, staghorn(p - vec3(-4.6, -1.05, 5.0), 0.3, 0.06), 34.0);
                near(hit, staghorn(p - vec3(-2.3, -2.0, 4.5), 0.17, 0.045), 32.0);
                near(hit, staghorn(p - vec3(4.6, -0.95, 5.6), 0.3, 0.06), 22.0);
                near(hit, staghorn(p - vec3(2.25, -2.25, 4.6), 0.18, 0.045), 34.0);
                // A red sea fan: a flat disc cut into a net.
                q = p - vec3(-3.35, -1.05, 4.9);
                q.xz = turn(0.3) * q.xz;
                float ring = length(q.xy);
                d = max(abs(q.z + 0.15 * q.x * q.x) - 0.012, ring - 0.52 - 0.05 * sin(atan(q.y, q.x) * 13.0));
                near(hit, max(d, 0.02 - 0.1 * abs(fract(ring * 9.0) - 0.5) * abs(sin(atan(q.x, q.y + 0.6) * 24.0)) * 4.0) * 0.6, 33.0);
                q = p - vec3(1.2, -2.35, 5.2);
                near(hit, min(egg(q, vec3(0.34, 0.26, 0.3)), egg(q - vec3(0.45, -0.1, 0.2), vec3(0.24, 0.18, 0.2))), 24.0);
                q = p - vec3(3.3, -1.9, 4.05);
                for (int i = 0; i < 4; i++) {
                    float fi = float(i);
                    vec3 c = q - vec3(0.2 * sin(fi * 2.3), 0.12 * fi - 0.1, 0.18 * cos(fi * 2.9));
                    c.xy = turn(0.16 * sin(fi * 4.0)) * c.xy;
                    d = max(can(c, 0.085 + 0.02 * c.y, 0.42, 0.04), -limb(c, vec3(0.0, 0.2, 0.0), vec3(0.0, 0.8, 0.0), 0.05, 0.07));
                    near(hit, d * 0.9, 25.0);
                }
            }
        }
        float when = u_cam.x;
        // A school of small yellow fish. Space repeats, so one fish fills the whole school.
        q = p - vec3(2.2 * sin(when * 0.16 + 0.6), -1.25 + 0.12 * sin(when * 0.6), 5.4);
        float side = cos(when * 0.16 + 0.6) > 0.0 ? 1.0 : -1.0;
        d = box(q, vec3(1.65, 0.6, 0.9), 0.0);
        if (d > 0.3) near(hit, d, 28.0);
        else {
            vec3 cell = vec3(0.62, 0.44, 0.66), id = clamp(floor(q / cell + 0.5), vec3(-2.0, -1.0, -1.0), vec3(2.0, 1.0, 1.0));
            q -= id * cell;
            float h = hash21(id.xy * 7.0 + id.z * 31.0);
            q -= 0.26 * (vec3(h, fract(h * 17.0), fract(h * 41.0)) - 0.5);
            q.x *= side;
            near(hit, fish(q * 2.3, when * 9.0 + h * 20.0, 0.13) / 2.3 * 0.6, 28.0);
        }
        // Three bigger ones that swim by close to the lens.
        for (int i = 0; i < 3; i++) {
            float fi = float(i), a = when * (0.2 + 0.03 * fi) + fi * 2.3 + 0.7;
            q = p - vec3(1.9 * sin(a) + 0.5 * fi - 0.5, -0.62 - 0.3 * fi + 0.07 * sin(when + fi), 2.6 + 0.55 * fi);
            d = length(q) - 0.6;
            if (d > 0.2) near(hit, d, 27.0);
            else {
                q.x *= cos(a) > 0.0 ? 1.0 : -1.0;
                near(hit, fish(q * 1.35, when * 7.0 + fi, 0.2) / 1.35 * 0.7, i == 1 ? 29.0 : 27.0);
            }
        }
        q = p - vec3(-1.5 + 1.2 * sin(when * 0.13), -0.75 + 0.1 * sin(when * 0.7), 4.6);
        q.xz = turn(-0.35) * q.xz;
        turtle(hit, q / 1.15);
        return hit;
    }

    vec2 scene(vec3 p) { return diving ? wet_world(p) : dry(p); }
    """, sculpt::RAYS, """
    vec3 heaven(vec3 d) {
        float up = max(d.y, 0.0);
        vec3 col = mix(vec3(0.42, 0.70, 0.88), vec3(0.015, 0.13, 0.48), pow(up, 0.6));
        float s = max(dot(d, TO_SUN), 0.0);
        vec2 puff = puffs(vec3(d.x, up, d.z), TO_SUN, u_cam.x * 0.012, 0.50);
        vec3 fluff = mix(vec3(0.42, 0.52, 0.70), vec3(1.5, 1.42, 1.3), puff.y);
        col = mix(col, fluff, puff.x * 0.92);
        col += vec3(1.0, 0.82, 0.5) * (0.25 * pow(s, 8.0) + 0.6 * pow(s, 90.0) + 30.0 * smoothstep(0.9992, 0.9997, s) * (1.0 - puff.x));
        return col;
    }

    vec3 dry_paint(float kind, vec3 p, vec3 n) {
        if (kind < 1.5) return mix(vec3(0.80, 0.68, 0.46), vec3(0.20, 0.38, 0.08), smoothstep(0.75, 1.15, p.y + 0.3 * vnoise(p.xz * 3.0))) * mix(0.62, 1.0, smoothstep(0.02, 0.22, p.y));
        if (kind < 2.5) return mix(vec3(0.03, 0.13, 0.03), vec3(0.22, 0.40, 0.07), vnoise(p.xy * 5.0 + p.z * 3.0));
        if (kind < 3.5) return vec3(0.32, 0.29, 0.26) * (0.6 + 0.7 * fbm(p.xy * 3.0 + p.z));
        if (kind < 10.5) return vec3(0.36, 0.26, 0.17) * (0.7 + 0.3 * sin(p.y * 14.0));
        if (kind < 11.5) return mix(vec3(0.08, 0.28, 0.04), vec3(0.38, 0.52, 0.08), vnoise(p.xz * 2.0));
        if (kind < 12.5) return vec3(0.22, 0.13, 0.05);
        if (kind < 13.5) return vec3(0.42, 0.27, 0.16) * (0.65 + 0.5 * vnoise(vec2(p.x * 3.0 + p.z * 11.0, p.y * 14.0)));
        if (kind < 14.5) return vec3(0.62, 0.44, 0.22) * (0.55 + 0.7 * vnoise(vec2((p.x + p.z) * 17.0, p.y * 4.0)));
        if (kind < 15.5) return vec3(1.0, 0.62, 0.25);
        if (kind < 16.5) return vec3(0.84, 0.76, 0.62);
        if (kind < 17.5) return vec3(0.95, 0.90, 0.80);
        return vec3(0.62, 0.06, 0.05);
    }

    vec3 light_dry(vec3 o, vec3 d, vec2 hit, bool full) {
        vec3 p = o + d * hit.x, n = facing(p, 0.0015 * hit.x + 0.002);
        vec3 paint = dry_paint(hit.y, p, n);
        float leaf = hit.y > 10.5 && hit.y < 11.5 ? 1.0 : hit.y > 16.5 && hit.y < 17.5 ? 0.6 : 0.0;
        float facing_sun = dot(n, TO_SUN);
        float open = full ? shadow(p + n * 0.03, TO_SUN, 9.0, 9.0) : 1.0;
        float ao = full ? corners(p, n, 0.12) : 1.0;
        vec3 lit = vec3(3.2, 2.6, 1.8) * open * mix(max(facing_sun, 0.0), 0.35 + 0.65 * abs(facing_sun), leaf);
        lit += vec3(0.26, 0.40, 0.62) * ao * (0.65 + 0.35 * n.y);
        lit += vec3(0.20, 0.42, 0.38) * ao * max(-n.y * 0.6 + 0.4, 0.0) * smoothstep(3.0, 0.0, p.y);
        vec3 col = paint * lit;
        if (hit.y > 14.5 && hit.y < 15.5) col = paint * 1.5;
        return mix(col, vec3(0.42, 0.68, 0.86), 1.0 - exp(-0.005 * hit.x));
    }

    // Red light is soaked up first, then green. What is left is the colour of the water.
    vec3 murk(vec3 d) {
        return mix(vec3(0.002, 0.05, 0.13), vec3(0.02, 0.30, 0.42), smoothstep(-0.45, 0.6, d.y));
    }
    const vec3 SOAK = vec3(0.115, 0.050, 0.040);

    vec3 wet_paint(float kind, vec3 p, vec3 n) {
        if (kind < 20.5) return vec3(0.82, 0.72, 0.52) * (0.8 + 0.3 * fbm(p.xz * 5.0));
        if (kind < 21.5) return mix(mix(vec3(0.13, 0.10, 0.10), vec3(0.34, 0.12, 0.18), vnoise(p.xy * 3.0 + p.z)), vec3(0.22, 0.34, 0.12), smoothstep(0.45, 0.7, fbm(p.xz * 3.0)) * max(n.y, 0.0));
        if (kind < 22.5) return vec3(1.0, 0.20, 0.36);
        if (kind < 23.5) return vec3(0.86, 0.46, 0.22);
        if (kind < 24.5) return vec3(0.40, 0.55, 0.16);
        if (kind < 25.5) return vec3(0.52, 0.18, 0.72);
        if (kind < 32.5) return vec3(0.98, 0.56, 0.08);
        return kind < 33.5 ? vec3(0.95, 0.12, 0.10) : vec3(0.10, 0.62, 0.58);
    }

    // Which part of a fish this is can only be told from where it swims, so the pattern is worked out here.
    vec3 fish_paint(float kind, vec3 p) {
        float when = u_cam.x;
        if (kind < 27.5 || kind > 28.5 && kind < 29.5) {
            float best = 9.0;
            vec3 at = vec3(0.0);
            for (int i = 0; i < 3; i++) {
                float fi = float(i), a = when * (0.2 + 0.03 * fi) + fi * 2.3 + 0.7;
                vec3 q = p - vec3(1.9 * sin(a) + 0.5 * fi - 0.5, -0.62 - 0.3 * fi + 0.07 * sin(when + fi), 2.6 + 0.55 * fi);
                q.x *= cos(a) > 0.0 ? 1.0 : -1.0;
                if (length(q) < best) { best = length(q); at = q * 1.35; }
            }
            float eye = length(at.xy - vec2(0.225, 0.045));
            if (eye < 0.017) return vec3(0.01);
            if (eye < 0.03) return vec3(0.9);
            if (kind > 28.5) return at.x < -0.27 ? vec3(1.0, 0.75, 0.05) : mix(vec3(0.02, 0.14, 0.85), vec3(0.01, 0.01, 0.06), smoothstep(0.015, 0.0, abs(length(vec2(at.x * 0.6 + 0.02, at.y - 0.07)) - 0.09) - 0.02));
            float band = min(abs(at.x - 0.12), min(abs(at.x + 0.06), abs(at.x + 0.24)));
            return band < 0.03 ? vec3(0.95) : band < 0.042 ? vec3(0.02) : vec3(1.0, 0.30, 0.02);
        }
        if (kind < 28.5) return vec3(1.0, 0.78, 0.06);
        if (kind < 30.5) {
            vec2 q = p.xz * 7.0;
            q.x += 0.5 * mod(floor(q.y), 2.0);
            vec2 f = abs(fract(q) - 0.5);
            return mix(vec3(0.34, 0.20, 0.06), vec3(0.72, 0.56, 0.24), smoothstep(0.40, 0.47, max(f.x, f.y)));
        }
        return mix(vec3(0.16, 0.26, 0.10), vec3(0.66, 0.62, 0.36), smoothstep(0.5, 0.62, vnoise(p.xz * 17.0 + p.y * 9.0)));
    }

    vec3 light_wet(vec3 o, vec3 d, vec2 hit, float depth) {
        vec3 p = o + d * hit.x, n = facing(p, 0.002 * hit.x + 0.001);
        vec3 paint = hit.y > 26.5 && hit.y < 31.5 ? fish_paint(hit.y, p) : wet_paint(hit.y, p, n);
        vec2 from = p.xz - TO_SUN.xz / TO_SUN.y * p.y;
        float net = caustic(from * 0.16, u_cam.x * 0.55);
        float open = (dot(n, TO_SUN) > 0.0 ? shadow(p + n * 0.02, TO_SUN, 2.6, 6.0) : 0.0);
        vec3 lit = vec3(2.4, 2.1, 1.7) * open * max(dot(n, TO_SUN), 0.0) * (0.45 + 1.7 * net);
        // Light thrown back by the pale sand reaches the sides that face us.
        lit += (vec3(0.18, 0.30, 0.36) * (0.65 + 0.45 * n.y) + vec3(0.72, 0.64, 0.50) * max(0.55 - 0.45 * n.z - 0.2 * n.y, 0.0)) * corners(p, n, 0.06);
        vec3 col = paint * lit + 0.05 * pow(1.0 - max(dot(n, -d), 0.0), 3.0) * vec3(0.4, 0.9, 1.0);
        return mix(murk(d), col, exp(-SOAK * (hit.x + 0.3 * max(depth - p.y, 0.0))));
    }

    vec3 eval_under(vec3 dir, float depth, float tm) {
        diving = true;
        vec3 o = vec3(0.0, -depth, 0.0), col;
        float roof = dir.y > 0.0 ? depth / dir.y : 1e5;
        vec2 hit = march(o, dir, 0.4, min(roof, 24.0), 80);
        if (hit.y > 0.5) col = light_wet(o, dir, hit, depth);
        else if (roof < 24.0) {
            // The surface from below: sky inside Snell's window, a mirror of the reef outside it.
            vec3 s = o + dir * roof;
            vec2 w = s.xz * 3.0;
            float calm = 1.0 / (1.0 + roof * 0.12);
            vec3 n = normalize(vec3(calm * 0.10 * (sin(w.x * 1.7 + tm * 1.9 + sin(w.y)) + 0.6 * sin(w.x * 3.1 - w.y * 2.3 + tm * 2.7)), -1.0, calm * 0.10 * (sin(w.y * 1.9 - tm * 1.6 + sin(w.x * 1.3)) + 0.6 * sin(w.y * 3.7 + w.x * 1.9 - tm * 2.4))));
            vec3 out_way = refract(dir, n, 1.33);
            vec3 back = reflect(dir, n);
            float reach = (BED - depth + roof * 0.0 + 0.3) / max(-back.y, 0.04);
            vec3 floor_at = s + back * reach;
            vec3 mirrored = mix(murk(back), vec3(0.42, 0.62, 0.52) * (0.5 + caustic(floor_at.xz * 0.16, tm * 0.55)), exp(-SOAK * reach * 1.6));
            col = mirrored;
            if (dot(out_way, out_way) > 0.1) {
                float lets = 1.0 - 0.02 - 0.98 * pow(1.0 - clamp(out_way.y, 0.0, 1.0), 5.0);
                col = mix(mirrored, heaven(out_way) * vec3(0.85, 1.0, 1.0), lets);
            }
            col = mix(murk(dir), col, exp(-SOAK * roof));
        } else col = murk(dir);

        // Beams of sun: the bright net on the surface, smeared down along the light.
        float beam = 0.0, end = min(hit.x, 9.0);
        float jitter = 0.4 + 0.2 * fract(52.98 * fract(dot(gl_FragCoord.xy, vec2(0.0671, 0.00584))));
        for (int i = 0; i < 12; i++) {
            vec3 p = o + dir * end * (float(i) + jitter) / 12.0;
            vec2 q = p.xz - TO_SUN.xz / TO_SUN.y * p.y;
            float v = vnoise(q * 1.6 + vec2(tm * 0.16, 0.0)) * vnoise(q * 3.1 - vec2(0.0, tm * 0.2));
            beam += smoothstep(0.22, 0.62, v) * exp(0.28 * p.y);
        }
        return col + vec3(0.12, 0.34, 0.34) * beam / 12.0 * (0.35 + 0.65 * end / 9.0);
    }

    vec3 eval_above(vec3 dir, float height, float tm) {
        diving = false;
        vec3 o = vec3(0.0, height, 0.0);
        float sea = dir.y < 0.0 ? height / -dir.y : 1e5;
        vec2 hit = sea > 3.0 ? march(o, dir, 3.0, min(sea, 70.0), 110) : vec2(sea, 0.0);
        if (hit.y > 0.5) return light_dry(o, dir, hit, true);
        if (sea > 400.0) return heaven(dir);
        vec3 p = o + dir * sea;
        // Ripples close by, fewer and flatter far away where they would only shimmer.
        float calm = 1.0 / (1.0 + sea * 0.10);
        vec2 w = p.xz;
        vec2 tip = vec2(sin(w.x * 2.3 + tm * 1.6 + 1.7 * sin(w.y * 1.1 - tm * 0.7)) + 0.7 * sin(w.x * 5.1 - w.y * 3.3 + tm * 2.4),
                        sin(w.y * 2.7 - tm * 1.4 + 1.5 * sin(w.x * 1.3 + tm * 0.6)) + 0.7 * sin(w.y * 6.1 + w.x * 2.9 - tm * 2.2));
        tip += 1.6 * (vec2(vnoise(w * 9.0 + tm), vnoise(w * 9.0 - tm + 40.0)) - 0.5);
        vec3 n = normalize(vec3(0.055 * calm * tip.x, 1.0, 0.055 * calm * tip.y));
        vec3 back = reflect(dir, n);
        back.y = abs(back.y);
        vec2 seen = march(p, back, 1.0, 45.0, 46);
        vec3 mirrored = seen.y > 0.5 ? light_dry(p, back, seen, false) : heaven(back);
        float fres = 0.02 + 0.98 * pow(1.0 - clamp(dot(n, -dir), 0.0, 1.0), 5.0);
        // Look down through it to the sand.
        vec3 into = refract(dir, n, 0.75);
        float deep = 0.55 + 1.9 * smoothstep(4.0, 14.0, length(p.xz - vec2(13.0, 25.0)) - 6.0);
        float reach = deep / max(-into.y, 0.1);
        vec3 bed = p + into * reach;
        vec3 sand = vec3(0.80, 0.72, 0.52) * (0.62 + 1.1 * caustic(bed.xz * 0.16, tm * 0.55));
        vec3 body = mix(vec3(0.004, 0.17, 0.27), sand, exp(-vec3(0.85, 0.17, 0.14) * reach * 1.2));
        vec3 col = mix(body, mirrored, fres);
        // Foam where the water meets the island.
        float shore = -island(p.xz) + 0.05 * sin(tm * 0.8 + p.x);
        col = mix(col, vec3(0.95), 0.8 * smoothstep(0.16, 0.05, shore) * smoothstep(0.35, 0.6, vnoise(p.xz * 5.0 + tm * 0.2) + 0.25));
        return mix(col, vec3(0.42, 0.68, 0.86), 1.0 - exp(-0.004 * sea));
    }

    void main() {
        float tm = u_cam.x;
        float ch = u_cam.y;
        float roll = u_cam.z;
        float since = u_cam.w;

        float since_dive = u_ctl.x;
        bool per_pixel = u_ctl.y > 0.5;
        bool wet = u_ctl.z > 0.5;
        float centre_diff = u_ctl.w;

        vec2 p = uv * vec2(160.0, 100.0);
        float u = p.x - 80.0;
        float v = 50.0 - p.y;
        float cr = cos(roll);
        float sr = sin(roll);
        float cp = cos(PITCH);
        float sp = sin(PITCH);

        float ru = u * cr - v * sr;
        float rv = v * cr + u * sr;

        // Per-pixel intersection height against the rolling/waving waterline.
        float diff = ch + K_LENS * rv - surf_wave(ru, tm);
        float sd = per_pixel ? (diff / K_LENS) : (centre_diff < 0.0 ? -100.0 : 100.0);
        bool below = sd < 0.0;

        // Wet lens optical distortion: curved meniscus refraction, draining water film & 22 glass droplets.
        vec2 eu_ev = vec2(0.0);
        float shine = 0.0;
        float dark = 1.0;

        if (wet && per_pixel && abs(sd) < 15.0) {
            // Refractive meniscus pulls the image gently across the liquid boundary.
            eu_ev.y += 2.35 * sd / (1.0 + sd * sd * 0.19);
        }

        bool wet_on = wet && since < 2.2;
        if (wet_on && !below) {
            float tc = 0.65 + 1.05 * (p.y / 100.0);
            float film = clamp((tc - since) / 0.55, 0.0, 1.0);
            if (film > 0.0) {
                eu_ev.x += film * 2.1 * sin(p.y * 0.30 + tm * 6.8 + p.x * 0.045);
                eu_ev.y += film * 1.5 * sin(p.x * 0.24 - tm * 5.8 + p.y * 0.11);
                shine += film * 0.055;
            }

            // 22 glistening teardrop glass water droplets running down the lens!
            for (int i = 0; i < 22; i++) {
                float fi = float(i);
                float ts = since - 0.52 * hash11(fi * 3.7 + 0.3);
                float life = 1.05 + 0.72 * hash11(fi * 9.1 + 1.1);
                if (ts > 0.0 && ts < life) {
                    float dx_pos = 5.0 + 150.0 * hash11(fi * 1.9 + 0.5);
                    float y0 = 3.0 + 64.0 * hash11(fi * 5.3 + 0.7);
                    float dy_pos = y0 + 6.5 * ts + 36.0 * ts * ts;
                    float grow = smoothstep(0.0, 0.16, ts);
                    float fade = smoothstep(life, life - 0.32, ts);
                    float r = (1.65 + 2.35 * hash11(fi * 7.7 + 0.2)) * grow * fade;
                    vec2 dd = p - vec2(dx_pos, dy_pos);
                    if (abs(dd.x) < r + 1.0 && dd.y < r * 1.4 && dd.y > y0 - dy_pos - 1.0) {
                        // Teardrop profile: slightly narrower top, plump rounded bottom.
                        float rx = r * (0.76 + 0.12 * clamp(dd.y / max(r, 0.1), -1.0, 1.0));
                        float ry = r * 1.24;
                        float q = (dd.x / rx) * (dd.x / rx) + (dd.y / ry) * (dd.y / ry);
                        if (q < 1.0) {
                            // Inside a droplet: magnified, inverted refraction + glossy rim + bright sun glint.
                            float dome = sqrt(max(1.0 - q, 0.0));
                            eu_ev.x -= dd.x * 1.85;
                            eu_ev.y += dd.y * 1.85;
                            dark *= mix(0.76, 1.0, smoothstep(0.98, 0.58, q));
                            // Upper-left crisp specular glint & soft bottom caustic crescent.
                            vec2 g_off = (dd + vec2(r * 0.24, r * 0.34)) / (r * 0.35);
                            shine += exp(-dot(g_off, g_off) * 1.4) * 0.62 * dome;
                            shine += smoothstep(0.45, 0.92, q) * clamp(dd.y / max(ry, 0.1), 0.0, 1.0) * 0.28;
                        } else if (dd.y < 0.0 && dd.y > y0 - dy_pos && abs(dd.x) < 0.75) {
                            // Thin glistening wet trail behind the sliding droplet.
                            float tw = 1.0 - smoothstep(0.2, 0.75, abs(dd.x));
                            eu_ev.x += dd.x * 1.1 * tw;
                            shine += 0.07 * tw * fade;
                        }
                    }
                }
            }
        }

        float su = u + eu_ev.x;
        float sv = v + eu_ev.y;
        float ru2 = su * cr - sv * sr;
        float rv2 = sv * cr + su * sr;

        // Primary view ray through lens pixel.
        float rx = ru2 * S_RAY;
        float uc = rv2 * S_RAY;
        vec3 dir = normalize(vec3(rx, uc * cp + sp, cp - uc * sp));

        vec3 col;
        if (below) {
            // Underwater gentle refraction wobble.
            dir.x += 0.011 * sin(rv2 * 0.34 + tm * 2.6);
            dir.y += 0.009 * sin(ru2 * 0.29 + tm * 2.1);
            dir = normalize(dir);
            float depth = per_pixel ? max(-diff, 0.0) : max(-centre_diff, 0.0);
            col = eval_under(dir, depth, tm);
        } else {
            float height = per_pixel ? max(diff, 0.02) : max(centre_diff, 0.02);
            col = eval_above(dir, height, tm);
        }
        col = film(vivid(col, 1.22));

        // Dynamic curved glossy meniscus right along the lens waterline!
        if (wet && per_pixel) {
            float s2 = (sd + 0.65) / 1.05;
            float band = 1.0 / (1.0 + s2 * s2);
            float core_glint = exp(-pow((sd + 0.55) / 0.55, 2.0));
            shine += 0.58 * band + 0.32 * core_glint;
            // Subtle dark total-internal-reflection lip just underneath the curved meniscus.
            float lip_dark = exp(-pow((sd + 2.3) / 0.95, 2.0));
            dark *= (1.0 - 0.26 * lip_dark);
        }

        col = col * dark + (1.0 - col * dark) * vec3(0.88, 0.98, 1.0) * clamp(shine, 0.0, 0.95);

        // Burst of 28 glossy rising bubbles rushing upward across the submerged glass after diving!
        if (wet && below && since_dive < 2.4) {
            for (int i = 0; i < 28; i++) {
                float fi = float(i);
                float ts = since_dive - 0.48 * hash11(fi * 2.3 + 0.1);
                if (ts > 0.0) {
                    float rad = 0.85 + 2.15 * hash11(fi * 6.1 + 0.4);
                    float by = 107.0 - ts * (52.0 + 46.0 * hash11(fi * 4.7 + 0.2));
                    float bx = 7.0 + 146.0 * hash11(fi * 8.3 + 0.6) + 3.0 * sin(by * 0.12 + fi);
                    vec2 bd = p - vec2(bx, by);
                    float d = length(bd) / rad;
                    if (d < 1.15) {
                        float rim = smoothstep(1.08, 0.78, d) * (0.14 + 0.46 * pow(min(d, 1.0), 3.2));
                        float gl = smoothstep(0.42, 0.06, length((bd + vec2(rad * 0.28, rad * 0.28)) / rad)) * 0.82;
                        float fade = clamp(1.0 - (since_dive - 1.6) / 0.8, 0.0, 1.0);
                        float lift = clamp((rim + gl) * fade, 0.0, 0.92);
                        col = mix(col, vec3(0.92, 0.99, 1.0), lift);
                    }
                }
            }
        }

        // Clean anti-banding dither.
        col += (hash21(gl_FragCoord.xy + 5.7) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_cam: float4,
    u_ctl: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

export "waterline-crossing" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(WATERLINE_FS);
        built = true;
    }

    let slider = number_control("height", 0.0);
    let per_pixel = toggle("pixel");
    let wet = toggle("wet");
    if slider != last_slider && time > 0.2 { manual = true; }
    last_slider = slider;

    // Camera height and roll: bobbing by itself, or from the slider, or from the pointer.
    let ph = 6.2831853 * (time + LEAD) / LOOP;
    let s = sin(ph);
    var ch = 0.2 * s * (0.4 + 0.6 * abs(s));
    var roll = 0.07 * sin(time * 0.45 + 1.0);
    let auto = !manual && !hover;
    if hover {
        ch = (50.0 - py) / 50.0 * 0.12;
        roll = (px - 80.0) / 80.0 * 0.3;
    } else if manual {
        ch = slider * 0.2;
    }

    let centre_diff = ch - wave_cpu(0.0, time);
    let below_now = centre_diff < 0.0;
    if time < last_time - 0.001 {
        emerge_t = -100.0;
        sub_t = -100.0;
    } else if was_below && !below_now {
        emerge_t = time;
    } else if !was_below && below_now {
        sub_t = time;
    }
    if auto {
        emerge_t = time - (time + LEAD) % LOOP;
        sub_t = time - (time + LEAD + LOOP * 0.5) % LOOP;
    }
    was_below = below_now;
    last_time = time;
    let since = time - emerge_t;
    let since_dive = time - sub_t;

    fill_screen_smooth(effect, Numbers {
        float4 { time as f32, ch as f32, roll as f32, since as f32 },
        float4 {
            since_dive as f32,
            if per_pixel { 1.0 } else { 0.0 },
            if wet { 1.0 } else { 0.0 },
            centre_diff as f32,
        },
    });
}
