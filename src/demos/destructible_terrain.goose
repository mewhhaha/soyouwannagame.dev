namespace destructible_terrain_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;

// Worms-style destructible terrain rendered in crisp 960x600 HD:
// The level is a 160x100 bitmap mask (1 = ground, 0 = air). Blasts carve circles (or 8x8 tiles)
// out of the mask, physics reads the exact same bitmap, and a 960x600 GPU shader turns the mask
// into layered soil strata, lush grass crust, scorched blast rims & caves over a tropical sky.

let LOOP = 10.5;
let GRAV = 150.0;        // pixels per second squared, for shells
let SPEED = 140.0;       // muzzle speed
let BEDROCK = 95;        // the bottom rows are never erased
let SHOTS = [76.0, 94.0, 108.0, 139.0];   // where the autopilot aims, by x

var mask: u8[16000] = [0;16000];     // the level: 1 is ground, 0 is air
var burnt: u8[16000] = [0;16000];    // ground singed by a blast
var open_air: u8[16000] = [0;16000]; // air that connects to the sky; the rest is cave
var queue: i64[16000] = [0;16000];
var mask_rgba: u8[64000] = [0;64000];
var mask_dirty = true;

struct Blob {
    x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, face: f64 = 1, hurt: f64 = 0, home: f64 = 0,
}
struct Shell { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, live: bool = false,
               tx: f64[8] = [0.0;8], ty: f64[8] = [0.0;8], tick: i64 = 0 }
struct Chunk { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, life: f64 = 0, grass: bool = false }
struct Boom { x: f64 = 0, y: f64 = 0, r: f64 = 0, born: f64 = -99 }

struct World {
    me: Blob = Blob { home: 14 },
    foe: Blob = Blob { face: -1, home: 142 },
    shell: Shell = Shell {},
    chunks: Chunk[48] = [Chunk {}; 48],
    chunk_head: i64 = 0,
    booms: Boom[4] = [Boom {}; 4],
    boom_head: i64 = 0,
    elev: f64 = 0.5,         // how far the barrel is raised, in radians
    cool: f64 = 0,
}
var w = World {};

