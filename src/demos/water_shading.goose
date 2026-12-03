namespace water_shading_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A lagoon seen from above and a little to the side. Nothing here is "blue".
// Each water pixel is a mix of three things: the bed seen through the surface,
// the sky reflected in it, and a glint of the sun.
// All of it is one fragment shader: the graphics card runs main() below once per pixel.

let LAGOON = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 frame;   // time, sun x, sun y (in stage pixels)
        vec4 layer;   // depth colour on, reflection on, ripples and glint on
    };

    // The picture is laid out on the old 160 by 100 stage, so every position below is in stage pixels.
    const float F = 84.0;      // focal length in pixels
    const float CP = 0.9553;   // camera pitched down 17 degrees: cos and sin
    const float SP = 0.2955;
    const float EYE = 3.0;     // camera height above the water, in metres
    const float YH = 24.0;     // screen row of the horizon
    const float TAU = 6.2831853;

    // Colours written as 0 to 255.
    vec3 rgb(float r, float g, float b) {
        return vec3(r, g, b) / 255.0;
    }

    // A random number for a grid point, and smooth noise between grid points.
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
    // Soft clouds, and the speckle on sand.
    float cloud(vec2 p) {
        return 0.6 * noise(p * 8.0 + 3.0) + 0.4 * noise(p * 16.0 + 17.0);
    }
    float grain(vec2 p) {
        return 0.55 * noise(p * 1.7) + 0.45 * noise(p * 4.1 + 9.0);
    }

    // ---- the ripples ----
    // Nine waves cross in one tile that repeats every 1.0. Each has a direction and a phase.
    const vec2 WAVE[9] = vec2[9](vec2(3.0, 1.0), vec2(-2.0, 4.0), vec2(5.0, -2.0), vec2(1.0, -5.0), vec2(6.0, 3.0),
                                 vec2(-4.0, -3.0), vec2(7.0, -1.0), vec2(2.0, 6.0), vec2(-6.0, 2.0));
    const float WAVE_A[9] = float[9](1.0, 0.8, 0.6, 0.7, 0.4, 0.55, 0.3, 0.35, 0.4);
    const float WAVE_P[9] = float[9](0.3, 1.7, 2.9, 4.1, 0.9, 5.2, 3.3, 1.1, 2.2);

    // The slope of the surface at a point of the tile. A wave that changes faster than one pixel
    // can show only turns into noise, so it fades out. That keeps the far water calm.
    vec2 tile_slope(vec2 p, vec4 rate) {
        vec2 g = vec2(0.0);
        for (int k = 0; k < 9; k++) {
            vec2 w = WAVE[k];
            float per_pixel = TAU * max(abs(dot(w, rate.xy)), abs(dot(w, rate.zw)));
            float keep = 1.0 - smoothstep(0.3, 1.0, per_pixel);
            g += WAVE_A[k] * cos(TAU * dot(w, p) + WAVE_P[k]) * normalize(w) * keep;
        }
        return g * 0.32;
    }

    // Bright network of sunlight on the bed: lines where several waves cancel out.
    float web(vec2 p) {
        float s = (sin(TAU * (3.0 * p.x + 2.0 * p.y) + 0.4) + sin(TAU * (-2.0 * p.x + 4.0 * p.y) + 1.3)
            + sin(TAU * (5.0 * p.x - p.y) + 2.6) + sin(TAU * (p.x + 5.0 * p.y) + 4.0)) / 4.0;
        float w = clamp(1.0 - abs(s) * 3.5, 0.0, 1.0);
        return w * w;
    }

    // ---- the sky and the far shore ----
    // Used for what you see above the horizon, and again for what the water reflects.
    vec3 far(vec2 s, bool disc) {
        float time = frame.x;
        float sy = clamp(s.y, 0.0, 23.9);
        float sx = clamp(s.x, 0.0, 159.99);
        float h = sy / YH;
        float k = 0.35 * h + 0.65 * h * h;
        vec3 col = mix(rgb(44.0, 110.0, 214.0), rgb(184.0, 224.0, 244.0), k);
        // Clouds.
        float c = cloud(vec2(s.x * 0.009 + time * 0.004, s.y * 0.04 + 0.3));
        float cl = smoothstep(0.46, 0.68, c) * (1.0 - 0.55 * h);
        col = mix(col, rgb(252.0, 250.0, 252.0), cl * 0.85);
        // The sun: a hot disc and a warm glow around it.
        vec2 ds = s - frame.yz;
        float r2 = dot(ds, ds);
        col += rgb(90.0, 60.0, 20.0) / (1.0 + r2 * 0.03);
        if (disc) col = mix(col, rgb(255.0, 250.0, 225.0), 1.0 - smoothstep(9.2, 10.8, r2));
        // Pale hills, then the tree line, then a cliff in front.
        float hill = 14.0 + 3.5 * sin(sx * 0.035 + 2.0) + 2.0 * sin(sx * 0.09);
        if (sy >= hill) {
            col = mix(rgb(112.0, 154.0, 170.0), rgb(152.0, 192.0, 198.0), (sy - hill) / (YH - hill));
        }
        float top = 19.5 - 2.5 * sin(sx * 0.07 + 0.5) - 1.5 * sin(sx * 0.21)
            - 1.6 * (0.7 * noise(vec2(sx * 0.7, 2.0)) + 0.3 * noise(vec2(sx * 1.9, 6.0)));
        if (sy >= top) {
            float t = (sy - top) / (YH - top);
            float gr = grain(vec2(sx, sy) * 2.0);
            col = rgb(mix(52.0, 22.0, t) + 12.0 * gr, mix(122.0, 74.0, t) + 14.0 * gr, mix(88.0, 60.0, t));
        }
        float d = sx < 134.0 ? (134.0 - sx) * 1.5 : sx - 134.0;
        float cliff = d < 18.0 ? 8.5 + 11.0 * (d / 18.0) * (d / 18.0) + 1.6 * hash(vec2(floor(sx * 2.0), 4.0)) : 99.0;
        if (sy >= cliff) {
            if (sy < cliff + 2.0) {
                col = rgb(58.0, 118.0, 70.0);
            } else {
                float streak = 0.88 + 0.2 * hash(vec2(floor(sx * 2.0), 8.0));
                col = rgb(196.0, 166.0, 128.0) * streak * (1.05 - 0.3 * (sy - cliff) / 12.0);
            }
        }
        // Haze where the land meets the horizon.
        return mix(col, rgb(188.0, 226.0, 240.0), smoothstep(20.0, 24.0, sy) * 0.55);
    }

    // ---- the shore and the bed under the water ----
    float shore_x(float y) {
        return 14.0 + (y - 24.0) * 0.35 + 3.0 * sin(y * 0.21);
    }

    // Depth in metres. Zero or less means dry land.
    float depth_base(vec2 s) {
        float q = s.x - shore_x(clamp(s.y, 0.0, 100.0));
        if (q <= 0.0) return q - 0.001;
        vec2 e = (s - vec2(132.0, 72.0)) / vec2(34.0, 26.0);
        float hole = 1.8 * max(0.0, 1.0 - dot(e, e));
        return 0.03 + 5.0 * q / (q + 70.0) + hole;
    }

    // x, y, radius x, radius y, and height of each rock.
    const vec4 ROCK[7] = vec4[7](vec4(74.0, 60.0, 8.0, 5.0), vec4(97.0, 44.0, 6.0, 3.5), vec4(66.0, 89.0, 11.0, 6.0),
                                 vec4(118.0, 86.0, 9.0, 6.0), vec4(148.0, 58.0, 6.0, 4.0), vec4(41.0, 77.0, 5.0, 3.0),
                                 vec4(88.0, 77.0, 4.0, 2.5));
    const float ROCK_H[7] = float[7](0.6, 0.5, 0.9, 1.3, 0.9, 0.4, 0.4);
    // centre x, centre y, swing x, swing y; then speed, phase, size.
    const vec4 FISH_A[4] = vec4[4](vec4(66.0, 50.0, 16.0, 4.0), vec4(71.0, 54.0, 16.0, 4.0),
                                   vec4(92.0, 68.0, 18.0, 6.0), vec4(46.0, 88.0, 12.0, 3.0));
    const vec3 FISH_B[4] = vec3[4](vec3(0.50, 0.0, 1.0), vec3(0.50, 0.45, 0.8), vec3(0.35, 2.0, 1.2), vec3(0.40, 4.0, 0.9));

    // Sand, rocks, a chest and fish shadows, in their own colours. Also gives the depth there.
    void bed(vec2 s, out vec3 col, out float depth) {
        float time = frame.x;
        float d = max(0.03, depth_base(s));
        float gr = grain(s);
        col = rgb(214.0, 192.0, 140.0) * (0.8 + 0.4 * gr);
        // Light focused by the ripples dances on the bed, fading with depth.
        float wt = clamp(1.0 - d / 2.4, 0.0, 1.0);
        float caus = web(s * vec2(0.03, 0.05) + vec2(time * 0.02, -time * 0.015))
            * web(s * vec2(0.047, 0.07) + vec2(-time * 0.017, time * 0.02));
        col *= 1.0 + 3.2 * caus * wt;
        // Rocks: a soft shadow around each one, then the rock itself. They are shallower on top.
        for (int i = 0; i < 7; i++) {
            vec2 e = (s - ROCK[i].xy) / ROCK[i].zw;
            float q2 = dot(e, e);
            if (q2 < 1.7) {
                col *= 1.0 - 0.3 * (1.7 - q2);
                float shade = clamp(0.72 + 0.28 * e.x - 0.38 * e.y, 0.35, 1.2) * (0.7 + 0.6 * gr);
                float inside = clamp((1.0 - sqrt(q2)) * min(ROCK[i].z, ROCK[i].w) * 4.0, 0.0, 1.0);
                col = mix(col, rgb(104.0, 96.0, 88.0) * shade, inside);
                if (q2 < 1.0) d = max(0.03, d - sqrt(1.0 - q2) * ROCK_H[i]);
            }
        }
        // A sunken chest.
        vec2 c = s - vec2(40.0, 68.0);
        if (c.x > -7.0 && c.x < 7.0 && c.y > -4.0 && c.y < 3.0) {
            float plank = mod(c.x + 7.0, 3.0) < 0.8 ? 0.78 : 1.0;
            float wood = (c.y < -1.0 ? 1.15 : 0.9) * plank;
            bool band = abs(c.x) < 1.0 || abs(abs(c.x) - 5.0) < 0.5;
            col = band ? rgb(232.0, 186.0, 64.0) : rgb(128.0, 80.0, 40.0) * wood;
            d = max(0.03, d - 0.3);
        } else if (c.x > -8.0 && c.x < 9.0 && c.y > -5.0 && c.y < 5.0) {
            col *= 0.78;
        }
        // Fish shadows swim over the sand.
        for (int i = 0; i < 4; i++) {
            float a = time * FISH_B[i].x + FISH_B[i].y;
            vec2 pos = FISH_A[i].xy + FISH_A[i].zw * vec2(sin(a), cos(a * 0.7));
            float dir = cos(a) >= 0.0 ? 1.0 : -1.0;
            float z = FISH_B[i].z;
            vec2 body = (s - pos) / (vec2(4.4, 1.6) * z);
            vec2 tail = (s - (pos + vec2(-dir * 5.0 * z, sin(time * 9.0 + FISH_B[i].y) * 0.8))) / (vec2(2.0, 1.3) * z);
            float e = min(dot(body, body), dot(tail, tail));
            col *= 1.0 - 0.55 * clamp((1.0 - e) * 3.0, 0.0, 1.0);
        }
        depth = d;
    }

    // x, y, radius of the trees on the dry sand.
    const vec3 TREE[3] = vec3[3](vec3(8.0, 38.0, 8.0), vec3(17.0, 64.0, 9.0), vec3(7.0, 88.0, 8.0));

    // Dry sand, grass and a few trees on the left.
    vec3 land(vec2 s) {
        float q = s.x - shore_x(clamp(s.y, 0.0, 100.0));
        float gr = grain(s);
        vec3 col = rgb(228.0, 208.0, 152.0) * (0.86 + 0.28 * gr);
        // Wet sand along the water's edge.
        float wet = smoothstep(-4.0, 0.0, q) * 0.3;
        col *= vec3(1.0 - wet * 1.2, 1.0 - wet * 1.3, 1.0 - wet * 1.3);
        float low = cloud(s * 0.02);
        float grass = 1.0 - smoothstep(-0.3, 0.3, q + 18.0 + 12.0 * low);
        col = mix(col, rgb(92.0, 146.0, 66.0) + vec3(30.0, 26.0, 12.0) * gr / 255.0, grass);
        for (int i = 0; i < 3; i++) {
            vec2 e = (s - TREE[i].xy) / vec2(TREE[i].z, TREE[i].z * 0.9);
            vec2 sh = (s - TREE[i].xy - vec2(-4.0, TREE[i].z * 0.8)) / vec2(TREE[i].z, TREE[i].z * 0.5);
            // The shadow goes on first, then the crown over it.
            if (dot(sh, sh) < 1.0) col *= 0.7;
            float lit = clamp(0.8 + 0.4 * e.x - 0.45 * e.y, 0.5, 1.3) * (0.7 + 0.6 * gr);
            float inside = clamp((1.0 - length(e)) * TREE[i].z * 4.0, 0.0, 1.0);
            col = mix(col, rgb(40.0, 110.0, 62.0) * lit, inside);
        }
        return col;
    }

    void main() {
        float time = frame.x;
        bool depth_on = layer.x > 0.5;
        bool mirror_on = layer.y > 0.5;
        bool ripples_on = layer.z > 0.5;
        vec2 s = uv * vec2(160.0, 100.0);

        // The view ray through this pixel, tilted down by the camera pitch.
        float dyc = (50.0 - s.y) / F;
        float dx = (s.x - 80.0) / F;
        float dy = dyc * CP - SP;
        float dz = dyc * SP + CP;
        vec3 v = normalize(vec3(dx, dy, dz));

        // Where the ray meets the water, in metres. Squash the far distance so the ripples do not
        // shrink to noise. Two ripple layers read the tile, moving in different directions.
        float t = min(EYE / max(-dy, 0.0006), 300.0);
        vec2 wp = vec2(dx, dz) * t;
        if (wp.y > 14.0) wp *= (14.0 + (wp.y - 14.0) * 0.25) / wp.y;
        vec2 p1 = wp * 0.45 + vec2(time * 0.05, time * 0.02);
        vec2 p2 = vec2(wp.x * 0.8 + wp.y * 0.6, wp.y * 0.8 - wp.x * 0.6) * 0.2 + vec2(-time * 0.02, time * 0.015);
        // How fast each moves across the screen. This needs every pixel, so it comes before any return.
        vec4 rate1 = vec4(dFdx(p1), dFdy(p1));
        vec4 rate2 = vec4(dFdx(p2), dFdy(p2));

        if (s.y < YH) {
            color = vec4(far(s, true), 1.0);
            return;
        }
        float base = depth_base(s);
        if (base <= 0.0) {
            color = vec4(land(s), 1.0);
            return;
        }

        // The surface slope, from the two ripple layers. Weaker in the distance.
        vec2 slope = vec2(0.0);
        if (ripples_on) {
            slope = tile_slope(p1, rate1) * 0.32 * clamp(1.2 - wp.y * 0.06, 0.05, 1.0)
                + tile_slope(p2, rate2) * 0.3 * clamp(1.4 - wp.y * 0.02, 0.4, 1.0);
        }
        // Right at the horizon the water is too far away to ripple at all.
        slope *= smoothstep(0.004, 0.035, -dy);
        float nl = 1.0 / sqrt(1.0 + dot(slope, slope));
        vec3 n = vec3(-slope.x * nl, nl, -slope.y * nl);
        float vn = dot(v, n);
        float cosv = clamp(-vn, 0.02, 1.0);

        // 1. Look through the surface. The ripples bend the lookup, more where it is deeper.
        vec3 col;
        float bed_depth;
        bed(s + slope * vec2(9.0, 5.0) * base, col, bed_depth);
        if (depth_on) {
            // Light is eaten on the way down and back: red first, then green, blue last.
            float lp = bed_depth / (0.3 + 0.7 * cosv);
            vec3 left = exp(-vec3(0.7, 0.26, 0.15) * min(lp, 6.0));
            float deep = smoothstep(0.2, 3.2, lp);
            float murk = (1.0 - left.g) * 1.3;
            col = col * left + mix(rgb(86.0, 214.0, 186.0), rgb(8.0, 66.0, 100.0), deep) * murk;
        } else {
            // A flat sheet of blue glass over everything.
            col = col * 0.32 + rgb(40.0, 108.0, 226.0) * 0.68;
        }

        // The reflected ray, bent by the same ripples.
        vec3 r = v - 2.0 * vn * n;
        r.y = max(r.y, 0.004);

        // 2. Reflect the sky. Fresnel: little head-on, nearly a mirror at a grazing angle.
        if (mirror_on) {
            float m = 1.0 - cosv;
            float fres = 0.02 + 0.98 * m * m * m * m * m;
            float zc = max(-r.y * SP + r.z * CP, 0.05);
            vec2 sky = vec2(80.0 + F * r.x / zc, 50.0 - F * (r.y * CP + r.z * SP) / zc);
            col = mix(col, far(sky, !ripples_on) * 0.94, fres);
        }

        // 3. The sun glint: a tight highlight that the small ripples break into sparkles.
        if (ripples_on) {
            vec2 sd = vec2((frame.y - 80.0) / F, (50.0 - frame.z) / F);
            vec3 sun = normalize(vec3(sd.x, sd.y * CP - SP, sd.y * SP + CP));
            float d = dot(r, sun);
            if (d > 0.99) {
                for (int i = 0; i < 9; i++) d *= d;
                col += rgb(255.0, 236.0, 190.0) * d * 2.2;
            }
        }
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { frame: float4, layer: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

fn flag(name: const u8[:]) -> f32 {
    return if toggle(name) { 1.0 } else { 0.0 };
}

export "water-shading" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(LAGOON);
        built = true;
    }
    // The sun drifts a little, or follows the pointer.
    var sun_x = 108.0 + 9.0 * sin(time * 0.1);
    var sun_y = 8.0;
    if hover {
        sun_x = clamp(px, 6.0, 154.0);
        sun_y = clamp(py, 3.0, 19.0);
    }
    fill_screen(effect, Numbers {
        float4 { time as f32, sun_x as f32, sun_y as f32, 0.0 },
        float4 { flag("depth"), flag("mirror"), flag("ripples"), 0.0 },
    });
}
