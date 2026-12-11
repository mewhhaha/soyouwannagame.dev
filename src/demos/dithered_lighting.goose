namespace dithered_lighting_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Return of the Obra Dinn: a 3D nautical still-life (sculpted brass navigation globe,
// companion sphere, wooden cargo crate, and ship's lantern resting on a plank deck beside a
// porthole bulkhead) rendered at 960 x 600 in crisp 1-bit ordered Bayer dithered lighting
// using the authentic Obra Dinn palette (#ebe5ce cream & #2c2e2b charcoal).

let DITHER_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_light;  // lx, ly, lz, time
        vec4 u_opts;   // pattern_on, 0, 0, 0
    };

    // Authentic Return of the Obra Dinn 1-bit inks (#ebe5ce cream & #2c2e2b dark charcoal).
    const vec3 PAPER = vec3(0.9216, 0.8980, 0.8078);
    const vec3 INK = vec3(0.1725, 0.1804, 0.1686);

    // Crisp 480 x 300 virtual 1-bit pixel grid (2 x 2 GPU pixels per dot at 960 x 600).
    const vec2 GRID = vec2(480.0, 300.0);
    const vec3 EYE = vec3(0.02, 1.38, -2.55);

    const int MAT_DECK = 0;
    const int MAT_WALL = 1;
    const int MAT_GLOBE = 2;
    const int MAT_BRASS = 3;
    const int MAT_CRATE = 4;
    const int MAT_LANTERN_GLASS = 5;
    const int MAT_LANTERN_METAL = 6;
    const int MAT_SEA = 7;

    struct Hit {
        float t;
        vec3 n;
        int id;
        int mat;
    };

    float bayer4(vec2 p) {
        ivec2 c = ivec2(mod(floor(p), 4.0));
        int idx = c.y * 4 + c.x;
        int m = 0;
        if (idx == 0) m = 0;
        else if (idx == 1) m = 8;
        else if (idx == 2) m = 2;
        else if (idx == 3) m = 10;
        else if (idx == 4) m = 12;
        else if (idx == 5) m = 4;
        else if (idx == 6) m = 14;
        else if (idx == 7) m = 6;
        else if (idx == 8) m = 3;
        else if (idx == 9) m = 11;
        else if (idx == 10) m = 1;
        else if (idx == 11) m = 9;
        else if (idx == 12) m = 15;
        else if (idx == 13) m = 7;
        else if (idx == 14) m = 13;
        else m = 5;
        return (float(m) + 0.5) / 16.0;
    }

    void hit_sphere(vec3 o, vec3 d, vec3 c, float r, int id, int mat, inout Hit h) {
        vec3 oc = o - c;
        float b = dot(oc, d);
        float disc = b * b - (dot(oc, oc) - r * r);
        if (disc <= 0.0) return;
        float t = -b - sqrt(disc);
        if (t > 0.001 && t < h.t) {
            h.t = t;
            h.n = normalize(o + d * t - c);
            h.id = id;
            h.mat = mat;
        }
    }

    void hit_box(vec3 o, vec3 d, vec3 lo, vec3 hi, int id, int mat, inout Hit h) {
        vec3 sgn = vec3(step(0.0, d.x) * 2.0 - 1.0, step(0.0, d.y) * 2.0 - 1.0, step(0.0, d.z) * 2.0 - 1.0);
        vec3 inv_d = 1.0 / (d + sgn * 1e-6);
        vec3 t0 = (lo - o) * inv_d;
        vec3 t1 = (hi - o) * inv_d;
        vec3 tmin = min(t0, t1);
        vec3 tmax = max(t0, t1);
        float near_t = max(max(tmin.x, tmin.y), tmin.z);
        float far_t = min(min(tmax.x, tmax.y), tmax.z);
        if (near_t < far_t && near_t > 0.001 && near_t < h.t) {
            vec3 n = vec3(0.0);
            if (near_t == tmin.x) n = vec3(-sign(d.x), 0.0, 0.0);
            else if (near_t == tmin.y) n = vec3(0.0, -sign(d.y), 0.0);
            else n = vec3(0.0, 0.0, -sign(d.z));
            h.t = near_t;
            h.n = n;
            h.id = id;
            h.mat = mat;
        }
    }

    void hit_cyl(vec3 o, vec3 d, vec2 c, float r, float y0, float y1, int id, int mat, inout Hit h) {
        vec2 oc = o.xz - c;
        float a = dot(d.xz, d.xz);
        float b = dot(oc, d.xz);
        float disc = b * b - a * (dot(oc, oc) - r * r);
        if (disc > 0.0 && a > 1e-6) {
            float t = (-b - sqrt(disc)) / a;
            float y = o.y + d.y * t;
            if (t > 0.001 && t < h.t && y > y0 && y < y1) {
                h.t = t;
                h.n = normalize(vec3(oc.x + d.x * t, 0.0, oc.y + d.z * t));
                h.id = id;
                h.mat = mat;
            }
        }
        if (abs(d.y) > 1e-5) {
            float lid = (y1 - o.y) / d.y;
            vec2 lp = oc + d.xz * lid;
            if (lid > 0.001 && lid < h.t && dot(lp, lp) < r * r) {
                h.t = lid;
                h.n = vec3(0.0, 1.0, 0.0);
                h.id = id;
                h.mat = mat;
            }
        }
    }

    void hit_props(vec3 o, vec3 d, inout Hit h) {
        // Centerpiece sculpted nautical brass globe + turned stand base.
        hit_sphere(o, d, vec3(-0.18, 0.88, 1.18), 0.74, 1, MAT_GLOBE, h);
        hit_cyl(o, d, vec2(-0.18, 1.18), 0.42, 0.0, 0.14, 2, MAT_LANTERN_METAL, h);
        hit_cyl(o, d, vec2(-0.18, 1.18), 0.24, 0.14, 0.24, 2, MAT_LANTERN_METAL, h);

        // Smaller companion navigational brass sphere resting on the deck.
        hit_sphere(o, d, vec3(0.95, 0.39, 0.86), 0.39, 3, MAT_BRASS, h);

        // Wooden ship cargo crates stacked on the left.
        hit_box(o, d, vec3(-2.45, 0.0, 1.32), vec3(-1.26, 0.96, 2.48), 4, MAT_CRATE, h);
        hit_box(o, d, vec3(-2.32, 0.96, 1.62), vec3(-1.46, 1.56, 2.42), 5, MAT_CRATE, h);

        // Brass ship's lantern resting on the plank deck on the right.
        vec2 lc = vec2(1.78, 1.48);
        hit_cyl(o, d, lc, 0.28, 0.0, 0.11, 6, MAT_LANTERN_METAL, h);
        hit_cyl(o, d, lc, 0.21, 0.11, 0.56, 7, MAT_LANTERN_GLASS, h);
        hit_cyl(o, d, lc, 0.29, 0.56, 0.66, 8, MAT_LANTERN_METAL, h);
        hit_cyl(o, d, lc, 0.16, 0.66, 0.78, 8, MAT_LANTERN_METAL, h);
        hit_cyl(o, d, lc, 0.06, 0.78, 0.88, 8, MAT_LANTERN_METAL, h);
    }

    Hit trace_scene(vec3 o, vec3 d) {
        Hit h;
        h.t = 1e9;
        h.n = vec3(0.0, 1.0, 0.0);
        h.id = 0;
        h.mat = MAT_DECK;

        // Plank deck floor at y = 0.
        if (d.y < -1e-5) {
            float tf = -o.y / d.y;
            if (tf > 0.001 && tf < h.t) {
                h.t = tf;
                h.n = vec3(0.0, 1.0, 0.0);
                h.id = 100;
                h.mat = MAT_DECK;
            }
        }

        // Oak ship bulkhead behind the scene at z = 3.55, with circular brass porthole.
        if (d.z > 1e-5) {
            float tw = (3.55 - o.z) / d.z;
            if (tw > 0.001 && tw < h.t) {
                vec3 p = o + d * tw;
                vec2 pd = p.xy - vec2(1.38, 1.88);
                float pr = length(pd);
                if (pr < 0.54) {
                    h.t = tw + 0.25;
                    h.n = vec3(0.0, 0.0, -1.0);
                    h.id = 103;
                    h.mat = MAT_SEA;
                } else if (pr < 0.66) {
                    h.t = tw;
                    h.n = normalize(vec3(pd * 0.45, -1.0));
                    h.id = 102;
                    h.mat = MAT_LANTERN_METAL;
                } else {
                    h.t = tw;
                    h.n = vec3(0.0, 0.0, -1.0);
                    h.id = 101;
                    h.mat = MAT_WALL;
                }
            }
        }

        // Bulkhead horizontal timber molding beam.
        hit_box(o, d, vec3(-4.5, 0.0, 3.38), vec3(4.5, 0.22, 3.58), 104, MAT_WALL, h);
        hit_box(o, d, vec3(-4.5, 2.48, 3.34), vec3(4.5, 2.74, 3.58), 105, MAT_WALL, h);

        hit_props(o, d, h);
        return h;
    }

    float contact_ao(vec3 p) {
        float ao = 1.0;
        // Soft dark grounding crease under the brass globes, crates, and lantern.
        float d_g = length(p.xz - vec2(-0.18, 1.18));
        ao *= 0.52 + 0.48 * smoothstep(0.36, 0.86, d_g);
        float d_s = length(p.xz - vec2(0.95, 0.86));
        ao *= 0.48 + 0.52 * smoothstep(0.24, 0.62, d_s);
        float d_l = length(p.xz - vec2(1.78, 1.48));
        ao *= 0.55 + 0.45 * smoothstep(0.26, 0.56, d_l);
        // Wall-floor baseboard crease.
        ao *= 0.72 + 0.28 * smoothstep(0.0, 0.48, 3.38 - p.z);
        return ao;
    }

    float shade(vec3 o, vec3 d, Hit h, vec3 ldir, float t) {
        vec3 p = o + d * h.t;

        if (h.mat == MAT_SEA) {
            // Through the porthole: calm twilight sky and distant ocean horizon.
            float wave = 0.015 * sin(p.x * 16.0 + t * 2.0);
            if (p.y < 1.82 + wave) {
                return 0.22 + 0.14 * sin((p.y - 1.82) * 38.0 + p.x * 4.0);
            }
            return 0.78 - 0.18 * clamp((p.y - 1.82) * 1.4, 0.0, 1.0);
        }

        if (h.mat == MAT_LANTERN_GLASS) {
            // Vertical dark brass cage mullions around glowing lantern glass.
            float ang = atan(h.n.z, h.n.x);
            float cage = step(0.84, abs(sin(ang * 3.0)));
            if (cage > 0.5) return 0.18;
            float flame = 0.86 + 0.14 * sin(t * 9.0 + p.y * 8.0);
            return clamp(flame, 0.0, 1.0);
        }

        // Shadow ray toward the swinging directional light.
        Hit sh;
        sh.t = 1e9;
        sh.n = vec3(0.0);
        sh.id = 0;
        sh.mat = 0;
        hit_props(p + h.n * 0.015, ldir, sh);
        float vis = (sh.id == 0) ? 1.0 : 0.0;

        float ndl = max(0.0, dot(h.n, ldir));
        vec3 half_v = normalize(ldir - d);
        float spec = pow(max(0.0, dot(h.n, half_v)), 24.0);

        // Subtle warm bounce illumination from the deck lantern nearby.
        vec3 to_lamp = vec3(1.78, 0.36, 1.48) - p;
        float lr = length(to_lamp);
        float lamp_fill = 0.36 * max(0.0, dot(h.n, to_lamp / max(lr, 0.05))) / (1.0 + 1.4 * lr * lr);

        if (h.mat == MAT_GLOBE) {
            // Sculpted nautical brass globe: engraved latitude/longitude meridian lines + crisp Lambert + sheen.
            vec3 local = normalize(p - vec3(-0.18, 0.88, 1.18));
            float lon = atan(local.x, local.z) + t * 0.12;
            float lat = asin(clamp(local.y, -1.0, 1.0));
            float grid_line = smoothstep(0.955, 0.992, abs(cos(lon * 6.0)))
                            + smoothstep(0.96, 0.992, abs(cos(lat * 6.0)));
            float eq = smoothstep(0.038, 0.012, abs(lat));
            float engrave = 1.0 - 0.34 * clamp(grid_line + eq * 0.8, 0.0, 1.0);
            float lum = (0.04 + 0.88 * ndl * vis + 0.30 * spec * vis + lamp_fill * 0.45) * engrave;
            return clamp(lum, 0.0, 1.0);
        }

        if (h.mat == MAT_BRASS) {
            // Smooth companion sphere with pure clean Lambert gradient & brass highlight.
            float lum = 0.04 + 0.88 * ndl * vis + 0.38 * spec * vis + lamp_fill * 0.65;
            return clamp(lum, 0.0, 1.0);
        }

        if (h.mat == MAT_CRATE) {
            // Wooden cargo crate with framed border planks & diagonal timber brace.
            vec2 fu = (abs(h.n.y) > 0.5) ? p.xz : ((abs(h.n.x) > 0.5) ? p.zy : p.xy);
            float boards = (fract(fu.y * 5.5) < 0.09) ? 0.42 : 1.0;
            float diag = (abs(fract(fu.x * 1.1) - fract(fu.y * 1.1)) < 0.08) ? 0.72 : 1.0;
            float alb = 0.78 * boards * diag;
            return clamp(alb * (0.10 + 0.85 * ndl * vis + lamp_fill * 0.3), 0.0, 1.0);
        }

        if (h.mat == MAT_LANTERN_METAL) {
            float lum = 0.07 + 0.66 * ndl * vis + 0.42 * spec * vis + lamp_fill * 0.55;
            return clamp(lum, 0.0, 1.0);
        }

        if (h.mat == MAT_WALL) {
            // Vertical timber bulkhead planking.
            float seam = (fract(p.x * 2.6) < 0.06) ? 0.42 : 1.0;
            float grain = 0.90 + 0.10 * sin(p.y * 19.0 + sin(p.x * 8.0));
            float alb = 0.54 * seam * grain;
            return clamp(alb * (0.14 + 0.74 * ndl * vis + lamp_fill * 0.45), 0.0, 1.0);
        }

        // Wooden ship plank deck with recessed caulking seams & subtle butt joints.
        float seam_x = (fract(p.x * 2.5) < 0.07) ? 0.35 : 1.0;
        float plank_id = floor(p.x * 2.5);
        float butt = (fract((p.z + plank_id * 0.73) * 0.65) < 0.025) ? 0.45 : 1.0;
        float alb = 0.68 * seam_x * butt * contact_ao(p);
        return clamp(alb * (0.12 + 0.82 * ndl * vis + lamp_fill * 0.85), 0.0, 1.0);
    }

    vec3 make_ray(vec2 dot_xy) {
        vec2 ndc = (dot_xy - GRID * 0.5 + 0.5) / GRID.y;
        vec3 fwd = normalize(vec3(0.0, -0.22, 1.0));
        vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
        vec3 up = cross(fwd, right);
        return normalize(fwd * 1.18 + right * ndc.x - up * ndc.y);
    }

    void main() {
        vec3 ldir = normalize(u_light.xyz);
        float t = u_light.w;
        bool patterned = u_opts.x > 0.5;

        // Snap to crisp 480 x 300 1-bit dots (exact 2 x 2 pixel cells at 960 x 600).
        vec2 dot_xy = floor(uv * GRID);
        vec3 ray = make_ray(dot_xy);
        Hit h = trace_scene(EYE, ray);

        float lum = shade(EYE, ray, h, ldir, t);
        float thresh = patterned ? bayer4(dot_xy) : 0.5;
        bool is_light = lum > thresh;

        // Crisp 1-dot Return of the Obra Dinn contrasting silhouette outlines.
        Hit hr = trace_scene(EYE, make_ray(dot_xy + vec2(1.0, 0.0)));
        Hit hd = trace_scene(EYE, make_ray(dot_xy + vec2(0.0, 1.0)));

        bool edge = (h.id != hr.id && h.t <= hr.t + 0.05)
                 || (h.id != hd.id && h.t <= hd.t + 0.05)
                 || (h.id != hr.id && abs(h.t - hr.t) > 0.35 && hr.t < h.t)
                 || (h.id != hd.id && abs(h.t - hd.t) > 0.35 && hd.t < h.t);
        if (!edge && h.mat == MAT_CRATE) {
            if (dot(h.n, hr.n) < 0.5 || dot(h.n, hd.n) < 0.5) edge = true;
        }
        if (edge) {
            is_light = lum <= 0.45;
        }

        color = vec4(is_light ? PAPER : INK, 1.0);
    }
    """);

struct Numbers {
    u_light: float4,
    u_opts: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

export "dithered-lighting" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(DITHER_FS);
        built = true;
    }

    let angle = if hover { (px / 160.0 - 0.5) * PI } else { sin(time * 0.7) * 1.15 };
    let lx = sin(angle) * 0.85;
    let ly = 0.58;
    let lz = -cos(angle) * 0.80;
    let patterned = if toggle("pattern") { 1.0 } else { 0.0 };

    let pack = Numbers {
        float4 { lx as f32, ly as f32, lz as f32, time as f32 },
        float4 { patterned, 0.0, 0.0, 0.0 },
    };

    fill_screen(effect, pack);
}
