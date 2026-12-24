namespace soap_bubbles_lesson;
import stage;
import tabletop;
import std;
import math;
import vec;
import gfx;

// A bubble is only a skin of soapy water with air inside. The skin pulls itself as small as it can.
// That is why it is round, why it wobbles back when pushed, and why two that touch share a wall.

// ---- how it moves ----
let MOST = 12;
let DROPS = 96;
let LOOP = 17.0;
let RING = 0.135;            // the loop of the wand

struct Bubble {
    alive: bool = false, held: bool = false,
    at: double3 = double3_0, going: double3 = double3_0, r: f64 = 0,
    // It is stretched along one direction, and springs back through round to squashed.
    along: double3 = double3 { 0.0, 1.0, 0.0 }, stretch: f64 = 0, speed: f64 = 0,
    thick: f64 = 1, age: f64 = 0, seed: f64 = 0,
    popping: f64 = -1, hole: double3 = double3 { 0.0, 1.0, 0.0 },
}
struct Drop { at: double3 = double3_0, going: double3 = double3_0, size: f64 = 0 }
var bubbles: Bubble[12] = [Bubble {}; 12];
var joined: bool[144] = [false; 144];
var drops: Drop[96] = [Drop {}; 96];
var next_drop = 0;
var made = 0;
var blowing = -1;
var wand = double3 { 0.0, 0.5, 0.0 };
var wand_up = 0.0;
var joins = true;
var wobbles = true;

fn clear_air() {
    bubbles = [Bubble {}; 12];
    joined = [false; 144];
    drops = [Drop {}; 96];
    made = 0;
    blowing = -1;
    wand = double3 { -1.3, 0.35, 0.1 };
    wand_up = 0;
}

fn unlink(i: i64) {
    for k in MOST { joined[i * MOST + k] = false; joined[k * MOST + i] = false; }
}

fn blow() {
    if blowing >= 0 { return; }
    // Take a free place, or the place of the oldest bubble.
    var best = 0;
    var oldest = -1.0;
    for b, i in bubbles {
        if !b.alive { best = i; break; }
        if b.age > oldest { oldest = b.age; best = i; }
    }
    unlink(best);
    made += 1;
    bubbles[best] = Bubble { alive: true, held: true, at: wand, r: RING * 1.05, seed: made * 7.31, .. };
    blowing = best;
}
fn let_go() {
    if blowing < 0 { return; }
    let b .= bubbles[blowing];
    b.held = false;
    // Leaving the wand sets it ringing.
    b.speed += 2.6;
    b.going = double3 { 0.08, 0.30, 0.0 };
    blowing = -1;
}

fn push(i: i64, way: double3, hard: f64) {
    let b .= bubbles[i];
    if abs(b.stretch) < 0.06 { b.along = normalize(way + double3 { 0.0, 0.0001, 0.0 }); }
    b.speed += hard;
}

fn pop(i: i64, from: double3) {
    let b .= bubbles[i];
    if !b.alive || b.popping >= 0 { return; }
    b.popping = 0;
    b.hole = normalize(from);
    if blowing == i { blowing = -1; }
    for k in MOST {
        if joined[i * MOST + k] {
            // The neighbour loses the shared wall and snaps round again.
            push(k, bubbles[k].at - b.at, 4.0);
        }
    }
    unlink(i);
}

fn spray(b: const Bubble&) {
    let n = 10 + (b.r * 46) as i64;
    for k in n {
        // Spread evenly over the ball.
        let y = 1 - 2 * (k + 0.5) / n;
        let a = k * 2.39996 + b.seed;
        let side = sqrt(1 - y * y);
        let way = double3 { side * cos(a), y, side * sin(a) };
        let q = tabletop::chance(k + b.seed);
        drops[next_drop % DROPS] = Drop { b.at + way * b.r, way * (0.35 + 0.8 * q) - b.hole * 0.7 + b.going, 0.007 + 0.010 * tabletop::chance(k * 3 + b.seed) };
        next_drop += 1;
    }
}