let WORMS_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_cfg;      // time, show_mask, tiles_mode, sky_ready
        vec4 u_booms[4]; // boom x, boom y, boom radius, boom intensity (0..1)
    };
    layout(set = 2, binding = 0) uniform sampler2D u_sky;
    layout(set = 2, binding = 1) uniform sampler2D u_mask; // R=solid, G=burnt, B=open_air, A=grass_depth(0..1)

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
            p = p * 2.02 + vec2(11.3, 5.1);
            a *= 0.5;
        }
        return v;
    }

    void main() {
        float t = u_cfg.x;
        bool show_mask = u_cfg.y > 0.5;
        bool tiles_mode = u_cfg.z > 0.5;
        bool sky_ok = u_cfg.w > 0.5;

        vec2 p = uv * vec2(160.0, 100.0);
        vec2 snap_uv = (floor(p) + 0.5) / vec2(160.0, 100.0);
        vec2 sample_uv = (show_mask || tiles_mode) ? snap_uv : uv;

        vec4 m = texture(u_mask, sample_uv);
        vec4 m_smooth = texture(u_mask, uv);

        // Mask View: crisp 1-bit bitmap the collision system actually reads
        if (show_mask) {
            bool is_solid = m.r > 0.5;
            vec3 col = is_solid ? vec3(0.93, 0.95, 0.99) : vec3(0.06, 0.07, 0.14);
            // Subtle pixel-cell grid so individual mask bits are legible
            vec2 g = abs(fract(p) - 0.5);
            float grid = smoothstep(0.42, 0.50, max(g.x, g.y));
            col = mix(col, is_solid ? vec3(0.78, 0.82, 0.90) : vec3(0.11, 0.13, 0.22), grid * 0.35);
            color = vec4(col, 1.0);
            return;
        }

        // 1. Vibrant Worms Sky & Ocean Backdrop
        vec3 sky_col;
        if (sky_ok) {
            sky_col = texture(u_sky, uv).rgb;
            // Subtle animated ocean sparkle shimmer near the bottom horizon
            if (uv.y > 0.83) {
                float spark = smoothstep(0.86, 0.98, sin(p.x * 0.9 + t * 2.5 + noise(p * 0.4) * 5.0));
                sky_col += vec3(0.28, 0.32, 0.26) * spark * smoothstep(0.83, 0.90, uv.y);
            }
        } else {
            sky_col = mix(vec3(0.16, 0.52, 0.92), vec3(0.95, 0.78, 0.52), pow(max(uv.y, 0.0001), 1.6));
        }
        // Subtle distant atmospheric tropical silhouette islands above the ocean horizon
        float dist_hill = 78.0 - 11.0 * sin(p.x * 0.045 + 0.8) - 5.0 * sin(p.x * 0.12 + 2.1);
        float hill_m = smoothstep(dist_hill - 0.35, dist_hill + 0.35, p.y) * (1.0 - smoothstep(84.0, 86.0, p.y));
        sky_col = mix(sky_col, vec3(0.24, 0.50, 0.64), hill_m * 0.42);

        // Sealed dark underground cave backdrop (air disconnected from sky)
        float cave_m = (1.0 - smoothstep(0.25, 0.75, m.b));
        if (cave_m > 0.01) {
            float cn = fbm(p * 0.32);
            vec3 cave_col = mix(vec3(0.14, 0.10, 0.12), vec3(0.25, 0.17, 0.18), cn);
            // Cavern ambient occlusion darkening near solid cave walls
            vec2 texel = vec2(1.0 / 160.0, 1.0 / 100.0);
            float wall_near = (texture(u_mask, uv + vec2(texel.x * 2.0, 0.0)).r +
                               texture(u_mask, uv - vec2(texel.x * 2.0, 0.0)).r +
                               texture(u_mask, uv + vec2(0.0, texel.y * 2.0)).r +
                               texture(u_mask, uv - vec2(0.0, texel.y * 2.0)).r) * 0.25;
            cave_col *= 1.0 - 0.45 * wall_near;
            sky_col = mix(sky_col, cave_col, cave_m);
        }

        // Solid terrain coverage: razor-sharp smooth curves normally, crisp 8x8 tile blocks in tiles mode
        float solid_a = tiles_mode ? step(0.5, m.r) : smoothstep(0.46, 0.54, m_smooth.r);
        vec3 col = sky_col;

        if (solid_a > 0.001) {
            // 2. Rich Layered Worms Soil Strata & Embedded Stones
            float n1 = fbm(p * 0.16);
            float n2 = fbm(p * 0.48 + vec2(n1 * 2.5, 4.1));
            float wave_y = p.y + n1 * 7.5 + sin(p.x * 0.07) * 3.0;
            float strata = sin(wave_y * 0.42) * 0.5 + 0.5;
            float strata_fine = sin(wave_y * 1.15 + n2 * 3.0) * 0.5 + 0.5;

            vec3 clay_hi   = vec3(0.68, 0.41, 0.23);
            vec3 loam_mid  = vec3(0.52, 0.29, 0.17);
            vec3 umber_low = vec3(0.36, 0.19, 0.12);
            vec3 ochre_vein = vec3(0.76, 0.54, 0.28);

            vec3 soil = mix(umber_low, loam_mid, strata);
            soil = mix(soil, clay_hi, smoothstep(0.45, 0.85, strata_fine) * 0.65);
            soil = mix(soil, ochre_vein, smoothstep(0.72, 0.90, strata) * 0.35);

            // Depth darkening toward the bottom of the island
            float depth_f = clamp((p.y - 36.0) / 70.0, 0.0, 1.0);
            soil *= mix(1.06, 0.72, depth_f);

            // Embedded smooth river pebbles & tiny bright quartz flecks
            float peb = noise(p * 0.85 + vec2(3.1, 8.7));
            float peb_mask = smoothstep(0.76, 0.84, peb);
            soil = mix(soil, vec3(0.58, 0.52, 0.47) * mix(1.0, 0.72, depth_f), peb_mask * 0.65);
            float speck = smoothstep(0.88, 0.96, noise(p * 2.6));
            soil += vec3(0.12, 0.09, 0.06) * speck;

            // 3. Lush Vibrant Green Worms Grass Crust along open-sky top edges
            // m.a stores grass depth below top open-sky surface (0.0 = crest, ~0.2 = 5px deep, 1.0 = underground)
            float g_depth = (tiles_mode ? m.a : m_smooth.a) * 25.0;
            float grass_lip = 4.2 + 1.3 * sin(p.x * 0.48 + 0.5) + 0.8 * noise(vec2(p.x * 1.1, 2.0));
            float grass_m = 1.0 - smoothstep(grass_lip - 0.55, grass_lip + 0.35, g_depth);

            // Dark overhang shadow tucked directly underneath the overhanging grass turf
            float turf_sh = smoothstep(grass_lip - 0.3, grass_lip + 0.4, g_depth) *
                            (1.0 - smoothstep(grass_lip + 0.4, grass_lip + 2.6, g_depth));
            soil *= 1.0 - 0.42 * turf_sh;

            if (grass_m > 0.01) {
                float gu = clamp(g_depth / max(grass_lip, 0.5), 0.0, 1.0);
                float blade_n = noise(vec2(p.x * 2.2, p.y * 0.9));
                vec3 grass_top  = vec3(0.60, 0.94, 0.28); // sunlit lime crest
                vec3 grass_mid  = vec3(0.22, 0.72, 0.24); // lush emerald turf
                vec3 grass_deep = vec3(0.11, 0.42, 0.16); // rich shaded turf edge
                vec3 gcol = gu < 0.45 ? mix(grass_top, grass_mid, gu / 0.45)
                                      : mix(grass_mid, grass_deep, (gu - 0.45) / 0.55);
                gcol *= 0.92 + 0.16 * blade_n;
                // Crisp sunlit top highlight right along the upper edge
                float top_hi = 1.0 - smoothstep(0.0, 1.1, g_depth);
                gcol = mix(gcol, vec3(0.80, 0.99, 0.45), top_hi * 0.55);
                soil = mix(soil, gcol, grass_m);
            }

            // 4. Indestructible Armored Slate Bedrock along bottom edge (y >= 95)
            float bed_m = smoothstep(94.4, 95.1, p.y);
            if (bed_m > 0.01) {
                vec2 bp = vec2(fract(p.x / 10.0), fract((p.y - 95.0) / 5.0));
                float seam = max(1.0 - smoothstep(0.04, 0.10, min(bp.x, 1.0 - bp.x)),
                                 1.0 - smoothstep(0.06, 0.14, min(bp.y, 1.0 - bp.y)));
                vec3 rock = mix(vec3(0.24, 0.27, 0.39), vec3(0.36, 0.40, 0.54), n2);
                rock *= 1.0 - 0.45 * seam;
                soil = mix(soil, rock, bed_m);
            }

            // 5. Scorched Dark Blast Rims around craters (burnt channel)
            float burnt_m = clamp((tiles_mode ? m.g : m_smooth.g) * 1.35, 0.0, 1.0);
            if (burnt_m > 0.01) {
                float soot_n = fbm(p * 0.85);
                vec3 char_col = mix(vec3(0.09, 0.07, 0.08), vec3(0.20, 0.14, 0.12), soot_n);
                soil = mix(soil, char_col, smoothstep(0.08, 0.72, burnt_m) * 0.85);
            }

            // 6. Crisp Worms Cartoon Dark Edge Outline & Bevel Highlight
            vec2 step_uv = vec2(1.0 / 160.0, 1.0 / 100.0);
            float ml = texture(u_mask, sample_uv - vec2(step_uv.x, 0.0)).r;
            float mr = texture(u_mask, sample_uv + vec2(step_uv.x, 0.0)).r;
            float mu = texture(u_mask, sample_uv - vec2(0.0, step_uv.y)).r;
            float md = texture(u_mask, sample_uv + vec2(0.0, step_uv.y)).r;
            float edge_air = 1.0 - min(min(ml, mr), min(mu, md));
            // Thicker dark comic outline along overhangs and crater sides
            float rim_dark = smoothstep(0.15, 0.85, edge_air) * (1.0 - bed_m);
            soil *= 1.0 - 0.52 * rim_dark;

            // 7. Dynamic warm fiery illumination from active blasts onto nearby crater walls
            for (int k = 0; k < 4; k++) {
                float bi = u_booms[k].w;
                if (bi > 0.01) {
                    float bd = length(p - u_booms[k].xy);
                    float glow = exp(-bd / (u_booms[k].z * 1.45 + 4.0)) * bi;
                    soil += vec3(1.1, 0.58, 0.16) * glow * 0.85;
                }
            }

            // In tiles mode, show subtle 8x8 tile grid seams inside the terrain so tile bites read clearly
            if (tiles_mode) {
                vec2 tg = abs(fract(p / 8.0) - 0.5);
                float tline = smoothstep(0.44, 0.50, max(tg.x, tg.y));
                soil *= 1.0 - 0.22 * tline;
            }

            col = mix(sky_col, clamp(soil, 0.0, 1.0), solid_a);
        }

        // Subtle atmospheric flash lift in the air during explosions
        for (int k = 0; k < 4; k++) {
            float bi = u_booms[k].w;
            if (bi > 0.01) {
                float bd = length(p - u_booms[k].xy);
                col += vec3(1.0, 0.72, 0.30) * exp(-bd / (u_booms[k].z * 1.8 + 6.0)) * bi * 0.32;
            }
        }

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_cfg: float4,
    u_booms: float4[4],
}

