namespace trailing_hair_lesson;
import stage;
import kit;
import std;
import math;
import gfx;

// Authentic Celeste-inspired 320x200 pixel-art procedural hair lesson (3x integer pixels on 960x600!).
// The hair has no animation frames: it is a chain of pixel-snapped circles pinned to the back of
// Climber's head. Every node eases toward the node ahead of it and is clamped within SEG, then
// rendered with Celeste's iconic unified 1-pixel outline pass around the entire flowing silhouette!

let RUN = 70.0;
let JUMP = 150.0;
let GRAVITY = 420.0;
let LOOP = 14.0;
let SEG = 1.85;          // max distance (stage units = 3.7 native pixels) between consecutive hair circles
let MAXN = 12;

let LEVEL = [Solid { 0, 76, 52, 24 }, Solid { 92, 76, 68, 24 }];

// ---- PIXEL-PERFECT 320x200 CELESTE WEBGL2 FRAGMENT SHADER ----
let CELESTE_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 2, binding = 0) uniform sampler2D u_bg;   // 320x200 Mount Celeste pixel art backdrop
    layout(set = 2, binding = 1) uniform sampler2D u_spr;  // 256x32  8-frame 32x32 Climber pixel sheet

    layout(set = 3, binding = 0) uniform Params {
        vec4 u_time;       // time, sim_time, air_glow (0/1), hair_count
        vec4 u_player;     // px_foot_x, px_foot_y, facing (+1/-1), spr_frame (0..7)
        vec4 u_flags;      // bones_mode (0/1), on_ground (0/1), 0, 0
        vec4 u_hair[12];   // snapped pixel cx, cy, radius_px, 0
        vec4 u_puffs[16];  // px, py, size_px, alpha (0 if inactive)
    };

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float bayer4(ivec2 p) {
        int x = p.x & 3;
        int y = p.y & 3;
        int idx = y * 4 + x;
        int m[16] = int[16](
             0,  8,  2, 10,
            12,  4, 14,  6,
             3, 11,  1,  9,
            15,  7, 13,  5
        );
        return (float(m[idx]) + 0.5) / 16.0;
    }

    // Check if integer pixel center q falls inside any circle in the procedural hair chain!
    int hit_hair(vec2 q, int cnt) {
        for (int i = 0; i < 12; i++) {
            if (i >= cnt) break;
            vec2 c = u_hair[i].xy;
            float r = u_hair[i].z;
            vec2 d = q - c;
            if (dot(d, d) <= r * r) return i;
        }
        return -1;
    }

    // Crisp 8x8 pixel-art Forsaken City stone cliff + snowdrift cap + hanging pixel icicles!
    bool eval_cliff(ivec2 p, int x0, int x1, int top_y, bool is_left, out vec3 out_col) {
        // Scalloped snow lip profile (1..2 px organic wave along top, drooping 3..6 px down front!)
        int local_x = p.x - x0;
        int w = x1 - x0;
        if (p.x < x0 - 1 || p.x > x1 || p.y < top_y - 2) return false;

        float wave = sin(float(p.x) * 0.38) * 1.4 + cos(float(p.x) * 0.19) * 1.1;
        int snow_bot = top_y + 5 + int(floor(wave + 0.5));
        int snow_top = top_y - 1;

        // Tiny hanging pixel icicles spaced cleanly beneath the snow lip!
        int ic_phase = (p.x + 5) % 18;
        int ic_len = (ic_phase == 0) ? 6 : ((ic_phase == 1 || ic_phase == 17) ? 3 : 0);
        if (p.x >= x0 + 3 && p.x < x1 - 3 && p.y > snow_bot && p.y <= snow_bot + ic_len) {
            if (p.y == snow_bot + ic_len || (ic_phase != 0 && p.y == snow_bot + ic_len)) {
                out_col = vec3(0.48, 0.72, 0.94);
            } else {
                out_col = (ic_phase == 0) ? vec3(0.84, 0.96, 1.0) : vec3(0.62, 0.84, 0.98);
            }
            return true;
        }

        if (p.x < x0 || p.x >= x1 || p.y < snow_top) return false;

        // Crisp 1px outer cliff outline facing the chasm and top snow edge!
        bool on_chasm_edge = is_left ? (p.x == x1 - 1) : (p.x == x0);
        if (p.y == snow_top || (on_chasm_edge && p.y >= snow_top)) {
            out_col = vec3(0.06, 0.05, 0.12);
            return true;
        }

        // Crisp Celeste pixel-art snowdrift cap!
        if (p.y <= snow_bot) {
            if (p.y == snow_bot) {
                out_col = vec3(0.11, 0.14, 0.28); // crisp 1px dark snow underside lip
            } else if (p.y <= top_y + 1) {
                out_col = vec3(0.95, 0.98, 1.0);  // pure bright snow crest
            } else if (p.y <= top_y + 3) {
                out_col = vec3(0.76, 0.88, 0.98); // mid alpine snow
            } else {
                out_col = vec3(0.46, 0.65, 0.88); // cool glacier-blue shadow band
            }
            return true;
        }

        // Authentic 8x8 tiled Forsaken-City indigo stone masonry blocks!
        int ry = p.y - (top_y + 4);
        int row = ry / 8;
        int ly = ry - row * 8;
        int sx = p.x + ((row & 1) * 6);
        int col_i = sx / 12;
        int lx = sx - col_i * 12;

        // Drop shadow directly below snowdrift lip
        if (p.y == snow_bot + 1) {
            out_col = vec3(0.08, 0.09, 0.20);
            return true;
        }

        // 1px dark pixel mortar crevices between stone blocks
        if (ly == 7 || lx == 0) {
            out_col = vec3(0.07, 0.08, 0.18);
            return true;
        }

        float h_blk = hash12(vec2(float(col_i * 17 + row * 31), float(row * 13)));
        vec3 stone = (h_blk < 0.33) ? vec3(0.15, 0.18, 0.36)
                   : (h_blk < 0.66) ? vec3(0.19, 0.23, 0.44)
                                    : vec3(0.12, 0.15, 0.30);

        // Top-left 1px moonlit chisel highlight on each brick + subtle rock grain
        if (ly == 0 || (lx == 1 && ly < 5)) {
            stone += vec3(0.09, 0.11, 0.18);
        } else if (ly == 6 || lx == 11) {
            stone *= 0.78;
        }
        // Subtle 1px cliff-side rim lighting along the chasm drop!
        int dist_chasm = is_left ? (x1 - 1 - p.x) : (p.x - x0);
        if (dist_chasm == 1) {
            stone += vec3(0.14, 0.20, 0.34);
        } else if (dist_chasm == 2) {
            stone += vec3(0.06, 0.09, 0.18);
        }

        // Subtle vertical depth darkening toward bottom of screen
        float depth_d = clamp(float(p.y - top_y) / 56.0, 0.0, 1.0);
        out_col = stone * (1.0 - depth_d * 0.35);
        return true;
    }

    void main() {
        // Exact integer native Celeste pixel coordinate (320 x 200 -> exact 3x3 blocks on 960x600!)
        ivec2 p = ivec2(floor(uv * vec2(320.0, 200.0)));
        p = clamp(p, ivec2(0), ivec2(319, 199));
        vec2 q = vec2(p) + 0.5;

        float time     = u_time.x;
        bool air_glow  = u_time.z > 0.5;
        int hair_cnt   = int(u_time.w + 0.5);
        bool bones_on  = u_flags.x > 0.5;
        bool on_ground = u_flags.y > 0.5;

        // 1. Crisp native 320x200 Mount Celeste pixel-art night backdrop!
        vec3 col = texelFetch(u_bg, p, 0).rgb;

        // Subtle ordered-dither alpine mist rising from the chasm gap (x: 104..184)
        if (p.x >= 96 && p.x <= 192 && p.y >= 136) {
            float mx = 1.0 - abs(float(p.x) - 144.0) / 48.0;
            float my = clamp((float(p.y) - 136.0) / 64.0, 0.0, 1.0);
            float mist = mx * my * 0.45;
            if (mist > bayer4(p)) {
                col = mix(col, vec3(0.46, 0.60, 0.86), 0.38);
            }
        }

        // 2. Background drifting 1x1 & 2x2 crisp pixel snowflakes!
        for (int s = 0; s < 26; s++) {
            float fs = float(s);
            int layer = s % 3;
            float spd_x = 18.0 + float(layer) * 11.0;
            float spd_y = 12.0 + float(layer) * 7.5;
            int sx = 324 - int(mod(fs * 57.3 + time * spd_x, 328.0));
            int sy = int(mod(fs * 33.7 + time * spd_y + sin(time * 1.6 + fs) * 3.5, 200.0));
            int sz = (layer == 0) ? 2 : 1;
            if (p.x >= sx && p.x < sx + sz && p.y >= sy && p.y < sy + sz) {
                col = (layer == 2) ? vec3(0.58, 0.72, 0.90) : vec3(0.92, 0.97, 1.0);
            }
        }

        // 3. Cozy pixel-art Mountaineering Trail Lantern on right cliff (post x=276, base y=151)
        int lan_x = 269;
        int lan_y = 132;
        float flick = 0.88 + 0.12 * sin(time * 8.5);
        // Ordered Bayer-dithered golden sanctuary lantern glow halo!
        float dl = length(q - vec2(float(lan_x), float(lan_y)));
        float glow_s = exp(-dl * dl / (260.0 * flick)) * 0.62;
        if (glow_s > bayer4(p) * 0.75) {
            col = mix(col, vec3(1.0, 0.78, 0.34), clamp(glow_s * 1.15, 0.0, 0.55));
        }
        // Wooden trail post & crossarm (1px crisp outline)
        bool in_post = (p.x >= 275 && p.x <= 277 && p.y >= 125 && p.y <= 152)
                    || (p.x >= 268 && p.x <= 277 && p.y >= 126 && p.y <= 127)
                    || (p.x == 269 && p.y >= 128 && p.y <= 129);
        if (in_post) {
            col = (p.x == 275 || p.y == 126) ? vec3(0.36, 0.27, 0.40) : vec3(0.22, 0.16, 0.28);
        }
        // Lantern iron housing & warm pixel candle flame!
        if (abs(p.x - lan_x) <= 2 && abs(p.y - lan_y) <= 3) {
            if (abs(p.x - lan_x) == 2 || abs(p.y - lan_y) == 3) {
                col = vec3(0.11, 0.09, 0.18);
            } else if (abs(p.x - lan_x) <= 1 && abs(p.y - lan_y) <= 1) {
                col = (p.x == lan_x && p.y == lan_y) ? vec3(1.0, 0.99, 0.88) : vec3(1.0, 0.82, 0.34);
            } else {
                col = vec3(0.86, 0.50, 0.22);
            }
        }

        // 4. Pixel-Art Forsaken City Snow Cliffs!
        vec3 cliff_c;
        if (eval_cliff(p, 0, 104, 152, true, cliff_c) || eval_cliff(p, 184, 320, 152, false, cliff_c)) {
            col = cliff_c;
            // Warm pixel lantern light spill onto the snow directly below lantern!
            if (p.y >= 151 && p.y <= 157 && abs(p.x - lan_x) < 18) {
                float ls = (1.0 - abs(float(p.x - lan_x)) / 18.0) * 0.45 * flick;
                if (ls > bayer4(p) * 0.5) col = mix(col, vec3(1.0, 0.85, 0.48), 0.35);
            }
        }

        // 5. Ground contact pixel shadow beneath Climber's boots!
        int foot_x = int(floor(u_player.x + 0.5));
        int foot_y = int(floor(u_player.y + 0.5));
        if (on_ground && p.y >= foot_y - 1 && p.y <= foot_y + 1 && abs(p.x - foot_x) <= 7) {
            int dx_s = abs(p.x - foot_x);
            if ((p.y == foot_y && dx_s <= 6) || dx_s <= 4) {
                col *= 0.55;
            }
        }

        // 6. AUTHENTIC CELESTE PROCEDURAL PIXEL-ART HAIR (Unified 1-Pixel Outline + Flat Pixel Fill!)
        int h_hit = hit_hair(q, hair_cnt);
        bool h_outline = false;
        if (h_hit < 0) {
            if (hit_hair(q + vec2(-1.0, 0.0), hair_cnt) >= 0 ||
                hit_hair(q + vec2( 1.0, 0.0), hair_cnt) >= 0 ||
                hit_hair(q + vec2( 0.0,-1.0), hair_cnt) >= 0 ||
                hit_hair(q + vec2( 0.0, 1.0), hair_cnt) >= 0) {
                h_outline = true;
            }
        }
        float hair_a = bones_on ? 0.42 : 1.0;
        if (h_outline) {
            vec3 ink_c = air_glow ? vec3(0.07, 0.16, 0.30) : vec3(0.08, 0.05, 0.13);
            col = mix(col, ink_c, hair_a);
        } else if (h_hit >= 0) {
            // Crisp 3-tone Celeste pixel hair palette (vivid crimson <-> dash-cyan!)
            bool top_rim = hit_hair(q + vec2(0.0, -1.0), hair_cnt) < 0;
            bool bot_sh  = hit_hair(q + vec2(0.0,  2.0), hair_cnt) < 0;
            vec3 h_main = air_glow ? vec3(0.16, 0.86, 0.96) : vec3(0.92, 0.17, 0.33);
            vec3 h_hi   = air_glow ? vec3(0.68, 0.98, 1.00) : vec3(1.00, 0.52, 0.64);
            vec3 h_lo   = air_glow ? vec3(0.10, 0.56, 0.80) : vec3(0.68, 0.10, 0.24);
            vec3 hc = top_rim ? h_hi : (bot_sh ? h_lo : h_main);
            col = mix(col, hc, hair_a);
        }

        // 7. HAND-CRAFTED 32x32 PIXEL-ART CLIMBER SPRITE (drawn cleanly in front of trailing hair!)
        int facing = (u_player.z >= 0.0) ? 1 : -1;
        int frame  = clamp(int(floor(u_player.w + 0.5)), 0, 7);
        int sx_rel = p.x - (foot_x - 16);
        int sy_rel = p.y - (foot_y - 31);
        if (sx_rel >= 0 && sx_rel < 32 && sy_rel >= 0 && sy_rel < 32) {
            int tx = (facing > 0) ? sx_rel : (31 - sx_rel);
            vec4 sp = texelFetch(u_spr, ivec2(frame * 32 + tx, sy_rel), 0);
            if (sp.a > 0.5) {
                vec3 sc = sp.rgb;
                // Dynamically shift Climber's bangs from crimson -> electric Celeste cyan during high leaps!
                if (air_glow && sc.r > 0.62 && sc.g < 0.58 && sc.b < 0.68 && (sc.r - sc.g) > 0.26) {
                    if (sc.r > 0.95 && sc.g > 0.45) sc = vec3(0.68, 0.98, 1.00);
                    else if (sc.r > 0.80) sc = vec3(0.16, 0.86, 0.96);
                    else sc = vec3(0.10, 0.56, 0.80);
                }
                // Keep outer face/bang outline seamless when overlapping hair root!
                col = sc;
            }
        }

        // 8. Crisp square pixel snow puffs bursting on jump & landing!
        for (int k = 0; k < 16; k++) {
            float pa = u_puffs[k].w;
            if (pa <= 0.01) continue;
            vec2 pc = u_puffs[k].xy;
            float pr = u_puffs[k].z;
            if (abs(q.x - pc.x) <= pr && abs(q.y - pc.y) <= pr) {
                if (pa > bayer4(p) * 0.55) {
                    col = mix(col, vec3(0.92, 0.97, 1.0), 0.92);
                }
            }
        }

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct CelesteU {
    u_time: float4,
    u_player: float4,
    u_flags: float4,
    u_hair: float4[12],
    u_puffs: float4[16],
}

struct Puff { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, born: f64 = -9 }

struct World {
    body: Body = Body { x: 14, y: 76, w: 10, h: 16 },
    hx: f64[12] = [14.0; 12],
    hy: f64[12] = [65.5; 12],
    dir: f64 = 1,
    wait: f64 = 0.8,
    was_ground: bool = true,
    puffs: Puff[16] = [Puff {}; 16],
    phead: i64 = 0,
}

var w = World {};
var gpu_built = false;
var r_bg = false;
var r_spr = false;
var bg_tex = gfx::Texture { 0 };
var spr_tex = gfx::Texture { 0 };
var near_smp = gfx::Sampler { 0 };
var celeste_pipe = gfx::Pipeline { 0 };

// Exact hair root pinned seamlessly behind pixel-art Climber's crown!
fn root_x() -> f64 { return w.body.x - w.body.facing * 1.5; }
fn root_y() -> f64 { return w.body.y - 9.7; }

fn reset_hair() {
    for i in MAXN {
        w.hx[i] = root_x();
        w.hy[i] = root_y();
    }
}

fn spawn_snow_burst(x: f64, y: f64, spread: f64) {
    let t = sim_time();
    for k in 5 {
        let fk = (k as f64) - 2.0;
        w.puffs[w.phead] = Puff {
            x: x + fk * 1.2,
            y: y - 0.6,
            vx: fk * spread,
            vy: -13.0 - abs(fk) * 4.5,
            born: t,
        };
        w.phead = (w.phead + 1) % 16;
    }
}

fn replay() -> Input {
    let b = w.body;
    if w.wait > 0 { return Input {}; }
    var jump = false;
    if b.ground && b.vx * w.dir > 30 {
        let gap = if w.dir > 0 { 44.0 } else { 100.0 };
        if abs(b.x - gap) < 0.6 { jump = true; }
        if abs(b.x - 122.0) < 0.6 { jump = true; }
    }
    return Input { x: w.dir, jump: jump };
}

fn step(ctrl: Pad) {
    var b .= w.body;
    let prev_g = b.ground;
    if !playing() {
        if w.wait > 0 {
            w.wait -= STEP;
            if w.wait <= 0 && (b.x > 140 || b.x < 14) { w.dir = -w.dir; }
        } else if w.dir > 0 && b.x > 141 {
            w.wait = 0.9;
        } else if w.dir < 0 && b.x < 14 {
            w.wait = 0.9;
        }
    }
    b.vx = approach(b.vx, ctrl.x * RUN, 900 * STEP);
    var jumped = false;
    if ctrl.jump_pressed && b.ground {
        b.vy = -JUMP;
        jumped = true;
    }
    b.vy += GRAVITY * STEP;
    move_body(b, LEVEL[..], STEP);
    if b.x > 155 { b.x = 155; }
    if b.x < 5 { b.x = 5; }
    if b.y > 140 { w = World {}; reset_hair(); return; }

    if jumped {
        spawn_snow_burst(b.x, b.y, 12.0);
    } else if !prev_g && b.ground {
        spawn_snow_burst(b.x, b.y, 16.0);
    }
    w.was_ground = b.ground;

    // Follow-the-leader procedural hair chain!
    let rest_x = -b.facing * 0.46 * SEG;
    let rest_y = 0.88 * SEG;
    w.hx[0] = root_x();
    w.hy[0] = root_y();
    for i in 1..MAXN {
        let px = w.hx[i - 1];
        let py = w.hy[i - 1];
        let nx = w.hx[i] + (px + rest_x - w.hx[i]) * 0.30;
        let ny = w.hy[i] + (py + rest_y - w.hy[i]) * 0.30;
        let dx = nx - px;
        let dy = ny - py;
        let d = max(hypot(dx, dy), 0.0001);
        let k = min(1.0, SEG / d);
        w.hx[i] = px + dx * k;
        w.hy[i] = py + dy * k;
    }
}

fn static_x(i: i64) -> f64 { return root_x() - w.body.facing * 0.85 * SEG * (i as f64); }
fn static_y(i: i64) -> f64 { return root_y() + 0.50 * SEG * (i as f64); }

fn pick_climber_frame(t: f64) -> i64 {
    let b = w.body;
    if !b.ground {
        return if b.vy < 18.0 { 6 } else { 7 };
    }
    if abs(b.vx) > 6.0 {
        return 2 + ((floor(t * 11.0) as i64) % 4);
    }
    return (floor(t * 2.2) as i64) % 2;
}

export "trailing-hair" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }

    let count = clamp(number_control("segments", 8) as i64, 1, MAXN);
    let follow = toggle("follow");
    let bones = toggle("bones");

    if !gpu_built {
        bg_tex = gfx::texture2d(320, 200);
        spr_tex = gfx::texture2d(256, 32);
        near_smp = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
        celeste_pipe = gfx::pipeline(SCREEN_VS, CELESTE_FS, gfx::PipelineDesc {
            depth_test: false,
            depth_write: false,
            ..
        });
        if celeste_pipe.id == 0 { gpu_complain(); }
        gpu_built = true;
    }
    if !r_bg  { r_bg  = gpu_upload_art(bg_tex.id, "bg/celeste-pixel-bg.png"); }
    if !r_spr { r_spr = gpu_upload_art(spr_tex.id, "sprites/climber-strip.webp"); }

    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; reset_hair(); }
    for i in steps {
        step(tick(replay()));
    }

    let st = sim_time();
    let b = w.body;
    let air_glow = !b.ground && b.vy < -25.0;
    let spr_frame = pick_climber_frame(st);

    // Pack pixel-snapped hair circles (native 320x200 coordinates!)
    var hair_u = [float4 { 0.0, 0.0, 0.0, 0.0 }; 12];
    let denom = max((count as f64) - 1.0, 1.0);
    for i in MAXN {
        if i < count {
            let hx_s = if follow { w.hx[i] } else { static_x(i) };
            let hy_s = if follow { w.hy[i] } else { static_y(i) };
            let t = (i as f64) / denom;
            // Snapped to exact integer pixels on 320x200 (authentic Celeste pixel-hair snapping!)
            let cx_px = floor(hx_s * 2.0 + 0.5) + 0.5;
            let cy_px = floor(hy_s * 2.0 + 0.5) + 0.5;
            let rad_px = 5.0 - 2.6 * t;
            hair_u[i] = float4 { cx_px as f32, cy_px as f32, rad_px as f32, 1.0 };
        }
    }

    // Pack active pixel snow puffs
    var puff_u = [float4 { 0.0, 0.0, 0.0, 0.0 }; 16];
    for i in 16 {
        let p = w.puffs[i];
        let age = st - p.born;
        if age >= 0.0 && age < 0.36 {
            let u = age / 0.36;
            let px_p = floor((p.x + p.vx * age) * 2.0 + 0.5) + 0.5;
            let py_p = floor((p.y + p.vy * age + 42.0 * age * age) * 2.0 + 0.5) + 0.5;
            let sz_p = max(1.0, floor((1.0 - u) * 2.0 + 0.5));
            puff_u[i] = float4 { px_p as f32, py_p as f32, sz_p as f32, (1.0 - u) as f32 };
        }
    }

    gfx::begin_screen(float4 { 0.05, 0.04, 0.12, 1.0 });
    gfx::bind(celeste_pipe);
    gfx::bind_texture(gfx::FRAGMENT, 0, bg_tex, near_smp);
    gfx::bind_texture(gfx::FRAGMENT, 1, spr_tex, near_smp);
    gfx::uniforms(gfx::FRAGMENT, 0, CelesteU {
        float4 { time as f32, st as f32, if air_glow { 1.0 } else { 0.0 }, count as f32 },
        float4 { (b.x * 2.0) as f32, (b.y * 2.0) as f32, b.facing as f32, spr_frame as f32 },
        float4 { if bones && follow { 1.0 } else { 0.0 }, if b.ground { 1.0 } else { 0.0 }, 0.0, 0.0 },
        hair_u,
        puff_u,
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    // Crisp geometric constraint visualizer when "Show the chain" is toggled ON!
    if bones && follow {
        for j in 1..count {
            opacity(0.68);
            ring_w(w.hx[j - 1], w.hy[j - 1], SEG, "#c7f5ff", 0.50, 1.1, 1.1);
            opacity(1.0);
            line_w(w.hx[j - 1], w.hy[j - 1], w.hx[j], w.hy[j], "#ffffff", 0.80);
        }
        for j in count {
            ell(w.hx[j], w.hy[j], 1.15, 1.15, "#ffffff");
            ell(w.hx[j], w.hy[j], 0.62, 0.62, "#151a38");
        }
    }
}