fn step(time: f64, drain: f64) {
    let dt = tabletop::TICK;
    for &b, i in bubbles {
        if !b.alive { continue; }
        if b.popping >= 0 {
            // The hole races round the bubble and gathers the skin into drops.
            b.popping += dt / (0.05 + 0.10 * b.r);
            if b.popping >= 1 { spray(b); b.alive = false; }
            continue;
        }
        b.age += dt;
        // Water in the skin runs down and dries up, so it gets thinner.
        if !b.held { b.thick -= dt * drain; }
        if b.held {
            b.r += dt * 0.27 * RING / (b.r + 0.12);
            b.r = min(b.r, 0.52);
            let to = wand + double3 { 0.0, sqrt(max(0.0, b.r * b.r - RING * RING)) + 0.01, 0.0 };
            b.going = (to - b.at) * 10;
            b.at = to;
            b.along = double3 { 0.0, 1.0, 0.0 };
            b.stretch += (0.10 + 0.02 * sin(time * 9) - b.stretch) * 0.05;
            continue;
        }
        // Bubbles have hardly any weight, so the moving air takes them along.
        let air = double3 {
            0.16 * sin(b.at.y * 2.3 + time * 0.55 + 0.5) + 0.05 * sin(time * 0.9 + b.seed) - 0.13 * b.at.x,
            0.13 * sin(b.at.x * 1.9 - time * 0.48 + 1.0) + 0.30 * (0.98 - b.at.y) - 1.2 * max(0.0, b.at.y + b.r - 1.75),
            -0.5 * b.at.z };
        let was = b.going;
        b.going += (air - b.going) * (dt * 1.5);
        b.at += b.going * dt;
        let low = b.r * 1.02;
        if b.at.y < low { b.at.y = low; b.going.y = abs(b.going.y) * 0.8 + 0.05; push(i, double3 { 0.0, 1.0, 0.0 }, -1.4); }

        // Small bubbles ring fast, big ones slowly.
        let stiff = 6.5 / (b.r * sqrt(b.r));
        b.speed -= (b.stretch * stiff * 6 + b.speed * 1.5) * dt;
        b.stretch = clamp(b.stretch + b.speed * dt, -0.32, 0.40);
        if !wobbles { b.stretch = 0; b.speed = 0; }
        if b.thick <= 0 { pop(i, double3 { 0.25, 1.0, 0.3 }); }
    }
    // Where two touch, they either share a wall or bounce off.
    for i in MOST {
        for j in i + 1..MOST {
            let a .= bubbles[i];
            let b .= bubbles[j];
            if !a.alive || !b.alive || a.popping >= 0 || b.popping >= 0 { continue; }
            let apart = b.at - a.at;
            let d = max(0.001, length(apart));
            let way = apart / d;
            let k = i * MOST + j;
            if !joined[k] {
                if d > a.r + b.r { continue; }
                if joins && !a.held && !b.held {
                    joined[k] = true;
                    joined[j * MOST + i] = true;
                    push(i, way, 2.2);
                    push(j, way, 2.2);
                } else {
                    let off = (a.r + b.r - d) * 0.25;
                    if !a.held { a.at -= way * off; a.going -= way * off * 14; push(i, way, -off * 10); }
                    if !b.held { b.at += way * off; b.going += way * off * 14; push(j, way, -off * 10); }
                    continue;
                }
            }
            // Three skins meet at equal angles of 120 degrees. That fixes how far apart the middles are.
            let want = sqrt(a.r * a.r + b.r * b.r - a.r * b.r);
            let pull = (d - want) * 38 + dot(b.going - a.going, way) * 5;
            let share = (b.r * b.r) / (a.r * a.r + b.r * b.r);
            a.going += way * (pull * share * 2 * dt);
            b.going -= way * (pull * (1 - share) * 2 * dt);
        }
    }
    for &d in drops {
        if d.size <= 0 { continue; }
        d.going = d.going * (1 - 1.6 * dt) - double3 { 0.0, 2.6 * dt, 0.0 };
        d.at += d.going * dt;
        if d.at.y < 0.005 { d.size = 0; }
    }
}