var effect = gfx::Pipeline { 0 };
var sky_tex = gfx::Texture { 0 };
var mask_tex = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;
var sky_ready = false;

fn solid(x: i64, y: i64) -> bool {
    if x < 0 || x >= 160 || y < 0 || y >= 100 { return false; }
    return mask[y * 160 + x] != 0;
}

// ---- building and breaking the level ----

fn ground_top(x: f64) -> f64 {
    var top = 60.0 + 9.0 * sin(x * 0.035 + 0.6) + 5.0 * sin(x * 0.09 + 1.9) + 2.5 * sin(x * 0.21);
    top -= 20.0 * exp(-(x - 86.0) * (x - 86.0) / 300.0);
    // Flat ledges at both ends for the two worms.
    let flat = clamp((x - 24.0) / 14.0, 0.0, 1.0) * clamp((136.0 - x) / 14.0, 0.0, 1.0);
    return 64.0 * (1.0 - flat) + top * flat;
}

fn build_level() {
    for x in 160 {
        let top = floor(ground_top(x)) as i64;
        for y in 100 {
            mask[y * 160 + x] = if y >= top { 1 } else { 0 };
            burnt[y * 160 + x] = 0;
        }
    }
    // A sealed cave inside the hill: nothing shows until a shell opens it.
    for y in 100 {
        for x in 160 {
            if hypot(x - 92.0, y - 54.0) < 6.5 { mask[y * 160 + x] = 0; }
        }
    }
    mask_dirty = true;
}

