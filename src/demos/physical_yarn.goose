namespace physical_yarn_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;

// Yarn is two problems. How it moves: a row of points that keep their spacing, resist bending
// and never pass through each other. How it looks: strands wound round that row, covered in fuzz.

// ---- how it moves ----
let COUNT = 230;         // points along the yarn
let GAP = 0.085;         // the distance between neighbours
let THICK = 0.055;       // radius of the yarn
let GRAVITY = 9.0;
let DRAG = 1.6;          // yarn is light, so the air slows it down
let GRIP = 0.55;         // friction
let LOOP = 18.0;
let TOP = 2.6;           // the yarn is let out from here, above the picture
let POUR = 7.6;          // seconds it takes to let it all out

let BALL = double3 { -0.98, 0.72, -0.42 };
let BALL_SIZE = 0.66;
struct Needle { a: double3, b: double3 }
let NEEDLES = [
    Needle { double3 { -1.45, 0.42, -0.10 }, double3 { 0.02, 1.62, -1.02 } },
    Needle { double3 { -0.62, 0.36, -0.12 }, double3 { -1.78, 1.70, -0.86 } },
];
let NEEDLE_SIZE = 0.042;
// The knitted mat: its corner, its size and how high it lies.
let MAT = [-2.62, -1.62, 2.75, 2.15];
let MAT_TOP = 0.10;

var at: double3[230] = [double3_0; 230];
var was: double3[230] = [double3_0; 230];
var out_of = 0.0;        // how many points have been let out, with a fraction
var hand = double3_0;    // where the yarn is let out
var stiff = 0.5;
var solid = true;
var held = -1;           // the point the pointer holds
var pull = double3_0;

// The yarn starts wound up out of sight, above the picture.
fn wind_up() {
    out_of = 0;
    held = -1;
    hand = hand_at(0);
    for i in COUNT {
        at[i] = double3 { hand.x, TOP + i * GAP, hand.z };
        was[i] = at[i];
    }
}

fn glide(t: f64, from: f64, to: f64) -> f64 {
    let k = clamp((t - from) / (to - from), 0.0, 1.0);
    return k * k * (3 - 2 * k);
}

// The path of the hand: a pile on the right, over the ball, back to the front, then a slow pull.
fn hand_at(t: f64) -> double3 {
    let over = glide(t, 2.7, 3.9) - glide(t, 4.7, 5.9);
    let tug = glide(t, 9.2, 11.2) - glide(t, 11.6, 13.2);
    let small = 0.24 * (1 - 0.7 * over);
    return double3 {
        0.98 - 2.15 * over - 0.55 * glide(t, 4.7, 5.9) + small * cos(t * 6.2) + 0.8 * tug,
        TOP,
        0.42 - 0.62 * over + 0.30 * glide(t, 4.7, 5.9) + small * sin(t * 6.2) - 0.5 * tug,
    };
}

// Table, or the mat lying on it. The edge of the mat is a short slope.
fn floor_at(p: double3) -> f64 {
    let x = min(p.x - MAT[0], MAT[0] + MAT[2] - p.x);
    let z = min(p.z - MAT[1], MAT[1] + MAT[3] - p.z);
    return MAT_TOP * clamp(min(x, z) / 0.08 + 0.5, 0.0, 1.0);
}

// Push point i out along n, and let friction take back part of its sideways slide.
fn push_out(i: i64, n: double3, depth: f64) {
    at[i] += n * depth;
    let move = at[i] - was[i];
    let slide = move - n * dot(move, n);
    let far = length(slide);
    if far > 0.0000001 { at[i] -= slide * min(1.0, GRIP * (depth + 0.0004) / far); }
}

fn keep_outside(i: i64) {
    let floor = floor_at(at[i]) + THICK;
    if at[i].y < floor { push_out(i, double3 { 0.0, 1.0, 0.0 }, floor - at[i].y); }
    let d = at[i] - BALL;
    let r = length(d);
    if r < BALL_SIZE + THICK { push_out(i, d / max(r, 0.0001), BALL_SIZE + THICK - r); }
    for n in NEEDLES {
        let along = n.b - n.a;
        let k = clamp(dot(at[i] - n.a, along) / dot(along, along), 0.0, 1.0);
        let e = at[i] - (n.a + along * k);
        let s = length(e);
        if s < NEEDLE_SIZE + THICK { push_out(i, e / max(s, 0.0001), NEEDLE_SIZE + THICK - s); }
    }
}

// Move two points until they are `want` apart. Points still in the hand do not give way.
fn space(a: i64, b: i64, want: f64, strength: f64, loose: i64) {
    let d = at[b] - at[a];
    let r = max(length(d), 0.0001);
    let fa = if a < loose && a != held { 1.0 } else { 0.0 };
    let fb = if b < loose && b != held { 1.0 } else { 0.0 };
    if fa + fb == 0 { return; }
    let fix = d * ((r - want) / r * strength / (fa + fb));
    at[a] += fix * fa;
    at[b] -= fix * fb;
}

// Two strands may touch but not share the same place.
fn separate(loose: i64) {
    let apart = 2 * THICK;
    for i in loose {
        var j = i + 3;
        while j < loose {
            let d = at[j] - at[i];
            let r = length(d);
            if r < apart {
                let n = d / max(r, 0.0001);
                let half = (apart - r) * 0.5;
                // Friction between strands: they slow each other down as they slide.
                let slip = (at[j] - was[j]) - (at[i] - was[i]);
                let slide = slip - n * dot(slip, n);
                let drag = slide * min(0.5, GRIP * half / max(length(slide), 0.0000001));
                if i != held { at[i] += drag - n * half; }
                if j != held { at[j] += n * half - drag; }
                j += 1;
            } else {
                // The yarn between here and there is only so long, so the next few points
                // cannot be close either. Skipping them saves nearly all of the work.
                j += max(1, ((r - apart) / GAP) as i64);
            }
        }
    }
}

