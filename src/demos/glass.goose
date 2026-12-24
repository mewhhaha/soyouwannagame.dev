namespace glass_lesson;
import stage;
import tabletop;
import std;
import math;
import vec;
import gfx;

// A pane is cut into pieces the moment it is hit. The cracks run outward from the hit, and once
// they have passed, each piece is a small solid of its own that can fall, turn and land.

// ---- the pieces ----
let WIDE = 1.12;             // half the width of the pane
let TALL = 1.62;             // its height
let FOOT = 0.13;             // how high above the table it stands
let THICK = 0.034;
let LOOP = 13.0;
let MOST = 150;
let CORNERS = 9;
let GRAVITY = 6.5;

struct Shard {
    n: i64 = 0,                                       // how many corners
    edge: double2[9] = [double2 { 0.0, 0.0 }; 9],     // the outline, seen from its middle
    home: double2 = double2 { 0.0, 0.0 },             // where that middle was in the pane
    size: f64 = 0,
    at: double3 = double3_0, speed: double3 = double3_0,
    turn: double4 = double4 { 0.0, 0.0, 0.0, 1.0 }, spin: double3 = double3_0,
    loose: bool = false, rest: f64 = 0, near: f64 = 0,
}
var shards: Shard[150] = [Shard {}; 150];
var seeds: double2[150] = [double2 { 0.0, 0.0 }; 150];
var count = 0;
var hit = double2 { 0.0, 0.0 };
var hits = 0;
var since = 0.0;             // seconds since the first hit
var fell = 0.0;              // seconds since the pane broke
var throw_ball = -1.0;       // seconds since the steel ball was thrown, -1 for no ball
var aim = double2 { 0.0, 0.0 };
var safety = false;
var power = 0.5;

fn new_pane() {
    count = 0;
    hits = 0;
    since = 0;
    fell = 0;
    throw_ball = -1;
}

// Scatter the middles of the pieces: close together at the hit, further apart away from it.
fn scatter() {
    count = 0;
    let across = 2 * WIDE;
    if safety {
        // Toughened glass is under strain everywhere, so it breaks into small blunt crumbs.
        for j in 14 {
            for i in 10 {
                let x = (i + 0.5 + 0.55 * (tabletop::chance(j * 10 + i) - 0.5)) / 10;
                let y = (j + 0.5 + 0.55 * (tabletop::chance(j * 10 + i + 300) - 0.5)) / 14;
                seeds[count] = double2 { -WIDE + x * across, y * TALL };
                count += 1;
            }
        }
        return;
    }
    // The same few directions in every ring make the long cracks that run out from the hit.
    // The gaps between rings make the short cracks that cross them.
    let rings = [0.045, 0.12, 0.25, 0.46, 0.80, 1.30, 2.00];
    for r, ring in rings {
        for i in 15 {
            let a = (i + 0.75 * tabletop::chance(i + hit.x * 5) + 0.22 * (tabletop::chance(ring * 17 + i) - 0.5)) * 2 * PI / 15;
            let far = r * (0.80 + 0.42 * tabletop::chance(ring * 31 + i + 90));
            let p = hit + double2 { cos(a) * far, sin(a) * far };
            if abs(p.x) < WIDE && p.y > 0 && p.y < TALL { seeds[count] = p; count += 1; }
        }
    }
}

// A piece is everything that lies nearer to its own middle than to any other. Start from the
// whole pane and cut away, for each other middle, the half that belongs to it.
fn cut_pieces() {
    scatter();
    for i in count {
        let me = seeds[i];
        var poly: double2[..24] = [double2 { -WIDE, 0.0 }, double2 { WIDE, 0.0 }, double2 { WIDE, TALL }, double2 { -WIDE, TALL }];
        for j in count {
            if j == i || poly.len < 3 { continue; }
            let to = seeds[j] - me;
            let mid = (seeds[j] + me) * 0.5;
            var kept: double2[..24] = [];
            for k in poly.len {
                let a = poly[k];
                let b = poly[(k + 1) % poly.len];
                let da = (a.x - mid.x) * to.x + (a.y - mid.y) * to.y;
                let db = (b.x - mid.x) * to.x + (b.y - mid.y) * to.y;
                if da <= 0 && kept.len < 23 { kept.push(a); }
                if (da < 0) != (db < 0) && kept.len < 23 { kept.push(a + (b - a) * (da / (da - db))); }
            }
            poly = kept;
        }
        var s = Shard {};
        var middle = double2 { 0.0, 0.0 };
        s.n = min(poly.len, CORNERS);
        for k in s.n { middle += poly[k] / s.n; }
        for k in s.n {
            s.edge[k] = poly[k] - middle;
            s.size = max(s.size, hypot(s.edge[k].x, s.edge[k].y));
        }
        s.home = middle;
        s.near = hypot(middle.x - hit.x, middle.y - hit.y);
        s.at = double3 { middle.x, FOOT + middle.y, 0.0 };
        shards[i] = s;
    }
}

