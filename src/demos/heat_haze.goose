namespace heat_haze_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Super Mario Sunshine tropical heat haze shader rendered at 960x600 HD over painted Isle Delfino
// beach & volcano artwork ("bg/sunshine-beach.webp"). Multi-frequency convective noise scrolls
// upward to refract hot air over sun-baked sand, terracotta roofs, and the volcanic horizon.

let SUNSHINE_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_view;   // time, strength (0..3), haze_on (0/1), show_mask (0/1)
        vec4 u_ptr;    // px_uv (0..1), py_uv (0..1), hover (0/1), bg_ready (0/1)
    };
    layout(set = 2, binding = 0) uniform sampler2D u_bg;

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

    // Convective upward-rising tropical thermal shimmer field (returns signed 2D refraction vector)
    vec2 thermal_offset(vec2 p, float now) {
        // Three frequency bands rising upward at buoyant convective speeds (sampling y + time climbs up!)
        vec2 q1 = vec2(p.x * 24.0, p.y * 11.0 + now * 1.45);
        vec2 q2 = vec2(p.x * 52.0 + 7.3, p.y * 23.0 + now * 2.55);
        vec2 q3 = vec2(p.x * 96.0 + 19.1, p.y * 42.0 + now * 3.80);

        float nx = (noise(q1) - 0.5) * 0.58 + (noise(q2) - 0.5) * 0.28 + (noise(q3) - 0.5) * 0.14;
        float ny = (noise(q1 * 1.25 + vec2(4.7, 11.3)) - 0.5) * 0.65 +
                   (noise(q2 * 1.15 + vec2(9.1, 3.2)) - 0.5) * 0.35;

        // Subtle horizontal sine-wave mirage ripple characteristic of Super Mario Sunshine
        float wave = sin(p.y * 58.0 + now * 6.2 + noise(q1 * 0.5) * 6.0) * 0.22;
        return vec2(nx + wave, ny * 0.52);
    }

    // Spatial heat intensity mask calibrated to the Isle Delfino beach, terracotta roofs & volcano:
    // Strong along the sunlit beach/horizon and rising off the volcano & rooftops; ZERO in high sky!
    float heat_mask(vec2 p) {
        // 1. Shimmering horizon mirage band along the bay & headland (y ~ 0.48)
        float above_h = 0.49 - p.y;
        float horizon_band = above_h > 0.0
            ? exp(-above_h / 0.075)
            : exp(above_h / 0.24);

        // 2. Sun-baked golden beach sand thermal rise (lower half)
        float beach_heat = smoothstep(0.50, 0.84, p.y) * (0.65 + 0.35 * (1.0 - smoothstep(0.45, 0.95, p.x)));

        // 3. Hot Mediterranean terracotta rooftops convection (left village x < 0.45)
        float roof_x = 1.0 - smoothstep(0.32, 0.50, p.x);
        float roof_y = smoothstep(0.18, 0.34, p.y) * (1.0 - smoothstep(0.56, 0.72, p.y));
        float roof_plume = roof_x * roof_y * 0.85;

        // 4. Rising convective thermal column above Corona Mountain volcanic peak (x ~ 0.55)
        float h_volc = 0.44 - p.y;
        float spread = 0.07 + 0.32 * max(h_volc, 0.0);
        float lat = (p.x - 0.56) / spread;
        float volcano_plume = h_volc > 0.0
            ? exp(-h_volc / 0.22) * exp(-lat * lat) * smoothstep(0.0, 0.04, h_volc) * 1.15
            : 0.0;

        // 5. Optional interactive rising heat plume when user hovers over the scene
        float hover_plume = 0.0;
        if (u_ptr.z > 0.5) {
            float hh = (u_ptr.y + 0.04) - p.y;
            float hs = 0.035 + 0.26 * max(hh, 0.0);
            float hl = (p.x - u_ptr.x) / hs;
            hover_plume = hh > 0.0
                ? exp(-hh / 0.28) * exp(-hl * hl) * smoothstep(0.0, 0.025, hh) * 1.35
                : 0.0;
        }

        float m = max(max(horizon_band * 0.92, beach_heat * 0.72), max(roof_plume, max(volcano_plume, hover_plume)));
        // Keep the high tropical blue sky completely crisp & undisturbed (except volcano tip/hover)
        float sky_cut = smoothstep(0.10, 0.25, p.y);
        return clamp(max(m * sky_cut, max(volcano_plume * 0.85, hover_plume)), 0.0, 1.45);
    }

    void main() {
        float now = u_view.x;
        float strength = u_view.y;
        bool haze_on = u_view.z > 0.5;
        bool show_mask = u_view.w > 0.5;
        bool bg_ok = u_ptr.w > 0.5;

        float mask_raw = heat_mask(uv);
        float active_mask = mask_raw * (haze_on ? 1.0 : 0.0);

        vec2 disp = thermal_offset(uv, now);
        vec2 uv_shift = disp * vec2(0.017, 0.009) * strength * active_mask;
        vec2 sample_uv = clamp(uv + uv_shift, vec2(0.002), vec2(0.998));

        vec3 col;
        if (bg_ok) {
            // Subtle refractive optical dispersion (slight warm/cool split on peak heat crests)
            vec2 ca = uv_shift * 0.16;
            float r_ch = texture(u_bg, clamp(sample_uv + ca, vec2(0.002), vec2(0.998))).r;
            float g_ch = texture(u_bg, sample_uv).g;
            float b_ch = texture(u_bg, clamp(sample_uv - ca, vec2(0.002), vec2(0.998))).b;
            col = vec3(r_ch, g_ch, b_ch);
        } else {
            // Tropical sunlit fallback while webp decodes
            col = mix(vec3(0.14, 0.56, 0.96), vec3(0.96, 0.86, 0.58), smoothstep(0.35, 0.80, uv.y));
        }

        // Subtle sunlit horizon mirage shimmer & dancing bay sparkles (when haze is ON)
        if (haze_on) {
            float hor_zone = exp(-sq((uv.y - 0.49) / 0.055)) * smoothstep(0.38, 0.55, uv.x);
            float mirage_crest = smoothstep(0.18, 0.62, abs(disp.x));
            col += vec3(0.22, 0.24, 0.18) * hor_zone * mirage_crest * clamp(strength, 0.0, 2.0) * 0.42;

            // Warm sunlit air luminance bloom on strong sand/volcano shimmer
            float air_haze = smoothstep(0.45, 1.2, mask_raw) * clamp(strength * 0.35, 0.0, 0.45);
            col = mix(col, col + vec3(0.12, 0.09, 0.03), air_haze * (0.4 + 0.6 * mirage_crest));
        }

        // Subtle live sparkling sunlight glints on the turquoise tropical bay water
        float bay_m = smoothstep(0.49, 0.58, uv.y) * (1.0 - smoothstep(0.76, 0.88, uv.y)) * smoothstep(0.48, 0.64, uv.x);
        float glint = smoothstep(0.87, 0.99, sin(uv.x * 115.0 + now * 2.4 + noise(uv * 32.0) * 8.0) *
                                             cos(uv.y * 75.0 - now * 1.8));
        col += vec3(0.45, 0.48, 0.38) * glint * bay_m * 0.55;

        // Optional Debug Mask + Live Distortion Vector / Ripple Field Overlay
        if (show_mask) {
            float m_vis = clamp(mask_raw, 0.0, 1.0);
            // Warm thermal heatmap: untouched sky stays clear, hot regions glow amber -> crimson
            vec3 heat_col = mix(vec3(1.0, 0.68, 0.08), vec3(1.0, 0.12, 0.16), smoothstep(0.35, 0.95, m_vis));
            col = mix(col, heat_col, m_vis * 0.52);

            // Animated distortion wave contour & upward flow ticks inside the active heat mask
            float flow_contour = smoothstep(0.42, 0.50, abs(fract((disp.x * 2.4 + uv.y * 8.0 + now * 0.65)) - 0.5));
            col = mix(col, vec3(1.0, 0.95, 0.72), flow_contour * m_vis * 0.42);

            // Crisp grid of tiny distortion flow needles showing local UV shift direction & strength
            vec2 g_cell = uv * vec2(32.0, 20.0);
            vec2 g_f = fract(g_cell) - 0.5;
            vec2 v_dir = disp * max(strength, 0.4) * m_vis * 0.65;
            float v_len = length(v_dir);
            if (v_len > 0.03) {
                vec2 dir_n = v_dir / v_len;
                float proj = clamp(dot(g_f, dir_n), 0.0, min(v_len, 0.38));
                float seg_d = length(g_f - dir_n * proj);
                float needle = 1.0 - smoothstep(0.03, 0.065, seg_d);
                col = mix(col, vec3(1.0, 0.98, 0.85), needle * m_vis * 0.75);
            }
        }

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_view: float4,
    u_ptr: float4,
}

var effect = gfx::Pipeline { 0 };
var bg_tex = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;
var bg_ready = false;

export "heat-haze" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(SUNSHINE_FS);
        bg_tex = gfx::texture2d(960, 600);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }
    if !bg_ready {
        bg_ready = gpu_upload_art(bg_tex.id, "bg/sunshine-beach.webp");
    }

    let on = toggle("haze");
    let strength = number_control("strength", 1);
    let show_mask = toggle("mask");

    let nums = Numbers {
        float4 { time as f32, strength as f32, if on { 1.0 } else { 0.0 }, if show_mask { 1.0 } else { 0.0 } },
        float4 { (px / 160.0) as f32, (py / 100.0) as f32, if hover { 1.0 } else { 0.0 }, if bg_ready { 1.0 } else { 0.0 } },
    };

    gfx::begin_screen(float4 { 0.14, 0.56, 0.96, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, bg_tex, linear);
    gfx::uniforms(gfx::FRAGMENT, 0, nums);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
