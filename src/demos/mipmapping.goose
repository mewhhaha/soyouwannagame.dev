namespace mipmapping_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A sunlit-dusk palace promenade demonstrating texture aliasing (sparkle / moire),
// isotropic mipmapping (horizon blur), and 16-tap anisotropic filtering (crisp to the horizon).
// A 64x64 ornate stone-and-gold tile texture plus all 7 mip levels (64..1) are packed into a
// single 128x64 GPU texture atlas and sampled cleanly with exact wrapped coordinates per level.

let ATLAS_W = 128;
let ATLAS_H = 64;
let SIZE = 64;
let LEVELS = 7;

var atlas: u8[32768] = [0; 32768];

let MIP_SHADER = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_frame;  // time, walked, yaw, 0
        vec4 u_flags;  // mips_on, aniso_on, 0, 0
    };
    layout(set = 2, binding = 0) uniform sampler2D u_atlas;

    const float HORIZON = 0.30;
    const float EYE = 2.6;
    const float LENS = 0.72;
    const float TILE = 32.0;    // texels per single tile (64x64 atlas holds 2x2 tiles)
    const vec2 ATLAS_SZ = vec2(128.0, 64.0);

    float hash21(vec2 p) {
        p = fract(p * vec2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
    }

    float noise2(vec2 p) {
        vec2 i = floor(p);
        vec2 f = fract(p);
        vec2 u = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
                   mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
    }

    // Atlas layout for mip levels 0..6 (sizes 64, 32, 16, 8, 4, 2, 1).
    vec3 mip_rect(int lvl) {
        if (lvl <= 0) return vec3(0.0,  0.0, 64.0);
        if (lvl == 1) return vec3(64.0, 0.0, 32.0);
        if (lvl == 2) return vec3(64.0, 32.0, 16.0);
        if (lvl == 3) return vec3(80.0, 32.0, 8.0);
        if (lvl == 4) return vec3(88.0, 32.0, 4.0);
        if (lvl == 5) return vec3(92.0, 32.0, 2.0);
        return vec3(94.0, 32.0, 1.0);
    }

    // Nearest texel fetch inside one wrapped mip level (exact, zero cross-level bleed).
    vec3 fetch_nearest(int lvl, float u, float v) {
        vec3 r = mip_rect(lvl);
        float sz = r.z;
        float scale = sz / 64.0;
        vec2 p = mod(floor(vec2(u, v) * scale), sz);
        return texture(u_atlas, (r.xy + p + 0.5) / ATLAS_SZ).rgb;
    }

    // Wrapped bilinear fetch inside one mip level.
    vec3 fetch_bilinear(int lvl, float u, float v) {
        vec3 r = mip_rect(lvl);
        float sz = r.z;
        if (sz < 1.5) {
            return texture(u_atlas, (r.xy + 0.5) / ATLAS_SZ).rgb;
        }
        float scale = sz / 64.0;
        vec2 coord = vec2(u, v) * scale - 0.5;
        vec2 i0 = mod(floor(coord), sz);
        vec2 i1 = mod(i0 + 1.0, sz);
        vec2 f = fract(coord);
        vec3 c00 = texture(u_atlas, (r.xy + vec2(i0.x, i0.y) + 0.5) / ATLAS_SZ).rgb;
        vec3 c10 = texture(u_atlas, (r.xy + vec2(i1.x, i0.y) + 0.5) / ATLAS_SZ).rgb;
        vec3 c01 = texture(u_atlas, (r.xy + vec2(i0.x, i1.y) + 0.5) / ATLAS_SZ).rgb;
        vec3 c11 = texture(u_atlas, (r.xy + vec2(i1.x, i1.y) + 0.5) / ATLAS_SZ).rgb;
        return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
    }

    // Trilinear mipmap lookup for a given footprint width in level-0 texels.
    vec3 sample_trilinear(float footprint, float u, float v) {
        float lvl = clamp(log2(max(footprint, 1.0)), 0.0, 5.999);
        int l0 = int(floor(lvl));
        float t = fract(lvl);
        vec3 a = fetch_bilinear(l0, u, v);
        vec3 b = fetch_bilinear(l0 + 1, u, v);
        return mix(a, b, t);
    }

    // True anisotropic filtering: choose mip level from the narrow axis and spread up to 16
    // trilinear taps along the long perspective axis.
    vec3 sample_aniso(float across, float along, float u, float v, vec2 dir) {
        float ratio = clamp(ceil(along / max(across, 0.001)), 1.0, 16.0);
        int taps = int(ratio);
        float width = max(across, along / ratio);
        vec3 acc = vec3(0.0);
        for (int k = 0; k < 16; k++) {
            if (k >= taps) break;
            float ofs = ((float(k) + 0.5) / ratio - 0.5) * along;
            acc += sample_trilinear(width, u + dir.x * ofs, v + dir.y * ofs);
        }
        return acc / ratio;
    }

    // Dramatic sunset mountain ridge sky.
    vec3 eval_sky(vec2 sc, float yaw) {
        float h = clamp((HORIZON - uv.y) / HORIZON, 0.0, 1.0);
        vec3 horiz = vec3(1.00, 0.64, 0.36);
        vec3 mid = vec3(0.68, 0.32, 0.48);
        vec3 zen = vec3(0.14, 0.16, 0.38);
        vec3 col = mix(horiz, mid, smoothstep(0.0, 0.42, h));
        col = mix(col, zen, smoothstep(0.32, 1.0, h));

        // Glowing low sunset disc centered down the promenade.
        vec2 sun_p = vec2(-sin(yaw) * 0.95, HORIZON - 0.075);
        vec2 dp = vec2((uv.x - 0.5) * 1.6 - sun_p.x, uv.y - sun_p.y);
        float sr = length(dp);
        col += vec3(1.0, 0.72, 0.34) * exp(-sr * 3.8) * 0.55;
        col = mix(col, vec3(1.0, 0.95, 0.80), smoothstep(0.052, 0.038, sr) * 0.85);

        // Wispy sunset clouds catching warm peach light on their undersides.
        if (h > 0.05) {
            float ax = sc.x + yaw * 1.3;
            float cl = noise2(vec2(ax * 2.8, h * 9.0)) * 0.65 + noise2(vec2(ax * 6.4, h * 18.0) + 5.1) * 0.35;
            float mask = smoothstep(0.50, 0.78, cl) * smoothstep(0.05, 0.32, h) * (1.0 - 0.55 * h);
            col = mix(col, vec3(1.0, 0.76, 0.52), mask * 0.50);
        }

        // Distant layered mountain ridges along the horizon.
        float bx = sc.x + yaw * 1.45;
        float ridge_far = 0.068 + 0.042 * sin(bx * 2.7 + 0.6) + 0.022 * sin(bx * 6.3 + 2.0) + 0.010 * sin(bx * 14.0);
        if (h < ridge_far) {
            float f = clamp((ridge_far - h) / 0.10, 0.0, 1.0);
            col = mix(vec3(0.52, 0.30, 0.42), vec3(0.34, 0.20, 0.34), f);
        }
        float ridge_near = 0.032 + 0.020 * sin(bx * 4.5 + 2.4) + 0.011 * sin(bx * 11.5);
        if (h < ridge_near) {
            float f = clamp((ridge_near - h) / 0.05, 0.0, 1.0);
            col = mix(vec3(0.26, 0.16, 0.28), vec3(0.18, 0.12, 0.24), f);
        }
        return col;
    }

    void main() {
        float now = u_frame.x;
        float walked = u_frame.y;
        float yaw = u_frame.z;
        bool mips_on = u_flags.x > 0.5;
        bool aniso_on = u_flags.y > 0.5;

        float cs = cos(yaw);
        float sn = sin(yaw);
        vec2 sc = vec2((uv.x - 0.5) * 1.6, 0.5 - uv.y);

        vec3 sky_col = eval_sky(sc, yaw);
        vec3 horiz_tint = vec3(0.95, 0.62, 0.42);
        vec3 col = sky_col;
        float floor_depth = 1e5;

        if (uv.y >= HORIZON) {
            float below = max(uv.y - HORIZON, 0.0008);
            float depth = EYE * LENS / below;
            floor_depth = depth;

            // Footprint in level-0 texels for one 960x600 screen pixel.
            float across = TILE * depth / (LENS * 600.0);
            float along = TILE * depth * depth / (EYE * LENS * 600.0);
            float footprint = max(across, along);

            float side = (uv.x - 0.5) * 1.6 * depth / LENS;
            float wx = side * cs + depth * sn;
            float wz = depth * cs - side * sn + walked;
            float u = wx * TILE;
            float v = wz * TILE;

            float reach = sqrt(side * side + depth * depth);
            vec2 dir = vec2(side * cs + depth * sn, depth * cs - side * sn) / max(reach, 0.0001);

            vec3 floor_col;
            if (!mips_on) {
                floor_col = fetch_nearest(0, u, v);
            } else if (aniso_on) {
                floor_col = sample_aniso(across, along, u, v, dir);
            } else {
                floor_col = sample_trilinear(footprint, u, v);
            }

            // Warm pools of lantern light along both sides of the promenade (wx = +/-3.5, wz every 5 tiles).
            float nearest_z = floor(wz / 5.0 + 0.5) * 5.0;
            float dz = wz - nearest_z;
            float d_left = (wx + 3.5) * (wx + 3.5) + dz * dz;
            float d_right = (wx - 3.5) * (wx - 3.5) + dz * dz;
            float lantern_glow = exp(-d_left * 0.42) + exp(-d_right * 0.42);

            // Sunset directional sheen + warm lantern pool bounce.
            float sunset_tint = 0.86 + 0.16 * smoothstep(35.0, 4.0, depth);
            floor_col *= vec3(1.03, 0.96, 0.90) * sunset_tint;
            floor_col += floor_col * vec3(0.68, 0.44, 0.16) * lantern_glow * 0.52;

            // Subtle warm sunset haze toward the distant horizon (kept light so far tiles stay clear!).
            float haze = clamp((depth - 14.0) / 170.0, 0.0, 0.52);
            col = mix(floor_col, horiz_tint * 0.92, haze);
        }

        // Crisp 3D ornate palace lantern posts lining both sides of the promenade (wx = +/-3.5 every 5 tiles).
        float first_row = floor(walked / 5.0);
        float halo_acc = 0.0;
        for (int i = 0; i < 10; i++) {
            float row = first_row + 10.0 - float(i);
            float wz_post = row * 5.0;
            float along_p = wz_post - walked;
            for (int side_i = 0; side_i < 2; side_i++) {
                float wx_post = side_i == 0 ? -3.5 : 3.5;
                float cam_x = wx_post * cs - along_p * sn;
                float cam_z = wx_post * sn + along_p * cs;
                if (cam_z < 1.2 || cam_z > 55.0) continue;

                // Project pedestal foot & top onto screen UV.
                float s = LENS / cam_z;
                float sx = 0.5 + (cam_x * s) / 1.6;
                float foot_y = HORIZON + EYE * s;
                float head_y = foot_y - 2.15 * s;

                vec2 rel = vec2((uv.x - sx) * 1.6 / s, (foot_y - uv.y) / s);
                // Only draw geometry in front of the floor (or above horizon).
                bool in_front = (uv.y < HORIZON) || (cam_z <= floor_depth + 0.25);

                if (in_front && abs(rel.x) < 0.45 && rel.y >= -0.04 && rel.y <= 2.45) {
                    float haze_p = clamp((cam_z - 14.0) / 170.0, 0.0, 0.55);
                    // Carved stone plinth base.
                    if (rel.y < 0.26 && abs(rel.x) < 0.22 - rel.y * 0.18) {
                        float sh = 0.65 + 0.35 * (rel.x / 0.22);
                        vec3 stone = vec3(0.56, 0.50, 0.48) * sh;
                        col = mix(stone, horiz_tint, haze_p);
                    }
                    // Fluted dark bronze shaft.
                    else if (rel.y >= 0.26 && rel.y < 1.68 && abs(rel.x) < 0.068) {
                        float sh = 0.55 + 0.45 * cos(rel.x / 0.068 * 1.5);
                        vec3 bronze = vec3(0.18, 0.15, 0.22) * sh;
                        col = mix(bronze, horiz_tint, haze_p);
                    }
                    // Ornate golden collar below lantern housing.
                    else if (rel.y >= 1.65 && rel.y < 1.76 && abs(rel.x) < 0.18) {
                        vec3 gold = vec3(0.86, 0.66, 0.28);
                        col = mix(gold, horiz_tint, haze_p);
                    }
                    // Glowing hexagonal amber glass lantern chamber with brass ribs.
                    else if (rel.y >= 1.76 && rel.y < 2.14 && abs(rel.x) < 0.155 + (rel.y - 1.76) * 0.08) {
                        float w_glass = 0.155 + (rel.y - 1.76) * 0.08;
                        bool rib = abs(rel.x) > w_glass - 0.024 || abs(rel.x) < 0.016;
                        float flicker = 0.94 + 0.06 * sin(now * 6.5 + row * 1.7 + float(side_i) * 3.1);
                        vec3 core = mix(vec3(1.0, 0.82, 0.38), vec3(1.0, 0.97, 0.82), clamp(1.0 - abs(rel.x) / w_glass, 0.0, 1.0)) * flicker;
                        vec3 lc = rib ? vec3(0.22, 0.16, 0.14) : core;
                        col = mix(lc, horiz_tint, haze_p * 0.65);
                    }
                    // Curved pagoda-style bronze cap & finial.
                    else if (rel.y >= 2.14 && rel.y < 2.38) {
                        float cap_w = max(0.0, 0.24 * (1.0 - (rel.y - 2.14) / 0.24));
                        if (abs(rel.x) < cap_w) {
                            vec3 cap = vec3(0.20, 0.15, 0.22) + vec3(0.20, 0.12, 0.05) * (1.0 - (rel.y - 2.14) / 0.24);
                            col = mix(cap, horiz_tint, haze_p);
                        }
                    }
                }
                // Warm additive glow bloom around each glowing lantern glass.
                if (in_front) {
                    vec2 gd = vec2((uv.x - sx) * 1.6, uv.y - (foot_y - 1.95 * s)) / s;
                    float g = exp(-dot(gd, gd) * 2.2) * exp(-cam_z * 0.035);
                    halo_acc += g * 0.34;
                }
            }
        }

        col += vec3(1.0, 0.78, 0.38) * min(halo_acc, 0.72);
        col = col / (col * 0.12 + vec3(0.90));
        col = clamp(col, 0.0, 1.0);
        col += (hash21(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(col, 1.0);
    }
    """);

struct Numbers { u_frame: float4, u_flags: float4 }

var effect = gfx::Pipeline { 0 };
var atlas_tex = gfx::Texture { 0 };
var atlas_samp = gfx::Sampler { 0 };
var built = false;

fn tex_hash(x: i64, y: i64) -> f64 {
    let s = sin(x * 12.9898 + y * 78.233) * 43758.5453;
    return s - floor(s);
}

// Ornate 64x64 architectural palace stone & gold inlay texture (2x2 beveled tiles of 32x32).
fn paint_tile_texel(x: i64, y: i64) -> f64[3] {
    let slate = (x / 32 + y / 32) % 2 == 1;
    let lx = x % 32;
    let ly = y % 32;
    // Crisp mortar border + bevel highlight (top-left) and bevel shadow (bottom-right).
    if lx == 0 || ly == 0 { return [28.0, 32.0, 48.0]; }
    let rim = if lx == 31 || ly == 31 { 0.58 } else if lx == 1 || ly == 1 { 1.24 } else { 1.0 };
    let grain = 0.93 + 0.10 * tex_hash(x, y);

    // Fine gold inner filigree border on every tile (gives dramatic sparkle when unfiltered!).
    let on_border = ((lx == 4 || lx == 27) && ly >= 4 && ly <= 27)
                 || ((ly == 4 || ly == 27) && lx >= 4 && lx <= 27);
    if on_border {
        return if slate { [252.0, 204.0, 88.0] } else { [188.0, 146.0, 74.0] };
    }

    // Center gold diamond medallion on slate tiles; subtle sandstone rosette on cream tiles.
    let md = abs(lx - 15.5) + abs(ly - 15.5);
    if slate {
        if md < 2.2 { return [56.0, 92.0, 146.0]; }
        if md < 7.2 { return [254.0, 208.0, 92.0]; }
        if md < 8.4 { return [28.0, 36.0, 58.0]; }
    } else {
        if md < 3.6 { return [214.0, 178.0, 118.0]; }
    }

    let base = if slate { [40.0, 58.0, 90.0] } else { [240.0, 228.0, 202.0] };
    return [min(255.0, base[0] * rim * grain), min(255.0, base[1] * rim * grain), min(255.0, base[2] * rim * grain)];
}

fn mip_origin_x(lvl: i64) -> i64 {
    if lvl == 0 { return 0; }
    if lvl == 1 { return 64; }
    if lvl == 2 { return 64; }
    if lvl == 3 { return 80; }
    if lvl == 4 { return 88; }
    if lvl == 5 { return 92; }
    return 94;
}

fn mip_origin_y(lvl: i64) -> i64 {
    if lvl <= 1 { return 0; }
    return 32;
}

fn write_atlas_pixel(ax: i64, ay: i64, r: f64, g: f64, b: f64) {
    let idx = (ay * ATLAS_W + ax) * 4;
    atlas[idx] = clamp(r + 0.5, 0.0, 255.0) as u8;
    atlas[idx + 1] = clamp(g + 0.5, 0.0, 255.0) as u8;
    atlas[idx + 2] = clamp(b + 0.5, 0.0, 255.0) as u8;
    atlas[idx + 3] = 255;
}

// Build level 0 and iteratively box-average 2x2 blocks into levels 1..6 in the 128x64 atlas.
fn build_mip_atlas() {
    for y in SIZE {
        for x in SIZE {
            let c = paint_tile_texel(x, y);
            write_atlas_pixel(x, y, c[0], c[1], c[2]);
        }
    }
    // Downsample in place: read from previous level in atlas bytes via float precision.
    var prev_sz = SIZE;
    for lvl in 1..LEVELS {
        let sz = prev_sz / 2;
        let pox = mip_origin_x(lvl - 1);
        let poy = mip_origin_y(lvl - 1);
        let ox = mip_origin_x(lvl);
        let oy = mip_origin_y(lvl);
        for y in sz {
            for x in sz {
                let i00 = ((poy + y * 2) * ATLAS_W + (pox + x * 2)) * 4;
                let i10 = ((poy + y * 2) * ATLAS_W + (pox + x * 2 + 1)) * 4;
                let i01 = ((poy + y * 2 + 1) * ATLAS_W + (pox + x * 2)) * 4;
                let i11 = ((poy + y * 2 + 1) * ATLAS_W + (pox + x * 2 + 1)) * 4;
                let r = (atlas[i00] as f64 + atlas[i10] as f64 + atlas[i01] as f64 + atlas[i11] as f64) * 0.25;
                let g = (atlas[i00 + 1] as f64 + atlas[i10 + 1] as f64 + atlas[i01 + 1] as f64 + atlas[i11 + 1] as f64) * 0.25;
                let b = (atlas[i00 + 2] as f64 + atlas[i10 + 2] as f64 + atlas[i01 + 2] as f64 + atlas[i11 + 2] as f64) * 0.25;
                write_atlas_pixel(ox + x, oy + y, r, g, b);
            }
        }
        prev_sz = sz;
    }
}

export "mipmapping" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(MIP_SHADER);
        atlas_tex = gfx::texture2d(ATLAS_W, ATLAS_H);
        atlas_samp = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
        build_mip_atlas();
        gfx::update_texture(atlas_tex, atlas[..]);
        built = true;
    }
    let mips = toggle("mips");
    let aniso = toggle("aniso");
    let yaw = if hover { (px - 80.0) / 200.0 } else { 0.22 * sin(time * 0.23) };
    let walked = time * 0.9;

    let pack = Numbers {
        float4 { time as f32, walked as f32, yaw as f32, 0.0 },
        float4 {
            if mips { 1.0 } else { 0.0 },
            if aniso { 1.0 } else { 0.0 },
            0.0,
            0.0,
        },
    };
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, atlas_tex, atlas_samp);
    gfx::uniforms(gfx::FRAGMENT, 0, pack);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
