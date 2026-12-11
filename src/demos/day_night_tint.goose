namespace day_night_tint_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let DAY_NIGHT_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D t_farm;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctl; // x: time, y: hour (0..24), z: lights_on (0/1), w: 0
    };

    const float HOURS[11] = float[11](0.0, 4.5, 6.2, 7.8, 10.0, 15.2, 17.4, 19.2, 20.6, 22.0, 24.0);
    const vec3 TINTS[11] = vec3[11](
        vec3(0.17, 0.23, 0.48),  // 00:00 deep indigo midnight
        vec3(0.20, 0.26, 0.52),  // 04:30 pre-dawn blue
        vec3(0.95, 0.62, 0.62),  // 06:12 rose dawn
        vec3(1.02, 0.90, 0.78),  // 07:48 crisp golden morning
        vec3(1.02, 1.01, 0.98),  // 10:00 bright noon
        vec3(1.02, 1.00, 0.96),  // 15:12 afternoon sun
        vec3(1.06, 0.84, 0.62),  // 17:24 golden hour
        vec3(0.98, 0.48, 0.36),  // 19:12 fiery warm sunset
        vec3(0.42, 0.34, 0.60),  // 20:36 twilight purple-blue
        vec3(0.20, 0.25, 0.50),  // 22:00 nightfall
        vec3(0.17, 0.23, 0.48)   // 24:00 midnight
    );

    vec3 tint_at(float h) {
        float hr = mod(h, 24.0);
        for (int i = 0; i < 10; i++) {
            if (hr >= HOURS[i] && hr <= HOURS[i + 1]) {
                float f = (hr - HOURS[i]) / max(HOURS[i + 1] - HOURS[i], 0.0001);
                float u = f * f * (3.0 - 2.0 * f);
                return mix(TINTS[i], TINTS[i + 1], u);
            }
        }
        return TINTS[0];
    }

    float hash21(vec2 p) {
        p = fract(p * vec2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
    }

    // Soft elliptical glow pool in aspect-corrected screen space.
    float light_pool(vec2 p, vec2 c, vec2 r) {
        vec2 d = (p - c) / r;
        float d2 = dot(d, d);
        float k = max(0.0, 1.0 - d2);
        return k * k;
    }

    void main() {
        float now = u_ctl.x;
        float hour = mod(u_ctl.y, 24.0);
        float lights_on = u_ctl.z;

        // Bottom time-of-day indicator strip.
        if (uv.y >= 0.935) {
            float bar_h = uv.x * 24.0;
            vec3 ramp = tint_at(bar_h);
            // Boost ramp saturation slightly so the 24h palette reads clearly.
            ramp = pow(max(ramp, vec3(0.0)), vec3(0.88));
            float top_sep = 1.0 - smoothstep(0.0, 1.6, (uv.y - 0.935) * 600.0);
            vec3 bar_col = mix(ramp, vec3(0.08, 0.10, 0.16), top_sep * 0.85);

            // Subtle 3-hour tick marks along the bottom edge.
            float tick_dist = abs(fract(bar_h / 3.0 + 0.5) - 0.5) * 3.0 * (960.0 / 24.0);
            if (uv.y > 0.972 && tick_dist < 1.0) {
                bar_col = mix(bar_col, vec3(1.0), 0.35);
            }

            // Crisp glowing vertical cursor marking the active hour.
            float dh = abs(bar_h - hour);
            dh = min(dh, 24.0 - dh);
            float cursor_px = dh * (960.0 / 24.0);
            bar_col = mix(bar_col, vec3(0.04, 0.05, 0.10), (1.0 - smoothstep(2.0, 4.2, cursor_px)) * 0.85);
            bar_col = mix(bar_col, vec3(1.0, 0.98, 0.90), 1.0 - smoothstep(1.0, 2.2, cursor_px));
            color = vec4(clamp(bar_col, 0.0, 1.0), 1.0);
            return;
        }

        vec3 base = texture(t_farm, uv).rgb;
        float base_luma = dot(base, vec3(0.2126, 0.7152, 0.0722));
        vec3 grade = tint_at(hour);

        // 0 in daylight, 1 at midnight.
        float night = clamp((1.0 - (grade.r + grade.g + grade.b) / 3.0) / 0.62, 0.0, 1.0);
        // Dusk/dawn warmth factor for horizon glow.
        float dawn_d = (hour - 6.3) / 1.35;
        float dusk_d = (hour - 19.0) / 1.45;
        float dawn_w = exp(-(dawn_d * dawn_d));
        float dusk_w = exp(-(dusk_d * dusk_d));
        float twilight = clamp(dawn_w + dusk_w, 0.0, 1.0);

        // Sky isolation mask tuned to stardew-farm.webp (bright upper sky behind trees & cottage).
        float sky_mask = smoothstep(0.66, 0.80, base_luma) * (1.0 - smoothstep(0.27, 0.37, uv.y));

        // Base ambient multiplication pass (the core Stardew Valley day/night grade).
        vec3 lit_col = base * grade;

        // Deepen night sky into rich starry indigo and warm sunrise/sunset clouds.
        vec3 night_sky = mix(vec3(0.05, 0.08, 0.22), vec3(0.14, 0.20, 0.42), smoothstep(0.0, 0.30, uv.y));
        lit_col = mix(lit_col, mix(lit_col, night_sky, 0.72), sky_mask * night);
        vec3 sunset_glow = mix(vec3(1.0, 0.42, 0.34), vec3(1.0, 0.78, 0.46), smoothstep(0.02, 0.26, uv.y));
        lit_col = mix(lit_col, mix(lit_col, sunset_glow, 0.36), sky_mask * twilight);

        // Crisp twinkling stars + subtle crescent moon in the open night sky.
        if (sky_mask > 0.02 && night > 0.35) {
            float star_vis = smoothstep(0.35, 0.82, night) * sky_mask;
            vec2 sg = uv * vec2(150.0, 94.0);
            vec2 scell = floor(sg);
            vec2 sf = fract(sg) - 0.5;
            float rnd = hash21(scell);
            if (rnd > 0.90) {
                vec2 jitter = (vec2(hash21(scell + 11.3), hash21(scell + 27.1)) - 0.5) * 0.58;
                float d_star = length(sf - jitter);
                float size = mix(0.09, 0.20, fract(rnd * 37.0));
                float twinkle = 0.55 + 0.45 * sin(now * (1.8 + 3.2 * fract(rnd * 19.0)) + rnd * 60.0);
                float star = exp(-(d_star * d_star) / (size * size)) * twinkle;
                vec3 star_hue = mix(vec3(0.84, 0.92, 1.0), vec3(1.0, 0.95, 0.80), fract(rnd * 53.0));
                lit_col += star_hue * star * star_vis * 1.15;
            }

            // Soft silver-cream crescent moon in the upper left sky.
            vec2 mp = (uv - vec2(0.285, 0.115)) * vec2(1.6, 1.0);
            float moon_disc = 1.0 - smoothstep(0.032, 0.036, length(mp));
            float moon_cut = 1.0 - smoothstep(0.027, 0.032, length(mp - vec2(0.014, -0.008)));
            float crescent = clamp(moon_disc - moon_cut, 0.0, 1.0);
            float moon_halo = exp(-dot(mp, mp) * 140.0) * 0.25;
            lit_col += (vec3(0.95, 0.97, 1.0) * crescent * 0.95 + vec3(0.55, 0.70, 1.0) * moon_halo) * star_vis;
        }

        // Warm cottage windows, porch lantern, light spill, and garden fireflies!
        float light_amt = lights_on * smoothstep(0.08, 0.65, night + twilight * 0.35);
        if (light_amt > 0.005) {
            float flick = 1.0 + 0.045 * sin(now * 9.3) + 0.030 * sin(now * 16.7 + 1.4);

            // Six exact light positions on the painted stardew-farm cottage.
            float p_w1 = light_pool(uv, vec2(0.561, 0.517), vec2(0.075, 0.095));
            float p_door = light_pool(uv, vec2(0.609, 0.520), vec2(0.058, 0.080));
            float p_lan = light_pool(uv, vec2(0.640, 0.516), vec2(0.090, 0.115));
            float p_w2 = light_pool(uv, vec2(0.668, 0.530), vec2(0.075, 0.095));
            float p_s1 = light_pool(uv, vec2(0.746, 0.522), vec2(0.072, 0.092));
            float p_s2 = light_pool(uv, vec2(0.822, 0.503), vec2(0.055, 0.078));
            // Broad warm spill onto the porch steps, garden path, and flower pots.
            float p_porch = light_pool(uv, vec2(0.615, 0.585), vec2(0.185, 0.145)) * 0.65;

            float spill = clamp(max(max(max(p_w1, p_door), max(p_lan, p_w2)), max(max(p_s1, p_s2), p_porch)), 0.0, 1.0);

            // Cut the darkness back toward warm candlelight where the lamps reach.
            vec3 warm_cut = mix(grade, vec3(1.12, 0.88, 0.56), clamp(spill * light_amt * 0.92 * flick, 0.0, 1.0));
            lit_col = mix(lit_col, base * warm_cut, spill * light_amt * 0.90);

            // Detect actual warm golden glass panes inside the cottage window boxes.
            float warm_pane = smoothstep(0.62, 0.85, base.r) * smoothstep(0.45, 0.72, base.g) * (1.0 - smoothstep(0.45, 0.70, base.b));
            float in_cabin_win =
                step(0.542, uv.x) * step(uv.x, 0.578) * step(0.475, uv.y) * step(uv.y, 0.552) +
                step(0.594, uv.x) * step(uv.x, 0.622) * step(0.486, uv.y) * step(uv.y, 0.548) +
                step(0.628, uv.x) * step(uv.x, 0.651) * step(0.488, uv.y) * step(uv.y, 0.548) +
                step(0.654, uv.x) * step(uv.x, 0.684) * step(0.490, uv.y) * step(uv.y, 0.568) +
                step(0.733, uv.x) * step(uv.x, 0.760) * step(0.484, uv.y) * step(uv.y, 0.558) +
                step(0.812, uv.x) * step(uv.x, 0.834) * step(0.472, uv.y) * step(uv.y, 0.538);
            float pane_glow = clamp(in_cabin_win, 0.0, 1.0) * warm_pane;

            // Additive warm bloom from glowing windows & porch lantern.
            vec3 core_halo =
                vec3(1.0, 0.76, 0.34) * (
                    exp(-dot((uv - vec2(0.561, 0.517)) * vec2(1.6, 1.0), (uv - vec2(0.561, 0.517)) * vec2(1.6, 1.0)) * 220.0) * 0.45 +
                    exp(-dot((uv - vec2(0.640, 0.516)) * vec2(1.6, 1.0), (uv - vec2(0.640, 0.516)) * vec2(1.6, 1.0)) * 260.0) * 0.65 +
                    exp(-dot((uv - vec2(0.668, 0.530)) * vec2(1.6, 1.0), (uv - vec2(0.668, 0.530)) * vec2(1.6, 1.0)) * 220.0) * 0.45 +
                    exp(-dot((uv - vec2(0.746, 0.522)) * vec2(1.6, 1.0), (uv - vec2(0.746, 0.522)) * vec2(1.6, 1.0)) * 240.0) * 0.40 +
                    exp(-dot((uv - vec2(0.822, 0.503)) * vec2(1.6, 1.0), (uv - vec2(0.822, 0.503)) * vec2(1.6, 1.0)) * 280.0) * 0.30
                );
            lit_col += vec3(1.0, 0.84, 0.46) * pane_glow * light_amt * 0.85 * flick;
            lit_col += core_halo * light_amt * flick;

            // Glowing golden-lime fireflies drifting lazily over the garden and wildflowers.
            float firefly_vis = lights_on * smoothstep(0.28, 0.75, night);
            if (firefly_vis > 0.01 && uv.y > 0.38) {
                for (int k = 0; k < 14; k++) {
                    float fk = float(k);
                    vec2 home = vec2(
                        0.08 + 0.84 * hash21(vec2(fk * 3.7, 1.9)),
                        0.48 + 0.40 * hash21(vec2(fk * 7.1, 4.3))
                    );
                    vec2 drift = vec2(
                        0.032 * sin(now * (0.45 + 0.25 * fract(fk * 0.37)) + fk * 2.1),
                        0.022 * cos(now * (0.60 + 0.20 * fract(fk * 0.61)) + fk * 3.7)
                    );
                    vec2 fp = (uv - (home + drift)) * vec2(1.6, 1.0);
                    float d2 = dot(fp, fp);
                    float pulse = pow(max(0.5 + 0.5 * sin(now * (1.7 + 0.8 * fract(fk * 0.29)) + fk * 5.0), 0.0), 2.2);
                    float core = exp(-d2 * 24000.0);
                    float halo = exp(-d2 * 1400.0) * 0.35;
                    lit_col += (vec3(1.0, 0.98, 0.68) * core + vec3(0.75, 0.95, 0.28) * halo) * pulse * firefly_vis;
                }
            }
        }

        color = vec4(clamp(lit_col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers { u_ctl: float4 }

var effect = gfx::Pipeline { 0 };
var farm_tex = gfx::Texture { 0 };
var samp = gfx::Sampler { 0 };
var built = false;
var art_loaded = false;

var manual = false;
var last_slider = 12.0;
let DAY = 30.0;

export "day-night-tint" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(DAY_NIGHT_FS);
        farm_tex = gfx::texture2d(960, 600);
        samp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    if !art_loaded {
        art_loaded = gpu_upload_art(farm_tex.id, "bg/stardew-farm.webp");
    }

    let slider = clamp(number_control("hour", 12.0), 0.0, 24.0);
    let lights_on = toggle("lights");
    if slider != last_slider && time > 0.2 { manual = true; }
    last_slider = slider;
    let hour = if manual { slider } else { (6.0 + time * 24.0 / DAY) % 24.0 };

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, farm_tex, samp);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { time as f32, hour as f32, if lights_on { 1.0 } else { 0.0 }, 0.0 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    // Crisp clock & phase badge in top-left corner.
    let whole_h = floor(hour) as i64 % 24;
    let mins = floor((hour - floor(hour)) * 60.0) as i64;
    opacity(0.68);
    round_rect(3.0, 3.0, 35.0, 8.2, 2.0, "#0a0d1b");
    opacity(1.0);
    label_number(whole_h as f64, 0, 9.5, 5.1, WHITE, 4.0, 2.0);
    label(":", 10.7, 4.9, STONE, 4.0, 1.0);
    if mins < 10 {
        label("0", 12.0, 5.1, WHITE, 4.0, 0.0);
        label_number(mins as f64, 0, 14.4, 5.1, WHITE, 4.0, 0.0);
    } else {
        label_number(mins as f64, 0, 12.0, 5.1, WHITE, 4.0, 0.0);
    }
    if hour >= 5.2 && hour < 8.5 {
        label("DAWN", 35.5, 5.3, "#ffbe9e", 3.5, 2.0);
    } else if hour >= 8.5 && hour < 17.0 {
        label("DAY", 35.5, 5.3, GOLD, 3.5, 2.0);
    } else if hour >= 17.0 && hour < 20.5 {
        label("DUSK", 35.5, 5.3, "#ff9966", 3.5, 2.0);
    } else {
        label("NIGHT", 35.5, 5.3, SKY, 3.5, 2.0);
    }
}