// How far the cracks have run by now.
fn crack_front() -> f64 { since * (if safety { 5.0 } else { 2.6 }) }
fn in_frame(s: const Shard&) -> bool {
    // Pieces that touch the wooden frame often stay stuck in it.
    if safety { return false; }
    for k in s.n {
        let x = s.home.x + s.edge[k].x;
        let y = s.home.y + s.edge[k].y;
        if (abs(x) > WIDE - 0.001 || y < 0.001 || y > TALL - 0.001) && s.near > 0.45 + 0.5 * power { return tabletop::chance(s.home.x * 7) < 0.75; }
    }
    return false;
}

fn cross3(a: double3, b: double3) -> double3 { double3 { a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x } }
fn rotate(q: double4, v: double3) -> double3 {
    let u = double3 { q.x, q.y, q.z };
    let t = cross3(u, v) * 2.0;
    return v + t * q.w + cross3(u, t);
}

fn break_loose(s: Shard&, i: i64, strength: f64) {
    s.loose = true;
    let away = 1.0 / (0.25 + s.near * 1.6);
    let push = strength * away;
    let r = max(s.near, 0.05);
    let side = double2 { (s.home.x - hit.x) / r, (s.home.y - hit.y) / r };
    let odd = tabletop::chance(i + 7) - 0.5;
    s.speed = double3 { side.x * push * 0.55 + odd * 0.2, side.y * push * 0.45, -push * (0.95 + 0.4 * odd) + 0.35 * odd };
    s.spin = double3 { -side.y * push * 2.4 + odd * 2, side.x * push * 2.4 + (tabletop::chance(i + 70) - 0.5) * 3, odd * 3 };
}

fn step() {
    if throw_ball >= 0 {
        let before = throw_ball;
        throw_ball += tabletop::TICK;
        if before < 0.32 && throw_ball >= 0.32 {
            hits += 1;
            if hits == 1 { hit = aim; since = 0; cut_pieces(); }
            if hits == 2 {
                // The second hit has its own centre, so the pieces leave from there.
                hit = aim;
                for i in count { shards[i].near = hypot(shards[i].home.x - hit.x, shards[i].home.y - hit.y); }
                fell = 0;
            }
        }
        if throw_ball > 1.6 { throw_ball = -1; }
    }
    if hits == 0 { return; }
    since += tabletop::TICK;
    let breaks = hits >= 2 || safety || power > 0.75;
    if !breaks { return; }
    fell += tabletop::TICK;
    let h = tabletop::TICK;
    for i in count {
        let s .= shards[i];
        if !s.loose {
            let front = if hits >= 2 { fell * 4.0 } else { crack_front() - 0.35 };
            if front > s.near && !in_frame(s) { break_loose(s, i, 0.5 + 1.6 * power); }
            continue;
        }
        if s.rest > 0.4 { continue; }
        s.speed.y -= GRAVITY * h;
        s.at += s.speed * h;
        let w = s.spin;
        let q = s.turn;
        var next = double4 { q.x + 0.5 * h * (w.x * q.w + w.y * q.z - w.z * q.y), q.y + 0.5 * h * (w.y * q.w + w.z * q.x - w.x * q.z),
                             q.z + 0.5 * h * (w.z * q.w + w.x * q.y - w.y * q.x), q.w - 0.5 * h * (w.x * q.x + w.y * q.y + w.z * q.z) };
        let size = sqrt(next.x * next.x + next.y * next.y + next.z * next.z + next.w * next.w);
        s.turn = double4 { next.x / size, next.y / size, next.z / size, next.w / size };
        // The table pushes back at the corners that went into it. A push off the middle also turns the piece.
        if s.at.y - s.size > 0.04 { continue; }
        let floor = THICK * 0.5 + 0.0025 * (i % 9);
        var deepest = 0.0;
        let heavy = 0.30 * s.size * s.size + 0.0002;      // how hard it is to turn, for each unit of weight
        for k in s.n {
            let arm = rotate(s.turn, double3 { s.edge[k].x, s.edge[k].y, 0.0 });
            let deep = floor - (s.at.y + arm.y);
            if deep <= 0 { continue; }
            deepest = max(deepest, deep);
            let v = s.speed + cross3(s.spin, arm);
            if v.y > 0 { continue; }
            let lever = (arm.x * arm.x + arm.z * arm.z) / heavy;
            let bounce = if v.y < -0.8 { 1.28 } else { 1.0 };
            let up = -v.y * bounce / (1 + lever);
            let slide = max(hypot(v.x, v.z), 0.0001);
            let drag = min(up * 0.45, slide / (1 + (arm.y * arm.y + 0.5 * (arm.x * arm.x + arm.z * arm.z)) / heavy));
            let push = double3 { -v.x / slide * drag, up, -v.z / slide * drag };
            s.speed += push;
            s.spin += cross3(arm, push) / heavy;
        }
        s.at.y += deepest;
        if deepest > 0 { s.spin = s.spin * 0.985; s.speed.x *= 0.99; s.speed.z *= 0.99; }
        let calm = length(s.speed) < 0.12 && length(s.spin) < 0.5;
        s.rest = if calm { s.rest + h } else { 0.0 };
    }
}

