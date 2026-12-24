namespace clay_lesson;
import stage;
import tabletop;
import std;
import math;
import vec;
import gfx;

// Clay is a skin of points that stay where they are put. A finger pushes the points out of its
// way, and the clay that was there has to go somewhere, so it swells up round the finger.

// ---- how it moves ----
let ROUND = 150;             // points round the lump
let ROWS = 96;               // and from its foot to its top
let COUNT = 150 * 96;
let LOOP = 17.0;
let MIDDLE = double3 { 0.0, 0.60, 0.0 };

// The places, and the shape before anyone touched it.
fn spots() -> double3[:] { tabletop::spots[..COUNT] }
fn home() -> double3[:] { tabletop::spots[COUNT..2 * COUNT] }
fn faces() -> double3[:] { tabletop::spots[2 * COUNT..3 * COUNT] }     // which way is out

struct Print { at: float4, along: float4 }
var prints: Print[32] = [Print { float4_0, float4_0 }; 32];
var newest = 0;
var size = 0.15;             // radius of the finger
var keeps = true;
var swells = true;

struct Hand { on: bool = false, tip: double3 = double3_0, into: double3 = double3_0, side: double3 = double3_0, gap: f64 = 0, pinch: bool = false, size: f64 = 0.15, speed: f64 = 0.022 }
var hand = Hand {};

// A squashed ball with a flat foot.
fn lump(i: i64, j: i64) -> double3 {
    let a = i * 2 * PI / ROUND;
    let b = PI * (j + 0.35) / (ROWS - 0.3);
    let d = double3 { sin(b) * sin(a), -cos(b), sin(b) * cos(a) };
    var p = double3 { d.x * 0.86, d.y * 0.70, d.z * 0.76 };
    p = p * (1 + 0.025 * sin(3 * a + 2 * d.y) * sin(b) + 0.02 * sin(5 * d.y + 2 * a) * sin(b));
    p += MIDDLE;
    let foot = 0.012 + 0.03 * max(0.0, d.y + 0.6);
    // Bend the underside flat instead of cutting it off.
    let low = p.y - foot;
    p.y = foot + 0.5 * (low + sqrt(low * low + 0.006));
    return p;
}
fn new_lump() {
    tabletop::spots.resize(3 * COUNT, double3_0);
    let at = spots();
    let start = home();
    for j in ROWS {
        for i in ROUND {
            at[j * ROUND + i] = lump(i, j);
            start[j * ROUND + i] = at[j * ROUND + i];
        }
    }
    for i in 32 { prints[i] = Print { float4_0, float4_0 }; }
    newest = 0;
    find_faces();
}
fn find_faces() {
    let at = spots();
    let out = faces();
    for j in ROWS {
        let up = min(j + 1, ROWS - 1) * ROUND;
        let down = max(j - 1, 0) * ROUND;
        for i in ROUND {
            let a = at[j * ROUND + (i + 1) % ROUND] - at[j * ROUND + (i + ROUND - 1) % ROUND];
            let b = at[up + i] - at[down + i];
            out[j * ROUND + i] = normalize(cross(a, b) + double3 { 0.0, 0.0000000001, 0.0 });
        }
    }
}

// The point nearest to a line of sight, on the side that faces the eye.
fn seen_spot(eye: double3, look: double3) -> i64 {
    let at = spots();
    let out = faces();
    var best = 0.03;
    var found = -1;
    var near = 1000.0;
    for k in COUNT {
        let d = at[k] - eye;
        let z = dot(d, look);
        let off = length(d - look * z);
        if off < best && z < near + 0.12 && dot(out[k], look) < 0.1 {
            if off < 0.012 || found < 0 || off < length(at[found] - eye - look * dot(at[found] - eye, look)) { found = k; near = min(near, z); }
        }
    }
    return found;
}

// A ball-shaped fingertip at f, moving along `into`, pushes everything in front of it.
fn press(f: double3, into: double3, r: f64) {
    let at = spots();
    let out = faces();
    var taken = 0.0;
    var rim = 0.0;
    for k in COUNT {
        let d = at[k] - f;
        if dot(d, d) > 5.3 * r * r { continue; }
        let far = length(d);
        if far < r {
            // Slide the point along the push until it lies on the fingertip.
            let along = dot(d, into);
            let go = -along + sqrt(max(0.0, along * along - far * far + r * r));
            at[k] += into * go;
            taken += go;
        } else {
            let w = (far / r - 1) / 1.3;
            if w < 1 { rim += w * (1 - w) * (1 - w); }
        }
    }
    if taken <= 0 || rim <= 0 { return; }
    // The clay that was pushed away comes up in a ring round the finger.
    if swells {
        let share = min(taken / rim * 0.62, 0.02);
        for k in COUNT {
            let d = at[k] - f;
            let far = length(d);
            if far >= r && far < 2.3 * r {
                let w = (far / r - 1) / 1.3;
                at[k] += out[k] * (share * w * (1 - w) * (1 - w));
            }
        }
    }
    smooth_near(f, 2.4 * r, 0.10);
}