// Mark the air that connects to the sky. Sealed air is drawn as a dark cave, not as sky.
fn find_sky() {
    var count = 0;
    for i in 16000 { open_air[i] = 0; }
    for x in 160 {
        if mask[x] == 0 { open_air[x] = 1; queue[count] = x; count += 1; }
    }
    var head = 0;
    while head < count {
        let i = queue[head];
        head += 1;
        let x = i % 160;
        let y = i / 160;
        for k in 4 {
            let nx = x + (if k == 0 { 1 } else if k == 1 { -1 } else { 0 });
            let ny = y + (if k == 2 { 1 } else if k == 3 { -1 } else { 0 });
            if nx >= 0 && nx < 160 && ny >= 0 && ny < 100 {
                let j = ny * 160 + nx;
                if mask[j] == 0 && open_air[j] == 0 { open_air[j] = 1; queue[count] = j; count += 1; }
            }
        }
    }
    mask_dirty = true;
}

// Pack mask, burnt rim, open_air, and per-column grass depth into RGBA8 for the GPU terrain shader.
fn pack_mask_texture() {
    for x in 160 {
        var run = 0;
        var covered = false;
        var grassy = false;
        for y in 100 {
            let i = y * 160 + x;
            if mask[i] == 0 {
                run = 0;
                mask_rgba[i * 4]     = 0;
                mask_rgba[i * 4 + 1] = 0;
                mask_rgba[i * 4 + 2] = if open_air[i] != 0 { 255 } else { 0 };
                mask_rgba[i * 4 + 3] = 255;
            } else {
                if run == 0 { grassy = !covered; }
                let d = if grassy { run } else { 25 };
                run += 1;
                covered = true;
                mask_rgba[i * 4]     = 255;
                mask_rgba[i * 4 + 1] = if burnt[i] != 0 { 255 } else { 0 };
                mask_rgba[i * 4 + 2] = 0;
                mask_rgba[i * 4 + 3] = (clamp(d as f64 / 25.0, 0.0, 1.0) * 255.0) as u8;
            }
        }
    }
}

