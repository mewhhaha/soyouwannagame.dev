namespace pseudo_3d_road_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;

let ROWS = 600;
let HORIZON_PX = 216;   // 36% down from top (matches 72 / 200)
let FOCAL_PX = 480.0;   // 3x original 160 for 600px vertical resolution
let FOCAL_ST = 80.0;    // focal length in 160x100 stage units
let EYE = 1.0;
let STRIPE = 1.4;
let LOOP = 60.0;
let TOP_SPEED = 85.0;

let ROAD_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_tex_rows;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_a;  // time, heading, car_dist, show_stripes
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

    float unpack16(float hi, float lo) {
        return (hi * 255.0 * 256.0 + lo * 255.0) / 65535.0;
    }

    // Golden tropical OutRun coastal sunset sky + sun + fluffy clouds + parallax headlands
    vec3 outrun_sky(vec2 p, float heading, float now) {
        float horiz = 36.0;
        float t = clamp(p.y / horiz, 0.0, 1.0);
        vec3 zenith = vec3(0.11, 0.34, 0.78);
        vec3 mid_sky = vec3(0.42, 0.56, 0.86);
        vec3 warm_sky = vec3(0.98, 0.62, 0.44);
        vec3 gold_h = vec3(1.0, 0.86, 0.52);
        vec3 col = t < 0.48 ? mix(zenith, mid_sky, t / 0.48) : mix(mid_sky, warm_sky, (t - 0.48) / 0.52);
        col = mix(col, gold_h, pow(max(t, 0.0), 4.0) * 0.72);

        // Radiant tropical sunset sun over the right-hand ocean horizon
        vec2 sun_pos = vec2(118.0 - mod(heading * 0.03 + 80.0, 160.0) * 0.15 + 12.0, 22.5);
        float sd = length((p - sun_pos) * vec2(1.0, 1.08));
        col += vec3(1.0, 0.76, 0.34) * exp(-sd * 0.075) * 0.65;
        col += vec3(1.0, 0.92, 0.66) * exp(-sd * sd * 0.018) * 0.55;
        float sun_disc = 1.0 - smoothstep(6.2, 6.9, sd);
        vec3 disc_col = mix(vec3(1.0, 0.98, 0.82), vec3(1.0, 0.72, 0.30), clamp((p.y - (sun_pos.y - 6.5)) / 13.0, 0.0, 1.0));
        col = mix(col, disc_col, sun_disc);

        // Soft drifting OutRun sunset cumulus clouds
        for (int ci = 0; ci < 3; ci++) {
            float cy = ci == 0 ? 11.5 : ci == 1 ? 17.5 : 8.0;
            float sp = ci == 0 ? 0.06 : ci == 1 ? 0.10 : 0.04;
            float cx = mod(p.x + heading * sp + now * (0.4 + 0.2 * float(ci)) + float(ci) * 55.0, 180.0);
            float n1 = noise2(vec2(cx * 0.055, (p.y - cy) * 0.22) + vec2(float(ci) * 7.3, 1.4));
            float n2 = noise2(vec2(cx * 0.12, (p.y - cy) * 0.40) + vec2(3.1, float(ci) * 4.2));
            float puff = (n1 * 0.65 + n2 * 0.35) - abs(p.y - cy) * 0.11;
            float ca = smoothstep(0.32, 0.62, puff) * (1.0 - smoothstep(26.0, 35.0, p.y));
            vec3 cl_top = vec3(1.0, 0.94, 0.84);
            vec3 cl_bot = vec3(0.95, 0.56, 0.50);
            vec3 cl_c = mix(cl_top, cl_bot, smoothstep(cy - 3.0, cy + 3.5, p.y));
            col = mix(col, cl_c, ca * 0.72);
        }

        // Far coastal mountain ridge (left & center, dipping to ocean on far right)
        float x_far = (p.x + heading * 0.20) * 0.036;
        float x_near = (p.x + heading * 0.48) * 0.052;
        float coast_fade = smoothstep(138.0, 82.0, p.x);
        float far_h = (7.0 + 5.2 * sin(x_far) + 2.6 * sin(x_far * 2.7 + 1.0)) * (0.35 + 0.65 * coast_fade);
        float near_h = (3.8 + 3.6 * sin(x_near + 2.0) + 1.8 * sin(x_near * 3.1)) * (0.20 + 0.80 * coast_fade);
        float far_top = horiz - far_h;
        float near_top = horiz - near_h;

        if (p.y >= far_top) {
            float ft = clamp((p.y - far_top) / max(far_h, 1.0), 0.0, 1.0);
            vec3 far_c = mix(vec3(0.46, 0.42, 0.64), vec3(0.68, 0.52, 0.66), ft);
            col = mix(col, far_c, smoothstep(far_top - 0.35, far_top + 0.35, p.y));
        }
        if (p.y >= near_top) {
            float nt = clamp((p.y - near_top) / max(near_h, 1.0), 0.0, 1.0);
            vec3 near_c = mix(vec3(0.24, 0.30, 0.48), vec3(0.38, 0.38, 0.52), nt);
            col = mix(col, near_c, smoothstep(near_top - 0.35, near_top + 0.35, p.y));
        }

        return col;
    }

    void main() {
        float now = u_a.x;
        float heading = u_a.y;
        vec2 p = uv * vec2(160.0, 100.0);
        int row_i = clamp(int(uv.y * 600.0), 0, 599);

        vec4 t0 = texelFetch(u_tex_rows, ivec2(0, row_i), 0);
        vec4 t1 = texelFetch(u_tex_rows, ivec2(1, row_i), 0);
        vec4 t2 = texelFetch(u_tex_rows, ivec2(2, row_i), 0);
        vec4 t3 = texelFetch(u_tex_rows, ivec2(3, row_i), 0);

        if (t2.r < 0.5) {
            vec3 sky = outrun_sky(p, heading, now);
            sky += (hash12(gl_FragCoord.xy) - 0.5) / 255.0;
            color = vec4(clamp(sky, 0.0, 1.0), 1.0);
            return;
        }

        float cx = unpack16(t0.r, t0.g) * 480.0 - 160.0;
        float half_w = unpack16(t0.b, t0.a) * 320.0;
        float z = unpack16(t1.r, t1.g) * 260.0;
        float m = t1.b;
        float fade = t1.a;
        bool even = t2.g > 0.5;
        bool is_line = t2.b > 0.5;
        float haze = t2.a;
        float track_phase = unpack16(t3.r, t3.g) * 40.0;

        float dx = p.x - cx;
        float ad = abs(dx);
        float u_road = dx / max(half_w, 0.001);
        vec3 haze_col = vec3(0.95, 0.72, 0.58);
        vec3 rgb;

        if (ad < half_w) {
            // Iconic sunlit OutRun asphalt highway
            float grit = (hash12(floor(vec2(u_road * 44.0, track_phase * 4.5))) - 0.5) * 0.045;
            vec3 tar_dark = vec3(0.28, 0.29, 0.35);
            vec3 tar_light = vec3(0.37, 0.38, 0.44);
            rgb = mix(tar_dark, tar_light, m) + grit;
            // Subtle warm tire-track polish in each lane
            float tw_d = (abs(u_road) - 0.52) * 5.0;
            float tire_w = exp(-tw_d * tw_d) * 0.045;
            rgb -= vec3(tire_w);
            // Crisp white outer road edge line
            float edge_w = smoothstep(0.935, 0.965, abs(u_road)) * (1.0 - smoothstep(0.985, 1.0, abs(u_road)));
            rgb = mix(rgb, vec3(0.95, 0.94, 0.88), edge_w * 0.85);
            // Twin dashed highway lane dividers
            float lane_d = abs(abs(u_road) - 0.333);
            float lane_mask = 1.0 - smoothstep(0.015, 0.028, lane_d);
            if (even && fade > 0.25) {
                rgb = mix(rgb, vec3(0.97, 0.95, 0.86), lane_mask * clamp((fade - 0.25) * 1.4, 0.0, 1.0));
            }
        } else if (ad < half_w * 1.14) {
            // Iconic OutRun scarlet red & crisp cream-white curbed shoulders
            vec3 curb_w = vec3(0.96, 0.94, 0.88);
            vec3 curb_r = vec3(0.88, 0.16, 0.20);
            rgb = mix(curb_w, curb_r, m);
            // Subtle bevel shadow on outer curb edge
            float bevel = smoothstep(1.11, 1.14, abs(u_road));
            rgb *= 1.0 - bevel * 0.28;
        } else if (dx > 0.0) {
            // RIGHT SIDE: Golden sandy beach -> frothy rolling surf -> sparkling turquoise ocean!
            float shore_wave = 0.14 * sin(track_phase * 0.85 - now * 2.6) + 0.07 * sin(track_phase * 1.9 + now * 1.7);
            float beach_end = 2.45 + shore_wave;
            if (u_road < beach_end) {
                // Warm golden sunlit tropical beach sand
                vec3 sand_a = vec3(0.93, 0.81, 0.54);
                vec3 sand_b = vec3(0.86, 0.72, 0.44);
                rgb = mix(sand_a, sand_b, m);
                // Wet darker sand right at the water's edge
                float wet = smoothstep(beach_end - 0.34, beach_end, u_road);
                rgb = mix(rgb, vec3(0.68, 0.55, 0.35), wet * 0.55);
                // Rolling lacy white sea foam right along the shoreline!
                float foam = smoothstep(beach_end - 0.16, beach_end - 0.02, u_road);
                rgb = mix(rgb, vec3(0.95, 0.98, 1.0), foam * 0.85);
            } else {
                // Sparkling turquoise tropical ocean stretching to the right horizon!
                float sea_d = u_road - beach_end;
                float deep = clamp(sea_d / 3.8, 0.0, 1.0);
                vec3 turq = vec3(0.10, 0.72, 0.76);
                vec3 azure = vec3(0.06, 0.42, 0.72);
                vec3 cobalt = vec3(0.05, 0.24, 0.56);
                rgb = deep < 0.4 ? mix(turq, azure, deep / 0.4) : mix(azure, cobalt, (deep - 0.4) / 0.6);

                // Animated sparkling ocean waves & secondary surf foam line
                float wv = 0.5 + 0.5 * sin(sea_d * 5.2 - now * 3.6 + sin(track_phase * 0.6));
                float wv2 = 0.5 + 0.5 * sin(sea_d * 11.0 + track_phase * 1.4 - now * 5.0);
                float s2_d = (sea_d - 0.42 - 0.08 * sin(now * 2.5)) * 7.5;
                float surf2 = exp(-s2_d * s2_d);
                rgb = mix(rgb, vec3(0.88, 0.97, 1.0), surf2 * 0.45);
                rgb += vec3(0.08, 0.16, 0.18) * wv * 0.6;

                // Shimmering golden tropical sunset reflection across the water
                float sun_x = (p.x - 122.0) / 28.0;
                float glint = exp(-sun_x * sun_x * 1.8) * pow(max(wv * 0.55 + wv2 * 0.45, 0.0), 5.0);
                rgb += vec3(1.0, 0.86, 0.48) * glint * 0.95;
            }
        } else {
            // LEFT SIDE: Sandy shoulder verge -> lush sunlit emerald coastal meadow
            float verge = -u_road;
            if (verge < 1.50) {
                rgb = mix(vec3(0.89, 0.78, 0.53), vec3(0.81, 0.69, 0.44), m);
            } else {
                vec3 grass_a = vec3(0.16, 0.58, 0.24);
                vec3 grass_b = vec3(0.24, 0.70, 0.30);
                rgb = mix(grass_a, grass_b, m);
                float edge_blend = smoothstep(1.50, 1.68, verge);
                rgb = mix(vec3(0.84, 0.73, 0.48), rgb, edge_blend);
            }
        }

        // Apply golden tropical horizon haze
        rgb = mix(rgb, haze_col, haze * 0.88);

        // Crisp glowing scanline markers when "Show the rows" toggle is enabled
        if (is_line && ad < half_w * 1.15) {
            rgb = mix(rgb, vec3(0.88, 0.98, 1.0), 0.88);
        }

        rgb += (hash12(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(clamp(rgb, 0.0, 1.0), 1.0);
    }
    """);

let PROP_VS = embed_shader("vert", """
    #version 450
    layout(set = 1, binding = 0) uniform PropVerts {
        vec4 u_rect[48]; // cx, feet_y, half_w, height (stage coords)
        vec4 u_meta[48]; // clip_y, kind (0 palm, 1 billboard, 2 marker/shrub), haze, variant
    };
    layout(location = 0) out vec2 v_uv;
    layout(location = 1) out vec4 v_meta;
    layout(location = 2) out float v_stage_y;

    void main() {
        int id = gl_VertexIndex / 6;
        int c = gl_VertexIndex % 6;
        vec2 corner;
        if (c == 0) corner = vec2(0.0, 0.0);
        else if (c == 1) corner = vec2(1.0, 0.0);
        else if (c == 2) corner = vec2(0.0, 1.0);
        else if (c == 3) corner = vec2(1.0, 0.0);
        else if (c == 4) corner = vec2(1.0, 1.0);
        else corner = vec2(0.0, 1.0);

        vec4 r = u_rect[id];
        float sx = r.x + (corner.x * 2.0 - 1.0) * r.z;
        float sy = r.y - (1.0 - corner.y) * r.w;

        v_uv = corner;
        v_meta = u_meta[id];
        v_stage_y = sy;
        gl_Position = vec4(sx / 80.0 - 1.0, 1.0 - sy / 50.0, 0.0, 1.0);
    }
    """);

let PROP_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 v_uv;
    layout(location = 1) in vec4 v_meta;
    layout(location = 2) in float v_stage_y;
    layout(location = 0) out vec4 color;

    float sd_box(vec2 p, vec2 b) {
        vec2 d = abs(p) - b;
        return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0);
    }

    float sd_capsule(vec2 p, vec2 a, vec2 b, float r) {
        vec2 pa = p - a;
        vec2 ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
        return length(pa - ba * h) - r;
    }

    void blend_s(inout vec4 dst, float d, vec3 col, float aa) {
        float a = 1.0 - smoothstep(-aa, aa, d);
        dst.rgb = mix(dst.rgb, col, a);
        dst.a = max(dst.a, a);
    }

    void main() {
        float clip_y = v_meta.x;
        if (v_stage_y > clip_y) discard;

        int kind = int(v_meta.y + 0.5);
        float haze = v_meta.z;
        float var_id = v_meta.w;
        vec3 haze_col = vec3(0.95, 0.72, 0.58);
        vec4 out_c = vec4(0.0);
        vec2 c = vec2(v_uv.x - 0.5, v_uv.y);
        float aa = 0.015;

        if (kind == 0) {
            // Iconic OutRun Tropical Coastal Palm Tree!
            float lean = var_id > 0.5 ? -0.10 : 0.10;
            // Curved ringed trunk from base (0, 0.98) up to crown (lean, 0.30)
            float t_tr = clamp((0.98 - c.y) / 0.68, 0.0, 1.0);
            float tx = lean * t_tr * t_tr;
            float tr_w = mix(0.068, 0.032, t_tr);
            if (c.y >= 0.28 && c.y <= 0.99) {
                float d_tr = abs(c.x - tx) - tr_w;
                float ring = 0.84 + 0.16 * sin(t_tr * 38.0);
                float lit = clamp(0.65 + (c.x - tx) / max(tr_w, 0.01) * 0.4, 0.25, 1.25);
                vec3 bark = mix(vec3(0.42, 0.26, 0.14), vec3(0.68, 0.47, 0.26), lit) * ring;
                blend_s(out_c, d_tr - 0.01, vec3(0.16, 0.10, 0.06), aa);
                blend_s(out_c, d_tr, bark, aa);
            }

            // Cluster of 3 coconuts at crown
            vec2 crown = vec2(lean, 0.30);
            float d_coco = min(length(c - (crown + vec2(-0.04, 0.03))) - 0.035,
                               length(c - (crown + vec2(0.04, 0.03))) - 0.035);
            blend_s(out_c, d_coco, vec3(0.36, 0.20, 0.10), aa);

            // 6 sweeping tropical palm fronds fanning outward from crown
            for (int fi = 0; fi < 6; fi++) {
                float side = fi < 3 ? -1.0 : 1.0;
                int tier = fi % 3;
                float reach = tier == 0 ? 0.39 : tier == 1 ? 0.44 : 0.34;
                float rise = tier == 0 ? -0.17 : tier == 1 ? -0.05 : 0.06;
                float droop = tier == 0 ? 0.16 : tier == 1 ? 0.20 : 0.22;
                vec2 q = c - crown;
                float fx = q.x * side / reach;
                if (fx > -0.02 && fx < 1.05) {
                    float fcl = clamp(fx, 0.0, 1.0);
                    float arch_y = rise * fcl + droop * fcl * fcl;
                    float f_thick = 0.075 * sin(fcl * 3.14159) + 0.012;
                    float dy = q.y - arch_y;
                    // Feathered palm leaflet serrations along bottom edge
                    float feather = 0.018 * abs(sin(fcl * 26.0));
                    float d_frond = abs(dy) - (f_thick - (dy > 0.0 ? feather : 0.0));
                    float sun_lit = clamp(0.6 + (1.0 - fcl) * 0.3 - dy * 3.5 + (side > 0.0 ? 0.18 : 0.0), 0.2, 1.25);
                    vec3 palm_c = mix(vec3(0.09, 0.38, 0.18), vec3(0.32, 0.74, 0.26), sun_lit);
                    // Golden sunset rim highlight on top of fronds
                    if (dy < -f_thick * 0.3) palm_c = mix(palm_c, vec3(0.76, 0.88, 0.34), 0.45);
                    blend_s(out_c, d_frond, palm_c, aa);
                }
            }
        } else if (kind == 1) {
            // Retro 1986 Sega OutRun Coastal Billboard!
            // Twin steel legs
            float leg1 = sd_box(c - vec2(-0.28, 0.78), vec2(0.032, 0.21));
            float leg2 = sd_box(c - vec2(0.28, 0.78), vec2(0.032, 0.21));
            blend_s(out_c, min(leg1, leg2), vec3(0.34, 0.36, 0.44), aa);

            // Framed retro billboard board
            float board = sd_box(c - vec2(0.0, 0.36), vec2(0.45, 0.27)) - 0.015;
            blend_s(out_c, board - 0.025, vec3(0.95, 0.94, 0.90), aa);

            vec2 buv = (c - vec2(-0.45, 0.09)) / vec2(0.90, 0.54);
            vec3 art;
            if (var_id < 0.5) {
                // Classic retro sunset stripes + golden sun emblem
                art = mix(vec3(0.14, 0.26, 0.72), vec3(0.96, 0.34, 0.42), clamp(buv.y, 0.0, 1.0));
                float sd = length((buv - vec2(0.5, 0.48)) * vec2(1.4, 1.0));
                if (sd < 0.32 && (buv.y < 0.50 || fract(buv.y * 12.0) > 0.32)) {
                    art = mix(vec3(1.0, 0.92, 0.30), vec3(1.0, 0.42, 0.18), buv.y);
                }
                if (buv.y > 0.74) art = vec3(0.08, 0.68, 0.76);
            } else {
                // Classic red/white Sega arcade chevron curve sign!
                float chev = step(0.5, fract((buv.x * 2.5 - abs(buv.y - 0.5) * 1.4)));
                art = mix(vec3(0.92, 0.16, 0.22), vec3(0.98, 0.96, 0.90), chev);
                if (buv.y < 0.14 || buv.y > 0.86) art = vec3(0.12, 0.16, 0.28);
            }
            blend_s(out_c, board, art, aa);
        } else {
            // Striped coastal marker post & tropical palm bush
            float post = sd_box(c - vec2(0.0, 0.66), vec2(0.09, 0.32)) - 0.01;
            float stripe = step(0.5, fract(c.y * 5.0));
            vec3 pcol = mix(vec3(0.95, 0.94, 0.90), vec3(0.90, 0.18, 0.22), stripe);
            blend_s(out_c, post - 0.015, vec3(0.14, 0.12, 0.18), aa);
            blend_s(out_c, post, pcol, aa);
        }

        if (out_c.a < 0.02) discard;
        out_c.rgb = mix(out_c.rgb, haze_col, haze * 0.88);
        color = out_c;
    }
    """);

struct RoadNumbers {
    a: float4,
}

struct PropVertNumbers {
    rects: float4[48],
    meta: float4[48],
}

var road_pipe = gfx::Pipeline { 0 };
var prop_pipe = gfx::Pipeline { 0 };
var row_tex = gfx::Texture { 0 };
var row_smp = gfx::Sampler { 0 };
var built = false;

// 4 x 600 RGBA8 lookup table updated every frame (9.6 KB)
var row_rgba: u8[9600] = [0; 9600];

// Per-row road geometry saved for roadside palms & billboards
var row_z: f64[600] = [0.0; 600];
var row_cx: f64[600] = [0.0; 600];
var row_y: f64[600] = [0.0; 600];
var row_clip: f64[600] = [0.0; 600];
var row_pos: f64[600] = [0.0; 600];

struct Car {
    dist: f64 = 0.0,
    side: f64 = 0.0,
    speed: f64 = 48.0,
    heading: f64 = 0.0,
    steer: f64 = 0.0,
    braking: bool = false,
}
var car = Car {};

var bend_scale = 1.0;
var hill_scale = 1.0;

fn bend(at: f64) -> f64 {
    return bend_scale * 0.0042 * (sin(at * 0.0125) + 0.7 * sin(at * 0.0049 + 2.0));
}

fn hill(at: f64) -> f64 {
    return hill_scale * (4.2 * sin(at * 0.0172) + 2.0 * sin(at * 0.0067 + 1.0));
}

fn hash_i(a: i64) -> i64 {
    var h = a * 374761393 + 668265263;
    h = (h ^ (h >> 13)) * 1274126177;
    return (h ^ (h >> 16)) & 1023;
}

fn pack16_into(idx: i64, v01: f64) {
    let q = clamp(floor(clamp(v01, 0.0, 1.0) * 65535.0 + 0.5), 0.0, 65535.0) as i64;
    row_rgba[idx] = (q / 256) as u8;
    row_rgba[idx + 1] = (q % 256) as u8;
}

fn build_road_table(lines: bool, stripes: bool) {
    // Clear visibility flag across all 600 scanlines
    for y in ROWS {
        let base = y * 16;
        row_rgba[base + 8] = 0;
        row_rgba[base + 10] = 0;
    }

    var maxy = ROWS;
    var bend_speed = 0.0;
    var swing = 0.0;
    var last_z = EYE * FOCAL_PX / ((ROWS - HORIZON_PX) as f64);
    let eye_height = hill(car.dist);
    let span = ROWS - HORIZON_PX - 1;

    for row in 0..span {
        let y = ROWS - 1 - row;
        let z = EYE * FOCAL_PX / ((y - HORIZON_PX) as f64);
        let at = car.dist + z;
        let gap = z - last_z;
        bend_speed += bend(at) * gap;
        swing += bend_speed * gap;
        last_z = z;

        let scale_st = FOCAL_ST / z;
        let cx = 80.0 + (swing - car.side) * scale_st;
        let half_w = scale_st;
        let lifted = (y as f64) - (hill(at) - eye_height) * (FOCAL_PX / z);

        row_z[row] = z;
        row_cx[row] = cx;
        row_y[row] = lifted / 6.0;
        row_clip[row] = (maxy as f64) / 6.0;
        row_pos[row] = at;

        let top_i = floor(lifted) as i64;
        if top_i >= maxy { continue; }

        let fade = if stripes { clamp(1.8 - gap / STRIPE, 0.0, 1.0) } else { 0.0 };
        let even = (floor(at / STRIPE) as i64) % 2 == 0;
        let m = 0.5 + ((if even { 1.0 } else { 0.0 }) - 0.5) * fade;
        let haze = clamp(z / 230.0 - 0.08, 0.0, 0.85);
        let at_mod = (at / 40.0) - floor(at / 40.0);
        let mark_row = lines && (row % 20 == 0);

        let y0 = max(top_i, 0);
        let y1 = min(maxy, ROWS);
        for yy in y0..y1 {
            let base = yy * 16;
            pack16_into(base, (cx + 160.0) / 480.0);
            pack16_into(base + 2, half_w / 320.0);
            pack16_into(base + 4, z / 260.0);
            row_rgba[base + 6] = clamp(m * 255.0, 0.0, 255.0) as u8;
            row_rgba[base + 7] = clamp(fade * 255.0, 0.0, 255.0) as u8;
            row_rgba[base + 8] = 255;
            row_rgba[base + 9] = if even { 255 } else { 0 };
            row_rgba[base + 10] = if mark_row && yy <= y0 + 1 { 255 } else { 0 };
            row_rgba[base + 11] = clamp(haze * 255.0, 0.0, 255.0) as u8;
            pack16_into(base + 12, at_mod);
            row_rgba[base + 14] = 0;
            row_rgba[base + 15] = 255;
        }
        maxy = max(top_i, 0);
    }
    gfx::update_texture(row_tex, row_rgba[..]);
}

var p_rects = [float4 { 0.0, 0.0, 0.0, 0.0 }; 48];
var p_metas = [float4 { 0.0, 0.0, 0.0, 0.0 }; 48];
var p_count = 0;

fn build_roadside_props() {
    p_count = 0;
    var slots = [0; 48];
    var seen = 0;
    let spacing = 6.5;
    let span = ROWS - HORIZON_PX - 2;
    for row in 0..span {
        let a = row_pos[row];
        let b = row_pos[row + 1];
        if floor(b / spacing) > floor(a / spacing) && seen < 48 {
            slots[seen] = row;
            seen = seen + 1;
        }
    }

    // Draw far to near so closer palms/billboards cleanly overlap further ones
    for k in seen {
        if p_count >= 48 { break; }
        let row = slots[seen - 1 - k];
        let z = row_z[row];
        if z < 4.5 { continue; }
        let index = floor(row_pos[row] / spacing) as i64 + 1;
        let h0 = hash_i(index);
        let left = hash_i(index + 77) % 2 == 0;
        let sc = FOCAL_ST / z;
        let haze = clamp(z / 230.0 - 0.08, 0.0, 0.85);

        // Palm trees line BOTH coastal highway & sandy beach; retro billboards stand along left verge
        var kind = 0;
        var away = 1.65 + (hash_i(index + 5) % 100) / 100.0 * 0.70;
        var var_id = if left { 0.0 } else { 1.0 };
        var hw = 1.45 * sc;
        var hh = 3.85 * sc;

        if h0 % 5 == 0 {
            // Iconic retro OutRun billboard
            kind = 1;
            away = 1.85;
            var_id = if (hash_i(index + 19) % 2) == 0 { 0.0 } else { 1.0 };
            hw = 1.55 * sc;
            hh = 2.45 * sc;
        } else if h0 % 7 == 0 {
            // Striped coastal highway marker post
            kind = 2;
            away = 1.38;
            hw = 0.36 * sc;
            hh = 1.55 * sc;
        } else {
            // Tropical palm tree (on sandy beach right or grassy coastal verge left)
            kind = 0;
            away = if left { 1.85 + (hash_i(index + 5) % 100) / 100.0 * 1.4 } else { 1.55 + (hash_i(index + 5) % 100) / 100.0 * 0.65 };
            hw = 1.65 * sc;
            hh = 4.35 * sc;
        }

        let x = row_cx[row] + (if left { -away } else { away }) * sc;
        p_rects[p_count] = float4 { x as f32, row_y[row] as f32, hw as f32, hh as f32 };
        p_metas[p_count] = float4 { row_clip[row] as f32, kind as f32, haze as f32, var_id as f32 };
        p_count = p_count + 1;
    }
}

fn step(ctrl: Pad) {
    let here = bend(car.dist);
    let want = if ctrl.y < 0 { 38.0 + (TOP_SPEED - 38.0) * -ctrl.y } else if ctrl.y > 0 { 8.0 } else { 38.0 };
    let cap = if abs(car.side) > 1.15 { 26.0 } else { 1000.0 };
    car.speed = approach(car.speed, min(want, cap), 60.0 * STEP);
    car.side += (ctrl.x * 1.6 * car.speed / 60.0 - here * car.speed * 4.0) * STEP * 1.2;
    car.side = clamp(car.side, -2.2, 2.2);
    car.dist += car.speed * STEP;
    car.heading += here * car.speed * STEP * 60.0;
    car.steer = approach(car.steer, ctrl.x, 8.0 * STEP);
    car.braking = ctrl.y > 0.1 || abs(here) > 0.0046;
}

fn autopilot() -> Input {
    let aim = 0.55 * sin(0.6 * sim_time());
    let push = bend(car.dist) * 45.0;
    return Input { x: clamp((aim - car.side) * 3.0 + push, -1.0, 1.0), y: -0.6 };
}

export "pseudo-3d-road" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        road_pipe = screen_shader(ROAD_FS);
        prop_pipe = gfx::pipeline(PROP_VS, PROP_FS, gfx::PipelineDesc {
            blend: gfx::BLEND_ALPHA,
            ..
        });
        if prop_pipe.id == 0 { gpu_complain(); }
        row_tex = gfx::texture2d(4, ROWS);
        row_smp = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
        built = true;
    }

    bend_scale = number_control("curve", 1);
    hill_scale = if toggle("hills") { 1.0 } else { 0.0 };
    let show_lines = toggle("lines");
    let show_stripes = toggle("stripes");

    let steps, reset = advance(time, dt, LOOP);
    if reset { car = Car {}; }
    for i in steps {
        step(tick(if playing() { Input {} } else { autopilot() }));
    }

    build_road_table(show_lines, show_stripes);
    build_roadside_props();

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(road_pipe);
    gfx::bind_texture(gfx::FRAGMENT, 0, row_tex, row_smp);
    gfx::uniforms(gfx::FRAGMENT, 0, RoadNumbers {
        float4 { time as f32, car.heading as f32, car.dist as f32, if show_stripes { 1.0 } else { 0.0 } },
    });
    gfx::draw(3);

    if p_count > 0 {
        gfx::bind(prop_pipe);
        gfx::uniforms(gfx::VERTEX, 0, PropVertNumbers { rects: p_rects, meta: p_metas });
        gfx::draw(p_count * 6);
    }
    gfx::end_pass();
    gpu_present();

    // Red Testarossa convertible leaning dynamically into turns with road dust & glowing brake lights!
    let lean = clamp(car.steer * 0.7 - bend(car.dist) * 110.0, -1.0, 1.0);
    let bump = sin(car.dist * 2.4) * (if abs(car.side) > 1.15 { 0.9 } else { 0.35 });
    let car_x = 80.0 + lean * 4.5;
    let car_y = 83.5 - bump;

    // Kicked-up golden coastal road dust puffs behind the wide rear tires
    let offroad = abs(car.side) > 1.05;
    let dust_str = if offroad { 0.55 } else { 0.24 + abs(lean) * 0.22 };
    for side_i in 2 {
        let sx = if side_i == 0 { -13.5 } else { 13.5 };
        for p_i in 3 {
            let phase = (time * 5.5 + p_i * 0.33 + side_i * 0.17) % 1.0;
            let px_d = car_x + sx - lean * phase * 6.0 + sin(time * 9.0 + p_i) * 1.4;
            let py_d = car_y + 9.5 + phase * 4.0 - phase * phase * 2.5;
            let rad = 1.4 + phase * (if offroad { 3.6 } else { 2.2 });
            opacity(dust_str * (1.0 - phase));
            ell(px_d, py_d, rad * 1.35, rad * 0.75, if offroad { "#f0d28c" } else { "#dfd8c8" });
        }
    }
    opacity(1.0);

    // Crisp red Testarossa convertible sprite leaning cleanly into curves (natural aspect 1.7143)
    save();
    translate(car_x, car_y);
    rotate(lean * 0.065);
    draw_image("sprites/ferrari-rear.webp", -26.5, -15.5, 53.0, 30.9);

    // Additive glowing crimson brake lights when braking or carving hard turns!
    if car.braking {
        additive(true);
        radial_glow(-14.5, 3.8, 5.2, "rgba(255, 45, 55, 0.92)", "rgba(255, 20, 30, 0.0)");
        radial_glow(14.5, 3.8, 5.2, "rgba(255, 45, 55, 0.92)", "rgba(255, 20, 30, 0.0)");
        additive(false);
    }
    restore();

    // Clean classic OutRun arcade speed HUD
    let kmh = car.speed * 3.1;
    label_number(kmh, 0, 141.0, 3.8, SUN, 4.4, 2.0);
    label("KM/H", 156.0, 4.4, "#ffe9b0", 3.2, 2.0);
}
