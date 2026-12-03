namespace spring_grid_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// A grid of points. Each point is held at its home spot by a spring, and tied to its four
// neighbours by springs. Explosions, the ship and enemies shove the points near them. The springs
// pull the points home, and a little damping stops them swinging for ever.
// The simulation runs on the CPU in small fixed steps. The lines between the points are drawn
// with the stage calls into a 640 x 400 layer, then three passes on the graphics card make
// them glow: shrink, blur along x, blur along y, and add the blur back on top.

let COLUMNS = 25;
let ROWS = 16;
let COUNT = 400;     // COLUMNS * ROWS
let GAP = 100.0 / 15;      // distance between grid lines at rest, in stage units
let STEP = 1.0 / 120;
let EVERY = 1.8;     // seconds between explosions

var gx: f64[400] = [0.0; 400];   // where each point is
var gy: f64[400] = [0.0; 400];
var vx: f64[400] = [0.0; 400];   // how fast it is moving
var vy: f64[400] = [0.0; 400];
var sim_time = 0.0;
var ready = false;
var scene: u8[1024000] = [0; 1024000];

// ---------- things that push the grid ----------

// The ship loops in a figure of eight. Enemies 1 to 3 drift about.
fn mover_at(i: i64, t: f64) -> f64[2] {
    if i == 0 {
        let a = t * 0.9;
        return [80 + 48 * sin(a), 50 + 28 * sin(2 * a)];
    }
    let s = i * 1.9;
    return [80 + 62 * sin(t * (0.31 + 0.07 * i) + s), 50 + 34 * sin(t * (0.43 + 0.05 * i) + s * 2)];
}
fn hole_at(t: f64) -> f64[2] { [80 + 26 * sin(t * 0.37 + 1), 50 + 14 * cos(t * 0.53)] }

// Explosion number k goes off at EVERY seconds apart, somewhere on the grid.
fn blast_time(k: i64) -> f64 { 1.0 + k * EVERY }
fn blast_at(k: i64) -> f64[2] {
    let a = k * 0.6180339 + 0.1;
    let b = k * 0.7548776 + 0.3;
    return [22 + 116 * (a - floor(a)), 14 + 72 * (b - floor(b))];
}

// ---------- the simulation ----------

fn push_away(x: f64, y: f64, cx: f64, cy: f64, radius: f64, force: f64) -> f64[2] {
    let dx = x - cx;
    let dy = y - cy;
    let d = max(0.5, hypot(dx, dy));
    if d >= radius { return [0.0, 0.0]; }
    let f = (1 - d / radius) * (1 - d / radius) * force / d;
    return [dx * f, dy * f];
}

