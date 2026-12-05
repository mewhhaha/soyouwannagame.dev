namespace lit_pixel_art_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Flat pixel art lit like it has shape. Each sprite carries a second image, a normal map: for
// every texel, which way the surface faces. A moving light can then shade it with ordinary
// N dot L. Here both images are made up on the spot, one texel at a time, on a 160 by 100 grid
// that is kept chunky on purpose. Real games draw them as two PNGs.
// All of it is one fragment shader: the graphics card runs main() below once per pixel.

let LIT = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 frame;   // time, light x, light y (in texels), light height
        vec4 layer;   // normal map on, show the normals
    };

    vec3 rgb(float r, float g, float b) {
        return vec3(r, g, b) / 255.0;
    }
    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }

    // Tilt a surface facing the viewer toward a side. These are the numbers a normal map stores.
    vec3 lean(vec3 base, vec2 side) {
        return normalize(base + vec3(side, 0.0));
    }
    // Which way a bevel one texel wide leans: -1 on the near edge of a cell, +1 on the far edge.
    vec2 bevel(vec2 c, vec2 size) {
        vec2 b = vec2(0.0);
        if (c.x < 1.0) b.x = -1.0; else if (c.x >= size.x - 1.0) b.x = 1.0;
        if (c.y < 1.0) b.y = -1.0; else if (c.y >= size.y - 1.0) b.y = 1.0;
        return b;
    }
    // A shadow on the floor under an object.
    float contact(vec2 t, vec2 c, vec2 r) {
        vec2 d = (t - c) / r;
        return 1.0 - 0.5 * clamp(1.0 - dot(d, d), 0.0, 1.0);
    }

    // The scene, one texel at a time. Each object sets the colour (alb), the surface direction
    // (n) and how shiny it is (gloss) for the texels it covers. n.x points right, n.y points
    // down the screen, n.z points at the viewer.
    void wall(vec2 t, inout vec3 alb, inout vec3 n, inout float gloss) {
        vec3 face = normalize(vec3(0.0, 0.5, 0.85));
        if (t.y >= 28.0) {
            // The stone ledge along the bottom of the wall.
            alb = rgb(112.0, 104.0, 118.0);
            n = t.y < 29.0 ? normalize(vec3(0.0, -0.7, 0.7)) : normalize(vec3(0.0, 0.9, 0.4));
            gloss = 0.0;
            return;
        }
        float row = floor(t.y / 6.0);
        vec2 c = vec2(mod(floor(t.x) + mod(row, 2.0) * 6.0, 12.0), mod(floor(t.y), 6.0));
        float id = floor((t.x + mod(row, 2.0) * 6.0) / 12.0) + row * 17.0;
        if (c.x < 1.0 || c.y < 1.0) {
            alb = rgb(58.0, 50.0, 64.0);
            n = face;
        } else {
            alb = rgb(160.0, 92.0, 76.0) * (0.78 + 0.4 * hash(vec2(id, 3.0))) * (0.94 + 0.12 * hash(t));
            n = lean(face, bevel(c - 1.0, vec2(11.0, 5.0)) * 0.7);
        }
        gloss = 0.0;
    }

    void floor_tiles(vec2 t, inout vec3 alb, inout vec3 n, inout float gloss) {
        vec2 q = vec2(t.x, t.y - 30.0);
        vec2 cell = floor(q / vec2(16.0, 10.0));
        vec2 c = floor(mod(q, vec2(16.0, 10.0)));
        n = vec3(0.0, 0.0, 1.0);
        gloss = 0.25;
        if (c.x < 1.0 || c.y < 1.0) {
            alb = rgb(48.0, 46.0, 62.0);
            gloss = 0.0;
        } else {
            alb = rgb(118.0, 112.0, 132.0) * (0.84 + 0.3 * hash(cell)) * (0.95 + 0.1 * hash(t + 5.0));
            n = lean(n, bevel(c - 1.0, vec2(15.0, 9.0)) * 0.8);
        }
        // Darker where the wall meets the floor.
        alb *= 1.0 - 0.4 * clamp(1.0 - (t.y - 30.0) / 6.0, 0.0, 1.0);
        alb *= contact(t, vec2(17.0, 82.0), vec2(13.0, 3.5));
        alb *= contact(t, vec2(72.0, 67.0), vec2(8.0, 3.0));
        alb *= contact(t, vec2(136.0, 66.0), vec2(11.0, 3.5));
        alb *= contact(t, vec2(44.0, 77.0), vec2(11.0, 4.0));
        alb *= contact(t, vec2(104.0, 81.0), vec2(14.0, 3.5));
    }

    // A round pillar with flutes: the normal swings from left to right across it.
    void pillar(vec2 t, inout vec3 alb, inout vec3 n, inout float gloss) {
        float u = (t.x - 17.0) / 7.0;
        if (abs(u) < 1.0 && t.y >= 20.0 && t.y < 78.0) {
            float flute = cos(u * 9.0) * 0.45;
            n = normalize(vec3(u + flute * 0.5, 0.05, sqrt(1.0 - u * u)));
            alb = rgb(176.0, 168.0, 156.0) * (0.92 + 0.1 * hash(t)) * (0.85 + 0.15 * cos(u * 9.0));
            gloss = 0.1;
        }
        // Cap and base: square blocks with bevels.
        bool cap = t.x >= 8.0 && t.x < 26.0 && t.y >= 16.0 && t.y < 20.0;
        bool base = t.x >= 8.0 && t.x < 26.0 && t.y >= 78.0 && t.y < 84.0;
        if (cap || base) {
            vec2 org = vec2(8.0, cap ? 16.0 : 78.0);
            vec2 size = vec2(18.0, cap ? 4.0 : 6.0);
            alb = rgb(150.0, 142.0, 134.0) * (0.95 + 0.1 * hash(t));
            n = lean(vec3(0.0, 0.3, 0.95), bevel(floor(t - org), size) * 0.8);
            gloss = 0.1;
        }
    }

    // A bush in a clay pot. Each leaf clump is a little dome.
    void bush(vec2 t, inout vec3 alb, inout vec3 n, inout float gloss) {
        vec2 pd = t - vec2(72.0, 61.0);
        float w = 6.0 - (t.y - 55.0) * 0.18;
        if (t.y >= 55.0 && t.y < 67.0 && abs(pd.x) < w) {
            float u = pd.x / w;
            n = normalize(vec3(u, 0.2, sqrt(1.0 - u * u)));
            alb = rgb(196.0, 104.0, 72.0) * (0.95 + 0.1 * hash(t));
            gloss = 0.2;
            if (t.y < 57.0) { alb *= 0.8; n = normalize(vec3(u, -0.4, 0.9)); }
        }
        float best = -100.0;
        for (int i = 0; i < 6; i++) {
            float fi = float(i);
            vec2 ctr = vec2(72.0, 48.0) + vec2(sin(fi * 2.4) * 6.5, cos(fi * 1.7) * 4.5 + fi * 0.5);
            float r = 5.5 + 1.2 * sin(fi * 3.1);
            vec2 d = t - ctr;
            float rr = dot(d, d);
            if (rr < r * r) {
                float h = sqrt(r * r - rr);
                float rank = h * 0.3 + ctr.y * 0.5;
                if (rank > best) {
                    best = rank;
                    n = normalize(vec3(d / r + 0.25 * (hash(floor(t) + fi) - 0.5), h / r));
                    alb = rgb(66.0, 150.0, 78.0) * (0.72 + 0.5 * hash(floor(t) * 0.5 + fi));
                    gloss = 0.15;
                }
            }
        }
    }

    // A glossy stone ball: its normal is exactly the surface of a sphere.
    void orb(vec2 t, inout vec3 alb, inout vec3 n, inout float gloss) {
        vec2 d = (t - vec2(136.0, 57.0)) / 9.0;
        float rr = dot(d, d);
        if (rr < 1.0) {
            n = normalize(vec3(d, sqrt(1.0 - rr)));
            alb = mix(rgb(40.0, 120.0, 150.0), rgb(90.0, 200.0, 190.0), 0.5 + 0.5 * n.y) * (0.9 + 0.1 * hash(t));
            // A band of lighter stone round the middle.
            if (abs(d.y + 0.15) < 0.12) alb = rgb(210.0, 190.0, 140.0);
            gloss = 1.0;
        }
    }

    void barrel(vec2 t, inout vec3 alb, inout vec3 n, inout float gloss) {
        float u = (t.x - 44.0) / 9.0;
        float foot = 4.0 * sqrt(max(1.0 - u * u, 0.0));
        if (abs(u) < 1.0 && t.y >= 54.0 && t.y < 74.0 + foot) {
            n = normalize(vec3(u, 0.25, sqrt(1.0 - u * u)));
            // Planks: a dark seam between each, which also leans the surface a little.
            float seam = fract((u + 1.0) * 3.0);
            alb = rgb(150.0, 92.0, 52.0) * (0.82 + 0.3 * hash(vec2(floor((u + 1.0) * 3.0), 4.0))) * (0.94 + 0.1 * hash(t));
            if (seam < 0.1) alb *= 0.6;
            gloss = 0.1;
            // Two metal hoops, raised: lit on top edge, shaded on the bottom edge.
            float hy = t.y - 62.0;
            float hy2 = t.y - 70.0;
            if ((hy >= 0.0 && hy < 2.0) || (hy2 >= 0.0 && hy2 < 2.0)) {
                float lo = (hy >= 0.0 && hy < 2.0) ? hy : hy2;
                alb = rgb(110.0, 118.0, 130.0);
                n = lean(n, vec2(0.0, lo < 1.0 ? -0.9 : 0.9));
                gloss = 0.9;
            }
        }
        // The lid, seen from above.
        vec2 e = vec2(t.x - 44.0, (t.y - 54.0) * 2.25) / 9.0;
        float ee = dot(e, e);
        if (ee < 1.0) {
            alb = rgb(176.0, 118.0, 70.0) * (0.92 + 0.1 * hash(t));
            n = ee > 0.68 ? normalize(vec3(e * 1.1, 0.5)) : vec3(0.0, 0.0, 1.0);
            if (ee > 0.68) alb *= 0.9;
            gloss = 0.15;
        }
    }

    void crate(vec2 t, inout vec3 alb, inout vec3 n, inout float gloss) {
        if (t.x < 93.0 || t.x >= 115.0 || t.y < 52.0 || t.y >= 80.0) return;
        vec3 wood = rgb(184.0, 132.0, 74.0) * (0.94 + 0.12 * hash(t));
        if (t.y < 59.0) {
            // The top face: planks that run along it.
            vec2 c = floor(vec2(t.x - 93.0, t.y - 52.0));
            alb = wood * 1.1;
            n = lean(vec3(0.0, 0.0, 1.0), bevel(c, vec2(22.0, 7.0)) * 0.8);
            if (mod(c.y, 3.0) < 1.0 && c.y > 1.0) { alb *= 0.65; }
            gloss = 0.2;
            return;
        }
        vec3 face = normalize(vec3(0.0, 0.45, 0.9));
        vec2 f = floor(vec2(t.x - 93.0, t.y - 59.0));
        alb = wood * 0.95;
        n = face;
        gloss = 0.15;
        bool boxed = f.x < 3.0 || f.x >= 19.0 || f.y < 3.0 || f.y >= 18.0;
        if (boxed) {
            // A raised frame: edges lean outward on the outside, inward on the inside.
            vec2 b = vec2(0.0);
            if (f.x < 1.0) b.x = -1.0; else if (f.x == 2.0) b.x = 1.0;
            if (f.x >= 21.0) b.x = 1.0; else if (f.x == 19.0) b.x = -1.0;
            if (f.y < 1.0) b.y = -1.0; else if (f.y == 2.0) b.y = 1.0;
            if (f.y >= 20.0) b.y = 1.0; else if (f.y == 18.0) b.y = -1.0;
            n = lean(face, b * 0.85);
            alb = wood * 1.05;
        } else {
            // Boards set lower, with a raised diagonal brace.
            float dd = (f.x - 3.0) - (f.y - 3.0) * 16.0 / 15.0;
            if (abs(dd) < 2.0) {
                float side = dd < -0.7 ? -1.0 : (dd > 0.7 ? 1.0 : 0.0);
                n = lean(face, vec2(side, -side) * 0.6);
                alb = wood * 1.1;
            } else if (mod(f.x, 4.0) < 1.0) {
                alb *= 0.65;
            }
        }
    }

    void main() {
        float time = frame.x;
        vec2 t = floor(uv * vec2(160.0, 100.0)) + 0.5;   // this texel's centre
        vec3 alb;
        vec3 n = vec3(0.0, 0.0, 1.0);
        float gloss = 0.0;
        if (t.y < 30.0) wall(t, alb, n, gloss);
        else floor_tiles(t, alb, n, gloss);
        pillar(t, alb, n, gloss);
        bush(t, alb, n, gloss);
        orb(t, alb, n, gloss);
        barrel(t, alb, n, gloss);
        crate(t, alb, n, gloss);

        // Normal map off: a flat sprite has no surface directions, so everything faces the viewer.
        if (layer.x < 0.5) {
            n = vec3(0.0, 0.0, 1.0);
            gloss = 0.0;
        }

        vec3 col;
        if (layer.y > 0.5) {
            // Show the normal map itself: x as red, up as green, toward the viewer as blue.
            col = vec3(n.x, -n.y, n.z) * 0.5 + 0.5;
        } else {
            // The light is a point above the picture. Lambert: how squarely the surface faces it.
            vec3 to_light = vec3(frame.yz - t, frame.w);
            float dist = length(to_light);
            vec3 l = to_light / dist;
            float fall = 1.0 / (1.0 + dist * dist / 2600.0);
            float diffuse = max(dot(n, l), 0.0);
            // A shine where the surface is half way between the light and the viewer.
            vec3 h = normalize(l + vec3(0.0, 0.0, 1.0));
            float shine = pow(max(dot(n, h), 0.0), 28.0) * gloss;
            vec3 warm = vec3(1.0, 0.78, 0.5);
            vec3 ambient = vec3(0.13, 0.15, 0.25);
            col = alb * (ambient + warm * diffuse * fall * 1.9) + warm * shine * fall * 1.6;
            // The light itself: one bright texel with a halo.
            float r = length(t - frame.yz);
            col += warm * 0.5 / (1.0 + r * r * 0.5);
            if (r < 2.0) col = mix(col, vec3(1.0, 0.96, 0.8), 1.0 - smoothstep(1.0, 2.0, r));
        }
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { frame: float4, layer: float4 }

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
