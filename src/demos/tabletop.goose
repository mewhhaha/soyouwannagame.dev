namespace tabletop;
import stage;
import std;
import math;
import vec;
import gfx;

// The table, the light and the camera that the lessons on physical materials share.
// Each lesson brings its own material: how it moves, and the shader that makes it look real.

// ---- the clock ----
let TICK = 1.0 / 120.0;
struct Run { sim: f64 = 0, spare: f64 = 0, start: f64 = 0, last: f64 = 0, idle: f64 = 0, live: bool = false, begun: bool = false }
var run = Run {};

// How many fixed steps to take this frame, and whether to start over first. With nobody touching the
// picture, a script plays in a loop. A touch stops the script and keeps what is there. It starts
// over after `rest` quiet seconds.
fn advance(time: f64, dt: f64, loop_len: f64, touching: bool, rest: f64 = 7.0, step: f64 = 1.0 / 120.0) -> i64, bool {
    var reset = !run.begun;
    run.begun = true;
    // A jump in time is someone moving the time bar.
    let jumped = dt == 0 && abs(time - run.last) > 0.001;
    run.last = time;
    if jumped { run.live = false; run.start = 0; reset = reset || time < run.sim; }
    if touching && !jumped {
        if !run.live { run.live = true; run.spare = 0; }
        run.idle = 0;
    } else if run.live {
        run.idle += dt;
        if run.idle > rest { run.live = false; run.start = time; reset = true; }
    }
    if run.live {
        run.spare += dt;
        let n = min(floor(run.spare / step), 12.0);
        run.spare = max(0.0, run.spare - n * step);
        return n as i64, reset;
    }
    let target = (time - run.start) % loop_len;
    if target + 0.000001 < run.sim { reset = true; }
    if reset { run.sim = 0; }
    let n = floor((target - run.sim) / step + 0.000001);
    return n as i64, reset;
}
// Seconds into the script. It stands still while someone plays.
fn script_time() -> f64 { run.sim }
fn step_script(step: f64 = 1.0 / 120.0) { if !run.live { run.sim += step; } }
fn someone_plays() -> bool { run.live }

// 0 before `from`, 1 after `to`, and a soft ramp between.
fn ramp(t: f64, from: f64, to: f64) -> f64 {
    let k = clamp((t - from) / (to - from), 0.0, 1.0);
    return k * k * (3 - 2 * k);
}
fn wide(v: double3, w: f64) -> float4 { float4 { v.x as f32, v.y as f32, v.z as f32, w as f32 } }
fn slim(v: double3) -> float3 { float3 { v.x as f32, v.y as f32, v.z as f32 } }
fn four(x: f64, y: f64, z: f64, w: f64) -> float4 { float4 { x as f32, y as f32, z as f32, w as f32 } }
fn on(name: const u8[:]) -> f64 { if toggle(name) { 1.0 } else { 0.0 } }
fn chance(i: f64) -> f64 { let v = sin(i * 127.1 + 31.7) * 43758.5453; return v - floor(v); }

// ---- the camera ----
struct Camera { eye: double3, ahead: double3, right: double3, up: double3, zoom: f64 }
fn camera(eye: double3, target: double3, zoom: f64) -> Camera {
    let ahead = normalize(target - eye);
    let right = normalize(cross(ahead, double3 { 0.0, 1.0, 0.0 }));
    return Camera { eye, ahead, right, cross(right, ahead), zoom };
}
// The direction from the camera through a spot on the stage.
fn ray(c: Camera, x: f64, y: f64) -> double3 {
    return normalize(c.ahead + c.right * ((x / 80 - 1) * c.zoom * 1.6) + c.up * ((1 - y / 50) * c.zoom));
}
// Where a point in the scene lands on the stage.
fn spot(c: Camera, p: double3) -> double2 {
    let d = p - c.eye;
    let z = dot(d, c.ahead) * c.zoom;
    return double2 { 80 + 50 * dot(d, c.right) / z, 50 - 50 * dot(d, c.up) / z };
}