// One tick of the simulation at time t.
fn step(t: f64, stiffness: f64, links: bool, damping: f64, pointer_on: bool, pointer_x: f64, pointer_y: f64) {
    // An explosion that goes off during this tick gives every point near it a shove outward.
    let k = floor((t + STEP - 1.0) / EVERY) as i64;
    if k >= 0 && blast_time(k) > t && blast_time(k) <= t + STEP {
        let c = blast_at(k);
        for n in COUNT {
            let p = push_away(gx[n], gy[n], c[0], c[1], 44.0, 85.0);
            vx[n] = vx[n] + p[0];
            vy[n] = vy[n] + p[1];
        }
    }
    let home_pull = 60.0 * stiffness;
    let link_pull = if links { 400.0 * stiffness } else { 0.0 };
    let hole = hole_at(t);
    // Work out the push on every point from where everything is now, then move them.
    for j in ROWS {
        for i in COLUMNS {
            // The edge of the grid is pinned.
            if i == 0 || j == 0 || i == COLUMNS - 1 || j == ROWS - 1 { continue; }
            let n = j * COLUMNS + i;
            let rest_x = i * GAP;
            let rest_y = j * GAP;
            // A spring to the home spot, and springs to the four neighbours. A neighbour spring
            // pulls the point toward how far its neighbours have moved from home.
            var fx = -home_pull * (gx[n] - rest_x);
            var fy = -home_pull * (gy[n] - rest_y);
            fx = fx + link_pull * (gx[n - 1] + gx[n + 1] + gx[n - COLUMNS] + gx[n + COLUMNS] - 4 * gx[n]);
            fy = fy + link_pull * (gy[n - 1] + gy[n + 1] + gy[n - COLUMNS] + gy[n + COLUMNS] - 4 * gy[n]);
            // The ship and the enemies push the points near them away.
            for m in 4 {
                let at = mover_at(m, t);
                let p = push_away(gx[n], gy[n], at[0], at[1], if m == 0 { 14.0 } else { 12.0 }, 5000.0);
                fx = fx + p[0];
                fy = fy + p[1];
            }
            if pointer_on {
                let p = push_away(gx[n], gy[n], pointer_x, pointer_y, 13.0, 3200.0);
                fx = fx + p[0];
                fy = fy + p[1];
            }
            // The black hole pulls points toward it.
            let hx = hole[0] - gx[n];
            let hy = hole[1] - gy[n];
            let hd = max(2.0, hypot(hx, hy));
            if hd < 30.0 {
                let pull = (1 - hd / 30) * (1 - hd / 30) * 3200.0 / hd;
                fx = fx + hx * pull;
                fy = fy + hy * pull;
            }
            // Damping eats a little of the speed every tick.
            vx[n] = vx[n] + (fx - damping * vx[n]) * STEP;
            vy[n] = vy[n] + (fy - damping * vy[n]) * STEP;
        }
    }
    for n in COUNT {
        gx[n] = gx[n] + vx[n] * STEP;
        gy[n] = gy[n] + vy[n] * STEP;
    }
}

fn rest_grid() {
    for n in COUNT {
        gx[n] = (n % COLUMNS) as f64 * GAP;
        gy[n] = (n / COLUMNS) as f64 * GAP;
        vx[n] = 0.0;
        vy[n] = 0.0;
    }
}

// Catch the simulation up to time. When the timeline jumps, start again from rest a few seconds
// earlier: the damped grid forgets older events by then.
fn advance(time: f64, stiffness: f64, links: bool, damping: f64, pointer_on: bool, pointer_x: f64, pointer_y: f64) {
    if !ready || time < sim_time || time - sim_time > 1.0 {
        rest_grid();
        ready = true;
        sim_time = max(0.0, time - 5.0);
    }
    var ticks = 0;
    while sim_time + STEP <= time && ticks < 800 {
        step(sim_time, stiffness, links, damping, pointer_on, pointer_x, pointer_y);
        sim_time = sim_time + STEP;
        ticks = ticks + 1;
    }
}

// ---------- drawing ----------

// Blue when calm, brighter the more a line's ends are away from home.
let SHADES = ["#2438a0", "#2c52d8", "#3a86ff", "#4fc2ff", "#a6ecff", "#ffffff"];

fn draw_grid() {
    for j in ROWS {
        for i in COLUMNS {
            let n = j * COLUMNS + i;
            let away = hypot(gx[n] - i * GAP, gy[n] - j * GAP);
            if i < COLUMNS - 1 {
                let r = n + 1;
                let far = (away + hypot(gx[r] - (i + 1) * GAP, gy[r] - j * GAP)) / 18;
                let shade = min(5, floor(far * 6) as i64);
                opacity(if j % 3 == 0 { 0.9 } else { 0.55 });
                line(gx[n], gy[n], gx[r], gy[r], SHADES[shade]);
            }
            if j < ROWS - 1 {
                let d = n + COLUMNS;
                let far = (away + hypot(gx[d] - i * GAP, gy[d] - (j + 1) * GAP)) / 18;
                let shade = min(5, floor(far * 6) as i64);
                opacity(if i % 3 == 0 { 0.9 } else { 0.55 });
                line(gx[n], gy[n], gx[d], gy[d], SHADES[shade]);
            }
        }
    }
    opacity(1);
}

