namespace doom_fire_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Fire from a grid of numbers. Each cell holds a heat from 0 to 36. The bottom row is always
// at full heat. Every step, each cell passes its heat to the cell above it, cooled by a random
// amount and nudged a little sideways. Nothing else: a palette turns the heat into colour.
// The grid is only 128 x 80 on purpose, so every cell shows as a chunky block.

let GW = 128;
let GH = 80;
let TOP = 36;         // the hottest heat, and the number of colours after black
let RATE = 30.0;      // steps per second
let LOOP = 40.0;      // the fire starts over after this long, so scrubbing is repeatable

var heat: i64[10240] = [0; 10240];
var pixels: u8[40960] = [0; 40960];
var palette: u8[111] = [0; 111];
var done = -1;        // how many steps have run since the fire was lit
var rng = 1;
var lit_patches = false;

// Colours for heat 0 to 36: black, then dull red, orange, yellow, and a white-hot tip.
fn make_palette() {
    for h in 37 {
        let t = h / 36.0;
        let r = clamp(t * 3.1, 0.0, 1.0);
        let g = clamp(t * 2.6 - 0.9, 0.0, 1.0);
        let b = clamp(t * 4.2 - 3.2, 0.0, 1.0);
        palette[h * 3] = (14 + 241 * r) as u8;
        palette[h * 3 + 1] = (6 + 249 * g * g) as u8;
        palette[h * 3 + 2] = (6 + 249 * b) as u8;
    }
}

// A small random number generator that always gives the same run, so scrubbing is repeatable.
fn random() -> f64 {
    rng = (rng * 1103515245 + 12345) & 2147483647;
    return ((rng >> 8) % 10000) / 10000.0;
}

// The fuel row. Either lit all the way along, or in six separate patches with gaps between.
fn light(patches: bool) {
    for i in GW * GH { heat[i] = 0; }
    for x in GW {
        let lit = !patches || (x + 4) % 21 < 11;
        heat[(GH - 1) * GW + x] = if lit { TOP } else { 0 };
    }
    rng = 1;
    done = 0;
}

// One step. Every cell hands its heat to the row above it. The cell it lands on is nudged
// sideways, and the heat that arrives is a little lower: that is the cooling.
fn burn(cool: f64, wind: f64) {
    let base = floor(cool * 0.5);
    let chance = cool * 0.5 - base;
    for y in 1..GH {
        for x in GW {
            let below = heat[y * GW + x];
            let drop = base + (if random() < chance { 1.0 } else { 0.0 });
            let nudge = floor(random() * 3) - 1 + floor(wind + random());
            let to = (x + nudge as i64 + GW) % GW;
            heat[(y - 1) * GW + to] = max(0, below - drop as i64);
        }
    }
}

// Raw heat as grey, or the palette's colour for it.
fn colour(raw: bool) {
    for i in GW * GH {
        let h = heat[i];
        if raw {
            let v = (h * 255 / TOP) as u8;
            pixels[i * 4] = v;
            pixels[i * 4 + 1] = v;
            pixels[i * 4 + 2] = v;
        } else {
            pixels[i * 4] = palette[h * 3];
            pixels[i * 4 + 1] = palette[h * 3 + 1];
            pixels[i * 4 + 2] = palette[h * 3 + 2];
        }
        pixels[i * 4 + 3] = (h * 255 / TOP) as u8;
    }
}

