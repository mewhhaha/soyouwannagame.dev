namespace terrain_breath_lesson;
import stage;
import std;
import math;
import gfx;

// From Dust-inspired environment manipulation: a four-layer volcanic island heightfield.
// Every grid cell holds bedrock (rock), loose slumping sand, flowing freshwater, and
// incandescent volcanic lava. The Breath orb scoops whichever layer lies under the reticle
// and pours it elsewhere. Loose sand slumps to its angle of repose, freshwater carves
// rivers and blooms lush greenery, and lava meeting water quenches into solid black
// volcanic basalt dams with billowing steam.

let GW = 80;
let GH = 50;
let N = 4000;
let STEP = 1.0 / 30.0;
let LOOP = 30.0;
let PRE = 130;

let WMAX = 0.40;
let LMAX = 0.36;
let HS = 32.0;
let P0 = 24.0;
let PS = 1.48;
let SEA_LEVEL = 0.145;

let KIND_NONE = 0;
let KIND_SAND = 1;
let KIND_WATER = 2;
let KIND_LAVA = 3;

var rock: f64[4000] = [0.0; 4000];
var sand: f64[4000] = [0.0; 4000];
var water: f64[4000] = [0.0; 4000];
var lava: f64[4000] = [0.0; 4000];
var veg: f64[4000] = [0.0; 4000];
var steam: f64[4000] = [0.0; 4000];
var cool_glow: f64[4000] = [0.0; 4000];
var wet: f64[4000] = [0.0; 4000];
var delta: f64[4000] = [0.0; 4000];
var delta2: f64[4000] = [0.0; 4000];

var terrain_px: u8[16000] = [0; 16000];
var extra_px: u8[16000] = [0; 16000];

var tick = 0;
var ready = false;

var orb_x = 26.0;
var orb_y = 32.0;
var held_kind = 0;
var held_amt = 0.0;
var action_mode = 0; // 0=idle, 1=scoop, 2=pour
var user_mode = 0;   // 0=scoop on hold, 1=pour on hold
var was_down = false;
var last_cool = true;
var last_slump = true;

