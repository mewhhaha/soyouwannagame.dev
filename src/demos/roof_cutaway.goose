namespace roof_cutaway_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Darkwood-style roof cutaway rendered at crisp 960 x 600 on the GPU:
// Full-res "clearing", "cabin", and "roof" art (480 x 300 each) are uploaded directly to
// WebGL2 textures via gpu_upload_art, while the swinging doors and steering courier render
// into a 960 x 600 offscreen layer. As the courier enters the cabin, staggered mossy wooden
// shingles peel away from the door to reveal a flickering Darkwood lantern pool & crisp shadows.

var ranger = CourierTurn {};

const fade_seconds = 0.8;
const left = 52.0;
const right = 126.0;
const path_y = 55.0;

// How much of the roof is still on: 1 is whole, 0 is completely peeled away.
var roof = 1.0;
// The door the cutaway spreads from; only updates when fully open or fully closed.
var origin = left;
var last_time = -1.0;
var last_target = 1.0;

let CUTAWAY_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_clearing;
    layout(set = 2, binding = 1) uniform sampler2D u_cabin;
    layout(set = 2, binding = 2) uniform sampler2D u_roof;
    layout(set = 2, binding = 3) uniform sampler2D u_actors;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_state;   // time, roof_amt (0..1), origin_x, courier_x
        vec4 u_door;    // left_open (0..1), right_open (0..1), 0, 0
    };

    const float CAB_L = 52.0;
    const float CAB_R = 126.0;
    const float CAB_T = 23.0;
    const float CAB_B = 75.0;
    const float PATH_Y = 55.0;

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float sd_box(vec2 p, vec2 lo, vec2 hi) {
        vec2 c = (lo + hi) * 0.5;
        vec2 b = (hi - lo) * 0.5;
        vec2 d = abs(p - c) - b;
        return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
    }

    // Per-shingle leave order: mostly distance from the door the courier used, plus organic jitter.
    float shingle_order(vec2 p, float org_x) {
        float row = floor(p.y / 3.4);
        float shift = mod(row, 2.0) * 2.0;
        float col = floor((p.x + shift) / 4.0);
        float cx = col * 4.0 + 2.0 - shift;
        float cy = row * 3.4 + 1.7;
        vec2 d = vec2(cx - org_x, (cy - PATH_Y) * 0.62);
        float dist = clamp(length(d) / (CAB_R - CAB_L), 0.0, 1.0);
        return 0.84 * dist + 0.16 * hash12(vec2(col + 13.0, row + 7.0));
    }

    void main() {
        float t = u_state.x;
        float roof_amt = u_state.y;
        float org_x = u_state.z;
        float courier_x = u_state.w;
        float open_l = u_door.x;
        float open_r = u_door.y;

        vec2 p = uv * vec2(160.0, 100.0);
        bool in_cabin = (p.x >= CAB_L && p.x <= CAB_R && p.y >= CAB_T && p.y <= CAB_B);

        // Organic Darkwood oil-lantern flame flicker.
        float flk = 1.0 + 0.055 * sin(t * 15.0) + 0.038 * sin(t * 27.3 + 1.4) + 0.022 * sin(t * 43.0);

        // 1. Forest clearing backdrop with moody Darkwood dusk forest shading.
        vec3 col = texture(u_clearing, uv).rgb;
        col *= vec3(0.68, 0.74, 0.72);

        // Crisp angled wooden cabin wall shadow cast onto the mossy clearing to the south-east.
        float d_sh = sd_box(p, vec2(CAB_L + 4.5, CAB_T + 4.5), vec2(CAB_R + 6.5, CAB_B + 6.5));
        float wall_shadow = 1.0 - smoothstep(-0.6, 2.2, d_sh);
        float d_ao = sd_box(p, vec2(CAB_L, CAB_T), vec2(CAB_R, CAB_B));
        float outer_ao = 1.0 - smoothstep(0.0, 3.6, max(d_ao, 0.0));
        col *= (1.0 - 0.52 * wall_shadow) * (1.0 - 0.24 * outer_ao);

        // Warm interior lantern light spilling softly out of open cabin doorways onto the mossy path!
        float dl = length((p - vec2(CAB_L, PATH_Y)) * vec2(1.0, 1.35));
        float dr = length((p - vec2(CAB_R, PATH_Y)) * vec2(1.0, 1.35));
        float spill_l = open_l * exp(-dl * dl / (170.0 * flk)) * smoothstep(CAB_L + 2.0, CAB_L - 4.0, p.x);
        float spill_r = open_r * exp(-dr * dr / (170.0 * flk)) * smoothstep(CAB_R - 2.0, CAB_R + 4.0, p.x);
        col += vec3(0.95, 0.58, 0.22) * (spill_l + spill_r) * 0.42;

        // Soft warm portable lantern halo around the courier when walking outside in the clearing.
        float dc = length(p - vec2(courier_x, PATH_Y));
        float ext_glow = exp(-dc * dc / (320.0 * flk));
        col *= 1.0 + 0.48 * ext_glow * vec3(1.18, 0.96, 0.70);

        // 2. Cabin wooden floor & furnished interior with crisp inner wall shadows & lantern pool.
        if (in_cabin) {
            vec2 cab_uv = vec2((p.x - CAB_L) / (CAB_R - CAB_L), (p.y - CAB_T) / (CAB_B - CAB_T));
            vec3 cab = texture(u_cabin, cab_uv).rgb;

            // Crisp interior shadows cast by the thick wooden cabin walls & corners.
            float sh_top = smoothstep(0.0, 6.2, p.y - CAB_T);
            float sh_left = smoothstep(0.0, 5.2, p.x - CAB_L);
            float sh_bot = smoothstep(0.0, 3.8, CAB_B - p.y);
            float sh_right = smoothstep(0.0, 3.8, CAB_R - p.x);
            float inner_wall_sh = (0.48 + 0.52 * sh_top) * (0.56 + 0.44 * sh_left)
                                * (0.76 + 0.24 * sh_bot) * (0.78 + 0.22 * sh_right);

            // Warm flickering Darkwood nightstand lantern (upper-left corner of cabin) + courier lantern.
            vec2 lamp_pos = vec2(CAB_L + 7.5, CAB_T + 7.0);
            float d_lamp = length(p - lamp_pos);
            float lamp_pool = exp(-d_lamp * d_lamp / (850.0 * flk));
            float lamp_core = exp(-d_lamp * d_lamp / (22.0 * flk));
            float courier_pool = exp(-dc * dc / (720.0 * flk));

            // Dramatic Darkwood chiaroscuro: dark moody corners, cozy warm flickering lantern center!
            vec3 light_c = vec3(0.30, 0.31, 0.36)
                         + vec3(1.15, 0.72, 0.32) * lamp_pool * 0.92
                         + vec3(1.10, 0.78, 0.42) * courier_pool * 0.78;
            cab = cab * light_c * inner_wall_sh + vec3(1.00, 0.86, 0.52) * lamp_core * 0.55;
            col = cab;
        }

        // 3. Swinging wooden doors and animated steering courier layered cleanly inside/outside cabin.
        vec4 act = texture(u_actors, uv);
        if (act.a > 0.004) {
            float act_warm = exp(-dc * dc / (450.0 * flk));
            vec3 lit_act = act.rgb * (vec3(0.76, 0.78, 0.82) + vec3(0.36, 0.26, 0.14) * act_warm);
            col = mix(col, lit_act, act.a);
        }

        // 4. Mossy wooden shingle roof with smooth per-shingle Darkwood cutaway & warm underside glow!
        float eave = 0.5;
        bool in_roof = (p.x >= CAB_L - eave && p.x <= CAB_R + eave && p.y >= CAB_T - eave && p.y <= CAB_B + eave);
        if (in_roof && roof_amt > 0.001) {
            vec2 roof_uv = clamp(
                vec2((p.x - CAB_L) / (CAB_R - CAB_L), (p.y - CAB_T) / (CAB_B - CAB_T)),
                vec2(0.002),
                vec2(0.998)
            );
            vec4 roof_s = texture(u_roof, roof_uv);

            // Subtle twilight forest moonlight sheen on the mossy shingles & wooden ridge beam.
            float ridge_dy = (p.y - (CAB_T + CAB_B) * 0.5) / 6.0;
            float ridge = exp(-ridge_dy * ridge_dy);
            vec3 roof_c = roof_s.rgb * (vec3(0.76, 0.82, 0.86) + vec3(0.14, 0.15, 0.14) * ridge);

            float keep = 1.0;
            float warm_rim = 0.0;
            if (roof_amt < 0.999) {
                float band = 0.22;
                float cutoff = mix(-band, 1.02, 1.0 - roof_amt);
                float ord = shingle_order(p, org_x);
                float k = clamp((ord - cutoff) / band, 0.0, 1.0);
                keep = k * k * (3.0 - 2.0 * k);

                // Subtle crisp wooden shingle seam edge inside the peeling cutaway zone.
                float row = floor(p.y / 3.4);
                float sx = fract((p.x + mod(row, 2.0) * 2.0) / 4.0);
                float sy = fract(p.y / 3.4);
                float bevel = smoothstep(0.0, 0.12, sx) * smoothstep(0.0, 0.14, sy);
                roof_c *= 0.92 + 0.10 * bevel;

                // Shingles right along the cutaway rim catch warm golden light from the lantern below!
                warm_rim = (1.0 - keep) * smoothstep(0.0, 0.25, keep) * 2.2;
                roof_c += vec3(0.42, 0.26, 0.08) * warm_rim * flk;

                // Soft interior drop shadow just beyond the remaining roof edge onto the cabin floor.
                float rim_sh = (1.0 - keep) * smoothstep(0.0, 0.18, k + 0.14) * (1.0 - smoothstep(0.15, 0.65, k + 0.14));
                col *= 1.0 - 0.34 * rim_sh;
            }

            float alpha = roof_s.a * keep;
            col = mix(col, roof_c, alpha);
        }

        // Subtle Darkwood atmospheric perimeter forest vignette.
        vec2 vd = (uv - vec2(0.5, 0.5)) * vec2(1.52, 1.48);
        col *= 1.0 - 0.34 * clamp(dot(vd, vd), 0.0, 1.0);

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_state: float4,
    u_door: float4,
}