// Erase every pixel inside the circle. With `tiles` on, erase whole 8x8 tiles.
fn carve(cx: f64, cy: f64, r: f64, tiles: bool) {
    let x0 = max(floor(cx - r) as i64 - 9, 0);
    let x1 = min(ceil(cx + r) as i64 + 9, 159);
    let y0 = max(floor(cy - r) as i64 - 9, 0);
    let y1 = min(ceil(cy + r) as i64 + 9, BEDROCK - 1);
    for y in y0..y1 + 1 {
        for x in x0..x1 + 1 {
            let i = y * 160 + x;
            if mask[i] == 0 { continue; }
            var d = hypot(x + 0.5 - cx, y + 0.5 - cy);
            if tiles {
                let tx = (x / 8 * 8) as f64;
                let ty = (y / 8 * 8) as f64;
                d = hypot(clamp(cx, tx, tx + 8) - cx, clamp(cy, ty, ty + 8) - cy);
            }
            if d < r {
                mask[i] = 0;
                burnt[i] = 0;
            } else if !tiles && d < r + 2.8 {
                burnt[i] = 1;    // singed blast rim
            }
        }
    }
    mask_dirty = true;
}

fn spawn_chunks(cx: f64, cy: f64, r: f64) {
    for k in 14 {
        let a = k * 2.4 + w.chunk_head;
        let s = 25.0 + (k * 37 % 50);
        w.chunks[w.chunk_head] = Chunk { cx + cos(a) * r * 0.6, cy + sin(a) * r * 0.6,
            cos(a) * s, -abs(sin(a)) * s - 25.0, 0.95, k % 3 == 0 };
        w.chunk_head = (w.chunk_head + 1) % 48;
    }
}

fn explode(x: f64, y: f64, radius: f64, tiles: bool) {
    w.shell.live = false;
    carve(x, y, radius, tiles);
    find_sky();
    spawn_chunks(x, y, radius);
    w.booms[w.boom_head] = Boom { x, y, radius, sim_time() };
    w.boom_head = (w.boom_head + 1) % 4;
    knock(w.me, x, y, radius);
    knock(w.foe, x, y, radius);
}

fn knock(b: Blob&, x: f64, y: f64, radius: f64) {
    let d = hypot(b.x - x, b.y - 3.6 - y);
    if d < radius + 6.0 {
        b.vx = (b.x - x) / max(d, 1.0) * 70.0;
        b.vy = -85.0;
        b.hurt = 0.45;
    }
}

// ---- the worms ----

fn slide(b: Blob&, dx: f64) {
    let nx = b.x + dx;
    let col = floor(nx) as i64;
    let row = floor(b.y) as i64;
    var k = 0;
    while solid(col, row - 1 - k) && k < 4 { k += 1; }
    if k < 3 {
        b.x = nx;
        if k > 0 { b.y = (row - k) as f64; }
    } else {
        b.vx = 0;
    }
}

fn live_blob(b: Blob&, walk: f64) {
    let ground = b.vy >= 0 && solid(floor(b.x) as i64, floor(b.y) as i64);
    b.hurt = max(0.0, b.hurt - STEP);
    let drift = b.vx * STEP;
    if walk != 0 || drift != 0 { slide(b, walk * STEP + drift); }
    b.vx *= if ground { 0.93 } else { 0.995 };
    if ground {
        b.vy = 0;
    } else {
        b.vy += 300.0 * STEP;
        b.y += b.vy * STEP;
        if b.vy > 0 && solid(floor(b.x) as i64, floor(b.y) as i64) {
            b.y = floor(b.y);
            b.vy = 0;
        }
    }
    if b.y > 104.0 || b.x < -4.0 || b.x > 164.0 {
        b.x = b.home;
        b.y = ground_top(b.home);
        b.vx = 0;
        b.vy = 0;
    }
}

