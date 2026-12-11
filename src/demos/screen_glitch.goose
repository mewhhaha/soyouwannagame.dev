namespace screen_glitch_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// NieR: Automata YoRHa visor glitch shader over painted City Ruins ("bg/nier-city.webp"):
//   1. Horizontal scan-tears: variable-height slices & razor scanlines shifted sideways.
//   2. Hexagonal & block data-corruption: displaced hex data cells, mosaic blocks & wireframe shards.
//   3. Repeated rows: scanline-locked bands smeared horizontally into digital streaks.
//   4. RGB displacement & monochrome static bursts: channel separation & logic-virus signal noise.

let GLITCH = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_view;   // time, intensity, on a timer, colour split
        vec4 u_opts;   // repeated rows, bg_ready, 0, 0
    };
    layout(set = 2, binding = 0) uniform sampler2D u_bg;

    float hash(vec2 p) {
        p = fract(p * vec2(0.1031, 0.1030));
        p += dot(p, p.yx + 33.33);
        return fract((p.x + p.y) * p.x);
    }

    // Distance to an axis-aligned box centred at c with half-size hs
    float sd_box(vec2 p, vec2 c, vec2 hs) {
        vec2 d = abs(p - c) - hs;
        return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
    }

    // Returns (hex_edge_dist, hex_id.x, hex_id.y) in scaled space
    vec3 hex_grid(vec2 p) {
        vec2 r = vec2(1.0, 1.7320508);
        vec2 h = r * 0.5;
        vec2 a = mod(p, r) - h;
        vec2 b = mod(p - h, r) - h;
        vec2 gv = dot(a, a) < dot(b, b) ? a : b;
        vec2 id = p - gv;
        vec2 av = abs(gv);
        float edge = 0.5 - max(dot(av, normalize(vec2(1.0, 1.7320508))), av.x);
        return vec3(edge, id);
    }

    // Sample the haunting painted NieR City Ruins + minimalist cream/dark-grey YoRHa tactical HUD
    vec3 sample_scene(vec2 p, float now, float corrupt, bool bg_ok) {
        vec2 sp = clamp(p, vec2(0.001), vec2(0.999));
        vec3 col;
        if (bg_ok) {
            col = texture(u_bg, sp).rgb;
            // Subtle NieR muted cream-olive desaturated filmic balance
            float lum = dot(col, vec3(0.299, 0.587, 0.114));
            col = mix(col, vec3(lum) * vec3(1.03, 1.00, 0.90), 0.24);
        } else {
            // Clean atmospheric ruined-city fallback while texture uploads
            col = mix(vec3(0.76, 0.74, 0.65), vec3(0.32, 0.34, 0.28), pow(max(sp.y, 0.0), 1.3));
        }

        // Gentle visor vignette & ultra-fine horizontal scanline texture
        vec2 vc = (sp - 0.5) * vec2(1.6, 1.0);
        float vig = 1.0 - 0.36 * smoothstep(0.45, 1.15, length(vc));
        col *= vig;
        col *= 0.965 + 0.035 * sin(sp.y * 600.0 * 3.14159);

        // Aspect-corrected coordinates: (0..1.6, 0..1.0)
        vec2 a = vec2(sp.x * 1.6, sp.y);
        vec2 ctr = vec2(0.8, 0.5);
        vec2 rc = a - ctr;
        float rlen = length(rc);

        // Authentic YoRHa palette: warm parchment cream, dark tactical charcoal, alert crimson
        vec3 cream = vec3(0.87, 0.84, 0.74);
        vec3 dark_g = vec3(0.20, 0.19, 0.17);
        vec3 alert = vec3(0.86, 0.22, 0.18);
        vec3 hud_hi = mix(cream, alert, clamp(corrupt * 0.65, 0.0, 0.85));

        // 1. Four Corner YoRHa Tactical Brackets
        vec2 mirror_a = vec2(min(a.x, 1.6 - a.x), min(a.y, 1.0 - a.y));
        float b_h = step(0.055, mirror_a.x) * step(mirror_a.x, 0.145) * step(0.055, mirror_a.y) * step(mirror_a.y, 0.062);
        float b_v = step(0.055, mirror_a.y) * step(mirror_a.y, 0.135) * step(0.055, mirror_a.x) * step(mirror_a.x, 0.062);
        float b_dot = step(0.072, mirror_a.x) * step(mirror_a.x, 0.083) * step(0.072, mirror_a.y) * step(mirror_a.y, 0.083);
        // Thin dark shadow under brackets so cream reads sharply on pale overcast clouds
        float b_sh_h = step(0.053, mirror_a.x) * step(mirror_a.x, 0.148) * step(0.053, mirror_a.y) * step(mirror_a.y, 0.066);
        float b_sh_v = step(0.053, mirror_a.y) * step(mirror_a.y, 0.138) * step(0.053, mirror_a.x) * step(mirror_a.x, 0.066);
        col = mix(col, dark_g, max(b_sh_h, b_sh_v) * 0.62);
        col = mix(col, hud_hi, max(max(b_h, b_v), b_dot) * 0.90);

        // 2. Top-Left YoRHa Unit Status Strip & HP Gauge
        float panel_bg = 1.0 - smoothstep(0.0, 0.003, sd_box(a, vec2(0.285, 0.102), vec2(0.185, 0.036)));
        col = mix(col, dark_g, panel_bg * 0.58);
        // Thin cream vertical left accent bar
        float left_bar = 1.0 - smoothstep(0.0, 0.002, sd_box(a, vec2(0.106, 0.102), vec2(0.005, 0.034)));
        col = mix(col, hud_hi, left_bar * 0.92);
        // Classic NieR dotted top divider line
        if (a.x > 0.12 && a.x < 0.46 && abs(a.y - 0.074) < 0.0025) {
            float dots = step(0.45, fract(a.x * 55.0));
            col = mix(col, cream, dots * 0.78);
        }
        // Stepped YoRHa HP bar frame & fill
        float hp_outer = abs(sd_box(a, vec2(0.285, 0.104), vec2(0.160, 0.011))) - 0.0022;
        col = mix(col, cream, (1.0 - smoothstep(-0.001, 0.0015, hp_outer)) * 0.85);
        float hp_fill_len = 0.125 - 0.025 * corrupt;
        float hp_fill = 1.0 - smoothstep(0.0, 0.002, sd_box(a, vec2(0.132 + hp_fill_len, 0.104), vec2(hp_fill_len, 0.0065)));
        float hp_seg = step(0.16, fract(a.x * 48.0));
        col = mix(col, hud_hi, hp_fill * hp_seg * 0.92);
        // Secondary fine telemetry ticks below HP bar
        if (a.x > 0.125 && a.x < 0.36 && abs(a.y - 0.127) < 0.003) {
            float tk = step(0.35, fract(a.x * 32.0));
            col = mix(col, cream, tk * 0.65);
        }
        // Small blinking YoRHa status square pip
        float blink = step(0.35, fract(now * 1.4));
        float pip = 1.0 - smoothstep(0.0, 0.002, sd_box(a, vec2(0.448, 0.126), vec2(0.006, 0.006)));
        col = mix(col, mix(cream, alert, blink), pip * 0.9);

        // 3. Center YoRHa Tactical Pod Reticle
        float ang = atan(rc.y, rc.x);
        float outer_r = 0.105;
        float inner_r = 0.062;
        // Slowly rotating segmented outer ring
        float arc_seg = step(0.28, abs(sin((ang + now * 0.35) * 2.0)));
        float ring_o = (1.0 - smoothstep(0.0015, 0.0032, abs(rlen - outer_r))) * arc_seg;
        // Fine inner ring broken at cardinal axes
        float card_gap = smoothstep(0.012, 0.022, min(abs(rc.x), abs(rc.y)));
        float ring_i = (1.0 - smoothstep(0.0012, 0.0026, abs(rlen - inner_r))) * card_gap;
        // Thin dark shadow halo under rings for crisp contrast against bright sky
        float ring_sh = (1.0 - smoothstep(0.0035, 0.0065, abs(rlen - outer_r))) * arc_seg
                      + (1.0 - smoothstep(0.0030, 0.0055, abs(rlen - inner_r))) * card_gap;
        // 4 crisp inward crosshair ticks
        float tick_h = (1.0 - smoothstep(0.0012, 0.0024, abs(rc.y))) *
                       step(0.024, abs(rc.x)) * step(abs(rc.x), 0.052);
        float tick_v = (1.0 - smoothstep(0.0012, 0.0024, abs(rc.x))) *
                       step(0.024, abs(rc.y)) * step(abs(rc.y), 0.052);
        // 4 subtle diagonal range marks
        vec2 dr = vec2(rc.x + rc.y, rc.x - rc.y) * 0.7071;
        float diag_t = ((1.0 - smoothstep(0.0012, 0.0024, abs(dr.x))) + (1.0 - smoothstep(0.0012, 0.0024, abs(dr.y))))
                       * step(0.114, rlen) * step(rlen, 0.130);
        // Tiny center diamond reticle pip
        float diamond = 1.0 - smoothstep(0.005, 0.0075, abs(rc.x) + abs(rc.y));

        col = mix(col, dark_g, clamp(ring_sh, 0.0, 1.0) * 0.55);
        float ret_w = clamp(ring_o * 0.82 + ring_i * 0.65 + tick_h * 0.85 + tick_v * 0.85 + diag_t * 0.65, 0.0, 1.0);
        col = mix(col, hud_hi, ret_w);
        col = mix(col, mix(cream, alert, 0.3 + 0.7 * corrupt), diamond * 0.95);

        // 4. Bottom-Right Minimalist YoRHa Tactical Radar / Telemetry Box
        vec2 map_c = vec2(1.425, 0.845);
        vec2 map_hs = vec2(0.088, 0.072);
        float map_in = 1.0 - smoothstep(0.0, 0.002, sd_box(a, map_c, map_hs));
        float map_edge = 1.0 - smoothstep(-0.001, 0.002, abs(sd_box(a, map_c, map_hs)) - 0.0018);
        if (map_in > 0.01) {
            col = mix(col, dark_g, map_in * 0.62);
            vec2 mc = a - map_c;
            float mg = (1.0 - smoothstep(0.0008, 0.002, abs(mc.x))) + (1.0 - smoothstep(0.0008, 0.002, abs(mc.y)));
            float mring = 1.0 - smoothstep(0.001, 0.0025, abs(length(mc) - 0.044));
            float mdot = 1.0 - smoothstep(0.004, 0.006, length(mc));
            float sweep_ang = atan(mc.y, mc.x) - now * 1.1;
            float sweep = smoothstep(0.92, 1.0, cos(sweep_ang)) * step(length(mc), 0.056);
            col = mix(col, cream, clamp(mg * 0.22 + mring * 0.38 + sweep * 0.25, 0.0, 0.7));
            col = mix(col, hud_hi, mdot * 0.95);
        }
        col = mix(col, hud_hi, map_edge * 0.82);

        return col;
    }

    void main() {
        float now = u_view.x;
        float amount = clamp(u_view.y, 0.0, 1.0);
        bool timer_on = u_view.z > 0.5;
        float split_on = u_view.w;
        bool rows_on = u_opts.x > 0.5;
        bool bg_ok = u_opts.y > 0.5;

        // Burst timing: clean haunted city & YoRHa HUD -> sudden violent logic-virus burst -> warning flicker
        float cycle = mod(now, 2.6);
        float burst = timer_on ? (1.0 - smoothstep(0.48, 0.70, cycle)) : 1.0;
        if (timer_on) {
            burst = max(burst, (1.0 - smoothstep(0.0, 0.11, abs(cycle - 2.30))) * 0.52);
        }
        float power = amount * burst;
        float seed = floor(now * 18.0);
        float fast_seed = floor(now * 36.0);

        vec2 p = uv;
        float split = 0.0;
        float hex_tint_mode = 0.0;
        float hex_wire = 0.0;
        float static_mask = 0.0;

        if (power > 0.001) {
            // 1. Horizontal scan-tears (broad slices + sharp thin tears)
            float bands = floor(mix(7.0, 26.0, hash(vec2(seed, 1.0))));
            float band = floor(p.y * bands);
            float roll = hash(vec2(band, seed));
            if (roll > 1.0 - 0.44 * power) {
                p.x += (hash(vec2(band, seed + 3.0)) - 0.5) * 0.44 * power;
            }
            float thin = floor(p.y * 96.0);
            float troll = hash(vec2(thin, fast_seed + 5.0));
            if (troll > 1.0 - 0.14 * power) {
                p.x += (hash(vec2(thin, fast_seed + 6.0)) - 0.5) * 0.16 * power;
            }

            // 2a. NieR-signature Hexagonal Data-Corruption Clusters
            vec2 hex_uv = uv * vec2(16.0, 10.0) * 1.45;
            vec3 hx = hex_grid(hex_uv);
            float h_pick = hash(hx.yz * 0.37 + seed * 3.13);
            // Cluster corruption using coarse grid so corrupted hexes form dramatic geometric patches
            float h_cluster = hash(floor(uv * vec2(5.0, 3.5)) + seed * 1.7);
            float h_thresh = 1.0 - (0.14 + 0.18 * step(0.55, h_cluster)) * power;
            if (h_pick > h_thresh) {
                vec2 h_shift = (vec2(hash(hx.yz + seed), hash(hx.yz + seed + 7.0)) - 0.5) * vec2(0.28, 0.16) * power;
                p += h_shift;
                hex_wire = 1.0 - smoothstep(0.02, 0.075, hx.x);
                float h_style = hash(hx.yz + seed * 5.0 + 19.0);
                if (h_style > 0.80) hex_tint_mode = 1.0;        // dark charcoal corrupted cell
                else if (h_style > 0.64) hex_tint_mode = 2.0;   // cream data dropout cell
                else if (h_style > 0.54) hex_tint_mode = 3.0;   // monochrome static hex cell
                else if (h_style > 0.48) hex_tint_mode = 4.0;   // logic-virus crimson warning shard
            }

            // 2b. Rectangular displaced datamosh blocks
            vec2 blk = floor(uv * vec2(11.0, 8.0));
            float b_pick = hash(blk + seed * 7.0);
            if (b_pick > 1.0 - 0.15 * power) {
                p += (vec2(hash(blk + seed + 1.0), hash(blk + seed + 2.0)) - 0.5) * vec2(0.32, 0.18) * power;
            }

            // 3. Repeated rows: lock selected horizontal strips to a single row for long digital streaks
            if (rows_on) {
                float rows = 20.0;
                float strip = floor(uv.y * rows);
                if (hash(vec2(strip, seed + 11.0)) > 1.0 - 0.19 * power) {
                    p.y = (strip + 0.12) / rows;
                }
            }

            // 4. Monochrome static burst strips
            float s_band = floor(uv.y * 34.0);
            if (hash(vec2(s_band, fast_seed + 31.0)) > 1.0 - 0.11 * power) {
                static_mask = 0.72 * power;
            }

            // 5. Horizontal RGB channel split amplitude
            split = split_on * 0.028 * power * (0.45 + 0.9 * hash(vec2(band, seed + 9.0)));
        }

        p.x = fract(p.x);
        p.y = clamp(p.y, 0.0, 1.0);

        // Sample R, G, B separately when colour split is active
        vec3 col;
        if (split > 0.0002) {
            vec2 pr = vec2(fract(p.x + split), p.y);
            vec2 pb = vec2(fract(p.x - split), p.y);
            col = vec3(
                sample_scene(pr, now, power, bg_ok).r,
                sample_scene(p, now, power, bg_ok).g,
                sample_scene(pb, now, power, bg_ok).b
            );
        } else {
            col = sample_scene(p, now, power, bg_ok);
        }

        // Apply NieR hex-cell data corruption tints, wireframes & monochrome static bursts
        if (power > 0.001) {
            float lum = dot(col, vec3(0.299, 0.587, 0.114));
            float snow = hash(floor(gl_FragCoord.xy * 0.5) + fast_seed * 13.7);

            if (hex_tint_mode > 3.5) {
                col = mix(col, vec3(0.82, 0.16, 0.14) * (0.5 + 0.6 * lum), 0.72);
            } else if (hex_tint_mode > 2.5) {
                col = mix(vec3(snow * 0.92), vec3(lum), 0.25);
            } else if (hex_tint_mode > 1.5) {
                col = mix(col, vec3(0.86, 0.83, 0.74), 0.65);
            } else if (hex_tint_mode > 0.5) {
                col = mix(col, vec3(0.14, 0.14, 0.13), 0.75);
            }
            if (hex_wire > 0.01) {
                col = mix(col, vec3(0.90, 0.87, 0.78), hex_wire * 0.75);
            }

            // Monochrome static tear burst
            if (static_mask > 0.01) {
                float line_snow = hash(vec2(floor(gl_FragCoord.x * 0.35), floor(gl_FragCoord.y * 0.5)) + fast_seed * 29.0);
                vec3 mono = vec3(mix(lum, line_snow, 0.78)) * vec3(1.0, 0.98, 0.92);
                col = mix(col, mono, static_mask);
            }

            // Occasional high-contrast inverted / monochrome logic-virus band flip
            float flip_band = floor(uv.y * 15.0);
            if (hash(vec2(flip_band, seed + 21.0)) > 1.0 - 0.075 * power) {
                vec3 inv = vec3(1.0 - lum) * vec3(0.96, 0.93, 0.86);
                col = mix(1.0 - col, inv, 0.55);
            }
        }

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers { u_view: float4, u_opts: float4 }

var effect = gfx::Pipeline { 0 };
var bg_tex = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;
var bg_ready = false;

fn flag(name: const u8[:]) -> f32 {
    return if toggle(name) { 1.0 } else { 0.0 };
}

export "screen-glitch" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(GLITCH);
        bg_tex = gfx::texture2d(960, 600);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    if !bg_ready {
        bg_ready = gpu_upload_art(bg_tex.id, "bg/nier-city.webp");
    }

    let nums = Numbers {
        float4 { time as f32, number_control("intensity", 0.8) as f32, flag("timer"), flag("split") },
        float4 { flag("rows"), if bg_ready { 1.0 } else { 0.0 }, 0.0, 0.0 },
    };

    gfx::begin_screen(float4 { 0.08, 0.08, 0.07, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, bg_tex, linear);
    gfx::uniforms(gfx::FRAGMENT, 0, nums);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
