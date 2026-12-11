namespace sand_trails_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;

// Journey-style shimmering golden sunset desert dunes rendered at 960x600 on the GPU.
// The playable red-cloaked robed traveler with flowing golden scarf carves persistent deep
// sculpted furrows & raised sand lips into a 160x100 trail heightfield uploaded smoothly to
// a GPU texture, shaded at 960x600 with analytic dune ripples, sunlit rims, twilight violet
// shadows, directional traveler shadow, and sparkling sand micro-glints.

let RUN = 34.0;
let LOOP = 12.0;
let R = 4.6;

var dent: f64[16000] = [0.0; 16000];
var spare: f64[16000] = [0.0; 16000];
var trail_rgba: u8[64000] = [0; 64000];
var ready = false;

struct Walker {
    x: f64 = 80.0, y: f64 = 74.0, vx: f64 = 0.0, vy: f64 = 0.0, angle: f64 = 0.0,
    scarf_x: f64[10] = [80.0; 10], scarf_y: f64[10] = [74.0; 10], tick: i64 = 0,
}
var w = Walker {};
var aim_x = 0.0;
var aim_y = 0.0;
var aiming = false;

let SAND_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_ctl;      // time, depth, light_angle, glitter
        vec4 u_trav;     // wx, wy, angle, speed
        vec4 u_scarf[5]; // 10 scarf trail points packed (x0,y0,x1,y1), ..., (x8,y8,x9,y9)
    };
    layout(set = 2, binding = 0) uniform sampler2D s_trails;

    const vec2 GRID = vec2(160.0, 100.0);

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

    // Smooth Hermite-filtered sample of the 160x100 trail depth + precomputed gradient texture.
    // Returns vec3(dent, d_dent_dx, d_dent_dy).
    vec3 sample_trail(vec2 p) {
        vec2 tc = clamp(p, vec2(0.5), GRID - vec2(0.5)) - 0.5;
        vec2 i = floor(tc);
        vec2 f = fract(tc);
        vec2 s = f * f * (3.0 - 2.0 * f);
        vec2 uvs = (i + s + 0.5) / GRID;
        vec4 raw = texture(s_trails, uvs);
        float d = raw.r * 1.4 - 1.0;
        float dx = raw.g * 1.2 - 0.6;
        float dy = raw.b * 1.2 - 0.6;
        return vec3(d, dx, dy);
    }

    // Analytic Journey sweeping desert dunes + delicate wind ripples.
    float dune_h(vec2 p, float disturbed) {
        float broad = 3.1 * sin(p.x * 0.04 + 1.3 * sin(p.y * 0.03) + 0.5)
                    + 1.85 * sin(p.y * 0.05 + p.x * 0.02 + 2.0)
                    + 0.65 * sin(p.x * 0.075 - p.y * 0.045 + 1.2);
        // Fine wind-blown sand ripples softened wherever a deep furrow disturbs the sand.
        float rip = 0.075 * sin(p.x * 0.52 + p.y * 0.23 + 5.8 * sin(p.y * 0.05 + p.x * 0.025))
                  + 0.022 * sin(p.x * 1.25 + p.y * 0.55 + 2.5 * vnoise(p * 0.09));
        return broad + rip * (1.0 - 0.65 * disturbed);
    }

    // Distance to tapered line segment (used for flowing scarf & shadow).
    float sd_taper(vec2 p, vec2 a, vec2 b, float ra, float rb, out float along_t) {
        vec2 pa = p - a;
        vec2 ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
        along_t = h;
        return length(pa - ba * h) - mix(ra, rb, h);
    }

    vec2 scarf_pt(int idx) {
        vec4 v = u_scarf[idx / 2];
        return (idx % 2 == 0) ? v.xy : v.zw;
    }

    void main() {
        float t = u_ctl.x;
        float depth = u_ctl.y;
        float light_ang = u_ctl.z;
        bool glitter_on = u_ctl.w > 0.5;

        vec2 wx_wy = u_trav.xy;
        float w_ang = u_trav.z;
        float w_spd = u_trav.w;

        vec2 p = uv * GRID;

        // 1. Sample smooth carved furrow depth & high-precision gradient from GPU texture.
        vec3 tr = sample_trail(p);
        float dent_val = tr.x;
        float pit = clamp(-dent_val, 0.0, 1.0);
        float rim = clamp(dent_val * 3.2, 0.0, 1.0);
        float disturbed = clamp(abs(dent_val) * 2.4, 0.0, 1.0);

        // Analytic dune slope via tight central differences at 960x600 precision.
        float eps = 0.22;
        float hx = (dune_h(p + vec2(eps, 0.0), disturbed) - dune_h(p - vec2(eps, 0.0), disturbed)) / (2.0 * eps);
        float hy = (dune_h(p + vec2(0.0, eps), disturbed) - dune_h(p - vec2(0.0, eps), disturbed)) / (2.0 * eps);

        // Add subtle fine sand micro-grain normal perturbation.
        float gn_x = (vnoise(p * 2.6 + vec2(0.4, 0.0)) - vnoise(p * 2.6 - vec2(0.4, 0.0))) * 0.032;
        float gn_y = (vnoise(p * 2.6 + vec2(0.0, 0.4)) - vnoise(p * 2.6 - vec2(0.0, 0.4))) * 0.032;

        float sx = hx + tr.y * depth + gn_x;
        float sy = hy + tr.z * depth + gn_y;
        vec3 n = normalize(vec3(-sx, -sy, 1.0));

        // 2. Journey golden sunset lighting: warm amber sunlit crests & twilight violet-plum shadows!
        vec3 ldir = normalize(vec3(cos(light_ang) * 0.78, sin(light_ang) * 0.78, 0.52));
        float ndl = clamp(dot(n, ldir), 0.0, 1.0);
        float ramp = clamp((ndl - 0.36) * 2.75, 0.0, 1.0);

        vec3 shadow_c = vec3(0.38, 0.17, 0.27);    // velvety Journey twilight violet-ember shadow
        vec3 mid_c = vec3(0.87, 0.47, 0.25);       // warm sunset terracotta-amber
        vec3 crest_c = vec3(1.0, 0.85, 0.52);      // luminous golden sunlit crest
        vec3 hot_c = vec3(1.0, 0.94, 0.72);        // bright sunlit furrow rim catchlight

        vec3 col = mix(shadow_c, mid_c, smoothstep(0.0, 0.48, ramp));
        col = mix(col, crest_c, smoothstep(0.42, 0.90, ramp));
        col = mix(col, hot_c, smoothstep(0.84, 1.0, ramp) * 0.65);

        // Warm golden grazing rim bloom on pushed-up sand lips facing the sun.
        float lip_catch = rim * smoothstep(0.58, 0.96, ndl) * min(depth, 2.2) * 0.14;
        col += vec3(1.0, 0.86, 0.54) * lip_catch;

        // Deep inside the carved furrow, ambient sky occlusion deepens the groove shadow.
        float ao = 1.0 - 0.30 * pit * min(depth, 2.2);
        col *= ao;

        // Soft warm specular sheen across sunlit slopes (Journey's silky desert bloom).
        vec3 hvec = normalize(ldir + vec3(0.0, 0.0, 1.0));
        float sheen = pow(max(dot(n, hvec), 0.0), 14.0) * 0.16;
        col += vec3(1.0, 0.84, 0.52) * sheen * ao;

        // 3. Sparkling Journey sand micro-glints at crisp 960x600!
        if (glitter_on && ndl > 0.58) {
            vec2 gcell = floor(gl_FragCoord.xy * 0.5);
            float ph = hash12(gcell * 1.37 + 19.1);
            if (ph > 0.962) {
                // Micro-facet normal slightly varies with light angle & slow camera drift so glints
                // twinkle organically when the light rotates or sand ripples pass.
                float tw_t = floor(t * 5.0 + ph * 17.0 + light_ang * 2.5);
                float blink = hash12(gcell + vec2(tw_t * 31.7, tw_t * 13.3));
                if (blink > 0.46) {
                    float intensity = smoothstep(0.58, 0.92, ndl) * (0.65 + 0.75 * rim) * (0.6 + 0.8 * blink);
                    col += vec3(1.0, 0.96, 0.78) * intensity * 1.15;
                }
            }
        }

        // 4. Directional sunset shadow cast by the traveler & scarf onto the dunes!
        vec2 sh_off = -vec2(cos(light_ang), sin(light_ang)) * 3.4;
        vec2 sh_rel = p - (wx_wy + sh_off);
        float ca = cos(-w_ang);
        float sa = sin(-w_ang);
        vec2 sh_rot = vec2(sh_rel.x * ca - sh_rel.y * sa, sh_rel.x * sa + sh_rel.y * ca);
        float trav_sh = exp(-dot(sh_rot / vec2(6.4, 4.4), sh_rot / vec2(6.4, 4.4)) * 1.25);
        // Subtle shadow beneath the scarf tail as well.
        float moving = smoothstep(2.0, 12.0, w_spd);
        float scarf_sh = 0.0;
        for (int i = 0; i < 9; i++) {
            float fi = float(i);
            float fl0 = moving * 1.25 * sin(t * 8.5 + fi);
            float fl1 = moving * 1.25 * sin(t * 8.5 + fi + 1.0);
            vec2 a = scarf_pt(i) + vec2(fl0 * 0.45, fl0) + sh_off * 0.65;
            vec2 b = scarf_pt(i + 1) + vec2(fl1 * 0.45, fl1) + sh_off * 0.65;
            float dummy_h;
            float ds = sd_taper(p, a, b, 1.8 * (1.0 - fi / 10.5), 1.8 * (1.0 - (fi + 1.0) / 10.5), dummy_h);
            scarf_sh = max(scarf_sh, 1.0 - smoothstep(-0.4, 1.4, ds));
        }
        float total_sh = clamp(trav_sh * 0.56 + scarf_sh * 0.24, 0.0, 0.60);
        col = mix(col, col * vec3(0.42, 0.24, 0.38), total_sh);

        // 5. Flowing golden Journey scarf trailing behind the traveler!
        float scarf_cov = 0.0;
        float scarf_u = 0.0;
        float scarf_edge = 0.0;
        for (int i = 0; i < 9; i++) {
            float fi = float(i);
            float fl0 = moving * 1.25 * sin(t * 8.5 + fi);
            float fl1 = moving * 1.25 * sin(t * 8.5 + fi + 1.0);
            vec2 a = scarf_pt(i) + vec2(fl0 * 0.45, fl0);
            vec2 b = scarf_pt(i + 1) + vec2(fl1 * 0.45, fl1);
            float ra = 1.75 * (1.0 - fi / 10.5);
            float rb = 1.75 * (1.0 - (fi + 1.0) / 10.5);
            float h_seg;
            float ds = sd_taper(p, a, b, ra, rb, h_seg);
            float cov = 1.0 - smoothstep(-0.18, 0.22, ds);
            if (cov > scarf_cov) {
                scarf_cov = cov;
                scarf_u = (fi + h_seg) / 9.0;
                scarf_edge = clamp(-ds / max(mix(ra, rb, h_seg), 0.1), 0.0, 1.0);
            }
        }
        if (scarf_cov > 0.005) {
            // Iconic Journey crimson-bordered flowing scarf with glowing golden rune core!
            vec3 sc_base = mix(vec3(0.86, 0.20, 0.18), vec3(0.98, 0.84, 0.44), smoothstep(0.18, 0.52, scarf_edge));
            float glyph = smoothstep(0.42, 0.72, scarf_edge) * (0.65 + 0.35 * sin(scarf_u * 42.0 - t * 3.0));
            vec3 sc_col = mix(sc_base, vec3(1.0, 0.94, 0.68), glyph * (1.0 - scarf_u * 0.45));
            col = mix(col, sc_col, scarf_cov);
        }

        // 6. Iconic red-cloaked robed Journey traveler (3D shaded crimson cloak, golden hem embroidery & hood)!
        vec2 rel = p - wx_wy;
        vec2 lp = vec2(rel.x * ca - rel.y * sa, rel.x * sa + rel.y * ca);
        // Cloak silhouette: slightly teardrop/oval billowing behind travel direction.
        float flutter_cloak = moving * 0.25 * sin(t * 10.0 + lp.y * 1.4);
        vec2 cloak_p = vec2((lp.x + 0.5 + flutter_cloak) / 5.7, lp.y / (4.1 - 0.22 * lp.x));
        float cloak_r = length(cloak_p);
        float cloak_cov = 1.0 - smoothstep(0.95, 1.05, cloak_r);
        if (cloak_cov > 0.005) {
            float cz = sqrt(max(1.0 - min(cloak_r * cloak_r, 1.0), 0.0));
            // Subtle billowing cloth pleats radiating down the crimson robe.
            float pleat = 0.08 * sin(atan(cloak_p.y, cloak_p.x) * 7.0 + t * 2.0 * moving);
            vec3 cn_loc = normalize(vec3(cloak_p.x + pleat, cloak_p.y + pleat, cz * 1.25));
            // Rotate cloak normal into world space to catch the sunset light slider!
            vec3 cn_w = vec3(cn_loc.x * cos(w_ang) - cn_loc.y * sin(w_ang),
                             cn_loc.x * sin(w_ang) + cn_loc.y * cos(w_ang), cn_loc.z);
            float clit = 0.38 + 0.78 * max(dot(cn_w, ldir), 0.0);

            // Deep Journey crimson robe with iconic golden embroidered hem band near outer rim!
            vec3 robe = mix(vec3(0.62, 0.11, 0.14), vec3(0.86, 0.19, 0.17), smoothstep(0.25, 0.85, cz));
            float hem_band = smoothstep(0.75, 0.81, cloak_r) * (1.0 - smoothstep(0.88, 0.94, cloak_r));
            float zig = smoothstep(0.15, 0.55, abs(sin(atan(cloak_p.y, cloak_p.x) * 12.0)));
            robe = mix(robe, vec3(0.98, 0.82, 0.42), hem_band * (0.55 + 0.45 * zig));

            // Shoulder cowl / shawl wrap.
            float cowl_r = length(vec2((lp.x - 0.6) / 3.4, lp.y / 2.8));
            float cowl_cov = 1.0 - smoothstep(0.90, 1.05, cowl_r);
            robe = mix(robe, vec3(0.72, 0.14, 0.16), cowl_cov * 0.85);

            // Pale golden-cream hood & dark hooded face peeking forward.
            vec2 hood_p = (lp - vec2(2.1, 0.0)) / vec2(2.35, 2.25);
            float hood_r = length(hood_p);
            float hood_cov = 1.0 - smoothstep(0.92, 1.06, hood_r);
            vec3 hood_col = mix(vec3(0.82, 0.18, 0.17), vec3(0.96, 0.86, 0.68), smoothstep(0.35, 0.95, hood_p.x + 0.5));
            // Dark shadowed visor opening at front of hood.
            float face_cov = 1.0 - smoothstep(0.72, 0.98, length((lp - vec2(3.45, 0.0)) / vec2(0.95, 1.15)));
            hood_col = mix(hood_col, vec3(0.06, 0.05, 0.07), face_cov);

            vec3 trav_col = mix(robe, hood_col, hood_cov) * clit;
            // Warm sunset rim on cloak edge.
            trav_col += vec3(1.0, 0.72, 0.36) * pow(1.0 - cz, 2.4) * max(dot(cn_w, ldir), 0.0) * 0.45;
            col = mix(col, trav_col, cloak_cov);
        }

        // Subtle warm desert sunset vignette & anti-banding dither.
        vec2 vp = (p - vec2(80.0, 50.0)) / vec2(105.0, 74.0);
        float vig = clamp(1.05 - 0.22 * dot(vp, vp), 0.68, 1.0);
        col *= vig;
        col = col / (1.0 + 0.12 * col);
        col += (hash12(gl_FragCoord.xy + 11.7) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    u_ctl: float4,
    u_trav: float4,
    u_scarf: float4[5],
}

var effect = gfx::Pipeline { 0 };
var trail_tex = gfx::Texture { 0 };
var trail_samp = gfx::Sampler { 0 };
var gpu_built = false;

fn clear_sand() {
    for i in 16000 {
        dent[i] = 0.0;
        spare[i] = 0.0;
    }
    w = Walker {};
    ready = true;
}

fn stamp(cx: f64, cy: f64) {
    let x0 = max(floor(cx - R * 1.65) as i64, 1);
    let x1 = min(ceil(cx + R * 1.65) as i64, 158);
    let y0 = max(floor(cy - R * 1.65) as i64, 1);
    let y1 = min(ceil(cy + R * 1.65) as i64, 98);
    for y in y0..y1 + 1 {
        for x in x0..x1 + 1 {
            let d = hypot(x - cx, y - cy) / R;
            let i = y * 160 + x;
            if d < 1.0 {
                let s = 1.0 - d * d;
                dent[i] = min(dent[i], -s * s);
            } else if d < 1.65 {
                let lip = 0.30 * sin(PI * (d - 1.0) / 0.65);
                if dent[i] >= 0.0 { dent[i] = max(dent[i], lip); }
            }
        }
    }
}

fn replay() -> Input {
    if aiming && !playing() {
        let dx = aim_x - w.x;
        let dy = aim_y - w.y;
        let d = hypot(dx, dy);
        if d > 3.0 { return Input { x: dx / d, y: dy / d }; }
        return Input {};
    }
    let t = sim_time();
    let dx = 80.0 + 58.0 * sin(0.42 * t) - w.x;
    let dy = 50.0 + 28.0 * sin(0.63 * t + 1.0) - w.y;
    let d = max(hypot(dx, dy), 0.001);
    let go = clamp(d / 3.0, 0.0, 1.0);
    return Input { x: dx / d * go, y: dy / d * go };
}

fn step(ctrl: Pad) {
    w.vx = approach(w.vx, ctrl.x * RUN, 400.0 * STEP);
    w.vy = approach(w.vy, ctrl.y * RUN, 400.0 * STEP);
    w.x = clamp(w.x + w.vx * STEP, 8.0, 152.0);
    w.y = clamp(w.y + w.vy * STEP, 10.0, 90.0);
    let speed = hypot(w.vx, w.vy);
    if speed > 3.0 {
        w.angle = atan2(w.vy, w.vx);
        stamp(w.x, w.y);
    }
    w.tick += 1;
    if w.tick % 6 == 0 {
        for i in 9 {
            w.scarf_x[9 - i] = w.scarf_x[8 - i];
            w.scarf_y[9 - i] = w.scarf_y[8 - i];
        }
        w.scarf_x[0] = w.x;
        w.scarf_y[0] = w.y;
    }
}

fn settle(dt: f64, fill: f64) {
    let rate = clamp(fill * dt, 0.0, 0.5);
    for y in 100 {
        for x in 160 {
            let i = y * 160 + x;
            let l = dent[y * 160 + max(x - 1, 0)];
            let r = dent[y * 160 + min(x + 1, 159)];
            let u = dent[max(y - 1, 0) * 160 + x];
            let d = dent[min(y + 1, 99) * 160 + x];
            let mid = dent[i];
            let soft = mid + 0.9 * rate * ((l + r + u + d) * 0.25 - mid);
            spare[i] = soft * (1.0 - 1.1 * rate);
        }
    }
    for i in 16000 { dent[i] = spare[i]; }
}

// Pack dent height + full-precision central-difference slopes into RGBA8 for silky-smooth GPU normal shading.
fn upload_trails() {
    for y in 100 {
        let ym = max(y - 1, 0);
        let yp = min(y + 1, 99);
        for x in 160 {
            let xm = max(x - 1, 0);
            let xp = min(x + 1, 159);
            let i = y * 160 + x;
            let d = dent[i];
            let gx = (dent[y * 160 + xp] - dent[y * 160 + xm]) * 0.5;
            let gy = (dent[yp * 160 + x] - dent[ym * 160 + x]) * 0.5;
            let p4 = i * 4;
            trail_rgba[p4] = (clamp((d + 1.0) / 1.4, 0.0, 1.0) * 255.0 + 0.5) as u8;
            trail_rgba[p4 + 1] = (clamp((gx + 0.6) / 1.2, 0.0, 1.0) * 255.0 + 0.5) as u8;
            trail_rgba[p4 + 2] = (clamp((gy + 0.6) / 1.2, 0.0, 1.0) * 255.0 + 0.5) as u8;
            trail_rgba[p4 + 3] = 255;
        }
    }
    gfx::update_texture(trail_tex, trail_rgba[..]);
}

export "sand-trails" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !gpu_built {
        effect = screen_shader(SAND_FS);
        trail_tex = gfx::texture2d(160, 100);
        trail_samp = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        gpu_built = true;
    }

    let depth = number_control("depth", 1.5);
    let fill = number_control("fill", 0.15);
    let light = number_control("light", 5.3);
    let glitter = toggle("glitter");
    aiming = hover;
    aim_x = px;
    aim_y = py;

    let steps, reset = advance(time, dt, LOOP);
    if reset || !ready { clear_sand(); }
    for i in steps {
        step(tick(replay()));
    }
    settle(clamp(dt, 0.0, 0.05), fill);
    upload_trails();

    let speed = hypot(w.vx, w.vy);
    var pack = Numbers {
        float4 { time as f32, depth as f32, light as f32, if glitter { 1.0 } else { 0.0 } },
        float4 { w.x as f32, w.y as f32, w.angle as f32, speed as f32 },
        [float4 { 0.0, 0.0, 0.0, 0.0 }; 5],
    };
    for k in 5 {
        pack.u_scarf[k] = float4 {
            w.scarf_x[k * 2] as f32,
            w.scarf_y[k * 2] as f32,
            w.scarf_x[k * 2 + 1] as f32,
            w.scarf_y[k * 2 + 1] as f32,
        };
    }

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, trail_tex, trail_samp);
    gfx::uniforms(gfx::FRAGMENT, 0, pack);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
