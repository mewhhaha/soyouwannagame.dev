namespace water_shading_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// The atlas holds two dry paintings. The top is the view across the bay.
// The bottom is the reef. Everything between the viewer and the reef is shaded here.
let LAGOON = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D cove;
    layout(set = 2, binding = 1) uniform sampler2D sail;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 frame;  // seconds, sun centre in screen UV
        vec4 layer;  // depth colour, reflection, ripples and glint
    };

    const float horizon = 0.39;
    const vec2 aspect = vec2(1.6, 1.0);

    // Independent travelling waves. Fade each wave as its crests approach
    // the width of a pixel so the horizon stays still instead of flickering.
    vec2 wave(vec2 p, vec2 k, float speed) {
        float phase = dot(p, k) + frame.x * speed;
        float keep = 1.0 - smoothstep(0.55, 2.5, fwidth(phase));
        return normalize(k) * cos(phase) * keep;
    }
    vec2 slopes(vec2 p) {
        p += 0.045 * sin(p.yx * vec2(6.7, 4.1) + frame.x * 0.71);
        vec2 a = wave(p, vec2(4, 17), 1.7)
               + wave(p, vec2(-13, 9), -1.32)
               + wave(p, vec2(15, 25), 2.23) * 0.72;
        p += a * 0.012;
        vec2 b = wave(p, vec2(-29, 47), 2.85)
               + wave(p, vec2(43, 26), -3.1)
               + wave(p, vec2(33, 71), 3.75)
               + wave(p, vec2(-66, 91), -4.15) * 0.65;
        return a * 0.32 + b * 0.22;
    }

    // Focus sunlight into thin moving seams between neighbouring patches.
    vec2 seed(vec2 p) {
        vec3 a = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
        a += dot(a, a.yzx + 33.33);
        return fract((a.xx + a.yz) * a.zy);
    }
    float caustics(vec2 p) {
        p += 0.24 * sin(2.4 * p.yx + frame.x * vec2(0.55, -0.61));
        vec2 cell = floor(p);
        vec2 f = fract(p);
        float first = 5.0, second = 5.0;
        for (int j = -1; j <= 1; j++) {
            for (int i = -1; i <= 1; i++) {
                vec2 offset = vec2(i, j);
                vec2 centre = 0.5 + 0.38 * sin(seed(cell + offset) * 6.283 + frame.x * 0.82);
                vec2 d = offset + centre - f;
                float r = dot(d, d);
                second = min(second, max(r, first));
                first = min(first, r);
            }
        }
        float edge = sqrt(second) - sqrt(first);
        return 0.48 * exp(-edge * 9.0) + 0.52 * exp(-edge * 42.0);
    }

    vec3 coast(vec2 p) {
        // Stop just inside the skyline painting, before the sand texture.
        vec3 sky = texture(cove, vec2(p.x, clamp(0.481 + p.y - horizon, 0.002, 0.481))).rgb;
        float radius = length((p - frame.yz) * aspect);
        float glow = 0.53 * exp(-radius * 10.0) + 0.55 * exp(-radius * 28.0);
        sky += glow * vec3(1.0, 0.76, 0.38);
        return mix(sky, vec3(1.0, 1.0, 0.93), 1.0 - smoothstep(0.027, 0.029, radius));
    }

    // Use the same point on the hull as the pivot for the boat and its mirror image.
    vec4 boat(vec2 delta) {
        vec2 p = delta * aspect / 0.225;
        p.x += p.y * sin(frame.x * 1.55) * 0.032;
        p += vec2(0.5, 0.971);
        if (min(p.x, p.y) < 0.0 || max(p.x, p.y) > 1.0) return vec4(0.0);
        return texture(sail, p);
    }

    // A small shoal sits above the sand. Its shadow moves on the bottom,
    // but the fish themselves are only seen through the top layer of water.
    float shoal(vec2 p) {
        float mask = 0.0;
        for (int i = 0; i < 6; i++) {
            float k = float(i);
            float phase = frame.x * 0.21 + 0.22 * k;
            vec2 centre = vec2(0.48 + 0.23 * sin(phase), 0.75 + 0.065 * sin(phase * 2.0 + k * 2.2));
            vec2 d = (p - centre) * aspect;
            if (abs(d.x) + abs(d.y) > 0.051) continue;
            vec2 dir = normalize(vec2(0.37 * cos(phase), 0.13 * cos(phase * 2.0 + k * 2.2)));
            vec2 q = vec2(dot(d, dir), dot(d, vec2(-dir.y, dir.x))) * (49.0 + mod(k, 3.0) * 6.0);
            q.y += 0.15 * sin(frame.x * 7.5 + 2.0 * q.x + k) * max(0.0, -q.x);
            float shape = length(q * vec2(1.0, 3.0));
            float tail = max(abs(q.x + 1.07) * 3.0, abs(q.y) * 3.4 + (q.x + 1.36) * 1.5);
            mask = max(mask, 1.0 - smoothstep(0.82, 1.1, min(shape, tail)));
        }
        return mask;
    }

    void main() {
        float time = frame.x;
        bool depth_on = layer.x > 0.5;
        bool mirror_on = layer.y > 0.5;
        bool ripples_on = layer.z > 0.5;
        float y = uv.y - horizon;
        float near_bank = max(0.0, y) / (1.0 - horizon);
        vec2 anchor = vec2(0.64 + 0.045 * sin(time * 0.17), 0.498 + 0.0025 * sin(time * 2.1));
        vec2 hull = uv - anchor;

        // Perspective compresses the ripples toward the horizon. Derivatives
        // are evaluated before branching between sky and sea.
        vec2 plane = vec2((uv.x - 0.5) * 1.6, 0.93) / (max(y, 0.0) + 0.18);
        vec2 tilt = ripples_on ? slopes(plane) : vec2(0.0);
        vec3 col;
        if (y <= 0.0) {
            col = coast(uv);
        } else {
            // 1. Look through the water. Displace the reef, then attenuate
            // each channel along a longer path as the sand shelf drops away.
            float shelf = near_bank + 0.07 * sin(uv.x * 7.0 + 1.8) + 0.028 * cos(uv.x * 17.0);
            float depth = 0.24 + 6.0 * pow(clamp(1.05 - shelf, 0.0, 1.0), 2.3);
            vec2 floor_uv = vec2(uv.x, near_bank) + tilt * vec2(0.008, 0.013) * min(depth, 1.5);
            vec3 sand = texture(cove, vec2(floor_uv.x, 0.506 + 0.493 * clamp(floor_uv.y, 0.0, 1.0))).rgb;
            float view_cos = clamp(y * 1.34 + tilt.y * 0.13, 0.0, 1.0);
            float distance_in_water = depth / (0.53 + 0.47 * view_cos);
            if (ripples_on && near_bank > 0.22) {
                vec2 bed = floor_uv * vec2(15.0, 9.0);
                float focus = caustics(bed) * smoothstep(0.22, 0.62, near_bank);
                sand *= 0.96 + focus * (0.50 + 0.26 * sin(bed.x * 2.0 + bed.y + time));
            }
            if (depth_on) {
                vec3 transmission = exp(-vec3(1.67, 0.73, 0.52) * distance_in_water);
                vec3 water = mix(vec3(0.045, 0.78, 0.89), vec3(0.012, 0.24, 0.47),
                                 smoothstep(0.1, 6.9, distance_in_water));
                col = mix(water, sand, transmission);
            } else {
                col = mix(sand, vec3(0.08, 0.42, 0.85), 0.63);
            }

            if (near_bank > 0.58 && near_bank < 0.91) {
                col *= 1.0 - 0.26 * shoal(floor_uv - vec2(0.012, 0.021));
                float fish = shoal(floor_uv);
                col = mix(col, vec3(0.012, 0.21, 0.25), 0.83 * fish);
            }

            // 2. Mirror the coast at the horizon, and the sails at the hull.
            // Fresnel raises the reflected share at shallow viewing angles.
            vec2 bend = tilt * vec2(0.038, 0.098) * smoothstep(0.0, 0.15, y);
            if (mirror_on) {
                float fresnel = 0.025 + 0.975 * pow(1.0 - view_cos, 5.0);
                vec2 reflected = vec2(uv.x, horizon - y) + bend;
                vec3 sky = coast(reflected) * vec3(0.78, 0.91, 1.0);
                col = mix(col, sky, fresnel * 0.88);
                if (hull.y > 0.0) {
                    vec2 offset = bend * smoothstep(0.0, 0.13, hull.y);
                    vec4 image = boat(vec2(hull.x, -hull.y * 1.15) + offset);
                    float fade = 1.0 - smoothstep(0.03, 0.21, hull.y);
                    col = mix(col, image.rgb, image.a * fade * 0.76);
                }
            }

            // 3. A narrow lobe of direct sunlight on facets facing the sun.
            // The same slopes control the sand, the reflection and the glitter.
            if (ripples_on) {
                vec2 error = (vec2(uv.x, horizon - y) - frame.yz) * aspect;
                error += tilt * vec2(0.19, 0.34);
                float glint = exp(-dot(error, error) * 920.0);
                col += vec3(1.0, 0.89, 0.60) * glint * 1.9;
                col += vec3(0.32, 0.18, 0.07) * exp(-dot(error, error) * 62.0);
            }
            vec2 contact = hull / vec2(0.063, 0.008);
            col *= 1.0 - 0.57 * exp(-dot(contact, contact));
        }
        vec4 canvas = boat(hull);
        color = vec4(mix(col, canvas.rgb, canvas.a), 1.0);
    }
    """);

struct Numbers { frame: float4, layer: float4 }
var effect = gfx::Pipeline { 0 };
var atlas = gfx::Texture { 0 };
var boat_tex = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var coast_ready = false;
var boat_ready = false;

fn flag(name: const u8[:]) -> f32 {
    return if toggle(name) { 1.0 } else { 0.0 };
}

export "water-shading" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if effect.id == 0 {
        effect = screen_shader(LAGOON);
        atlas = gfx::texture2d(1536, 1024);
        boat_tex = gfx::texture2d(384, 384);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
    }
    if !coast_ready { coast_ready = gpu_upload_art(atlas.id, "bg/limestone-cove.webp"); }
    if !boat_ready { boat_ready = gpu_upload_art(boat_tex.id, "sprites/lateen.svg"); }
    if !coast_ready || !boat_ready { return; }

    let sun_x = if hover { clamp(px / W, 0.39, 0.85) } else { 0.52 + 0.035 * sin(time * 0.16) };
    let sun_y = if hover { clamp(py / H, 0.04, 0.19) } else { 0.135 };
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, atlas, linear);
    gfx::bind_texture(gfx::FRAGMENT, 1, boat_tex, linear);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { time as f32, sun_x as f32, sun_y as f32, 0.0 },
        float4 { flag("depth"), flag("mirror"), flag("ripples"), 0.0 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
