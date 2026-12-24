namespace paper_lesson;
import stage;
import tabletop;
import std;
import math;
import vec;
import gfx;

// Paper bends but does not stretch, and it remembers. Bend it a little and it springs back.
// Bend it too far and the fibres break: the fold becomes the new shape it wants to return to.

// ---- how it moves ----
let ACROSS = 37;
let DOWN = 47;
let COUNT = 37 * 47;
let GAP = 0.0475;            // the distance between neighbours
let STEP = 1.0 / 60.0;
let LOOP = 15.0;
let APART = 0.036;           // two layers never come closer than this

var at: double3[1739] = [double3_0; 1739];
var was: double3[1739] = [double3_0; 1739];
// The shape each spot wants: the distance over two gaps, across and down. A crease shortens it.
var fold_x: f64[1739] = [0.0; 1739];
var fold_z: f64[1739] = [0.0; 1739];
var full_x: f64[1739] = [0.0; 1739];     // the same distances in a new sheet
var full_z: f64[1739] = [0.0; 1739];
var gaps: double4[1739] = [double4 { 0.0, 0.0, 0.0, 0.0 }; 1739];    // to the next point: across, down and along both diagonals
var worn: f64[1739] = [0.0; 1739];       // how badly the fibres broke here
var heads: i32[4096] = [0; 4096];
var next: i32[1739] = [0; 1739];
var stiff = 0.5;
var remembers = true;
var squeeze = 0.0;           // how far the hands have closed: 0 open, 1 a tight ball
var spread = 0.0;            // how hard the edges are pulled apart
var hands = double3_0;

fn flat(i: i64, j: i64) -> double3 {
    // The points are scattered a little, because a perfect grid folds only along its own lines.
    let odd = j * ACROSS + i;
    let in_x = if i > 0 && i < ACROSS - 1 { 0.62 * (tabletop::chance(odd) - 0.5) } else { 0.0 };
    let in_z = if j > 0 && j < DOWN - 1 { 0.62 * (tabletop::chance(odd + 5000) - 0.5) } else { 0.0 };
    return double3 { (i - (ACROSS - 1) / 2 + in_x) * GAP, 0.02, (j - (DOWN - 1) / 2 + in_z) * GAP };
}
fn new_sheet() {
    squeeze = 0;
    spread = 0;
    for j in DOWN {
        for i in ACROSS {
            let k = j * ACROSS + i;
            at[k] = flat(i, j);
            // No sheet is perfectly flat. These small bumps decide where it buckles first.
            at[k].y += 0.012 + 0.010 * sin(i * 0.55 + 1.3 * sin(j * 0.21)) * sin(j * 0.43 + i * 0.13);
            was[k] = at[k];
            worn[k] = 0;
            let here = flat(i, j);
            full_x[k] = length(flat(i + 2, j) - here);
            full_z[k] = length(flat(i, j + 2) - here);
            fold_x[k] = full_x[k];
            fold_z[k] = full_z[k];
            gaps[k] = double4 { length(flat(i + 1, j) - here), length(flat(i, j + 1) - here), length(flat(i + 1, j + 1) - here), length(flat(i + 1, j) - flat(i, j + 1)) };
        }
    }
}

fn pull(a: i64, b: i64, want: f64, strength: f64) {
    let d = at[b] - at[a];
    let r = max(length(d), 0.00001);
    let fix = d * ((r - want) / r * strength * 0.5);
    at[a] += fix;
    at[b] -= fix;
}

// Springy up to a point. Past it, the shape it wants moves toward the shape it is in.
// A broken fold resists less, so the next bend happens there too. That makes sharp lines.
fn bend(a: i64, middle: i64, b: i64, want: f64) {
    let d = at[b] - at[a];
    let r = max(length(d), 0.00001);
    let fix = d * ((r - want) / r * (0.10 + 0.75 * stiff) * (1 - 0.75 * worn[middle]) * 0.5);
    at[a] += fix;
    at[b] -= fix;
}
fn remember(a: i64, middle: i64, b: i64, want: f64&, full: f64) {
    let r = length(at[b] - at[a]);
    if r < want * 0.90 { want += (max(r, 0.6 * GAP) - want * 0.90) * 0.35; }
    // Pulling a crease open flattens it a little, never all the way.
    if r > want * 1.12 { want += (r - want * 1.12) * 0.05; }
    worn[middle] = max(worn[middle], min(1.0, (1 - r / full) * 1.8));
}