fn step(t: f64) {
    // Let the yarn out, hold on to the last bit, then reel it all in again.
    hand = hand_at(t);
    let most = COUNT - 3.0;
    out_of = if t < 13.6 { min(most, most * t / POUR) } else { max(0.0, most * (1 - glide(t, 13.6, 17.7) * 1.02)) };
    let loose = clamp(out_of as i64, 0, COUNT);
    for i in COUNT {
        let p = at[i];
        if i < loose {
            let speed = (p - was[i]) * (1 - DRAG * STEP);
            // Fibres settle: the slowest creeping stops.
            let calm = clamp(length(speed) / 0.0003, 0.0, 1.0);
            at[i] = p + speed * calm;
            at[i].y -= GRAVITY * STEP * STEP;
            was[i] = p;
        } else {
            at[i] = double3 { hand.x, TOP + (i - out_of) * GAP, hand.z };
            was[i] = at[i];
        }
    }
    if held >= loose { held = -1; }
    if held >= 0 {
        let d = pull - at[held];
        at[held] += d * min(1.0, 0.045 / max(length(d), 0.0001));
        was[held] = at[held];
    }
    for round in 14 {
        // 1. Neighbours keep their distance. Go down the yarn, then back up.
        for k in (COUNT - 1) {
            let i = if round % 2 == 0 { k } else { COUNT - 2 - k };
            if i < loose { space(i, i + 1, GAP, 1.0, loose); }
        }
        // 2. Every second point wants to be two gaps away, which only a straight yarn allows.
        for i in (COUNT - 2) {
            if i < loose { space(i, i + 2, 2 * GAP, stiff * stiff * 0.42, loose); }
            // Stiffer yarn looks further ahead, which makes the bends wide.
            if stiff > 0.5 && i < loose && i + 5 < COUNT { space(i, i + 5, 5 * GAP, (stiff - 0.5) * 0.5, loose); }
        }
        // 3. Nothing passes through anything else.
        if round % 4 == 3 {
            if solid { separate(loose); }
            for i in loose { if i != held { keep_outside(i); } }
        }
    }
    for i in loose { if i != held { keep_outside(i); } }
}

// ---- how it looks ----
// The graphics card draws one piece of yarn between each two points. It gets the four points
// around the piece, and at both ends a direction that points sideways out of the yarn.
struct Piece { a: float4, b: float4, c: float4, d: float4, side_b: float4, side_c: float4 }

fn wide(v: double3, w: f64) -> float4 { float4 { v.x as f32, v.y as f32, v.z as f32, w as f32 } }

// Carry the sideways direction along without letting it spin, or the strands would jump about.
fn carry_side(side: double3, along: double3) -> double3 {
    let s = side - along * dot(side, along);
    let r = length(s);
    if r > 0.01 { return s / r; }
    return normalize(cross(along, double3 { 0.31, 0.87, 0.38 }));
}

fn add_pieces(list: Piece[>..]&, points: const double3[:], size: f64, seen_from: f64) {
    var side = double3 { 1.0, 0.0, 0.0 };
    let n = points.len;
    var walked = 0.0;
    for i in (n - 1) {
        let a = points[max(i - 1, 0)];
        let b = points[i];
        let c = points[i + 1];
        let d = points[min(i + 2, n - 1)];
        let gap = length(c - b);
        side = carry_side(side, normalize(c - a));
        let next = carry_side(side, normalize(d - b));
        // The ball hides its own far side, so leave that out.
        let hidden = seen_from > 0 && dot(b - BALL, EYE - BALL) < seen_from;
        if !hidden && gap > 0.0001 {
            list.push(Piece { wide(a, size), wide(b, walked), wide(c, walked + gap), wide(d, size), wide(side, i), wide(next, i) });
        }
        walked += gap;
    }
}

// Yarn is wound onto a ball in bands. Each band runs round its own axis.
fn ball_of_yarn(list: Piece[>..]&) {
    for band in 9 {
        let f = band as f64;
        let axis = normalize(double3 { sin(f * 2.4 + 0.5), cos(f * 1.7 + 0.2), sin(f * 3.9 + 1.0) });
        let u = normalize(cross(axis, double3 { 0.3, 0.2, 0.9 }));
        let v = cross(axis, u);
        var turns: double3[>..] = [];
        for i in 9 * 32 + 1 {
            let round = i / 32.0;
            let a = round * 2 * PI;
            let h = (round - 4.5) * 0.112 + 0.05 * sin(a + f);
            let size = BALL_SIZE - 0.105 + 0.0085 * f;
            let r = sqrt(max(size * size - h * h, 0.01));
            turns.push(BALL + axis * h + u * (r * cos(a)) + v * (r * sin(a)));
        }
        add_pieces(list, turns[..], THICK, 0.2);
    }
}

// One row of knitting is one wavy line. Each wave hooks through the row below.
fn knitted_mat(list: Piece[>..]&) {
    let across = 0.25;
    let up = 0.182;
    for row in 11 {
        var loops: double3[>..] = [];
        for i in 11 * 14 + 1 {
            let a = i / 14.0 * 2 * PI;
            loops.push(double3 {
                MAT[0] + (a / (2 * PI) + 0.21 * sin(2 * a)) * across,
                0.062 - 0.030 * cos(2 * a),
                MAT[1] + MAT[3] - 0.17 - row * up + 0.148 * cos(a),
            });
        }
        add_pieces(list, loops[..], 0.043, 0.0);
    }
}

