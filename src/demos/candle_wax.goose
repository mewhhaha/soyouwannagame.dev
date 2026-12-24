namespace candle_wax_lesson;
import stage;
import tabletop;
import std;
import math;
import vec;
import gfx;

// Wax is a liquid while it is hot and a solid when it is not. Every spot on the side of the
// candle remembers how much of each it holds, and how hot the liquid is. The rest follows.

// ---- how it moves ----
let ROUND = 120;             // spots round the candle
let ROWS = 90;               // and from the foot to the rim
let COUNT = 120 * 90;
let TALL = 1.28;
let CORE = 0.17;             // the wick side of the candle, which never melts
let SKIN = 0.17;             // the wax round it
let LOOP = 18.0;

fn firm() -> f64[:] { tabletop::cells[..COUNT] }                  // solid wax
fn runny() -> f64[:] { tabletop::cells[COUNT..2 * COUNT] }        // liquid wax
fn warmth() -> f64[:] { tabletop::cells[2 * COUNT..3 * COUNT] }   // 1 just melted, 0 cold
fn change() -> f64[:] { tabletop::cells[3 * COUNT..4 * COUNT] }   // what flows this step
fn carried() -> f64[:] { tabletop::cells[4 * COUNT..5 * COUNT] }  // and the heat it takes along

var heat = 0.5;
var cools = true;
var match_at = double3_0;    // the flame of the match
var match_on = 0.0;
struct Drip { turn: f64 = 0, left: f64 = 0 }
var drips: Drip[6] = [Drip {}; 6];
var next_drip = 0;
var wait = 0.0;

fn new_candle() {
    tabletop::cells.resize(5 * COUNT, 0.0);
    let s = firm();
    let l = runny();
    let w = warmth();
    for j in ROWS {
        for i in ROUND {
            let k = j * ROUND + i;
            // A little uneven, as if it had been burning before.
            s[k] = SKIN + 0.004 * sin(i * 2 * PI / ROUND * 5 + j * 0.05) + 0.03 * exp(-j / 2.5);
            l[k] = 0;
            w[k] = 0;
        }
    }
    drips = [Drip {}; 6];
    next_drip = 0;
    wait = 0.2;
    match_on = 0;
}

// Liquid wax passes from one spot to another and brings its heat.
fn pass_on(l: const f64[:], w: const f64[:], c: f64[:], h: f64[:], from: i64, to: i64, much: f64) {
    c[from] -= much;
    c[to] += much;
    h[from] -= much * w[from];
    h[to] += much * w[from];
}

