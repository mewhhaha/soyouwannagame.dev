namespace tf2_shading_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Painterly shading for a round character, in the way Valve described in its Team Fortress 2
// paper "Illustrative Rendering in Team Fortress 2". Three layers on top of plain lighting:
//   1. half-Lambert, so the dark side is a soft grey and not black,
//   2. a ramp from warm light to cool shadow, instead of just making the colour darker,
//   3. a bright rim along the edges, so the shape reads against any background.
// The character is ray-marched: every pixel steps along a ray until it hits one of a few
// rounded shapes. All of it is one fragment shader.

let HERO = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 scene;   // time, light turn, light height, background brightness
        vec4 layer;   // half-Lambert on, warm-to-cool ramp on, rim light on
    };

    const float FLOOR = -1.13;

    // ---- shapes ----
    float sd_ellipsoid(vec3 p, vec3 r) {
        float k0 = length(p / r);
        float k1 = length(p / (r * r));
        return k0 * (k0 - 1.0) / k1;
    }
    float sd_capsule(vec3 p, vec3 a, vec3 b, float r) {
        vec3 pa = p - a;
        vec3 ba = b - a;
        float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
        return length(pa - ba * h) - r;
    }
    float sd_box(vec3 p, vec3 b, float r) {
        vec3 q = abs(p) - b;
        return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
    }
    // Join two shapes with a rounded crease.
    float smin(float a, float b, float k) {
        float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
        return mix(b, a, h) - k * h * (1.0 - h);
    }
    vec2 pick(vec2 a, vec2 b) {
        return a.x < b.x ? a : b;
    }

    // The character. Returns distance and a material number.
    // 0 skin, 1 jacket, 2 trousers, 3 gloves, 4 boots, 5 goggles, 6 helmet, 7 pack
    vec2 hero(vec3 p) {
        float bound = length(p) - 1.7;
        if (bound > 0.4) return vec2(bound, 0.0);
        vec3 q = vec3(abs(p.x), p.y, p.z);
        float body = smin(sd_ellipsoid(p - vec3(0.0, 0.15, 0.0), vec3(0.42, 0.5, 0.34)),
                          sd_capsule(q, vec3(0.46, 0.4, 0.0), vec3(0.64, 0.0, 0.12), 0.12), 0.1);
        vec2 r = vec2(body, 1.0);
        r = pick(r, vec2(sd_ellipsoid(p - vec3(0.0, 0.93, 0.02), vec3(0.33, 0.35, 0.33)), 0.0));
        r = pick(r, vec2(length(p - vec3(0.0, 0.84, 0.35)) - 0.06, 0.0));
        float dome = max(length(p - vec3(0.0, 0.98, -0.02)) - 0.4, (0.95 - p.y) + 0.18 * p.z);
        dome = min(dome, sd_ellipsoid(p - vec3(0.0, 0.93, 0.3), vec3(0.27, 0.03, 0.2)));
        r = pick(r, vec2(dome, 6.0));
        r = pick(r, vec2(sd_box(p - vec3(0.0, 0.91, 0.3), vec3(0.2, 0.04, 0.03), 0.04), 5.0));
        r = pick(r, vec2(length(q - vec3(0.67, -0.12, 0.15)) - 0.15, 3.0));
        r = pick(r, vec2(sd_capsule(q, vec3(0.2, -0.32, 0.0), vec3(0.21, -0.82, 0.02), 0.17), 2.0));
        r = pick(r, vec2(sd_ellipsoid(q - vec3(0.21, -0.98, 0.1), vec3(0.2, 0.14, 0.3)), 4.0));
        r = pick(r, vec2(sd_box(p - vec3(0.0, 0.25, -0.4), vec3(0.25, 0.3, 0.1), 0.1), 7.0));
        return r;
    }

    vec3 paint(float m) {
        if (m < 0.5) return vec3(0.96, 0.72, 0.56);
        if (m < 1.5) return vec3(0.82, 0.17, 0.14);
        if (m < 2.5) return vec3(0.2, 0.28, 0.46);
        if (m < 3.5) return vec3(0.92, 0.9, 0.84);
        if (m < 4.5) return vec3(0.38, 0.24, 0.15);
        if (m < 5.5) return vec3(0.12, 0.13, 0.17);
        if (m < 6.5) return vec3(0.8, 0.66, 0.22);
        return vec3(0.3, 0.42, 0.3);
    }

    vec3 normal_at(vec3 p) {
        vec2 e = vec2(0.003, 0.0);
        return normalize(vec3(hero(p + e.xyy).x - hero(p - e.xyy).x,
                              hero(p + e.yxy).x - hero(p - e.yxy).x,
                              hero(p + e.yyx).x - hero(p - e.yyx).x));
    }

    // Soft darkening in creases: sample a little way along the normal and see how much is in the way.
    float crease(vec3 p, vec3 n) {
        float a = 0.0;
        for (int i = 1; i <= 3; i++) {
            float h = 0.07 * float(i);
            a += (h - hero(p + n * h).x) / float(i);
        }
        return clamp(1.0 - 2.2 * a, 0.0, 1.0);
    }

    void main() {
        float time = scene.x;
        vec2 s = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        vec3 ro = vec3(0.0, 0.2, 3.7);
        vec3 rd = normalize(vec3(s, -1.25));

        // The key light, which swings round the character. The character sways a little.
        float turn = scene.y;
        vec3 sun = normalize(vec3(sin(turn) * 0.9, scene.z, cos(turn) * 0.9));
        float sway = 0.45 * sin(time * 0.5);

        // Background: from dark blue-grey to light, set by the slider.
        float bright = scene.w;
        vec3 dark_top = vec3(0.1, 0.12, 0.2);
        vec3 dark_bot = vec3(0.2, 0.22, 0.3);
        vec3 pale_top = vec3(0.8, 0.84, 0.88);
        vec3 pale_bot = vec3(0.93, 0.9, 0.84);
        float v = clamp(uv.y, 0.0, 1.0);
        vec3 back = mix(mix(dark_top, dark_bot, v), mix(pale_top, pale_bot, v), bright);
        vec3 col = back;

        // The floor, with a soft shadow pushed away from the light.
        if (rd.y < -0.001) {
            float tf = (FLOOR - ro.y) / rd.y;
            vec3 f = ro + rd * tf;
            vec2 off = -sun.xz / sun.y * 0.7;
            vec2 d = (f.xz - off) / vec2(0.95, 0.6);
            float shade = 1.0 - clamp(dot(d, d), 0.0, 1.0);
            vec3 ground = mix(back * 0.85, back * 0.55, shade * shade * 1.2);
            col = mix(back, ground, smoothstep(0.0, 0.18, -rd.y));
        }

        // March the ray, turning the character by its sway instead of turning the ray.
        float cs = cos(sway), sn = sin(sway);
        float t = 2.0;
        float closest = 1.0;
        float closest_t = t;
        vec2 hit = vec2(1.0, -1.0);
        for (int i = 0; i < 80; i++) {
            vec3 p = ro + rd * t;
            vec3 q = vec3(cs * p.x - sn * p.z, p.y + 0.03 * sin(time * 2.0), sn * p.x + cs * p.z);
            hit = hero(q);
            if (hit.x / t < closest) { closest = hit.x / t; closest_t = t; }
            if (hit.x < 0.002) break;
            t += hit.x;
            if (t > 8.0) break;
        }
        // The ray did not touch, but passed close: blend, to smooth the silhouette.
        float cover = hit.x < 0.002 ? 1.0 : 1.0 - smoothstep(0.0, 0.0034, closest);
        if (cover > 0.0) {
            float tt = hit.x < 0.002 ? t : closest_t;
            vec3 p = ro + rd * tt;
            vec3 q = vec3(cs * p.x - sn * p.z, p.y + 0.03 * sin(time * 2.0), sn * p.x + cs * p.z);
            vec3 nq = normal_at(q);
            // Turn the normal and the material back into the world.
            vec3 n = vec3(cs * nq.x + sn * nq.z, nq.y, -sn * nq.x + cs * nq.z);
            vec3 albedo = paint(hero(q).y);
            vec3 eye = -rd;

            // How much the surface faces the light: -1 to 1.
            float lam = dot(n, sun);
            // Layer 1: half-Lambert. Squash -1..1 into 0..1 so the far side keeps some light.
            // Without it, everything past the edge of the light is a black cut-out.
            float lit = layer.x > 0.5 ? lam * 0.5 + 0.5 : max(lam, 0.0);
            vec3 shaded;
            if (layer.y > 0.5) {
                // Layer 2: a ramp. Shadow is cool and saturated, light is warm, and the change
                // in between is quick. Darkening alone would only make the colour muddy.
                float k = smoothstep(0.3, 0.7, lit);
                vec3 tint = mix(vec3(0.42, 0.45, 1.0), vec3(1.2, 1.02, 0.8), k);
                shaded = albedo * tint * (0.7 + 0.3 * k);
            } else {
                // Plain darkening: the same colour, just less of it.
                shaded = albedo * (0.06 + 0.94 * lit);
            }
            shaded *= 0.55 + 0.45 * crease(q, nq);
            // Layer 3: a rim. Bright where the surface turns away from the eye, strongest on top.
            if (layer.z > 0.5) {
                float edge = pow(1.0 - clamp(dot(n, eye), 0.0, 1.0), 2.0);
                shaded += vec3(1.0, 0.92, 0.82) * edge * (0.6 + 0.4 * n.y) * 1.25;
            }
            // The goggles catch a bit of shine.
            if (hero(q).y > 4.5 && hero(q).y < 5.5) {
                shaded += vec3(0.5, 0.6, 0.7) * pow(max(dot(n, normalize(sun + eye)), 0.0), 30.0);
            }
            col = mix(col, shaded, cover);
        }
        col += (fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { scene: float4, layer: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "tf2-shading" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(HERO);
        built = true;
    }
    // The light swings from one side to the other, and the pointer can take it.
    var turn = 1.7 * sin(time * 0.5);
    var height = 0.5;
    if hover {
        turn = (px - 80) / 80 * 2.0;
        height = 0.9 - py / 100 * 0.8;
    }
    fill_screen(effect, Numbers {
        float4 { time as f32, turn as f32, height as f32, number_control("background", 0.2) as f32 },
        float4 {
            if toggle("half") { 1.0 } else { 0.0 },
            if toggle("ramp") { 1.0 } else { 0.0 },
            if toggle("rim") { 1.0 } else { 0.0 },
            0.0,
        },
    });
}
