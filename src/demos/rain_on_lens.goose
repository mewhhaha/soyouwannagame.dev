namespace rain_on_lens_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Rain on a visor or a camera lens is a second layer on top of the finished picture.
// Step 1 draws the scene behind the glass into a texture.
// Step 2 draws the glass. Where a water drop sits, each pixel reads the scene from a mirrored
// spot, which gives the drop a small upside-down copy of the view. Where a drop has slid, a
// thin trail stays behind. Fog is a blurred copy of the scene that only drops and trails clear.

// ---------- step 1: the city behind the glass ----------

// We drive slowly down a street, so everything comes toward us and wraps round.
fn coming(k: i64, gap: f64, total: i64, speed: f64, t: f64) -> f64 {
    let all = gap * total;
    return 20 - (((k * gap - t * speed) % all) + all) % all;
}

fn car(x: f64, y: f64, coat: const u8[:], toward: bool) {
    push3(x, y, 0, if toward { 0.0 } else { PI });
    shape3(ROUND, 0, 0, 4, 11, 20, 5, coat);
    shape3(ROUND, 0, -1.4, 8, 9.6, 11, 5, coat);
    shape3(ROUND, 0, 3.6, 8, 8.4, 1.8, 3.6, "#bff4ff", METAL);
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(BALL, s * 3.6, 10, 4.4, 3.2, 1.6, 2.8, "#fff6c0", NEON);
        shape3(BALL, s * 3.6, -10, 4.6, 3, 1.4, 2.2, "#ff3f5e", NEON);
        for j in 2 { shape3(DRUM, s * 5, j * 12 - 6.0, 1.8, 4, 4, 1.8, "#241448", 0, 0, 0, PI / 2); }
    }
    pop3();
}

fn city(t: f64) {
    scene3(t, 0, 0.1, 2.0, "#3a2a9c", "#ff8ac0", 80, -30, 13, 46);
    shape3(BLOCK, 80, -170, -1, 60, 460, 2, "#4a3f8c");
    for s in 2 { shape3(BLOCK, 80 + (s * 2 - 1.0) * 41, -170, 0, 24, 460, 3, "#8a7ad0"); }
    // A big low moon at the end of the street.
    shape3(BALL, 92, -390, 74, 66, 6, 66, "#ffd98a", NEON);
    for k in 9 { shape3(CUBE, 80, coming(k, 26, 9, 11, t), 0.1, 2, 12, 0.3, "#ffe27a"); }
    for k in 16 {
        let y = coming(k / 2, 44, 8, 11, t);
        let s = (k % 2) * 2 - 1.0;
        let tall = 46 + 44 * scenic_seed(k * 3.0 + 5);
        let x = 80 + s * 68;
        let c = ["#ff6f9c", "#4fb8f0", "#ffa24a", "#8a6cf0", "#4fd0a0"][k * 3 % 5];
        shape3(BLOCK, x, y, tall / 2, 32, 40, tall, c);
        shape3(BLOCK, x, y, tall, 34, 42, 3, "#ffffff");
        // Windows on the side that faces the street, and on the end that faces us.
        for j in 12 {
            let z = 14 + (j / 3) * 12.0;
            if z > tall - 6 { continue; }
            let on = scenic_seed(k * 17.0 + j) > 0.3;
            let glass = if on { "#ffe27a" } else { "#5a4ab0" };
            shape3(CUBE, x - s * 16.2, y - 12 + (j % 3) * 12, z, 0.8, 7, 7, glass, if on { NEON } else { 0.0 });
            shape3(CUBE, x - 10 + (j % 3) * 10, y + 20.2, z, 6, 0.8, 7, glass, if on { NEON } else { 0.0 });
        }
        // A glowing sign over the pavement.
        let sign = ["#ff4fa0", "#3ff0ff", "#a8ff5a", "#ffb02e"][k * 5 % 4];
        shape3(ROUND, x - s * 21, y + 14, 27 + (k % 3) * 5, 9, 2, 15, "#2a1a6e");
        shape3(ROUND, x - s * 21, y + 15.2, 27 + (k % 3) * 5, 6.4, 1, 12, sign, NEON);
        // Street lamps.
        rod3(80 + s * 31, y + 22, 0, 80 + s * 31, y + 22, 27, 0.7, "#2a1a6e");
        shape3(BALL, 80 + s * 29, y + 22, 28, 5.4, 5.4, 5, "#fff6d0", NEON);
        if y > -110 && y < 10 { light3(80 + s * 26, y + 22, 18, 44); }
    }
    for k in 3 { car(93, coming(k, 110, 3, 5, t), ["#ff5f5f", "#ffd23c", "#5fe0a0"][k], false); }
    for k in 3 { car(66, coming(k, 120, 3, 34, t), ["#5fa8ff", "#ffffff", "#ff8ac0"][k], true); }
}