// A closed loop of lines through (x, y) pairs, turned by angle and placed at (cx, cy).
fn outline(points: const f64[:], cx: f64, cy: f64, angle: f64, size: f64, color: const u8[:]) {
    let c = cos(angle) * size;
    let s = sin(angle) * size;
    let n = points.len / 2;
    for i in n {
        let j = (i + 1) % n;
        line(cx + points[2 * i] * c - points[2 * i + 1] * s, cy + points[2 * i] * s + points[2 * i + 1] * c,
             cx + points[2 * j] * c - points[2 * j + 1] * s, cy + points[2 * j] * s + points[2 * j + 1] * c, color);
    }
}
let SHIP = [5.0, 0.0, -4.0, -3.5, -2.0, 0.0, -4.0, 3.5];
let DIAMOND = [0.0, -4.5, 3.2, 0.0, 0.0, 4.5, -3.2, 0.0];
let SQUARE = [-3.0, -3.0, 3.0, -3.0, 3.0, 3.0, -3.0, 3.0];

fn noise(n: f64) -> f64 { let s = sin(n * 12.9898) * 43758.5453; s - floor(s) }

fn draw_things(time: f64) {
    let hole = hole_at(time);
    ring(hole[0], hole[1], 4.0 + 0.5 * sin(time * 8), "#ff5a4e");
    ring(hole[0], hole[1], 2.2, "#ffb08a");
    for m in 1..4 {
        let p = mover_at(m, time);
        if m == 1 { outline(DIAMOND[..], p[0], p[1], 0, 1, "#5ff6ff"); }
        else if m == 2 { outline(SQUARE[..], p[0], p[1], time * 1.4, 1, "#8dff6a"); }
        else { outline(DIAMOND[..], p[0], p[1], time * 2, 0.9, "#c99bff"); }
    }
    let a = mover_at(0, time);
    let b = mover_at(0, time + 0.05);
    outline(SHIP[..], a[0], a[1], atan2(b[1] - a[1], b[0] - a[0]), 1, "#ffffff");
    // The explosion that went off most recently: a ring, then sparks that slow down.
    let k = floor((time - 1.0) / EVERY) as i64;
    if k >= 0 {
        let seconds = time - blast_time(k);
        let c = blast_at(k);
        additive(true);
        opacity(clamp(1 - seconds * 2.5, 0.0, 1.0));
        ring(c[0], c[1], 2 + seconds * 55, "#fff6d8");
        opacity(clamp(1.4 - seconds, 0.0, 1.0));
        for i in 28 {
            let ang = 2 * PI * noise(i + k * 31.0);
            let speed = 40 + 70 * noise(i * 1.7 + k);
            let reach = speed * (1 - exp(-2.5 * seconds)) / 2.5;
            let tail = 1.2 + speed * exp(-2.5 * seconds) * 0.06;
            line(c[0] + cos(ang) * reach, c[1] + sin(ang) * reach,
                 c[0] + cos(ang) * (reach - tail), c[1] + sin(ang) * (reach - tail), if i % 3 == 0 { "#fff6d8" } else { "#ffb86a" });
        }
        additive(false);
        opacity(1);
    }
}

fn paint_scene(time: f64) {
    buffer_start(640, 400, 4);
    rect(0, 0, 160, 100, "#02030a");
    draw_grid();
    draw_things(time);
    buffer_end();
    read_buffer(scene[..]);
}

// ---------- the glow ----------

