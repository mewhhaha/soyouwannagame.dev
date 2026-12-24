namespace honey_lesson;
import stage;
import tabletop;
import std;
import math;
import vec;
import gfx;

// Honey is a height map. Every spot remembers how deep the honey is, and passes some on to
// lower neighbours. Deep honey runs easily and a thin film hardly moves: that is all it takes.

// ---- how it moves ----
let N = 144;                 // spots along each side of the map
let HALF = 1.42;             // half the width of the map
let CELL = 2.0 * HALF / (N - 1);
let LOOP = 15.0;
let HOLD = 0.011;            // a dry spot stays dry until the honey beside it is this deep

struct Cake { x: f64, z: f64, r: f64, top: f64 }
let CAKES = [Cake { 0.02, 0.0, 1.06, 0.24 }, Cake { -0.05, 0.02, 0.99, 0.41 }, Cake { 0.04, -0.02, 0.92, 0.58 }];
let CAKE_TALL = 0.165;
let EDGE = 0.15;
let BUTTER = double3 { 0.10, 0.62, -0.10 };

let SPOTS = N * N;
// Three maps in one list: how high the food is, how deep the honey is, and what moves this step.
fn ground() -> f64[:] { tabletop::cells[..SPOTS] }
fn deep() -> f64[:] { tabletop::cells[SPOTS..2 * SPOTS] }
fn flow() -> f64[:] { tabletop::cells[2 * SPOTS..3 * SPOTS] }
var runny = 0.5;
var beat = 0;
var laid = 0.0;              // how much of the coil has been laid
var turn = 0.0;              // where the coiling stream is in its circle
var pouring = 0.0;           // 0 closed, 1 open
var over = double3_0;        // the spot under the dipper
var coil: double3[96] = [double3_0; 96];   // where the stream landed lately, newest first
var landing = double3_0;     // where the stream lands, circling round that spot

fn cake_shape(c: Cake, x: f64, z: f64) -> f64 {
    let r = hypot(x - c.x, z - c.z) + 0.018 * sin(3 * atan2(z, x) + c.top * 20);
    if r > c.r { return 0.0; }
    let k = max(0.0, (r - c.r + EDGE) / EDGE);
    return c.top - CAKE_TALL * 0.55 * (1 - sqrt(1 - min(k * k, 0.9999)));
}
fn butter_shape(x: f64, z: f64) -> f64 {
    let u = (x - BUTTER.x) * 0.92 + (z - BUTTER.z) * 0.38;
    let v = (z - BUTTER.z) * 0.92 - (x - BUTTER.x) * 0.38;
    let out = max(abs(u) - 0.17, abs(v) - 0.15);
    return if out < 0.02 { BUTTER.y + 0.075 - 0.08 * clamp(out / 0.02 + 0.6, 0.0, 1.6) } else { 0.0 };
}
fn set_the_table() {
    tabletop::cells.resize(3 * SPOTS, 0.0);
    let ground = ground();
    for j in N {
        for i in N {
            let x = -HALF + i * CELL;
            let z = -HALF + j * CELL;
            let r = hypot(x, z);
            var y = 0.055 + 0.09 * tabletop::ramp(r, 1.10, 1.42);
            for c in CAKES { y = max(y, cake_shape(c, x, z)); }
            ground[j * N + i] = max(y, butter_shape(x, z));
        }
    }
    // Fill the sharp steps between pancakes a little, or honey running down them shows the squares.
    let soft = deep();
    for round in 3 {
        for k in N..SPOTS - N { soft[k] = max(ground[k], (ground[k - 1] + ground[k + 1] + ground[k - N] + ground[k + N]) / 4); }
        for k in N..SPOTS - N { ground[k] = soft[k]; }
    }
}
fn empty() {
    let deep = deep();
    for i in SPOTS { deep[i] = 0; }
    turn = 0;
    beat = 0;
    laid = 0;
    pouring = 0;
}

fn at_spot(x: f64, z: f64) -> i64 {
    let i = clamp(((x + HALF) / CELL + 0.5) as i64, 0, N - 1);
    let j = clamp(((z + HALF) / CELL + 0.5) as i64, 0, N - 1);
    return j * N + i;
}

