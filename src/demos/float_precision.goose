namespace float_precision_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let SCALE = 21.5;
let ZOOM = 40.0;
let NOSE_X = 1.72;
let NOSE_Y = 0.0;

let SPACE_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_a;     // time, step_px_x, step_px_y, floating
        vec4 u_b;     // cam_ox, cam_oy, 0, 0
    };

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float noise2(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 w = f * f * (3.0 - 2.0 * f);
        return mix(
            mix(hash12(i), hash12(i + vec2(1.0, 0.0)), w.x),
            mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), w.x),
            w.y
        );
    }

    float fbm(vec2 p) {
        return noise2(p) * 0.52 + noise2(p * 2.05 + vec2(4.1, 1.7)) * 0.28
             + noise2(p * 4.3 + vec2(9.2, 6.4)) * 0.14 + noise2(p * 8.7) * 0.06;
    }

    void main() {
        float now = u_a.x;
        vec2 p = uv * vec2(160.0, 100.0);

        // Deep space backdrop with subtle diagonal Milky Way dust band
        vec3 col = mix(vec3(0.010, 0.014, 0.038), vec3(0.020, 0.028, 0.068), uv.y);
        float mw_d = abs((uv.x - 0.42) * 0.55 + (uv.y - 0.35) * 0.85);
        float mw_n = fbm(uv * vec2(6.5, 4.5) + vec2(now * 0.005, 0.0));
        float mw = exp(-mw_d * mw_d * 18.0) * smoothstep(0.32, 0.85, mw_n);
        col += vec3(0.05, 0.055, 0.115) * mw;

        // Crisp multi-layer orbital starfield slowly drifting right-to-left
        for (int layer = 0; layer < 2; layer++) {
            float sc = layer == 0 ? 185.0 : 95.0;
            float drift = layer == 0 ? now * 0.35 : now * 0.65;
            vec2 g = vec2((p.x + drift) * (sc / 160.0), p.y * (sc / 160.0)) + vec2(float(layer) * 33.1, float(layer) * 19.7);
            vec2 cell = floor(g);
            vec2 f = fract(g);
            float h = hash12(cell + float(layer) * 17.3);
            if (h > (layer == 0 ? 0.972 : 0.986)) {
                vec2 ctr = vec2(hash12(cell + 11.3), hash12(cell + 47.9)) * 0.6 + 0.2;
                float d = length(f - ctr);
                float tw = 0.72 + 0.28 * sin(now * (2.0 + fract(h * 83.0) * 2.5) + h * 50.0);
                float sz = layer == 0 ? 0.10 : 0.15;
                float st = (exp(-d * d / (sz * sz)) * 0.75 + smoothstep(sz, 0.0, d) * 0.85) * tw;
                vec3 tint = mix(vec3(0.74, 0.86, 1.0), vec3(1.0, 0.91, 0.72), fract(h * 27.1));
                col += tint * st * (layer == 0 ? 0.75 : 1.05);
            }
        }

        // Massive curved Kerbin horizon below the spacecraft
        vec2 k_ctr = vec2(62.0, 355.0);
        float k_rad = 282.0;
        vec2 kd = p - k_ctr;
        float r = length(kd);

        if (r < k_rad) {
            float depth_in = k_rad - r;
            float lat = sqrt(max(depth_in, 0.0));
            float ang = atan(kd.x, -kd.y);
            vec2 surf_uv = vec2(ang * 14.0 + now * 0.14, lat * 0.42);

            float cont = fbm(surf_uv * 1.15 + vec2(2.3, 4.1));
            float detail = fbm(surf_uv * 4.5 + vec2(8.1, 1.4));
            float cl_raw = fbm(surf_uv * 2.1 + vec2(now * 0.035 + 14.2, -3.7));
            float cl_sh = fbm(surf_uv * 2.1 + vec2(now * 0.035 + 14.28, -3.82));
            float clouds = smoothstep(0.51, 0.74, cl_raw);

            vec3 kcol;
            if (cont > 0.51) {
                float elev = clamp((cont - 0.51) / 0.34, 0.0, 1.0);
                vec3 beach = vec3(0.84, 0.76, 0.54);
                vec3 green = vec3(0.24, 0.54, 0.25);
                vec3 highland = vec3(0.54, 0.47, 0.36);
                vec3 snow = vec3(0.92, 0.95, 0.99);
                kcol = elev < 0.08 ? mix(beach, green, elev / 0.08)
                     : elev < 0.55 ? mix(green, highland, (elev - 0.08) / 0.47)
                     : mix(highland, snow, (elev - 0.55) / 0.45);
                kcol *= 0.85 + 0.28 * detail;
            } else {
                float deep = clamp((0.51 - cont) / 0.32, 0.0, 1.0);
                kcol = mix(vec3(0.11, 0.46, 0.74), vec3(0.03, 0.17, 0.45), deep);
                // Orbital sun reflection across Kerbin's oceans
                float sun_x = (ang + 0.08) * 3.8;
                float glint = exp(-sun_x * sun_x * 2.2) * exp(-depth_in * 0.06) * (0.65 + 0.35 * detail);
                kcol += vec3(0.95, 0.90, 0.74) * glint * 0.45;
            }

            // Cloud shadows & sunlit puffy white cloud deck
            kcol *= 1.0 - smoothstep(0.52, 0.74, cl_sh) * 0.28;
            vec3 cl_col = mix(vec3(0.76, 0.84, 0.95), vec3(1.0, 0.99, 0.96), smoothstep(0.0, 10.0, depth_in));
            kcol = mix(kcol, cl_col, clouds * 0.88);

            // Orbital lighting curve & bright blue Rayleigh limb haze
            float lit_x = clamp(0.92 - kd.x / 220.0, 0.38, 1.15);
            kcol *= lit_x;
            float limb = exp(-depth_in * 0.22);
            kcol = mix(kcol, vec3(0.46, 0.78, 1.0), clamp(limb * 0.90, 0.0, 0.92));
            kcol += vec3(0.32, 0.68, 1.0) * exp(-depth_in * 0.95) * 0.65;
            col = kcol;
        } else {
            // Luminous Rayleigh atmospheric halo above Kerbin's limb
            float gap = r - k_rad;
            float thin_rim = exp(-gap * 0.72) * 1.15;
            float soft_halo = exp(-gap * 0.14) * 0.52;
            float lit_x = clamp(0.95 - kd.x / 240.0, 0.35, 1.1);
            vec3 atmo = mix(vec3(0.14, 0.46, 0.98), vec3(0.62, 0.90, 1.0), exp(-gap * 0.45));
            col += atmo * (thin_rim + soft_halo) * lit_x;
        }

        // Subtle 32-bit float precision lattice dots in space when step is large enough to see
        vec2 step_px = u_a.yz;
        if (u_a.w < 0.5 && step_px.x >= 2.2 && step_px.y >= 2.2) {
            vec2 rel = p - u_b.xy;
            vec2 cell_f = abs(fract(rel / step_px + 0.5) - 0.5) * step_px;
            float dot_d = length(cell_f);
            float dot_a = (1.0 - smoothstep(0.35, 0.75, dot_d)) * 0.55;
            col = mix(col, vec3(0.34, 0.56, 0.96), dot_a);
        }

        col += (hash12(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

let ROCKET_VS = embed_shader("vert", """
    #version 450
    layout(set = 1, binding = 0) uniform RocketVerts {
        vec4 u_c01[24];  // p0.x, p0.y, p1.x, p1.y (stage coords, 32-bit quantized!)
        vec4 u_c23[24];  // p2.x, p2.y, p3.x, p3.y
        vec4 u_kind[24]; // material kind, param1, param2, 0
    };
    layout(location = 0) out vec2 v_uv;
    layout(location = 1) out vec4 v_kind;

    void main() {
        int id = gl_VertexIndex / 6;
        int c = gl_VertexIndex % 6;
        vec4 c01 = u_c01[id];
        vec4 c23 = u_c23[id];

        vec2 pos;
        vec2 q_uv;
        if (c == 0) { pos = c01.xy; q_uv = vec2(0.0, 0.0); }
        else if (c == 1) { pos = c01.zw; q_uv = vec2(1.0, 0.0); }
        else if (c == 2) { pos = c23.xy; q_uv = vec2(1.0, 1.0); }
        else if (c == 3) { pos = c01.xy; q_uv = vec2(0.0, 0.0); }
        else if (c == 4) { pos = c23.xy; q_uv = vec2(1.0, 1.0); }
        else { pos = c23.zw; q_uv = vec2(0.0, 1.0); }

        v_uv = q_uv;
        v_kind = u_kind[id];
        gl_Position = vec4(pos.x / 80.0 - 1.0, 1.0 - pos.y / 50.0, 0.0, 1.0);
    }
    """);

let ROCKET_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 v_uv;
    layout(location = 1) in vec4 v_kind;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform RocketFrag {
        vec4 u_f;  // time, 0, 0, 0
    };

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    // 3D cylindrical lighting along v_uv.y (0 = top lit rim, 1 = bottom Kerbin-bounced rim)
    vec3 shade_cylinder(vec3 base_col, float y_coord, float spec_pow, float spec_str) {
        float ny = clamp((y_coord - 0.5) * 1.92, -0.98, 0.98);
        float nz = sqrt(max(1.0 - ny * ny, 0.02));
        vec3 n = vec3(0.0, -ny, nz);
        vec3 sun = normalize(vec3(0.25, 0.78, 0.58));
        vec3 bounce = normalize(vec3(0.0, -0.85, 0.52));
        float ndl = max(dot(n, sun), 0.0);
        float ndb = max(dot(n, bounce), 0.0);
        vec3 hv = normalize(sun + vec3(0.0, 0.0, 1.0));
        float spec = pow(max(dot(n, hv), 0.0), spec_pow) * spec_str;
        vec3 col = base_col * (0.20 + 0.92 * ndl)
                 + base_col * vec3(0.18, 0.44, 0.76) * ndb * 0.42
                 + vec3(1.0, 0.97, 0.90) * spec;
        return col;
    }

    void main() {
        float now = u_f.x;
        int kind = int(v_kind.x + 0.5);
        vec2 u = v_uv;

        // Kind 0: Glowing animated blue plasma exhaust plume
        if (kind == 0) {
            // u.x = 0 at nozzle throat, 1 at plume tail; u.y = 0..1 across width
            float ay = abs(u.y - 0.5) * 2.0;
            float taper = mix(0.88, 0.10, u.x);
            float turb = 0.06 * sin(u.x * 26.0 - now * 38.0) + 0.04 * sin(u.x * 48.0 - now * 62.0);
            float width = max(taper + turb * u.x, 0.02);
            float radial = exp(-(ay * ay) / max(width * width * 0.42, 0.002));
            float axial = (1.0 - smoothstep(0.0, 1.0, u.x)) * smoothstep(0.0, 0.08, u.x);
            // Mach shock diamonds along exhaust core
            float shock = 0.72 + 0.28 * pow(max(0.5 + 0.5 * cos(u.x * 19.0 - now * 16.0), 0.0), 3.0);
            float core = exp(-(ay * ay) / max(width * width * 0.09, 0.001)) * (1.0 - u.x * 0.85) * shock;
            float flick = 0.92 + 0.08 * sin(now * 47.0);
            vec3 plume = vec3(0.10, 0.52, 1.0) * radial * 1.1 + vec3(0.55, 0.94, 1.0) * core * 1.6 + vec3(1.0, 1.0, 1.0) * core * core * 0.9;
            float alpha = clamp((radial * 0.88 + core * 0.95) * axial * flick, 0.0, 1.0);
            if (alpha < 0.01) discard;
            color = vec4(plume * flick, alpha);
            return;
        }

        // Kind 1: Articulated blue-silicon Solar Panel Array
        if (kind == 1) {
            float frame = min(min(u.x, 1.0 - u.x), min(u.y, 1.0 - u.y));
            vec3 col;
            if (frame < 0.065) {
                col = vec3(0.76, 0.72, 0.58); // metallic gold-silver frame
            } else {
                vec2 cell = fract(vec2(u.x * 4.0, u.y * 8.0));
                float grid = (cell.x < 0.08 || cell.x > 0.92 || cell.y < 0.09 || cell.y > 0.91) ? 1.0 : 0.0;
                float glint = 0.5 + 0.5 * sin(u.x * 3.5 + u.y * 2.2 + now * 0.7);
                vec3 silicon = mix(vec3(0.06, 0.18, 0.44), vec3(0.14, 0.36, 0.76), glint * 0.65 + (1.0 - u.y) * 0.35);
                col = mix(silicon, vec3(0.76, 0.86, 0.96), grid * 0.75);
                // Specular orbital sun sweep across panel glass
                float sh_d = (u.x * 0.7 + u.y * 0.45 - 0.55 - 0.12 * sin(now * 0.5)) * 6.0;
                float sheen = exp(-sh_d * sh_d);
                col += vec3(0.42, 0.68, 1.0) * sheen * 0.45;
            }
            color = vec4(col, 1.0);
            return;
        }

        // Kind 2: Solar strut / antenna boom
        if (kind == 2) {
            vec3 col = shade_cylinder(vec3(0.68, 0.72, 0.80), u.y, 32.0, 0.5);
            color = vec4(col, 1.0);
            return;
        }

        // Kind 3: Engine bell nozzle (ribbed dark titanium + hot blue inner glow)
        if (kind == 3) {
            float rib = 0.88 + 0.12 * sin(u.x * 28.0);
            vec3 base = mix(vec3(0.22, 0.25, 0.32), vec3(0.42, 0.46, 0.55), rib);
            vec3 col = shade_cylinder(base, u.y, 36.0, 0.65);
            // Hot blue plasma back-reflection at nozzle exit rim (u.x near 0)
            col += vec3(0.18, 0.62, 1.0) * exp(-u.x * 7.0) * 0.55;
            float edge = min(min(u.x, 1.0 - u.x), min(u.y, 1.0 - u.y));
            if (edge < 0.03) col *= 0.45;
            color = vec4(col, 1.0);
            return;
        }

        // Kind 4: Iconic KSP Orange Jumbo-64 Fuel Tank
        if (kind == 4) {
            float mottle = hash12(floor(u * vec2(48.0, 24.0)));
            vec3 base = mix(vec3(0.84, 0.38, 0.11), vec3(0.95, 0.49, 0.17), 0.5 + 0.5 * mottle);
            // Metallic white-silver end flanges and structural weld rings
            if (u.x < 0.07 || u.x > 0.93) {
                base = vec3(0.80, 0.83, 0.88);
            } else if (abs(u.x - 0.50) < 0.025 || abs(u.x - 0.18) < 0.015 || abs(u.x - 0.82) < 0.015) {
                base = vec3(0.42, 0.24, 0.14);
            } else if (u.x > 0.72 && u.x < 0.80) {
                // Classic black/white aerospace roll-pattern stripe
                float chk = step(0.5, fract(u.y * 4.0));
                base = mix(vec3(0.12, 0.13, 0.18), vec3(0.95, 0.95, 0.92), chk);
            }
            // Subtle longitudinal tank corrugation lines
            base *= 0.94 + 0.06 * sin(u.y * 44.0);
            vec3 col = shade_cylinder(base, u.y, 24.0, 0.28);
            float border = min(min(u.x, 1.0 - u.x), min(u.y, 1.0 - u.y));
            if (border < 0.025) col *= 0.42;
            color = vec4(col, 1.0);
            return;
        }

        // Kind 5: White side thruster / booster pod with crimson nose/tail accent
        if (kind == 5) {
            vec3 base = vec3(0.92, 0.93, 0.95);
            if (u.x > 0.72) base = vec3(0.86, 0.22, 0.24);
            else if (u.x < 0.14) base = vec3(0.28, 0.31, 0.40);
            else if (abs(u.x - 0.35) < 0.04) base = vec3(0.20, 0.22, 0.28);
            vec3 col = shade_cylinder(base, u.y, 40.0, 0.45);
            float border = min(min(u.x, 1.0 - u.x), min(u.y, 1.0 - u.y));
            if (border < 0.03) col *= 0.42;
            color = vec4(col, 1.0);
            return;
        }

        // Kind 6: Dark gunmetal stage decoupler ring with hazard stripes
        if (kind == 6) {
            vec3 base = vec3(0.24, 0.26, 0.34);
            if (u.x > 0.28 && u.x < 0.72) {
                float hz = step(0.5, fract(u.y * 6.0 + u.x * 1.5));
                base = mix(vec3(0.14, 0.15, 0.20), vec3(0.96, 0.76, 0.16), hz);
            }
            vec3 col = shade_cylinder(base, u.y, 30.0, 0.40);
            color = vec4(col, 1.0);
            return;
        }

        // Kind 7: Conical Mk1-3 Crew Capsule with thermal tiles & glowing porthole window
        if (kind == 7) {
            vec3 base = vec3(0.84, 0.87, 0.92);
            // Dark ablative heatshield lip at base (u.x < 0.10)
            if (u.x < 0.10) base = vec3(0.20, 0.21, 0.26);
            // Subtle thermal tile panel grid
            if (abs(fract(u.x * 4.0) - 0.5) > 0.46 || abs(fract(u.y * 5.0) - 0.5) > 0.46) {
                base *= 0.84;
            }
            // Dark nose band
            if (u.x > 0.86) base = vec3(0.28, 0.32, 0.42);
            vec3 col = shade_cylinder(base, u.y, 42.0, 0.55);

            // Circular glowing cabin porthole window
            vec2 win_p = (u - vec2(0.46, 0.36)) * vec2(1.0, 1.18);
            float wd = length(win_p);
            if (wd < 0.17) {
                if (wd > 0.13) {
                    col = vec3(0.20, 0.23, 0.30); // steel bezel
                } else {
                    float gl = 1.0 - wd / 0.13;
                    vec3 cabin = mix(vec3(0.12, 0.42, 0.88), vec3(0.62, 0.92, 1.0), gl);
                    // Crisp glass highlight dot
                    float hl = smoothstep(0.05, 0.01, length(win_p - vec2(-0.04, -0.04)));
                    col = mix(cabin, vec3(1.0), hl * 0.85);
                }
            }
            float border = min(min(u.x, 1.0 - u.x), min(u.y, 1.0 - u.y));
            if (border < 0.025) col *= 0.40;
            color = vec4(col, 1.0);
            return;
        }

        // Kind 8: Metallic docking port nose cap
        vec3 cap_col = shade_cylinder(vec3(0.60, 0.65, 0.76), u.y, 50.0, 0.7);
        if (u.x > 0.75) cap_col = vec3(0.95, 0.78, 0.32); // gold docking sensor tip
        color = vec4(cap_col, 1.0);
    }
    """);

struct SpaceNumbers {
    a: float4,
    b: float4,
}

struct RocketVertNumbers {
    c01: float4[24],
    c23: float4[24],
    kind: float4[24],
}

struct RocketFragNumbers {
    f: float4,
}

var space_pipe = gfx::Pipeline { 0 };
var rocket_pipe = gfx::Pipeline { 0 };
var built = false;

struct View { ship: f64[2], cam: f64[2], c: f32, s: f32, floating: bool }

fn to_camera(v: View, local: f64[2]) -> f64[2] {
    let lx = local[0] as f32;
    let ly = local[1] as f32;
    let rx = lx * v.c - ly * v.s;
    let ry = lx * v.s + ly * v.c;
    if v.floating {
        return [((v.ship[0] - v.cam[0]) as f32 + rx) as f64, ((v.ship[1] - v.cam[1]) as f32 + ry) as f64];
    }
    let wx = v.ship[0] as f32 + rx;
    let wy = v.ship[1] as f32 + ry;
    return [(wx - v.cam[0] as f32) as f64, (wy - v.cam[1] as f32) as f64];
}

fn float_step(x: f64) -> f64 { pow(2.0, floor(log2(max(abs(x), 1e-30))) - 23.0) }

fn to_screen(v: View, local: f64[2]) -> f64[2] {
    let p = to_camera(v, local);
    return [70.0 + p[0] * SCALE, 48.0 - p[1] * SCALE];
}

var q_c01 = [float4 { 0.0, 0.0, 0.0, 0.0 }; 24];
var q_c23 = [float4 { 0.0, 0.0, 0.0, 0.0 }; 24];
var q_kind = [float4 { 0.0, 0.0, 0.0, 0.0 }; 24];
var q_count = 0;

// Add one 3D-shaded spacecraft quad whose 4 corners are quantized individually in f32 space!
// p0=(0,0) top-left, p1=(1,0) top-right, p2=(1,1) bottom-right, p3=(0,1) bottom-left
fn push_part(v: View, a: f64[2], b: f64[2], c: f64[2], d: f64[2], mat: f64) {
    if q_count >= 24 { return; }
    let p0 = to_screen(v, a);
    let p1 = to_screen(v, b);
    let p2 = to_screen(v, c);
    let p3 = to_screen(v, d);
    q_c01[q_count] = float4 { p0[0] as f32, p0[1] as f32, p1[0] as f32, p1[1] as f32 };
    q_c23[q_count] = float4 { p2[0] as f32, p2[1] as f32, p3[0] as f32, p3[1] as f32 };
    q_kind[q_count] = float4 { mat as f32, 0.0, 0.0, 0.0 };
    q_count = q_count + 1;
}

fn build_spacecraft(v: View) {
    q_count = 0;
    // 1. Glowing blue plasma exhaust plume behind engine nozzle (u.x = 0 at bell exit, 1 at tail)
    push_part(v, [-1.70, 0.44], [-3.25, 0.56], [-3.25, -0.56], [-1.70, -0.44], 0.0);

    // 2. Solar array struts & twin articulated blue-silicon solar panel wings (top & bottom)
    push_part(v, [-0.36, 0.80], [-0.24, 0.80], [-0.24, 0.52], [-0.36, 0.52], 2.0);
    push_part(v, [-0.36, -0.52], [-0.24, -0.52], [-0.24, -0.80], [-0.36, -0.80], 2.0);
    push_part(v, [-0.72, 1.54], [0.12, 1.54], [0.12, 0.78], [-0.72, 0.78], 1.0);
    push_part(v, [-0.72, -0.78], [0.12, -0.78], [0.12, -1.54], [-0.72, -1.54], 1.0);

    // 3. White side thruster pods (top & bottom of orange tank)
    push_part(v, [-1.25, 0.86], [-0.52, 0.86], [-0.52, 0.52], [-1.25, 0.52], 5.0);
    push_part(v, [-1.25, -0.52], [-0.52, -0.52], [-0.52, -0.86], [-1.25, -0.86], 5.0);

    // 4. Engine bell nozzle
    push_part(v, [-1.75, 0.50], [-1.18, 0.34], [-1.18, -0.34], [-1.75, -0.50], 3.0);

    // 5. Iconic KSP Orange Jumbo-64 Fuel Tank
    push_part(v, [-1.18, 0.58], [0.46, 0.58], [0.46, -0.58], [-1.18, -0.58], 4.0);

    // 6. Dark steel decoupler ring with hazard stripes
    push_part(v, [0.46, 0.61], [0.64, 0.61], [0.64, -0.61], [0.46, -0.61], 6.0);

    // 7. Conical Crew Command Capsule with porthole window
    push_part(v, [0.64, 0.58], [1.42, 0.28], [1.42, -0.28], [0.64, -0.58], 7.0);

    // 8. Nose docking port cap
    push_part(v, [1.42, 0.27], [NOSE_X, 0.11], [NOSE_X, -0.11], [1.42, -0.27], 8.0);
}

fn draw_lattice(x0: f64, y0: f64, w: f64, h: f64, ox: f64, oy: f64, sx: f64, sy: f64) {
    if sx < 2.2 || sy < 2.2 { return; }
    var x = ox - sx * floor((ox - x0) / sx);
    while x < x0 + w {
        var y = oy - sy * floor((oy - y0) / sy);
        while y < y0 + h {
            ell(x, y, 0.65, 0.65, "#4c6cb8");
            y += sy;
        }
        x += sx;
    }
}

fn draw_magnifier(v: View, step: f64[2]) {
    let x0 = 110.0;
    let y0 = 4.0;
    let mw = 46.0;
    let mh = 34.0;
    let cx = x0 + mw * 0.5;
    let cy = y0 + mh * 0.5;
    let nose = to_screen(v, [NOSE_X, NOSE_Y]);

    line(nose[0], nose[1], x0, y0 + mh, "#7ea4e0", 1.5, 2.0);
    line(nose[0], nose[1], x0, y0, "#7ea4e0", 1.5, 2.0);

    opacity(0.88);
    round_rect(x0, y0, mw, mh, 1.5, "#0a0d22");
    opacity(1.0);

    let truth = [v.ship[0] - v.cam[0] + NOSE_X * (v.c as f64), v.ship[1] - v.cam[1] + NOSE_X * (v.s as f64)];
    let drawn = to_camera(v, [NOSE_X, NOSE_Y]);
    let gap = SCALE * ZOOM;
    let ex = cx + (drawn[0] - truth[0]) * gap;
    let ey = cy - (drawn[1] - truth[1]) * gap;

    draw_lattice(x0 + 1.5, y0 + 1.5, mw - 3.0, mh - 3.0, ex, ey, step[0] * gap, step[1] * gap);

    // True 64-bit nose position crosshair (gold)
    line_w(cx - 4.5, cy, cx + 4.5, cy, SUN, 0.65);
    line_w(cx, cy - 4.5, cx, cy + 4.5, SUN, 0.65);

    // 32-bit quantized vertex landing spot (magenta)
    let dx = clamp(ex, x0 + 2.0, x0 + mw - 2.0);
    let dy = clamp(ey, y0 + 2.0, y0 + mh - 2.0);
    rect(dx - 1.4, dy - 1.4, 2.8, 2.8, MAG);
    box(x0, y0, mw, mh, "#7ea4e0");
    label("40x NOSE", x0 + mw * 0.5, y0 + mh + 1.5, "#a8c2f0", 3.4, 1.0);
}

export "float-precision" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        space_pipe = screen_shader(SPACE_FS);
        rocket_pipe = gfx::pipeline(ROCKET_VS, ROCKET_FS, gfx::PipelineDesc {
            blend: gfx::BLEND_ALPHA,
            ..
        });
        if rocket_pipe.id == 0 { gpu_complain(); }
        built = true;
    }

    let dist_log = number_control("distance", 6.5);
    let far = pow(10.0, dist_log);
    let floating = toggle("origin");

    let ship = [0.7 * far + 0.6 * time, 0.7 * far + 0.3 * sin(time * 0.4)];
    let cam = [ship[0] + 0.25 * sin(time * 0.6), ship[1] + 0.15 * sin(time * 0.83)];
    let turn = (0.11 * sin(time * 0.5)) as f32;
    let v = View { ship: ship, cam: cam, c: cos(turn), s: sin(turn), floating: floating };
    let step = if floating { [0.0, 0.0] } else { [float_step(cam[0]), float_step(cam[1])] };

    build_spacecraft(v);

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(space_pipe);
    gfx::uniforms(gfx::FRAGMENT, 0, SpaceNumbers {
        float4 { time as f32, (step[0] * SCALE) as f32, (step[1] * SCALE) as f32, if floating { 1.0 } else { 0.0 } },
        float4 { 70.0, 48.0, 0.0, 0.0 },
    });
    gfx::draw(3);

    gfx::bind(rocket_pipe);
    gfx::uniforms(gfx::VERTEX, 0, RocketVertNumbers { c01: q_c01, c23: q_c23, kind: q_kind });
    gfx::uniforms(gfx::FRAGMENT, 0, RocketFragNumbers { float4 { time as f32, 0.0, 0.0, 0.0 } });
    gfx::draw(q_count * 6);
    gfx::end_pass();
    gpu_present();

    // Antenna mast from quantized crew capsule vertices
    let ant0 = to_screen(v, [0.98, 0.44]);
    let ant1 = to_screen(v, [1.18, 0.94]);
    line_w(ant0[0], ant0[1], ant1[0], ant1[1], "#a6b2d4", 0.55);
    ell(ant1[0], ant1[1], 0.75, 0.75, "#ffd447");

    draw_magnifier(v, step);

    // Clean orbital precision telemetry badge
    if floating {
        label("FLOATING ORIGIN", 4.0, 4.0, MINT, 3.8);
    } else {
        label("WORLD f32", 4.0, 4.0, PINK, 3.8);
    }
    label("10^", 4.0, 9.2, "#9bb4de", 3.4);
    label_number(dist_log, 2, 10.2, 9.2, WHITE, 3.4);
    label("m", 19.6, 9.2, "#9bb4de", 3.4);
}
