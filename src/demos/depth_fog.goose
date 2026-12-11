namespace depth_fog_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Silent Hill-style 3D gothic colonnade street receding into dense grey-teal fog.
// Five depth rows of weathered stone arches & concrete pillars, wet cobblestones,
// a glowing rusty streetlamp, drifting fog wisps, and a walking explorer silhouette.

let FOG_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_scn;   // time, drift, density, 0
    };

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
        for (int i = 0; i < 4; i++) {
            v += a * vnoise(p);
            p = m * p * 2.05 + vec2(9.2, 5.4);
            a *= 0.5;
        }
        return v;
    }

    float sd_taper(vec2 p, vec2 a, vec2 b, float ra, float rb) {
        vec2 pa = p - a;
        vec2 ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
        return length(pa - ba * h) - mix(ra, rb, h);
    }

    // Evaluate one gothic colonnade row at depth z.
    // Returns vec4(coverage, lit_stone_r, lit_stone_g, lit_stone_b) with alpha in x.
    vec4 eval_colonnade(vec2 p, float z, float drift, float layer_idx, vec2 lamp_pos, float lamp_z) {
        float period = 108.0 / z;
        float sx = p.x + 210.0 + drift * (1.35 / z) + layer_idx * 17.5;
        float col = mod(sx, period);
        float bay_id = floor(sx / period);
        float u_world = col * z;           // 0..108 world units across one bay
        float span = min(u_world, 108.0 - u_world);

        float base_y = 53.0 + 44.0 / z;    // ground line of this colonnade row
        float arch_y = 38.0 - 15.0 / z;    // springing line of gothic arches
        float top_y = 26.0 - 29.0 / z;     // cornice roof line

        // Pillar profile: stepped pedestal foot, fluted shaft, moulded capital.
        float h_from_base = (base_y - p.y) * z;
        float post_w = 6.2;
        float is_plinth = step(h_from_base, 11.0);
        float is_cap = step(abs((arch_y - p.y) * z + 1.0), 4.2);
        post_w += is_plinth * (3.0 + 1.4 * step(h_from_base, 4.5));
        post_w += is_cap * 2.6;
        // Fluting indentation on main shaft.
        float flute = 0.0;
        if (is_plinth < 0.5 && is_cap < 0.5 && span < post_w) {
            flute = sin((span / post_w) * 18.0) * 0.5 + 0.5;
        }

        // Gothic pointed arch spanning between adjacent pillars (u_world in 0..108).
        float mid_bay = abs(u_world - 54.0);
        // Two-centered pointed gothic arch curve.
        float arch_center_x = 12.0;
        float arch_r = 56.0;
        float dy_w = (p.y - arch_y) * z;
        float d_arc = length(vec2(mid_bay + arch_center_x, dy_w)) - arch_r;
        bool in_spandrel = (p.y < arch_y) && (p.y >= top_y) && (d_arc > -4.5);
        bool in_archivolt = (p.y < arch_y) && (abs(d_arc) < 4.8);
        bool in_cornice = (p.y >= top_y - 3.5 / z) && (p.y <= top_y + 4.0 / z);
        bool in_post = (span < post_w) && (p.y <= base_y) && (p.y >= top_y);

        if (!in_post && !in_spandrel && !in_archivolt && !in_cornice) {
            return vec4(0.0);
        }

        // Soft anti-aliased edge for posts and arch inner opening.
        float edge = 1.0;
        float px_w = max(0.35 * z, 0.6);
        if (in_post && !in_spandrel && !in_cornice) {
            edge = smoothstep(post_w, post_w - px_w, span);
        } else if (in_archivolt && !in_post && !in_cornice) {
            edge = smoothstep(-4.8, -4.8 + px_w, d_arc);
        }

        // Concrete & weathered stone texture.
        vec2 tex_uv = vec2(u_world * 0.14 + bay_id * 3.7, h_from_base * 0.14 + layer_idx * 5.0);
        float grain = fbm(tex_uv * 1.4);
        float grime = fbm(vec2(tex_uv.x * 2.2, tex_uv.y * 0.35));
        float block_y = fract(h_from_base / 9.5);
        float block_x = fract((u_world + 9.0 * floor(h_from_base / 9.5)) / 18.0);
        float mortar = smoothstep(0.04, 0.08, block_y) * smoothstep(0.03, 0.06, block_x);

        // 3D cylindrical / architectural lighting.
        float shade = 0.24;
        if (in_post) {
            float nx = (u_world < 54.0 ? 1.0 : -1.0) * clamp(span / max(post_w, 0.1), 0.0, 1.0);
            float cyl = 0.58 + 0.42 * (0.4 - nx * 0.85);
            shade = (0.19 + 0.26 * cyl) * (0.90 + 0.14 * flute);
            if (is_cap > 0.5 || is_plinth > 0.5) shade *= 1.12;
        } else if (in_cornice) {
            shade = 0.30 + 0.12 * smoothstep(top_y + 3.0 / z, top_y - 2.0 / z, p.y);
        } else if (in_archivolt) {
            float rib = 0.5 + 0.5 * cos(d_arc * 1.1);
            shade = 0.22 + 0.16 * rib;
        } else {
            shade = 0.26;
        }

        // Darken near base (damp moss/grime) and under cornice.
        float base_damp = smoothstep(0.0, 16.0, h_from_base);
        shade *= (0.64 + 0.36 * base_damp);
        shade *= (0.76 + 0.38 * grain) * (0.82 + 0.18 * mortar);
        shade *= (0.78 + 0.28 * grime);

        vec3 stone_col = vec3(0.46, 0.53, 0.55) * shade;
        // Subtle Silent Hill rust/grime tint in lower damp regions.
        stone_col = mix(stone_col, vec3(0.24, 0.21, 0.18) * (0.4 + 0.6 * grain), (1.0 - base_damp) * 0.42);

        // Warm amber spill light from the rusty streetlamp onto nearby stone.
        float dz = abs(z - lamp_z);
        float dl = length((p - lamp_pos) * vec2(0.85, 1.0));
        float lamp_fall = exp(-dl * dl / 750.0) * exp(-dz * 0.65);
        stone_col += vec3(0.85, 0.56, 0.26) * lamp_fall * (0.45 + 0.55 * grain);

        return vec4(edge, stone_col);
    }

    // Explorer walking through the Silent Hill mist (coat, hood, animated stride).
    float sd_explorer(vec2 p, vec2 feet, float t) {
        float wp = t * 5.0;
        float stride = sin(wp);
        float bob = abs(cos(wp)) * 0.55;
        vec2 hip = feet + vec2(0.0, -9.0 - bob);
        vec2 sh = feet + vec2(0.4, -17.5 - bob);
        vec2 hd = feet + vec2(0.7, -21.2 - bob);

        float d = 999.0;
        // Hooded head.
        d = min(d, length((p - hd) * vec2(1.0, 0.92)) - 2.65);
        d = min(d, sd_taper(p, hd + vec2(-1.4, -0.5), sh + vec2(-1.5, 0.5), 1.6, 2.2));
        // Long coat / torso silhouette.
        d = min(d, sd_taper(p, sh, hip + vec2(-0.5, 2.2), 2.8, 4.1));
        // Coat hem flaring slightly in wind.
        d = min(d, sd_taper(p, hip + vec2(-1.2, 0.0), hip + vec2(-2.6 + 0.5 * sin(t * 2.5), 3.6), 2.1, 1.5));
        // Legs.
        float l1 = stride * 3.8;
        float lift1 = max(0.0, cos(wp)) * 1.1;
        d = min(d, sd_taper(p, hip + vec2(-0.4, 0.5), feet + vec2(l1, -lift1), 1.35, 0.85));
        float l2 = -stride * 3.8;
        float lift2 = max(0.0, -cos(wp)) * 1.1;
        d = min(d, sd_taper(p, hip + vec2(0.4, 0.5), feet + vec2(l2, -lift2), 1.35, 0.85));
        // Swinging arm.
        d = min(d, sd_taper(p, sh + vec2(0.6, 1.0), sh + vec2(stride * 2.5 + 1.2, 7.0), 1.0, 0.65));
        return d;
    }

    void main() {
        float t = u_scn.x;
        float drift = u_scn.y;
        float density = u_scn.z;
        vec2 p = uv * vec2(160.0, 100.0);

        // Silent Hill eerie grey-teal overcast sky & fog color.
        float sky_n = fbm(vec2(p.x * 0.02 + t * 0.03, p.y * 0.04));
        vec3 fog_col = mix(vec3(0.41, 0.51, 0.55), vec3(0.54, 0.63, 0.66), smoothstep(10.0, 62.0, p.y));
        fog_col *= (0.92 + 0.14 * sky_n);

        // Start with sky/far abyss at draw-distance limit (z = 21.0).
        float depth = 21.0;
        vec3 col = mix(vec3(0.22, 0.28, 0.31), fog_col * 0.85, smoothstep(0.0, 56.0, p.y));

        // Distant town silhouette & rusted spire right near the draw-distance horizon (z = 19.0).
        // Visible when density is near 0, completely hidden when Silent Hill fog rolls in!
        float far_x = p.x + drift * 0.08;
        float bldg_id = floor(far_x / 14.0);
        float bh = 42.0 - 14.0 * hash12(vec2(bldg_id, 3.1));
        float spire = abs(mod(far_x + 40.0, 90.0) - 45.0);
        float spire_h = 22.0 + spire * 3.8;
        if (p.y < 57.0 && (p.y > bh || p.y > spire_h)) {
            depth = 19.0;
            float win = step(0.7, hash12(vec2(floor(far_x * 0.7), floor(p.y * 0.5)))) * 0.04;
            col = vec3(0.14, 0.18, 0.20) + vec3(0.18, 0.16, 0.12) * win;
        }

        // Rusty streetlamp position in screen/depth space (mid-foreground, z = 3.1).
        float lamp_z = 3.1;
        float lamp_x = 114.0 - drift * (1.35 / lamp_z);
        float lamp_base_y = 53.0 + 44.0 / lamp_z;
        vec2 lamp_head = vec2(lamp_x - 4.2, 27.5);
        float flicker = 0.94 + 0.06 * sin(t * 17.0) * sin(t * 7.3);

        // Wet cobblestone street plane for y >= 55.2.
        float horizon_y = 53.0;
        if (p.y > horizon_y + 1.8) {
            float g_z = clamp(44.0 / (p.y - horizon_y), 1.4, 22.0);
            depth = g_z;
            // Perspective world coordinates on street.
            float wx = (p.x - 80.0) * g_z * 0.13 + drift * 0.22;
            float wz = g_z * 2.2;
            // Cobblestone grid with staggered rows.
            float row = floor(wz * 1.45);
            vec2 cob_uv = vec2(wx * 1.25 + 0.5 * mod(row, 2.0), wz * 1.45);
            vec2 cob_id = floor(cob_uv);
            vec2 cob_f = fract(cob_uv) - 0.5;
            float cob_d = max(abs(cob_f.x), abs(cob_f.y));
            float cob_edge = 1.0 - smoothstep(0.36, 0.47, cob_d);
            float cob_h = hash12(cob_id);
            float far_fade = 1.0 - smoothstep(5.5, 16.0, g_z);
            float stone_v = mix(0.24, (0.18 + 0.16 * cob_h) * (0.45 + 0.55 * cob_edge), far_fade);

            // Wet puddles on the cobblestones.
            float pud_n = fbm(vec2(wx * 0.22, wz * 0.28));
            float puddle = smoothstep(0.46, 0.60, pud_n);
            vec3 ground_c = vec3(0.34, 0.41, 0.44) * stone_v * (1.0 - 0.35 * puddle);
            // Sky fog reflection in wet cobbles & puddles.
            ground_c = mix(ground_c, fog_col * 0.62, 0.16 + 0.34 * puddle);
            // Warm streetlamp reflection shimmer stretched vertically on wet pavement.
            float ref_dx = (p.x - lamp_head.x) / (4.0 + (p.y - lamp_base_y) * 0.35 + 1.0);
            float ref_dy = (p.y - lamp_base_y) / 14.0;
            float lamp_ref = exp(-ref_dx * ref_dx * 0.8 - ref_dy * ref_dy * 0.4) * (0.28 + 0.65 * puddle);
            ground_c += vec3(0.95, 0.68, 0.35) * lamp_ref * 0.55 * flicker;
            col = ground_c;
        }

        // Apply depth fog to the background/ground first, then composite depth-sorted architectural tiers
        // from farthest to nearest so each layer properly occludes AND fogs at its true depth!
        float bg_air = 1.0 - exp(-depth * density);
        col = mix(col, fog_col, bg_air);

        // Five receding colonnade tiers (far to near).
        float zs[5] = float[5](15.5, 9.5, 5.6, 3.4, 2.0);
        // Explorer walks at z = 2.65 (between row 3 [z=3.4] and nearest row 4 [z=2.0]!).
        float exp_z = 2.65;
        vec2 exp_feet = vec2(66.0 - drift * (1.35 / exp_z) + 4.0 * sin(t * 0.55), 53.0 + 44.0 / exp_z);

        for (int k = 0; k < 5; k++) {
            float z = zs[k];

            // Insert streetlamp at z = 3.1 (between tier 3 [z=3.4] and tier 4 [z=2.0]).
            if (k == 4) {
                float lair = 1.0 - exp(-lamp_z * density);
                // Rusted lamp pole & curved neck.
                float d_pole = sd_taper(p, vec2(lamp_x, lamp_base_y), vec2(lamp_x, 26.5), 0.95, 0.58);
                float d_arm = sd_taper(p, vec2(lamp_x, 26.5), vec2(lamp_x - 3.6, 25.0), 0.55, 0.38);
                float d_arm2 = sd_taper(p, vec2(lamp_x - 3.6, 25.0), lamp_head + vec2(0.0, -1.2), 0.38, 0.35);
                float d_cage = length((p - lamp_head) * vec2(1.1, 0.85)) - 1.35;
                float d_lamp = min(min(d_pole, d_arm), d_arm2);
                float pole_cov = 1.0 - smoothstep(-0.18, 0.22, d_lamp);
                if (pole_cov > 0.01) {
                    vec3 rust = vec3(0.18, 0.13, 0.11) * (0.8 + 0.4 * vnoise(p * 1.4));
                    col = mix(col, mix(rust, fog_col, lair), pole_cov);
                }
                // Warm glowing bulb + volumetric amber mist halo.
                float bulb_cov = 1.0 - smoothstep(-0.15, 0.25, d_cage);
                vec3 bulb_c = mix(vec3(1.0, 0.90, 0.64) * flicker, fog_col, lair * 0.55);
                col = mix(col, bulb_c, bulb_cov);
                float hl = length(p - lamp_head);
                float halo = (exp(-hl * hl / 18.0) * 0.85 + exp(-hl / (15.0 + 18.0 * density)) * (0.28 + 0.35 * density)) * flicker;
                col += vec3(0.95, 0.72, 0.40) * halo * (1.0 - lair * 0.35);

                // Explorer silhouette walking through the mist at z = 2.65!
                float eair = 1.0 - exp(-exp_z * density);
                // Ground contact shadow beneath explorer.
                vec2 sh_p = (p - exp_feet) / vec2(6.5, 1.6);
                float sh_cov = exp(-dot(sh_p, sh_p) * 1.6) * 0.55 * (1.0 - eair);
                col *= (1.0 - sh_cov);

                float d_exp = sd_explorer(p, exp_feet, t);
                float exp_cov = 1.0 - smoothstep(-0.14, 0.18, d_exp);
                if (exp_cov > 0.01) {
                    // Dark jacket/silhouette with subtle warm amber rim from the streetlamp.
                    float rim = smoothstep(-0.75, 0.05, d_exp) * smoothstep(-2.0, 2.5, p.x - exp_feet.x);
                    vec3 e_col = vec3(0.08, 0.10, 0.12) + vec3(0.55, 0.38, 0.18) * rim * 0.65 * flicker;
                    e_col = mix(e_col, fog_col, eair);
                    col = mix(col, e_col, exp_cov);
                }
            }

            vec4 arch = eval_colonnade(p, z, drift, float(k), lamp_head, lamp_z);
            if (arch.x > 0.01) {
                float air = 1.0 - exp(-z * density);
                vec3 fogged = mix(arch.yzw, fog_col, air);
                col = mix(col, fogged, arch.x);
            }

            // Drifting rolling mist sheet between depth planes.
            if (k == 2 || k == 3) {
                float wisp = fbm(vec2(p.x * 0.028 - t * (0.14 + float(k) * 0.04) + float(k) * 5.0, p.y * 0.045));
                float low = smoothstep(25.0, 88.0, p.y);
                float mist_a = clamp(density * 0.42 * wisp * low, 0.0, 0.28);
                col = mix(col, fog_col * 1.05, mist_a);
            }
        }

        // Silent Hill drifting ash / mist specks.
        vec2 ash_p = p + vec2(-t * 4.5, -t * 2.2);
        vec2 acell = floor(ash_p / 14.0);
        vec2 aloc = fract(ash_p / 14.0) * 14.0;
        float ah = hash12(acell + 17.3);
        if (ah > 0.62) {
            vec2 ac = vec2(hash12(acell + 2.1), hash12(acell + 9.4)) * 10.0 + 2.0;
            ac += vec2(sin(t * 1.4 + ah * 15.0), cos(t * 1.1 + ah * 11.0)) * 1.2;
            float ad = length(aloc - ac);
            col += fog_col * smoothstep(0.55, 0.12, ad) * 0.24 * clamp(density * 3.0, 0.15, 1.0);
        }

        // Eerie horror vignette & subtle filmic grade.
        vec2 vp = (p - vec2(80.0, 50.0)) / vec2(96.0, 68.0);
        float vig = clamp(1.06 - 0.38 * dot(vp, vp), 0.35, 1.0);
        col *= vig;
        col = col / (1.0 + 0.12 * col);
        col += (hash12(gl_FragCoord.xy + vec2(t * 13.0, 7.0)) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_scn: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

export "depth-fog" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(FOG_FS);
        built = true;
    }

    let density = number_control("density", 0.21);
    let drift = if hover { (px - 80.0) / 6.0 } else { 12.0 * sin(time * 0.4) };

    fill_screen(effect, Numbers {
        float4 { time as f32, drift as f32, density as f32, 0.0 },
    });
}
