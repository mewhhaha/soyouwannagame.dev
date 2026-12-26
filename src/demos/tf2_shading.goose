namespace tf2_shading_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Painterly illustrative shading for a sculpted stylized TF2-style mercenary bust in warm
// golden Badlands lighting, demonstrating the three independent layers from Valve's 2007
// "Illustrative Rendering in Team Fortress 2" paper:
//   1. Half-Lambert wrapped diffuse (keeps form legible on the shadow side)
//   2. Warm-to-cool color warp ramp (cool indigo shadow -> rich warm terminator -> golden sun)
//   3. Upward-weighted grazing rim light + material specular mask (silhouette pop on any backdrop)

let MERC_SHADER = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_scene;  // time, light_turn, light_height, background_brightness
        vec4 u_layer;  // half_lambert, warp_ramp, rim_light, 0
    };

    // Material IDs
    const int MAT_SKIN     = 0;
    const int MAT_SHIRT    = 1;
    const int MAT_UNDER    = 2;
    const int MAT_CAP      = 3;
    const int MAT_HEADSET  = 4;
    const int MAT_METAL    = 5;
    const int MAT_LEATHER  = 6;
    const int MAT_BRASS    = 7;
    const int MAT_PACK     = 8;
    const int MAT_HAIR     = 9;
    const int MAT_MIC_FOAM = 10;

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

    float smin(float a, float b, float k) {
        float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
        return mix(b, a, h) - k * h * (1.0 - h);
    }

    float smax(float a, float b, float k) {
        return -smin(-a, -b, k);
    }

    float sd_ellipsoid(vec3 p, vec3 r) {
        float k0 = length(p / r);
        float k1 = length(p / (r * r));
        return k0 * (k0 - 1.0) / max(k1, 1e-5);
    }

    float sd_capsule(vec3 p, vec3 a, vec3 b, float r1, float r2) {
        vec3 pa = p - a;
        vec3 ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-5), 0.0, 1.0);
        return length(pa - ba * h) - mix(r1, r2, h);
    }

    float sd_box(vec3 p, vec3 b, float r) {
        vec3 q = abs(p) - b;
        return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
    }

    vec2 pick(vec2 a, vec2 b) {
        return a.x < b.x ? a : b;
    }

    // Sculpted stylized TF2 mercenary bust (Scout-inspired silhouette: baseball cap with curved
    // brim, comm headset & boom mic, angular chiseled jaw/brow, collared RED shirt, dog tags,
    // leather cross-chest bandolier & canvas pack).
    vec2 map_merc(vec3 p) {
        float bound = length(p - vec3(0.0, 0.25, 0.0)) - 1.85;
        if (bound > 0.35) return vec2(bound, 0.0);

        vec3 qx = vec3(abs(p.x), p.y, p.z);

        // ---- HEAD, JAW, BROW, NOSE & NECK (MAT_SKIN) ----
        vec3 hp = p - vec3(0.0, 0.72, 0.02);
        vec3 hq = vec3(abs(hp.x), hp.y, hp.z);
        float cranium = sd_ellipsoid(hp - vec3(0.0, 0.06, -0.02), vec3(0.285, 0.31, 0.30));
        // Defined chiseled TF2 jawline & squared masculine chin!
        float jaw_box = sd_box(hp - vec3(0.0, -0.14, 0.055), vec3(0.165, 0.14, 0.165), 0.085);
        float chin = sd_ellipsoid(hp - vec3(0.0, -0.275, 0.14), vec3(0.115, 0.085, 0.11));
        float cheeks = sd_ellipsoid(hq - vec3(0.155, -0.04, 0.14), vec3(0.105, 0.095, 0.11));
        float head = smin(cranium, smin(jaw_box, chin, 0.065), 0.075);
        head = smin(head, cheeks, 0.06);
        // Subtle recessed eye sockets under a bold expressive TF2 brow ridge!
        float sockets = sd_ellipsoid(hq - vec3(0.11, 0.045, 0.255), vec3(0.082, 0.052, 0.065));
        head = smax(head, -sockets, 0.025);
        float brow = sd_capsule(hq, vec3(0.015, 0.105, 0.275), vec3(0.195, 0.095, 0.225), 0.042, 0.032);
        head = smin(head, brow, 0.03);
        // Sculpted angular TF2 nose bridge & tip.
        float nose_bridge = sd_capsule(hp, vec3(0.0, 0.075, 0.275), vec3(0.0, -0.045, 0.355), 0.034, 0.044);
        float nose_wings = sd_ellipsoid(hp - vec3(0.0, -0.052, 0.325), vec3(0.064, 0.032, 0.045));
        head = smin(head, smin(nose_bridge, nose_wings, 0.022), 0.022);
        // Subtle ear on left side (right ear wears the tactical headset cup).
        float ear_l = sd_ellipsoid(hp - vec3(-0.295, -0.015, -0.02), vec3(0.042, 0.095, 0.068));
        head = smin(head, ear_l, 0.025);
        // Athletic neck & throat.
        float neck = sd_capsule(p, vec3(0.0, 0.18, -0.01), vec3(0.0, 0.48, 0.01), 0.155, 0.135);
        float adam = length(p - vec3(0.0, 0.34, 0.14)) - 0.038;
        float skin = smin(head, smin(neck, adam, 0.03), 0.055);
        vec2 res = vec2(skin, float(MAT_SKIN));

        // ---- SHORT CROPPED HAIR / SIDEBURNS PEEKING UNDER CAP (MAT_HAIR) ----
        float hair_back = sd_ellipsoid(hp - vec3(0.0, 0.02, -0.10), vec3(0.285, 0.24, 0.25));
        hair_back = max(hair_back, -(hp.z - 0.04));
        hair_back = max(hair_back, -(hp.y + 0.16));
        float sideburn = sd_box(hq - vec3(0.26, -0.02, 0.05), vec3(0.032, 0.085, 0.048), 0.018);
        res = pick(res, vec2(min(hair_back, sideburn), float(MAT_HAIR)));

        // ---- ICONIC TF2 BASEBALL CAP WITH CURVED FORWARD BRIM (MAT_CAP) ----
        // Tilt cap slightly jauntily backward/upward by ~8 degrees.
        vec3 cp = hp - vec3(0.0, 0.11, -0.02);
        vec3 cr = vec3(cp.x, cp.y * 0.99 - cp.z * 0.14, cp.y * 0.14 + cp.z * 0.99);
        float cap_dome = sd_ellipsoid(cr - vec3(0.0, 0.03, 0.0), vec3(0.325, 0.26, 0.335));
        cap_dome = smax(cap_dome, -(cr.y + 0.02), 0.022);
        // Curved forward baseball cap visor / brim arching gracefully over the brow!
        vec3 bp = cr - vec3(0.0, 0.005, 0.30);
        bp.y += bp.x * bp.x * 0.48; // authentic curved bill arch
        float brim = sd_ellipsoid(bp, vec3(0.275, 0.026, 0.255));
        float cap_btn = length(cr - vec3(0.0, 0.295, -0.01)) - 0.034;
        float cap = smin(cap_dome, brim, 0.022);
        cap = min(cap, cap_btn);
        res = pick(res, vec2(cap, float(MAT_CAP)));

        // ---- COMM HEADSET, ARCHED HEADBAND & CURVED BOOM MIC ----
        // Chunky matte amber-yellow & dark ear cup on right ear (+X side).
        vec3 ep = hp - vec3(0.315, -0.01, -0.01);
        float cup_outer = sd_ellipsoid(ep - vec3(0.03, 0.0, 0.0), vec3(0.068, 0.115, 0.105));
        float cup_pad   = sd_ellipsoid(ep - vec3(-0.01, 0.0, 0.0), vec3(0.048, 0.108, 0.098));
        res = pick(res, vec2(cup_outer, float(MAT_HEADSET)));
        res = pick(res, vec2(cup_pad, float(MAT_MIC_FOAM)));

        // Metallic headset band curving snugly over the baseball cap.
        vec3 hb_p = hp - vec3(0.02, 0.10, -0.02);
        float hb_ring = abs(length(hb_p.xy) - 0.345) - 0.018;
        float headband = max(hb_ring, max(abs(hb_p.z) - 0.028, -(hb_p.y + 0.02)));
        headband = max(headband, -(hb_p.x + 0.28)); // ends above left ear
        // Sleek curved metallic boom arm swinging forward toward mouth!
        float boom1 = sd_capsule(hp, vec3(0.35, -0.06, 0.04), vec3(0.32, -0.14, 0.24), 0.014, 0.012);
        float boom2 = sd_capsule(hp, vec3(0.32, -0.14, 0.24), vec3(0.14, -0.17, 0.33), 0.012, 0.011);
        res = pick(res, vec2(min(headband, min(boom1, boom2)), float(MAT_METAL)));

        // Foam microphone windscreen capsule at tip of boom mic.
        float mic_tip = sd_ellipsoid(hp - vec3(0.115, -0.175, 0.335), vec3(0.042, 0.028, 0.028));
        res = pick(res, vec2(mic_tip, float(MAT_MIC_FOAM)));

        // ---- RED TEAM COLLARED SHIRT, SHOULDERS & UPPER ARMS (MAT_SHIRT) ----
        float torso = sd_ellipsoid(p - vec3(0.0, -0.34, 0.0), vec3(0.56, 0.64, 0.36));
        float chest_broad = sd_ellipsoid(p - vec3(0.0, 0.02, 0.03), vec3(0.62, 0.30, 0.35));
        float shld = sd_ellipsoid(qx - vec3(0.58, 0.05, -0.01), vec3(0.24, 0.22, 0.24));
        float arm = sd_capsule(qx, vec3(0.64, 0.02, -0.01), vec3(0.79, -0.68, 0.04), 0.20, 0.175);
        float shirt = smin(torso, chest_broad, 0.14);
        shirt = smin(shirt, smin(shld, arm, 0.10), 0.12);
        // Sculpted open V-neck cutout revealing the cream undershirt + folded collar lapels!
        float vcut = sd_ellipsoid(p - vec3(0.0, 0.23, 0.25), vec3(0.17, 0.19, 0.16));
        shirt = smax(shirt, -vcut, 0.025);
        // Folded shirt collar wrapping around neck & opening cleanly at front V-neck.
        float col_ring = abs(length(p.xz - vec2(0.0, -0.01)) - 0.195) - 0.045;
        float collar = max(col_ring, abs(p.y - 0.245) - 0.075);
        collar = smax(collar, -(p.z - 0.13 + abs(p.x) * 0.45), 0.015);
        // Crisp lapel wings resting on collarbones.
        float lapel = sd_box(qx - vec3(0.16, 0.19, 0.22), vec3(0.08, 0.045, 0.045), 0.018);
        shirt = smin(shirt, min(collar, lapel), 0.022);
        res = pick(res, vec2(shirt, float(MAT_SHIRT)));

        // ---- CREAM ATHLETIC UNDERSHIRT V-NECK (MAT_UNDER) ----
        float under = sd_ellipsoid(p - vec3(0.0, 0.15, 0.13), vec3(0.21, 0.16, 0.22));
        res = pick(res, vec2(under, float(MAT_UNDER)));

        // ---- TWIN STEEL DOG TAGS ON CHEST (MAT_METAL) ----
        float tag1 = sd_box(p - vec3(-0.02, -0.02, 0.375), vec3(0.042, 0.068, 0.008), 0.012);
        float tag2 = sd_box(p - vec3( 0.03, -0.05, 0.368), vec3(0.042, 0.068, 0.008), 0.012);
        res = pick(res, vec2(min(tag1, tag2), float(MAT_METAL)));

        // ---- LEATHER CROSS-CHEST BANDOLIER STRAP, POUCHES & BRASS BUCKLE ----
        // Diagonal strap sweeping across the chest & back from left shoulder (-x,+y) to right waist (+x,-y).
        vec3 sp_b = p - vec3(0.0, -0.14, 0.0);
        // Rotate by ~38 deg in XY so strap aligns with local X!
        vec2 sr = vec2(sp_b.x * 0.78 + sp_b.y * 0.62, -sp_b.x * 0.62 + sp_b.y * 0.78);
        float strap_shell = abs(sd_ellipsoid(p - vec3(0.0, -0.16, 0.02), vec3(0.585, 0.56, 0.385))) - 0.026;
        float bandolier = max(strap_shell, abs(sr.x + 0.06) - 0.088);
        bandolier = max(bandolier, -(p.y + 0.75));
        // Sculpted leather pouch sitting on lower right chest along the bandolier.
        float pouch = sd_box(p - vec3(0.25, -0.34, 0.34), vec3(0.085, 0.095, 0.055), 0.024);
        res = pick(res, vec2(min(bandolier, pouch), float(MAT_LEATHER)));

        // Gleaming brass buckle riding on upper left chest along the bandolier!
        vec3 bk_p = p - vec3(-0.24, 0.04, 0.355);
        vec3 bk_r = vec3(bk_p.x * 0.78 + bk_p.y * 0.62, -bk_p.x * 0.62 + bk_p.y * 0.78, bk_p.z);
        float buckle = sd_box(bk_r, vec3(0.095, 0.068, 0.022), 0.012);
        float buckle_hole = sd_box(bk_r, vec3(0.058, 0.034, 0.05), 0.006);
        buckle = max(buckle, -buckle_hole);
        res = pick(res, vec2(buckle, float(MAT_BRASS)));

        // ---- RUGGED OLIVE-TAN CANVAS MESSENGER PACK ON BACK (MAT_PACK) ----
        float pack = sd_box(p - vec3(-0.18, -0.16, -0.44), vec3(0.32, 0.34, 0.14), 0.085);
        float pack_roll = sd_capsule(p, vec3(-0.44, 0.16, -0.38), vec3(0.14, 0.14, -0.40), 0.095, 0.095);
        res = pick(res, vec2(smin(pack, pack_roll, 0.04), float(MAT_PACK)));

        return res;
    }

    vec3 calc_normal(vec3 p) {
        vec2 e = vec2(0.0024, -0.0024);
        return normalize(
            e.xyy * map_merc(p + e.xyy).x +
            e.yyx * map_merc(p + e.yyx).x +
            e.yxy * map_merc(p + e.yxy).x +
            e.xxx * map_merc(p + e.xxx).x
        );
    }

    // Soft crevice ambient occlusion (under cap brim, jawline, collar, bandolier & headset).
    float calc_crease_ao(vec3 p, vec3 n) {
        float a = 0.0;
        for (int i = 1; i <= 4; i++) {
            float h = 0.055 * float(i);
            a += max(0.0, h - map_merc(p + n * h).x) / float(i);
        }
        return clamp(1.0 - 2.3 * a, 0.0, 1.0);
    }

    // Material albedo, specular mask (TF2 glossy vs matte cloth), and subtle painterly variation.
    void merc_material(int mat, vec3 p, vec3 n, out vec3 alb, out float spec_mask, out float spec_exp) {
        float brush = noise2(p.xy * 14.0 + p.z * 9.0) * 0.08 - 0.04;
        spec_mask = 0.10;
        spec_exp = 16.0;

        if (mat == MAT_SKIN) {
            alb = vec3(0.95, 0.72, 0.56) + vec3(brush * 0.6);
            // Warm rosy nose/cheek painterly flush (signature TF2 face texture!).
            vec3 hp = p - vec3(0.0, 0.72, 0.02);
            float cheek_r = exp(-dot(vec2(abs(hp.x) - 0.13, hp.y + 0.04), vec2(abs(hp.x) - 0.13, hp.y + 0.04)) * 38.0);
            float nose_r  = exp(-dot(hp - vec3(0.0, -0.04, 0.35), hp - vec3(0.0, -0.04, 0.35)) * 75.0);
            alb = mix(alb, vec3(0.94, 0.56, 0.44), clamp(cheek_r * 0.25 + nose_r * 0.32, 0.0, 0.45));
            // Subtle stylized eyes & eyebrows tucked beneath the sculpted brow ridge.
            if (hp.z > 0.20) {
                vec2 ep = vec2(abs(hp.x) - 0.105, hp.y - 0.042);
                // Bold dark TF2 eyebrows.
                if (abs(ep.x) < 0.058 && abs(ep.y - 0.042 - ep.x * 0.15) < 0.015) {
                    alb = vec3(0.24, 0.16, 0.12);
                }
                // Stylized expressive eyes.
                vec2 euv = ep / vec2(0.042, 0.024);
                if (dot(euv, euv) < 1.0) {
                    alb = vec3(0.95, 0.94, 0.90);
                    float ir = length((ep - vec2(0.0, -0.002)) / vec2(0.018, 0.020));
                    if (ir < 1.0) { alb = vec3(0.18, 0.24, 0.30); spec_mask = 0.85; spec_exp = 64.0; }
                    if (ir < 0.45) alb = vec3(0.07, 0.07, 0.09);
                    return;
                }
                // Confident subtle smirk mouth line.
                float my = -0.152 + hp.x * 0.14 + hp.x * hp.x * 1.4;
                if (abs(hp.x) < 0.075 && abs(hp.y - my) < 0.009) {
                    alb = vec3(0.64, 0.38, 0.32);
                }
            }
            spec_mask = 0.24;
            spec_exp = 20.0;
            return;
        }
        if (mat == MAT_SHIRT) {
            // Iconic RED team matte cotton work-shirt / jersey (low spec mask!).
            alb = vec3(0.79, 0.20, 0.16) * (1.0 + brush);
            spec_mask = 0.07;
            spec_exp = 10.0;
            return;
        }
        if (mat == MAT_UNDER) {
            alb = vec3(0.84, 0.80, 0.72) * (1.0 + brush);
            spec_mask = 0.06;
            spec_exp = 10.0;
            return;
        }
        if (mat == MAT_CAP) {
            // Charcoal-slate baseball cap with subtle woven cloth grain.
            alb = vec3(0.22, 0.21, 0.23) * (1.0 + brush);
            spec_mask = 0.12;
            spec_exp = 14.0;
            return;
        }
        if (mat == MAT_HEADSET) {
            // Classic TF2 Scout matte ochre-amber ear cup casing!
            alb = vec3(0.88, 0.64, 0.20);
            spec_mask = 0.62;
            spec_exp = 42.0;
            return;
        }
        if (mat == MAT_METAL) {
            alb = vec3(0.66, 0.69, 0.74);
            spec_mask = 0.92;
            spec_exp = 64.0;
            return;
        }
        if (mat == MAT_LEATHER) {
            alb = vec3(0.32, 0.19, 0.12) * (1.0 + brush * 1.2);
            spec_mask = 0.50;
            spec_exp = 34.0;
            return;
        }
        if (mat == MAT_BRASS) {
            alb = vec3(0.90, 0.72, 0.28);
            spec_mask = 0.98;
            spec_exp = 72.0;
            return;
        }
        if (mat == MAT_PACK) {
            alb = vec3(0.46, 0.44, 0.32) * (1.0 + brush);
            spec_mask = 0.09;
            spec_exp = 12.0;
            return;
        }
        if (mat == MAT_HAIR) {
            alb = vec3(0.26, 0.18, 0.13);
            spec_mask = 0.18;
            spec_exp = 18.0;
            return;
        }
        alb = vec3(0.14, 0.14, 0.16);
        spec_mask = 0.08;
        spec_exp = 10.0;
    }

    float strokes(vec2 p) { return noise2(p) * 0.55 + noise2(p * 2.1 + 5.0) * 0.3 + noise2(p * 4.3 + 9.0) * 0.15; }

    // A painted desert town behind the character. The `background` slider takes it from the last
    // light of dusk (0) to white noon (1).
    vec3 eval_badlands_bg(vec2 s, float bright) {
        // Broad brush marks: every edge wanders a little.
        vec2 q = s + 0.012 * (vec2(noise2(s * 26.0), noise2(s * 26.0 + 7.0)) - 0.5);
        float up = clamp((q.y + 0.2) / 0.7, 0.0, 1.0);
        vec3 dusk = mix(vec3(0.86, 0.42, 0.24), vec3(0.42, 0.24, 0.34), smoothstep(0.0, 0.40, up));
        dusk = mix(dusk, vec3(0.13, 0.14, 0.27), smoothstep(0.25, 0.95, up));
        vec3 noon = mix(vec3(0.99, 0.94, 0.80), vec3(0.72, 0.86, 0.92), smoothstep(0.1, 1.0, up));
        // Clouds in long strokes.
        vec2 c = vec2(q.x * 2.2 + 1.0, q.y * 8.0);
        float low = strokes(c), there = strokes(c + vec2(0.12, 0.30)), cloud = smoothstep(0.50, 0.66, low) * smoothstep(0.02, 0.2, up);
        dusk = mix(dusk, mix(vec3(0.30, 0.18, 0.28), vec3(1.0, 0.56, 0.30), clamp(0.5 + (low - there) * 4.0, 0.0, 1.0)), cloud * 0.8);
        noon = mix(noon, mix(vec3(0.84, 0.86, 0.88), vec3(1.0, 0.99, 0.94), clamp(0.6 + (low - there) * 4.0, 0.0, 1.0)), cloud * 0.8);
        vec2 sun_at = q - vec2(-0.52, 0.06);
        dusk += vec3(0.55, 0.26, 0.09) * exp(-length(sun_at) * 5.0);
        if (length(sun_at) < 0.055) dusk = vec3(1.0, 0.84, 0.52);

        // Mesas, far and near, with their layers of rock.
        for (int i = 0; i < 2; i++) {
            float k = float(i), x = q.x * (1.0 + 0.5 * k) + 0.7 * k;
            float top = -0.12 - 0.05 * k + (0.16 - 0.03 * k) * smoothstep(0.30, 0.42, abs(fract(x * 0.75 + 0.42) - 0.5)) + 0.07 * smoothstep(0.36, 0.40, abs(fract(x * 1.9 + 0.2) - 0.5)) + 0.012 * noise2(vec2(x * 22.0, 1.0));
            if (q.y < top) {
                float layer = noise2(vec2(x * 3.0, q.y * 70.0)), crag = noise2(vec2(x * 46.0, q.y * 6.0));
                vec3 rock = mix(vec3(0.46, 0.19, 0.17), vec3(0.72, 0.34, 0.22), layer * 0.6 + crag * 0.4);
                dusk = mix(rock * (0.80 - 0.18 * k), vec3(0.66, 0.34, 0.28), 0.42 - 0.26 * k);
                noon = mix(rock * 1.45 + 0.10, vec3(0.97, 0.90, 0.78), 0.55 - 0.2 * k);
            }
        }
        // A water tower on the left.
        vec2 w = q - vec2(-0.60, -0.02);
        float legs = min(min(abs(w.x + 0.045 - 0.10 * w.y), abs(w.x - 0.045 + 0.10 * w.y)), abs(abs(w.x) - 0.5 * abs(fract(w.y * 9.0) - 0.5) * 0.18));
        float tank = max(abs(w.x) - 0.085, abs(w.y - 0.10) - 0.062), roof = max(w.y - 0.215, abs(w.x) - 0.11 + (w.y - 0.16) * 1.7);
        if (w.y < 0.045 && w.y > -0.30 && legs < 0.0045) { dusk = vec3(0.17, 0.10, 0.12); noon = vec3(0.50, 0.40, 0.33); }
        if (tank < 0.0 || (roof < 0.0 && w.y > 0.16)) {
            float plank = 0.85 + 0.25 * noise2(vec2(w.x * 90.0, w.y * 4.0)), lit = smoothstep(0.09, -0.08, w.x);
            vec3 wood = w.y > 0.16 ? vec3(0.42, 0.20, 0.16) : abs(w.y - 0.10) < 0.014 ? vec3(0.86, 0.72, 0.50) : vec3(0.60, 0.25, 0.18);
            dusk = wood * plank * mix(0.34, 1.15, lit);
            noon = wood * plank * mix(0.95, 1.5, lit) + 0.12;
        }
        // The side of a red barn on the right.
        vec2 b = q - vec2(0.62, -0.10);
        float eave = 0.26 - 0.55 * max(abs(b.x) - 0.06, 0.0);
        if (abs(b.x) < 0.27 && b.y < eave) {
            float board = fract(b.x * 26.0), grain = noise2(vec2(floor(b.x * 26.0) * 3.0, b.y * 9.0)) * 0.5 + 0.5 * noise2(vec2(b.x * 160.0, b.y * 6.0));
            vec3 wood = vec3(0.56, 0.17, 0.13) * (0.68 + 0.5 * grain) * (board < 0.06 ? 0.55 : 1.0);
            // The team's round sign, a loft door, and a pale trim along the roof.
            vec2 m = b - vec2(-0.02, 0.10);
            if (abs(m.x) < 0.075 && abs(m.y) < 0.075) { wood = vec3(0.22, 0.10, 0.09); if (abs(abs(m.x) - abs(m.y)) < 0.010 || max(abs(m.x), abs(m.y)) > 0.063) wood = vec3(0.82, 0.68, 0.48) * (0.8 + 0.3 * grain); }
            if (eave - b.y < 0.022) wood = vec3(0.84, 0.70, 0.50);
            float lit = 0.62 + 0.30 * smoothstep(0.20, -0.27, b.x);
            dusk = wood * lit * 1.10 + vec3(0.04, 0.015, 0.02);
            noon = wood * 1.55 + 0.13;
        }
        // Dry ground and a fence.
        if (q.y < -0.27) {
            float g = strokes(vec2(q.x * 7.0, q.y * 40.0));
            dusk = mix(vec3(0.33, 0.17, 0.14), vec3(0.62, 0.33, 0.20), g);
            noon = mix(vec3(0.84, 0.66, 0.46), vec3(0.97, 0.85, 0.64), g);
        }
        vec2 r = vec2(abs(fract(q.x * 5.0) - 0.5) / 5.0, q.y + 0.24);
        if ((r.x < 0.007 && abs(r.y) < 0.07) || abs(abs(r.y - 0.02) - 0.022) < 0.005) { dusk = vec3(0.24, 0.13, 0.12); noon = vec3(0.62, 0.48, 0.36); }
        vec3 col = mix(dusk * 0.80, noon, smoothstep(0.0, 1.0, bright));
        // Paint is never quite even, and the far things sit back behind the character.
        col *= 0.93 + 0.14 * strokes(s * vec2(30.0, 13.0));
        float soft = dot(col, vec3(0.3, 0.59, 0.11));
        return clamp(mix(vec3(soft), col, 0.86), 0.0, 1.0);
    }

    void main() {
        float now = u_scene.x;
        float turn = u_scene.y;
        float light_h = u_scene.z;
        float bright = clamp(u_scene.w, 0.0, 1.0);

        bool use_half = u_layer.x > 0.5;
        bool use_ramp = u_layer.y > 0.5;
        bool use_rim  = u_layer.z > 0.5;

        vec2 sc = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        vec3 ro = vec3(0.0, 0.32, 2.90);
        vec3 rd = normalize(vec3(sc.x, sc.y - 0.03, -1.42));

        // Warm Badlands directional key light controlled by pointer or smooth sweep.
        vec3 sun = normalize(vec3(sin(turn) * 0.92, light_h, cos(turn) * 0.92));

        // Gentle confident sway & breathing motion of the bust.
        float sway = 0.36 * sin(now * 0.48);
        float breathe = 0.018 * sin(now * 2.0);
        float cs = cos(sway);
        float sn = sin(sway);

        vec3 col = eval_badlands_bg(sc, bright);

        // Raymarch mercenary bust with smooth anti-aliased silhouette coverage!
        float t = 1.0;
        float closest = 1.0;
        float closest_t = t;
        vec2 hit = vec2(1.0, -1.0);

        for (int i = 0; i < 72; i++) {
            vec3 p = ro + rd * t;
            vec3 q = vec3(cs * p.x - sn * p.z, p.y + breathe, sn * p.x + cs * p.z);
            hit = map_merc(q);
            if (hit.x / t < closest) { closest = hit.x / t; closest_t = t; }
            if (hit.x < 0.0018) break;
            t += hit.x;
            if (t > 6.5) break;
        }

        float cover = (hit.x < 0.0018) ? 1.0 : (1.0 - smoothstep(0.0, 0.0030, closest));
        if (cover > 0.0) {
            float tt = (hit.x < 0.0018) ? t : closest_t;
            vec3 p = ro + rd * tt;
            vec3 q = vec3(cs * p.x - sn * p.z, p.y + breathe, sn * p.x + cs * p.z);
            vec2 mat_hit = map_merc(q);
            int mat = int(mat_hit.y + 0.5);
            vec3 nq = calc_normal(q);
            vec3 n = vec3(cs * nq.x + sn * nq.z, nq.y, -sn * nq.x + cs * nq.z);
            vec3 eye = -rd;

            vec3 albedo;
            float spec_mask, spec_exp;
            merc_material(mat, q, nq, albedo, spec_mask, spec_exp);

            // ---- LAYER 1: HALF-LAMBERT WRAPPED DIFFUSE ----
            float ndotl = dot(n, sun);
            float hl = ndotl * 0.5 + 0.5;
            float lit = use_half ? mix(hl, hl * hl, 0.35) : max(ndotl, 0.0);

            // ---- LAYER 2: WARM-TO-COOL COLOR WARP RAMP ----
            vec3 shaded;
            if (use_ramp) {
                // Authentic Valve TF2 3-stop warp ramp:
                // cool indigo shadow -> saturated warm terracotta terminator -> golden Badlands light!
                vec3 ramp_cool = vec3(0.32, 0.36, 0.68);
                vec3 ramp_mid  = vec3(0.98, 0.62, 0.46);
                vec3 ramp_warm = vec3(1.26, 1.10, 0.86);
                vec3 ramp_tint = mix(ramp_cool, ramp_mid, smoothstep(0.18, 0.52, lit));
                ramp_tint = mix(ramp_tint, ramp_warm, smoothstep(0.46, 0.80, lit));
                float val_boost = 0.62 + 0.42 * smoothstep(0.15, 0.82, lit);
                shaded = albedo * ramp_tint * val_boost;
            } else {
                // Plain achromatic value scaling (dark side goes flat grey/black).
                shaded = albedo * (0.04 + 0.96 * lit);
            }

            // Soft crevice ambient occlusion under cap brim, jaw, collar & bandolier.
            float ao = calc_crease_ao(q, nq);
            shaded *= (0.56 + 0.44 * ao);

            // ---- LAYER 3: DEDICATED UPWARD-WEIGHTED GRAZING RIM LIGHT + SPECULAR MASK ----
            if (use_rim) {
                float ndotv = clamp(dot(n, eye), 0.0, 1.0);
                float fres_rim = pow(max(1.0 - ndotv, 0.0), 2.5);
                // Upward-weighted dedicated rim (Valve paper: strongest along upward-facing top edges).
                float up_w = smoothstep(-0.25, 0.72, n.y);
                vec3 rim_col = mix(vec3(1.10, 0.86, 0.62), vec3(0.96, 0.98, 1.06), bright * 0.45);
                shaded += rim_col * fres_rim * (0.32 + 0.82 * up_w) * (0.72 + 0.55 * spec_mask) * (0.5 + 0.5 * ao);

                // Material-masked Phong specular (crisp on brass buckle, dog tags, headset & leather; soft on cotton shirt!).
                vec3 hvec = normalize(sun + eye);
                float sp = pow(max(dot(n, hvec), 0.0), spec_exp) * spec_mask * smoothstep(-0.1, 0.35, ndotl);
                shaded += vec3(1.08, 0.98, 0.84) * sp * 0.95;
            }

            col = mix(col, shaded, cover);
        }

        // Gentle filmic shoulder so golden highlights stay rich without harsh clipping.
        col = col / (col * 0.16 + vec3(0.88));
        col = clamp(col, 0.0, 1.0);
        col += (hash21(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { u_scene: float4, u_layer: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "tf2-shading" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(MERC_SHADER);
        built = true;
    }
    var turn = 1.7 * sin(time * 0.5);
    var height = 0.5;
    if hover {
        turn = (px - 80.0) / 80.0 * 2.0;
        height = 0.9 - py / 100.0 * 0.8;
    }
    fill_screen(effect, Numbers {
        float4 { time as f32, turn as f32, height as f32, number_control("background", 0.2) as f32 },
        float4 {
            if toggle("half") { 1.0 } else { 0.0 },
            if toggle("ramp") { 1.0 } else { 0.0 },
            if toggle("rim") { 1.0 } else { 0.0 },
            0.0,
        },
    });
}
