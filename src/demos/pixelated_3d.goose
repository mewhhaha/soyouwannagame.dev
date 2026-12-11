namespace pixelated_3d_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Pixel art from a 3D model (Dead Cells pipeline).
// Left half: smooth full-resolution 3D render (480x600 with 4x SSAA).
// Right half: the exact same 3D gothic warrior & dungeon arch rendered onto a tiny pixel grid
// with nearest-neighbour sampling and 3-step normal-mapped toon shading.

let FIGURE = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_view;   // time, yaw, rows of pixels on the right, width over height of one half
        vec4 u_opts;   // toon steps on, smooth upscaling on, 0, 0
    };

    vec2 rot(vec2 p, float a) {
        float c = cos(a), s = sin(a);
        return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
    }

    float hash21(vec2 p) {
        p = fract(p * vec2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
    }

    float cap(vec3 p, vec3 a, vec3 b, float r) {
        vec3 pa = p - a, ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
        return length(pa - ba * h) - r;
    }

    float tap_cap(vec3 p, vec3 a, vec3 b, float ra, float rb) {
        vec3 pa = p - a, ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
        return length(pa - ba * h) - mix(ra, rb, h);
    }

    float rbox(vec3 p, vec3 b, float r) {
        vec3 q = abs(p) - b;
        return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
    }

    float smin(float a, float b, float k) {
        float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
        return mix(b, a, h) - k * h * (1.0 - h);
    }

    vec2 near(vec2 a, vec2 b) {
        return a.x < b.x ? a : b;
    }

    // Dead Cells gothic warrior SDF:
    // Materials:
    //  1 = dark plated cuirass / tunic
    //  2 = billowing crimson scarf
    //  3 = dark armored boots & gauntlets
    //  4 = indigo-slate trousers / cloak skirt
    //  5 = burnished steel pauldrons & greaves
    //  6 = smoky fiery homunculus head
    //  7 = bright glowing eye spark (emissive)
    //  8 = gilded crossguard / belt buckle
    //  9 = gleaming broadsword blade
    vec2 figure(vec3 wp) {
        float t = u_view.x;
        float ph = t * 5.0;
        float bob = 0.055 * cos(2.0 * ph);
        float twist = 0.14 * sin(ph);

        vec3 p = wp;
        p.xz = rot(p.xz, u_view.y);

        // Heroic combat lean forward
        vec3 tp = p - vec3(0.0, 1.02 + bob, 0.0);
        tp.yz = rot(tp.yz, -0.14);
        tp.xz = rot(tp.xz, twist);

        // Dark plated cuirass + armored waist + split combat tunic tails
        float torso = rbox(tp - vec3(0.0, 0.24, 0.0), vec3(0.24, 0.27, 0.14), 0.08);
        float chest_ridge = rbox(tp - vec3(0.0, 0.30, 0.06), vec3(0.18, 0.15, 0.10), 0.05);
        float cuirass = smin(torso, chest_ridge, 0.06);
        vec2 d = vec2(cuirass, 1.0);

        // Leather war belt & gilded buckle
        float belt = rbox(tp - vec3(0.0, -0.02, 0.0), vec3(0.25, 0.065, 0.16), 0.03);
        d = near(d, vec2(belt, 3.0));
        float buckle = rbox(tp - vec3(0.0, -0.02, 0.16), vec3(0.075, 0.06, 0.03), 0.015);
        d = near(d, vec2(buckle, 8.0));

        // Tattered tunic coat flaps at hips
        float flap_l = tap_cap(p, vec3(-0.20, 0.96 + bob, -0.04), vec3(-0.28, 0.56 + bob, -0.16 + 0.07 * sin(ph)), 0.11, 0.06);
        float flap_r = tap_cap(p, vec3(0.20, 0.96 + bob, -0.04), vec3(0.26, 0.58 + bob, -0.16 - 0.07 * sin(ph)), 0.11, 0.06);
        d = near(d, vec2(min(flap_l, flap_r), 1.0));

        // Burnished iron shoulder pauldrons
        float paul_l = length((tp - vec3(-0.34, 0.45, 0.0)) * vec3(0.85, 1.15, 0.95)) - 0.15;
        float paul_r = length((tp - vec3(0.35, 0.46, 0.02)) * vec3(0.85, 1.15, 0.95)) - 0.16;
        d = near(d, vec2(min(paul_l, paul_r), 5.0));

        // Legs: articulated thighs, knees, armored greaves & heavy cuffed boots
        for (int i = 0; i < 2; i++) {
            float side = i == 0 ? 1.0 : -1.0;
            float lph = ph + (i == 0 ? 0.0 : 3.14159);
            float sw = sin(lph);
            float lift = max(0.0, cos(lph));
            vec3 hip = vec3(0.165 * side, 0.90 + bob, -0.02);
            vec3 knee = hip + vec3(0.03 * side, -0.34 + 0.08 * lift, 0.24 * sw + 0.12);
            vec3 ankle = hip + vec3(0.02 * side, -0.74 + 0.13 * lift, 0.46 * sw - 0.02);
            vec3 toe = ankle + vec3(0.0, -0.07, 0.16);
            d = near(d, vec2(tap_cap(p, hip, knee, 0.12, 0.095), 4.0));
            d = near(d, vec2(tap_cap(p, knee, ankle, 0.095, 0.082), 5.0));
            d = near(d, vec2(tap_cap(p, ankle + vec3(0.0, 0.04, 0.0), toe, 0.105, 0.09), 3.0));
        }

        // Left arm (off-hand balanced back/guarding with bracer)
        float sw_l = sin(ph);
        vec3 sh_l = vec3(-0.34, 1.44 + bob, -0.04);
        vec3 el_l = sh_l + vec3(-0.14, -0.25, -0.18 + 0.18 * sw_l);
        vec3 hn_l = el_l + vec3(0.02, -0.22, 0.20 + 0.22 * sw_l);
        d = near(d, vec2(tap_cap(p, sh_l, el_l, 0.092, 0.078), 4.0));
        d = near(d, vec2(tap_cap(p, el_l, hn_l, 0.082, 0.075), 3.0));
        d = near(d, vec2(length(p - hn_l) - 0.095, 3.0));

        // Right arm (sword arm gripping broadsword ready in front/side)
        vec3 sh_r = vec3(0.35, 1.45 + bob, 0.02);
        vec3 el_r = sh_r + vec3(0.16, -0.24, 0.12 - 0.10 * sw_l);
        vec3 hn_r = el_r + vec3(0.10, -0.14, 0.26 - 0.08 * sw_l);
        d = near(d, vec2(tap_cap(p, sh_r, el_r, 0.095, 0.08), 4.0));
        d = near(d, vec2(tap_cap(p, el_r, hn_r, 0.085, 0.078), 3.0));
        d = near(d, vec2(length(p - hn_r) - 0.10, 3.0));

        // Gleaming Gothic Broadsword held in right hand, angled heroically forward & upward
        vec3 sp = p - hn_r;
        sp.xy = rot(sp.xy, -0.35 - 0.08 * sw_l);
        sp.yz = rot(sp.yz, 0.72 + 0.08 * sin(ph));
        // Grip & gilded pommel
        float grip = cap(sp, vec3(0.0, -0.26, 0.0), vec3(0.0, 0.14, 0.0), 0.042);
        d = near(d, vec2(grip, 3.0));
        float pommel = length(sp - vec3(0.0, -0.30, 0.0)) - 0.075;
        float guard = rbox(sp - vec3(0.0, 0.15, 0.0), vec3(0.24, 0.038, 0.05), 0.018);
        d = near(d, vec2(min(pommel, guard), 8.0));
        // Faceted tapered steel blade with sharp tip
        float bl_y = clamp((sp.y - 0.18) / 1.32, 0.0, 1.0);
        float bw = mix(0.088, 0.012, pow(max(bl_y, 0.0), 1.6));
        float bt = mix(0.026, 0.008, bl_y);
        float blade = rbox(sp - vec3(0.0, 0.84, 0.0), vec3(bw, 0.66, bt), 0.010);
        // Carve slight fuller & sharp diamond edge feel
        blade = max(blade, abs(sp.z) - (bt + 0.015) + abs(sp.x) * 0.22);
        d = near(d, vec2(blade, 9.0));

        // Billowing Crimson Scarf: layered wrapped collar + two dramatic rippling tails
        float collar_a = cap(p, vec3(-0.27, 1.56 + bob, 0.06), vec3(0.27, 1.56 + bob, 0.06), 0.115);
        float collar_b = cap(p, vec3(-0.24, 1.59 + bob, -0.10), vec3(0.24, 1.59 + bob, -0.10), 0.115);
        float scarf = smin(collar_a, collar_b, 0.06);
        vec3 prev1 = vec3(0.14, 1.58 + bob, -0.16);
        vec3 prev2 = vec3(-0.08, 1.55 + bob, -0.18);
        for (int i = 1; i < 6; i++) {
            float fi = float(i);
            float wave1 = sin(t * 7.5 - fi * 1.15) * (0.06 + 0.055 * fi);
            float lift1 = cos(t * 6.2 - fi * 0.9) * (0.04 * fi);
            vec3 cur1 = vec3(0.18 + 0.07 * fi + wave1, 1.58 + bob - 0.06 * fi + lift1, -0.16 - 0.24 * fi);
            scarf = smin(scarf, tap_cap(p, prev1, cur1, 0.095 - 0.009 * fi, 0.085 - 0.009 * fi), 0.04);
            prev1 = cur1;

            if (i < 5) {
                float wave2 = sin(t * 8.2 - fi * 1.3 + 1.4) * (0.05 + 0.045 * fi);
                vec3 cur2 = vec3(-0.10 - 0.04 * fi + wave2, 1.52 + bob - 0.10 * fi + lift1 * 0.8, -0.18 - 0.21 * fi);
                scarf = smin(scarf, tap_cap(p, prev2, cur2, 0.075 - 0.008 * fi, 0.065 - 0.008 * fi), 0.04);
                prev2 = cur2;
            }
        }
        d = near(d, vec2(scarf, 2.0));

        // Glowing Smoky Fiery Homunculus Head (Dead Cells Beheaded!)
        vec3 hc = vec3(0.0, 1.88 + bob, 0.04);
        vec3 hp = p - hc;
        // Organic flickering flame displacement
        float fl_x = 0.045 * sin(t * 9.0 + hp.y * 7.5);
        float fl_z = 0.04 * cos(t * 8.0 + hp.y * 6.5);
        float head_core = length(hp - vec3(fl_x * 0.4, 0.0, fl_z * 0.4)) - 0.27;
        // Rising flame plume crown & licking wisps
        float plume1 = tap_cap(hp, vec3(0.0, 0.06, -0.02), vec3(0.06 + fl_x, 0.56, -0.22 + fl_z), 0.21, 0.04);
        float plume2 = tap_cap(hp, vec3(-0.10, 0.08, -0.04), vec3(-0.22 - fl_x * 0.8, 0.44, -0.18 - fl_z * 0.5), 0.14, 0.03);
        float plume3 = tap_cap(hp, vec3(0.11, 0.06, -0.02), vec3(0.24 + fl_x * 0.7, 0.38, -0.14 + fl_z * 0.6), 0.13, 0.03);
        float plume4 = tap_cap(hp, vec3(0.0, 0.22, -0.08), vec3(-0.04 + fl_x * 1.3, 0.72, -0.34), 0.11, 0.015);
        float flame_head = smin(head_core, plume1, 0.12);
        flame_head = smin(flame_head, plume2, 0.10);
        flame_head = smin(flame_head, plume3, 0.10);
        flame_head = smin(flame_head, plume4, 0.09);
        d = near(d, vec2(flame_head, 6.0));

        // Piercing Bright Glowing Eye Spark on the front of the dark flame head!
        vec3 ep = hp - vec3(0.0, 0.02, 0.24);
        float eye_orb = length(ep * vec3(1.15, 0.85, 1.3)) - 0.072;
        float eye_flare = rbox(ep, vec3(0.12, 0.022, 0.03), 0.012);
        d = near(d, vec2(min(eye_orb, eye_flare), 7.0));

        return d;
    }

    vec3 normal_at(vec3 p) {
        vec2 e = vec2(1.0, -1.0) * 0.002;
        return normalize(e.xyy * figure(p + e.xyy).x + e.yyx * figure(p + e.yyx).x +
                         e.yxy * figure(p + e.yxy).x + e.xxx * figure(p + e.xxx).x);
    }

    vec3 base_colour(float m, vec3 pos) {
        if (m < 1.5) return vec3(0.19, 0.26, 0.38);  // dark slate cuirass
        if (m < 2.5) return vec3(0.88, 0.16, 0.22);  // vibrant crimson scarf
        if (m < 3.5) return vec3(0.14, 0.12, 0.19);  // dark leather/iron boots
        if (m < 4.5) return vec3(0.24, 0.22, 0.42);  // indigo trousers
        if (m < 5.5) return vec3(0.46, 0.54, 0.66);  // burnished steel pauldrons
        if (m < 6.5) {
            // Fiery smoky homunculus gradient: dark crimson-violet smoke -> hot orange core
            float h = clamp((pos.y - 1.65) / 0.85, 0.0, 1.0);
            vec3 smoky = vec3(0.20, 0.07, 0.18);
            vec3 ember = vec3(0.95, 0.34, 0.12);
            vec3 flame = vec3(1.00, 0.68, 0.20);
            float core = smoothstep(0.65, 0.0, h);
            return mix(smoky, mix(ember, flame, core * 0.6), smoothstep(0.95, 0.15, h));
        }
        if (m < 7.5) return vec3(1.00, 0.96, 0.62);  // bright glowing eye spark
        if (m < 8.5) return vec3(0.90, 0.70, 0.24);  // gilded crossguard & buckle
        return vec3(0.80, 0.88, 0.96);               // gleaming broadsword steel
    }

    // Gothic stone dungeon arch & moonlit Prisoners' Quarters backdrop
    vec3 dungeon_backdrop(vec3 ro, vec3 rd, float toon, float t) {
        float flicker = 0.88 + 0.12 * sin(t * 11.0) * cos(t * 7.3);

        // Deep night sky visible through the pointed gothic arch
        float sky_k = clamp(rd.y * 1.9 + 0.35, 0.0, 1.0);
        if (toon > 0.5) sky_k = floor(sky_k * 4.0 + 0.5) / 4.0;
        vec3 col = mix(vec3(0.24, 0.34, 0.54), vec3(0.06, 0.08, 0.18), sky_k);

        // Intersect backdrop wall plane at z = -2.4
        if (rd.z < -0.05) {
            float wt = (-2.4 - ro.z) / rd.z;
            vec3 wp = ro + rd * wt;

            // Moon glow through arch opening
            vec2 moon_off = wp.xy - vec2(0.45, 2.35);
            float mdist = length(moon_off);
            float moon_disc = 1.0 - smoothstep(0.32, 0.36, mdist);
            float moon_halo = exp(-mdist * 1.35) * 0.42;
            if (toon > 0.5) {
                moon_disc = step(0.5, moon_disc);
                moon_halo = floor(moon_halo * 3.0 + 0.5) / 3.0;
            }
            col += vec3(0.42, 0.58, 0.85) * moon_halo;
            col = mix(col, vec3(0.86, 0.93, 1.00), moon_disc * 0.85);

            // Distant gothic spire silhouettes outside the arch
            float spire_h = 0.95 + 0.55 * step(0.62, fract(wp.x * 0.55 + 0.2))
                                 + 0.35 * step(0.75, fract(wp.x * 1.35));
            if (wp.y < spire_h) {
                col = mix(col, vec3(0.10, 0.14, 0.26), 0.72);
            }

            // Pointed Gothic Stone Arch opening
            // Two overlapping circles centered left/right form a classic pointed gothic ogive arch
            float ax = abs(wp.x);
            float arch_r = length(vec2(ax + 0.72, max(wp.y - 1.48, 0.0))) - 1.98;
            float arch_open = (wp.y < 1.48) ? (ax - 1.26) : arch_r;

            // Stonework wall & carved bevelled arch rim
            if (arch_open > 0.0) {
                // Carved masonry brick grid
                float row = floor(wp.y * 3.2);
                float bx = fract(wp.x * 1.4 + mod(row, 2.0) * 0.5);
                float by = fract(wp.y * 3.2);
                float mortar = step(0.06, bx) * step(0.08, by);
                float brick_var = hash21(vec2(floor(wp.x * 1.4 + mod(row, 2.0) * 0.5), row));

                vec3 stone = mix(vec3(0.13, 0.16, 0.26), vec3(0.22, 0.27, 0.39), brick_var * 0.75);
                stone *= mix(0.55, 1.0, mortar);

                // Carved beveled stone arch trim / voussoirs
                if (arch_open < 0.24) {
                    float rib = smoothstep(0.0, 0.10, arch_open) * (1.0 - smoothstep(0.18, 0.24, arch_open));
                    stone = mix(stone, vec3(0.32, 0.39, 0.54), 0.55 + 0.35 * rib);
                }

                // Vertical fluted stone columns flanking the arch
                float col_band = abs(ax - 1.56);
                if (col_band < 0.20 && wp.y < 2.2) {
                    float flute = 0.5 + 0.5 * cos((ax - 1.56) * 45.0);
                    stone = mix(stone, vec3(0.28, 0.34, 0.48), 0.35 + 0.25 * flute);
                }

                // Warm flickering dungeon wall sconces on both stone pillars
                vec2 torch_p = vec2(ax - 1.55, wp.y - 1.62);
                float td = length(torch_p);
                float glow = exp(-td * 1.45) * 0.78 * flicker;
                if (toon > 0.5) glow = floor(glow * 3.0 + 0.5) / 3.0;
                stone += vec3(0.95, 0.44, 0.14) * glow;

                // Torch flame itself
                float tf = length((torch_p - vec2(0.0, 0.08)) * vec2(1.4, 0.85));
                if (tf < 0.11) {
                    stone = mix(vec3(1.0, 0.52, 0.14), vec3(1.0, 0.92, 0.55), 1.0 - tf / 0.11);
                } else if (abs(torch_p.x) < 0.045 && torch_p.y < 0.02 && torch_p.y > -0.22) {
                    stone = vec3(0.10, 0.09, 0.14);
                }

                // Quantize stone palette cleanly in toon mode
                if (toon > 0.5) {
                    stone = floor(stone * 7.0 + 0.5) / 7.0;
                }
                col = stone;
            }
        }

        // Weathered dungeon flagstone floor (y = 0)
        if (rd.y < -0.008) {
            float ft = -ro.y / rd.y;
            vec3 gp = ro + rd * ft;
            if (gp.z > -2.55) {
                float frow = floor(gp.z * 1.6);
                float fx = fract(gp.x * 1.2 + mod(frow, 2.0) * 0.5);
                float fz = fract(gp.z * 1.6);
                float seam = step(0.05, fx) * step(0.05, fz);
                float tile_h = hash21(vec2(floor(gp.x * 1.2 + mod(frow, 2.0) * 0.5), frow));
                vec3 floor_col = mix(vec3(0.16, 0.22, 0.30), vec3(0.24, 0.32, 0.42), tile_h);
                floor_col *= mix(0.62, 1.0, seam);

                // Warm torch bounce + moonlight pool on the flagstones
                float pool = exp(-length(gp.xz) * 0.42);
                floor_col += vec3(0.14, 0.18, 0.26) * pool;
                floor_col += vec3(0.26, 0.11, 0.04) * exp(-length(vec2(abs(gp.x) - 1.5, gp.z + 2.0)) * 0.65) * flicker;

                // Warrior contact shadow
                float sh = 1.0 - smoothstep(0.25, 1.05, length(gp.xz * vec2(0.95, 1.25)));
                if (toon > 0.5) {
                    sh = step(0.45, sh);
                    floor_col = floor(floor_col * 7.0 + 0.5) / 7.0;
                }
                col = mix(floor_col, floor_col * 0.42, sh);
            }
        }
        return col;
    }

    vec3 render(vec2 p, float toon) {
        float t = u_view.x;
        vec2 s = vec2((p.x - 0.5) * u_view.w, 0.5 - p.y);
        vec3 ro = vec3(0.0, 1.65, 5.4);
        vec3 fw = normalize(vec3(0.0, 1.22, 0.0) - ro);
        vec3 rt = normalize(cross(fw, vec3(0.0, 1.0, 0.0)));
        vec3 up = cross(rt, fw);
        vec3 rd = normalize(fw * 1.62 + rt * s.x + up * s.y);

        vec3 col = dungeon_backdrop(ro, rd, toon, t);

        // Bounding sphere around the warrior + broadsword + scarf
        vec3 oc = ro - vec3(0.0, 1.25, 0.0);
        float b = dot(oc, rd);
        if (b * b - dot(oc, oc) + 2.65 * 2.65 > 0.0) {
            float dist_t = max(0.0, -b - 2.65);
            float mat = -1.0;
            for (int i = 0; i < 68; i++) {
                vec2 h = figure(ro + rd * dist_t);
                if (h.x < 0.0012) { mat = h.y; break; }
                dist_t += h.x * 0.85;
                if (dist_t > 9.5) break;
            }
            if (mat >= 0.0) {
                vec3 pos = ro + rd * dist_t;
                vec3 n = normal_at(pos);
                vec3 base = base_colour(mat, pos);

                // Emissive fiery head & glowing eye spark
                if (mat > 6.5 && mat < 7.5) {
                    col = vec3(1.0, 0.96, 0.68);
                } else if (mat > 5.5 && mat < 6.5) {
                    float rim = pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 1.6);
                    vec3 fire = mix(base, vec3(1.0, 0.48, 0.14), rim * 0.75);
                    if (toon > 0.5) {
                        float step_f = rim > 0.45 ? 1.0 : (pos.y < 2.0 ? 0.55 : 0.15);
                        fire = step_f > 0.8 ? vec3(1.0, 0.62, 0.18) : (step_f > 0.4 ? vec3(0.86, 0.24, 0.16) : vec3(0.24, 0.08, 0.20));
                    }
                    col = fire;
                } else {
                    vec3 key_dir = normalize(vec3(0.58, 0.76, 0.50));
                    vec3 torch_dir = normalize(vec3(-0.78, 0.22, -0.35));
                    float lit = dot(n, key_dir);
                    float back_rim = max(0.0, dot(n, torch_dir)) * pow(max(1.0 - max(dot(n, -rd), 0.0), 0.0), 1.8);
                    vec3 hv = normalize(key_dir - rd);
                    float spec = pow(max(dot(n, hv), 0.0), mat > 8.5 ? 28.0 : 14.0);
                    float is_metal = (mat > 4.5 && mat < 5.5) || (mat > 7.5) ? 1.0 : 0.0;

                    // Dead Cells colour ramp: shadows lean deep indigo-violet, highlights lean warm
                    vec3 dark = base * vec3(0.42, 0.44, 0.68);
                    vec3 mid = base * vec3(0.86, 0.86, 0.94);
                    vec3 light = base * 1.14 + vec3(0.06, 0.05, 0.02);

                    if (toon > 0.5) {
                        col = lit > 0.52 ? light : (lit > 0.02 ? mid : dark);
                        if (is_metal > 0.5 && spec > 0.35) col = mix(col, vec3(0.98, 0.99, 1.0), 0.75);
                        if (back_rim > 0.32) col = mix(col, vec3(1.0, 0.52, 0.18), 0.55);
                        // Crisp dark pixel-art rim on silhouette edge
                        if (max(dot(n, -rd), 0.0) < 0.20) col *= 0.42;
                    } else {
                        col = mix(dark, mid, smoothstep(-0.32, 0.28, lit));
                        col = mix(col, light, smoothstep(0.18, 0.88, lit));
                        col += vec3(0.95, 0.98, 1.0) * spec * (0.20 + 0.65 * is_metal);
                        col += vec3(0.95, 0.45, 0.14) * back_rim * 0.55;
                    }
                }
            }
        }
        return clamp(col, 0.0, 1.0);
    }

    void main() {
        float toon = u_opts.x;
        bool left = uv.x < 0.5;
        vec2 p = vec2(left ? uv.x * 2.0 : (uv.x - 0.5) * 2.0, uv.y);
        vec3 col;
        if (left) {
            // Full HD half (480x600) with 4x supersampling so 3D edges are silky smooth.
            vec2 px = vec2(1.0 / 480.0, 1.0 / 600.0);
            col = (render(p + px * vec2(-0.25, -0.25), 0.0) + render(p + px * vec2(0.25, -0.25), 0.0) +
                   render(p + px * vec2(-0.25, 0.25), 0.0) + render(p + px * vec2(0.25, 0.25), 0.0)) * 0.25;
        } else {
            // Low-resolution Dead Cells sprite grid: each pixel cell is rendered once at its centre.
            float rows = floor(u_view.z + 0.5);
            vec2 cells = vec2(floor(rows * u_view.w + 0.5), rows);
            if (u_opts.y > 0.5) {
                // Smooth bilinear upscaling: blurs the four nearest cells together.
                vec2 g = p * cells - 0.5;
                vec2 f = fract(g);
                vec2 c0 = floor(g) + 0.5;
                vec3 a = render(clamp(c0 / cells, 0.0, 1.0), toon);
                vec3 b = render(clamp((c0 + vec2(1.0, 0.0)) / cells, 0.0, 1.0), toon);
                vec3 c = render(clamp((c0 + vec2(0.0, 1.0)) / cells, 0.0, 1.0), toon);
                vec3 d = render(clamp((c0 + vec2(1.0, 1.0)) / cells, 0.0, 1.0), toon);
                col = mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
            } else {
                col = render((floor(p * cells) + 0.5) / cells, toon);
            }
        }
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { u_view: float4, u_opts: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;

export "pixelated-3d" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(FIGURE);
        built = true;
    }
    let rows = clamp(round(number_control("rows", 56)), 16.0, 160.0);
    let toon_on = toggle("toon");
    let smooth_on = toggle("smooth");
    // The warrior turns steadily in place, or follows the pointer when hovered.
    var yaw = 0.55 + time * 0.55;
    if hover { yaw = (px - 80) / 80 * 3.14159; }
    fill_screen(effect, Numbers {
        float4 { time as f32, yaw as f32, rows as f32, 0.8 },
        float4 { if toon_on { 1.0 } else { 0.0 }, if smooth_on { 1.0 } else { 0.0 }, 0.0, 0.0 },
    });

    // Crisp gothic divider & clean HD badges
    rect(79.5, 0, 1.0, 100, "#090b14");
    line_w(80.0, 0, 80.0, 100, "#3b496e", 0.35);

    round_rect(3.0, 3.0, 31.0, 8.0, 2.0, "rgba(8, 10, 20, 0.78)");
    box(3.0, 3.0, 31.0, 8.0, "rgba(120, 148, 210, 0.45)");
    label("FULL 3D", 18.5, 4.7, "#eef2ff", 4.4, 1.0);

    round_rect(83.0, 3.0, 34.0, 8.0, 2.0, "rgba(8, 10, 20, 0.78)");
    box(83.0, 3.0, 34.0, 8.0, "rgba(255, 198, 92, 0.5)");
    label_number(rows, 0, 96.5, 4.7, "#ffd447", 4.4, 2.0);
    label("PX", 98.5, 4.7, "#eef2ff", 4.4, 0.0);
}
