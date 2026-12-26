namespace sprite_stacking_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Everything that stands in this street is a stack of flat drawings. The car has twelve of them.
// Layer i is the same picture as in a flat game, turned to the car's heading, and drawn i steps
// further up the screen. There is no camera and no 3D engine: one pixel asks each layer, from the
// top one down, "is there anything of you here?"
let STREET = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_car;   // x, z, heading, how far apart the layers are drawn
        vec4 u_cfg;   // time, parked, wheel angle
    };
    const float THICK = 0.1;      // each layer is a tenth of a metre of the thing
    const int LAYERS = 26;
    const vec3 SUN = vec3(-0.561, 0.655, -0.505);
    """, sculpt::TOOLS, """
    vec2 path(float a) { return vec2(5.0 * sin(a), -0.6 - 1.8 * sin(2.0 * a)); }

    void tree(inout vec2 hit, vec3 q, float seed) {
        float d = length(q - vec3(0.0, 1.0, 0.0)) - 1.35;
        if (d > 0.3) { near(hit, d, 21.0); return; }
        near(hit, can(q - vec3(0.0, 0.4, 0.0), 0.12, 0.45, 0.02), 20.0);
        for (int i = 0; i < 4; i++) {
            float a = float(i) * 1.9 + seed;
            near(hit, length(q - vec3(0.38 * cos(a), 1.0 + 0.20 * float(i), 0.38 * sin(a))) - 0.52 + 0.05 * sin(q.x * 13.0 + seed) * sin(q.z * 12.0) * sin(q.y * 14.0), 21.0);
        }
    }
    void house(inout vec2 hit, vec3 q, vec3 size, float kind) {
        float d = box(q - vec3(0.0, 1.2, 0.0), vec3(size.x + 0.3, 1.5, size.z + 0.3), 0.0);
        if (d > 0.3) { near(hit, d, kind); return; }
        near(hit, box(q - vec3(0.0, size.y * 0.5, 0.0), vec3(size.x, size.y * 0.5, size.z), 0.04), kind);
        // A striped awning over the shop window, and a parapet with things on the roof.
        near(hit, box(q - vec3(0.0, 0.95 - 0.25 * (-q.z - size.z), -size.z - 0.18), vec3(size.x * 0.82, 0.05, 0.22), 0.02), 24.0);
        near(hit, max(box(q - vec3(0.0, size.y + 0.10, 0.0), vec3(size.x + 0.08, 0.14, size.z + 0.08), 0.02), -box(q - vec3(0.0, size.y + 0.2, 0.0), vec3(size.x - 0.1, 0.2, size.z - 0.1), 0.0)), 25.0);
        near(hit, box(q - vec3(size.x * 0.45, size.y + 0.2, size.z * 0.1), vec3(0.26, 0.22, 0.20), 0.03), 26.0);
        near(hit, can(q - vec3(-size.x * 0.4, size.y + 0.22, 0.1), 0.24, 0.24, 0.03), 27.0);
    }
    // 1 up: the car. 20 up: the street. Cutting this at one height gives one flat drawing.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(1e5, 0.0);
        vec3 q = p - vec3(u_car.x, 0.0, u_car.y);
        q.xz = turn(u_car.z) * q.xz;
        float d = box(q - vec3(0.0, 0.6, 0.0), vec3(2.0, 0.8, 1.1), 0.0);
        if (d < 0.3) {
            vec3 m = vec3(q.x, q.y, abs(q.z));
            // Wheels: two at the front that steer, two wide ones at the back.
            vec3 w = m - vec3(1.02, 0.27, 0.80);
            w.xz = turn(-u_cfg.z * sign(q.z)) * w.xz;
            near(hit, min(can(w.xzy, 0.28, 0.13, 0.04), can((m - vec3(-1.05, 0.28, 0.80)).xzy, 0.29, 0.17, 0.04)), 1.0);
            near(hit, min(can(w.xzy - vec3(0.0, 0.10, 0.0), 0.16, 0.06, 0.02), can((m - vec3(-1.05, 0.28, 0.90)).xzy, 0.17, 0.09, 0.02)), 2.0);
            float nose = smoothstep(0.4, 1.8, q.x), tail = smoothstep(-0.9, -1.6, q.x);
            float body = box(vec3(q.x, q.y - 0.44, q.z / (1.0 - 0.10 * nose)), vec3(1.76, 0.25 - 0.06 * nose, 0.85), 0.20);
            body = blend(body, box(m - vec3(-1.02, 0.50, 0.80), vec3(0.50, 0.17, 0.14), 0.12), 0.10);
            body = blend(body, box(m - vec3(1.02, 0.48, 0.76), vec3(0.42, 0.14, 0.13), 0.12), 0.10);
            body = max(body, -min(can((m - vec3(1.02, 0.27, 0.92)).xzy, 0.33, 0.20, 0.0), can((m - vec3(-1.05, 0.28, 0.95)).xzy, 0.34, 0.22, 0.0)));
            near(hit, body, 3.0);
            // The cabin narrows as it goes up. That is all it takes to get a sloping windscreen.
            float up = clamp((q.y - 0.66) / 0.48, 0.0, 1.0);
            float cabin = box(vec3(q.x + 0.28 + 0.10 * up, q.y - 0.88, q.z), vec3(0.98 - 0.42 * up, 0.27, 0.72 - 0.13 * up), 0.12);
            near(hit, cabin, q.y > 1.06 ? 3.0 : abs(q.x + 0.22) < 0.06 ? 3.0 : 4.0);
            near(hit, min(box(q - vec3(-1.66, 0.96, 0.0), vec3(0.17, 0.05, 0.80), 0.03), box(m - vec3(-1.62, 0.80, 0.56), vec3(0.06, 0.16, 0.04), 0.01)), 3.0);
            near(hit, box(m - vec3(0.42, 0.80, 0.82), vec3(0.07, 0.07, 0.11), 0.03), 3.0);
            near(hit, box(m - vec3(1.70, 0.50, 0.52), vec3(0.07, 0.09, 0.17), 0.03), 5.0);
            near(hit, box(m - vec3(-1.75, 0.54, 0.52), vec3(0.05, 0.08, 0.22), 0.02), 6.0);
            near(hit, min(box(q - vec3(1.74, 0.28, 0.0), vec3(0.09, 0.06, 0.70), 0.03), can((m - vec3(-1.80, 0.26, 0.40)).yxz, 0.06, 0.12, 0.01)), 2.0);
        } else near(hit, d, 3.0);
        // Shops at the top of the picture, where a tall stack hides nothing.
        house(hit, p - vec3(-5.9, 0.0, 3.0), vec3(1.55, 1.7, 0.75), 22.0);
        house(hit, p - vec3(-2.0, 0.0, 3.1), vec3(1.40, 1.4, 0.70), 23.0);
        house(hit, p - vec3(2.1, 0.0, 3.1), vec3(1.55, 1.8, 0.70), 28.0);
        house(hit, p - vec3(6.1, 0.0, 3.0), vec3(1.40, 1.5, 0.75), 29.0);
        // Trees, a round fountain, hedges, lamps, traffic cones.
        tree(hit, p - vec3(3.05, 0.0, -0.45), 0.0);
        tree(hit, p - vec3(-7.5, 0.0, -3.7), 2.0);
        tree(hit, p - vec3(7.5, 0.0, -3.9), 4.0);
        tree(hit, p - vec3(-0.1, 0.0, -4.3), 5.5);
        q = p - vec3(-3.05, 0.0, -0.6);
        near(hit, max(can(q - vec3(0.0, 0.2, 0.0), 0.74, 0.2, 0.05), -can(q - vec3(0.0, 0.4, 0.0), 0.60, 0.22, 0.0)), 25.0);
        near(hit, can(q - vec3(0.0, 0.12, 0.0), 0.62, 0.14, 0.0), 30.0);
        near(hit, min(can(q - vec3(0.0, 0.5, 0.0), 0.10, 0.4, 0.02), can(q - vec3(0.0, 0.82, 0.0), 0.30, 0.06, 0.03)), 25.0);
        q = vec3(abs(p.x) - 4.0, p.y, p.z + 4.45);
        near(hit, box(q - vec3(0.0, 0.25, 0.0), vec3(1.9, 0.28, 0.22), 0.1) + 0.03 * sin(p.x * 17.0) * sin(p.z * 19.0), 21.0);
        q = vec3(abs(p.x) - 3.95, p.y, p.z - 1.95);
        near(hit, can(q - vec3(0.0, 0.7, 0.0), 0.045, 0.7, 0.01), 26.0);
        near(hit, length(q - vec3(0.0, 1.45, 0.0)) - 0.17, 31.0);
        q = vec3(abs(p.x) - 1.05, p.y, p.z + 0.6);
        q.z = abs(q.z) - 0.95;
        near(hit, can(q - vec3(0.0, 0.22, 0.0), 0.15 - 0.26 * (q.y - 0.05), 0.22, 0.01), 32.0);
        near(hit, box(q - vec3(0.0, 0.03, 0.0), vec3(0.18, 0.04, 0.18), 0.01), 32.0);
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 paint_of(float kind, vec3 p, out float glow) {
        glow = 0.0;
        vec3 q = p - vec3(u_car.x, 0.0, u_car.y);
        q.xz = turn(u_car.z) * q.xz;
        if (kind < 1.5) return vec3(0.055, 0.055, 0.07);
        if (kind < 2.5) return vec3(0.72, 0.76, 0.82);
        if (kind < 3.5) return abs(abs(q.z) - 0.19) < 0.11 ? vec3(0.96, 0.93, 0.85) : vec3(0.80, 0.045, 0.06);
        if (kind < 4.5) return mix(vec3(0.05, 0.14, 0.22), vec3(0.42, 0.72, 0.86), smoothstep(-0.1, 0.5, sin((q.x + q.z) * 3.5)) * 0.6);
        if (kind < 5.5) { glow = 1.0; return vec3(1.0, 0.92, 0.66); }
        if (kind < 6.5) { glow = 1.0; return vec3(1.0, 0.08, 0.10); }
        if (kind < 20.5) return vec3(0.30, 0.18, 0.11);
        if (kind < 21.5) return mix(vec3(0.10, 0.27, 0.12), vec3(0.42, 0.60, 0.16), clamp(p.y * 0.42 + 0.35 * vnoise(p.xz * 9.0) - 0.1, 0.0, 1.0));
        if (kind < 24.0 || (kind > 27.5 && kind < 29.5)) {
            float mid = kind < 22.5 ? -5.9 : kind < 23.5 ? -2.0 : kind < 28.5 ? 2.1 : 6.1, x = p.x - mid;
            vec3 wall = kind < 22.5 ? vec3(0.86, 0.50, 0.34) : kind < 23.5 ? vec3(0.34, 0.55, 0.62) : kind < 28.5 ? vec3(0.92, 0.76, 0.48) : vec3(0.70, 0.38, 0.46);
            // Windows are just a different colour near the front edge of a layer.
            bool front = p.z < (kind == 23.0 || kind == 28.0 ? 2.54 : 2.39);
            if (front && p.y > 0.18 && p.y < 0.82 && abs(x) < 1.1) { bool bar = abs(fract(x * 1.9) - 0.5) > 0.45; glow = bar ? 0.0 : 0.85; return bar ? vec3(0.20, 0.12, 0.10) : vec3(1.0, 0.74, 0.36); }
            if (front && p.y > 1.12 && abs(fract(x * 1.35 + 0.5) - 0.5) < 0.24 && abs(x) < 1.2) { bool lit = hash11(floor(x * 1.35 + 0.5) + mid) > 0.4; glow = lit ? 0.75 : 0.0; return lit ? vec3(1.0, 0.70, 0.32) : vec3(0.12, 0.18, 0.28); }
            return wall * (p.y < 0.12 ? 0.55 : 1.0);
        }
        if (kind < 24.5) return fract(p.x * 2.6) > 0.5 ? vec3(0.95, 0.92, 0.84) : p.x < -4.0 ? vec3(0.12, 0.45, 0.42) : p.x < 0.0 ? vec3(0.85, 0.24, 0.18) : p.x < 4.0 ? vec3(0.16, 0.34, 0.58) : vec3(0.88, 0.58, 0.16);
        if (kind < 25.5) return vec3(0.72, 0.68, 0.62);
        if (kind < 26.5) return vec3(0.30, 0.33, 0.38);
        if (kind < 27.5) return vec3(0.52, 0.34, 0.20);
        if (kind < 30.5) return vec3(0.16, 0.62, 0.72) + 0.12 * sin(length(p.xz - vec2(-3.05, -0.6)) * 24.0 - u_cfg.x * 6.0);
        if (kind < 31.5) { glow = 1.0; return vec3(1.0, 0.88, 0.58); }
        return p.y > 0.16 && p.y < 0.30 ? vec3(0.95) : vec3(1.0, 0.38, 0.06);
    }
    vec3 street(vec2 p) {
        // Distance to the track the car follows.
        float road = 1e5, side = 0.0, along = 0.0;
        vec2 a = path(0.0);
        for (int i = 1; i <= 44; i++) {
            vec2 b = path(float(i) * 0.1427997), ab = b - a;
            float h = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0), d = length(p - a - ab * h);
            if (d < road) { road = d; along = float(i) + h; }
            a = b;
        }
        float worn = fbm(p * 2.3);
        vec3 c;
        if (road < 0.86) {
            c = mix(vec3(0.155, 0.15, 0.175), vec3(0.225, 0.215, 0.235), worn) * (0.9 + 0.2 * hash21(floor(p * 30.0)));
            float line = smoothstep(0.045, 0.03, abs(road - 0.76));
            line = max(line, smoothstep(0.05, 0.035, road) * step(0.5, fract(along * 0.5)) * step(0.9, length(p - vec2(0.0, -0.6))));
            c = mix(c, vec3(0.86, 0.80, 0.66), line * (0.55 + 0.45 * worn));
        } else if (road < 1.12) {
            c = vec3(0.62, 0.58, 0.54) * (fract(along * 1.5) < 0.06 ? 0.7 : 1.0) * (0.85 + 0.3 * worn);
        } else {
            c = mix(vec3(0.20, 0.36, 0.13), vec3(0.42, 0.52, 0.18), worn) * (0.82 + 0.36 * vnoise(p * 26.0));
            vec2 id = floor(p * 3.6), f = fract(p * 3.6) - 0.5 - 0.5 * (vec2(hash21(id), hash21(id + 3.0)) - 0.5);
            if (hash21(id + 9.0) > 0.80 && length(f) < 0.13) c = length(f) < 0.05 ? vec3(0.95, 0.75, 0.2) : hash21(id + 5.0) > 0.5 ? vec3(0.96, 0.94, 0.88) : vec3(0.90, 0.42, 0.50);
            // Paving in front of the shops.
            if (p.y > 1.72) { vec2 g = fract(p * vec2(1.6, 2.4) + vec2(0.5 * mod(floor(p.y * 2.4), 2.0), 0.0)); c = vec3(0.60, 0.53, 0.47) * (min(min(g.x, 1.0 - g.x), min(g.y, 1.0 - g.y)) < 0.035 ? 0.72 : 0.9 + 0.2 * worn); }
        }
        return c;
    }
    void main() {
        vec2 at = vec2((uv.x - 0.5) * 16.0, (0.5 - uv.y) * 10.0);
        float gap = u_car.w * 0.1, one = length(vec2(THICK, gap));
        vec3 p = vec3(at.x, 0.0, at.y), n = vec3(0.0, 1.0, 0.0), paint;
        float kind = 0.0, glow = 0.0, inside = 0.0;
        // From the top layer down. The distance to the nearest edge tells how many layers can be skipped.
        for (int i = LAYERS - 1; i >= 0; i--) {
            vec3 q = vec3(at.x, (float(i) + 0.5) * THICK, at.y - float(i) * gap);
            vec2 hit = scene(q);
            if (hit.x < 0.0) { p = q; kind = hit.y; inside = -hit.x; break; }
            i -= int(hit.x / one * 0.8);
        }
        vec3 col;
        float ao = 1.0;
        if (kind > 0.5) {
            paint = paint_of(kind, p, glow);
            // Each drawing is shaded as if it were a little rounded at its rim.
            n = facing(p, 0.012);
            n = normalize(n + vec3(0.0, inside > 0.045 ? 2.5 : 0.35, 0.0));
        } else {
            paint = street(p.xz);
            ao = clamp(0.35 + 0.65 * smoothstep(0.0, 0.42, scene(p + vec3(0.0, 0.04, 0.0)).x), 0.0, 1.0);
        }
        float open = shadow(p + n * 0.05, normalize(SUN), 5.0, 9.0);
        vec3 lit = vec3(1.0, 0.72, 0.44) * 2.1 * max(dot(n, normalize(SUN)), 0.0) * open + vec3(0.24, 0.27, 0.44) * ao;
        // Lamps by the road and the car's headlights.
        for (int i = 0; i < 2; i++) {
            vec3 way = vec3(i == 0 ? -3.95 : 3.95, 1.4, 1.95) - p;
            lit += vec3(1.0, 0.62, 0.24) * 0.9 / (0.6 + dot(way, way));
        }
        if (p.y < 0.1 && kind < 0.5) {
            vec2 q = turn(u_car.z) * (p.xz - u_car.xy);
            float beam = smoothstep(1.7, 2.1, q.x) * exp(-max(q.x - 1.7, 0.0) * 0.55);
            float w = 0.28 + 0.20 * (q.x - 1.7);
            lit += vec3(1.0, 0.85, 0.52) * 1.5 * beam * (exp(-pow((q.y - 0.52) / w, 2.0)) + exp(-pow((q.y + 0.52) / w, 2.0)));
            lit += vec3(1.0, 0.05, 0.05) * 0.8 * exp(-length((q - vec2(-2.0, 0.0)) * vec2(1.6, 1.0)) * 2.2);
        }
        col = mix(paint * lit, paint * 1.9, glow);
        if (kind > 2.5 && kind < 4.5) {
            vec3 v = normalize(vec3(0.0, 1.0, -0.7));
            col += vec3(1.0, 0.86, 0.66) * (0.5 * shine(n, v, normalize(SUN), 0.35) * open + 0.05 * smoothstep(0.7, 1.0, n.y));
        }
        // A thin dark rim shows where one drawing ends and the next begins.
        if (kind > 0.5) col *= mix(0.62, 1.0, smoothstep(0.0, 0.030, inside) + glow);
        col = film(vivid(col * 0.74, 1.12));
        vec2 v = uv - 0.5;
        color = vec4(col * (1.0 - 0.55 * dot(v, v)) + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_car: float4, u_cfg: float4 }

var effect = gfx::Pipeline { 0 };

// The car follows a figure of eight, so it turns both ways. Pointing parks it and steers by hand.
fn car_at(time: f64, px: f64, hover: bool) -> f64[3] {
    if hover { return [80.0, 56.0, (px / 160.0 - 0.5) * 2.0 * PI]; }
    let t = time * 0.55;
    return [80.0 + 50.0 * sin(t), 56.0 + 18.0 * sin(2.0 * t), atan2(36.0 * cos(2.0 * t), 50.0 * cos(t))];
}

export "sprite-stacking" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(STREET); }
    let car = car_at(time, px, hover);
    let soon = car_at(time + 0.15, px, hover);
    let steer = clamp(atan2(sin(soon[2] - car[2]), cos(soon[2] - car[2])) * 2.4, -0.55, 0.55);
    fill_screen_smooth(effect, Numbers {
        float4 { ((car[0] - 80) * 0.1) as f32, ((50 - car[1]) * 0.1) as f32, (0 - car[2]) as f32, number_control("spacing", 1) as f32 },
        float4 { time as f32, if hover { 1.0 } else { 0.0 }, (0 - steer) as f32, 0.0 },
    });
}