fn room_of(p: double3) -> i64 {
    let x = floor(p.x / 0.05) as i64;
    let y = floor(p.y / 0.05) as i64;
    let z = floor(p.z / 0.05) as i64;
    return (x * 73 + y * 1021 + z * 3547) & 4095;
}
// Sort the points into small boxes, so that each one only has to look at its neighbours.
fn keep_layers_apart() {
    for i in 4096 { heads[i] = -1; }
    for i in COUNT {
        let c = room_of(at[i]);
        next[i] = heads[c];
        heads[c] = i as i32;
    }
    for i in COUNT {
        let p = at[i];
        // Half of the boxes around it are enough: the other half finds this point from its side.
        for n in 14 {
            let m = n + 13;
            var j: i64 = if n == 0 { next[i] as i64 } else { heads[room_of(p + double3 { (m % 3 - 1) * 0.05, (m / 3 % 3 - 1) * 0.05, (m / 9 - 1) * 0.05 })] as i64 };
            while j >= 0 {
                let k = j;
                j = next[j];
                // Close neighbours in the sheet are allowed to be close.
                if abs(k % ACROSS - i % ACROSS) < 2 && abs(k / ACROSS - i / ACROSS) < 2 { continue; }
                let d = at[k] - at[i];
                let r = dot(d, d);
                if r < APART * APART && r > 0.0000001 {
                    let far = sqrt(r);
                    let push = d * ((APART - far) / far * 0.5);
                    at[i] -= push;
                    at[k] += push;
                }
            }
        }
    }
}

fn step() {
    for i in COUNT {
        let p = at[i];
        let speed = (p - was[i]) * 0.965;
        was[i] = p;
        at[i] = p + speed;
        at[i].y -= 6.0 * STEP * STEP;
    }
    // The hands: a ball that closes round the sheet, with knuckles.
    let grip = 1.75 - 1.36 * squeeze;
    for round in 6 {
        for j in DOWN {
            for i in ACROSS {
                let k = j * ACROSS + i;
                if i < ACROSS - 1 { pull(k, k + 1, gaps[k].x, 0.95); }
                if j < DOWN - 1 { pull(k, k + ACROSS, gaps[k].y, 0.95); }
                if i < ACROSS - 1 && j < DOWN - 1 {
                    pull(k, k + ACROSS + 1, gaps[k].z, 0.5);
                    pull(k + 1, k + ACROSS, gaps[k].w, 0.5);
                }
                if i < ACROSS - 2 { bend(k, k + 1, k + 2, fold_x[k]); }
                if j < DOWN - 2 { bend(k, k + ACROSS, k + 2 * ACROSS, fold_z[k]); }
            }
        }
        if round == 3 && spread == 0 { keep_layers_apart(); }
        for i in COUNT {
            if squeeze > 0 {
                let d = at[i] - hands;
                let r = max(length(d), 0.0001);
                let knuckle = 0.10 * sin(d.x / r * 6 + 1) * sin(d.y / r * 5) * sin(d.z / r * 7 + 2);
                let most = grip * (1 + knuckle);
                if r > most { at[i] = hands + d * (most / r); }
            }
            if spread > 0 {
                let x = i % ACROSS;
                let z = i / ACROSS;
                if x == 0 || z == 0 || x == ACROSS - 1 || z == DOWN - 1 {
                    var to = flat(x, z) * 0.965;
                    to.y = 0.10;
                    at[i] += (to - at[i]) * (0.05 * spread);
                }
            }
            if at[i].y < 0.012 {
                at[i].y = 0.012;
                // Paper grips the desk a little.
                at[i].x += (was[i].x - at[i].x) * 0.25;
                at[i].z += (was[i].z - at[i].z) * 0.25;
            }
        }
    }
    for j in DOWN {
        for i in ACROSS {
            let k = j * ACROSS + i;
            if remembers {
                if i < ACROSS - 2 { remember(k, k + 1, k + 2, fold_x[k], full_x[k]); }
                if j < DOWN - 2 { remember(k, k + ACROSS, k + 2 * ACROSS, fold_z[k], full_z[k]); }
            } else {
                fold_x[k] = full_x[k];
                fold_z[k] = full_z[k];
                worn[k] = 0;
            }
        }
    }
}

