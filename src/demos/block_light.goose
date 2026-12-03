namespace block_light_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Light in a block world is a whole number from 0 to 15 stored on every block.
// A torch puts out 14. Each step to a neighbouring open block loses one, and stone stops it.
// No rays: the number simply spreads like water, so it bends round corners for free.
// The CPU does the spreading. The graphics card then draws the blocks, either with each block
// lit by its own number (flat) or by blending the numbers at the four corners (smooth).

let GW = 32;
let GH = 20;
let CELLS = 640;
let LOOP = 24.0;

let AIR = 0;
let STONE = 1;
let ORE = 2;

var base: u8[640] = [0; 640];      // the cave as built
var cave: u8[640] = [0; 640];      // the cave right now, after digging and placing
var torch: u8[640] = [0; 640];
var level: i64[640] = [0; 640];    // the light number of each open block
var picture: u8[2560] = [0; 2560]; // what the graphics card reads: four bytes per block

fn carve(x0: i64, y0: i64, x1: i64, y1: i64) {
    for y in y0..y1 + 1 {
        for x in x0..x1 + 1 { base[y * GW + x] = AIR; }
    }
}

fn build_cave() {
    for i in CELLS {
        base[i] = if (i * 7 + i / GW * 13) % 11 == 0 { ORE } else { STONE };
    }
    // A hall on the left, a long hall on the right, and a corridor with a bend between them.
    carve(3, 3, 11, 9);
    carve(17, 2, 29, 7);
    carve(5, 10, 6, 14);
    carve(5, 13, 27, 14);
    carve(26, 8, 27, 12);
    carve(13, 16, 22, 18);
    carve(17, 15, 18, 15);
    // Pillars, so that there is something to hide behind.
    for y in 5..8 { base[y * GW + 7] = STONE; }
    for y in 4..6 { base[y * GW + 22] = STONE; }
    base[3 * GW + 9] = STONE;
    base[17 * GW + 16] = STONE;
}

// The autopilot's edits: at this time, do this at this block.
// 0 puts a torch down, 1 picks it up, 2 digs the block out, 3 places stone.
struct Edit { t: f64, kind: i64, x: i64, y: i64 }
let EDITS = [
    Edit { 0.5, 0, 4, 9 },
    Edit { 3.0, 0, 14, 14 },
    Edit { 5.5, 0, 26, 7 },
    Edit { 8.0, 2, 12, 5 }, Edit { 8.3, 2, 13, 5 }, Edit { 8.6, 2, 14, 5 }, Edit { 8.9, 2, 15, 5 }, Edit { 9.2, 2, 16, 5 },
    Edit { 12.5, 1, 26, 7 },
    Edit { 14.0, 3, 14, 5 },
    Edit { 16.0, 0, 18, 17 },
    Edit { 18.0, 0, 9, 9 },
    Edit { 20.5, 2, 14, 5 },
];

fn apply_edits(t: f64) {
    for i in CELLS {
        cave[i] = base[i];
        torch[i] = 0;
    }
    for e in EDITS {
        if e.t > t { continue; }
        let i = e.y * GW + e.x;
        if e.kind == 0 { torch[i] = 1; }
        if e.kind == 1 { torch[i] = 0; }
        if e.kind == 2 { cave[i] = AIR; }
        if e.kind == 3 { cave[i] = STONE; torch[i] = 0; }
    }
}

fn is_open(i: i64) -> bool { cave[i] == AIR }

// The whole trick. Torches start at their own level, then the light spreads one level at a time:
// every block holding level n gives n - 1 to each open neighbour that has less.
fn spread(source: i64) {
    for i in CELLS { level[i] = 0; }
    for i in CELLS {
        if torch[i] == 1 && is_open(i) { level[i] = source; }
    }
    var n = source;
    while n > 1 {
        for i in CELLS {
            if level[i] != n { continue; }
            let x = i % GW;
            let y = i / GW;
            if x > 0 && is_open(i - 1) && level[i - 1] < n - 1 { level[i - 1] = n - 1; }
            if x < GW - 1 && is_open(i + 1) && level[i + 1] < n - 1 { level[i + 1] = n - 1; }
            if y > 0 && is_open(i - GW) && level[i - GW] < n - 1 { level[i - GW] = n - 1; }
            if y < GH - 1 && is_open(i + GW) && level[i + GW] < n - 1 { level[i + GW] = n - 1; }
        }
        n = n - 1;
    }
}

