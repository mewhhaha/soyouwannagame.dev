namespace light_shafts_lesson;
import stage;
import std;
import math;
import vec;
import gfx;
import sculpt;

let BOY = """
    float sd_taper(vec2 p, vec2 a, vec2 b, float ra, float rb) {
        vec2 pa = p - a;
        vec2 ba = b - a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
        return length(pa - ba * h) - mix(ra, rb, h);
    }
    float near_gnd(float x) {
        return 85.2 - 1.4 * sin(x * 0.028 + 1.2) + 0.7 * sin(x * 0.09 - 0.4) + 0.25 * sin(x * 0.27);
    }
    vec2 sd_boy(vec2 p, float t) {
        float bx = -14.0 + mod(t * 8.0, 190.0);
        float gy = near_gnd(bx) + 0.4;
        float wp = t * 5.4;
        float stride = sin(wp);
        float bob = abs(cos(wp)) * 0.75;
        vec2 hip = vec2(bx, gy - 6.8 - bob);
        vec2 shoulder = vec2(bx + 0.55, gy - 12.6 - bob);
        vec2 head_c = vec2(bx + 0.95, gy - 16.0 - bob);

        float d = 999.0;
        // Head (iconic slightly large Playdead silhouette).
        d = min(d, length((p - head_c) * vec2(1.0, 0.94)) - 2.65);
        // Messy spiky hair tufts on crown & back of head.
        d = min(d, sd_taper(p, head_c + vec2(-1.6, -1.5), head_c + vec2(-3.3, -2.5), 0.9, 0.12));
        d = min(d, sd_taper(p, head_c + vec2(-0.5, -2.1), head_c + vec2(-1.5, -3.6), 0.85, 0.1));
        d = min(d, sd_taper(p, head_c + vec2(0.8, -2.0), head_c + vec2(1.5, -3.3), 0.75, 0.1));
        d = min(d, sd_taper(p, head_c + vec2(-2.1, -0.3), head_c + vec2(-3.4, -0.5), 0.7, 0.12));
        // Neck & hunched tunic torso.
        d = min(d, sd_taper(p, head_c + vec2(-0.2, 2.2), shoulder, 0.85, 1.1));
        d = min(d, sd_taper(p, shoulder + vec2(-0.1, 0.2), hip + vec2(-0.2, -0.4), 1.85, 2.15));
        // Legs (two-segment stride).
        float l1 = stride * 3.1;
        float lift1 = max(0.0, cos(wp)) * 1.1;
        vec2 knee1 = hip + vec2(l1 * 0.55 + 0.45, 3.2 - lift1 * 0.4);
        vec2 foot1 = vec2(bx + l1, gy - lift1);
        d = min(d, sd_taper(p, hip, knee1, 1.05, 0.78));
        d = min(d, sd_taper(p, knee1, foot1, 0.75, 0.52));

        float l2 = -stride * 3.1;
        float lift2 = max(0.0, -cos(wp)) * 1.1;
        vec2 knee2 = hip + vec2(l2 * 0.55 + 0.45, 3.2 - lift2 * 0.4);
        vec2 foot2 = vec2(bx + l2, gy - lift2);
        d = min(d, sd_taper(p, hip, knee2, 1.05, 0.78));
        d = min(d, sd_taper(p, knee2, foot2, 0.75, 0.52));

        // Swinging arms.
        vec2 hand1 = shoulder + vec2(-stride * 2.4 + 0.3, 4.9 - abs(stride) * 0.4);
        vec2 hand2 = shoulder + vec2(stride * 2.4 + 0.5, 4.7 - abs(stride) * 0.4);
        d = min(d, sd_taper(p, shoulder, hand1, 0.72, 0.45));
        d = min(d, sd_taper(p, shoulder, hand2, 0.72, 0.45));

        // Tiny glowing white eyes (facing right).
        vec2 e_far = head_c + vec2(1.55, -0.15);
        vec2 e_near = head_c + vec2(0.75, -0.05);
        float de1 = length((p - e_far) * vec2(1.25, 1.0));
        float de2 = length((p - e_near) * vec2(1.2, 1.0));
        float eye = smoothstep(0.42, 0.14, de1) * 0.92 + smoothstep(0.45, 0.15, de2);
        eye += 0.25 * exp(-de1 * de1 * 2.2) + 0.28 * exp(-de2 * de2 * 2.0);
        return vec2(d, clamp(eye, 0.0, 1.2));
    }
    """;