// ---------- step 2: the glass ----------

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

    // What one drop does to the pixel at q, where q runs from -1 to 1 across the drop.
    // The drop is a tiny lens: it reads the street from the mirrored spot, so it shows a
    // small copy of nearly the whole view, upside down.
    void lens(vec2 q, float len, float inside, vec2 p, inout vec2 off, inout float drop, inout float shade) {
        // Water is steepest at its edge, so the view is squeezed more and more out there.
        float bulge = 0.55 + 0.45 * len * len;
        vec2 seen = vec2(0.8, 0.52) - q * vec2(0.62, 0.42) * bulge;
        off = mix(off, seen - p, inside);
        drop = max(drop, inside);
        // A sharp glint at the upper left, light gathered along the lower edge, a dark upper edge.
        float glint = 1.0 - smoothstep(0.10, 0.17, length((q - vec2(-0.38, -0.46)) * vec2(1.0, 1.5)));
        float edge = smoothstep(0.62, 0.98, len);
        shade += inside * (1.6 * glint + edge * (0.75 * smoothstep(-0.1, 0.9, q.y) - 0.42 * smoothstep(0.2, -0.9, q.y)));
    }

    // A layer of drops that slide down. Each grid cell holds at most one drop, which grows,
    // slides down the cell leaving a trail above it, then shrinks and the cell starts again.
    void sliders(vec2 p, float cell, float t, float seed, float amount,
                 inout vec2 off, inout float clear, inout float drop, inout float shade) {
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
        float radius = (0.13 + 0.07 * n1) * smoothstep(0.0, 0.12, phase) * (1.0 - smoothstep(0.85, 1.0, phase));
        vec2 d = f - c;
        // Heavier at the bottom, drawn out to a point at the top.
        float up = max(-d.y / radius, 0.0);
        vec2 q = d / vec2(radius * (1.0 - 0.2 * min(up, 1.4)), d.y < 0.0 ? radius * 1.4 : radius);
        float len = length(q);
        float inside = 1.0 - smoothstep(0.93, 1.0, len);
        // The trail runs from where the drop started down to the drop itself.
        float above = c.y - f.y;
        // It dries out toward the top, so it gets narrower and fogs over again.
        float dry = clamp(above / max(c.y + 0.36, 0.01), 0.0, 1.0);
        float wide = radius * (0.80 - 0.45 * dry + 0.05 * sin(f.y * 30.0 + n1 * 9.0));
        float along = 1.0 - smoothstep(0.35, 1.0, dry);
        float trail = smoothstep(0.0, 0.02, above)
                      * (1.0 - smoothstep(wide * 0.6, wide, abs(f.x - base_x)))
                      * along * (1.0 - smoothstep(0.7, 1.0, phase));
        // The trail bends the view a little, like a thin ridge of water.
        off += vec2((f.x - base_x) / max(wide, 0.001), 0.0) * 0.004 * trail * cell * 4.0;
        clear = max(clear, max(inside, trail));
        lens(q, len, inside, p, off, drop, shade);
    }

    // A layer of small drops that stay put and slowly swell and fade.
    void beads(vec2 p, float cell, float t, float amount, inout vec2 off, inout float clear, inout float drop, inout float shade) {
        vec2 g = p / cell;
        vec2 id = floor(g);
        vec2 f = fract(g) - 0.5;
        float n1 = hash(id + 41.0);
        float n2 = hash(id + 17.3);
        if (n2 > amount * 0.9) return;
        float life = fract(t * 0.04 + n1);
        float radius = (0.08 + 0.17 * n1 * n1) * smoothstep(0.0, 0.15, life) * (1.0 - smoothstep(0.8, 1.0, life));
        vec2 c = (vec2(hash(id + 3.3), hash(id + 9.9)) - 0.5) * 0.6;
        vec2 q = (f - c) / radius;
        float len = length(q);
        float inside = 1.0 - smoothstep(0.9, 1.0, len);
        clear = max(clear, inside);
        lens(q, len, inside, p, off, drop, shade);
    }

    void main() {
        float time = view.x;
        vec2 p = vec2(uv.x * 1.6, uv.y);
        vec2 off = vec2(0.0);
        float clear = 0.0;
        float drop = 0.0;
        float shade = 0.0;
        if (view.z > 0.5) {
            beads(p, 0.085, time, view.y, off, clear, drop, shade);
            sliders(p, 0.34, time, 1.0, view.y, off, clear, drop, shade);
            sliders(p, 0.52, time * 0.8, 5.0, view.y, off, clear, drop, shade);
        }
        // Where the drops are, read the street from the shifted spot.
        vec2 at = p + off;
        vec2 suv = vec2(at.x / 1.6, at.y);
        vec3 col = texture(street, clamp(suv, 0.001, 0.999)).rgb;
        if (drop > 0.0) {
            // A whole street squeezed into a drop would flicker, so take the average of a small patch.
            vec3 sum = vec3(0.0);
            for (int i = 0; i < 12; i++) {
                float angle = float(i) * 2.39996;
                float r = sqrt((float(i) + 0.5) / 12.0) * 0.022;
                sum += texture(street, clamp(suv + vec2(cos(angle) / 1.6, sin(angle)) * r, 0.001, 0.999)).rgb;
            }
            col = mix(col, sum / 12.0 * 1.12, drop);
        }

        if (view.w > 0.5) {
            // Fog: a blurred, slightly milky copy of the street. Drops and trails keep the clear view.
            vec3 blur = vec3(0.0);
            for (int i = 0; i < 48; i++) {
                float angle = float(i) * 2.39996;
                float r = sqrt((float(i) + 0.5) / 48.0) * 0.032;
                blur += texture(street, uv + vec2(cos(angle) / 1.6, sin(angle)) * r).rgb;
            }
            blur /= 48.0;
            vec3 fogged = mix(blur * 1.12, vec3(0.80, 0.76, 1.0), 0.30);
            // The pointer wipes the glass.
            float wipe = pointer.z > 0.5 ? 1.0 - smoothstep(0.12, 0.16, length(p - pointer.xy)) : 0.0;
            col = mix(fogged, col, max(clear, wipe));
        }
        col += shade * vec3(1.0, 0.98, 0.95) * 0.55;
        color = vec4(col, 1.0);
    }
    """);

struct Glass { view: float4, pointer: float4 }

var street_image = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var glass = gfx::Pipeline { 0 };
var built = false;

export "rain-on-lens" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        street_image = gfx::texture2d(960, 600);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        glass = screen_shader(GLASS);
        built = true;
    }
    // Step 1: the city, drawn off screen and kept as a texture.
    buffer_start(960, 600, 6);
    city(time);
    finish3();
    buffer_end();
    gpu_upload_buffer(street_image.id);

    // Step 2: the glass, drawn onto the screen and reading the city.
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(glass);
    gfx::uniforms(gfx::FRAGMENT, 0, Glass {
        float4 { time as f32, number_control("amount", 0.6) as f32, if toggle("rain") { 1.0 } else { 0.0 }, if toggle("fog") { 1.0 } else { 0.0 } },
        float4 { (px / 100) as f32, (py / 100) as f32, if hover { 1.0 } else { 0.0 }, 0.0 },
    });
    gfx::bind_texture(gfx::FRAGMENT, 0, street_image, linear);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
