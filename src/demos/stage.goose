import std;
import math;
import vec;
import gfx;

// Browser drawing primitives use a 160 × 100 logical canvas.
let W = 160.0;
let H = 100.0;
let GY = 78.0;
let MY = 44.0;
let BG = "#0a0a0a";
let BG2 = "#171717";
let LINE = "#333333";
let INK = "#0e0f26";
let WHITE = "#f3f4ff";
let MAG = "#ff2bd6";
let SUN = "#ffd447";
let MOSS = "#3ed598";
let SKY = "#6fa8ff";
let RED = "#ff5d6c";
let DIRT = "#9a6348";
let DIRT2 = "#7c4c3a";
let STONE = "#8d93b8";
let STONE2 = "#6d7299";
let LEAF = "#2aa877";
let WATER = "#3f7fe0";
let SKY_BG = "#5d6fd6";
let MINT = "#8ae2cf";
let PINK = "#ff769d";
let GOLD = "#ffda83";

extern fn artwork(name: const u8[:], x: f64 = 0, y: f64 = 0, w: f64 = 160, h: f64 = 100);
extern fn art_ready(name: const u8[:]) -> bool;
extern fn draw_image(name: const u8[:], x: f64 = 0, y: f64 = 0, w: f64 = 160, h: f64 = 100);
extern fn draw_frame(name: const u8[:], col: f64, row: f64, cols: f64, rows: f64, x: f64, y: f64, w: f64, h: f64, flip: bool = false, angle: f64 = 0.0);
extern fn draw_prop(name: const u8[:], x: f64, y: f64, w: f64, h: f64);
extern fn read_art(name: const u8[:], dest: u8[:]);
extern fn rect(x: f64, y: f64, w: f64, h: f64, color: const u8[:]);
extern fn round_rect(x: f64, y: f64, w: f64, h: f64, r: f64, color: const u8[:]);
extern fn grad_rect(x: f64, y: f64, w: f64, h: f64, c0: const u8[:], c1: const u8[:], horiz: bool = false);
extern fn radial_glow(x: f64, y: f64, r: f64, c0: const u8[:], c1: const u8[:]);
extern fn box(x: f64, y: f64, w: f64, h: f64, color: const u8[:]);
extern fn ell(x: f64, y: f64, rx: f64, ry: f64, color: const u8[:]);
extern fn line(x: f64, y: f64, ex: f64, ey: f64, color: const u8[:], dash: f64 = 0.0, gap: f64 = 0.0);
extern fn line_w(x: f64, y: f64, ex: f64, ey: f64, color: const u8[:], width: f64, dash: f64 = 0.0, gap: f64 = 0.0);
extern fn ring(x: f64, y: f64, radius: f64, color: const u8[:], dash: f64 = 0.0, gap: f64 = 0.0);
extern fn ring_w(x: f64, y: f64, radius: f64, color: const u8[:], width: f64, dash: f64 = 0.0, gap: f64 = 0.0);
extern fn arc_stroke(x: f64, y: f64, radius: f64, a0: f64, a1: f64, color: const u8[:], width: f64);
extern fn arc_fill(x: f64, y: f64, radius: f64, a0: f64, a1: f64, color: const u8[:]);
extern fn tri(ax: f64, ay: f64, bx: f64, by: f64, cx: f64, cy: f64, color: const u8[:]);
extern fn cross(x: f64, y: f64, color: const u8[:], radius: f64);
extern fn quad(ax: f64, ay: f64, bx: f64, by: f64, cx: f64, cy: f64, dx: f64, dy: f64, color: const u8[:]);
extern fn save();
extern fn restore();
extern fn scale(x: f64, y: f64);
extern fn translate(x: f64, y: f64);
extern fn rotate(angle: f64);
extern fn matrix(a: f64, b: f64, c: f64, d: f64, x: f64, y: f64);
extern fn opacity(value: f64);
extern fn smooth(enabled: bool);
extern fn additive(enabled: bool);
extern fn clip_out_quad(ax: f64, ay: f64, bx: f64, by: f64, cx: f64, cy: f64, dx: f64, dy: f64);
extern fn clip_sector(x: f64, y: f64, angle: f64, width: f64, radius: f64);
extern fn checker(x: f64, y: f64, w: f64, h: f64, size: f64);
extern fn ground(y: f64 = 78.0);
extern fn tree(x: f64, y: f64, size: f64);
extern fn ledge(x: f64, y: f64, w: f64, h: f64, material: const u8[:] = "");
extern fn signal_jump(active: bool);
extern fn tiles(w: f64 = 160.0, h: f64 = 100.0);
extern fn cabinet(x: f64, y: f64, w: f64, h: f64);
extern fn courier_boot(lift: f64);
extern fn courier_leg(hip_y: f64, heel_x: f64, heel_y: f64, lift: f64);
extern fn courier_torso();
extern fn key(x: f64, y: f64, lit: bool);
extern fn beam(x: f64, y: f64, angle: f64, width: f64, reach: f64);
extern fn tile_image(kind: f64, x: f64, y: f64, size: f64);
extern fn grid(alpha: f64);
extern fn draw_map(count: f64, highlight: f64);
extern fn sprite(frame: f64, x: f64, y: f64, sx: f64, sy: f64, palette: const u8[:], costume: const u8[:], angle: f64, ox: f64, oy: f64, flip: bool);
extern fn world(y: f64, left: f64, right: f64);
extern fn lit_scene();
extern fn darkness(amount: f64, x: f64, y: f64, radius: f64);
extern fn lit_floor(x: f64, y: f64);
extern fn lamp(x: f64, y: f64);
extern fn draw_block(x: f64, y: f64, w: f64, h: f64);
extern fn cast_shadow(x: f64, y: f64, w: f64, h: f64, lx: f64, ly: f64, col: const u8[:]);
extern fn view_start(cam: f64, y: f64);
extern fn dash_box(x: f64, y: f64, w: f64, h: f64, color: const u8[:], dash: f64 = 3.0);
// Words and numbers on the stage. (x, y) is the top of the text; size is the letter height in
// stage units. align: 0 starts at x, 1 is centred on x, 2 ends at x.
extern fn label(text: const u8[:], x: f64, y: f64, color: const u8[:], size: f64 = 5.0, align: f64 = 0.0);
extern fn subtitle(text: const u8[:]);
extern fn label_number(value: f64, decimals: f64, x: f64, y: f64, color: const u8[:], size: f64 = 5.0, align: f64 = 0.0);
extern fn number_control(name: const u8[:], fallback: f64) -> f64;
extern fn toggle(name: const u8[:]) -> bool;
// Keyboard on playable lessons: arrows/WASD, Space/Z/C to jump, X/Shift for the action button.
extern fn pad_x() -> f64;
extern fn pad_y() -> f64;
extern fn pad_jump() -> bool;
extern fn pad_action() -> bool;
extern fn pad_live() -> bool;
extern fn pointer_down() -> bool;
// Stage coordinates of a new primary press, or -1 on frames without one.
extern fn press_x() -> f64;
extern fn press_y() -> f64;
extern fn random_unit() -> f64;
extern fn cell_count() -> i32;
extern fn cell_x(index: f64) -> i32;
extern fn cell_y(index: f64) -> i32;
extern fn cell_kind(index: f64) -> i32;
extern fn tile_at(x: f64, y: f64) -> i32;
extern fn swatch(palette: const u8[:], index: f64, x: f64, y: f64);
extern fn glow(x: f64, y: f64, radius: f64, r: f64, g: f64, b: f64);
extern fn buffer_start(w: f64, h: f64, factor: f64);
extern fn buffer_end();
extern fn buffer_draw(x: f64, y: f64, w: f64, h: f64);
// Copy the offscreen buffer's RGBA pixels (row by row, 4 bytes each) into dest, so a lesson can
// run its own per-pixel shader over anything it drew, sprites included. Show the result with pixel_buffer.
extern fn read_buffer(dest: u8[:]);
extern fn pixel_buffer(ptr: const u8[:], w: i32, h: i32);

