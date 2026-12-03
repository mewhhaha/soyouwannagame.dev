namespace tilt_shift_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A real miniature is photographed up close, so only a thin slice of it is in focus.
// Fake that on any scene: blur the top and the bottom of the picture and keep a sharp band.
// Pass 1 draws a little town seen from above into a texture (ray-marched blocks, no models).
// Pass 2 blurs it. The blur radius grows with the distance from the sharp band, then a boost
// of colour and contrast finishes the toy look.

// ---------- pass 1: the town ----------

let TOWN = embed_shader("frag", """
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
    float noise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
                   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
    }
    float box_dist(vec3 p, vec3 half_size) {
        vec3 q = abs(p) - half_size;
        return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0);
    }

    // What lies on one cell of the map: 0 meadow, 1 road, 2 river, 3 house, 4 tree, 5 tower.
    int cell_kind(vec2 id) {
        if (mod(id.y, 4.0) == 0.0 || mod(id.x, 5.0) == 0.0) return 1;
        float river = -2.5 + 0.9 * sin(id.y * 0.6);
        if (abs(id.x + 0.5 - river) < 1.0) return 2;
        float h = hash(id);
        if (h < 0.5) return 3;
        if (h < 0.8) return 4;
        if (h < 0.88) return 5;
        return 0;
    }

    // Distance to the nearest thing, and what it is: 0 ground, 1 wall, 2 roof, 3 trunk, 4 leaves, 5 car.
    vec2 map(vec3 p) {
        float time = clock.x;
        vec2 id = floor(p.xz);
        vec3 l = vec3(p.x - id.x - 0.5, p.y, p.z - id.y - 0.5);
        vec2 best = vec2(p.y, 0.0);
        int kind = cell_kind(id);
        float h = hash(id + 7.0);
        if (kind == 3) {
            float tall = 0.3 + 0.35 * h;
            float walls = box_dist(l - vec3(0.0, tall * 0.5, 0.0), vec3(0.28, tall * 0.5, 0.26));
            float roof = min(box_dist(l - vec3(0.0, tall + 0.04, 0.0), vec3(0.33, 0.04, 0.31)),
                             box_dist(l - vec3(0.0, tall + 0.11, 0.0), vec3(0.22, 0.04, 0.2)));
            if (walls < best.x) best = vec2(walls, 1.0);
            if (roof < best.x) best = vec2(roof, 2.0);
        } else if (kind == 4) {
            float trunk = box_dist(l - vec3(0.0, 0.1, 0.0), vec3(0.035, 0.1, 0.035));
            float crown = min(length(l - vec3(0.0, 0.36, 0.0)) - 0.24,
                              length(l - vec3(0.06 * (h - 0.5), 0.55, 0.0)) - 0.15);
            if (trunk < best.x) best = vec2(trunk, 3.0);
            if (crown < best.x) best = vec2(crown, 4.0);
        } else if (kind == 5) {
            float tall = 0.9 + 0.6 * h;
            float tower = box_dist(l - vec3(0.0, tall * 0.5, 0.0), vec3(0.27, tall * 0.5, 0.27));
            float top = box_dist(l - vec3(0.0, tall + 0.04, 0.0), vec3(0.3, 0.04, 0.3));
            if (tower < best.x) best = vec2(tower, 1.0);
            if (top < best.x) best = vec2(top, 2.0);
        } else if (kind == 1) {
            // One car per stretch of road, driving along it.
            bool along_x = mod(id.y, 4.0) == 0.0;
            float lane_row = along_x ? id.y : id.x;
            float way = hash(vec2(lane_row, 3.0)) < 0.5 ? 1.0 : -1.0;
            float at = along_x ? p.x : p.z;
            float across = along_x ? l.z : l.x;
            float along = mod(at * way - time * 0.7 - hash(vec2(lane_row, 1.0)) * 4.0, 4.5) - 2.25;
            vec3 car = along_x ? vec3(along * way, p.y, across - way * 0.16) : vec3(across - way * 0.16, p.y, along * way);
            vec3 half_size = along_x ? vec3(0.17, 0.06, 0.09) : vec3(0.09, 0.06, 0.17);
            float body = box_dist(car - vec3(0.0, 0.07, 0.0), half_size);
            vec3 cabin_half = along_x ? vec3(0.09, 0.05, 0.075) : vec3(0.075, 0.05, 0.09);
            float cabin = box_dist(car - vec3(0.0, 0.16, 0.0), cabin_half);
            float d = min(body, cabin);
            if (d < best.x) best = vec2(d, 5.0);
        }
        return best;
    }

    // Surface colour. Ground colours come from the map cell under the point.
    vec3 albedo(vec3 p, float mat) {
        vec2 id = floor(p.xz);
        float h = hash(id + 7.0);
        if (mat == 1.0) {
            vec3 pastel[4] = vec3[4](vec3(0.96, 0.9, 0.78), vec3(0.95, 0.74, 0.7), vec3(0.72, 0.84, 0.95), vec3(0.98, 0.88, 0.55));
            vec3 wall = pastel[int(h * 4.0) & 3];
            return cell_kind(id) == 5 ? mix(vec3(0.62, 0.7, 0.8), wall, 0.4) : wall;
        }
        if (mat == 2.0) {
            vec3 tiles[4] = vec3[4](vec3(0.86, 0.3, 0.24), vec3(0.93, 0.5, 0.2), vec3(0.2, 0.55, 0.62), vec3(0.55, 0.3, 0.55));
            return tiles[int(h * 4.0) & 3];
        }
        if (mat == 3.0) return vec3(0.45, 0.3, 0.18);
        if (mat == 4.0) return mix(vec3(0.22, 0.58, 0.24), vec3(0.4, 0.7, 0.25), h);
        if (mat == 5.0) {
            vec3 paint[4] = vec3[4](vec3(0.9, 0.2, 0.2), vec3(0.95, 0.85, 0.2), vec3(0.2, 0.5, 0.9), vec3(0.95, 0.95, 0.95));
            bool along_x = mod(id.y, 4.0) == 0.0;
            return paint[int(hash(vec2(along_x ? id.y : id.x, 9.0)) * 4.0) & 3];
        }
        int kind = cell_kind(id);
        vec2 local = p.xz - id - 0.5;
        if (kind == 1) {
            vec3 road = vec3(0.4, 0.41, 0.46);
            bool along_x = mod(id.y, 4.0) == 0.0;
            float centre = along_x ? local.y : local.x;
            float run = along_x ? p.x : p.z;
            if (abs(centre) < 0.02 && fract(run * 2.0) < 0.5) road = vec3(0.95, 0.9, 0.6);
            return road;
        }
        if (kind == 2) return mix(vec3(0.3, 0.62, 0.86), vec3(0.55, 0.8, 0.95), smoothstep(0.7, 1.0, noise(p.xz * vec2(9.0, 3.0))));
        // Meadows and the ground between houses.
        vec3 grass = mix(vec3(0.5, 0.76, 0.32), vec3(0.4, 0.68, 0.28), noise(p.xz * 3.0));
        if (kind == 0) return mix(grass, vec3(0.9, 0.8, 0.35), step(0.5, fract(p.x * 5.0 + h * 3.0)) * 0.9);
        return grass;
    }

    // Cheapest safe step: nothing is taller than 1.7, and inside a cell never walk far
    // past the cell's edge, where the next cell's objects start.
    float step_size(vec3 p) {
        vec2 m = abs(fract(p.xz) - 0.5);
        return 0.62 - max(m.x, m.y);
    }

    void main() {
        float time = clock.x;
        // The camera: far away and looking down, so the long lens keeps the blocks small.
        vec3 target = vec3(0.0, 0.0, 0.0);
        vec3 eye = target + 26.0 * vec3(0.0, 0.79, 0.62) + vec3(sin(time * 0.1) * 0.0, 0.0, 0.0);
        vec3 fwd = normalize(target - eye);
        vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
        vec3 up = cross(right, fwd);
        vec2 s = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        vec3 rd = normalize(fwd + (right * s.x + up * s.y) * 0.46);

        // Start where the ray enters the layer that holds all the blocks.
        float t = (eye.y - 1.75) / -rd.y;
        vec3 sky = vec3(0.7, 0.85, 0.95);
        vec3 col = sky;
        float mat = -1.0;
        vec3 p = eye + rd * t;
        for (int i = 0; i < 90; i++) {
            p = eye + rd * t;
            vec2 m = map(p);
            if (m.x < 0.0015) { mat = m.y; break; }
            t += min(m.x, step_size(p));
            if (t > 70.0) break;
        }

        if (mat >= 0.0) {
            float e = 0.004;
            vec3 n = normalize(vec3(map(p + vec3(e, 0.0, 0.0)).x - map(p - vec3(e, 0.0, 0.0)).x,
                                    map(p + vec3(0.0, e, 0.0)).x - map(p - vec3(0.0, e, 0.0)).x,
                                    map(p + vec3(0.0, 0.0, e)).x - map(p - vec3(0.0, 0.0, e)).x));
            if (mat == 0.0) n = vec3(0.0, 1.0, 0.0);
            vec3 sun = normalize(vec3(0.55, 0.85, 0.4));
            // Soft shadow: march toward the sun and note how close the ray passes to a block.
            float lit = 1.0;
            float st = 0.03;
            for (int i = 0; i < 18; i++) {
                vec3 q = p + n * 0.02 + sun * st;
                if (q.y > 1.7) break;
                float d = map(q).x;
                lit = min(lit, 7.0 * d / st);
                st += clamp(d, 0.04, 0.3);
            }
            lit = clamp(lit, 0.0, 1.0);
            // A cloud shadow drifting across the town.
            lit *= 1.0 - 0.28 * smoothstep(0.55, 0.75, noise(p.xz * 0.16 + vec2(time * 0.15, 0.0)));
            float ao = clamp(0.55 + 0.45 * map(p + n * 0.12).x / 0.12, 0.0, 1.0);
            vec3 base = albedo(p, mat);
            float diffuse = max(dot(n, sun), 0.0);
            vec3 light = vec3(1.0, 0.94, 0.82) * diffuse * lit * 1.05
                       + vec3(0.5, 0.62, 0.85) * (0.45 + 0.25 * n.y) * ao;
            col = base * light;
            col = pow(col, vec3(0.8));
        }
        color = vec4(col, 1.0);
    }
    """);