// ---- how it looks ----
let SKIN_FS = embed_shader("frag", tabletop::FRAG_HEAD, tabletop::BLOCK, tabletop::TOOLS, """
    layout(location = 0) in vec2 uv;
    layout(set = 2, binding = 2) uniform sampler2D behind;
    layout(set = 3, binding = 1) uniform Skins {
        vec4 ball[12];      // middle, size
        vec4 pulled[12];    // the way it is stretched, how much
        vec4 film_of[12];   // thickness, seed, how far the hole is, alive
        vec4 hole[12];
        vec4 look;          // colours, shared walls, show thickness
    };

    // Light bounces off the front and the back of the skin. The two waves meet again, and the
    // thickness decides which colours add up and which cancel out. A sum over the colours that
    // each part of the eye sees makes the bands fade where the skin is thick.
    vec3 bands(float thick, float lean) {
        float inside = sqrt(1.0 - (1.0 - lean * lean) / 1.77);
        vec3 turns = 12.566 * 1.33 * thick * inside / vec3(615.0, 540.0, 455.0);
        vec3 blur = turns * vec3(0.055, 0.060, 0.055);
        return 0.5 - 0.5 * cos(turns) * exp(-blur * blur * 0.5);
    }
    vec3 heat(float t) {
        t = clamp(t / 900.0, 0.0, 1.0);
        return mix(mix(vec3(0.03, 0.03, 0.12), vec3(0.10, 0.45, 0.75), smoothstep(0.0, 0.35, t)), mix(vec3(0.95, 0.80, 0.25), vec3(0.95, 0.25, 0.10), smoothstep(0.65, 1.0, t)), smoothstep(0.35, 0.65, t));
    }
    // From the world into a bubble's own space, where it is a ball of size 1.
    vec3 into(int i, vec3 p) {
        // Longer one way means thinner the other two, so the air inside stays the same.
        float s = 1.0 + pulled[i].w, thin = sqrt(s);
        vec3 a = pulled[i].xyz;
        return (p * thin + a * dot(p, a) * (1.0 / s - thin)) / ball[i].w;
    }
    vec3 skin(int i, vec3 p, vec3 n, vec3 q, vec3 d, inout float cover) {
        float t = eye.w, seed = film_of[i].y;
        // Water runs down: the skin is thinnest at the top. Air drags it about in swirls.
        vec3 w = q * 1.7 + seed;
        w.xz += 0.35 * vec2(sin(t * 0.31 + seed), cos(t * 0.27 + seed));
        vec2 a = vec2(noise(w.xy * 1.3 + t * 0.10), noise(w.yz * 1.3 - t * 0.08));
        float swirl = fbm(vec2(w.x + w.z * 0.7, w.y * 1.8) + 2.2 * a + vec2(t * 0.06, 0.0)) - 0.5;
        float thick = film_of[i].x * (390.0 - 300.0 * q.y + 460.0 * swirl * (1.0 - 0.45 * q.y * q.y));
        thick = max(thick, 6.0);
        float lean = clamp(abs(dot(n, d)), 0.02, 1.0);
        float mirror = 0.045 + 0.955 * pow(1.0 - lean, 4.0);
        vec3 tint = look.x > 0.5 ? bands(thick, lean) * 1.55 : vec3(0.72);
        vec3 bounce = room(reflect(d, n), 0.012);
        vec3 soft = room(reflect(d, n), 0.55);
        if (look.z > 0.5) { cover *= 0.55; return heat(thick) * (0.16 + 0.5 * mirror) + bounce * 0.03; }
        cover *= 1.0 - 0.30 * mirror;
        // The colours of real bubbles are faint. This is what they look like against a dark wall.
        return (bounce * mirror * 1.35 + soft * (0.10 + 0.75 * mirror)) * tint;
    }
    void main() {
        vec3 d = normalize(ahead.xyz + right.xyz * (uv.x * 2.0 - 1.0) + up.xyz * (1.0 - uv.y * 2.0)), o = eye.xyz;
        vec3 sum = vec3(0.0);
        float cover = 1.0;
        int hit[12];
        int hits = 0;
        for (int i = 0; i < 12; i++) {
            if (film_of[i].w < 0.5) continue;
            // Far from this bubble? Then skip the rest.
            vec3 m = ball[i].xyz - o;
            float b0 = dot(m, d), miss = dot(m, m) - b0 * b0;
            if (miss > ball[i].w * ball[i].w * 2.1) continue;
            hit[hits++] = i;
        }
        for (int k = 0; k < hits; k++) {
            int i = hit[k];
            vec3 oo = into(i, o - ball[i].xyz), dd = into(i, d);
            float a = dot(dd, dd), b = dot(oo, dd), c = dot(oo, oo) - 1.0, h = b * b - a * c;
            if (h <= 0.0) continue;
            h = sqrt(h);
            for (int side = 0; side < 2; side++) {
                float t = (-b + (side == 0 ? -h : h)) / a;
                vec3 p = o + d * t, q = oo + dd * t;
                if (p.y < 0.0) continue;
                // The part of this skin that would be inside a neighbour is not there.
                bool gone = false;
                if (look.y > 0.5) for (int j = 0; j < hits; j++) {
                    if (j == k) continue;
                    vec3 e = into(hit[j], p - ball[hit[j]].xyz);
                    if (dot(e, e) < 1.0) gone = true;
                }
                float edge = 0.0;
                if (film_of[i].z >= 0.0) {
                    float open = 1.0 - 2.0 * film_of[i].z, at = dot(normalize(q), hole[i].xyz) + 0.10 * (noise(q.xy * 9.0) - 0.5);
                    if (at > open) gone = true;
                    edge = smoothstep(open - 0.07, open, at);
                }
                if (gone) continue;
                vec3 n = normalize(into(i, q));
                // Little waves on the skin bend the reflections.
                float ring = 0.012 + abs(pulled[i].w) * 0.10;
                n = normalize(n + ring * vec3(sin(q.y * 5.0 + eye.w * 3.0 + film_of[i].y), sin(q.z * 6.0 - eye.w * 2.6), sin(q.x * 5.0 + eye.w * 2.2)));
                if (dot(n, d) > 0.0) n = -n;
                sum += skin(i, p, n, q, d, cover);
                sum += edge * vec3(0.9, 0.95, 1.0) * 0.8;
            }
        }
        // The wall two bubbles share, where the ray crosses from one into the other.
        if (look.y > 0.5) for (int k = 0; k < hits; k++) for (int l = k + 1; l < hits; l++) {
            int i = hit[k], j = hit[l];
            if (film_of[i].z >= 0.0 || film_of[j].z >= 0.0) continue;
            vec3 m = ball[j].xyz - ball[i].xyz;
            float far = length(m), ri = ball[i].w, rj = ball[j].w;
            if (far > (ri + rj) * 1.05) continue;
            m /= far;
            float x = (far * far + ri * ri - rj * rj) / (2.0 * far), wide = ri * ri - x * x;
            if (wide <= 0.0) continue;
            float t = dot(ball[i].xyz + m * x - o, m) / dot(d, m);
            if (t < 0.0) continue;
            vec3 p = o + d * t, c = ball[i].xyz + m * x;
            vec3 ei = into(i, p - ball[i].xyz), ej = into(j, p - ball[j].xyz);
            if (dot(ei, ei) > 1.0 || dot(ej, ej) > 1.0) continue;
            bool gone = false;
            for (int u = 0; u < hits; u++) {
                if (u == k || u == l || film_of[hit[u]].z >= 0.0) continue;
                vec3 e = into(hit[u], p - ball[hit[u]].xyz);
                if (dot(e, e) < 1.0) gone = true;
            }
            if (gone) continue;
            vec3 n = normalize(m + (p - c) * 0.35 * (ri < rj ? -1.0 : 1.0) / max(ri, rj));
            if (dot(n, d) > 0.0) n = -n;
            sum += skin(ri < rj ? i : j, p, n, (p - c) / sqrt(wide) * 0.8, d, cover);
            // The seam holds a little more water and catches the light.
            sum += smoothstep(0.93, 0.99, length(p - c) / sqrt(wide)) * vec3(0.30, 0.34, 0.40);
        }
        if (hits == 0) discard;
        color = vec4(film(unfilm(texture(behind, uv).rgb) * cover + sum), 1.0);
    }
""");
let DROP_VS = embed_shader("vert", tabletop::VERT_HEAD, tabletop::BLOCK, """
    layout(set = 1, binding = 1) uniform Drops { vec4 drops[96]; };
    layout(location = 0) out vec2 at;
    void main() {
        vec4 d = drops[gl_InstanceIndex];
        at = vec2((gl_VertexIndex == 1 || gl_VertexIndex == 2 || gl_VertexIndex == 4) ? 1.0 : -1.0, (gl_VertexIndex == 2 || gl_VertexIndex == 4 || gl_VertexIndex == 5) ? 1.0 : -1.0);
        vec3 p = d.xyz + (normalize(right.xyz) * at.x + normalize(up.xyz) * at.y) * d.w;
        gl_Position = view * vec4(p, 1.0);
    }
""");
let DROP_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) out vec4 color;
    layout(location = 0) in vec2 at;
    void main() {
        float r = dot(at, at);
        if (r > 1.0) discard;
        // A drop is bright at its rim and where the window shows.
        float shine = smoothstep(0.30, 0.10, length(at - vec2(-0.35, 0.4)));
        color = vec4(mix(vec3(0.24, 0.30, 0.36), vec3(0.75, 0.85, 0.95), r * r) + shine, 1.0) * (0.45 + 0.55 * max(shine, r));
    }