// ---- the scene, as every shader sees it ----
struct Scene {
    view: gfx::mat4, sun: gfx::mat4, sky: gfx::mat4,
    eye: float4,      // position, seconds
    toward: float4,   // direction of the sun, its strength
    right: float4, up: float4, ahead: float4,
    warm: float4,     // colour of the sun, strength of the sky
    lamp: float4,     // a small flame: position, strength
    set: float4,      // kind of table, where the wall stands, darkness of see-through shadows
}
let BLOCK = """
        mat4 view;
        mat4 sun;
        mat4 sky;
        vec4 eye;
        vec4 toward;
        vec4 right;
        vec4 up;
        vec4 ahead;
        vec4 warm;
        vec4 lamp;
        vec4 set_up;
    };
""";
let VERT_HEAD = """
    #version 450
    layout(set = 1, binding = 0) uniform Scene {
""";
let FRAG_HEAD = """
    #version 450
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2DShadow sun_map;
    layout(set = 2, binding = 1) uniform sampler2D sky_map;
    layout(set = 3, binding = 0) uniform Scene {
""";
let TOOLS = """
    float hash(vec2 p) {
        vec3 q = fract(vec3(p.xyx) * 0.1031);
        q += dot(q, q.yzx + 33.33);
        return fract((q.x + q.y) * q.z);
    }
    // An even scatter of turns from pixel to pixel, which the edge smoothing blends away.
    float speckle() { return fract(52.98 * fract(dot(gl_FragCoord.xy, vec2(0.0671, 0.00584)))); }
    float noise(vec2 p) {
        vec2 i = floor(p), f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + 1.0), f.x), f.y);
    }
    float fbm(vec2 p) {
        float sum = 0.0, size = 0.5;
        for (int i = 0; i < 4; i++) { sum += size * noise(p); p = p * 2.03 + 11.7; size *= 0.5; }
        return sum;
    }
    // Squeeze bright light into what a screen can show.
    vec3 film(vec3 x) {
        x = clamp(x * (2.51 * x + 0.03) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
        return pow(x, vec3(1.0 / 2.2));
    }
    vec3 unfilm(vec3 c) {
        c = pow(min(c, 0.985), vec3(2.2));
        vec3 a = 2.51 - 2.43 * c, b = 0.03 - 0.59 * c;
        return (-b + sqrt(b * b + 4.0 * a * 0.14 * c)) / (2.0 * a);
    }
    // Light from a flame fades with distance. It is a little brighter than it should be far away.
    vec3 lamplight(vec3 p, vec3 n) {
        vec3 d = lamp.xyz - p;
        float r = length(d);
        return vec3(1.0, 0.46, 0.13) * lamp.w * max(dot(n, d) / r, 0.0) / (0.25 + r * r);
    }
    vec3 sunshine() { return warm.rgb * toward.w; }
    vec3 skylight() { return vec3(0.60, 0.72, 0.92) * warm.w; }

    float sunlight(vec3 p) {
        vec4 s = sun * vec4(p, 1.0);
        vec3 q = vec3(s.xy * vec2(0.5, -0.5) + 0.5, s.z - 0.0022);
        float a = speckle() * 6.283, sum = 0.0;
        for (int i = 0; i < 12; i++) {
            float r = sqrt((float(i) + 0.5) / 12.0) * 0.0046;
            sum += texture(sun_map, vec3(q.xy + r * vec2(cos(a), sin(a)), q.z));
            a += 2.4;
        }
        return sum / 12.0;
    }
    // How much sky a point sees: look down from above and count what sticks up nearby.
    float open_sky(vec3 p) {
        vec4 s = sky * vec4(p, 1.0);
        vec2 q = s.xy * vec2(0.5, -0.5) + 0.5;
        float a = speckle() * 6.283, hidden = 0.0;
        for (int i = 0; i < 16; i++) {
            float r = 0.03 + 0.55 * float(i) / 16.0;
            float top = (s.z - texture(sky_map, q + r / 7.0 * vec2(cos(a), sin(a))).r) * 4.0;
            hidden += clamp((top - 0.03) / (r + 0.05), 0.0, 1.4);
            a += 2.4;
        }
        return exp(-hidden / 16.0 * 1.6);
    }
    // What a shiny thing mirrors: a dim warm room, a tall window with panes and a long lamp.
    vec3 room(vec3 d, float blur) {
        float b = 0.012 + blur;
        vec3 col = mix(vec3(0.10, 0.065, 0.045), vec3(0.24, 0.23, 0.25), smoothstep(-0.3, 0.9, d.y));
        col += vec3(0.20, 0.11, 0.05) * smoothstep(0.1, -0.7, d.y);
        vec3 w = normalize(vec3(toward.x, max(toward.y * 0.8, 0.35), toward.z));
        vec3 x = normalize(cross(w, vec3(0, 1, 0))), y = cross(x, w);
        float ahead_of = dot(d, w);
        if (ahead_of > 0.0) {
            vec2 q = vec2(dot(d, x), dot(d, y)) / ahead_of;
            float pane = smoothstep(0.42 + b, 0.42 - b, abs(q.x)) * smoothstep(0.58 + b, 0.58 - b, abs(q.y));
            float bars = smoothstep(0.018 - b, 0.018 + b, abs(q.x)) * smoothstep(0.018 - b, 0.018 + b, abs(abs(q.y) - 0.2));
            col += pane * mix(1.0, bars, 0.85 / (1.0 + blur * 9.0)) * vec3(1.0, 0.93, 0.82) * 5.0 * toward.w / 2.35;
        }
        float strip = smoothstep(0.07 + b, 0.07 - b, abs(d.z + 0.45)) * smoothstep(0.75 + b, 0.75 - b, abs(d.x - 0.25)) * smoothstep(0.1, 0.4, d.y);
        col += strip * vec3(0.65, 0.80, 1.0) * 1.3 * warm.w;
        return col;
    }
""";