let ISLAND_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform Numbers {
        vec4 scn;   // time, cool_on, slump_on, held_kind
        vec4 orb;   // orb_gx/80, orb_gy/50, orb_amt, action_mode
    };
    layout(set = 2, binding = 0) uniform sampler2D terrain_tex;
    layout(set = 2, binding = 1) uniform sampler2D extra_tex;

    const float HS = 32.0;
    const float P0 = 24.0;
    const float PS = 1.48;
    const float WMAX = 0.40;
    const float LMAX = 0.36;
    const float SEA = 0.145;
    const float HORIZON_Y = 0.1936; // exact uv.y where flat SEA level meets back edge (P0 - SEA*HS)/100
    const vec2 TEXEL = vec2(1.0 / 80.0, 1.0 / 50.0);

    vec4 sample_layers(vec2 t) {
        vec4 c = textureLod(terrain_tex, clamp(t, 0.005, 0.995), 0.0);
        return vec4(c.r, c.g, c.b * WMAX, c.a * LMAX);
    }
    vec4 sample_extra(vec2 t) {
        return textureLod(extra_tex, clamp(t, 0.005, 0.995), 0.0);
    }
    float total_height(vec2 t) {
        vec4 l = sample_layers(t);
        return max(l.r + l.g + l.b + l.a, SEA);
    }
    vec2 map_pos(float x, float y) {
        return vec2(x / 160.0, (y - P0) / (PS * 50.0));
    }

    float hash21(vec2 p) {
        return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
    }
    float vnoise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
                   mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
    }
    float fbm(vec2 p) {
        float v = 0.0;
        float a = 0.5;
        for (int i = 0; i < 4; i++) {
            v += a * vnoise(p);
            p = p * 2.05 + vec2(17.3, 9.2);
            a *= 0.5;
        }
        return v;
    }

    vec3 surface_normal(vec2 t, float include_fluid) {
        vec4 lx1 = sample_layers(t + vec2(TEXEL.x, 0.0));
        vec4 lx0 = sample_layers(t - vec2(TEXEL.x, 0.0));
        vec4 ly1 = sample_layers(t + vec2(0.0, TEXEL.y));
        vec4 ly0 = sample_layers(t - vec2(0.0, TEXEL.y));
        float hx = (lx1.r + lx1.g + include_fluid * (lx1.b + lx1.a))
                 - (lx0.r + lx0.g + include_fluid * (lx0.b + lx0.a));
        float hy = (ly1.r + ly1.g + include_fluid * (ly1.b + ly1.a))
                 - (ly0.r + ly0.g + include_fluid * (ly0.b + ly0.a));
        return normalize(vec3(-hx * HS * 0.62, -hy * HS * 0.62, 1.0));
    }

    float soft_shadow(vec2 t, float h0) {
        vec2 step_dir = vec2(-0.011, -0.013);
        float sh = 1.0;
        for (int i = 1; i <= 7; i++) {
            float fi = float(i);
            vec2 sp = t + step_dir * fi;
            if (sp.x < 0.0 || sp.x > 1.0 || sp.y < 0.0 || sp.y > 1.0) break;
            float sh_h = total_height(sp);
            float ray_h = h0 + fi * 0.050;
            float pen = clamp((ray_h - sh_h) * 14.0 + 0.35, 0.0, 1.0);
            sh = min(sh, pen);
        }
        return mix(0.46, 1.0, sh);
    }

    vec3 render_sky(vec2 u) {
        vec3 zenith = vec3(0.08, 0.28, 0.52);
        vec3 mid = vec3(0.26, 0.58, 0.78);
        vec3 horizon = vec3(0.76, 0.84, 0.84);
        float g = clamp(u.y / max(HORIZON_Y, 0.01), 0.0, 1.0);
        vec3 s = mix(zenith, mid, smoothstep(0.0, 0.55, g));
        s = mix(s, horizon, smoothstep(0.45, 1.0, g));

        vec2 sun_p = vec2(0.16, 0.085);
        float dsun = length((u - sun_p) * vec2(1.6, 1.0));
        s += vec3(1.0, 0.92, 0.72) * exp(-dsun * 8.0) * 0.60;
        s += vec3(1.0, 0.98, 0.90) * smoothstep(0.036, 0.014, dsun) * 0.90;

        float cl = fbm(vec2(u.x * 5.2 + scn.x * 0.012, u.y * 14.0));
        float cloud_mask = smoothstep(0.54, 0.78, cl) * smoothstep(HORIZON_Y, 0.03, u.y);
        s = mix(s, vec3(1.0, 0.96, 0.90), cloud_mask * 0.45);

        // Distant hazy volcanic silhouettes sitting right on the horizon
        float ridge = HORIZON_Y - 0.028 * exp(-pow((u.x - 0.78) * 9.0, 2.0))
                                - 0.016 * exp(-pow((u.x - 0.87) * 14.0, 2.0))
                                - 0.018 * exp(-pow((u.x - 0.46) * 11.0, 2.0));
        if (u.y > ridge && u.y <= HORIZON_Y + 0.004) {
            s = mix(s, vec3(0.36, 0.53, 0.68), 0.45);
        }
        return s;
    }

    vec3 open_ocean(vec2 u) {
        vec3 sun_dir = normalize(vec3(-0.62, -0.40, 0.67));
        vec3 view_dir = normalize(vec3(0.0, 0.52, 0.85));
        float depth_t = clamp((u.y - HORIZON_Y) / (1.0 - HORIZON_Y), 0.0, 1.0);
        vec3 deep = vec3(0.04, 0.24, 0.48);
        vec3 near_c = vec3(0.06, 0.34, 0.56);
        vec3 oc = mix(deep, near_c, depth_t);
        float w1 = sin(u.x * 68.0 + u.y * 42.0 + scn.x * 2.4);
        float w2 = cos(u.x * 46.0 - u.y * 54.0 - scn.x * 2.1);
        vec3 wn = normalize(vec3(w1 * 0.04, w2 * 0.04, 1.0));
        vec3 hvec = normalize(sun_dir + view_dir);
        float spec = pow(max(dot(wn, hvec), 0.0), 48.0);
        oc += vec3(1.0, 0.96, 0.84) * spec * 0.55;
        // Silky atmospheric mist blending sea seamlessly into sky at HORIZON_Y!
        vec3 hor_col = vec3(0.76, 0.84, 0.84);
        oc = mix(hor_col, oc, smoothstep(0.0, 0.16, depth_t));
        return oc;
    }

    void main() {
        float sx = uv.x * 160.0;
        float sy = uv.y * 100.0;
        vec3 sky = render_sky(uv);

        // Raymarch terrain heightfield cleanly from z=44 down to sea plane (prevents tall-peak clipping!)
        float z = 44.0;
        float z_prev = z;
        bool found = false;
        for (int i = 0; i < 160; i++) {
            float yp = sy + z;
            vec2 t = map_pos(sx, yp);
            if (t.y < 0.0) { break; }
            if (t.y <= 1.0) {
                float top = total_height(t) * HS;
                if (z <= top) { found = true; break; }
            }
            z_prev = z;
            z -= 0.28;
        }

        if (!found) {
            if (uv.y >= HORIZON_Y) {
                color = vec4(open_ocean(uv), 1.0);
            } else {
                color = vec4(sky, 1.0);
            }
            return;
        }

        // Binary refinement for silky smooth coastlines and ridges
        float lo = z;
        float hi = z_prev;
        for (int j = 0; j < 6; j++) {
            float mid = 0.5 * (lo + hi);
            vec2 tm = map_pos(sx, sy + mid);
            if (mid <= total_height(tm) * HS) { lo = mid; } else { hi = mid; }
        }
        z = lo;
        vec2 t = map_pos(sx, sy + z);
        vec4 lay = sample_layers(t);
        vec4 ext = sample_extra(t);

        float rock_h = lay.r;
        float sand_h = lay.g;
        float water_h = lay.b;
        float lava_h = lay.a;
        float veg_v = ext.r;
        float steam_v = ext.g;
        float cool_v = ext.b;
        float wet_v = ext.a;

        float solid_h = rock_h + sand_h;
        float ocean_depth = max(0.0, SEA - solid_h);
        float total_water = water_h + ocean_depth;

        vec3 sun_dir = normalize(vec3(-0.62, -0.40, 0.67));
        vec3 view_dir = normalize(vec3(0.0, 0.52, 0.85));
        vec3 gn = surface_normal(t, 0.0);
        float ndl = clamp(dot(gn, sun_dir), 0.0, 1.0);
        float sh = soft_shadow(t, solid_h + lava_h);
        float steep = clamp(1.0 - gn.z, 0.0, 1.0);

        vec2 wp = t * vec2(80.0, 50.0);
        float g1 = vnoise(wp * 1.45);
        float g2 = vnoise(wp * 3.8);
        float grain = 0.88 + 0.16 * g1 + 0.08 * g2;

        // 1. Dark volcanic basalt rock (craggy strata, dark obsidian sheen)
        vec3 basalt_dark = vec3(0.13, 0.13, 0.16);
        vec3 basalt_mid = vec3(0.25, 0.24, 0.26);
        vec3 basalt = mix(basalt_dark, basalt_mid, g1 * 0.80 + 0.20 * smoothstep(0.32, 0.80, solid_h));
        basalt *= 0.88 + 0.15 * sin(solid_h * 50.0 + g1 * 2.2);

        // 2. Warm From Dust golden tropical sand
        vec3 sand_dry = vec3(0.87, 0.72, 0.45);
        vec3 sand_warm = vec3(0.75, 0.57, 0.34);
        vec3 sand_col = mix(sand_warm, sand_dry, 0.45 + 0.55 * g2);
        float damp = clamp(wet_v * 1.10 + smoothstep(0.042, 0.0, abs(solid_h - SEA)) * 0.52, 0.0, 1.0);
        sand_col = mix(sand_col, sand_col * vec3(0.64, 0.56, 0.46), damp * 0.70);

        float sand_cov = smoothstep(0.008, 0.038, sand_h) * (1.0 - smoothstep(0.45, 0.78, steep) * 0.52);
        vec3 land_albedo = mix(basalt, sand_col, sand_cov);

        // 3. Vibrant tropical island greenery blooming along watered valleys & slopes
        vec3 moss_dark = vec3(0.12, 0.38, 0.15);
        vec3 moss_bright = vec3(0.30, 0.65, 0.21);
        vec3 moss_col = mix(moss_dark, moss_bright, 0.35 + 0.65 * g1);
        float canopy_tex = 0.84 + 0.28 * vnoise(wp * 3.0);
        float veg_mask = smoothstep(0.06, 0.38, veg_v) * (0.35 + 0.65 * sand_cov);
        land_albedo = mix(land_albedo, moss_col * canopy_tex, veg_mask);

        vec3 amb = mix(vec3(0.22, 0.30, 0.42), vec3(0.36, 0.38, 0.36), gn.z);
        vec3 lit_land = land_albedo * (amb + vec3(1.16, 1.07, 0.90) * ndl * sh) * grain;

        // Glowing fiery orange cooling seams inside freshly quenched black basalt dams!
        if (cool_v > 0.02) {
            float crack = smoothstep(0.56, 0.76, vnoise(wp * 2.6 + vec2(3.1, 7.4)));
            vec3 ember = mix(vec3(0.88, 0.16, 0.02), vec3(1.0, 0.76, 0.22), crack);
            lit_land += ember * cool_v * (0.32 + 1.05 * crack);
        }

        vec3 outc = lit_land;

        // 4. Crystal turquoise ocean + sparkling mountain river & pools
        if (total_water > 0.003 && lava_h < 0.012) {
            vec3 wn = surface_normal(t, 1.0);
            float rip1 = sin(wp.x * 1.6 + wp.y * 0.9 + scn.x * 3.0);
            float rip2 = cos(wp.x * 1.1 - wp.y * 1.7 - scn.x * 2.4);
            wn = normalize(wn + vec3(rip1 * 0.04, rip2 * 0.04, 0.0));

            float depth = total_water * HS;
            bool is_river = (water_h > 0.004 && solid_h > SEA - 0.004);
            vec3 shallow_col = is_river ? vec3(0.14, 0.78, 0.92) : vec3(0.15, 0.72, 0.78);
            vec3 deep_col = is_river ? vec3(0.05, 0.44, 0.78) : vec3(0.04, 0.24, 0.48);
            vec3 water_tint = mix(shallow_col, deep_col, 1.0 - exp(-depth * (is_river ? 0.55 : 0.34)));

            float clarity = exp(-depth * (is_river ? 0.90 : 0.58));
            vec3 refracted = lit_land * vec3(0.66, 0.95, 1.0);
            vec3 wcol = mix(water_tint, refracted, clarity * 0.62);

            float fresnel = pow(max(1.0 - clamp(dot(wn, view_dir), 0.0, 1.0), 0.0), 3.0);
            wcol = mix(wcol, vec3(0.68, 0.90, 0.98), fresnel * 0.42);
            vec3 hvec = normalize(sun_dir + view_dir);
            float spec = pow(max(dot(wn, hvec), 0.0), 44.0);
            wcol += vec3(1.0, 0.96, 0.86) * spec * 0.75;

            // Clean, silky lapping shoreline foam (no high-frequency noisy speckles!)
            float shore_band = smoothstep(0.030, 0.004, total_water) * smoothstep(0.001, 0.006, total_water);
            float wave = 0.5 + 0.5 * sin(total_water * 140.0 - scn.x * 3.4 + g1 * 3.0);
            float foam = shore_band * (0.45 + 0.55 * smoothstep(0.35, 0.85, wave));
            float rapid = (is_river ? 1.0 : 0.0) * smoothstep(0.05, 0.16, 1.0 - wn.z)
                        * (0.35 + 0.45 * sin(wp.y * 1.8 - scn.x * 5.2 + g1 * 3.0));
            wcol = mix(wcol, vec3(0.92, 0.98, 1.0), clamp(foam * 0.72 + rapid * 0.38, 0.0, 0.85));

            float cov = smoothstep(0.003, 0.011, total_water);
            outc = mix(outc, wcol, cov);
        }

        // 5. Incandescent molten volcanic lava (bright fiery veins + dark crust)
        if (lava_h > 0.004) {
            float flow_n = fbm(wp * 1.4 - vec2(scn.x * 0.35, scn.x * 0.55));
            float crust = smoothstep(0.42, 0.76, flow_n);
            float heat = clamp(lava_h * 9.0, 0.25, 1.0);
            vec3 core_col = vec3(1.0, 0.94, 0.48);
            vec3 magma_col = vec3(1.0, 0.35, 0.04);
            vec3 crust_col = vec3(0.20, 0.05, 0.03);
            vec3 lcol = mix(core_col, magma_col, smoothstep(0.14, 0.55, flow_n));
            lcol = mix(lcol, crust_col, crust * (1.0 - heat * 0.45));
            float lcov = smoothstep(0.004, 0.014, lava_h);
            outc = mix(outc, lcol, lcov);
        }

        // Subtle warm bounce glow around lava
        float nearby_lava = sample_layers(t + vec2(TEXEL.x * 2.0, 0.0)).a
                          + sample_layers(t - vec2(TEXEL.x * 2.0, 0.0)).a
                          + sample_layers(t + vec2(0.0, TEXEL.y * 2.0)).a
                          + sample_layers(t - vec2(0.0, TEXEL.y * 2.0)).a;
        outc += vec3(1.0, 0.36, 0.06) * clamp(nearby_lava * 1.2, 0.0, 0.34);

        // Subtle Breath orb light pool cast directly onto terrain
        vec2 od = (t - orb.xy) * vec2(1.6, 1.0);
        float odist = length(od);
        vec3 orb_tint = vec3(0.68, 0.92, 1.0);
        if (scn.w > 0.5 && scn.w < 1.5) orb_tint = vec3(1.0, 0.80, 0.32);
        else if (scn.w >= 1.5 && scn.w < 2.5) orb_tint = vec3(0.18, 0.88, 1.0);
        else if (scn.w >= 2.5) orb_tint = vec3(1.0, 0.42, 0.10);
        float pool = exp(-odist * odist * 155.0) * (0.12 + 0.14 * orb.z + (orb.w > 0.5 ? 0.10 : 0.0));
        outc += orb_tint * pool;

        // Billowing white steam puffs where molten lava quenches into basalt rock!
        if (steam_v > 0.02) {
            float puff = fbm(wp * 1.6 - vec2(scn.x * 0.30, scn.x * 1.55));
            float sm = clamp(steam_v * (0.55 + 0.80 * puff), 0.0, 0.88);
            vec3 steam_col = mix(vec3(0.86, 0.90, 0.95), vec3(1.0, 0.98, 0.94), puff);
            outc = mix(outc, steam_col, sm);
        }

        // Seamless horizon haze near back of grid (matches open_ocean(uv) smoothly!)
        float back_fade = smoothstep(0.12, 0.0, t.y);
        outc = mix(outc, vec3(0.76, 0.84, 0.84), back_fade * 0.78);

        color = vec4(clamp(outc, 0.0, 1.0), 1.0);
    }
    """);

struct BreathUniforms {
    scn: float4,
    orb: float4,
}

var effect = gfx::Pipeline { 0 };
var terrain_tex = gfx::Texture { 0 };
var extra_tex = gfx::Texture { 0 };
var linear_sampler = gfx::Sampler { 0 };

fn gauss(x: f64, y: f64, cx: f64, cy: f64, rx: f64, ry: f64) -> f64 {
    let dx = (x - cx) / rx;
    let dy = (y - cy) / ry;
    return exp(-0.5 * (dx * dx + dy * dy));
}

fn hash2(x: f64, y: f64) -> f64 {
    let v = sin(x * 127.1 + y * 311.7) * 43758.5453;
    return v - floor(v);
}

fn noise2(x: f64, y: f64) -> f64 {
    let ix = floor(x);
    let iy = floor(y);
    let fx = x - ix;
    let fy = y - iy;
    let sx = fx * fx * (3.0 - 2.0 * fx);
    let sy = fy * fy * (3.0 - 2.0 * fy);
    let a = hash2(ix, iy);
    let b = hash2(ix + 1.0, iy);
    let c = hash2(ix, iy + 1.0);
    let d = hash2(ix + 1.0, iy + 1.0);
    return a + (b - a) * sx + (c - a) * sy + (a - b - c + d) * sx * sy;
}

fn smooth01(u: f64) -> f64 {
    let c = clamp(u, 0.0, 1.0);
    return c * c * (3.0 - 2.0 * c);
}

fn build_island() {
    for y in GH {
        for x in GW {
            let u = x / 80.0;
            let v = y / 50.0;
            let i = y * GW + x;

            let border = smooth01(u / 0.12) * smooth01((1.0 - u) / 0.12)
                       * smooth01(v / 0.15) * smooth01((1.0 - v) / 0.14);

            let dx = (u - 0.50) / 0.38;
            let dy = (v - 0.55) / 0.33;
            let dome = max(0.0, 1.0 - (dx * dx + dy * dy));
            let base = 0.03 + 0.28 * pow(dome, 0.72);

            let vol = 0.50 * gauss(u, v, 0.25, 0.36, 0.105, 0.115);
            let crater = 0.24 * gauss(u, v, 0.25, 0.36, 0.044, 0.050);

            let highland = 0.32 * gauss(u, v, 0.56, 0.28, 0.14, 0.11);
            let lake_basin = 0.12 * gauss(u, v, 0.51, 0.32, 0.068, 0.060);

            let gorge_cx = 0.49 - 0.045 * sin((v - 0.28) * 6.5);
            let gorge_env = smooth01((v - 0.24) / 0.10) * smooth01((0.92 - v) / 0.12);
            let gorge = 0.18 * exp(-0.5 * pow((u - gorge_cx) / 0.048, 2.0)) * gorge_env;

            let east_plateau = 0.15 * gauss(u, v, 0.74, 0.60, 0.12, 0.13);
            let rough = 0.055 * (noise2(x / 7.5, y / 7.5) - 0.5)
                      + 0.022 * (noise2(x / 3.2 + 13.0, y / 3.2 + 7.0) - 0.5);

            var r_h = 0.03 + max(0.0, (base + vol - crater + highland - lake_basin + east_plateau - gorge + rough - 0.03)) * border;

            var s_h = 0.0;
            if r_h > 0.08 {
                let west_dune = 0.14 * gauss(u, v, 0.30, 0.67, 0.10, 0.11);
                let east_sand = 0.08 * gauss(u, v, 0.74, 0.60, 0.15, 0.15);
                let valley_sand = 0.042 * (1.0 - clamp((r_h - 0.36) * 3.5, 0.0, 1.0));
                s_h = max(0.0, (west_dune + east_sand + valley_sand) * border);
            }
            let crater_mask = clamp(1.0 - gauss(u, v, 0.25, 0.36, 0.092, 0.102) * 1.45, 0.0, 1.0);
            s_h = s_h * crater_mask;

            rock[i] = clamp(r_h, 0.02, 0.82);
            sand[i] = clamp(s_h, 0.0, 0.90 - rock[i]);
            water[i] = 0.0;
            lava[i] = 0.0;
            veg[i] = 0.0;
            steam[i] = 0.0;
            cool_glow[i] = 0.0;
            wet[i] = 0.0;

            let cd = hypot((u - 0.25) / 0.044, (v - 0.36) / 0.050);
            if cd < 1.0 {
                lava[i] = 0.11 * (1.0 - cd * cd);
            }

            let north_veg = gauss(u, v, 0.58, 0.36, 0.14, 0.10) + 0.7 * gauss(u, v, 0.42, 0.44, 0.08, 0.11);
            if rock[i] + sand[i] > SEA_LEVEL + 0.04 && crater_mask > 0.6 && north_veg > 0.22 {
                veg[i] = clamp((north_veg - 0.22) * 1.4, 0.0, 0.82);
            }
        }
    }
}

fn solid_at(i: i64) -> f64 { return rock[i] + sand[i]; }

fn sand_slump_pass() {
    let TALUS = 0.028;
    let RATE = 0.36;
    for i in N { delta[i] = 0.0; }
    for y in 1..(GH - 1) {
        for x in 1..(GW - 1) {
            let i = y * GW + x;
            let si = sand[i];
            if si < 0.0005 { continue; }
            let h = rock[i] + si;
            var fe = max(0.0, h - solid_at(i + 1) - TALUS);
            var fw = max(0.0, h - solid_at(i - 1) - TALUS);
            var fs = max(0.0, h - solid_at(i + GW) - TALUS);
            var fn_ = max(0.0, h - solid_at(i - GW) - TALUS);
            let sum = fe + fw + fs + fn_;
            if sum <= 0.0 { continue; }
            let give = min(si, sum * RATE);
            let k = give / sum;
            fe *= k; fw *= k; fs *= k; fn_ *= k;
            delta[i] -= give;
            delta[i + 1] += fe;
            delta[i - 1] += fw;
            delta[i + GW] += fs;
            delta[i - GW] += fn_;
        }
    }
    for i in N { sand[i] = clamp(sand[i] + delta[i], 0.0, max(0.0, 0.90 - rock[i])); }
}

fn fluids_step(cool_on: bool) {
    // 1. Mountain freshwater spring feeding the central highland lake & river
    for dy in 3 {
        for dx in 3 {
            let at = (14 + dy) * GW + (40 + dx);
            water[at] = min(WMAX, water[at] + 0.011);
        }
    }
    // 2. Caldera magma pool (kept neatly contained inside the volcanic crater)
    for dy in 3 {
        for dx in 3 {
            let at = (17 + dy) * GW + (19 + dx);
            if lava[at] < 0.11 {
                lava[at] = min(0.11, lava[at] + 0.0018);
            }
        }
    }

    // 3. Water shallow-heightfield flow (2 passes)
    let KW = 0.22;
    for pass in 2 {
        for i in N { delta[i] = 0.0; }
        for y in 1..(GH - 1) {
            for x in 1..(GW - 1) {
                let i = y * GW + x;
                let wi = water[i];
                if wi < 0.0002 { continue; }
                let s = rock[i] + sand[i] + wi;
                let s_e = max(rock[i + 1] + sand[i + 1] + water[i + 1], SEA_LEVEL);
                let s_w = max(rock[i - 1] + sand[i - 1] + water[i - 1], SEA_LEVEL);
                let s_s = max(rock[i + GW] + sand[i + GW] + water[i + GW], SEA_LEVEL);
                let s_n = max(rock[i - GW] + sand[i - GW] + water[i - GW], SEA_LEVEL);
                var fe = max(0.0, (s - s_e) * KW);
                var fw = max(0.0, (s - s_w) * KW);
                var fs = max(0.0, (s - s_s) * KW);
                var fn_ = max(0.0, (s - s_n) * KW);
                let tot = fe + fw + fs + fn_;
                if tot <= 0.0 { continue; }
                let sc = min(1.0, wi / tot);
                fe *= sc; fw *= sc; fs *= sc; fn_ *= sc;
                delta[i] -= (fe + fw + fs + fn_);
                delta[i + 1] += fe;
                delta[i - 1] += fw;
                delta[i + GW] += fs;
                delta[i - GW] += fn_;
            }
        }
        for i in N {
            var w = max(0.0, water[i] + delta[i]);
            if rock[i] + sand[i] < SEA_LEVEL - 0.008 {
                w = w * 0.65;
            }
            water[i] = min(WMAX, w);
        }
    }

    // 4. Viscous lava flow
    let KL = 0.075;
    for i in N { delta2[i] = 0.0; }
    for y in 1..(GH - 1) {
        for x in 1..(GW - 1) {
            let i = y * GW + x;
            let li = lava[i];
            if li < 0.0008 { continue; }
            let s = rock[i] + sand[i] + li;
            var fe = max(0.0, (s - (rock[i + 1] + sand[i + 1] + lava[i + 1])) * KL);
            var fw = max(0.0, (s - (rock[i - 1] + sand[i - 1] + lava[i - 1])) * KL);
            var fs = max(0.0, (s - (rock[i + GW] + sand[i + GW] + lava[i + GW])) * KL);
            var fn_ = max(0.0, (s - (rock[i - GW] + sand[i - GW] + lava[i - GW])) * KL);
            let tot = fe + fw + fs + fn_;
            if tot <= 0.0 { continue; }
            let sc = min(1.0, li / tot);
            fe *= sc; fw *= sc; fs *= sc; fn_ *= sc;
            delta2[i] -= (fe + fw + fs + fn_);
            delta2[i + 1] += fe;
            delta2[i - 1] += fw;
            delta2[i + GW] += fs;
            delta2[i - GW] += fn_;
        }
    }
    for i in N { lava[i] = clamp(lava[i] + delta2[i], 0.0, LMAX); }

    // Keep outer ocean rim clean
    for x in GW {
        lava[x] = 0.0; lava[(GH - 1) * GW + x] = 0.0;
        water[x] = 0.0; water[(GH - 1) * GW + x] = 0.0;
    }
    for y in GH {
        lava[y * GW] = 0.0; lava[y * GW + (GW - 1)] = 0.0;
        water[y * GW] = 0.0; water[y * GW + (GW - 1)] = 0.0;
    }

    // 5. Phase reaction: Lava + Water -> Solid Dark Volcanic Basalt Dam + White Steam!
    // Also naturally cools thin spread-out lava outside the volcano into permanent basalt rock!
    for y in 1..(GH - 1) {
        for x in 1..(GW - 1) {
            let i = y * GW + x;
            let li = lava[i];
            let wi = water[i];
            let in_caldera = (x - 20) * (x - 20) + (y - 18) * (y - 18) <= 18;
            let in_sea = (rock[i] + sand[i]) < SEA_LEVEL + 0.008;
            let adj_w = wi + 0.55 * (water[i + 1] + water[i - 1] + water[i + GW] + water[i - GW]);

            if cool_on && li > 0.003 && (adj_w > 0.004 || in_sea) {
                // Fast decisive quenching right at the water boundary -> solid basalt dam!
                let react = min(li, 0.042 + adj_w * 0.55);
                lava[i] = max(0.0, li - react);
                water[i] = max(0.0, wi - react * 0.25);
                rock[i] = min(0.76, rock[i] + react * 1.05);
                // Keep sand underneath capped cleanly so basalt emerges visibly on top!
                sand[i] = max(0.0, sand[i] - react * 0.75);
                cool_glow[i] = min(1.0, cool_glow[i] + 0.75);
                steam[i] = min(1.0, steam[i] + 0.82);
                veg[i] = max(0.0, veg[i] - 0.5);
            } else if cool_on && li > 0.002 && !in_caldera {
                // Gradually cool exposed poured lava into dark basalt rock over ~3 seconds!
                let air_cool = min(li, 0.0042);
                lava[i] = max(0.0, li - air_cool);
                rock[i] = min(0.76, rock[i] + air_cool * 0.95);
                sand[i] = max(0.0, sand[i] - air_cool * 0.65);
                cool_glow[i] = min(1.0, cool_glow[i] + 0.14);
                veg[i] = max(0.0, veg[i] - 0.15);
            } else if li > 0.006 && in_caldera {
                steam[i] = min(0.38, steam[i] + 0.018);
            }

            let moist = wi * 5.2 + 0.44 * (wet[i + 1] + wet[i - 1] + wet[i + GW] + wet[i - GW]) * 0.25;
            wet[i] = clamp(wet[i] * 0.90 + min(1.0, moist) * 0.12, 0.0, 1.0);
            let h = rock[i] + sand[i];
            if sand[i] > 0.012 && h > SEA_LEVEL + 0.015 && wi < 0.014 && li < 0.003 && wet[i] > 0.20 {
                veg[i] = min(1.0, veg[i] + 0.018 * (wet[i] - 0.16));
            } else if wi > 0.024 {
                veg[i] = max(0.0, veg[i] - 0.010);
            }

            steam[i] = max(0.0, steam[i] * 0.935 - 0.004);
            cool_glow[i] = max(0.0, cool_glow[i] * 0.985 - 0.0014);
        }
    }
}

fn scoop_at(cx: f64, cy: f64, radius: f64) {
    if held_amt >= 0.98 { return; }
    let x0 = max(1.0, floor(cx - radius)) as i64;
    let x1 = min(GW - 2.0, ceil(cx + radius)) as i64;
    let y0 = max(1.0, floor(cy - radius)) as i64;
    let y1 = min(GH - 2.0, ceil(cy + radius)) as i64;

    if held_kind == KIND_NONE || held_amt < 0.02 {
        var sum_l = 0.0;
        var sum_w = 0.0;
        var sum_s = 0.0;
        for y in y0..(y1 + 1) {
            for x in x0..(x1 + 1) {
                let d = hypot(x - cx, y - cy) / radius;
                if d < 1.0 {
                    let i = y * GW + x;
                    let w = 1.0 - d * d;
                    sum_l += lava[i] * w;
                    sum_w += (water[i] + max(0.0, SEA_LEVEL - solid_at(i)) * 0.5) * w;
                    sum_s += sand[i] * w;
                }
            }
        }
        if sum_l > 0.04 { held_kind = KIND_LAVA; }
        else if sum_w > 0.06 && sum_w > sum_s * 0.55 { held_kind = KIND_WATER; }
        else if sum_s > 0.03 { held_kind = KIND_SAND; }
        else { held_kind = KIND_WATER; }
    }

    var gained = 0.0;
    for y in y0..(y1 + 1) {
        for x in x0..(x1 + 1) {
            let d = hypot(x - cx, y - cy) / radius;
            if d < 1.0 {
                let i = y * GW + x;
                let falloff = 1.0 - d * d;
                if held_kind == KIND_SAND {
                    let take = min(sand[i], 0.015 * falloff);
                    sand[i] -= take;
                    veg[i] = max(0.0, veg[i] - take * 4.0);
                    gained += take;
                } else if held_kind == KIND_LAVA {
                    let take = min(lava[i], 0.012 * falloff);
                    lava[i] -= take;
                    gained += max(take, 0.008 * falloff);
                } else if held_kind == KIND_WATER {
                    let take = min(water[i], 0.016 * falloff);
                    water[i] -= take;
                    let ocean_avail = if solid_at(i) < SEA_LEVEL + 0.02 { 0.012 * falloff } else { 0.0 };
                    gained += max(take, ocean_avail);
                }
            }
        }
    }
    held_amt = clamp(held_amt + gained * 0.26, 0.0, 1.0);
}

fn pour_at(cx: f64, cy: f64, radius: f64) {
    if held_amt <= 0.005 || held_kind == KIND_NONE {
        held_amt = 0.0;
        held_kind = KIND_NONE;
        return;
    }
    let x0 = max(1.0, floor(cx - radius)) as i64;
    let x1 = min(GW - 2.0, ceil(cx + radius)) as i64;
    let y0 = max(1.0, floor(cy - radius)) as i64;
    let y1 = min(GH - 2.0, ceil(cy + radius)) as i64;

    var spent = 0.0;
    for y in y0..(y1 + 1) {
        for x in x0..(x1 + 1) {
            let d = hypot(x - cx, y - cy) / radius;
            if d < 1.0 {
                let i = y * GW + x;
                let falloff = 1.0 - d * d;
                if held_kind == KIND_SAND {
                    let add = 0.012 * falloff;
                    sand[i] = min(max(0.0, 0.84 - rock[i]), sand[i] + add);
                    spent += add;
                } else if held_kind == KIND_LAVA {
                    // Balanced lava pour volume so it quenches cleanly into a solid basalt ridge!
                    let add = 0.0068 * falloff;
                    lava[i] = min(LMAX, lava[i] + add);
                    spent += add * 1.65;
                } else if held_kind == KIND_WATER {
                    let add = 0.011 * falloff;
                    water[i] = min(WMAX, water[i] + add);
                    wet[i] = min(1.0, wet[i] + 0.32 * falloff);
                    spent += add;
                }
            }
        }
    }
    held_amt = max(0.0, held_amt - spent * 0.036);
    if held_amt <= 0.005 {
        held_amt = 0.0;
        held_kind = KIND_NONE;
    }
}

fn lerp(a: f64, b: f64, u: f64) -> f64 { return a + (b - a) * u; }

// Clean 30-second choreography matching the 0:30 player timeline:
// 1) Scoop golden sand -> pour sloped causeway across lower gorge
// 2) Scoop molten volcano lava -> pour across river -> solid black volcanic basalt dam + steam!
// 3) Watch highland turquoise water pool behind the new rock dam, scoop water -> bloom eastern oasis!
fn autopilot_step(t: f64, brush: f64) {
    action_mode = 0;
    if t < 1.6 {
        let u = smooth01(t / 1.6);
        orb_x = lerp(34.0, 24.0, u);
        orb_y = lerp(28.0, 33.5, u);
    } else if t < 4.5 {
        let u = (t - 1.6) / 2.9;
        orb_x = 24.0 + 3.0 * sin(u * 4.5);
        orb_y = 33.5 + 1.8 * cos(u * 3.8);
        action_mode = 1;
        if held_kind == KIND_NONE { held_kind = KIND_SAND; }
        scoop_at(orb_x, orb_y, brush);
    } else if t < 5.7 {
        let u = smooth01((t - 4.5) / 1.2);
        orb_x = lerp(24.0, 35.0, u);
        orb_y = lerp(33.5, 34.5, u);
    } else if t < 8.8 {
        let u = (t - 5.7) / 3.1;
        orb_x = lerp(35.0, 44.5, u);
        orb_y = 34.5 + 1.0 * sin(u * 5.0);
        if held_amt > 0.01 { action_mode = 2; pour_at(orb_x, orb_y, brush); }
    } else if t < 10.2 {
        let u = smooth01((t - 8.8) / 1.4);
        orb_x = lerp(44.5, 20.0, u);
        orb_y = lerp(34.5, 18.0, u);
        held_amt = 0.0;
        held_kind = KIND_NONE;
    } else if t < 13.0 {
        let u = (t - 10.2) / 2.8;
        orb_x = 20.0 + 1.4 * sin(u * 6.0);
        orb_y = 18.0 + 1.0 * cos(u * 5.5);
        action_mode = 1;
        held_kind = KIND_LAVA;
        scoop_at(orb_x, orb_y, brush);
    } else if t < 14.2 {
        let u = smooth01((t - 13.0) / 1.2);
        orb_x = lerp(20.0, 34.5, u);
        orb_y = lerp(18.0, 24.5, u);
    } else if t < 17.8 {
        // Pour molten lava straight across the flowing river -> solid black volcanic rock dam!
        let u = (t - 14.2) / 3.6;
        orb_x = lerp(34.5, 43.5, u);
        orb_y = 24.5 + 0.6 * sin(u * 6.0);
        if held_amt > 0.01 { action_mode = 2; pour_at(orb_x, orb_y, brush * 0.85); }
    } else if t < 20.2 {
        // Hover calmly watching the lava quench into dark basalt rock while turquoise river pools behind it!
        let u = smooth01((t - 17.8) / 2.4);
        orb_x = lerp(43.5, 40.5, u);
        orb_y = lerp(24.5, 18.0, u);
        held_amt = 0.0;
        held_kind = KIND_NONE;
    } else if t < 22.8 {
        let u = (t - 20.2) / 2.6;
        orb_x = 40.5 + 1.8 * sin(u * 5.0);
        orb_y = 18.0 + 1.1 * cos(u * 4.5);
        action_mode = 1;
        held_kind = KIND_WATER;
        scoop_at(orb_x, orb_y, brush);
    } else if t < 24.0 {
        let u = smooth01((t - 22.8) / 1.2);
        orb_x = lerp(40.5, 58.0, u);
        orb_y = lerp(18.0, 29.0, u);
    } else if t < 27.6 {
        let u = (t - 24.0) / 3.6;
        orb_x = 58.0 + 3.6 * sin(u * 4.0);
        orb_y = 29.0 + 2.0 * cos(u * 4.0);
        if held_amt > 0.01 { action_mode = 2; pour_at(orb_x, orb_y, brush); }
    } else {
        let u = smooth01((t - 27.6) / 2.4);
        orb_x = lerp(58.0, 34.0, u);
        orb_y = lerp(29.0, 28.0, u);
        held_amt = 0.0;
        held_kind = KIND_NONE;
    }
}

fn world_step(cool_on: bool, slump_on: bool) {
    if slump_on { sand_slump_pass(); }
    fluids_step(cool_on);
    tick += 1;
}

fn rebuild(cool_on: bool, slump_on: bool) {
    build_island();
    held_kind = KIND_NONE;
    held_amt = 0.0;
    action_mode = 0;
    user_mode = 0;
    orb_x = 34.0;
    orb_y = 28.0;
    tick = 0;
    for i in PRE {
        if slump_on && i % 2 == 0 { sand_slump_pass(); }
        fluids_step(cool_on);
    }
    tick = 0;
}

fn pick(sx: f64, sy: f64) -> f64, f64, bool {
    let cx = clamp(sx / 2.0, 2.0, 77.0);
    var z = 44.0;
    while z > -2.0 {
        let cy = (sy + z - P0) / PS;
        if cy < 0.0 { return 0.0, 0.0, false; }
        if cy <= 49.0 {
            let ix = clamp(cx, 0.0, 79.0) as i64;
            let iy = clamp(cy, 0.0, 49.0) as i64;
            let i = iy * GW + ix;
            let h = max(rock[i] + sand[i] + water[i] + lava[i], SEA_LEVEL);
            if z <= h * HS { return cx, clamp(cy, 2.0, 47.0), true; }
        }
        z -= 0.35;
    }
    return 0.0, 0.0, false;
}

fn surface_screen(gx: f64, gy: f64) -> f64, f64, f64 {
    let ix = clamp(gx, 0.0, 79.0) as i64;
    let iy = clamp(gy, 0.0, 49.0) as i64;
    let i = iy * GW + ix;
    let h = max(rock[i] + sand[i] + water[i] + lava[i], SEA_LEVEL);
    return gx * 2.0, P0 + gy * PS - h * HS, h;
}

fn upload() {
    for i in N {
        terrain_px[i * 4]     = (clamp(rock[i], 0.0, 1.0) * 255.0 + 0.5) as u8;
        terrain_px[i * 4 + 1] = (clamp(sand[i], 0.0, 1.0) * 255.0 + 0.5) as u8;
        terrain_px[i * 4 + 2] = (clamp(water[i] / WMAX, 0.0, 1.0) * 255.0 + 0.5) as u8;
        terrain_px[i * 4 + 3] = (clamp(lava[i] / LMAX, 0.0, 1.0) * 255.0 + 0.5) as u8;

        extra_px[i * 4]     = (clamp(veg[i], 0.0, 1.0) * 255.0 + 0.5) as u8;
        extra_px[i * 4 + 1] = (clamp(steam[i], 0.0, 1.0) * 255.0 + 0.5) as u8;
        extra_px[i * 4 + 2] = (clamp(cool_glow[i], 0.0, 1.0) * 255.0 + 0.5) as u8;
        extra_px[i * 4 + 3] = (clamp(wet[i], 0.0, 1.0) * 255.0 + 0.5) as u8;
    }
    gfx::update_texture(terrain_tex, terrain_px[..]);
    gfx::update_texture(extra_tex, extra_px[..]);
}

fn draw_village_totem(time: f64) {
    let hx = 56.0;
    let hy = 37.5;
    let sx, sy, h = surface_screen(hx, hy);
    if h < SEA_LEVEL + 0.015 { return; }

    ell(sx, sy + 0.3, 1.8, 0.65, "rgba(12,14,22,0.34)");
    rect(sx - 0.85, sy - 4.8, 1.7, 4.9, "#353342");
    rect(sx - 0.55, sy - 4.4, 0.5, 4.2, "#59556c");
    let pulse = 0.70 + 0.30 * sin(time * 3.8);
    additive(true);
    glow(sx, sy - 3.7, 2.8 * pulse, 90, 215, 255);
    additive(false);
    ell(sx, sy - 3.7, 0.42, 0.68, "#c2f6ff");

    for k in 2 {
        let off_x = if k == 0 { -3.5 } else { 3.3 };
        let off_y = if k == 0 { 1.1 } else { 0.8 };
        let ux, uy, uh = surface_screen(hx + off_x * 0.55, hy + off_y * 0.6);
        if uh > SEA_LEVEL + 0.01 {
            ell(ux, uy + 0.3, 1.85, 0.72, "rgba(16,14,22,0.34)");
            rect(ux - 1.3, uy - 1.5, 2.6, 1.6, "#664228");
            tri(ux - 2.0, uy - 1.2, ux + 2.0, uy - 1.2, ux, uy - 3.6, "#c49048");
            tri(ux - 1.4, uy - 1.2, ux + 0.35, uy - 1.2, ux, uy - 3.5, "#e2b464");
            rect(ux - 0.32, uy - 0.9, 0.64, 0.9, "#26170d");
        }
    }
}

fn draw_breath_orb(time: f64, brush: f64) {
    let gx, gy, gh = surface_screen(orb_x, orb_y);
    let hover_h = 12.0 + 1.1 * sin(time * 3.4) - (if action_mode != 0 { 1.8 } else { 0.0 });
    let ox = gx;
    let oy = gy - hover_h;

    var core_col = "#e4fbff";
    var mid_col = "#36b8e8";
    var dark_col = "#165c85";
    var rim_col = "#aef2ff";
    var r_g = 90.0;
    var g_g = 215.0;
    var b_g = 255.0;
    if held_kind == KIND_SAND {
        core_col = "#fff0b0"; mid_col = "#d4922a"; dark_col = "#7a4a12"; rim_col = "#ffe082";
        r_g = 255.0; g_g = 190.0; b_g = 68.0;
    } else if held_kind == KIND_WATER {
        core_col = "#d8ffff"; mid_col = "#1aa8dc"; dark_col = "#0c4e82"; rim_col = "#8ef6ff";
        r_g = 48.0; g_g = 215.0; b_g = 255.0;
    } else if held_kind == KIND_LAVA {
        core_col = "#fff59e"; mid_col = "#f2480c"; dark_col = "#6e1606"; rim_col = "#ff9d3b";
        r_g = 255.0; g_g = 95.0; b_g = 22.0;
    }

    let rx = brush * 2.0;
    let ry = brush * 1.08;
    save();
    translate(gx, gy);
    scale(1.0, ry / max(rx, 0.1));
    ring_w(0.0, 0.0, rx, rim_col, 0.60, 2.2, 1.3);
    ring_w(0.0, 0.0, rx * 0.50, "rgba(255,255,255,0.42)", 0.40);
    restore();

    let beam_w = if action_mode != 0 { 1.15 } else { 0.45 };
    additive(true);
    line_w(gx, gy, ox, oy, mid_col, beam_w);
    line_w(gx, gy, ox, oy, "rgba(255,255,255,0.75)", beam_w * 0.32);

    if action_mode != 0 {
        let dir = if action_mode == 1 { -1.0 } else { 1.0 };
        for p in 11 {
            let phase = (time * 2.7 * dir + p * 0.091 + 100.0) % 1.0;
            let spread = 0.8 + phase * 1.9;
            let px_p = lerp(ox, gx, phase) + sin(phase * 13.0 + p * 1.9 + time * 6.5) * spread;
            let py_p = lerp(oy, gy, phase);
            let pr = 0.45 + 0.50 * sin(phase * PI);
            ell(px_p, py_p, pr, pr, core_col);
        }
    }

    let orb_r = 2.4 + held_amt * 3.4;
    glow(ox, oy, orb_r * 2.1, r_g, g_g, b_g);
    additive(false);

    ell(ox, oy, orb_r + 0.42, orb_r + 0.42, "rgba(12,18,30,0.42)");
    ell(ox, oy, orb_r, orb_r, dark_col);
    ell(ox - orb_r * 0.08, oy - orb_r * 0.08, orb_r * 0.88, orb_r * 0.88, mid_col);

    for k in 5 {
        let ang = time * 4.0 + k * 1.2566;
        let sx_b = ox + cos(ang) * orb_r * 0.36;
        let sy_b = oy + sin(ang) * orb_r * 0.24;
        let br = orb_r * (0.26 + 0.10 * sin(ang * 2.0));
        ell(sx_b, sy_b, br, br * 0.65, core_col);
    }

    ring_w(ox, oy, orb_r + 0.55, rim_col, 0.50);
    ell(ox - orb_r * 0.35, oy - orb_r * 0.36, orb_r * 0.28, orb_r * 0.19, "rgba(255,255,255,0.84)");
}

fn draw_breath_hud(hover: bool) {
    let bx = 4.0;
    let by = 81.5;
    let bw = 44.0;
    let bh = 13.0;

    round_rect(bx, by, bw, bh, 2.2, "rgba(8,14,26,0.78)");
    ring_w(bx + 5.6, by + 6.5, 3.1, "rgba(255,255,255,0.22)", 0.45);

    var dot_col = "#56d0ff";
    if held_kind == KIND_SAND { dot_col = "#ebb03e"; }
    else if held_kind == KIND_WATER { dot_col = "#24c8f8"; }
    else if held_kind == KIND_LAVA { dot_col = "#ff5c1a"; }

    let r = 1.0 + held_amt * 2.0;
    ell(bx + 5.6, by + 6.5, r, r, dot_col);
    ell(bx + 4.9, by + 5.8, r * 0.35, r * 0.35, "#ffffff");

    if action_mode == 1 && held_kind != KIND_NONE {
        if held_kind == KIND_SAND { label("SCOOP SAND", bx + 11.0, by + 2.2, "#ffe28a", 3.2); }
        else if held_kind == KIND_LAVA { label("SCOOP LAVA", bx + 11.0, by + 2.2, "#ff9955", 3.2); }
        else { label("SCOOP WATER", bx + 11.0, by + 2.2, "#7aefff", 3.2); }
    } else if action_mode == 2 && held_kind != KIND_NONE {
        if held_kind == KIND_SAND { label("POUR SAND", bx + 11.0, by + 2.2, "#ffe28a", 3.2); }
        else if held_kind == KIND_LAVA { label("POUR LAVA", bx + 11.0, by + 2.2, "#ff9955", 3.2); }
        else { label("POUR WATER", bx + 11.0, by + 2.2, "#7aefff", 3.2); }
    } else if held_amt > 0.04 && held_kind != KIND_NONE {
        if held_kind == KIND_SAND { label("HOLD SAND", bx + 11.0, by + 2.2, "#ffe28a", 3.2); }
        else if held_kind == KIND_LAVA { label("HOLD LAVA", bx + 11.0, by + 2.2, "#ff9955", 3.2); }
        else { label("HOLD WATER", bx + 11.0, by + 2.2, "#7aefff", 3.2); }
    } else {
        label(if hover { "HOLD: SCOOP" } else { "BREATH ORB" }, bx + 11.0, by + 2.2, "#c8dcff", 3.2);
    }

    round_rect(bx + 11.0, by + 7.8, 29.5, 2.7, 1.1, "rgba(255,255,255,0.14)");
    if held_amt > 0.01 {
        round_rect(bx + 11.0, by + 7.8, 29.5 * clamp(held_amt, 0.0, 1.0), 2.7, 1.1, dot_col);
    }
}

export "terrain-breath" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }

    let cool_on = toggle("cool");
    let slump_on = toggle("slump");
    let brush = number_control("brush", 4.0);

    if !ready {
        effect = screen_shader(ISLAND_FS);
        terrain_tex = gfx::texture2d(80, 50);
        extra_tex = gfx::texture2d(80, 50);
        linear_sampler = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        rebuild(cool_on, slump_on);
        last_cool = cool_on;
        last_slump = slump_on;
        ready = true;
    }

    let target = time % LOOP;
    let rules_changed = (cool_on != last_cool) || (slump_on != last_slump);
    if target < tick * STEP - 0.08 || (rules_changed && dt == 0.0) {
        rebuild(cool_on, slump_on);
    }
    last_cool = cool_on;
    last_slump = slump_on;

    let down = pointer_down();
    let scoop_key = pad_jump();
    let pour_key = pad_action();
    if hover && down && !was_down {
        user_mode = if held_amt > 0.10 { 1 } else { 0 };
    }
    if !hover {
        was_down = false;
    } else {
        was_down = down;
    }

    // Track cursor cleanly whenever hovering — autopilot NEVER fights the mouse!
    if hover {
        let cx, cy, ok = pick(px, py);
        if ok {
            let follow = if dt > 0.0 { clamp(dt * 15.0, 0.20, 0.85) } else { 1.0 };
            orb_x += (cx - orb_x) * follow;
            orb_y += (cy - orb_y) * follow;
        }
    }

    // Fixed 30Hz simulation ticks for BOTH autopilot AND player scooping/pouring (frame-rate independent!)
    let behind = floor((target - tick * STEP) / STEP) as i64;
    let cap = if dt == 0.0 { 950 } else { 4 };
    for n in min(max(behind, 0), cap) {
        if hover {
            action_mode = 0;
            if scoop_key || (down && user_mode == 0) {
                action_mode = 1;
                scoop_at(orb_x, orb_y, brush);
                if held_amt >= 0.96 { user_mode = 1; }
            } else if pour_key || (down && user_mode == 1) {
                action_mode = 2;
                pour_at(orb_x, orb_y, brush);
                if held_amt <= 0.01 { user_mode = 0; }
            }
        } else {
            autopilot_step(tick * STEP, brush);
        }
        world_step(cool_on, slump_on);
    }

    upload();

    gfx::begin_screen(float4 { 0.05, 0.14, 0.28, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, terrain_tex, linear_sampler);
    gfx::bind_texture(gfx::FRAGMENT, 1, extra_tex, linear_sampler);
    gfx::uniforms(gfx::FRAGMENT, 0, BreathUniforms {
        float4 {
            time as f32,
            if cool_on { 1.0 } else { 0.0 },
            if slump_on { 1.0 } else { 0.0 },
            held_kind as f32,
        },
        float4 {
            (orb_x / 80.0) as f32,
            (orb_y / 50.0) as f32,
            held_amt as f32,
            action_mode as f32,
        },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    draw_village_totem(time);
    draw_breath_orb(time, brush);
    draw_breath_hud(hover);
}