// ---- how it looks ----
let PAPER_VS = embed_shader("vert", tabletop::VERT_HEAD, tabletop::BLOCK, """
    layout(location = 0) in vec4 at;       // position, broken fibres
    layout(location = 1) in vec4 facing;
    layout(set = 1, binding = 1) uniform Place { mat4 place; mat4 onto; };
    layout(location = 0) out vec3 world;
    layout(location = 1) out vec3 normal;
    layout(location = 2) out vec3 page;    // place on the page, broken fibres
    void main() {
        world = at.xyz;
        normal = facing.xyz;
        // Both places on the page travel in one number.
        page = vec3(floor(facing.w / 4.0) / 1000.0, mod(facing.w, 4.0), at.w);
        gl_Position = onto * vec4(world, 1.0);
    }
""");
let PAPER_FS = embed_shader("frag", tabletop::FRAG_HEAD, tabletop::BLOCK, tabletop::TOOLS, """
    layout(location = 0) in vec3 world;
    layout(location = 1) in vec3 normal;
    layout(location = 2) in vec3 page;
    layout(set = 3, binding = 1) uniform Paper { vec4 look; };   // show creases
    // Ink along a line from a to b, drawn by a slightly shaky hand.
    float ink(vec2 p, vec2 a, vec2 b) {
        vec2 d = b - a, q = p - a;
        q += 0.006 * vec2(noise(p * 21.0) - 0.5, noise(p * 23.0 + 9.0) - 0.5);
        float r = length(q - d * clamp(dot(q, d) / dot(d, d), 0.0, 1.0));
        return smoothstep(0.0095, 0.0045, r);
    }
    float loop_ink(vec2 p, vec2 c, float size) {
        p += 0.010 * vec2(noise(p * 17.0) - 0.5, noise(p * 19.0 + 9.0) - 0.5);
        return smoothstep(0.0095, 0.0045, abs(length(p - c) - size));
    }
    // A page from a notebook, with a plan for a level.
    vec3 drawing(vec2 p) {
        vec3 sheet = vec3(0.88, 0.85, 0.77);
        float rule = smoothstep(0.0045, 0.0015, abs(fract(p.y / 0.095) - 0.5) * 0.095) * step(0.27, p.y);
        sheet = mix(sheet, vec3(0.38, 0.56, 0.72), 0.55 * rule);
        sheet = mix(sheet, vec3(0.80, 0.22, 0.20), 0.6 * smoothstep(0.005, 0.002, abs(p.x - 0.23)));
        float pen = 0.0, red = 0.0, gold = 0.0;
        // Ground, a gap, a step and a tower.
        vec2 line[9] = vec2[9](vec2(0.30, 1.62), vec2(0.72, 1.60), vec2(0.73, 1.93), vec2(0.96, 1.93), vec2(0.95, 1.50), vec2(1.17, 1.49), vec2(1.18, 1.27), vec2(1.62, 1.28), vec2(1.62, 1.28));
        for (int i = 0; i < 7; i++) pen = max(pen, ink(p, line[i], line[i + 1]));
        for (int i = 0; i < 5; i++) {
            float x = 0.755 + 0.041 * float(i);
            red = max(red, max(ink(p, vec2(x, 1.92), vec2(x + 0.02, 1.84)), ink(p, vec2(x + 0.02, 1.84), vec2(x + 0.04, 1.92))));
        }
        // The hero, and the jump over the spikes.
        pen = max(pen, loop_ink(p, vec2(0.46, 1.36), 0.055));
        pen = max(pen, max(ink(p, vec2(0.46, 1.415), vec2(0.46, 1.51)), max(ink(p, vec2(0.46, 1.51), vec2(0.415, 1.605)), ink(p, vec2(0.46, 1.51), vec2(0.51, 1.60)))));
        pen = max(pen, max(ink(p, vec2(0.46, 1.44), vec2(0.38, 1.40)), ink(p, vec2(0.46, 1.44), vec2(0.55, 1.39))));
        for (int i = 0; i < 7; i++) {
            float a = 0.10 + float(i) * 0.125, b = a + 0.07;
            vec2 u = vec2(0.56 + 0.46 * a, 1.42 - 1.25 * a * (1.0 - a)), w = vec2(0.56 + 0.46 * b, 1.42 - 1.25 * b * (1.0 - b));
            red = max(red, ink(p, u, w));
        }
        for (int i = 0; i < 3; i++) gold = max(gold, loop_ink(p, vec2(0.69 + 0.10 * float(i), 0.98 + 0.03 * abs(float(i) - 1.0)), 0.032));
        // The flag at the end, a sun, and a title nobody can read.
        pen = max(pen, ink(p, vec2(1.45, 1.27), vec2(1.46, 0.92)));
        red = max(red, max(ink(p, vec2(1.46, 0.92), vec2(1.60, 0.98)), ink(p, vec2(1.60, 0.98), vec2(1.46, 1.05))));
        gold = max(gold, loop_ink(p, vec2(1.44, 0.52), 0.075));
        vec2 s = p - vec2(1.44, 0.52);
        float ray = abs(fract(atan(s.y, s.x) / 6.28318 * 9.0) - 0.5);
        gold = max(gold, smoothstep(0.06, 0.03, 0.5 - ray) * step(0.105, length(s)) * step(length(s), 0.16));
        for (int row = 0; row < 2; row++) {
            float y = 0.17 + 0.30 * float(row), end = row == 0 ? 0.98 : 1.10;
            float wave = 0.028 * sin(p.x * 78.0 + 3.0 * sin(p.x * 21.0)) * (0.6 + noise(vec2(p.x * 9.0, y)));
            float word = step(0.16, noise(vec2(p.x * 8.0, y * 40.0)));
            pen = max(pen, smoothstep(0.010, 0.004, abs(p.y - y - wave) / (1.0 + 1.2 * abs(cos(p.x * 78.0)))) * step(0.32, p.x) * step(p.x, end) * word);
        }
        sheet = mix(sheet, vec3(0.035, 0.055, 0.20), 0.90 * pen);
        sheet = mix(sheet, vec3(0.72, 0.06, 0.05), 0.85 * red);
        return mix(sheet, vec3(0.86, 0.46, 0.03), 0.9 * gold);
    }
    // Distance to the nearest wrinkle in a random net of them.
    float net(vec2 p) {
        vec2 c = floor(p), f = fract(p);
        float a = 9.0, b = 9.0;
        for (int j = -1; j < 2; j++) for (int i = -1; i < 2; i++) {
            vec2 o = vec2(i, j), r = o + vec2(hash(c + o), hash(c + o + 37.0)) - f;
            float d = dot(r, r);
            if (d < a) { b = a; a = d; } else b = min(b, d);
        }
        return sqrt(b) - sqrt(a);
    }
    void main() {
        vec3 v = normalize(eye.xyz - world), l = toward.xyz;
        // Creased paper is made of flat pieces, so lean toward the tilt of each flat piece.
        vec3 flat_n = normalize(cross(dFdx(world), dFdy(world))), n = normalize(normal);
        if (dot(flat_n, n) < 0.0) flat_n = -flat_n;
        bool front = n.y == n.y && dot(n, v) > 0.0;
        float broken = clamp(page.z, 0.0, 1.0);
        n = normalize(mix(n, flat_n, 0.45));
        if (dot(n, v) < 0.0) n = -n;
        // Wrinkles too small for the points. They only show where the fibres broke.
        vec2 q = page.xy * 11.0;
        float w = net(q), e = 0.05;
        vec2 slope = vec2(net(q + vec2(e, 0.0)) - w, net(q + vec2(0.0, e)) - w) / e;
        float near = smoothstep(0.35, 0.0, w) * broken;
        n = normalize(n + near * 0.30 * vec3(slope.x, 0.0, slope.y));
        vec3 paint = front ? drawing(page.xy) : vec3(0.86, 0.83, 0.75);
        paint *= 0.95 + 0.07 * noise(page.xy * vec2(260.0, 190.0)) + 0.03 * noise(page.xy * 40.0);
        // A broken ridge loses its ink and gathers dirt.
        float ridge = smoothstep(0.09, 0.0, w) * smoothstep(0.15, 0.6, broken);
        paint = mix(paint, vec3(0.90, 0.87, 0.80), 0.55 * ridge);
        paint *= 1.0 - 0.10 * smoothstep(0.3, 0.9, broken);

        float lit = dot(n, l);
        float open = sunlight(world + n * 0.018), seen = open_sky(world + n * 0.03);
        vec3 col = paint * (sunshine() * max(lit, 0.0) * open + skylight() * (0.60 + 0.40 * n.y) * seen);
        // It is thin enough to glow when the light is on the other side.
        col += paint * vec3(1.0, 0.80, 0.52) * sunshine() * max(-lit, 0.0) * 0.42 * mix(0.35, 1.0, open);
        col += paint * vec3(0.55, 0.36, 0.20) * 0.30 * (0.5 - 0.5 * n.y) * seen;
        if (look.x > 0.5) {
            vec3 heat = mix(vec3(0.10, 0.22, 0.50), mix(vec3(0.95, 0.55, 0.06), vec3(1.0, 0.08, 0.03), smoothstep(0.35, 0.9, broken)), smoothstep(0.05, 0.4, broken));
            col = heat * (0.35 + 1.1 * max(lit, 0.0) * open + 0.35 * seen);
        }
        color = vec4(film(col), 1.0);
    }
""");

