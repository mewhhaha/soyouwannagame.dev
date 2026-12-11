namespace dash_trail_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;

let RUN = 70.0;
let JUMP = 150.0;
let GRAVITY = 420.0;
let DASH_SPEED = 240.0;
let DASH_TIME = 0.25;    // seconds the dash lasts
let LOOP = 3.2;

let LEVEL = [Solid { 0, 76, 52, 24 }, Solid { 92, 76, 68, 24 }];

// One frozen copy of the sprite: where it was, which pose, which way it faced, and when.
struct Stamp { x: f64 = 0, y: f64 = 0, frame: f64 = 0, flip: bool = false, born: f64 = -99 }

struct World {
    hero: Body = Body { x: 10, y: 76 },
    charge: bool = true,
    dashing: f64 = 0,        // seconds of dash left
    dx: f64 = 1, dy: f64 = 0,
    dash_origin_x: f64 = -99,
    dash_origin_y: f64 = -99,
    dash_born: f64 = -99,
    next: f64 = 0,           // seconds until the next copy is stamped
    stamps: Stamp[64] = [Stamp {}; 64],
    head: i64 = 0,
}
var w = World {};

let DASH_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_cfg;     // time, tint_on, bg_ready, charge
        vec4 u_hero;    // hero_x, hero_y, dash_dx, dash_dy
        vec4 u_burst;   // dash_origin_x, dash_origin_y, dash_age, dash_active
    };
    layout(set = 2, binding = 0) uniform sampler2D u_bg;
    layout(set = 2, binding = 1) uniform sampler2D u_stamps;

    float sq(float x) { return x * x; }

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
            p = p * 2.03 + vec2(17.1, 9.7);
            a *= 0.5;
        }
        return v;
    }

    // Crisp HD Celeste mountain snow-capped cliff ledge
    vec4 render_ledge(vec2 p, float x0, float x1, float y0) {
        float aa = 0.16;
        // Organic snow drift top contour and cliff side crag
        float top_wobble = 0.35 * sin(p.x * 0.45) + 0.18 * sin(p.x * 1.15 + 1.3);
        float edge_left = x0 + (x0 > 1.0 ? 0.5 * sin(p.y * 0.55 + 0.7) : 0.0);
        float edge_right = x1 + (x1 < 159.0 ? 0.5 * sin(p.y * 0.5 + 2.1) : 0.0);
        float inside_x = smoothstep(edge_left - aa, edge_left + aa, p.x) *
                         (1.0 - smoothstep(edge_right - aa, edge_right + aa, p.x));
        float inside_y = smoothstep(y0 - 0.5 + top_wobble - aa, y0 - 0.5 + top_wobble + aa, p.y);
        float mask = inside_x * inside_y;
        if (mask <= 0.001) return vec4(0.0);

        float depth = p.y - (y0 + top_wobble);
        float n1 = fbm(p * vec2(0.18, 0.24));
        float n2 = noise(p * vec2(0.55, 0.32) + vec2(0.0, n1 * 2.0));

        // Layered alpine basalt & slate rock
        float strata = sin(p.y * 1.1 + n1 * 4.5) * 0.5 + 0.5;
        vec3 rock_dark = vec3(0.09, 0.11, 0.20);
        vec3 rock_mid = vec3(0.17, 0.20, 0.33);
        vec3 rock_hi = vec3(0.29, 0.34, 0.50);
        vec3 rock = mix(rock_dark, rock_mid, strata * 0.7 + n2 * 0.3);
        // Subtle angular facet highlights
        float block_pat = step(0.55, noise(floor(p * vec2(0.28, 0.38)) + 3.1));
        rock = mix(rock, rock_hi, block_pat * 0.22 * smoothstep(3.0, 9.0, depth));
        // Dark mortar crevices
        float crack = smoothstep(0.46, 0.50, abs(fract(p.y * 0.16 + n1 * 0.35) - 0.5));
        rock *= 1.0 - 0.32 * crack;

        // Rim moonlight on cliff edges facing the chasm
        float d_chasm = min(x0 > 1.0 ? abs(p.x - edge_left) : 99.0,
                            x1 < 159.0 ? abs(p.x - edge_right) : 99.0);
        float cliff_rim = exp(-d_chasm * 0.85);
        rock += vec3(0.20, 0.30, 0.52) * cliff_rim * 0.55;

        // Thick snowy crust along the top with icy underside shadow
        float snow_thick = 3.2 + 1.2 * sin(p.x * 0.38 + 0.5) + 0.6 * noise(vec2(p.x * 0.9, 1.0));
        float snow_mask = 1.0 - smoothstep(snow_thick - 0.45, snow_thick + 0.35, depth);
        float under_shadow = smoothstep(snow_thick - 0.3, snow_thick + 0.3, depth) *
                             (1.0 - smoothstep(snow_thick + 0.3, snow_thick + 2.4, depth));
        rock *= 1.0 - 0.5 * under_shadow;

        // Snow shading: crisp white-cyan sunlit top fading to cool glacier blue underside
        float snow_u = clamp(depth / max(snow_thick, 0.5), 0.0, 1.0);
        vec3 snow_col = mix(vec3(0.92, 0.97, 1.0), vec3(0.52, 0.69, 0.92), pow(max(snow_u, 0.0001), 1.3));
        // Sparkle crystals in the snow
        float glint = smoothstep(0.96, 1.0, hash(floor(p * 3.0))) * (1.0 - snow_u);
        snow_col += vec3(0.35, 0.5, 0.6) * glint;
        // Crisp dark outline at top rim for clean platformer readability
        float top_edge = exp(-abs(depth) * 2.2);
        snow_col = mix(snow_col, vec3(0.98, 1.0, 1.0), top_edge * 0.5);

        vec3 col = mix(rock, snow_col, snow_mask);
        // Subtle chasm edge dark bevel
        float edge_line = exp(-d_chasm * 2.6);
        col = mix(col, vec3(0.05, 0.07, 0.14), edge_line * 0.55);
        return vec4(col, mask);
    }

    // Multi-layer wind-blown alpine snowfall
    float snowfall(vec2 p, float t) {
        float acc = 0.0;
        for (int layer = 0; layer < 3; layer++) {
            float scale = 1.0 + float(layer) * 0.85;
            float speed_x = 12.0 + float(layer) * 7.0;
            float speed_y = 9.0 + float(layer) * 5.0;
            vec2 sp = p * scale * 0.28 + vec2(-t * speed_x * 0.25, -t * speed_y * 0.25);
            sp.x += sin(sp.y * 0.7 + t * 1.4 + float(layer)) * 0.35;
            vec2 cell = floor(sp);
            vec2 f = fract(sp) - 0.5;
            float r = hash(cell + float(layer) * 19.3);
            if (r > 0.72) {
                vec2 off = (vec2(hash(cell + 3.1), hash(cell + 7.7)) - 0.5) * 0.55;
                float d = length(f - off);
                float sz = mix(0.05, 0.13, fract(r * 13.7)) / (0.8 + 0.3 * float(layer));
                acc += (1.0 - smoothstep(sz * 0.4, sz, d)) * (0.35 + 0.45 * (1.0 - float(layer) * 0.25));
            }
        }
        return clamp(acc, 0.0, 1.0);
    }

    void main() {
        float t = u_cfg.x;
        bool tint_on = u_cfg.y > 0.5;
        bool bg_ok = u_cfg.z > 0.5;
        vec2 p = uv * vec2(160.0, 100.0);

        // 1. Atmospheric Celeste mountain backdrop
        vec3 col;
        if (bg_ok) {
            col = texture(u_bg, uv).rgb;
            // Subtle moody alpine contrast & night-mist lift in the lower gorge
            col = mix(col, col * vec3(0.92, 0.95, 1.06), 0.25);
        } else {
            col = mix(vec3(0.06, 0.08, 0.22), vec3(0.32, 0.18, 0.38), pow(max(uv.y, 0.0001), 0.8));
        }

        // Cool chasm mist rising gently from the gap (x in 52..92)
        float chasm_x = exp(-sq((p.x - 72.0) / 26.0));
        float mist_n = fbm(vec2(p.x * 0.08 - t * 0.25, p.y * 0.12 - t * 0.15));
        float mist = smoothstep(52.0, 100.0, p.y) * (0.28 + 0.42 * chasm_x) * (0.65 + 0.35 * mist_n);
        col = mix(col, vec3(0.42, 0.52, 0.78), mist * 0.55);

        // Background falling snow behind the ledges
        col += vec3(0.75, 0.88, 1.0) * snowfall(p, t) * 0.42;

        // 2. Crisp HD snow-capped Celeste ledges
        vec4 left_l = render_ledge(p, -2.0, 52.0, 76.0);
        vec4 right_l = render_ledge(p, 92.0, 162.0, 76.0);
        col = mix(col, left_l.rgb, left_l.a);
        col = mix(col, right_l.rgb, right_l.a);

        // 3. Dash shockwave ripple & glowing speed streaks at dash burst origin
        float dash_age = u_burst.z;
        if (dash_age >= 0.0 && dash_age < 0.42) {
            float u = dash_age / 0.42;
            vec2 bo = u_burst.xy - vec2(0.0, 10.0);
            float dist = length(p - bo);
            float rad = 3.0 + u * 26.0;
            float ring_w = mix(1.8, 0.5, u);
            float ring_v = exp(-sq((dist - rad) / ring_w)) * (1.0 - u) * (1.0 - u);
            col += mix(vec3(0.25, 0.95, 1.0), vec3(1.0, 0.28, 0.82), u) * ring_v * 0.95;
        }

        // Directional luminous speed lines & stardust along active dash path
        if (u_burst.w > 0.01) {
            vec2 hpos = u_hero.xy - vec2(0.0, 10.0);
            vec2 ddir = normalize(u_hero.zw + vec2(0.0001, 0.0));
            vec2 perp = vec2(-ddir.y, ddir.x);
            vec2 rel = p - hpos;
            float along = dot(rel, ddir);
            float across = dot(rel, perp);
            // Trailing wake behind the dashing hero
            float wake = smoothstep(-36.0, -2.0, along) * (1.0 - smoothstep(-1.0, 4.0, along));
            float ribbon = exp(-sq(across / 5.5)) * wake;
            float streak_n = noise(vec2(along * 0.22 - t * 28.0, across * 1.1));
            vec3 wake_col = mix(vec3(0.18, 0.92, 1.0), vec3(1.0, 0.22, 0.78), smoothstep(-28.0, -4.0, along));
            col += wake_col * ribbon * (0.28 + 0.55 * smoothstep(0.45, 0.85, streak_n)) * u_burst.w;
        }

        // 4. Crisp 960x600 Dash Afterimage Stamps + Luminous Cyan/Magenta Aura
        vec4 st = texture(u_stamps, uv);
        float a = st.a;

        // Soft luminous bloom halo sampled around the crisp stamp silhouettes
        vec2 px_step = vec2(1.0 / 960.0, 1.0 / 600.0);
        float halo = 0.0;
        halo += texture(u_stamps, uv + px_step * vec2( 3.0,  0.0)).a;
        halo += texture(u_stamps, uv + px_step * vec2(-3.0,  0.0)).a;
        halo += texture(u_stamps, uv + px_step * vec2( 0.0,  3.0)).a;
        halo += texture(u_stamps, uv + px_step * vec2( 0.0, -3.0)).a;
        halo += texture(u_stamps, uv + px_step * vec2( 5.0,  5.0)).a * 0.65;
        halo += texture(u_stamps, uv + px_step * vec2(-5.0,  5.0)).a * 0.65;
        halo += texture(u_stamps, uv + px_step * vec2( 5.0, -5.0)).a * 0.65;
        halo += texture(u_stamps, uv + px_step * vec2(-5.0, -5.0)).a * 0.65;
        halo /= 6.6;

        // Outer silhouette rim detection for crisp anime/Celeste afterimage outline
        float rim = clamp(halo * 1.5 - a * 0.85, 0.0, 1.0);
        float grad_t = clamp((uv.y - 0.35) * 1.6 + 0.25 * sin(uv.x * 12.0 - t * 4.0), 0.0, 1.0);
        vec3 celeste_cyan = vec3(0.24, 0.94, 1.0);
        vec3 celeste_mag  = vec3(1.0, 0.24, 0.72);
        vec3 glow_col = mix(celeste_cyan, celeste_mag, grad_t * 0.65);

        if (tint_on) {
            // Luminous cyan/magenta outer bloom halo
            col += glow_col * halo * 0.65;
            // Flat silky single-colour Celeste silhouette with subtle internal cyan-magenta sheen
            vec3 flat_tint = mix(vec3(0.28, 0.92, 1.0), vec3(0.95, 0.30, 0.78), 0.35 + 0.35 * grad_t);
            // Slight luminous core lift where stamp is freshest (higher alpha)
            flat_tint = mix(flat_tint, vec3(0.75, 0.98, 1.0), smoothstep(0.55, 0.92, a) * 0.35);
            col = mix(col, flat_tint, clamp(a * 0.92, 0.0, 1.0));
            col += vec3(0.7, 0.98, 1.0) * rim * 0.55;
        } else {
            // Un-tinted full-colour translucent sprite snapshots, with subtle crisp glow
            col += vec3(0.45, 0.82, 1.0) * halo * 0.22;
            col = mix(col, st.rgb, a);
        }

        // Foreground fine drifting snow crystals
        col += vec3(0.9, 0.96, 1.0) * snowfall(p * 1.35 + vec2(33.0, 12.0), t * 1.25) * 0.28;

        // Subtle atmospheric corner vignette
        vec2 v = (uv - 0.5) * vec2(1.15, 1.0);
        col *= 1.0 - dot(v, v) * 0.32;

        color = vec4(col, 1.0);
    }
    """);

struct Numbers {
    u_cfg: float4,
    u_hero: float4,
    u_burst: float4,
}

var effect = gfx::Pipeline { 0 };
var bg_tex = gfx::Texture { 0 };
var stamps_tex = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;
var bg_ready = false;

fn stamp_now() {
    let h = w.hero;
    w.stamps[w.head] = Stamp { h.x, h.y, DASH, h.facing < 0, sim_time() };
    w.head = (w.head + 1) % 64;
}

// Two dashes on a loop: across the gap, then up and back to the left, from the ground.
fn replay(world: World) -> Input {
    let t = sim_time();
    if t < 0.55 { return Input { x: 1 }; }
    if t < 0.65 { return Input { x: 1, jump: true }; }
    if t < 0.78 { return Input { x: 1 }; }
    if t < 0.83 { return Input { x: 1, action: true }; }
    if t < 1.3 { return Input { x: 1 }; }
    if t < 1.7 { return Input { x: 0.0 }; }
    if t < 1.75 { return Input { x: -1, y: -1, action: true }; }
    return Input { x: 1 };
}

fn step(ctrl: Pad, count: f64) {
    var h .= w.hero;
    if ctrl.action_pressed && w.charge && w.dashing <= 0 {
        // Eight directions, or straight ahead when nothing is held.
        var dx = ctrl.x;
        var dy = ctrl.y;
        if dx == 0 && dy == 0 { dx = h.facing; }
        let len = hypot(dx, dy);
        w.dx = dx / len;
        w.dy = dy / len;
        w.dashing = DASH_TIME;
        w.dash_origin_x = h.x;
        w.dash_origin_y = h.y;
        w.dash_born = sim_time();
        w.next = 0;
        w.charge = false;
    }
    if w.dashing > 0 {
        h.vx = w.dx * DASH_SPEED;
        h.vy = w.dy * DASH_SPEED;
        if w.next <= 0 {
            stamp_now();
            w.next += DASH_TIME / count;
        }
        w.next -= STEP;
        w.dashing -= STEP;
        if w.dashing <= 0 {
            h.vx = w.dx * 60;
            h.vy = w.dy * 60;
        }
    } else {
        h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
        if ctrl.jump_pressed && h.ground { h.vy = -JUMP; }
        h.vy += GRAVITY * STEP;
    }
    move_body(h, LEVEL[..], STEP);
    if h.ground && w.dashing <= 0 { w.charge = true; }
    if h.x > 168 { h.x = -6; }
    if h.y > 140 { w = World {}; }
}

export "dash-trail" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let count = number_control("count", 3);
    let fade = number_control("fade", 0.5);
    let tint = toggle("tint");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)), count);
    }

    if gpu_ready() {
        if !built {
            effect = screen_shader(DASH_FS);
            bg_tex = gfx::texture2d(960, 600);
            stamps_tex = gfx::texture2d(960, 600);
            linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
            built = true;
        }
        if !bg_ready {
            bg_ready = gpu_upload_art(bg_tex.id, "bg/celeste-mountain.webp");
        }

        // Render every live afterimage stamp at crisp full 960x600 HD resolution.
        buffer_start(960, 600, 6);
        for k in 64 {
            let s = w.stamps[(w.head + k) % 64];
            let age = sim_time() - s.born;
            if age >= 0 && age < fade {
                let life = 1.0 - age / fade;
                opacity(0.92 * life * life);
                actor(s.x, s.y, s.frame, 2, if tint { "white" } else { "base" }, "climber", s.flip);
            }
        }
        opacity(1.0);
        buffer_end();
        gpu_upload_buffer(stamps_tex.id);

        let dash_age = sim_time() - w.dash_born;
        let dash_active = clamp(w.dashing / DASH_TIME, 0.0, 1.0);
        let nums = Numbers {
            float4 { time as f32, if tint { 1.0 } else { 0.0 }, if bg_ready { 1.0 } else { 0.0 }, if w.charge { 1.0 } else { 0.0 } },
            float4 { w.hero.x as f32, w.hero.y as f32, w.dx as f32, w.dy as f32 },
            float4 { w.dash_origin_x as f32, w.dash_origin_y as f32, dash_age as f32, dash_active as f32 },
        };

        gfx::begin_screen(float4 { 0.04, 0.05, 0.12, 1.0 });
        gfx::bind(effect);
        gfx::bind_texture(gfx::FRAGMENT, 0, bg_tex, linear);
        gfx::bind_texture(gfx::FRAGMENT, 1, stamps_tex, linear);
        gfx::uniforms(gfx::FRAGMENT, 0, nums);
        gfx::draw(3);
        gfx::end_pass();
        gpu_present();
    } else {
        draw_image("bg/celeste-mountain.webp", 0, 0, 160, 100);
        draw_solids(LEVEL[..], "snow");
        for k in 64 {
            let s = w.stamps[(w.head + k) % 64];
            let age = sim_time() - s.born;
            if age >= 0 && age < fade {
                opacity(0.9 * (1.0 - age / fade));
                actor(s.x, s.y, s.frame, 2, if tint { "sky" } else { "base" }, "climber", s.flip);
            }
        }
        opacity(1.0);
    }

    // Crisp glowing speed particles streaming from the dash trail
    additive(true);
    for k in 64 {
        let s = w.stamps[(w.head + k) % 64];
        let age = sim_time() - s.born;
        if age >= 0 && age < fade * 0.9 {
            let u = age / (fade * 0.9);
            let a = (1.0 - u) * (1.0 - u);
            for p_idx in 3 {
                let ang = k * 2.17 + p_idx * 2.09;
                let spread = 2.0 + u * 7.5;
                let px_s = s.x + cos(ang) * spread - w.dx * u * 4.0;
                let py_s = s.y - 10.0 + sin(ang) * spread - w.dy * u * 3.0;
                let r = (1.0 - u) * (if p_idx == 0 { 1.15 } else { 0.7 });
                opacity(a * 0.85);
                ell(px_s, py_s, r, r, if p_idx % 2 == 0 { "#5ef2ff" } else { "#ff5cd6" });
            }
        }
    }
    if w.dashing > 0 {
        let h = w.hero;
        opacity(0.55);
        radial_glow(h.x, h.y - 10.0, 14.0, "#4df4ff", "#00000000");
        // Sharp velocity speed lines flanking the character
        for i in 4 {
            let side = (i as f64 - 1.5) * 4.2;
            let sx = h.x - w.dy * side - w.dx * (4.0 + i * 2.5);
            let sy = h.y - 10.0 + w.dx * side - w.dy * (4.0 + i * 2.5);
            opacity(0.75);
            line_w(sx, sy, sx - w.dx * 11.0, sy - w.dy * 11.0, if i % 2 == 0 { "#7ef8ff" } else { "#ff6ae0" }, 0.7);
        }
    }
    additive(false);
    opacity(1.0);

    let h = w.hero;
    let pose = if w.dashing > 0 {
        DASH
    } else if !h.ground {
        air_pose(-h.vy)
    } else if abs(h.vx) > 4 {
        walk(sim_time() * abs(h.vx) / 50.0)
    } else {
        STAND
    };
    actor(h.x, h.y, pose, 2, "base", "climber", h.facing < 0);

    // Sleek Celeste-style dash charge HUD badge (glows vibrant cyan when ready)
    opacity(0.75);
    round_rect(38.0, 4.5, 19.0, 8.0, 2.0, "#0b1024");
    opacity(1.0);
    box(38.0, 4.5, 19.0, 8.0, if w.charge { "#6bf4ff" } else { "#4a567a" });
    if w.charge {
        additive(true);
        opacity(0.65);
        radial_glow(47.5, 8.5, 8.0, "#4df4ff", "#00000000");
        additive(false);
        opacity(1.0);
        round_rect(40.2, 6.6, 14.6, 3.8, 1.2, "#5ef2ff");
        rect(41.0, 7.1, 13.0, 1.0, "#d9fdff");
    } else {
        round_rect(40.2, 6.6, 14.6, 3.8, 1.2, "#1f2744");
    }
    signal_jump(clock.prev.jump);
}
