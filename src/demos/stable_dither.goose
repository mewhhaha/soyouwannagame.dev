namespace stable_dither_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Return of the Obra Dinn: a 3D wooden sailing ship's cargo hold & gun deck raytraced at
// crisp 960 x 600 on the GPU and rendered in authentic 1-bit cream (#ebe5ce) and charcoal
// (#2c2e2b) ink. Compares Lucas Pope's spherical-projection world-locked dither against
// screen-space swimming dither as the camera pans, with selectable 16x16 blue noise or 4x4 Bayer.

// Void-and-cluster blue noise (Ulichney 1993), 16 x 16 tile uploaded to a NEAREST/REPEAT texture.
let BLUE = [
    143, 15, 159, 103, 67, 7, 237, 172, 125, 196, 253, 140, 208, 4, 41, 247,
    202, 113, 217, 35, 198, 151, 80, 48, 96, 161, 17, 86, 222, 115, 163, 79,
    21, 66, 177, 138, 240, 116, 219, 29, 242, 60, 183, 44, 155, 57, 231, 184,
    100, 254, 3, 84, 51, 19, 182, 129, 203, 107, 227, 132, 194, 94, 25, 134,
    207, 154, 121, 221, 192, 97, 158, 69, 0, 146, 32, 78, 8, 244, 175, 50,
    235, 38, 173, 68, 145, 30, 251, 216, 88, 174, 249, 123, 213, 148, 110, 75,
    142, 93, 18, 243, 106, 204, 55, 120, 40, 195, 64, 166, 37, 58, 199, 14,
    118, 188, 214, 45, 133, 6, 170, 141, 234, 98, 20, 108, 238, 85, 169, 226,
    56, 152, 77, 165, 233, 91, 190, 73, 11, 160, 209, 137, 185, 2, 130, 33,
    89, 241, 24, 114, 63, 215, 34, 246, 112, 223, 46, 71, 220, 101, 252, 206,
    10, 136, 200, 179, 16, 127, 150, 53, 168, 82, 144, 27, 156, 42, 65, 162,
    105, 228, 39, 95, 255, 186, 99, 205, 22, 189, 250, 111, 201, 180, 124, 191,
    49, 72, 167, 147, 47, 76, 9, 239, 122, 62, 5, 90, 236, 23, 81, 245,
    117, 211, 1, 218, 119, 225, 164, 139, 87, 178, 210, 131, 54, 149, 12, 157,
    31, 176, 128, 83, 26, 193, 59, 36, 232, 153, 43, 229, 171, 102, 224, 197,
    92, 230, 52, 248, 181, 135, 104, 212, 13, 70, 109, 28, 74, 187, 126, 61,
];

