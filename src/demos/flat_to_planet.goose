namespace flat_to_planet_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let SIZE = 256;
let SEA = 0.44;
let FAR_K = 80.0;
let NEAR_K = 300.0;
let NEAR_FOCAL = 52.0;
let FAR_FOCAL = 90.0;
let NEAR_PITCH = 1.0;
let NEAR_DIST = 0.035;
let FAR_DIST = 1.5;

let PLANET_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_tex_world;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_a;           // time, focus_x, focus_y, K
        vec4 u_b;           // bend, show_edge, focal, zoom
        vec4 u_cam;         // fy, fz, uy, uz
        vec4 u_cam2;        // cam_y, cam_z, horizon, haze_amount
        vec4 u_extra;       // cam_len, ring_radius, village_count, 0
        vec4 u_villages[10]; // vx, vy, radius, seed
    };

    const float MAP_SIZE = 256.0;
    const float SEA_LVL = 0.44;
    const vec3 SUN_DIR = normalize(vec3(-0.52, 0.34, 0.79));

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

    vec2 wrap_delta(vec2 a, vec2 b) {
        return mod(a - b + 1.5 * MAP_SIZE, MAP_SIZE) - 0.5 * MAP_SIZE;
    }

    // Evaluate rich Populous terrain + rivers + miniature pine trees + village huts at map coord (mc).
    vec4 eval_map_surface(vec2 mc, float now, float detail_fade, out float is_water, out vec2 slope_xy) {
        vec2 tc = mc / MAP_SIZE;
        vec4 data = texture(u_tex_world, tc);
        float h = data.r;
        float river = data.g;
        float forest = data.a;

        // Finite-difference height gradient for crisp hill relief
        float eps = 1.0 / MAP_SIZE;
        float hL = texture(u_tex_world, tc - vec2(eps, 0.0)).r;
        float hR = texture(u_tex_world, tc + vec2(eps, 0.0)).r;
        float hU = texture(u_tex_world, tc - vec2(0.0, eps)).r;
        float hD = texture(u_tex_world, tc + vec2(0.0, eps)).r;
        slope_xy = vec2(hL - hR, hU - hD);

        float grain = noise2(mc * 1.45) * 0.65 + noise2(mc * 3.8) * 0.35;
        vec3 col;
        is_water = 0.0;

        if (h < SEA_LVL) {
            is_water = 1.0;
            float deep = clamp((SEA_LVL - h) / 0.24, 0.0, 1.0);
            vec3 shallow_c = vec3(0.18, 0.68, 0.78);
            vec3 mid_c = vec3(0.07, 0.36, 0.66);
            vec3 deep_c = vec3(0.03, 0.17, 0.42);
            col = deep < 0.35 ? mix(shallow_c, mid_c, deep / 0.35) : mix(mid_c, deep_c, (deep - 0.35) / 0.65);
            // Animated shoreline surf foam & gentle waves
            float wave = 0.5 + 0.5 * sin(mc.x * 0.8 + mc.y * 0.6 - now * 2.2 + grain * 3.0);
            float shore = exp(-max(SEA_LVL - h, 0.0) * 58.0);
            float foam = shore * smoothstep(0.35, 0.85, wave + shore * 0.5);
            col = mix(col, vec3(0.86, 0.96, 1.0), foam * 0.68);
            col += vec3(0.04, 0.09, 0.12) * wave * (1.0 - deep * 0.6) * detail_fade;
        } else {
            // Coastal beach -> lush emerald hills -> deep highland grass -> alpine rock -> snow
            if (h < SEA_LVL + 0.028) {
                float bt = smoothstep(SEA_LVL, SEA_LVL + 0.028, h);
                col = mix(vec3(0.88, 0.80, 0.56), vec3(0.68, 0.75, 0.44), bt);
            } else if (h < 0.71) {
                float gt = clamp((h - SEA_LVL - 0.028) / 0.24, 0.0, 1.0);
                vec3 bright_grass = vec3(0.36, 0.70, 0.25);
                vec3 deep_grass = vec3(0.20, 0.52, 0.20);
                col = mix(bright_grass, deep_grass, gt) * (0.88 + 0.22 * grain);
            } else if (h < 0.83) {
                float rt = (h - 0.71) / 0.12;
                col = mix(vec3(0.22, 0.44, 0.22), vec3(0.49, 0.45, 0.41), rt) * (0.88 + 0.24 * grain);
            } else if (h < 0.92) {
                col = vec3(0.51, 0.47, 0.43) * (0.86 + 0.26 * grain);
            } else {
                float st = smoothstep(0.91, 0.96, h);
                col = mix(vec3(0.54, 0.51, 0.48), vec3(0.95, 0.97, 1.0), st);
            }

            // Winding shimmering rivers carved through the hills
            float rv = smoothstep(0.44, 0.64, river);
            if (rv > 0.01) {
                float flow = 0.5 + 0.5 * sin(mc.x * 1.4 - mc.y * 1.1 - now * 3.4);
                vec3 river_col = mix(vec3(0.12, 0.48, 0.74), vec3(0.30, 0.76, 0.88), flow * 0.45 + 0.35);
                // Sandy/mossy riverbank edge
                float bank = smoothstep(0.30, 0.48, river) * (1.0 - rv);
                col = mix(col, vec3(0.52, 0.58, 0.34), bank * 0.6);
                col = mix(col, river_col, rv);
                is_water = max(is_water, rv);
            }

            // Crisp directional hill relief shading
            float hill_shade = clamp(1.0 + (slope_xy.x + slope_xy.y) * 9.5, 0.58, 1.42);
            col *= mix(hill_shade, 1.0, is_water);

            // Miniature pine tree groves on forested hills (vector-crisp in cell space!)
            if (forest > 0.22 && is_water < 0.25 && detail_fade > 0.05) {
                vec2 pcell = floor(mc * 0.65);
                vec2 pf = fract(mc * 0.65);
                float ph = hash12(mod(pcell, MAP_SIZE));
                if (ph < forest * 0.78) {
                    vec2 tc_pos = vec2(0.28 + 0.44 * hash12(pcell + 7.1), 0.28 + 0.44 * hash12(pcell + 23.4));
                    float rad = 0.20 + 0.14 * hash12(pcell + 51.2);
                    // Tiny cast shadow to lower-right
                    float sh_d = length(pf - (tc_pos + vec2(0.11, 0.09)));
                    col *= 1.0 - 0.35 * smoothstep(rad * 1.05, rad * 0.3, sh_d) * detail_fade;
                    // Sunlit layered pine tree crown
                    float td = length(pf - tc_pos);
                    if (td < rad) {
                        float crown = 1.0 - td / rad;
                        float lit_p = clamp(0.65 - (pf.x - tc_pos.x) * 1.4 - (pf.y - tc_pos.y) * 1.2, 0.25, 1.25);
                        vec3 pine_c = mix(vec3(0.08, 0.28, 0.12), vec3(0.22, 0.56, 0.22), crown) * lit_p;
                        col = mix(col, pine_c, smoothstep(rad, rad * 0.55, td) * detail_fade);
                    }
                }
            }

            // Populous Villages: warm dirt plazas, conical thatched huts & hearth fires!
            int vcount = int(u_extra.z + 0.5);
            for (int vi = 0; vi < 10; vi++) {
                if (vi >= vcount) break;
                vec2 vd = wrap_delta(mc, u_villages[vi].xy);
                float vdist = length(vd);
                if (vdist < 6.8) {
                    // Beaten warm earth plaza
                    float plaza = 1.0 - smoothstep(2.4, 5.2, vdist);
                    col = mix(col, vec3(0.76, 0.64, 0.43) * (0.9 + 0.18 * grain), plaza * 0.85);
                    // Central hearth fire glow
                    float fire_d = length(vd);
                    float fire_flick = 0.85 + 0.15 * sin(now * 11.0 + float(vi) * 2.1);
                    col += vec3(1.0, 0.52, 0.14) * exp(-fire_d * fire_d * 0.9) * 0.75 * fire_flick;
                    if (fire_d < 0.42) {
                        col = mix(vec3(1.0, 0.85, 0.35), vec3(1.0, 0.40, 0.12), fire_d / 0.42);
                    }
                    // 4 miniature thatched wooden huts clustered around the hearth
                    for (int hi = 0; hi < 4; hi++) {
                        float ang = u_villages[vi].w + float(hi) * 1.5708 + 0.35;
                        vec2 hpos = vec2(cos(ang), sin(ang)) * (2.25 + 0.35 * mod(float(hi), 2.0));
                        vec2 hd = vd - hpos;
                        float hrad = 0.92;
                        // Hut ground shadow
                        float hsh = length(hd - vec2(0.24, 0.22));
                        col *= 1.0 - 0.42 * smoothstep(hrad * 1.05, hrad * 0.2, hsh);
                        float dist_h = length(hd);
                        if (dist_h < hrad) {
                            float cone = 1.0 - dist_h / hrad;
                            float roof_lit = clamp(0.68 - (hd.x + hd.y) * 0.48, 0.35, 1.32);
                            // Warm terracotta-straw thatched roof with timber peak
                            vec3 thatch = mix(vec3(0.78, 0.30, 0.18), vec3(0.95, 0.74, 0.36), cone * 0.75 + 0.15);
                            // Subtle wooden eaves ring
                            float eave = smoothstep(0.72, 0.92, dist_h / hrad);
                            thatch = mix(thatch, vec3(0.96, 0.91, 0.76), eave * 0.75);
                            col = mix(col, thatch * roof_lit, smoothstep(hrad, hrad * 0.76, dist_h));
                            if (dist_h < 0.20) col = vec3(0.45, 0.24, 0.14);
                        }
                    }
                }
            }
        }
        return vec4(col, h);
    }

    vec3 space_bg(vec2 p, float now) {
        vec3 col = mix(vec3(0.012, 0.018, 0.048), vec3(0.020, 0.028, 0.068), uv.y);
        for (int layer = 0; layer < 2; layer++) {
            float sc = layer == 0 ? 175.0 : 92.0;
            vec2 g = p * (sc / 160.0) + vec2(float(layer) * 29.3, float(layer) * 51.7);
            vec2 c = floor(g);
            vec2 f = fract(g);
            float h = hash12(c + float(layer) * 11.7);
            if (h > (layer == 0 ? 0.974 : 0.988)) {
                vec2 ctr = vec2(hash12(c + 5.1), hash12(c + 19.8)) * 0.6 + 0.2;
                float d = length(f - ctr);
                float tw = 0.72 + 0.28 * sin(now * (1.6 + fract(h * 71.0) * 2.4) + h * 40.0);
                float sz = layer == 0 ? 0.11 : 0.15;
                float st = (exp(-d * d / (sz * sz)) * 0.75 + smoothstep(sz, 0.0, d) * 0.85) * tw;
                vec3 tint = mix(vec3(0.76, 0.87, 1.0), vec3(1.0, 0.91, 0.74), fract(h * 19.7));
                col += tint * st * (layer == 0 ? 0.72 : 1.0);
            }
        }
        return col;
    }

    void main() {
        float now = u_a.x;
        vec2 focus = u_a.yz;
        float K = u_a.w;
        bool bend = u_b.x > 0.5;
        bool show_edge = u_b.y > 0.5;
        float focal = u_b.z;

        float fy = u_cam.x;
        float fz = u_cam.y;
        float uy = u_cam.z;
        float uz = u_cam.w;
        float cam_y = u_cam2.x;
        float cam_z = u_cam2.y;
        float horizon = u_cam2.z;
        float haze_amount = u_cam2.w;
        float cam_len = u_extra.x;
        float ring_r = u_extra.y;
        float cc = cam_y * cam_y + cam_z * cam_z;

        vec2 p = uv * vec2(160.0, 100.0);

        // Crisp 960x600 Flat-Map Minimap Inset in bottom-left corner (x: 3..41, y: 59..97)
        vec2 mini_lo = vec2(3.0, 59.0);
        vec2 mini_sz = vec2(38.0, 38.0);
        vec2 mini_hi = mini_lo + mini_sz;
        if (p.x >= mini_lo.x - 1.2 && p.x <= mini_hi.x + 1.2 && p.y >= mini_lo.y - 1.2 && p.y <= mini_hi.y + 1.2) {
            bool inside = (p.x >= mini_lo.x && p.x <= mini_hi.x && p.y >= mini_lo.y && p.y <= mini_hi.y);
            if (!inside) {
                vec3 frame_col = show_edge ? vec3(0.95, 0.52, 0.16) : vec3(0.32, 0.46, 0.70);
                color = vec4(frame_col * 0.75, 1.0);
                return;
            }
            vec2 mf = (p - mini_lo) / mini_sz;
            vec2 mc = mf * MAP_SIZE;
            float mw = 0.0;
            vec2 ms = vec2(0.0);
            vec3 mcol = eval_map_surface(mc, now, 0.35, mw, ms).rgb * 0.90;

            // Subtle map grid lines
            vec2 gline = abs(fract(mf * 4.0) - 0.5);
            float grid_m = smoothstep(0.47, 0.5, max(gline.x, gline.y));
            mcol = mix(mcol, vec3(0.75, 0.88, 1.0), grid_m * 0.14);

            // Wrap-around distance from focus
            vec2 d_wrap = wrap_delta(mc, focus);
            float dist_m = length(d_wrap);

            // Highlight orange wrap border when show_edge is on
            if (show_edge) {
                float eb = min(min(mf.x, 1.0 - mf.x), min(mf.y, 1.0 - mf.y));
                float e_glow = 1.0 - smoothstep(0.015, 0.045, eb);
                mcol = mix(mcol, vec3(1.0, 0.50, 0.14), e_glow);
            }

            // Visible horizon circle wrapping smoothly across the torus edges
            float ring_line = 1.0 - smoothstep(1.2, 3.0, abs(dist_m - ring_r));
            mcol = mix(mcol, vec3(0.96, 0.99, 1.0), ring_line * 0.95);
            // Soft fill tint inside the visible area
            if (dist_m < ring_r) mcol += vec3(0.04, 0.08, 0.12);

            // Focus crosshair & glowing coral dot
            float dot_core = 1.0 - smoothstep(3.2, 5.2, dist_m);
            float dot_ring = 1.0 - smoothstep(5.2, 7.0, dist_m);
            mcol = mix(mcol, vec3(1.0, 0.96, 0.90), dot_ring * 0.9);
            mcol = mix(mcol, vec3(1.0, 0.24, 0.34), dot_core);

            // Crisp dark inner hairline
            float inner_b = min(min(mf.x, 1.0 - mf.x), min(mf.y, 1.0 - mf.y));
            mcol *= smoothstep(0.0, 0.025, inner_b) * 0.2 + 0.8;
            color = vec4(clamp(mcol, 0.0, 1.0), 1.0);
            return;
        }

        // Main 3D camera ray
        vec2 sc = vec2((p.x - 80.0) / focal, (50.0 - p.y) / focal);
        vec3 ray = normalize(vec3(sc.x, fy + uy * sc.y, fz + uz * sc.y));

        bool hit = false;
        vec2 mc = vec2(0.0);
        vec3 n = vec3(0.0, 0.0, 1.0);
        float along = 0.0;

        if (bend) {
            float bb = cam_y * ray.y + cam_z * ray.z;
            float disc = bb * bb - (cc - 1.0);
            if (disc > 0.0 && bb < 0.0) {
                float t = -bb - sqrt(disc);
                n = vec3(ray.x * t, cam_y + ray.y * t, cam_z + ray.z * t);
                float s = length(n.xy);
                float arc = atan(s, n.z) * K;
                float scl = s > 0.00001 ? arc / s : K;
                mc = vec2(focus.x + n.x * scl, focus.y - n.y * scl);
                hit = true;
                along = t;
            }
        } else {
            if (ray.z < -0.0002) {
                float t = (1.0 - cam_z) / ray.z;
                mc = vec2(focus.x + ray.x * t * K, focus.y - (cam_y + ray.y * t) * K);
                hit = true;
                along = t;
            }
        }

        vec3 col;
        if (hit) {
            float detail_fade = 1.0 - smoothstep(0.4, 2.2, along * K / 95.0);
            float is_water = 0.0;
            vec2 slope_xy = vec2(0.0);
            vec4 surf = eval_map_surface(mc, now, detail_fade, is_water, slope_xy);
            vec3 albedo = surf.rgb;

            // Perturb surface normal gently for water shimmer
            vec3 n_lit = n;
            if (is_water > 0.2) {
                float w1 = sin(mc.x * 1.9 + now * 2.6) * cos(mc.y * 1.7 - now * 2.1);
                float w2 = cos(mc.x * 3.1 - mc.y * 2.8 + now * 3.3);
                n_lit = normalize(n + vec3(w1, w2, 0.0) * 0.045 * is_water);
            }

            float ndl = dot(n_lit, SUN_DIR);
            float day = smoothstep(-0.22, 0.30, ndl);
            float lit = 0.10 + 0.96 * day * (0.58 + 0.42 * clamp(ndl, 0.0, 1.0));
            float dusk = day * (1.0 - day) * 4.0;
            col = albedo * lit + vec3(0.18, 0.07, 0.03) * dusk * day + vec3(0.010, 0.018, 0.045);

            // Sun specular glint on ocean & winding rivers
            if (is_water > 0.1) {
                vec3 hv = normalize(SUN_DIR - ray);
                float spec = pow(max(dot(n_lit, hv), 0.0), 42.0) * 0.55
                           + pow(max(dot(n_lit, hv), 0.0), 140.0) * 0.75;
                col += vec3(1.0, 0.94, 0.78) * spec * day * is_water;
            }

            // Rayleigh blue atmosphere limb & horizon haze
            float facing = clamp(-dot(n, ray), 0.0, 1.0);
            float rim0 = 1.0 - facing;
            float rim = rim0 * rim0 * rim0;
            float atmo_glow = rim * (0.22 + 0.78 * day);
            vec3 atmo_col = mix(vec3(0.28, 0.56, 1.0), vec3(0.56, 0.80, 1.0), rim0);
            col = mix(col, atmo_col, clamp(atmo_glow * 0.72, 0.0, 0.82));

            // Glowing orange wrap-around tile edge line when toggled on
            if (show_edge) {
                float w = 0.45 + 0.32 * along * K / 42.0;
                vec2 wm = mod(mc, MAP_SIZE);
                float dist_edge = min(min(wm.x, MAP_SIZE - wm.x), min(wm.y, MAP_SIZE - wm.y));
                float line_a = 1.0 - smoothstep(w * 0.5, w * 1.15, dist_edge);
                float halo_a = exp(-dist_edge / max(w * 2.5, 0.8)) * 0.45;
                col = mix(col, vec3(1.0, 0.48, 0.10), clamp(line_a + halo_a, 0.0, 1.0));
            }
        } else {
            col = space_bg(p, now);
            float air = 0.0;
            if (bend) {
                float bb = cam_y * ray.y + cam_z * ray.z;
                float near_r2 = bb < 0.0 ? (cc - bb * bb) : cc;
                float gap = (sqrt(max(near_r2, 1.0)) - 1.0) / 0.048;
                float a0 = 1.0 / (1.0 + gap * gap);
                air = a0 * a0;
                vec3 q = bb < 0.0 ? vec3(-ray.x * bb, cam_y - ray.y * bb, cam_z - ray.z * bb) : vec3(0.0, cam_y, cam_z);
                float lit = clamp(0.22 + 1.25 * dot(normalize(q), SUN_DIR), 0.0, 1.0);
                air *= lit;
            } else {
                float hh = clamp(ray.z / 0.42, 0.0, 1.0);
                air = (1.0 - hh) * (1.0 - hh);
            }
            float sky = 0.0;
            if (haze_amount > 0.0) {
                float elev = bend ? (ray.y * cam_y + ray.z * cam_z) / cam_len : ray.z;
                float from_e = bend ? horizon : 0.0;
                float k = 1.0 - clamp((elev - from_e) / 0.72, 0.0, 1.0);
                sky = k * k * haze_amount;
            }
            float atmo = clamp(max(air, sky), 0.0, 1.0);
            vec3 sky_c = mix(vec3(0.11, 0.27, 0.64), vec3(0.52, 0.78, 1.0), atmo);
            col = mix(col, sky_c, atmo);
            col += vec3(0.18, 0.45, 0.95) * air * 0.45;
        }

        // Subtle drop shadow around minimap box on the main canvas
        vec2 dm = max(mini_lo - 1.2 - p, p - (mini_hi + 1.2));
        float box_d = length(max(dm, vec2(0.0)));
        if (box_d > 0.0 && box_d < 3.5) {
            col *= 0.55 + 0.45 * smoothstep(0.0, 3.5, box_d);
        }

        col += (hash12(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    a: float4,
    b: float4,
    cam: float4,
    cam2: float4,
    extra: float4,
    villages: float4[10],
}

var effect = gfx::Pipeline { 0 };
var world_tex = gfx::Texture { 0 };
var world_smp = gfx::Sampler { 0 };
var built = false;

var heights: f64[65536] = [0.0; 65536];
var map_rgba: u8[262144] = [0; 262144];
var village_x: f64[10] = [0.0; 10];
var village_y: f64[10] = [0.0; 10];
var village_seed: f64[10] = [0.0; 10];
var village_count = 0;

var focus_x = 70.0;
var focus_y = 120.0;
var manual = false;
var last_zoom = -1.0;

fn mix(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }
fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

fn lattice(ix: i64, iy: i64, n: i64, octave: i64) -> f64 {
    let x = ((ix % n) + n) % n;
    let y = ((iy % n) + n) % n;
    let s = sin(x * 127.1 + y * 311.7 + octave * 74.7 + 13.37) * 43758.5453;
    return s - floor(s);
}

fn noise(x: f64, y: f64, n: i64, octave: i64) -> f64 {
    let fx = floor(x);
    let fy = floor(y);
    let tx = x - fx;
    let ty = y - fy;
    let ux = tx * tx * (3.0 - 2.0 * tx);
    let uy = ty * ty * (3.0 - 2.0 * ty);
    let ix = fx as i64;
    let iy = fy as i64;
    let a = mix(lattice(ix, iy, n, octave), lattice(ix + 1, iy, n, octave), ux);
    let b = mix(lattice(ix, iy + 1, n, octave), lattice(ix + 1, iy + 1, n, octave), ux);
    return mix(a, b, uy);
}

fn terrain(x: i64, y: i64) -> f64 {
    var sum = 0.0;
    var amp = 0.5;
    var total = 0.0;
    var n = 4;
    for o in 5 {
        let s = n / 256.0;
        sum = sum + amp * noise(x * s, y * s, n, o);
        total = total + amp;
        amp = amp * 0.52;
        n = n * 2;
    }
    return clamp((sum / total - 0.5) * 2.25 + 0.5, 0.0, 1.0);
}

fn river_field(x: i64, y: i64) -> f64 {
    let n1 = noise(x * (4.0 / 256.0), y * (4.0 / 256.0), 4, 21);
    let n2 = noise(x * (8.0 / 256.0), y * (8.0 / 256.0), 8, 22);
    let n3 = noise(x * (16.0 / 256.0), y * (16.0 / 256.0), 16, 23);
    let v = n1 * 0.58 + n2 * 0.28 + n3 * 0.14;
    return 1.0 - clamp(abs(v - 0.50) * 19.0, 0.0, 1.0);
}

fn forest_field(x: i64, y: i64) -> f64 {
    let n1 = noise(x * (8.0 / 256.0), y * (8.0 / 256.0), 8, 31);
    let n2 = noise(x * (16.0 / 256.0), y * (16.0 / 256.0), 16, 32);
    return clamp((n1 * 0.65 + n2 * 0.35 - 0.35) * 2.2, 0.0, 1.0);
}

fn cell(x: i64, y: i64) -> i64 { (((y % SIZE) + SIZE) % SIZE) * SIZE + ((x % SIZE) + SIZE) % SIZE }

fn build_world() {
    for y in SIZE {
        for x in SIZE {
            let h = terrain(x, y);
            heights[cell(x, y)] = h;
        }
    }

    // Place scenic villages on lush hills away from coasts and from each other
    village_count = 0;
    for i in 450 {
        if village_count >= 10 { break; }
        let x = (lattice(i, 1, SIZE, 41) * SIZE) as i64;
        let y = (lattice(i, 2, SIZE, 42) * SIZE) as i64;
        let h = heights[cell(x, y)];
        let rv = river_field(x, y);
        var clear = true;
        for j in village_count {
            let dx = abs(x - village_x[j]);
            let dy = abs(y - village_y[j]);
            let wx = min(dx, SIZE - dx);
            let wy = min(dy, SIZE - dy);
            if wx * wx + wy * wy < 40.0 * 40.0 { clear = false; }
        }
        if clear && h > SEA + 0.07 && h < 0.68 && rv < 0.35 {
            village_x[village_count] = x as f64;
            village_y[village_count] = y as f64;
            village_seed[village_count] = lattice(i, 5, SIZE, 45) * 6.283;
            village_count = village_count + 1;
        }
    }

    // Pack toroidal height, river, and forest channels into the RGBA8 texture
    for y in SIZE {
        for x in SIZE {
            let c = cell(x, y);
            let h = heights[c];
            var rv = 0.0;
            if h >= SEA - 0.01 && h < 0.74 {
                rv = river_field(x, y) * smoothstep(0.74, 0.56, h);
            }
            var fr = 0.0;
            if h > SEA + 0.05 && h < 0.76 && rv < 0.35 {
                fr = forest_field(x, y);
            }
            // Clear forest directly on village plazas
            for j in village_count {
                let dx = abs(x - village_x[j]);
                let dy = abs(y - village_y[j]);
                let wx = min(dx, SIZE - dx);
                let wy = min(dy, SIZE - dy);
                if wx * wx + wy * wy < 9.0 * 9.0 { fr = 0.0; }
            }
            let i = c * 4;
            map_rgba[i] = clamp(h * 255.0, 0.0, 255.0) as u8;
            map_rgba[i + 1] = clamp(rv * 255.0, 0.0, 255.0) as u8;
            map_rgba[i + 2] = 0;
            map_rgba[i + 3] = clamp(fr * 255.0, 0.0, 255.0) as u8;
        }
    }

    // Start beside the village with the most surrounding grassland
    var best = 0;
    var best_score = -1;
    for i in village_count {
        var score = 0;
        let vx = village_x[i] as i64;
        let vy = village_y[i] as i64;
        for dy in 21 {
            for dx in 21 {
                let h = heights[cell(vx + dx * 2 - 20, vy + dy * 2 - 20)];
                if h > SEA + 0.04 && h < 0.70 { score = score + 1; }
            }
        }
        if score > best_score { best_score = score; best = i; }
    }
    if village_count > 0 {
        focus_x = (village_x[best] - 6.0 + SIZE) % SIZE;
        focus_y = (village_y[best] + 5.0 + SIZE) % SIZE;
    }
}

fn auto_zoom(time: f64) -> f64 {
    let t = time % 16.0;
    if t < 3.0 { return 0.0; }
    if t < 8.0 { return smoothstep(0.0, 1.0, (t - 3.0) / 5.0); }
    if t < 11.0 { return 1.0; }
    return 1.0 - smoothstep(0.0, 1.0, (t - 11.0) / 5.0);
}

export "flat-to-planet" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        build_world();
        effect = screen_shader(PLANET_FS);
        world_tex = gfx::texture2d(SIZE, SIZE);
        world_smp = gfx::sampler(gfx::LINEAR, gfx::REPEAT);
        gfx::update_texture(world_tex, map_rgba[..]);
        built = true;
    }

    let bend = toggle("bend");
    let show_edge = toggle("edge");
    let slider = number_control("zoom", 0);
    if slider != last_zoom && last_zoom >= 0.0 { manual = true; }
    last_zoom = slider;
    let zoom = if manual { slider } else { auto_zoom(time) };

    var vx = 3.0 + 2.0 * sin(time * 0.21);
    var vy = 1.2 * cos(time * 0.13);
    if hover {
        vx = (px - 80.0) / 80.0 * 16.0;
        vy = (py - 50.0) / 50.0 * 16.0;
    }
    let step_dt = min(dt, 0.05);
    focus_x = (focus_x + vx * step_dt + SIZE) % SIZE;
    focus_y = (focus_y + vy * step_dt + SIZE) % SIZE;

    let pitch = mix(NEAR_PITCH, PI / 2.0, smoothstep(0.1, 0.9, zoom));
    let focal = mix(NEAR_FOCAL, FAR_FOCAL, smoothstep(0.0, 1.0, zoom));
    let K = NEAR_K * pow(FAR_K / NEAR_K, smoothstep(0.0, 1.0, zoom));
    let dist = NEAR_DIST * pow(FAR_DIST / NEAR_DIST, zoom);
    let fy = cos(pitch);
    let fz = -sin(pitch);
    let uy = sin(pitch);
    let uz = cos(pitch);
    let cam_y = -fy * dist;
    let cam_z = 1.0 - fz * dist;
    let cc = cam_y * cam_y + cam_z * cam_z;
    let cam_len = sqrt(cc);
    let altitude = cam_len - 1.0;
    let horizon = -sqrt(max(1.0 - 1.0 / cc, 0.0));
    let haze_amount = 1.0 - smoothstep(0.25, 1.0, altitude);
    let ring = K * acos(min(1.0, 1.0 / cam_len));

    var v_arr = [float4 { 0.0, 0.0, 0.0, 0.0 }; 10];
    for i in village_count {
        v_arr[i] = float4 { village_x[i] as f32, village_y[i] as f32, 3.5, village_seed[i] as f32 };
    }

    let pack = Numbers {
        float4 { time as f32, focus_x as f32, focus_y as f32, K as f32 },
        float4 { if bend { 1.0 } else { 0.0 }, if show_edge { 1.0 } else { 0.0 }, focal as f32, zoom as f32 },
        float4 { fy as f32, fz as f32, uy as f32, uz as f32 },
        float4 { cam_y as f32, cam_z as f32, horizon as f32, haze_amount as f32 },
        float4 { cam_len as f32, ring as f32, village_count as f32, 0.0 },
        v_arr,
    };

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, world_tex, world_smp);
    gfx::uniforms(gfx::FRAGMENT, 0, pack);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    label("FLAT TORUS", 3.5, 53.5, "#cde4ff", 3.4);
}