// ---- drawing with the GPU ----
// A lesson can hand the whole picture to a fragment shader: a small program the graphics
// card runs once for every pixel, all at the same time. The card draws into a hidden canvas
// at 960 × 600 by default, and gpu_present copies that onto the stage.
extern fn gpu_present();
extern fn gpu_upload_art(tex_id: u32, name: const u8[:]) -> bool;
extern fn gpu_upload_buffer(tex_id: u32);
// Indexed geometry is loaded on demand, alongside the other lesson art.
extern fn mesh_size(name: const u8[:]) -> i64;
extern fn read_mesh(name: const u8[:], dest: u8[:]);

// One triangle big enough to cover the screen. uv runs from (0, 0) at the top left to (1, 1).
let SCREEN_VS = embed_shader("vert", """
    #version 450
    layout(location = 0) out vec2 uv;
    void main() {
        vec2 p = vec2((gl_VertexIndex << 1) & 2, gl_VertexIndex & 2);
        uv = vec2(p.x, 1.0 - p.y);
        gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
    }
    """);

var gpu_opened = false;
// Report a GPU problem, such as a shader that does not compile, in the browser's console.
extern fn gpu_log(text: const u8[:]);
fn gpu_complain() {
    let problem = gfx::error();
    gpu_log(problem[..]);
}

var gpu_tried = false;
fn gpu_ready(width: i32 = 960, height: i32 = 600) -> bool {
    if !gpu_tried {
        gpu_tried = true;
        gpu_opened = gfx::open("lesson", width, height);
        if !gpu_opened { gpu_complain(); }
    }
    return gpu_opened;
}

// Build a full-screen effect from a fragment shader.
fn screen_shader(fs: const u8[:]) -> gfx::Pipeline {
    let effect = gfx::pipeline(SCREEN_VS, fs);
    if effect.id == 0 { gpu_complain(); }
    return effect;
}

// Run it over every pixel with these numbers, then show the result on the stage.
fn fill_screen<T>(effect: gfx::Pipeline, numbers: T) {
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(effect);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}