// Two fingertips close along `side`. The clay between them gets thin and long.
fn pinch(f: double3, away: double3, side: double3, r: f64, speed: f64) {
    let at = spots();
    for k in COUNT {
        let d = at[k] - f;
        let far = length(d) / (2.5 * r);
        if far >= 1 { continue; }
        let w = (1 - far * far) * (1 - far * far);
        let across = dot(d, side);
        at[k] += side * (-across * 1.5 * speed * w) + away * (speed * w * 0.30);
    }
    smooth_near(f, 2.5 * r, 0.05);
}

// Move each point a little toward the middle of its neighbours, so the skin stays even.
fn smooth_near(f: double3, reach: f64, strength: f64) {
    let at = spots();
    for j in 1..ROWS - 1 {
        for i in ROUND {
            let k = j * ROUND + i;
            let d = at[k] - f;
            let far = dot(d, d) / (reach * reach);
            if far >= 1 { continue; }
            let mean = (at[j * ROUND + (i + 1) % ROUND] + at[j * ROUND + (i + ROUND - 1) % ROUND] + at[k + ROUND] + at[k - ROUND]) * 0.25;
            at[k] += (mean - at[k]) * (strength * (1 - far));
        }
    }
}

fn leave_print(k: i64, side: double3, r: f64) {
    let h = home()[k];
    let last = prints[newest].at;
    let moved = length(h - double3 { last.x as f64, last.y as f64, last.z as f64 });
    // A finger that stays keeps the same print. A finger that slides leaves a new one now and then.
    if moved > r * 0.8 || last.w == 0 {
        newest = (newest + 1) % 32;
        prints[newest] = Print { tabletop::wide(h, r), tabletop::wide(side, 0) };
    }
    let depth .= prints[newest].along;
    depth.w = min(1.0 as f32, depth.w + 0.06 as f32);
}

fn step() {
    let at = spots();
    let start = home();
    if !keeps {
        // Rubber, for comparison: every point is pulled back to where it began.
        for k in COUNT { at[k] += (start[k] - at[k]) * 0.05; }
        for i in 32 { prints[i].along.w *= 0.95 as f32; }
    }
    if hand.on {
        if hand.pinch {
            pinch(hand.tip, hand.into * -1.0, hand.side, hand.size, hand.speed);
        } else {
            press(hand.tip - hand.into * hand.size, hand.into, hand.size);
        }
    }
    for k in COUNT { at[k].y = max(at[k].y, 0.012); }
    find_faces();
}

