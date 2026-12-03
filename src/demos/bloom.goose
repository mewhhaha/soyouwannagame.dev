namespace bloom_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// The neon scene is drawn with the ordinary stage calls into a 640 × 400 layer, four pixels for
// every stage unit. The bloom is then four passes on the graphics card, each one a fragment shader:
// a bright pass, a blur along x, a blur along y, and a last pass that adds the glow back.
var scene: u8[1024000] = [0;1024000];

let LOOP = 6.0;

fn noise(n: f64) -> f64 { let s = sin(n * 12.9898) * 43758.5453; s - floor(s) }

// ---------- the neon scene ----------

// x, y and heading of the ship, which loops in a figure of eight.
fn ship_at(t: f64) -> f64[3] {
    let a = t * PI / 3;
    return [80 + 34 * sin(a), 52 + 20 * sin(2 * a), atan2(40 * cos(2 * a), 34 * cos(a))];
}
fn enemy_at(i: i64, t: f64) -> f64[2] {
    let seed = i * 9.7 + 0.5;
    return [80 + 66 * sin(t * (0.3 + 0.1 * noise(seed)) + 6 * noise(seed + 1)),
            50 + 38 * sin(t * (0.4 + 0.1 * noise(seed + 2)) + 6 * noise(seed + 3))];
}
// Enemies 0, 1 and 2 blow up in turn, two seconds apart. This is how long ago enemy e did.
fn since_blast(e: i64, t: f64) -> f64 { (t + e * 2) % LOOP }
fn blast_at(e: i64, t: f64) -> f64[2] { enemy_at(e, t - since_blast(e, t)) }
fn hole_at(t: f64) -> f64[2] { [118 + 14 * sin(t * PI / 3), 34 + 8 * cos(t * PI / 3)] }

// The black hole sucks the grid in; each explosion pushes it out in a ripple.
fn warp(x: f64, y: f64, time: f64) -> f64[2] {
    let hole = hole_at(time);
    let pull = 9 * exp(-((hole[0] - x) * (hole[0] - x) + (hole[1] - y) * (hole[1] - y)) / 260);
    let reach = max(1.0, hypot(hole[0] - x, hole[1] - y));
    var out = [x + (hole[0] - x) * pull / reach, y + (hole[1] - y) * pull / reach];
    for e in 3 {
        let age = since_blast(e, time) / 2;
        let c = blast_at(e, time);
        let d = max(1.0, hypot(x - c[0], y - c[1]));
        let push = 7 * max(0.0, 1 - age) * exp(-(d - age * 80) * (d - age * 80) / 80);
        out = [out[0] + (x - c[0]) / d * push, out[1] + (y - c[1]) / d * push];
    }
    return out;
}

