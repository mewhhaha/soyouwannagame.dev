namespace silhouette_lighting_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// INSIDE-style moody steel-blue industrial concrete hall rendered at 960x600 on the GPU.
// A slanted volumetric light shaft illuminates the hazy back concrete wall behind a dark
// silhouetted figure; mid-ground columns interrupt the beam, and the fill slider controls
// foreground brightness so you can see how silhouette contrast separates figure from wall.

let SIL_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_scn;   // time, beam_x, fill, 0
    };

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float vnoise(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(
            mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
            mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x),
            u.y
        );
    }

    float fbm(vec2 p) {
        float v = 0.0;
        float a = 0.5;
        mat2 m = mat2(0.8, 0.6, -0.6, 0.8);
        for (int i = 0; i < 4; i++) {
            v += a * vnoise(p);
            p = m * p * 2.03 + vec2(11.3, 4.7);
            a *= 0.5;
        }
        return v;
    }

    float sd_taper(vec2 p, vec2 a, vec2 b, float ra, float rb) {
        vec2 pa = p - a;
        vec2 ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
        return length(pa - ba * h) - mix(ra, rb, h);
    }

    // Backlit standing figure silhouette at (77, 78) with subtle idle breathing.
    float sd_figure(vec2 p, float t) {
        float breathe = sin(t * 1.9) * 0.25;
        vec2 feet = vec2(77.0, 78.2);
        vec2 hip = feet + vec2(0.0, -10.8);
        vec2 sh = feet + vec2(0.3, -19.2 - breathe);
        vec2 hd = feet + vec2(0.7, -23.6 - breathe);

        float d = 999.0;
        // Head + tousled Playdead hair silhouette.
        d = min(d, length((p - hd) * vec2(1.03, 0.92)) - 2.95);
        d = min(d, sd_taper(p, hd + vec2(-1.6, -1.6), hd + vec2(-3.2, -2.5), 0.95, 0.15));
        d = min(d, sd_taper(p, hd + vec2(-0.2, -2.4), hd + vec2(-1.0, -3.7), 0.85, 0.12));
        d = min(d, sd_taper(p, hd + vec2(1.1, -2.2), hd + vec2(1.9, -3.1), 0.7, 0.12));
        // Neck & hooded jacket torso.
        d = min(d, sd_taper(p, hd + vec2(-0.1, 2.5), sh, 1.05, 1.4));
        d = min(d, sd_taper(p, sh + vec2(-0.2, 0.3), hip + vec2(-0.1, 0.8), 2.8, 3.05));
        // Relaxed arms resting by sides.
        d = min(d, sd_taper(p, sh + vec2(-2.1, 0.7), hip + vec2(-2.9, 1.6), 1.05, 0.72));
        d = min(d, sd_taper(p, sh + vec2(2.1, 0.8), hip + vec2(2.6, 1.8), 1.05, 0.72));
        // Legs planted slightly apart in a calm stance.
        d = min(d, sd_taper(p, hip + vec2(-1.2, 0.0), feet + vec2(-1.9, -0.3), 1.35, 0.82));
        d = min(d, sd_taper(p, hip + vec2(1.3, 0.0), feet + vec2(2.1, -0.3), 1.35, 0.82));
        // Shoes.
        d = min(d, sd_taper(p, feet + vec2(-2.1, -0.4), feet + vec2(-0.6, -0.3), 0.7, 0.55));
        d = min(d, sd_taper(p, feet + vec2(1.9, -0.4), feet + vec2(3.6, -0.3), 0.7, 0.55));
        return d;
    }

    // Slanted light shaft intensity at stage point p.
    float shaft_val(vec2 p, float beam_x) {
        float axis = p.x - beam_x + (p.y - 45.0) * 0.34;
        float halfw = 10.5 + max(p.y, 0.0) * 0.25;
        float core = smoothstep(halfw, 0.0, abs(axis));
        float soft = exp(-axis * axis / (halfw * halfw * 1.15));
        return clamp(core * 0.68 + soft * 0.48, 0.0, 1.15);
    }

    void main() {
        float t = u_scn.x;
        float beam_x = u_scn.y;
        float fill = u_scn.z;
        vec2 p = uv * vec2(160.0, 100.0);

        float shaft = shaft_val(p, beam_x);
        float mist = fbm(vec2(p.x * 0.032 - t * 0.045, p.y * 0.048));
        float conc = fbm(vec2(p.x * 0.14, p.y * 0.14));

        // 1. Brutalist poured-concrete back hall wall (y < 78).
        float wall_light = 0.095 + 0.08 * (1.0 - smoothstep(10.0, 78.0, p.y));
        // Formwork concrete panels & tie-rod dimples.
        float panel_x = fract(p.x / 23.0);
        float panel_y = fract(p.y / 19.5);
        float seam = smoothstep(0.015, 0.035, panel_x) * smoothstep(0.015, 0.035, panel_y);
        vec2 tie_p = abs(vec2(panel_x - 0.5, panel_y - 0.5)) - vec2(0.32, 0.28);
        float tie_hole = smoothstep(0.025, 0.05, length(tie_p));
        // Recessed high industrial clerestory panels along upper wall.
        float high_vent = smoothstep(11.0, 12.5, p.y) * (1.0 - smoothstep(23.0, 24.5, p.y))
                        * smoothstep(0.14, 0.18, panel_x) * (1.0 - smoothstep(0.82, 0.86, panel_x));
        float wall_tex = (0.80 + 0.34 * conc) * (0.86 + 0.14 * seam) * (0.88 + 0.12 * tie_hole);
        // Overhead heavy concrete beam & pipe run near ceiling.
        float ceiling_beam = 1.0 - smoothstep(7.5, 9.2, p.y);
        float pipe_bar = 1.0 - smoothstep(0.65, 1.0, abs(p.y - 10.6));

        // Baseboard ambient occlusion where wall meets floor.
        float base_ao = smoothstep(78.5, 69.0, p.y);
        float wall_lum = (wall_light + shaft * (0.56 + 0.14 * mist) + high_vent * (0.08 + 0.24 * shaft)) * wall_tex;
        wall_lum *= (0.72 + 0.28 * base_ao);
        wall_lum = mix(wall_lum, wall_lum * 0.42, max(ceiling_beam, pipe_bar * 0.8));

        // Mid-ground structural columns interrupt the light shaft (matching x % 46 < 6 rhythm).
        float col_phase = mod(p.x + 2.0, 46.0);
        float mid_col = smoothstep(0.0, 0.5, col_phase) * (1.0 - smoothstep(6.2, 6.8, col_phase));
        float mid_bevel = smoothstep(0.5, 1.6, col_phase) * (1.0 - smoothstep(5.2, 6.2, col_phase));
        float col_rim = (1.0 - mid_bevel) * mid_col * shaft * 0.18;
        wall_lum = mix(wall_lum, wall_lum * 0.38 + 0.025 + col_rim, mid_col * step(p.y, 78.2));

        // 2. Wet polished concrete floor (y >= 78).
        float floor_mask = smoothstep(77.7, 78.3, p.y);
        float fy = max(p.y - 78.0, 0.0);
        float floor_shaft = shaft_val(vec2(p.x, 78.0 - fy * 0.65), beam_x);
        float floor_tex = 0.85 + 0.24 * fbm(vec2(p.x * 0.18, fy * 0.45));
        float floor_seam = smoothstep(0.02, 0.06, abs(fract(p.x / 23.0) - 0.5) * 2.0);
        float floor_lum = (0.075 + 0.03 * (1.0 - fy / 24.0) + floor_shaft * (0.34 - 0.008 * fy)) * floor_tex * (0.9 + 0.1 * floor_seam);
        // Subtle puddle reflection streak from the slanted skylight.
        floor_lum += floor_shaft * floor_shaft * 0.14 * exp(-fy * 0.07) * (0.65 + 0.35 * conc);

        float scene_lum = mix(wall_lum, floor_lum, floor_mask);

        // 3. Layered drifting facility haze & backlit volumetric shaft glow in the air.
        float air_haze = (0.04 + 0.12 * mist) * smoothstep(8.0, 76.0, p.y) * (1.0 - 0.55 * floor_mask);
        float vol_beam = shaft * (0.16 + 0.10 * mist) * (1.0 - mid_col * 0.55 * step(p.y, 78.0)) * (1.0 - 0.45 * floor_mask);
        scene_lum += air_haze * 0.4 + vol_beam;

        // Dust motes dancing inside the steel-blue light shaft.
        vec2 mp = p + vec2(-t * 1.4, t * 0.65);
        vec2 mcell = floor(mp / 12.0);
        vec2 mloc = fract(mp / 12.0) * 12.0;
        float mh = hash12(mcell + 31.7);
        if (mh > 0.55) {
            vec2 mc = vec2(hash12(mcell + 3.2), hash12(mcell + 14.9)) * 9.0 + 1.5;
            mc += vec2(sin(t * 0.8 + mh * 18.0), cos(t * 0.7 + mh * 11.0)) * 0.9;
            float md = length(mloc - mc);
            float mote = smoothstep(0.42, 0.08, md) * (0.5 + 0.5 * sin(t * 2.4 + mh * 25.0));
            scene_lum += mote * (0.03 + 0.32 * shaft);
        }

        // 4. Ground contact shadow under the standing silhouette.
        vec2 sh_d = (p - vec2(77.4, 78.7)) / vec2(9.2, 2.0);
        float contact_sh = exp(-dot(sh_d, sh_d) * 1.45) * 0.72 * floor_mask;
        // Soft directional cast shadow away from the light shaft.
        float lean_sh = clamp((77.0 - beam_x) * 0.28, -14.0, 14.0);
        vec2 cast_d = (p - vec2(77.4 + lean_sh * 0.55, 81.2)) / vec2(7.5 + abs(lean_sh) * 0.45, 3.6);
        float cast_sh = exp(-dot(cast_d, cast_d) * 1.1) * 0.38 * floor_mask * smoothstep(0.05, 0.5, shaft_val(vec2(77.0, 65.0), beam_x));
        scene_lum *= (1.0 - clamp(contact_sh + cast_sh, 0.0, 0.82));

        // 5. Crisp backlit dark figure silhouette (controlled by `fill`).
        float d_fig = sd_figure(p, t);
        float fig_cov = 1.0 - smoothstep(-0.14, 0.18, d_fig);
        if (fig_cov > 0.001) {
            // Subtle form shading across the figure as fill increases.
            float body_grad = 0.85 + 0.25 * smoothstep(78.0, 52.0, p.y);
            // At fill = 0.12 the figure is nearly black; raising fill lifts it smoothly so it
            // matches and blends into the lit wall behind it!
            float fig_lum = (0.018 + fill * 0.64) * body_grad;
            // Subtle glowing backlit rim light when the light shaft is behind the silhouette.
            float behind_beam = shaft_val(p, beam_x);
            float rim_edge = smoothstep(-0.65, 0.06, d_fig) * smoothstep(0.18, -0.1, d_fig);
            float rim_glow = rim_edge * behind_beam * (0.34 * (1.0 - 0.55 * fill));
            scene_lum = mix(scene_lum, fig_lum + rim_glow, fig_cov);
        }

        // 6. Foreground framing concrete pillar on the right (x in 123..133), also controlled by `fill`.
        float fg_x = abs(p.x - 128.0);
        float fg_cov = 1.0 - smoothstep(4.6, 5.1, fg_x);
        if (fg_cov > 0.001) {
            float fg_tex = 0.88 + 0.20 * fbm(vec2(p.x * 0.22, p.y * 0.12));
            float fg_lum = (0.032 + fill * 0.58) * fg_tex;
            // Subtle cool edge catchlight facing the beam.
            float left_edge = smoothstep(3.6, 4.6, 128.0 - p.x) * step(p.x, 128.0);
            float right_edge = smoothstep(3.6, 4.6, p.x - 128.0) * step(128.0, p.x);
            float side_rim = (left_edge * smoothstep(128.0, 80.0, beam_x) + right_edge * smoothstep(128.0, 155.0, beam_x)) * 0.22;
            scene_lum = mix(scene_lum, fg_lum + side_rim, fg_cov);
        }

        // INSIDE cool steel-blue concrete palette + atmospheric vignette.
        vec3 base_tint = vec3(0.65, 0.79, 0.85);
        vec3 highlight_tint = vec3(0.84, 0.94, 0.99);
        vec3 col = mix(base_tint * scene_lum, highlight_tint * scene_lum, smoothstep(0.35, 1.0, scene_lum));
        // Subtle desaturated cool deep shadows.
        col = mix(vec3(0.015, 0.024, 0.032), col, smoothstep(0.0, 0.06, scene_lum));

        vec2 vp = (p - vec2(80.0, 50.0)) / vec2(96.0, 68.0);
        float vig = clamp(1.06 - 0.42 * dot(vp, vp), 0.28, 1.0);
        col *= vig;
        col = col / (1.0 + 0.22 * col);
        col += (hash12(gl_FragCoord.xy + vec2(t * 7.0, 3.0)) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_scn: float4,
}

var effect = gfx::Pipeline { 0 };
var built = false;

export "silhouette-lighting" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(SIL_FS);
        built = true;
    }

    let fill = number_control("fill", 0.12);
    let beam_x = if hover { px } else { 86.0 + 26.0 * sin(time * 0.5) };

    fill_screen(effect, Numbers {
        float4 { time as f32, beam_x as f32, fill as f32, 0.0 },
    });
}
