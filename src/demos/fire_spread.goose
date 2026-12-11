namespace fire_spread_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Far Cry 2 cellular fire propagation rendered in crisp 960x600 HD:
// Each grid cell simulates fuel, heat diffusion, wind bias, sparks, wetness, and ash/embers.
// The simulation state and terrain masks upload to GPU textures (LINEAR) and render as a
// golden wind-swept African savanna with acacia trees, wooden outposts, pond, animated flames & smoke.

let W = 160;
let H = 100;
let N = 16000;
let STEP = 1.0 / 30.0;
let LOOP = 34.0;

let GRASS = 0;
let TALL = 1;
let BARE = 2;
let WATER = 3;
let TREE = 4;
let ROOF = 5;

let UNBURNT = 0;
let BURNING = 1;
let ASH = 2;

var kind: u8[16000] = [0; 16000];
var fuel: u8[16000] = [0; 16000];
var state: u8[16000] = [0; 16000];
var age: u8[16000] = [0; 16000];   // steps since the cell burned out, so embers can fade
var heat: f64[16000] = [0.0; 16000];
var map_rgba: u8[64000] = [0; 64000];
var sim_rgba: u8[64000] = [0; 64000];

var seed = 1;
var ticks = 0;
var last_time = -1.0;
var built_break = false;
var burning_now = 0;
var map_dirty = true;