// ---- how it looks ----
let GLASS_VS = embed_shader("vert", tabletop::VERT_HEAD, tabletop::BLOCK, """
    layout(location = 0) in vec4 at;       // position, how close to a cracked edge
    layout(location = 1) in vec4 facing;   // normal, 1 on a broken side
    layout(set = 1, binding = 1) uniform Place { mat4 place; mat4 onto; };
    layout(location = 0) out vec3 world;
    layout(location = 1) out vec4 normal;
    layout(location = 2) out float edge;
    void main() {
        world = at.xyz;
        normal = facing;
        edge = at.w;
        gl_Position = onto * vec4(world, 1.0);
    }
""");
let GLASS_FS = embed_shader("frag", tabletop::FRAG_HEAD, tabletop::BLOCK, tabletop::TOOLS, """
    layout(location = 0) in vec3 world;
    layout(location = 1) in vec4 normal;
    layout(location = 2) in float edge;
    layout(set = 2, binding = 2) uniform sampler2D behind;
    layout(set = 3, binding = 1) uniform Glass { vec4 look; };   // bend, mirror, show pieces
    vec3 through(vec3 d, float far) {
        vec4 q = view * vec4(world + d * far, 1.0);
        return unfilm(texture(behind, clamp(q.xy / q.w * vec2(0.5, -0.5) + 0.5, 0.002, 0.998)).rgb);
    }
    void main() {
        vec3 n = normalize(normal.xyz), v = normalize(eye.xyz - world), l = toward.xyz;
        if (dot(n, v) < 0.0) n = -n;
        bool side = normal.w > 0.5;
        float open = sunlight(world + n * 0.03);
        // Flat faces shift the picture a little. Broken sides throw it far off, each colour differently.
        vec3 col;
        // A piece lying on the table has the table right behind it.
        float far = min(side ? 0.9 : 0.30, 0.02 + world.y * 0.8);
        for (int c = 0; c < 3; c++) {
            vec3 bent = refract(-v, n, 1.0 / (1.0 + look.x * (0.42 + 0.05 * float(c))));
            col[c] = through(side ? bent : mix(-v, bent, 0.6), far)[c];
        }
        // Seen edge on, light runs a long way through the glass, and the iron in it shows green.
        float along = side ? 1.0 : 0.16 + 0.5 * pow(1.0 - max(dot(n, v), 0.0), 3.0);
        col *= exp(-vec3(1.9, 0.45, 0.95) * along);
        if (side) col = col * 0.75 + vec3(0.03, 0.17, 0.13) * (skylight() * 0.7 + sunshine() * open * 0.35);
        // The rough lip of a crack scatters light.
        float lip = side ? 0.0 : smoothstep(0.55, 1.0, edge);
        col += lip * vec3(0.75, 0.95, 0.92) * (skylight() * 0.30 + sunshine() * open * 0.16);
        float bounce = look.y * (0.075 + 0.925 * pow(1.0 - max(dot(n, v), 0.0), 5.0)) * (side ? 1.4 : 1.0);
        col = mix(col, room(reflect(-v, n), 0.01) * 1.6, clamp(bounce, 0.0, 1.0));
        col += look.y * sunshine() * pow(max(dot(n, normalize(l + v)), 0.0), 500.0) * open * 4.0;
        if (look.z > 0.5) {
            float id = normal.w > 0.5 ? 0.0 : normal.w * 2.0;
            vec3 tint = 0.5 + 0.5 * cos(6.283 * (id * 7.3 + vec3(0.0, 0.33, 0.67)));
            col = mix(col, tint * (0.35 + 0.65 * max(dot(n, l), 0.0)), side ? 0.2 : 0.6);
        }
        color = vec4(film(col), 1.0);
    }
""");