// ---- the script: ears, eyes, a nose and a smile ----
struct Act { from: f64, to: f64, x: f64, y: f64, z: f64, u: f64, v: f64, w: f64, pinch: bool, size: f64, deep: f64 }
let ACTS = [
    Act { 0.8, 2.3, -0.62, 0.80, 0.10, -0.66, 0.82, 0.10, true, 0.150, 0.022 },
    Act { 2.9, 4.4, 0.62, 0.80, 0.10, 0.66, 0.82, 0.10, true, 0.150, 0.022 },
    Act { 5.1, 6.1, -0.37, 0.26, 0.92, -0.37, 0.26, 0.92, false, 0.115, 0.115 },
    Act { 6.7, 7.7, 0.37, 0.26, 0.92, 0.37, 0.26, 0.92, false, 0.115, 0.115 },
    Act { 8.4, 9.1, 0.0, 0.10, 1.0, 0.0, 0.10, 1.0, true, 0.085, 0.009 },
    Act { 10.0, 12.2, -0.36, -0.10, 0.90, 0.36, -0.10, 0.90, false, 0.058, 0.055 },
];
fn follow_script(t: f64) {
    hand.on = false;
    hand.gap = 0.9;
    for a in ACTS {
        if t < a.from - 0.5 || t > a.to + 0.45 { continue; }
        let k = clamp((t - a.from) / (a.to - a.from), 0.0, 1.0);
        let sag = if a.x != a.u && !a.pinch { -0.27 * (1 - (2 * k - 1) * (2 * k - 1)) } else { 0.0 };
        let x = a.x + (a.u - a.x) * k;
        let y = a.y + (a.v - a.y) * k + sag;
        let z = a.z + (a.w - a.z) * k;
        let skin = home()[skin_home(x, y, z)];
        hand.into = normalize(MIDDLE + double3 { 0.0, -0.05, 0.0 } - skin);
        hand.pinch = a.pinch;
        hand.speed = a.deep;
        hand.size = a.size * (size / 0.15);
        hand.side = normalize(cross(hand.into, double3 { 0.0, 0.3, 1.0 }));
        if a.pinch && abs(x) < 0.1 { hand.side = double3 { 1.0, 0.0, 0.0 }; }
        // Come in, work, go away.
        let near = tabletop::ramp(t, a.from - 0.5, a.from) - tabletop::ramp(t, a.to, a.to + 0.45);
        hand.gap = 0.9 * (1 - near);
        hand.on = t >= a.from && t <= a.to;
        let deep = if a.pinch { -5.5 * a.deep * k } else { a.deep * min(1.0, k * 1.6) };
        hand.tip = skin + hand.into * deep;
        if hand.on && !a.pinch { leave_print(skin_home(x, y, z), hand.side, hand.size); }
    }
}
// Look from the middle of the untouched lump in this direction and find the skin there.
fn skin_home(x: f64, y: f64, z: f64) -> i64 {
    let start = home();
    let d = normalize(double3 { x, y, z });
    var best = -1.0;
    var found = 0;
    for k in COUNT {
        let c = dot(normalize(start[k] - MIDDLE), d);
        if c > best { best = c; found = k; }
    }
    return found;
}

// ---- how it looks ----
let CLAY_VS = embed_shader("vert", tabletop::VERT_HEAD, tabletop::BLOCK, """
    layout(location = 0) in vec4 at;
    layout(location = 1) in vec4 facing;
    layout(set = 1, binding = 1) uniform Place { mat4 place; mat4 onto; };
    layout(location = 0) out vec3 world;
    layout(location = 1) out vec3 normal;
    layout(location = 2) out vec3 start;
    void main() {
        world = at.xyz;
        normal = facing.xyz;
        // The place on the untouched lump travels in two spare numbers.
        float a = floor(at.w / 8.0) / 512.0;
        start = vec3(a - 2.0, mod(at.w, 8.0) - 2.0, facing.w);
        gl_Position = onto * vec4(world, 1.0);
    }
""");
let CLAY_FS = embed_shader("frag", tabletop::FRAG_HEAD, tabletop::BLOCK, tabletop::TOOLS, """
    layout(location = 0) in vec3 world;
    layout(location = 1) in vec3 normal;
    layout(location = 2) in vec3 start;
    struct Print { vec4 at; vec4 along; };
    layout(set = 3, binding = 1) uniform Prints { Print prints[32]; vec4 look; };
    // The ridges of a fingertip: loops round a middle that open out below it.
    float ridges(vec2 q) {
        q += 0.07 * vec2(sin(q.y * 4.0 + 1.0), sin(q.x * 5.0));
        float r = q.y > 0.0 ? length(q * vec2(1.0, 0.85)) : length(vec2(q.x + 0.35 * q.y * q.y, q.y * 0.35));
        return sin(r * 34.0);
    }
    void main() {
        vec3 n = normalize(normal), v = normalize(eye.xyz - world), l = toward.xyz;
        // At the outline the tilt can point away from the eye. Bring it back to the edge.
        n = normalize(n - v * min(dot(n, v) * 1.05, 0.0));
        vec3 smooth_n = n;
        // Small pits and smears from kneading.
        vec3 out_n = normalize(start - vec3(0.0, 0.6, 0.0));
        vec2 p = (out_n.y > 0.72 ? start.xz : vec2(atan(start.x, start.z) * 0.8, start.y)) * 9.0;
        float e = 0.03, pit = fbm(p * 2.0);
        vec2 slope = vec2(fbm(p * 2.0 + vec2(e, 0.0)) - pit, fbm(p * 2.0 + vec2(0.0, e)) - pit) / e;
        vec3 x = normalize(cross(n, vec3(0.1, 0.9, 0.2))), y = cross(n, x);
        n = normalize(n - (x * slope.x + y * slope.y) * 0.075);
        float polish = 0.0, groove = 0.0;
        if (look.x > 0.5) for (int i = 0; i < 32; i++) {
            Print s = prints[i];
            if (s.along.w < 0.02) continue;
            vec3 d = start - s.at.xyz;
            if (dot(d, d) > s.at.w * s.at.w) continue;
            vec3 a = s.along.xyz, b = normalize(cross(smooth_n, a));
            vec2 q = vec2(dot(d, a), dot(d, b)) / s.at.w;
            float w = smoothstep(0.92, 0.55, length(q)) * s.along.w, h = ridges(q), f = 0.012;
            n = normalize(n - w * 0.026 * (a * (ridges(q + vec2(f, 0.0)) - h) + b * (ridges(q + vec2(0.0, f)) - h)) / f * 0.34);
            groove = max(groove, w * (0.5 - 0.5 * h));
            polish = max(polish, w);
        }
        vec3 paint = mix(vec3(0.33, 0.105, 0.052), vec3(0.44, 0.165, 0.085), pit);
        paint *= 0.92 + 0.14 * noise(p * 11.0);
        float open = sunlight(world + smooth_n * 0.022), seen = open_sky(world + smooth_n * 0.035);
        float lit = max(dot(n, l), 0.0);
        vec3 col = paint * (sunshine() * lit * open + skylight() * (0.62 + 0.38 * n.y) * seen) * (1.0 - 0.28 * groove);
        col += paint * vec3(0.55, 0.36, 0.20) * 0.40 * (0.5 - 0.5 * n.y) * seen;
        // Damp clay has a wide, dull shine. Fingers polish it.
        float shine = pow(max(dot(n, normalize(l + v)), 0.0), mix(14.0, 42.0, polish));
        col += sunshine() * shine * open * mix(0.055, 0.15, polish);
        col += room(reflect(-v, n), 0.45) * mix(0.03, 0.06, polish) * seen;
        color = vec4(film(col), 1.0);
    }
""");

