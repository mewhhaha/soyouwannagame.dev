namespace xray_silhouette_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// A rogue walks through a torchlit crypt. Every pixel sends out two rays: one that only knows the
// walls, and one that only knows the rogue. When the wall is nearer, the rogue is hidden there, and
// that is exactly where the flat colour goes.

let XRAY_FS = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctrl;   // time, silhouette on
        vec4 u_hero;   // x, z, heading, stride
    };
    const vec3 EYE = vec3(0.0, 6.9, -10.6);
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    int knows = 0;   // what the rays know about: 0 the crypt, 1 the rogue, 2 both

    void rogue(inout vec2 hit, vec3 p) {
        p -= vec3(u_hero.x, 0.0, u_hero.y);
        p.xz = turn(u_hero.z) * p.xz;
        person(hit, p, u_hero.w, 1.0, true, 40.0);
        near(hit, limb(p, vec3(-0.06, 0.92, 0.2), vec3(-0.32, 0.62, 0.27), 0.022, 0.018), 42.0);
    }

    // Big stones with worn edges, laid like bricks.
    float blocks(vec3 p, vec3 size, float tall) {
        float d = box(p, size, 0.05);
        if (d > 0.25) return d;
        float row = floor(p.y / tall);
        float along = abs(p.x) / size.x > abs(p.z) / size.z ? p.z : p.x;
        vec2 f = vec2(fract(along / (tall * 1.9) + 0.5 * mod(row, 2.0)), fract(p.y / tall));
        vec2 e = min(f, 1.0 - f) * vec2(tall * 1.9, tall);
        float id = hash21(vec2(floor(along / (tall * 1.9) + 0.5 * mod(row, 2.0)), row));
        return d + 0.045 * smoothstep(0.045, 0.0, min(e.x, e.y)) + 0.02 * id;
    }

    // 1 floor, 2 wall stone, 3 iron, 4 wood, 5 flame, 6 gold, 7 red cloth, 8 bone, 9 trim stone.
    vec2 crypt(vec3 p) {
        vec2 hit = vec2(p.y, 1.0);
        vec3 q;
        // Back wall with an arch and a gate in it.
        q = p - vec3(0.0, 1.7, 5.0);
        float d = blocks(q, vec3(12.0, 3.4, 0.6), 0.52);
        float gap = max(length(vec2(q.x, max(q.y - 0.2, 0.0))) - 1.35, abs(q.z) - 0.9);
        d = max(d, -gap);
        near(hit, d, 2.0);
        near(hit, max(abs(length(vec2(q.x, max(q.y - 0.2, 0.0))) - 1.48) - 0.15, abs(q.z) - 0.72), 9.0);
        q.x = abs(mod(q.x + 0.225, 0.45) - 0.225);
        near(hit, max(length(vec2(q.x, q.z - 0.1)) - 0.045, gap), 3.0);
        near(hit, max(length(vec2(abs(q.y - 0.1) - 0.7, q.z - 0.1)) - 0.05, gap), 3.0);
        // Two great pillars with torches on their faces.
        q = vec3(abs(p.x) - 4.0, p.y, p.z + 0.1);
        d = blocks(q - vec3(0.0, 1.6, 0.0), vec3(0.72, 1.7, 0.72), 0.55);
        near(hit, d, 2.0);
        near(hit, min(box(q - vec3(0.0, 0.14, 0.0), vec3(0.92, 0.18, 0.92), 0.05), box(q - vec3(0.0, 3.35, 0.0), vec3(0.94, 0.2, 0.94), 0.06)), 9.0);
        vec3 f = q - vec3(0.0, 1.95, -0.98);
        near(hit, min(limb(f, vec3(0.0, -0.45, 0.22), vec3(0.0, 0.0, 0.0), 0.05, 0.09), hoop(f, 0.12, 0.03)), 3.0);
        f.x += 0.05 * sin(u_ctrl.x * 9.0 + f.y * 9.0 + p.x);
        near(hit, blend(egg(f - vec3(0.0, 0.17, 0.0), vec3(0.11, 0.22, 0.11)), limb(f, vec3(0.0, 0.2, 0.0), vec3(0.0, 0.52, 0.0), 0.07, 0.005), 0.08) * 0.8, 5.0);
        // The broken wall in the middle.
        q = p - vec3(0.25, 0.6, 0.05);
        float broken = 0.95 + 0.42 * floor(1.4 * sin(p.x * 1.7 + 0.6) + 0.9) * 0.6 + (p.x > 0.7 ? 0.42 : 0.0);
        near(hit, max(blocks(q, vec3(1.9, 1.0, 0.36), 0.42), (p.y - broken - 0.25 + 0.05 * vnoise(p.xz * 6.0)) * 0.6), 2.0);
        for (int i = 0; i < 4; i++) {
            float fi = float(i);
            q = p - vec3(-2.05 + 0.45 * fi - 1.0 * step(2.5, fi), 0.13, -0.62 - 0.33 * sin(fi * 4.0));
            q.xz = turn(fi * 1.3) * q.xz;
            near(hit, box(q, vec3(0.24 - 0.03 * fi, 0.15, 0.17), 0.05), 2.0);
        }
        // Along the front: crates, a barrel and a chest full of gold.
        q = p - vec3(0.55, 0.52, -3.75);
        q.xz = turn(0.12) * q.xz;
        d = box(q, vec3(0.52), 0.03);
        vec3 a = abs(q);
        d = max(d, -box(vec3(a.x - 0.52, a.y, a.z), vec3(0.06, 0.38, 0.38), 0.02));
        d = max(d, -box(vec3(a.x, a.y, a.z - 0.52), vec3(0.38, 0.38, 0.06), 0.02));
        d = max(d, -box(vec3(a.x, a.y - 0.52, a.z), vec3(0.38, 0.06, 0.38), 0.02));
        near(hit, d, 4.0);
        q = p - vec3(1.5, 0.38, -3.85);
        q.xz = turn(-0.35) * q.xz;
        near(hit, box(q, vec3(0.36), 0.03), 4.0);
        q = p - vec3(0.62, 1.32, -3.75);
        q.xz = turn(0.5) * q.xz;
        near(hit, box(q, vec3(0.27), 0.03), 4.0);
        q = p - vec3(-1.05, 0.55, -4.0);
        float r = 0.40 + 0.07 * cos(q.y * 2.4);
        near(hit, can(q, r, 0.55, 0.03) * 0.9, 4.0);
        near(hit, hoop(vec3(q.x, abs(q.y) - 0.3, q.z), 0.455, 0.028), 3.0);
        q = p - vec3(5.9, 0.28, 2.9);
        q.xz = turn(0.5) * q.xz;
        near(hit, box(q, vec3(0.55, 0.3, 0.36), 0.04), 4.0);
        near(hit, max(egg(q - vec3(0.0, 0.24, 0.0), vec3(0.46, 0.2, 0.28)) + 0.03 * sin(q.x * 40.0) * sin(q.z * 40.0), -q.y), 6.0);
        vec3 lid = q - vec3(0.0, 0.34, 0.38);
        lid.yz = turn(1.0) * lid.yz;
        near(hit, box(lid - vec3(0.0, 0.12, -0.3), vec3(0.55, 0.12, 0.34), 0.06), 4.0);
        near(hit, max(box(vec3(abs(q.x) - 0.4, q.y, q.z), vec3(0.05, 0.32, 0.385), 0.02), -1.0), 6.0);
        // Banners on the back wall, and an old skeleton nobody buried.
        q = vec3(abs(p.x) - 2.6, p.y - 2.1, p.z - 4.33 + 0.05 * sin(p.x * 6.0 + p.y * 2.0));
        near(hit, max(box(q, vec3(0.42, 0.95, 0.03), 0.01), -(q.y + 0.95 - 0.32 * (1.0 - abs(q.x) / 0.42)) * 0.7) * 0.8, 7.0);
        q = p - vec3(-5.9, 0.16, 2.2);
        near(hit, blend(length(q) - 0.17, egg(q - vec3(0.06, -0.08, -0.1), vec3(0.09, 0.09, 0.1)), 0.05), 8.0);
        near(hit, limb(q, vec3(0.45, -0.1, 0.1), vec3(1.0, -0.1, -0.15), 0.04, 0.05), 8.0);
        near(hit, limb(q, vec3(0.3, -0.1, -0.35), vec3(0.75, -0.1, -0.5), 0.045, 0.04), 8.0);
        return hit;
    }
    vec2 scene(vec3 p) {
        vec2 hit = vec2(1e5, 0.0);
        if (knows != 1) hit = crypt(p);
        if (knows != 0) rogue(hit, p);
        return hit;
    }
    """, sculpt::RAYS, """
    vec3 paint_of(float kind, vec3 p, vec3 n) {
        if (kind < 1.5) {
            vec2 q = p.xz * 0.95;
            q.x += 0.5 * mod(floor(q.y), 2.0);
            vec2 f = abs(fract(q) - 0.5);
            float joint = smoothstep(0.46, 0.495, max(f.x, f.y) + 0.02 * vnoise(p.xz * 9.0));
            vec3 slab = mix(vec3(0.15, 0.14, 0.17), vec3(0.30, 0.25, 0.24), hash21(floor(q))) * (0.7 + 0.5 * fbm(p.xz * 2.6));
            slab = mix(slab, vec3(0.10, 0.17, 0.08), 0.8 * smoothstep(0.52, 0.72, fbm(p.xz * 0.9 + 7.0)));
            return mix(slab, vec3(0.05, 0.05, 0.06), joint);
        }
        if (kind < 2.5) return mix(vec3(0.42, 0.35, 0.30), vec3(0.27, 0.25, 0.28), vnoise(vec2(p.x + p.z, p.y) * 1.6)) * (0.7 + 0.5 * fbm(vec2(p.x + p.z * 1.3, p.y) * 5.0)) * mix(vec3(1.0), vec3(0.55, 0.85, 0.45), smoothstep(0.6, 0.0, p.y) * 0.6);
        if (kind < 3.5) return vec3(0.09, 0.09, 0.11);
        if (kind < 4.5) return vec3(0.42, 0.23, 0.11) * (0.6 + 0.6 * vnoise(vec2(p.x * 3.0 + p.z * 3.0, p.y * 24.0)));
        if (kind < 5.5) return vec3(1.0);
        if (kind < 6.5) return vec3(1.0, 0.66, 0.18);
        if (kind < 7.5) return abs(abs(p.x) - 2.6) < 0.07 ? vec3(0.95, 0.62, 0.2) : vec3(0.10, 0.07, 0.36);
        if (kind < 8.5) return vec3(0.80, 0.74, 0.60);
        if (kind < 9.5) return vec3(0.54, 0.46, 0.39) * (0.75 + 0.4 * fbm(vec2(p.x + p.z, p.y) * 4.0));
        if (kind < 40.5) return vec3(0.34, 0.20, 0.12);
        if (kind < 41.5) return vec3(0.86, 0.56, 0.40);
        if (kind < 42.5) return vec3(0.22, 0.12, 0.07);
        if (kind < 43.5) return vec3(0.17, 0.16, 0.20);
        return vec3(0.62, 0.05, 0.05);
    }
    float flicker(float i) { return 1.0 + 0.07 * sin(u_ctrl.x * 13.0 + i * 3.0) + 0.05 * sin(u_ctrl.x * 23.0 + i); }

    vec3 light_up(vec3 o, vec3 d, vec2 hit) {
        vec3 p = o + d * hit.x;
        knows = hit.y > 39.0 ? 1 : 0;
        vec3 n = facing(p, 0.004);
        knows = 2;
        if (hit.y > 4.5 && hit.y < 5.5) return mix(vec3(6.0, 1.6, 0.25), vec3(9.0, 6.0, 2.4), max(dot(n, -d), 0.0));
        vec3 paint = paint_of(hit.y, p, n);
        float ao = corners(p, n, 0.10);
        vec3 moon = normalize(vec3(-0.45, 0.80, -0.38));
        vec3 lit = vec3(0.34, 0.50, 0.92) * max(dot(n, moon), 0.0) * (dot(n, moon) > 0.0 ? shadow(p + n * 0.03, moon, 5.0, 9.0) : 0.0) * 0.42;
        lit += vec3(0.055, 0.070, 0.135) * ao * (0.7 + 0.3 * n.y);
        for (int i = 0; i < 2; i++) {
            float side = i == 0 ? -1.0 : 1.0;
            vec3 way = vec3(4.0 * side, 2.25, -1.35) - p;
            float far = length(way);
            way /= far;
            float open = i == 0 && p.x > 1.5 || i == 1 && p.x < -1.5 ? 0.6 : shadow(p + n * 0.03, way, far - 0.45, 7.0);
            lit += vec3(1.0, 0.47, 0.15) * 13.0 * flicker(side) * open * max(dot(n, way), 0.0) / (1.0 + far * far);
        }
        vec3 col = paint * lit;
        if (hit.y > 5.5 && hit.y < 6.5) col += vec3(1.0, 0.6, 0.2) * pow(max(dot(n, -d), 0.0), 8.0) * 0.6;
        if (hit.y > 40.5 && hit.y < 41.5) col += vec3(0.10, 0.05, 0.03);
        return col;
    }

    void main() {
        float t = u_ctrl.x;
        vec2 s2 = (uv - 0.5) * vec2(1.6, -1.0);
        vec3 ahead = normalize(vec3(0.0, 0.75, 0.0) - EYE), above = vec3(0.0, ahead.z, -ahead.y), o = EYE;
        vec3 d = normalize(ahead * 1.32 + vec3(1.0, 0.0, 0.0) * s2.x + above * s2.y);
        knows = 0;
        vec2 wall = march(o, d, 6.0, 30.0, 110);
        // The rogue's own ray, only near the rogue.
        vec2 body = vec2(1e5, 0.0);
        vec3 middle = vec3(u_hero.x, 0.95, u_hero.y) - o;
        float off = length(cross(d, middle));
        knows = 1;
        float graze = 1.0;   // how near the ray came: used for the bright rim
        if (off < 1.5) {
            float along = dot(d, middle), s = along - 1.5;
            for (int i = 0; i < 60; i++) {
                vec2 h = scene(o + d * s);
                graze = min(graze, h.x);
                if (h.x < 0.004) { body = vec2(s, h.y); break; }
                s += h.x;
                if (s > along + 1.5) break;
            }
        }
        bool seen = body.y > 0.5 && body.x < wall.x;
        vec3 col = light_up(o, d, seen ? body : wall);

        // Hidden: the rogue is on this ray, but something else is in front.
        if (u_ctrl.y > 0.5 && body.x > wall.x) {
            float glow = exp(-max(graze, 0.0) * 22.0) * step(1.0, wall.x);
            if (body.y > 0.5) {
                knows = 1;
                vec3 n = facing(o + d * body.x, 0.01);
                float rim = pow(1.0 - max(dot(n, -d), 0.0), 2.0);
                col = mix(col * 0.35, vec3(0.03, 0.62, 1.0), 0.72) + vec3(0.35, 0.95, 1.0) * rim * 1.5;
            } else if (off < 1.5 && wall.x < length(middle)) col += vec3(0.04, 0.42, 0.75) * glow * 0.8;
        }

        // The air glows round the torches.
        for (int i = 0; i < 2; i++) {
            vec3 at = vec3(i == 0 ? -4.0 : 4.0, 2.25, -1.1) - o;
            float miss = length(cross(d, at));
            col += vec3(1.0, 0.42, 0.12) * 0.05 * flicker(float(i)) / (0.10 + miss * miss);
        }
        col = film(vivid(col * 1.15, 1.12));
        vec2 v = uv - 0.5;
        col *= 1.0 - 0.75 * dot(v, v);
        color = vec4(col + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_ctrl: float4, u_hero: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

// Round the crypt: along the back, behind the pillars and the broken wall, then home along the front.
let LEFT = -6.3;
let RIGHT = 6.3;
let BACK = 1.75;
let FRONT = -2.25;
let BEND = 0.9;      // the corners are rounded
let PACE = 2.1;

struct Place { x: f64, z: f64, heading: f64 }
fn route(s: f64) -> Place {
    let wide = RIGHT - LEFT - 2 * BEND;
    let deep = BACK - FRONT - 2 * BEND;
    let arc = BEND * PI / 2;
    var d = s % (2 * (wide + deep) + 4 * arc);
    // Four sides, each followed by a quarter turn to the right.
    let sx = [LEFT + BEND, RIGHT, RIGHT - BEND, LEFT];
    let sz = [BACK, BACK - BEND, FRONT, FRONT + BEND];
    for i in 4 {
        let a = 0 - i * PI / 2;
        let len = if i % 2 == 0 { wide } else { deep };
        if d < len { return Place { sx[i] + cos(a) * d, sz[i] + sin(a) * d, a }; }
        d -= len;
        if d < arc {
            let turned = d / BEND;
            let ex = sx[i] + cos(a) * len + sin(a) * BEND;
            let ez = sz[i] + sin(a) * len - cos(a) * BEND;
            return Place { ex - sin(a - turned) * BEND, ez + cos(a - turned) * BEND, a - turned };
        }
        d -= arc;
    }
    return Place { LEFT + BEND, BACK, 0.0 };
}

export "xray-silhouette" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(XRAY_FS);
        built = true;
    }
    let walked = time * PACE + 1.5;
    let at = route(walked);
    // One full stride covers four times the reach of a foot.
    fill_screen_smooth(effect, Numbers {
        float4 { time as f32, if toggle("silhouette") { 1.0 } else { 0.0 }, 0.0, 0.0 },
        float4 { at.x as f32, at.z as f32, at.heading as f32, ((walked / 1.44 * 2 * PI) % (2 * PI)) as f32 },
    });
}