// A dim blue grid, every fourth line a little brighter. Each crossing is moved by warp().
fn draw_grid(time: f64) {
    for j in 11 {
        for i in 17 {
            let a = warp(i * 10.0 + 0.5, j * 10.0 + 0.5, time);
            let right = warp(i * 10.0 + 10.5, j * 10.0 + 0.5, time);
            let down = warp(i * 10.0 + 0.5, j * 10.0 + 10.5, time);
            if i < 16 { line(a[0], a[1], right[0], right[1], if j % 4 == 2 { "#25368c" } else { "#131b4c" }); }
            if j < 10 { line(a[0], a[1], down[0], down[1], if i % 4 == 2 { "#25368c" } else { "#131b4c" }); }
        }
    }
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

let CLAW = [5.0, -3.0, -3.0, -5.0, -5.0, 0.0, -3.0, 5.0, 5.0, 3.0, 0.0, 1.5, -2.0, 0.0, 0.0, -1.5];
let DIAMOND = [0.0, -5.0, 3.5, 0.0, 0.0, 5.0, -3.5, 0.0];
let SQUARE = [-3.5, -3.5, 3.5, -3.5, 3.5, 3.5, -3.5, 3.5];
let PINWHEEL = [0.0, 0.0, 5.0, -5.0, 5.0, 0.0, 0.0, 0.0, 5.0, 5.0, 0.0, 5.0, 0.0, 0.0, -5.0, 5.0,
                -5.0, 0.0, 0.0, 0.0, -5.0, -5.0, 0.0, -5.0];

fn draw_enemies(time: f64) {
    for i in 7 {
        if i < 3 && since_blast(i, time) < 1.5 { continue; }
        let p = enemy_at(i, time);
        match i % 3 {
            0 => outline(DIAMOND[..], p[0], p[1], 0, 1 + 0.12 * sin(time * 9 + i), "#5ff6ff"),
            1 => outline(PINWHEEL[..], p[0], p[1], time * 3 + i, 0.8, "#c99bff"),
            _ => {
                outline(SQUARE[..], p[0], p[1], time * 1.3 + i, 1, "#8dff6a");
                outline(SQUARE[..], p[0], p[1], -time * 1.3 - i, 0.45, "#8dff6a");
            },
        }
    }
}

// Each explosion flashes a ring, then throws sparks in the enemy's colour that slow down and fade.
fn draw_sparks(time: f64) {
    additive(true);
    for e in 3 {
        let seconds = since_blast(e, time);
        let c = blast_at(e, time);
        opacity(clamp(1 - seconds * 3, 0.0, 1.0));
        ring(c[0], c[1], 3 + seconds * 60, "#fff6d8");
        opacity(clamp(1.5 - seconds, 0.0, 1.0));
        for i in 40 {
            let a = 2 * PI * noise(i + e * 40.0);
            let speed = 50 + 90 * noise(i * 1.7 + e);
            let reach = speed * (1 - exp(-2.5 * seconds)) / 2.5;
            let tail = 1.5 + speed * exp(-2.5 * seconds) * 0.08;
            let x = c[0] + cos(a) * reach;
            let y = c[1] + sin(a) * reach;
            line(x, y, x - cos(a) * tail, y - sin(a) * tail,
                 if i % 3 == 0 { "#fff6d8" } else if e == 0 { "#5ff6ff" } else if e == 1 { "#c99bff" } else { "#8dff6a" });
        }
    }
    additive(false);
    opacity(1);
}

fn paint_scene(time: f64) {
    buffer_start(640, 400, 4);
    rect(0, 0, 160, 100, "#04040c");
    draw_grid(time);
    let hole = hole_at(time);
    ring(hole[0], hole[1], 4.5 + 0.6 * sin(time * 8), "#ff5a4e");
    ring(hole[0], hole[1], 2.5, "#ffb08a");
    draw_sparks(time);
    draw_enemies(time);
    // Bullets stream from the ship's nose.
    for k in 10 {
        let fired = floor(time / 0.12) * 0.12 - k * 0.12;
        let from = ship_at(fired);
        let a = from[2] + 0.18 * sin(fired * 11);
        let x = from[0] + cos(a) * (time - fired) * 150;
        let y = from[1] + sin(a) * (time - fired) * 150;
        line(x, y, x - cos(a) * 3, y - sin(a) * 3, "#fff27a");
    }
    let ship = ship_at(time);
    outline(CLAW[..], ship[0], ship[1], ship[2], 1, "#ffffff");
    buffer_end();
    read_buffer(scene[..]);
}

// ---------- the bloom ----------

// 1. Bright pass. The glow image is 80 × 50, so each of its pixels covers an 8 × 8 block of the
// scene. Keep only the scene pixels whose luminance clears the threshold (the rest count as
// black) and average the block.
let BRIGHT = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D scene;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 cut;   // luminance threshold
    };

    void main() {
        vec2 block = floor(uv * vec2(80.0, 50.0)) * 8.0;
        vec3 sum = vec3(0.0);
        for (int i = 0; i < 64; i++) {
            vec2 at = block + vec2(float(i % 8), float(i / 8)) + 0.5;
            vec3 c = texture(scene, at / vec2(640.0, 400.0)).rgb;
            float luminance = dot(c, vec3(0.2126, 0.7152, 0.0722));
            // A short ramp instead of a hard cut, so thin lines don't flicker as they move.
            sum += c * clamp((luminance - cut.x) / 0.08 + 0.5, 0.0, 1.0);
        }
        color = vec4(sum / 64.0, 1.0);
    }
    """);

// 2. Separable Gaussian blur, run twice: along x, then along y on the result.
// Two 19-tap passes cost far less than one 19 × 19 pass and give the same result.
// The weights fall off as exp(-k² / 18) from the centre tap and add up to 1.
let BLUR = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D source;
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 along;   // one glow pixel in the blur direction, in uv units
    };
    const float weights[10] = float[10](0.1332, 0.1260, 0.1066, 0.0808, 0.0548,
                                        0.0332, 0.0180, 0.0088, 0.0038, 0.0015);

    void main() {
        vec3 sum = vec3(0.0);
        // The sampler clamps at the edges, so the border pixel repeats.
        for (int k = -9; k <= 9; k++) {
            sum += texture(source, uv + along.xy * float(k)).rgb * weights[abs(k)];
        }
        // The glow image holds only 8 bits per channel and is boosted later.
        // A little noise keeps its steps from showing as bands.
        float noise = fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
        color = vec4(sum + noise / 255.0, 1.0);
    }
    """);

// 3. Add the blurred light back on top of the original. The lines stand for light brighter
// than a screen can show, so the glow is boosted before it is added. The glow image is small,
// and the sampler stretches it smoothly over the full-size picture.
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
        color = vec4(base + 5.0 * amount.x * glow, 1.0);
    }
    """);

struct Numbers { a: float4 }

var scene_image = gfx::Texture { 0 };
var bright_image = gfx::Texture { 0 };
var blur_x_image = gfx::Texture { 0 };
var blur_xy_image = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var bright_pass = gfx::Pipeline { 0 };
var blur_pass = gfx::Pipeline { 0 };
var add_pass = gfx::Pipeline { 0 };
var built = false;

// The glow images are render targets: the pass draws into them instead of onto the screen.
fn glow_image() -> gfx::Texture {
    gfx::texture2d(80, 50, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET)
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

export "bloom" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if !built {
        scene_image = gfx::texture2d(640, 400);
        bright_image = glow_image();
        blur_x_image = glow_image();
        blur_xy_image = glow_image();
        linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        bright_pass = screen_shader(BRIGHT);
        blur_pass = screen_shader(BLUR);
        add_pass = screen_shader(ADD_BACK);
        built = true;
    }
    let threshold = number_control("threshold", 0.6);
    let strength = number_control("glow", 1);
    let none = gfx::Texture { 0 };

    // Draw the scene with the stage calls, then hand the pixels to the graphics card.
    paint_scene(time);
    gfx::update_texture(scene_image, scene[..]);

    run_pass(bright_image, bright_pass, Numbers { float4 { threshold as f32, 0.0, 0.0, 0.0 } }, scene_image, none);
    run_pass(blur_x_image, blur_pass, Numbers { float4 { 1.0 / 80.0, 0.0, 0.0, 0.0 } }, bright_image, none);
    run_pass(blur_xy_image, blur_pass, Numbers { float4 { 0.0, 1.0 / 50.0, 0.0, 0.0 } }, blur_x_image, none);
    run_pass(none, add_pass, Numbers { float4 { strength as f32, 0.0, 0.0, 0.0 } }, scene_image, blur_xy_image);
    gpu_present();
}