let TABLE_FS = embed_shader("frag", FRAG_HEAD, BLOCK, TOOLS, """
    layout(location = 0) in vec2 uv;
    layout(set = 2, binding = 2) uniform sampler2DShadow thin_map;

    float walnut(vec3 p, out vec3 paint) {
        float board = floor(p.z / 0.92 + 0.35), edge = abs(fract(p.z / 0.92 + 0.35) - 0.5);
        vec2 g = vec2(p.x * 0.55 + board * 13.0, p.z * 5.0);
        g.y += 1.7 * fbm(vec2(p.x * 0.5 + board * 5.0, p.z * 1.6));
        float grain = fbm(g * vec2(1.0, 2.0)), pore = noise(vec2(p.x * 5.0, p.z * 130.0));
        float rings = 0.5 + 0.5 * sin(g.y * 7.0 + 3.0 * grain);
        paint = mix(vec3(0.17, 0.078, 0.036), vec3(0.34, 0.175, 0.085), 0.35 * rings + 0.65 * grain);
        paint *= 0.90 + 0.10 * hash(vec2(board, 3.0)) + 0.10 * pore;
        paint *= 1.0 - 0.7 * smoothstep(0.490, 0.498, edge);
        return 0.55 + 0.5 * grain;
    }
    float slate(vec3 p, out vec3 paint) {
        float big = fbm(p.xz * 1.7), fine = fbm(p.xz * 23.0);
        paint = mix(vec3(0.050, 0.058, 0.070), vec3(0.105, 0.115, 0.130), big) * (0.75 + 0.5 * fine);
        paint += 0.06 * smoothstep(0.80, 0.86, noise(p.xz * vec2(90.0, 11.0))) * big;
        return 0.35 + 0.5 * big;
    }
    float linen(vec3 p, out vec3 paint) {
        vec2 q = p.xz * 46.0;
        float weave = 0.5 + 0.25 * sin(q.x * 3.14) * sin(q.y * 3.14) + 0.25 * noise(q * vec2(0.3, 2.0)) + 0.25 * noise(q * vec2(2.0, 0.3));
        paint = vec3(0.40, 0.36, 0.31) * (0.62 + 0.40 * weave);
        vec2 stripe = abs(fract(p.xz * 0.62 + vec2(0.2, 0.33)) - 0.5);
        paint = mix(paint, paint * vec3(0.32, 0.50, 0.62), 0.75 * smoothstep(0.452, 0.458, stripe.y) + 0.35 * smoothstep(0.415, 0.42, stripe.y) * smoothstep(0.435, 0.43, stripe.y));
        return 0.0;
    }
    float bench(vec3 p, out vec3 paint) {
        float shine = walnut(p * vec3(1.0, 1.0, 0.8) + 7.0, paint);
        paint = mix(paint * 1.7, vec3(dot(paint, vec3(1.1))), 0.35);
        paint *= 0.55 + 0.6 * fbm(p.xz * 3.1);
        // Years of cuts and spilled paint.
        paint = mix(paint, vec3(0.46, 0.40, 0.33), 0.45 * smoothstep(0.76, 0.82, noise(p.xz * vec2(3.0, 120.0) + 4.0)));
        return 0.3 * shine;
    }

    void main() {
        vec2 s = (uv - 0.5) * vec2(2.0, -2.0);
        vec3 d = normalize(ahead.xyz + right.xyz * s.x + up.xyz * s.y);
        float down = d.y < -0.0001 ? -eye.y / d.y : 1e6, back = d.z < -0.0001 ? (set_up.y - eye.z) / d.z : 1e6;
        vec3 col;
        if (back < down) {
            // A plain painted wall, a little out of focus.
            vec3 p = eye.xyz + d * back;
            vec3 paint = set_up.x > 3.5 ? vec3(0.055, 0.060, 0.085) : set_up.x > 2.5 ? vec3(0.13, 0.16, 0.17) : set_up.x > 1.5 ? vec3(0.42, 0.33, 0.27) : set_up.x > 0.5 ? vec3(0.13, 0.18, 0.22) : vec3(0.20, 0.13, 0.09);
            paint *= 0.90 + 0.2 * fbm(p.xy * 1.3);
            vec2 w = vec2(p.x * 0.62 - 0.5 + 0.3 * p.y, p.y * 0.62 - 0.95);
            float bars = smoothstep(0.0, 0.16, abs(w.x)) * smoothstep(0.0, 0.16, abs(w.y));
            float pane = bars * smoothstep(1.05, 0.7, abs(w.x)) * smoothstep(1.0, 0.7, abs(w.y));
            col = paint * (sunshine() * (0.16 + 0.75 * pane) + skylight() * (0.45 + 0.4 * smoothstep(0.0, 1.6, p.y)));
            col *= 0.55 + 0.45 * smoothstep(0.0, 0.5, p.y);
            col += paint * lamplight(p, vec3(0.0, 0.0, 1.0));
        } else {
            vec3 p = eye.xyz + d * down, paint;
            float glossy = set_up.x > 2.5 ? bench(p, paint) : set_up.x > 1.5 ? linen(p, paint) : set_up.x > 0.5 ? slate(p, paint) : walnut(p, paint);
            float open = sunlight(p + vec3(0.0, 0.004, 0.0));
            vec4 q = sun * vec4(p, 1.0);
            // See-through things take only part of the light away.
            float a = speckle() * 6.283, thin = 0.0;
            for (int i = 0; i < 6; i++) {
                thin += texture(thin_map, vec3(q.xy * vec2(0.5, -0.5) + 0.5 + 0.0022 * vec2(cos(a), sin(a)), q.z - 0.002)) / 6.0;
                a += 2.4;
            }
            open *= mix(1.0, thin, set_up.z);
            float seen = open_sky(p);
            vec2 w = vec2(p.x * 0.80 + p.z * 0.45, p.z * 0.9 - p.x * 0.28);
            float bars = smoothstep(0.03, 0.16, abs(w.x + 1.75)) * smoothstep(0.03, 0.16, abs(w.y + 1.65));
            float pane = mix(0.45, 1.0, bars) * smoothstep(3.4, 2.6, abs(w.x)) * smoothstep(-3.6, -2.7, w.y);
            col = paint * (sunshine() * toward.y * open * mix(0.25, 1.0, pane) + skylight() * 0.9 * seen);
            col += paint * lamplight(p, vec3(0.0, 1.0, 0.0)) * mix(0.35, 1.0, seen);
            float shine = pow(1.0 + d.y, 4.0) * glossy;
            col += vec3(0.85, 0.90, 1.0) * shine * 0.5 * seen * warm.w;
            if (set_up.y > -50.0) col *= mix(1.0, 0.55, smoothstep(0.9, 0.0, p.z - set_up.y));
        }
        col = film(col) * (1.0 - 0.13 * dot(s, s));
        color = vec4(col + (hash(gl_FragCoord.xy + 3.0) - 0.5) / 255.0, 1.0);
    }
""");

