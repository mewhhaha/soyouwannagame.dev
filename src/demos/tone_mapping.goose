namespace tone_mapping_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let TONE_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctl; // x: time, y: exposure, z: curve_kind (0..3), w: split_x (0..160)
    };

    float hash21(vec2 p) {
        p = fract(p * vec2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
    }

    float vnoise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(
            mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
            mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
            u.y
        );
    }

    float fbm(vec2 p) {
        return vnoise(p) * 0.55 + vnoise(p * 2.13 + 7.1) * 0.30 + vnoise(p * 4.41 + 19.3) * 0.15;
    }

    float luma_of(vec3 c) {
        return dot(c, vec3(0.2126, 0.7152, 0.0722));
    }

    // Linear light to sRGB display value.
    vec3 encode_srgb(vec3 x) {
        vec3 v = clamp(x, 0.0, 1.0);
        return mix(12.92 * v, 1.055 * pow(max(v, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055, step(0.0031308, v));
    }

    float curve_scalar(float x, int kind) {
        float v = max(0.0, x);
        if (kind == 0) return min(1.0, v);
        if (kind == 1) {
            // Extended Reinhard with white point at 4.0.
            return min(1.0, v * (1.0 + v / 16.0) / (1.0 + v));
        }
        if (kind == 2) {
            // ACES Filmic fit.
            return clamp((v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14), 0.0, 1.0);
        }
        // AgX-like log-stop S-curve.
        float t = clamp((log2(max(v, 0.00001)) + 7.0) / 10.0, 0.0, 1.0);
        float s = t * t * (3.0 - 2.0 * t);
        return pow(max(s, 0.0), 2.2);
    }

    vec3 apply_tonemap(vec3 hdr, int kind) {
        vec3 c = max(hdr, vec3(0.0));
        if (kind == 3) {
            // AgX-like highlight desaturation: hot saturated primaries gracefully desaturate toward cream/white.
            float peak = max(c.r, max(c.g, c.b));
            float l = luma_of(c);
            float w = 0.85 * peak / (peak + 1.5);
            vec3 d = mix(c, vec3(l), w);
            return encode_srgb(vec3(curve_scalar(d.r, 3), curve_scalar(d.g, 3), curve_scalar(d.b, 3)));
        }
        return encode_srgb(vec3(curve_scalar(c.r, kind), curve_scalar(c.g, kind), curve_scalar(c.b, kind)));
    }

    // Procedural stone/brick studio wall & reflective slate floor in linear PBR reflectance.
    void studio_surface(vec2 p, out vec3 albedo, out vec3 normal, out float rough) {
        if (p.y >= 63.0) {
            // Perspective-foreshortened slate floor tiles with subtle specular sheen.
            float depth = max(p.y - 59.0, 0.8);
            vec2 fp = vec2((p.x - 80.0) * (28.0 / depth), 240.0 / depth);
            vec2 tile_id = floor(fp * 0.22);
            vec2 tf = fract(fp * 0.22);
            float seam_x = smoothstep(0.0, 0.045, tf.x) * smoothstep(0.0, 0.045, 1.0 - tf.x);
            float seam_y = smoothstep(0.0, 0.045, tf.y) * smoothstep(0.0, 0.045, 1.0 - tf.y);
            float seam = seam_x * seam_y;
            float stone = hash21(tile_id);
            float grain = fbm(fp * 0.65);
            float base_v = (0.16 + 0.07 * stone + 0.05 * grain) * mix(0.45, 1.0, seam);
            albedo = vec3(base_v * 0.94, base_v * 0.98, base_v * 1.08);
            // Slight floor tilt normal with micro-bump.
            float bx = (fbm(fp * 0.65 + vec2(0.15, 0.0)) - grain) * 0.45;
            float by = (fbm(fp * 0.65 + vec2(0.0, 0.15)) - grain) * 0.45;
            normal = normalize(vec3(bx, -0.35 + by, 0.92));
            rough = mix(0.65, 0.24 + 0.12 * grain, seam);
            return;
        }

        // Brick masonry wall above y = 63.
        float bw = 10.5;
        float bh = 5.0;
        float row = floor(p.y / bh);
        float shift = mod(row, 2.0) * (bw * 0.5);
        float bx_coord = (p.x + shift) / bw;
        float by_coord = p.y / bh;
        vec2 bid = vec2(floor(bx_coord), row);
        vec2 bf = vec2(fract(bx_coord), fract(by_coord));

        // Recessed mortar joints + bevel edges.
        float mx = smoothstep(0.03, 0.09, bf.x) * smoothstep(0.03, 0.09, 1.0 - bf.x);
        float my = smoothstep(0.05, 0.15, bf.y) * smoothstep(0.05, 0.15, 1.0 - bf.y);
        float brick_mask = mx * my;

        float rnd = hash21(bid * vec2(5.3, 1.9));
        float grain = fbm(p * 0.55 + bid * 3.1);
        vec3 brick_col = vec3(0.44 + 0.16 * rnd, 0.34 + 0.10 * rnd, 0.29 + 0.07 * rnd) * (0.84 + 0.30 * grain);
        vec3 mortar_col = vec3(0.20, 0.19, 0.21) * (0.85 + 0.25 * grain);
        albedo = mix(mortar_col, brick_col, brick_mask);

        // Dark skirting trim right where wall meets floor.
        float trim = smoothstep(61.0, 61.6, p.y);
        albedo = mix(albedo, vec3(0.14, 0.13, 0.16), trim);

        // Analytic bevel + surface grain normal for real directional spotlight shading.
        float nx = (smoothstep(0.03, 0.12, bf.x) - smoothstep(0.03, 0.12, 1.0 - bf.x)) * 0.55;
        float ny = (smoothstep(0.05, 0.18, bf.y) - smoothstep(0.05, 0.18, 1.0 - bf.y)) * 0.55;
        float gx = (fbm(p * 0.55 + vec2(0.3, 0.0)) - grain) * 0.6;
        float gy = (fbm(p * 0.55 + vec2(0.0, 0.3)) - grain) * 0.6;
        normal = normalize(vec3(nx + gx, ny + gy, 1.0));
        rough = mix(0.90, 0.58 + 0.18 * grain, brick_mask);
    }

    // True unbounded linear HDR scene radiance (values easily reach 50+ inside the light cores).
    vec3 scene_radiance(vec2 p, float now) {
        vec3 albedo;
        vec3 normal;
        float rough;
        studio_surface(p, albedo, normal, rough);

        // Cool dim studio ambient.
        vec3 rad = albedo * vec3(0.09, 0.11, 0.17);

        // Four intense colored HDR studio lights: Red, Cyan-Blue, Amber-Gold, Violet-Magenta.
        vec2 lpos[4];
        lpos[0] = vec2(26.0 + 2.8 * sin(now * 0.6), 38.0);
        lpos[1] = vec2(66.0 + 2.8 * sin(now * 0.6 + 1.7), 29.0);
        lpos[2] = vec2(104.0 + 2.8 * sin(now * 0.6 + 3.4), 42.0);
        lpos[3] = vec2(140.0 + 2.8 * sin(now * 0.6 + 5.1), 31.0);

        float lrad[4];
        lrad[0] = 17.5;
        lrad[1] = 15.5;
        lrad[2] = 17.5;
        lrad[3] = 15.5;

        vec3 lcol[4];
        lcol[0] = vec3(46.0, 6.2, 1.8);   // Hot crimson-red spotlight
        lcol[1] = vec3(3.8, 18.0, 46.0);  // Electric cyan-blue spotlight
        lcol[2] = vec3(46.0, 22.0, 2.0);  // Fiery amber-gold spotlight
        lcol[3] = vec3(28.0, 4.8, 46.0);  // Vivid violet-magenta spotlight

        for (int i = 0; i < 4; i++) {
            float fi = float(i);
            float flick = 1.0 + 0.10 * sin(now * (3.0 + fi) + fi * 2.0);
            vec2 delta = lpos[i] - p;
            vec2 dn = delta / lrad[i];
            float d2 = dot(dn, dn);

            // Soft spotlight pool + directional normal-mapped wall illumination.
            vec3 ldir = normalize(vec3(delta.x, delta.y, 14.0));
            float ndotl = max(dot(normal, ldir), 0.18);
            float atten = flick * exp(-d2 * 1.38) * (0.65 + 0.65 * ndotl);
            rad += albedo * lcol[i] * atten * 0.44;

            // Glossy reflection on the paved slate floor beneath each lamp.
            if (p.y >= 63.0) {
                vec2 rdelta = vec2((p.x - lpos[i].x) / (lrad[i] * 1.15), (p.y - (126.0 - lpos[i].y)) / (lrad[i] * 0.95));
                float rpool = exp(-dot(rdelta, rdelta) * 2.2) * (1.0 - rough) * 0.30 * flick;
                rad += lcol[i] * rpool;
            }

            // Direct glowing emitter bulb + filament core (far above 1.0!).
            float dist_px = length(delta);
            float housing = 1.0 - smoothstep(4.2, 4.8, dist_px);
            float bulb = 1.0 - smoothstep(2.6, 3.6, dist_px);
            float filament = exp(-(dist_px * dist_px) / 3.8);
            float halo = exp(-(dist_px * dist_px) / 58.0);
            rad = mix(rad, rad * 0.25 + vec3(0.06), housing * (1.0 - bulb));
            rad += lcol[i] * (filament * 2.1 + bulb * 0.55 + halo * 0.24) * flick;
        }
        return rad;
    }

    void main() {
        float now = u_ctl.x;
        float exposure = u_ctl.y;
        int kind = int(floor(u_ctl.z + 0.5));
        float split = u_ctl.w;
        vec2 p = uv * vec2(160.0, 100.0);

        vec3 hdr = scene_radiance(p, now) * exposure;
        vec3 col = p.x < split ? apply_tonemap(hdr, 0) : apply_tonemap(hdr, kind);

        // Crisp anti-aliased split divider with dark contrast edge.
        float div_px = abs(p.x - split) * 6.0;
        col = mix(col, vec3(0.04, 0.05, 0.08), (1.0 - smoothstep(1.4, 3.2, div_px)) * 0.72);
        col = mix(col, vec3(1.0), 1.0 - smoothstep(0.6, 1.5, div_px));

        // Live HDR tone-curve graph overlay card in the bottom-right corner.
        vec2 card_lo = vec2(111.0, 61.0);
        vec2 card_hi = vec2(156.5, 96.5);
        if (p.x >= card_lo.x && p.x <= card_hi.x && p.y >= card_lo.y && p.y <= card_hi.y) {
            vec3 card = mix(col * 0.18, vec3(0.045, 0.050, 0.075), 0.88);
            vec2 pad_lo = card_lo + vec2(3.0, 3.5);
            vec2 pad_hi = card_hi - vec2(2.5, 3.0);
            vec2 g = (p - pad_lo) / (pad_hi - pad_lo);

            // Crisp card border.
            float b_dist = min(min(p.x - card_lo.x, card_hi.x - p.x), min(p.y - card_lo.y, card_hi.y - p.y)) * 6.0;
            card = mix(vec3(0.32, 0.36, 0.48), card, smoothstep(0.8, 1.8, b_dist));

            if (g.x >= 0.0 && g.x <= 1.0 && g.y >= 0.0 && g.y <= 1.0) {
                float u_in = g.x * 6.0;       // Linear input 0..6
                float v_out = 1.0 - g.y;      // Display output 0..1

                // Subtle chart gridlines.
                float gx = abs(fract(u_in) - 0.5);
                float gy = abs(fract(v_out * 4.0) - 0.5);
                if (gx > 0.47 || gy > 0.46) card = mix(card, vec3(0.18, 0.20, 0.28), 0.55);

                // Dashed reference line at display ceiling y = 1.0 and input x = 1.0.
                float x1_dist = abs(u_in - 1.0) * 6.0 * (pad_hi.x - pad_lo.x) / 6.0;
                if (x1_dist < 1.0 && mod(floor(p.y * 3.0), 2.0) < 0.5) {
                    card = mix(card, vec3(0.38, 0.42, 0.56), 0.7);
                }

                // Clip curve (coral-red) with slope-corrected constant thickness.
                float y_clip = curve_scalar(u_in, 0);
                float s_clip = u_in < 1.0 ? 6.0 : 0.0;
                float d_clip = abs(v_out - y_clip) / sqrt(1.0 + s_clip * s_clip * 0.22);
                card = mix(card, vec3(1.0, 0.30, 0.36), (1.0 - smoothstep(0.015, 0.032, d_clip)) * 0.92);

                // Selected tone curve (luminous gold) with finite-difference slope correction.
                float y_cur = curve_scalar(u_in, kind);
                float y_cur2 = curve_scalar(u_in + 0.05, kind);
                float s_cur = (y_cur2 - y_cur) / 0.05;
                float d_cur = abs(v_out - y_cur) / sqrt(1.0 + s_cur * s_cur * 0.22);
                card = mix(card, vec3(1.0, 0.90, 0.34), 1.0 - smoothstep(0.016, 0.034, d_cur));

                // Glowing live exposure operating-point dot on the active curve.
                float ex_u = clamp(exposure, 0.05, 5.9);
                float ex_y = curve_scalar(ex_u, kind);
                vec2 dot_d = vec2((u_in - ex_u) * 0.22, v_out - ex_y);
                float d_dot = length(dot_d);
                card = mix(card, vec3(1.0, 1.0, 0.95), 1.0 - smoothstep(0.032, 0.052, d_dot));
            }
            col = card;
        }

        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers { u_ctl: float4 }

var effect = gfx::Pipeline { 0 };
var built = false;
var manual = false;
var last_exposure = 1.0;
var last_curve = 2.0;

export "tone-mapping" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(TONE_FS);
        built = true;
    }

    let slider = clamp(number_control("exposure", 1.0), 0.25, 4.0);
    let kind = clamp(number_control("curve", 2.0), 0.0, 3.0) as i64;
    if (slider != last_exposure || kind as f64 != last_curve) && time > 0.2 { manual = true; }
    last_exposure = slider;
    last_curve = kind as f64;
    let exposure = if manual { slider } else { 1.3 + 0.8 * sin(time * 0.7) };
    let split = if hover { clamp(px, 4.0, 156.0) } else { 80.0 + 50.0 * sin(time * 0.35) };

    fill_screen(effect, Numbers {
        float4 { time as f32, exposure as f32, kind as f32, split as f32 },
    });

    // Crisp side labels where space permits.
    if split > 28.0 {
        opacity(0.72);
        round_rect(3.0, 3.0, 23.0, 7.6, 2.0, "#0b0d18");
        opacity(1.0);
        label("CLIPPED", 5.2, 4.9, RED, 3.7, 0.0);
    }
    if split < 126.0 {
        opacity(0.72);
        round_rect(128.0, 3.0, 29.0, 7.6, 2.0, "#0b0d18");
        opacity(1.0);
        if kind == 0 {
            label("CLIP", 154.5, 4.9, RED, 3.7, 2.0);
        } else if kind == 1 {
            label("REINHARD", 154.5, 4.9, GOLD, 3.7, 2.0);
        } else if kind == 2 {
            label("ACES", 154.5, 4.9, GOLD, 3.7, 2.0);
        } else {
            label("AgX-LIKE", 154.5, 4.9, GOLD, 3.7, 2.0);
        }
    }
}