// Honey moves from spot a to spot b, or back. How much depends on the difference in height of
// the two surfaces, and on the depth three times over.
fn share(ground: const f64[:], deep: const f64[:], flow: f64[:], a: i64, b: i64, ease: f64) {
    let fall = ground[a] + deep[a] - ground[b] - deep[b];
    let from = if fall > 0 { a } else { b };
    let to = if fall > 0 { b } else { a };
    let depth = deep[from];
    if depth < 0.0005 || (deep[to] < 0.002 && depth < HOLD) { return; }
    // Down a steep side it creeps no faster than this, so it gathers into fat drips.
    let q = min(min(0.22, ease * depth * depth * depth) * min(abs(fall), 0.034), depth * 0.2);
    flow[from] -= q;
    flow[to] += q;
}

fn step(t: f64, open: bool) {
    let ground = ground();
    let deep = deep();
    let flow = flow();
    pouring = clamp(pouring + (if open { 0.03 } else { -0.02 }), 0.0, 1.0);
    // The falling stream is too thick to stop at once, so its foot swings round in a circle.
    turn += 0.085;
    let r = 0.082 + 0.012 * sin(t * 1.3);
    landing = double3 { over.x + r * cos(turn), 0.0, over.z + r * sin(turn) };
    landing.y = ground[at_spot(landing.x, landing.z)] + deep[at_spot(landing.x, landing.z)];
    beat += 1;
    laid = if pouring > 0.5 { min(laid + 0.5, 95.0) } else { max(0.0, laid - 1.0) };
    if beat % 2 == 0 {
        for k in 95 { coil[95 - k] = coil[94 - k]; }
    }
    coil[0] = landing;
    if pouring > 0.5 {
        let ci = ((landing.x + HALF) / CELL) as i64;
        let cj = ((landing.z + HALF) / CELL) as i64;
        for j in max(cj - 4, 0)..min(cj + 6, N) {
            for i in max(ci - 4, 0)..min(ci + 6, N) {
                let dx = -HALF + i * CELL - landing.x;
                let dz = -HALF + j * CELL - landing.z;
                deep[j * N + i] += 0.026 * exp(-(dx * dx + dz * dz) / (0.034 * 0.034));
            }
        }
    }
    let ease = 12.0 * pow(30.0, runny);
    for i in N * N { flow[i] = 0; }
    for j in N {
        for i in N {
            let k = j * N + i;
            if i < N - 1 { share(ground, deep, flow, k, k + 1, ease); }
            if j < N - 1 { share(ground, deep, flow, k, k + N, ease); }
        }
    }
    for i in N * N { deep[i] += flow[i]; }
}

// ---- how it looks ----
// Pancakes: brown and mottled where they touched the pan, pale round the side.
let FOOD_FS = embed_shader("frag", tabletop::FRAG_HEAD, tabletop::BLOCK, tabletop::TOOLS, """
    layout(location = 0) in vec3 world;
    layout(location = 1) in vec3 normal;
    layout(location = 2) in vec4 local;
    layout(location = 3) flat in int paint_number;
    void main() {
        vec3 n = normalize(normal), v = normalize(eye.xyz - world), l = toward.xyz;
        vec3 paint;
        float gloss = 0.0;
        if (paint_number == 0) {
            float spots = fbm(world.xz * 5.0 + world.y * 9.0), fine = noise(world.xz * 60.0 + world.y * 70.0);
            float r = length(world.xz);
            float baked = smoothstep(0.55, 0.95, n.y + 0.25 * (spots - 0.5));
            paint = mix(vec3(0.74, 0.47, 0.19), vec3(0.42, 0.135, 0.030), baked * (0.45 + 0.85 * spots));
            paint = mix(paint, vec3(0.74, 0.44, 0.17), 0.5 * smoothstep(0.80, 0.90, r + 0.12 * (spots - 0.5)) * baked);
            paint *= 0.86 + 0.24 * fine;
            // Small burst bubbles tilt the side.
            float e = 0.02;
            vec2 q = vec2(atan(world.z, world.x) * 30.0, world.y * 40.0);
            vec2 slope = vec2(noise(q + vec2(e, 0)) - noise(q), noise(q + vec2(0, e)) - noise(q)) / e;
            n = normalize(n + (1.0 - baked) * 0.09 * vec3(-slope.x * n.z, slope.y, slope.x * n.x));
        } else {
            paint = vec3(1.0, 0.80, 0.33);
            gloss = 0.5;
        }
        float open = sunlight(world + n * 0.02), seen = open_sky(world + n * 0.03);
        // Light goes a little way into batter and butter, so the shaded side stays warm.
        float wrap = clamp((dot(n, l) + 0.3) / 1.3, 0.0, 1.0);
        vec3 col = paint * (sunshine() * wrap * open + skylight() * (0.62 + 0.38 * n.y) * seen);
        col += paint * paint * sunshine() * 0.18;
        col += room(reflect(-v, n), 0.35) * gloss * 0.09;
        color = vec4(film(col), 1.0);
    }
""");