// ---- solids: plates, tools, stands ----
// Every corner carries the number of its paint. A paint is a colour and how glossy it is.
let SOLID_VS = embed_shader("vert", VERT_HEAD, BLOCK, """
    layout(location = 0) in vec4 at;       // position, paint
    layout(location = 1) in vec4 facing;   // normal, distance along the shape
    layout(set = 1, binding = 1) uniform Place { mat4 place; mat4 onto; };
    layout(location = 0) out vec3 world;
    layout(location = 1) out vec3 normal;
    layout(location = 2) out vec4 local;
    layout(location = 3) flat out int paint_number;
    void main() {
        world = (place * vec4(at.xyz, 1.0)).xyz;
        normal = mat3(place) * facing.xyz;
        local = vec4(at.xyz, facing.w);
        paint_number = int(at.w + 0.5);
        gl_Position = onto * vec4(world, 1.0);
    }
""");
let SOLID_FS = embed_shader("frag", FRAG_HEAD, BLOCK, TOOLS, """
    layout(location = 0) in vec3 world;
    layout(location = 1) in vec3 normal;
    layout(location = 2) in vec4 local;
    layout(location = 3) flat in int paint_number;
    layout(set = 3, binding = 1) uniform Paints { vec4 paints[8]; };
    void main() {
        vec3 n = normalize(normal), v = normalize(eye.xyz - world), l = toward.xyz;
        if (dot(n, v) < 0.0) n = -n;
        vec4 paint = paints[paint_number];
        // A gloss above 1 is metal, below 0 is wood.
        bool wood = paint.a < 0.0, metal = paint.a > 1.0;
        float gloss = metal ? paint.a - 1.0 : abs(paint.a);
        if (wood) {
            float g = noise(vec2(atan(local.x, local.z) * 3.0 + local.y, local.y * 3.0) * vec2(5.0, 1.0));
            paint.rgb *= 0.72 + 0.5 * g * noise(local.xz * vec2(60.0, 9.0) + local.y * 4.0) + 0.2 * g;
        } else paint.rgb *= 0.93 + 0.14 * fbm(local.xz * 9.0 + local.y * 7.0);
        float open = sunlight(world + n * 0.02), seen = open_sky(world + n * 0.03);
        vec3 col = paint.rgb * (sunshine() * max(dot(n, l), 0.0) * open + skylight() * (0.62 + 0.38 * n.y) * seen);
        col += paint.rgb * warm.rgb * 0.12 * toward.w * (0.5 - 0.5 * n.y);
        col += paint.rgb * lamplight(world, n) * mix(0.4, 1.0, seen);
        float edge = pow(1.0 - max(dot(n, v), 0.0), 5.0), rough = (1.0 - gloss) * 0.4;
        vec3 mirror = room(reflect(-v, n), rough) * mix(0.35, 1.0, seen);
        if (metal) col = col * 0.12 + mirror * paint.rgb;
        else col += mirror * (0.04 + 0.7 * edge) * gloss;
        vec3 h = normalize(l + v);
        col += sunshine() * (metal ? paint.rgb : vec3(1.0)) * pow(max(dot(n, h), 0.0), mix(12.0, 260.0, gloss)) * gloss * open * 0.9;
        if (lamp.w > 0.0) {
            vec3 g = normalize(normalize(lamp.xyz - world) + v);
            col += lamplight(world, n) * (metal ? paint.rgb * 9.0 : vec3(1.5)) * pow(max(dot(n, g), 0.0), mix(12.0, 160.0, gloss)) * gloss;
        }
        color = vec4(film(col), 1.0);
    }
""");
let DEPTH_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) out vec4 color;
    void main() { color = vec4(0.0); }