""");

struct Skins { ball: float4[12], pulled: float4[12], film_of: float4[12], hole: float4[12], look: float4 }
var skin_pass = gfx::Pipeline { 0 };
var drop_pass = gfx::Pipeline { 0 };
var things = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var loop_mesh = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var round_mesh = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };

fn build() {
    skin_pass = tabletop::shader(SCREEN_VS, SKIN_FS, gfx::PipelineDesc { .. });
    drop_pass = tabletop::shader(DROP_VS, DROP_FS, gfx::PipelineDesc { blend: gfx::BLEND_ADD, .. });
    tabletop::shape_begin();
    // A bowl of soapy water and the bottle it came from.
    tabletop::add_lathe(double3 { 1.05, 0.0, -0.55 }, double3 { 0.0, 1.0, 0.0 }, [double2 { 0.0, 0.0 }, double2 { 0.0, 0.20 }, double2 { 0.03, 0.22 }, double2 { 0.12, 0.36 }, double2 { 0.25, 0.42 }, double2 { 0.27, 0.41 }, double2 { 0.24, 0.39 }, double2 { 0.19, 0.375 }, double2 { 0.185, 0.0 }][..], 0, 56, 1.0, 3);
    tabletop::add_lathe(double3 { -1.32, 0.0, -0.85 }, double3 { 0.0, 1.0, 0.0 }, [double2 { 0.0, 0.0 }, double2 { 0.0, 0.17 }, double2 { 0.03, 0.20 }, double2 { 0.42, 0.20 }, double2 { 0.50, 0.17 }, double2 { 0.54, 0.10 }, double2 { 0.60, 0.10 }][..], 1, 40, 1.0, 3);
    tabletop::add_lathe(double3 { -1.32, 0.58, -0.85 }, double3 { 0.0, 1.0, 0.0 }, [double2 { 0.0, 0.0 }, double2 { 0.0, 0.125 }, double2 { 0.15, 0.12 }, double2 { 0.17, 0.10 }, double2 { 0.17, 0.0 }][..], 2, 40, 1.0, 2);
    tabletop::add_lathe(double3 { -1.32, 0.12, -0.85 }, double3 { 0.0, 1.0, 0.0 }, [double2 { 0.0, 0.0 }, double2 { 0.0, 0.203 }, double2 { 0.22, 0.203 }, double2 { 0.22, 0.0 }][..], 3, 40);
    for k in 46 {
        // Foam on the water.
        let a = k * 2.4;
        let r = 0.045 * sqrt(k as f64);
        let b = 0.030 + 0.030 * tabletop::chance(k);
        tabletop::add_ball(double3 { 1.05 + r * cos(a), 0.20 + 0.035 * tabletop::chance(k + 60) - 0.12 * r, -0.55 + r * sin(a) }, double3 { b, b, b }, 4, 8, 12);
    }
    things = tabletop::bake();
    tabletop::shape_begin();
    for k in 32 {
        let a = k * 2 * PI / 32;
        let b = (k + 1) * 2 * PI / 32;
        tabletop::add_rod(double3 { RING * cos(a), 0.0, RING * sin(a) }, double3 { RING * cos(b), 0.0, RING * sin(b) }, 0.017, 2, 8);
    }
    tabletop::add_rod(double3 { RING * 0.35, -0.0, RING * 0.94 }, double3 { 0.42, -0.62, 0.92 }, 0.020, 2, 10);
    loop_mesh = tabletop::bake();
    tabletop::shape_begin();
    tabletop::add_ball(double3_0, double3 { 1.0, 1.0, 1.0 }, 0, 14, 24);
    round_mesh = tabletop::bake();
}

fn dot2(a: double3) -> f64 { dot(a, a) }

// Which bubble does this line of sight meet first?
fn aimed(eye: double3, look: double3) -> i64, double3 {
    var best = -1;
    var near = 99.0;
    var where = double3_0;
    for b, i in bubbles {
        if !b.alive || b.popping >= 0 { continue; }
        let m = b.at - eye;
        let along = dot(m, look);
        let h = b.r * b.r * 1.1 - (dot2(m) - along * along);
        if h > 0 && along - sqrt(h) < near { near = along - sqrt(h); best = i; where = eye + look * near - b.at; }
    }
    return best, where;
}

// The script: where each bubble is blown, from when to when.
struct Blow { from: f64, to: f64, x: f64, y: f64 }
let SCRIPT = [Blow { 0.2, 1.7, -0.62, 0.42 }, Blow { 2.2, 3.2, 0.30, 0.50 }, Blow { 4.0, 6.0, -0.10, 0.22 }, Blow { 6.8, 7.5, 0.75, 0.62 }, Blow { 8.3, 9.6, -0.85, 0.50 }, Blow { 10.4, 11.1, 0.30, 0.40 }];
var was_down = false;

export "soap-bubbles" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if skin_pass.id == 0 { build(); }
    joins = toggle("joins");
    wobbles = toggle("wobbles");
    let water = number_control("water", 0.5);

    let eye = double3 { 0.25 * sin(time * 0.22), 1.12, 3.75 };
    let cam = tabletop::camera(eye, double3 { 0.0, 0.90, 0.0 }, 0.285);
    let look = tabletop::ray(cam, px, py);
    let down = hover && pointer_down();
    let steps, reset = tabletop::advance(time, dt, LOOP, down, 9.0);
    if reset { clear_air(); }
    let there = eye + look * (-eye.z / look.z);
    let to = double3 { clamp(there.x, -1.25, 1.25), clamp(there.y, 0.10, 1.55), 0.0 };
    if down && !was_down {
        let i, from = aimed(eye, look);
        if i >= 0 { pop(i, from); } else { wand = to; blow(); }
    }
    if !down && tabletop::someone_plays() { let_go(); }
    was_down = down;

    for n in steps {
        let t = tabletop::script_time();
        if tabletop::someone_plays() {
            if blowing >= 0 { wand += (to - wand) * 0.10; }
            wand_up = clamp(wand_up + (if blowing >= 0 { 0.08 } else { -0.03 }), 0.0, 1.0);
        } else {
            wand_up = 0;
            var turn = -1;
            for s, i in SCRIPT { if t > s.from - 0.35 { turn = i; } }
            if turn >= 0 {
                let s = SCRIPT[turn];
                if t < s.to + 0.45 {
                    wand_up = tabletop::ramp(t, s.from - 0.35, s.from - 0.05) - tabletop::ramp(t, s.to + 0.15, s.to + 0.45);
                    wand = double3 { s.x + 0.05 * sin(t * 2), s.y - 0.5 * (1 - tabletop::ramp(t, s.from - 0.35, s.from)), 0.0 };
                    if t >= s.from && t < s.to { blow(); } else if t >= s.to { let_go(); }
                }
            }
            // Near the end they pop one after another.
            if t > 12.6 && (t * 120) as i64 % 90 == 0 {
                for b, i in bubbles {
                    if b.alive && b.popping < 0 { pop(i, double3 { 0.6, 0.5, 0.6 }); break; }
                }
            }
        }
        step(time, 0.085 - 0.07 * water);
        tabletop::step_script();
    }

    tabletop::begin(cam, tabletop::Light { toward: double3 { -0.70, 0.62, 0.62 }, sun: 1.25, sky: 0.42 }, tabletop::SLATE, time, -2.6, 0.88);
    let paints = [float4 { 0.55, 0.58, 0.60, 0.75 }, float4 { 0.04, 0.20, 0.36, 0.8 }, float4 { 0.72, 0.16, 0.06, 0.7 }, float4 { 0.80, 0.66, 0.36, 0.2 }, float4 { 0.78, 0.84, 0.90, 0.6 }, float4_0, float4_0, float4_0];
    let held = gfx::translate(tabletop::slim(wand));
    for m in 3 {
        let onto = tabletop::shadow_begin(m);
        if m < 2 {
            tabletop::draw_solid(things, onto, paints, false);
            if wand_up > 0.02 { tabletop::draw_solid(loop_mesh, onto, paints, false, held); }
        } else {
            for b in bubbles {
                if b.alive && b.popping < 0 {
                    let r = b.r as f32;
                    let p = tabletop::slim(b.at);
                    tabletop::draw_solid(round_mesh, onto, paints, false, gfx::mat4 { float4 { r, 0.0, 0.0, 0.0 }, float4 { 0.0, r, 0.0, 0.0 }, float4 { 0.0, 0.0, r, 0.0 }, float4 { p.x, p.y, p.z, 1.0 } });
                }
            }
        }
        tabletop::shadow_end();
    }
    let onto = tabletop::picture_begin();
    tabletop::draw_solid(things, onto, paints, true);
    if wand_up > 0.02 { tabletop::draw_solid(loop_mesh, onto, paints, true, held); }
    tabletop::picture_behind();
    gfx::bind(skin_pass);
    tabletop::share();
    tabletop::use_behind();
    var skins = Skins { [float4_0; 12], [float4_0; 12], [float4_0; 12], [float4_0; 12], tabletop::four(tabletop::on("rainbow"), if joins { 1 } else { 0 }, tabletop::on("thickness"), 0) };
    for b, i in bubbles {
        skins.ball[i] = tabletop::wide(b.at, b.r);
        skins.pulled[i] = tabletop::wide(b.along, b.stretch);
        skins.film_of[i] = tabletop::four((0.18 + 0.82 * max(b.thick, 0.0)) * (0.55 + 0.9 * water), b.seed, b.popping, if b.alive { 1 } else { 0 });
        skins.hole[i] = tabletop::wide(b.hole, 0);
    }
    gfx::uniforms(gfx::FRAGMENT, 1, skins);
    gfx::draw(3);
    gfx::bind(drop_pass);
    tabletop::share();
    var spots: float4[96] = [float4_0; 96];
    for d, i in drops { spots[i] = tabletop::wide(d.at, max(d.size, 0.0)); }
    gfx::uniforms(gfx::VERTEX, 1, spots);
    gfx::draw_instanced(6, DROPS);
    tabletop::finish();
}
