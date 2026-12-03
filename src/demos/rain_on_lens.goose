namespace rain_on_lens_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Rain on a visor or a camera lens is a second layer on top of the finished picture.
// Pass 1 draws the scene behind the glass into a texture.
// Pass 2 draws the glass. Where a water drop sits, each pixel reads the scene from a mirrored
// spot, which gives the drop a small upside-down copy of the view. Where a drop has slid, a
// thin trail stays behind. Fog is a blurred copy of the scene that only drops and trails clear.

// ---------- pass 1: the night street behind the glass ----------

let STREET = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 clock;   // time
    };

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }
    // 1 inside a box, with a soft edge.
    float box_cover(vec2 p, vec2 lo, vec2 hi) {
        vec2 a = smoothstep(lo - 0.002, lo + 0.002, p) * (1.0 - smoothstep(hi - 0.002, hi + 0.002, p));
        return a.x * a.y;
    }
    // A round light: a hot core and a wide, soft halo.
    vec3 lamp(vec2 p, vec2 at, vec3 tint, float size) {
        float d = length(p - at);
        return tint * (1.2 * (1.0 - smoothstep(size * 0.25, size * 0.4, d)) + 0.7 * exp(-d * d / (size * size)));
    }
    // The same light seen in the wet road: a long vertical smear.
    vec3 wet(vec2 p, float x, vec3 tint) {
        float k = clamp((p.y - 0.76) / 0.24, 0.0, 1.0);
        float ripple = 0.65 + 0.35 * sin(p.y * 110.0 + x * 37.0);
        return tint * exp(-pow((p.x - x) / (0.012 + 0.03 * k), 2.0)) * (1.0 - k) * 0.55 * ripple * step(0.76, p.y);
    }

    void main() {
        float time = clock.x;
        vec2 p = vec2(uv.x * 1.6, uv.y);

        // Sky with a purple glow of city light near the rooftops.
        vec3 col = mix(vec3(0.05, 0.07, 0.2), vec3(0.45, 0.2, 0.36), pow(clamp(p.y / 0.7, 0.0, 1.0), 2.2));

        // Two rows of buildings, far then near, with lit windows.
        for (int row = 0; row < 2; row++) {
            float count = 10.0 - 4.0 * float(row);
            float bx = p.x * count + 3.7 * float(row);
            float id = floor(bx);
            float fx = fract(bx);
            float top = 0.72 - (0.1 + 0.36 * hash(vec2(id, float(row)))) * (row == 0 ? 0.85 : 1.0);
            if (p.y > top && p.y < 0.78) {
                col = row == 0 ? vec3(0.16, 0.15, 0.3) : vec3(0.06, 0.065, 0.14);
                vec2 cell = vec2(fx * 4.0, (p.y - top) / (0.032 + 0.008 * float(row)));
                vec2 wid = floor(cell);
                vec2 wf = fract(cell);
                float win = step(0.2, wf.x) * step(wf.x, 0.8) * step(0.25, wf.y) * step(wf.y, 0.8);
                float on = step(0.35, hash(wid + id * 13.1 + float(row) * 5.0));
                vec3 lit = mix(vec3(1.0, 0.78, 0.4), vec3(0.5, 0.82, 1.0), step(0.8, hash(wid.yx + id)));
                col = mix(col, lit * (0.7 + 0.25 * float(row)), win * on);
            }
        }
        // Two neon signs.
        col = mix(col, vec3(1.0, 0.25, 0.6), box_cover(p, vec2(0.62, 0.44), vec2(0.86, 0.475)));
        col += vec3(1.0, 0.2, 0.5) * 0.22 * exp(-pow((p.x - 0.74) / 0.18, 2.0) - pow((p.y - 0.46) / 0.05, 2.0));
        col = mix(col, vec3(0.3, 0.95, 1.0), box_cover(p, vec2(1.06, 0.5), vec2(1.22, 0.53)));
        col += vec3(0.2, 0.9, 1.0) * 0.2 * exp(-pow((p.x - 1.14) / 0.12, 2.0) - pow((p.y - 0.515) / 0.04, 2.0));

        // The road, wet and dark, with a pavement above it.
        if (p.y >= 0.76) col = mix(vec3(0.07, 0.07, 0.1), vec3(0.015, 0.02, 0.035), (p.y - 0.76) / 0.24);

        // Street lamps with their reflections.
        vec3 warm = vec3(1.0, 0.66, 0.26);
        for (int i = 0; i < 6; i++) {
            float x = 0.12 + 0.27 * float(i);
            col = mix(col, vec3(0.03, 0.03, 0.05), box_cover(p, vec2(x - 0.004, 0.54), vec2(x + 0.004, 0.77)));
            col += lamp(p, vec2(x, 0.53), warm, 0.05) + wet(p, x, warm);
        }
        // A traffic light.
        float tx = 1.4;
        col = mix(col, vec3(0.03, 0.03, 0.05), box_cover(p, vec2(tx - 0.004, 0.5), vec2(tx + 0.004, 0.77)));
        col = mix(col, vec3(0.02, 0.02, 0.03), box_cover(p, vec2(tx - 0.02, 0.4), vec2(tx + 0.02, 0.52)));
        vec3 red = vec3(1.0, 0.1, 0.08);
        col += lamp(p, vec2(tx, 0.425), red, 0.04) + wet(p, tx, red);
        col += lamp(p, vec2(tx, 0.495), vec3(0.15, 1.0, 0.45), 0.03) * 0.25;
        // Cars: a red pair of tail lights going away and a white pair of headlights coming.
        float away = fract(time * 0.04);
        for (int side = -1; side <= 1; side += 2) {
            vec3 tail = vec3(1.0, 0.12, 0.1);
            vec2 at = vec2(0.5 + away * 1.0 + 0.035 * float(side), 0.8);
            col += lamp(p, at, tail, 0.03) + wet(p, at.x, tail) * 0.8;
            float toward = fract(time * 0.05 + 0.4);
            vec2 at2 = vec2(1.5 - toward * 1.2 + 0.04 * float(side), 0.86);
            col += lamp(p, at2, vec3(1.0, 0.96, 0.8), 0.04) + wet(p, at2.x, vec3(1.0, 0.96, 0.8)) * 0.8;
        }
        color = vec4(col, 1.0);
    }
    """);

// ---------- pass 2: the glass ----------

let GLASS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D street;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 view;      // time, amount of rain, rain on, fog on
        vec4 pointer;   // x, y in screen units, pointer over the picture
    };
    const float TAU = 6.2831853;

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }

    // What one drop does to the pixel at q, where q is in drop radii from its centre.
    // The drop is a tiny lens: it reads the street from the mirrored spot, so it shows a
    // small copy of the view, upside down.
    void lens(vec2 q, float len, float inside, float cell, float radius, float height,
              inout vec2 off, inout float shade) {
        // It is also shifted toward the middle of the picture, where the lights are.
        vec2 mirrored = -q * radius * cell * 4.5 + vec2(0.0, (0.5 - height) * 0.45);
        off = mix(off, mirrored, inside);
        // A bright spot on the upper left, a darker rim all around, a little light at the bottom.
        float spot = 1.0 - smoothstep(0.0, 0.34, length(q - vec2(-0.35, -0.4)));
        float rim = smoothstep(0.55, 1.0, len);
        float glint = 1.0 - smoothstep(0.0, 0.4, length(q - vec2(0.35, 0.5)));
        shade += inside * (1.0 * spot + 0.25 * glint - 0.12 * rim);
    }

    // A layer of drops that slide down. Each grid cell holds at most one drop, which grows,
    // slides down the cell leaving a trail above it, then shrinks and the cell starts again.
    void sliders(vec2 p, float cell, float t, float seed, float amount,
                 inout vec2 off, inout float clear, inout float shade) {
        vec2 g = p / cell;
        // Every column starts at a different height, so the cells do not line up in rows.
        g.y += hash(vec2(floor(g.x), seed)) * 7.0;
        vec2 id = floor(g);
        vec2 f = fract(g) - 0.5;
        float n1 = hash(id + seed);
        float n2 = hash(id * 1.7 + seed + 3.1);
        float n3 = hash(id + seed + 8.7);
        if (n3 > amount) return;
        float phase = fract(t / (4.0 + 5.0 * n2) + n1);
        // Slide with small hesitations.
        float slide = phase + 0.025 * sin(phase * TAU * 4.0);
        float base_x = (n2 - 0.5) * 0.3;
        vec2 c = vec2(base_x + 0.02 * sin(phase * TAU * 3.0 + n1 * 6.0), mix(-0.34, 0.34, slide));
        float radius = (0.11 + 0.07 * n1) * smoothstep(0.0, 0.12, phase) * (1.0 - smoothstep(0.85, 1.0, phase));
        vec2 d = f - c;
        vec2 q = d / vec2(radius, radius * 1.2);
        float len = length(q);
        float inside = 1.0 - smoothstep(0.88, 1.0, len);
        // The trail runs from where the drop started down to the drop itself.
        float above = c.y - f.y;
        float wide = radius * (0.45 + 0.15 * sin(f.y * 46.0 + n1 * 9.0));
        float along = 1.0 - smoothstep(0.0, c.y + 0.4, above) * 0.6;
        float trail = smoothstep(0.0, 0.02, above) * step(-0.36, f.y)
                      * (1.0 - smoothstep(wide * 0.5, wide, abs(f.x - base_x)))
                      * along * (1.0 - smoothstep(0.7, 1.0, phase));
        // The trail bends the view a little, like a thin ridge of water.
        off += vec2((f.x - base_x) / max(wide, 0.001), 0.0) * 0.004 * trail * cell * 4.0;
        clear = max(clear, max(inside, trail));
        lens(q, len, inside, cell, radius, p.y, off, shade);
    }

    // A layer of small drops that stay put and slowly swell and fade.
    void beads(vec2 p, float cell, float t, float amount, inout vec2 off, inout float clear, inout float shade) {
        vec2 g = p / cell;
        vec2 id = floor(g);
        vec2 f = fract(g) - 0.5;
        float n1 = hash(id + 41.0);
        float n2 = hash(id + 17.3);
        if (n2 > amount * 0.9) return;
        float life = fract(t * 0.04 + n1);
        float radius = (0.07 + 0.1 * n1) * smoothstep(0.0, 0.15, life) * (1.0 - smoothstep(0.8, 1.0, life));
        vec2 c = (vec2(hash(id + 3.3), hash(id + 9.9)) - 0.5) * 0.6;
        vec2 q = (f - c) / radius;
        float len = length(q);
        float inside = 1.0 - smoothstep(0.85, 1.0, len);
        clear = max(clear, inside);
        lens(q, len, inside, cell, radius, p.y, off, shade);
    }

    void main() {
        float time = view.x;
        vec2 p = vec2(uv.x * 1.6, uv.y);
        vec2 off = vec2(0.0);
        float clear = 0.0;
        float shade = 0.0;
        if (view.z > 0.5) {
            beads(p, 0.07, time, view.y, off, clear, shade);
            sliders(p, 0.26, time, 1.0, view.y, off, clear, shade);
            sliders(p, 0.42, time * 0.8, 5.0, view.y, off, clear, shade);
        }
        // Where the drops are, read the street from the shifted spot.
        vec2 at = p + off;
        vec2 suv = vec2(at.x / 1.6, at.y);
        vec3 col = texture(street, clamp(suv, 0.001, 0.999)).rgb;

        if (view.w > 0.5) {
            // Fog: a blurred, slightly milky copy of the street. Drops and trails keep the clear view.
            vec3 blur = vec3(0.0);
            for (int i = 0; i < 48; i++) {
                float angle = float(i) * 2.39996;
                float r = sqrt((float(i) + 0.5) / 48.0) * 0.032;
                blur += texture(street, uv + vec2(cos(angle) / 1.6, sin(angle)) * r).rgb;
            }
            blur /= 48.0;
            vec3 fogged = mix(blur * 1.25, vec3(0.45, 0.5, 0.6), 0.35);
            // The pointer wipes the glass.
            float wipe = pointer.z > 0.5 ? 1.0 - smoothstep(0.05, 0.09, length(p - pointer.xy)) : 0.0;
            col = mix(fogged, col, max(clear, wipe));
        }
        col += shade * vec3(1.0, 0.98, 0.95) * 0.5;
        color = vec4(col, 1.0);
    }
    """);