// A black forest in front of a moonlit haze, after LIMBO. The trees are grown once, branch by branch,
// into one picture that holds three layers: red for the far trees, green for the middle ones and blue
// for the near ones. The shafts ask that picture, over and over, how much light gets through.
let OPEN_FS = embed_shader("frag", sculpt::HEAD, """
    layout(set = 2, binding = 0) uniform sampler2D forest;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;   // time, light x, light y, 24fps frame
        vec4 u_ctl;    // length, strength, fog, grain
    };
    """, sculpt::TOOLS, BOY, """
    void main() {
        vec2 p = uv * vec2(160.0, 100.0);
        vec3 trees = texture(forest, uv).rgb;
        // Near trees stop the light. Trees further off let some through, because there is haze in front of them.
        float open_here = (1.0 - trees.b) * (1.0 - 0.92 * trees.g) * (1.0 - 0.60 * trees.r) * smoothstep(-0.15, 0.25, sd_boy(p, u_time.x).x);
        color = vec4(vec3(open_here), 1.0);
    }
    """);

let SHAFTS_FS = embed_shader("frag", sculpt::HEAD, """
    layout(set = 2, binding = 0) uniform sampler2D open_sky;
    layout(set = 2, binding = 1) uniform sampler2D forest;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_time;   // time, light x, light y, 24fps frame
        vec4 u_ctl;    // length, strength, fog, grain
    };
    """, sculpt::TOOLS, BOY, """
    float dust_motes(vec2 p, float t) {
        float acc = 0.0;
        for (int layer = 0; layer < 2; layer++) {
            float sc = layer == 0 ? 11.0 : 18.0;
            vec2 sp = p + vec2(-t * (1.8 - float(layer) * 0.7), t * (0.55 + float(layer) * 0.35));
            vec2 cell = floor(sp / sc);
            vec2 local = fract(sp / sc) * sc;
            float h = hash21(cell + float(layer) * 41.0);
            if (h > 0.55) {
                vec2 ctr = vec2(hash21(cell + 13.7), hash21(cell + 29.3)) * (sc - 3.0) + 1.5;
                ctr += vec2(sin(t * 0.9 + h * 19.0), cos(t * 0.7 + h * 13.0)) * 1.1;
                float r = 0.22 + 0.25 * hash21(cell + 7.1);
                float dm = length(local - ctr);
                float twinkle = 0.55 + 0.45 * sin(t * 2.2 + h * 31.0);
                acc += smoothstep(r * 2.6, r * 0.2, dm) * twinkle * (layer == 0 ? 0.55 : 0.35);
            }
        }
        return acc;
    }
    void main() {
        float t = u_time.x;
        // Layers further away slide less as the view drifts: the forest gains depth.
        float drift = 0.012 * sin(t * 0.13);
        float far_cov = texture(forest, uv + vec2(drift * 0.25, 0.0)).r;
        float mid_cov = texture(forest, uv + vec2(drift * 0.55, 0.0)).g;
        float near_cov = texture(forest, uv).b;
        vec2 light = u_time.yz;
        float frame = u_time.w;
        float shaft_len = u_ctl.x;
        float strength = u_ctl.y;
        float fog = u_ctl.z;
        float grain = u_ctl.w;

        vec2 p = uv * vec2(160.0, 100.0);

        // 1. Moonlit misty clearing sky.
        float sky_grad = smoothstep(0.0, 72.0, p.y);
        float cloud = fbm(vec2(p.x * 0.032 - t * 0.04, p.y * 0.048));
        float g = mix(0.12, 0.30, sky_grad) * (0.86 + 0.24 * cloud);
        // Atmospheric moon halo & bright clearing core.
        float dist_l = length((p - light) * vec2(0.88, 1.0));
        float moon_core = exp(-dist_l * dist_l / 38.0) * 0.95;
        float moon_halo = exp(-dist_l / (22.0 + 18.0 * fog)) * (0.42 + 0.32 * fog);
        g += moon_core + moon_halo;
        // Subtle crisp moon disc through mist.
        g += smoothstep(4.2, 2.2, dist_l) * 0.55;

        // 2. Far pine silhouettes + misty veil.
        float mist1 = fbm(vec2(p.x * 0.025 + t * 0.05, p.y * 0.04));
        float far_tone = mix(0.065, 0.20 + 0.12 * mist1, fog * (0.45 + 0.55 * smoothstep(25.0, 75.0, p.y)));
        g = mix(g, far_tone, far_cov);

        // Low-lying valley fog between far and mid planes.
        float valley_fog = fog * (0.28 + 0.52 * smoothstep(32.0, 82.0, p.y)) * (0.78 + 0.32 * mist1);
        g = mix(g, 0.34 + 0.30 * moon_halo, clamp(valley_fog, 0.0, 0.78));

        // 3. Mid forest silhouettes + nearer drifting mist.
        float mist2 = fbm(vec2(p.x * 0.035 - t * 0.07 + 7.0, p.y * 0.055));
        float mid_tone = mix(0.032, 0.10 + 0.06 * mist2, fog * (0.35 + 0.65 * smoothstep(45.0, 84.0, p.y)));
        g = mix(g, mid_tone, mid_cov);

        float near_mist = fog * (0.14 + 0.38 * smoothstep(52.0, 90.0, p.y)) * (0.75 + 0.35 * mist2);
        g = mix(g, 0.27 + 0.26 * moon_halo, clamp(near_mist, 0.0, 0.58));

        // 4. Foreground silhouettes (trunks, tangled branches, grass) & walking LIMBO boy.
        vec2 boy = sd_boy(p, t);
        float boy_cov = 1.0 - smoothstep(-0.14, 0.18, boy.x);
        // Subtle backlit rim on boy silhouette facing the light.
        float boy_rim = smoothstep(-0.55, 0.05, boy.x) * boy_cov * exp(-dist_l / 65.0) * (0.25 + 0.35 * fog);
        float fg_cov = max(near_cov, boy_cov);

        float g_scene = mix(g, 0.015, near_cov);
        g_scene = mix(g_scene, 0.012 + boy_rim, boy_cov);

        // 5. Screen-space radial crepuscular light shafts with real trunk & boy occlusion.
        // Fog is the scattering medium: at fog = 0 the beams almost disappear, and bringing fog
        // back illuminates the shafts dramatically.
        const int STEPS = 48;
        vec2 to_light = light - p;
        float jitter = hash21(gl_FragCoord.xy + vec2(frame * 1.7, frame * 2.9));
        float acc = 0.0;
        float norm = 0.0;
        float weight = 1.0;
        for (int s = 0; s < STEPS; s++) {
            float f = shaft_len * (float(s) + jitter) / float(STEPS);
            vec2 q = p + to_light * f;
            float open_k = textureLod(open_sky, q / vec2(160.0, 100.0), 0.0).r;
            float ql = length((q - light) * vec2(0.88, 1.0));
            float src = exp(-ql * ql / 420.0);  // only the glow round the moon sends beams
            acc += open_k * src * weight;
            norm += weight;
            weight *= 0.962;
        }
        float medium = pow(max(fog, 0.0), 0.88);
        float raw_shaft = acc / max(norm, 0.001);
        float shaft = (1.0 - exp(-11.0 * strength * pow(raw_shaft * (1.0 + dist_l / 15.0), 2.3) * medium));
        // Angular softness & distance attenuation from light source.
        shaft *= exp(-dist_l / 170.0);

        // Silhouettes stay velvety black; mist and open clearing take the volumetric shafts fully.
        float take = mix(0.25 + 0.75 * clamp(g * 3.0, 0.0, 1.0), 0.10, fg_cov);
        float out_g = g_scene * 0.88 + shaft * 1.05 * take;

        // 6. Drifting backlit dust motes catching the volumetric beams.
        float motes = dust_motes(p, t) * (1.0 - fg_cov * 0.85);
        out_g += motes * (0.08 + 0.72 * shaft) * (0.25 + 0.75 * fog);

        // 7. LIMBO boy's glowing tiny white eyes shine cleanly through the gloom.
        out_g = mix(out_g, 1.08, clamp(boy.y * boy_cov, 0.0, 1.0));
        out_g += boy.y * 0.18 * (1.0 - boy_cov);

        // 8. Cinema vignette, 24fps film grain & subtle projector flicker.
        vec2 vig_p = (p - vec2(80.0, 50.0)) / vec2(90.0, 62.0);
        float vig = clamp(1.06 - 0.56 * dot(vig_p, vig_p), 0.10, 1.0);
        out_g *= vig;

        float gn = hash21(floor(gl_FragCoord.xy * 0.5) + vec2(frame * 19.7, frame * 37.3)) - 0.5;
        out_g += gn * 0.16 * grain * (0.30 + out_g);
        out_g *= 1.0 + 0.022 * grain * sin(frame * 1.9 + 0.7 * sin(frame * 0.63));

        // Soft filmic roll-off & monochrome silver-slate palette.
        out_g = clamp(out_g / (1.0 + 0.22 * max(out_g, 0.0)), 0.0, 1.0);
        vec3 col = out_g * vec3(0.92, 0.94, 0.98);
        // Subtle dark-tone blue-grey depth.
        col += vec3(0.008, 0.011, 0.015) * (1.0 - out_g) * fog;
        col += (hash21(gl_FragCoord.xy + 11.3) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

// ---- growing the forest ----
var seed = 0.0;
fn chance() -> f64 { seed += 1.0; return scenic_seed(seed); }

// One tapered stroke with a round end, so the next one joins without a corner.
fn stroke(x: f64, y: f64, ex: f64, ey: f64, wide: f64, thin: f64, ink: const u8[:]) {
    let len = max(hypot(ex - x, ey - y), 0.01);
    let nx = (y - ey) / len;
    let ny = (ex - x) / len;
    quad(x + nx * wide, y + ny * wide, ex + nx * thin, ey + ny * thin, ex - nx * thin, ey - ny * thin, x - nx * wide, y - ny * wide, ink);
    ell(ex, ey, thin, thin, ink);
}

// A branch crooks a little at every step, thins out, and splits into two or three smaller ones.
recursive fn branch(x: f64, y: f64, angle: f64, len: f64, wide: f64, forks: i64, ink: const u8[:]) -> void {
    var bx = x;
    var by = y;
    var a = angle;
    var thick = wide;
    let bits = 4;
    for i in bits {
        a += (chance() - 0.5) * 0.65;
        let ex = bx + cos(a) * len / bits;
        let ey = by + sin(a) * len / bits;
        let next = thick * 0.8;
        stroke(bx, by, ex, ey, thick, next, ink);
        if forks > 0 && i > 0 && chance() > 0.25 {
            let side = if chance() > 0.5 { 1.0 } else { -1.0 };
            branch(ex, ey, a + side * (0.5 + 0.6 * chance()), len * (0.42 + 0.2 * chance()), next * 0.62, forks - 1, ink);
        }
        bx = ex;
        by = ey;
        thick = next;
    }
    if forks > 0 {
        branch(bx, by, a - 0.45, len * 0.5, thick * 0.8, forks - 1, ink);
        branch(bx, by, a + 0.45, len * 0.5, thick * 0.8, forks - 1, ink);
    }
}

fn trunk(x: f64, foot: f64, top: f64, wide: f64, forks: i64, ink: const u8[:]) {
    var tx = x;
    var y = foot;
    let bits = 9;
    let rise = (foot - top) / bits;
    var lean = (chance() - 0.5) * 0.12;
    // Roots.
    for i in 5 {
        let side = i - 2.0;
        stroke(x + side * wide * 0.3, foot - wide * 1.6, x + side * wide * 1.15, foot + 1.5, wide * 0.42, wide * 0.12, ink);
    }
    for i in bits {
        lean += (chance() - 0.5) * 0.14;
        let nx = tx + lean * rise;
        let a = wide * (1.0 - 0.055 * i);
        stroke(tx, y, nx, y - rise, a, wide * (1.0 - 0.055 * (i + 1)), ink);
        if i > 2 && chance() > 0.30 {
            let side = if chance() > 0.5 { 1.0 } else { -1.0 };
            branch(nx, y - rise * 0.6, -PI / 2.0 + side * (0.75 + 0.55 * chance()), 9.0 + wide * (3.0 + 3.0 * chance()), wide * 0.36, forks, ink);
        }
        tx = nx;
        y -= rise;
    }
}

fn path_y(x: f64) -> f64 { 85.2 - 1.4 * sin(x * 0.028 + 1.2) + 0.7 * sin(x * 0.09 - 0.4) + 0.25 * sin(x * 0.27) }

fn grow_forest() {
    rect(0, 0, 160, 100, "#000000");
    additive(true);
    seed = 11.0;
    let far = "#ff0000";
    let mid = "#00ff00";
    let close = "#0000ff";
    for i in 21 { trunk(-3.0 + i * 8.2 + 5.0 * (chance() - 0.5), 78.0 + 3.0 * chance(), -6.0, 0.55 + 0.55 * chance(), 1, far); }
    for i in 40 { ell(i * 4.2, 81.5 + 1.5 * chance(), 4.0, 2.0 + 2.6 * chance(), far); }
    rect(0, 81, 160, 19, far);
    let mids = [6.0, 27.0, 45.0, 66.0, 99.0, 121.0, 139.0, 157.0];
    for x in mids { trunk(x + 3.0 * (chance() - 0.5), 86.0, -6.0, 1.3 + 0.9 * chance(), 2, mid); }
    for i in 34 { ell(i * 5.0, 88.0 + chance(), 4.0, 1.6 + 2.4 * chance(), mid); }
    rect(0, 88, 160, 12, mid);
    // The near trees frame the picture and leave the middle open.
    trunk(13.0, 95.0, -8.0, 4.6, 3, close);
    trunk(146.0, 95.0, -8.0, 5.4, 3, close);
    trunk(86.0, 94.0, -8.0, 2.5, 3, close);
    branch(-3.0, 6.0, 0.25, 46.0, 2.2, 3, close);
    branch(163.0, 2.0, PI - 0.35, 44.0, 2.4, 3, close);
    // An old swing.
    line_w(112.0, -2.0, 113.6, 62.0, close, 0.45);
    line_w(121.0, -2.0, 120.6, 64.0, close, 0.45);
    quad(112.4, 61.4, 121.8, 63.8, 121.6, 65.2, 112.2, 62.8, close);
    for i in 82 { let x = i * 2.0; quad(x, path_y(x), x + 2.1, path_y(x + 2.1), x + 2.1, 101, x, 101, close); }
    for i in 150 {
        let x = chance() * 160.0;
        let tall = 1.6 + 4.4 * chance() * chance() + (if x < 34 || x > 124 { 2.2 } else { 0.0 });
        let sway = (chance() - 0.5) * 3.4;
        stroke(x, path_y(x) + 0.6, x + sway * 0.4, path_y(x) - tall * 0.6, 0.32, 0.2, close);
        stroke(x + sway * 0.4, path_y(x) - tall * 0.6, x + sway, path_y(x) - tall, 0.2, 0.04, close);
    }
    // Ferns.
    for i in 9 {
        let x = [4.0, 24.0, 33.0, 61.0, 70.0, 104.0, 129.0, 137.0, 156.0][i];
        for j in 5 {
            let a = -PI / 2.0 + (j - 2.0) * 0.52 + 0.2 * (chance() - 0.5);
            let len = 6.0 + 4.0 * chance();
            var bx = x;
            var by = path_y(x);
            for k in 7 {
                let bend = a + (j - 2.0) * 0.12 * k;
                let ex = bx + cos(bend) * len / 7.0;
                let ey = by + sin(bend) * len / 7.0;
                stroke(bx, by, ex, ey, 0.17, 0.13, close);
                let leaf = 2.3 * (1.0 - k / 7.5);
                stroke(ex, ey, ex + cos(bend + 0.75) * leaf, ey + sin(bend + 0.75) * leaf, 0.26, 0.04, close);
                stroke(ex, ey, ex + cos(bend - 0.75) * leaf, ey + sin(bend - 0.75) * leaf, 0.26, 0.04, close);
                bx = ex;
                by = ey;
            }
        }
    }
    additive(false);
}

struct Numbers {
    u_time: float4,
    u_ctl: float4,
}

var open_pass = gfx::Pipeline { 0 };
var effect = gfx::Pipeline { 0 };
var forest = gfx::Texture { 0 };
var open_sky = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var built = false;
var lx = 96.0;
var ly = 22.0;

export "light-shafts" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        open_pass = screen_shader(OPEN_FS);
        effect = screen_shader(SHAFTS_FS);
        forest = gfx::texture2d(960, 600);
        buffer_start(960, 600, 6);
        grow_forest();
        buffer_end();
        gpu_upload_buffer(forest.id);
        open_sky = gfx::texture2d(480, 300, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        built = true;
    }

    let length = number_control("length", 0.85);
    let strength = number_control("strength", 1.0);
    let fog = number_control("fog", 0.6);
    let grain = number_control("grain", 0.5);

    // The light drifts on its own; pointing moves it, eased so it never jumps.
    let tx = if hover { px } else { 92.0 + 34.0 * sin(time * 0.35) };
    let ty = if hover { py } else { 14.0 + 5.0 * sin(time * 0.6 + 1.0) };
    let k = min(1.0, max(dt, 0.016) * 9.0);
    lx += (tx - lx) * k;
    ly += (ty - ly) * k;

    let frame = floor(time * 24.0);
    let numbers = Numbers {
        float4 { time as f32, lx as f32, ly as f32, frame as f32 },
        float4 { length as f32, strength as f32, fog as f32, grain as f32 },
    };
    var small = gfx::PassDesc { .. };
    small.color[0] = open_sky;
    gfx::begin_pass(small);
    gfx::bind(open_pass);
    gfx::bind_texture(gfx::FRAGMENT, 0, forest, linear);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    gfx::end_pass();

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, open_sky, linear);
    gfx::bind_texture(gfx::FRAGMENT, 1, forest, linear);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