// Shared by both yarn shaders: a smooth curve through the points and the frame around it.
let YARN_VS = embed_shader("vert", """
    #version 450
    layout(location = 0) in vec4 pa;
    layout(location = 1) in vec4 pb;
    layout(location = 2) in vec4 pc;
    layout(location = 3) in vec4 pd;
    layout(location = 4) in vec4 side_b;
    layout(location = 5) in vec4 side_c;
    layout(set = 1, binding = 0) uniform View {
        mat4 camera;
        mat4 sun;
        mat4 sky;
        vec4 shape;   // strands, steps along, sides, twist
        vec4 eye;     // position, 1 while drawing a depth map
    };
    layout(location = 0) out vec3 world;
    layout(location = 1) out vec3 normal;
    layout(location = 2) out vec3 along;
    layout(location = 3) out vec4 fibre;   // round the strand, along the yarn, openness, strand

    void main() {
        int strands = int(shape.x), steps = int(shape.y), sides = int(shape.z);
        int corner = gl_VertexIndex % 6, cell = gl_VertexIndex / 6;
        int du = (corner == 1 || corner == 2 || corner == 4) ? 1 : 0;
        int dv = (corner == 2 || corner == 4 || corner == 5) ? 1 : 0;
        float k = float((cell / sides) % steps + du) / float(steps);
        float turn = float(cell % sides + dv) / float(sides) * 6.28318;
        int strand = cell / (sides * steps);

        // The middle of the yarn, and which way it runs.
        float k2 = k * k, k3 = k2 * k;
        vec3 mid = 0.5 * (2.0 * pb.xyz + (pc.xyz - pa.xyz) * k + (2.0 * pa.xyz - 5.0 * pb.xyz + 4.0 * pc.xyz - pd.xyz) * k2
                 + (3.0 * pb.xyz - pa.xyz - 3.0 * pc.xyz + pd.xyz) * k3);
        vec3 run = normalize((pc.xyz - pa.xyz) + (4.0 * pa.xyz - 10.0 * pb.xyz + 8.0 * pc.xyz - 2.0 * pd.xyz) * k
                 + (9.0 * pb.xyz - 3.0 * pa.xyz - 9.0 * pc.xyz + 3.0 * pd.xyz) * k2);
        float walked = mix(pb.w, pc.w, k);
        vec3 x = mix(side_b.xyz, side_c.xyz, k);
        x = normalize(x - run * dot(x, run));
        vec3 y = cross(run, x);

        // Wind each strand round the middle like a spiral staircase.
        float radius = pa.w, away = 0.0, twist = shape.w / radius;
        if (strands > 1) { away = radius * 0.52; radius *= 0.53; }
        float a = walked * twist + float(strand) * 6.28318 / float(strands);
        vec3 outward = x * cos(a) + y * sin(a);
        vec3 climb = normalize(run + away * twist * (y * cos(a) - x * sin(a)));
        vec3 beside = cross(climb, outward);
        normal = outward * cos(turn) + beside * sin(turn);
        world = mid + outward * away + normal * radius;
        along = climb;
        fibre = vec4(turn, walked / pa.w, strands > 1 ? cos(turn) : 1.0, float(strand));
        gl_Position = camera * vec4(world, 1.0);
    }
    """);