struct Look { prints: Print[32], look: float4 }
var clay_pass = gfx::Pipeline { 0 };
var clay_depth = gfx::Pipeline { 0 };
var skin = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var board = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var finger = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };

fn build() {
    clay_pass = tabletop::solid_shader(CLAY_VS, CLAY_FS);
    clay_depth = tabletop::solid_shader(CLAY_VS, tabletop::DEPTH_FS);
    skin = tabletop::grid_mesh(ROUND, ROWS, true);
    tabletop::shape_begin();
    tabletop::add_finger();
    finger = tabletop::bake();
    // Scraps, a wire loop on a handle and a small bowl of water.
    tabletop::shape_begin();
    for i in 7 {
        let a = i * 2.1;
        let s = 0.05 + 0.05 * tabletop::chance(i);
        tabletop::add_ball(double3 { 1.25 + 0.30 * cos(a), s * 0.55, 0.62 + 0.22 * sin(a) }, double3 { s * 1.3, s * 0.6, s }, 0, 12, 16);
    }
    let bowl = [double2 { 0.0, 0.0 }, double2 { 0.0, 0.20 }, double2 { 0.10, 0.36 }, double2 { 0.27, 0.43 }, double2 { 0.285, 0.42 }, double2 { 0.12, 0.33 }, double2 { 0.05, 0.18 }, double2 { 0.04, 0.0 }];
    tabletop::add_lathe(double3 { -1.55, 0.0, -0.55 }, double3 { 0.0, 1.0, 0.0 }, bowl[..], 1, 48, 1.0, 4);
    tabletop::add_lathe(double3 { -1.55, 0.21, -0.55 }, double3 { 0.0, 1.0, 0.0 }, [double2 { 0.0, 0.385 }, double2 { 0.001, 0.0 }][..], 2, 48);
    let a = double3 { -1.62, 0.05, 0.98 };
    let b = double3 { -1.02, 0.05, 0.74 };
    tabletop::add_rod(a, b, 0.045, 3);
    tabletop::add_rod(a + (b - a) * 0.97, a + (b - a) * 1.12, 0.032, 4);
    board = tabletop::bake();
}

fn send_skin() {
    let at = spots();
    let out = faces();
    let start = home();
    let verts .= tabletop::verts;
    verts.clear();
    for k in COUNT {
        let h = start[k];
        verts.push(tabletop::Vert { tabletop::wide(at[k], floor((h.x + 2) * 512) * 8 + h.y + 2), tabletop::wide(out[k], h.z) });
    }
    tabletop::send(skin);
}

