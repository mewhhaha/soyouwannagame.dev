namespace fire_spread_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;
// Fire moves through a grid of fuel. The rendered field follows that same grid.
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
let TREES = [[34, 70], [48, 40], [66, 30], [96, 20], [104, 60], [92, 84], [142, 34], [150, 52], [20, 88], [58, 58], [120, 12]];
var seed = 1;
var ticks = 0;
var last_time = -1.0;
var built_break = false;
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
    for t in TREES {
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
    }
    ticks = 0;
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
    for i in N {
        if state[i] != BURNING { continue; }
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
    if t != last_time || firebreak != built_break {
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

// The picture is drawn from the same grid, handed to the shader as two small pictures. The floor is
// the screen: a cell is one unit wide, or a tenth of a metre.
let FIELD = embed_shader("frag", sculpt::HEAD, """
    layout(set = 2, binding = 0) uniform sampler2D u_cells;   // burning now, burned away, heat, age of the ash
    layout(set = 2, binding = 1) uniform sampler2D u_ground;  // tall grass, bare earth, water
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_state;      // time, wind, wet, pointer is here
        vec4 u_match;      // x and z of the match
        vec4 u_burning;    // the corners of the patch that holds every burning cell
        vec4 u_tree[11];   // x, z, 0 fine to 1 burned down, burning now
        vec4 u_hut[2];     // the same for the huts
    };
    const vec3 EYE = vec3(0.0, 13.0, -9.0);
    const vec3 SUN = vec3(0.62, 0.50, 0.60);
    """, sculpt::TOOLS, """
    vec2 cell(vec2 p) { return vec2(p.x / 16.0 + 0.5, 0.5 - p.y / 10.0); }
    vec4 fire_at(vec2 p) { return textureLod(u_cells, cell(p), 0.0); }
    vec4 land_at(vec2 p) { return textureLod(u_ground, cell(p), 0.0); }

    // 1 ground, 2 leaves, 3 bark, 4 thatch, 5 mud wall, 6 timber, 7 charred, 8 stone.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(1e5, 1.0);
        if (p.y > 0.75) hit.x = p.y - 0.45;
        else {
        vec4 l = land_at(p.xz), f = fire_at(p.xz);
        // The grass is a rug of blades: a height that changes quickly from place to place.
        float tall = mix(0.10, 0.30, l.r) * (1.0 - l.g) * (1.0 - l.b) * (1.0 - f.g * 0.93), sway = u_state.y * 0.14 * sin(p.x * 1.4 - u_state.x * 3.0 + p.z * 0.6);
        vec2 q2 = p.xz + vec2((sway + u_state.y * 0.25) * p.y * 2.0, 0.0);
        float blades = tall > 0.02 ? vnoise(q2 * 15.0) * 0.65 + vnoise(q2 * 31.0) * 0.35 : 0.0;
        near(hit, (p.y - tall * blades * 1.4 + 0.10 * l.b - 0.05 * vnoise(p.xz * 1.1) * (1.0 - l.b)) * 0.55, 1.0);
        }
        for (int i = 0; i < 11; i++) {
            vec4 k = u_tree[i];
            vec3 q = p - vec3(k.x, 0.0, k.y);
            float d = length(q - vec3(0.0, 1.0, 0.0)) - 1.5;
            if (d > 0.4) { near(hit, d, 2.0); continue; }
            float seed = float(i) * 2.4, a = atan(q.z, q.x) + seed, w = 6.2831853 / 5.0;
            near(hit, limb(q, vec3(0.0), vec3(0.06 * sin(seed), 0.95, 0.0), 0.11, 0.075), k.z > 0.6 ? 7.0 : 3.0);
            a = mod(a + 0.5 * w, w) - 0.5 * w;
            vec3 b = vec3(length(q.xz) * cos(a), q.y, length(q.xz) * sin(a));
            near(hit, limb(b, vec3(0.0, 0.75, 0.0), vec3(0.62, 1.45, 0.0), 0.055, 0.022), k.z > 0.6 ? 7.0 : 3.0);
            // An acacia: flat plates of leaves at different heights, eaten away as it burns.
            if (k.z < 0.98) {
                float crown = 1e5;
                for (int j = 0; j < 4; j++) {
                    float b2 = float(j) * 1.7 + seed;
                    crown = min(crown, egg(q - vec3(0.40 * cos(b2), 1.38 + 0.15 * float(j), 0.40 * sin(b2)), vec3(0.62, 0.24, 0.62)));
                }
                crown += 0.13 * (0.5 - vnoise(q.xz * 7.0 + q.y * 3.0 + seed)) + 0.10 * (0.5 - vnoise(q.xz * 17.0 - q.y * 6.0)) + 0.65 * k.z * k.z;
                near(hit, crown * 0.75, 2.0);
            }
        }
        for (int i = 0; i < 2; i++) {
            vec4 k = u_hut[i];
            vec3 q = p - vec3(k.x, 0.0, k.y);
            float s = i == 0 ? 1.0 : 0.78, d = length(q) - 1.9 * s;
            if (d > 0.4) { near(hit, d, 4.0); continue; }
            q /= s;
            float sunk = smoothstep(0.35, 1.0, k.z);
            // Two round rooms with cone roofs.
            for (int j = 0; j < 2; j++) {
                vec3 c = q - (j == 0 ? vec3(-0.28, 0.0, 0.0) : vec3(0.72, 0.0, -0.18));
                float r0 = j == 0 ? 0.62 : 0.42, h0 = j == 0 ? 0.62 : 0.5, r = length(c.xz);
                float wall = max(abs(r - r0 + 0.05) - 0.06, c.y - h0 * (1.0 - 0.45 * sunk) - 0.10 * sunk * vnoise(c.xz * 7.0));
                near(hit, max(wall, -box(c - vec3(0.0, 0.2, -r0), vec3(0.15, 0.28, 0.2), 0.05)) * s, k.z > 0.6 ? 7.0 : 5.0);
                if (sunk < 0.97) {
                    float roof = (r - (h0 + 0.72 - c.y) * 0.92) * 0.72 + 0.02 * sin(atan(c.z, c.x) * 26.0) + 0.02 * fract(c.y * 6.0);
                    roof = max(roof, h0 - 0.06 - c.y) + 0.5 * sunk;
                    near(hit, roof * s * 0.85, 4.0);
                } else {
                    float a = atan(c.z, c.x), w = 1.0471976;
                    a = mod(a, w) - 0.5 * w;
                    near(hit, limb(vec3(r * cos(a), c.y, r * sin(a)), vec3(r0, h0 * 0.5, 0.0), vec3(0.08, 0.9, 0.0), 0.03, 0.02) * s, 7.0);
                }
            }
        }
        // Stones round the water hole.
        vec2 g = p.xz * 1.6, id = floor(g);
        vec2 mid = (id + 0.5 + 0.4 * (vec2(hash21(id), hash21(id + 3.0)) - 0.5)) / 1.6;
        float shore = land_at(mid).b;
        if (shore > 0.06 && shore < 0.75) near(hit, egg(p - vec3(mid.x, 0.02, mid.y), vec3(0.20, 0.13, 0.16) * (0.6 + 0.8 * hash21(id + 7.0))) * 0.8, 8.0);
        return hit;
    }
    """, sculpt::RAYS, """
    // Flames and smoke live in the air above burning cells. Follow the ray through that air and add up.
    void burning_air(vec3 o, vec3 d, float far, inout vec3 col) {
        float t = u_state.x, from = (3.4 - o.y) / d.y, to = min(far, -o.y / d.y), step_size = (to - from) / 34.0;
        float at = from + step_size * hash21(gl_FragCoord.xy + fract(t) * 91.0), clear = 1.0;
        vec3 sum = vec3(0.0);
        if (step_size < 0.0) return;
        for (int i = 0; i < 34; i++) {
            vec3 p = o + d * at;
            float h = max(p.y, 0.0), lean = u_state.y * (0.30 * h + 0.10 * h * h);
            vec2 root = p.xz - vec2(lean, 0.0);
            vec2 past = max(u_burning.xy - root, root - u_burning.zw);
            if (max(past.x, past.y) > 0.5) {
                // Smoke leans further than flames do.
                past = p.xz - vec2(u_state.y * (0.55 * h + 0.16 * h * h), 0.0);
                past = max(u_burning.xy - past, past - u_burning.zw);
                if (max(past.x, past.y) > 0.2) { at += step_size; continue; }
            }
            // Tongues: noise that is stretched upward and races up.
            float tongue = vnoise(vec2(root.x * 2.6 + root.y * 1.7, h * 1.9 - t * 4.2)) * 0.62 + vnoise(vec2(root.x * 6.1 - root.y * 4.6, h * 4.2 - t * 6.4)) * 0.38;
            vec4 f = fire_at(root + 0.22 * h * (tongue - 0.5));
            float strong = f.r * (0.65 + 0.9 * f.a), reach = 0.45 + 1.7 * strong;
            float flame = smoothstep(0.02, 0.42, strong * (0.35 + 1.25 * tongue) - 0.55 * h / reach);
            if (flame > 0.0) {
                float a = 1.0 - exp(-flame * step_size * 5.5);
                float hot = clamp(flame * 1.2 - 0.35 * h, 0.0, 1.0);
                sum += clear * a * mix(vec3(1.9, 0.13, 0.008), vec3(4.2, 1.25, 0.16), hot * hot);
                clear *= 1.0 - a * 0.7;
            }
            float smoke = textureLod(u_cells, cell(p.xz - vec2(u_state.y * (0.55 * h + 0.16 * h * h), 0.0)), 0.0).r * smoothstep(0.5, 1.6, h) * smoothstep(3.4, 2.4, h);
            if (smoke > 0.0) smoke *= smoothstep(0.35, 0.72, fbm(vec2(p.x * 1.2 - u_state.y * t * 1.1, p.z * 1.2 - h * 0.8 + t * 0.8)));
            if (smoke > 0.0) {
                float a = 1.0 - exp(-smoke * step_size * 2.6);
                sum += clear * a * mix(vec3(0.050, 0.040, 0.045), vec3(0.34, 0.12, 0.04), exp(-h * 0.9));
                clear *= 1.0 - a;
            }
            at += step_size;
        }
        col = col * clear + sum;
    }
    void main() {
        vec2 s = uv * vec2(160.0, 100.0);
        float t = u_state.x, wet = u_state.z;
        vec3 o = EYE, d = normalize(vec3((s.x - 80.0) * 0.1, 0.0, (50.0 - s.y) * 0.1) - EYE);
        vec2 hit = march(o, d, 9.0, 26.0, 110);
        vec3 p = o + d * hit.x, n = facing(p, 0.008), paint = vec3(0.3), glow = vec3(0.0);
        float kind = hit.y, wave = 0.0;
        vec4 l = land_at(p.xz), f = fire_at(p.xz);
        float broad = fbm(p.xz * 0.7), fine = vnoise(p.xz * 14.0);
        if (kind < 1.5) {
            vec3 soil = mix(vec3(0.34, 0.15, 0.07), vec3(0.52, 0.27, 0.13), broad) * (0.8 + 0.4 * fine);
            vec3 grass = mix(mix(vec3(0.16, 0.23, 0.06), vec3(0.42, 0.36, 0.13), broad), mix(vec3(0.52, 0.32, 0.11), vec3(0.78, 0.52, 0.22), broad), l.r);
            grass *= 0.62 + 0.75 * smoothstep(0.0, 0.28, p.y);
            paint = mix(grass, soil, smoothstep(0.3, 0.7, l.g));
            // Plough lines in bare earth.
            paint *= 1.0 - 0.25 * l.g * smoothstep(0.2, 0.9, sin(p.x * 26.0));
            vec3 ash = mix(vec3(0.016, 0.014, 0.016), vec3(0.10, 0.095, 0.10), smoothstep(0.40, 0.85, fbm(p.xz * 3.0) * 0.6 + fbm(p.xz * 11.0) * 0.4));
            paint = mix(paint, ash, smoothstep(0.25, 0.75, f.g));
            // The front creeps along the edge of the ash as a bright thread, and embers go on glowing behind it.
            float seam = f.g * (1.0 - f.g) * 4.0, ember = smoothstep(0.58, 0.85, vnoise(p.xz * 13.0 + 3.0) * 0.55 + vnoise(p.xz * 29.0) * 0.45) * f.g * (1.0 - f.a);
            glow = vec3(3.6, 0.55, 0.03) * (seam * seam * 0.55 * (0.4 + fine) + ember * 0.9 * (0.6 + 0.4 * sin(t * 5.0 + fine * 20.0)));
            // Grass that is about to catch goes brown.
            paint = mix(paint, vec3(0.20, 0.09, 0.03), smoothstep(0.15, 0.8, f.b) * (1.0 - f.g));
            wave = smoothstep(0.45, 0.62, l.b);
            float mud = smoothstep(0.03, 0.40, l.b) * (1.0 - wave);
            paint = mix(paint, vec3(0.20, 0.12, 0.07), max(mud * 0.8, 0.0));
        }
        else if (kind < 2.5) paint = mix(vec3(0.10, 0.17, 0.04), vec3(0.36, 0.38, 0.09), smoothstep(1.2, 2.0, p.y) * 0.7 + 0.4 * fine);
        else if (kind < 3.5) paint = vec3(0.24, 0.15, 0.09);
        else if (kind < 4.5) paint = mix(vec3(0.40, 0.24, 0.09), vec3(0.74, 0.50, 0.21), vnoise(vec2(atan(p.z, p.x) * 60.0, p.y * 5.0)));
        else if (kind < 5.5) { paint = mix(vec3(0.60, 0.30, 0.16), vec3(0.76, 0.44, 0.25), broad); if (abs(p.y - 0.36) < 0.045) paint = fract(atan(p.z, p.x) * 9.0 + p.x * 4.0) > 0.5 ? vec3(0.90, 0.82, 0.66) : vec3(0.16, 0.08, 0.05); }
        else if (kind < 7.5) { paint = vec3(0.025, 0.022, 0.024); glow = vec3(2.4, 0.35, 0.02) * smoothstep(0.66, 0.9, vnoise(p.xy * 7.0 + p.z * 6.0)) * (0.5 + 0.5 * sin(t * 3.0 + p.x)); }
        else paint = mix(vec3(0.36, 0.31, 0.27), vec3(0.58, 0.50, 0.42), fine);
        // A tree or hut that burns is lit by itself.
        float own = 0.0;
        if (kind > 1.5 && kind < 5.5) {
            for (int i = 0; i < 11; i++) if (length(p.xz - u_tree[i].xy) < 1.2) own = max(own, u_tree[i].w);
            for (int i = 0; i < 2; i++) if (length(p.xz - u_hut[i].xy) < 1.6) own = max(own, u_hut[i].w);
            glow += own * vec3(3.4, 0.55, 0.03) * 0.55 * smoothstep(0.42, 0.62, fbm(p.xz * 6.0 + vec2(p.y * 5.0, -t * 2.0)));
            paint *= 1.0 - 0.6 * own;
        }

        float ao = corners(p, n, 0.09);
        vec3 sun = normalize(SUN);
        float open = (dot(n, sun) > 0.0 ? shadow(p + n * 0.03, sun, 5.0, 8.0) : 0.0);
        // Late sun, or rain clouds.
        vec3 lit = mix(vec3(1.10, 0.66, 0.38) * 1.35, vec3(0.30, 0.34, 0.42), wet) * max(dot(n, sun), 0.0) * mix(open, 1.0, wet * 0.6);
        lit += mix(vec3(0.17, 0.16, 0.30), vec3(0.20, 0.24, 0.32), wet) * ao * (0.7 + 0.3 * n.y);
        // Firelight: look at the grid in rings round this place.
        float light = 0.0;
        vec2 off_fire = max(u_burning.xy - p.xz, p.xz - u_burning.zw);
        if (max(off_fire.x, off_fire.y) < 2.8) for (int i = 0; i < 14; i++) {
            float a = float(i) * 2.399, r = 0.35 + 0.17 * float(i);
            light += fire_at(p.xz + r * vec2(cos(a), sin(a))).r / (0.7 + 0.8 * r);
        }
        lit += vec3(1.0, 0.30, 0.05) * light * 0.55 * (0.85 + 0.15 * sin(t * 13.0 + p.x * 2.0)) * (0.5 + 0.5 * ao);
        lit += vec3(1.0, 0.7, 0.35) * u_state.w * 0.7 / (0.25 + dot(p.xz - u_match.xy, p.xz - u_match.xy) * 4.0);
        vec3 col = paint * lit + glow;
        if (wave > 0.0) {
            vec2 q = p.xz * 3.0;
            vec3 w = normalize(vec3(vnoise(q + t * 0.8) - 0.5, 4.5, vnoise(q + 7.0 - t * 0.7) - 0.5));
            vec3 back = reflect(d, w);
            vec3 water = mix(vec3(0.006, 0.05, 0.065), mix(vec3(0.30, 0.17, 0.16), vec3(0.16, 0.22, 0.28), wet), 0.08 + 0.5 * pow(1.0 - max(dot(-d, w), 0.0), 2.0));
            water += vec3(1.3, 0.75, 0.4) * smoothstep(0.80, 0.93, vnoise(q * 2.2 + vec2(t * 0.5, -t * 0.3)) * 0.6 + vnoise(q * 3.7 - t * 0.6) * 0.4) * (1.0 - wet) + vec3(1.0, 0.28, 0.04) * light * 0.20;
            col = mix(col, water, wave);
        }
        burning_air(o, d, hit.x, col);
        // Sparks that ride the wind.
        for (int i = 0; i < 26; i++) {
            float h = hash11(float(i) + 3.0), life = fract(t * (0.35 + 0.3 * h) + h * 9.0), id = floor(t * (0.35 + 0.3 * h) + h * 9.0);
            vec2 at = (vec2(hash11(id + h * 71.0), hash11(id * 1.7 + h * 37.0)) - 0.5) * vec2(16.0, 10.0);
            float hot = fire_at(at).r;
            if (hot < 0.15) continue;
            vec2 q = vec2(at.x * 10.0 + 80.0 + u_state.y * life * 34.0 + 2.0 * sin(life * 9.0 + h * 20.0), 50.0 - at.y * 10.0 - life * 22.0);
            vec2 off = s - q;
            col += vec3(3.0, 0.9, 0.12) * (1.0 - life) * 0.16 / (0.05 + dot(off, off) * 1.6);
        }
        col = film(vivid(col * 1.05, 1.12));
        vec2 v = uv - 0.5;
        color = vec4(col * (1.0 - 0.75 * dot(v, v)) + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_state: float4, u_match: float4, u_burning: float4, u_tree: float4[11], u_hut: float4[2] }
var effect = gfx::Pipeline { 0 };
var cells = gfx::Texture { 0 };
var ground = gfx::Texture { 0 };
var soft = gfx::Sampler { 0 };
var px_buf: u8[64000] = [0; 64000];

// Most of the field is not on fire. The shader only looks for flames near this patch.
fn burning_patch() -> float4 {
    var l = W;
    var r = -1;
    var t = H;
    var b = -1;
    for i in N {
        if state[i] == BURNING {
            l = min(l, i % W);
            r = max(r, i % W);
            t = min(t, i / W);
            b = max(b, i / W);
        }
    }
    return float4 { ((l - 80) * 0.1) as f32, ((50 - b - 1) * 0.1) as f32, ((r - 79) * 0.1) as f32, ((50 - t) * 0.1) as f32 };
}

fn hand_over() {
    for i in N {
        let s = state[i];
        let tall = kind[i] == TREE || kind[i] == ROOF;
        px_buf[i*4] = (if s == BURNING { 255.0*sqrt(fuel[i]/255.0) } else { 0.0 }) as u8;
        px_buf[i*4 + 1] = (if s == ASH { 255.0 } else if s == BURNING { 255.0 - fuel[i] } else { 0.0 }) as u8;
        px_buf[i*4 + 2] = min(heat[i]*255, 255) as u8;
        // For fire this says how tall the flames are, for ash how cold it is.
        px_buf[i*4 + 3] = (if s == ASH { min(age[i]*2.4, 255) } else if tall { 255.0 } else if kind[i] == TALL { 110.0 } else { 0.0 }) as u8;
    }
    gfx::update_texture(cells, px_buf[..]);
    for i in N {
        px_buf[i*4] = (if kind[i] == TALL { 255 } else { 0 }) as u8;
        px_buf[i*4 + 1] = (if kind[i] == BARE { 255 } else { 0 }) as u8;
        px_buf[i*4 + 2] = (if kind[i] == WATER { 255 } else { 0 }) as u8;
        px_buf[i*4 + 3] = 255;
    }
    gfx::update_texture(ground, px_buf[..]);
}

// How a thing that covers many cells is doing: how much has burned, and how fiercely it burns.
fn thing(cx: i64, cy: i64, reach: i64) -> float4 {
    var gone = 0.0;
    var hot = 0.0;
    var count = 0.0;
    for y in cy - reach..cy + reach + 1 {
        for x in cx - reach..cx + reach + 1 {
            let i = y*W + x;
            gone += if state[i] == ASH { 1.0 } else if state[i] == BURNING { 1 - fuel[i]/255.0 } else { 0.0 };
            hot += if state[i] == BURNING { 1.0 } else { 0.0 };
            count += 1;
        }
    }
    return float4 { ((cx - 80)*0.1) as f32, ((50 - cy)*0.1) as f32, (gone/count) as f32, (hot/count) as f32 };
}

export "fire-spread" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let firebreak = toggle("break");
    let wind = number_control("wind", 0.6);
    let wet = toggle("wet");

    advance(time, firebreak);
    if !gpu_ready() { return; }
    if effect.id == 0 {
        effect = screen_shader(FIELD);
        cells = gfx::texture2d(160, 100);
        ground = gfx::texture2d(160, 100);
        soft = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
    }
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
    hand_over();
    var trees = [float4 { 0.0, 0.0, 0.0, 0.0 }; 11];
    for tree, i in TREES { trees[i] = thing(tree[0] + 1, tree[1], 2); }
    let numbers = Numbers {
        float4 { time as f32, wind as f32, if wet { 1.0 } else { 0.0 }, if hover { 1.0 } else { 0.0 } },
        float4 { ((px - 80)*0.1) as f32, ((50 - py)*0.1) as f32, 0.0, 0.0 },
        burning_patch(),
        trees,
        [thing(116, 29, 4), thing(51, 78, 3)],
    };
    smooth_begin();
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, cells, soft);
    gfx::bind_texture(gfx::FRAGMENT, 1, ground, soft);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    smooth_end();

    if hover { ring_w(px,py,1.7,"#ffed91",0.4); }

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
