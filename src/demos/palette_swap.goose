namespace palette_swap_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// The fighter is drawn once, as numbers: every pixel says 0, 1, 2 or 3 and nothing else. Only at the
// very end is the number looked up in a palette of four colours. The stone statue on the left is the
// same picture with a palette of greys.

let ARENA = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;          // seconds, time since the last swap
        vec4 u_palette[4];    // the four colours in use now
        vec4 u_before[4];     // and the four before them
    };
    const vec2 GRID = vec2(240.0, 150.0);
    """, sculpt::TOOLS, sculpt::POSED, """
    bool alone = false;       // look at the fighter only
    vec3 breath = vec3(0.0);
    // 0 cloth, 1 skin, 2 leather, 3 trousers, 4 hood, 5 sash and accents, 6 blade, 7 mask. Then the arena.
    vec2 fighter(vec3 p) {
        vec2 hit = vec2(1e5, 0.0);
        float t = breath.x;
        float up = 0.022 * sin(t * 3.2), side = 0.03 * sin(t * 1.6);
        vec3 hip = vec3(side, 0.80 + up, 0.0), chest = vec3(0.10 + side, 1.24 + up * 1.6, 0.0), head = vec3(0.19 + side, 1.52 + up * 1.8, 0.0);
        posed(hit, p, hip, chest, head,
              vec3(0.50 + side, 1.26 + up * 2.0, -0.12), vec3(0.32 + side, 1.04 + up * 2.4, 0.16),
              vec3(0.44, 0.08, -0.16), vec3(-0.42, 0.08, 0.20), 0.0);
        vec3 h = p - head;
        // Hood, mask and brow.
        float hood = blend(egg(h - vec3(-0.02, 0.015, 0.0), vec3(0.165, 0.175, 0.15)), limb(p, head - vec3(0.05, 0.12, 0.0), chest + vec3(-0.03, 0.10, 0.0), 0.12, 0.17), 0.07);
        hood = max(hood, -egg(h - vec3(0.15, 0.015, 0.0), vec3(0.13, 0.052, 0.12)));
        near(hit, hood, 4.0);
        near(hit, egg(h - vec3(0.035, -0.075, 0.0), vec3(0.135, 0.085, 0.115)), 7.0);
        // Shoulder guards, bracers and the sash.
        near(hit, max(length((p - chest - vec3(0.0, 0.05, 0.0)) * vec3(1.0, 1.25, 0.62)) - 0.175, chest.y - 0.02 - p.y), 5.0);
        near(hit, hoop((p - hip - vec3(0.01, 0.10, 0.0)) * vec3(1.0, 1.0, 0.84), 0.145, 0.052), 5.0);
        near(hit, max(limb(p, chest + vec3(0.10, -0.02, 0.0), hip + vec3(0.10, 0.10, 0.0), 0.10, 0.085), abs(p.z) - 0.055), 5.0);
        // The front cloth, and the ends of the scarf in the wind.
        vec3 c = p - hip - vec3(0.13, -0.18, 0.0);
        c.x += 0.05 * sin(c.y * 9.0 + t * 3.0);
        near(hit, box(c, vec3(0.02, 0.28, 0.10), 0.02) * 0.8, 5.0);
        for (int i = 0; i < 2; i++) {
            vec3 s = p - chest - vec3(-0.12, 0.13, 0.06 * float(i) - 0.03);
            float along = clamp(-s.x / 0.95, 0.0, 1.0);
            s.y += 0.30 * along - 0.10 * along * sin(along * 8.0 - t * 6.0 + float(i) * 1.6);
            s.z += 0.10 * along * sin(along * 6.0 - t * 5.0 + float(i) * 2.0);
            near(hit, box(s + vec3(0.47, 0.0, 0.0), vec3(0.47, 0.055 + 0.03 * along, 0.014), 0.014) * 0.6, 5.0);
        }
        // Two swords on the back.
        for (int i = 0; i < 2; i++) {
            float z = i == 0 ? 1.0 : -1.0;
            vec3 a = chest + vec3(-0.20, 0.36, 0.17 * z), b = chest + vec3(-0.16, -0.36, -0.17 * z);
            near(hit, limb(p, a, b, 0.024, 0.02), 2.0);
            near(hit, limb(p, a, a + (a - b) * 0.27, 0.022, 0.022), 5.0);
        }
        return hit;
    }
    vec3 at_spot(vec3 p, float x) {
        p -= vec3(x, 0.0, 0.0);
        p.xz = turn(-0.30) * p.xz;      // three quarters towards the viewer
        return p;
    }
    vec2 scene(vec3 p) {
        vec2 hit = vec2(1e5, 0.0);
        vec3 q = at_spot(p, 0.42);
        float d = length(q - vec3(-0.1, 0.9, 0.0)) - 1.35;
        if (d > 0.2) near(hit, d, 0.0); else near(hit, fighter(q).x, fighter(q).y);
        if (alone) return hit;
        // The same fighter in stone.
        q = at_spot(p - vec3(0.0, 0.50, 0.9), -1.95);
        d = length(q - vec3(-0.1, 0.9, 0.0)) - 1.35;
        if (d > 0.2) near(hit, d, 20.0); else near(hit, fighter(q).x, 20.0);
        near(hit, box(p - vec3(-1.95, 0.22, 0.9), vec3(0.66, 0.28, 0.55), 0.04), 21.0);
        near(hit, p.y, 10.0);
        // Pillars and beams of an open hall.
        q = p - vec3(0.0, 0.0, 4.2);
        float w = 2.6;
        q.x = mod(q.x + 0.5 * w, w) - 0.5 * w;
        near(hit, can(q, 0.20, 4.0, 0.02), 11.0);
        near(hit, can(q, 0.29, 0.16, 0.03), 21.0);
        near(hit, box(p - vec3(0.0, 3.25, 4.2), vec3(9.0, 0.13, 0.16), 0.02), 11.0);
        near(hit, box(p - vec3(0.0, 2.92, 4.2), vec3(9.0, 0.07, 0.10), 0.02), 11.0);
        // Paper lanterns.
        q = p - vec3(0.0, 2.45, 3.6);
        q.x = mod(q.x, w) - 0.5 * w;
        near(hit, egg(q, vec3(0.20, 0.25, 0.20)), 12.0);
        near(hit, can(q, 0.10, 0.27, 0.01), 11.0);
        return hit;
    }
    """, sculpt::RAYS, """
    float bayer(vec2 c) {
        ivec2 q = ivec2(c) & 3;
        int m[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
        return (float(m[q.y * 4 + q.x]) + 0.5) / 16.0;
    }
    vec3 night(vec2 s) {
        vec3 c = mix(vec3(0.17, 0.05, 0.12), vec3(0.012, 0.016, 0.07), smoothstep(-0.08, 0.36, s.y));
        vec2 m = s - vec2(0.17, 0.225);
        float r = length(m);
        c += vec3(0.9, 0.36, 0.22) * exp(-r * 6.0) * 0.32;
        if (r < 0.125) c = vec3(1.25, 0.86, 0.60) * (0.82 + 0.25 * vnoise(s * 26.0));
        // Mountains in two rows, and a pagoda.
        float ridge = 0.05 + 0.10 * fbm(vec2(s.x * 3.0 + 3.0, 1.0));
        if (s.y < ridge) c = vec3(0.075, 0.035, 0.10);
        vec2 g = s - vec2(-0.13, -0.05);
        float level = floor(g.y / 0.055), k = fract(g.y / 0.055);
        if (level >= 0.0 && level < 5.0 && abs(g.x) < 0.085 - 0.012 * level - 0.05 * smoothstep(0.0, 0.35, k) + (k > 0.35 ? 0.0 : 0.012)) c = k > 0.4 && abs(g.x) < 0.02 ? vec3(0.95, 0.52, 0.20) : vec3(0.03, 0.014, 0.045);
        if (level == 5.0 && abs(g.x) < 0.004) c = vec3(0.03, 0.014, 0.045);
        ridge = -0.03 + 0.07 * fbm(vec2(s.x * 5.0 - 2.0, 4.0));
        if (s.y < ridge) c = vec3(0.022, 0.012, 0.04);
        return c;
    }
    void main() {
        breath = vec3(floor(u_time.x * 12.0) / 12.0, 0.0, 0.0);
        vec2 cell = floor(uv * GRID), at = (cell + 0.5) / GRID;
        vec3 o = vec3(0.0, 1.18, -5.0), d = looking(at, 0.045, 1.72);
        vec2 hit = march(o, d, 3.0, 13.0, 100);
        vec3 p = o + d * hit.x, moon = normalize(vec3(0.55, 0.75, -0.55));
        vec3 col;
        if (hit.y == 0.0 && hit.x > 12.9) col = night(vec2(d.x, d.y) / d.z * 1.0);
        else {
            vec3 n = facing(p, 0.008);
            float ao = corners(p, n, 0.08);
            if (hit.y < 9.0 || hit.y == 20.0) {
                // Work out how bright this pixel is, then keep only a number from 0 to 3.
                float light = max(dot(n, moon), 0.0) * (dot(n, moon) > 0.0 ? shadow(p + n * 0.02, moon, 1.5, 9.0) : 0.0) * 0.72 + 0.22 * ao + 0.42 * pow(1.0 - max(dot(-d, n), 0.0), 3.0) * step(0.0, n.y + 0.3);
                float part = hit.y;
                if (part == 20.0) { vec3 q = at_spot(p - vec3(0.0, 0.50, 0.9), -1.95); part = fighter(q).y; }
                if (part == 2.0 || part == 3.0) light *= 0.72;
                if (part == 1.0) light = light * 0.8 + 0.42;
                if (part == 4.0) light *= 1.12;
                float number = clamp(floor(light * 2.9 + (bayer(cell) - 0.5) * 0.55), 0.0, 2.0);
                if (part == 5.0) number = light > 0.27 ? 3.0 : 0.0;
                if (hit.y == 20.0) {
                    float grey = number == 3.0 ? 0.62 : 0.07 + 0.19 * number;
                    col = vec3(0.92, 0.98, 1.10) * grey;
                } else {
                    // The swap runs down the body like a wipe.
                    float line = 2.1 - u_time.y * 9.0;
                    int i = int(number);
                    col = p.y > line ? u_palette[i].rgb : u_before[i].rgb;
                    if (abs(p.y - line) < 0.05) col = vec3(1.0);
                    color = vec4(col, 1.0);
                    return;
                }
                color = vec4(pow(col, vec3(1.0 / 2.2)), 1.0);
                return;
            }
            vec3 paint = vec3(0.3), glow = vec3(0.0);
            if (hit.y == 10.0) {
                vec2 g = vec2(p.x * 1.1, p.z * 3.2);
                g.x += 0.5 * hash21(vec2(floor(g.y), 1.0)) * 3.0;
                float seam = step(0.95, fract(g.y)) + step(0.985, fract(g.x * 0.5));
                paint = vec3(0.34, 0.15, 0.11) * (0.7 + 0.5 * hash21(floor(vec2(g.x * 0.5, g.y)))) * (1.0 - 0.6 * min(seam, 1.0));
                glow = vec3(0.85, 0.30, 0.14) * 0.16 * exp(-abs(p.x - 0.5) * 1.4) * smoothstep(0.0, 4.0, p.z);
            }
            else if (hit.y == 11.0) paint = vec3(0.40, 0.055, 0.05);
            else if (hit.y == 12.0) { paint = vec3(0.9, 0.5, 0.25); glow = vec3(2.2, 0.85, 0.26) * (0.45 + 0.55 * abs(n.z)) * (0.8 + 0.2 * step(0.2, abs(fract(p.y * 12.0) - 0.5))); }
            else paint = vec3(0.26, 0.27, 0.36);
            float w = mod(p.x, 2.6) - 1.3;
            vec3 to = vec3(-w, 2.45 - p.y, 3.6 - p.z);
            vec3 lit = vec3(0.70, 0.66, 0.95) * max(dot(n, moon), 0.0) * (dot(n, moon) > 0.0 ? shadow(p + n * 0.02, moon, 4.0, 9.0) : 0.0) * 0.9 + vec3(0.16, 0.12, 0.26) * ao;
            lit += vec3(2.4, 0.95, 0.34) * max(dot(n, normalize(to)), 0.0) / (0.6 + dot(to, to));
            col = paint * lit + glow;
        }
        // Petals on the wind.
        for (int i = 0; i < 14; i++) {
            float h = hash11(float(i) + 2.0);
            vec2 q = vec2(fract(h * 7.0 - breath.x * (0.05 + 0.04 * h)), fract(h * 3.0 + breath.x * (0.07 + 0.05 * h))) * GRID;
            q.x += 5.0 * sin(breath.x * 2.0 + h * 30.0);
            vec2 e = abs(cell - floor(q));
            if (e.x + e.y < 1.5) col = vec3(0.95, 0.36, 0.42);
        }
        col = film(col * 1.15);
        // The arena has few shades too.
        col = floor(col * 11.0 + bayer(cell) * 0.9) / 11.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { u_time: float4, u_palette: float4[4], u_before: float4[4] }
var effect = gfx::Pipeline { 0 };

// Shadow, cloth, highlight, accent.
let TABLE = [
    0x392431, 0xa55e37, 0xffe2a2, 0x168983,
    0x0e0f26, 0x3ed598, 0xd9ffe9, 0xffd447,
    0x0e0f26, 0x6fa8ff, 0xf3f4ff, 0xff2bd6,
    0x3a0f2e, 0xff7aa8, 0xffe3ee, 0xf3f4ff,
];
let NAMES = ["base", "moss", "sky", "rose"];

fn palette(which: i64) -> float4[4] {
    var out = [float4 { 0.0, 0.0, 0.0, 1.0 }; 4];
    for i in 4 {
        let c = TABLE[which * 4 + i];
        out[i] = float4 { (c / 65536 / 255.0) as f32, (c / 256 % 256 / 255.0) as f32, (c % 256 / 255.0) as f32, 1.0 };
    }
    return out;
}

export "palette-swap" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(ARENA); }
    let turn = floor(time / 1.5) as i64;
    let selected = turn % 4;
    fill_screen(effect, Numbers {
        float4 { time as f32, (time - turn * 1.5) as f32, 0.0, 0.0 },
        palette(selected), palette((turn + 3) % 4),
    });
    for i in 4 {
        let x = 20.0 + i * 32;
        if i == selected { round_rect(x - 2.5, 84.5, 29, 12, 2.4, "#ffd447"); }
        round_rect(x - 1.7, 85.3, 27.4, 10.4, 1.8, "#0b0918");
        for j in 4 { swatch(NAMES[i], j, x + j * 6, 86.5); }
    }
}