let DEPTH_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) out vec4 color;
    void main() { color = vec4(0.0); }
    """);

let YARN_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec3 world;
    layout(location = 1) in vec3 normal;
    layout(location = 2) in vec3 along;
    layout(location = 3) in vec4 fibre;
    layout(set = 2, binding = 0) uniform sampler2DShadow sun_map;
    layout(set = 2, binding = 1) uniform sampler2D sky_map;
    layout(set = 3, binding = 0) uniform Light {
        mat4 sun;
        mat4 sky;
        vec4 eye;
        vec4 toward;   // direction of the sun
        vec4 dye;      // colour, fuzz
        vec4 extra;    // 1 for twisted strands
    };
    layout(location = 0) out vec4 color;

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

    float sunlight(vec3 p) {
        vec4 s = sun * vec4(p, 1.0);
        vec3 q = vec3(s.xy * vec2(0.5, -0.5) + 0.5, s.z - 0.0022);
        float a = speckle() * 6.283, sum = 0.0;
        for (int i = 0; i < 12; i++) {
            float r = sqrt((float(i) + 0.5) / 12.0) * 0.0042;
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
        for (int i = 0; i < 18; i++) {
            float r = (0.03 + 0.42 * float(i) / 18.0);
            float top = (s.z - texture(sky_map, q + r / 7.0 * vec2(cos(a), sin(a))).r) * 4.0;
            hidden += clamp((top - 0.03) / (r + 0.05), 0.0, 1.4);
            a += 2.4;
        }
        return exp(-hidden / 18.0 * 1.7);
    }
    vec3 film(vec3 x) {
        x = clamp(x * (2.51 * x + 0.03) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
        return pow(x, vec3(1.0 / 2.2));
    }

    void main() {
        vec3 n = normalize(normal), t = normalize(along), v = normalize(eye.xyz - world), l = toward.xyz;
        // Fibres lean the other way from the strands, so they run nearly straight down the yarn.
        float lean = fibre.x - fibre.y * 0.55;
        vec2 hair = vec2(lean * 5.0, fibre.y * 0.7 + fibre.w * 17.0);
        float fine = noise(hair) * 0.6 + noise(hair * vec2(2.3, 1.7) + 9.0) * 0.4;
        vec3 round_it = cross(t, n);
        n = normalize(n + round_it * (fine - 0.5) * 1.7 * extra.x);

        float open = sunlight(world + normalize(normal) * 0.012);
        float sky_seen = open_sky(world);
        // Light sinks into wool and comes back out, so the shaded side stays soft and coloured.
        float wrap = clamp((dot(n, l) + 0.35) / 1.35, 0.0, 1.0);
        float crease = mix(1.0, 0.22 + 0.78 * smoothstep(-0.55, 0.8, fibre.z), extra.x);
        vec3 paint = dye.rgb * mix(1.0, 0.55 + 0.9 * fine, extra.x);
        vec3 deep = paint * paint * 1.25;
        vec3 sun_colour = vec3(1.0, 0.87, 0.70) * 2.35, sky_colour = vec3(0.60, 0.72, 0.92) * 0.95;
        vec3 col = mix(deep, paint, crease) * sun_colour * wrap * open * crease;
        col += mix(deep, paint, 0.55) * sky_colour * (0.62 + 0.38 * n.y) * sky_seen * crease;
        col += paint * vec3(0.55, 0.36, 0.20) * 0.42 * (0.5 - 0.5 * n.y) * sky_seen;
        // A hair shines in a line across it, wherever it turns side on to the light.
        vec3 h = normalize(l + v);
        float th = dot(t + n * 0.15 * (fine - 0.5), h);
        float gleam = pow(sqrt(max(1.0 - th * th, 0.0)), 24.0);
        col += (0.5 * paint + 0.05) * gleam * open * wrap * 0.55 * crease * extra.x;
        // Loose fibres at the edge catch the light.
        float rim = pow(1.0 - max(dot(normalize(normal), v), 0.0), 2.5);
        col += (paint + 0.12) * rim * dye.a * (0.18 * sky_seen + 0.6 * open * (0.35 + 0.65 * wrap)) * crease;
        // Without strands and fibres it is a rubber hose, with a hard shine.
        col += (1.0 - extra.x) * pow(max(dot(n, h), 0.0), 90.0) * open * 1.6;
        color = vec4(film(col), 1.0);
    }
    """);

// Fuzz: every piece of yarn grows a tuft of thin curved hairs, each a ribbon that faces the camera.
let FUZZ_VS = embed_shader("vert", """
    #version 450
    layout(location = 0) in vec4 pa;
    layout(location = 1) in vec4 pb;
    layout(location = 2) in vec4 pc;
    layout(location = 3) in vec4 pd;
    layout(location = 4) in vec4 side_b;
    layout(location = 5) in vec4 side_c;
    layout(set = 1, binding = 0) uniform View {
        mat4 camera;
        mat4 sun;
        mat4 sky;
        vec4 shape;   // hair length, width of a hair, -, -
        vec4 eye;
    };
    layout(location = 0) out vec3 world;
    layout(location = 1) out vec3 along;
    layout(location = 2) out vec3 look;   // across the ribbon, towards the tip, how lit

    float hash(float a, float b) {
        vec3 q = fract(vec3(a, b, a) * vec3(0.1031, 0.1030, 0.0973));
        q += dot(q, q.yzx + 33.33);
        return fract((q.x + q.y) * q.z);
    }
    void main() {
        int corner = gl_VertexIndex % 6, cell = gl_VertexIndex / 6;
        float du = (corner == 1 || corner == 2 || corner == 4) ? 1.0 : 0.0;
        float dv = (corner == 2 || corner == 4 || corner == 5) ? 1.0 : 0.0;
        float s = (float(cell % 4) + du) / 4.0;
        float seed = floor(pb.w * 40.0) + side_b.w * 3.0, hair = float(cell / 4);
        float r1 = hash(seed, hair), r2 = hash(seed + 71.0, hair), r3 = hash(seed, hair + 53.0), r4 = hash(seed + 19.0, hair + 7.0);

        vec3 mid = mix(pb.xyz, pc.xyz, r1);
        vec3 run = normalize(pc.xyz - pb.xyz);
        vec3 x = normalize(mix(side_b.xyz, side_c.xyz, r1)), y = cross(run, x);
        float a = r2 * 6.28318, far = shape.x * (0.45 + 1.5 * r3 * r3 * r3);
        // Most hairs lie nearly flat. A few stand up or curl back.
        float lie = (r4 - 0.5) * 3.4, curl = (hash(seed + 5.0, hair + 91.0) - 0.5) * 9.0;
        float b = a + curl * s * 0.55, b2 = a + curl * (s + 0.05) * 0.55;
        float up = pa.w * 0.88 + far * (s - 0.62 * s * s), up2 = pa.w * 0.88 + far * ((s + 0.05) - 0.62 * (s + 0.05) * (s + 0.05));
        vec3 p = mid + (x * cos(b) + y * sin(b)) * up + run * lie * far * s;
        vec3 q = mid + (x * cos(b2) + y * sin(b2)) * up2 + run * lie * far * (s + 0.05);
        p.y = max(p.y, 0.004);
        along = normalize(q - p + vec3(0.0, 1e-6, 0.0));
        vec3 across = normalize(cross(along, eye.xyz - p));
        world = p + across * (dv - 0.5) * shape.y;
        look = vec3(dv * 2.0 - 1.0, s, 0.7 + 0.5 * r4);
        gl_Position = camera * vec4(world, 1.0);
    }
    """);

