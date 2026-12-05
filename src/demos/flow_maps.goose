namespace flow_maps_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Moving water without simulating it. A flow map says which way the water goes at every
// spot. Each pixel reads the ripple pattern from a place a little upstream, and that place
// slides further back as time passes. When the slide has gone too far the pattern snaps back
// to the start, which would show as a pop. So two copies run half a cycle apart and fade
// into each other: one is at full strength exactly when the other snaps back.
// All of it is one fragment shader: the graphics card runs main() below once per pixel.

let RIVER = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 opts;   // time, two phases on, show arrows on
    };

    const float CYCLE = 1.7;   // seconds for one copy to slide from start to snap-back
    const float SLIDE = 0.3;   // how far the pattern is dragged during one cycle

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

    // ---- the river and its flow map ----
    // Position on the screen with x running 0 to 1.6 and y 0 to 1.
    float centre(float x) { return 0.5 + 0.14 * sin(x * 3.6 + 0.4); }
    float centre_slope(float x) { return 0.14 * 3.6 * cos(x * 3.6 + 0.4); }
    float half_width(float x) { return 0.24 + 0.05 * sin(x * 2.3 + 1.0); }

    const vec3 ROCK[3] = vec3[3](vec3(0.55, 0.0, 0.07), vec3(1.12, 0.0, 0.055), vec3(0.15, 0.0, 0.045));
    const float ROCK_SHIFT[3] = float[3](0.03, -0.09, 0.07);

    vec2 rock_centre(int i) {
        return vec2(ROCK[i].x, centre(ROCK[i].x) + ROCK_SHIFT[i]);
    }

    // How much of this spot is water: 1 inside the river, 0 on the bank.
    float water(vec2 p) {
        float d = abs(p.y - centre(p.x));
        return 1.0 - smoothstep(half_width(p.x) - 0.02, half_width(p.x), d);
    }

    // The flow map: the direction and speed of the water at a spot. Here it is worked out
    // from a formula, but in a game it is a small texture painted by hand or baked from a
    // simulation: red is the x direction and green the y direction.
    vec2 flow(vec2 p) {
        vec2 e = normalize(vec2(1.0, centre_slope(p.x)));
        vec2 n = vec2(-e.y, e.x);
        float across = (p.y - centre(p.x)) / half_width(p.x);
        float speed = 0.3 + 0.7 * clamp(1.0 - across * across, 0.0, 1.0);
        vec2 v = e;
        // Water goes round each rock: the textbook flow past a cylinder.
        for (int i = 0; i < 3; i++) {
            vec2 d = p - rock_centre(i);
            float r = ROCK[i].z;
            float rho2 = max(dot(d, d), r * r);
            float x = dot(d, e);
            float y = dot(d, n);
            float q = r * r / (rho2 * rho2);
            v += -q * (x * x - y * y) * e - 2.0 * q * x * y * n;
        }
        if (length(v) > 1.4) v = normalize(v) * 1.4;
        return v * speed * water(p);
    }

    // ---- the ripple pattern ----
    // Thin bright ridges, two sizes. Think of this as the water's normal map.
    float ridge(vec2 p) { return 1.0 - abs(2.0 * noise(p) - 1.0); }
    float ripples(vec2 p) {
        float a = ridge(p * 9.0);
        float b = ridge(p * 19.0 + 7.3);
        return pow(0.6 * a + 0.4 * b, 3.0);
    }
    // Ripples and their slope, so the surface can be lit.
    vec3 ripple_height(vec2 p) {
        float e = 0.004;
        float h = ripples(p);
        return vec3(h, (ripples(p + vec2(e, 0.0)) - h) / e, (ripples(p + vec2(0.0, e)) - h) / e);
    }

    // The ripples at this pixel, pulled back along the flow by one copy's phase (0 to 1).
    vec3 copy_at(vec2 p, vec2 f, float phase) {
        return ripple_height(p - f * phase * SLIDE);
    }

    // ---- an arrow for the flow map view ----
    float segment(vec2 p, vec2 a, vec2 b) {
        vec2 pa = p - a;
        vec2 ba = b - a;
        float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
        return length(pa - ba * h);
    }
    float arrow(vec2 p, vec2 cell_centre, float cell) {
        vec2 f = flow(cell_centre);
        float speed = length(f);
        if (speed < 0.05) return 0.0;
        vec2 dir = f / speed;
        vec2 side = vec2(-dir.y, dir.x);
        vec2 l = p - cell_centre;
        vec2 q = vec2(dot(l, dir), dot(l, side));
        float len = cell * (0.18 + 0.28 * min(speed, 1.2));
        float d = segment(q, vec2(-len, 0.0), vec2(len, 0.0));
        d = min(d, segment(q, vec2(len, 0.0), vec2(len - 0.022, 0.014)));
        d = min(d, segment(q, vec2(len, 0.0), vec2(len - 0.022, -0.014)));
        return 1.0 - smoothstep(0.002, 0.005, d);
    }

    void main() {
        float time = opts.x;
        vec2 p = vec2(uv.x * 1.6, uv.y);
        float wet = water(p);
        vec2 f = flow(p);

        // Two copies of the pattern, half a cycle apart. Each one fades in from nothing, peaks
        // in the middle of its cycle, and fades out just as it snaps back.
        float t = time / CYCLE;
        float ph0 = fract(t);
        float ph1 = fract(t + 0.5);
        float w0 = 1.0 - abs(1.0 - 2.0 * ph0);
        float w1 = 1.0 - w0;
        vec3 s0 = copy_at(p, f, ph0);
        vec3 s1 = copy_at(p, f, ph1);
        vec3 surface;
        if (opts.y > 0.5) {
            surface = s0 * w0 + s1 * w1;
        } else {
            // One copy only: the pattern slides, then jumps back to where it started.
            surface = s0;
        }

        // Light the water: deep colour, brighter where the ripple is high, and a glint on slopes.
        float h = surface.x;
        vec3 normal = normalize(vec3(-surface.y * 0.03, -surface.z * 0.03, 1.0));
        vec3 sun = normalize(vec3(-0.5, -0.6, 0.65));
        float glint = pow(max(dot(reflect(-sun, normal), vec3(0.0, 0.0, 1.0)), 0.0), 40.0);
        float depth = 1.0 - clamp(abs(p.y - centre(p.x)) / half_width(p.x), 0.0, 1.0);
        vec3 deep = mix(vec3(0.05, 0.2, 0.27), vec3(0.03, 0.14, 0.22), depth);
        vec3 river = mix(deep, vec3(0.3, 0.68, 0.72), h * 0.85);
        river += vec3(0.9, 0.95, 1.0) * glint * 0.6;

        // The bank: grass and sand.
        float grass = noise(p * 14.0) * 0.5 + noise(p * 40.0) * 0.5;
        vec3 land = mix(vec3(0.2, 0.3, 0.12), vec3(0.42, 0.4, 0.22), grass);
        float edge = abs(p.y - centre(p.x)) - half_width(p.x);
        land = mix(vec3(0.58, 0.52, 0.34), land, smoothstep(0.0, 0.05, edge));
        vec3 col = mix(land, river, wet);

        // Rocks with a ring of foam where the water meets them.
        for (int i = 0; i < 3; i++) {
            vec2 d = p - rock_centre(i);
            float r = ROCK[i].z;
            float dist = length(d);
            float foam = (1.0 - smoothstep(r, r + 0.03, dist)) * (0.5 + 0.5 * noise(p * 60.0 + time));
            col = mix(col, vec3(0.85, 0.92, 0.95), foam * 0.55 * wet);
            float body = 1.0 - smoothstep(r - 0.003, r, dist);
            vec3 stone = mix(vec3(0.3, 0.3, 0.32), vec3(0.55, 0.54, 0.52), clamp(0.5 - dot(d, vec2(-0.6, -0.8)) / r * 0.5, 0.0, 1.0));
            col = mix(col, stone * (0.8 + 0.3 * noise(p * 50.0)), body);
        }

        // The flow map view: colour each spot by its direction and draw an arrow on a grid.
        if (opts.z > 0.5) {
            vec3 map = vec3(f * 0.5 + 0.5, 0.5);
            col = mix(col * 0.6, map, 0.4 * max(wet, 0.0));
            float cell = 0.1;
            vec2 c = (floor(p / cell) + 0.5) * cell;
            col = mix(col, vec3(1.0, 0.92, 0.6), arrow(p, c, cell));
        }
        col += (hash(gl_FragCoord.xy + 17.0) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { opts: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "flow-maps" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(RIVER);
        built = true;
    }
    fill_screen(effect, Numbers {
        float4 { time as f32, if toggle("blend") { 1.0 } else { 0.0 }, if toggle("arrows") { 1.0 } else { 0.0 }, 0.0 },
    });
}
