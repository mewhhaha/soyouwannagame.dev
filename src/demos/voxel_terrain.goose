namespace voxel_terrain_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let MAP_N = 256;
let WATER_LEVEL = 0.24;

let VOXEL_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_tex_map;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_cam;   // cam_x, cam_y, cam_h, heading
        vec4 u_dir;   // fwd_x, fwd_y, right_x, right_y
        vec4 u_opt;   // far_dist, height_scale, time, 0
    };

    const float HORIZ = 30.0;
    const float FOCAL = 80.0;
    const float WATER_LVL = 0.24;
    const float WORLD_SPAN = 256.0;

    float hash12(vec2 p) {
        vec3 p3 = fract(vec3(p.xyx) * 0.1031);
        p3 += dot(p3, p3.yzx + 33.33);
        return fract((p3.x + p3.y) * p3.z);
    }

    float noise2(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 w = f * f * (3.0 - 2.0 * f);
        return mix(
            mix(hash12(i), hash12(i + vec2(1.0, 0.0)), w.x),
            mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), w.x),
            w.y
        );
    }

    vec3 alpine_sky(vec2 p, float heading, float now) {
        float t = clamp(p.y / HORIZ, 0.0, 1.0);
        vec3 zenith = vec3(0.14, 0.34, 0.72);
        vec3 mid_s = vec3(0.42, 0.64, 0.90);
        vec3 horiz_c = vec3(0.76, 0.87, 0.96);
        vec3 col = t < 0.55 ? mix(zenith, mid_s, t / 0.55) : mix(mid_s, horiz_c, (t - 0.55) / 0.45);

        // Soft warm alpine sun glow positioned relative to heading
        float sun_ang = mod(-heading + 0.8 + 3.14159, 6.28318) - 3.14159;
        float sun_x = 80.0 + sun_ang * 78.0;
        vec2 sd = (p - vec2(sun_x, 15.0)) * vec2(0.032, 0.055);
        col += vec3(1.0, 0.90, 0.68) * exp(-dot(sd, sd) * 1.6) * 0.52;
        col += vec3(1.0, 0.98, 0.90) * exp(-dot(sd, sd) * 24.0) * 0.65;

        // Soft drifting high-altitude mountain clouds
        if (p.y < HORIZ + 2.0) {
            float cy = max(HORIZ - p.y, 1.0);
            vec2 cl_uv = vec2((p.x - 80.0) / cy * 2.2 + heading * 2.4 + now * 0.04, 18.0 / cy);
            float n1 = noise2(cl_uv * 0.65);
            float n2 = noise2(cl_uv * 1.45 + vec2(4.2, 1.9));
            float cl = smoothstep(0.50, 0.78, n1 * 0.62 + n2 * 0.38);
            float fade = smoothstep(0.0, 10.0, HORIZ - p.y) * smoothstep(HORIZ, 4.0, HORIZ - p.y);
            vec3 cl_c = mix(vec3(0.84, 0.90, 0.97), vec3(1.0, 0.98, 0.94), smoothstep(0.50, 0.85, n1));
            col = mix(col, cl_c, cl * fade * 0.68);
        }
        return col;
    }

    float terrain_h(vec2 wp, float hscale) {
        return texture(u_tex_map, wp / WORLD_SPAN).r * hscale;
    }

    void main() {
        vec2 cam = u_cam.xy;
        float cam_h = u_cam.z;
        float heading = u_cam.w;
        vec2 fwd = u_dir.xy;
        vec2 right = u_dir.zw;
        float far_d = u_opt.x;
        float hscale = u_opt.y;
        float now = u_opt.z;

        vec2 p = uv * vec2(160.0, 100.0);
        float side = (p.x - 80.0) / FOCAL;
        float down = (p.y - HORIZ) / FOCAL;
        vec2 ray_dir = fwd + right * side;

        vec3 sky = alpine_sky(p, heading, now);
        vec3 fog_col = vec3(0.74, 0.86, 0.96);

        bool hit = false;
        float hit_z = far_d;

        if (hscale < 0.001) {
            // Flat toggle enabled: exact zero-height plane (Mode 7 equivalent!)
            if (down > 0.0005) {
                float zf = cam_h / down;
                if (zf >= 1.0 && zf < far_d) {
                    hit = true;
                    hit_z = zf;
                }
            }
        } else {
            // Voxel Space heightfield raymarch: stops at the first hill piercing the ray!
            float max_h = hscale;
            float z = 1.2;
            // Skip empty air above the highest peaks when looking downward
            if (down > 0.0 && cam_h > max_h + 1.0) {
                z = max(z, (cam_h - max_h - 1.0) / down);
            }
            float prev_z = z;
            for (int i = 0; i < 210; i++) {
                if (z >= far_d) break;
                float ray_y = cam_h - down * z;
                if (ray_y > max_h + 2.0 && down <= 0.0) break;
                vec2 wp = cam + ray_dir * z;
                if (ray_y <= terrain_h(wp, hscale)) {
                    hit = true;
                    break;
                }
                prev_z = z;
                z += 0.24 + z * 0.014;
            }
            if (hit) {
                float lo = prev_z;
                float hi = z;
                for (int j = 0; j < 6; j++) {
                    float mid = 0.5 * (lo + hi);
                    vec2 wp = cam + ray_dir * mid;
                    if (cam_h - down * mid <= terrain_h(wp, hscale)) hi = mid;
                    else lo = mid;
                }
                hit_z = hi;
            }
        }

        vec3 col = sky;
        if (hit) {
            vec2 wp = cam + ray_dir * hit_z;
            vec2 tc = wp / WORLD_SPAN;
            vec4 dat = texture(u_tex_map, tc);
            float h = dat.r;
            float raw_h = dat.g;
            float forest_d = dat.b;

            // Crisp finite-difference 3D surface normal for sunlit cliffs & valleys
            float e = 1.0 / WORLD_SPAN;
            float hL = texture(u_tex_map, tc - vec2(e, 0.0)).r;
            float hR = texture(u_tex_map, tc + vec2(e, 0.0)).r;
            float hU = texture(u_tex_map, tc - vec2(0.0, e)).r;
            float hD = texture(u_tex_map, tc + vec2(0.0, e)).r;
            float relief = max(hscale, 20.0) * 0.55;
            vec3 norm = normalize(vec3((hL - hR) * relief, (hU - hD) * relief, 2.0));
            float slope = 1.0 - clamp(norm.z, 0.0, 1.0);

            vec3 sun = normalize(vec3(-0.62, -0.45, 0.64));
            float ndl = clamp(dot(norm, sun), 0.0, 1.0);
            float micro = noise2(wp * 1.8) * 0.6 + noise2(wp * 5.2) * 0.4;
            float pine = noise2(wp * 3.8 + vec2(9.1, 4.3));

            vec3 surf;
            if (h <= WATER_LVL + 0.005) {
                // Shimmering winding alpine river & lakes
                float deep = clamp((WATER_LVL - raw_h) * 4.5, 0.0, 1.0);
                vec3 shallow = vec3(0.14, 0.58, 0.68);
                vec3 deep_c = vec3(0.05, 0.24, 0.52);
                surf = mix(shallow, deep_c, deep);
                float w1 = sin(wp.x * 1.9 + wp.y * 1.4 - now * 3.1 + micro * 3.0);
                float w2 = cos(wp.x * 3.4 - wp.y * 2.8 + now * 2.4);
                float rip = 0.5 + 0.5 * (w1 * 0.6 + w2 * 0.4);
                // Frothy pale shoreline along river edges
                float bank = exp(-max(WATER_LVL - raw_h, 0.0) * 42.0);
                surf = mix(surf, vec3(0.80, 0.90, 0.94), bank * 0.52);
                // Crisp sun sparkle across the river
                vec3 wn = normalize(vec3(w1 * 0.08, w2 * 0.08, 1.0));
                vec3 view_v = normalize(vec3(-ray_dir.x, -ray_dir.y, max(down, 0.15)));
                vec3 hv = normalize(sun + view_v);
                float glint = pow(max(dot(wn, hv), 0.0), 48.0) * 1.1 + pow(max(rip, 0.0), 6.0) * 0.14;
                surf += vec3(1.0, 0.95, 0.80) * glint;
            } else {
                // River pebble shore -> lush emerald valley -> deep alpine pines -> rocky brown cliffs -> snowpeaks
                if (h < WATER_LVL + 0.045) {
                    float bt = smoothstep(WATER_LVL + 0.005, WATER_LVL + 0.045, h);
                    surf = mix(vec3(0.76, 0.71, 0.52), vec3(0.32, 0.62, 0.26), bt);
                } else if (h < 0.56) {
                    float gt = (h - (WATER_LVL + 0.045)) / (0.56 - (WATER_LVL + 0.045));
                    vec3 valley_g = vec3(0.28, 0.60, 0.24);
                    vec3 pine_g = vec3(0.11, 0.34, 0.18);
                    surf = mix(valley_g, pine_g, clamp(gt * 0.75 + forest_d * 0.45, 0.0, 1.0));
                    // Subtle pine tree crown mottling in the green valley
                    surf *= 0.84 + 0.30 * pine;
                } else if (h < 0.76) {
                    float rt = (h - 0.56) / 0.20;
                    vec3 timber = vec3(0.26, 0.34, 0.22);
                    vec3 rock = vec3(0.49, 0.41, 0.34);
                    surf = mix(timber, rock, rt) * (0.84 + 0.28 * micro);
                } else {
                    float st = smoothstep(0.75, 0.88, h);
                    vec3 crag = vec3(0.50, 0.44, 0.39) * (0.86 + 0.24 * micro);
                    vec3 snow = vec3(0.95, 0.97, 1.0);
                    surf = mix(crag, snow, st);
                }

                // Steep slopes always expose rugged stratified brown-grey granite cliffs!
                float cliff_m = smoothstep(0.08, 0.28, slope);
                float strata = 0.86 + 0.18 * sin(h * 75.0 + micro * 3.0);
                vec3 cliff_c = mix(vec3(0.44, 0.34, 0.27), vec3(0.56, 0.49, 0.43), micro) * strata;
                surf = mix(surf, cliff_c, cliff_m * 0.85);

                // Snow clings selectively to high sunlit ledges even on steep peaks
                if (h > 0.72) {
                    float snow_ledge = smoothstep(0.72, 0.86, h) * (1.0 - smoothstep(0.18, 0.42, slope));
                    surf = mix(surf, vec3(0.95, 0.98, 1.0), snow_ledge * 0.92);
                }

                // Directional alpine sunlight + cool atmospheric sky ambient in mountain shadows
                vec3 sky_amb = vec3(0.20, 0.30, 0.46) * (0.55 + 0.45 * norm.z);
                vec3 sun_lit = vec3(1.06, 0.99, 0.88) * ndl * 0.95;
                surf = surf * (sky_amb + sun_lit);
            }

            // Atmospheric blue mountain distance haze hiding the far draw cutoff cleanly
            float fog_t = smoothstep(0.20, 1.0, hit_z / far_d);
            float fog_exp = fog_t * fog_t * 0.75 + fog_t * 0.25;
            vec3 far_tint = mix(vec3(0.52, 0.72, 0.92), fog_col, fog_t);
            col = mix(surf, far_tint, clamp(fog_exp, 0.0, 1.0));
        }

        col += (hash12(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    cam: float4,
    dir: float4,
    opt: float4,
}

var effect = gfx::Pipeline { 0 };
var map_tex = gfx::Texture { 0 };
var map_smp = gfx::Sampler { 0 };
var built = false;

var heights: f64[65536] = [0.0; 65536];
var map_rgba: u8[262144] = [0; 262144];

var cam_x = 34.0;
var cam_y = 48.0;
var heading = 0.65;
var cam_h = 34.0;
var smooth_bank = 0.0;

fn mix(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }
fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

fn lattice(ix: i64, iy: i64, n: i64, octave: i64) -> f64 {
    let x = ((ix % n) + n) % n;
    let y = ((iy % n) + n) % n;
    let s = sin(x * 127.1 + y * 311.7 + octave * 74.7 + 13.37) * 43758.5453;
    return s - floor(s);
}

fn noise(x: f64, y: f64, n: i64, octave: i64) -> f64 {
    let fx = floor(x);
    let fy = floor(y);
    let tx = x - fx;
    let ty = y - fy;
    let ux = tx * tx * (3.0 - 2.0 * tx);
    let uy = ty * ty * (3.0 - 2.0 * ty);
    let ix = fx as i64;
    let iy = fy as i64;
    let a = mix(lattice(ix, iy, n, octave), lattice(ix + 1, iy, n, octave), ux);
    let b = mix(lattice(ix, iy + 1, n, octave), lattice(ix + 1, iy + 1, n, octave), ux);
    return mix(a, b, uy);
}

fn fbm_wrap(mx: i64, my: i64) -> f64 {
    var sum = 0.0;
    var amp = 0.5;
    var total = 0.0;
    var n = 4;
    for o in 5 {
        let s = n / 256.0;
        sum = sum + amp * noise(mx * s, my * s, n, o);
        total = total + amp;
        amp = amp * 0.5;
        n = n * 2;
    }
    return sum / total;
}

fn ridge_wrap(mx: i64, my: i64) -> f64 {
    var sum = 0.0;
    var amp = 0.55;
    var total = 0.0;
    var n = 4;
    for o in 4 {
        let s = n / 256.0;
        let v = 1.0 - abs(2.0 * noise(mx * s, my * s, n, o + 12) - 1.0);
        sum = sum + amp * v * v;
        total = total + amp;
        amp = amp * 0.5;
        n = n * 2;
    }
    return sum / total;
}

fn cell(x: i64, y: i64) -> i64 { (((y % MAP_N) + MAP_N) % MAP_N) * MAP_N + ((x % MAP_N) + MAP_N) % MAP_N }

fn build_maps() {
    for y in MAP_N {
        for x in MAP_N {
            let base = fbm_wrap(x, y);
            let peaks = ridge_wrap(x, y);
            // Carve a dramatic winding alpine river valley through tall snow-capped mountains!
            let r_noise = noise(x * (2.0 / 256.0), y * (2.0 / 256.0), 2, 31) * 0.70
                        + noise(x * (4.0 / 256.0), y * (4.0 / 256.0), 4, 32) * 0.30;
            let valley = smoothstep(0.02, 0.22, abs(r_noise - 0.50));

            let raw = clamp((base - 0.22) * 1.25 + peaks * 0.42 * valley, 0.0, 1.0);
            let shaped = clamp(mix(0.14, raw, valley * 0.85 + 0.15), 0.0, 1.0);
            let h = max(shaped, WATER_LEVEL);
            let forest = noise(x * (8.0 / 256.0), y * (8.0 / 256.0), 8, 41);

            let c = cell(x, y);
            heights[c] = h;
            let i = c * 4;
            map_rgba[i] = clamp(h * 255.0, 0.0, 255.0) as u8;
            map_rgba[i + 1] = clamp(shaped * 255.0, 0.0, 255.0) as u8;
            map_rgba[i + 2] = clamp(forest * 255.0, 0.0, 255.0) as u8;
            map_rgba[i + 3] = 255;
        }
    }
}

fn height_at(x: f64, y: f64) -> f64 {
    let fx = floor(x);
    let fy = floor(y);
    let tx = x - fx;
    let ty = y - fy;
    let ix = fx as i64;
    let iy = fy as i64;
    let a = mix(heights[cell(ix, iy)], heights[cell(ix + 1, iy)], tx);
    let b = mix(heights[cell(ix, iy + 1)], heights[cell(ix + 1, iy + 1)], tx);
    return mix(a, b, ty);
}

// Clean retro-tactical Comanche helicopter horizon HUD
fn draw_helicopter_hud(hdg: f64, alt: f64, bank: f64, far: f64) {
    let hud = "rgba(88, 255, 152, 0.72)";
    let hud_dim = "rgba(88, 255, 152, 0.36)";

    // Top scrolling compass heading tape
    line_w(52.0, 7.5, 108.0, 7.5, hud_dim, 0.45);
    tri(80.0, 8.2, 78.7, 10.2, 81.3, 10.2, hud);
    let deg = ((hdg * 180.0 / PI) % 360.0 + 360.0) % 360.0;
    for ti in 7 {
        let t = ti - 3;
        let base_deg = floor(deg / 15.0) * 15.0 + (t as f64) * 15.0;
        let sx = 80.0 + (base_deg - deg) * 0.92;
        if sx >= 54.0 && sx <= 106.0 {
            let d360 = (((base_deg as i64) % 360) + 360) % 360;
            let major = d360 % 45 == 0;
            line_w(sx, if major { 4.8 } else { 6.0 }, sx, 7.5, hud, 0.45);
            if d360 == 0 { label("N", sx, 1.2, hud, 3.0, 1.0); }
            else if d360 == 90 { label("E", sx, 1.2, hud, 3.0, 1.0); }
            else if d360 == 180 { label("S", sx, 1.2, hud, 3.0, 1.0); }
            else if d360 == 270 { label("W", sx, 1.2, hud, 3.0, 1.0); }
        }
    }

    // Artificial horizon pitch/roll ladder centered cleanly around the flight path
    save();
    translate(80.0, 48.0);
    rotate(-bank * 0.38);
    line_w(-18.0, 0.0, -7.0, 0.0, hud, 0.55);
    line_w(-7.0, 0.0, -7.0, 2.2, hud, 0.55);
    line_w(7.0, 0.0, 18.0, 0.0, hud, 0.55);
    line_w(7.0, 0.0, 7.0, 2.2, hud, 0.55);
    line_w(-9.0, -9.0, -4.0, -9.0, hud_dim, 0.4);
    line_w(4.0, -9.0, 9.0, -9.0, hud_dim, 0.4);
    line_w(-9.0, 9.0, -4.0, 9.0, hud_dim, 0.4);
    line_w(4.0, 9.0, 9.0, 9.0, hud_dim, 0.4);
    restore();

    // Fixed center flight boresight pip
    ring_w(80.0, 48.0, 1.5, hud, 0.5);

    // Compact tactical corner telemetry readouts
    label("ALT", 4.0, 90.0, hud_dim, 3.0);
    label_number(alt * 10.0, 0, 14.5, 89.6, hud, 3.6);
    label("RNG", 136.0, 90.0, hud_dim, 3.0);
    label_number(far, 0, 156.0, 89.6, hud, 3.6, 2.0);
}

export "voxel-terrain" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        build_maps();
        effect = screen_shader(VOXEL_FS);
        map_tex = gfx::texture2d(MAP_N, MAP_N);
        map_smp = gfx::sampler(gfx::LINEAR, gfx::REPEAT);
        gfx::update_texture(map_tex, map_rgba[..]);
        built = true;
    }

    let far = number_control("far", 110);
    let tall = number_control("tall", 1);
    let flat = toggle("flat");
    let scale = if flat { 0.0 } else { 42.0 * tall };

    let step = min(dt, 0.05);
    let turn = if hover { (px - 80.0) / 80.0 * 1.1 } else { sin(time * 0.35) * 0.45 };
    heading = heading + turn * step;
    smooth_bank = smooth_bank + (turn - smooth_bank) * min(1.0, step * 5.0);
    cam_x = cam_x + cos(heading) * 18.0 * step;
    cam_y = cam_y + sin(heading) * 18.0 * step;

    // Terrain-following autopilot altitude clearance
    var ahead = height_at(cam_x, cam_y);
    ahead = max(ahead, height_at(cam_x + cos(heading) * 12.0, cam_y + sin(heading) * 12.0));
    ahead = max(ahead, height_at(cam_x + cos(heading) * 26.0, cam_y + sin(heading) * 26.0));
    ahead = max(ahead, height_at(cam_x + cos(heading) * 44.0, cam_y + sin(heading) * 44.0) - 0.08);
    var want = ahead * scale + 26.0 + 4.0 * sin(time * 0.6);
    if hover { want = want + (50.0 - py) * 0.55; }
    cam_h = cam_h + (want - cam_h) * min(1.0, step * 3.2);

    let fwd_x = cos(heading);
    let fwd_y = sin(heading);
    let right_x = -fwd_y;
    let right_y = fwd_x;

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, map_tex, map_smp);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { cam_x as f32, cam_y as f32, cam_h as f32, heading as f32 },
        float4 { fwd_x as f32, fwd_y as f32, right_x as f32, right_y as f32 },
        float4 { far as f32, scale as f32, time as f32, 0.0 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    draw_helicopter_hud(heading, cam_h, smooth_bank, far);
}
