namespace impact_frame_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Dragon Ball FighterZ-inspired Dramatic Finish in four beats:
//   1. Impact frame(s): razor-sharp high-contrast black-and-white / inverted manga flash with speedlines.
//   2. Freeze (hit-stop): hold the clash frozen as tension lines & crackling ki surge inward.
//   3. Zoom: explosive camera punch-in & shake on contact, easing out as the rival rockets away.
//   4. Aftermath: the fight resumes across the rocky anime canyon sky.
// Runs slowed down (~4x) so each 1/15s impact beat reads clearly.

let HIT = 1.25;       // game time of the punch landing, in seconds
let FRAME = 1.0 / 15; // length of one impact frame
let FREEZE = 0.3;     // how long the picture holds still after the impact frames
let LOOP = 4.4;       // game time of the whole fight, before it starts again

let FIGHT = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_beat;   // game time, beat (0 fight, 1 impact frame, 2 freeze, 3 after), impact frame number, zoom
        vec4 u_more;   // seconds since the hit, shake x, finish on, shake y
    };

    const float HIT_T = 1.25;
    const vec2 FOCUS = vec2(0.86, 0.49); // mid-air clash point

    float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
    float hash2(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }

    float seg(vec2 q, vec2 a, vec2 b) {
        vec2 pa = q - a;
        vec2 ba = b - a;
        return length(pa - ba * clamp(dot(pa, ba) / max(dot(ba, ba), 0.00001), 0.0, 1.0));
    }

    // Tapered capsule from a (radius ra) to b (radius rb)
    float tap_seg(vec2 q, vec2 a, vec2 b, float ra, float rb) {
        vec2 pa = q - a;
        vec2 ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.00001), 0.0, 1.0);
        return length(pa - ba * h) - mix(ra, rb, h);
    }

    // Sharp anime spike / hair lock / sash tail wedge (base a with half-width w -> razor tip b)
    float sd_spike(vec2 q, vec2 a, vec2 b, float wb) {
        vec2 pa = q - a;
        vec2 ba = b - a;
        float len = max(length(ba), 0.0001);
        vec2 dir = ba / len;
        vec2 nrm = vec2(-dir.y, dir.x);
        float along = dot(pa, dir);
        float across = abs(dot(pa, nrm));
        float t = clamp(along / len, 0.0, 1.0);
        float w = wb * (1.0 - pow(max(t, 0.0), 1.15));
        if (along < 0.0) return length(vec2(-along, max(across - wb, 0.0)));
        if (along > len) return length(q - b);
        return across - w;
    }

    vec2 turn(vec2 v, float angle) {
        float c = cos(angle), s = sin(angle);
        return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
    }

    vec2 joint(vec2 from, vec2 to, float l1, float l2, float bend) {
        vec2 dir = to - from;
        float len = clamp(length(dir), 0.001, l1 + l2 - 0.002);
        dir = normalize(dir);
        float along = (len * len + l1 * l1 - l2 * l2) / (2.0 * len);
        float side = sqrt(max(l1 * l1 - along * along, 0.0));
        return from + dir * along + vec2(-dir.y, dir.x) * side * bend;
    }

    // Cel-shaded anime paint helper: fills shape with lit/shadow 2-tone tint & preserves silhouette SDF
    void paint_cel(inout float dist, inout vec3 col, inout float cel_lit, float shape, vec3 tint, float lit_val) {
        dist = min(dist, shape);
        if (shape < 0.0) {
            // Subtle crisp cel shadow band inside each limb/cloth piece
            float shade = lit_val > 0.0 ? 1.0 : 0.68;
            col = tint * shade;
            cel_lit = lit_val > 0.0 ? 1.0 : 0.0;
        }
    }

    // Dynamic sculpted anime martial artist:
    // Spiky hair silhouette, billowing gi & sash, muscular forearms, shin boots, sharp cel lighting & black ink lines.
    // Returns vec4(rgb, alpha), plus writes out high-contrast manga luminance to `ink_tone`.
    vec4 anime_fighter(
        vec2 p, vec2 hip, float face, float spin, float lean,
        vec2 fist, vec2 guard, vec2 foot1, vec2 foot2,
        vec3 gi, vec3 under_col, vec3 skin, vec3 hair_col,
        float hair_style, float now, float aa, out float ink_tone
    ) {
        vec2 q = turn(p - hip, spin);
        q.x *= face;

        vec2 shoulder = vec2(0.03 + lean, -0.155);
        vec2 neck = shoulder + vec2(0.025 + lean * 0.25, -0.035);
        vec2 head = neck + vec2(0.02 + lean * 0.15, -0.048);

        vec2 knee1 = joint(vec2(0.015, 0.01), foot1, 0.105, 0.105, -1.0);
        vec2 knee2 = joint(vec2(-0.02, 0.01), foot2, 0.105, 0.105, -1.0);
        vec2 elbow1 = joint(shoulder + vec2(0.01, 0.01), fist, 0.125, 0.125, 1.0);
        vec2 elbow2 = joint(shoulder + vec2(-0.02, 0.01), guard, 0.12, 0.12, 1.0);

        // Directional anime light from upper-right (clash side)
        float lit_base = (q.x * 0.6 - q.y * 0.8);

        float dist = 1.0;
        vec3 col = gi;
        float clit = 1.0;

        // 1. Billowing trailing martial arts sash tails whipping behind waist
        float sw1 = 0.022 * sin(now * 16.0);
        float sw2 = 0.020 * cos(now * 14.0 + 1.2);
        vec2 sash_root = vec2(-0.04, 0.005);
        vec2 sash_m1 = sash_root + vec2(-0.11, 0.025 + sw1);
        vec2 sash_t1 = sash_m1 + vec2(-0.13, 0.045 - sw1 * 1.3);
        vec2 sash_m2 = sash_root + vec2(-0.09, 0.060 + sw2);
        vec2 sash_t2 = sash_m2 + vec2(-0.11, 0.070 - sw2);
        float d_sash = min(
            min(tap_seg(q, sash_root, sash_m1, 0.018, 0.022), sd_spike(q, sash_m1, sash_t1, 0.022)),
            min(tap_seg(q, sash_root, sash_m2, 0.015, 0.018), sd_spike(q, sash_m2, sash_t2, 0.018))
        );
        paint_cel(dist, col, clit, d_sash, under_col * 0.88, lit_base - 0.05);

        // 2. Back arm (guard / follow-through arm) & wrist wrap
        float d_b_upper = tap_seg(q, shoulder + vec2(-0.02, 0.01), elbow2, 0.032, 0.026);
        float d_b_fore = tap_seg(q, elbow2, guard, 0.027, 0.022);
        paint_cel(dist, col, clit, d_b_upper, skin * 0.84, -1.0);
        paint_cel(dist, col, clit, d_b_fore, skin * 0.86, -1.0);
        float d_b_wrap = tap_seg(q, mix(elbow2, guard, 0.65), mix(elbow2, guard, 0.90), 0.025, 0.024);
        paint_cel(dist, col, clit, d_b_wrap, under_col * 0.85, -1.0);
        paint_cel(dist, col, clit, length(q - guard) - 0.029, skin * 0.88, 0.2);

        // 3. Back leg (baggy flared anime gi trousers + fitted boots)
        float d_bl_thigh = tap_seg(q, vec2(-0.02, 0.01), knee2, 0.044, 0.048);
        float d_bl_shin = tap_seg(q, knee2, mix(knee2, foot2, 0.58), 0.046, 0.032);
        float d_bl_boot = min(
            tap_seg(q, mix(knee2, foot2, 0.52), foot2, 0.030, 0.024),
            tap_seg(q, foot2, foot2 + vec2(0.055, 0.008), 0.022, 0.016)
        );
        paint_cel(dist, col, clit, min(d_bl_thigh, d_bl_shin), gi * 0.78, -1.0);
        paint_cel(dist, col, clit, d_bl_boot, under_col * 0.82, -1.0);

        // 4. Muscular V-tapered Torso, Gi Tunic, V-neck undershirt & Belt
        float d_torso = tap_seg(q, vec2(0.0, 0.01), shoulder, 0.046, 0.072);
        paint_cel(dist, col, clit, d_torso, gi, lit_base + 0.08);
        // Sculpted shoulder gi sleeve flare
        float d_sleeve = tap_seg(q, shoulder + vec2(-0.01, -0.005), mix(shoulder, elbow1, 0.42), 0.046, 0.036);
        paint_cel(dist, col, clit, d_sleeve, gi * 1.04, 1.0);
        // Contrasting V-neck undershirt & muscular chest collar
        float d_under = sd_spike(q, shoulder + vec2(0.035, -0.025), vec2(0.035, -0.055), 0.036);
        paint_cel(dist, col, clit, max(d_torso, d_under), under_col, 1.0);
        // Waist obi sash belt
        float d_belt = max(d_torso - 0.004, abs(q.y + 0.005) - 0.022);
        paint_cel(dist, col, clit, d_belt, under_col * 0.95, 0.5);

        // 5. Front leg (baggy anime gi pant + boot)
        float d_fl_thigh = tap_seg(q, vec2(0.015, 0.01), knee1, 0.046, 0.052);
        float d_fl_shin = tap_seg(q, knee1, mix(knee1, foot1, 0.58), 0.050, 0.033);
        float d_fl_boot = min(
            tap_seg(q, mix(knee1, foot1, 0.52), foot1, 0.031, 0.025),
            tap_seg(q, foot1, foot1 + vec2(0.062, 0.006), 0.023, 0.017)
        );
        paint_cel(dist, col, clit, min(d_fl_thigh, d_fl_shin), gi, lit_base + 0.14);
        paint_cel(dist, col, clit, d_fl_boot, under_col, 1.0);
        // Boot trim band
        float d_boot_trim = tap_seg(q, mix(knee1, foot1, 0.52), mix(knee1, foot1, 0.60), 0.033, 0.032);
        paint_cel(dist, col, clit, d_boot_trim, vec3(0.96, 0.82, 0.30), 1.0);

        // 6. Neck, Sharp Anime Jawline Head & Fierce Eye
        paint_cel(dist, col, clit, tap_seg(q, shoulder + vec2(0.015, -0.01), head, 0.024, 0.020), skin * 0.85, -0.5);
        float d_cranium = length(q - head) - 0.044;
        float d_jaw = sd_spike(q, head + vec2(0.005, 0.005), head + vec2(0.048, 0.028), 0.030);
        float d_head = min(d_cranium, d_jaw);
        paint_cel(dist, col, clit, d_head, skin, (q.x - head.x) + 0.012);
        // Intense furrowed anime brow & fierce eye
        float d_eye = seg(q, head + vec2(0.016, -0.002), head + vec2(0.036, 0.003)) - 0.0055;
        if (d_eye < 0.0) { col = vec3(0.05, 0.05, 0.09); clit = 0.0; }
        // Glinting bright pupil spark
        if (length(q - (head + vec2(0.030, 0.002))) < 0.0032) { col = vec3(0.95, 0.98, 1.0); clit = 1.0; }

        // 7. Iconic Spiky Anime Hair Silhouette (7 swept razor spikes!)
        vec2 hb = head + vec2(-0.008, -0.018);
        float d_hair = length(q - (head + vec2(-0.012, -0.022))) - 0.044;
        if (hair_style < 0.5) {
            // Hero: wild sweeping Super-Saiyan / Goku-inspired spiky flame crown!
            d_hair = min(d_hair, sd_spike(q, hb + vec2(0.015, -0.015), hb + vec2(0.075, -0.055), 0.026));
            d_hair = min(d_hair, sd_spike(q, hb + vec2(0.000, -0.024), hb + vec2(0.030, -0.115), 0.030));
            d_hair = min(d_hair, sd_spike(q, hb + vec2(-0.015, -0.022), hb + vec2(-0.045, -0.122), 0.032));
            d_hair = min(d_hair, sd_spike(q, hb + vec2(-0.024, -0.012), hb + vec2(-0.118, -0.088), 0.030));
            d_hair = min(d_hair, sd_spike(q, hb + vec2(-0.026, 0.004), hb + vec2(-0.132, -0.022), 0.028));
            d_hair = min(d_hair, sd_spike(q, hb + vec2(-0.022, 0.018), hb + vec2(-0.105, 0.035), 0.024));
            // Forehead bang lock
            d_hair = min(d_hair, sd_spike(q, hb + vec2(0.024, -0.010), hb + vec2(0.055, 0.015), 0.015));
        } else {
            // Rival: tall swept-up sharp flame-spiked anime rival hair!
            d_hair = min(d_hair, sd_spike(q, hb + vec2(0.010, -0.020), hb + vec2(0.052, -0.110), 0.028));
            d_hair = min(d_hair, sd_spike(q, hb + vec2(-0.005, -0.024), hb + vec2(-0.008, -0.145), 0.034));
            d_hair = min(d_hair, sd_spike(q, hb + vec2(-0.020, -0.020), hb + vec2(-0.075, -0.125), 0.030));
            d_hair = min(d_hair, sd_spike(q, hb + vec2(-0.026, -0.006), hb + vec2(-0.112, -0.068), 0.026));
            d_hair = min(d_hair, sd_spike(q, hb + vec2(-0.024, 0.012), hb + vec2(-0.092, -0.005), 0.022));
            d_hair = min(d_hair, sd_spike(q, hb + vec2(0.022, -0.014), hb + vec2(0.048, 0.006), 0.014));
        }
        float hair_lit = (q.y < head.y - 0.03 || q.x > head.x - 0.01) ? 1.0 : -1.0;
        paint_cel(dist, col, clit, d_hair, hair_col, hair_lit);

        // 8. Front Arm (outstretched meteor punch arm with muscular bicep, forearm, wristband & clenched fist)
        float d_f_upper = tap_seg(q, shoulder + vec2(0.015, 0.01), elbow1, 0.036, 0.029);
        float d_f_fore = tap_seg(q, elbow1, fist, 0.032, 0.025);
        paint_cel(dist, col, clit, d_f_upper, skin, 1.0);
        paint_cel(dist, col, clit, d_f_fore, skin, 1.0);
        float d_f_wrap = tap_seg(q, mix(elbow1, fist, 0.62), mix(elbow1, fist, 0.88), 0.029, 0.027);
        paint_cel(dist, col, clit, d_f_wrap, under_col, 1.0);
        // Sculpted clenched fist
        float d_fist = length((q - fist) * vec2(0.92, 1.05)) - 0.034;
        paint_cel(dist, col, clit, d_fist, skin * 1.04, 1.0);

        // Crisp anime rim-highlight on the upper/front facing edge
        float rim = smoothstep(-0.018, -0.006, dist) * step(0.0, lit_base + 0.05);
        col = mix(col, min(col * 1.32 + vec3(0.14), vec3(1.0)), rim * 0.48);

        // Bold manga black ink outline around silhouette
        float outline = smoothstep(-0.0085, -0.0038, dist);
        col = mix(col, vec3(0.04, 0.03, 0.07), outline);

        // High-contrast ink tone for the dramatic impact frame: bright cel rim/hair -> 1.0, shadow/outline -> 0.0
        ink_tone = (outline > 0.45) ? 0.0 : (clit > 0.5 && rim > 0.25 ? 1.0 : (dot(col, vec3(0.3, 0.59, 0.11)) > 0.58 ? 1.0 : 0.0));

        return vec4(col, 1.0 - smoothstep(-aa, aa, dist));
    }

    // Crackling anime ki aura & jagged lightning arcs around a fighter
    float ki_aura(vec2 p, vec2 center, float radius, float now, float seed) {
        vec2 o = p - center;
        float r = length(o * vec2(1.15, 0.72));
        float ang = atan(o.y, o.x);
        float tongues = 0.045 * sin(ang * 7.0 + now * 10.0 + seed)
                      + 0.030 * cos(ang * 13.0 - now * 16.0 + seed * 2.0)
                      + 0.020 * sin(o.y * 28.0 + now * 22.0);
        float band = exp(-pow(max((r - radius - tongues) / 0.055, 0.0), 1.8));
        float inner = (1.0 - smoothstep(radius - 0.04, radius + 0.08 + tongues, r)) * smoothstep(0.04, radius * 0.85, r);
        return clamp(band * 0.72 + inner * 0.55, 0.0, 1.0);
    }

    // Jagged electric ki spark bolt between two points
    float spark_bolt(vec2 p, vec2 a, vec2 b, float seed, float aa) {
        vec2 ba = b - a;
        vec2 nrm = normalize(vec2(-ba.y, ba.x));
        vec2 p0 = a;
        vec2 p1 = mix(a, b, 0.33) + nrm * (hash(seed + 1.1) - 0.5) * 0.075;
        vec2 p2 = mix(a, b, 0.67) + nrm * (hash(seed + 2.3) - 0.5) * 0.075;
        float d = min(seg(p, p0, p1), min(seg(p, p1, p2), seg(p, p2, b)));
        return 1.0 - smoothstep(0.003, 0.008 + aa, d);
    }

    // Rocky Dragon Ball canyon wasteland & fiery dramatic sunset sky
    vec3 arena(vec2 p, float now) {
        // Dramatic sunset-to-cobalt anime sky
        vec3 sky_top = vec3(0.09, 0.14, 0.34);
        vec3 sky_mid = vec3(0.42, 0.25, 0.44);
        vec3 sky_low = vec3(0.98, 0.56, 0.26);
        vec3 col = mix(sky_top, sky_mid, smoothstep(0.0, 0.42, p.y));
        col = mix(col, sky_low, smoothstep(0.32, 0.72, p.y));

        // Blazing low sunset glow behind the mid-air clash
        float sun_d = length((p - vec2(0.84, 0.54)) * vec2(0.85, 1.0));
        col += vec3(1.0, 0.78, 0.42) * 0.48 * exp(-sun_d * 2.6);
        col = mix(col, vec3(1.0, 0.96, 0.84), 1.0 - smoothstep(0.095, 0.115, sun_d));

        // Sweeping cel-shaded backlit anime cloud streaks
        float c1 = sin(p.x * 5.2 + now * 0.15) * 0.025 + sin(p.x * 11.0) * 0.012;
        float cloud_a = smoothstep(0.032, 0.0, abs(p.y - (0.24 + c1)));
        float cloud_b = smoothstep(0.024, 0.0, abs(p.y - (0.37 - c1 * 0.8)));
        col = mix(col, vec3(0.98, 0.78, 0.58), clamp(cloud_a * 0.38 + cloud_b * 0.30, 0.0, 0.55));

        // Far hazy blue-violet canyon mesas
        float far_h = 0.70 - 0.11 * smoothstep(0.2, 0.5, fract(p.x * 1.15 + 0.1)) * step(0.45, fract(p.x * 0.85))
                           - 0.06 * sin(p.x * 4.7) - 0.03 * cos(p.x * 13.0);
        if (p.y > far_h) {
            col = mix(vec3(0.28, 0.20, 0.34), vec3(0.44, 0.28, 0.36), smoothstep(far_h, far_h + 0.12, p.y));
        }

        // Near jagged Dragon Ball wasteland rock spires / buttes framing left & right
        float mesa_l = 0.76 - 0.26 * smoothstep(0.36, 0.16, p.x) + 0.035 * sin(p.x * 26.0);
        float mesa_r = 0.76 - 0.28 * smoothstep(1.22, 1.44, p.x) + 0.030 * cos(p.x * 22.0);
        float near_h = min(mesa_l, mesa_r);
        if (p.y > near_h) {
            float rim_edge = 1.0 - smoothstep(0.0, 0.018, p.y - near_h);
            vec3 rock = mix(vec3(0.30, 0.15, 0.18), vec3(0.16, 0.09, 0.14), smoothstep(near_h, 0.92, p.y));
            rock += vec3(0.95, 0.55, 0.25) * rim_edge * 0.45;
            col = rock;
        }

        // Perspective-rushing cracked wasteland canyon floor below the mid-air duel
        if (p.y > 0.79) {
            float depth = (p.y - 0.79) / 0.21;
            float gx = (p.x - 0.8) / (depth + 0.18);
            float ridge = step(0.08, fract(gx * 0.55)) * step(0.08, fract(1.0 / (depth + 0.16) * 0.45));
            vec3 ground_c = mix(vec3(0.48, 0.26, 0.22), vec3(0.18, 0.10, 0.14), depth);
            ground_c *= mix(0.78, 1.04, ridge);
            col = mix(col, ground_c, smoothstep(0.79, 0.81, p.y));
        }
        return col;
    }

    // Razor-sharp manga speedlines radiating from FOCUS
    float manga_speedlines(vec2 p, float count, float seed, float inner) {
        vec2 off = p - FOCUS;
        float r = length(off);
        float s = atan(off.y, off.x) / 6.283185 * count + 0.5;
        float id = floor(s);
        float across = abs(fract(s) - 0.5);
        float jitter = hash(id * 2.3 + seed);
        float start_r = inner + 0.18 * hash(id * 4.7 + seed);
        float wide = (0.04 + 0.34 * jitter) * smoothstep(start_r, start_r + 0.52, r);
        float on = step(0.24, hash(id * 3.1 + seed));
        return on * (1.0 - smoothstep(wide - 0.02, wide + 0.005, across)) * smoothstep(start_r, start_r + 0.035, r);
    }

    void main() {
        float time = u_beat.x;
        int phase = int(u_beat.y + 0.5);
        float impact_no = u_beat.z;
        float zoom = u_beat.w;
        float age = u_more.x;
        float finish_on = u_more.z;

        vec2 p = vec2(uv.x * 1.6, uv.y);
        // Camera zoomed on the mid-air clash point + impact shake
        vec2 w = FOCUS + (p - FOCUS) / zoom + vec2(u_more.y, u_more.w);
        float aa = fwidth(w.y) * 1.15;
        vec3 bg = arena(w, time);

        // Hero (Fighter A) rushes mid-air from the left and throws a full-extension meteor punch
        float windup = smoothstep(0.65, 0.98, time) * (1.0 - smoothstep(0.98, 1.18, time));
        float strike = smoothstep(1.00, 1.22, time) * (1.0 - smoothstep(1.85, 2.45, time));
        float ax = 0.28 + 0.14 * smoothstep(0.0, 0.55, time) + 0.19 * smoothstep(0.55, 1.22, time)
                 - 0.26 * smoothstep(2.45, 3.65, time);
        float ay = 0.55 - 0.03 * smoothstep(0.3, 1.2, time) + 0.015 * sin(time * 7.0) * (1.0 - strike);
        vec2 ahip = vec2(ax, ay);
        vec2 afist = mix(vec2(0.08, -0.11), vec2(-0.08, -0.09), windup);
        afist = mix(afist, vec2(0.25, -0.065), strike);
        vec2 aguard = mix(vec2(0.11, -0.15), vec2(-0.11, -0.10), strike);
        vec2 afoot1 = mix(vec2(0.06, 0.17), vec2(0.13, 0.15), strike);
        vec2 afoot2 = mix(vec2(-0.12, 0.16), vec2(-0.17, 0.13), strike);

        // Rival (Fighter B) braces mid-air in cross-arm guard, then rockets backward spinning on impact!
        float since = max(0.0, time - HIT_T);
        float flinch = smoothstep(0.0, 0.10, since);
        float brace = smoothstep(0.75, 1.22, time) * (1.0 - flinch);
        vec2 bhip = vec2(
            0.98 + 0.16 * flinch + 0.92 * since,
            0.53 - 0.34 * since + 0.014 * sin(time * 6.5) * (1.0 - flinch)
        );
        vec2 bfist = mix(vec2(0.10, -0.13), vec2(0.12, -0.09), brace);
        bfist = mix(bfist, vec2(-0.05, -0.29), flinch);
        vec2 bguard = mix(vec2(0.08, -0.16), vec2(0.11, -0.14), brace);
        bguard = mix(bguard, vec2(-0.14, -0.21), flinch);
        vec2 bfoot1 = mix(vec2(0.05, 0.16), vec2(0.11, 0.12), brace);
        bfoot1 = mix(bfoot1, vec2(0.10, 0.09), flinch);
        vec2 bfoot2 = mix(vec2(-0.09, 0.17), vec2(-0.12, 0.14), brace);
        bfoot2 = mix(bfoot2, vec2(-0.06, 0.14), flinch);

        // Crackling ki energy auras behind both martial artists
        vec3 col = bg;
        float aura_a = ki_aura(w, ahip + vec2(0.03, -0.06), 0.17 + 0.05 * strike, time, 1.0);
        float aura_b = ki_aura(w, bhip + vec2(-0.02, -0.06), 0.15 * (1.0 - 0.55 * flinch), time, 5.2);
        col += vec3(1.00, 0.80, 0.24) * aura_a * (0.42 + 0.35 * strike);
        col += vec3(0.45, 0.88, 1.00) * pow(max(aura_a, 0.0), 2.5) * 0.38;
        col += vec3(0.86, 0.24, 0.95) * aura_b * 0.42;

        // Render both sculpted anime fighters
        float ink_b = 0.0;
        float ink_a = 0.0;
        vec4 b = anime_fighter(
            w, bhip, -1.0, -4.6 * since * flinch, -0.08 * flinch + 0.03 * brace,
            bfist, bguard, bfoot1, bfoot2,
            vec3(0.24, 0.18, 0.52), vec3(0.88, 0.90, 0.96), vec3(0.86, 0.67, 0.55), vec3(0.14, 0.12, 0.26),
            1.0, time, aa, ink_b
        );
        vec4 a = anime_fighter(
            w, ahip, 1.0, 0.0, 0.03 + 0.11 * strike - 0.04 * windup,
            afist, aguard, afoot1, afoot2,
            vec3(0.06, 0.78, 0.69), vec3(0.17, 0.08, 0.24), vec3(0.80, 0.46, 0.34), vec3(0.97, 0.98, 1.00),
            0.0, time, aa, ink_a
        );
        col = mix(col, b.rgb, b.a);
        col = mix(col, a.rgb, a.a);

        // Crackling lightning arcs around the fighters & clash point
        float lseed = floor(time * 24.0);
        if (strike > 0.35 || (age >= 0.0 && age < 0.7)) {
            float l1 = spark_bolt(w, FOCUS, FOCUS + vec2(-0.18, -0.14), lseed + 1.0, aa);
            float l2 = spark_bolt(w, FOCUS, FOCUS + vec2(0.17, 0.13), lseed + 4.0, aa);
            float l3 = spark_bolt(w, FOCUS, FOCUS + vec2(0.14, -0.16), lseed + 7.0, aa);
            float l4 = spark_bolt(w, FOCUS, FOCUS + vec2(-0.15, 0.15), lseed + 11.0, aa);
            float bolts = clamp(l1 + l2 + l3 + l4, 0.0, 1.0);
            float bolt_str = age >= 0.0 ? exp(-age * 3.2) : strike * 0.6;
            col = mix(col, vec3(0.82, 0.96, 1.0), bolts * bolt_str * 0.92);
        }

        // Explosive hit starburst & radial shockwave ring on impact
        if (age >= 0.0) {
            vec2 o = w - FOCUS;
            float r = length(o);
            float ang = atan(o.y, o.x);

            // Expanding golden-white pressure shockwave ring
            float shock_r = mix(0.05, 0.62, 1.0 - exp(-age * 5.2));
            float shock_w = mix(0.025, 0.008, clamp(age * 1.4, 0.0, 1.0));
            float ring = (1.0 - smoothstep(shock_w - aa, shock_w + aa, abs(r - shock_r))) * exp(-age * 2.8);
            col += vec3(1.0, 0.92, 0.62) * ring * mix(0.45, 1.15, finish_on);

            // Multi-spiked anime clash starburst flash
            float size = mix(0.09, 0.21, finish_on) * (1.0 - exp(-age * 45.0)) * exp(-age * 2.5);
            float rays = 0.25 + 0.75 * pow(max(abs(cos(ang * 5.0 + 0.35)), 0.0), 4.5);
            float star = size * rays;
            float star_a = 1.0 - smoothstep(star - aa, star + aa, r);
            vec3 star_col = mix(vec3(1.0, 0.74, 0.18), vec3(1.0, 1.0, 0.96), clamp(1.0 - r / max(star, 0.001), 0.0, 1.0));
            col = mix(col, star_col, star_a);
        }

        // Beat 2: Freeze (hit-stop) — intense inward-rushing anime speedlines & vignette tension
        if (phase == 2) {
            vec2 o = p - FOCUS;
            float lines = manga_speedlines(p, 56.0, 5.0, 0.34);
            col = mix(col, vec3(1.0, 0.98, 0.90), 0.42 * lines);
            col *= 1.0 - 0.36 * smoothstep(0.44, 1.15, length(o));
        }

        // Beat 1: High-Contrast Manga Impact Frame!
        // Pure graphic black-and-white / inverted ink cut with razor-sharp radial manga speedlines & crackling sparks
        if (phase == 1) {
            float swap = mod(impact_no, 2.0);
            vec3 paper = vec3(1.0 - swap);
            vec3 ink = vec3(swap);

            // Dense razor-sharp primary & fine secondary manga speedlines
            float speed_main = manga_speedlines(p, 42.0, 1.0 + impact_no * 7.0, 0.08);
            float speed_fine = manga_speedlines(p, 96.0, 19.0 + impact_no * 11.0, 0.22);
            float lines = max(speed_main, speed_fine * 0.85);

            // Stark graphic radial shockwave ring & jagged impact cracks around FOCUS
            vec2 o = w - FOCUS;
            float r = length(o);
            float ang = atan(o.y, o.x);
            float flash_star = 0.18 * (0.28 + 0.72 * pow(max(abs(cos(ang * 6.0 + impact_no * 0.5)), 0.0), 4.0));
            float shock_ring = 1.0 - smoothstep(0.010, 0.014, abs(r - (0.24 + 0.06 * swap)));

            vec3 flat_col = mix(paper, ink, lines);
            flat_col = mix(flat_col, ink, shock_ring);

            // Bold high-contrast anime silhouettes of the clashing spiky-haired fighters
            float fig_a = max(a.a, b.a);
            float fig_ink = a.a > 0.5 ? ink_a : ink_b;
            // Solid dramatic silhouette with razor-white cel rims, flipped on odd frames!
            vec3 fig_col = vec3(abs(fig_ink - swap));
            col = mix(flat_col, fig_col, fig_a);

            // Blazing contrast starburst core right at the fist-guard impact point
            float core_mask = 1.0 - smoothstep(flash_star - aa, flash_star + aa, r);
            float core_inner = 1.0 - smoothstep(flash_star * 0.55 - aa, flash_star * 0.55 + aa, r);
            col = mix(col, ink, core_mask);
            col = mix(col, paper, core_inner);

            // Razor manga lightning bolts radiating out over the frame
            float ml1 = spark_bolt(w, FOCUS, FOCUS + vec2(-0.34, -0.26), impact_no * 13.0 + 2.0, aa);
            float ml2 = spark_bolt(w, FOCUS, FOCUS + vec2(0.32, 0.24), impact_no * 13.0 + 5.0, aa);
            float ml3 = spark_bolt(w, FOCUS, FOCUS + vec2(0.28, -0.30), impact_no * 13.0 + 9.0, aa);
            col = mix(col, paper, clamp(ml1 + ml2 + ml3, 0.0, 1.0));
        }

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers { u_beat: float4, u_more: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

fn smooth01(x: f64) -> f64 { let c = clamp(x, 0.0, 1.0); return c * c * (3 - 2 * c); }

// One chip in the row that names the current beat.
fn chip(x: f64, name: const u8[:], lit: bool) {
    round_rect(x, 90.5, 32, 7.5, 2.0, if lit { SUN } else { "rgba(8,8,20,0.78)" });
    box(x, 90.5, 32, 7.5, if lit { "#fff6c2" } else { "rgba(141,147,184,0.35)" });
    label(name, x + 16, 92.2, if lit { INK } else { "#a5accf" }, 4.4, 1.0);
}

export "impact-frame" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(FIGHT);
        built = true;
    }
    let finish = toggle("finish");
    let frames = floor(number_control("frames", 2) + 0.5);
    // How long the picture is held back from the game clock: the impact frames and the freeze.
    let held = if finish { frames * FRAME + FREEZE } else { 0.0 };
    // The whole show is a pure function of the clock, so scrubbing works.
    let t = time % (LOOP + held);
    var game = t;
    var beat = 0.0;
    var number = 0.0;
    var zoom = 1.0;
    var shake_x = 0.0;
    var shake_y = 0.0;
    if finish && t >= HIT {
        let into = t - HIT;
        let impact = frames * FRAME;
        if into < impact {
            game = HIT;
            beat = 1.0;
            number = floor(into / FRAME);
        } else if into < held {
            let freeze = (into - impact) / FREEZE;
            game = HIT;
            beat = 2.0;
            zoom = 1.0 + 0.12 * freeze;
            shake_x = 0.003 * sin(t * 120);
        } else {
            let after = into - held;
            game = t - held;
            beat = 3.0;
            // Punch in quickly, then ease back out.
            zoom = if after < 0.12 { 1.12 + 0.38 * smooth01(after / 0.12) } else { 1.0 + 0.5 * exp(-(after - 0.12) * 3.0) };
            shake_x = 0.012 * sin(after * 90) * exp(-after * 9);
            shake_y = 0.009 * cos(after * 77) * exp(-after * 9);
        }
    }
    let age = if t >= HIT { t - HIT } else { -1.0 };
    fill_screen(effect, Numbers {
        float4 { game as f32, beat as f32, number as f32, zoom as f32 },
        float4 { age as f32, shake_x as f32, if finish { 1.0 } else { 0.0 }, shake_y as f32 },
    });
    if finish {
        chip(30, "impact", beat == 1.0);
        chip(64, "freeze", beat == 2.0);
        chip(98, "zoom", beat == 3.0 && t - HIT - held < 1.0);
    }
}
