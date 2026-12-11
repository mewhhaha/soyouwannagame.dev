namespace raycast_walls_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;

let LOOP = 90.0;
let SIZE = 16;
let SPEED = 2.6;
let TURN = 2.2;
let RADIUS = 0.25;

// 1 red brick / banner, 2 blue castle stone, 3 mossy dungeon stone, 4 wooden fortress door.
let MAP = [
    "1111111111111111",
    "1.....1........1",
    "1.222.1.333333.1",
    "1.2...1.3......1",
    "1.2.4...3.2222.1",
    "1...4...3......1",
    "1.3.444.3333.2.1",
    "1.3.....4....2.1",
    "1.3333..4.22.2.1",
    "1.......4....2.1",
    "1.2222..444444.1",
    "1.2..2.........1",
    "1.2..2.3333333.1",
    "1.2..2.3.......1",
    "1....2.........1",
    "1111111111111111",
];

let ROUTE = [7.5, 3.5, 7.5, 9.5, 1.5, 9.5, 1.5, 1.5, 5.5, 1.5, 5.5, 4.5, 7.5, 4.5, 7.5, 11.5,
             14.5, 11.5, 14.5, 1.5, 7.5, 1.5];

let RAYCAST_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D u_tex_map;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_pos;    // player_x, player_y, dir_x, dir_y
        vec4 u_cam;    // plane_x, plane_y, tan_half, time
        vec4 u_opts;   // fix_fisheye, textured, 0, 0
    };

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

    int map_cell(int mx, int my) {
        if (mx < 0 || my < 0 || mx >= 16 || my >= 16) return 1;
        float r = texelFetch(u_tex_map, ivec2(mx, my), 0).r;
        return int(r * 255.0 + 25.0) / 50;
    }

    // Procedural Wolfenstein 3D castle textures at razor-sharp 960x600 HD
    vec3 sample_wall(int tile, vec2 wuv, ivec2 mcell) {
        float grit = noise2(wuv * 28.0 + vec2(float(mcell.x) * 3.1, float(mcell.y) * 5.7));
        float fine = noise2(wuv * 72.0);

        if (tile == 1) {
            // Red castle brick masonry with recessed mortar + periodic ornate crimson banners!
            float rows = 8.0;
            float row_i = floor(wuv.y * rows);
            float row_f = fract(wuv.y * rows);
            float bx = wuv.x * 4.0 + mod(row_i, 2.0) * 0.5;
            float col_i = floor(bx);
            float col_f = fract(bx);
            float mortar = (row_f < 0.08 || row_f > 0.94 || col_f < 0.045 || col_f > 0.955) ? 1.0 : 0.0;
            float btone = 0.78 + 0.34 * hash12(vec2(col_i + float(mcell.x) * 7.0, row_i + float(mcell.y) * 11.0));
            float bevel = smoothstep(0.08, 0.20, row_f) * (1.0 - 0.25 * smoothstep(0.80, 0.94, row_f));
            vec3 brick = vec3(0.68, 0.23, 0.17) * btone * (0.85 + 0.25 * bevel) * (0.90 + 0.18 * grit);
            vec3 mort_c = vec3(0.42, 0.38, 0.34) * (0.86 + 0.24 * fine);
            vec3 col = mix(brick, mort_c, mortar);

            // Hang an ornate crimson fortress banner on alternating brick cells!
            bool has_banner = ((mcell.x + mcell.y) % 2 == 0);
            if (has_banner && wuv.y > 0.08 && wuv.y < 0.84) {
                float bw = 0.24;
                float dx = abs(wuv.x - 0.5);
                // Swallowtail V-notch at bottom of banner
                float bottom_edge = 0.82 - max(0.0, 0.09 - dx * 0.42);
                if (wuv.y < 0.115 && dx < bw + 0.05) {
                    // Forged brass hanging rod
                    float rod_s = 0.75 + 0.35 * sin((wuv.y - 0.08) * 90.0);
                    col = vec3(0.84, 0.68, 0.28) * rod_s;
                } else if (dx < bw && wuv.y < bottom_edge) {
                    float fold = 0.90 + 0.10 * sin(wuv.x * 58.0 + wuv.y * 6.0);
                    vec3 crimson = vec3(0.64, 0.08, 0.11) * fold;
                    vec3 gold = vec3(0.92, 0.76, 0.26) * fold;
                    // Ornate golden trim border along sides and bottom
                    if (dx > bw - 0.028 || (bottom_edge - wuv.y) < 0.028) {
                        col = gold;
                    } else {
                        col = crimson;
                        // Golden fortress crest medallion in banner center
                        vec2 ep = vec2((wuv.x - 0.5) * 1.15, (wuv.y - 0.41) * 0.85);
                        float ed = length(ep);
                        if (ed < 0.125) {
                            if (ed > 0.102) col = gold;
                            else {
                                col = vec3(0.18, 0.05, 0.07);
                                float cross_m = min(abs(ep.x), abs(ep.y));
                                float diam = abs(ep.x) + abs(ep.y);
                                if (cross_m < 0.018 || abs(diam - 0.072) < 0.014) col = gold;
                            }
                        }
                    }
                } else if (dx < bw + 0.03 && wuv.y < bottom_edge + 0.025) {
                    // Soft cast shadow behind banner onto the brick wall
                    col *= 0.58;
                }
            }
            return col;
        }

        if (tile == 2) {
            // Iconic Wolfenstein 3D chiseled blue-grey castle stone ashlar masonry!
            float row_i = floor(wuv.y * 4.0);
            float row_f = fract(wuv.y * 4.0);
            float sx = wuv.x * 2.0 + mod(row_i, 2.0) * 0.5;
            float col_i = floor(sx);
            float col_f = fract(sx);
            float seam = (row_f < 0.055 || row_f > 0.96 || col_f < 0.035 || col_f > 0.965) ? 1.0 : 0.0;
            float stone_v = 0.80 + 0.30 * hash12(vec2(col_i + float(mcell.x) * 5.0, row_i + float(mcell.y) * 9.0));
            // Chiseled 3D block bevel (bright top/left, shadowed bottom/right)
            float top_hi = smoothstep(0.15, 0.055, row_f) * 0.22;
            float bot_sh = smoothstep(0.84, 0.96, row_f) * 0.28;
            float left_hi = smoothstep(0.10, 0.035, col_f) * 0.15;
            float right_sh = smoothstep(0.90, 0.965, col_f) * 0.22;
            vec3 stone = vec3(0.30, 0.40, 0.62) * stone_v * (1.0 + top_hi + left_hi - bot_sh - right_sh);
            stone *= 0.88 + 0.22 * grit;
            // Subtle stone weathering streaks
            stone = mix(stone, vec3(0.20, 0.27, 0.42), smoothstep(0.65, 0.95, fine) * 0.22);
            vec3 joint = vec3(0.08, 0.11, 0.19);
            vec3 col = mix(stone, joint, seam);
            // Damp mossy base grime near the floor
            float grime = smoothstep(0.82, 1.0, wuv.y) * (0.45 + 0.55 * grit);
            col = mix(col, vec3(0.14, 0.20, 0.22), grime * 0.55);
            return col;
        }

        if (tile == 3) {
            // Weathered dungeon stone overgrown with lush creeping emerald moss
            float row_i = floor(wuv.y * 5.0);
            float row_f = fract(wuv.y * 5.0);
            float sx = wuv.x * 2.5 + mod(row_i, 2.0) * 0.45;
            float col_i = floor(sx);
            float col_f = fract(sx);
            float seam = (row_f < 0.06 || col_f < 0.04) ? 1.0 : 0.0;
            float st_v = 0.76 + 0.34 * hash12(vec2(col_i * 3.0 + float(mcell.x), row_i * 5.0 + float(mcell.y)));
            vec3 rock = vec3(0.37, 0.40, 0.38) * st_v * (0.86 + 0.28 * grit);
            rock = mix(rock, vec3(0.12, 0.14, 0.13), seam * 0.85);
            float moss_n = noise2(wuv * 6.5 + vec2(float(mcell.x) * 2.7, float(mcell.y) * 4.1)) * 0.65 + grit * 0.35;
            float moss = smoothstep(0.46, 0.64, moss_n + smoothstep(0.65, 1.0, wuv.y) * 0.20 + seam * 0.18);
            vec3 moss_c = mix(vec3(0.13, 0.34, 0.16), vec3(0.28, 0.54, 0.24), fine);
            return mix(rock, moss_c, moss * 0.85);
        }

        // Tile 4: Heavy iron-banded medieval wooden fortress door / timber wall
        float plank_i = floor(wuv.x * 6.0);
        float plank_f = fract(wuv.x * 6.0);
        float seam = (plank_f < 0.05 || plank_f > 0.96) ? 1.0 : 0.0;
        float grain = 0.86 + 0.18 * noise2(vec2(wuv.x * 48.0, wuv.y * 6.0));
        float ptone = 0.80 + 0.30 * hash12(vec2(plank_i, 4.7));
        vec3 wood = vec3(0.56, 0.36, 0.18) * ptone * grain;
        wood = mix(wood, vec3(0.16, 0.09, 0.05), seam);

        // Recessed heavy door frame border
        float frame = (wuv.x < 0.07 || wuv.x > 0.93 || wuv.y < 0.06) ? 1.0 : 0.0;
        wood = mix(wood, vec3(0.32, 0.20, 0.11) * grain, frame * 0.85);

        // Twin forged dark-iron horizontal fortress straps + gleaming rivets
        bool strap = (abs(wuv.y - 0.24) < 0.048 || abs(wuv.y - 0.76) < 0.048);
        if (strap) {
            float iron_s = 0.78 + 0.26 * sin((wuv.y * 55.0));
            wood = vec3(0.20, 0.22, 0.27) * iron_s;
            float rv_x = fract(wuv.x * 6.0) - 0.5;
            float rv_y = (wuv.y < 0.5 ? (wuv.y - 0.24) : (wuv.y - 0.76)) * 6.0;
            float rd = length(vec2(rv_x, rv_y));
            if (rd < 0.14) {
                wood = mix(vec3(0.62, 0.66, 0.74), vec3(0.12, 0.13, 0.16), smoothstep(0.03, 0.14, rd));
            }
        }
        // Forged iron door pull ring in center
        float ring_d = abs(length(wuv - vec2(0.5, 0.52)) - 0.068);
        if (ring_d < 0.015) {
            wood = vec3(0.56, 0.58, 0.64) * (0.8 + 0.3 * (0.52 - wuv.y) * 8.0);
        }
        return wood;
    }

    vec3 flat_wall(int tile) {
        if (tile == 1) return vec3(0.72, 0.28, 0.22);
        if (tile == 2) return vec3(0.29, 0.42, 0.68);
        if (tile == 3) return vec3(0.25, 0.54, 0.34);
        return vec3(0.68, 0.47, 0.25);
    }

    void main() {
        vec2 pos = u_pos.xy;
        vec2 dir = u_pos.zw;
        vec2 plane = u_cam.xy;
        float tan_half = u_cam.z;
        float now = u_cam.w;
        bool fix = u_opts.x > 0.5;
        bool textured = u_opts.y > 0.5;

        vec2 p = uv * vec2(160.0, 100.0);
        float across = uv.x * 2.0 - 1.0;
        vec2 ray = dir + plane * across;

        // Exact 2D grid DDA raycast
        ivec2 map_p = ivec2(floor(pos));
        vec2 delta = vec2(
            abs(ray.x) < 0.00001 ? 1e6 : abs(1.0 / ray.x),
            abs(ray.y) < 0.00001 ? 1e6 : abs(1.0 / ray.y)
        );
        ivec2 step_i;
        vec2 side_dist;
        if (ray.x < 0.0) {
            step_i.x = -1;
            side_dist.x = (pos.x - float(map_p.x)) * delta.x;
        } else {
            step_i.x = 1;
            side_dist.x = (float(map_p.x) + 1.0 - pos.x) * delta.x;
        }
        if (ray.y < 0.0) {
            step_i.y = -1;
            side_dist.y = (pos.y - float(map_p.y)) * delta.y;
        } else {
            step_i.y = 1;
            side_dist.y = (float(map_p.y) + 1.0 - pos.y) * delta.y;
        }

        int side = 0;
        int tile = 1;
        for (int i = 0; i < 40; i++) {
            if (side_dist.x < side_dist.y) {
                side_dist.x += delta.x;
                map_p.x += step_i.x;
                side = 0;
            } else {
                side_dist.y += delta.y;
                map_p.y += step_i.y;
                side = 1;
            }
            tile = map_cell(map_p.x, map_p.y);
            if (tile > 0) break;
        }

        float perp_dist = max(side == 0 ? (side_dist.x - delta.x) : (side_dist.y - delta.y), 0.04);
        // Fisheye comparison: raw Euclidean ray length vs cosine-corrected perpendicular depth!
        float dist_used = fix ? perp_dist : (perp_dist * length(ray));

        float focal = 80.0 / tan_half;
        float tall = focal / dist_used;
        float top = 50.0 - tall * 0.5;
        float bot = 50.0 + tall * 0.5;
        float torch = 0.96 + 0.04 * sin(now * 8.5) + 0.025 * sin(now * 19.0);
        vec3 fog_col = vec3(0.055, 0.060, 0.095);

        vec3 col;
        if (p.y < top) {
            // Castle ceiling
            float k = clamp(1.0 - p.y / 50.0, 0.0, 1.0);
            if (textured) {
                float row_d = max(50.0 - p.y, 0.5);
                float fz = (0.5 * focal) / row_d;
                vec2 wpos = pos + ray * fz;
                vec2 ctile = fract(wpos);
                float seam = (ctile.x < 0.045 || ctile.y < 0.045) ? 1.0 : 0.0;
                float cn = noise2(wpos * 10.0);
                vec3 ceil_c = vec3(0.16, 0.17, 0.24) * (0.86 + 0.24 * cn) * (1.0 - seam * 0.42);
                float c_fog = clamp(1.0 - exp(-fz * 0.20), 0.0, 0.88);
                col = mix(ceil_c * torch, fog_col, c_fog);
            } else {
                col = mix(vec3(0.07, 0.08, 0.14), vec3(0.18, 0.20, 0.30), k);
            }
        } else if (p.y > bot) {
            // Castle flagstone corridor floor
            float k = clamp((p.y - 50.0) / 50.0, 0.0, 1.0);
            if (textured) {
                float row_d = max(p.y - 50.0, 0.5);
                float fz = (0.5 * focal) / row_d;
                vec2 wpos = pos + ray * fz;
                vec2 ft = fract(wpos * 2.0);
                float fseam = (ft.x < 0.05 || ft.y < 0.05) ? 1.0 : 0.0;
                float ftone = 0.84 + 0.24 * hash12(floor(wpos * 2.0));
                float fn = noise2(wpos * 16.0);
                vec3 fl_c = vec3(0.28, 0.26, 0.25) * ftone * (0.88 + 0.22 * fn) * (1.0 - fseam * 0.45);
                // Warm corridor torch highlight near player
                fl_c += vec3(0.10, 0.06, 0.03) * exp(-fz * 0.35) * torch;
                float f_fog = clamp(1.0 - exp(-fz * 0.18), 0.0, 0.88);
                col = mix(fl_c * torch, fog_col, f_fog);
                // Contact AO along wall base
                float wall_ao = smoothstep(0.0, 2.2, (p.y - bot) * dist_used * 0.18);
                col *= 0.62 + 0.38 * wall_ao;
            } else {
                col = mix(vec3(0.14, 0.13, 0.14), vec3(0.32, 0.29, 0.27), k);
            }
        } else {
            // Wall strip hit!
            float along = side == 0 ? (pos.y + perp_dist * ray.y) : (pos.x + perp_dist * ray.x);
            float wu = fract(along);
            if ((side == 0 && ray.x > 0.0) || (side == 1 && ray.y < 0.0)) wu = 1.0 - wu;
            float wv = clamp((p.y - top) / max(tall, 0.001), 0.0, 1.0);

            vec3 albedo = textured ? sample_wall(tile, vec2(wu, wv), map_p) : flat_wall(tile);

            // Crisp Wolfenstein N/S vs E/W wall directional lighting + distance shading + floor/ceiling AO
            float side_lit = side == 1 ? 0.66 : 1.0;
            float dist_shade = clamp(1.22 - 0.072 * dist_used, 0.30, 1.0);
            float trim_ao = smoothstep(0.0, 0.045, wv) * smoothstep(1.0, 0.94, wv);
            float ao = 0.72 + 0.28 * trim_ao;

            vec3 warm_lit = mix(vec3(0.88, 0.90, 1.0), vec3(1.06, 0.96, 0.84), exp(-dist_used * 0.22));
            col = albedo * side_lit * dist_shade * ao * warm_lit * torch;

            float w_fog = clamp(1.0 - exp(-max(dist_used - 1.5, 0.0) * 0.11), 0.0, 0.72);
            col = mix(col, fog_col, w_fog);
        }

        // Subtle vignette framing the dungeon corridor
        vec2 vg = (uv - 0.5) * vec2(1.15, 1.05);
        col *= 1.0 - dot(vg, vg) * 0.32;
        col += (hash12(gl_FragCoord.xy) - 0.5) / 255.0;
        color = vec4(clamp(col, 0.0, 1.0), 1.0);
    }
    """);

struct Numbers {
    pos: float4,
    cam: float4,
    opts: float4,
}

var effect = gfx::Pipeline { 0 };
var map_tex = gfx::Texture { 0 };
var map_smp = gfx::Sampler { 0 };
var map_rgba: u8[1024] = [0; 1024];
var built = false;

struct Player { x: f64 = 7.5, y: f64 = 3.5, a: f64 = 1.5708, stop: i64 = 0 }
var me = Player {};

fn cell(x: i64, y: i64) -> i64 {
    if x < 0 || y < 0 || x >= SIZE || y >= SIZE { return 1; }
    let c = MAP[y][x] as i64;
    if c == 46 { return 0; }
    return c - 48;
}

fn upload_map() {
    for y in SIZE {
        for x in SIZE {
            let t = cell(x, y);
            let i = (y * SIZE + x) * 4;
            map_rgba[i] = (t * 50) as u8;
            map_rgba[i + 1] = 0;
            map_rgba[i + 2] = 0;
            map_rgba[i + 3] = 255;
        }
    }
    gfx::update_texture(map_tex, map_rgba[..]);
}

// Fast CPU ray cast used ONLY for the 44 live minimap FOV fan rays
fn cast_dist(ox: f64, oy: f64, dx: f64, dy: f64) -> f64 {
    var mx = floor(ox) as i64;
    var my = floor(oy) as i64;
    let step_x = if dx == 0.0 { 1000000.0 } else { abs(1.0 / dx) };
    let step_y = if dy == 0.0 { 1000000.0 } else { abs(1.0 / dy) };
    var dir_x = 1;
    var dir_y = 1;
    var next_x = (mx + 1 - ox) * step_x;
    var next_y = (my + 1 - oy) * step_y;
    if dx < 0.0 { dir_x = -1; next_x = (ox - mx) * step_x; }
    if dy < 0.0 { dir_y = -1; next_y = (oy - my) * step_y; }
    var side = 0;
    for i in 40 {
        if next_x < next_y { next_x += step_x; mx += dir_x; side = 0; }
        else { next_y += step_y; my += dir_y; side = 1; }
        if cell(mx, my) > 0 { break; }
    }
    return if side == 0 { next_x - step_x } else { next_y - step_y };
}

fn angle_gap(from: f64, to: f64) -> f64 { return atan2(sin(to - from), cos(to - from)); }

fn autopilot() -> Input {
    let n = ROUTE.len / 2;
    let tx = ROUTE[me.stop * 2];
    let ty = ROUTE[me.stop * 2 + 1];
    if hypot(tx - me.x, ty - me.y) < 0.35 { me.stop = (me.stop + 1) % n; }
    let gap = angle_gap(me.a, atan2(ty - me.y, tx - me.x));
    return Input { x: clamp(gap * 3.0, -1.0, 1.0), y: -clamp(1.4 - abs(gap) * 1.6, 0.0, 1.0) };
}

fn step(ctrl: Pad) {
    me.a += ctrl.x * TURN * STEP;
    let walk = -ctrl.y * SPEED * STEP;
    let nx = me.x + cos(me.a) * walk;
    let ny = me.y + sin(me.a) * walk;
    let ax = if walk > 0.0 { RADIUS } else { -RADIUS };
    if cell(floor(nx + cos(me.a) * ax) as i64, floor(me.y) as i64) == 0 { me.x = nx; }
    if cell(floor(me.x) as i64, floor(ny + sin(me.a) * ax) as i64) == 0 { me.y = ny; }
}

fn draw_minimap(dir_x: f64, dir_y: f64, plane_x: f64, plane_y: f64) {
    let c = 2.6;
    let ox = 160.0 - 3.5 - SIZE * c;
    let oy = 3.5;

    opacity(0.84);
    round_rect(ox - 1.5, oy - 1.5, SIZE * c + 3.0, SIZE * c + 3.0, 1.2, "#070914");
    opacity(1.0);

    for y in SIZE {
        for x in SIZE {
            let t = cell(x, y);
            if t > 0 {
                let col = if t == 1 { "#b4483a" } else if t == 2 { "#4869b0" } else if t == 3 { "#3d8552" } else { "#a8743c" };
                rect(ox + x * c, oy + y * c, c - 0.15, c - 0.15, col);
            }
        }
    }

    // Crisp live FOV ray fan showing exact wall hits
    opacity(0.62);
    let rays = 40;
    for r in rays {
        let across = 2.0 * (r as f64 + 0.5) / (rays as f64) - 1.0;
        let rx = dir_x + plane_x * across;
        let ry = dir_y + plane_y * across;
        let d = cast_dist(me.x, me.y, rx, ry);
        line_w(ox + me.x * c, oy + me.y * c, ox + (me.x + rx * d) * c, oy + (me.y + ry * d) * c, "#ffe47a", 0.35);
    }
    opacity(1.0);

    // Glowing player dot & heading arrow
    let px_m = ox + me.x * c;
    let py_m = oy + me.y * c;
    line_w(px_m, py_m, px_m + dir_x * 3.5, py_m + dir_y * 3.5, "#6ef2ff", 0.65);
    ell(px_m, py_m, 1.35, 1.35, WHITE);
    box(ox - 1.5, oy - 1.5, SIZE * c + 3.0, SIZE * c + 3.0, "#5e749e");
    label("MAP", ox + 0.5, oy + SIZE * c + 2.5, "#c8d4f0", 3.4);
}

export "raycast-walls" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        effect = screen_shader(RAYCAST_FS);
        map_tex = gfx::texture2d(SIZE, SIZE);
        map_smp = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
        upload_map();
        built = true;
    }

    let fix = toggle("fix");
    let textured = toggle("textures");
    let fov = number_control("fov", 66);
    let tan_half = tan(fov * PI / 360.0);

    let steps, reset = advance(time, dt, LOOP);
    if reset { me = Player {}; }
    for i in steps {
        step(tick(if playing() { Input {} } else { autopilot() }));
    }

    let dir_x = cos(me.a);
    let dir_y = sin(me.a);
    let plane_x = -dir_y * tan_half;
    let plane_y = dir_x * tan_half;

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, map_tex, map_smp);
    gfx::uniforms(gfx::FRAGMENT, 0, Numbers {
        float4 { me.x as f32, me.y as f32, dir_x as f32, dir_y as f32 },
        float4 { plane_x as f32, plane_y as f32, tan_half as f32, time as f32 },
        float4 { if fix { 1.0 } else { 0.0 }, if textured { 1.0 } else { 0.0 }, 0.0, 0.0 },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    draw_minimap(dir_x, dir_y, plane_x, plane_y);

    if fix {
        label("FISHEYE FIX ON", 156.0, 92.5, MINT, 3.8, 2.0);
    } else {
        label("FISHEYE: RAW RAY", 156.0, 92.5, PINK, 3.8, 2.0);
    }
}
