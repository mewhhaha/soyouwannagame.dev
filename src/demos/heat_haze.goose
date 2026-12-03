namespace heat_haze_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Heat haze is not drawn, it is a lookup trick. The scene is painted as normal. Then each
// pixel reads the scene from a slightly different spot, nudged by noise that scrolls upward.
// The nudge is strongest right above the hot ground and fades with height, so the horizon
// and the plume over the barrel wobble while the sky stays still.
// Here the scene is a function the shader can call anywhere, so "read from a different
// spot" is just calling it with a shifted position.

let HAZE = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 view;   // time, strength, haze on, show the mask
    };

    const float HORIZON = 0.52;
    const float CAMERA = 0.8;      // camera height above the road, in world units
    const vec2 BARREL = vec2(0.528, 0.648);   // where the barrel stands on the ground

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
    // Signed distance to a box, and how much of a pixel it covers.
    float box_dist(vec2 p, vec2 centre, vec2 half_size) {
        vec2 q = abs(p - centre) - half_size;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
    }
    float cover(float d) { return 1.0 - smoothstep(-0.0015, 0.0015, d); }

    // The scene, at any point p: x runs 0 to 1.6 across, y runs 0 to 1 from the top.
    vec3 scene(vec2 p) {
        float time = view.x;
        float up = clamp((HORIZON - p.y) / HORIZON, 0.0, 1.0);
        vec3 horizon_col = vec3(0.95, 0.83, 0.66);
        vec3 col = mix(horizon_col, vec3(0.24, 0.5, 0.84), pow(up, 0.55));
        // Sun and a few thin clouds.
        float sun = length(p - vec2(1.2, 0.2));
        col += vec3(1.0, 0.8, 0.5) * 0.45 * exp(-sun * 5.0);
        col = mix(col, vec3(1.0, 0.97, 0.86), cover(sun - 0.045));
        float cloud = smoothstep(0.6, 0.85, noise(vec2(p.x * 3.0 + time * 0.01, p.y * 11.0)));
        col = mix(col, vec3(1.0), cloud * 0.5 * smoothstep(0.1, 0.45, up));

        // Two ridges of flat-topped mesas. Hard edges show the wobble best.
        float far = HORIZON - 0.03 - 0.1 * smoothstep(0.47, 0.53, noise(vec2(p.x * 2.2 + 1.0, 0.5)));
        col = mix(col, vec3(0.74, 0.6, 0.64) * 0.95 + 0.05 * horizon_col, smoothstep(far - 0.002, far + 0.002, p.y));
        float near = HORIZON - 0.012 - 0.07 * smoothstep(0.47, 0.53, noise(vec2(p.x * 3.7 + 9.0, 2.5)));
        vec3 rock = mix(vec3(0.62, 0.34, 0.27), vec3(0.45, 0.22, 0.2), 0.5 + 0.5 * sin(p.y * 260.0));
        col = mix(col, rock, smoothstep(near - 0.002, near + 0.002, p.y));

        // Ground, in perspective. s is the screen size of one world unit at this depth.
        if (p.y > HORIZON - 0.001) {
            float s = max((p.y - HORIZON) / CAMERA, 0.0004);
            float wx = (p.x - 0.8) / s;
            float depth = 0.5 / s;
            vec3 sand = mix(vec3(0.88, 0.7, 0.46), vec3(0.76, 0.53, 0.33), noise(vec2(wx * 1.3, depth * 3.0)));
            vec3 ground = sand;
            float on_road = 1.0 - smoothstep(1.1, 1.14, abs(wx));
            vec3 asphalt = mix(vec3(0.27, 0.27, 0.3), vec3(0.34, 0.33, 0.35), noise(vec2(wx * 6.0, depth * 9.0)));
            // Hot asphalt in the distance looks like it reflects the sky.
            asphalt = mix(asphalt, vec3(0.8, 0.86, 0.95), 0.75 * (1.0 - smoothstep(0.52, 0.68, p.y)));
            ground = mix(ground, asphalt, on_road);
            float edge = smoothstep(0.96, 1.0, abs(wx)) * (1.0 - smoothstep(1.04, 1.08, abs(wx)));
            ground = mix(ground, vec3(0.9, 0.85, 0.7), edge * on_road);
            float dash = (1.0 - smoothstep(0.05, 0.08, abs(wx))) * step(fract(depth * 0.35), 0.5);
            ground = mix(ground, vec3(0.97, 0.88, 0.4), dash);
            // Far ground fades into the haze colour at the horizon.
            col = mix(horizon_col, ground, 0.5 + 0.5 * smoothstep(0.0, 0.05, p.y - HORIZON));
        }

        // Cacti on the left.
        for (int i = 0; i < 6; i++) {
            float depth = 3.5 + 3.1 * float(i);
            float s = 0.5 / depth;
            vec2 foot = vec2(0.8 + (-2.4 - 0.8 * hash(vec2(float(i), 4.0))) * s, HORIZON + CAMERA * s);
            float d = box_dist(p, foot - vec2(0.0, 0.9 * s), vec2(0.17 * s, 0.9 * s));
            d = min(d, box_dist(p, foot - vec2(0.5 * s, 1.0 * s), vec2(0.35 * s, 0.1 * s)));
            d = min(d, box_dist(p, foot - vec2(0.6 * s, 1.3 * s), vec2(0.1 * s, 0.3 * s)));
            col = mix(col, vec3(0.2, 0.44, 0.26), cover(d - 0.0006));
        }
        // Telephone poles on the right.
        for (int i = 0; i < 10; i++) {
            float depth = 2.6 + 2.2 * float(i);
            float s = 0.5 / depth;
            vec2 foot = vec2(0.8 + 1.9 * s, HORIZON + CAMERA * s);
            float d = box_dist(p, foot - vec2(0.0, 1.2 * s), vec2(max(0.05 * s, 0.0008), 1.2 * s));
            d = min(d, box_dist(p, foot - vec2(0.0, 2.2 * s), vec2(0.45 * s, max(0.04 * s, 0.0008))));
            col = mix(col, vec3(0.2, 0.13, 0.1), cover(d));
        }

        // A car coming down the road.
        float away = 26.0 - 20.0 * fract(time / 14.0);
        float cs = 0.5 / away;
        vec2 cf = vec2(0.8 + 0.55 * cs, HORIZON + CAMERA * cs);
        float body = box_dist(p, cf - vec2(0.0, 0.4 * cs), vec2(0.95 * cs, 0.4 * cs));
        float cab = box_dist(p, cf - vec2(0.0, 1.0 * cs), vec2(0.7 * cs, 0.3 * cs));
        col = mix(col, vec3(0.78, 0.16, 0.14), cover(min(body, cab)));
        col = mix(col, vec3(0.14, 0.2, 0.28), cover(box_dist(p, cf - vec2(0.0, 1.0 * cs), vec2(0.55 * cs, 0.2 * cs))));
        col = mix(col, vec3(1.0, 0.95, 0.7), cover(box_dist(p, cf - vec2(0.62 * cs, 0.45 * cs), vec2(0.17 * cs, 0.1 * cs))));
        col = mix(col, vec3(1.0, 0.95, 0.7), cover(box_dist(p, cf - vec2(-0.62 * cs, 0.45 * cs), vec2(0.17 * cs, 0.1 * cs))));

        // A burning barrel by the road: the second heat source.
        float bs = (BARREL.y - HORIZON) / CAMERA;
        float drum = box_dist(p, BARREL - vec2(0.0, 0.5 * bs), vec2(0.36 * bs, 0.5 * bs));
        vec3 metal = mix(vec3(0.5, 0.22, 0.14), vec3(0.3, 0.12, 0.1), step(0.5, fract(p.y / (0.4 * bs))));
        col = mix(col, metal, cover(drum));
        vec2 f = (p - (BARREL - vec2(0.0, 1.45 * bs))) / vec2(0.3 * bs, 0.62 * bs);
        f.x += 0.25 * sin(f.y * 5.0 - time * 9.0) * (1.0 + f.y);
        float flame = 1.0 - smoothstep(0.85, 1.0, length(f * vec2(1.0, f.y > 0.0 ? 1.0 : 0.6)));
        col = mix(col, mix(vec3(1.0, 0.55, 0.12), vec3(1.0, 0.9, 0.4), 1.0 - length(f)), flame);
        return col;
    }

    // How hot the air is at this screen position: 1 on the ground, fading with height.
    float heat(vec2 p) {
        // Over the ground and the road: strongest at the horizon.
        float above = HORIZON - p.y;
        float field = above > 0.0 ? exp(-above / 0.07) : exp(above / 0.16);
        // Over the barrel: a plume that widens as it rises.
        float h = (BARREL.y - 0.13) - p.y;
        float spread = 0.02 + 0.35 * max(h, 0.0);
        float lateral = (p.x - BARREL.x) / spread;
        float plume = h > 0.0 ? exp(-h / 0.3) * exp(-lateral * lateral) * smoothstep(0.0, 0.03, h) : 0.0;
        return clamp(max(field * 0.8, plume * 1.4), 0.0, 1.5);
    }

    void main() {
        float time = view.x;
        vec2 p = vec2(uv.x * 1.6, uv.y);
        float mask = heat(p) * view.z;
        // Noise that scrolls upward: sampling at y + time makes the pattern climb the screen.
        vec2 q = vec2(p.x * 26.0, p.y * 12.0 + time * 1.4);
        float n = noise(q) * 0.65 + noise(q * 2.3 + 7.0) * 0.35;
        float m = noise(q * 1.3 + vec2(3.0, 11.0));
        vec2 shift = (vec2(n, m) - 0.5) * vec2(0.05, 0.02) * view.y * mask;
        vec3 col = scene(p + shift);
        // Optional: paint the mask red to see where the effect is applied.
        col = mix(col, vec3(1.0, 0.1, 0.1), clamp(mask, 0.0, 1.0) * 0.5 * view.w);
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { view: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "heat-haze" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(HAZE);
        built = true;
    }
    let on = toggle("haze");
    fill_screen(effect, Numbers {
        float4 { time as f32, number_control("strength", 1) as f32, if on { 1.0 } else { 0.0 }, if toggle("mask") { 1.0 } else { 0.0 } },
    });
}
