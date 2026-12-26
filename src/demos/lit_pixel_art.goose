namespace lit_pixel_art_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Flat pixel art lit like it has shape. Each sprite carries a second image, a normal map: for
// every texel, which way the surface faces. A moving light can then shade it with ordinary
// N dot L. Both images are made here from a small sculpture, one texel at a time, on a 160 by 100
// grid that is kept chunky on purpose. Dead Cells made its sprites from 3D models like this. Other
// games paint both as PNGs.
// All of it is one fragment shader: the graphics card runs main() below once per pixel.

let LIT = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_frame;   // time, light x, light y (in texels), light height
        vec4 u_layer;   // normal map on, show the normals
    };
    """, sculpt::TOOLS, """
    // The view is straight ahead and tipped, with no perspective: a texel is a tenth of a metre up
    // and down the wall, and along the floor.
    const vec3 AHEAD = vec3(0.0, -0.64, 0.7684);

    // 1 floor, 2 wall, 3 pale stone, 4 barrel, 5 iron, 6 crate, 7 leaves, 8 clay, 9 glossy ball, 10 door, 11 cloth,
    // 20 coat, 21 skin, 22 hair, 23 boots, 24 pack, 25 scarf, 26 cat.
    vec2 scene(vec3 p) {
        // Flagstones with rounded edges.
        vec2 f = p.xz / vec2(1.6, 1.3);
        f.x += 0.5 * mod(floor(f.y), 2.0);
        vec2 e = (0.5 - abs(fract(f) - 0.5)) * vec2(1.6, 1.3);
        vec2 hit = vec2(p.y + 0.10 * smoothstep(0.16, 0.02, min(e.x, e.y)), 1.0);
        // The back wall: bricks set in rows, with an arch in the middle.
        float row = floor(p.y / 0.62);
        vec2 b = vec2(mod(p.x + 0.65 * mod(row, 2.0), 1.3), mod(p.y, 0.62));
        e = min(b, vec2(1.3, 0.62) - b);
        float brick = 0.13 * smoothstep(0.14, 0.02, min(e.x, e.y)) + 0.06 * hash21(vec2(floor((p.x + 0.65 * mod(row, 2.0)) / 1.3), row));
        float wall = 4.2 - p.z + brick;
        vec3 q = p - vec3(-0.4, 0.0, 4.2);
        float arch = max(abs(q.x) - 1.35, q.y - 2.6);
        arch = min(arch, length(q.xy - vec2(0.0, 2.6)) - 1.35);
        near(hit, max(wall, -max(arch, -q.z - 1.0)), 2.0);
        // Its stones, the door and the iron on it.
        float a = q.y > 2.6 ? atan(q.y - 2.6, q.x) * 1.45 : q.y;
        near(hit, max(abs(arch - 0.18) - 0.22 + 0.10 * smoothstep(0.09, 0.02, 0.29 - abs(mod(a, 0.58) - 0.29)), abs(q.z) - 0.28) - 0.03, 3.0);
        float plank = 0.09 * smoothstep(0.10, 0.02, 0.26 - abs(mod(q.x + 0.26, 0.52) - 0.26));
        near(hit, max(arch, -(q.z - 0.32) + plank), 10.0);
        near(hit, max(arch + 0.05, max(min(abs(q.y - 0.8), abs(q.y - 2.5)) - 0.13, 0.20 - q.z)), 5.0);
        near(hit, hoop((q - vec3(0.75, 1.65, 0.12)).xzy, 0.22, 0.055), 5.0);
        // Two steps up to it.
        near(hit, box(p - vec3(-0.4, 0.10, 3.6), vec3(2.0, 0.16, 0.55), 0.05), 3.0);
        // Fluted columns.
        q = vec3(p.x < 0.0 ? p.x + 5.7 : p.x - 4.9, p.y, p.z - 2.9);
        float r = length(q.xz);
        near(hit, max(r - 0.62 + 0.09 * abs(sin(atan(q.z, q.x) * 7.0)), q.y - 5.0) * 0.8, 3.0);
        near(hit, min(box(q - vec3(0.0, 0.18, 0.0), vec3(0.95, 0.20, 0.95), 0.05), hoop(q - vec3(0.0, 0.48, 0.0), 0.66, 0.16)), 3.0);
        near(hit, min(box(q - vec3(0.0, 4.6, 0.0), vec3(0.98, 0.2, 0.98), 0.05), hoop(q - vec3(0.0, 4.28, 0.0), 0.68, 0.16)), 3.0);
        // A barrel and a smaller one on its side.
        q = p - vec3(-3.5, 0.85, 1.9);
        r = length(q.xz) - 0.70 + 0.20 * q.y * q.y;
        float seam = abs(fract(atan(q.z, q.x) * 14.0 / 6.2831853) - 0.5);
        near(hit, max(r + 0.06 * smoothstep(0.38, 0.5, seam), abs(q.y) - 0.85), 4.0);
        near(hit, max(abs(length(q.xz) - 0.60) - 0.07, abs(q.y - 0.05) - 0.93), 4.0);
        near(hit, max(r - 0.05, abs(abs(q.y) - 0.50) - 0.09), 5.0);
        q = p - vec3(-4.6, 0.52, 0.2);
        q.xz = turn(0.5) * q.xz;
        q = q.yxz;
        r = length(q.xz) - 0.52 + 0.20 * q.y * q.y;
        seam = abs(fract(atan(q.z, q.x) * 12.0 / 6.2831853) - 0.5);
        near(hit, max(r + 0.05 * smoothstep(0.38, 0.5, seam), abs(q.y) - 0.62), 4.0);
        near(hit, max(r - 0.05, abs(abs(q.y) - 0.38) - 0.08), 5.0);
        // Crates with a frame and a brace on every side.
        for (int i = 0; i < 2; i++) {
            q = p - (i == 0 ? vec3(3.0, 0.72, 2.0) : vec3(3.1, 1.94, 2.15));
            q.xz = turn(i == 0 ? 0.20 : -0.28) * q.xz;
            float s = i == 0 ? 0.72 : 0.50;
            vec3 m = abs(q) / s;
            vec2 face = m.x > m.y && m.x > m.z ? q.zy : m.z > m.y ? q.xy : q.xz;
            face /= s;
            float frame = max(step(0.74, max(abs(face.x), abs(face.y))), step(abs(face.x + face.y), 0.24));
            near(hit, box(q, vec3(s - 0.07 * (1.0 - frame)), 0.03) * 0.7, 6.0);
        }
        // A bush in a pot.
        q = p - vec3(1.75, 0.0, 3.1);
        near(hit, can(q - vec3(0.0, 0.36, 0.0), 0.34 + 0.22 * q.y, 0.36, 0.05), 8.0);
        near(hit, hoop(q - vec3(0.0, 0.70, 0.0), 0.50, 0.085), 8.0);
        r = length(q - vec3(0.0, 1.35, 0.0)) - 0.85;
        if (r < 0.3) for (int i = 0; i < 9; i++) {
            float t = float(i) * 2.399, up = float(i) / 8.0;
            vec3 c = vec3(cos(t) * 0.52 * sqrt(1.0 - up * up), 0.95 + 0.85 * up, sin(t) * 0.52 * sqrt(1.0 - up * up));
            near(hit, length(q - c) - 0.34 + 0.05 * sin(q.x * 19.0) * sin(q.y * 17.0) * sin(q.z * 18.0), 7.0);
        } else near(hit, r, 7.0);
        // Ivy down the wall.
        q = p - vec3(6.9, 3.4, 4.0);
        r = egg(q, vec3(1.0, 2.2, 0.35));
        near(hit, r + 0.16 * sin(p.x * 7.0) * sin(p.y * 6.0), 7.0);
        // The glossy ball on its stand.
        q = p - vec3(5.6, 0.0, -0.2);
        near(hit, min(can(q - vec3(0.0, 0.14, 0.0), 0.72, 0.14, 0.05), can(q - vec3(0.0, 0.42, 0.0), 0.44, 0.22, 0.05)), 3.0);
        near(hit, length(q - vec3(0.0, 1.32, 0.0)) - 0.76, 9.0);
        // A banner on the wall.
        q = p - vec3(-3.45, 2.95, 3.95);
        near(hit, max(box(q, vec3(0.62, 1.05, 0.07 + 0.05 * sin(q.x * 9.0)), 0.03), -(q.y + 1.05 - 0.8 * (0.62 - abs(q.x)) + 0.25)), 11.0);
        near(hit, limb(q, vec3(-0.85, 1.05, -0.1), vec3(0.85, 1.05, -0.1), 0.09, 0.09), 5.0);
        // The traveller: a big head, a coat and a pack, turned a little to the side.
        q = p - vec3(-0.9, 0.0, 0.7);
        q.xz = turn(0.18) * q.xz;
        float sway = 0.03 * sin(u_frame.x * 2.2);
        vec3 m = vec3(abs(q.x), q.y, q.z);
        near(hit, blend(limb(m, vec3(0.20, 0.50, 0.0), vec3(0.22, 0.16, 0.0), 0.17, 0.15), egg(m - vec3(0.22, 0.12, -0.09), vec3(0.18, 0.14, 0.27)), 0.1), 23.0);
        near(hit, max(limb(q, vec3(0.0, 0.55, 0.0), vec3(0.0, 1.28 + sway, 0.0), 0.52, 0.30), 0.42 - q.y), 20.0);
        near(hit, limb(m, vec3(0.36, 1.20 + sway, 0.0), vec3(0.56, 0.72, -0.12), 0.16, 0.14), 20.0);
        near(hit, length(m - vec3(0.57, 0.60, -0.15)) - 0.145, 21.0);
        near(hit, hoop(q - vec3(0.0, 1.38 + sway, 0.0), 0.30, 0.135), 25.0);
        near(hit, limb(q, vec3(0.26, 1.36, -0.24), vec3(0.34, 0.92, -0.44), 0.11, 0.13), 25.0);
        near(hit, box(q - vec3(0.0, 1.02, 0.52), vec3(0.42, 0.42, 0.22), 0.14), 24.0);
        vec3 h = q - vec3(0.0, 1.98 + sway, 0.0);
        near(hit, egg(h, vec3(0.54, 0.52, 0.50)), 21.0);
        near(hit, length(vec3(abs(h.x) - 0.54, h.y + 0.06, h.z)) - 0.11, 21.0);
        r = max(egg(h - vec3(0.0, 0.07, 0.05), vec3(0.62, 0.58, 0.57)), -box(h - vec3(0.0, -0.24, -0.5), vec3(0.46, 0.44 + 0.06 * sin(h.x * 15.0), 0.55), 0.1));
        near(hit, blend(r, limb(h, vec3(0.05, 0.52, 0.0), vec3(0.28, 0.76, 0.1), 0.17, 0.03), 0.1), 22.0);
        // A cat that sits and looks on.
        q = p - vec3(1.0, 0.0, 0.1);
        q.xz = turn(-0.5) * q.xz;
        near(hit, blend(egg(q - vec3(0.0, 0.34, 0.08), vec3(0.27, 0.36, 0.33)), limb(vec3(abs(q.x), q.yz), vec3(0.11, 0.32, -0.16), vec3(0.11, 0.06, -0.20), 0.09, 0.08), 0.08), 26.0);
        h = q - vec3(0.0, 0.80, -0.06);
        near(hit, blend(egg(h, vec3(0.27, 0.23, 0.24)), limb(vec3(abs(h.x), h.yz), vec3(0.15, 0.12, 0.0), vec3(0.20, 0.32, 0.0), 0.10, 0.02), 0.04), 26.0);
        a = clamp(q.x, 0.0, 0.8);
        near(hit, length(q - vec3(a, 0.12 + 0.45 * a * a + 0.06 * sin(u_frame.x * 2.0) * a, 0.30)) - 0.09, 26.0);
        return hit;
    }
    """, sculpt::RAYS, """
    // The first image: colour, with no light in it. `shiny` is how much it glints.
    vec3 paint_of(float kind, vec3 p, vec2 texel, out float shiny) {
        shiny = 0.0;
        float speck = hash21(texel);
        if (kind < 1.5) {
            vec2 f = p.xz / vec2(1.6, 1.3);
            f.x += 0.5 * mod(floor(f.y), 2.0);
            shiny = 0.35;
            vec3 c = mix(vec3(0.33, 0.33, 0.46), vec3(0.52, 0.46, 0.52), hash21(floor(f))) * (speck > 0.93 ? 0.82 : 1.0);
            return p.y < -0.045 ? vec3(0.17, 0.16, 0.25) : c;
        }
        if (kind < 2.5) {
            float row = floor(p.y / 0.62);
            float id = hash21(vec2(floor((p.x + 0.65 * mod(row, 2.0)) / 1.3), row));
            return p.z > 4.29 ? vec3(0.20, 0.14, 0.22) : mix(vec3(0.56, 0.25, 0.22), vec3(0.76, 0.42, 0.30), id) * (speck > 0.92 ? 0.85 : 1.0);
        }
        if (kind < 3.5) { shiny = 0.15; return vec3(0.74, 0.69, 0.62) * (speck > 0.9 ? 0.88 : 1.0); }
        if (kind < 4.5) return mix(vec3(0.52, 0.28, 0.14), vec3(0.70, 0.42, 0.20), step(0.5, hash11(floor(atan(p.z - 1.9, p.x + 3.5) * 14.0 / 6.2831853) + 20.0)));
        if (kind < 5.5) { shiny = 1.0; return vec3(0.45, 0.50, 0.60); }
        if (kind < 6.5) { shiny = 0.1; return mix(vec3(0.72, 0.48, 0.24), vec3(0.82, 0.60, 0.32), step(0.5, fract(p.x * 3.1 + p.y * 2.2))); }
        if (kind < 7.5) { shiny = 0.15; return speck > 0.6 ? vec3(0.22, 0.52, 0.27) : speck > 0.15 ? vec3(0.32, 0.66, 0.30) : vec3(0.55, 0.80, 0.34); }
        if (kind < 8.5) { shiny = 0.2; return vec3(0.76, 0.38, 0.24); }
        if (kind < 9.5) { shiny = 1.6; float y = p.y - 1.32; return abs(y - 0.05) < 0.11 ? vec3(0.92, 0.72, 0.32) : y > 0.0 ? vec3(0.16, 0.62, 0.66) : vec3(0.12, 0.42, 0.58); }
        if (kind < 10.5) return mix(vec3(0.40, 0.21, 0.14), vec3(0.52, 0.29, 0.17), step(0.5, hash11(floor((p.x + 0.66) / 0.52) + 5.0)));
        if (kind < 11.5) { vec2 q = p.xy - vec2(-3.45, 3.1); return abs(q.x) > 0.48 || abs(length(q) - 0.26) < 0.09 ? vec3(0.95, 0.74, 0.30) : vec3(0.72, 0.13, 0.20); }
        if (kind < 20.5) return vec3(0.20, 0.36, 0.62);
        if (kind < 21.5) {
            // Eyes and cheeks on the face.
            vec3 h = p - vec3(-0.9, 1.98, 0.7);
            h.xz = turn(0.18) * h.xz;
            if (h.z < -0.2 && abs(abs(h.x) - 0.21) < 0.075 && abs(h.y + 0.10) < 0.12) return vec3(0.12, 0.08, 0.12);
            if (h.z < -0.2 && abs(abs(h.x) - 0.34) < 0.08 && abs(h.y + 0.27) < 0.055) return vec3(0.95, 0.50, 0.42);
            return vec3(0.98, 0.76, 0.58);
        }
        if (kind < 22.5) { shiny = 0.4; return vec3(0.66, 0.22, 0.12); }
        if (kind < 23.5) { shiny = 0.3; return vec3(0.30, 0.18, 0.14); }
        if (kind < 24.5) return vec3(0.62, 0.42, 0.22);
        if (kind < 25.5) return vec3(0.95, 0.72, 0.22);
        vec3 q = p - vec3(1.0, 0.8, 0.1);
        q.xz = turn(-0.5) * q.xz;
        if (q.z < -0.15 && abs(abs(q.x) - 0.10) < 0.055 && abs(q.y) < 0.055) return vec3(0.10, 0.22, 0.12);
        return fract(p.y * 4.0 + p.x) > 0.5 ? vec3(0.86, 0.52, 0.24) : vec3(0.95, 0.68, 0.38);
    }
    void main() {
        vec2 t = floor(uv * vec2(160.0, 100.0)) + 0.5;   // this texel's centre
        vec3 up = vec3(0.0, 0.7684, 0.64), right = vec3(1.0, 0.0, 0.0);
        vec3 o = right * (t.x - 80.0) * 0.094 + up * (75.0 - t.y) * 0.075 - AHEAD * 14.0;
        vec2 hit = march(o, AHEAD, 4.0, 34.0, 110);
        vec3 p = o + AHEAD * hit.x, world = facing(p, 0.02);
        float gloss;
        vec3 alb = paint_of(hit.y, p, t, gloss);
        // The artist paints a little dirt into the corners.
        alb *= 0.55 + 0.45 * corners(p, world, 0.16);
        // The second image: which way the texel faces. x right, y down the picture, z toward the viewer.
        // It is stored with few steps, as in a hand-made normal map.
        vec3 n = vec3(dot(world, right), -dot(world, up), -dot(world, AHEAD));
        n = normalize(floor(n * 5.0 + 0.5) / 5.0 + vec3(0.0, 0.0, 0.001));
        if (u_layer.y > 0.5) {
            // Show the normal map itself: x as red, up as green, toward the viewer as blue.
            color = vec4(vec3(n.x, -n.y, n.z) * 0.5 + 0.5, 1.0);
            return;
        }
        // Normal map off: a flat sprite has no surface directions, so everything faces the viewer.
        if (u_layer.x < 0.5) { n = vec3(0.0, 0.0, 1.0); gloss = 0.0; }

        // The light is a point above the picture. Lambert: how squarely the surface faces it.
        vec3 to_light = vec3(u_frame.yz - t, u_frame.w);
        float dist = length(to_light);
        vec3 l = to_light / dist;
        float fall = 1.0 / (1.0 + dist * dist / 1700.0);
        float diffuse = max(dot(n, l), 0.0);
        // A shine where the surface is half way between the light and the viewer.
        vec3 h = normalize(l + vec3(0.0, 0.0, 1.0));
        float glint = pow(max(dot(n, h), 0.0), 26.0) * gloss;
        vec3 warm = vec3(1.0, 0.68, 0.36), moon = vec3(0.12, 0.17, 0.36) * (0.75 + 0.25 * max(dot(n, normalize(vec3(-0.6, -0.7, 0.4))), 0.0));
        vec3 col = alb * (moon + warm * diffuse * fall * 2.1) + warm * glint * fall * 1.1;
        // Few shades, as if from a palette.
        col = pow(col, vec3(0.80));
        float top = max(col.r, max(col.g, col.b)), steps = 15.0;
        col *= (floor(top * steps + 0.5) + 0.25) / steps / max(top, 0.01);
        // The light itself: a firefly, a few texels wide.
        float r = length(t - u_frame.yz);
        col += warm * (0.55 / (1.0 + r * r * 0.35));
        vec2 off = abs(t - u_frame.yz);
        if (off.x + off.y < 2.6) col = vec3(1.0, 0.95, 0.70);
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { u_frame: float4, u_layer: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "lit-pixel-art" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(LIT);
        built = true;
    }
    // The light wanders on its own, or follows the pointer.
    var lx = 80.0 + 58.0 * cos(time * 0.55);
    var ly = 54.0 + 32.0 * sin(time * 0.8);
    if hover {
        lx = px;
        ly = py;
    }
    fill_screen(effect, Numbers {
        float4 { time as f32, lx as f32, ly as f32, number_control("height", 14) as f32 },
        float4 { if toggle("normals") { 1.0 } else { 0.0 }, if toggle("show") { 1.0 } else { 0.0 }, 0.0, 0.0 },
    });
}
