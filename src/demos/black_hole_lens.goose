namespace black_hole_lens_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A black hole as a screen effect. It is not simulated. Every pixel asks "which part of the
// sky am I really looking at?", and the hole answers with a bent view: the closer to the hole,
// the further the view ray is pulled toward it. Pixels near the hole end up reading the sky
// from far on the other side, so the background wraps into a ring and the middle goes dark.
// This is how you build the look. It is the screen-space version, with no real ray tracing.
// All of it is one fragment shader: the graphics card runs main() below once per pixel.

let HOLE = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 frame;   // time, hole x, hole y, ring radius (how strongly it bends)
        vec4 layer;   // bending on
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

    float cloud(vec2 p) {
        float sum = 0.0, part = 0.5;
        for (int k = 0; k < 5; k++) {
            sum += part * noise(p);
            p = mat2(1.6, 1.2, -1.2, 1.6) * p + 7.3;
            part *= 0.5;
        }
        return sum;
    }

    // ---- the sky behind the hole ----
    // Stars: one possible star per grid cell, at three sizes of grid.
    vec3 stars(vec2 q) {
        vec3 sum = vec3(0.0);
        for (int k = 0; k < 3; k++) {
            float scale = 38.0 + 52.0 * float(k) * float(k);
            vec2 g = q * scale;
            vec2 cell = floor(g);
            float h = hash(cell + float(k) * 17.0);
            if (h > 0.82) {
                vec2 at = vec2(hash(cell + 5.1), hash(cell + 9.7)) * 0.7 + 0.15;
                float d = length(fract(g) - at);
                float size = 0.1 + 0.16 * hash(cell + 2.2);
                float glow = smoothstep(size, 0.0, d);
                vec3 tint = mix(vec3(0.7, 0.8, 1.0), vec3(1.0, 0.85, 0.65), hash(cell + 7.3));
                sum += tint * glow * (0.5 + 0.8 * hash(cell + 3.3));
            }
        }
        return sum;
    }

    // A planet is a disc whose brightness follows the surface direction, like the lit pixel art
    // lesson: n dot l, with the light coming from the upper left.
    vec3 planet_light(vec2 d, float radius, vec3 base, vec3 dark) {
        vec2 e = d / radius;
        vec3 n = vec3(e, sqrt(max(1.0 - dot(e, e), 0.0)));
        float lam = max(dot(n, normalize(vec3(-0.6, 0.45, 0.65))), 0.0);
        vec3 col = mix(dark, base, smoothstep(0.0, 0.7, lam));
        // A thin glow of atmosphere at the edge.
        col += vec3(0.25, 0.4, 0.6) * pow(1.0 - n.z, 3.0) * (0.3 + lam);
        return col;
    }

    // Everything the hole can show: nebula, stars, a sun, and two planets on slow loops behind it.
    vec3 sky(vec2 q) {
        float time = frame.x;
        vec3 col = vec3(0.012, 0.014, 0.035);
        // Clouds of gas: noise that is itself pushed around by noise, so it curls.
        vec2 curl = vec2(cloud(q * 2.1 + 3.0), cloud(q * 2.1 + 19.0));
        float gas = cloud(q * 1.7 + 1.6 * curl);
        float dust = cloud(q * 3.4 - 1.2 * curl + 40.0);
        col += vec3(0.42, 0.10, 0.50) * pow(gas, 3.0) * 1.7;
        col += vec3(0.05, 0.34, 0.62) * pow(cloud(q * 1.3 - curl + 9.0), 3.0) * 1.8;
        col += vec3(1.0, 0.45, 0.25) * pow(gas * dust, 3.0) * 5.0;
        col *= 0.45 + 0.9 * smoothstep(0.25, 0.65, dust);
        col += stars(q);
        // A far, bright sun, straight behind the hole's resting place. When the hole is in front
        // of it, the bent view smears it into a ring of light.
        float sun_d = length(q - vec2(0.0, 0.01));
        col += vec3(1.0, 0.86, 0.62) * (smoothstep(0.04, 0.02, sun_d) * 1.4 + 0.004 / (sun_d + 0.03));

        // Small rocky planet, with a rim of atmosphere.
        vec2 pb = vec2(0.36 * cos(time * 0.17 + 2.6), 0.22 * sin(time * 0.17 + 2.6)) + frame.yz * 0.5;
        vec2 db = q - pb;
        float rb = 0.07;
        if (length(db) < rb) {
            float land = smoothstep(0.45, 0.55, noise(db * 38.0 + 4.0));
            vec3 surface = mix(vec3(0.1, 0.3, 0.6), vec3(0.3, 0.5, 0.28), land);
            col = planet_light(db, rb, surface, surface * 0.07);
        }

        // Gas giant with a ring.
        vec2 pa = vec2(0.6 * cos(time * 0.11), 0.2 * sin(time * 0.11 + 0.4)) + frame.yz * 0.5;
        vec2 da = q - pa;
        float ra = 0.12;
        vec2 ring = vec2(da.x, da.y / 0.26) / ra;
        float rr = length(ring);
        bool in_ring = rr > 1.55 && rr < 2.25;
        // The far half of the ring passes behind the planet.
        if (in_ring && (length(da) > ra || da.y < 0.0)) {
            col = mix(col, vec3(0.85, 0.74, 0.55) * (0.6 + 0.4 * sin(rr * 40.0)), 0.8);
        }
        if (length(da) < ra) {
            float band = 0.5 + 0.5 * sin(da.y * 55.0 + 2.0 * noise(da * 18.0));
            vec3 surface = mix(vec3(0.72, 0.38, 0.2), vec3(0.95, 0.82, 0.6), band);
            col = planet_light(da, ra, surface, surface * 0.06);
        }
        return col;
    }

    // The disc is tilted: undo that, so a place in the picture becomes a place on the disc.
    // y is then how far behind the hole it is.
    vec2 untilt(vec2 e) {
        e = mat2(0.985, -0.174, 0.174, 0.985) * e;
        return vec2(e.x, e.y / 0.20);
    }

    // The disc of hot gas that circles the hole, tilted so we see it almost from the side.
    // e is the place in the picture, measured from the hole. Returns light, and how solid it is.
    vec4 disc(vec2 e) {
        vec2 flat_e = untilt(e) / frame.w;
        float r = length(flat_e);
        float body = smoothstep(0.72, 0.90, r) * smoothstep(2.35, 1.2, r);
        if (body <= 0.0) return vec4(0.0);
        // Gas near the hole goes round faster, which winds the streaks up. Two copies, fading in
        // turn, keep them from winding up for ever.
        float a = atan(flat_e.y, flat_e.x);
        float streak = 0.0;
        for (int k = 0; k < 2; k++) {
            float age = fract(frame.x * 0.08 + 0.5 * float(k));
            float turn = a + age * 22.0 / pow(r + 0.2, 1.5);
            vec2 around = vec2(cos(turn), sin(turn));
            float n = noise(around * 2.2 + vec2(r * 9.0, float(k) * 7.0)) * 0.6 + noise(around * 5.0 + vec2(r * 26.0, 3.0)) * 0.4;
            streak += n * (1.0 - abs(2.0 * age - 1.0));
        }
        float heat = smoothstep(2.2, 0.75, r);
        vec3 tint = mix(vec3(1.0, 0.24, 0.05), vec3(1.0, 0.72, 0.36), heat);
        tint = mix(tint, vec3(1.0, 0.95, 0.88), heat * heat * heat);
        // The side that comes towards us looks brighter.
        float beam = 1.0 - 0.45 * flat_e.x / r;
        float shine = body * (0.14 + 1.9 * streak * streak * streak) * beam;
        return vec4(tint * shine * (0.7 + 1.6 * heat), clamp(body * (0.35 + streak), 0.0, 1.0));
    }

    void main() {
        vec2 p = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        vec2 d = p - frame.yz;
        float r = max(length(d), 0.0001);
        float ring_r = frame.w;
        float shadow = ring_r * 0.5;

        vec2 q = p;
        if (layer.x > 0.5) {
            // The bend. A pixel at distance r reads the sky at distance r - E*E / r, where E is
            // the ring radius. Far away that is nearly r: no change. At r = E it is zero: the sky
            // straight behind the hole is smeared round the ring. Closer in the number is
            // negative: the sky from the opposite side shows up, flipped, as a second image.
            q = frame.yz + d / r * (r - ring_r * ring_r / r);
        }
        vec3 col = sky(q);
        // The disc passes behind the hole and in front of it. Only the part behind is bent, and more
        // the further behind it is. Two parts of the disc can end up in one pixel: the one on this
        // side of the hole, and one from the opposite side, seen the wrong way round.
        vec2 side = normalize(untilt(d));
        float pull = layer.x * ring_r * ring_r / (r * r);
        float same = smoothstep(0.0, 0.9, side.y) * pull;
        float across = smoothstep(0.0, 0.9, -side.y) * pull;
        vec4 far_side = across > 1.0 ? disc(d * (1.0 - across)) : vec4(0.0);
        vec4 near_side = same < 1.0 ? disc(d * (1.0 - same)) : vec4(0.0);
        col = col * (1.0 - far_side.a) + far_side.rgb;
        if (side.y > 0.0) col = col * (1.0 - near_side.a) + near_side.rgb;
        if (layer.x > 0.5) {
            // Light is dimmer as it climbs out, and a thin bright line marks the edge.
            col *= mix(0.35, 1.0, smoothstep(shadow, ring_r * 1.2, r));
            col += vec3(1.0, 0.75, 0.45) * 0.9 * exp(-pow((r - shadow * 1.04) / (ring_r * 0.022), 2.0));
        }
        // The hole: nothing comes back from inside it. The edge is smoothed over about a pixel.
        col *= smoothstep(shadow * 0.995, shadow * 1.01, r);
        // The near half of the disc passes in front of the hole.
        if (side.y <= 0.0) col = col * (1.0 - near_side.a) + near_side.rgb;
        // A soft glow, then squash the brightest light so it does not clip.
        col += vec3(1.0, 0.50, 0.22) * 0.10 * exp(-abs(r - ring_r * 0.9) / (ring_r * 0.45));
        col = col * 1.25 / (1.0 + 0.32 * col);
        col += (hash(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { frame: float4, layer: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "black-hole-lens" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(HOLE);
        built = true;
    }
    // The hole drifts about a little, or follows the pointer.
    var hx = 0.08 * sin(time * 0.23);
    var hy = 0.04 * sin(time * 0.31 + 1.0);
    if hover {
        hx = (px - 80) / 100;
        hy = (50 - py) / 100;
    }
    // Strength of the bend is set by the mass. The ring grows with its square root.
    let mass = number_control("mass", 1);
    let ring = 0.3 * sqrt(mass);
    fill_screen(effect, Numbers {
        float4 { time as f32, hx as f32, hy as f32, ring as f32 },
        float4 { if toggle("bend") { 1.0 } else { 0.0 }, 0.0, 0.0, 0.0 },
    });
}