fn step() {
    let s = firm();
    let l = runny();
    let w = warmth();
    let c = change();
    let h = carried();
    let dt = 1.0 / 60.0;

    // The pool round the wick spills over the rim, now here, now there.
    wait -= dt * (0.4 + 1.2 * heat);
    if wait < 0 {
        let n = next_drip;
        drips[n % 6] = Drip { (n * 0.381966 + 0.93) % 1.0, 1.0 };
        next_drip = n + 1;
        wait = 0.55 + 0.7 * tabletop::chance(n);
    }
    let rim = (ROWS - 2) * ROUND;
    for &d in drips {
        if d.left <= 0 { continue; }
        d.left -= dt * 0.55;
        let middle = d.turn * ROUND;
        for i in 9 {
            let k = rim + ((middle as i64 + i - 4 + ROUND) % ROUND);
            let off = (middle - floor(middle) - i + 4) / 2.0;
            let more = 0.0075 * exp(-off * off);
            w[k] = (w[k] * l[k] + more) / (l[k] + more);
            l[k] += more;
        }
    }

    // A match held to the side turns solid wax into liquid.
    if match_on > 0.5 {
        for j in ROWS {
            for i in ROUND {
                let k = j * ROUND + i;
                let a = i * 2 * PI / ROUND;
                let r = CORE + s[k] + l[k];
                let d = double3 { r * sin(a), 0.03 + j * TALL / ROWS, r * cos(a) } - match_at;
                let near = 1 - dot(d, d) / 0.050;
                if near > 0 {
                    let melt = min(s[k], 0.0042 * near * (0.4 + 1.2 * heat));
                    s[k] -= melt;
                    w[k] = min(1.0, (w[k] * l[k] + melt) / (l[k] + melt + 0.000001) + 0.03 * near);
                    l[k] += melt;
                }
            }
        }
    }

    for round in 3 {
        for k in COUNT { c[k] = 0; h[k] = 0; }
        for j in ROWS - 1 {
            for i in ROUND {
                let k = j * ROUND + i;
                let depth = l[k];
                if depth < 0.0004 { continue; }
                // Hot wax runs, cool wax creeps, cold wax stands still.
                let ease = w[k] * w[k];
                let side = j * ROUND + (i + 1) % ROUND;
                let other = j * ROUND + (i + ROUND - 1) % ROUND;
                if j > 0 {
                    let below = k - ROUND;
                    // A drop has to grow before it can wet the dry wax below it.
                    if l[below] > 0.003 || depth > 0.020 {
                        let much = min(0.30, 420 * depth * depth * ease);
                        pass_on(l, w, c, h, k, below, depth * much);
                    }
                }
                for n in [side, other] {
                    let fall = s[k] + depth - s[n] - l[n];
                    if fall > 0 && (l[n] > 0.002 || depth > 0.026 || j < 3) {
                        pass_on(l, w, c, h, k, n, min(fall * min(0.22, 260 * depth * depth * ease), depth * 0.15));
                    }
                }
            }
        }
        for k in COUNT {
            let held = l[k] * w[k] + h[k];
            l[k] = max(0.0, l[k] + c[k]);
            w[k] = if l[k] > 0.00001 { clamp(held / l[k], 0.0, 1.0) } else { 0.0 };
        }
    }

    for j in ROWS {
        // Near the flame the wax stays warm for longer.
        let near = exp(-(ROWS - j) / 14.0);
        for i in ROUND {
            let k = j * ROUND + i;
            if l[k] <= 0 { continue; }
            // Soft wax pulls its bumps and holes flat.
            if w[k] > 0.3 && j > 0 && j < ROWS - 1 {
                let side = j * ROUND + (i + 1) % ROUND;
                let other = j * ROUND + (i + ROUND - 1) % ROUND;
                let flat = (s[k - ROUND] + s[k + ROUND] + s[side] + s[other]) / 4 - s[k];
                let move = clamp(flat * 0.12 * w[k], -l[k], l[k]);
                s[k] += move;
                l[k] -= move;
            }
            if cools { w[k] -= w[k] * dt * (0.62 - 0.30 * near) * (1.35 - 0.7 * heat); }
            // Below its melting point, liquid turns solid where it is.
            if w[k] < 0.42 {
                let set = l[k] * min(1.0, (0.42 - w[k]) * 0.55);
                s[k] += set;
                l[k] -= set;
            }
            // A thick drop hangs together: it cannot be deeper than this.
            if s[k] + l[k] > SKIN + 0.20 { l[k] = max(0.0, SKIN + 0.20 - s[k]); }
        }
    }
}