let HONEY_VS = embed_shader("vert", tabletop::VERT_HEAD, tabletop::BLOCK, """
    layout(location = 0) in vec4 at;       // position, depth of the honey
    layout(location = 1) in vec4 facing;
    layout(set = 1, binding = 1) uniform Place { mat4 place; mat4 onto; };
    layout(location = 0) out vec3 world;
    layout(location = 1) out vec4 normal;
    layout(location = 2) out float depth;
    void main() {
        world = (place * vec4(at.xyz, 1.0)).xyz;
        normal = vec4(mat3(place) * facing.xyz, facing.w);
        depth = at.w;
        gl_Position = onto * vec4(world, 1.0);
    }
""");
let HONEY_FS = embed_shader("frag", tabletop::FRAG_HEAD, tabletop::BLOCK, tabletop::TOOLS, """
    layout(location = 0) in vec3 world;
    layout(location = 1) in vec4 normal;
    layout(location = 2) in float depth;
    layout(set = 2, binding = 2) uniform sampler2D behind;
    layout(set = 3, binding = 1) uniform Honey { vec4 look; };   // glow, show depth
    void main() {
        if (depth < 0.0035) discard;
        vec3 n = normalize(normal.xyz), v = normalize(eye.xyz - world), l = toward.xyz;
        if (dot(n, v) < 0.0) n = -n;
        bool thread = normal.w > 0.5;
        // Bend the line of sight as it enters, and follow it to the bottom.
        vec3 bent = refract(-v, n, 1.0 / 1.49);
        float far = thread ? depth * max(dot(n, v), 0.0) : depth / max(-dot(bent, n), 0.45);
        vec4 q = view * vec4(world + bent * far, 1.0);
        vec3 under = unfilm(texture(behind, q.xy / q.w * vec2(0.5, -0.5) + 0.5).rgb);
        // Honey swallows blue first, then green. Red gets through, so deep honey turns dark amber.
        vec3 left = exp(-vec3(1.6, 7.5, 34.0) * (far + 0.004));
        float open = sunlight(world + n * 0.03), seen = open_sky(world + n * 0.03);
        // Light that entered elsewhere wanders about inside and comes out here.
        float within = 1.0 - exp(-far * 9.0);
        vec3 toward_us = vec3(0.90, 0.30, 0.012) * within * (sunshine() * (0.12 + 0.30 * open * (0.4 + 0.6 * max(dot(n, l), 0.0))) + skylight() * 0.20 * seen);
        // The far side of a drop glows, because the drop gathers the light there like a lens.
        toward_us += vec3(1.0, 0.42, 0.02) * sunshine() * open * pow(max(dot(-l, bent) * 0.5 + 0.5, 0.0), 3.0) * within * 0.35;
        vec3 col = under * left * (thread ? 0.75 : 1.0) + toward_us * look.x;
        float edge = 0.04 + 0.96 * pow(1.0 - max(dot(n, v), 0.0), 5.0);
        col = mix(col, room(reflect(-v, n), 0.02) * mix(0.5, 1.0, seen), edge);
        col += sunshine() * 3.0 * pow(max(dot(n, normalize(l + v)), 0.0), 900.0) * open;
        if (look.y > 0.5) {
            float k = clamp(depth / 0.16, 0.0, 1.0);
            col = mix(vec3(0.02, 0.10, 0.55), mix(vec3(0.05, 0.7, 0.5), vec3(1.0, 0.28, 0.02), smoothstep(0.35, 1.0, k)), smoothstep(0.0, 0.5, k));
            col *= 0.35 + 0.8 * max(dot(n, l), 0.0) + 0.2 * seen;
        }
        color = vec4(film(col), 1.0);
    }
""");