// 1. Shrink the layer to 160 x 100: each pixel is the average of a 4 x 4 block.
let SHRINK = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D scene;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 unused;
    };

    void main() {
        vec2 block = floor(uv * vec2(160.0, 100.0)) * 4.0;
        vec3 sum = vec3(0.0);
        for (int i = 0; i < 16; i++) {
            vec2 at = block + vec2(float(i % 4), float(i / 4)) + 0.5;
            sum += texture(scene, at / vec2(640.0, 400.0)).rgb;
        }
        color = vec4(sum / 16.0 + unused.x, 1.0);
    }
    """);

// 2. Separable Gaussian blur, run along x and then along y. 15 taps each.
let BLUR = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D source;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 along;   // one glow pixel in the blur direction, in uv units
    };
    const float weights[8] = float[8](0.1470, 0.1349, 0.1048, 0.0690, 0.0384, 0.0181, 0.0072, 0.0024);

    void main() {
        vec3 sum = vec3(0.0);
        for (int k = -7; k <= 7; k++) {
            sum += texture(source, uv + along.xy * float(k)).rgb * weights[abs(k)];
        }
        float noise = fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
        color = vec4(sum + noise / 255.0, 1.0);
    }
    """);

// 3. Add the blurred light back on top of the sharp lines.
let ADD_BACK = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D scene;
    layout(set = 2, binding = 1) uniform sampler2D light;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 amount;   // glow strength
    };

    void main() {
        vec3 base = texture(scene, uv).rgb;
        vec3 glow = texture(light, uv).rgb;
        color = vec4(base + amount.x * glow, 1.0);
    }
    """);

struct Numbers { a: float4 }

var scene_image = gfx::Texture { 0 };
var small_image = gfx::Texture { 0 };
var blur_x_image = gfx::Texture { 0 };
var blur_xy_image = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var shrink_pass = gfx::Pipeline { 0 };
var blur_pass = gfx::Pipeline { 0 };
var add_pass = gfx::Pipeline { 0 };
var built = false;

fn glow_image() -> gfx::Texture {
    gfx::texture2d(160, 100, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET)
}

// Run a shader over every pixel of a target, reading up to two images. Target 0 is the screen.
fn run_pass<T>(target: gfx::Texture, effect: gfx::Pipeline, numbers: T, first: gfx::Texture, second: gfx::Texture) {
    let black = float4 { 0.0, 0.0, 0.0, 1.0 };
    if target.id == 0 { gfx::begin_screen(black); } else { gfx::begin_pass(target, gfx::Texture { 0 }, black); }
    gfx::bind(effect);
    gfx::uniforms(gfx::FRAGMENT, 0, numbers);
    gfx::bind_texture(gfx::FRAGMENT, 0, first, linear);
    if second.id != 0 { gfx::bind_texture(gfx::FRAGMENT, 1, second, linear); }
    gfx::draw(3);
    gfx::end_pass();
}

export "spring-grid" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        scene_image = gfx::texture2d(640, 400);
        small_image = glow_image();
        blur_x_image = glow_image();
        blur_xy_image = glow_image();
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        shrink_pass = screen_shader(SHRINK);
        blur_pass = screen_shader(BLUR);
        add_pass = screen_shader(ADD_BACK);
        built = true;
    }
    let none = gfx::Texture { 0 };
    advance(time, number_control("stiffness", 1), toggle("links"), if toggle("damping") { 2.5 } else { 0.15 }, hover, px, py);

    paint_scene(time);
    gfx::update_texture(scene_image, scene[..]);
    let strength = if toggle("glow") { 1.8 } else { 0.0 };
    run_pass(small_image, shrink_pass, Numbers { float4 { 0.0, 0.0, 0.0, 0.0 } }, scene_image, none);
    run_pass(blur_x_image, blur_pass, Numbers { float4 { 1.0 / 160.0, 0.0, 0.0, 0.0 } }, small_image, none);
    run_pass(blur_xy_image, blur_pass, Numbers { float4 { 0.0, 1.0 / 100.0, 0.0, 0.0 } }, blur_x_image, none);
    run_pass(none, add_pass, Numbers { float4 { strength as f32, 0.0, 0.0, 0.0 } }, scene_image, blur_xy_image);
    gpu_present();
}