let FUZZ_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec3 world;
    layout(location = 1) in vec3 along;
    layout(location = 2) in vec3 look;
    layout(set = 2, binding = 0) uniform sampler2DShadow sun_map;
    layout(set = 3, binding = 0) uniform Light {
        mat4 sun;
        mat4 sky;
        vec4 eye;
        vec4 toward;
        vec4 dye;
        vec4 extra;
    };
    layout(location = 0) out vec4 color;
    void main() {
        vec4 s = sun * vec4(world, 1.0);
        float open = texture(sun_map, vec3(s.xy * vec2(0.5, -0.5) + 0.5, s.z - 0.004));
        vec3 t = normalize(along), v = normalize(eye.xyz - world);
        float side = dot(t, toward.xyz);
        // Thin hairs let light through, so they glow most when the sun is behind them.
        float through = pow(max(dot(-v, toward.xyz), 0.0), 3.0);
        float lit = sqrt(max(1.0 - side * side, 0.0));
        vec3 paint = mix(dye.rgb, vec3(1.0, 0.95, 0.88), 0.16);
        vec3 col = paint * (vec3(1.0, 0.87, 0.70) * open * (1.5 * lit + 2.0 * through) + vec3(0.60, 0.72, 0.92) * 0.55) * look.z;
        col = clamp(col * (2.51 * col + 0.03) / (col * (2.43 * col + 0.59) + 0.14), 0.0, 1.0);
        float a = (1.0 - look.x * look.x) * (1.0 - look.y * look.y) * 0.42;
        color = vec4(pow(col, vec3(1.0 / 2.2)), a * dye.a);
    }
    """);

// The table top, seen by a ray from the camera through every pixel.
let TABLE_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(set = 2, binding = 0) uniform sampler2DShadow sun_map;
    layout(set = 2, binding = 1) uniform sampler2D sky_map;
    layout(set = 3, binding = 0) uniform Room {
        mat4 sun;
        mat4 sky;
        vec4 eye;
        vec4 toward;
        vec4 right;
        vec4 up;
        vec4 ahead;
    };
    layout(location = 0) out vec4 color;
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
    void main() {
        vec2 s = (uv - 0.5) * vec2(2.0, -2.0);
        vec3 d = normalize(ahead.xyz + right.xyz * s.x + up.xyz * s.y);
        vec3 p = eye.xyz - d * (eye.y / d.y);

        // Wide boards with long grain.
        float board = floor(p.z / 0.92 + 0.35), edge = abs(fract(p.z / 0.92 + 0.35) - 0.5);
        vec2 g = vec2(p.x * 0.55 + board * 13.0, p.z * 5.0);
        g.y += 1.7 * fbm(vec2(p.x * 0.5 + board * 5.0, p.z * 1.6));
        float grain = fbm(g * vec2(1.0, 2.0)), pore = noise(vec2(p.x * 5.0, p.z * 130.0));
        float rings = 0.5 + 0.5 * sin(g.y * 7.0 + 3.0 * grain);
        vec3 wood = mix(vec3(0.17, 0.078, 0.036), vec3(0.34, 0.175, 0.085), 0.35 * rings + 0.65 * grain);
        wood *= 0.90 + 0.10 * hash(vec2(board, 3.0)) + 0.10 * pore;
        wood *= 1.0 - 0.7 * smoothstep(0.490, 0.498, edge);

        vec4 q = sun * vec4(p, 1.0);
        float a = speckle() * 6.283, open = 0.0;
        vec2 at = q.xy * vec2(0.5, -0.5) + 0.5;
        for (int i = 0; i < 14; i++) {
            float r = sqrt((float(i) + 0.5) / 14.0) * 0.0055;
            open += texture(sun_map, vec3(at + r * vec2(cos(a), sin(a)), q.z - 0.0012)) / 14.0;
            a += 2.4;
        }
        q = sky * vec4(p, 1.0);
        at = q.xy * vec2(0.5, -0.5) + 0.5;
        float hidden = 0.0;
        for (int i = 0; i < 20; i++) {
            float r = 0.02 + 0.75 * float(i) / 20.0;
            float top = (q.z - texture(sky_map, at + r / 7.0 * vec2(cos(a), sin(a))).r) * 4.0;
            hidden += clamp((top - 0.01) / (r + 0.03), 0.0, 1.5) / 20.0;
            a += 2.4;
        }
        float seen = exp(-1.5 * hidden);
        // A window out of view leaves soft bars of light on the table.
        vec2 w = vec2(p.x * 0.80 + p.z * 0.45, p.z * 0.9 - p.x * 0.28);
        float bars = smoothstep(0.03, 0.16, abs(w.x + 1.75)) * smoothstep(0.03, 0.16, abs(w.y + 1.65));
        float pane = mix(0.45, 1.0, bars) * smoothstep(3.4, 2.6, abs(w.x)) * smoothstep(-3.6, -2.7, w.y);
        vec3 col = wood * (vec3(1.0, 0.87, 0.70) * 2.35 * toward.y * open * mix(0.25, 1.0, pane) + vec3(0.60, 0.72, 0.92) * 0.85 * seen);
        // Varnish mirrors a little of the bright room.
        float shine = pow(1.0 + d.y, 4.0) * (0.55 + 0.5 * grain);
        col += vec3(0.85, 0.90, 1.0) * shine * 0.5 * seen;
        col = clamp(col * (2.51 * col + 0.03) / (col * (2.43 * col + 0.59) + 0.14), 0.0, 1.0);
        col = pow(col, vec3(1.0 / 2.2)) * (1.0 - 0.14 * dot(s, s));
        color = vec4(col + (hash(gl_FragCoord.xy + 3.0) - 0.5) / 255.0, 1.0);
    }
    """);