struct Clock { time: float4 }
struct Glass { view: float4, pointer: float4 }

var street_image = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var street_pass = gfx::Pipeline { 0 };
var glass_pass = gfx::Pipeline { 0 };
var built = false;

export "rain-on-lens" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        street_image = gfx::texture2d(1280, 800, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        street_pass = screen_shader(STREET);
        glass_pass = screen_shader(GLASS);
        built = true;
    }
    let black = float4 { 0.0, 0.0, 0.0, 1.0 };

    // Pass 1: the street, drawn into a texture.
    gfx::begin_pass(street_image, gfx::Texture { 0 }, black);
    gfx::bind(street_pass);
    gfx::uniforms(gfx::FRAGMENT, 0, Clock { float4 { time as f32, 0.0, 0.0, 0.0 } });
    gfx::draw(3);
    gfx::end_pass();

    // Pass 2: the glass, drawn onto the screen and reading the street.
    gfx::begin_screen(black);
    gfx::bind(glass_pass);
    gfx::uniforms(gfx::FRAGMENT, 0, Glass {
        float4 { time as f32, number_control("amount", 0.6) as f32, if toggle("rain") { 1.0 } else { 0.0 }, if toggle("fog") { 1.0 } else { 0.0 } },
        float4 { (px / 100) as f32, (py / 100) as f32, if hover { 1.0 } else { 0.0 }, 0.0 },
    });
    gfx::bind_texture(gfx::FRAGMENT, 0, street_image, linear);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
