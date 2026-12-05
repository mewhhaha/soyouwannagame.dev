namespace caustics_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// The dancing light on a sea floor. Sunlight bends as it enters the waves and piles up into
// bright lines. This is how you build that look: two networks of wobbling lines, drawn at
// different sizes and scrolling in different directions, laid over each other. The result is
// projected straight down from the surface onto whatever is below, so it wraps the floor and
// the rocks alike, and it fades as the water gets deeper.
// All of it is one fragment shader: the graphics card runs main() below once per pixel.

let REEF = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 camera;   // camera x, camera z, yaw, pitch
        vec4 light;    // pattern time, strength, caustics on, fade with depth on
    };

    const float SURFACE = 5.0;   // height of the water surface; the floor is closest 0
    const float CELL = 6.0;      // rocks are placed on a grid with this spacing
    const vec3 SUN = vec3(0.25, 0.95, 0.15);

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }
    vec2 hash2(vec2 p) {
        return vec2(hash(p), hash(p + 41.7));
    }
    float noise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
                   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
    }

    // ---- the light pattern ----
    // The edges of a field of cells whose centres drift about. Near an edge the two closest
    // centres are almost equally far away, so their difference is small there.
    float cell_edges(vec2 p, float t) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        float closest = 8.0;
        float runner_up = 8.0;
        for (int y = -1; y <= 1; y++) {
            for (int x = -1; x <= 1; x++) {
                vec2 g = vec2(float(x), float(y));
                vec2 o = 0.5 + 0.45 * sin(t + 6.2831 * hash2(i + g));
                vec2 r = g + o - f;
                float d = dot(r, r);
                if (d < closest) { runner_up = closest; closest = d; }
                else if (d < runner_up) { runner_up = d; }
            }
        }
        return sqrt(runner_up) - sqrt(closest);
    }
    // One network of bright lines, wobbled by a slow warp.
    float lines(vec2 p, float t) {
        p += 0.3 * vec2(sin(p.y * 1.7 + t * 0.9), sin(p.x * 1.3 - t * 0.7));
        float edge = cell_edges(p, t);
        float line = 1.0 - smoothstep(0.0, 0.2, edge);
        return line * line;
    }
    // Two networks, different sizes, scrolling against each other. Where lines of both cross, it is brightest.
    float caustic(vec2 p, float t) {
        float a = lines(p * 0.8 + vec2(t * 0.15, 0.0), t * 0.7);
        float b = lines(p * 1.15 + vec2(0.0, -t * 0.12) + 7.7, t * 0.6 + 3.0);
        return 0.5 * (a + b) + 1.3 * a * b;
    }

    // ---- the sea floor and the rocks ----
    float sand(vec2 p) {
        return 0.06 * sin(p.x * 2.2 + 2.5 * noise(p * 0.7)) + 0.2 * noise(p * 0.22);
    }
    // One rock per grid cell, most of them. A lumpy half-buried ball.
    float rock(vec3 p, vec2 cell) {
        vec2 h = hash2(cell);
        if (h.x < 0.3) return 9.0;
        float r = 0.8 + 1.5 * hash(cell + 3.0);
        vec3 c = vec3((cell + 0.5 + (h - 0.5) * 0.5) * CELL, r * 0.3).xzy;
        vec3 q = (p - c) / vec3(1.0, 0.75, 1.0);
        float lump = 0.12 * sin(q.x * 3.1 + h.x * 9.0) * sin(q.y * 2.7) * sin(q.z * 3.3 + h.y * 9.0);
        return (length(q) - r + lump) * 0.8;
    }
    float scene(vec3 p) {
        float d = p.y - sand(p.xz);
        if (p.y > 3.6) return d;
        vec2 base = floor(p.xz / CELL);
        for (int y = -1; y <= 1; y++) {
            for (int x = -1; x <= 1; x++) {
                d = min(d, rock(p, base + vec2(float(x), float(y))));
            }
        }
        return d;
    }
    vec3 normal_at(vec3 p) {
        vec2 e = vec2(0.02, 0.0);
        return normalize(vec3(scene(p + e.xyy) - scene(p - e.xyy),
                              scene(p + e.yxy) - scene(p - e.yxy),
                              scene(p + e.yyx) - scene(p - e.yyx)));
    }

    void main() {
        // The ray through this pixel, turned by yaw and tilted by pitch.
        vec2 s = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        float cy = cos(camera.z), sy = sin(camera.z), cp = cos(camera.w), sp = sin(camera.w);
        float up = s.y * cp + 0.9 * sp;
        float ahead = -s.y * sp + 0.9 * cp;
        vec3 rd = normalize(vec3(s.x * cy + ahead * sy, up, -s.x * sy + ahead * cy));
        vec3 ro = vec3(camera.x, 2.1, camera.y);

        // Water: light fades and goes green-blue with distance, red first.
        vec3 water = vec3(0.02, 0.26, 0.34);
        vec3 glow = vec3(0.12, 0.62, 0.66);
        vec3 col = mix(water, glow, clamp(rd.y * 2.2 + 0.25, 0.0, 1.0));

        // March the ray until it touches the floor or a rock.
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 90; i++) {
            float d = scene(ro + rd * t);
            if (d < 0.01 * t + 0.005) { hit = true; break; }
            t += d * 0.8;
            if (t > 60.0) break;
        }
        if (hit) {
            vec3 p = ro + rd * t;
            vec3 n = normal_at(p);
            // Sand is pale and ripples; rocks are grey-brown with a green fuzz on top.
            float on_rock = smoothstep(0.1, 0.5, p.y - sand(p.xz) - 0.05);
            vec3 sand_col = vec3(0.8, 0.72, 0.5) * (0.85 + 0.25 * noise(p.xz * 6.0));
            vec3 rock_col = mix(vec3(0.42, 0.39, 0.37), vec3(0.3, 0.46, 0.28), smoothstep(0.55, 0.9, n.y) * noise(p.xz * 3.0 + 5.0));
            vec3 albedo = mix(sand_col, rock_col * (0.8 + 0.4 * noise(p.xz * 9.0)), on_rock);

            // How deep this point is. Light is absorbed on its way down, red first.
            float depth = SURFACE - p.y;
            vec3 sun_tint = exp(-depth * vec3(0.16, 0.07, 0.06));
            // Follow the sunlight up to the surface to find where the pattern should be read.
            vec2 where_on_surface = p.xz + SUN.xz / SUN.y * depth;
            float c = caustic(where_on_surface, light.x);
            // The pattern is strongest closest the surface and washes out below.
            float fade = light.w > 0.5 ? exp(-depth * 0.22) : 1.0;
            float amount = light.z > 0.5 ? clamp(1.0 + light.y * 2.6 * fade * (c - 0.3), 0.0, 4.0) : 1.0;
            float facing = max(dot(n, normalize(SUN)), 0.0);
            vec3 lit = albedo * (vec3(0.1, 0.19, 0.24) + vec3(1.0, 0.95, 0.8) * sun_tint * facing * amount * 1.3);
            // Fog by distance.
            float mist = 1.0 - exp(-t * 0.075);
            col = mix(lit, mix(water, glow, 0.25), mist);
        }
        // A little grain hides banding in the dark water.
        col += (hash(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { camera: float4, light: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "caustics" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(REEF);
        built = true;
    }
    // Swim forward, swaying a little. The pointer turns the head instead.
    var yaw = sin(time * 0.17) * 0.35;
    var pitch = -0.32 + sin(time * 0.11) * 0.04;
    if hover {
        yaw = (px - 80) / 80 * 0.9;
        pitch = -0.32 + (50 - py) / 50 * 0.5;
    }
    fill_screen(effect, Numbers {
        float4 { (sin(time * 0.2) * 1.5) as f32, (time * 0.9) as f32, yaw as f32, pitch as f32 },
        float4 {
            (time * number_control("speed", 1)) as f32,
            number_control("strength", 1) as f32,
            if toggle("caustics") { 1.0 } else { 0.0 },
            if toggle("fade") { 1.0 } else { 0.0 },
        },
    });
}