// A solid block is lit by the open block it faces, so its brightness is the brightest of its open neighbours.
fn shown_level(i: i64) -> i64 {
    if is_open(i) { return level[i]; }
    let x = i % GW;
    let y = i / GW;
    var best = 0;
    if x > 0 && is_open(i - 1) { best = max(best, level[i - 1]); }
    if x < GW - 1 && is_open(i + 1) { best = max(best, level[i + 1]); }
    if y > 0 && is_open(i - GW) { best = max(best, level[i - GW]); }
    if y < GH - 1 && is_open(i + GW) { best = max(best, level[i + GW]); }
    return best;
}

// One RGBA pixel per block. Red: the light of the block. Green: 0 open, 1 stone, 2 ore, 3 torch.
// Blue: the light its surface shows. Everything is stored times 16, so that 0 to 15 fits a byte.
fn pack_picture() {
    for i in CELLS {
        let kind = if torch[i] == 1 && is_open(i) { 3 } else { cave[i] as i64 };
        picture[i * 4] = (level[i] * 16) as u8;
        picture[i * 4 + 1] = kind as u8;
        picture[i * 4 + 2] = (shown_level(i) * 16) as u8;
        picture[i * 4 + 3] = 255;
    }
}

let BLOCKS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 opts;  // smooth lighting on, numbers on, time
    };
    // One pixel per block, read without blending: see pack_picture in the lesson.
    layout(set = 2, binding = 0) uniform sampler2D grid;

    const vec2 SIZE = vec2(32.0, 20.0);
    // 3 by 5 pixel digits, one bit per pixel, row by row.
    const int DIG[10] = int[10](0x7B6F, 0x2C97, 0x73E7, 0x73CF, 0x5BC9, 0x79CF, 0x79EF, 0x7249, 0x7BEF, 0x7BCF);

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }

    vec4 fetch(vec2 c) { return texture(grid, (clamp(c, vec2(0.0), SIZE - 1.0) + 0.5) / SIZE); }
    // The light a block shows, 0 to 15.
    float shown(vec2 c) { return floor(fetch(c).b * 255.0 / 16.0 + 0.5); }

    float digitBit(int d, vec2 g) {
        if (g.x < 0.0 || g.x > 2.0 || g.y < 0.0 || g.y > 4.0) return 0.0;
        return float((DIG[d] >> (14 - (int(g.y) * 3 + int(g.x)))) & 1);
    }
    float numberMask(vec2 q, int n) {
        if (n >= 10) {
            return max(digitBit(1, floor((q - vec2(1.5, 2.5)) / 1.0)), digitBit(n - 10, floor((q - vec2(5.5, 2.5)) / 1.0)));
        }
        return digitBit(n, floor(q - vec2(3.5, 2.5)));
    }

    void main() {
        vec2 p = uv * SIZE;
        vec2 c = floor(p);
        vec2 f = p - c;
        vec4 here = fetch(c);
        int kind = int(here.g * 255.0 + 0.5);
        bool solid = kind == 1 || kind == 2;

        // Flat: the block's own number. Smooth: blend the four blocks that meet at each corner,
        // then blend between the corners.
        float d11 = shown(c);
        float lit = d11;
        if (opts.x > 0.5) {
            float d00 = shown(c + vec2(-1.0, -1.0));
            float d10 = shown(c + vec2(0.0, -1.0));
            float d20 = shown(c + vec2(1.0, -1.0));
            float d01 = shown(c + vec2(-1.0, 0.0));
            float d21 = shown(c + vec2(1.0, 0.0));
            float d02 = shown(c + vec2(-1.0, 1.0));
            float d12 = shown(c + vec2(0.0, 1.0));
            float d22 = shown(c + vec2(1.0, 1.0));
            float tl = (d00 + d10 + d01 + d11) * 0.25;
            float tr = (d10 + d20 + d11 + d21) * 0.25;
            float bl = (d01 + d11 + d02 + d12) * 0.25;
            float br = (d11 + d21 + d12 + d22) * 0.25;
            lit = mix(mix(tl, tr, f.x), mix(bl, br, f.x), f.y);
        }

        // The block itself: stone with speckle, a duller wall behind the open air.
        vec2 texel = floor(f * 8.0);
        float grain = hash(c * 8.0 + texel);
        vec3 albedo;
        if (solid) {
            albedo = vec3(0.50, 0.48, 0.55) * (0.84 + 0.22 * grain);
            if (kind == 2 && hash(c * 8.0 + texel + 7.0) > 0.8) albedo = vec3(0.95, 0.78, 0.28);
            if (f.x < 0.07 || f.y < 0.07) albedo *= 0.8;
        } else {
            vec2 t4 = floor(f * 4.0);
            albedo = vec3(0.36, 0.29, 0.31) * (0.85 + 0.2 * hash(c * 4.0 + t4 + 3.0));
        }

        // Light to colour: brightness falls off steeply with the number, and the glow is warm.
        float bright = 0.04 + 0.96 * pow(0.86, 15.0 - lit);
        vec3 tint = mix(vec3(0.6, 0.7, 1.0), vec3(1.0, 0.84, 0.58), smoothstep(0.0, 9.0, lit));
        vec3 col = albedo * tint * bright * 1.7;
        if (opts.y > 0.5) col *= 0.7;

        // A torch: a stick and a flame that do not depend on the light.
        if (kind == 3) {
            if (f.x > 0.44 && f.x < 0.56 && f.y > 0.4 && f.y < 0.92) col = vec3(0.45, 0.3, 0.17);
            float flame = 1.0 - smoothstep(0.0, 1.0, length((f - vec2(0.5, 0.3)) * vec2(2.6, 1.7)) * 1.6);
            col = mix(col, vec3(1.0, 0.8 + 0.2 * flame, 0.25), step(0.02, flame));
        }

        // The numbers, with a small shadow so that they read on bright and dark blocks alike.
        if (opts.y > 0.5 && !solid) {
            int n = int(d11 + 0.5);
            vec2 q = f * 10.0;
            float m = numberMask(q, n);
            float sh = numberMask(q - vec2(0.5, 0.5), n);
            float strength = n == 0 ? 0.2 : 1.0;
            col = mix(col, vec3(0.0), sh * 0.75 * strength);
            col = mix(col, vec3(1.0), m * strength);
        }
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { opts: float4 }

var effect = gfx::Pipeline { 0 };
var grid_texture = gfx::Texture { 0 };
var nearest = gfx::Sampler { 0 };
var ready = false;

export "block-light" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !ready {
        effect = screen_shader(BLOCKS);
        grid_texture = gfx::texture2d(GW, GH);
        nearest = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
        build_cave();
        ready = true;
    }
    // Everything is worked out from the time, so scrubbing the timeline is safe.
    apply_edits(time % LOOP);
    // A torch follows the pointer.
    if hover {
        let hx = floor(px / 5.0) as i64;
        let hy = floor(py / 5.0) as i64;
        if hx >= 0 && hy >= 0 && hx < GW && hy < GH && is_open(hy * GW + hx) { torch[hy * GW + hx] = 1; }
    }
    spread(clamp(number_control("torch", 14) as i64, 3, 15));
    pack_picture();
    gfx::update_texture(grid_texture, picture[..]);

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, grid_texture, nearest);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { if toggle("smooth") { 1.0 } else { 0.0 }, if toggle("numbers") { 1.0 } else { 0.0 }, time as f32, 0.0 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