// The fire burns behind a ledge in hell. The ledge is a small ray-marched scene drawn with the same
// chunky blocks, and the fire's own colours light it.
let HELL = embed_shader("frag", sculpt::HEAD, """
    layout(set = 2, binding = 0) uniform sampler2D u_fire;    // the grid in colour, with the heat as alpha
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;     // seconds, show raw heat
    };
    const vec2 GRID = vec2(128.0, 80.0);
    const float SHOWN = 68.0;       // rows of the fire above the ledge
    """, sculpt::TOOLS, sculpt::PEOPLE, """
    vec4 flame(vec2 block) { return texelFetch(u_fire, ivec2(clamp(block, vec2(0.0), GRID - 1.0)), 0); }
    float skull(vec3 p) {
        float d = blend(length(p) - 0.20, box(p - vec3(0.0, -0.16, -0.07), vec3(0.10, 0.09, 0.10), 0.04), 0.08);
        vec3 q = vec3(abs(p.x), p.y, p.z);
        d = max(d, 0.075 - length(q - vec3(0.085, -0.03, -0.18)));
        return max(d, 0.035 - length(p - vec3(0.0, -0.11, -0.19)));
    }
    // 1 rock, 2 bone, 3 iron, 4 lava in the cracks. 20 the marine.
    vec2 scene(vec3 p) {
        vec2 hit = vec2(1e5, 0.0);
        near(hit, (p.y + 0.02 - 0.16 * vnoise(p.xz * 2.2) - 0.07 * vnoise(p.xz * 6.0) + smoothstep(1.2, 1.7, p.z) * 1.2) * 0.7, 1.0);
        for (int i = 0; i < 2; i++) {
            float side = i == 0 ? -1.0 : 1.0;
            vec3 q = p - vec3(3.02 * side, 0.0, 0.5);
            if (length(q.xz) > 1.3) { near(hit, length(q.xz) - 1.0, 2.0); continue; }
            // A pillar with skulls set into it.
            float level = floor(q.y / 0.62), a = atan(q.z, q.x) + 0.45 * mod(level, 2.0), w = 0.8975979;
            near(hit, length(q.xz) - 0.52 - 0.05 * sin(q.y * 10.13), 1.0);
            a = mod(a + 1.5707963 + 0.5 * w, w) - 0.5 * w;
            float r = length(q.xz);
            near(hit, skull(vec3(r * sin(a), q.y - (level + 0.5) * 0.62, 0.56 - r * cos(a)) * 0.95) * 0.85, 2.0);
            near(hit, can(q - vec3(0.0, 0.10, 0.0), 0.80, 0.16, 0.05), 1.0);
            // A chain hangs from above.
            vec3 c = p - vec3(1.95 * side, 0.0, 0.7);
            float n = floor(c.y / 0.17);
            c.y = mod(c.y, 0.17) - 0.085;
            if (mod(n, 2.0) > 0.5) c.xz = c.zx;
            near(hit, max(length(vec2(length(vec2(c.x, max(abs(c.y) - 0.05, 0.0))) - 0.045, c.z)) - 0.018, 2.35 - 0.25 * side - p.y), 3.0);
        }
        // Bones at the foot of the pillars.
        for (int i = 0; i < 5; i++) {
            float h = hash11(float(i) + 4.0);
            vec3 q = p - vec3((i < 3 ? -2.0 : 1.7) + 0.42 * float(i % 3), 0.22, -0.35 + 0.5 * h);
            if (length(q) > 0.6) { near(hit, length(q) - 0.4, 2.0); continue; }
            q.xz = turn(h * 5.0 - 2.5) * q.xz;
            near(hit, skull(q), 2.0);
        }
        vec3 q = p - vec3(-0.55, 0.12, 0.35);
        q.xz = turn(-1.15) * q.xz;
        armed = true;
        person(hit, q, 0.7, 0.30, false, 20.0);
        // Helmet and shoulder plates.
        near(hit, egg(q - vec3(0.05, 1.67, 0.0), vec3(0.165, 0.175, 0.150)), 22.0);
        near(hit, max(egg(vec3(q.x, q.y, abs(q.z)) - vec3(0.0, 1.42, 0.22), vec3(0.14, 0.11, 0.12)), -1.0), 22.0);
        near(hit, box(q - vec3(-0.20, 1.24, 0.0), vec3(0.07, 0.17, 0.14), 0.03), 22.0);
        return hit;
    }
    """, sculpt::RAYS, """
    void main() {
        vec2 block = floor(uv * GRID);
        bool raw = u_time.y > 0.5;
        vec2 cell = vec2(block.x, block.y + GRID.y - SHOWN);
        vec4 f = flame(cell);
        if (cell.y > GRID.y - 1.0) f = vec4(0.0);
        // Behind the thinnest flames: a red sky and a fortress.
        vec2 s = (block / GRID - vec2(0.5, 0.0)) * vec2(1.6, 1.0);
        float haze = fbm(s * vec2(3.0, 6.0) + vec2(u_time.x * 0.02, 0.0));
        vec3 back = mix(vec3(0.10, 0.012, 0.02), vec3(0.34, 0.055, 0.03), smoothstep(0.35, 0.75, haze) * 0.8 + 0.25 * s.y);
        float tower = 0.40 - 0.16 * step(abs(s.x - 0.12), 0.055) - 0.08 * step(abs(s.x - 0.12), 0.15) - 0.10 * step(abs(s.x + 0.33), 0.04) - 0.04 * step(0.5, fract(s.x * 18.0));
        tower -= 0.10 * max(0.0, 1.0 - abs(s.x - 0.12) / 0.05) + 0.08 * max(0.0, 1.0 - abs(s.x + 0.33) / 0.035);
        if (s.y > tower) back = vec3(0.035, 0.006, 0.014);
        vec3 col = raw ? f.rgb : mix(back, f.rgb, smoothstep(0.02, 0.30, f.a));

        vec2 at = (block + 0.5) / GRID;
        vec3 o = vec3(0.0, 1.28, -5.4), d = looking(at, 0.02, 1.50);
        vec2 hit = march(o, d, 3.2, 8.5, 90);
        if (hit.y > 0.5) {
            vec3 p = o + d * hit.x, n = facing(p, 0.01), paint = vec3(0.2);
            float kind = hit.y;
            if (kind < 1.5) paint = mix(vec3(0.20, 0.11, 0.10), vec3(0.36, 0.22, 0.17), vnoise(p.xz * 5.0 + p.y * 7.0));
            else if (kind < 2.5) paint = vec3(0.66, 0.52, 0.38);
            else if (kind < 3.5) paint = vec3(0.24, 0.22, 0.24);
            else if (kind > 21.5 && kind < 22.5) paint = vec3(0.24, 0.40, 0.17);
            else if (kind > 25.5) paint = vec3(0.12, 0.12, 0.14);
            else paint = kind < 20.5 ? vec3(0.18, 0.28, 0.13) : vec3(0.26, 0.21, 0.15);
            // The light is read from the fire itself, right behind this place.
            vec3 light = vec3(0.0);
            for (int i = 0; i < 9; i++) {
                vec4 g = flame(vec2(block.x + 7.0 * float(i % 3 - 1), GRID.y - 6.0 - 14.0 * float(i / 3)));
                light += g.rgb * g.rgb * g.a;
            }
            light /= 9.0;
            float behind = pow(1.0 - max(dot(n, -d), 0.0), 2.0);
            vec3 lit = light * (0.9 * max(dot(n, normalize(vec3(0.0, 0.55, 0.85))), 0.0) + 1.1 * behind) * 3.2;
            lit += vec3(0.30, 0.12, 0.20) * max(dot(n, normalize(vec3(-0.5, 0.6, -0.7))), 0.0) + vec3(0.06, 0.03, 0.05);
            col = paint * lit * (kind < 1.5 ? 0.26 : kind < 2.5 ? 0.62 : 1.0) * (0.5 + 0.5 * corners(p, n, 0.08));
            float crack = smoothstep(0.05, 0.0, abs(vnoise(p.xz * 2.6 + 3.0) - 0.5));
            if (kind < 1.5 && n.y > 0.5) col += vec3(1.5, 0.30, 0.02) * crack * 0.6;
            col = film(col * 1.4);
            if (raw) col = vec3(dot(col, vec3(0.30, 0.59, 0.11))) * 0.45;
            else col = floor(col * 14.0 + 0.5) / 14.0;
        }
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { u_time: float4 }
var effect = gfx::Pipeline { 0 };
var grid_picture = gfx::Texture { 0 };
var sharp = gfx::Sampler { 0 };

// The key: the 37 heats from 0 to 36 as a strip of cells, in the colour they are drawn with.
var key_px: u8[148] = [0; 148];
fn draw_key(raw: bool) {
    for h in 37 {
        for c in 3 { key_px[h * 4 + c] = if raw { (h * 255 / TOP) as u8 } else { palette[h * 3 + c] }; }
        key_px[h * 4 + 3] = 255;
    }
    round_rect(3, 3, 64, 12, 2, "rgba(10,4,8,0.82)");
    save();
    translate(6, 5.6);
    scale(58.0 / 37, 3);
    pixel_buffer(key_px[..], 37, 1);
    restore();
    label("0", 6, 9.8, "#ffd9b0", 3.4);
    label("HEAT", 35, 9.8, "#ffd9b0", 3.4, 1);
    label("36", 64, 9.8, "#ffd9b0", 3.4, 2);
}

export "doom-fire" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if palette[3] == 0 { make_palette(); }
    let cool = number_control("cool", 1.3);
    let wind = number_control("wind", 0);
    let raw = toggle("raw");
    let target = floor((time % LOOP) * RATE) as i64;
    let patches = toggle("patches");
    if done < 0 || target < done || patches != lit_patches { light(patches); }
    lit_patches = patches;
    while done < target {
        burn(cool, wind);
        done += 1;
    }
    colour(raw);
    if !gpu_ready() { return; }
    if effect.id == 0 {
        effect = screen_shader(HELL);
        grid_picture = gfx::texture2d(GW, GH);
        sharp = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
    }
    gfx::update_texture(grid_picture, pixels[..]);
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, grid_picture, sharp);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers { float4 { time as f32, if raw { 1.0 } else { 0.0 }, 0.0, 0.0 } });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
    draw_key(raw);
}