// ---- one fixed step ----

fn step(ctrl: Pad, radius: f64, tiles: bool) {
    w.cool = max(0.0, w.cool - STEP);
    w.elev = clamp(w.elev - ctrl.y * 1.4 * STEP, 0.1, 1.45);
    if ctrl.x != 0 { w.me.face = if ctrl.x > 0 { 1.0 } else { -1.0 }; }
    var me .= w.me;
    live_blob(me, ctrl.x * 22.0);
    var foe .= w.foe;
    live_blob(foe, 0.0);

    if ctrl.action_pressed && !w.shell.live && w.cool <= 0 {
        let dx = me.face * cos(w.elev);
        let dy = -sin(w.elev);
        w.shell = Shell { me.x + dx * 6.5, me.y - 4.8 + dy * 6.5, dx * SPEED, dy * SPEED, true };
        w.cool = 0.4;
    }
    if w.shell.live {
        var s .= w.shell;
        s.vy += GRAV * STEP;
        s.x += s.vx * STEP;
        s.y += s.vy * STEP;
        s.tick += 1;
        if s.tick % 5 == 0 {
            for i in 7 {
                s.tx[7 - i] = s.tx[6 - i];
                s.ty[7 - i] = s.ty[6 - i];
            }
            s.tx[0] = s.x;
            s.ty[0] = s.y;
        }
        let hit_foe = hypot(s.x - foe.x, s.y - foe.y + 3.5) < 4.5;
        if solid(floor(s.x) as i64, floor(s.y) as i64) || hit_foe {
            explode(s.x, s.y, radius, tiles);
        } else if s.x < -3.0 || s.x > 163.0 || s.y > 104.0 {
            s.live = false;
        }
    }

    for i in 48 {
        var c .= w.chunks[i];
        if c.life > 0 {
            c.vy += 260.0 * STEP;
            c.x += c.vx * STEP;
            c.y += c.vy * STEP;
            c.life -= STEP;
        }
    }
}

fn replay(world: World) -> Input {
    let t = sim_time();
    var k = 0;
    if t >= 2.1 { k = 1; }
    if t >= 4.3 { k = 2; }
    if t >= 6.5 { k = 3; }
    let fire = 1.0 + 2.2 * k;
    var want = 0.5 * asin(clamp(GRAV * (SHOTS[k] - world.me.x - 6.0) / (SPEED * SPEED), -1.0, 1.0));
    if k >= 2 { want = PI / 2.0 - want; }
    var up = 0.0;
    if world.elev < want - 0.01 { up = -1.0; }
    if world.elev > want + 0.01 { up = 1.0; }
    return Input { y: up, action: t >= fire && t < fire + 0.1 };
}

