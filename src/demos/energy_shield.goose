namespace energy_shield_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// An energy barrier is a see-through surface with a hex pattern on it, lit by three cheap tests:
//   1. How edge-on you see it (the Fresnel term): faint face-on, bright at a glancing angle.
//   2. How far behind the shield the world is: where the shield meets a surface the gap is tiny,
//      so it glows there. That is the depth difference, worked out here from the ray distances.
//   3. How long ago a hit landed nearby: a ring spreads from the hit, and each hex cell lights as
//      the ring passes its centre.
// Everything is one fragment shader. The scene is a few boxes, a ground and a stand-in character.

let SHIELD = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 view;   // time, camera turn, edge glow, unused
        vec4 opts;   // ripples on, intersection glow on
    };

    float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
    float hash2(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }

    const float RADIUS = 1.2;   // the shield is a curved wall: part of a tall cylinder
    const float HEIGHT = 1.3;
    const float ARC = 1.15;     // half its width, as an angle in radians

    // Ray against a box: x is the distance in (or a huge number for a miss), yzw the surface normal.
    vec4 hit_box(vec3 o, vec3 d, vec3 c, vec3 half_size) {
        vec3 inv = 1.0 / d;
        vec3 t0 = (c - half_size - o) * inv;
        vec3 t1 = (c + half_size - o) * inv;
        vec3 tn = min(t0, t1);
        vec3 tf = max(t0, t1);
        float near = max(max(tn.x, tn.y), tn.z);
        float far = min(min(tf.x, tf.y), tf.z);
        if (near > far || far < 0.0) return vec4(1e9, 0.0, 1.0, 0.0);
        vec3 n = -sign(d) * step(tn.yzx, tn.xyz) * step(tn.zxy, tn.xyz);
        return vec4(near, n);
    }
    float hit_sphere(vec3 o, vec3 d, vec3 c, float r) {
        vec3 m = o - c;
        float b = dot(m, d);
        float h = b * b - (dot(m, m) - r * r);
        return h < 0.0 ? 1e9 : -b - sqrt(h);
    }

    // The world behind the shield: ground, crates, a pillar and a stand-in character.
    vec3 world(vec3 o, vec3 d, out float depth) {
        vec3 sky = mix(vec3(0.05, 0.07, 0.12), vec3(0.015, 0.02, 0.05), clamp(d.y * 1.5, 0.0, 1.0));
        vec3 col = sky;
        depth = 1e9;
        vec3 sun = normalize(vec3(-0.5, 0.8, 0.4));
        if (d.y < -0.001) {
            float t = -o.y / d.y;
            vec3 p = o + d * t;
            float grid = max(1.0 - smoothstep(0.0, 0.02, abs(fract(p.x * 1.5 + 0.5) - 0.5)),
                             1.0 - smoothstep(0.0, 0.02, abs(fract(p.z * 1.5 + 0.5) - 0.5)));
            vec3 g = vec3(0.07, 0.085, 0.11) + vec3(0.06, 0.08, 0.11) * grid;
            col = mix(g, sky, clamp(t / 18.0, 0.0, 1.0));
            depth = t;
        }
        vec4 boxes[3];
        boxes[0] = vec4(-0.45, 0.25, 1.2, 0.25);
        boxes[1] = vec4(1.0, 0.2, 0.8, 0.2);
        boxes[2] = vec4(-2.0, 0.9, -0.6, 0.15);
        for (int i = 0; i < 3; i++) {
            vec3 half_size = i == 2 ? vec3(0.15, 0.9, 0.15) : vec3(boxes[i].w);
            vec4 h = hit_box(o, d, boxes[i].xyz, half_size);
            if (h.x < depth && h.x > 0.0) {
                depth = h.x;
                float lit = 0.25 + 0.75 * max(dot(h.yzw, sun), 0.0);
                col = vec3(0.16, 0.18, 0.24) * lit + vec3(0.02, 0.03, 0.05);
            }
        }
        // The character, two blobs: body and head.
        float tb = hit_sphere(o, d, vec3(0.0, 0.27, 0.0), 0.25);
        float th = hit_sphere(o, d, vec3(0.0, 0.68, 0.0), 0.14);
        float tc = min(tb, th);
        if (tc < depth && tc > 0.0) {
            vec3 c = tb < th ? vec3(0.0, 0.27, 0.0) : vec3(0.0, 0.68, 0.0);
            vec3 n = normalize(o + d * tc - c);
            depth = tc;
            col = vec3(1.0, 0.62, 0.3) * (0.25 + 0.75 * max(dot(n, sun), 0.0));
        }
        return col;
    }

    // Hex cells. xy is the position inside a cell, zw the cell centre. Rows are 1.732 apart.
    vec4 hex_cell(vec2 p) {
        vec2 r = vec2(1.0, 1.7320508);
        vec2 hr = r * 0.5;
        vec2 a = mod(p, r) - hr;
        vec2 b = mod(p - hr, r) - hr;
        vec2 gv = dot(a, a) < dot(b, b) ? a : b;
        return vec4(gv, p - gv);
    }

    // A hit that landed on the shield: where (angle, height) and when (age in seconds).
    // Returns how bright the ring is at position p on the shield.
    float ripple(vec3 p, float seed, float age) {
        float a = (hash(seed) - 0.5) * 2.0 * (ARC - 0.3);
        float h = 0.15 + 0.7 * hash(seed + 7.0) * HEIGHT;
        vec3 spot = vec3(RADIUS * sin(a), h, RADIUS * cos(a));
        float dist = length(p - spot);
        float ring = exp(-pow((dist - age * 1.5) / 0.16, 2.0)) * exp(-age * 1.3);
        float flash = exp(-dist * 7.0) * exp(-age * 5.0) * 2.0;
        return (ring + flash) * step(0.0, age);
    }
    float all_ripples(vec3 p, float time) {
        float sum = 0.0;
        float slot = floor(time / 1.1);
        for (int j = 0; j < 4; j++) {
            float s = slot - float(j);
            sum += ripple(p, s, time - s * 1.1);
        }
        return sum * opts.x;
    }

    // The shield at one point on its surface: how bright it is.
    vec3 shield_light(vec3 p, vec3 d, float gap, float time) {
        vec3 n = vec3(p.x, 0.0, p.z) / RADIUS;
        float edge_on = 1.0 - abs(dot(n, d));
        float fres = pow(edge_on, 3.0);
        float glow = view.z;
        // Hex pattern: lay the surface out flat as (distance along the curve, height).
        float turn = atan(p.x, p.z);
        vec2 flat_p = vec2(turn * RADIUS, p.y) * 5.5;
        vec4 cell = hex_cell(flat_p);
        float to_edge = 0.5 - max(dot(abs(cell.xy), vec2(0.5, 0.866)), abs(cell.x));
        float wire = 1.0 - smoothstep(0.0, 0.06, to_edge);
        // A cell lights up when the ring passes its centre, so work out the ring there.
        vec2 centre = cell.zw / 5.5;
        float ca = centre.x / RADIUS;
        vec3 cell_pos = vec3(RADIUS * sin(ca), centre.y, RADIUS * cos(ca));
        float cell_ring = all_ripples(cell_pos, time);
        float here_ring = all_ripples(p, time);
        float cell_fill = hash2(cell.zw) * 0.05;

        float light = fres * 0.9 * glow + cell_fill * (0.5 + fres);
        light += wire * (0.2 + 1.2 * fres * glow);
        light += cell_ring * (0.35 + wire * 0.8) + here_ring * 0.25;
        // Where the shield meets another surface: the gap along the ray is nearly nothing.
        light += opts.y * glow * exp(-gap * 14.0) * 1.1;
        // Bright rims along the top and bottom of the wall and at its ends.
        float rim = 1.0 - smoothstep(0.0, 0.03, min(p.y, HEIGHT - p.y));
        rim = max(rim, 1.0 - smoothstep(0.0, 0.04, (ARC - abs(turn)) * RADIUS));
        light += rim * 0.6;
        return vec3(0.18, 0.62, 1.0) * light + vec3(0.7, 0.9, 1.0) * (cell_ring + here_ring) * 0.15;
    }

    void main() {
        float time = view.x;
        // Camera: swings slowly around the shield, always looking at it.
        float yaw = view.y;
        vec3 o = vec3(4.2 * sin(yaw), 1.7, 4.2 * cos(yaw));
        vec3 target = vec3(0.0, 0.5, 0.2);
        vec3 fwd = normalize(target - o);
        vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
        vec3 up = cross(right, fwd);
        vec2 s = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        vec3 d = normalize(fwd * 1.6 + right * s.x + up * s.y);

        float depth;
        vec3 col = world(o, d, depth);

        // Where does the ray cross the cylinder? Two answers: the near wall and the far wall.
        float a = dot(d.xz, d.xz);
        float b = dot(o.xz, d.xz);
        float c = dot(o.xz, o.xz) - RADIUS * RADIUS;
        float disc = b * b - a * c;
        if (disc > 0.0) {
            float root = sqrt(disc);
            // Far wall first, then the near wall over it.
            for (int k = 0; k < 2; k++) {
                float t = k == 0 ? (-b + root) / a : (-b - root) / a;
                vec3 p = o + d * t;
                float turn = atan(p.x, p.z);
                if (t > 0.0 && t < depth && p.y > 0.0 && p.y < HEIGHT && abs(turn) < ARC) {
                    vec3 light = shield_light(p, d, depth - t, time);
                    if (k == 0) light *= 0.55;
                    col += light;
                }
            }
        }

        col = col / (1.0 + col * 0.5);
        col = pow(col, vec3(0.9));
        col += (hash2(gl_FragCoord.xy + 17.0) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { view: float4, opts: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

fn flag(name: const u8[:]) -> f32 {
    return if toggle(name) { 1.0 } else { 0.0 };
}

export "energy-shield" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(SHIELD);
        built = true;
    }
    // The camera swings slowly on its own, or follows the pointer.
    var yaw = 0.55 * sin(time * 0.3);
    if hover { yaw = (px - 80) / 80 * 0.9; }
    fill_screen(effect, Numbers {
        float4 { time as f32, yaw as f32, number_control("glow", 1.0) as f32, 0.0 },
        float4 { flag("ripples"), flag("meet"), 0.0, 0.0 },
    });
}