// The needles, and the dark inside of the ball: solids turned on a lathe.
let LATHE_VS = embed_shader("vert", """
    #version 450
    layout(set = 1, binding = 0) uniform Solid {
        mat4 camera;
        vec4 a;      // one end, radius
        vec4 b;      // other end, 0 ball, 1 needle
    };
    layout(location = 0) out vec3 world;
    layout(location = 1) out vec3 normal;
    layout(location = 2) out vec2 spot;
    vec2 outline(float k) {
        // Distance along the axis and radius. A needle has a knob on its far end.
        if (b.w < 0.5) return a.w * vec2(-cos(k * 3.14159), sin(k * 3.14159));
        float full = length(b.xyz - a.xyz);
        if (k < 0.7) return vec2(full * k / 0.7, a.w);
        float q = (k - 0.7) / 0.3 * 2.75 + 0.39;
        return vec2(full + a.w * 2.0 - a.w * 2.2 * cos(q), a.w * 2.2 * max(sin(q), 0.0));
    }
    void main() {
        int corner = gl_VertexIndex % 6, cell = gl_VertexIndex / 6;
        float du = (corner == 1 || corner == 2 || corner == 4) ? 1.0 : 0.0;
        float dv = (corner == 2 || corner == 4 || corner == 5) ? 1.0 : 0.0;
        float k = (float(cell / 24) + du) / 20.0, turn = (float(cell % 24) + dv) / 24.0 * 6.28318;
        vec3 up = b.w < 0.5 ? vec3(0.0, 1.0, 0.0) : normalize(b.xyz - a.xyz);
        vec3 x = normalize(cross(up, vec3(0.31, 0.2, 0.93))), y = cross(up, x);
        vec2 p = outline(k), slope = outline(min(k + 0.004, 1.0)) - outline(max(k - 0.004, 0.0));
        vec3 r = x * cos(turn) + y * sin(turn);
        world = a.xyz + up * p.x + r * p.y;
        normal = normalize(r * slope.x - up * slope.y + r * 1e-6);
        spot = vec2(k, turn);
        gl_Position = camera * vec4(world, 1.0);
    }
    """);

let LATHE_FS = embed_shader("frag", """
    #version 450
    layout(location = 0) in vec3 world;
    layout(location = 1) in vec3 normal;
    layout(location = 2) in vec2 spot;
    layout(set = 2, binding = 0) uniform sampler2DShadow sun_map;
    layout(set = 3, binding = 0) uniform Light {
        mat4 sun;
        mat4 sky;
        vec4 eye;
        vec4 toward;
        vec4 dye;
        vec4 extra;   // 1 for the ball
    };
    layout(location = 0) out vec4 color;
    void main() {
        vec3 n = normalize(normal), v = normalize(eye.xyz - world), l = toward.xyz;
        vec4 s = sun * vec4(world + n * 0.02, 1.0);
        float open = texture(sun_map, vec3(s.xy * vec2(0.5, -0.5) + 0.5, s.z - 0.002));
        vec3 paint = dye.rgb;
        if (extra.x < 0.5) paint *= 0.88 + 0.12 * sin(spot.y * 3.0 + sin(spot.x * 9.0) * 2.0);
        if (extra.x < 0.5 && spot.x > 0.7) paint = vec3(0.80, 0.20, 0.13);
        vec3 col = paint * (vec3(1.0, 0.87, 0.70) * 2.35 * max(dot(n, l), 0.0) * open + vec3(0.60, 0.72, 0.92) * 0.75 * (0.6 + 0.4 * n.y));
        vec3 h = normalize(l + v);
        col += (1.0 - extra.x) * (vec3(1.0, 0.9, 0.75) * pow(max(dot(n, h), 0.0), 120.0) * 2.2 * open + 0.25 * pow(1.0 - max(dot(n, v), 0.0), 4.0));
        col *= mix(1.0, 0.12, extra.x);
        col = clamp(col * (2.51 * col + 0.03) / (col * (2.43 * col + 0.59) + 0.14), 0.0, 1.0);
        color = vec4(pow(col, vec3(1.0 / 2.2)), 1.0);
    }
    """);

struct View { camera: gfx::mat4, sun: gfx::mat4, sky: gfx::mat4, shape: float4, eye: float4 }
struct Light { sun: gfx::mat4, sky: gfx::mat4, eye: float4, toward: float4, dye: float4, extra: float4 }
struct Room { sun: gfx::mat4, sky: gfx::mat4, eye: float4, toward: float4, right: float4, up: float4, ahead: float4 }
struct Lathe { camera: gfx::mat4, a: float4, b: float4 }

let EYE = double3 { 0.0, 2.75, 3.55 };
let CORAL = float4 { 0.90, 0.13, 0.06, 1.0 };
let TEAL = float4 { 0.012, 0.21, 0.25, 1.0 };
let CREAM = float4 { 0.86, 0.74, 0.55, 1.0 };

struct Batch { buffer: gfx::Buffer, count: i64 }
var yarn_pass = gfx::Pipeline { 0 };
var yarn_depth = gfx::Pipeline { 0 };
var fuzz_pass = gfx::Pipeline { 0 };
var table_pass = gfx::Pipeline { 0 };
var lathe_pass = gfx::Pipeline { 0 };
var lathe_depth = gfx::Pipeline { 0 };
var sun_map = gfx::Texture { 0 };
var sky_map = gfx::Texture { 0 };
var shade = gfx::Sampler { 0 };
var exact = gfx::Sampler { 0 };
var picture = gfx::Texture { 0 };
var picture_depth = gfx::Texture { 0 };
var ball = Batch { gfx::Buffer { 0 }, 0 };
var mat = Batch { gfx::Buffer { 0 }, 0 };
var live = Batch { gfx::Buffer { 0 }, 0 };
let PIECE = 96;