let FALL = 56;               // rings in the falling part of the stream
let RINGS = 56 + 95;         // and with the coils it has just laid down
let SIDES = 14;
let TIP = 1.50;              // the dipper hangs this high
var food_pass = gfx::Pipeline { 0 };
var honey_pass = gfx::Pipeline { 0 };
var pool = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var thread = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var plate = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var food = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var dipper = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var coat = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
let TILT = double3 { 0.52, 0.80, -0.30 };

fn groove(y: f64) -> f64 { 0.055 + 0.135 * sqrt(max(0.0, 1 - (y - 0.21) * (y - 0.21) / 0.0484)) }

fn build() {
    food_pass = tabletop::solid_shader(tabletop::SOLID_VS, FOOD_FS);
    honey_pass = tabletop::solid_shader(HONEY_VS, HONEY_FS);
    set_the_table();
    pool = tabletop::grid_mesh(N, N, false);
    thread = tabletop::grid_mesh(SIDES, RINGS, true);

    tabletop::shape_begin();
    let rim = [double2 { 0.0, 0.0 }, double2 { 0.0, 0.7 }, double2 { 0.03, 0.80 }, double2 { 0.115, 1.42 }, double2 { 0.135, 1.445 },
               double2 { 0.145, 1.43 }, double2 { 0.135, 1.40 }, double2 { 0.056, 1.09 }, double2 { 0.05, 1.05 }, double2 { 0.05, 0.0 }];
    tabletop::add_lathe(double3_0, double3 { 0.0, 1.0, 0.0 }, rim[..], 0, 72);
    plate = tabletop::bake();

    tabletop::shape_begin();
    for c in CAKES {
        // The same outline as the height map, so honey and pancake meet.
        var side: double2[..100] = [];
        for k in 9 {
            let a = PI / 2 * k / 8;
            side.push(double2 { -CAKE_TALL * 0.45 * (1 + cos(a)) + CAKE_TALL * 0.0, c.r - EDGE + EDGE * sin(a) });
        }
        for k in 1..9 {
            let a = PI / 2 * k / 8;
            side.push(double2 { -CAKE_TALL * 0.55 * (1 - sin(a)), c.r - EDGE + EDGE * cos(a) });
        }
        side.push(double2 { 0.0, c.r * 0.5 });
        side.push(double2 { 0.0, 0.0 });
        let first = tabletop::verts.len;
        tabletop::add_lathe(double3 { c.x, c.top, c.z }, double3 { 0.0, 1.0, 0.0 }, side[..], 0, 72);
        for i in first..tabletop::verts.len {
            let p .= tabletop::verts[i].p;
            let a = atan2(p.z as f64, p.x as f64);
            let k = 1 - 0.018 * sin(3 * a + c.top * 20) / max(0.3, hypot(p.x - c.x, p.z - c.z));
            p.x = (c.x + (p.x - c.x) * k) as f32;
            p.z = (c.z + (p.z - c.z) * k) as f32;
        }
    }
    let first = tabletop::verts.len;
    tabletop::add_box(double3_0, double3 { 0.18, 0.055, 0.16 }, 0.025, 1);
    for i in first..tabletop::verts.len {
        let v .= tabletop::verts[i];
        let p = v.p;
        let n = v.n;
        v.p = tabletop::wide(BUTTER + double3 { p.x * 0.92 - p.z * 0.38, p.y as f64, p.z * 0.92 + p.x * 0.38 }, 1);
        v.n = tabletop::wide(double3 { n.x * 0.92 - n.z * 0.38, n.y as f64, n.z * 0.92 + n.x * 0.38 }, 0);
    }
    food = tabletop::bake();

    // A wooden dipper: a grooved head on a long handle, and a coat of honey round the head.
    tabletop::shape_begin();
    var outline: double2[..100] = [double2 { 0.0, 0.0 }];
    for k in 85 {
        let y = k / 84.0 * 0.42;
        let ridge = tabletop::ramp(abs((y / 0.06) % 1.0 - 0.5), 0.14, 0.26);
        outline.push(double2 { y, groove(y) - 0.055 * ridge });
    }
    outline.append([double2 { 0.46, 0.036 }, double2 { 1.0, 0.033 }, double2 { 2.0, 0.04 }]);
    tabletop::add_lathe(double3_0, TILT, outline[..], 0, 32);
    dipper = tabletop::bake();
    tabletop::shape_begin();
    var skin: double2[..100] = [double2 { -0.05, 0.0 }];
    for k in 25 {
        let y = k / 24.0 * 0.40;
        skin.push(double2 { y - 0.04 * (1 - k / 24.0), groove(y) * 1.0 + 0.012 - 0.006 * cos(y * 2 * PI / 0.06) - 0.06 * tabletop::ramp(y, 0.30, 0.40) });
    }
    tabletop::add_lathe(double3_0, TILT, skin[..], 0, 32);
    for i in tabletop::verts.len { tabletop::verts[i].p.w = 0.10; tabletop::verts[i].n.w = 0; }
    coat = tabletop::bake();
}

