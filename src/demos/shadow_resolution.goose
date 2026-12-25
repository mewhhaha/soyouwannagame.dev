namespace shadow_resolution_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A sheep on a lawn. The picture is sharp everywhere, but the shadows are read from a small
// square image: the view from the sun, only `resolution` squares wide. That image is shown in
// the corner. With filtering on, each point averages a 4 by 4 block of squares.

let SHADOW_RES_SHADER = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_frame;  // time, resolution, pcf_on, height of the hop
        vec4 u_sun_l;  // sun dir xyz, 0
        vec4 u_sun_u;  // light right axis xyz, 0
        vec4 u_sun_v;  // light up axis xyz, 0
    };

    const float SPAN = 5.2;
    const float INF = 1e6;

    const int MAT_NONE   = 0;
    const int MAT_LAWN   = 1;
    const int MAT_FENCE  = 2;
    const int MAT_POST   = 3;
    const int MAT_BARK   = 4;
    const int MAT_LEAVES = 5;
    const int MAT_WOOL   = 6;
    const int MAT_FACE   = 7;
    const int MAT_LEG    = 8;
    const int MAT_PETAL  = 9;

    struct Hit {
        float t;
        vec3 n;
        int id;
    };

    float hash21(vec2 p) {
        p = fract(p * vec2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
    }

    float noise2(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
                   mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
    }

    float fbm(vec2 p) {
        return noise2(p) * 0.55 + noise2(p * 2.1 + 5.3) * 0.30 + noise2(p * 4.3 + 11.7) * 0.15;
    }

    void keep_hit(inout Hit best, float t, vec3 n, int id) {
        if (t > 0.0001 && t < best.t) {
            best.t = t;
            best.n = n;
            best.id = id;
        }
    }

    void hit_sphere(vec3 ro, vec3 rd, vec3 c, float r, int id, inout Hit best) {
        vec3 o = ro - c;
        float b = dot(o, rd);
        float h = b * b - dot(o, o) + r * r;
        if (h < 0.0) return;
        float t = -b - sqrt(h);
        if (t > 0.0001 && t < best.t) {
            best.t = t;
            best.n = (o + rd * t) / r;
            best.id = id;
        }
    }

    // A ball that can be stretched along each axis.
    void hit_egg(vec3 ro, vec3 rd, vec3 c, vec3 r, int id, inout Hit best) {
        vec3 o = (ro - c) / r;
        vec3 d = rd / r;
        float a = dot(d, d);
        float b = dot(o, d);
        float h = b * b - a * (dot(o, o) - 1.0);
        if (h < 0.0) return;
        float t = (-b - sqrt(h)) / a;
        if (t > 0.0001 && t < best.t) {
            best.t = t;
            best.n = normalize((o + d * t) / r);
            best.id = id;
        }
    }

    void hit_trunk(vec3 ro, vec3 rd, vec2 c, float r, float low_y, float top_y, int id, inout Hit best) {
        vec2 o = ro.xz - c;
        float a = dot(rd.xz, rd.xz);
        if (a < 1e-8) return;
        float b = dot(o, rd.xz);
        float h = b * b - a * (dot(o, o) - r * r);
        if (h < 0.0) return;
        float t = (-b - sqrt(h)) / a;
        float y = ro.y + t * rd.y;
        if (y > low_y && y < top_y) {
            vec2 nh = (o + rd.xz * t) / r;
            keep_hit(best, t, vec3(nh.x, 0.0, nh.y), id);
        }
    }

    void hit_aabb(vec3 ro, vec3 rd, vec3 bmin, vec3 bmax, int id, inout Hit best) {
        vec3 invd = 1.0 / mix(rd, vec3(1e-6), lessThan(abs(rd), vec3(1e-6)));
        vec3 t0 = (bmin - ro) * invd;
        vec3 t1 = (bmax - ro) * invd;
        vec3 tsm = min(t0, t1);
        vec3 tlg = max(t0, t1);
        float tn = max(tsm.x, max(tsm.y, tsm.z));
        float tf = min(tlg.x, min(tlg.y, tlg.z));
        if (tn > tf || tn < 0.0001 || tn >= best.t) return;
        vec3 n = vec3(0.0);
        if (tn == tsm.x) n.x = -sign(rd.x);
        else if (tn == tsm.y) n.y = -sign(rd.y);
        else n.z = -sign(rd.z);
        best.t = tn;
        best.n = n;
        best.id = id;
    }

    // Crisp 3D white picket fence with solid rails, pickets & end/center posts.
    void hit_fence(vec3 ro, vec3 rd, inout Hit best) {
        // Horizontal wooden rails behind the pickets.
        hit_aabb(ro, rd, vec3(-2.65, 0.19, -0.455), vec3(2.65, 0.27, -0.41), MAT_FENCE, best);
        hit_aabb(ro, rd, vec3(-2.65, 0.53, -0.455), vec3(2.65, 0.61, -0.41), MAT_FENCE, best);

        // Sturdy square fence posts with caps.
        hit_aabb(ro, rd, vec3(-2.68, 0.0, -0.48), vec3(-2.56, 0.90, -0.36), MAT_POST, best);
        hit_aabb(ro, rd, vec3(-0.06, 0.0, -0.48), vec3( 0.06, 0.90, -0.36), MAT_POST, best);
        hit_aabb(ro, rd, vec3( 2.56, 0.0, -0.48), vec3( 2.68, 0.90, -0.36), MAT_POST, best);

        // Front & back faces + edges of the pointed white pickets inside z in [-0.41, -0.38].
        float z_front = -0.38;
        float z_back = -0.41;
        if (abs(rd.z) > 1e-6) {
            float t_near = ((rd.z < 0.0 ? z_front : z_back) - ro.z) / rd.z;
            if (t_near > 0.0001 && t_near < best.t) {
                vec3 p = ro + rd * t_near;
                if (abs(p.x) < 2.60 && p.y >= 0.0 && p.y <= 0.86) {
                    float c = fract((p.x + 2.60) / 0.24) * 0.24;
                    float tip_h = 0.74 + 0.095 * (1.0 - abs(c - 0.05) / 0.05);
                    if (c < 0.10 && p.y < tip_h) {
                        keep_hit(best, t_near, vec3(0.0, 0.0, rd.z < 0.0 ? 1.0 : -1.0), MAT_FENCE);
                    }
                }
            }
            // Also check picket side edges as the ray traverses the 3 cm picket thickness.
            float tz0 = (z_front - ro.z) / rd.z;
            float tz1 = (z_back - ro.z) / rd.z;
            float t_in = max(min(tz0, tz1), 0.0001);
            float t_out = min(max(tz0, tz1), best.t);
            if (t_in < t_out && abs(rd.x) > 1e-6) {
                float x0 = ro.x + rd.x * t_in;
                float cell_idx = floor((x0 + 2.60) / 0.24);
                float base_x = cell_idx * 0.24 - 2.60;
                float edge_x = rd.x > 0.0 ? base_x + 0.24 : base_x + 0.10;
                if (rd.x < 0.0 && (x0 - base_x) < 0.10) edge_x = base_x;
                float ts = (edge_x - ro.x) / rd.x;
                if (ts > t_in && ts < t_out) {
                    vec3 ps = ro + rd * ts;
                    if (abs(ps.x) < 2.60 && ps.y >= 0.0 && ps.y < 0.74) {
                        keep_hit(best, ts, vec3(-sign(rd.x), 0.0, 0.0), MAT_FENCE);
                    }
                }
            }
        }
    }

    Hit trace_scene(vec3 ro, vec3 rd, bool include_lawn) {
        Hit best;
        best.t = INF;
        best.n = vec3(0.0, 1.0, 0.0);
        best.id = MAT_NONE;

        if (include_lawn && rd.y < -1e-5) {
            keep_hit(best, -ro.y / rd.y, vec3(0.0, 1.0, 0.0), MAT_LAWN);
        }

        hit_fence(ro, rd, best);

        // Leafy oak tree behind the left fence.
        hit_trunk(ro, rd, vec2(-1.32, -1.52), 0.12, 0.0, 1.24, MAT_BARK, best);
        hit_sphere(ro, rd, vec3(-1.32, 1.50, -1.52), 0.56, MAT_LEAVES, best);
        hit_sphere(ro, rd, vec3(-1.74, 1.22, -1.40), 0.39, MAT_LEAVES, best);
        hit_sphere(ro, rd, vec3(-0.92, 1.24, -1.34), 0.37, MAT_LEAVES, best);
        hit_sphere(ro, rd, vec3(-1.34, 1.18, -1.88), 0.36, MAT_LEAVES, best);
        hit_sphere(ro, rd, vec3(-1.46, 1.76, -1.42), 0.32, MAT_LEAVES, best);

        // The sheep, hopping on the spot. Its shadow comes away from its feet as it goes up.
        vec3 at = vec3(0.14, u_frame.w, 0.72);
        for (int i = 0; i < 4; i++) {
            vec2 leg = at.xz + vec2(i % 2 == 0 ? -0.2 : 0.2, i < 2 ? -0.12 : 0.13);
            hit_trunk(ro, rd, leg, 0.05, at.y, at.y + 0.3, MAT_LEG, best);
        }
        hit_egg(ro, rd, at + vec3(0.0, 0.47, 0.0), vec3(0.40, 0.29, 0.31), MAT_WOOL, best);
        hit_sphere(ro, rd, at + vec3(-0.28, 0.50, 0.08), 0.19, MAT_WOOL, best);
        hit_sphere(ro, rd, at + vec3(0.28, 0.50, 0.08), 0.19, MAT_WOOL, best);
        hit_sphere(ro, rd, at + vec3(0.0, 0.66, -0.02), 0.21, MAT_WOOL, best);
        // Its face looks at us.
        hit_egg(ro, rd, at + vec3(0.0, 0.62, 0.33), vec3(0.17, 0.20, 0.15), MAT_FACE, best);
        hit_sphere(ro, rd, at + vec3(0.0, 0.82, 0.27), 0.13, MAT_WOOL, best);
        hit_egg(ro, rd, at + vec3(-0.23, 0.69, 0.27), vec3(0.11, 0.05, 0.06), MAT_FACE, best);
        hit_egg(ro, rd, at + vec3(0.23, 0.69, 0.27), vec3(0.11, 0.05, 0.06), MAT_FACE, best);

        // Three tall flowers.
        for (int i = 0; i < 3; i++) {
            vec2 f = vec2(-1.55 + 0.42 * float(i), 0.12 + 0.24 * float(i % 2));
            float tall = 0.72 + 0.17 * float((i * 2) % 3);
            hit_trunk(ro, rd, f, 0.025, 0.0, tall, MAT_LEAVES, best);
            hit_egg(ro, rd, vec3(f.x, tall, f.y), vec3(0.18, 0.18, 0.05), MAT_PETAL, best);
        }

        return best;
    }

    // 1.0 if texel's nearest caster is behind frag depth (lit), 0.0 if in shadow.
    float sm_texel_lit(float ix, float iy, float res, float frag_depth, vec3 sun_l, vec3 sun_u, vec3 sun_v) {
        if (ix < 0.0 || iy < 0.0 || ix >= res || iy >= res) return 1.0;
        vec2 tc = ((vec2(ix, iy) + 0.5) / res - 0.5) * SPAN;
        vec3 sm_o = sun_u * tc.x + sun_v * tc.y + sun_l * 8.0;
        float stored = trace_scene(sm_o, -sun_l, false).t;
        return frag_depth > stored ? 0.0 : 1.0;
    }

    // Either single nearest shadow-map texel (blocky!) or true 4x4 bilinear PCF kernel.
    float eval_sunlight(vec3 p, float bias, float res, bool use_pcf, vec3 sun_l, vec3 sun_u, vec3 sun_v) {
        vec2 suv = (vec2(dot(p, sun_u), dot(p, sun_v)) / SPAN + 0.5) * res;
        float depth = 8.0 - dot(p, sun_l) - bias;
        if (!use_pcf) {
            return sm_texel_lit(floor(suv.x), floor(suv.y), res, depth, sun_l, sun_u, sun_v);
        }
        vec2 base = floor(suv - 1.5);
        vec2 f = suv - 1.5 - base;
        float wx[4];
        wx[0] = 1.0 - f.x; wx[1] = 1.0; wx[2] = 1.0; wx[3] = f.x;
        float wy[4];
        wy[0] = 1.0 - f.y; wy[1] = 1.0; wy[2] = 1.0; wy[3] = f.y;
        float total = 0.0;
        for (int b = 0; b < 4; b++) {
            for (int a = 0; a < 4; a++) {
                float w = wx[a] * wy[b];
                total += w * sm_texel_lit(base.x + float(a), base.y + float(b), res, depth, sun_l, sun_u, sun_v);
            }
        }
        return total / 9.0;
    }

    vec3 eval_sky(vec3 rd, vec3 sun_l, float now) {
        float h = clamp(rd.y * 2.8, 0.0, 1.0);
        vec3 horizon = vec3(0.88, 0.97, 1.0);
        vec3 zenith = vec3(0.20, 0.58, 1.0);
        vec3 col = mix(horizon, zenith, pow(max(h, 0.0), 0.60));

        // Soft drifting afternoon clouds.
        if (rd.y > 0.025) {
            vec2 cuv = rd.xz / (rd.y + 0.14) * 0.42 + vec2(now * 0.015, 0.0);
            float cl = fbm(cuv * 1.4);
            float mask = smoothstep(0.49, 0.74, cl) * smoothstep(0.03, 0.18, rd.y);
            col = mix(col, vec3(1.0, 0.98, 0.93), mask * 0.65);
        }

        // Warm low sun glow behind the distant ridge.
        float sd = max(dot(rd, sun_l), 0.0);
        col += vec3(0.32, 0.22, 0.08) * pow(sd, 10.0);

        // Two layers of distant rolling park hills.
        float far_h = 0.055 + 0.028 * sin(rd.x * 5.2 + 0.8) + 0.014 * sin(rd.x * 13.0 + 2.1);
        if (rd.y < far_h) {
            float t = clamp((far_h - rd.y) / 0.07, 0.0, 1.0);
            col = mix(vec3(0.55, 0.86, 0.72), vec3(0.42, 0.78, 0.58), t);
        }
        float near_h = 0.030 + 0.018 * sin(rd.x * 8.4 + 2.5) + 0.009 * sin(rd.x * 21.0);
        if (rd.y < near_h) {
            float t = clamp((near_h - rd.y) / 0.04, 0.0, 1.0);
            col = mix(vec3(0.40, 0.80, 0.42), vec3(0.32, 0.70, 0.38), t);
        }
        return col;
    }

    vec3 surface_albedo(Hit h, vec3 p) {
        if (h.id == MAT_LAWN) {
            // Mown stripes, a little grain, and daisies.
            float stripe = step(0.0, sin(p.x * 4.2));
            vec3 grass = mix(vec3(0.42, 0.82, 0.30), vec3(0.52, 0.90, 0.36), stripe);
            grass *= 0.94 + 0.10 * noise2(p.xz * 34.0);
            vec2 cell = floor(p.xz * 3.4);
            vec2 d = fract(p.xz * 3.4) - 0.5;
            if (hash21(cell) > 0.86) {
                float petals = 0.14 + 0.05 * cos(atan(d.y, d.x) * 6.0);
                if (length(d) < petals) grass = vec3(1.0);
                if (length(d) < 0.06) grass = vec3(1.0, 0.8, 0.15);
            }
            return grass;
        }
        if (h.id == MAT_WOOL) return vec3(1.0, 0.97, 0.95) * (0.90 + 0.12 * noise2(p.xy * 22.0 + p.z * 9.0));
        if (h.id == MAT_LEG) return vec3(0.42, 0.32, 0.62);
        if (h.id == MAT_FACE) {
            // Two eyes, two nostrils and a pink nose, placed on the front of the face.
            vec2 f = p.xy - vec2(0.14, u_frame.w + 0.62);
            if (p.z > 0.72 + 0.36) {
                f.x = abs(f.x);
                if (length(f - vec2(0.062, 0.058)) < 0.017) return vec3(2.0);
                if (length((f - vec2(0.072, 0.04)) * vec2(1.0, 0.75)) < 0.036) return vec3(0.02, 0.0, 0.05);
                if (length((f - vec2(0.0, -0.06)) * vec2(0.75, 1.0)) < 0.032) return vec3(1.0, 0.45, 0.6);
            }
            return vec3(0.62, 0.48, 0.86);
        }
        if (h.id == MAT_PETAL) {
            for (int i = 0; i < 3; i++) {
                vec2 f = vec2(-1.55 + 0.42 * float(i), 0.72 + 0.17 * float((i * 2) % 3));
                vec2 d = p.xy - f;
                if (abs(d.x) < 0.2) {
                    if (length(d) < 0.075) return vec3(0.50, 0.26, 0.20);
                    float ray = 0.82 + 0.18 * cos(atan(d.y, d.x) * 10.0);
                    return (i == 1 ? vec3(1.35, 0.55, 0.85) : vec3(1.45, 1.1, 0.15)) * ray;
                }
            }
            return vec3(1.0, 0.78, 0.10);
        }
        if (h.id == MAT_FENCE || h.id == MAT_POST) {
            float wood = noise2(vec2(p.x * 26.0, p.y * 6.0));
            vec3 paint = (h.id == MAT_POST) ? vec3(1.0, 0.86, 0.72) : vec3(1.0, 0.98, 0.95);
            if (abs(p.y - 0.23) < 0.042 || abs(p.y - 0.57) < 0.042) {
                if (p.z < -0.408) paint = vec3(0.87, 0.85, 0.80);
            }
            return paint * (0.95 + 0.07 * wood);
        }
        if (h.id == MAT_BARK) {
            float ridge = noise2(vec2(atan(p.z + 1.52, p.x + 1.32) * 14.0, p.y * 8.0));
            return mix(vec3(0.32, 0.22, 0.16), vec3(0.49, 0.35, 0.25), ridge);
        }
        // Layered dappled leafy foliage.
        float lf = fbm(p.xy * 7.5 + p.z * 5.2);
        float cl = smoothstep(0.34, 0.68, lf);
        vec3 dark_leaf = vec3(0.16, 0.62, 0.34);
        vec3 bright_leaf = vec3(0.36, 0.84, 0.36);
        return mix(dark_leaf, bright_leaf, cl);
    }

    void main() {
        float now = u_frame.x;
        float res = u_frame.y;
        bool use_pcf = u_frame.z > 0.5;
        vec3 sun_l = u_sun_l.xyz;
        vec3 sun_u = u_sun_u.xyz;
        vec3 sun_v = u_sun_v.xyz;

        vec2 sc = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        vec3 eye = vec3(0.0, 1.75, 3.7);
        vec3 tgt = vec3(-0.05, 0.46, -0.1);
        vec3 fwd = normalize(tgt - eye);
        vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
        vec3 up = cross(right, fwd);
        vec3 rd = normalize(fwd * 1.18 + right * sc.x + up * sc.y);

        Hit h = trace_scene(eye, rd, true);
        vec3 sky_col = eval_sky(rd, sun_l, now);
        vec3 col = sky_col;

        if (h.id != MAT_NONE) {
            vec3 p = eye + rd * h.t;
            float facing = dot(h.n, sun_l);
            float texel = SPAN / res;
            float slope = sqrt(max(0.0, 1.0 - facing * facing)) / max(facing, 0.25);
            float bias = (h.id == MAT_LAWN)
                ? 0.01
                : texel * (0.60 + slope * (use_pcf ? 2.3 : 1.1));

            float lit = (facing > 0.0) ? eval_sunlight(p, bias, res, use_pcf, sun_l, sun_u, sun_v) : 0.0;
            vec3 alb = surface_albedo(h, p);

            // Warm sun, and cool light from the sky in the shade.
            vec3 warm_sun = alb * vec3(1.16, 1.04, 0.84) * (0.58 + 0.42 * max(facing, 0.0));
            vec3 cool_shade = alb * (h.id == MAT_LAWN ? vec3(0.34, 0.50, 0.66) : vec3(0.74, 0.72, 0.92));
            // Leaf translucency boost when backlit by the low afternoon sun.
            if (h.id == MAT_LEAVES) {
                float sss = pow(max(dot(-rd, sun_l), 0.0), 3.0) * 0.24;
                cool_shade += vec3(0.18, 0.34, 0.08) * sss;
            }
            col = mix(cool_shade, warm_sun, lit);

            // Soft horizon mist on far lawn so it blends into the rolling hills.
            if (h.id == MAT_LAWN) {
                float fog = clamp((h.t - 9.0) / 26.0, 0.0, 1.0);
                col = mix(col, vec3(0.70, 0.92, 0.74), fog * fog * 0.88);
            }
        }

        // The corner shows the image the shadows are read from: how far the sun can see through
        // each square. Near things are yellow, further ones orange, and the lawn is purple.
        vec2 spot = (uv - vec2(0.705, 0.035)) / vec2(0.27, 0.432);
        if (spot.x > 0.0 && spot.y > 0.0 && spot.x < 1.0 && spot.y < 1.0) {
            vec2 cell = floor(vec2(spot.x, 1.0 - spot.y) * res);
            vec2 tc = ((cell + 0.5) / res - 0.5) * SPAN;
            Hit s = trace_scene(sun_u * tc.x + sun_v * tc.y + sun_l * 8.0, -sun_l, true);
            col = s.id == MAT_LAWN ? vec3(0.30, 0.20, 0.66) : mix(vec3(1.0, 0.92, 0.35), vec3(1.0, 0.36, 0.42), clamp((s.t - 5.4) / 3.0, 0.0, 1.0));
            vec2 line = fract(spot * res);
            if (res < 41.0 && min(line.x, line.y) < res * 0.006) col *= 0.82;
        }

        col = col / (col * 0.14 + vec3(0.89));
        col = clamp(col, 0.0, 1.0);
        col += (hash21(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers {
    u_frame: float4,
    u_sun_l: float4,
    u_sun_u: float4,
    u_sun_v: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

export "shadow-resolution" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(SHADOW_RES_SHADER);
        built = true;
    }
    let res = clamp(number_control("resolution", 24.0), 8.0, 128.0);
    let pcf = toggle("pcf");
    // Low afternoon sun behind the fence, swinging gently or following the pointer.
    let turn = if hover { -0.45 + (px - 80.0) / 80.0 * 0.38 } else { -0.45 + 0.24 * sin(time * 0.42) };
    let elev = 0.50;
    let lx = cos(elev) * sin(turn);
    let ly = sin(elev);
    let lz = -cos(elev) * cos(turn);
    let ulen = max(0.0001, hypot(lz, -lx));
    let ux = lz / ulen;
    let uy = 0.0;
    let uz = -lx / ulen;
    let vx = ly * uz - lz * uy;
    let vy = lz * ux - lx * uz;
    let vz = lx * uy - ly * ux;

    let hop = 0.42 * abs(sin(time * 2.6));
    fill_screen(effect, Numbers {
        float4 { time as f32, res as f32, if pcf { 1.0 } else { 0.0 }, hop as f32 },
        float4 { lx as f32, ly as f32, lz as f32, 0.0 },
        float4 { ux as f32, uy as f32, uz as f32, 0.0 },
        float4 { vx as f32, vy as f32, vz as f32, 0.0 },
    });
    // A frame for the view from the sun, with its size under it.
    for i in 3 { box(112 + i * 0.4, 2.7 + i * 0.4, 44.8 - i * 0.8, 44.8 - i * 0.8, "#2c1a6e"); }
    round_rect(111.6, 46.4, 45.6, 9, 3, "rgba(44,26,110,0.96)");
    label("SUN'S VIEW", 115, 48.9, "#c8baff", 3.8);
    label_number(res, 0, 153.8, 48.6, "#ffe27a", 4.6, 2);
}