let FIRE_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_cfg;     // time, wind (-1..1), wet (0/1), hover (0/1)
        vec4 u_ptr;     // px (0..160), py (0..100), 0, 0
    };
    layout(set = 2, binding = 0) uniform sampler2D u_map; // R=water, G=bare/dirt, B=acacia tree, A=outpost roof
    layout(set = 2, binding = 1) uniform sampler2D u_sim; // R=burning, G=preheat, B=char/ash, A=ember glow

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }

    float noise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
                   mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
    }

    float fbm(vec2 p) {
        float v = 0.0;
        float a = 0.5;
        for (int i = 0; i < 4; i++) {
            v += a * noise(p);
            p = p * 2.05 + vec2(13.7, 7.3);
            a *= 0.5;
        }
        return v;
    }

    void main() {
        float t = u_cfg.x;
        float wind = u_cfg.y;
        bool wet = u_cfg.z > 0.5;
        bool is_hover = u_cfg.w > 0.5;

        vec2 p = uv * vec2(160.0, 100.0);
        vec4 m_here = texture(u_map, uv);
        vec4 s_here = texture(u_sim, uv);

        float water_m = smoothstep(0.35, 0.65, m_here.r);
        float bare_m  = smoothstep(0.35, 0.65, m_here.g);
        float tree_m  = smoothstep(0.32, 0.68, m_here.b);
        float roof_m  = smoothstep(0.40, 0.60, m_here.a);

        // Tall dry golden savanna grass patches matching the simulation formula
        float tall_n = sin(p.x * 0.09 + 1.3) + sin(p.y * 0.13 + p.x * 0.05) + sin((p.x + p.y) * 0.04);
        float tall_m = smoothstep(0.85, 1.35, tall_n);

        // 1. Wind-swept African savanna grass base
        float sway = sin(p.x * 0.25 - t * (3.2 + abs(wind) * 4.5) * sign(wind + 0.001) + p.y * 0.14) * (0.45 + 0.85 * abs(wind));
        vec2 gp = vec2(p.x * 1.4 + sway * 0.9, p.y * 2.4);
        float blade = noise(gp * 1.6) * 0.6 + noise(gp * 3.8 + vec2(4.0, 9.0)) * 0.4;
        float macro = fbm(p * 0.075);

        // Warm sun-baked golden African grass palette (Far Cry 2 savanna)
        vec3 short_dark = vec3(0.42, 0.44, 0.19);
        vec3 short_lit  = vec3(0.64, 0.58, 0.24);
        vec3 tall_dark  = vec3(0.62, 0.50, 0.19);
        vec3 tall_gold  = vec3(0.88, 0.72, 0.30);

        vec3 grass_col = mix(short_dark, short_lit, clamp(blade * 0.75 + macro * 0.45, 0.0, 1.0));
        vec3 dry_col   = mix(tall_dark, tall_gold, clamp(blade * 0.85 + macro * 0.35, 0.0, 1.0));
        // Sun-catching golden wind waves rolling across tall savanna grass
        float wind_wave = 0.5 + 0.5 * sin(p.x * 0.15 - t * (2.6 + abs(wind) * 3.5) * (wind >= 0.0 ? 1.0 : -1.0) + macro * 5.0);
        dry_col += vec3(0.11, 0.08, 0.02) * wind_wave * tall_m;
        vec3 terrain = mix(grass_col, dry_col, tall_m);

        // 2. Ploughed red African laterite earth (firebreak & rocky outcrops)
        float furrow = 0.5 + 0.5 * sin(p.y * 2.8 + noise(p * 0.35) * 2.0);
        float dirt_grain = fbm(p * 0.45);
        vec3 dirt_col = mix(vec3(0.44, 0.25, 0.15), vec3(0.64, 0.39, 0.24), dirt_grain * 0.7 + furrow * 0.3);
        // Subtle scattered savanna pebbles along bare earth
        float pebble = smoothstep(0.84, 0.92, noise(p * 1.9));
        dirt_col = mix(dirt_col, vec3(0.72, 0.64, 0.54), pebble * 0.45);
        terrain = mix(terrain, dirt_col, bare_m);

        // 3. Savanna watering hole / pond with muddy shore & sky reflections
        float shore_ring = smoothstep(0.08, 0.36, m_here.r) * (1.0 - water_m);
        terrain = mix(terrain, vec3(0.36, 0.26, 0.17), shore_ring * 0.85);
        if (water_m > 0.01) {
            float rip1 = sin(p.x * 1.1 + p.y * 0.6 + t * 2.2 + noise(p * 0.35) * 4.5);
            float rip2 = sin(p.x * 0.7 - p.y * 1.3 - t * 1.7 + noise(p * 0.5 + 9.0) * 3.5);
            float shallow = 1.0 - smoothstep(0.55, 0.96, m_here.r);
            vec3 deep_w = vec3(0.10, 0.31, 0.44);
            vec3 edge_w = vec3(0.24, 0.50, 0.52);
            vec3 water_col = mix(deep_w, edge_w, shallow);
            // Warm African sky specular glints on ripples
            float glint = smoothstep(0.72, 0.98, (rip1 + rip2) * 0.5);
            water_col += vec3(0.45, 0.46, 0.38) * glint * (wet ? 0.45 : 0.75);
            terrain = mix(terrain, water_col, water_m);
        }

        // 4. Cast shadows from acacia tree canopies & wooden outpost shacks onto ground
        vec2 sh_uv = clamp(uv - vec2(0.014, 0.018), vec2(0.0), vec2(1.0));
        vec4 m_sh = texture(u_map, sh_uv);
        float cast_sh = max(smoothstep(0.35, 0.75, m_sh.b) * 0.42, smoothstep(0.4, 0.6, m_sh.a) * 0.48);
        terrain *= 1.0 - cast_sh * (1.0 - max(tree_m, roof_m)) * (1.0 - s_here.b * 0.5);

        // 5. Dry African Acacia tree canopies (layered flat-topped foliage + sunlit crown)
        if (tree_m > 0.01) {
            vec2 tp = p + vec2(sway * 0.35, 0.0);
            float leaf_n = fbm(tp * 0.75);
            float crown_lit = smoothstep(0.32, 0.88, m_here.b);
            vec3 aca_dark = vec3(0.13, 0.22, 0.10);
            vec3 aca_mid  = vec3(0.25, 0.36, 0.14);
            vec3 aca_sun  = vec3(0.42, 0.48, 0.19);
            vec3 tree_col = mix(aca_dark, aca_mid, leaf_n);
            tree_col = mix(tree_col, aca_sun, smoothstep(0.48, 0.82, leaf_n + crown_lit * 0.35));
            // Subtle sunlit edge from top-left
            float tl_edge = clamp(m_here.b - texture(u_map, clamp(uv + vec2(0.008, 0.010), 0.0, 1.0)).b, 0.0, 1.0);
            tree_col += vec3(0.14, 0.14, 0.05) * tl_edge;
            terrain = mix(terrain, tree_col, tree_m);
        }

        // 6. Weathered wooden & rusty corrugated tin outpost shacks
        if (roof_m > 0.01) {
            float plank = fract(p.y * 0.65);
            float seam = 1.0 - smoothstep(0.08, 0.16, plank);
            float rust = fbm(p * 0.42 + vec2(7.0, 2.0));
            // Main roof ridge line (y=29 for main shack, y=78 for watch shed)
            float ridge = min(abs(p.y - 29.0), abs(p.y - 78.0));
            float slope_shade = p.y < 29.0 || (p.y > 60.0 && p.y < 78.0) ? 1.12 : 0.82;
            vec3 wood_base = mix(vec3(0.46, 0.27, 0.18), vec3(0.58, 0.30, 0.17), rust);
            // Corrugated weathered tin patch
            float tin = smoothstep(0.55, 0.72, noise(p * 0.22));
            wood_base = mix(wood_base, vec3(0.42, 0.40, 0.38), tin * 0.5);
            wood_base *= slope_shade * (1.0 - 0.35 * seam);
            // Wooden ridge beam
            wood_base = mix(wood_base, vec3(0.28, 0.17, 0.11), 1.0 - smoothstep(0.4, 0.9, ridge));
            terrain = mix(terrain, wood_base, roof_m);
        }

        // Wet rain-soaked savanna darkening & cool overcast ambiance
        if (wet) {
            terrain = mix(terrain * vec3(0.68, 0.76, 0.84) + vec3(0.02, 0.03, 0.06), terrain, water_m * 0.6);
        }

        // 7. Charred blackened ash & crackling glowing embers
        float char_m = clamp(s_here.b, 0.0, 1.0);
        float ember_age = clamp(s_here.a, 0.0, 1.0);
        if (char_m > 0.01) {
            float ash_n = fbm(p * 0.65);
            vec3 soot = mix(vec3(0.06, 0.055, 0.055), vec3(0.16, 0.14, 0.13), ash_n);
            // Skeletal charred branches remain faintly visible where acacia trees burned
            if (tree_m > 0.2) {
                float twig = smoothstep(0.56, 0.72, noise(p * 1.4));
                soot = mix(soot, vec3(0.04, 0.035, 0.035), twig * 0.6);
            }
            // Glowing ember veins & pulsing hot coals inside freshly scorched ash
            float coal_n = noise(p * 1.65 + vec2(0.0, t * 0.25));
            float spark_n = noise(p * 3.6 - vec2(t * 1.5 * wind, t * 1.2));
            float pulse = 0.7 + 0.3 * sin(t * 7.5 + ash_n * 18.0);
            float embers = smoothstep(0.56, 0.86, coal_n) * ember_age * pulse;
            float hot_flecks = smoothstep(0.80, 0.96, spark_n) * ember_age;
            vec3 ember_col = vec3(1.15, 0.28, 0.04) * embers * 1.1 + vec3(1.4, 0.78, 0.18) * hot_flecks * 0.9;
            terrain = mix(terrain, soot + ember_col, smoothstep(0.05, 0.85, char_m));
        }

        // 8. Warm flickering firelight cast onto surrounding unburnt savanna & pre-ignition glow
        vec2 fire_glow_rad = vec2(0.025, 0.035);
        float nearby_fire = 0.0;
        nearby_fire += texture(u_sim, clamp(uv + vec2( fire_glow_rad.x, 0.0), 0.0, 1.0)).r;
        nearby_fire += texture(u_sim, clamp(uv + vec2(-fire_glow_rad.x, 0.0), 0.0, 1.0)).r;
        nearby_fire += texture(u_sim, clamp(uv + vec2(0.0,  fire_glow_rad.y), 0.0, 1.0)).r;
        nearby_fire += texture(u_sim, clamp(uv + vec2(0.0, -fire_glow_rad.y), 0.0, 1.0)).r;
        nearby_fire *= 0.25;

        float flick = 0.88 + 0.12 * sin(t * 19.0 + p.x * 0.4) * cos(t * 13.0 + p.y * 0.3);
        float preheat = clamp(s_here.g, 0.0, 1.0);
        terrain += vec3(1.0, 0.42, 0.08) * (nearby_fire * 0.42 + smoothstep(0.20, 0.95, preheat) * 0.55) * flick * (1.0 - water_m);

        // 9. Drifting dark billowing wildfire smoke plumes pushed downwind
        float smoke_acc = 0.0;
        vec2 wind_dir = vec2(wind * 0.032, -0.024);
        for (int k = 1; k <= 5; k++) {
            float kf = float(k) / 5.0;
            vec2 sample_uv = clamp(uv - wind_dir * (kf * 3.8), vec2(0.0), vec2(1.0));
            float src_fire = texture(u_sim, sample_uv).r;
            float sn = fbm(p * (0.14 - kf * 0.04) - vec2(wind * t * 5.2, -t * 3.8) + float(k) * 5.3);
            smoke_acc += src_fire * smoothstep(0.32, 0.78, sn) * (1.0 - kf * 0.45) * 0.38;
        }
        float smoke_m = clamp(smoke_acc, 0.0, 0.78);
        vec3 smoke_col = mix(vec3(0.09, 0.085, 0.09), vec3(0.24, 0.21, 0.19), fbm(p * 0.18 - vec2(wind * t * 4.0, -t * 2.5)));
        // Under-lighting on smoke bellies from flames below
        smoke_col += vec3(0.45, 0.16, 0.03) * nearby_fire * 0.6;
        vec3 col = mix(terrain, smoke_col, smoke_m);

        // 10. Blazing multi-layered animated flame fronts leaning in the wind
        vec2 flame_off1 = vec2(-wind * 0.011, 0.014);
        vec2 flame_off2 = vec2(-wind * 0.021, 0.026);
        float burn_base = s_here.r;
        float burn_mid  = texture(u_sim, clamp(uv + flame_off1, 0.0, 1.0)).r;
        float burn_tip  = texture(u_sim, clamp(uv + flame_off2, 0.0, 1.0)).r;

        // Turbulent licking fire tongues scrolling upward & downwind
        vec2 fp = p * vec2(0.36, 0.28) - vec2(wind * t * 8.5, -t * 10.5);
        float f_turb1 = fbm(fp);
        float f_turb2 = fbm(fp * 2.1 + vec2(3.1, -t * 6.0));
        float tongue = f_turb1 * 0.65 + f_turb2 * 0.35;

        float fire_field = max(burn_base * 1.15, max(burn_mid * (0.55 + 0.75 * tongue), burn_tip * smoothstep(0.42, 0.85, tongue) * 0.95));
        float flame_intensity = clamp(fire_field * (0.75 + 0.55 * tongue) - 0.14, 0.0, 1.4);

        if (flame_intensity > 0.01) {
            // Physically rich fire color ramp: deep crimson -> blazing orange -> golden yellow -> white-hot core
            vec3 c_red    = vec3(0.88, 0.14, 0.02);
            vec3 c_orange = vec3(1.00, 0.48, 0.06);
            vec3 c_yellow = vec3(1.00, 0.88, 0.28);
            vec3 c_white  = vec3(1.00, 0.99, 0.86);
            vec3 fcol = flame_intensity < 0.35 ? mix(c_red, c_orange, flame_intensity / 0.35)
                      : (flame_intensity < 0.75 ? mix(c_orange, c_yellow, (flame_intensity - 0.35) / 0.40)
                                                : mix(c_yellow, c_white, clamp((flame_intensity - 0.75) / 0.50, 0.0, 1.0)));
            float fa = smoothstep(0.02, 0.30, flame_intensity);
            col = mix(col, fcol, fa);
            // Additive bright ember spark core
            col += vec3(0.35, 0.16, 0.02) * smoothstep(0.55, 1.2, flame_intensity);
        }

        // Subtle glowing match ember around pointer when lighting the savanna
        if (is_hover) {
            float md = length(p - u_ptr.xy);
            float match_glow = exp(-md * 0.45);
            col += vec3(1.0, 0.65, 0.18) * match_glow * 0.75;
            col = mix(col, vec3(1.0, 0.96, 0.75), 1.0 - smoothstep(0.6, 1.3, md));
        }

        // Subtle warm sunlit Far Cry 2 atmospheric grading & edge vignette
        vec2 vig = (uv - 0.5) * vec2(1.12, 1.0);
        col *= 1.0 - dot(vig, vig) * 0.24;
        col = clamp(col, 0.0, 1.0);

        color = vec4(col, 1.0);
    }
    """);

struct Numbers {
    u_cfg: float4,
    u_ptr: float4,
}

var effect = gfx::Pipeline { 0 };
var map_tex = gfx::Texture { 0 };
var sim_tex = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

// A fixed random number for a cell, so the simulation is reproducible.
fn hash(x: i64, y: i64) -> f64 {
    let h = (x * 374761393 + y * 668265263 + 1274126177) % 1000003;
    return (((h * h) % 1009) as f64) / 1009.0;
}

fn set_kind(x: i64, y: i64, k: i64) {
    if x < 0 || y < 0 || x >= W || y >= H { return; }
    kind[y * W + x] = k as u8;
}

fn disc(cx: i64, cy: i64, r: f64, k: i64) {
    let reach = r as i64 + 1;
    for y in cy - reach..cy + reach + 1 {
        for x in cx - reach..cx + reach + 1 {
            let dx = (x - cx) as f64;
            let dy = (y - cy) as f64;
            if dx * dx + dy * dy <= r * r { set_kind(x, y, k); }
        }
    }
}

fn build_map(firebreak: bool) {
    seed = 31;
    for i in N {
        let x = i % W;
        let y = i / W;
        // Patches of tall, dry savanna grass.
        let n = sin(x * 0.09 + 1.3) + sin(y * 0.13 + x * 0.05) + sin((x + y) * 0.04);
        let k = if n > 1.15 { TALL } else { GRASS };
        kind[i] = k as u8;
        state[i] = UNBURNT as u8;
        age[i] = 0;
        heat[i] = 0.0;
    }
    // A watering-hole pond, rocky bare patches, acacia trees, and weathered wooden outpost shacks.
    disc(128, 72, 13.0, WATER);
    for y in 62..82 {
        for x in 112..146 {
            if kind[y * W + x] == WATER && ((x - 128) * (x - 128) / 2 + (y - 72) * (y - 72)) > 150 {
                kind[y * W + x] = GRASS as u8;
            }
        }
    }
    disc(40, 22, 3.0, BARE);
    disc(60, 78, 2.5, BARE);
    let trees = [[34, 70], [48, 40], [66, 30], [96, 20], [104, 60], [92, 84], [142, 34], [150, 52], [20, 88], [58, 58], [120, 12]];
    for t in trees {
        disc(t[0], t[1], 4.8, TREE);
        disc(t[0] + 2, t[1] - 1, 3.2, TREE);
    }
    // Main wooden outpost shack & smaller savanna watch lean-to
    for y in 24..34 { for x in 108..124 { set_kind(x, y, ROOF); } }
    for y in 74..82 { for x in 46..56 { set_kind(x, y, ROOF); } }
    // The firebreak: a strip of ploughed red earth right across the field.
    if firebreak {
        for y in 0..H { for x in 80..88 { set_kind(x, y, BARE); } }
    }
    for i in N {
        let k = kind[i];
        let burnable = k == GRASS || k == TALL || k == TREE || k == ROOF;
        fuel[i] = (if burnable { 255 } else { 0 }) as u8;
        map_rgba[i * 4]     = if k == WATER { 255 } else { 0 };
        map_rgba[i * 4 + 1] = if k == BARE  { 255 } else { 0 };
        map_rgba[i * 4 + 2] = if k == TREE  { 255 } else { 0 };
        map_rgba[i * 4 + 3] = if k == ROOF  { 255 } else { 0 };
    }
    ticks = 0;
    burning_now = 0;
    map_dirty = true;
}

// How fast each kind burns, and how easily it catches.
fn burn_rate(k: i64) -> i64 {
    if k == TALL { return 7; }
    if k == TREE { return 3; }
    if k == ROOF { return 2; }
    return 9;
}

fn catch_level(k: i64) -> f64 {
    if k == TALL { return 0.8; }
    if k == TREE { return 1.5; }
    if k == ROOF { return 1.9; }
    return 1.0;
}

fn ignite(i: i64) {
    if state[i] == UNBURNT && fuel[i] > 0 {
        state[i] = BURNING as u8;
        heat[i] = 0.0;
    }
}

// One step of the fire.
fn fire_step() {
    let wind = number_control("wind", 0.6);
    let wet = toggle("wet");
    let wetness = if wet { 1.6 } else { 1.0 };
    // Every burning cell warms its neighbours up to three cells away.
    var burning = 0;
    for i in N {
        if state[i] != BURNING { continue; }
        burning = burning + 1;
        let x = i % W;
        let y = i / W;
        let power = if kind[i] == TREE { 0.04 } else if kind[i] == ROOF { 0.045 } else { 0.027 };
        for dy in -3..4 {
            for dx in -3..4 {
                if dx == 0 && dy == 0 { continue; }
                if dx * dx + dy * dy > 10 { continue; }
                let nx = x + dx;
                let ny = y + dy;
                if nx < 0 || ny < 0 || nx >= W || ny >= H { continue; }
                let n = ny * W + nx;
                if state[n] != UNBURNT || fuel[n] == 0 { continue; }
                let d2 = (dx * dx + dy * dy) as f64;
                // Closer cells get more. The wind adds heat downwind and takes it away upwind.
                let along = dx / sqrt(d2);
                let push = clamp(1.0 + 2.4 * wind * along, 0.1, 3.4);
                heat[n] = heat[n] + power * push / (d2 * 0.55 + 0.45);
            }
        }
        // Strong wind carries sparks a long way, sometimes over the firebreak.
        if rnd() < 0.0012 + 0.006 * wind * wind {
            let reach = 3.0 + 12.0 * abs(wind) * rnd();
            let sx = x + (if wind < 0 { -reach } else { reach }) as i64;
            let sy = y + ((rnd() - 0.5) * 5.0) as i64;
            if sx >= 0 && sy >= 0 && sx < W && sy < H { heat[sy * W + sx] = heat[sy * W + sx] + 0.9; }
        }
    }
    burning_now = burning;
    for i in N {
        if state[i] == UNBURNT {
            if fuel[i] > 0 {
                let need = catch_level(kind[i]) * wetness * (0.75 + 0.5 * hash(i % W, i / W));
                if heat[i] > need { ignite(i); }
                heat[i] = heat[i] * 0.93;
            }
        } else if state[i] == BURNING {
            let left = fuel[i] as i64 - burn_rate(kind[i]);
            if left <= 0 {
                fuel[i] = 0;
                state[i] = ASH as u8;
                age[i] = 0;
            } else {
                fuel[i] = left as u8;
            }
        } else if age[i] < 250 {
            age[i] = age[i] + 1;
        }
    }
}

// The autopilot's spark: a small patch lights on the left of the field.
fn lightning() {
    for dy in -1..2 {
        for dx in -1..2 { ignite((52 + dy) * W + 22 + dx); }
    }
}

fn advance(time: f64, firebreak: bool) {
    let t = time % LOOP;
    if t != last_time {
        if last_time < 0.0 || t < last_time || t - last_time > 0.5 || firebreak != built_break {
            build_map(firebreak);
            built_break = firebreak;
        }
        let target = floor(t / STEP) as i64;
        while ticks < target {
            if ticks == 24 { lightning(); }
            fire_step();
            ticks = ticks + 1;
        }
        last_time = t;
    }
}

fn pack_sim() {
    for i in N {
        let s = state[i];
        let f = fuel[i] as f64 / 255.0;
        var burn = 0.0;
        var pre = 0.0;
        var ch = 0.0;
        var emb = 0.0;
        if s == UNBURNT {
            pre = clamp(heat[i], 0.0, 1.0);
        } else if s == BURNING {
            burn = clamp(0.35 + 0.65 * f, 0.0, 1.0);
            ch = clamp(1.0 - f, 0.0, 1.0);
            emb = 1.0;
        } else {
            ch = 1.0;
            emb = clamp(1.0 - (age[i] as f64) / 85.0, 0.0, 1.0);
        }
        sim_rgba[i * 4]     = (burn * 255.0) as u8;
        sim_rgba[i * 4 + 1] = (pre  * 255.0) as u8;
        sim_rgba[i * 4 + 2] = (ch   * 255.0) as u8;
        sim_rgba[i * 4 + 3] = (emb  * 255.0) as u8;
    }
}

export "fire-spread" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let firebreak = toggle("break");
    let wind = number_control("wind", 0.6);
    let wet = toggle("wet");

    advance(time, firebreak);
    // The pointer is a match.
    if hover {
        let cx = floor(px) as i64;
        let cy = floor(py) as i64;
        for dy in -1..2 {
            for dx in -1..2 {
                if cx + dx >= 0 && cy + dy >= 0 && cx + dx < W && cy + dy < H {
                    ignite((cy + dy) * W + cx + dx);
                }
            }
        }
    }

    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(FIRE_FS);
        map_tex = gfx::texture2d(W, H);
        sim_tex = gfx::texture2d(W, H);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
        map_dirty = true;
    }
    if map_dirty {
        gfx::update_texture(map_tex, map_rgba[..]);
        map_dirty = false;
    }
    pack_sim();
    gfx::update_texture(sim_tex, sim_rgba[..]);

    let nums = Numbers {
        float4 { time as f32, wind as f32, if wet { 1.0 } else { 0.0 }, if hover { 1.0 } else { 0.0 } },
        float4 { px as f32, py as f32, 0.0, 0.0 },
    };

    gfx::begin_screen(float4 { 0.15, 0.12, 0.06, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, map_tex, linear);
    gfx::bind_texture(gfx::FRAGMENT, 1, sim_tex, linear);
    gfx::uniforms(gfx::FRAGMENT, 0, nums);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    // Crisp wind ribbons drifting across the savanna (speed & direction match slider)
    for k in 14 {
        let seedy = (k * 37 % 96 + 2) as f64;
        let speed = 38.0 + 28.0 * hash(k, 3);
        var wx = (time * speed * wind + k * 53) % 200.0 - 20.0;
        if wind < 0 { wx = 180.0 - ((time * speed * -wind + k * 53) % 200.0); }
        let span = wind * 14.0;
        if abs(span) > 0.6 {
            opacity(0.26);
            line_w(wx, seedy, wx + span, seedy, "#fff8dc", 0.45);
        }
    }
    opacity(1.0);

    // Slanted savanna rain streaks when Wet ground is toggled ON
    if wet {
        for k in 52 {
            let rx = (hash(k, 7) * 160.0 + time * (10.0 + wind * 28.0) + 320.0) % 160.0;
            let ry = (hash(k, 9) * 100.0 + time * 135.0) % 100.0;
            opacity(0.45);
            line_w(rx, ry, rx + wind * 2.2 - 0.8, ry + 4.2, "#c8e0ff", 0.35);
        }
        opacity(1.0);
    }
}