// The stream: thick where it leaves the dipper, thin as it speeds up, and swinging at its foot.
fn send_thread(t: f64) {
    let verts .= tabletop::verts;
    verts.clear();
    let top = TIP + 0.03;
    for j in FALL {
        let k = j / (FALL - 1.0);
        let y = top + (landing.y - 0.01 - top) * k;
        let up = y - landing.y;
        let swing = exp(-up / 0.15);
        let a = turn - up * 5.0;
        let cx = over.x + 0.082 * swing * cos(a) + 0.008 * sin(up * 7 + t * 2);
        let cz = over.z + 0.082 * swing * sin(a);
        let r = (0.021 + 0.105 * exp(-(top - y) / 0.075) + 0.013 * exp(-up / 0.08)) * sqrt(pouring);
        for i in SIDES {
            let b = i * 2 * PI / SIDES;
            verts.push(tabletop::Vert { tabletop::four(cx + r * cos(b), y, cz + r * sin(b), 2 * r + 0.004), tabletop::four(cos(b), 0, sin(b), 1) });
        }
    }
    // The last few coils still show as a rope that slowly sinks in.
    for j in 95 {
        let p = coil[j + 1];
        let along = coil[j] - coil[min(j + 2, 95)];
        let size = max(hypot(along.x, along.z), 0.0001);
        let age = (j + 1) / 95.0;
        let shown = if j < laid { 1.0 } else { 0.0 };
        let r = (0.036 + 0.010 * age) * sqrt(pouring) * shown * sqrt(max(0.0, 1 - age * age * age));
        for i in SIDES {
            let b = i * 2 * PI / SIDES;
            let out = r * cos(b);
            verts.push(tabletop::Vert { tabletop::four(p.x + along.z / size * out, p.y + 0.012 - 0.055 * age + r * sin(b), p.z - along.x / size * out, 2 * r + 0.004), tabletop::four(0, 1, 0, 1) });
        }
    }
    tabletop::grid_normals(verts[..], SIDES, RINGS, true);
    tabletop::send(thread);
}
fn send_pool() {
    let ground = ground();
    let deep = deep();
    let verts .= tabletop::verts;
    verts.clear();
    for j in N {
        for i in N {
            let k = j * N + i;
            // Soften the picture of it a little, or its rim shows the squares of the map.
            let beside = deep[k - min(i, 1)] + deep[k + min(N - 1 - i, 1)] + deep[k - N * min(j, 1)] + deep[k + N * min(N - 1 - j, 1)];
            let h = deep[k] * 0.4 + beside * 0.15;
            verts.push(tabletop::Vert { tabletop::four(-HALF + i * CELL, ground[k] + h + min(h, 0.006) - 0.002, -HALF + j * CELL, h), float4_0 });
        }
    }
    tabletop::grid_normals(verts[..], N, N, false);
    tabletop::send(pool);
}