// ---------- pass 2: the blur ----------

let BLUR = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D town;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 tilt;   // blur size, centre of the sharp band, tilt-shift on, colour boost on
    };

    void main() {
        // How far this row is from the sharp band. Inside the band nothing is blurred; beyond it
        // the blur grows smoothly.
        float away = max(abs(uv.y - tilt.y) - 0.1, 0.0);
        float radius = tilt.z * tilt.x * 0.045 * smoothstep(0.0, 0.5, away) * 0.6 + tilt.z * tilt.x * away * 0.05;
        // Average a spiral of samples around the pixel. Even with no blur a tiny radius is used,
        // so the picture is smoothed down from the larger texture.
        float spread = max(radius, 0.0012);
        vec3 sum = vec3(0.0);
        for (int i = 0; i < 96; i++) {
            float angle = float(i) * 2.39996;
            float r = sqrt((float(i) + 0.5) / 96.0) * spread;
            sum += texture(town, uv + vec2(cos(angle) / 1.6, sin(angle)) * r).rgb;
        }
        vec3 col = sum / 96.0;
        if (tilt.w > 0.5) {
            // The toy look: more saturated colour, a little more contrast, darker corners.
            float grey = dot(col, vec3(0.299, 0.587, 0.114));
            col = mix(vec3(grey), col, 1.35);
            col = (col - 0.5) * 1.12 + 0.5;
            vec2 c = uv - 0.5;
            col *= 1.0 - 0.45 * dot(c, c);
        }
        color = vec4(col, 1.0);
    }
    """);

struct Clock { time: float4 }
struct Tilt { values: float4 }

var town_image = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var town_pass = gfx::Pipeline { 0 };
var blur_pass = gfx::Pipeline { 0 };
var built = false;

export "tilt-shift" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        town_image = gfx::texture2d(1280, 800, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        town_pass = screen_shader(TOWN);
        blur_pass = screen_shader(BLUR);
        built = true;
    }
    let black = float4 { 0.0, 0.0, 0.0, 1.0 };
    // Pointing moves the sharp band to the pointer.
    var band = number_control("band", 0.5);
    if hover { band = clamp(py / 100, 0.15, 0.85); }

    gfx::begin_pass(town_image, gfx::Texture { 0 }, black);
    gfx::bind(town_pass);
    gfx::uniforms(gfx::FRAGMENT, 0, Clock { float4 { time as f32, 0.0, 0.0, 0.0 } });
    gfx::draw(3);
    gfx::end_pass();

    gfx::begin_screen(black);
    gfx::bind(blur_pass);
    gfx::uniforms(gfx::FRAGMENT, 0, Tilt {
        float4 { number_control("blur", 1.5) as f32, band as f32, if toggle("tilt") { 1.0 } else { 0.0 }, if toggle("pop") { 1.0 } else { 0.0 } },
    });
    gfx::bind_texture(gfx::FRAGMENT, 0, town_image, linear);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
