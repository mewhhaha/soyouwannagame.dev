namespace toon_smoke_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A cartoon explosion. The smoke is not a particle system of soft sprites. It is a handful of
// big, flat puffs. Each puff pops out quickly, turns as it drifts up, then shrinks away to
// nothing. Each one is drawn with two hard tones, a dark outline and one curl inside, and it
// is hot yellow at first and goes pale grey as it ages. This is how you build the look.
// The soft version below is drawn from the same puffs, for comparison.
// All of it is one fragment shader: the graphics card runs main() below once per pixel.

let BLAST = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D islands;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 frame;   // time, number of puffs, soft smoke on
    };

    const float PERIOD = 4.0;   // seconds between explosions
    const float TAU = 6.2831853;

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
    // Edges are smoothed over one pixel (a pixel is about 0.0025 here).
    float cover(float d) {
        return 1.0 - smoothstep(-0.0012, 0.0012, d);
    }
    vec2 turn(vec2 v, float a) {
        return vec2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a));
    }

    // Distance to the outline of a puff, in units where the puff has radius 1: a ring of
    // round lobes round a middle ball. Where lobes meet there are sharp notches, like a cartoon cloud.
    float puff_shape(vec2 u, float spin) {
        float d = length(u) - 0.66;
        for (int j = 0; j < 5; j++) {
            float a = spin + float(j) * TAU / 5.0;
            d = min(d, length(u - 0.52 * vec2(cos(a), sin(a))) - 0.5);
        }
        return d;
    }

    // One curl, an open spiral, drawn inside the puff in the puff's own turning space.
    float curl(vec2 u) {
        vec2 c = u - vec2(0.2, -0.08);
        float rho = length(c);
        float ang = atan(c.y, c.x) + 3.14159;
        float best = 1.0;
        for (int k = 0; k < 2; k++) {
            float want = 0.06 + 0.07 * (ang + TAU * float(k));
            best = min(best, abs(rho - want));
        }
        // Do not draw the outermost bit of the spiral, so it ends before it touches the edge.
        return rho > 0.05 && rho < 0.4 ? best - 0.026 : 1.0;
    }

    void main() {
        float time = frame.x;
        vec2 p = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        bool soft = frame.z > 0.5;

        vec3 col = texture(islands, uv).rgb * vec3(0.83, 0.91, 0.98);
        float bank = -0.24 + 0.015 * sin(p.x * 9.0);
        if (p.y < bank) col = mix(vec3(0.28, 0.58, 0.19), vec3(0.65, 0.84, 0.24), step(bank - 0.05, p.y));

        // Each explosion is picked by number, so the same time always gives the same picture.
        float cycle = floor(time / PERIOD);
        float age = time - cycle * PERIOD;
        vec2 origin = vec2((hash(vec2(cycle, 1.0)) - 0.5) * 0.6, -0.2);

        // The barrel before the blast: it flashes, then goes.
        if (age < 0.5) {
            vec2 b = p - origin - vec2(0.0, 0.05);
            float body = length(max(abs(b) - vec2(0.045, 0.06), 0.0)) - 0.012;
            if (body < 0.0 && age < 0.3) {
                vec3 wood = abs(b.y) < 0.012 || abs(b.y - 0.04) < 0.008 ? vec3(0.3, 0.3, 0.38) : vec3(0.62, 0.38, 0.22);
                if (b.x > 0.02) wood *= 0.78;
                col = mix(wood, vec3(1.0), step(0.0, sin(age * 70.0)) * 0.6);
            }
        }

        // Debris chunks in arcs.
        for (int i = 0; i < 7; i++) {
            float h = hash(vec2(cycle + 10.0, float(i)));
            float h2 = hash(vec2(cycle + 20.0, float(i)));
            float t = age - 0.3;
            if (t > 0.0) {
                vec2 v = vec2((h - 0.5) * 1.1, 0.5 + h2 * 0.5);
                vec2 at = origin + vec2(0.0, 0.05) + v * t - vec2(0.0, 0.9) * t * t;
                vec2 d = turn(p - at, t * (4.0 + 8.0 * h));
                float box = length(max(abs(d) - vec2(0.02, 0.008), 0.0)) - 0.003;
                if (at.y > -0.32) col = mix(col, vec3(0.35, 0.2, 0.12), cover(box));
            }
        }

        // The puffs, back to front.
        int count = int(frame.y);
        for (int i = 0; i < 16; i++) {
            if (i >= count) break;
            float fi = float(i);
            float h1 = hash(vec2(cycle, fi + 30.0));
            float h2 = hash(vec2(cycle, fi + 50.0));
            float h3 = hash(vec2(cycle, fi + 70.0));
            // Life of this puff, 0 to 1.
            float delay = 0.04 + 0.025 * fi;
            float life = 2.0 + 0.9 * h1;
            float ph = (age - delay) / life;
            if (ph <= 0.0 || ph >= 1.0) continue;

            // Fan out over the upper half, fast at first. Then it keeps rising.
            float dir = 0.25 + 2.64 * fract(fi * 0.618 + 0.3 * hash(vec2(cycle, 5.0)));
            float out_speed = 0.14 + 0.3 * h3;
            // The first puff is the fireball: big, and it stays low.
            if (i == 0) { dir = 1.57; out_speed = 0.05; }
            vec2 centre = origin + vec2(cos(dir) * 1.2, sin(dir) * 0.8) * out_speed * (1.0 - pow(1.0 - ph, 3.0))
                + vec2(0.0, 0.09 * ph + 0.02);
            // Pop out quickly, hold, then shrink to nothing.
            float pop = 1.0 - pow(1.0 - min(ph * 4.0, 1.0), 3.0);
            float melt = 1.0 - smoothstep(0.55, 1.0, ph);
            float r = (i == 0 ? 0.2 : 0.085 + 0.07 * h2) * pop * melt;
            float spin = (h1 - 0.5) * 6.0 + ph * (h3 > 0.5 ? 2.4 : -2.4);

            vec2 q = (p - centre) / max(r, 0.0001);
            if (length(q) > 1.3) continue;
            vec2 u = turn(q, -spin);
            // Hot yellow when young, pale grey when old.
            float cool = smoothstep(0.2, 0.85, ph);
            if (soft) {
                // Soft smoke: a blurry blob eaten away by noise, shaded with a smooth gradient.
                float n = noise(q * 2.6 + fi * 7.0 + time * 0.3) * 0.7 + noise(q * 5.5 + fi) * 0.3;
                float dens = smoothstep(1.05, 0.15, length(q) + 0.55 * (n - 0.5));
                float lightness = clamp(0.5 + 0.35 * dot(q, vec2(-0.5, 0.8)) + 0.25 * (n - 0.5), 0.0, 1.0);
                vec3 grey = mix(vec3(0.3, 0.3, 0.33), vec3(0.78, 0.78, 0.8), lightness);
                vec3 fire = mix(vec3(0.9, 0.35, 0.1), vec3(1.0, 0.8, 0.35), lightness);
                vec3 smoke = mix(fire, grey, cool);
                col = mix(col, smoke, dens * 0.75 * (1.0 - smoothstep(0.7, 1.0, ph)));
                continue;
            }
            vec3 lit = mix(vec3(1.0, 0.86, 0.38), vec3(0.97, 0.95, 0.92), cool);
            vec3 shade = mix(vec3(0.95, 0.5, 0.18), vec3(0.62, 0.6, 0.76), cool);
            vec3 ink = vec3(0.2, 0.15, 0.27);
            float d = puff_shape(u, 0.4) * r;
            float inside = cover(d);
            if (inside > 0.0) {
                // Two tones: the side facing away from the light is the darker one. The
                // light does not turn with the puff, so the puff turns under it.
                bool dark = length(q - vec2(-0.3, 0.35)) > 0.95;
                vec3 body = dark ? shade : lit;
                // The curl and the outline, in the same ink.
                float stroke = curl(u) * r;
                body = mix(body, ink, cover(stroke) * 0.9);
                float edge = cover(d + 0.007);
                body = mix(ink, body, edge);
                col = mix(col, body, inside);
            }
        }
        // A white flash as it goes off.
        float flash = 1.0 - smoothstep(0.0, 0.18, age - 0.3);
        if (age > 0.3) col = mix(col, vec3(1.0, 0.97, 0.85), flash * 0.55 * (1.0 - smoothstep(0.0, 0.5, length(p - origin - vec2(0.0, 0.1)))));
        col += (hash(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { frame: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;
var coast = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var ready = false;

export "toon-smoke" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(BLAST);
        coast = gfx::texture2d(960, 600);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    if !ready { ready = gpu_upload_art(coast.id, "bg/islands.webp"); }
    gfx::begin_screen(float4 { 0.12, 0.34, 0.56, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, coast, linear);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { time as f32, floor(number_control("puffs", 8) + 0.5) as f32, if toggle("soft") { 1.0 } else { 0.0 }, 0.0 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