export "clay" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if clay_pass.id == 0 { build(); }
    size = number_control("size", 0.15);
    keeps = toggle("keeps");
    swells = toggle("swells");

    let eye = double3 { 0.25 + 0.55 * sin(time * 0.25), 1.55, 3.35 };
    let cam = tabletop::camera(eye, double3 { 0.0, 0.62, 0.0 }, 0.315);
    let look = tabletop::ray(cam, px, py);
    let pressing = hover && pointer_down();

    let steps, reset = tabletop::advance(time, dt, LOOP, pressing, 12.0, 1.0 / 60.0);
    if reset { new_lump(); }
    for i in steps {
        if tabletop::someone_plays() {
            hand.on = false;
            hand.gap = min(0.9, hand.gap + 0.05);
            if pressing {
                // The finger sinks in where it lands, and slides when the pointer does.
                let k = seen_spot(eye, look);
                if k >= 0 {
                    let p = spots()[k];
                    let into = normalize(look * 0.6 - faces()[k] * 0.4);
                    hand.on = true;
                    hand.gap = 0;
                    hand.pinch = toggle("pinch");
                    hand.size = size;
                    hand.speed = 0.018;
                    hand.into = into;
                    hand.side = normalize(cross(into, double3 { 0.0, 1.0, 0.1 }));
                    hand.tip = if hand.pinch { p } else { p + into * 0.006 };
                    if !hand.pinch { leave_print(k, hand.side, size); }
                }
            }
        } else {
            follow_script(tabletop::script_time());
        }
        step();
        tabletop::step_script(1.0 / 60.0);
    }
    send_skin();

    tabletop::begin(cam, tabletop::Light { toward: double3 { -0.80, 0.72, 0.42 }, sun: 1.75, sky: 0.55 }, tabletop::BENCH, time, -2.6);
    let paints = [float4 { 0.36, 0.12, 0.06, 0.12 }, float4 { 0.16, 0.30, 0.36, 0.7 }, float4 { 0.10, 0.13, 0.13, 1.0 }, float4 { 0.50, 0.28, 0.12, -0.35 },
                  float4 { 0.80, 0.62, 0.30, 1.8 }, float4_0, float4_0, float4_0];
    let flesh = [float4 { 0.66, 0.31, 0.20, 0.25 }, float4 { 0.84, 0.50, 0.40, 0.75 }, float4_0, float4_0, float4_0, float4_0, float4_0, float4_0];
    let shown = hand.gap < 0.88;
    let back = hand.into * (-hand.gap);
    var hands: gfx::mat4[2] = [gfx::mat4_identity; 2];
    let up = normalize(hand.into * -1.0 + double3 { 0.45, 0.55, 0.05 });
    if hand.pinch {
        // Thumb and finger, one from each side.
        for s in 2 {
            let k = s * 2 - 1;
            let p = hand.tip + hand.side * (k * (hand.size * 0.62 + 0.28 * hand.gap)) + back + hand.into * 0.03;
            hands[s] = tabletop::stand(p, normalize(hand.into * -1.0 + hand.side * (k * 0.75)), hand.side * k, hand.size * 0.80);
        }
    } else {
        hands[0] = tabletop::stand(hand.tip + back, up, double3 { 0.3, 1.0, -0.2 }, hand.size);
    }
    for k in 2 {
        let onto = tabletop::shadow_begin(k);
        tabletop::draw_solid(board, onto, paints, false);
        if shown { for h in (if hand.pinch { 2 } else { 1 }) { tabletop::draw_solid(finger, onto, flesh, false, hands[h]); } }
        gfx::bind(clay_depth);
        tabletop::share();
        gfx::uniforms(gfx::VERTEX, 1, tabletop::Place { gfx::mat4_identity, onto });
        tabletop::draw_mesh(skin);
        tabletop::shadow_end();
    }
    tabletop::shadow_begin(2);
    tabletop::shadow_end();
    let onto = tabletop::picture_begin();
    tabletop::draw_solid(board, onto, paints, true);
    if shown { for h in (if hand.pinch { 2 } else { 1 }) { tabletop::draw_solid(finger, onto, flesh, true, hands[h]); } }
    gfx::bind(clay_pass);
    tabletop::share();
    tabletop::maps();
    gfx::uniforms(gfx::VERTEX, 1, tabletop::Place { gfx::mat4_identity, onto });
    gfx::uniforms(gfx::FRAGMENT, 1, Look { prints, tabletop::four(tabletop::on("prints"), 0, 0, 0) });
    tabletop::draw_mesh(skin);
    tabletop::finish();
}
