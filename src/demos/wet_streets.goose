namespace wet_streets_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A night street in the rain. The wet look is four things on the ground: it gets darker, it
// gets shinier, puddles show a sharp mirror of the street, and raindrops ring the puddles.
// The mirror is the same street drawn again from a camera under the ground, seen through the
// ground. All of it is one fragment shader: the graphics card runs main() below once per pixel.

let STREET = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 opts;   // time, wetness, ripples on
    };

    const float EYE = 1.7;      // camera height above the road, in metres
    const float HORIZON = 0.36; // screen height of the horizon, 0 at the top
    const float WALL = 7.0;     // the buildings stand this far either side of the middle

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

    // ---- the street above the ground ----
    // Walk the camera down the street.
    float walked() { return opts.x * 1.6; }

    // One window grid on a wall. along is the distance down the street, up is the height.
    vec3 facade(float along, float up, float seed) {
        vec2 cell = vec2(along / 2.4, up / 2.8);
        vec2 id = floor(cell);
        vec2 f = fract(cell);
        float lit = hash(id + seed);
        vec3 wall = vec3(0.045, 0.05, 0.065) * (0.8 + 0.4 * noise(cell * 3.0));
        float win = smoothstep(0.12, 0.17, f.x) * (1.0 - smoothstep(0.62, 0.67, f.x))
                  * smoothstep(0.2, 0.25, f.y) * (1.0 - smoothstep(0.72, 0.77, f.y));
        vec3 glow = mix(vec3(1.0, 0.72, 0.38), vec3(0.6, 0.8, 1.0), hash(id + seed + 9.0));
        if (lit > 0.62) wall = mix(wall, glow * (0.5 + 0.9 * hash(id + 4.0)), win);
        else wall = mix(wall, vec3(0.02, 0.03, 0.045), win);
        return wall;
    }

    // What a ray sees if it travels on above the road. The camera is at height cam, so asking
    // with the camera at minus EYE gives the street as it appears in a mirror under the road.
    vec3 street(vec2 dir, float cam) {
        float shift = walked();
        // Night sky with a glow from the city.
        float up = max(dir.y, 0.0);
        vec3 col = mix(vec3(0.16, 0.12, 0.2), vec3(0.015, 0.02, 0.05), clamp(up * 2.2, 0.0, 1.0));
        float fog = 0.0;
        // The buildings on each side. A ray meets the wall at a distance, and the window
        // pattern is drawn on the wall at that spot.
        for (int s = 0; s < 2; s++) {
            float side = s == 0 ? -1.0 : 1.0;
            if (dir.x * side > 0.001) {
                float z = WALL / (dir.x * side);
                float h = dir.y * z + cam;
                float along = z + shift;
                // Every building along the street has its own height.
                float top = 11.0 + 20.0 * hash(vec2(floor(along / 14.0), side + 3.0));
                if (h > 0.0 && h < top && z < 120.0) {
                    vec3 w = facade(along * (1.0 + 0.0), h, side * 5.0 + floor(along / 14.0));
                    // Neon signs on the walls.
                    float sign_a = fract(along / 30.0 + (s == 0 ? 0.0 : 0.5));
                    if (h > 3.6 && h < 8.5 && sign_a > 0.4 && sign_a < 0.48) {
                        vec3 neon = s == 0 ? vec3(1.0, 0.15, 0.5) : vec3(0.1, 0.9, 1.0);
                        w = neon * (0.9 + 0.25 * sin(h * 14.0));
                    }
                    float f = clamp(z / 110.0, 0.0, 1.0);
                    col = mix(w, vec3(0.1, 0.09, 0.14), f * f);
                }
            }
        }
        // Street lamps: a pole and a glowing head, every 16 metres on both sides.
        for (int k = 0; k < 6; k++) {
            float z = 16.0 * float(k) + 5.0 - mod(shift, 16.0);
            if (z > 1.0) {
                for (int s = 0; s < 2; s++) {
                    float x = s == 0 ? -5.4 : 5.4;
                    vec2 head = vec2(x, 5.6 - cam) / z;
                    vec2 d = dir - head;
                    float r = 0.5 / z;
                    float halo = 1.0 / (1.0 + dot(d, d) / (r * r));
                    col += vec3(1.0, 0.72, 0.38) * (2.2 * halo * halo + 0.5 * halo);
                    // The pole.
                    if (abs(dir.x * z - x) < 0.09 && dir.y * z + cam < 5.6 && dir.y * z + cam > 0.0) {
                        col = vec3(0.03, 0.03, 0.04);
                    }
                }
            }
        }
        return col;
    }

    // ---- raindrop rings ----
    // Ground space is split into cells. Each cell has one drop that lands over and over: a
    // ring grows from the landing spot and fades. The return value is the slope of the water.
    vec2 ripple_slope(vec2 g, float time) {
        vec2 total = vec2(0.0);
        vec2 base = floor(g / 0.9);
        for (int j = -1; j <= 1; j++) {
            for (int i = -1; i <= 1; i++) {
                vec2 id = base + vec2(float(i), float(j));
                float h = hash(id);
                vec2 centre = (id + 0.2 + 0.6 * vec2(h, hash(id + 7.0))) * 0.9;
                float age = fract(time * 0.9 + h * 3.7 + hash(id + 3.0));
                float radius = age * 0.4;
                vec2 d = g - centre;
                float dist = length(d);
                float x = dist - radius;
                float env = exp(-x * x / 0.0009) * (1.0 - age) * (1.0 - age);
                // Slope of a travelling wave: its height is cos(x * freq) under a bump.
                float slope = -sin(x * 70.0) * 70.0 * env;
                total += d / (dist + 0.001) * slope * 0.012;
            }
        }
        return total;
    }

    void main() {
        float time = opts.x;
        float wet = opts.y;
        vec2 dir = vec2((uv.x - 0.5) * 1.6, HORIZON - uv.y);
        vec3 col;
        if (dir.y >= -0.002) {
            col = street(dir, EYE);
        } else {
            // A point on the road: where the ray from the eye meets the ground.
            float z = EYE / -dir.y;
            vec2 g = vec2(dir.x * z, z + walked());
            float ax = abs(g.x);
            // Asphalt, kerb and paving slabs, plus dashes down the middle.
            vec3 albedo = vec3(0.075, 0.075, 0.085) * (0.75 + 0.5 * noise(g * 3.0) + 0.2 * noise(g * 11.0));
            float far_fade = 1.0 - smoothstep(10.0, 40.0, z);
            if (ax > 5.0) {
                vec2 slab = abs(fract(g / 1.3) - 0.5);
                float joint = 1.0 - smoothstep(0.46, 0.49, max(slab.x, slab.y));
                albedo = vec3(0.16, 0.15, 0.16) * (0.85 + 0.3 * noise(g * 4.0));
                albedo *= 1.0 - (1.0 - joint) * 0.0 - (smoothstep(0.46, 0.49, max(slab.x, slab.y))) * 0.45 * far_fade;
            }
            if (ax > 4.85 && ax < 5.05) albedo = vec3(0.3, 0.29, 0.3);
            if (ax < 0.07 && fract(g.y / 5.0) < 0.5) albedo = vec3(0.55, 0.5, 0.35);

            // Puddles: more of the ground counts as puddle as the wetness goes up. They gather
            // in the road and are thinner on the paving.
            float blot = 0.65 * noise(g * 0.55 + 4.0) + 0.35 * noise(g * 1.7 + 11.0);
            float cutoff = 1.0 - wet * 0.5 - (ax > 5.0 ? 0.0 : 0.06);
            float puddle = smoothstep(cutoff - 0.03, cutoff + 0.03, blot) * step(0.02, wet);
            // Wet ground is darker, a puddle more so.
            albedo *= 1.0 - wet * 0.5;
            albedo *= 1.0 - puddle * 0.5;

            // Light from the lamps on the ground.
            float pools = 0.0;
            for (int k = 0; k < 6; k++) {
                float lz = 16.0 * float(k) + 5.0 - mod(walked(), 16.0);
                vec2 a = g - vec2(-5.4, lz + walked());
                vec2 b = g - vec2(5.4, lz + walked());
                pools += 1.0 / (1.0 + dot(a, a) / 30.0) + 1.0 / (1.0 + dot(b, b) / 30.0);
            }
            vec3 lit = albedo * (0.5 + 2.4 * pools * vec3(1.0, 0.75, 0.45));

            // The mirror. The ray that looks up out of the ground is the ray that looked down at
            // it, flipped. Raindrop rings tilt the water, which tilts the mirrored ray.
            vec2 flipped = vec2(dir.x, -dir.y);
            vec2 tilt = vec2(0.0);
            if (opts.z > 0.5 && wet > 0.02) {
                tilt = ripple_slope(g, time) * (0.2 + 0.8 * puddle) * smoothstep(0.0, 0.3, wet);
            }
            vec2 mirrored = flipped + vec2(tilt.x, tilt.y * 0.7);
            float cosine = -dir.y / length(vec3(dir, 1.0));
            float fresnel = 0.03 + 0.97 * pow(1.0 - cosine, 5.0);
            vec3 sharp = street(mirrored, -EYE);
            // Wet road that is not a puddle is rough: the mirror is smeared into streaks.
            vec3 smear = vec3(0.0);
            for (int i = 0; i < 6; i++) {
                float o = float(i) - 2.5;
                float jitter = hash(gl_FragCoord.xy + float(i)) - 0.5;
                vec2 d2 = mirrored + vec2(jitter * 0.01, o * 0.045 * (0.4 + 0.6 * far_fade + 0.3));
                smear += street(d2, -EYE) / 6.0;
            }
            float shine_wet = wet * (0.12 + 0.88 * fresnel);
            float shine_pud = 0.35 + 0.65 * fresnel;
            float shine_dry = 0.02 + 0.1 * fresnel;
            vec3 gloss = mix(smear * mix(shine_dry, shine_wet, smoothstep(0.0, 0.3, wet)), sharp * shine_pud, puddle);
            col = lit * (1.0 - mix(shine_wet, shine_pud, puddle) * 0.7) + gloss;
            // Each ring catches a little light on its crest.
            col += vec3(0.5, 0.55, 0.65) * min(length(tilt) * 4.0, 1.0) * puddle * far_fade;
            // The road fades into mist where it meets the far end of the street.
            col = mix(col, vec3(0.1, 0.09, 0.14), smoothstep(40.0, 120.0, z) * 0.8);
        }
        // Falling rain, drawn as faint streaks in front of everything.
        float u = uv.x * 170.0 + uv.y * 10.0;
        float h = hash(vec2(floor(u), 5.0));
        float y = fract(uv.y * 1.3 + time * (1.6 + h) + h * 9.0);
        float streak = (1.0 - abs(fract(u) - 0.5) * 2.0) * (1.0 - smoothstep(0.0, 0.07, y)) * step(0.65, h);
        col += vec3(0.5, 0.6, 0.75) * streak * 0.12 * smoothstep(0.0, 0.2, wet);

        // Tone map and show.
        col = col / (1.0 + col);
        col = pow(col, vec3(0.85));
        col += (hash(gl_FragCoord.xy + 17.0) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { opts: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "wet-streets" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(STREET);
        built = true;
    }
    fill_screen(effect, Numbers {
        float4 { time as f32, number_control("wetness", 0.75) as f32, if toggle("ripples") { 1.0 } else { 0.0 }, 0.0 },
    });
}