""");
let COPY_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    layout(set = 2, binding = 0) uniform sampler2D picture;
    void main() { color = texture(picture, uv); }
""");

struct Vert { p: float4, n: float4 }
// Every growable list in a lesson takes a slice of the page's memory, so the lessons share these.
var verts: Vert[>..] = [];
var order: u32[>..] = [];
var cells: f64[>..] = [];
var spots: double3[>..] = [];
struct Mesh { points: gfx::Buffer, order: gfx::Buffer, count: i64 }
struct Place { place: gfx::mat4, onto: gfx::mat4 }

// Join a grid of points into triangles. A wrapped grid closes on itself sideways.
fn grid_order(across: i64, down: i64, wrap: bool, first: i64 = 0) {
    let last = if wrap { across } else { across - 1 };
    for j in down - 1 {
        for i in last {
            let a = first + j * across + i;
            let b = first + j * across + (i + 1) % across;
            for k in [a, b, a + across, b, b + across, a + across] { order.push(k as u32); }
        }
    }
}
// Tilt every point of a grid by its four neighbours.
fn grid_normals(v: Vert[:], across: i64, down: i64, wrap: bool) {
    for j in down {
        let above = max(j - 1, 0) * across;
        let below = min(j + 1, down - 1) * across;
        for i in across {
            let l = if i > 0 { i - 1 } else if wrap { across - 1 } else { 0 };
            let r = if i < across - 1 { i + 1 } else if wrap { 0 } else { i };
            let a = v[j * across + r].p - v[j * across + l].p;
            let b = v[below + i].p - v[above + i].p;
            let x = b.y * a.z - b.z * a.y;
            let y = b.z * a.x - b.x * a.z;
            let z = b.x * a.y - b.y * a.x;
            let size = sqrt(x * x + y * y + z * z) + 0.0000000001 as f32;
            let at .= v[j * across + i];
            at.n = float4 { x / size, y / size, z / size, at.n.w };
        }
    }
}
fn grid_mesh(across: i64, down: i64, wrap: bool, vert_size: i64 = 32) -> Mesh {
    order.clear();
    grid_order(across, down, wrap);
    return Mesh { gfx::buffer(gfx::BUFFER_VERTEX, across * down * vert_size, []), gfx::index_buffer(bytes_of(order[..])), order.len };
}

