namespace dramatic_lighting_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// INSIDE-style dark brutalist interior rendered at 960x600 on the GPU.
// Towering concrete columns, dusty floor, crates, a sneaking red-shirted character,
// a sweeping volumetric spotlight cone casting sharp column shadows, drifting dust motes,
// and crisp cold rim lighting.

let DRAMATIC_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_fig;    // time, fig_x, dir, phase
        vec4 u_lamp;   // lamp_x, lamp_y, amb, 0
        vec4 u_flags;  // key_on, rim_on, fog_on, 0
    };

    const float FLOOR_Y = 66.0;
    const float SLOPE_Z = 0.45;
    const float FAR_Z = 80.0;
    const float FIG_Z = 24.0;
    const float LAMP_Z = 27.0;

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float vnoise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(
            mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
            mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x),
            u.y
        );
    }

    float fbm(vec2 p) {
        float v = 0.0;
        float a = 0.5;
        mat2 m = mat2(0.8, 0.6, -0.6, 0.8);
        for (int i = 0; i < 3; i++) {
            v += a * vnoise(p);
            p = m * p * 2.04 + vec2(7.3, 11.1);
            a *= 0.5;
        }
        return v;
    }

    // Soft cylinder occlusion test against the 6 towering columns, 2 crates, and the character.
    // Returns 0.0 (unblocked) to 1.0 (fully in shadow).
    float blocked_occ(vec3 pt, vec3 lp, float fx, float softness) {
        const float OX[8] = float[8](20.0, 64.0, 108.0, 150.0, 44.0, 126.0, 96.0, 10.0);
        const float OZ[8] = float[8](3.0, 3.0, 3.0, 3.0, 40.0, 40.0, 52.0, 48.0);
        const float OR[8] = float[8](5.2, 5.2, 5.2, 5.2, 6.6, 7.0, 7.0, 6.0);
        const float OH[8] = float[8](140.0, 140.0, 140.0, 140.0, 140.0, 140.0, 10.5, 8.5);

        vec3 d = lp - pt;
        float a = dot(d.xz, d.xz);
        if (a < 0.0001) return 0.0;
        float occ = 0.0;

        for (int i = 0; i < 9; i++) {
            float cx = (i < 8) ? OX[i] : fx;
            float cz = (i < 8) ? OZ[i] : FIG_Z;
            float r = (i < 8) ? OR[i] : 4.6;
            float top = (i < 8) ? OH[i] : 34.0;

            vec2 o = pt.xz - vec2(cx, cz);
            float b = dot(o, d.xz);
            float t_closest = clamp(-b / a, 0.0, 1.0);
            if (t_closest > 0.03 && t_closest < 0.99) {
                vec2 closest = o + d.xz * t_closest;
                float dist = length(closest);
                float h_at = pt.y + d.y * t_closest;
                if (h_at > -0.2 && h_at < top) {
                    float pen = softness * (0.5 + 1.8 * t_closest);
                    float hit = 1.0 - smoothstep(r - pen, r + pen, dist);
                    float top_fade = 1.0 - smoothstep(top - 1.2, top + 0.4, h_at);
                    occ = max(occ, hit * top_fade);
                    if (occ > 0.99) return 1.0;
                }
            }
        }
        return occ;
    }

    float spot_beam(vec3 pt, vec3 lp, vec3 aim) {
        vec3 v = pt - lp;
        float vl = max(length(v), 0.001);
        vec3 w = normalize(aim - lp);
        float c = dot(v / vl, w);
        float cone = smoothstep(0.64, 0.87, c);
        float falloff = 1.0 / (1.0 + (vl / 76.0) * (vl / 76.0));
        return cone * falloff;
    }

    // 3D rounded capsule part in screen space (returns normal xyz, with z > 0 inside).
    vec4 capsule_part(vec2 p, vec2 a, vec2 b, float r) {
        vec2 pa = p - a;
        vec2 ba = b - a;
        float l2 = dot(ba, ba);
        float h = (l2 > 0.0001) ? clamp(dot(pa, ba) / l2, 0.0, 1.0) : 0.0;
        vec2 q = pa - ba * h;
        float d2 = dot(q, q);
        float rr = r * r;
        if (d2 >= rr) return vec4(0.0, 0.0, 0.0, 0.0);
        float nz = sqrt(max(1.0 - d2 / rr, 0.0));
        // Anti-aliased coverage near rim.
        float cov = smoothstep(r, r - 0.35, sqrt(d2));
        return vec4(q.x / r, -q.y / r, nz, cov);
    }

    void main() {
        float t = u_fig.x;
        float fx = u_fig.y;
        float dir = u_fig.z;
        float phase = u_fig.w;

        float lx = u_lamp.x;
        float ly = u_lamp.y;
        float amb = u_lamp.z;

        bool key_on = u_flags.x > 0.5;
        bool rim_on = u_flags.y > 0.5;
        bool fog_on = u_flags.z > 0.5;

        vec2 p = uv * vec2(160.0, 100.0);

        float kh = FLOOR_Y + LAMP_Z * SLOPE_Z - ly;
        vec3 lp = vec3(lx, kh, LAMP_Z);
        vec3 aim = vec3(fx, 10.5, FIG_Z);

        // 1. Find nearest surface along the view ray.
        float z = 0.0;
        float h = 0.0;
        vec3 n = vec3(0.0, 0.0, 1.0);
        int kind = 0; // 0 wall, 1 floor, 2 column, 3 crate, 4 character
        vec2 suv = p;

        if (p.y >= FLOOR_Y) {
            z = (p.y - FLOOR_Y) / SLOPE_Z;
            h = 0.0;
            n = vec3(0.0, 1.0, 0.0);
            kind = 1;
            suv = vec2(p.x, z);
        } else {
            h = FLOOR_Y - p.y;
            suv = vec2(p.x, h);
        }

        // Towering brutalist concrete columns & industrial crates.
        const float OX[8] = float[8](20.0, 64.0, 108.0, 150.0, 44.0, 126.0, 96.0, 10.0);
        const float OZ[8] = float[8](3.0, 3.0, 3.0, 3.0, 40.0, 40.0, 52.0, 48.0);
        const float OR[8] = float[8](5.2, 5.2, 5.2, 5.2, 6.6, 7.0, 7.0, 6.0);
        const float OH[8] = float[8](140.0, 140.0, 140.0, 140.0, 140.0, 140.0, 10.5, 8.5);

        for (int i = 0; i < 8; i++) {
            float dx = p.x - OX[i];
            float rad = OR[i];
            if (i < 6) {
                // Slight plinth widening near floor for architectural weight.
                float approx_hh = FLOOR_Y + (OZ[i] + rad) * SLOPE_Z - p.y;
                float plinth = step(approx_hh, 4.5) * 0.7;
                float r_eff = rad + plinth;
                if (abs(dx) < r_eff) {
                    float u = dx / r_eff;
                    float cn = sqrt(max(1.0 - u * u, 0.0));
                    float zz = OZ[i] + cn * r_eff;
                    float hh = FLOOR_Y + zz * SLOPE_Z - p.y;
                    if (hh > 0.0 && hh < OH[i] && zz > z) {
                        z = zz;
                        h = hh;
                        n = normalize(vec3(u, plinth > 0.1 && abs(hh - 4.5) < 0.7 ? 0.45 : 0.0, cn));
                        kind = 2;
                        suv = vec2(dx, hh);
                    }
                }
            } else {
                // Beveled industrial crate (front & top face).
                if (abs(dx) < rad) {
                    float zz = OZ[i] + rad;
                    float hh = FLOOR_Y + zz * SLOPE_Z - p.y;
                    if (hh > 0.0 && hh < OH[i] && zz > z) {
                        z = zz;
                        h = hh;
                        vec3 cn3 = vec3(0.0, 0.0, 1.0);
                        if (abs(dx) > rad - 1.2) cn3 = normalize(vec3(sign(dx) * 0.65, 0.0, 0.76));
                        if (hh > OH[i] - 1.4) cn3 = normalize(vec3(cn3.x, 0.72, 0.68));
                        n = cn3;
                        kind = 3;
                        suv = vec2(dx, hh);
                    }
                }
            }
        }

        // Sneaking / walking character (INSIDE red-shirted boy) at depth FIG_Z.
        float y0 = FLOOR_Y + FIG_Z * SLOPE_Z;
        float sw = 4.4 * sin(phase);
        float bob = abs(cos(phase)) * 0.8;
        float hunch = dir * 1.1;
        float hip_y = y0 - 14.0 - bob;
        float neck_y = y0 - 24.4 - bob;

        int fm = 0; // 1 skin, 2 red shirt, 3 dark trousers/boots, 4 hair
        vec4 best_f = vec4(0.0);

        // Back leg.
        vec4 leg_b = capsule_part(p, vec2(fx - 1.8, hip_y), vec2(fx - 1.8 - sw, y0 - 0.8), 2.55);
        if (leg_b.z > 0.0) { best_f = leg_b; fm = 3; }
        // Front leg.
        vec4 leg_f = capsule_part(p, vec2(fx + 1.8, hip_y), vec2(fx + 1.8 + sw, y0 - 0.8), 2.65);
        if (leg_f.z > best_f.z) { best_f = leg_f; fm = 3; }
        // Torso (iconic muted crimson shirt, slight sneaking forward lean).
        vec4 torso = capsule_part(p, vec2(fx + hunch, neck_y), vec2(fx, hip_y + 1.2), 5.35);
        if (torso.z > 0.0) { best_f = torso; fm = 2; }
        // Head & dark tousled hair.
        vec2 head_c = vec2(fx + hunch * 1.35, neck_y - 5.8);
        vec4 head = capsule_part(p, head_c, head_c + vec2(0.0, 0.3), 4.65);
        if (head.z > 0.0) {
            best_f = head;
            fm = 1;
            float hair_line = head_c.y - 0.9 + 0.7 * sin((p.x - head_c.x) * 1.4);
            if (p.y < hair_line || (p.x - head_c.x) * dir < -0.6) fm = 4;
        }
        // Swinging front arm in crimson sleeve.
        vec4 arm = capsule_part(p, vec2(fx + hunch + dir * 0.4, neck_y + 1.6),
                                vec2(fx + hunch + dir * 0.4 - 0.48 * sw, hip_y + 2.2), 2.15);
        if (arm.z > 0.0 && (fm == 2 || fm == 0)) {
            best_f = arm;
            fm = (p.y > hip_y + 0.6) ? 1 : 2;
        }

        float fz = FIG_Z + best_f.z * 5.2;
        if (fm > 0 && fz > z) {
            z = fz;
            n = normalize(best_f.xyz);
            h = y0 - p.y;
            kind = 4;
        }

        // 2. Rich brutalist concrete, floor, crate & character albedos.
        vec3 albedo = vec3(0.4);
        float spec_pow = 16.0;
        float spec_amt = 0.05;
        if (kind == 0) {
            // Back poured-concrete brutalist wall with block seams, tie holes & grime.
            float row = floor(h / 12.0);
            float bx = (p.x + 6.0 * mod(row, 2.0)) / 14.0;
            float bh = fract(h / 12.0);
            float bw = fract(bx);
            float joint = smoothstep(0.02, 0.06, bh) * smoothstep(0.018, 0.05, bw);
            float blk = 0.84 + 0.16 * hash12(vec2(floor(bx), row));
            float gr = fbm(vec2(p.x * 0.09, h * 0.09));
            float base_damp = smoothstep(0.0, 14.0, h);
            float ceiling_g = step(56.0, h);
            albedo = vec3(0.38, 0.42, 0.41) * blk * (0.78 + 0.36 * gr) * (0.76 + 0.24 * joint);
            albedo *= (0.74 + 0.26 * base_damp) * (1.0 - 0.28 * ceiling_g);
        } else if (kind == 1) {
            // Dusty concrete/plank floor with subtle specular sheen.
            float plank = floor(p.x / 10.5);
            float px_f = fract(p.x / 10.5);
            float pz_f = fract(z / 16.0);
            float seam = smoothstep(0.02, 0.06, px_f) * smoothstep(0.015, 0.05, pz_f);
            float dust = fbm(vec2(p.x * 0.10, z * 0.09));
            float tone = 0.82 + 0.18 * hash12(vec2(plank, floor(z / 16.0)));
            albedo = vec3(0.31, 0.30, 0.29) * tone * (0.78 + 0.38 * dust) * (0.78 + 0.22 * seam);
            spec_pow = 28.0;
            spec_amt = 0.16 * (0.5 + 0.5 * dust);
            // Soft ground contact shadow beneath the sneaking character & columns.
            vec2 cs = vec2((p.x - fx) / 7.5, (z - FIG_Z) / 6.5);
            albedo *= 1.0 - 0.55 * exp(-dot(cs, cs) * 1.4);
        } else if (kind == 2) {
            // Towering vertical concrete column with formwork rings & subtle vertical wear.
            float ring = smoothstep(0.04, 0.12, fract(h / 14.0));
            float gr = fbm(vec2(suv.x * 0.24, h * 0.08));
            albedo = vec3(0.46, 0.45, 0.42) * (0.80 + 0.34 * gr) * (0.88 + 0.12 * ring);
            spec_amt = 0.08;
        } else if (kind == 3) {
            // Wooden industrial crate with plank lines & metal edge framing.
            float slat = smoothstep(0.05, 0.12, fract(suv.y / 3.0));
            float gr = 0.85 + 0.24 * fbm(vec2(suv.x * 0.35, suv.y * 0.25));
            albedo = vec3(0.50, 0.40, 0.30) * gr * (0.84 + 0.16 * slat);
            if (abs(suv.x) > 5.0 || suv.y < 1.2) albedo = vec3(0.24, 0.26, 0.27);
        } else {
            // INSIDE boy: pale skin, iconic muted crimson shirt, dark trousers, black hair.
            if (fm == 1) albedo = vec3(0.62, 0.47, 0.38);
            else if (fm == 2) albedo = vec3(0.84, 0.14, 0.12);
            else if (fm == 3) albedo = vec3(0.13, 0.14, 0.17);
            else albedo = vec3(0.06, 0.06, 0.07);
            spec_amt = (fm == 2) ? 0.08 : 0.04;
        }

        vec3 surf_p = vec3(p.x, (kind == 1) ? 0.0 : h, z);

        // 3. Lighting: flat cool ambient + warm sweeping spotlight key + crisp steel-blue rim.
        vec3 lit = vec3(0.75, 0.85, 1.0) * amb;
        vec3 spec_col = vec3(0.0);

        if (key_on) {
            vec3 to_l = lp - surf_p;
            float dist_l = max(length(to_l), 0.001);
            vec3 ldir = to_l / dist_l;
            float diff = max(dot(n, ldir), 0.0);
            float sp = spot_beam(surf_p, lp, aim);
            float k_int = diff * sp * 3.6;
            float shadow = 0.0;
            if (sp > 0.001) {
                shadow = blocked_occ(surf_p + n * 0.45 + vec3(0.0, 0.35, 0.0), lp, fx, 0.35);
            }
            float vis = 1.0 - shadow;
            vec3 key_tint = vec3(1.0, 0.76, 0.45);
            lit += key_tint * k_int * vis;

            // Subtle Blinn-Phong specular highlight on floor & concrete edges.
            vec3 hvec = normalize(ldir + vec3(0.0, 0.0, 1.0));
            float spc = pow(max(dot(n, hvec), 0.0), spec_pow) * spec_amt * sp * vis * 2.2;
            spec_col += key_tint * spc;
        }

        vec3 col = albedo * lit + spec_col;

        // Cold steel-blue rim backlight separating character, columns, and crates from gloom.
        if (rim_on && kind >= 2) {
            float fres = pow(max(1.0 - clamp(n.z, 0.0, 1.0), 0.0), 1.85);
            float top_w = 0.58 + 0.42 * clamp(n.y + 0.35, 0.0, 1.0);
            float rim_k = fres * top_w * (kind == 4 ? 1.85 : 1.35);
            col += rim_k * (vec3(0.32, 0.54, 0.70) + 0.42 * albedo);
        }

        // 4. Volumetric fog raymarch through the spotlight cone + backlit drifting dust motes.
        if (fog_on) {
            const int STEPS = 32;
            float span = max(FAR_Z - z, 0.0);
            float step_z = span / float(STEPS);
            float jitter = hash12(gl_FragCoord.xy + vec2(t * 7.3, 19.1));
            float beam_sum = 0.0;

            if (key_on && span > 0.1) {
                for (int s = 0; s < STEPS; s++) {
                    float sz = z + (float(s) + jitter) * step_z;
                    float sh = FLOOR_Y + sz * SLOPE_Z - p.y;
                    if (sh > 0.0) {
                        vec3 q = vec3(p.x, sh, sz);
                        float sp = spot_beam(q, lp, aim);
                        if (sp > 0.001) {
                            float occ = blocked_occ(q, lp, fx, 0.25);
                            float fog_tex = 0.78 + 0.42 * vnoise(vec2(p.x * 0.04 - t * 0.12, sz * 0.05 + sh * 0.03));
                            beam_sum += sp * (1.0 - occ) * fog_tex;
                        }
                    }
                }
            }

            float haze = 1.0 - exp(-0.0065 * span);
            float beam = beam_sum * step_z * 0.0125;
            col = col * (1.0 - haze * 0.42) + haze * vec3(0.09, 0.12, 0.16) * (0.05 + amb);
            col += beam * vec3(1.0, 0.78, 0.48);

            // Drifting dust motes illuminated specifically where the volumetric beam reaches them!
            if (key_on && beam > 0.015) {
                vec2 mp = p + vec2(-t * 2.1, t * 0.85);
                vec2 mc = floor(mp / 9.5);
                vec2 ml = fract(mp / 9.5) * 9.5;
                float mh = hash12(mc + 43.1);
                if (mh > 0.52) {
                    vec2 ctr = vec2(hash12(mc + 5.7), hash12(mc + 19.3)) * 7.0 + 1.2;
                    ctr += vec2(sin(t * 1.1 + mh * 20.0), cos(t * 0.9 + mh * 14.0)) * 0.8;
                    float dm = length(ml - ctr);
                    float mote = smoothstep(0.38, 0.07, dm) * (0.45 + 0.55 * sin(t * 3.1 + mh * 29.0));
                    col += vec3(1.0, 0.88, 0.66) * mote * clamp(beam * 3.2, 0.0, 1.2);
                }
            }
        }

        // 5. Hanging industrial lamp cord, fixture shade, and glowing tungsten bulb.
        if (LAMP_Z > z) {
            // Cord dropping from ceiling to lamp shade.
            if (p.y < ly - 1.4 && abs(p.x - lx) < 0.45) {
                col = mix(col, vec3(0.04, 0.045, 0.05), 1.0 - smoothstep(0.18, 0.42, abs(p.x - lx)));
            }
            // Conical industrial metal hood above bulb.
            float hood_y = p.y - (ly - 2.0);
            if (hood_y > 0.0 && hood_y < 2.2) {
                float hw = 1.0 + hood_y * 1.35;
                if (abs(p.x - lx) < hw) {
                    col = vec3(0.07, 0.08, 0.09);
                }
            }
            if (key_on) {
                vec2 gd = p - vec2(lx, ly + 0.4);
                float d2 = dot(gd, gd);
                float bulb = exp(-d2 / 3.8) * 2.8 + (fog_on ? exp(-d2 / 110.0) * 0.55 : 0.0);
                col += vec3(1.0, 0.86, 0.58) * bulb;
            }
        }

        // Cinema vignette & smooth filmic tone map.
        vec2 vp = (p - vec2(80.0, 50.0)) / vec2(100.0, 70.0);
        float vig = clamp(1.10 - 0.50 * dot(vp, vp), 0.26, 1.0);
        col *= vig;
        col = col / (1.0 + 0.52 * col);
        col = pow(max(col, vec3(0.0)), vec3(0.84));
        col += (hash12(gl_FragCoord.xy + 17.0) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_fig: float4,
    u_lamp: float4,
    u_flags: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;
var lamp_x = 40.0;
var lamp_y = 10.0;

export "dramatic-lighting" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(DRAMATIC_FS);
        built = true;
    }

    let amb = number_control("ambient", 0.08);
    let key_on = toggle("key");
    let rim_on = toggle("rim");
    let fog_on = toggle("fog");

    // The figure walks back and forth. The lamp hangs up and to its left, and pointing moves it.
    let walk_a = time * 0.22;
    let fig_x = 80.0 + 42.0 * sin(walk_a);
    let dir = if cos(walk_a) >= 0.0 { 1.0 } else { -1.0 };
    let phase = time * 6.0;

    let tx = if hover { px } else { fig_x - 30.0 + 10.0 * sin(time * 0.5) };
    let ty = if hover { py } else { 9.0 + 3.0 * sin(time * 0.7) };
    let k = min(1.0, max(dt, 0.016) * 8.0);
    lamp_x = lamp_x + (tx - lamp_x) * k;
    lamp_y = lamp_y + (ty - lamp_y) * k;

    fill_screen(effect, Numbers {
        float4 { time as f32, fig_x as f32, dir as f32, phase as f32 },
        float4 { lamp_x as f32, lamp_y as f32, amb as f32, 0.0 },
        float4 {
            if key_on { 1.0 } else { 0.0 },
            if rim_on { 1.0 } else { 0.0 },
            if fog_on { 1.0 } else { 0.0 },
            0.0,
        },
    });
}