var effect = gfx::Pipeline { 0 };
var clearing_tex = gfx::Texture { 0 };
var cabin_tex = gfx::Texture { 0 };
var roof_tex = gfx::Texture { 0 };
var actors_tex = gfx::Texture { 0 };
var linear_smp = gfx::Sampler { 0 };
var built = false;
var clearing_ready = false;
var cabin_ready = false;
var roof_ready = false;

fn nearest_door(x: f64) -> f64 {
    return if x < (left + right) / 2.0 { left } else { right };
}

fn door(hinge_x: f64, closed: f64, open: f64, amount: f64) {
    save();
    translate(hinge_x, path_y - 6.2);
    rotate(mix_value(closed, open, ease_in_out(amount)));
    rect(0, -1.1, 12.2, 2.2, "#3a1e10");
    rect(0.3, -0.65, 11.6, 1.3, "#a8733f");
    ell(10.6, 0.0, 0.65, 0.65, "#26160e");
    restore();
}

export "roof-cutaway" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(CUTAWAY_FS);
        clearing_tex = gfx::texture2d(480, 300);
        cabin_tex = gfx::texture2d(480, 300);
        roof_tex = gfx::texture2d(480, 300);
        actors_tex = gfx::texture2d(960, 600);
        linear_smp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    if !clearing_ready { clearing_ready = gpu_upload_art(clearing_tex.id, "clearing"); }
    if !cabin_ready { cabin_ready = gpu_upload_art(cabin_tex.id, "cabin"); }
    if !roof_ready { roof_ready = gpu_upload_art(roof_tex.id, "roof"); }

    let phase = (time / 4.0) % 2.0;
    let x = if hover { clamp(px, 8.0, 152.0) } else { 20.0 + 136.0 * pingpong(phase) };
    let cut = toggle("cut");
    let inside = x >= left && x <= right;
    let target = if cut && inside { 0.0 } else { 1.0 };

    if last_time < 0.0 || (dt == 0.0 && time != last_time) {
        roof = target;
        origin = nearest_door(x);
        if cut && !hover {
            let entry = if phase < 1.0 { left } else { right };
            let exit_edge = if phase < 1.0 { right } else { left };
            origin = if inside { entry } else { exit_edge };
            let distance = abs(x - origin);
            let progress = clamp(distance / (34.0 * fade_seconds), 0.0, 1.0);
            roof = mix_value(1.0 - target, target, progress);
        }
    } else if dt == 0.0 && target != last_target {
        roof = target;
        origin = nearest_door(x);
    } else {
        if target != last_target && (roof <= 0.0 || roof >= 1.0) { origin = nearest_door(x); }
        let step = dt / fade_seconds;
        roof = roof + clamp(target - roof, -step, step);
    }
    last_target = target;
    last_time = time;

    let open_l = clamp((15.0 - abs(x - left - 2.0)) / 7.0, 0.0, 1.0);
    let open_r = clamp((15.0 - abs(x - right + 2.0)) / 7.0, 0.0, 1.0);

    var travel = if phase < 1.0 { 0.0 } else { PI };
    if hover {
        travel = if x < ranger.x { PI } else if x > ranger.x { 0.0 } else { ranger.last_aim };
    }
    steer_courier(ranger, time, x, path_y, travel, travel, travel);

    // Draw swinging wooden doors & steering courier cleanly at 960 x 600 so the GPU roof blends over them.
    buffer_start(960, 600, 6);
    door(left + 4.3, PI / 2.0, 0.2, open_l);
    door(right - 4.3, PI / 2.0, PI - 0.2, open_r);
    opacity(0.42);
    ell(ranger.x + 1.2, ranger.y + 1.5, 6.2, 4.4, "#06080c");
    opacity(1.0);
    draw_steering_courier(ranger);
    buffer_end();
    gpu_upload_buffer(actors_tex.id);

    let pack = Numbers {
        float4 { time as f32, roof as f32, origin as f32, ranger.x as f32 },
        float4 { open_l as f32, open_r as f32, 0.0, 0.0 },
    };

    gfx::begin_screen(float4 { 0.04, 0.06, 0.05, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, clearing_tex, linear_smp);
    gfx::bind_texture(gfx::FRAGMENT, 1, cabin_tex, linear_smp);
    gfx::bind_texture(gfx::FRAGMENT, 2, roof_tex, linear_smp);
    gfx::bind_texture(gfx::FRAGMENT, 3, actors_tex, linear_smp);
    gfx::uniforms(gfx::FRAGMENT, 0, pack);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