var glass_pass = gfx::Pipeline { 0 };
var glass_depth = gfx::Pipeline { 0 };
var things = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var ball = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var pieces = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var far_half = 0;            // corners of the pieces that lie further away, drawn first

fn build() {
    glass_pass = tabletop::solid_shader(GLASS_VS, GLASS_FS);
    glass_depth = tabletop::solid_shader(GLASS_VS, tabletop::DEPTH_FS);
    // The frame, and a few colourful things to look at through the glass.
    tabletop::shape_begin();
    let t = 0.065;
    for k in 2 {
        let s = k * 2 - 1;
        tabletop::add_box(double3 { s * (WIDE + t), FOOT + TALL / 2, 0.0 }, double3 { t, TALL / 2 + 2 * t, 0.075 }, 0.018, 0);
        tabletop::add_box(double3 { 0.0, FOOT + TALL / 2 + s * (TALL / 2 + t), 0.0 }, double3 { WIDE + 0.01, t, 0.070 }, 0.018, 0);
        tabletop::add_box(double3 { s * 0.86, 0.035, 0.0 }, double3 { 0.075, 0.035, 0.34 }, 0.02, 0);
    }
    let vase = [double2 { 0.0, 0.0 }, double2 { 0.0, 0.17 }, double2 { 0.10, 0.26 }, double2 { 0.28, 0.31 }, double2 { 0.48, 0.25 }, double2 { 0.64, 0.12 },
                double2 { 0.76, 0.10 }, double2 { 0.83, 0.15 }, double2 { 0.84, 0.13 }, double2 { 0.70, 0.07 }];
    tabletop::add_lathe(double3 { -0.62, 0.0, -1.05 }, double3 { 0.0, 1.0, 0.0 }, vase[..], 1, 48, 1.0, 6);
    tabletop::add_ball(double3 { 0.02, 0.27, -0.85 }, double3 { 0.27, 0.27, 0.27 }, 2);
    tabletop::add_ball(double3 { 0.40, 0.17, -0.62 }, double3 { 0.17, 0.17, 0.17 }, 3);
    tabletop::add_box(double3 { 0.72, 0.36, -1.15 }, double3 { 0.27, 0.36, 0.25 }, 0.03, 4);
    tabletop::add_lathe(double3 { 0.72, 0.72, -1.15 }, double3 { 0.0, 1.0, 0.0 }, [double2 { 0.0, 0.24 }, double2 { 0.02, 0.26 }, double2 { 0.50, 0.01 }, double2 { 0.505, 0.0 }][..], 5);
    // Stems and paper flowers in the vase.
    for k in 5 {
        let a = k * 1.26 + 0.4;
        let top = double3 { -0.62 + 0.34 * cos(a), 1.22 + 0.13 * (k % 3), -1.05 + 0.22 * sin(a) };
        tabletop::add_rod(double3 { -0.62, 0.7, -1.05 }, top, 0.014, 6, 10);
        for j in 6 {
            let b = j * PI / 3;
            tabletop::add_ball(top + double3 { 0.085 * cos(b), 0.085 * sin(b), 0.0 }, double3 { 0.062, 0.062, 0.03 }, if k % 2 == 0 { 2 } else { 5 }, 8, 12);
        }
        tabletop::add_ball(top + double3 { 0.0, 0.0, 0.02 }, double3 { 0.05, 0.05, 0.04 }, 3, 8, 12);
    }
    things = tabletop::bake();
    tabletop::shape_begin();
    tabletop::add_ball(double3_0, double3 { 0.095, 0.095, 0.095 }, 0, 24, 36);
    ball = tabletop::bake();
    let room_for = MOST * CORNERS * 18 * 32;
    pieces = tabletop::Mesh { gfx::buffer(gfx::BUFFER_VERTEX, room_for, []), gfx::Buffer { 0 }, 0 };
}