var paper_pass = gfx::Pipeline { 0 };
var paper_depth = gfx::Pipeline { 0 };
var sheet = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };
var things = tabletop::Mesh { gfx::Buffer { 0 }, gfx::Buffer { 0 }, 0 };

fn build() {
    paper_pass = tabletop::solid_shader(PAPER_VS, PAPER_FS);
    paper_depth = tabletop::solid_shader(PAPER_VS, tabletop::DEPTH_FS);
    sheet = tabletop::grid_mesh(ACROSS, DOWN, false);
    tabletop::shape_begin();
    // A pencil with six sides, and a rubber.
    let tip = double3 { 1.62, 0.062, 1.05 };
    let along = normalize(double3 { -0.20, 0.0, -1.0 });
    tabletop::add_lathe(tip, along, [double2 { 0.0, 0.0 }, double2 { 0.0, 0.004 }, double2 { 0.055, 0.019 }][..], 0, 12);
    tabletop::add_lathe(tip, along, [double2 { 0.055, 0.019 }, double2 { 0.19, 0.060 }][..], 1, 12);
    tabletop::add_lathe(tip, along, [double2 { 0.19, 0.060 }, double2 { 1.55, 0.060 }][..], 2, 6);
    tabletop::add_lathe(tip, along, [double2 { 1.55, 0.062 }, double2 { 1.68, 0.062 }][..], 3, 20);
    tabletop::add_lathe(tip, along, [double2 { 1.68, 0.056 }, double2 { 1.78, 0.056 }, double2 { 1.81, 0.040 }, double2 { 1.815, 0.0 }][..], 4, 20);
    tabletop::add_box(double3 { -1.55, 0.09, -0.62 }, double3 { 0.17, 0.09, 0.28 }, 0.03, 4);
    tabletop::add_box(double3 { -1.55, 0.09, -0.50 }, double3 { 0.176, 0.096, 0.18 }, 0.01, 5);
    things = tabletop::bake();
}