// ---- how it looks ----
let WAX_VS = embed_shader("vert", tabletop::VERT_HEAD, tabletop::BLOCK, """
    layout(location = 0) in vec4 at;       // position, liquid wax here
    layout(location = 1) in vec4 facing;   // normal, warmth
    layout(set = 1, binding = 1) uniform Place { mat4 place; mat4 onto; };
    layout(location = 0) out vec3 world;
    layout(location = 1) out vec3 normal;
    layout(location = 2) out vec4 wax;     // height on the candle, liquid, warmth, how thick
    void main() {
        world = (place * vec4(at.xyz, 1.0)).xyz;
        normal = mat3(place) * facing.xyz;
        wax = vec4(at.y, at.w, facing.w, length(at.xz));
        gl_Position = onto * vec4(world, 1.0);
    }
""");
let WAX_FS = embed_shader("frag", tabletop::FRAG_HEAD, tabletop::BLOCK, tabletop::TOOLS, """
    layout(location = 0) in vec3 world;
    layout(location = 1) in vec3 normal;
    layout(location = 2) in vec4 wax;
    layout(set = 3, binding = 1) uniform Wax { vec4 flame; vec4 paint; vec4 look; vec4 spark; };  // look: glow, show heat
    void main() {
        vec3 n = normalize(normal), v = normalize(eye.xyz - world), l = toward.xyz;
        n = normalize(n - v * min(dot(n, v) * 1.05, 0.0));
        float open = sunlight(world + n * 0.025), seen = open_sky(world + n * 0.03);
        float liquid = smoothstep(0.002, 0.012, wax.y) * smoothstep(0.25, 0.7, wax.z);
        vec3 body = paint.rgb * (0.94 + 0.10 * fbm(vec2(atan(world.x, world.z) * 6.0, world.y * 5.0)));
        vec3 col = body * (sunshine() * clamp((dot(n, l) + 0.4) / 1.4, 0.0, 1.0) * open + skylight() * (0.6 + 0.4 * n.y) * seen);
        // Its own flame lights the surface only a little, but light sinks into the wax at the top,
        // bounces about and leaks out. The further it had to go, the dimmer and redder it is.
        vec3 d = flame.xyz - world;
        float far = length(d);
        vec3 leak = exp(-far * vec3(1.55, 2.9, 5.6)) * vec3(1.75, 1.30, 0.95) * flame.w;
        float thin = smoothstep(0.46, 0.30, wax.w) * 0.35 + 0.75;
        col += body * leak * thin * look.x;
        col += body * vec3(1.0, 0.50, 0.17) * flame.w * max(dot(n, d) / far, 0.0) * 0.20 / (0.05 + far * far);
        col += body * lamplight(world, n) * 0.18;
        // A match held close does the same.
        vec3 m = spark.xyz - world;
        float near = length(m);
        col += body * (exp(-near * vec3(4.2, 6.6, 11.0)) * 1.3 * look.x + vec3(1.0, 0.55, 0.2) * max(dot(n, m) / near, 0.0) * 0.10 / (0.03 + near * near)) * spark.w;
        // Wet wax is a mirror. Cold wax has a wide, greasy shine.
        float edge = 0.04 + 0.96 * pow(1.0 - max(dot(n, v), 0.0), 5.0);
        col += room(reflect(-v, n), mix(0.30, 0.02, liquid)) * edge * mix(0.35, 1.0, liquid) * seen;
        vec3 h = normalize(l + v), g = normalize(normalize(vec3(flame.x, flame.y + 0.05, flame.z + 0.25) - world) + v), f = normalize(m / near + v);
        col += sunshine() * mix(0.18 * pow(max(dot(n, h), 0.0), 24.0), 3.0 * pow(max(dot(n, h), 0.0), 380.0), liquid) * open;
        col += vec3(1.0, 0.62, 0.28) * flame.w * mix(0.10 * pow(max(dot(n, g), 0.0), 20.0), 1.6 * pow(max(dot(n, g), 0.0), 160.0), liquid) / (0.4 + far);
        col += vec3(1.0, 0.62, 0.28) * spark.w * pow(max(dot(n, f), 0.0), 120.0) * liquid * 0.7 / (0.2 + near);
        if (look.y > 0.5) {
            float k = wax.z * smoothstep(0.0005, 0.004, wax.y);
            vec3 tint = mix(vec3(0.05, 0.13, 0.34), mix(vec3(0.85, 0.12, 0.05), vec3(1.0, 0.85, 0.25), smoothstep(0.5, 1.0, k)), smoothstep(0.05, 0.5, k));
            col = tint * (0.5 + 0.6 * max(dot(n, normalize(vec3(-0.4, 0.5, 0.8))), 0.0));
        }
        color = vec4(film(col), 1.0);
    }
""");
// Flames are drawn on the finished picture and add their light to it.
let FLAME_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 3, binding = 0) uniform Flames { vec4 flames[4]; vec4 clock; };   // place on screen, height, strength
    float hash(float p) { return fract(sin(p * 127.1) * 43758.5); }
    float noise(float p) { float i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(hash(i), hash(i + 1.0), f); }
    void main() {
        vec3 sum = vec3(0.0);
        for (int i = 0; i < 4; i++) {
            vec4 f = flames[i];
            if (f.w <= 0.0) continue;
            vec2 p = (uv - f.xy) * vec2(1.6, -1.0) / f.z;
            float t = clock.x * 2.3 + float(i) * 7.0;
            // The tip sways more than the foot.
            float up = clamp(p.y, 0.0, 1.0);
            p.x += (noise(t + p.y * 1.6) - 0.5) * 0.34 * up * up + (noise(t * 2.7 + p.y * 3.0) - 0.5) * 0.10 * up;
            p.y *= 1.0 + 0.10 * (noise(t * 1.9) - 0.5);
            float wide = 0.215 * sqrt(max(p.y + 0.02, 0.0)) * pow(max(1.0 - p.y, 0.0), 0.72) * 1.9;
            float edge = abs(p.x) / max(wide, 0.001);
            float body = smoothstep(1.0, 0.55, edge) * step(-0.02, p.y) * step(p.y, 1.0);
            float core = smoothstep(1.0, 0.1, edge) * smoothstep(0.02, 0.35, p.y) * smoothstep(1.0, 0.55, p.y);
            vec3 c = mix(vec3(1.0, 0.36, 0.05), vec3(1.0, 0.80, 0.36), core) * body * (0.35 + 0.9 * core);
            c += vec3(0.04, 0.14, 0.55) * body * smoothstep(0.24, 0.0, p.y) * 0.9;
            float r = length(p - vec2(0.0, 0.45));
            c += vec3(1.0, 0.45, 0.13) * (0.085 / (0.18 + r * r) + 0.020 / (0.02 + 0.13 * r)) * smoothstep(6.0, 1.0, r);
            sum += c * f.w;
        }
        color = vec4(sum, 1.0);
    }