// Shapes are gathered in `verts` and `order`, then sent to the graphics card once.
fn shape_begin() {
    verts.clear();
    order.clear();
}
fn bake() -> Mesh {
    return Mesh { gfx::vertex_buffer(bytes_of(verts[..])), gfx::index_buffer(bytes_of(order[..])), order.len };
}
// Send this frame's points of a moving grid.
fn send(m: Mesh) { gfx::update_buffer(m.points, bytes_of(verts[..])); }
// Turn an outline round an axis, as on a lathe. The outline lists distance along and radius.
fn add_lathe(base: double3, axis: double3, outline: const double2[:], paint: i64, sides: i64 = 40, squash: f64 = 1.0, fine: i64 = 1) {
    let up = normalize(axis);
    let x = normalize(cross(up, if abs(up.y) > 0.9 { double3 { 0.0, 0.0, 1.0 } } else { double3 { 0.0, 1.0, 0.0 } }));
    let z = cross(up, x);
    let first = verts.len;
    let last = outline.len - 1;
    let rows = last * fine + 1;
    for j in rows {
        // `fine` cuts each stretch into smaller ones that bend smoothly.
        let k = j / fine;
        let u = (j % fine) / (fine as f64);
        let a0 = outline[max(k - 1, 0)];
        let b0 = outline[k];
        let c0 = outline[min(k + 1, last)];
        let d0 = outline[min(k + 2, last)];
        let o = b0 + ((c0 - a0) + ((a0 * 2.0 - b0 * 5.0 + c0 * 4.0 - d0) + (b0 * 3.0 - a0 - c0 * 3.0 + d0) * u) * u) * (0.5 * u);
        let slope = c0 - a0 + ((a0 * 2.0 - b0 * 5.0 + c0 * 4.0 - d0) * 2.0 + (b0 * 3.0 - a0 - c0 * 3.0 + d0) * (3.0 * u)) * u;
        for i in sides {
            let a = i * 2 * PI / sides;
            let out = x * cos(a) + z * (sin(a) * squash);
            let n = normalize(x * (cos(a) * slope.x) + z * (sin(a) * slope.x / squash) - up * slope.y + up * 0.000001);
            verts.push(Vert { wide(base + up * o.x + out * o.y, paint), wide(n, o.x) });
        }
    }
    grid_order(sides, rows, true, first);
}
fn add_ball(centre: double3, size: double3, paint: i64, rows: i64 = 20, sides: i64 = 32) {
    let first = verts.len;
    for j in rows + 1 {
        let b = PI * j / rows;
        for i in sides {
            let a = i * 2 * PI / sides;
            let d = double3 { sin(b) * cos(a), -cos(b), sin(b) * sin(a) };
            verts.push(Vert { wide(centre + d * size, paint), wide(normalize(d / size), d.y) });
        }
    }
    grid_order(sides, rows + 1, true, first);
}
fn add_rod(a: double3, b: double3, r: f64, paint: i64, sides: i64 = 20) {
    let far = length(b - a);
    let e = r * 0.35;
    let outline = [double2 { 0.0, 0.0 }, double2 { 0.0, r - e }, double2 { e * 0.3, r - e * 0.3 }, double2 { e, r },
                   double2 { far - e, r }, double2 { far - e * 0.3, r - e * 0.3 }, double2 { far, r - e }, double2 { far, 0.0 }];
    add_lathe(a, b - a, outline[..], paint, sides);
}
// A box with worn edges.
fn add_box(centre: double3, half: double3, round: f64, paint: i64) {
    for f in 6 {
        let k = f % 3;
        let s = if f < 3 { 1.0 } else { -1.0 };
        let first = verts.len;
        let spots = [-1.0, -0.999, 0.999, 1.0];
        for j in 4 {
            for i in 4 {
                let u = spots[i];
                let v = spots[j] * s;
                let raw = if k == 0 { double3 { s, u, v } } else if k == 1 { double3 { v, s, u } } else { double3 { u, v, s } };
                // The inner square is flat. The outer ring is pulled back to round the edge off.
                let rim = double3 { if k != 0 && abs(raw.x) == 1 { raw.x } else { 0.0 }, if k != 1 && abs(raw.y) == 1 { raw.y } else { 0.0 }, if k != 2 && abs(raw.z) == 1 { raw.z } else { 0.0 } };
                let side = if k == 0 { double3 { s, 0.0, 0.0 } } else if k == 1 { double3 { 0.0, s, 0.0 } } else { double3 { 0.0, 0.0, s } };
                let inner = double3 { copysign(1.0, raw.x), copysign(1.0, raw.y), copysign(1.0, raw.z) } * (half - double3 { round, round, round });
                let n = normalize(side + rim);
                verts.push(Vert { wide(centre + inner + n * round, paint), wide(n, raw.x) });
            }
        }
        grid_order(4, 4, false, first);
    }
}