fn draw_worm(b: Blob, is_player: bool) {
    let flash = b.hurt > 0 && ((b.hurt * 24.0) as i64) % 2 == 0;
    let cx = b.x;
    let cy = b.y;
    let bob = if abs(b.vx) > 2.0 { 0.4 * abs(sin(sim_time() * 14.0)) } else { 0.25 * sin(sim_time() * 3.0 + b.home) };
    let tilt = clamp(b.vx * 0.008, -0.55, 0.55);

    // Grounded soft shadow beneath worm
    opacity(0.40);
    ell(cx, cy - 0.2, 4.4, 1.2, "#0b0e1c");
    opacity(1.0);

    // Expressive cartoon battle Worm sprite (natural aspect 1.153, flipped to facing)
    let sh = 11.4;
    let sw = sh * 1.1532;
    let wx = cx - sw * 0.52;
    let wy = cy - sh + 1.2 - bob;
    draw_frame("sprites/worm.webp", 0, 0, 1, 1, wx, wy, sw, sh, b.face < 0, tilt);

    // Clean floating blue team marker chevron above rival worm (keeps sprite art unobstructed!)
    if !is_player {
        let ty = cy - sh - 2.2 - bob;
        tri(cx - 2.2, ty - 2.2, cx + 2.2, ty - 2.2, cx, ty + 0.5, "#0b142c");
        tri(cx - 1.6, ty - 1.9, cx + 1.6, ty - 1.9, cx, ty, "#60a5fa");
    } else {
        // Player bazooka shoulder-mounted and smoothly rotated to aim angle
        let dx = b.face * cos(w.elev);
        let dy = -sin(w.elev);
        let px_n = -dy;
        let py_n = dx;
        let ox = cx - dx * 2.2;
        let oy = cy - 5.2 - bob - dy * 2.2;
        let ex = cx + dx * 6.8;
        let ey = cy - 5.2 - bob + dy * 6.8;
        // Flared rear exhaust cone
        quad(ox - dx * 1.4 - px_n * 1.35, oy - dy * 1.4 - py_n * 1.35,
             ox - px_n * 0.85, oy - py_n * 0.85,
             ox + px_n * 0.85, oy + py_n * 0.85,
             ox - dx * 1.4 + px_n * 1.35, oy - dy * 1.4 + py_n * 1.35, "#334155");
        // Olive-drab launcher tube
        quad(ox - px_n * 1.15, oy - py_n * 1.15,
             ex - px_n * 1.05, ey - py_n * 1.05,
             ex + px_n * 1.05, ey + py_n * 1.05,
             ox + px_n * 1.15, oy + py_n * 1.15, "#3f5a36");
        // Top metallic highlight along barrel
        line_w(ox + px_n * 0.4, oy + py_n * 0.4, ex + px_n * 0.4, ey + py_n * 0.4, "#84a96c", 0.45);
        // Dark muzzle collar & brass band
        let mx = cx + dx * 5.8;
        let my = cy - 5.2 - bob + dy * 5.8;
        line_w(mx - px_n * 1.25, my - py_n * 1.25, mx + px_n * 1.25, my + py_n * 1.25, "#eab308", 0.85);
        line_w(ex - px_n * 1.2, ey - py_n * 1.2, ex + px_n * 1.2, ey + py_n * 1.2, "#1e293b", 0.9);
    }

    if flash {
        additive(true);
        opacity(0.65);
        ell(cx, cy - 4.8, 4.8, 5.2, "#ffffff");
        additive(false);
        opacity(1.0);
    }
}

