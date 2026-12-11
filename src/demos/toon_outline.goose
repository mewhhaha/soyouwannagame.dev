namespace toon_outline_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A Borderlands-inspired Pandora cel-shaded desert scene demonstrating post-process
// depth + normal discontinuity ink outlines, hand-drawn interior detail lines, and
// comic-book crosshatch shadows at crisp 960x600 GPU resolution.

let TOON_SHADER = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_frame;  // time, threshold, creases_on, turn
    };

    const float FAR = 15.0;
    const float INF = 1e6;
    const vec3 SUN_DIR = vec3(-0.32, 0.65, 0.69);
    const vec3 INK_COL = vec3(0.11, 0.06, 0.10);

    // Object IDs: 0 sky, 1 desert floor, 2 hazard barrel, 3 crate, 4 boulders, 5 saguaro cactus
    struct Hit {
        float t;
        vec3 n;
        int id;
        int part;
        vec2 loc; // surface detail coordinates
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

    void keep_hit(inout Hit best, float t, vec3 n, int id, int part, vec2 loc) {
        if (t > 0.001 && t < best.t) {
            best.t = t;
            best.n = n;
            best.id = id;
            best.part = part;
            best.loc = loc;
        }
    }

    void hit_sphere(vec3 ro, vec3 rd, vec3 c, float r, int id, inout Hit best) {
        vec3 o = ro - c;
        float b = dot(o, rd);
        float h = b * b - (dot(o, o) - r * r);
        if (h < 0.0) return;
        float t = -b - sqrt(h);
        if (t > 0.001 && t < best.t) {
            vec3 p = ro + rd * t;
            vec3 n = (p - c) / r;
            keep_hit(best, t, n, id, 0, vec2(atan(n.z, n.x), p.y));
        }
    }

    void hit_cylinder(vec3 ro, vec3 rd, vec2 c, float r, float y0, float y1, int id, inout Hit best) {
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
                    keep_hit(best, t, vec3(nh.x, 0.0, nh.y), id, 0, vec2(atan(nh.y, nh.x), y));
                }
            }
        }
        if (abs(rd.y) > 1e-6) {
            float lid = (y1 - ro.y) / rd.y;
            vec2 lp = o + rd.xz * lid;
            float lr2 = dot(lp, lp);
            if (lr2 < r * r) {
                keep_hit(best, lid, vec3(0.0, 1.0, 0.0), id, 1, vec2(atan(lp.y, lp.x), sqrt(lr2) / r));
            }
        }
    }

    void hit_crate(vec3 ro, vec3 rd, vec3 c, float half_sz, float cs, float sn, int id, inout Hit best) {
        vec3 rel = ro - c;
        vec3 o = vec3(rel.x * cs + rel.z * sn, rel.y, rel.z * cs - rel.x * sn);
        vec3 d = vec3(rd.x * cs + rd.z * sn, rd.y, rd.z * cs - rd.x * sn);
        vec3 invd = 1.0 / mix(d, vec3(1e-6), lessThan(abs(d), vec3(1e-6)));
        vec3 sgn = sign(invd);
        vec3 t0 = (-sgn * half_sz - o) * invd;
        vec3 t1 = ( sgn * half_sz - o) * invd;
        float tn = max(t0.x, max(t0.y, t0.z));
        float tf = min(t1.x, min(t1.y, t1.z));
        if (tn > tf || tn < 0.001 || tn >= best.t) return;
        vec3 lp = (o + d * tn) / half_sz;
        vec3 ln = vec3(0.0);
        int part = 0;
        vec2 fuv = lp.xy;
        if (tn == t0.x) { ln.x = -sgn.x; fuv = lp.zy; }
        else if (tn == t0.y) { ln.y = -sgn.y; part = 1; fuv = lp.xz; }
        else { ln.z = -sgn.z; fuv = lp.xy; }
        vec3 wn = vec3(ln.x * cs - ln.z * sn, ln.y, ln.x * sn + ln.z * cs);
        keep_hit(best, tn, wn, id, part, fuv);
    }

    Hit trace_scene(vec3 ro, vec3 rd) {
        Hit best;
        best.t = INF;
        best.n = vec3(0.0, 1.0, 0.0);
        best.id = 0;
        best.part = 0;
        best.loc = vec2(0.0);

        if (rd.y < -1e-5) {
            keep_hit(best, -ro.y / rd.y, vec3(0.0, 1.0, 0.0), 1, 0, vec2(0.0));
        }

        // Quick bounding sphere around all desert props.
        vec3 bc = ro - vec3(0.0, 1.0, 0.0);
        float bb = dot(bc, rd);
        if (bb * bb - (dot(bc, bc) - 8.2) < 0.0) return best;

        // 2: Explosive red Pandora hazard barrel.
        hit_cylinder(ro, rd, vec2(-1.02, 0.36), 0.38, 0.0, 1.02, 2, best);

        // 3: Corrugated Borderlands loot/cargo crate.
        hit_crate(ro, rd, vec3(0.56, 0.43, -0.14), 0.43, 0.85, 0.5268, 3, best);

        // 4: Twin sunbaked red-sandstone desert boulders.
        hit_sphere(ro, rd, vec3(0.56, 0.08, 1.16), 0.48, 4, best);
        hit_sphere(ro, rd, vec3(1.00, 0.02, 1.38), 0.31, 4, best);

        // 5: Iconic ribbed saguaro cactus with trunk + left & right arms.
        hit_cylinder(ro, rd, vec2(-0.62, -1.52), 0.22, 0.0, 2.28, 5, best);
        hit_sphere(ro, rd, vec3(-0.62, 2.28, -1.52), 0.22, 5, best);
        // Right raised arm.
        hit_sphere(ro, rd, vec3(-0.28, 1.04, -1.52), 0.15, 5, best);
        hit_cylinder(ro, rd, vec2(-0.28, -1.52), 0.15, 1.04, 1.66, 5, best);
        hit_sphere(ro, rd, vec3(-0.28, 1.66, -1.52), 0.15, 5, best);
        // Left raised arm.
        hit_sphere(ro, rd, vec3(-0.94, 1.28, -1.52), 0.14, 5, best);
        hit_cylinder(ro, rd, vec2(-0.94, -1.52), 0.14, 1.28, 1.82, 5, best);
        hit_sphere(ro, rd, vec3(-0.94, 1.82, -1.52), 0.14, 5, best);

        return best;
    }

    // Dramatic Pandora desert sky: amber horizon fading into teal zenith, mesas & giant moon!
    vec3 eval_sky(vec3 rd) {
        float h = clamp(rd.y * 2.4, 0.0, 1.0);
        vec3 horiz = vec3(0.99, 0.78, 0.48);
        vec3 mid   = vec3(0.94, 0.62, 0.42);
        vec3 zen   = vec3(0.18, 0.56, 0.68);
        vec3 col = mix(horiz, mid, smoothstep(0.0, 0.22, h));
        col = mix(col, zen, smoothstep(0.16, 0.92, h));

        // Giant faded Pandora-style moon looming softly in the upper sky.
        vec3 moon_dir = normalize(vec3(0.45, 0.28, -0.85));
        float md = acos(clamp(dot(rd, moon_dir), -1.0, 1.0));
        if (md < 0.145) {
            float m_edge = smoothstep(0.145, 0.136, md);
            float crater = noise2(vec2(rd.x, rd.y) * 32.0);
            vec3 moon_c = mix(vec3(0.84, 0.80, 0.72), vec3(0.98, 0.92, 0.78), smoothstep(0.35, 0.65, crater));
            // Subtle crescent ink rim on the moon.
            float crescent = smoothstep(-0.04, 0.05, rd.x - moon_dir.x + 0.02);
            col = mix(col, mix(col * 0.88, moon_c, 0.35 + 0.65 * crescent), m_edge * 0.65);
        }

        // Stylized flat desert clouds.
        if (rd.y > 0.05) {
            vec2 cuv = rd.xz / (rd.y + 0.22) * 0.45;
            float cl = noise2(cuv * 1.6) * 0.65 + noise2(cuv * 3.8 + 4.2) * 0.35;
            float cm = smoothstep(0.55, 0.59, cl) * smoothstep(0.06, 0.20, rd.y);
            col = mix(col, vec3(1.0, 0.92, 0.78), cm * 0.55);
        }

        // Layered distant Pandora red-rock flat-topped mesas!
        float bearing = atan(rd.x, rd.z);
        float mesa_far = 0.045 * clamp(2.8 * sin(bearing * 3.0 + 1.1) - 0.5, 0.0, 1.0)
                       + 0.022 * clamp(3.0 * sin(bearing * 7.0 + 0.4) - 0.2, 0.0, 1.0);
        if (rd.y < mesa_far) {
            float rim_m = smoothstep(0.004, 0.001, abs(rd.y - mesa_far));
            col = mix(vec3(0.86, 0.58, 0.42), vec3(0.76, 0.44, 0.34), clamp((mesa_far - rd.y) / 0.05, 0.0, 1.0));
            col = mix(col, vec3(0.38, 0.20, 0.22), rim_m * 0.45);
        }
        return col;
    }

    // Hand-painted Borderlands textures + inked interior detail lines!
    vec3 paint_prop(Hit h, vec3 p, out float ink_detail) {
        ink_detail = 0.0;
        if (h.id == 1) {
            // Arid Pandora red-ochre desert floor with painted cracks & dusty strata.
            float grit = noise2(p.xz * 7.0) * 0.6 + noise2(p.xz * 22.0) * 0.4;
            float crack_v = abs(fract(p.x * 0.85 + 0.32 * sin(p.z * 1.7)) - 0.5);
            float crack = smoothstep(0.024, 0.010, crack_v) * smoothstep(0.45, 0.75, sin(p.z * 4.5 + p.x * 1.2));
            float pebble = smoothstep(0.78, 0.84, noise2(p.xz * 12.0));
            vec3 sand = mix(vec3(0.84, 0.57, 0.34), vec3(0.95, 0.74, 0.46), 0.35 + 0.65 * grit);
            sand = mix(sand, vec3(0.76, 0.47, 0.29), pebble * 0.55);
            ink_detail = crack * 0.55;
            return mix(sand, vec3(0.56, 0.34, 0.22), crack * 0.7);
        }
        if (h.id == 2) {
            // Explosive red hazard fuel barrel!
            if (h.part == 1) {
                // Steel barrel lid with recessed outer rim & fuel bung cap.
                float r = h.loc.y;
                float rim_line = smoothstep(0.05, 0.015, abs(r - 0.82));
                vec2 bp = vec2(cos(h.loc.x), sin(h.loc.x)) * r - vec2(0.38, 0.22);
                float bung = smoothstep(0.16, 0.13, length(bp));
                float bung_edge = smoothstep(0.035, 0.012, abs(length(bp) - 0.145));
                ink_detail = max(rim_line, bung_edge) * 0.90;
                vec3 lid = mix(vec3(0.60, 0.58, 0.60), vec3(0.38, 0.36, 0.40), bung);
                return lid * (0.90 + 0.14 * noise2(p.xz * 18.0));
            }
            float y = h.loc.y;
            float ang = h.loc.x;
            // Raised rolling ribs around the barrel circumference.
            float rib = min(abs(y - 0.27), abs(y - 0.75));
            float rib_ink = smoothstep(0.022, 0.008, rib);
            // Center bright hazard yellow stripe with crisp black hazard chevrons!
            if (abs(y - 0.51) < 0.125) {
                float border = smoothstep(0.018, 0.006, abs(abs(y - 0.51) - 0.12));
                float chev = fract(ang * 2.55 + y * 3.8);
                bool stripe_blk = chev < 0.32 && abs(y - 0.51) < 0.085;
                ink_detail = max(border, stripe_blk ? 0.92 : 0.0);
                return vec3(0.98, 0.80, 0.22);
            }
            ink_detail = rib_ink * 0.95;
            float scuff = smoothstep(0.72, 0.82, noise2(vec2(ang * 5.0, y * 10.0)));
            return mix(vec3(0.86, 0.21, 0.17), vec3(0.62, 0.14, 0.14), scuff * 0.5);
        }
        if (h.id == 3) {
            // Corrugated industrial Borderlands cargo crate with heavy framing & rivets!
            vec2 fuv = h.loc; // -1..1
            float edge = max(abs(fuv.x), abs(fuv.y));
            bool frame = edge > 0.76;
            float inner_seam = smoothstep(0.045, 0.018, abs(edge - 0.76));
            // Corrugated metal slats inside the crate frame.
            float slat_f = abs(fract(fuv.y * 2.5 + 0.5) - 0.5);
            float slat_ink = (!frame) ? smoothstep(0.075, 0.030, slat_f) * 0.85 : 0.0;
            // Corner bolt heads.
            vec2 corner = abs(fuv) - vec2(0.87, 0.87);
            float rivet = smoothstep(0.065, 0.04, length(corner));
            ink_detail = max(inner_seam * 0.95, max(slat_ink, rivet * 0.85));
            float wear = noise2(fuv * 8.0);
            vec3 crate_c = frame ? vec3(0.56, 0.41, 0.28) : vec3(0.86, 0.62, 0.34);
            // Yellow industrial cargo band across side center.
            if (!frame && h.part == 0 && abs(fuv.x) < 0.22) crate_c = vec3(0.95, 0.77, 0.28);
            return crate_c * (0.90 + 0.14 * wear);
        }
        if (h.id == 4) {
            // Layered desert sandstone boulders with hand-inked cracks.
            float st = abs(fract(h.loc.y * 4.5 + 0.18 * sin(h.loc.x * 3.0)) - 0.5);
            ink_detail = smoothstep(0.045, 0.015, st) * 0.65;
            return mix(vec3(0.76, 0.42, 0.30), vec3(0.86, 0.54, 0.38), noise2(vec2(h.loc.x * 3.0, h.loc.y * 6.0)));
        }
        // 5: Ribbed saguaro cactus with crisp dark hand-inked vertical pleats!
        float rib = abs(fract(h.loc.x * 1.91) - 0.5);
        ink_detail = smoothstep(0.065, 0.025, rib) * 0.88;
        return mix(vec3(0.26, 0.56, 0.28), vec3(0.42, 0.72, 0.34), smoothstep(0.10, 0.35, rib));
    }

    vec3 make_ray(vec2 screen_uv, float turn) {
        float ct = cos(turn);
        float st = sin(turn);
        float cp = cos(0.21);
        float sp = sin(0.21);
        float sx = (screen_uv.x - 0.5) * (160.0 / 120.0);
        float sy = (0.5 - screen_uv.y) * (100.0 / 120.0);
        return normalize(vec3(
            -st * cp + ct * sx - sp * st * sy,
            -sp + cp * sy,
            -ct * cp - st * sx - sp * ct * sy
        ));
    }

    // Real depth + normal discontinuity test between center pixel and neighbor pixel!
    bool is_edge(Hit c, Hit nb, float threshold, bool creases) {
        float dc = (c.id == 0 || c.t > FAR) ? 0.0 : (3.0 / c.t);
        float dn = (nb.id == 0 || nb.t > FAR) ? 0.0 : (3.0 / nb.t);
        if (abs(dc - dn) > threshold) return true;
        if (creases && c.id > 0 && c.id == nb.id && dot(c.n, nb.n) < 0.78) return true;
        return false;
    }

    void main() {
        float threshold = u_frame.y;
        bool creases = u_frame.z > 0.5;
        float turn = u_frame.w;

        vec3 eye = vec3(sin(turn) * 4.65, 1.62, cos(turn) * 4.65);
        vec3 rd = make_ray(uv, turn);
        Hit h = trace_scene(eye, rd);

        // 4 neighbor G-buffer taps (2.1 px step at 960x600 for crisp bold Borderlands ink lines!).
        vec2 step_uv = vec2(2.1 / 960.0, 2.1 / 600.0);
        Hit h_r = trace_scene(eye, make_ray(uv + vec2( step_uv.x, 0.0), turn));
        Hit h_l = trace_scene(eye, make_ray(uv + vec2(-step_uv.x, 0.0), turn));
        Hit h_u = trace_scene(eye, make_ray(uv + vec2(0.0, -step_uv.y), turn));
        Hit h_d = trace_scene(eye, make_ray(uv + vec2(0.0,  step_uv.y), turn));

        bool outline = is_edge(h, h_r, threshold, creases)
                    || is_edge(h, h_l, threshold, creases)
                    || is_edge(h, h_u, threshold, creases)
                    || is_edge(h, h_d, threshold, creases);

        float haze = clamp((h.t - 6.5) / (FAR - 6.5), 0.0, 1.0);
        vec3 col;

        if (h.id == 0 || haze >= 0.999) {
            col = eval_sky(rd);
        } else {
            vec3 p = eye + rd * h.t;
            float light = dot(h.n, SUN_DIR);
            if (light > 0.14) {
                Hit blocker = trace_scene(p + h.n * 0.012, SUN_DIR);
                if (blocker.t < INF) light = 0.0;
            }
            float ink_detail = 0.0;
            vec3 alb = mix(paint_prop(h, p, ink_detail), vec3(0.96, 0.80, 0.58), haze);

            // Crisp 3-band Borderlands cel shading + comic-book diagonal crosshatch shadows!
            if (light > 0.78) {
                col = alb * vec3(1.12, 1.08, 0.98);
            } else if (light > 0.14) {
                col = alb * vec3(0.96, 0.94, 0.92);
            } else {
                // Crisp screen-space comic crosshatch lines inside cast & form shadows!
                vec2 fc = gl_FragCoord.xy;
                float diag1 = abs(fract((fc.x + fc.y) / 7.5) - 0.5);
                float diag2 = abs(fract((fc.x - fc.y) / 7.5) - 0.5);
                float hatch1 = smoothstep(0.14, 0.07, diag1);
                float hatch2 = smoothstep(0.13, 0.06, diag2) * (light < -0.2 ? 0.65 : 0.0);
                float h_mask = clamp(max(hatch1, hatch2), 0.0, 1.0) * (1.0 - haze);
                vec3 shadow_base = alb * vec3(0.56, 0.49, 0.66);
                vec3 shadow_ink  = alb * vec3(0.32, 0.26, 0.42);
                col = mix(shadow_base, shadow_ink, h_mask * 0.82);
            }

            // Apply hand-inked interior surface detail lines (barrel ribs, crate slats, cactus pleats).
            col = mix(col, INK_COL, ink_detail * (1.0 - haze));
        }

        // Bold post-process depth + normal ink outline over the finished cel frame!
        if (outline) {
            col = INK_COL;
        }

        col = clamp(col, 0.0, 1.0);
        col += (hash21(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { u_frame: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "toon-outline" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(TOON_SHADER);
        built = true;
    }
    let threshold = number_control("threshold", 0.03);
    let creases = toggle("creases");
    let turn = if hover { 0.5 + (px - 80.0) / 52.0 * 0.8 } else { 0.5 + 0.35 * sin(time * 0.38) };

    fill_screen(effect, Numbers {
        float4 { time as f32, threshold as f32, if creases { 1.0 } else { 0.0 }, turn as f32 },
    });
}