// ---- drawing a frame ----
struct Kit {
    table: gfx::Pipeline, solid: gfx::Pipeline, solid_depth: gfx::Pipeline, copy: gfx::Pipeline,
    sun_map: gfx::Texture, sky_map: gfx::Texture, thin_map: gfx::Texture,
    picture: gfx::Texture, behind: gfx::Texture, depth: gfx::Texture,
    shade: gfx::Sampler, exact: gfx::Sampler, linear: gfx::Sampler,
}
var kit = Kit { gfx::Pipeline { 0 }, gfx::Pipeline { 0 }, gfx::Pipeline { 0 }, gfx::Pipeline { 0 },
    gfx::Texture { 0 }, gfx::Texture { 0 }, gfx::Texture { 0 }, gfx::Texture { 0 }, gfx::Texture { 0 }, gfx::Texture { 0 },
    gfx::Sampler { 0 }, gfx::Sampler { 0 }, gfx::Sampler { 0 } };
var scene = Scene { gfx::mat4_identity, gfx::mat4_identity, gfx::mat4_identity, float4_0, float4_0, float4_0, float4_0, float4_0, float4_0, float4_0, float4_0 };

fn shader(vs: const u8[:], fs: const u8[:], desc: gfx::PipelineDesc) -> gfx::Pipeline {
    let made = gfx::pipeline(vs, fs, desc);
    if made.id == 0 { gpu_complain(); }
    return made;
}
fn solid_shader(vs: const u8[:], fs: const u8[:]) -> gfx::Pipeline {
    return shader(vs, fs, gfx::PipelineDesc { depth_test: true, depth_write: true, .. });
}

