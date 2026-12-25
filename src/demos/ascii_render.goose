namespace ascii_render_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Any picture can be shown as text. Cut the screen into a grid of cells. For each cell, average
// the picture under it and work out how bright it is. Pick a glyph from a short list that goes
// from empty to heavy (" .:-=+*#@"), and draw that glyph in the cell, tinted with the cell's colour.
// There is no font here: each glyph is a few lines and dots built in the shader below.
// Move the pointer over the picture to see the original through a round window.

// Step one: draw a picture. This one is a dragon on its treasure, but it could be any game.
// Every shape is a distance: how far a point is from the surface. A ray walks forward by that
// distance until it touches something.
let DRAGON = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 ctl;    // time
        vec4 ptr;    // not used here, but both shaders are handed the same numbers
    };
    const float HEAD = 1.35;    // a big head looks friendlier
    float time;
    float breath;    // how hard it is breathing fire, 0 to 1

    float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
    float noise(vec2 p) {
        vec2 i = floor(p), f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
    }
    float join(float a, float b, float k) {
        float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
        return mix(b, a, h) - k * h * (1.0 - h);
    }
    float egg(vec3 p, vec3 r) { float k = length(p / r); return k * (k - 1.0) / max(length(p / (r * r)), 0.001); }
    // A stick that is ra thick at a and rb thick at b.
    float limb(vec3 p, vec3 a, vec3 b, float ra, float rb) {
        vec3 q = p - a, d = b - a;
        float h = clamp(dot(q, d) / dot(d, d), 0.0, 1.0);
        return length(q - d * h) - mix(ra, rb, h);
    }
    vec3 headAt() { return vec3(-0.16 + 0.05 * breath, 0.42 + 0.03 * sin(time * 2.0), 0.0); }

    // Returns the distance, and which paint the surface has.
    vec2 world(vec3 p) {
        vec3 m = vec3(p.xy, abs(p.z));
        vec3 h = headAt();
        float puff = 0.02 * sin(time * 2.0);
        // Body, neck, head and snout melt into each other.
        float d = egg(p - vec3(-0.78, -0.3, 0.0), vec3(0.46 + puff, 0.5 + puff, 0.42));
        d = join(d, limb(p, vec3(-0.6, 0.0, 0.0), h + vec3(-0.1, -0.05, 0.0), 0.27, 0.17), 0.12);
        vec3 q = (p - h) / HEAD;
        d = join(d, egg(q, vec3(0.29, 0.24, 0.25)) * HEAD, 0.08);
        d = join(d, egg(q - vec3(0.29, -0.03, 0.0), vec3(0.23, 0.12, 0.17)) * HEAD, 0.08);
        d = join(d, egg(q - vec3(0.22, -0.19 - 0.09 * breath, 0.0), vec3(0.2, 0.06, 0.13)) * HEAD, 0.05);
        // Tail, curling up on the left.
        float sway = 0.06 * sin(time * 1.6);
        d = join(d, limb(p, vec3(-1.0, -0.55, 0.0), vec3(-1.35, -0.5, 0.1), 0.24, 0.13), 0.1);
        d = join(d, limb(p, vec3(-1.35, -0.5, 0.1), vec3(-1.46 + sway, -0.02, 0.1), 0.13, 0.05), 0.06);
        // Arms and feet.
        d = join(d, limb(m, vec3(-0.5, -0.18, 0.33), vec3(-0.2, -0.3, 0.42), 0.1, 0.08), 0.05);
        d = join(d, egg(m - vec3(-0.5, -0.72, 0.3), vec3(0.28, 0.13, 0.15)), 0.06);
        vec2 best = vec2(d, 1.0);
        // Horns and the spikes down its back.
        float bone = limb(vec3(q.xy, abs(q.z)), vec3(-0.12, 0.17, 0.12), vec3(-0.36, 0.42, 0.17), 0.06, 0.012) * HEAD;
        for (int i = 0; i < 5; i++) {
            float k = float(i);
            vec3 a = vec3(-0.52 - 0.17 * k, 0.34 - 0.07 * k * k * 0.55 - 0.02 * k, 0.0);
            bone = min(bone, limb(p, a, a + vec3(-0.13, 0.12, 0.0), 0.075, 0.01));
        }
        if (bone < best.x) best = vec2(bone, 2.0);
        // Eyes.
        vec3 e = vec3(q.xy, abs(q.z)) - vec3(0.06, 0.13, 0.19);
        float eye = (length(e) - 0.105) * HEAD;
        if (eye < best.x) best = vec2(eye, 3.0);
        // Wings that beat.
        float beat = 0.35 + 0.3 * sin(time * 2.0);
        vec3 w = m - vec3(-0.86, 0.05, 0.26);
        w.yz = mat2(cos(beat), sin(beat), -sin(beat), cos(beat)) * w.yz;
        float skin = egg(w - vec3(-0.12, 0.36, 0.0), vec3(0.3, 0.42, 0.035));
        skin = max(skin, 0.13 - length(w.xy - vec2(-0.42, 0.24)));
        skin = max(skin, 0.13 - length(w.xy - vec2(-0.4, 0.52)));
        if (skin * 0.8 < best.x) best = vec2(skin * 0.8, 4.0);
        // The heap of gold.
        float heap = egg(p - vec3(-0.35, -1.12, 0.0), vec3(1.75, 0.42, 1.1));
        if (heap < 0.12) heap -= 0.035 * noise(p.xz * 14.0 + p.y * 9.0);
        if (heap * 0.85 < best.x) best = vec2(heap * 0.85, 5.0);
        return best;
    }

    void main() {
        time = ctl.x;
        breath = smoothstep(0.15, 0.45, sin(time * 1.1 + 0.6));
        vec2 s = vec2((uv.x - 0.5) * 3.2, (0.5 - uv.y) * 2.0);
        // Night sky, stars and a full moon.
        vec3 col = mix(vec3(0.10, 0.06, 0.30), vec3(0.01, 0.01, 0.07), clamp(s.y * 0.6 + 0.45, 0.0, 1.0));
        vec2 cell = floor(s * 9.0);
        if (hash(cell) > 0.86) col += vec3(0.8, 0.9, 1.0) * smoothstep(0.16, 0.0, length(fract(s * 9.0) - 0.5)) * (0.6 + 0.4 * sin(time * 3.0 + cell.x));
        float moon = length(s - vec2(-1.02, 0.52));
        col += vec3(0.25, 0.35, 0.8) * exp(-max(moon - 0.36, 0.0) * 4.0) * 0.5;
        col = mix(col, vec3(0.86, 0.93, 1.0) - 0.22 * noise(s * 6.0), 1.0 - smoothstep(0.36, 0.37, moon));

        // A castle on a hill, far away, with its lights on.
        float hill = s.y + 0.62 + 0.5 * (s.x - 1.1) * (s.x - 1.1);
        vec2 c = s - vec2(1.12, -0.6);
        float gap = step(0.5, fract(c.x * 11.0)) * 0.05;
        float keep = step(abs(c.x), 0.3) * step(c.y, 0.3 + gap);
        float towers = step(abs(abs(c.x) - 0.32), 0.09) * step(c.y, 0.52);
        float roofs = step(abs(abs(c.x) - 0.32), (0.8 - c.y) * 0.45) * step(0.52, c.y);
        col = mix(col, vec3(0.16, 0.2, 0.46), clamp(keep + towers, 0.0, 1.0) * step(0.0, hill));
        col = mix(col, vec3(0.85, 0.2, 0.42), roofs * step(c.y, 0.8));
        vec2 pane = vec2(abs(abs(c.x) - 0.16), abs(c.y - 0.13));
        vec2 slit = vec2(abs(abs(c.x) - 0.32), abs(c.y - 0.38));
        if ((pane.x < 0.045 && pane.y < 0.07) || (slit.x < 0.03 && slit.y < 0.06)) col = vec3(1.0, 0.85, 0.35);
        col = mix(col, vec3(0.05, 0.2, 0.24), step(hill, 0.0));

        vec3 eye = vec3(0.0, 0.05, 5.0);
        vec3 ray = normalize(vec3(s, 0.0) - eye);
        vec2 mouth = headAt().xy + vec2(0.4, -0.14) * HEAD;
        float t = 3.6;
        vec2 hit = vec2(1.0, 0.0);
        for (int i = 0; i < 70; i++) {
            hit = world(eye + ray * t);
            if (hit.x < 0.002 || t > 6.4) break;
            t += hit.x * 0.9;
        }
        if (t < 6.4) {
            vec3 p = eye + ray * t;
            vec2 k = vec2(0.004, 0.0);
            vec3 n = normalize(vec3(world(p + k.xyy).x, world(p + k.yxy).x, world(p + k.yyx).x) - hit.x);
            vec3 q = (p - headAt()) / HEAD;
            vec3 paint = vec3(0.1, 0.85, 0.5);
            if (hit.y < 1.5) {
                // A pale belly, with scales across it, and a nostril.
                float belly = smoothstep(0.02, 0.1, p.x + 0.72 - 0.35 * p.y) * step(p.x, -0.2) * step(p.y, 0.2) * step(-0.62, p.y);
                belly *= smoothstep(0.12, 0.15, limb(vec3(p.xy, abs(p.z)), vec3(-0.5, -0.18, 0.33), vec3(-0.2, -0.3, 0.42), 0.0, 0.0));
                paint = mix(paint, vec3(1.0, 0.86, 0.4) * (0.75 + 0.25 * step(0.3, fract(p.y * 8.0))), belly);
                paint *= 1.0 - 0.8 * smoothstep(0.035, 0.02, length(q.xy - vec2(0.42, 0.03)));
            } else if (hit.y < 2.5) paint = vec3(1.0, 0.93, 0.75);
            else if (hit.y < 3.5) paint = length(q.xy - vec2(0.1, 0.13)) < 0.055 ? vec3(0.02, 0.0, 0.05) : vec3(1.5);
            else if (hit.y < 4.5) paint = vec3(1.0, 0.25, 0.5);
            else paint = vec3(1.0, 0.68, 0.12);
            float sun = max(dot(n, normalize(vec3(-0.35, 0.75, 0.6))), 0.0);
            float edge = pow(1.0 - max(dot(n, -ray), 0.0), 3.0);
            // The fire lights up whatever faces it.
            vec3 toFire = vec3(mouth + vec2(0.5, 0.0), 0.3) - p;
            float glow = breath * max(dot(n, normalize(toFire)), 0.0) / (0.4 + dot(toFire, toFire));
            col = paint * (0.13 + 0.85 * sun) + vec3(0.2, 0.3, 0.8) * edge * 0.6 + paint * vec3(2.2, 0.95, 0.2) * glow;
            float shine = pow(max(dot(reflect(ray, n), normalize(vec3(-0.35, 0.75, 0.6))), 0.0), 18.0);
            col += vec3(1.0, 0.95, 0.8) * shine * (hit.y > 4.5 ? 1.0 : 0.35);
        }
        // Fire: a cone that opens to the right, torn up by noise that streams away from the mouth.
        vec2 f = s - mouth;
        float along = f.x / 1.35;
        if (along > 0.0) {
            float wide = 0.08 + 0.62 * along;
            float curl = noise(vec2(f.x * 4.0 - time * 9.0, f.y * 5.0)) * 0.6 + noise(vec2(f.x * 9.0 - time * 14.0, f.y * 11.0)) * 0.4;
            float heat = 1.25 - abs(f.y + 0.1 * along * sin(time * 7.0 + f.x * 5.0)) / wide - along * 0.55 - curl * (0.35 + 0.9 * along);
            heat *= breath;
            vec3 flame = mix(vec3(0.95, 0.12, 0.05), vec3(1.0, 0.62, 0.08), smoothstep(0.05, 0.4, heat));
            flame = mix(flame, vec3(1.0, 0.98, 0.75), smoothstep(0.4, 0.8, heat));
            col = mix(col, flame, smoothstep(0.0, 0.12, heat));
        }
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

// Step two: read that picture and write it out again as text.
let ASCII = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D picture;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 ctl;    // time, cell size in pixels, text on, colour on
        vec4 ptr;    // pointer x and y as a fraction of the screen, pointer over the picture
    };

    // Distance from point q to the line piece from a to b. Used to draw strokes.
    float stroke(vec2 q, vec2 a, vec2 b) {
        vec2 pa = q - a;
        vec2 ba = b - a;
        float t = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
        return length(pa - ba * t);
    }

    // The glyph list, lightest to heaviest: ' ' . : - = + * # @
    // Returns how much of the pixel is covered by the glyph's ink. q is the spot inside the cell,
    // 0 at the middle, in units of the cell's width. soft is how wide one screen pixel is in those units.
    float glyph(int level, vec2 q, float soft) {
        float d = 1.0;   // distance to the nearest ink, minus the pen width
        if (level == 1) {
            d = length(q - vec2(0.0, -0.45)) - 0.115;
        } else if (level == 2) {
            d = min(length(q - vec2(0.0, -0.4)), length(q - vec2(0.0, 0.1))) - 0.115;
        } else if (level == 3) {
            d = stroke(q, vec2(-0.3, 0.0), vec2(0.3, 0.0)) - 0.085;
        } else if (level == 4) {
            d = min(stroke(q, vec2(-0.3, 0.14), vec2(0.3, 0.14)), stroke(q, vec2(-0.3, -0.14), vec2(0.3, -0.14))) - 0.08;
        } else if (level == 5) {
            d = min(stroke(q, vec2(-0.3, 0.0), vec2(0.3, 0.0)), stroke(q, vec2(0.0, -0.36), vec2(0.0, 0.36))) - 0.085;
        } else if (level == 6) {
            d = min(stroke(q, vec2(0.0, -0.34), vec2(0.0, 0.34)),
                    min(stroke(q, vec2(-0.3, -0.2), vec2(0.3, 0.2)), stroke(q, vec2(-0.3, 0.2), vec2(0.3, -0.2)))) - 0.08;
        } else if (level == 7) {
            d = min(min(stroke(q, vec2(-0.14, -0.5), vec2(-0.14, 0.5)), stroke(q, vec2(0.14, -0.5), vec2(0.14, 0.5))),
                    min(stroke(q, vec2(-0.36, 0.2), vec2(0.36, 0.2)), stroke(q, vec2(-0.36, -0.2), vec2(0.36, -0.2)))) - 0.08;
        } else if (level >= 8) {
            // The heaviest glyph: an almost solid blob with a small hole, like an at sign.
            float ring = length(q * vec2(1.0, 0.8)) - 0.42;
            d = max(ring, 0.1 - length(q - vec2(0.05, 0.0)));
        }
        return 1.0 - smoothstep(-soft, soft, d);
    }

    void main() {
        float cell = ctl.y;
        vec2 screen = vec2(640.0, 400.0);
        vec3 plain = texture(picture, uv).rgb;
        vec3 shown = plain;
        if (ctl.z > 0.5) {
            // Cells are one and a half times as tall as they are wide, like the boxes of a terminal.
            vec2 size = vec2(cell, cell * 1.5);
            vec2 pos = uv * screen;
            vec2 index = floor(pos / size);
            vec2 inside = pos / size - index;
            // The cell's colour: the average of nine samples inside it, so it does not flicker.
            vec3 avg = vec3(0.0);
            for (int i = 0; i < 9; i++) {
                vec2 spot = (vec2(float(i % 3), float(i / 3)) + 0.5) / 3.0;
                avg += texture(picture, (index + spot) * size / screen).rgb;
            }
            avg /= 9.0;
            float luma = dot(avg, vec3(0.299, 0.587, 0.114));
            // Brightness picks the glyph: nine steps from empty to heavy.
            int level = int(clamp(floor(pow(luma, 0.75) * 10.0), 0.0, 8.0));
            vec2 q = vec2(inside.x - 0.5, (0.5 - inside.y) * 1.5);
            float soft = fwidth(uv.x) * screen.x / cell * 0.7;
            float ink = glyph(level, q, soft);
            // Text colour is the cell's colour, at full strength, because the glyph already
            // carries the brightness. Without it the text is plain green.
            vec3 hue = avg / max(max(avg.r, avg.g), max(avg.b, 0.05));
            vec3 tint = ctl.w > 0.5 ? hue * (0.8 + 0.2 * luma) : vec3(0.35, 1.0, 0.5);
            vec3 paper = ctl.w > 0.5 ? avg * 0.16 : vec3(0.0, 0.03, 0.02);
            shown = mix(paper, tint, ink);
        }
        // The pointer opens a round window onto the real picture.
        if (ptr.z > 0.5) {
            float r = length((uv - ptr.xy) * vec2(1.6, 1.0));
            shown = mix(shown, plain, 1.0 - smoothstep(0.2, 0.205, r));
            shown = mix(shown, vec3(1.0, 0.85, 0.3), smoothstep(0.195, 0.2, r) - smoothstep(0.212, 0.217, r));
        }
        color = vec4(shown, 1.0);
    }
    """);

struct Numbers { ctl: float4, ptr: float4 }

var dragon = gfx::Pipeline { 0 };
var ascii = gfx::Pipeline { 0 };
var picture = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;

export "ascii-render" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        dragon = screen_shader(DRAGON);
        ascii = screen_shader(ASCII);
        picture = gfx::texture2d(480, 300, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    let text = toggle("text");
    let numbers = Numbers {
        float4 { time as f32, number_control("cell", 9) as f32, if text { 1.0 } else { 0.0 }, if toggle("colour") { 1.0 } else { 0.0 } },
        float4 { (px / 160) as f32, (py / 100) as f32, if hover { 1.0 } else { 0.0 }, 0.0 },
    };
    // The picture goes into a texture first, so each cell can read it instead of drawing it again.
    var pass = gfx::PassDesc { .. };
    pass.color[0] = picture;
    gfx::begin_pass(pass);
    gfx::bind(dragon);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    gfx::end_pass();

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(ascii);
    gfx::bind_texture(gfx::FRAGMENT, 0, picture, linear);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
    if text {
        // The glyph list, from empty to heavy.
        round_rect(3, 87.6, 86, 9.4, 3, "rgba(44,26,110,0.94)");
        label("DARK", 7, 90.2, "#a99cf0", 4.4);
        label(". : - = + * # @", 46, 90, "#ffe27a", 4.8, 1);
        label("LIGHT", 85, 90.2, "#ffffff", 4.4, 2);
    }
}
