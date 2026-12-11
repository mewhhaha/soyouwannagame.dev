namespace z_fighting_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A dusk city boulevard demonstrating real 16-bit depth-buffer precision and Z-fighting.
// Road markings lie 4.5 mm above the asphalt and street-art murals lie 9 mm in front of the
// brick wall. Standard 1/z 16-bit depth spends almost all precision near the near plane, so
// far decals fight their backing surface; Reversed-Z half-float spreads precision evenly.

let ZFIGHT_SHADER = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_frame;  // time, near_plane, reversed_z, 0
        vec4 u_eye;    // eye xyz, 0
        vec4 u_fwd;    // fwd xyz, 0
        vec4 u_right;  // right xyz, 0
        vec4 u_up;     // up xyz, 0
    };

    const float FAR = 400.0;
    const float FOCAL = 0.96;
    const vec3 HAZE = vec3(0.92, 0.56, 0.45);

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

    // Authentic 16-bit depth buffer quantization (smaller returned value = nearer).
    float stored_depth(float z, float near_p, bool rev) {
        if (rev) {
            float v = clamp(near_p / max(z, 1e-4), 1e-7, 1.0);
            float e = floor(log2(v));
            float qscale = exp2(10.0 - e);
            return -floor(v * qscale + 0.5) / qscale;
        }
        float inv_n = 1.0 / near_p;
        float inv_f = 1.0 / FAR;
        float ndc = clamp((inv_n - 1.0 / z) / (inv_n - inv_f), 0.0, 1.0);
        return floor(65535.0 * ndc + 0.5);
    }

    // Warm golden pools of streetlight cast every 15 m along the left curb.
    vec3 lamp_lighting(vec3 p) {
        float kz = 8.0 + 15.0 * floor((p.z - 8.0) / 15.0 + 0.5);
        float dz = p.z - max(kz, 8.0);
        float dx = p.x + 4.15;
        float r2 = dx * dx + dz * dz;
        float pool = exp(-r2 / 22.0);
        vec3 amb = vec3(0.58, 0.56, 0.72);
        vec3 warm = vec3(1.15, 0.86, 0.50) * pool * 0.78;
        return amb + warm;
    }

    vec3 eval_sky(vec3 dir) {
        float inv_z = 1.0 / max(dir.z, 0.02);
        float across = dir.x * inv_z * 96.0;
        float above = dir.y * inv_z * 96.0;

        // Twilight sunset gradient from glowing peach-apricot to deep indigo zenith.
        float h = clamp(above / 36.0, 0.0, 1.0);
        vec3 col = mix(vec3(0.98, 0.60, 0.42), vec3(0.42, 0.25, 0.48), smoothstep(0.0, 0.42, h));
        col = mix(col, vec3(0.14, 0.13, 0.34), smoothstep(0.32, 1.0, h));

        // Soft sunset clouds glowing amber along the horizon.
        if (above > 1.5) {
            float cl = noise2(vec2(across * 0.045, above * 0.14)) * 0.65
                     + noise2(vec2(across * 0.11, above * 0.30) + 4.2) * 0.35;
            float cm = smoothstep(0.50, 0.76, cl) * smoothstep(2.0, 14.0, above) * (1.0 - 0.6 * h);
            col = mix(col, vec3(1.0, 0.72, 0.52), cm * 0.55);
        }

        // Far background skyline layer (soft purple haze).
        float far_b = floor((across + 11.0) / 9.0);
        float far_roof = 3.2 + 12.5 * hash21(vec2(far_b, 9.1));
        if (above < far_roof) {
            col = mix(vec3(0.46, 0.30, 0.48), vec3(0.64, 0.40, 0.48), clamp(1.0 - above / 16.0, 0.0, 1.0));
        }

        // Near skyline layer with warm illuminated office windows.
        float near_b = floor((across + 3.0) / 6.5);
        float near_roof = 2.2 + 9.2 * hash21(vec2(near_b, 3.3));
        if (above < near_roof) {
            vec3 bldg = vec3(0.24, 0.18, 0.34);
            float wx = fract(across * 0.55);
            float wy = fract(above * 0.55);
            float win_h = hash21(vec2(floor(across * 0.55), floor(above * 0.55)));
            if (wx > 0.24 && wx < 0.72 && wy > 0.26 && wy < 0.74 && win_h > 0.58 && above > 0.6) {
                bldg = mix(vec3(1.0, 0.84, 0.52), vec3(0.95, 0.70, 0.42), fract(win_h * 7.3));
            }
            col = bldg;
        }
        return col;
    }

    vec3 paint_ground(vec3 p) {
        float x = p.x;
        float z = p.z;
        vec3 light = lamp_lighting(p);
        if (abs(x) < 3.50) {
            // Textured asphalt boulevard with subtle aggregate grit & tire wear tracks.
            float grit = noise2(vec2(x * 7.5, z * 4.5)) * 0.08 + noise2(vec2(x * 24.0, z * 14.0)) * 0.04;
            float w_d = (abs(x) - 1.65) * 2.4;
            float wear = exp(-(w_d * w_d)) * 0.035;
            vec3 asphalt = vec3(0.21 + grit - wear, 0.22 + grit - wear, 0.29 + grit - wear);
            return asphalt * light;
        }
        if (abs(x) < 5.50) {
            // Granite curb lip + concrete paving slabs with expansion joints.
            bool curb = abs(x) < 3.68;
            float seam_z = smoothstep(0.015, 0.045, min(fract(z / 1.6), 1.0 - fract(z / 1.6)));
            float seam_x = smoothstep(0.015, 0.04, abs(abs(x) - 3.68));
            float slab_var = hash21(vec2(floor(x), floor(z / 1.6))) * 0.05;
            vec3 conc = curb
                ? vec3(0.60, 0.57, 0.64)
                : vec3(0.49 + slab_var, 0.46 + slab_var, 0.53 + slab_var);
            conc *= (0.72 + 0.28 * seam_z * seam_x);
            return conc * light;
        }
        // Dusk roadside grass verge on the far left.
        float g = noise2(vec2(x * 2.5, z * 1.8));
        return vec3(0.15, 0.28 + 0.06 * g, 0.24 + 0.04 * g) * light;
    }

    bool paint_road_decals(vec3 p, out vec3 col) {
        float x = p.x;
        float z = p.z;
        if (abs(x) >= 3.45) return false;
        vec3 light = lamp_lighting(p);
        float grit = 0.92 + 0.12 * noise2(vec2(x * 16.0, z * 10.0));

        // Double/dashed amber-gold center divider line.
        bool center_dash = abs(x) < 0.095 && fract(z / 6.0) < 0.46;
        if (center_dash) {
            col = vec3(0.99, 0.78, 0.26) * grit * light;
            return true;
        }
        // Bold white zebra crosswalk stripes every 20 m.
        bool zebra = fract((z - 4.5) / 20.0) < 0.16 && abs(x) < 2.95 && fract((x + 3.3) / 1.05) < 0.54;
        if (zebra) {
            col = vec3(0.95, 0.93, 0.88) * grit * light;
            return true;
        }
        // Crisp white curb-side edge lines.
        bool edge_line = abs(abs(x) - 3.22) < 0.095;
        if (edge_line) {
            col = vec3(0.94, 0.92, 0.87) * grit * light;
            return true;
        }
        // Vibrant emerald painted bike lane strip on the left lane.
        if (x > -3.02 && x < -1.88) {
            bool lane_border = abs(x + 1.92) < 0.055;
            col = (lane_border ? vec3(0.94, 0.93, 0.88) : vec3(0.18, 0.68, 0.44)) * grit * light;
            return true;
        }
        return false;
    }

    vec3 paint_wall(vec3 p) {
        float y = p.y;
        float z = p.z;
        // Stone plinth at base & cornice trim near roof.
        if (y < 0.45) {
            float blk = smoothstep(0.02, 0.05, min(fract(z * 0.7), 1.0 - fract(z * 0.7)));
            return vec3(0.36, 0.31, 0.37) * (0.82 + 0.18 * blk);
        }
        if (y > 6.55) {
            return vec3(0.48, 0.38, 0.44) * (0.90 + 0.10 * smoothstep(6.55, 6.75, y));
        }
        float row = floor(y / 0.28);
        vec2 buv = vec2(z / 0.58 + mod(row, 2.0) * 0.5, y / 0.28);
        vec2 bid = floor(buv);
        vec2 bf = fract(buv);
        float mx = smoothstep(0.025, 0.065, min(bf.x, 1.0 - bf.x));
        float my = smoothstep(0.05, 0.11, min(bf.y, 1.0 - bf.y));
        float tint = hash21(bid);
        float rough = noise2(vec2(z * 8.0, y * 10.0));
        vec3 brick = mix(vec3(0.56, 0.25, 0.23), vec3(0.74, 0.35, 0.28), tint) * (0.90 + 0.16 * rough);
        vec3 mortar = vec3(0.32, 0.23, 0.29);
        // Subtle dusk sky gradient shading along height of wall.
        float height_lit = 0.78 + 0.28 * clamp(y / 6.5, 0.0, 1.0);
        return mix(mortar, brick, mx * my) * height_lit;
    }

    bool paint_posters(vec3 p, out vec3 col) {
        float y = p.y;
        float z = p.z;
        if (y < 0.95 || y > 3.25) return false;
        float cell_z = floor(z / 3.4);
        float s = fract(z / 3.4) * 3.4;
        float h = y - 0.95; // 0 .. 2.3
        if (s > 3.05) return false;

        // Crisp cream poster border.
        if (s < 0.11 || s > 2.94 || h < 0.11 || h > 2.19) {
            col = vec3(0.95, 0.93, 0.87);
            return true;
        }
        float k = mod(cell_z, 3.0);
        if (k < 0.5) {
            // Retro coastal sunset street-art mural.
            float sun_d = length(vec2(s - 1.52, h - 1.32));
            float wave1 = 0.72 + 0.24 * sin(s * 2.6 + 0.4);
            float wave2 = 0.44 + 0.14 * sin(s * 4.2 + 1.8);
            if (h < wave2) col = vec3(0.11, 0.27, 0.42);
            else if (h < wave1) col = vec3(0.16, 0.42, 0.54);
            else if (sun_d < 0.56) col = mix(vec3(1.0, 0.58, 0.24), vec3(1.0, 0.86, 0.34), clamp((h - 0.8) / 1.0, 0.0, 1.0));
            else col = mix(vec3(0.24, 0.78, 0.72), vec3(0.18, 0.52, 0.68), clamp((h - 0.7) / 1.5, 0.0, 1.0));
            return true;
        }
        if (k < 1.5) {
            // Bold magenta & cream diagonal pop-art stripes with central gold diamond.
            float dia = abs(s - 1.52) + abs(h - 1.15);
            if (dia < 0.52) col = vec3(1.0, 0.80, 0.26);
            else if (fract((s + h) / 0.72) < 0.46) col = vec3(0.99, 0.93, 0.89);
            else col = vec3(0.89, 0.20, 0.50);
            return true;
        }
        // Stylized amber mountain crest against midnight indigo sky.
        float peak1 = 1.78 - abs(s - 1.52) * 1.05;
        float peak2 = 1.28 - abs(s - 0.82) * 0.95;
        float moon = length(vec2(s - 2.28, h - 1.72));
        if (h < peak2) col = vec3(0.92, 0.34, 0.26);
        else if (h < peak1) col = vec3(1.0, 0.56, 0.22);
        else if (moon < 0.24) col = vec3(0.99, 0.93, 0.74);
        else col = vec3(0.18, 0.21, 0.52);
        return true;
    }

    vec3 apply_haze(vec3 col, float z) {
        return mix(col, HAZE, 1.0 - exp(-z / 145.0));
    }

    void main() {
        float near_p = u_frame.y;
        bool rev = u_frame.z > 0.5;
        vec3 eye = u_eye.xyz;
        vec3 fwd = u_fwd.xyz;
        vec3 right = u_right.xyz;
        vec3 up = u_up.xyz;

        vec2 sc = vec2(uv.x - 0.5, 0.5 - uv.y) * vec2(1.6, 1.0);
        // Ray direction normalized along fwd so dot(ray_step, fwd) = 1.0 (t == view-space z!).
        vec3 rstep = fwd + right * (sc.x / FOCAL) + up * (sc.y / FOCAL);

        vec3 col = eval_sky(normalize(rstep));
        float best_d = 1e9;
        float best_z = FAR;

        // 1. Ground plane (y = 0.0).
        if (rstep.y < -1e-6) {
            float z = -eye.y / rstep.y;
            if (z > near_p && z < FAR) {
                vec3 p = eye + rstep * z;
                if (p.x >= -42.0 && p.x <= 5.0 && p.z >= 0.0 && p.z <= 320.0) {
                    float d = stored_depth(z, near_p, rev);
                    if (d < best_d) {
                        best_d = d;
                        best_z = z;
                        col = apply_haze(paint_ground(p), z);
                    }
                }
            }
        }

        // 2. Right brick building wall (x = 5.0).
        if (abs(rstep.x) > 1e-6) {
            float z = (5.0 - eye.x) / rstep.x;
            if (z > near_p && z < FAR) {
                vec3 p = eye + rstep * z;
                if (p.y >= 0.0 && p.y <= 7.2 && p.z >= 0.0 && p.z <= 320.0) {
                    float d = stored_depth(z, near_p, rev);
                    if (d < best_d) {
                        best_d = d;
                        best_z = z;
                        col = apply_haze(paint_wall(p), z);
                    }
                }
            }
        }

        // 3. Row of dusk streetlights on the left curb (z = 8 + 15*k).
        float halo = 0.0;
        for (int k = 0; k < 14; k++) {
            float pz = 8.0 + 15.0 * float(k);
            float z = (pz - eye.z) / max(rstep.z, 1e-5);
            if (z <= near_p || z >= FAR) continue;
            vec3 p = eye + rstep * z;
            // Vertical pole + horizontal lantern arm + glowing amber fixture.
            bool hit_pole = (abs(p.x + 4.22) < 0.075 && p.y >= 0.0 && p.y <= 5.15)
                         || (p.x >= -4.30 && p.x <= -3.35 && p.y >= 5.02 && p.y <= 5.18);
            bool hit_bulb = (p.x >= -3.85 && p.x <= -3.22 && p.y >= 4.86 && p.y <= 5.08);
            if (hit_pole || hit_bulb) {
                float d = stored_depth(z, near_p, rev);
                if (d < best_d) {
                    best_d = d;
                    best_z = z;
                    vec3 lc = hit_bulb ? vec3(1.0, 0.93, 0.68) : vec3(0.15, 0.14, 0.22);
                    col = apply_haze(lc, z);
                }
            }
            // Soft atmospheric glow around visible lamp bulbs.
            if (z < best_z + 0.5) {
                vec2 dp = p.xy - vec2(-3.55, 4.96);
                float g = exp(-dot(dp, dp) * 1.4) * exp(-z / 95.0);
                halo += g * 0.42;
            }
        }

        // 4. Coplanar road markings (4.5 mm above the asphalt): tested against the SAME 16-bit depth!
        if (rstep.y < -1e-6) {
            float z = (0.0045 - eye.y) / rstep.y;
            if (z > near_p && z < FAR) {
                vec3 p = eye + rstep * z;
                if (p.z >= 0.0 && p.z <= 320.0) {
                    vec3 decal_c;
                    if (paint_road_decals(p, decal_c)) {
                        float d = stored_depth(z, near_p, rev);
                        if (d < best_d) {
                            best_d = d;
                            best_z = z;
                            col = apply_haze(decal_c, z);
                        }
                    }
                }
            }
        }

        // 5. Coplanar street-art murals (9 mm in front of the brick wall): tested against the SAME 16-bit depth!
        if (abs(rstep.x) > 1e-6) {
            float z = (4.991 - eye.x) / rstep.x;
            if (z > near_p && z < FAR) {
                vec3 p = eye + rstep * z;
                if (p.z >= 0.0 && p.z <= 320.0) {
                    vec3 mural_c;
                    if (paint_posters(p, mural_c)) {
                        float d = stored_depth(z, near_p, rev);
                        if (d < best_d) {
                            best_d = d;
                            best_z = z;
                            col = apply_haze(mural_c, z);
                        }
                    }
                }
            }
        }

        col += vec3(1.0, 0.78, 0.42) * min(halo, 0.85);
        col = col / (col * 0.14 + vec3(0.89));
        col = clamp(col, 0.0, 1.0);
        col += (hash21(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers {
    u_frame: float4,
    u_eye: float4,
    u_fwd: float4,
    u_right: float4,
    u_up: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

export "z-fighting" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(ZFIGHT_SHADER);
        built = true;
    }
    let near_p = number_control("near", 0.1);
    let rev = toggle("reversed");
    let drift = if hover { (px - 80.0) / 80.0 } else { 0.42 * sin(time * 0.55) };
    let pitch = 0.2;
    let roll = 0.035 + 0.04 * drift;
    let cp = cos(pitch);
    let sp = sin(pitch);
    let cr = cos(roll);
    let sr = sin(roll);

    // Camera basis matching original perspective over the avenue.
    let ex = 0.8 * drift;
    let ey = 3.2 + 0.04 * sin(time * 1.7);
    let ez = 0.0;
    let fx = 0.0;
    let fy = -sp;
    let fz = cp;
    let ux = sr;
    let uy = cp * cr;
    let uz = sp * cr;
    let rx = cr;
    let ry = -cp * sr;
    let rz = -sp * sr;

    fill_screen(effect, Numbers {
        float4 { time as f32, near_p as f32, if rev { 1.0 } else { 0.0 }, 0.0 },
        float4 { ex as f32, ey as f32, ez as f32, 0.0 },
        float4 { fx as f32, fy as f32, fz as f32, 0.0 },
        float4 { rx as f32, ry as f32, rz as f32, 0.0 },
        float4 { ux as f32, uy as f32, uz as f32, 0.0 },
    });
}