fn send_sheet() {
    let verts .= tabletop::verts;
    verts.clear();
    for i in COUNT {
        let home = flat(i % ACROSS, i / ACROSS);
        verts.push(tabletop::Vert { tabletop::wide(at[i], worn[i]), tabletop::four(0, 0, 0, floor((home.x + 0.855) * 1000) * 4 + home.z + 1.0925) });
    }
    tabletop::grid_normals(verts[..], ACROSS, DOWN, false);
    tabletop::send(sheet);
}

export "paper" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if paper_pass.id == 0 { build(); }
    stiff = number_control("stiff", 0.5);
    remembers = toggle("creases");

    let eye = double3 { 0.12 * sin(time * 0.3), 2.95, 2.35 };
    let cam = tabletop::camera(eye, double3 { 0.02, 0.12, 0.03 }, 0.345);
    let look = tabletop::ray(cam, px, py);
    let touch = eye + look * ((0.40 - eye.y) / look.y);
    let pressing = hover && pointer_down();

    let steps, reset = tabletop::advance(time, dt, LOOP, pressing, 9.0, STEP);
    if reset { new_sheet(); }
    for i in steps {
        let t = tabletop::script_time();
        if tabletop::someone_plays() {
            // Hold to crumple, let go to open.
            if pressing {
                spread = 0;
                squeeze = min(1.0, squeeze + STEP / 1.7);
                let gap = double3 { clamp(touch.x, -1.2, 1.2), 0.46, clamp(touch.z, -0.8, 0.8) } - hands;
                hands += gap * min(1.0, 0.03 / max(length(gap), 0.0001));
                quiet = 0;
            } else {
                squeeze = 0;
                quiet += STEP;
                spread = tabletop::ramp(quiet, 0.5, 2.5) * (1 - tabletop::ramp(quiet, 3.4, 4.0));
            }
        } else {
            squeeze = tabletop::ramp(t, 1.0, 4.2) * (if t < 5.4 { 1.0 } else { 0.0 });
            spread = tabletop::ramp(t, 6.6, 8.6) * (1 - tabletop::ramp(t, 10.0, 10.7));
            hands = double3 { 0.0, 0.46, 0.0 };
        }
        step();
        tabletop::step_script(STEP);
    }
    send_sheet();

    tabletop::begin(cam, tabletop::Light { toward: double3 { -0.85, 0.55, -0.35 }, sun: 1.7, sky: 0.55 }, tabletop::WALNUT, time);
    let paints = [float4 { 0.03, 0.03, 0.035, 0.5 }, float4 { 0.72, 0.50, 0.28, 0.0 }, float4 { 0.88, 0.48, 0.03, 0.6 }, float4 { 0.75, 0.74, 0.70, 1.8 },
                  float4 { 0.80, 0.27, 0.25, 0.05 }, float4 { 0.07, 0.18, 0.36, 0.2 }, float4_0, float4_0];
    for k in 2 {
        let onto = tabletop::shadow_begin(k);
        tabletop::draw_solid(things, onto, paints, false);
        gfx::bind(paper_depth);
        tabletop::share();
        gfx::uniforms(gfx::VERTEX, 1, tabletop::Place { gfx::mat4_identity, onto });
        tabletop::draw_mesh(sheet);
        tabletop::shadow_end();
    }
    tabletop::shadow_begin(2);
    tabletop::shadow_end();
    let onto = tabletop::picture_begin();
    tabletop::draw_solid(things, onto, paints, true);
    gfx::bind(paper_pass);
    tabletop::share();
    tabletop::maps();
    gfx::uniforms(gfx::VERTEX, 1, tabletop::Place { gfx::mat4_identity, onto });
    gfx::uniforms(gfx::FRAGMENT, 1, tabletop::four(tabletop::on("strain"), 0, 0, 0));
    tabletop::draw_mesh(sheet);
    tabletop::finish();
}
var quiet = 0.0;
