namespace ambient_occlusion_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A sunlit 3D studio diorama showing how ambient occlusion and contact shadows ground objects.
// Left of the divider is flat ambient lighting; right of the divider adds smooth SDF occlusion
// and soft contact shadows beneath every base and crease.

let STUDIO_AO = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_frame;  // time, ball_x, split_u, 0
        vec4 u_flags;  // ao_on, contact_on, only_on, 0
        vec4 u_param;  // radius, strength, 0, 0
    };

    const float WALL_Z = 2.55;
    const float MAX_DIST = 26.0;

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
        return noise2(p) * 0.55 + noise2(p * 2.13 + 7.1) * 0.30 + noise2(p * 4.27 + 19.3) * 0.15;
    }

    vec2 rot2(vec2 p, float a) {
        float c = cos(a);
        float s = sin(a);
        return vec2(c * p.x + s * p.y, -s * p.x + c * p.y);
    }

    float sd_rbox(vec3 p, vec3 c, vec3 b, float a, float r) {
        vec3 q = p - c;
        q.xz = rot2(q.xz, a);
        vec3 d = abs(q) - (b - vec3(r));
        return length(max(d, 0.0)) + min(max(d.x, max(d.y, d.z)), 0.0) - r;
    }

    float sd_cyl(vec3 p, vec2 c, float y0, float y1, float r, float bev) {
        float hh = 0.5 * (y1 - y0);
        float ym = 0.5 * (y0 + y1);
        vec2 d = vec2(length(p.xz - c) - (r - bev), abs(p.y - ym) - (hh - bev));
        return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - bev;
    }

    float sd_pillar(vec3 p) {
        vec2 pc = vec2(2.35, 1.50);
        vec2 rel = p.xz - pc;
        float ang = atan(rel.y, rel.x);
        float flute = 0.016 * cos(ang * 12.0);
        float shaft = sd_cyl(p, pc, 0.14, 1.82, 0.365 + flute, 0.015);
        float base1 = sd_cyl(p, pc, 0.0, 0.12, 0.46, 0.02);
        float base2 = sd_cyl(p, pc, 0.10, 0.18, 0.41, 0.02);
        float cap1 = sd_cyl(p, pc, 1.78, 1.88, 0.42, 0.02);
        float cap2 = sd_cyl(p, pc, 1.86, 1.98, 0.48, 0.02);
        return min(min(shaft, min(base1, base2)), min(cap1, cap2));
    }

    // All standing props (used both for raymarching and for contact shadows).
    float map_objects(vec3 p, float bx) {
        float d = sd_rbox(p, vec3(-1.48, 0.50, 0.42), vec3(0.50), 0.30, 0.032);
        d = min(d, sd_rbox(p, vec3(-1.42, 1.30, 0.46), vec3(0.30), -0.25, 0.025));
        d = min(d, sd_rbox(p, vec3(-2.98, 0.40, 1.82), vec3(0.40), 0.12, 0.028));
        d = min(d, length(p - vec3(bx, 0.55, -0.14)) - 0.55);
        d = min(d, sd_pillar(p));
        return d;
    }

    float map_scene(vec3 p, float bx) {
        float d = map_objects(p, bx);
        d = min(d, p.y);
        float wall = WALL_Z - p.z;
        // Subtle baseboard molding where wall meets floor.
        float molding = max(WALL_Z - 0.075 - p.z, p.y - 0.18);
        d = min(d, min(wall, molding));
        return d;
    }

    // Material IDs: 0 floor, 1 wall, 2 molding, 3 crate1, 4 crate2, 5 crate3, 6 ball, 7 pillar
    int map_material(vec3 p, float bx) {
        float best = p.y;
        int id = 0;
        float wall = WALL_Z - p.z;
        if (wall < best) { best = wall; id = 1; }
        float molding = max(WALL_Z - 0.075 - p.z, p.y - 0.18);
        if (molding < best) { best = molding; id = 2; }
        float c1 = sd_rbox(p, vec3(-1.48, 0.50, 0.42), vec3(0.50), 0.30, 0.032);
        if (c1 < best) { best = c1; id = 3; }
        float c2 = sd_rbox(p, vec3(-1.42, 1.30, 0.46), vec3(0.30), -0.25, 0.025);
        if (c2 < best) { best = c2; id = 4; }
        float c3 = sd_rbox(p, vec3(-2.98, 0.40, 1.82), vec3(0.40), 0.12, 0.028);
        if (c3 < best) { best = c3; id = 5; }
        float ball = length(p - vec3(bx, 0.55, -0.14)) - 0.55;
        if (ball < best) { best = ball; id = 6; }
        float pil = sd_pillar(p);
        if (pil < best) { best = pil; id = 7; }
        return id;
    }

    vec3 calc_normal(vec3 p, float bx) {
        vec2 e = vec2(0.0022, -0.0022);
        return normalize(
            e.xyy * map_scene(p + e.xyy, bx) +
            e.yyx * map_scene(p + e.yyx, bx) +
            e.yxy * map_scene(p + e.yxy, bx) +
            e.xxx * map_scene(p + e.xxx, bx)
        );
    }

    // Smooth multi-scale SDF Ambient Occlusion along surface normal plus two angled crease taps.
    float calc_ao(vec3 p, vec3 n, float rad, float bx) {
        float occ = 0.0;
        float wsum = 0.0;
        float w = 1.0;
        for (int i = 0; i < 6; i++) {
            float fi = float(i + 1) / 6.0;
            float h = 0.022 + rad * fi * (0.55 + 0.45 * fi);
            float d = map_scene(p + n * h, bx);
            occ += w * clamp((h - d) / h, 0.0, 1.0);
            wsum += w;
            w *= 0.78;
        }
        // Two gentle tangent-tilted horizon checks to enrich floor-wall and stacked-crate crevices.
        vec3 up_ref = abs(n.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
        vec3 t1 = normalize(cross(up_ref, n));
        vec3 t2 = cross(n, t1);
        float h2 = 0.04 + rad * 0.42;
        float d1 = map_scene(p + normalize(n + t1 * 0.55) * h2, bx);
        float d2 = map_scene(p + normalize(n - t1 * 0.55) * h2, bx);
        float d3 = map_scene(p + normalize(n + t2 * 0.55) * h2, bx);
        float d4 = map_scene(p + normalize(n - t2 * 0.55) * h2, bx);
        float side_occ = 0.25 * (
            clamp((h2 - d1) / h2, 0.0, 1.0) +
            clamp((h2 - d2) / h2, 0.0, 1.0) +
            clamp((h2 - d3) / h2, 0.0, 1.0) +
            clamp((h2 - d4) / h2, 0.0, 1.0)
        );
        return clamp((occ / wsum) * 0.72 + side_occ * 0.38, 0.0, 1.0);
    }

    vec3 crate_albedo(vec3 p, vec3 c, float half_sz, float ang, vec3 n) {
        vec3 q = p - c;
        q.xz = rot2(q.xz, ang);
        vec3 u = q / half_sz; // -1..1
        vec2 face_uv;
        vec3 ln = n;
        ln.xz = rot2(ln.xz, ang);
        if (abs(ln.y) > 0.6) face_uv = u.xz;
        else if (abs(ln.x) > 0.6) face_uv = u.zy;
        else face_uv = u.xy;

        // Recessed wooden border frame + slatted inner planks + wood grain.
        float border = max(abs(face_uv.x), abs(face_uv.y));
        bool frame = border > 0.78;
        float plank_id = floor((face_uv.y + 1.0) * 2.5);
        float plank_seam = smoothstep(0.035, 0.075, abs(fract((face_uv.y + 1.0) * 2.5) - 0.5) * 2.0);
        float diag = abs(face_uv.x + face_uv.y * 0.92);
        bool brace = !frame && diag < 0.14;

        float grain_coord = frame ? (abs(face_uv.x) > abs(face_uv.y) ? face_uv.y : face_uv.x) : face_uv.x;
        float grain_perp = frame ? (abs(face_uv.x) > abs(face_uv.y) ? face_uv.x : face_uv.y) : face_uv.y;
        float g = fbm(vec2(grain_coord * 2.2 + plank_id * 3.1, grain_perp * 14.0));
        float rings = 0.5 + 0.5 * sin(grain_perp * 26.0 + g * 5.0);

        vec3 warm_wood = mix(vec3(0.76, 0.49, 0.24), vec3(0.89, 0.64, 0.36), 0.45 * g + 0.55 * rings);
        vec3 frame_wood = mix(vec3(0.68, 0.41, 0.19), vec3(0.80, 0.53, 0.27), g);
        vec3 col = (frame || brace) ? frame_wood : warm_wood * (0.74 + 0.26 * plank_seam);

        // Dark groove separating outer frame from inner planks.
        if (abs(border - 0.78) < 0.035) col *= 0.62;
        if (!frame && abs(diag - 0.14) < 0.025) col *= 0.68;

        // Subtle brass nail heads in frame corners.
        vec2 nail_p = abs(face_uv) - vec2(0.88, 0.88);
        if (length(nail_p) < 0.042) col = vec3(0.32, 0.26, 0.20);
        return col;
    }

    vec3 surface_material(int id, vec3 p, vec3 n, float bx, out float gloss) {
        gloss = 0.08;
        if (id == 0) {
            // Warm ceramic studio tiles with soft grout lines and micro-speckle.
            vec2 tc = p.xz * 0.75;
            vec2 tile_id = floor(tc);
            vec2 tf = fract(tc);
            float edge = min(min(tf.x, 1.0 - tf.x), min(tf.y, 1.0 - tf.y));
            float grout = smoothstep(0.018, 0.042, edge);
            float alt = mod(tile_id.x + tile_id.y, 2.0);
            float var_t = hash21(tile_id) * 0.055;
            float stone = fbm(p.xz * 3.8);
            vec3 c_light = vec3(0.91, 0.85, 0.73) - vec3(var_t);
            vec3 c_warm = vec3(0.85, 0.78, 0.64) - vec3(var_t);
            vec3 tile_col = mix(c_warm, c_light, alt) * (0.94 + 0.10 * stone);
            vec3 grout_col = vec3(0.64, 0.57, 0.46);
            gloss = mix(0.02, 0.24, grout);
            return mix(grout_col, tile_col, grout);
        }
        if (id == 1) {
            // Painted slate-indigo studio brick wall.
            float row = floor(p.y * 2.8);
            vec2 buv = vec2(p.x * 1.35 + mod(row, 2.0) * 0.5, p.y * 2.8);
            vec2 bid = floor(buv);
            vec2 bf = fract(buv);
            float gx = smoothstep(0.022, 0.055, min(bf.x, 1.0 - bf.x));
            float gy = smoothstep(0.045, 0.095, min(bf.y, 1.0 - bf.y));
            float mask = gx * gy;
            float bv = hash21(bid);
            float rough = fbm(p.xy * 6.5);
            vec3 brick = mix(vec3(0.56, 0.62, 0.80), vec3(0.67, 0.73, 0.89), bv) * (0.92 + 0.14 * rough);
            vec3 mortar = vec3(0.42, 0.47, 0.64);
            gloss = 0.04;
            return mix(mortar, brick, mask);
        }
        if (id == 2) {
            gloss = 0.14;
            return vec3(0.76, 0.78, 0.88) * (0.96 + 0.06 * fbm(p.xy * 8.0));
        }
        if (id == 3) { gloss = 0.12; return crate_albedo(p, vec3(-1.48, 0.50, 0.42), 0.50, 0.30, n); }
        if (id == 4) { gloss = 0.12; return crate_albedo(p, vec3(-1.42, 1.30, 0.46), 0.30, -0.25, n); }
        if (id == 5) { gloss = 0.12; return crate_albedo(p, vec3(-2.98, 0.40, 1.82), 0.40, 0.12, n); }
        if (id == 6) {
            // Rolling glossy 6-panel striped beach ball.
            vec3 lp = (p - vec3(bx, 0.55, -0.14)) / 0.55;
            float roll = -(bx - 0.35) / 0.55;
            lp.xy = rot2(lp.xy, roll);
            lp.yz = rot2(lp.yz, 0.38);
            float polar = length(lp.xz);
            float ang = atan(lp.z, lp.x);
            float seg = floor(mod((ang / 6.2831853 + 1.0) * 6.0, 6.0));
            vec3 c0 = vec3(0.95, 0.27, 0.30); // coral red
            vec3 c1 = vec3(0.98, 0.96, 0.90); // warm white
            vec3 c2 = vec3(0.99, 0.78, 0.22); // sunlit gold
            vec3 c3 = vec3(0.16, 0.68, 0.74); // vibrant teal
            vec3 panel = (seg < 0.5) ? c0 : (seg < 1.5) ? c1 : (seg < 2.5) ? c2 :
                         (seg < 3.5) ? c1 : (seg < 4.5) ? c3 : c1;
            // Polar button caps + subtle panel seam darkening.
            float seam = smoothstep(0.015, 0.055, abs(fract((ang / 6.2831853 + 1.0) * 6.0) - 0.5) * 2.0);
            panel *= (0.86 + 0.14 * seam);
            if (polar < 0.24) panel = vec3(0.98, 0.95, 0.88);
            if (abs(polar - 0.24) < 0.018) panel *= 0.65;
            gloss = 0.85;
            return panel;
        }
        // Fluted jade-cream marble pillar.
        float vein = sin(p.y * 5.2 + fbm(p.xz * 4.5 + p.y * 1.4) * 5.5);
        float vm = smoothstep(0.55, 0.95, abs(vein));
        vec3 base_m = mix(vec3(0.32, 0.70, 0.63), vec3(0.62, 0.86, 0.80), vm * 0.65 + 0.35 * fbm(p.xy * 3.0));
        gloss = 0.45;
        return base_m;
    }

    void main() {
        float bx = u_frame.y;
        float split_u = u_frame.z;
        bool ao_on = u_flags.x > 0.5;
        bool contact_on = u_flags.y > 0.5;
        bool only_on = u_flags.z > 0.5;
        float rad = u_param.x;
        float str = u_param.y;

        // Camera framing the sunlit studio diorama cleanly.
        vec2 sc = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        vec3 eye = vec3(0.0, 2.95, -4.55);
        vec3 tgt = vec3(0.0, 0.35, 0.55);
        vec3 fwd = normalize(tgt - eye);
        vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
        vec3 up = cross(fwd, right);
        vec3 rd = normalize(fwd * 1.08 + right * sc.x + up * sc.y);

        // Raymarch scene.
        float t = 0.0;
        bool hit = false;
        for (int i = 0; i < 68; i++) {
            vec3 p = eye + rd * t;
            float d = map_scene(p, bx);
            if (d < 0.0018) { hit = true; break; }
            t += d;
            if (t > MAX_DIST) break;
        }

        vec3 sun_dir = normalize(vec3(-0.52, 0.82, -0.40));
        vec3 col = mix(vec3(0.76, 0.81, 0.93), vec3(0.62, 0.69, 0.86), clamp(uv.y, 0.0, 1.0));
        bool fixed_side = uv.x >= split_u;

        if (hit) {
            vec3 p = eye + rd * t;
            vec3 n = calc_normal(p, bx);
            int id = map_material(p, bx);
            float gloss = 0.0;
            vec3 alb = surface_material(id, p, n, bx, gloss);

            // Flat ambient sky + warm directional key (intentionally NO cast shadow so AO & contact shine).
            vec3 sky_col = mix(vec3(0.56, 0.60, 0.72), vec3(0.86, 0.88, 0.94), 0.5 + 0.5 * n.y);
            float ndotl = max(0.0, dot(n, sun_dir));
            vec3 key_col = vec3(1.06, 0.98, 0.86) * (0.46 * ndotl);

            float occ = 1.0;
            float blob = 1.0;

            if (fixed_side) {
                if (ao_on) {
                    float aov = calc_ao(p, n, rad, bx);
                    occ = 1.0 - clamp(str * aov * 0.98, 0.0, 0.96);
                }
                if (contact_on) {
                    // Ground contact shadow blob right under all standing objects.
                    if (id == 0) {
                        float obj_d = map_objects(vec3(p.x, 0.24, p.z), bx);
                        float ball_d = length(p.xz - vec2(bx, -0.14)) - 0.16;
                        float near_d = min(obj_d, max(ball_d, 0.0));
                        blob = 1.0 - clamp(str, 0.0, 1.35) * 0.48 * exp(-max(near_d, 0.0) * 6.2);
                    } else if (id == 3 && n.y > 0.7) {
                        // Contact shadow of upper crate resting on the lower crate.
                        float top_d = sd_rbox(vec3(p.x, 1.16, p.z), vec3(-1.42, 1.30, 0.46), vec3(0.30), -0.25, 0.025);
                        blob = 1.0 - clamp(str, 0.0, 1.35) * 0.46 * exp(-max(top_d, 0.0) * 8.5);
                    }
                }
            }

            // Soft specular highlight on glossy surfaces (beach ball, polished marble, ceramic tiles).
            vec3 hvec = normalize(sun_dir - rd);
            float spec_pow = mix(18.0, 96.0, gloss);
            float spec = pow(max(dot(n, hvec), 0.0), spec_pow) * gloss * 0.55;
            float fres = pow(max(1.0 - clamp(dot(n, -rd), 0.0, 1.0), 0.0), 4.0) * gloss * 0.28;

            vec3 lit = (sky_col * (0.76 * occ) + key_col * (0.36 + 0.64 * occ)) * blob;
            col = alb * lit + vec3(1.0, 0.98, 0.92) * (spec + fres) * (0.35 + 0.65 * occ) * blob;

            if (only_on && fixed_side) {
                float v = clamp(occ * blob, 0.0, 1.0);
                col = mix(vec3(0.06, 0.07, 0.10), vec3(0.96, 0.96, 0.98), v);
            }
        }

        // Subtle filmic curve + gentle vignette.
        col = col / (col * 0.22 + vec3(0.86));
        col = clamp(col, 0.0, 1.0);

        // Razor-sharp HD split divider line.
        float dx_px = abs(uv.x - split_u) * 960.0;
        float shadow_line = smoothstep(5.5, 1.8, dx_px);
        float core_line = smoothstep(2.0, 0.7, dx_px);
        col = mix(col, col * 0.35, shadow_line * 0.65);
        col = mix(col, vec3(0.99, 0.99, 1.0), core_line);

        col += (hash21(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { u_frame: float4, u_flags: float4, u_param: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "ambient-occlusion" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(STUDIO_AO);
        built = true;
    }
    let ao_on = toggle("ao");
    let contact_on = toggle("contact");
    let only_on = toggle("only");
    let radius = number_control("radius", 0.6);
    let strength = number_control("strength", 1.0);
    let ball_x = 0.35 + 0.75 * sin(time * 0.7);
    let split_u = if hover { clamp(px / 160.0, 0.0, 1.0) } else { 0.5 + 0.3125 * sin(time * 0.45 + 0.6) };

    fill_screen(effect, Numbers {
        float4 { time as f32, ball_x as f32, split_u as f32, 0.0 },
        float4 {
            if ao_on { 1.0 } else { 0.0 },
            if contact_on { 1.0 } else { 0.0 },
            if only_on { 1.0 } else { 0.0 },
            0.0,
        },
        float4 { radius as f32, strength as f32, 0.0, 0.0 },
    });
}
