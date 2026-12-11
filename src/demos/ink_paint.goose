namespace ink_paint_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Splatoon-style glossy wet 3D ink turf war arena:
// A 160 x 100 coverage grid simulation tracks ink team & depth (no puddle objects), uploaded
// via gfx::update_texture with LINEAR filtering and shaded at crisp 960 x 600 on the GPU over
// the slate skate-arena floor with glossy wet heightfield normals, specular highlights, beaded
// paint edges, droplets, and turf percentage bars.

var owner: u8[16000] = [0; 16000];   // 0 bare floor, 1 neon magenta team, 2 bright lime team
var thick: u8[16000] = [0; 16000];   // ink puddle height (bulges in center, thins at edge)
var ink_rgba: u8[64000] = [0; 64000];

let ROUND = 26.0;
let RATE = 0.075;
let FLIGHT = 0.22;

let SPLAT_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_ink;
    layout(set = 2, binding = 1) uniform sampler2D u_floor;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctrl;   // time, gloss, 0, 0
    };

    const vec3 PINK_INK = vec3(1.00, 0.08, 0.56);
    const vec3 LIME_INK = vec3(0.56, 0.96, 0.08);

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float vnoise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
                   mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
    }

    // Smooth wet ink elevation field (organic glossy dome with raised meniscus lip at splat rim).
    float ink_height(vec2 q, float t) {
        vec3 s = texture(u_ink, q).rgb;
        float h = max(s.r, s.g);
        // Subtle organic liquid edge wobble eliminates 160x100 grid stair-stepping.
        float edge_n = (vnoise(q * vec2(128.0, 80.0)) - 0.5) * 0.075
                     + (vnoise(q * vec2(260.0, 165.0)) - 0.5) * 0.032;
        float w = h + edge_n * smoothstep(0.04, 0.28, h);
        // Sharp glossy puddle meniscus climb right at the boundary, plus smooth central dome.
        float bead = smoothstep(0.16, 0.38, w);
        float dome = smoothstep(0.22, 0.96, w);
        // Gentle glistening surface tension micro-undulation inside thick puddles.
        float rip = 0.025 * sin(q.x * 160.0 + q.y * 90.0 + t * 2.2) * dome;
        return bead * 0.55 + dome * 0.45 + rip;
    }

    void main() {
        float t = u_ctrl.x;
        float gloss = u_ctrl.y;

        // 1. Slate skate-arena floor texture + crisp HD court markings & concrete micro-texture.
        vec3 floor_c = texture(u_floor, uv).rgb * 0.80;
        vec2 p = uv * vec2(160.0, 100.0);
        float grit = 0.95 + 0.10 * vnoise(p * 1.8);
        floor_c *= grit;

        // Crisp skate-park arena court stripes (center dividing line, turf circle, end zones).
        float center_line = 1.0 - smoothstep(0.35, 0.72, abs(p.x - 80.0));
        float center_ring = 1.0 - smoothstep(0.4, 0.82, abs(length(p - vec2(80.0, 54.0)) - 17.0));
        float box_l = (1.0 - smoothstep(0.35, 0.72, abs(p.x - 24.0))) * step(26.0, p.y) * step(p.y, 82.0);
        float box_r = (1.0 - smoothstep(0.35, 0.72, abs(p.x - 136.0))) * step(26.0, p.y) * step(p.y, 82.0);
        float lines = max(max(center_line, center_ring), max(box_l, box_r));
        floor_c = mix(floor_c, vec3(0.48, 0.54, 0.62), lines * 0.28);

        // Subtle arena corner vignette so neon ink really pops.
        vec2 vd = (uv - vec2(0.5, 0.54)) * vec2(1.45, 1.35);
        floor_c *= 1.0 - 0.24 * clamp(dot(vd, vd), 0.0, 1.0);

        // 2. Bilinearly interpolated ink coverage field + razor-sharp smooth splat edge mask.
        vec3 raw = texture(u_ink, uv).rgb;
        float raw_max = max(raw.r, raw.g);
        float edge_wob = (vnoise(uv * vec2(128.0, 80.0)) - 0.5) * 0.075
                       + (vnoise(uv * vec2(260.0, 165.0)) - 0.5) * 0.032;
        float cov = raw_max + edge_wob * smoothstep(0.03, 0.26, raw_max);
        float ink_mask = smoothstep(0.18, 0.25, cov);

        // Smooth wet contact shadow cast by the raised ink lip onto bare slate floor.
        vec2 sh_off = vec2(-1.4 / 960.0, -1.4 / 600.0) * 2.2;
        float sh_h = ink_height(clamp(uv + sh_off, vec2(0.001), vec2(0.999)), t);
        float drop_sh = smoothstep(0.14, 0.45, sh_h) * (1.0 - ink_mask) * gloss;
        vec3 col = floor_c * (1.0 - 0.42 * drop_sh);

        if (ink_mask > 0.002) {
            // Smooth team colour mix right along magenta/lime territory borders.
            float team_mix = smoothstep(-0.06, 0.06, raw.r - raw.g);
            vec3 ink_base = mix(LIME_INK, PINK_INK, team_mix);

            // Heightfield surface normals from 4-tap finite differences at crisp 960 x 600 scale.
            vec2 eps = vec2(2.2 / 960.0, 2.2 / 600.0);
            float h_l = ink_height(clamp(uv - vec2(eps.x, 0.0), vec2(0.001), vec2(0.999)), t);
            float h_r = ink_height(clamp(uv + vec2(eps.x, 0.0), vec2(0.001), vec2(0.999)), t);
            float h_u = ink_height(clamp(uv - vec2(0.0, eps.y), vec2(0.001), vec2(0.999)), t);
            float h_d = ink_height(clamp(uv + vec2(0.0, eps.y), vec2(0.001), vec2(0.999)), t);
            float h_c = ink_height(uv, t);

            // Micro-ripple shimmer inside glossy wet ink.
            float bump = 0.06 * (vnoise(p * 0.85 + vec2(t * 0.4, -t * 0.3)) - 0.5);
            vec3 n = normalize(vec3((h_l - h_r) * 3.6 + bump, (h_u - h_d) * 3.6 + bump, 1.0));

            // Dual overhead skate-arena lights for juicy Splatoon liquid specular highlights.
            vec3 l1 = normalize(vec3(-0.55, -0.58, 0.60));
            vec3 l2 = normalize(vec3(0.48, 0.32, 0.82));
            vec3 view_v = vec3(0.0, 0.0, 1.0);
            vec3 h1 = normalize(l1 + view_v);
            vec3 h2 = normalize(l2 + view_v);

            float diff1 = max(0.0, dot(n, l1));
            float diff2 = max(0.0, dot(n, l2));
            float spec1 = pow(max(0.0, dot(n, h1)), 34.0);
            float spec2 = pow(max(0.0, dot(n, h2)), 18.0);
            float rim_fres = pow(max(1.0 - max(n.z, 0.0), 0.0), 2.2);

            // Subtle floor luminescence bleeding through thin ink + deep glossy saturation at thicker beads.
            float floor_lum = dot(floor_c, vec3(0.3, 0.59, 0.11));
            float depth_shade = mix(0.84, 0.68 + 0.34 * h_c + 0.10 * floor_lum, 0.5 + 0.5 * gloss);
            float lit_body = mix(1.0, 0.62 + 0.48 * diff1 + 0.18 * diff2, gloss);
            vec3 ink_col = ink_base * depth_shade * lit_body;

            // Crisp wet white specular beads along every raised puddle rim and center dome!
            vec3 spec_col = vec3(1.0, 0.98, 1.0) * (spec1 * 1.15 + spec2 * 0.28) * gloss;
            vec3 env_sheen = mix(ink_base, vec3(1.0), 0.72) * rim_fres * 0.38 * gloss;

            // Slight dark wet paint edge beading on the shadow side of each splat.
            float bead_dark = clamp((h_r - h_l) + (h_d - h_u), 0.0, 1.0) * 0.48 * gloss;
            ink_col = ink_col * (1.0 - bead_dark) + spec_col + env_sheen;

            col = mix(col, ink_col, ink_mask);
        }

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers { u_ctrl: float4 }

var effect = gfx::Pipeline { 0 };
var ink_tex = gfx::Texture { 0 };
var floor_tex = gfx::Texture { 0 };
var linear_smp = gfx::Sampler { 0 };
var built = false;
var floor_ready = false;

struct Shot { t: f64 = -9, team: i64 = 0, x: f64 = 0, y: f64 = 0, tx: f64 = 0, ty: f64 = 0 }
struct Squid { x: f64 = 0, y: f64 = 0, dir: f64 = 0, dist: f64 = 0, goal_x: f64 = 0, goal_y: f64 = 0, next: f64 = 0, speed: f64 = 0 }
var shots = [Shot {}; 24];
var shot_i = 0;
var queue_r = [0.0; 24];
var pink = Squid { 40.0, 50.0, 0.0, 0.0, 40.0, 50.0, 0.0, 0.0 };
var green = Squid { 120.0, 50.0, 0.0, 0.0, 120.0, 50.0, 0.0, 0.0 };
var round_start = 0.0;
var fire_clock = 0.0;
var seed = 7.0;

fn rnd() -> f64 {
    let s = sin(seed * 12.9898 + 4.1414) * 43758.5453;
    seed = seed + 1.0;
    return s - floor(s);
}

// Stamp one ragged splat blob into the 160 x 100 ink map.
fn stamp(team: i64, cx: f64, cy: f64, radius: f64) {
    let a = rnd() * 6.28318;
    let b = rnd() * 6.28318;
    let reach = radius * 1.4;
    let j0 = max(0, floor(cy - reach) as i64);
    let j1 = min(99, ceil(cy + reach) as i64);
    let i0 = max(0, floor(cx - reach) as i64);
    let i1 = min(159, ceil(cx + reach) as i64);
    for j in j0..(j1 + 1) {
        let dy = j - cy;
        for i in i0..(i1 + 1) {
            let dx = i - cx;
            let d = hypot(dx, dy);
            let ang = atan2(dy, dx);
            let rr = radius * (1.0 + 0.22 * sin(3.0 * ang + a) + 0.13 * sin(5.0 * ang + b));
            if d >= rr { continue; }
            let k = 95.0 + 160.0 * sqrt(max(0.0, 1.0 - d / rr));
            let idx = j * 160 + i;
            if owner[idx] == team as u8 {
                if k > thick[idx] as f64 { thick[idx] = clamp(k, 0.0, 255.0) as u8; }
            } else {
                owner[idx] = team as u8;
                thick[idx] = clamp(k, 0.0, 255.0) as u8;
            }
        }
    }
}

fn ink_at(x: f64, y: f64) -> i64 {
    let i = clamp(floor(y), 0.0, 99.0) * 160 + clamp(floor(x), 0.0, 159.0);
    return owner[i as i64] as i64;
}

fn fire(time: f64, team: i64, sx: f64, sy: f64, tx: f64, ty: f64, size: f64) {
    shots[shot_i] = Shot { t: time, team: team, x: sx, y: sy, tx: tx, ty: ty };
    queue_r[shot_i] = size;
    shot_i = (shot_i + 1) % 24;
}

fn move_squid(s: Squid&, team: i64, time: f64, dt: f64, boost: bool, steer: bool, tx: f64, ty: f64) {
    if time > s.next || hypot(s.goal_x - s.x, s.goal_y - s.y) < 3.0 {
        s.goal_x = 14.0 + 132.0 * rnd();
        s.goal_y = 18.0 + 72.0 * rnd();
        s.next = time + 2.2;
    }
    let gx = if steer { tx } else { s.goal_x };
    let gy = if steer { ty } else { s.goal_y };
    let under = ink_at(s.x, s.y);
    var mult = 1.0;
    if boost {
        if under == team { mult = 1.9; } else if under != 0 { mult = 0.45; }
    }
    s.speed = 22.0 * mult;
    let dx = gx - s.x;
    let dy = gy - s.y;
    let d = max(hypot(dx, dy), 0.001);
    let step = min(d, s.speed * dt);
    s.x = clamp(s.x + dx / d * step, 6.0, 154.0);
    s.y = clamp(s.y + dy / d * step, 14.0, 92.0);
    if d > 1.0 { s.dir = atan2(dy, dx); }
    s.dist = s.dist + step;
}

fn clear_map() {
    for i in 16000 { owner[i] = 0; thick[i] = 0; }
}

export "ink-paint" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(SPLAT_FS);
        ink_tex = gfx::texture2d(160, 100);
        floor_tex = gfx::texture2d(480, 300);
        linear_smp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    if !floor_ready {
        floor_ready = gpu_upload_art(floor_tex.id, "bg/test-cell.webp");
    }

    let size = number_control("size", 1.0);
    let gloss = number_control("gloss", 0.8);
    let boost = toggle("speed");
    let step = min(dt, 0.05);

    if time < round_start || time - round_start > ROUND {
        round_start = time;
        clear_map();
        pink = Squid { 40.0, 50.0, 0.0, 0.0, 40.0, 50.0, 0.0, 0.0 };
        green = Squid { 120.0, 50.0, 0.0, 0.0, 120.0, 50.0, 0.0, 0.0 };
    }

    // Bots roam the turf; hovering steers the pink player and aims its neon magenta spray.
    move_squid(pink, 1, time, step, boost, hover, px, py);
    move_squid(green, 2, time, step, boost, false, 0.0, 0.0);

    fire_clock += step;
    if fire_clock >= RATE {
        fire_clock = 0.0;
        let pa = if hover { atan2(py - pink.y, px - pink.x) } else { pink.dir };
        let pr = if hover { min(hypot(px - pink.x, py - pink.y), 34.0) } else { 12.0 + 16.0 * rnd() };
        let r1 = (3.3 + 2.5 * rnd()) * size;
        fire(time, 1, pink.x, pink.y, pink.x + cos(pa) * pr + (rnd() - 0.5) * 6.0, pink.y + sin(pa) * pr + (rnd() - 0.5) * 6.0, r1);
        let gr = 12.0 + 16.0 * rnd();
        let r2 = (3.3 + 2.5 * rnd()) * size;
        fire(time, 2, green.x, green.y, green.x + cos(green.dir) * gr + (rnd() - 0.5) * 6.0, green.y + sin(green.dir) * gr + (rnd() - 0.5) * 6.0, r2);
    }

    // Stamp landed shots and scatter glossy paint spatter drops around each impact.
    for k in 24 {
        let s = shots[k];
        if queue_r[k] > 0.0 && time - s.t >= FLIGHT {
            stamp(s.team, s.tx, s.ty, queue_r[k]);
            for m in 4 {
                stamp(s.team, s.tx + (rnd() - 0.5) * 15.0 * size, s.ty + (rnd() - 0.5) * 15.0 * size, (0.85 + 0.9 * rnd()) * size);
            }
            queue_r[k] = 0.0;
        }
    }

    // Pack team channels separately into RGBA so WebGL LINEAR filtering produces razor-smooth edges.
    var a_count = 0;
    var b_count = 0;
    for i in 16000 {
        let o = owner[i];
        let th = thick[i];
        var pr: u8 = 0;
        var pg: u8 = 0;
        if o == 1 {
            pr = th;
            a_count += 1;
        } else if o == 2 {
            pg = th;
            b_count += 1;
        }
        let idx = i * 4;
        ink_rgba[idx] = pr;
        ink_rgba[idx + 1] = pg;
        ink_rgba[idx + 2] = th;
        ink_rgba[idx + 3] = 255;
    }
    gfx::update_texture(ink_tex, ink_rgba[..]);

    let pack = Numbers { float4 { time as f32, gloss as f32, 0.0, 0.0 } };
    gfx::begin_screen(float4 { 0.08, 0.09, 0.12, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, ink_tex, linear_smp);
    gfx::bind_texture(gfx::FRAGMENT, 1, floor_tex, linear_smp);
    gfx::uniforms(gfx::FRAGMENT, 0, pack);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    // Glossy splat droplets arcing in flight with floor shadows & specular glint dots.
    for k in 24 {
        let s = shots[k];
        let u = (time - s.t) / FLIGHT;
        if u >= 0.0 && u < 1.0 {
            let gx = mix_value(s.x, s.tx, u);
            let gy = mix_value(s.y, s.ty, u);
            let arc = 11.0 * sin(PI * u);
            let y = gy - arc;
            let body_c = if s.team == 1 { "#ff188f" } else { "#94f516" };
            let hi_c = if s.team == 1 { "#ffd6ee" } else { "#ecffc0" };
            opacity(0.28);
            ell(gx, gy + 0.8, 1.5, 0.9, "#05070e");
            opacity(1.0);
            ell(gx, y, 1.85, 1.65, body_c);
            ell(gx - 0.5, y - 0.5, 0.65, 0.55, hi_c);
        }
    }

    // Both players with team rings, speed-boost wakes, and contact shadows.
    for t in 2 {
        let s = if t == 0 { pink } else { green };
        let col = if t == 0 { "#ff1c90" } else { "#98ff1c" };
        let hi = if t == 0 { "#ff9cd0" } else { "#dbff99" };
        let team = t + 1;
        let boosted = boost && ink_at(s.x, s.y) == team;
        if boosted {
            let ripple = (time * 3.2 + t * 0.5) % 1.0;
            opacity((1.0 - ripple) * 0.65);
            ring_w(s.x, s.y, 6.5 + 4.5 * ripple, hi, 0.8);
            opacity(1.0);
        }
        opacity(0.45);
        ell(s.x, s.y + 3.0, 6.2, 2.5, "#04060d");
        opacity(1.0);
        save();
        scale(1.1, 1.1);
        courier(s.x / 1.1, s.y / 1.1, s.dir, s.dir, s.dist / 1.1);
        restore();
        ring_w(s.x, s.y, 7.2, col, 1.0);
    }

    // Crisp Splatoon-style top HUD turf coverage bar & live percentages.
    let a_pct = a_count * 100.0 / 16000.0;
    let b_pct = b_count * 100.0 / 16000.0;
    let bar_w = 104.0;
    let bar_x = 28.0;
    rect(0, 0, 160, 11.5, "#090c14cc");
    round_rect(bar_x, 3.2, bar_w, 4.6, 2.3, "#222736");
    let a_w = clamp(a_count * bar_w / 16000.0, 0.0, bar_w);
    let b_w = clamp(b_count * bar_w / 16000.0, 0.0, bar_w);
    if a_w > 0.5 { round_rect(bar_x, 3.2, a_w, 4.6, 2.0, "#ff1c90"); }
    if b_w > 0.5 { round_rect(bar_x + bar_w - b_w, 3.2, b_w, 4.6, 2.0, "#98ff1c"); }
    rect(80.0 - 0.3, 2.4, 0.6, 6.2, "#f3f4ff");
    label_number(a_pct, 0, 19.0, 3.1, "#ff4da8", 5.2, 2.0);
    label("%", 19.6, 3.5, "#ff99cc", 4.2, 0.0);
    label_number(b_pct, 0, 149.0, 3.1, "#a6ff2e", 5.2, 2.0);
    label("%", 149.6, 3.5, "#d8ff99", 4.2, 0.0);
}