""");

let CUP = 9;                 // rows for the rim and the pool inside it
var wax_pass = gfx::Pipeline { 0 };
var flame_pass = gfx::Pipeline { 0 };
var candle = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var things = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var wick = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var stick = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };

struct Stand { x: f64, z: f64, wide: f64, tall: f64, turn: f64, paint: float4 }
let STANDS = [Stand { 0.0, 0.10, 1.0, 1.0, 0.0, float4 { 0.70, 0.56, 0.38, 1.0 } },
              Stand { -0.98, -0.52, 0.92, 0.66, 2.3, float4 { 0.62, 0.10, 0.055, 1.0 } },
              Stand { 0.92, -0.42, 1.10, 0.46, 4.1, float4 { 0.10, 0.27, 0.29, 1.0 } }];

fn build() {
    wax_pass = tabletop::solid_shader(WAX_VS, WAX_FS);
    flame_pass = tabletop::shader(SCREEN_VS, FLAME_FS, gfx::PipelineDesc { blend: gfx::BLEND_ADD, .. });
    candle = tabletop::grid_mesh(ROUND, ROWS + CUP, true);
    tabletop::shape_begin();
    let dish = [double2 { 0.0, 0.0 }, double2 { 0.0, 0.42 }, double2 { 0.015, 0.47 }, double2 { 0.075, 0.555 }, double2 { 0.095, 0.56 }, double2 { 0.085, 0.53 }, double2 { 0.035, 0.45 }, double2 { 0.03, 0.0 }];
    for s, i in STANDS { tabletop::add_lathe(double3 { s.x, 0.0, s.z }, double3 { 0.0, 1.0, 0.0 }, dish[..], i, 56, 1.0, 3); }
    // A box of matches and a few used ones.
    tabletop::add_box(double3 { 1.22, 0.085, 0.88 }, double3 { 0.27, 0.085, 0.17 }, 0.012, 3);
    tabletop::add_box(double3 { 1.22, 0.085, 0.88 }, double3 { 0.274, 0.062, 0.174 }, 0.006, 4);
    for k in 2 {
        let a = double3 { -1.20 + 0.18 * k, 0.018, 0.92 - 0.10 * k };
        let b = a + double3 { 0.36, 0.0, 0.12 + 0.12 * k };
        tabletop::add_rod(a, b, 0.016, 5, 8);
        tabletop::add_ball(b, double3 { 0.028, 0.024, 0.028 }, 6, 8, 12);
    }
    things = tabletop::bake();
    tabletop::shape_begin();
    tabletop::add_lathe(double3_0, double3 { 0.06, 1.0, 0.02 }, [double2 { -0.05, 0.014 }, double2 { 0.10, 0.013 }, double2 { 0.125, 0.008 }, double2 { 0.13, 0.0 }][..], 0, 10);
    wick = tabletop::bake();
    tabletop::shape_begin();
    tabletop::add_rod(double3_0, double3 { 0.0, 1.1, 0.0 }, 0.019, 1, 8);
    tabletop::add_ball(double3 { 0.0, 0.0, 0.0 }, double3 { 0.034, 0.045, 0.034 }, 0, 10, 14);
    stick = tabletop::bake();
}

fn send_candle(time: f64) {
    let s = firm();
    let l = runny();
    let w = warmth();
    let verts .= tabletop::verts;
    verts.clear();
    for j in ROWS + CUP {
        let row = min(j, ROWS - 1);
        for i in ROUND {
            let k = row * ROUND + i;
            let a = i * 2 * PI / ROUND;
            // Take the neighbours into account, so that no single spot sticks out.
            let above = min(row + 1, ROWS - 1) * ROUND + i;
            let below = max(row - 1, 0) * ROUND + i;
            let one = row * ROUND + (i + 1) % ROUND;
            let two = row * ROUND + (i + ROUND - 1) % ROUND;
            var r = CORE + 0.32 * (s[k] + l[k]) + 0.17 * (s[above] + l[above] + s[below] + l[below] + s[one] + l[one] + s[two] + l[two]);
            var y = 0.03 + j * TALL / ROWS;
            var wet = l[k];
            var hot = w[k];
            if j >= ROWS {
                // Over the rim and down into the pool of melted wax.
                let u = (j - ROWS + 1) / (CUP as f64);
                let rim = CORE + SKIN;
                r = if j == ROWS + CUP - 1 { 0.0 } else { mix_value(rim - 0.012, 0.0, u * 1.0) };
                y = 0.03 + TALL + 0.016 * sin(min(1.0, u * 3.2) * PI) * (1 + 0.6 * sin(a * 2 + 1) * sin(a * 3)) - 0.055 * tabletop::ramp(u, 0.12, 0.42);
                wet = if u > 0.4 { 0.05 } else { 0.0 };
                hot = 1;
                if u > 0.4 { y += 0.002 * sin(a * 3 + time * 3) * (1 - u); }
            }
            verts.push(tabletop::Vert { tabletop::four(r * sin(a), y, r * cos(a), wet), tabletop::four(0, 0, 0, hot) });
        }
    }
    tabletop::grid_normals(verts[..], ROUND, ROWS + CUP, true);
    tabletop::send(candle);
}

struct Look { flame: float4, paint: float4, look: float4, spark: float4 }
struct Flames { flames: float4[4], clock: float4 }

fn place_of(s: Stand) -> gfx::mat4 {
    let c = cos(s.turn) * s.wide;
    let n = sin(s.turn) * s.wide;
    return gfx::mat4 { tabletop::four(c, 0, -n, 0), tabletop::four(0, s.tall, 0, 0), tabletop::four(n, 0, c, 0), tabletop::four(s.x, 0.02, s.z, 1) };
}
fn flame_of(s: Stand) -> double3 { double3 { s.x + 0.012, 0.05 + (TALL + 0.03) * s.tall + 0.06, s.z } }
fn flicker(t: f64, n: f64) -> f64 { 1 + 0.05 * sin(t * 11.3 + n * 2) * sin(t * 7.1 + n) + 0.04 * sin(t * 3.7 + n * 5) }

export "candle-wax" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if wax_pass.id == 0 { build(); }
    heat = number_control("heat", 0.5);
    cools = toggle("cools");

    let eye = double3 { 0.35 * sin(time * 0.25), 1.70, 3.60 };
    let cam = tabletop::camera(eye, double3 { 0.0, 0.76, 0.0 }, 0.300);
    let look = tabletop::ray(cam, px, py);
    let pressing = hover && pointer_down();
    // The match stays just in front of the big candle.
    let u = eye.x * look.x + (eye.z - 0.10) * look.z;
    let flat = look.x * look.x + look.z * look.z;
    let away = eye.x * eye.x + (eye.z - 0.10) * (eye.z - 0.10) - 0.43 * 0.43;
    let under = u * u - flat * away;
    let touch = eye + look * (if under > 0 { (-u - sqrt(under)) / flat } else { -u / flat });

    let steps, reset = tabletop::advance(time, dt, LOOP, pressing, 9.0, 1.0 / 60.0);
    if reset { new_candle(); }
    for i in steps {
        let t = tabletop::script_time();
        if tabletop::someone_plays() {
            let to = double3 { touch.x, clamp(touch.y, 0.12, TALL - 0.08), touch.z - 0.10 };
            if pressing { match_at = if match_on < 0.1 { to } else { match_at + (to - match_at) * 0.3 }; }
            match_on = clamp(match_on + (if pressing { 0.15 } else { -0.08 }), 0.0, 1.0);
        } else {
            // Late in the script, a match draws a slow curve down the front.
            let k = clamp((t - 8.2) / 5.2, 0.0, 1.0);
            let a = 0.55 - 1.05 * k;
            match_at = double3 { 0.43 * sin(a), 0.98 - 0.30 * k + 0.12 * sin(k * 9), 0.43 * cos(a) };
            match_on = tabletop::ramp(t, 7.8, 8.2) - tabletop::ramp(t, 13.4, 13.8);
        }
        step();
        tabletop::step_script(1.0 / 60.0);
    }
    send_candle(time);

    let bright = flicker(time, 0);
    let main = flame_of(STANDS[0]);
    tabletop::begin(cam, tabletop::Light { toward: double3 { -0.85, 0.62, 0.30 }, sun: 0.30, sky: 0.17, colour: double3 { 0.55, 0.72, 1.0 }, lamp: double4 { main.x, main.y + 0.12, main.z + 0.35, 1.15 * bright } }, tabletop::WALNUT, time, -2.4);
    let brass = float4 { 0.78, 0.50, 0.20, 1.75 };
    let paints = [brass, brass, brass, float4 { 0.30, 0.055, 0.035, 0.1 }, float4 { 0.55, 0.42, 0.22, 0.0 }, float4 { 0.50, 0.33, 0.17, 0.0 }, float4 { 0.03, 0.025, 0.02, 0.0 }, float4_0];
    let burnt = [float4 { 0.02, 0.014, 0.012, 0.0 }, float4 { 0.62, 0.42, 0.22, 0.0 }, float4_0, float4_0, float4_0, float4_0, float4_0, float4_0];
    let held = double3 { match_at.x, match_at.y, match_at.z + 0.10 };
    let grip = tabletop::stand(held + double3 { 0.07, -0.03, 0.10 }, double3 { 0.62, -0.42, 0.75 }, double3 { 0.0, 1.0, 0.0 }, 1.0);
    let shown = match_on > 0.05;
    for m in 2 {
        let onto = tabletop::shadow_begin(m);
        tabletop::draw_solid(things, onto, paints, false);
        for s in STANDS { tabletop::draw_solid(candle, onto, paints, false, place_of(s)); }
        tabletop::shadow_end();
    }
    tabletop::shadow_begin(2);
    tabletop::shadow_end();
    let onto = tabletop::picture_begin();
    tabletop::draw_solid(things, onto, paints, true);
    for s in STANDS { tabletop::draw_solid(wick, onto, burnt, true, gfx::translate(tabletop::slim(flame_of(s) + double3 { -0.012, -0.09, 0.0 }))); }
    if shown { tabletop::draw_solid(stick, onto, burnt, true, grip); }
    gfx::bind(wax_pass);
    tabletop::maps();
    for s, i in STANDS {
        let f = flame_of(s);
        let own = place_of(s);
        tabletop::share();
        gfx::uniforms(gfx::VERTEX, 1, tabletop::Place { own, onto });
        gfx::uniforms(gfx::FRAGMENT, 1, Look { tabletop::wide(f, flicker(time, i * 3)), s.paint, tabletop::four(tabletop::on("glow"), tabletop::on("warmth"), 0, 0),
            tabletop::wide(held + double3 { 0.05, 0.04, 0.06 }, match_on) });
        tabletop::draw_mesh(candle);
    }
    gfx::bind(flame_pass);
    var fires = Flames { [float4_0; 4], tabletop::four(time, 0, 0, 0) };
    for s, i in STANDS {
        let p = tabletop::spot(cam, flame_of(s));
        let far = dot(flame_of(s) - eye, cam.ahead) * cam.zoom;
        fires.flames[i] = tabletop::four(p.x / 160, p.y / 100, 0.30 / far / 2, flicker(time, i * 3));
    }
    if shown {
        let at = held + double3 { 0.07, -0.02, 0.10 };
        let p = tabletop::spot(cam, at);
        fires.flames[3] = tabletop::four(p.x / 160, p.y / 100, 0.19 / (dot(at - eye, cam.ahead) * cam.zoom) / 2, match_on);
    }
    gfx::uniforms(gfx::FRAGMENT, 0, fires);
    gfx::draw(3);
    tabletop::finish();
}