export "destructible-terrain" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let radius = number_control("radius", 9);
    let tiles = toggle("tiles");
    let show_mask = toggle("mask");
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        build_level();
        find_sky();
        w.me.x = w.me.home; w.me.y = floor(ground_top(w.me.home));
        w.foe.x = w.foe.home; w.foe.y = floor(ground_top(w.foe.home));
    }
    for i in steps {
        step(tick(replay(w)), radius, tiles);
    }

    if gpu_ready() {
        if !built {
            effect = screen_shader(WORMS_FS);
            sky_tex = gfx::texture2d(960, 600);
            mask_tex = gfx::texture2d(160, 100);
            linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
            built = true;
            mask_dirty = true;
        }
        if !sky_ready {
            sky_ready = gpu_upload_art(sky_tex.id, "bg/worms-sky.webp");
        }
        if mask_dirty {
            pack_mask_texture();
            gfx::update_texture(mask_tex, mask_rgba[..]);
            mask_dirty = false;
        }

        var booms_u = [float4 { 0.0, 0.0, 0.0, 0.0 }; 4];
        for i in 4 {
            let b = w.booms[i];
            let age = sim_time() - b.born;
            if age >= 0 && age < 0.45 {
                let inten = (1.0 - age / 0.45) * (1.0 - age / 0.45);
                booms_u[i] = float4 { b.x as f32, b.y as f32, b.r as f32, inten as f32 };
            }
        }

        let nums = Numbers {
            float4 { time as f32, if show_mask { 1.0 } else { 0.0 },
                     if tiles { 1.0 } else { 0.0 }, if sky_ready { 1.0 } else { 0.0 } },
            booms_u,
        };

        gfx::begin_screen(float4 { 0.16, 0.52, 0.92, 1.0 });
        gfx::bind(effect);
        gfx::bind_texture(gfx::FRAGMENT, 0, sky_tex, linear);
        gfx::bind_texture(gfx::FRAGMENT, 1, mask_tex, linear);
        gfx::uniforms(gfx::FRAGMENT, 0, nums);
        gfx::draw(3);
        gfx::end_pass();
        gpu_present();
    } else {
        draw_image("bg/worms-sky.webp", 0, 0, 160, 100);
    }

    // Flying soil clods and grass tufts thrown up by blasts
    for i in 48 {
        let c = w.chunks[i];
        if c.life > 0 {
            opacity(clamp(c.life * 2.5, 0.0, 1.0));
            ell(c.x, c.y, 1.0, 0.85, if c.grass { "#4ade80" } else { "#8c5230" });
            ell(c.x - 0.2, c.y - 0.2, 0.45, 0.4, if c.grass { "#a3e635" } else { "#b57249" });
        }
    }
    opacity(1.0);

    // Expressive SVG worms with bazooka
    draw_worm(w.foe, false);
    draw_worm(w.me, true);

    // Classic Worms aiming crosshair dots along the bazooka trajectory line
    for k in 3 {
        let reach = 13.5 + k * 4.8;
        let ax = w.me.x + w.me.face * cos(w.elev) * reach;
        let ay = w.me.y - 5.2 - sin(w.elev) * reach;
        opacity(0.85 - k * 0.22);
        ell(ax, ay, 1.0, 1.0, "#0f172a");
        ell(ax, ay, 0.65, 0.65, if k == 2 { "#facc15" } else { WHITE });
    }
    opacity(1.0);

    // Flying bazooka shell with thick smoke trail puffs & fiery rocket tail
    let s = w.shell;
    if s.live {
        for i in 8 {
            if s.tx[i] != 0 {
                let u = i as f64 / 8.0;
                let r = 1.0 + u * 1.8;
                opacity(0.62 * (1.0 - u));
                ell(s.tx[i], s.ty[i], r, r, "#e2e8f0");
            }
        }
        opacity(1.0);
        let ang = atan2(s.vy, s.vx);
        save();
        translate(s.x, s.y);
        rotate(ang);
        // Rocket flame exhaust
        additive(true);
        ell(-2.4, 0.0, 2.0, 1.0, "#ff9900");
        ell(-1.8, 0.0, 1.1, 0.6, "#fff7cc");
        additive(false);
        // Olive rocket body + crimson warhead tip
        round_rect(-1.4, -0.85, 2.8, 1.7, 0.6, "#3f6212");
        tri(1.0, -0.85, 1.0, 0.85, 2.5, 0.0, "#ef4444");
        restore();
    }

    // Dramatic Worms explosion flash, fireball core, billowing smoke & expanding shockwave ring
    for i in 4 {
        let b = w.booms[i];
        let age = sim_time() - b.born;
        if age >= 0 && age < 0.55 {
            let u = age / 0.55;
            if age < 0.22 {
                let fu = age / 0.22;
                additive(true);
                opacity((1.0 - fu) * 0.9);
                radial_glow(b.x, b.y, b.r * (1.5 + fu * 0.9), "#ff9d1c", "#00000000");
                ell(b.x, b.y, b.r * (0.95 + fu * 0.4), b.r * (0.95 + fu * 0.4), "#ff6b1a");
                ell(b.x, b.y, b.r * (0.72 - fu * 0.25), b.r * (0.72 - fu * 0.25), "#fff4b8");
                additive(false);
            }
            // Expanding shockwave ring
            opacity(0.85 * (1.0 - u));
            ring_w(b.x, b.y, b.r * 0.8 + age * 26.0, "#fde047", 1.2 * (1.0 - u) + 0.3);
            // Drifting blast smoke puffs
            for p_k in 5 {
                let pa = p_k * 1.256 + b.born * 3.0;
                let pr = b.r * (0.35 + u * 0.85);
                opacity(0.45 * (1.0 - u));
                ell(b.x + cos(pa) * pr, b.y + sin(pa) * pr - u * 5.0, 2.2 + u * 2.4, 2.0 + u * 2.2, "#cbd5e1");
            }
            opacity(1.0);
        }
    }

    // In the mask view, mark exactly where the shell is reading the bitmap.
    if show_mask && s.live { rect(floor(s.x), floor(s.y), 1, 1, RED); }
}