// Build every piece as a small slab: two faces and a strip round the side.
fn add_slab(s: const Shard&, number: i64, cracked: bool) {
    let verts .= tabletop::verts;
    let n = rotate(s.turn, double3 { 0.0, 0.0, 1.0 });
    let shrink = if cracked { 1 - 0.0035 / max(s.size, 0.01) } else { 1.0 };
    let id = 0.4 * tabletop::chance(number);
    for k in s.n {
        let a = s.at + rotate(s.turn, double3 { s.edge[k].x * shrink, s.edge[k].y * shrink, 0.0 });
        let e = s.edge[(k + 1) % s.n];
        let b = s.at + rotate(s.turn, double3 { e.x * shrink, e.y * shrink, 0.0 });
        let half = n * (THICK / 2);
        // A band along the edge catches the light: the lip of the crack.
        let band = clamp(0.020 / max(s.size, 0.02), 0.0, 0.5);
        let ai = a + (s.at - a) * band;
        let bi = b + (s.at - b) * band;
        let lip = if cracked { 1.0 } else { 0.0 };
        for f in 2 {
            let up = if f == 0 { half } else { half * -1.0 };
            let face = tabletop::wide(n * (if f == 0 { 1.0 } else { -1.0 }), id);
            for p in [tabletop::wide(a + up, lip), tabletop::wide(b + up, lip), tabletop::wide(bi + up, 0), tabletop::wide(a + up, lip), tabletop::wide(bi + up, 0),
                      tabletop::wide(ai + up, 0), tabletop::wide(ai + up, 0), tabletop::wide(bi + up, 0), tabletop::wide(s.at + up, 0)] {
                verts.push(tabletop::Vert { p, face });
            }
        }
        if cracked {
            let out = normalize(cross3(b - a, n) + double3 { 0.0, 0.0, 0.0000001 });
            for p in [a + half, b + half, b - half, a + half, b - half, a - half] { verts.push(tabletop::Vert { tabletop::wide(p, 1), tabletop::wide(out, 1) }); }
        }
    }
}
fn send_pieces(eye: double3) {
    tabletop::verts.clear();
    if hits == 0 {
        var whole = Shard { n: 4, size: 2.0, .. };
        whole.edge[0] = double2 { -WIDE, -TALL / 2 };
        whole.edge[1] = double2 { WIDE, -TALL / 2 };
        whole.edge[2] = double2 { WIDE, TALL / 2 };
        whole.edge[3] = double2 { -WIDE, TALL / 2 };
        whole.at = double3 { 0.0, FOOT + TALL / 2, 0.0 };
        add_slab(whole, 1, false);
        far_half = tabletop::verts.len;
    } else {
        // Draw from far to near, in two halves, so near pieces bend the picture of far ones.
        var order: i64[150] = [0; 150];
        for i in count { order[i] = i; }
        for i in 1..count {
            let k = order[i];
            let far = length(shards[k].at - eye);
            var j = i;
            while j > 0 && length(shards[order[j - 1]].at - eye) < far { order[j] = order[j - 1]; j -= 1; }
            order[j] = k;
        }
        far_half = 0;
        for i in count {
            let k = order[i];
            // Before the cracks arrive, the pieces still sit together without a line between them.
            add_slab(shards[k], k, shards[k].near < crack_front() || hits > 1);
            if i == count / 2 { far_half = tabletop::verts.len; }
        }
    }
    gfx::update_buffer(pieces.points, bytes_of(tabletop::verts[..]));
}
fn draw_pieces(onto: gfx::mat4, from: i64, to: i64) {
    if to <= from { return; }
    tabletop::share();
    gfx::uniforms(gfx::VERTEX, 1, tabletop::Place { gfx::mat4_identity, onto });
    gfx::bind_vertex_buffer(0, pieces.points, from * 32);
    gfx::draw(to - from);
}

