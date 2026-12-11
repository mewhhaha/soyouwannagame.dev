namespace retro_isometric_lesson;
import stage;
import std;
import math;
import gfx;

// Classic 1997 Fallout pre-rendered trimetric isometric art pipeline.
// 3D models are rendered from a locked asymmetric trimetric orthographic camera into
// 2D background & cutaway tiles, depth-sorted against a 6-frame pre-rendered character
// sprite on a trimetric hex grid, then snapped to a crisp pixel grid and dithered into
// a 256-color wasteland palette.

let LOOP = 18.0;
let STEP = 1.0 / 60.0;

// Exact Blender Trimetric Orthographic Projection Matrix (from fallout_meta.json)
let P0_U = 0.493951;
let P0_V = 0.644638;
let P0_Z = 24.051188;
let DX_U = 0.063204;
let DX_V = -0.033926;
let DX_Z = 0.521372;
let DY_U = -0.045921;
let DY_V = -0.046695;
let DY_Z = 0.717607;
let DZ_V = -0.110876;
let DET = DX_U * DY_V - DY_U * DX_V;

let FALLOUT_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;

    layout(set = 3, binding = 0) uniform Params {
        vec4 scn;     // time, retro_on, cutaway_on, grid_on
        vec4 actor;   // char_wx, char_wy, frame_idx, flip_x
        vec4 target;  // goal_wx, goal_wy, cut_blend, moving
    };

    layout(set = 2, binding = 0) uniform sampler2D closed_tex;
    layout(set = 2, binding = 1) uniform sampler2D open_tex;
    layout(set = 2, binding = 2) uniform sampler2D gbuf_tex;     // R=open_depth, G=closed_depth, B=cut_mask, A=open_height
    layout(set = 2, binding = 3) uniform sampler2D dweller_tex;  // 8x1 horizontal walk sheet

    const vec3 P0 = vec3(0.493951, 0.644638, 24.051188);
    const vec3 DX = vec3(0.063204, -0.033926, 0.521372);
    const vec3 DY = vec3(-0.045921, -0.046695, 0.717607);
    const vec3 DZ = vec3(0.0, -0.110876, -0.461748);
    const float DET = 0.063204 * (-0.046695) - (-0.045921) * (-0.033926);

    vec3 project_world(vec3 w) {
        return P0 + DX * w.x + DY * w.y + DZ * w.z;
    }

    vec2 screen_to_ground(vec2 p) {
        vec2 d = p - P0.xy;
        return vec2(
            ( DY.y * d.x - DY.x * d.y) / DET,
            (-DX.y * d.x + DX.x * d.y) / DET
        );
    }

    // 4x4 Bayer ordered dithering threshold in [0..1]
    float bayer4(vec2 px) {
        int x = int(mod(px.x, 4.0));
        int y = int(mod(px.y, 4.0));
        int idx = y * 4 + x;
        float m = 0.0;
        if (idx == 0) m = 0.0;   else if (idx == 1) m = 8.0;  else if (idx == 2) m = 2.0;  else if (idx == 3) m = 10.0;
        else if (idx == 4) m = 12.0; else if (idx == 5) m = 4.0;  else if (idx == 6) m = 14.0; else if (idx == 7) m = 6.0;
        else if (idx == 8) m = 3.0;  else if (idx == 9) m = 11.0; else if (idx == 10) m = 1.0; else if (idx == 11) m = 9.0;
        else if (idx == 12) m = 15.0; else if (idx == 13) m = 7.0; else if (idx == 14) m = 13.0; else m = 5.0;
        return (m + 0.5) / 16.0;
    }

    // Axial hex grid distance & cell ID in flat world (wx, wy)
    // Returns (hex_center_x, hex_center_y, edge_dist)
    vec3 hex_grid(vec2 p, float scale) {
        vec2 q = p * scale;
        vec2 r = vec2(1.0, 1.7320508);
        vec2 h = r * 0.5;
        vec2 a = mod(q, r) - h;
        vec2 b = mod(q - h, r) - h;
        vec2 gv = dot(a, a) < dot(b, b) ? a : b;
        vec2 id = q - gv;
        vec2 ag = abs(gv);
        float d = max(dot(ag, normalize(r)), ag.x);
        return vec3(id / scale, 0.5 - d);
    }

    // Classic 1997 Fallout 256-color wasteland palette quantization with subtle Bayer dithering
    vec3 quantize_fallout_256(vec3 col, vec2 px) {
        // Warm dusty 90s wasteland color grading (subtle sepia ochre shadows, crisp CRT greens)
        float b = bayer4(px) - 0.5;
        // 6x7x6 perceptual 256-color palette cube (252 indexed colors + reserved HUD)
        vec3 levels = vec3(7.0, 8.0, 6.0);
        vec3 dithered = clamp(col + b / (levels * 1.15), 0.0, 1.0);
        vec3 q = floor(dithered * levels + 0.5) / levels;
        // Preserve vivid Pip-Boy green phosphor highlights crisply
        float green_pop = clamp((col.g - max(col.r, col.b)) * 3.0, 0.0, 1.0);
        return mix(q, floor(col * 12.0 + 0.5) / 12.0, green_pop * 0.65);
    }

    void main() {
        float time = scn.x;
        bool retro_on = scn.y > 0.5;
        bool cutaway_on = scn.z > 0.5;
        bool grid_on = scn.w > 0.5;

        // 1. Snap sampling coordinates to authentic crisp 1997 480x300 pixel grid when Retro mode is ON!
        vec2 grid_res = retro_on ? vec2(480.0, 300.0) : vec2(960.0, 600.0);
        vec2 px = floor(uv * grid_res);
        vec2 suv = (px + 0.5) / grid_res;

        vec4 gb = textureLod(gbuf_tex, suv, 0.0);
        float d_open = gb.r;
        float d_closed = gb.g;
        float cut_mask = gb.b;
        float h_open = gb.a;

        // 2. Compute smooth Fallout roof & front-wall cutaway blend
        vec3 char_proj = project_world(vec3(actor.xy, 0.0));
        vec3 char_mid = project_world(vec3(actor.xy, 0.95));
        float char_depth = clamp((char_proj.z - 14.0) / 20.0, 0.0, 1.0);

        float open_amt = 0.0;
        if (cutaway_on) {
            // Full roof/front-wall cutaway when entering bunker + circular wall-peek window around character!
            float peel = target.z;
            float d_peek = length((suv - char_mid.xy) * vec2(1.6, 1.0));
            float peek_rad = smoothstep(0.145, 0.085, d_peek);
            // Only cut away pixels that actually belong to the roof / front cutaway wall!
            float local_cut = max(peel, peek_rad * 0.92);
            // Classic 1997 dithered cutaway transition edge when Retro is ON
            if (retro_on && local_cut > 0.02 && local_cut < 0.98) {
                open_amt = (local_cut > bayer4(px) * 0.85 + 0.08) ? 1.0 : 0.0;
            } else {
                open_amt = clamp(local_cut, 0.0, 1.0);
            }
        }

        vec3 col_closed = textureLod(closed_tex, suv, 0.0).rgb;
        vec3 col_open = textureLod(open_tex, suv, 0.0).rgb;

        // Subtle live phosphor-green pulse on the interior CRT terminal when visible!
        vec3 crt_proj = project_world(vec3(2.75, 2.24, 1.45));
        float d_crt = length((suv - crt_proj.xy) * vec2(1.6, 1.0));
        float crt_pulse = 0.88 + 0.12 * sin(time * 9.5) + 0.05 * sin(time * 27.0);
        col_open += vec3(0.05, 0.24, 0.08) * exp(-d_crt * d_crt * 110.0) * crt_pulse;

        // Blend closed exterior vs cutaway open interior seamlessly!
        float use_open = open_amt;
        vec3 scene_col = mix(col_closed, col_open, use_open);
        float scene_depth = mix(d_closed, d_open, clamp(use_open * cut_mask + (1.0 - cut_mask), 0.0, 1.0));

        // 3. Fallout Trimetric Hexagonal Movement Grid projected directly onto walkable ground!
        if (grid_on) {
            // Only draw hex grid on flat walkable ground & bunker floor (h_open < 0.045)
            // and never on top of the closed roof!
            float on_ground = smoothstep(0.055, 0.020, h_open) * (1.0 - cut_mask * (1.0 - use_open));
            if (on_ground > 0.05) {
                vec2 gw = screen_to_ground(suv);
                float hex_sc = 0.92;
                vec3 hx = hex_grid(gw, hex_sc);
                vec3 char_hx = hex_grid(actor.xy, hex_sc);
                vec3 goal_hx = hex_grid(target.xy, hex_sc);

                float edge = 1.0 - smoothstep(0.015, 0.060, hx.z);
                bool is_char_hex = length(hx.xy - char_hx.xy) < 0.25;
                bool is_goal_hex = length(hx.xy - goal_hx.xy) < 0.25;

                // Subtle olive wasteland hex wireframes across desert & interior floor
                vec3 hex_col = vec3(0.42, 0.72, 0.36);
                float alpha = edge * 0.28 * on_ground;
                if (is_char_hex) {
                    hex_col = vec3(0.32, 0.96, 0.45);
                    alpha = max(alpha, (edge * 0.72 + 0.14) * on_ground);
                } else if (is_goal_hex) {
                    float blink = 0.65 + 0.35 * sin(time * 7.0);
                    hex_col = vec3(0.95, 0.85, 0.25);
                    alpha = max(alpha, (edge * 0.85 + 0.18 * blink) * on_ground);
                }
                scene_col = mix(scene_col, hex_col, clamp(alpha, 0.0, 0.82));
            }
        }

        // 4. Ground Contact Shadow directly under the Vault Dweller's boots!
        vec2 sd = (suv - char_proj.xy) * vec2(1.6, 2.7);
        float sdist = length(sd);
        if (sdist < 0.075 && char_depth <= scene_depth + 0.020) {
            float sh = smoothstep(0.075, 0.015, sdist) * 0.52;
            scene_col *= (1.0 - sh);
        }

        // 5. Depth-Tested Pre-Rendered 6-Frame Vault Dweller Sprite!
        // Sprite height ~ 1.75m in world space -> exact Blender vertical height = 1.75 * 0.110876 = 0.194 UV!
        float spr_h = 0.215;
        float spr_w = spr_h * (600.0 / 960.0); // square 256x256 frame mapped to 960x600 aspect!
        vec2 box_min = vec2(char_proj.x - spr_w * 0.5, char_proj.y - spr_h * 0.94);
        vec2 rel = (suv - box_min) / vec2(spr_w, spr_h);

        if (rel.x >= 0.0 && rel.x <= 1.0 && rel.y >= 0.0 && rel.y <= 1.0) {
            float sx = actor.w > 0.5 ? (1.0 - rel.x) : rel.x;
            float fidx = floor(actor.z);
            vec2 sheet_uv = vec2((fidx + sx) / 8.0, rel.y);
            // Snap sprite sampling when retro is ON for razor-sharp 90s zero-AA sprite silhouettes!
            vec4 sp = textureLod(dweller_tex, sheet_uv, 0.0);
            float alpha_cut = retro_on ? step(0.45, sp.a) : smoothstep(0.15, 0.85, sp.a);
            if (alpha_cut > 0.01) {
                // Depth bias at torso center so boots stand cleanly on ground while walls/car occlude him!
                bool visible = char_depth <= scene_depth + 0.014;
                if (visible) {
                    // Subtle green interior CRT rim light when inside bunker!
                    vec3 sp_col = sp.rgb;
                    if (actor.x > 0.4 && actor.y > -0.4 && actor.y < 3.1) {
                        sp_col = mix(sp_col, sp_col * vec3(0.84, 1.04, 0.88) + vec3(0.02, 0.08, 0.03), 0.45);
                    }
                    scene_col = mix(scene_col, sp_col, alpha_cut);
                } else if (cutaway_on) {
                    // Classic subtle tactical green occlusion outline peek when standing behind car/barrier!
                    float edge_a = 0.0;
                    vec2 eps = vec2(1.0 / 8.0 / 64.0, 1.0 / 64.0);
                    edge_a += step(0.45, textureLod(dweller_tex, sheet_uv + vec2(eps.x, 0.0), 0.0).a);
                    edge_a += step(0.45, textureLod(dweller_tex, sheet_uv - vec2(eps.x, 0.0), 0.0).a);
                    edge_a += step(0.45, textureLod(dweller_tex, sheet_uv + vec2(0.0, eps.y), 0.0).a);
                    edge_a += step(0.45, textureLod(dweller_tex, sheet_uv - vec2(0.0, eps.y), 0.0).a);
                    if (edge_a < 3.5) {
                        scene_col = mix(scene_col, vec3(0.28, 0.92, 0.42), 0.65);
                    }
                }
            }
        }

        // 6. Authentic 1997 256-Color Wasteland Palette Quantization + Ordered Bayer Dithering!
        if (retro_on) {
            scene_col = quantize_fallout_256(scene_col, px);
        }

        // Subtle warm desert edge vignette framing the isometric viewport
        float vig = 1.0 - 0.18 * dot(uv - 0.5, uv - 0.5) * 2.2;
        color = vec4(clamp(scene_col * vig, 0.0, 1.0), 1.0);
    }
    """);

struct FalloutUniforms {
    scn: float4,
    actor: float4,
    target: float4,
}

var effect = gfx::Pipeline { 0 };
var closed_tex = gfx::Texture { 0 };
var open_tex = gfx::Texture { 0 };
var gbuf_tex = gfx::Texture { 0 };
var dweller_tex = gfx::Texture { 0 };
var smp_lin = gfx::Sampler { 0 };
var smp_near = gfx::Sampler { 0 };

var gpu_built = false;
var r_closed = false;
var r_open = false;
var r_gbuf = false;
var r_dweller = false;

// Vault Dweller world coordinates & autopilot state
var wx = -2.2;
var wy = -1.1;
var goal_x = -2.2;
var goal_y = -1.1;
var walk_phase = 0.0;
var flip_x = false;
var cut_blend = 0.0;
var is_moving = false;
var sim_tick: i64 = 0;
var user_goal_active = false;
var user_gx = -0.8;
var user_gy = 0.8;
var was_down = false;

fn lerp(a: f64, b: f64, u: f64) -> f64 { return a + (b - a) * u; }

fn screen_to_ground(sx: f64, sy: f64) -> f64, f64 {
    let du = sx / 160.0 - P0_U;
    let dv = sy / 100.0 - P0_V;
    return (DY_V * du - DY_U * dv) / DET, (-DX_V * du + DX_U * dv) / DET;
}

// 18-second choreographed patrol:
// Road near rusted car -> walk behind concrete barricade (occluded!) -> approach Vault doorway
// -> walk INSIDE bunker (peeling corrugated roof cutaway!) -> inspect glowing CRT terminal -> exit!
fn autopilot_waypoint(t: f64) -> f64, f64 {
    if t < 2.2 {
        return -2.2, -1.1;
    } else if t < 5.0 {
        return 1.35, -1.85; // passes right behind the concrete road barricade (depth occlusion!)
    } else if t < 7.5 {
        return -0.65, 0.85; // lines up right outside the blue-yellow Vault doorway
    } else if t < 11.8 {
        return 2.15, 1.50;  // steps cleanly inside bunker right in front of glowing green CRT terminal!
    } else if t < 14.2 {
        return -0.65, 0.85; // exits through doorway back into desert sunlight
    } else {
        return -2.2, -1.1;  // patrols back along cracked highway beside rusted car wreck
    }
}

fn step_sim(t: f64, cutaway_on: bool) {
    if !user_goal_active {
        let tx, ty = autopilot_waypoint(t);
        goal_x = tx;
        goal_y = ty;
    } else {
        goal_x = user_gx;
        goal_y = user_gy;
    }

    let dx = goal_x - wx;
    let dy = goal_y - wy;
    let dist = hypot(dx, dy);

    if dist > 0.08 {
        is_moving = true;
        let spd = 2.05;
        let step_d = min(dist, spd * STEP);
        wx += (dx / dist) * step_d;
        wy += (dy / dist) * step_d;
        // Project velocity onto screen X to pick sprite facing cleanly!
        let screen_vx = DX_U * (dx / dist) + DY_U * (dy / dist);
        if abs(screen_vx) > 0.008 { flip_x = screen_vx < 0.0; }
        walk_phase += step_d * 5.2;
    } else {
        is_moving = false;
    }

    // Trigger Fallout bunker roof & front-wall cutaway whenever inside or right behind doorway!
    let inside_bunker = wx > -0.15 && wx < 4.5 && wy > -0.75 && wy < 3.3;
    let want_cut = if cutaway_on && inside_bunker { 1.0 } else { 0.0 };
    cut_blend += (want_cut - cut_blend) * 0.14;

    sim_tick += 1;
}

// Compact classic Fallout Pip-Boy green CRT telemetry bar tucked cleanly in top-left open sand!
fn draw_pipboy_hud(retro_on: bool, cutaway_on: bool, grid_on: bool) {
    let bx = 4.0;
    let by = 4.5;
    let bw = 59.0;
    let bh = 14.5;

    round_rect(bx, by, bw, bh, 1.8, "rgba(14,18,13,0.86)");
    box(bx, by, bw, bh, "#4c5c42");
    box(bx + 0.7, by + 0.7, bw - 1.4, bh - 1.4, "#24341e");

    // Top row: Active retro pipeline status
    if retro_on {
        label("256-COLOR  480x300", bx + 3.2, by + 2.3, "#54ff74", 2.8);
    } else {
        label("24-BIT HI-RES SRC", bx + 3.2, by + 2.3, "#ffd470", 2.8);
    }

    // Bottom row: Cutaway & Trimetric Hex AP indicator
    let inside = cut_blend > 0.35;
    if !cutaway_on {
        label("ROOF: OPAQUE", bx + 3.2, by + 8.3, "#ff9070", 2.7);
    } else if inside {
        label("ROOF: CUTAWAY", bx + 3.2, by + 8.3, "#7aff98", 2.7);
    } else {
        label("EXTERIOR HEX", bx + 3.2, by + 8.3, "#a8cfa0", 2.7);
    }

    let ap = max(1.0, ceil(hypot(goal_x - wx, goal_y - wy) * 1.4));
    label("AP", bx + 44.5, by + 8.3, "#78b874", 2.7);
    label_number(ap, 0.0, bx + 55.8, by + 8.3, "#54ff74", 2.9, 2.0);
}

export "retro-isometric" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }

    let retro_on = toggle("retro");
    let cutaway_on = toggle("cutaway");
    let grid_on = toggle("grid");

    if !gpu_built {
        effect = screen_shader(FALLOUT_FS);
        closed_tex = gfx::texture2d(960, 600);
        open_tex = gfx::texture2d(960, 600);
        gbuf_tex = gfx::texture2d(960, 600);
        dweller_tex = gfx::texture2d(2048, 256);
        smp_lin = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        smp_near = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
        gpu_built = true;
    }

    if !r_closed { r_closed = gpu_upload_art(closed_tex.id, "bg/fallout-closed.webp"); }
    if !r_open { r_open = gpu_upload_art(open_tex.id, "bg/fallout-open.webp"); }
    if !r_gbuf { r_gbuf = gpu_upload_art(gbuf_tex.id, "blender/fallout-gbuf.png"); }
    if !r_dweller { r_dweller = gpu_upload_art(dweller_tex.id, "sprites/fallout-dweller-walk-sheet.webp"); }

    let target = time % LOOP;
    if target < sim_tick * STEP - 0.08 {
        sim_tick = 0;
        wx = -2.2;
        wy = -1.1;
        walk_phase = 0.0;
        cut_blend = 0.0;
        user_goal_active = false;
    }

    // Live interactive clicking/hovering on the trimetric ground hex grid!
    let down = pointer_down() || pad_jump();
    if hover {
        let gx, gy = screen_to_ground(px, py);
        let cgx = clamp(gx, -3.5, 3.6);
        let cgy = clamp(gy, -2.2, 2.6);
        if down {
            user_goal_active = true;
            user_gx = cgx;
            user_gy = cgy;
        }
        // Always preview hovered hex as target when hovering without clicking
        if !user_goal_active {
            goal_x = cgx;
            goal_y = cgy;
        }
    } else {
        user_goal_active = false;
    }
    was_down = down;

    let behind = floor((target - sim_tick * STEP) / STEP) as i64;
    let cap = if dt == 0.0 { 1200 } else { 5 };
    for n in min(max(behind, 0), cap) {
        step_sim(sim_tick * STEP, cutaway_on);
    }

    // Keep hovered hex indicator responsive even when paused
    var show_gx = goal_x;
    var show_gy = goal_y;
    if hover && !user_goal_active {
        let gx, gy = screen_to_ground(px, py);
        show_gx = clamp(gx, -3.5, 3.6);
        show_gy = clamp(gy, -2.2, 2.6);
    }

    let active_smp = if retro_on { smp_near } else { smp_lin };
    let frame_idx = if is_moving { floor(walk_phase) % 8.0 } else { 0.0 };

    gfx::begin_screen(float4 { 0.08, 0.07, 0.05, 1.0 });
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, closed_tex, active_smp);
    gfx::bind_texture(gfx::FRAGMENT, 1, open_tex, active_smp);
    gfx::bind_texture(gfx::FRAGMENT, 2, gbuf_tex, smp_near);
    gfx::bind_texture(gfx::FRAGMENT, 3, dweller_tex, active_smp);
    gfx::uniforms(gfx::FRAGMENT, 0, FalloutUniforms {
        float4 {
            time as f32,
            if retro_on { 1.0 } else { 0.0 },
            if cutaway_on { 1.0 } else { 0.0 },
            if grid_on { 1.0 } else { 0.0 },
        },
        float4 {
            wx as f32,
            wy as f32,
            frame_idx as f32,
            if flip_x { 1.0 } else { 0.0 },
        },
        float4 {
            show_gx as f32,
            show_gy as f32,
            cut_blend as f32,
            if is_moving { 1.0 } else { 0.0 },
        },
    });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    draw_pipboy_hud(retro_on, cutaway_on, grid_on);
}
