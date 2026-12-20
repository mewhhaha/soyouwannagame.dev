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
        vec4 opts;  // smooth lighting on, numbers on, unused, wall projection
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
        // Orthographic ray through the cave. A wall is one block tall. Test
        // its roof first, then its front face, then the unobstructed floor.
        float tilt = opts.w;
        vec2 ground = uv * SIZE - vec2(0, tilt*0.5);
        vec2 roof = ground + vec2(0, tilt);
        vec2 c = floor(roof);
        int kind = int(fetch(c).g * 255.0 + 0.5);
        bool top = kind == 1 || kind == 2;
        if (!top) {
            c = floor(ground);
            kind = int(fetch(c).g * 255.0 + 0.5);
        }
        bool solid = kind == 1 || kind == 2;
        vec2 f = fract(ground);
        if (top) f = fract(roof);
        else if (solid) f.y = (f.y - 1.0 + tilt) / tilt;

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

        vec2 pixel = floor(f * 12.0);
        float grain = hash(c * 12.0 + pixel);
        float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
        float rock = 0.78 + 0.3*hash(c) + grain*0.1;
        vec3 col = vec3(0.085,0.10,0.18)*rock;
        if (solid) {
            col = mix(vec3(0.135,0.13,0.24), vec3(0.32,0.37,0.54), hash(c))*rock;
            if (kind == 2) {
                vec2 gem = mod(pixel, 6.0) - 2.5;
                if (abs(gem.x) + abs(gem.y) < 2.7 && hash(c + floor(pixel/6.0)) > 0.25)
                    col = mix(vec3(0.04,0.53,0.79), vec3(0.58,1.0,1.0), step(gem.y,0.0));
            }
            if (edge < 0.09) col *= (f.y < 0.09 || f.x < 0.09) ? 1.32 : 0.52;
            if (!top) col *= vec3(0.43,0.37,0.55);
        } else {
            if (edge < 0.035) col *= 0.65;
            if (hash(c + floor(pixel/3.0)) > 0.84) col += 0.025;
        }
        // Keep enough cool ambient fill to distinguish unlit stone from air.
        float warm = pow(lit/15.0, 1.8);
        col += vec3(1.48,0.62,0.12)*warm*rock;
        if (kind == 3) col += vec3(1.0,0.51,0.15)*exp(-length(f-0.5)*3.0);
        if (!solid && opts.y > 0.5) col *= 0.68;

        // The numbers, with a small shadow so that they read on bright and dark blocks alike.
        if (opts.y > 0.5 && !solid && kind != 3 && d11 > 0.0) {
            int n = int(d11 + 0.5);
            // Centre labels in the visible area between raised walls.
            float below = fetch(c + vec2(0,1)).g*255.0;
            float lost = (below>0.5 && below<2.5) ? tilt : 0.0;
            vec2 q = vec2(f.x, (f.y-0.5+lost*0.5)/min(1.0,1.8*(1.0-lost))+0.5)*10.0;
            float m = numberMask(q, n);
            float sh = numberMask(q - vec2(0.5, 0.5), n);
            float strength = smoothstep(0.0,4.0,d11);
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
    let tilt = number_control("tilt", 0.5);
    // A torch follows the pointer.
    if hover {
        let hx = floor(px / 5.0) as i64;
        let hy = floor(py / 5.0 - tilt*0.5) as i64;
        if hx >= 0 && hy >= 0 && hx < GW && hy < GH && is_open(hy * GW + hx) { torch[hy * GW + hx] = 1; }
    }
    spread(clamp(number_control("torch", 14) as i64, 3, 15));
    pack_picture();
    gfx::update_texture(grid_texture, picture[..]);

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, grid_texture, nearest);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { if toggle("smooth") { 1.0 } else { 0.0 }, if toggle("numbers") { 1.0 } else { 0.0 }, 0.0, tilt as f32 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
    for i in CELLS {
        if torch[i] == 0 { continue; }
        let x = (i%GW)*5.0 + 2.5;
        let y = (i/GW)*5.0 + 3.5 + tilt*2.5;
        line_w(x, y, x, y - 3, "#311621", 1.4);
        fire_frame(x, y - 5, 9, time*12 + i, false);
    }
}