export "glass" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if glass_pass.id == 0 { build(); }
    safety = toggle("safety");
    power = number_control("power", 0.5);

    let eye = double3 { 0.55 + 0.25 * sin(time * 0.3), 1.42, 3.75 };
    let cam = tabletop::camera(eye, double3 { 0.0, 0.88, 0.0 }, 0.305);
    let tapped = press_x() >= 0;
    let steps, reset = tabletop::advance(time, dt, LOOP, tapped, 6.0);
    if reset { new_pane(); }
    if tapped {
        // Where the line of sight through the tap meets the pane.
        let look = tabletop::ray(cam, press_x(), press_y());
        let p = eye + look * (-eye.z / look.z);
        if hits >= 2 && fell > 2.0 { new_pane(); }
        aim = double2 { clamp(p.x, -WIDE + 0.03, WIDE - 0.03), clamp(p.y - FOOT, 0.03, TALL - 0.03) };
        if hits < 2 && throw_ball < 0 { throw_ball = 0; }
    }
    // Slow the world down while the pieces fly.
    let slow = number_control("slow", 0.5);
    for i in steps {
        let t = tabletop::script_time();
        if !tabletop::someone_plays() {
            if t < 0.01 { aim = double2 { 0.22, 1.02 }; }
            if abs(t - 1.0) < 0.004 && throw_ball < 0 && hits == 0 { throw_ball = 0; }
            if abs(t - 4.0) < 0.004 && hits == 1 { aim = double2 { -0.25, 0.80 }; throw_ball = 0; }
        }
        owed += if hits >= 2 || safety || power > 0.75 { 1 - 0.85 * slow } else if hits == 1 { 0.6 } else { 1.0 };
        if owed >= 1 { owed -= 1; step(); }
        tabletop::step_script();
    }
    send_pieces(eye);

    tabletop::begin(cam, tabletop::Light { toward: double3 { -0.62, 0.80, 0.55 }, sun: 2.0, sky: 0.8 }, tabletop::SLATE, time, -2.3, 0.42);
    let paints = [float4 { 0.40, 0.20, 0.09, -0.4 }, float4 { 0.03, 0.22, 0.42, 0.9 }, float4 { 0.85, 0.10, 0.05, 0.75 }, float4 { 0.95, 0.56, 0.05, 0.6 },
                  float4 { 0.78, 0.70, 0.56, 0.1 }, float4 { 0.90, 0.30, 0.33, 0.3 }, float4 { 0.10, 0.30, 0.10, 0.2 }, float4_0];
    let steel = [float4 { 0.80, 0.82, 0.86, 1.95 }, float4_0, float4_0, float4_0, float4_0, float4_0, float4_0, float4_0];
    // The ball flies in from the camera's side and bounces off, or through.
    let u = throw_ball / 0.32;
    let past = max(0.0, throw_ball - 0.32);
    let goes = if hits >= 2 { -2.6 } else { 0.9 };
    let ball_at = if u < 1 {
        double3 { aim.x + 0.55 * (1 - u), FOOT + aim.y + 0.30 * (1 - u) * (1 - u) - 0.1 * (1 - u), 0.11 + 2.3 * (1 - u) }
    } else {
        double3 { aim.x - 0.3 * past, max(0.095, FOOT + aim.y - 3.0 * past * past), 0.11 + goes * past }
    };
    let place = gfx::translate(tabletop::slim(ball_at));
    for k in 3 {
        let onto = tabletop::shadow_begin(k);
        if k < 2 {
            tabletop::draw_solid(things, onto, paints, false);
            if throw_ball >= 0 { tabletop::draw_solid(ball, onto, steel, false, place); }
        } else {
            gfx::bind(glass_depth);
            draw_pieces(onto, 0, tabletop::verts.len);
        }
        tabletop::shadow_end();
    }
    let onto = tabletop::picture_begin();
    tabletop::draw_solid(things, onto, paints, true);
    if throw_ball >= 0 { tabletop::draw_solid(ball, onto, steel, true, place); }
    for half in 2 {
        let from = if half == 0 { 0 } else { far_half };
        let to = if half == 0 { far_half } else { tabletop::verts.len };
        if to <= from { continue; }
        tabletop::picture_behind();
        gfx::bind(glass_pass);
        tabletop::maps();
        tabletop::use_behind();
        gfx::uniforms(gfx::FRAGMENT, 1, tabletop::four(tabletop::on("bend"), tabletop::on("mirror"), tabletop::on("pieces"), 0));
        draw_pieces(onto, from, to);
    }
    tabletop::finish();
}
var owed = 0.0;
