namespace sense_of_speed_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// The same road at the same speed, drawn five ways. The speed number never changes. What changes
// is everything around it: a wider field of view, a camera dragged back, streaks at the edge of the
// screen, a little shake, and blur in the periphery when boosting. Move the slider to add one more
// layer at a time. A boost pulse (hold the pointer on the picture to keep it) pushes each one harder.

let SPEED = 70.0;        // road units per second: the same for every layer

let ROAD = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 knobs;   // time, layers added, boost (0 to 1), distance along the road
    };

    float hash11(float n) { return fract(sin(n * 127.1) * 43758.5453); }
    float noise1(float x) {
        float i = floor(x);
        float f = fract(x);
        return mix(hash11(i), hash11(i + 1.0), f * f * (3.0 - 2.0 * f));
    }

    // A repeating bar along a distance. Far away, where a bar is thinner than a pixel,
    // it fades to its average brightness instead of flickering.
    float bars(float x, float period, float duty, float width) {
        float f = x / period;
        float w = max(width / period, 0.0005);
        float r = fract(f);
        float bar = smoothstep(0.0, w, r) * (1.0 - smoothstep(duty, duty + w, r));
        return mix(bar, duty, smoothstep(0.3, 0.7, w));
    }
    // One line at c, half a width wide, with a soft edge one pixel wide.
    float line_at(float x, float c, float half_width, float width) {
        float w = max(width, 0.0001);
        return 1.0 - smoothstep(half_width - w, half_width + w, abs(x - c));
    }

    // Camera settings for this frame, shared by every sample.
    float focal;       // how far the screen is from the eye: small means a wide view
    float eye_height;
    float tilt;        // looking down a little
    float sway;        // sideways drift of the whole car and camera
    float road_z;      // how far along the road the camera is

    // The road is a long box: floor, ceiling, two walls. Each ray is intersected with the four
    // planes, and the nearest hit decides what colour it sees. There is no mesh.
    vec3 tunnel(vec2 p, vec2 shake) {
        vec3 d = normalize(vec3(p.x + shake.x, p.y + shake.y, focal));
        float ct = cos(tilt);
        float st = sin(tilt);
        d = vec3(d.x, d.y * ct - d.z * st, d.y * st + d.z * ct);
        float half_w = 3.2;
        float roof = 4.6;
        float tx = 1.0e4;
        if (abs(d.x) > 1.0e-4) tx = (d.x > 0.0 ? half_w - sway : -half_w - sway) / d.x;
        float ty = 1.0e4;
        if (abs(d.y) > 1.0e-4) ty = d.y < 0.0 ? -eye_height / d.y : (roof - eye_height) / d.y;
        float t = min(tx, ty);
        vec3 hit = vec3(sway + t * d.x, eye_height + t * d.y, road_z + t * d.z);
        // How much each coordinate changes across one pixel. Measured here, before the
        // branches, because the graphics card needs every pixel to run the same code to do it.
        vec3 fw = fwidth(hit);
        vec3 col;
        if (ty < tx && d.y < 0.0) {
            // Floor: asphalt, two solid edge lines and dashed lane lines.
            col = vec3(0.075, 0.085, 0.13) + 0.02 * noise1(hit.z * 0.5);
            float edge = max(line_at(hit.x, -2.6, 0.07, fw.x), line_at(hit.x, 2.6, 0.07, fw.x));
            float lane = max(line_at(hit.x, -0.87, 0.05, fw.x), line_at(hit.x, 0.87, 0.05, fw.x)) * bars(hit.z, 6.0, 0.45, fw.z);
            col = mix(col, vec3(0.85, 0.88, 0.95), max(edge, lane));
            // The ceiling lamps shine back off the floor.
            float shine = max(line_at(hit.x, -1.1, 0.22, fw.x), line_at(hit.x, 1.1, 0.22, fw.x)) * bars(hit.z, 8.0, 0.5, fw.z);
            col += vec3(0.5, 0.42, 0.28) * 0.18 * shine;
            // Dark bands where the ribs of the roof throw a shadow.
            col *= 1.0 - 0.35 * bars(hit.z + 0.5, 16.0, 0.12, fw.z);
        } else if (ty < tx) {
            // Ceiling: dark, with two rows of lamps and a row of small lights between.
            col = vec3(0.03, 0.035, 0.07);
            float lamp = max(line_at(hit.x, -1.1, 0.2, fw.x), line_at(hit.x, 1.1, 0.2, fw.x)) * bars(hit.z, 8.0, 0.5, fw.z);
            col = mix(col, vec3(1.0, 0.88, 0.62), lamp);
            col += vec3(0.2, 0.45, 0.9) * line_at(hit.x, 0.0, 0.05, fw.x) * bars(hit.z, 2.0, 0.5, fw.z) * 0.8;
        } else {
            // Wall: panels with seams, a glowing strip whose colour changes every few seconds
            // of road, and a heavier rib every 16 units.
            float side = d.x > 0.0 ? 1.0 : -1.0;
            float section = floor(hit.z / 48.0);
            vec3 strip_col = mod(section, 2.0) < 1.0 ? vec3(0.1, 0.8, 1.0) : vec3(1.0, 0.25, 0.7);
            float panel = floor(hit.z / 4.0);
            col = vec3(0.13, 0.15, 0.27) * (0.7 + 0.3 * hash11(panel + side * 17.0));
            col *= 0.5 + 0.5 * smoothstep(0.0, 2.5, hit.y);
            col *= 1.0 - 0.7 * bars(hit.z, 4.0, 0.04, fw.z);
            float glow = line_at(hit.y, 2.55, 0.11, fw.y);
            col = mix(col, strip_col * 1.4, glow);
            col += strip_col * 0.16 * exp(-abs(hit.y - 2.55) * 2.2);
            col = mix(col, vec3(1.0, 0.6, 0.2), 0.7 * line_at(hit.y, 0.55, 0.04, fw.y) * bars(hit.z, 4.0, 0.6, fw.z));
            float rib = bars(hit.z + 0.5, 16.0, 0.1, fw.z);
            col = mix(col, vec3(0.02, 0.025, 0.05), rib * 0.8);
        }
        // Distance fog, and a warm light where the road ends.
        float fog = exp(-t * 0.04);
        vec3 haze = vec3(0.02, 0.02, 0.07);
        col = mix(haze, col, fog);
        vec2 end = vec2(0.0, focal * tan(tilt));
        col += vec3(1.0, 0.6, 0.3) * 0.6 * exp(-dot(p - end, p - end) * 45.0);
        return col;
    }

    // The car seen from behind, drawn in its own units (metres across the road, metres up).
    // `px` is the size of one screen pixel in those units, for smooth edges.
    float rbox(vec2 p, vec2 c, vec2 h, float r) {
        vec2 q = abs(p - c) - h + r;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    }
    vec4 car(vec2 p, float px, float boost) {
        vec3 col = vec3(0.0);
        float a = 0.0;
        // Soft shadow on the road under the car.
        float shade = 1.0 - smoothstep(0.0, 1.0, length((p - vec2(0.0, 0.0)) / vec2(1.25, 0.28)));
        col = vec3(0.0);
        a = shade * 0.55;
        // Body, cabin, wheels.
        float body = 1.0 - smoothstep(-px, px, rbox(p, vec2(0.0, 0.58), vec2(0.98, 0.34), 0.16));
        float cabin = 1.0 - smoothstep(-px, px, rbox(p, vec2(0.0, 1.07), vec2(0.66, 0.26), 0.14));
        float wheels = 1.0 - smoothstep(-px, px, min(rbox(p, vec2(-0.86, 0.3), vec2(0.17, 0.3), 0.05), rbox(p, vec2(0.86, 0.3), vec2(0.17, 0.3), 0.05)));
        vec3 paint = mix(vec3(0.20, 0.16, 0.55), vec3(0.45, 0.25, 0.85), clamp((p.y - 0.25) * 1.2, 0.0, 1.0));
        vec3 glass = mix(vec3(0.05, 0.09, 0.2), vec3(0.2, 0.35, 0.6), clamp(p.y - 0.9, 0.0, 1.0));
        col = mix(col, vec3(0.03), wheels);
        a = max(a, wheels);
        col = mix(col, paint, body);
        a = max(a, body);
        col = mix(col, glass * 0.9 + paint * 0.2, cabin);
        a = max(a, cabin);
        // A stripe and a spoiler.
        float stripe = (1.0 - smoothstep(-px, px, abs(p.x) - 0.12)) * body;
        col = mix(col, vec3(1.0, 0.8, 0.3), stripe * 0.9);
        float wing = 1.0 - smoothstep(-px, px, rbox(p, vec2(0.0, 0.96), vec2(0.9, 0.05), 0.02));
        col = mix(col, vec3(0.08, 0.07, 0.16), wing * (1.0 - cabin * 0.0));
        a = max(a, wing);
        // Tail lights, brighter and longer when boosting.
        float tl = 1.0 - smoothstep(-px, px, min(rbox(p, vec2(-0.62, 0.66), vec2(0.28, 0.06), 0.03), rbox(p, vec2(0.62, 0.66), vec2(0.28, 0.06), 0.03)));
        col = mix(col, vec3(1.0, 0.2, 0.25) * (1.2 + boost), tl);
        // Light spilling onto the road behind them.
        float spill = exp(-length((p - vec2(sign(p.x) * 0.62, 0.66)) * vec2(1.4, 1.8)) * 3.0);
        col += vec3(1.0, 0.15, 0.2) * spill * (0.25 + 0.5 * boost) * (1.0 - body);
        a = max(a, spill * 0.5 * (0.5 + boost));
        return vec4(col, clamp(a, 0.0, 1.0));
    }

    void main() {
        float time = knobs.x;
        float layers = knobs.y;
        float boost = knobs.z;
        road_z = knobs.w;
        // The screen, with (0, 0) in the middle and the shorter side running -0.5 to 0.5.
        vec2 p = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);

        // Layer 1: a wider field of view. Layer 2: the camera moves back and up, and drags further back when boosting.
        float fov = radians(46.0);
        float behind = 4.0;
        eye_height = 1.5;
        tilt = 0.0;
        if (layers > 0.5) fov = radians(78.0 + 14.0 * boost);
        if (layers > 1.5) {
            behind = 5.6 + 2.0 * boost;
            eye_height = 2.0;
            tilt = 0.1;
        }
        focal = 0.5 / tan(fov * 0.5);
        sway = 0.9 * sin(time * 0.8);

        // Layer 4: shake, stronger when boosting.
        vec2 shake = vec2(0.0);
        if (layers > 3.5) {
            float amount = 0.004 + 0.012 * boost;
            shake = (vec2(noise1(time * 26.0), noise1(time * 31.0 + 9.0)) - 0.5) * 2.0 * amount;
        }

        // Layer 5: blur the edges toward the middle, only when boosting. The tunnel is drawn
        // several times, each a bit closer to the centre, and the results are averaged.
        float r = length(p / vec2(0.8, 0.5));
        vec3 col = vec3(0.0);
        if (layers > 4.5 && boost > 0.01) {
            float reach = 0.13 * boost * smoothstep(0.25, 0.95, r);
            for (int i = 0; i < 10; i++) {
                float k = float(i) / 9.0;
                col += tunnel(p * (1.0 - reach * k), shake);
            }
            col /= 10.0;
        } else {
            col = tunnel(p, shake);
        }

        // Layer 3: streaks that fly out from the middle, only near the edges.
        if (layers > 2.5) {
            float cells = 140.0;
            float ang = atan(p.y, p.x) / 6.2831853 + 0.5;
            float cell = floor(ang * cells);
            float across = (fract(ang * cells) - 0.5) / cells * 6.2831853 * r * 0.5;
            float h1 = hash11(cell * 1.7 + 3.0);
            float h2 = hash11(cell * 2.9 + 11.0);
            float head = fract(h1 + time * (0.8 + h2) * (0.7 + 0.8 * boost));
            float pos = 0.35 + head * 1.2;
            float length_ = 0.18 + 0.35 * h2 + 0.3 * boost;
            float along = (r - (pos - length_)) / length_;
            float body = smoothstep(0.0, 0.2, along) * (1.0 - smoothstep(0.85, 1.0, along)) * along;
            float thin = 1.0 - smoothstep(0.0, 0.008 + 0.008 * r, abs(across));
            float amount = (0.35 + 0.65 * boost) * smoothstep(0.5, 0.95, r) * step(0.55, h2);
            col += vec3(0.75, 0.9, 1.0) * body * thin * amount * 1.6;
        }

        // The car sits a fixed distance ahead of the camera. Its size on screen follows from that.
        float scale = focal / behind;
        float ground = focal * tan(atan(-eye_height / behind) + tilt);
        vec2 lp = vec2(p.x / scale - 0.35 * sin(time * 0.8 + 1.0), (p.y - ground) / scale);
        vec4 c = car(lp, 1.2 / (scale * 640.0), boost);
        col = mix(col, c.rgb, c.a);

        // A darker edge to the picture, a little more when boosting.
        col *= 1.0 - (0.35 + 0.25 * boost * step(0.5, layers)) * smoothstep(0.55, 1.35, r);
        col = pow(col, vec3(0.92));
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { knobs: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

// A boost that rises quickly and falls away, once every six seconds.
fn boost_at(time: f64) -> f64 {
    let t = time % 6.0;
    return smoothstep(1.8, 2.3, t) * (1 - smoothstep(4.2, 5.2, t));
}

export "sense-of-speed" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(ROAD);
        built = true;
    }
    let layers = floor(number_control("layers", 5) + 0.5);
    let boost = if hover { 1.0 } else { boost_at(time) };
    // The road scrolls at one speed whatever the layers. The distance wraps cleanly.
    let road = (time * SPEED) % 1536.0;
    fill_screen(effect, Numbers {
        float4 { time as f32, layers as f32, boost as f32, road as f32 },
    });

    label("240 km/h", 4, 90.5, "#f3f4ff", 4.5);
    if layers == 1 { label("+ wider view", 156, 90.5, "#ffd447", 4.5, 2); }
    if layers == 2 { label("+ camera back", 156, 90.5, "#ffd447", 4.5, 2); }
    if layers == 3 { label("+ edge streaks", 156, 90.5, "#ffd447", 4.5, 2); }
    if layers == 4 { label("+ shake", 156, 90.5, "#ffd447", 4.5, 2); }
    if layers == 5 { label("+ edge blur", 156, 90.5, "#ffd447", 4.5, 2); }
}
