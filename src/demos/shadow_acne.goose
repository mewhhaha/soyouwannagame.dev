namespace shadow_acne_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A sunlit Mediterranean courtyard demonstrating real shadow-map acne and peter-panning.
// Every pixel computes an exact quantized 64x64 light-space depth lookup: zero bias produces
// textbook self-shadowing stripes across angled surfaces; small bias cleans them up; excessive
// bias visibly detaches the shadows from the boots, ball, crate, and pillar.

let ACNE_SHADER = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_frame;  // time, bias, turn, 0
        vec4 u_sun_l;  // light direction xyz, 0
        vec4 u_sun_u;  // light right axis xyz, 0
        vec4 u_sun_v;  // light up axis xyz, 0
    };

    const float MAP = 64.0;
    const float SPAN = 2.6;
    const float INF = 1e6;

    // Material IDs
    const int MAT_NONE   = 0;
    const int MAT_PLAZA  = 1;
    const int MAT_EDGE   = 2;
    const int MAT_WATER  = 3;
    const int MAT_CRATE  = 4;
    const int MAT_BALL   = 5;
    const int MAT_TUNIC  = 6;
    const int MAT_SKIN   = 7;
    const int MAT_BOOTS  = 8;
    const int MAT_HAT    = 9;
    const int MAT_PILLAR = 10;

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

    void hit_cylinder(vec3 ro, vec3 rd, vec2 c, float r, float y0, float y1, int side_id, int lid_id, inout Hit best) {
        vec2 o = ro.xz - c;
        float a = dot(rd.xz, rd.xz);
        if (a > 1e-8) {
            float b = dot(o, rd.xz);
            float h = b * b - a * (dot(o, o) - r * r);
            if (h >= 0.0) {
                float t = (-b - sqrt(h)) / a;
                float y = ro.y + t * rd.y;
                if (y > y0 && y < y1) {
                    vec2 nh = (o + rd.xz * t) / r;
                    keep_hit(best, t, vec3(nh.x, 0.0, nh.y), side_id);
                }
            }
        }
        if (abs(rd.y) > 1e-6) {
            float lid = (y1 - ro.y) / rd.y;
            vec2 lp = o + rd.xz * lid;
            if (dot(lp, lp) < r * r) {
                keep_hit(best, lid, vec3(0.0, 1.0, 0.0), lid_id);
            }
        }
    }

    void hit_box(vec3 ro, vec3 rd, vec3 c, vec3 half_sz, float cs, float sn, int id, inout Hit best) {
        vec3 rel = ro - c;
        vec3 o = vec3(rel.x * cs + rel.z * sn, rel.y, rel.z * cs - rel.x * sn);
        vec3 d = vec3(rd.x * cs + rd.z * sn, rd.y, rd.z * cs - rd.x * sn);
        vec3 invd = 1.0 / mix(d, vec3(1e-6), lessThan(abs(d), vec3(1e-6)));
        vec3 sgn = sign(invd);
        vec3 t0 = (-sgn * half_sz - o) * invd;
        vec3 t1 = ( sgn * half_sz - o) * invd;
        float tn = max(t0.x, max(t0.y, t0.z));
        float tf = min(t1.x, min(t1.y, t1.z));
        if (tn > tf || tn < 0.0001 || tn >= best.t) return;
        vec3 ln = vec3(0.0);
        if (tn == t0.x) ln.x = -sgn.x;
        else if (tn == t0.y) ln.y = -sgn.y;
        else ln.z = -sgn.z;
        vec3 wn = vec3(ln.x * cs - ln.z * sn, ln.y, ln.x * sn + ln.z * cs);
        best.t = tn;
        best.n = wn;
        best.id = id;
    }

    Hit trace_scene(vec3 ro, vec3 rd, bool include_water) {
        Hit best;
        best.t = INF;
        best.n = vec3(0.0, 1.0, 0.0);
        best.id = MAT_NONE;

        if (include_water && rd.y < -1e-5) {
            keep_hit(best, (-0.22 - ro.y) / rd.y, vec3(0.0, 1.0, 0.0), MAT_WATER);
        }

        // Circular stone plaza with tiered rim.
        hit_cylinder(ro, rd, vec2(0.0, 0.0), 1.14, -0.22, 0.0, MAT_EDGE, MAT_PLAZA, best);

        // Wooden crate on the left.
        hit_box(ro, rd, vec3(-0.38, 0.145, -0.24), vec3(0.145), 0.8776, 0.4794, MAT_CRATE, best);

        // Tall sandstone pillar with plinth & cap in the back-left (shows crisp shadow + vertical acne).
        hit_box(ro, rd, vec3(-0.68, 0.04, 0.34), vec3(0.12, 0.04, 0.12), 0.96, -0.28, MAT_PILLAR, best);
        hit_cylinder(ro, rd, vec2(-0.68, 0.34), 0.075, 0.08, 0.56, MAT_PILLAR, MAT_PILLAR, best);
        hit_box(ro, rd, vec3(-0.68, 0.59, 0.34), vec3(0.105, 0.03, 0.105), 0.96, -0.28, MAT_PILLAR, best);

        // Striped glossy sphere in front-left.
        hit_sphere(ro, rd, vec3(-0.18, 0.105, 0.48), 0.105, MAT_BALL, best);

        // Stylized explorer on thin booted legs (makes peter-panning at high bias dramatic!).
        hit_cylinder(ro, rd, vec2(0.225, 0.24), 0.024, 0.0, 0.20, MAT_BOOTS, MAT_BOOTS, best);
        hit_cylinder(ro, rd, vec2(0.305, 0.24), 0.024, 0.0, 0.20, MAT_BOOTS, MAT_BOOTS, best);
        hit_sphere(ro, rd, vec3(0.265, 0.30, 0.24), 0.115, MAT_TUNIC, best);
        hit_sphere(ro, rd, vec3(0.265, 0.475, 0.24), 0.078, MAT_SKIN, best);
        // Explorer wide-brim hat.
        hit_cylinder(ro, rd, vec2(0.265, 0.24), 0.118, 0.515, 0.532, MAT_HAT, MAT_HAT, best);
        hit_sphere(ro, rd, vec3(0.265, 0.525, 0.24), 0.068, MAT_HAT, best);

        return best;
    }

    // Genuine quantized 64x64 orthographic shadow-map lookup computed analytically per texel center.
    bool in_shadow_map(vec3 p, float bias, vec3 sun_l, vec3 sun_u, vec3 sun_v) {
        vec2 suv = vec2(dot(p, sun_u), dot(p, sun_v)) / SPAN + 0.5;
        vec2 cell = floor(suv * MAP);
        if (cell.x < 0.0 || cell.y < 0.0 || cell.x >= MAP || cell.y >= MAP) return false;
        vec2 tc = ((cell + 0.5) / MAP - 0.5) * SPAN;
        vec3 sm_o = sun_u * tc.x + sun_v * tc.y + sun_l * 5.0;
        float stored_depth = trace_scene(sm_o, -sun_l, false).t;
        float frag_depth = 5.0 - dot(p, sun_l);
        return (frag_depth - bias) > stored_depth;
    }

    vec3 eval_sky(vec3 rd, vec3 sun_l) {
        float h = clamp(rd.y * 2.6, 0.0, 1.0);
        vec3 horizon = vec3(1.00, 0.80, 0.62);
        vec3 zenith = vec3(0.32, 0.56, 0.88);
        vec3 c = mix(horizon, zenith, pow(max(h, 0.0), 0.62));
        // Soft sunlit clouds.
        if (rd.y > 0.02) {
            vec2 cuv = rd.xz / (rd.y + 0.16) * 0.65;
            float cl = noise2(cuv * 1.4 + vec2(1.2, 0.4)) * 0.65 + noise2(cuv * 3.1 + 4.7) * 0.35;
            float mask = smoothstep(0.52, 0.78, cl) * smoothstep(0.02, 0.20, rd.y);
            c = mix(c, vec3(1.0, 0.96, 0.90), mask * 0.55);
        }
        float sun_dot = max(dot(rd, sun_l), 0.0);
        c += vec3(0.35, 0.24, 0.10) * pow(sun_dot, 12.0);
        c += vec3(1.0, 0.95, 0.82) * smoothstep(0.996, 0.999, sun_dot) * 0.9;
        return c;
    }

    vec3 eval_water(vec3 ro, vec3 rd, float t, vec3 sun_l, float now) {
        vec3 wp = ro + rd * t;
        float w1 = sin(wp.x * 9.0 + wp.z * 5.0 + now * 1.8) * 0.016;
        float w2 = cos(wp.x * 6.5 - wp.z * 11.0 - now * 1.3) * 0.014;
        vec3 wn = normalize(vec3(w1, 1.0, w2));
        vec3 refl = reflect(rd, wn);
        refl.y = max(refl.y, 0.01);
        vec3 sky_r = eval_sky(refl, sun_l);
        float fres = 0.06 + 0.94 * pow(max(1.0 - clamp(dot(-rd, wn), 0.0, 1.0), 0.0), 4.0);
        vec3 deep = vec3(0.08, 0.27, 0.46);
        vec3 col = mix(deep, sky_r * 0.95, clamp(fres * 0.85 + 0.15, 0.0, 1.0));
        // Subtle foam ring hugging the stone plaza edge.
        float dist_edge = length(wp.xz) - 1.14;
        float foam = smoothstep(0.09, 0.0, dist_edge + 0.015 * sin(atan(wp.z, wp.x) * 14.0 + now * 2.2));
        col = mix(col, vec3(0.90, 0.95, 0.98), foam * 0.65);
        // Sun sparkle.
        float glint = pow(max(dot(refl, sun_l), 0.0), 140.0);
        col += vec3(1.0, 0.92, 0.72) * glint * 1.1;
        return col;
    }

    vec3 surface_albedo(Hit h, vec3 p, out float gloss) {
        gloss = 0.08;
        if (h.id == MAT_PLAZA) {
            float rad = length(p.xz);
            float grain = noise2(p.xz * 26.0);
            // Outer dressed stone coping ring around the plaza rim.
            if (rad > 0.98) {
                float seg = fract(atan(p.z, p.x) * 3.82);
                float seam = smoothstep(0.02, 0.055, min(seg, 1.0 - seg));
                float ring_seam = smoothstep(0.008, 0.022, abs(rad - 0.98));
                vec3 rim_stone = vec3(0.84, 0.72, 0.56) * (0.94 + 0.10 * grain);
                return mix(vec3(0.58, 0.45, 0.34), rim_stone, seam * ring_seam);
            }
            // Warm Mediterranean flagstones with subtle grout & stone tinting.
            vec2 g = p.xz * 4.4;
            vec2 cid = floor(g);
            vec2 cf = fract(g);
            float edge = min(min(cf.x, 1.0 - cf.x), min(cf.y, 1.0 - cf.y));
            float grout = smoothstep(0.025, 0.06, edge);
            float tint = hash21(cid) * 0.09;
            vec3 tile = vec3(0.91 + tint, 0.78 + tint * 0.85, 0.59 + tint * 0.65) * (0.94 + 0.11 * grain);
            vec3 mortar = vec3(0.66, 0.52, 0.40);
            // Decorative dark-terracotta inlaid compass ring.
            float ring = abs(rad - 0.72);
            if (ring < 0.028) tile = vec3(0.76, 0.46, 0.34) * (0.94 + 0.10 * grain);
            gloss = 0.14;
            return mix(mortar, tile, grout);
        }
        if (h.id == MAT_EDGE) {
            float course = fract(p.y * 14.0);
            float joint = smoothstep(0.06, 0.14, min(course, 1.0 - course));
            return mix(vec3(0.46, 0.35, 0.27), vec3(0.68, 0.52, 0.39), joint);
        }
        if (h.id == MAT_CRATE) {
            vec3 rel = p - vec3(-0.38, 0.145, -0.24);
            vec3 q = vec3(rel.x * 0.8776 + rel.z * 0.4794, rel.y, rel.z * 0.8776 - rel.x * 0.4794) / 0.145;
            vec2 fuv = abs(h.n.y) > 0.6 ? q.xz : (abs(q.x) > abs(q.z) ? q.zy : q.xy);
            float border = max(abs(fuv.x), abs(fuv.y));
            float plank = smoothstep(0.04, 0.10, abs(fract((fuv.y + 1.0) * 2.0) - 0.5) * 2.0);
            float wood_g = noise2(fuv * vec2(3.0, 18.0));
            vec3 plank_col = mix(vec3(0.74, 0.48, 0.25), vec3(0.86, 0.61, 0.35), wood_g) * (0.72 + 0.28 * plank);
            vec3 frame_col = vec3(0.58, 0.36, 0.19) * (0.90 + 0.15 * wood_g);
            vec3 c = border > 0.76 ? frame_col : plank_col;
            if (abs(border - 0.76) < 0.045) c *= 0.62;
            gloss = 0.12;
            return c;
        }
        if (h.id == MAT_PILLAR) {
            float g = noise2(p.xy * 18.0 + p.z * 11.0);
            float flute = 0.94 + 0.06 * cos(atan(p.z - 0.34, p.x + 0.68) * 10.0);
            gloss = 0.18;
            return vec3(0.88, 0.82, 0.72) * (0.93 + 0.10 * g) * flute;
        }
        if (h.id == MAT_BALL) {
            gloss = 0.78;
            float stripe = abs(h.n.y);
            if (stripe < 0.22) return vec3(0.98, 0.85, 0.34);
            if (stripe < 0.26) return vec3(0.96, 0.94, 0.88);
            return vec3(0.87, 0.24, 0.26);
        }
        if (h.id == MAT_TUNIC) {
            // Tunic with dark leather belt & brass buckle.
            if (abs(h.n.y + 0.34) < 0.14) {
                if (h.n.z > 0.82 && abs(h.n.x) < 0.20) { gloss = 0.7; return vec3(0.94, 0.78, 0.32); }
                gloss = 0.28;
                return vec3(0.32, 0.21, 0.14);
            }
            if (h.n.y > 0.58) return vec3(0.84, 0.26, 0.24); // neckerchief
            return vec3(0.28, 0.66, 0.36);
        }
        if (h.id == MAT_SKIN) {
            bool eye = h.n.z > 0.72 && abs(abs(h.n.x) - 0.30) < 0.11 && abs(h.n.y - 0.04) < 0.13;
            if (eye) { gloss = 0.85; return vec3(0.12, 0.10, 0.15); }
            if (h.n.y > 0.45) return vec3(0.46, 0.27, 0.16);
            return vec3(0.96, 0.77, 0.62);
        }
        if (h.id == MAT_HAT) {
            if (abs(p.y - 0.535) < 0.015) return vec3(0.34, 0.20, 0.12);
            return vec3(0.84, 0.66, 0.38);
        }
        gloss = 0.24;
        return vec3(0.38, 0.25, 0.17);
    }

    void main() {
        float now = u_frame.x;
        float bias = u_frame.y;
        vec3 sun_l = u_sun_l.xyz;
        vec3 sun_u = u_sun_u.xyz;
        vec3 sun_v = u_sun_v.xyz;

        vec2 sc = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        vec3 eye = vec3(0.06, 0.65, 1.40);
        vec3 tgt = vec3(-0.04, 0.21, 0.04);
        vec3 fwd = normalize(tgt - eye);
        vec3 right = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
        vec3 up = cross(right, fwd);
        vec3 rd = normalize(fwd * 1.18 + right * sc.x + up * sc.y);

        Hit h = trace_scene(eye, rd, true);
        vec3 col = eval_sky(rd, sun_l);

        if (h.id != MAT_NONE) {
            vec3 p = eye + rd * h.t;
            if (h.id == MAT_WATER) {
                col = eval_water(eye, rd, h.t, sun_l, now);
                // Distance fog into horizon sky.
                float fog = 1.0 - exp(-max(h.t - 3.0, 0.0) * 0.08);
                col = mix(col, eval_sky(vec3(rd.x, max(rd.y, 0.02), rd.z), sun_l), clamp(fog, 0.0, 0.88));
            } else {
                float gloss = 0.0;
                vec3 alb = surface_albedo(h, p, gloss);
                float facing = dot(h.n, sun_l);
                bool shadowed = in_shadow_map(p, bias, sun_l, sun_u, sun_v);
                float sun_vis = (facing > 0.02 && !shadowed) ? 1.0 : 0.0;

                // Crisp sunlit golden key vs cool Mediterranean sky ambient in shadow.
                vec3 sky_amb = mix(vec3(0.32, 0.36, 0.52), vec3(0.46, 0.52, 0.72), 0.5 + 0.5 * h.n.y);
                vec3 sun_key = vec3(1.12, 0.98, 0.78) * (0.42 + 0.58 * max(facing, 0.0));
                col = alb * (sky_amb * 0.92 + sun_key * sun_vis * 0.74);

                // Subtle rim bounce and glossy specular when directly sunlit.
                if (sun_vis > 0.5) {
                    vec3 hv = normalize(sun_l - rd);
                    float sp = pow(max(dot(h.n, hv), 0.0), mix(24.0, 96.0, gloss)) * gloss * 0.65;
                    col += vec3(1.0, 0.96, 0.86) * sp;
                }
            }
        }

        col = col / (col * 0.16 + vec3(0.88));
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

export "shadow-acne" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(ACNE_SHADER);
        built = true;
    }
    let bias = number_control("bias", 0.0);
    // The sun sits 32 deg above the horizon and swings around the right side of the plaza.
    let turn = if hover { 1.6 + (px - 80.0) / 80.0 * 0.55 } else { 1.6 + 0.30 * sin(time * 0.45) };
    let elev = 0.56;
    let lx = cos(elev) * sin(turn);
    let ly = sin(elev);
    let lz = -cos(elev) * cos(turn);
    // cross([0,1,0], l) = [lz, 0, -lx]
    let ulen = max(0.0001, hypot(lz, -lx));
    let ux = lz / ulen;
    let uy = 0.0;
    let uz = -lx / ulen;
    // v = cross(l, u)
    let vx = ly * uz - lz * uy;
    let vy = lz * ux - lx * uz;
    let vz = lx * uy - ly * ux;

    fill_screen(effect, Numbers {
        float4 { time as f32, bias as f32, turn as f32, 0.0 },
        float4 { lx as f32, ly as f32, lz as f32, 0.0 },
        float4 { ux as f32, uy as f32, uz as f32, 0.0 },
        float4 { vx as f32, vy as f32, vz as f32, 0.0 },
    });
}