fn build() {
    kit.table = shader(SCREEN_VS, TABLE_FS, gfx::PipelineDesc { .. });
    kit.solid = solid_shader(SOLID_VS, SOLID_FS);
    kit.solid_depth = solid_shader(SOLID_VS, DEPTH_FS);
    kit.copy = shader(SCREEN_VS, COPY_FS, gfx::PipelineDesc { .. });
    kit.sun_map = gfx::depth_target(1536, 1536);
    kit.sky_map = gfx::depth_target(512, 512);
    kit.thin_map = gfx::depth_target(1024, 1024);
    kit.picture = gfx::texture2d(960, 600, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
    kit.behind = gfx::texture2d(960, 600, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
    kit.depth = gfx::depth_target(960, 600);
    kit.shade = gfx::shadow_sampler();
    kit.exact = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
    kit.linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
}

struct Light { toward: double3 = double3 { -0.80, 0.86, 0.10 }, sun: f64 = 2.35, sky: f64 = 0.95, colour: double3 = double3 { 1.0, 0.87, 0.70 }, lamp: double4 = double4 { 0.0, 0.0, 0.0, 0.0 } }
let WALNUT = 0.0;
let SLATE = 1.0;
let LINEN = 2.0;
let BENCH = 3.0;
let NIGHT = 4.0;

// Set up the camera and the light for this frame. `wall` is how far back the wall stands.
fn begin(c: Camera, light: Light, table: f64, time: f64, wall: f64 = -99.0, thin: f64 = 0.5) {
    if kit.table.id == 0 { build(); }
    let toward = normalize(light.toward);
    let focus = float3 { 0.0, 0.4, 0.0 };
    let sun_eye = focus + slim(toward) * 5.0;
    let look = c.eye + c.ahead;
    scene = Scene {
        gfx::mul(gfx::perspective((2 * atan(c.zoom)) as f32, 1.6, 0.3, 30.0), gfx::look_at(slim(c.eye), slim(look), float3 { 0.0, 1.0, 0.0 })),
        gfx::mul(gfx::ortho(-3.2, 3.2, -3.2, 3.2, 0.5, 9.5), gfx::look_at(sun_eye, focus, float3 { 0.0, 0.0, -1.0 })),
        gfx::mul(gfx::ortho(-3.5, 3.5, -3.5, 3.5, 0.0, 4.0), gfx::look_at(float3 { 0.0, 3.5, 0.0 }, float3 { 0.0, 0.0, 0.0 }, float3 { 0.0, 0.0, -1.0 })),
        wide(c.eye, time), wide(toward, light.sun), wide(c.right * (c.zoom * 1.6), 0), wide(c.up * c.zoom, 0), wide(c.ahead, 0),
        wide(light.colour, light.sky), four(light.lamp.x, light.lamp.y, light.lamp.z, light.lamp.w), four(table, wall, thin, 0),
    };
}
fn share() {
    gfx::uniforms(gfx::VERTEX, 0, scene);
    gfx::uniforms(gfx::FRAGMENT, 0, scene);
}
fn maps() {
    gfx::bind_texture(gfx::FRAGMENT, 0, kit.sun_map, kit.shade);
    gfx::bind_texture(gfx::FRAGMENT, 1, kit.sky_map, kit.exact);
}
// The scene as the sun sees it (0), as the sky sees it (1), and the see-through things for the sun (2).
// Draw into each between shadow_begin and shadow_end. The answer is where to draw it onto.
fn shadow_begin(which: i64) -> gfx::mat4 {
    let map = if which == 0 { kit.sun_map } else if which == 1 { kit.sky_map } else { kit.thin_map };
    gfx::begin_pass(gfx::Texture { 0 }, map, float4_0);
    return if which == 1 { scene.sky } else { scene.sun };
}
fn shadow_end() { gfx::end_pass(); }

// Start the picture with the table and the wall.
fn picture_begin() -> gfx::mat4 {
    gfx::begin_pass(kit.picture, kit.depth, float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(kit.table);
    share();
    maps();
    gfx::bind_texture(gfx::FRAGMENT, 2, kit.thin_map, kit.shade);
    gfx::draw(3);
    return scene.view;
}
// See-through things need a copy of what is behind them. Everything drawn so far moves to slot 2.
fn picture_behind() {
    gfx::end_pass();
    swap(kit.picture, kit.behind);
    gfx::begin_pass(gfx::PassDesc { color: [kit.picture, gfx::Texture { 0 }, gfx::Texture { 0 }, gfx::Texture { 0 }], depth: kit.depth, clear_depth: false, .. });
    gfx::bind(kit.copy);
    gfx::bind_texture(gfx::FRAGMENT, 0, kit.behind, kit.exact);
    gfx::draw(3);
}
fn use_behind() { gfx::bind_texture(gfx::FRAGMENT, 2, kit.behind, kit.linear); }

fn draw_mesh(m: Mesh, copies: i64 = 1) {
    gfx::bind_vertex_buffer(m.points);
    gfx::bind_index_buffer(m.order, 4);
    if copies == 1 { gfx::draw_indexed(m.count); } else { gfx::draw_indexed_instanced(m.count, copies); }
}
fn draw_solid(m: Mesh, onto: gfx::mat4, paints: float4[8], lit: bool, place: gfx::mat4 = gfx::mat4_identity) {
    gfx::bind(if lit { kit.solid } else { kit.solid_depth });
    if lit { maps(); gfx::uniforms(gfx::FRAGMENT, 1, paints); }
    share();
    gfx::uniforms(gfx::VERTEX, 1, Place { place, onto });
    draw_mesh(m);
}
// Smooth the edges and show it.
fn finish() {
    gfx::end_pass();
    smooth_begin();
    gfx::end_pass();
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(smoother.effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, kit.picture, smoother.linear);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}

// ---- a fingertip, for lessons where someone touches the material ----
// It points along -Y with the tip at the origin, and its nail faces +Z.
fn add_finger() {
    var skin: double2[..40] = [];
    for k in 13 {
        let a = PI / 2 * k / 12;
        skin.push(double2 { 1.12 * (1 - cos(a)), sin(a) });
    }
    skin.append([double2 { 1.9, 1.05 }, double2 { 2.7, 1.0 }, double2 { 3.3, 1.07 }, double2 { 3.9, 1.03 }]);
    for k in 1..10 {
        let a = PI / 2 * k / 9;
        skin.push(double2 { 3.9 + 0.95 * sin(a), 1.03 * cos(a) });
    }
    add_lathe(double3_0, double3 { 0.0, 1.0, 0.0 }, skin[..], 0, 40, 0.86);
    add_ball(double3 { 0.0, 0.98, 0.42 }, double3 { 0.60, 0.80, 0.50 }, 1, 20, 28);
}
// Turn a shape so its +Y runs along `up` and its +Z leans toward `face`, then move it to `p`.
fn stand(p: double3, up: double3, face: double3, size: f64) -> gfx::mat4 {
    let y = normalize(up);
    let x = normalize(cross(y, face));
    let z = cross(x, y);
    return gfx::mat4 { wide(x * size, 0), wide(y * size, 0), wide(z * size, 0), wide(p, 1) };
}