fn draw_honey(onto: gfx::mat4, m: tabletop::Mesh, place: gfx::mat4) {
    gfx::uniforms(gfx::VERTEX, 1, tabletop::Place { place, onto });
    tabletop::draw_mesh(m);
}

export "honey" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if honey_pass.id == 0 { build(); }
    runny = number_control("runny", 0.4);

    let eye = double3 { 0.10 + 0.12 * sin(time * 0.3), 2.30, 3.30 };
    let cam = tabletop::camera(eye, double3 { 0.0, 0.56, 0.0 }, 0.365);
    let look = tabletop::ray(cam, px, py);
    let touch = eye + look * ((0.62 - eye.y) / look.y);
    let pressing = hover && pointer_down();

    let steps, reset = tabletop::advance(time, dt, LOOP, pressing, 9.0);
    if reset { empty(); }
    for i in steps {
        let t = tabletop::script_time();
        var open = pressing;
        var want = double3 { clamp(touch.x, -1.1, 1.1), 0.0, clamp(touch.z, -1.1, 1.1) };
        if !tabletop::someone_plays() {
            // Stay in one place so the coils pile up, then wander out over the edge.
            let away = 0.70 * tabletop::ramp(t, 4.0, 5.4);
            let a = 2.5 - 0.55 * max(0.0, t - 4.0);
            want = double3 { -0.26 + 0.30 * away + away * cos(a), 0.0, 0.30 - 0.30 * away + away * sin(a) };
            open = t > 0.3 && t < 9.6;
            if t < 0.02 { over = want; }
        }
        let gap = want - over;
        over += gap * min(1.0, 0.012 / max(length(gap), 0.0001));
        step(t, open);
        tabletop::step_script();
    }
    send_pool();
    send_thread(time);

    tabletop::begin(cam, tabletop::Light { toward: double3 { -0.75, 0.62, -0.42 }, sun: 1.75, sky: 0.62 }, tabletop::LINEN, time);
    let hang = gfx::translate(float3 { over.x as f32, TIP as f32, over.z as f32 });
    let paints = [float4 { 0.80, 0.84, 0.86, 0.95 }, float4_0, float4_0, float4_0, float4_0, float4_0, float4_0, float4_0];
    let wood = [float4 { 0.62, 0.36, 0.17, -0.3 }, float4_0, float4_0, float4_0, float4_0, float4_0, float4_0, float4_0];
    for k in 2 {
        let onto = tabletop::shadow_begin(k);
        tabletop::draw_solid(plate, onto, paints, false);
        tabletop::draw_solid(food, onto, paints, false);
        if k == 0 {
            tabletop::draw_solid(dipper, onto, paints, false, hang);
            if pouring > 0.05 { tabletop::draw_solid(thread, onto, paints, false); }
        }
        tabletop::shadow_end();
    }
    tabletop::shadow_begin(2);
    tabletop::shadow_end();

    let onto = tabletop::picture_begin();
    tabletop::draw_solid(plate, onto, paints, true);
    tabletop::draw_solid(dipper, onto, wood, true, hang);
    gfx::bind(food_pass);
    tabletop::share();
    tabletop::maps();
    gfx::uniforms(gfx::VERTEX, 1, tabletop::Place { gfx::mat4_identity, onto });
    tabletop::draw_mesh(food);

    tabletop::picture_behind();
    gfx::bind(honey_pass);
    tabletop::share();
    tabletop::maps();
    tabletop::use_behind();
    gfx::uniforms(gfx::FRAGMENT, 1, tabletop::four(tabletop::on("glow"), tabletop::on("depth"), 0, 0));
    draw_honey(onto, pool, gfx::mat4_identity);
    draw_honey(onto, coat, hang);
    if pouring > 0.05 { draw_honey(onto, thread, gfx::mat4_identity); }
    tabletop::finish();
}