// Shapes a shader draws with rays have jagged edges: each pixel is all inside or all outside.
// This pass looks for a jump in brightness and blends along it (the idea behind FXAA).
let SMOOTH_EDGES = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D picture;
    float bright(vec2 at) { return dot(texture(picture, at).rgb, vec3(0.30, 0.59, 0.11)); }
    void main() {
        vec2 px = 1.0 / vec2(textureSize(picture, 0));
        vec3 here = texture(picture, uv).rgb;
        float m = dot(here, vec3(0.30, 0.59, 0.11));
        float a = bright(uv + px * vec2(-0.5, -0.5)), b = bright(uv + px * vec2(0.5, -0.5));
        float c = bright(uv + px * vec2(-0.5, 0.5)), d = bright(uv + px * vec2(0.5, 0.5));
        float low = min(m, min(min(a, b), min(c, d))), high = max(m, max(max(a, b), max(c, d)));
        if (high - low < max(0.035, high * 0.09)) { color = vec4(here, 1.0); return; }
        // Turn the brightness slope by a quarter to get the direction the edge runs in.
        vec2 along = vec2((c + d) - (a + b), (a + c) - (b + d));
        along *= 1.0 / (min(abs(along.x), abs(along.y)) + max((a + b + c + d) * 0.03, 0.008));
        along = clamp(along, -6.0, 6.0) * px;
        vec3 close = 0.5 * (texture(picture, uv - along / 6.0).rgb + texture(picture, uv + along / 6.0).rgb);
        vec3 wide = 0.5 * close + 0.25 * (texture(picture, uv - along * 0.5).rgb + texture(picture, uv + along * 0.5).rgb);
        float w = dot(wide, vec3(0.30, 0.59, 0.11));
        color = vec4(w < low || w > high ? close : wide, 1.0);
    }
    """);

struct Smoother { effect: gfx::Pipeline, picture: gfx::Texture, linear: gfx::Sampler }
var smoother = Smoother { gfx::Pipeline { 0 }, gfx::Texture { 0 }, gfx::Sampler { 0 } };

// Everything drawn between these two calls has its edges smoothed before it is shown.
fn smooth_begin() {
    if smoother.effect.id == 0 {
        smoother.effect = screen_shader(SMOOTH_EDGES);
        smoother.picture = gfx::texture2d(960, 600, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        smoother.linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
    }
    var pass = gfx::PassDesc { .. };
    pass.color[0] = smoother.picture;
    gfx::begin_pass(pass);
}
fn smooth_end() {
    gfx::end_pass();
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(smoother.effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, smoother.picture, smoother.linear);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
// Like fill_screen, with smooth edges.
fn fill_screen_smooth<T>(effect: gfx::Pipeline, numbers: T) {
    smooth_begin();
    gfx::bind(effect);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    smooth_end();
}
// ---- keeping what stands still ----
// Finding what each ray hits is slow, and a scene that stands still gives the same answer every
// frame. A lesson can store it in two pictures and only add the moving light on top each time.
// They are one line taller than the screen, so that the player keeps them at this exact size: the
// numbers packed in them would break if the pictures were stretched.
struct Kept { places: gfx::Texture, lights: gfx::Texture, exact: gfx::Sampler }
var kept = Kept { gfx::Texture { 0 }, gfx::Texture { 0 }, gfx::Sampler { 0 } };

// Run the shader into the first picture (0) or the second (1). It can read the other one.
fn keep_pass<T>(effect: gfx::Pipeline, which: i64, numbers: T, slots: i64 = 2) {
    if kept.exact.id == 0 {
        kept.places = gfx::texture2d(960, 601, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        kept.lights = gfx::texture2d(960, 601, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        kept.exact = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
    }
    let other = if which == 0 { kept.lights } else { kept.places };
    var pass = gfx::PassDesc { .. };
    pass.color[0] = if which == 0 { kept.places } else { kept.lights };
    gfx::begin_pass(pass);
    gfx::bind(effect);
    // Every slot the shader has must hold something, even the ones this pass does not read.
    for slot in slots { gfx::bind_texture(gfx::FRAGMENT, slot as i32, other, kept.exact); }
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    gfx::end_pass();
}
// Draw the finished frame from both, with smooth edges.
fn keep_finish<T>(effect: gfx::Pipeline, numbers: T) {
    smooth_begin();
    gfx::bind(effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, kept.places, kept.exact);
    gfx::bind_texture(gfx::FRAGMENT, 1, kept.lights, kept.exact);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::draw(3);
    smooth_end();
}
extern fn panel_slice(sx: f64, sy: f64, sw: f64, sh: f64, x: f64, y: f64, w: f64, h: f64);
extern fn mix_square(x: f64, y: f64, size: f64, angle: f64, fraction: f64);
struct CourierLeg { hip_y: f64, heel_x: f64, heel_y: f64, lift: f64, toe: f64 }

// Distance is measured along the travel axis in unscaled sprite units. On the
// support portion of a stride the heel retreats exactly as far as the body moves.
fn courier(x: f64, y: f64, travel: f64, aim: f64, distance: f64 = -1.0, stance: f64 = 0.0, step_length: f64 = 7.5) {
    let sideways = abs(sin(stance));
    save();
    translate(x, y);
    rotate(travel + stance);
    let cycle = distance / (2 * step_length) + 0.04;
    let weight = if distance >= 0 { -sin(2 * PI * cycle) } else { 0.0 };
    var legs = [CourierLeg { 0.0, 0.0, 0.0, 0.0, 0.0 }; 2];
    for i in 2 {
        let side = if i == 0 { -1.0 } else { 1.0 };
        var reach = 0.0;
        var lift = 0.0;
        if distance >= 0 {
            let phase = (cycle + 0.5 * i) % 1.0;
            let swing = clamp((phase - 0.58) / 0.42, 0.0, 1.0);
            let transfer = swing * swing * (3.0 - 2.0 * swing);
            reach = step_length * (0.58 - 2 * phase + 2 * transfer);
            lift = sin(PI * swing) * sin(PI * swing);
        }
        let heel_x = -2.6 + side * 0.85 * sideways + cos(stance) * reach + 0.85 * lift;
        let heel_y = side * (2.15 + 0.8 * sideways) - sin(stance) * reach;
        legs[i] = CourierLeg { side * 1.65 + 0.72 * weight, heel_x, heel_y, lift, side * (0.12 + 0.10 * lift) };
    }
    paint_courier(legs, weight, aim - travel - stance);
    restore();
}

fn paint_courier(legs: CourierLeg[2], weight: f64, twist: f64) {
    for leg in legs {
        save();
        translate(leg.heel_x, leg.heel_y);
        rotate(leg.toe);
        courier_boot(leg.lift);
        restore();
    }
    // Both boots sit below both trouser legs, even when the feet cross.
    for leg in legs {
        courier_leg(leg.hip_y, leg.heel_x, leg.heel_y, leg.lift);
    }
    translate(0.35, 0.85 * weight);
    rotate(twist);
    courier_torso();
}

// Steering uses world-space heel contacts. Only the swinging foot can change
// position or toe angle, including when the courier turns on the spot.
struct Heel { x: f64 = 0, y: f64 = 0, yaw: f64 = 0 }
struct CourierTurn {
    time: f64 = -1, x: f64 = 0, y: f64 = 0, hips: f64 = 0, facing: f64 = 0, last_aim: f64 = 0, locked: bool = false,
    feet: Heel[2] = [Heel {}; 2], takeoff: Heel = Heel {},
    swing: i64 = -1, progress: f64 = 0, lift: f64 = 0,
}

fn angle_delta(from: f64, to: f64) -> f64 {
    return atan2(sin(to - from), cos(to - from));
}

fn rest_heel(x: f64, y: f64, hips: f64, sideways: f64, side: f64) -> Heel {
    let back = -2.6 + side * 0.85 * sideways;
    let width = side * (2.15 + 0.8 * sideways);
    return Heel { x + back * cos(hips) - width * sin(hips),
                  y + back * sin(hips) + width * cos(hips), hips + side * 0.12 };
}

// Allow a small aim adjustment at the waist. For a larger turn, the hips
// take the shortest arc, with a slight bias toward the walking stance.
fn steer_courier(r: CourierTurn&, time: f64, x: f64, y: f64, travel: f64, stance: f64,
                 aim: f64, size: f64 = 1.0, locked: bool = false) -> f64 {
    let cx = x / size;
    let cy = y / size;
    let dt = time - r.time;
    let target = if locked { aim } else { aim + 0.34 * sin(stance - aim) };
    let error = angle_delta(r.hips, target);
    let slack = if locked { 0.0 } else { 0.22 };
    let excess = error - clamp(error, -slack, slack);
    let edit = dt == 0 && (abs(angle_delta(r.last_aim, aim)) > 0.000001 || locked != r.locked);
    // Seeking or teleporting starts a fresh stance. Small paused pointer edits
    // can still pivot one foot at a time, using the arc moved by the pointer.
    let snap = r.time < 0 || dt < 0 || dt > 0.1 || hypot(cx - r.x, cy - r.y) > 6.0 || (edit && abs(error) > PI / 3);
    let step_dt = if edit { abs(excess) / 4.5 } else { dt };
    let old_hips = r.hips;
    if snap {
        r.hips = target;
    } else if edit {
        r.hips += excess;
    } else {
        r.hips += clamp(excess * (1 - exp(-12 * dt)), -4.5 * dt, 4.5 * dt);
    }
    r.facing = if locked { r.hips } else { r.hips + clamp(angle_delta(r.hips, aim), -PI / 3, PI / 3) };
    let sideways = abs(sin(r.hips - travel));
    let rest = [rest_heel(cx, cy, r.hips, sideways, -1), rest_heel(cx, cy, r.hips, sideways, 1)];
    if snap {
        r.feet = rest;
        r.swing = -1;
        r.lift = 0;
    } else if step_dt > 0 {
        let vx = (cx - r.x) / step_dt;
        let vy = (cy - r.y) / step_dt;
        let turn_rate = angle_delta(old_hips, r.hips) / step_dt;
        let duration = clamp(0.20 - 0.0025 * hypot(vx, vy) - 0.009 * abs(turn_rate), 0.12, 0.20);
        if r.swing < 0 {
            var farthest = 1.75;
            for i in 2 {
                let foot = r.feet[i];
                let error = hypot(rest[i].x - foot.x, rest[i].y - foot.y) + abs(angle_delta(foot.yaw, rest[i].yaw));
                if error > farthest {
                    farthest = error;
                    r.swing = i;
                }
            }
            if r.swing >= 0 {
                r.takeoff = r.feet[r.swing];
                r.progress = 0;
            }
        }
        if r.swing >= 0 {
            let i = r.swing;
            let side = if i == 0 { -1.0 } else { 1.0 };
            let lead = duration * 0.55;
            let landing = rest_heel(cx + vx * lead, cy + vy * lead, r.hips + turn_rate * lead, sideways, side);
            r.progress = min(1.0, r.progress + step_dt / duration);
            let u = r.progress * r.progress * (3 - 2 * r.progress);
            r.lift = sin(PI * r.progress);
            r.feet[i] = Heel { mix_value(r.takeoff.x, landing.x, u), mix_value(r.takeoff.y, landing.y, u),
                               r.takeoff.yaw + angle_delta(r.takeoff.yaw, landing.yaw) * u };
            if r.progress >= 1 { r.swing = -1; r.lift = 0; }
        }
    }
    r.last_aim = aim;
    r.locked = locked;
    r.x = cx;
    r.y = cy;
    r.time = time;
    return r.facing;
}

fn draw_steering_courier(r: CourierTurn&, size: f64 = 1.0) {
    let weight = if r.swing == 0 { r.lift } else { -r.lift };
    var legs = [CourierLeg { 0.0, 0.0, 0.0, 0.0, 0.0 }; 2];
    for i in 2 {
        let side = if i == 0 { -1.0 } else { 1.0 };
        let heel = r.feet[i];
        let dx = heel.x - r.x;
        let dy = heel.y - r.y;
        legs[i] = CourierLeg { side * 1.65 + 0.72 * weight, dx * cos(r.hips) + dy * sin(r.hips),
            -dx * sin(r.hips) + dy * cos(r.hips), if i == r.swing { r.lift } else { 0.0 }, heel.yaw - r.hips };
    }
    save();
    scale(size, size);
    translate(r.x, r.y);
    rotate(r.hips);
    paint_courier(legs, weight, r.facing - r.hips);
    restore();
}

fn actor(x: f64, feet: f64, frame: f64 = 0.0, size: f64 = 2.0,
         pal: const u8[:] = "base", costume: const u8[:] = "plain", flip: bool = false) {
    let origin = if flip { 6.0 } else { -6.0 };
    sprite(frame, x + origin * size, feet - 12.0 * size, size, size, pal, costume, 0, 0, 0, flip);
}
fn image(frame: f64, x: f64, y: f64, size: f64, pal: const u8[:] = "base", costume: const u8[:] = "plain") {
    sprite(frame, x, y, size, size, pal, costume, 0, 0, 0, false);
}
fn rise(t: f64, speed: f64, gravity: f64) -> f64 { speed * t - gravity * t * t / 2.0 }
fn mix_value(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }
// A looping GIF split into 16 exposures. Offset layers drift at different depths.
fn flurries(t: f64) {
    opacity(0.52);
    for j in 3 {
        for i in 4 {
            draw_frame("motion/flurry.webp", floor(t/0.13+i*3+j*5)%16, 0, 16, 1, i*40, j*40, 40, 40);
        }
    }
    opacity(0.47);
    for i in 3 {
        draw_frame("motion/flurry.webp", floor(t/0.13+i*7)%16, 0, 16, 1, i*60, 2, 60, 60);
    }
    opacity(1);
}

// Eight half-frames sample the run cycle. Action cells share its hip and foot anchors.
let STAND = 4.0;
let ASCEND = 5.0;
let TUCK = 6.0;
let DESCEND = 7.0;
let BRACE = 8.0;
let DASH = 9.0;
let REACH = 10.0;
let LAND = 11.0;
fn air_pose(upward_speed: f64) -> f64 {
    if upward_speed > 18 { ASCEND } else if upward_speed < -18 { DESCEND } else { TUCK }
}
fn walk(t: f64) -> f64 { (((t * 16.0) as i64 % 8) as f64) / 2.0 }
fn pingpong(t: f64) -> f64 { let p = t % 2.0; if p < 1.0 { p } else { 2.0 - p } }
fn ease_in_out(t: f64) -> f64 {
    if t < 0.5 {
        return 2.0 * t * t;
    }
    let tail = 2.0 - 2.0 * t;
    return 1.0 - tail * tail / 2.0;
}

// Orthographic view of two spheres. Their front surfaces satisfy x² + y² + z² = r².
struct Surface {
    nx: f64, ny: f64, nz: f64, radius: f64,
}
fn sphere_surface(x: i64, y: i64) -> Surface {
    let small = x >= 99;
    let radius = if small { 17.0 } else { 31.0 };
    let cx = if small { 120 } else { 63 };
    let nx = (x - cx) / radius;
    let cy = if small { 59 } else { 45 };
    let ny = (cy - y) / radius;
    let z2 = 1.0 - nx * nx - ny * ny;
    return Surface { nx: nx, ny: ny, nz: sqrt(max(0.0, z2)), radius: if z2 >= 0.0 { radius } else { 0.0 } };
}
// Sample the lesson's image in Goose so post-processing and lighting act on the artwork.
var source_pixels: u8[64000] = [0;64000];
var texture_ready = false;
fn load_texture(name: const u8[:]) {
    if !texture_ready {
        read_art(name, source_pixels[..]);
        // Before the scenery has painted, the read comes back transparent; try again next frame.
        texture_ready = source_pixels[3] != 0 || source_pixels[32003] != 0 || source_pixels[63999] != 0;
    }
}
fn texel(x: i64, y: i64) -> f64[3] {
    let i = (clamp(y, 0, 99) * 160 + clamp(x, 0, 159)) * 4;
    return [source_pixels[i] as f64, source_pixels[i + 1] as f64, source_pixels[i + 2] as f64];
}
fn contact_shadow(x: i64, y: i64, cx: f64, width: f64) -> f64 {
    let dx = (x - cx) / width;
    let dy = (y - 76) / 3.8;
    return max(0.0, 1 - dx * dx - dy * dy);
}
fn studio_colour(x: i64, y: i64) -> f64[3] {
    let rgb = texel(x, y);
    let shade = 1 - 0.7 * max(contact_shadow(x, y, 63, 24), contact_shadow(x, y, 120, 13));
    return [rgb[0] * shade, rgb[1] * shade, rgb[2] * shade];
}
fn put_rgb(buf: u8[:], x: i64, y: i64, r: f64, g: f64, b: f64) {
    let i = 4 * (160 * y + x);
    buf[i] = clamp(r, 0.0, 255.0) as u8;
    buf[i + 1] = clamp(g, 0.0, 255.0) as u8;
    buf[i + 2] = clamp(b, 0.0, 255.0) as u8;
    buf[i + 3] = 255;
}
fn bayer_threshold(x: i64, y: i64) -> f64 {
    let ranks = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];
    return (ranks[(y % 4) * 4 + x % 4] + 0.5) / 16.0;
}
// Pan across the coast while the shader's coordinates stay fixed to the screen.
fn coast_sample(x: i64, y: i64, pan: f64) -> f64[3] {
    return texel((x * 0.85 + pan * 0.15) as i64, y);
}

// Small landscape and character pieces used by the strategy and puzzle lessons.
fn scenic_seed(i: f64) -> f64 {
    let v = sin(i*121.7 + 37.1)*43517.23;
    return v - floor(v);
}

// Miniatures use X across the board, Y down it, Z above it. Angles in radians.
// See src/engine/miniatures.ts for the meshes, materials and projection.
let BLOCK = 0.0;
let ROUND = 1.0;
let BALL = 2.0;
let ROCK = 3.0;
let DRUM = 4.0;
let CONE = 5.0;
let HEX = 6.0;
let WEDGE = 7.0;
let PEAK = 8.0;
let GEM = 9.0;
let CUBE = 10.0;         // hard edges and only 36 corners, for scenes made of hundreds of blocks
let METAL = 1.0;
let NEON = 2.0;
let WAVES = 3.0;
let GRAIN = 4.0;
let PAINT = 5.0;
let PLANET = 6.0;
let CELL = 7.0;
let GHOST = 8.0;

extern fn scene3(t: f64, yaw: f64, elevation: f64, zoom: f64, sky: const u8[:], horizon: const u8[:], x: f64 = 80, y: f64 = 50, z: f64 = 0, distance: f64 = 400);
extern fn shape3(mesh: f64, x: f64, y: f64, z: f64, w: f64, h: f64, depth: f64, colour: const u8[:], material: f64 = 0, yaw: f64 = 0, tilt: f64 = 0, roll: f64 = 0);
extern fn rod3(x: f64, y: f64, z: f64, u: f64, v: f64, w: f64, radius: f64, colour: const u8[:], material: f64 = 0);
extern fn push3(x: f64, y: f64, z: f64, yaw: f64 = 0, tilt: f64 = 0, roll: f64 = 0, size: f64 = 1);
extern fn pop3();
extern fn screen3(axis: f64, x: f64, y: f64, z: f64) -> f64;
extern fn pick3(axis: f64, px: f64, py: f64, plane: f64 = 0, wall: bool = false) -> f64;
extern fn light3(x: f64, y: f64, z: f64, radius: f64);
extern fn drop3(x: f64, y: f64, z: f64, radius: f64);
// Night scenes. night3 dims the sun, and torch3 lights a cone of the ground: half is half its
// width in radians, PI lights all round, and 2 * PI does too with an edge that fades. Boxes named with wall3 stop every torch. Shapes made
// while unseen3 is on only show where a torch reaches them.
extern fn night3(level: f64);
extern fn torch3(x: f64, y: f64, z: f64, angle: f64, half: f64, reach: f64, colour: const u8[:], core: f64 = 1.0);
extern fn wall3(x: f64, y: f64, w: f64, h: f64, height: f64 = 12.0);
extern fn unseen3(on: bool);
// Shapes made while through3 is on also show where something hides them, in one flat colour.
extern fn through3(on: bool, colour: const u8[:]);
extern fn finish3();

// Lay text on the 3D scene, centred on (x, y, z). Call these after finish3.
// Flat text lies on the ground. Standing text is on a wall that faces the front.
fn lay3(x: f64, y: f64, z: f64, standing: bool) {
    let sx = screen3(0, x, y, z);
    let sy = screen3(1, x, y, z);
    let v = if standing { [0.0, -1.0] } else { [1.0, 0.0] };
    matrix(screen3(0, x + 1, y, z) - sx, screen3(1, x + 1, y, z) - sy,
           screen3(0, x, y + v[0], z + v[1]) - sx, screen3(1, x, y + v[0], z + v[1]) - sy, sx, sy);
}
fn label3(text: const u8[:], x: f64, y: f64, z: f64, size: f64, c: const u8[:], standing: bool = false) {
    save();
    lay3(x, y, z, standing);
    label(text, 0, -size / 2, c, size, 1.0);
    restore();
}
fn number3(value: f64, decimals: f64, x: f64, y: f64, z: f64, size: f64, c: const u8[:], standing: bool = false) {
    save();
    lay3(x, y, z, standing);
    label_number(value, decimals, 0, -size / 2, c, size, 1.0);
    restore();
}

fn angle3() -> f64 { number_control("camera", 0)*PI/180 }

fn hoop3(x: f64, y: f64, z: f64, r: f64, width: f64, c: const u8[:], m: f64 = 0) {
    for j in 64 {
        let a = j*PI/32;
        let b = a + PI/32;
        rod3(x + r*cos(a), y + r*sin(a), z, x + r*cos(b), y + r*sin(b), z, width, c, m);
    }
}

fn pine3(x: f64, y: f64, z: f64, size: f64) {
    push3(x, y, z, x*2, 0, 0, size);
    shape3(HEX, 0, 0, 3, 2, 2, 6, "#814b38");
    let leaves = ["#116254", "#1d9062", "#61b44b"];
    for j in 3 {
        let w = 10 - j*1.7;
        shape3(CONE, 0, 0, 6.6 + j*3, w, w, 9, leaves[j], GRAIN, j*1.3);
    }
    pop3();
}

fn lodge3(x: f64, y: f64, z: f64, size: f64, roof: const u8[:]) {
    push3(x, y, z, 0, 0, 0, size);
    shape3(BLOCK, 0, 0, 3.8, 11, 9, 7.6, "#ffebc1", GRAIN);
    shape3(BLOCK, 0, 0, 0.5, 12, 10, 1, "#a27355");
    shape3(BLOCK, 0, 0, 7, 7.2, 9, 7.2, "#fff1c8", 0, 0, 0, PI/4);
    for j in 2 {
        let s = j*2 - 1;
        shape3(BLOCK, s*3, 0, 9.1, 8.6, 11.4, 1.3, roof, GRAIN, 0, 0, s*0.68);
        shape3(BLOCK, s*5.53, 0, 4.2, 0.24, 2.4, 3, "#38516a");
        shape3(BLOCK, 3.3, s*4.55, 4, 2, 0.3, 2.5, "#38516a");
    }
    shape3(BLOCK, -1.7, 4.6, 2.6, 3, 0.4, 5, "#734438");
    shape3(BLOCK, -1.7, 5, 5.3, 4, 1.6, 0.65, roof);
    shape3(BLOCK, 3, -2, 10.5, 1.9, 1.9, 5, "#ffdfb4");
    shape3(BLOCK, 3, -2, 13, 2.4, 2.4, 1, "#873e31");
    pop3();
}

fn shore3(t: f64) {
    shape3(BLOCK, 80, 50, -10, 520, 520, 4, "#289cbe", WAVES);
    shape3(DRUM, 80, 50, -6.5, 143, 108, 4, "#fbd287", GRAIN);
    shape3(DRUM, 80, 50, -3.3, 137, 102, 5, "#ae7051", GRAIN);
    shape3(DRUM, 80, 50, -1, 136, 101, 2, "#9fcb58", GRAIN);
    for j in 80 {
        let a = j*2.4;
        let k = scenic_seed(j);
        let x = 80 + cos(a)*66;
        let y = 50 + sin(a)*49;
        if k < 0.45 {
            shape3(ROCK, x, y, -1, 4 + k*11, 5, 2 + k*8, "#819944", GRAIN, a);
            shape3(ROCK, x + 5*cos(a), y + 6*sin(a), -6, 7, 6, 6, "#958877", GRAIN, a);
        } else {
            shape3(BALL, x + 7*cos(a), y + 6*sin(a), -7.9, 4 + 2*sin(t*2 + j), 1, 0.7, "#afffff");
        }
        let r = sqrt(k)*0.92;
        shape3(ROCK, 80 + cos(a)*65*r, 50 + sin(a)*46*r, 0, 2, 1.4, 1, "#e8e953");
    }
}

// Standing on local Z=0, facing positive Y. Rotate onto the X/Y plane for side views.
fn bot3(phase: f64, coat: const u8[:]) {
    let stride = sin(phase);
    for j in 2 {
        let s = j*2 - 1;
        let x = s*(2 + 1.4*stride);
        let z = 1 + max(0, s*cos(phase))*abs(stride);
        rod3(s*1.6, 0, 4, x, 0, z, 0.84, INK);
        shape3(ROUND, x, 0.5, z, 2.7, 3.8, 2, INK);
        shape3(BALL, s*3.5, 0, 5 + s*stride, 2.5, 3, 3, coat);
    }
    shape3(ROUND, 0, 0, 5, 6.3, 4, 5.6, coat);
    shape3(ROUND, 0, 2, 5, 3, 0.7, 2, INK);
    push3(0, 0, 10 + 0.49*abs(stride), -0.18);
    shape3(ROUND, 0, 0, 0, 10.8, 7.6, 8.2, coat);
    shape3(ROUND, 0, 3.5, 0, 9, 2.8, 5.7, "#0e2036", METAL);
    for j in 2 { shape3(ROUND, j*3 - 1, 4.9, 0, 1.3, 0.6, 2.4, "#9cffff", NEON); }
    rod3(-1, 0, 3, 1, 0, 6.3, 0.3, INK);
    shape3(BALL, 1, 0, 6.4, 2, 2, 2, GOLD, NEON);
    pop3();
}

fn stars3(t: f64) {
    for i in 235 {
        let x = scenic_seed(i)*250 - 45;
        let y = scenic_seed(i + 250)*200 - 70;
        let r = 0.24 + 0.55*scenic_seed(i + 700) + 0.17*sin(i + t*2);
        shape3(GEM, x, y, -95 + 76*scenic_seed(i + 300), r, r, r, "#b6dafe", NEON);
    }
}

fn skyline3(t: f64, neon: bool) {
    shape3(BALL, if neon { 87.0 } else { 61.0 }, 67, -98, 61, 61, 61, if neon { "#ff6752" } else { "#ffeaac" }, NEON);
    for j in 36 {
        let x = j*7 - 44.0;
        let y = 55 + scenic_seed(j)*34;
        let z = -62 + scenic_seed(j + 100)*32;
        shape3(BLOCK, x, y + 34, z, 10, 68, 9, if neon { "#281444" } else { "#64334b" });
        shape3(BLOCK, x - 3, y, z, 1, 8 + 4*sin(j*3.0), 1, INK);
        for k in 6 {
            shape3(BLOCK, x, y + 4 + k*4, z + 4.5, 6, 1, 0.3, if neon { "#eb4384" } else { "#ffa86b" }, NEON);
        }
    }
    for i in 35 {
        let p = (t*0.1 + scenic_seed(i))%1;
        shape3(GEM, i*5, 100 - 125*p, -26, 0.4, 0.7, 0.4, GOLD, NEON);
    }
}

// The two GIF loops share a sheet so seeking and pausing pick an exact frame.
fn fire_frame(x: f64, y: f64, size: f64, frame: f64, burst: bool) {
    save();
    additive(true);
    draw_frame("expedition/fire.webp", floor(frame)%4, if burst { 1 } else { 0 }, 4, 2,
               x - size/2, y - size/2, size, size);
    restore();
}

// Local +X is forward. Measure phase in distance travelled so feet stop
// during pauses and timeline seeks always recover the same pose.
fn scout3(phase: f64, coat: const u8[:], helm: const u8[:], armed: bool) {
    let stride = sin(phase);
    for j in 2 {
        let s = j*2-1;
        let x = stride*s*2.2;
        let z = 1+max(0,s*cos(phase))*abs(stride)*2;
        rod3(0,s*1.35,5,x,s*1.6,z,1.12,"#29233b");
        shape3(ROUND,x+0.4,s*1.6,z,3.8,2.4,2,"#472e2c");
        shape3(BALL,0,s*3.1,7,3.4,2.8,3.4,coat);
        let hand = if armed { 3.8 } else { -x };
        rod3(0,s*3.1,7,hand,s*3,if armed { 6.4 } else { 4.3 },1.16,"#372634");
    }
    shape3(ROUND,0,0,5.6,5.4,6.6,6,coat);
    shape3(ROUND,0,0,4.3,5.7,6.8,1,"#4c3235");
    shape3(BLOCK,2.9,0,4.3,0.5,2,1.4,"#ffc54e",METAL);
    push3(0.35,0,10.6+0.5*abs(stride));
    shape3(ROUND,0,0,0,7.8,8,7.2,helm);
    shape3(ROUND,3.1,0,0,2.7,7.2,4.4,"#152035");
    for i in 2 { shape3(BALL,4.4,i*3-1.5,0,0.7,1.1,1.9,"#bcffff",NEON); }
    shape3(ROUND,0,0,3.5,7.2,1.6,0.7,coat);
    pop3();
}

fn carbine3() {
    shape3(ROUND,6,2.7,6.9,7.5,2,2.5,"#29334b",METAL);
    shape3(BLOCK,6,2.7,8.35,4,1.3,0.6,"#dd9a53");
    rod3(8,2.7,7,12,2.7,7,0.68,"#101a26");
    rod3(11,2.7,7,12,2.7,7,0.85,"#ffbe61");
    rod3(3.8,-3,6.4,7,2.7,6.2,1.0,"#253147");
}
