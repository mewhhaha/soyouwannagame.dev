namespace mode_seven_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let MODE7_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_a;  // time, horizon_y, steer, cos_steer
        vec4 u_b;  // sin_steer, 0, 0, 0
    };

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float hash11(float p) {
        p = fract(p * 0.1031);
        p *= p + 33.33;
        p *= p + p;
        return fract(p);
    }

    // Dramatic Mute City twilight cyberpunk skyline above the horizon
    vec3 mute_city_sky(vec2 p, float horiz, float steer, float now) {
        float sy = clamp(p.y / max(horiz, 1.0), 0.0, 1.0);
        // Deep indigo zenith -> electric violet -> glowing magenta-amber twilight horizon
        vec3 top_c = vec3(0.035, 0.035, 0.14);
        vec3 mid_c = vec3(0.18, 0.075, 0.34);
        vec3 low_c = vec3(0.76, 0.24, 0.46);
        vec3 glow_c = vec3(1.0, 0.56, 0.34);
        vec3 col = sy < 0.55 ? mix(top_c, mid_c, sy / 0.55) : mix(mid_c, low_c, (sy - 0.55) / 0.45);
        col = mix(col, glow_c, pow(max(sy, 0.0), 5.0) * 0.72);

        // Twinkling upper-sky stars
        if (sy < 0.68) {
            vec2 g = vec2((p.x + steer * 18.0) * 1.1, p.y * 1.1);
            vec2 cell = floor(g);
            vec2 f = fract(g);
            float h = hash12(cell);
            if (h > 0.978) {
                vec2 ctr = vec2(hash12(cell + 3.1), hash12(cell + 17.7)) * 0.6 + 0.2;
                float d = length(f - ctr);
                float tw = 0.7 + 0.3 * sin(now * 2.4 + h * 40.0);
                float st = exp(-d * d / 0.025) * tw * (1.0 - sy / 0.68);
                col += vec3(0.85, 0.90, 1.0) * st;
            }
        }

        // Distant sunset glow orb behind skyline
        float sx_orb = (p.x - (86.0 - steer * 16.0)) / 24.0;
        float sy_orb = (p.y - horiz * 0.86) / 14.0;
        col += vec3(1.0, 0.42, 0.52) * exp(-(sx_orb * sx_orb + sy_orb * sy_orb) * 0.9) * 0.42;

        // Three parallax layers of futuristic Mute City megatowers
        for (int layer = 0; layer < 3; layer++) {
            float parallax = layer == 0 ? 18.0 : layer == 1 ? 34.0 : 58.0;
            float bwidth = layer == 0 ? 7.5 : layer == 1 ? 10.5 : 14.0;
            float max_h = (layer == 0 ? 0.52 : layer == 1 ? 0.40 : 0.28) * horiz;
            float bx = (p.x + steer * parallax + float(layer) * 43.0) / bwidth;
            float bid = floor(bx);
            float bf = fract(bx);
            float h_rand = hash11(bid + float(layer) * 71.3);
            float bh = max_h * (0.28 + 0.72 * h_rand * h_rand);
            float btop = horiz - bh;

            // Spire antenna on tall megatowers
            if (h_rand > 0.72 && abs(bf - 0.5) < 0.055 && p.y > btop - bh * 0.32 && p.y <= btop) {
                col = mix(col, vec3(0.22, 0.14, 0.36), 0.75);
                if (abs(p.y - (btop - bh * 0.30)) < 0.8) {
                    float blink = 0.5 + 0.5 * sin(now * 4.5 + bid * 3.1);
                    col += vec3(1.0, 0.22, 0.48) * blink;
                }
            }

            if (p.y >= btop && bf > 0.06 && bf < 0.94) {
                vec3 bcol = layer == 0 ? vec3(0.16, 0.09, 0.28)
                          : layer == 1 ? vec3(0.09, 0.06, 0.20)
                          : vec3(0.045, 0.04, 0.12);
                // Vertical neon edge strip on select skyscrapers
                float edge_n = min(bf - 0.06, 0.94 - bf);
                if (edge_n < 0.04 && hash11(bid * 3.7 + float(layer)) > 0.55) {
                    vec3 neon = hash11(bid * 7.1) > 0.5 ? vec3(0.18, 0.86, 1.0) : vec3(1.0, 0.20, 0.72);
                    bcol = mix(bcol, neon, 0.55 + 0.25 * float(layer));
                }
                // Lit skyscraper window matrix
                if (layer >= 1) {
                    vec2 wgrid = vec2((bf - 0.12) / 0.76 * (layer == 1 ? 4.0 : 5.0), (p.y - btop) / (layer == 1 ? 2.1 : 1.7));
                    vec2 wid = floor(wgrid);
                    vec2 wf = fract(wgrid);
                    float win = step(0.22, wf.x) * step(wf.x, 0.78) * step(0.26, wf.y) * step(wf.y, 0.76);
                    float lit = step(0.46, hash12(wid + vec2(bid * 11.3, float(layer) * 5.7)));
                    float cpick = hash12(wid * 1.7 + vec2(bid, 9.1));
                    vec3 wcol = cpick < 0.5 ? vec3(0.32, 0.92, 1.0)
                              : cpick < 0.82 ? vec3(1.0, 0.78, 0.36)
                              : vec3(1.0, 0.26, 0.74);
                    bcol = mix(bcol, wcol * (0.55 + 0.35 * float(layer - 1)), win * lit * 0.85);
                }
                // Glowing neon rooftop trim on front buildings
                if (p.y - btop < 0.85 && hash11(bid + 19.4) > 0.45) {
                    vec3 trim = hash11(bid + 5.2) > 0.5 ? vec3(0.20, 0.95, 1.0) : vec3(1.0, 0.24, 0.76);
                    bcol = mix(bcol, trim, 0.75);
                }
                col = bcol;
            }
        }

        // Horizon atmospheric neon city haze band
        float h_haze = exp(-max(horiz - p.y, 0.0) * 0.28);
        col = mix(col, vec3(0.56, 0.28, 0.58), h_haze * 0.55);
        return col;
    }

    // Evaluate the Mode 7 Mute City racetrack & lower metropolis at world floor coord (u, v)
    vec3 eval_track(float u, float v, float forward, float now) {
        float track_cx = 10.5 * sin(v / 42.0) + 4.2 * sin(v / 95.0);
        float d = u - track_cx;
        float ad = abs(d);
        float haze = clamp(forward / 300.0, 0.0, 0.86);
        vec3 haze_col = vec3(0.48, 0.24, 0.54);

        vec3 rgb;
        if (ad < 16.0) {
            // Sleek metallic Mute City racing surface with panel seams
            float u_norm = d / 16.0;
            float panel_x = abs(fract(d / 4.0) - 0.5);
            float panel_v = abs(fract(v / 14.0) - 0.5);
            float seam = max(smoothstep(0.45, 0.495, panel_x), smoothstep(0.46, 0.495, panel_v));
            float brushed = 0.94 + 0.06 * sin(d * 5.2) + 0.04 * hash12(floor(vec2(u * 2.0, v * 2.0)));
            vec3 deck = mix(vec3(0.16, 0.19, 0.28), vec3(0.24, 0.28, 0.40), 1.0 - abs(u_norm) * 0.55) * brushed;
            deck *= 1.0 - seam * 0.34;

            // Subtle twilight sky sheen down the center of the metallic deck
            deck += vec3(0.18, 0.12, 0.26) * (1.0 - u_norm * u_norm) * 0.38;

            // Thin glowing lane telemetry lines
            float lane_line = smoothstep(0.24, 0.06, abs(abs(d) - 7.8));
            float lane_dash = step(0.32, fract(v / 12.0));
            deck = mix(deck, vec3(0.30, 0.85, 1.0), lane_line * lane_dash * 0.65);

            // Glowing yellow & cyan boost pad chevrons (>>>) in the racing lane!
            float v_pad = mod(v, 52.0);
            if (v_pad > 8.0 && v_pad < 25.0 && ad < 5.6) {
                // V-shaped chevron arrows pointing forward (+v)
                float chev = fract((v_pad - ad * 0.95) / 4.2 - now * 1.4);
                float arrow = smoothstep(0.14, 0.24, chev) * (1.0 - smoothstep(0.56, 0.66, chev));
                float pad_border = smoothstep(5.6, 4.9, ad) * smoothstep(8.0, 9.2, v_pad) * smoothstep(25.0, 23.8, v_pad);
                vec3 boost_c = mix(vec3(0.08, 0.92, 1.0), vec3(1.0, 0.92, 0.18), smoothstep(0.24, 0.52, chev));
                deck = mix(deck, boost_c * 1.25, arrow * pad_border * 0.95);
                // Glowing cyan pad housing edge
                float housing = (1.0 - smoothstep(0.0, 0.55, abs(ad - 5.2))) * pad_border;
                deck = mix(deck, vec3(0.20, 0.95, 1.0), housing * 0.85);
            }

            // Iconic black-and-white checkered finish / lap line!
            float v_lap = mod(v, 150.0);
            if (v_lap < 6.4) {
                float cx = floor((d + 16.0) / 2.0);
                float cy = floor(v_lap / 1.6);
                float chk = mod(cx + cy, 2.0);
                vec3 chk_c = chk < 0.5 ? vec3(0.96, 0.98, 1.0) : vec3(0.08, 0.09, 0.14);
                deck = chk_c;
                // Neon accent framing the finish strip
                if (v_lap < 0.55 || v_lap > 5.85) deck = vec3(1.0, 0.86, 0.20);
            }

            // Neon barrier light reflection spilling onto the metallic track edges
            float edge_glow = exp(-max(16.0 - ad, 0.0) * 0.72);
            vec3 bar_tint = d < 0.0 ? vec3(0.10, 0.76, 1.0) : vec3(1.0, 0.18, 0.74);
            deck += bar_tint * edge_glow * 0.65;
            rgb = deck;
        } else if (ad < 19.6) {
            // Iconic F-ZERO glowing neon blue (left) / neon pink (right) barriers & warning curb!
            float inner = ad - 16.0;
            bool is_left = d < 0.0;
            vec3 neon_main = is_left ? vec3(0.14, 0.84, 1.0) : vec3(1.0, 0.20, 0.76);
            vec3 neon_hot = is_left ? vec3(0.76, 0.98, 1.0) : vec3(1.0, 0.78, 0.94);
            if (inner < 1.35) {
                // High-contrast diagonal energy bumper stripes
                float stripe = step(0.5, fract((v + inner * 2.5) / 6.5));
                rgb = stripe > 0.5 ? neon_main * 1.15 : vec3(0.12, 0.13, 0.22);
            } else if (inner < 2.65) {
                // Bright plasma energy rail core
                float pulse = 0.85 + 0.15 * sin(v * 0.35 - now * 6.0);
                float core = 1.0 - smoothstep(0.0, 0.65, abs(inner - 2.0));
                rgb = mix(neon_main, neon_hot, core) * (1.15 * pulse);
            } else {
                // Outer steel barrier support wall
                float post = step(0.75, fract(v / 10.0));
                rgb = mix(vec3(0.14, 0.16, 0.26), vec3(0.32, 0.36, 0.50), post);
            }
        } else {
            // Deep Mute City cyber metropolis far below the elevated circuit!
            vec2 city = vec2(u, v) * 0.085;
            vec2 block = floor(city);
            vec2 bf = fract(city);
            float road = (bf.x < 0.14 || bf.x > 0.86 || bf.y < 0.14 || bf.y > 0.86) ? 1.0 : 0.0;
            float h_blk = hash12(block);
            vec3 dark_city = mix(vec3(0.06, 0.05, 0.15), vec3(0.13, 0.09, 0.25), h_blk);
            // Glowing neon city avenues & moving light streaks below
            vec3 ave_col = hash12(block + 17.3) > 0.5 ? vec3(0.14, 0.58, 0.92) : vec3(0.88, 0.22, 0.64);
            vec3 col_c = mix(dark_city, ave_col * 0.55, road);
            // Tiny rooftop tower lights
            vec2 roof_f = fract(city * 4.0);
            float dot_l = step(0.72, roof_f.x) * step(0.72, roof_f.y) * step(0.62, hash12(floor(city * 4.0)));
            col_c += mix(vec3(1.0, 0.82, 0.36), vec3(0.28, 0.92, 1.0), h_blk) * dot_l * (1.0 - road) * 0.65;
            // Subtle shadow cast by the elevated circuit onto the city below
            float under_sh = smoothstep(19.6, 26.0, ad);
            rgb = col_c * (0.48 + 0.52 * under_sh);
        }

        return mix(rgb, haze_col, haze * haze * 0.85 + haze * 0.20);
    }

    void main() {
        float now = u_a.x;
        float horiz = u_a.y;
        float steer = u_a.z;
        float cs = u_a.w;
        float sn = u_b.x;

        vec2 p = uv * vec2(160.0, 100.0);

        if (p.y <= horiz) {
            vec3 sky = mute_city_sky(p, horiz, steer, now);
            color = vec4(clamp(sky, 0.0, 1.0), 1.0);
            return;
        }

        // 4x supersampled Mode 7 perspective floor for razor-sharp AA at 960x600!
        vec2 px_sz = vec2(160.0 / 960.0, 100.0 / 600.0);
        vec3 acc = vec3(0.0);
        for (int s = 0; s < 4; s++) {
            vec2 off = s == 0 ? vec2(-0.25, -0.35)
                     : s == 1 ? vec2(0.35, -0.25)
                     : s == 2 ? vec2(-0.35, 0.25)
                     : vec2(0.25, 0.35);
            vec2 sp = p + off * px_sz;
            float dy = max(sp.y - horiz, 0.22);
            float forward = 900.0 / dy;
            float side = (sp.x - 80.0) * forward / 86.0;
            float u = side * cs + forward * sn;
            float v = forward * cs - side * sn + now * 42.0;
            acc += eval_track(u, v, forward, now);
        }
        vec3 col = acc * 0.25;

        // Crisp glowing atmospheric horizon seam blending sky & Mode 7 plane
        float seam_glow = exp(-max(p.y - horiz, 0.0) * 1.15);
        col = mix(col, vec3(0.86, 0.42, 0.68), seam_glow * 0.55);

        col += (hash12(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    a: float4,
    b: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

export "mode-seven" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(MODE7_FS);
        built = true;
    }

    let steer = if hover { (px - 80.0) / 45.0 } else { sin(time * 0.45) * 0.6 };
    let horizon = number_control("horizon", 32);
    let cs = cos(steer);
    let sn = sin(steer);

    fill_screen(effect, Numbers {
        float4 { time as f32, horizon as f32, steer as f32, cs as f32 },
        float4 { sn as f32, 0.0, 0.0, 0.0 },
    });

    // Dynamic Blue Falcon hovering & banking cleanly into turns on top of the Mode 7 circuit!
    let bob = sin(time * 7.2) * 1.05;
    let ship_x = 80.0 + clamp(steer * 14.0, -24.0, 24.0);
    let ship_y = max(horizon + 24.0, 77.0) + bob;
    let bank = clamp(steer * 0.26, -0.34, 0.34);

    // Subtle track shadow beneath the hovering Blue Falcon
    ell(ship_x, ship_y + 11.5 - bob * 0.4, 15.5, 2.8, "rgba(6, 10, 26, 0.48)");

    // Crisp Blue Falcon sprite banking dynamically into turns (natural aspect 2.6853)
    save();
    translate(ship_x, ship_y);
    rotate(bank);
    draw_image("sprites/fzero-ship.webp", -29.0, -10.8, 58.0, 21.6);
    // Additive pulsing cyan plasma afterburner flares at twin rear thrusters
    let pulse = 0.85 + 0.15 * sin(time * 28.0);
    additive(true);
    radial_glow(-8.0, 2.8, 5.2 * pulse, "rgba(130, 244, 255, 0.85)", "rgba(0, 140, 255, 0.0)");
    radial_glow(8.0, 2.8, 5.2 * pulse, "rgba(130, 244, 255, 0.85)", "rgba(0, 140, 255, 0.0)");
    additive(false);
    restore();

    // Subtle F-ZERO Mute City arcade telemetry accents
    let kmh = 960.0 + 36.0 * sin(time * 1.9) - abs(steer) * 45.0;
    label("MUTE CITY", 4.0, 3.5, "#6ef2ff", 3.6);
    label_number(kmh, 0, 142.0, 3.5, SUN, 4.2, 2.0);
    label("KM/H", 156.0, 4.1, "#ff76d4", 3.2, 2.0);
}
