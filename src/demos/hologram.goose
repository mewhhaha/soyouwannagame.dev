namespace hologram_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A hologram is a flat picture drawn into the world, then ADDED to what is behind it. Light
// adds up, so the world shows through. Scan lines, flicker and an edge glow make it read as
// light instead of paint, and a little parallax makes it float in front of the wall.
// All of it is one fragment shader.

let HOLOGRAM = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 view;   // time, camera x, camera y, parallax on
        vec4 opts;   // scan lines, flicker, edge glow, additive
    };

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }

    // A thin line around d == 0, about two pixels wide at any thickness w.
    float edge(float d, float w) {
        return 1.0 - smoothstep(w - 0.0015, w + 0.0015, abs(d));
    }

    // Distance to a rounded box.
    float box(vec2 p, vec2 half_size, float r) {
        vec2 d = abs(p) - half_size + r;
        return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - r;
    }

    // The world behind the panel: a dim corridor with a lit door, two pillars and a tiled floor.
    // The camera shifts the far wall a little and the pillars more, which is parallax.
    vec3 world(vec2 s, vec2 cam, float time) {
        vec2 p = s + cam * 0.4;
        float horizon = 0.06;
        vec3 col;
        if (p.y > horizon) {
            col = mix(vec3(0.04, 0.07, 0.09), vec3(0.10, 0.15, 0.18), clamp((p.y - horizon) * 1.6, 0.0, 1.0));
            // Wall panels.
            col += vec3(0.05, 0.08, 0.10) * edge(fract(p.x * 2.4 + 0.5) - 0.5, 0.006);
            // A door with a warm light strip over it.
            if (abs(p.x) < 0.17 && p.y < 0.40) col = vec3(0.30, 0.17, 0.08) * (1.2 - (p.y - horizon) * 1.8);
            col += vec3(1.0, 0.55, 0.2) * 0.55 * (1.0 - smoothstep(0.0, 0.012, abs(p.y - 0.43)))
                * (1.0 - smoothstep(0.16, 0.18, abs(p.x)));
            // A long strip light along the wall.
            col += vec3(0.9, 0.5, 0.2) * 0.5 * (1.0 - smoothstep(0.0, 0.008, abs(p.y - 0.2)));
        } else {
            float depth = 0.3 / (horizon - p.y);
            vec2 tile = vec2(p.x * depth * 1.3, depth);
            float grid = max(edge(fract(tile.x) - 0.5, 0.02 + 0.01 * depth * 0.1),
                             edge(fract(tile.y * 0.8) - 0.5, 0.03));
            col = vec3(0.02, 0.03, 0.04) + vec3(0.05, 0.08, 0.10) * grid / (1.0 + depth * 0.25);
            // The door light spilling on the floor.
            col += vec3(1.0, 0.55, 0.2) * 0.07 * exp(-abs(p.x) * 3.0) / (1.0 + depth * 0.4);
        }
        // Two pillars, closer than the wall.
        vec2 q = s + cam * 0.9;
        float pillar = 1.0 - smoothstep(0.0, 0.004, abs(q.x) - 0.62 - 0.07);
        if (abs(q.x) > 0.62) {
            col = mix(col, vec3(0.03, 0.045, 0.06), pillar);
            col += vec3(0.1, 0.16, 0.2) * edge(abs(q.x) - 0.62, 0.006);
        }
        return col;
    }

    // The picture on the panel, as a brightness. q is in panel units, the middle at 0.
    float content(vec2 q, float time) {
        float h = 0.0;
        // Title bar.
        h += (1.0 - smoothstep(0.0, 0.003, abs(q.y - 0.215) - 0.007)) * step(-0.38, q.x) * step(q.x, -0.06) * 0.9;
        h += step(abs(q.x - 0.32), 0.012) * step(abs(q.y - 0.215), 0.007) * step(0.0, sin(time * 5.0));
        // A gauge with a radar sweep inside it.
        vec2 g = q - vec2(-0.2, -0.03);
        float r = length(g);
        float turn = atan(g.x, g.y) / 6.2831853 + 0.5;
        float fill = 0.55 + 0.25 * sin(time * 0.7);
        h += edge(r - 0.15, 0.007) * (turn < fill ? 1.0 : 0.22);
        h += edge(r - 0.175, 0.003) * step(0.7, fract(turn * 48.0)) * 0.9;
        float sweep = fract(turn - time * 0.3);
        h += step(r, 0.135) * pow(sweep, 6.0) * 0.7;
        h += edge(r - 0.09, 0.002) * 0.35 + edge(r - 0.045, 0.002) * 0.35;
        h += step(r, 0.135) * max(edge(g.x, 0.002), edge(g.y, 0.002)) * 0.3;
        // Blips that light up when the sweep passes.
        vec2 cell = floor(g * 14.0) + 0.5;
        float cell_turn = atan(cell.x, cell.y) / 6.2831853 + 0.5;
        float blip = step(0.9, hash(floor(g * 14.0))) * (1.0 - smoothstep(0.03, 0.04, length(g - cell / 14.0)));
        h += blip * step(r, 0.13) * pow(fract(cell_turn - time * 0.3), 3.0) * 1.2;
        // Bars.
        for (int i = 0; i < 5; i++) {
            float fi = float(i);
            float y = 0.1 - fi * 0.052;
            float len = 0.06 + 0.3 * (0.5 + 0.5 * sin(time * (0.8 + fi * 0.13) + fi * 1.9));
            float inside_y = step(abs(q.y - y), 0.011);
            h += inside_y * step(0.0, q.x) * step(q.x, len) * 0.9;
            h += inside_y * step(0.0, q.x) * step(q.x, 0.36) * 0.12;
            h += inside_y * step(abs(q.x + 0.03), 0.008) * 0.9;
        }
        // Rows of small text-like blocks.
        float row = floor((q.y + 0.2) / 0.04);
        float col_cell = floor((q.x - 0.0) / 0.022);
        float on = step(0.45, hash(vec2(col_cell, row))) * step(0.0, q.x) * step(q.x, 0.36)
            * step(abs(fract((q.y + 0.2) / 0.04) - 0.5), 0.17) * step(-0.25, q.y) * step(q.y, -0.165);
        h += on * 0.6;
        // A line trace along the bottom.
        float trace = -0.205 + 0.025 * sin(q.x * 38.0 + time * 3.0) * sin(q.x * 6.0 - time);
        h += edge(q.y - trace, 0.005) * step(-0.38, q.x) * step(q.x, 0.38) * 0.0;
        return h;
    }

    void main() {
        float time = view.x;
        vec2 s = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        vec2 cam = view.yz;
        vec3 col = world(s, cam, time);

        // The panel floats closer than the wall, so the same camera move shifts it further.
        vec2 q = s - vec2(0.0, 0.07) - cam * (view.w > 0.5 ? 2.6 : 0.4);
        // Tilt it slightly away: the right side is a little farther and smaller.
        q.y /= 1.0 - 0.1 * q.x;

        // Flicker: a steady hum, and now and then a dropout with the rows torn sideways.
        float fl = 1.0;
        if (opts.y > 0.5) {
            float tick = floor(time * 9.0);
            float burst = step(0.88, hash(vec2(tick, 3.0)));
            fl = 0.93 + 0.07 * sin(time * 47.0);
            fl *= mix(1.0, 0.35 + 0.65 * hash(vec2(floor(time * 50.0), 1.0)), burst);
            float band = floor(q.y * 45.0);
            q.x += (hash(vec2(band, tick)) - 0.5) * 0.05 * burst;
        }

        float d = box(q, vec2(0.42, 0.27), 0.03);
        float inside = 1.0 - smoothstep(-0.002, 0.002, d);
        vec3 tint = vec3(0.22, 0.88, 1.0);

        float h = content(q, time) * inside + edge(d, 0.004);
        float glow = 0.0;
        if (opts.z > 0.5) glow = exp(-abs(d) * 38.0) * 0.45;
        float body = 0.07 * inside;

        // Scan lines: dark gaps between thin rows, and a bright band that rolls up the panel.
        float lines = 1.0;
        if (opts.x > 0.5) {
            lines = 0.55 + 0.45 * sin(uv.y * 1500.0);
            float roll = pow(fract(q.y * 0.9 + time * 0.2), 12.0);
            h *= 1.0 + roll * 0.8;
            body += roll * 0.12 * inside;
        }

        vec3 holo = tint * ((h * 1.5 + body) * lines + glow) * fl;

        // The emitter on the floor and the faint beam up to the panel.
        vec2 e = s - vec2(0.0, -0.42) - cam * 0.9;
        float spread = 0.03 + (e.y) * 0.5;
        float beam = (1.0 - smoothstep(0.0, spread + 0.01, abs(e.x))) * step(0.0, e.y) * (1.0 - clamp(e.y / 0.5, 0.0, 1.0));
        holo += tint * (beam * 0.1 + exp(-length(e * vec2(1.0, 3.0)) * 22.0) * 0.9) * fl;

        if (opts.w > 0.5) {
            // Additive: the world is still there, the light is added on top.
            col += holo;
        } else {
            // Opaque: the panel hides the world. It looks like a screen, not a projection.
            col = mix(col, vec3(0.01, 0.025, 0.04), inside * 0.98) + holo;
        }
        col = col / (1.0 + col * 0.25);
        col += (hash(gl_FragCoord.xy + 17.0) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { view: float4, opts: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

fn flag(name: const u8[:]) -> f32 {
    return if toggle(name) { 1.0 } else { 0.0 };
}

export "hologram" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(HOLOGRAM);
        built = true;
    }
    // The camera drifts on its own, or follows the pointer.
    var cx = sin(time * 0.5) * 0.035;
    var cy = sin(time * 0.37) * 0.012;
    if hover {
        cx = (px - 80) / 80 * 0.05;
        cy = (py - 50) / 50 * -0.02;
    }
    fill_screen(effect, Numbers {
        float4 { time as f32, cx as f32, cy as f32, flag("parallax") },
        float4 { flag("scan"), flag("flicker"), flag("glow"), flag("additive") },
    });
}