fn build() {
    let solid_desc = gfx::PipelineDesc { depth_test: true, depth_write: true, .. };
    let yarn_desc = gfx::PipelineDesc { depth_test: true, depth_write: true, instance_location: 0, .. };
    yarn_pass = gfx::pipeline(YARN_VS, YARN_FS, yarn_desc);
    yarn_depth = gfx::pipeline(YARN_VS, DEPTH_FS, yarn_desc);
    fuzz_pass = gfx::pipeline(FUZZ_VS, FUZZ_FS, gfx::PipelineDesc { depth_test: true, blend: gfx::BLEND_ALPHA, instance_location: 0, .. });
    if yarn_pass.id == 0 || fuzz_pass.id == 0 { gpu_complain(); }
    table_pass = gfx::pipeline(SCREEN_VS, TABLE_FS);
    lathe_pass = gfx::pipeline(LATHE_VS, LATHE_FS, solid_desc);
    lathe_depth = gfx::pipeline(LATHE_VS, DEPTH_FS, solid_desc);
    if table_pass.id == 0 || lathe_pass.id == 0 { gpu_complain(); }
    sun_map = gfx::depth_target(1536, 1536);
    sky_map = gfx::depth_target(512, 512);
    shade = gfx::shadow_sampler();
    exact = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
    picture = gfx::texture2d(960, 600, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
    picture_depth = gfx::depth_target(960, 600);
    var pieces: Piece[>..] = [];
    ball_of_yarn(pieces);
    ball = Batch { gfx::vertex_buffer(bytes_of(pieces[..])), pieces.len };
    var knit: Piece[>..] = [];
    knitted_mat(knit);
    mat = Batch { gfx::vertex_buffer(bytes_of(knit[..])), knit.len };
    live = Batch { gfx::buffer(gfx::BUFFER_VERTEX, COUNT * PIECE, []), 0 };
}

// Draw a batch: the strands, how finely they are cut, and how many sides each has.
fn draw_yarn(batch: Batch, strands: i64, steps: i64, sides: i64) {
    if batch.count == 0 { return; }
    gfx::bind_vertex_buffer(1, batch.buffer, 0);
    gfx::draw_instanced(strands * steps * sides * 6, batch.count);
}

fn on(name: const u8[:]) -> f64 { if toggle(name) { 1.0 } else { 0.0 } }

export "physical-yarn" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if yarn_pass.id == 0 { build(); }
    stiff = number_control("stiff", 0.5);
    solid = toggle("solid");
    let strands = if toggle("strands") { 3 } else { 1 };
    let twist = on("strands") * 0.55 * number_control("twist", 1.0);
    let fuzz = number_control("fuzz", 1.0);

    let sway = 0.10 * sin(time * 0.35);
    let eye = double3 { EYE.x + sway, EYE.y, EYE.z };
    let ahead = normalize(double3 { -0.03, 0.30, -0.12 } - eye);
    let right = normalize(cross(ahead, double3 { 0.0, 1.0, 0.0 }));
    let up = cross(right, ahead);
    let zoom = 0.335;    // half the height of the view, one unit away

    // Hold the button to grab the nearest bit of yarn and lift it.
    let ray = normalize(ahead + right * ((px / 80 - 1) * zoom * 1.6) + up * ((1 - py / 50) * zoom));
    if hover && pointer_down() {
        if held < 0 {
            var best = 0.22;
            for i in min(out_of as i64, COUNT) {
                let d = at[i] - eye;
                let off = length(d - ray * dot(d, ray));
                if off < best { best = off; held = i; }
            }
        }
        pull = eye + ray * ((0.55 - eye.y) / ray.y);
    } else { held = -1; }

    let steps, reset = advance(time, dt, LOOP);
    if reset { wind_up(); }
    for i in steps {
        tick(Input {});
        step(sim_time());
    }

    // Send the moving yarn to the graphics card. Only the part that is out of the hand is drawn.
    var pieces: Piece[>..] = [];
    add_pieces(pieces, at[..clamp(out_of as i64 + 10, 2, COUNT)], THICK, 0.0);
    gfx::update_buffer(live.buffer, bytes_of(pieces[..]));
    live.count = if out_of > 0.5 { pieces.len } else { 0 };

    let toward = normalize(double3 { -0.80, 0.86, 0.10 });
    let focus = float3 { -0.2, 0.3, -0.1 };
    let sun_eye = focus + float3 { toward.x as f32, toward.y as f32, toward.z as f32 } * 5.0;
    let sun = gfx::mul(gfx::ortho(-3.2, 3.2, -3.2, 3.2, 0.5, 9.5), gfx::look_at(sun_eye, focus, float3 { 0.0, 0.0, -1.0 }));
    let sky = gfx::mul(gfx::ortho(-3.5, 3.5, -3.5, 3.5, 0.0, 4.0), gfx::look_at(float3 { 0.0, 3.5, 0.0 }, float3 { 0.0, 0.0, 0.0 }, float3 { 0.0, 0.0, -1.0 }));
    let look = eye + ahead;
    let camera = gfx::mul(gfx::perspective((2 * atan(zoom)) as f32, 1.6, 0.3, 30.0),
        gfx::look_at(float3 { eye.x as f32, eye.y as f32, eye.z as f32 }, float3 { look.x as f32, look.y as f32, look.z as f32 }, float3 { 0.0, 1.0, 0.0 }));

    // The scene as the sun sees it, for shadows, then as the sky sees it, for soft shade.
    for k in 2 {
        let from = if k == 0 { sun } else { sky };
        gfx::begin_pass(gfx::Texture { 0 }, if k == 0 { sun_map } else { sky_map }, float4 { 0.0, 0.0, 0.0, 0.0 });
        gfx::bind(yarn_depth);
        gfx::uniforms(gfx::VERTEX, 0, View { from, sun, sky, float4 { 1.0, 2.0, 5.0, 0.0 }, wide(eye, 1) });
        draw_yarn(ball, 1, 2, 5);
        draw_yarn(mat, 1, 2, 5);
        gfx::uniforms(gfx::VERTEX, 0, View { from, sun, sky, float4 { strands as f32, 3.0, 5.0, twist as f32 }, wide(eye, 1) });
        draw_yarn(live, strands, 3, 5);
        gfx::bind(lathe_depth);
        draw_solids(from, false, sun, sky, eye, toward);
        gfx::end_pass();
    }

    gfx::begin_pass(picture, picture_depth, float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(table_pass);
    gfx::bind_texture(gfx::FRAGMENT, 0, sun_map, shade);
    gfx::bind_texture(gfx::FRAGMENT, 1, sky_map, exact);
    gfx::uniforms(gfx::FRAGMENT, 0, Room { sun, sky, wide(eye, 1), wide(toward, 0), wide(right * (zoom * 1.6), 0), wide(up * zoom, 0), wide(ahead, 0) });
    gfx::draw(3);
    gfx::bind(lathe_pass);
    gfx::bind_texture(gfx::FRAGMENT, 0, sun_map, shade);
    draw_solids(camera, true, sun, sky, eye, toward);

    gfx::bind(yarn_pass);
    gfx::bind_texture(gfx::FRAGMENT, 0, sun_map, shade);
    gfx::bind_texture(gfx::FRAGMENT, 1, sky_map, exact);
    let glow = min(fuzz, 1.5);
    let plied = on("strands") as f32;
    let detail = float4 { plied, 0.0, 0.0, 0.0 };
    let dyes = [TEAL, CREAM, CORAL];
    for i in 3 {
        let dye = dyes[i];
        let cut = if i < 2 { [2.0, 5.0] } else { [4.0, 7.0] };
        gfx::uniforms(gfx::VERTEX, 0, View { camera, sun, sky, float4 { strands as f32, cut[0] as f32, cut[1] as f32, twist as f32 }, wide(eye, 0) });
        gfx::uniforms(gfx::FRAGMENT, 0, Light { sun, sky, wide(eye, 1), wide(toward, 0), float4 { dye.x, dye.y, dye.z, glow as f32 }, detail });
        // The moving yarn is the star, so it gets the finest cut.
        if i < 2 { draw_yarn(if i == 0 { ball } else { mat }, strands, 2, 5); } else { draw_yarn(live, strands, 4, 7); }
    }
    if fuzz > 0.01 {
        gfx::bind(fuzz_pass);
        gfx::bind_texture(gfx::FRAGMENT, 0, sun_map, shade);
        gfx::uniforms(gfx::VERTEX, 0, View { camera, sun, sky, float4 { (0.085 * fuzz) as f32, 0.0045, 0.0, 0.0 }, wide(eye, 0) });
        let hairs = [12, 5, 60];
        for i in 3 {
            let dye = dyes[i];
            gfx::uniforms(gfx::FRAGMENT, 0, Light { sun, sky, wide(eye, 1), wide(toward, 0), float4 { dye.x, dye.y, dye.z, min(fuzz * 2, 1.0) as f32 }, detail });
            draw_yarn(if i == 0 { ball } else if i == 1 { mat } else { live }, hairs[i], 4, 1);
        }
    }
    gfx::end_pass();

    // Smooth the edges and show it.
    smooth_begin();
    gfx::end_pass();
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(smoother.effect);
    gfx::bind_texture(gfx::FRAGMENT, 0, picture, smoother.linear);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();

    // The points the simulation really moves.
    if toggle("points") {
        for i in min(out_of as i64, COUNT) {
            let d = at[i] - eye;
            let z = dot(d, ahead) * zoom;
            let x = 80 + 80 * dot(d, right) / (z * 1.6);
            let y = 50 - 50 * dot(d, up) / z;
            ell(x, y, 0.85, 0.85, "#10243a");
            ell(x, y, 0.58, 0.58, if i == held { "#ffd447" } else { "#ffffff" });
        }
    }
}

fn draw_solids(from: gfx::mat4, lit: bool, sun: gfx::mat4, sky: gfx::mat4, eye: double3, toward: double3) {
    for i in 3 {
        let round = i == 2;
        if lit {
            let dye = if round { TEAL } else { float4 { 0.80, 0.56, 0.30, 1.0 } };
            gfx::uniforms(gfx::FRAGMENT, 0, Light { sun, sky, wide(eye, 1), wide(toward, 0), dye, float4 { if round { 1.0 } else { 0.0 }, 0.0, 0.0, 0.0 } });
        }
        // In shadow the core is a little larger, to stand in for the yarn on the far side.
        let core = if lit { BALL_SIZE - 0.10 } else { BALL_SIZE - 0.03 };
        let a = if round { wide(BALL, core) } else { wide(NEEDLES[i].a, NEEDLE_SIZE) };
        let b = if round { wide(BALL, 0) } else { wide(NEEDLES[i].b, 1) };
        gfx::uniforms(gfx::VERTEX, 0, Lathe { from, a, b });
        gfx::draw(20 * 24 * 6);
    }
}