let OBRA_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_blue;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_cam;   // yaw, pitch, time, 0
        vec4 u_opts;  // stable_on, blue_on, 0, 0
    };

    // Authentic Return of the Obra Dinn 1-bit inks (#ebe5ce cream & #2c2e2b dark charcoal).
    const vec3 PAPER = vec3(0.9216, 0.8980, 0.8078);
    const vec3 INK = vec3(0.1725, 0.1804, 0.1686);

    // Virtual 1-bit pixel grid (480 x 300 = crisp 2x2 dots at 960 x 600).
    const vec2 GRID = vec2(480.0, 300.0);
    const float FOCAL = 345.0;
    const vec3 EYE = vec3(0.0, 1.42, -1.65);
    const float RIBS = 1.5;

    const int MAT_PLANKS = 0;
    const int MAT_WOOD = 1;
    const int MAT_STAVES = 2;
    const int MAT_FRAME = 3;
    const int MAT_LAMP = 4;
    const int MAT_DOOR = 5;
    const int MAT_MAST = 6;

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

    float dither_threshold(vec2 dot_xy, vec3 ray, bool stable, bool blue) {
        vec2 coord = stable
            ? floor(vec2(atan(ray.x, ray.z), -asin(clamp(ray.y, -1.0, 1.0))) * FOCAL)
            : dot_xy;
        if (blue) {
            return (texture(u_blue, (coord + 0.5) / 16.0).r * 255.0 + 0.5) / 256.0;
        }
        return bayer4(coord);
    }

    void hit_box(vec3 o, vec3 d, vec3 lo, vec3 hi, int id, int mat, inout Hit h) {
        vec3 inv_d = 1.0 / (d + vec3(step(0.0, d.x) * 2.0 - 1.0, step(0.0, d.y) * 2.0 - 1.0, step(0.0, d.z) * 2.0 - 1.0) * 1e-6);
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

    void hit_post(vec3 o, vec3 d, float cx, float cz, float r, float y0, float y1, int id, int mat, inout Hit h) {
        vec2 oc = o.xz - vec2(cx, cz);
        float a = dot(d.xz, d.xz);
        float b = dot(oc, d.xz);
        float disc = b * b - a * (dot(oc, oc) - r * r);
        if (disc <= 0.0) return;
        float t = (-b - sqrt(disc)) / max(a, 1e-6);
        float y = o.y + d.y * t;
        if (t > 0.001 && t < h.t && y > y0 && y < y1) {
            h.t = t;
            h.n = vec3((oc.x + d.x * t) / r, 0.0, (oc.y + d.z * t) / r);
            h.id = id;
            h.mat = mat;
            return;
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

    // Wooden hull interior: curved oak ribs, deckhead ceiling, plank floor, and bulkhead doorway.
    void hit_hull(vec3 o, vec3 d, inout Hit h) {
        float oy = o.y - 1.0;
        float a = d.x * d.x + d.y * d.y;
        float b = o.x * d.x + oy * d.y;
        float disc = max(0.0, b * b - a * (o.x * o.x + oy * oy - 6.76));
        float side = (-b + sqrt(disc)) / max(a, 1e-6);
        h.t = side;
        h.n = vec3(-(o.x + d.x * side) / 2.6, -(oy + d.y * side) / 2.6, 0.0);
        h.id = 101;
        h.mat = MAT_PLANKS;

        if (d.y < -1e-5) {
            float below = -o.y / d.y;
            if (below > 0.001 && below < h.t) {
                h.t = below;
                h.n = vec3(0.0, 1.0, 0.0);
                h.id = 102;
                h.mat = MAT_PLANKS;
            }
        }
        if (d.y > 1e-5) {
            float above = (2.46 - o.y) / d.y;
            if (above > 0.001 && above < h.t) {
                h.t = above;
                h.n = vec3(0.0, -1.0, 0.0);
                h.id = 103;
                h.mat = MAT_PLANKS;
            }
        }

        // Forward bulkhead at z = 9.6 with recessed wooden doorway opening to companionway.
        if (abs(d.z) > 1e-5) {
            float wall_z = (d.z > 0.0) ? 9.6 : -3.0;
            float end_t = (wall_z - o.z) / d.z;
            if (end_t > 0.001 && end_t < h.t) {
                vec3 p = o + d * end_t;
                bool in_door = d.z > 0.0 && abs(p.x + 0.15) < 0.62 && p.y > 0.0 && p.y < 1.92;
                if (in_door) {
                    // Recessed dark ship doorway & stairwell beyond.
                    float back_t = (10.35 - o.z) / d.z;
                    if (back_t > 0.001 && back_t < h.t) {
                        h.t = back_t;
                        h.n = vec3(0.0, 0.0, -1.0);
                        h.id = 105;
                        h.mat = MAT_DOOR;
                    }
                } else {
                    h.t = end_t;
                    h.n = vec3(0.0, 0.0, -sign(d.z));
                    h.id = 104;
                    h.mat = MAT_PLANKS;
                }
            }
        }

        // Structural curved timber hull ribs and deckhead beams every RIBS metres.
        vec3 hp = o + d * h.t;
        if (h.id == 101 || h.id == 103) {
            float rz = mod(hp.z, RIBS);
            if (rz < 0.18) {
                h.id = 110 + int(floor(hp.z / RIBS));
                h.mat = MAT_FRAME;
            }
        }
    }

    // All cargo crates, oak barrels, ship mast, pillars, and doorframe that cast shadows.
    void hit_props(vec3 o, vec3 d, inout Hit h) {
        // Oak barrels clustered on port side (left).
        hit_post(o, d, -1.55, 2.75, 0.37, 0.0, 0.96, 1, MAT_STAVES, h);
        hit_post(o, d, -1.62, 3.60, 0.37, 0.0, 0.96, 2, MAT_STAVES, h);
        hit_post(o, d, -0.92, 3.18, 0.31, 0.0, 0.82, 3, MAT_STAVES, h);
        hit_post(o, d, -1.50, 7.20, 0.36, 0.0, 0.95, 11, MAT_STAVES, h);

        // Stacked timber cargo crates on starboard side (right).
        hit_box(o, d, vec3(0.92, 0.0, 4.10), vec3(1.88, 0.84, 5.05), 4, MAT_WOOD, h);
        hit_box(o, d, vec3(1.08, 0.84, 4.30), vec3(1.74, 1.42, 4.92), 5, MAT_WOOD, h);
        hit_box(o, d, vec3(1.12, 0.0, 2.55), vec3(1.82, 0.62, 3.25), 12, MAT_WOOD, h);
        hit_post(o, d, 1.48, 8.20, 0.36, 0.0, 0.96, 6, MAT_STAVES, h);

        // Heavy central ship mast and timber stanchion pillars.
        hit_post(o, d, 0.36, 6.25, 0.32, 0.0, 2.46, 7, MAT_MAST, h);
        hit_box(o, d, vec3(-1.92, 0.0, 5.40), vec3(-1.72, 2.46, 5.62), 8, MAT_FRAME, h);
        hit_box(o, d, vec3(1.78, 0.0, 6.60), vec3(1.98, 2.46, 6.82), 9, MAT_FRAME, h);

        // Protruding doorframe jambs & lintel around forward companionway doorway.
        hit_box(o, d, vec3(-0.90, 0.0, 9.42), vec3(-0.76, 2.02, 9.65), 15, MAT_FRAME, h);
        hit_box(o, d, vec3(0.46, 0.0, 9.42), vec3(0.60, 2.02, 9.65), 16, MAT_FRAME, h);
        hit_box(o, d, vec3(-0.92, 1.90, 9.40), vec3(0.62, 2.08, 9.65), 17, MAT_FRAME, h);
    }

    vec3 lantern_pos(int idx, float t) {
        float sway = 0.07 * sin(t * 1.35 + float(idx) * 2.1);
        if (idx == 0) return vec3(0.32 + sway, 1.92, 1.65);
        return vec3(-0.34 - sway * 0.8, 1.92, 7.60);
    }

    Hit trace_scene(vec3 o, vec3 d, float t) {
        Hit h;
        h.t = 1e9;
        h.n = vec3(0.0, 1.0, 0.0);
        h.id = 0;
        h.mat = MAT_PLANKS;

        hit_hull(o, d, h);
        for (int k = 0; k < 2; k++) {
            vec3 lp = lantern_pos(k, t);
            hit_post(o, d, lp.x, lp.z, 0.095, lp.y - 0.14, lp.y + 0.14, 30 + k, MAT_LAMP, h);
            hit_post(o, d, lp.x, lp.z, 0.125, lp.y + 0.13, lp.y + 0.19, 32 + k, MAT_FRAME, h);
            hit_post(o, d, lp.x, lp.z, 0.120, lp.y - 0.19, lp.y - 0.13, 34 + k, MAT_FRAME, h);
            hit_post(o, d, lp.x, lp.z, 0.022, lp.y + 0.18, 2.46, 36 + k, MAT_FRAME, h);
        }
        hit_props(o, d, h);
        return h;
    }

    float plank_seams(float u, float width, float dist) {
        float f = fract(u / width);
        float seam = (f < 0.085) ? 1.0 : 0.0;
        return 1.0 - seam * 0.62 * min(1.0, 0.09 * width * FOCAL / max(dist, 0.2));
    }

    float surface_albedo(vec3 p, Hit h) {
        if (h.mat == MAT_PLANKS && h.n.y > 0.5) {
            float p_seam = plank_seams(p.x, 0.25, h.t);
            float butt = (fract((p.z + floor(p.x / 0.25) * 0.83) / 1.9) < 0.022) ? 0.55 : 1.0;
            return p_seam * butt;
        }
        if (h.mat == MAT_PLANKS) {
            // Curved oak hull boards running horizontally.
            float board = plank_seams(p.y, 0.24, h.t);
            return 0.82 * board;
        }
        if (h.mat == MAT_WOOD) {
            // Cargo crate boards + wooden cross-brace frame.
            float u = (abs(h.n.y) > 0.5) ? p.x : p.y;
            float planks = plank_seams(u, 0.16, h.t);
            float brace = (abs(fract(p.x * 1.15) - fract(p.y * 1.15)) < 0.09) ? 0.78 : 1.0;
            return 0.92 * planks * brace;
        }
        if (h.mat == MAT_STAVES) {
            float band = mod(p.y, 0.58);
            if (band > 0.12 && band < 0.20) return 0.26;   // iron barrel hoops
            return 0.88 * plank_seams(atan(h.n.z, h.n.x) * 0.36, 0.095, h.t);
        }
        if (h.mat == MAT_MAST) {
            // Timber mast with coiled rope wrappings near deck level.
            if (p.y < 0.38) return 0.68 + 0.14 * sin(p.y * 95.0);
            return 0.72 * plank_seams(atan(h.n.z, h.n.x) * 0.32, 0.14, h.t);
        }
        if (h.mat == MAT_DOOR) {
            // Recessed companionway door planks & iron cross strap.
            float door_p = plank_seams(p.x, 0.22, h.t);
            float strap = (abs(p.y - 0.55) < 0.05 || abs(p.y - 1.45) < 0.05) ? 0.22 : 1.0;
            return 0.44 * door_p * strap;
        }
        return 0.58;
    }

    float shade_point(vec3 o, vec3 d, Hit h, float t) {
        if (h.mat == MAT_LAMP) return 1.0;
        vec3 p = o + d * h.t;
        float light = 0.035;
        for (int k = 0; k < 2; k++) {
            vec3 lp = lantern_pos(k, t);
            vec3 to_l = lp - p;
            float reach = length(to_l);
            vec3 ldir = to_l / max(reach, 1e-4);
            float ndl = max(0.0, dot(h.n, ldir));
            if (ndl > 0.0) {
                Hit sh;
                sh.t = reach - 0.12;
                sh.n = vec3(0.0);
                sh.id = 0;
                sh.mat = 0;
                hit_props(p + h.n * 0.015, ldir, sh);
                if (sh.id == 0) {
                    light += 1.24 * ndl / (1.0 + 0.44 * reach * reach);
                }
            }
        }
        // Subtle hull corner & deck crease AO.
        float floor_ao = 0.80 + 0.20 * smoothstep(0.0, 0.32, p.y);
        float c = clamp((surface_albedo(p, h) * light * floor_ao - 0.085) / 0.42, 0.0, 1.0);
        return c * c * (3.0 - 2.0 * c);
    }

    vec3 make_ray(vec2 dot_xy, float yaw, float pitch) {
        float cy_in = (GRID.y * 0.5 - 0.5 - dot_xy.y);
        float cy = cy_in * cos(pitch) + FOCAL * sin(pitch);
        float cz = FOCAL * cos(pitch) - cy_in * sin(pitch);
        float cx = dot_xy.x - (GRID.x * 0.5 - 0.5);
        return normalize(vec3(cx * cos(yaw) + cz * sin(yaw), cy, cz * cos(yaw) - cx * sin(yaw)));
    }

    void main() {
        float yaw = u_cam.x;
        float pitch = u_cam.y;
        float t = u_cam.z;
        bool stable = u_opts.x > 0.5;
        bool blue = u_opts.y > 0.5;

        // Snap to crisp 480x300 1-bit dots (exact 2x2 pixel cells at 960x600).
        vec2 dot_xy = floor(vec2(uv.x, uv.y) * GRID);
        vec3 ray = make_ray(dot_xy, yaw, pitch);
        Hit h = trace_scene(EYE, ray, t);

        float tone = shade_point(EYE, ray, h, t);
        float cut = dither_threshold(dot_xy, ray, stable, blue);
        bool is_ink = tone <= cut;

        // Crisp 1-dot Obra Dinn object silhouette outlines (right & down neighbor check).
        vec3 ray_r = make_ray(dot_xy + vec2(1.0, 0.0), yaw, pitch);
        vec3 ray_d = make_ray(dot_xy + vec2(0.0, 1.0), yaw, pitch);
        Hit hr = trace_scene(EYE, ray_r, t);
        Hit hd = trace_scene(EYE, ray_d, t);

        bool edge = (h.id != hr.id && h.t <= hr.t + 0.02)
                 || (h.id != hd.id && h.t <= hd.t + 0.02)
                 || (h.id != hr.id && abs(h.t - hr.t) > 0.35 && hr.t < h.t)
                 || (h.id != hd.id && abs(h.t - hd.t) > 0.35 && hd.t < h.t);
        // Also outline sharp cube corners on cargo crates & doorway frame.
        if (!edge && (h.mat == MAT_WOOD || h.mat == MAT_FRAME)) {
            if (dot(h.n, hr.n) < 0.5 || dot(h.n, hd.n) < 0.5) edge = true;
        }

        if (edge) {
            is_ink = tone > 0.48;
        }

        color = vec4(is_ink ? INK : PAPER, 1.0);
    }
    """);

struct Numbers {
    u_cam: float4,
    u_opts: float4,
}

var effect = gfx::Pipeline { 0 };
var blue_tex = gfx::Texture { 0 };
var blue_smp = gfx::Sampler { 0 };
var built = false;

fn flag(name: const u8[:]) -> f32 {
    return if toggle(name) { 1.0 } else { 0.0 };
}

fn upload_blue_noise() {
    var rgba: u8[1024] = [0; 1024];
    for i in 256 {
        let v = BLUE[i] as u8;
        rgba[i * 4] = v;
        rgba[i * 4 + 1] = v;
        rgba[i * 4 + 2] = v;
        rgba[i * 4 + 3] = 255;
    }
    gfx::update_texture(blue_tex, rgba[..]);
}

export "stable-dither" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(OBRA_FS);
        blue_tex = gfx::texture2d(16, 16);
        blue_smp = gfx::sampler(gfx::NEAREST, gfx::REPEAT);
        upload_blue_noise();
        built = true;
    }

    let stable = flag("stable");
    let blue = flag("blue");
    let yaw = if hover { (px / 160.0 - 0.5) * 1.12 } else { 0.42 * sin(time * 0.55) };
    let pitch = -0.055;

    let pack = Numbers {
        float4 { yaw as f32, pitch as f32, time as f32, 0.0 },
        float4 { stable, blue, 0.0, 0.0 },
    };

    gfx::begin_screen(float4 { 0.1725, 0.1804, 0.1686, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, blue_tex, blue_smp);
    gfx::uniforms(gfx::FRAGMENT, 0, pack);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
