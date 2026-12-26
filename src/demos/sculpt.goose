namespace sculpt;
import std;
import math;

// Seen from above, a scene can use the floor as its picture: the pixel at stage spot (x, y) looks at the
// ground at ((x - 80) / 10, 0, (50 - y) / 10) metres. This tells where something `h` metres above such a
// spot shows up on the stage, for an eye at (ex, ey, ez).
struct Spot { x: f64, y: f64 }
fn lifted(ey: f64, ez: f64, x: f64, y: f64, h: f64) -> Spot {
    let k = ey / (ey - h);
    return Spot { 80 + (x - 80) * k, 50 - 10 * (ez + ((50 - y) * 0.1 - ez) * k) };
}

// A plain camera at (x, y, z) that looks along +z, tipped down by `pitch`. The shader side is `looking`.
struct Lens { x: f64, y: f64, z: f64, pitch: f64, focal: f64 }
struct Seen { x: f64, y: f64, scale: f64 }   // place on the stage, and stage units to a metre there
fn seen(l: Lens, x: f64, y: f64, z: f64) -> Seen {
    let c = cos(l.pitch);
    let s = sin(l.pitch);
    let depth = max((z - l.z) * c - (y - l.y) * s, 0.05);
    let k = 100 * l.focal / depth;
    return Seen { 80 + (x - l.x) * k, 50 - ((y - l.y) * c + (z - l.z) * s) * k, k };
}
// Where on the floor the camera looks through this stage spot.
fn floor_under(l: Lens, sx: f64, sy: f64) -> Spot {
    let c = cos(l.pitch);
    let s = sin(l.pitch);
    let across = (sx - 80) * 0.01;
    let rise = (50 - sy) * 0.01;
    let dy = rise * c - l.focal * s;
    let dz = l.focal * c + rise * s;
    let far = l.y / max(0 - dy, 0.01);
    return Spot { l.x + across * far, l.z + dz * far };
}

// Shader text shared by the lessons whose whole scene is one distance field: a function that says how
// far the nearest surface is. Paste them together in this order: HEAD, the lesson's numbers, TOOLS, the
// lesson's `vec2 scene(vec3 p)` (distance, material), RAYS, and then the lesson's own `main`.
let HEAD = """
    #version 450
    layout(location = 0) in vec2 uv;
    layout(location = 0) out vec4 color;
    """;

let TOOLS = """
    float hash11(float p) {
        p = fract(p * 0.1031);
        p *= p + 33.33;
        p *= p + p;
        return fract(p);
    }
    float hash21(vec2 p) {
        vec3 q = fract(vec3(p.xyx) * 0.1031);
        q += dot(q, q.yzx + 33.33);
        return fract((q.x + q.y) * q.z);
    }
    // Smooth random hills between 0 and 1.
    float vnoise(vec2 p) {
        vec2 i = floor(p), f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
                   mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
    }
    float fbm(vec2 p) {
        float sum = 0.0, size = 0.5;
        for (int i = 0; i < 4; i++) {
            sum += size * vnoise(p);
            p = mat2(0.8, 0.6, -0.6, 0.8) * p * 2.03 + 11.7;
            size *= 0.5;
        }
        return sum;
    }
    mat2 turn(float a) { return mat2(cos(a), -sin(a), sin(a), cos(a)); }
    // Join two shapes with a soft seam.
    float blend(float a, float b, float k) {
        float h = max(k - abs(a - b), 0.0) / k;
        return min(a, b) - h * h * k * 0.25;
    }
    float box(vec3 p, vec3 size, float round_by) {
        vec3 q = abs(p) - size + round_by;
        return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - round_by;
    }
    // A limb from a to b that is ra thick at one end and rb at the other.
    float limb(vec3 p, vec3 a, vec3 b, float ra, float rb) {
        vec3 pa = p - a, ba = b - a;
        float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
        return length(pa - ba * h) - mix(ra, rb, h);
    }
    float egg(vec3 p, vec3 r) {
        float k = length(p / r);
        return k * (k - 1.0) / max(length(p / (r * r)), 0.0001);
    }
    float can(vec3 p, float r, float h, float round_by) {
        vec2 q = vec2(length(p.xz) - r, abs(p.y) - h) + round_by;
        return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round_by;
    }
    float hoop(vec3 p, float r, float thick) { return length(vec2(length(p.xz) - r, p.y)) - thick; }
    vec3 looking(vec2 at, float pitch, float focal) {
        vec2 s = (at - 0.5) * vec2(1.6, -1.0);
        return normalize(vec3(s.x, s.y * cos(pitch) - focal * sin(pitch), focal * cos(pitch) + s.y * sin(pitch)));
    }
    // Keep whichever of two things is nearer.
    void near(inout vec2 hit, float d, float kind) { if (d < hit.x) hit = vec2(d, kind); }

    // The net of light that ripples throw on the ground under water.
    float caustic(vec2 at, float when) {
        vec2 p = mod(at * 6.2831853, 6.2831853) - 250.0, i = p;
        float c = 1.0;
        for (int n = 0; n < 4; n++) {
            float t = when * (1.0 - 3.5 / float(n + 1));
            i = p + vec2(cos(t - i.x) + sin(t + i.y), sin(t - i.y) + cos(t + i.x));
            c += 1.0 / length(vec2(p.x / (sin(i.x + t) / 0.005), p.y / (cos(i.y + t) / 0.005)));
        }
        c = 1.17 - pow(c / 4.0, 1.4);
        return min(pow(abs(c), 8.0), 4.0);
    }

    // How thick the clouds are along a direction. Two looks, one of them nearer the sun, tell which
    // side of a puff is lit.
    vec2 puffs(vec3 d, vec3 to_sun, float drift, float cover) {
        vec2 q = d.xz / (d.y + 0.36) * 1.5 + vec2(drift, 0.0);
        q += 0.35 * vec2(vnoise(q * 1.7), vnoise(q * 1.7 + 9.0));
        float here = fbm(q * 1.5);
        float there = fbm((q + normalize(to_sun.xz + 0.001) * 0.16) * 1.5);
        float thick = smoothstep(cover, cover + 0.26, here) * smoothstep(0.0, 0.12, d.y);
        return vec2(thick, clamp(0.5 + (here - there) * 3.2, 0.0, 1.0));
    }
    """;

// Living things. They need TOOLS.
let NATURE = """
    // A coconut palm: 10 trunk, 11 leaves.
    void palm(inout vec2 hit, vec3 p, float tall, float leans, float seed, float when) {
        float near_by = length(p.xz - vec2(leans * 0.5, 0.0)) - 3.4 - abs(leans) * 0.5;
        if (near_by > 0.6) { near(hit, near_by, 10.0); return; }
        float k = clamp(p.y / tall, 0.0, 1.0);
        vec3 q = p - vec3(leans * k * k, 0.0, 0.0);
        float d = length(q.xz) - mix(0.17, 0.09, k) - 0.05 * smoothstep(0.12, 0.0, k) - 0.014 * abs(sin(p.y * 7.0));
        near(hit, max(d, p.y - tall) * 0.75, 10.0);
        vec3 c = p - vec3(leans, tall, 0.0);
        near(hit, min(length(c - vec3(0.13, -0.16, 0.08)), length(c - vec3(-0.1, -0.18, 0.1))) - 0.13, 12.0);
        float r = length(c.xz), a = atan(c.z, c.x);
        for (int i = 0; i < 2; i++) {
            float shift = float(i) * 0.5 + seed, wedge = 6.2831853 / 7.0;
            float id = floor(a / wedge + shift + 0.5), aa = a - (id - shift) * wedge;
            float h = hash11(id * 3.7 + seed * 11.0 + float(i) * 5.0);
            float reach = 2.3 + 0.7 * h;
            vec2 l = r * vec2(cos(aa), sin(aa));
            float s = clamp(l.x / reach, 0.0, 1.0);
            float rise = float(i) * 0.55 + 0.35 * h;
            float line = (0.5 + rise) * s * 1.5 - (1.6 + 0.9 * h) * s * s + 0.07 * s * sin(when * 1.3 + id * 2.0 + seed);
            float wide = 0.62 * sqrt(max(s * (1.0 - s), 0.0)) * (0.62 + 0.38 * cos(l.x * 19.0 - abs(l.y) * 9.0));
            float leaf = max(abs(c.y - line + abs(l.y) * 0.55) - 0.018, abs(l.y) - wide);
            leaf = max(leaf, l.x - reach);
            near(hit, leaf * 0.5, 11.0);
        }
    }

    // Branching coral: fold space in half at every fork, so one branch becomes thirty-two.
    float staghorn(vec3 p, float h, float thick) {
        float d = 1e5;
        for (int i = 0; i < 5; i++) {
            d = min(d, limb(p, vec3(0.0), vec3(0.0, h, 0.0), thick, thick * 0.78));
            p.y -= h * 0.92;
            p.xz = turn(1.15) * p.xz;
            p.x = abs(p.x);
            p.xy = turn(-0.52) * p.xy;
            h *= 0.8; thick *= 0.78;
        }
        return d * 0.8;
    }

    // A fish that faces +x. Its body bends more towards the tail.
    float fish(vec3 p, float beat, float tall) {
        p.z += 0.05 * sin(beat - p.x * 4.0) * smoothstep(0.25, -0.5, p.x);
        float d = egg(p, vec3(0.34, tall, 0.075));
        vec3 m = vec3(p.x, abs(p.y), p.z);
        // A forked tail, then the fins along the back and the belly.
        vec3 f = m - vec3(-0.36, 0.09, 0.0);
        f.xy = turn(-0.75) * f.xy;
        d = min(d, egg(f, vec3(0.15, 0.055, 0.012)));
        f = m - vec3(-0.08, tall * 0.86, 0.0);
        f.xy = turn(-0.25) * f.xy;
        return min(d, egg(f, vec3(0.2, 0.075, 0.012)));
    }
    """;

// Somebody who walks. Faces +x, stands on y = 0 and is about 1.8 tall. `swing` is where they are in
// their stride and `go` how big the steps are. Materials count up from `kind`: 0 coat, 1 skin,
// 2 leather, 3 trousers, 4 hood and cloak, 5 the dark inside the hood.
let PEOPLE = """
    bool armed = false;   // set this first for somebody who holds a gun ahead of them
    int spare = 0;        // leave out the arm on the right (1) or both arms (2), so that a lesson can pose its own
    void person(inout vec2 hit, vec3 p, float swing, float go, bool cloaked, float kind) {
        float d = length(p - vec3(0.0, 0.95, 0.0)) - 1.15;
        if (d > 0.3) { near(hit, d, kind); return; }
        p.y -= 0.035 * go * cos(swing * 2.0);
        p.x -= 0.10 * go * (p.y - 0.9);
        for (int i = 0; i < 2; i++) {
            float side = i == 0 ? 1.0 : -1.0, a = swing + (i == 0 ? 0.0 : 3.1415927);
            float lift = max(-sin(a), 0.0) * go;
            vec3 hip = vec3(0.0, 0.90, 0.10 * side), ankle = vec3(0.36 * go * cos(a) - 0.02, 0.09 + 0.15 * lift, 0.11 * side);
            vec3 knee = mix(hip, ankle, 0.5) + vec3(0.04 + 0.13 * lift + 0.03 * go, 0.03 * lift, 0.0);
            near(hit, min(limb(p, hip, knee, 0.105, 0.075), limb(p, knee, ankle, 0.075, 0.055)), kind + 3.0);
            near(hit, min(limb(p, ankle + vec3(0.0, 0.10, 0.0), ankle, 0.075, 0.07), limb(p, ankle - vec3(0.02, 0.03, 0.0), ankle + vec3(0.15, -0.045 - 0.05 * lift, 0.0), 0.06, 0.045)), kind + 2.0);
            vec3 joint = vec3(0.0, 1.38, 0.19 * side), hand = vec3(0.09 - 0.28 * go * cos(a), 0.93 + 0.07 * go * abs(cos(a)), 0.25 * side);
            vec3 elbow = mix(joint, hand, 0.5) - vec3(0.05 + 0.03 * go, 0.0, -0.03 * side);
            if (armed) {
                hand = vec3(i == 0 ? 0.36 : 0.52, 1.28, 0.035 * side);
                elbow = vec3(0.13, 1.14, 0.25 * side);
            }
            if (spare == 2 || (spare == 1 && i == 1)) continue;
            near(hit, min(limb(p, joint, elbow, 0.075, 0.06), limb(p, elbow, hand, 0.062, 0.045)), kind);
            near(hit, length(p - hand - vec3(0.015, -0.045, 0.0)) - 0.052, kind + 2.0);
        }
        vec3 flat_p = p * vec3(1.0, 1.0, 0.82);
        d = blend(limb(flat_p, vec3(0.0, 0.93, 0.0), vec3(0.02, 1.32, 0.0), 0.135, 0.165), limb(p, vec3(0.0, 1.39, -0.13), vec3(0.0, 1.39, 0.13), 0.085, 0.085), 0.08);
        // The coat's skirt.
        d = blend(d, max(limb(flat_p, vec3(0.0, 0.95, 0.0), vec3(-0.02, 0.62, 0.0), 0.14, 0.21), 0.62 - p.y), 0.06);
        near(hit, d, kind);
        if (armed) near(hit, min(box(p - vec3(0.42, 1.335, 0.0), vec3(0.24, 0.04, 0.026), 0.012), limb(p, vec3(0.6, 1.345, 0.0), vec3(0.86, 1.345, 0.0), 0.018, 0.018)), kind + 6.0);
        near(hit, max(hoop(p * vec3(1.0, 1.0, 0.86) - vec3(0.0, 0.96, 0.0), 0.142, 0.026), -1.0), kind + 2.0);
        near(hit, limb(p, vec3(0.02, 1.40, 0.0), vec3(0.04, 1.54, 0.0), 0.06, 0.055), kind + 1.0);
        vec3 h = p - vec3(0.055, 1.635, 0.0);
        near(hit, blend(egg(h, vec3(0.115, 0.135, 0.10)), egg(h - vec3(0.105, -0.015, 0.0), vec3(0.035, 0.03, 0.02)), 0.03), kind + 1.0);
        if (cloaked) {
            float hood = blend(egg(h - vec3(-0.03, 0.015, 0.0), vec3(0.165, 0.185, 0.155)), limb(h, vec3(-0.08, 0.08, 0.0), vec3(-0.21, 0.02, 0.0), 0.08, 0.02), 0.06);
            hood = max(hood, -egg(h - vec3(0.13, -0.03, 0.0), vec3(0.15, 0.135, 0.10)));
            hood = blend(hood, egg(p - vec3(-0.01, 1.44, 0.0), vec3(0.17, 0.08, 0.21)), 0.05);
            near(hit, hood, kind + 4.0);
            vec3 c = p;
            float low = clamp((1.42 - p.y) / 1.05, 0.0, 1.0);
            c.x += 0.26 * go * low * low + 0.05 * low * sin(swing * 2.0 - p.y * 4.0);
            float r = 0.19 + 0.22 * low + 0.022 * low * sin(atan(c.z, c.x) * 9.0 + swing);
            d = max(abs(length(c.xz * vec2(1.0, 0.9)) - r) - 0.016, max(c.x + 0.02 - 0.05 * low, max(p.y - 1.44, 0.36 + 0.05 * sin(c.z * 9.0) - p.y)));
            near(hit, d * 0.75, kind + 4.0);
        } else {
            // Short hair.
            near(hit, max(egg(h - vec3(-0.018, 0.02, 0.0), vec3(0.127, 0.145, 0.115)), 0.02 - h.y + h.x * 0.9), kind + 5.0);
        }
    }
    """;

// Somebody whose hands and feet the lesson places itself. Knees and elbows follow. Faces +x, 1.8 m
// tall. kind +0 coat, +1 skin, +2 leather, +3 trousers. The lesson adds hat, hair and weapon. Needs TOOLS.
let POSED = """
    vec3 joint_between(vec3 a, vec3 b, float bone, vec3 way) {
        vec3 m = (a + b) * 0.5, ab = b - a;
        way = normalize(way - ab * dot(way, ab) / dot(ab, ab));
        return m + way * sqrt(max(bone * bone - 0.25 * dot(ab, ab), 0.0));
    }
    void posed(inout vec2 hit, vec3 p, vec3 hip, vec3 chest, vec3 head, vec3 h1, vec3 h2, vec3 f1, vec3 f2, float kind) {
        for (int i = 0; i < 2; i++) {
            float side = i == 0 ? -1.0 : 1.0;
            vec3 a = hip + vec3(0.0, 0.0, 0.10 * side), f = i == 0 ? f1 : f2, k = joint_between(a, f, 0.44, vec3(1.0, 0.1, 0.25 * side));
            near(hit, min(limb(p, a, k, 0.115, 0.078), limb(p, k, f, 0.080, 0.055)), kind + 3.0);
            near(hit, min(limb(p, mix(f, k, 0.45), f, 0.088, 0.066), limb(p, f - vec3(0.03, 0.03, 0.0), f + vec3(0.15, -0.045, 0.02 * side), 0.060, 0.045)), kind + 2.0);
            vec3 s = chest + vec3(0.0, 0.03, 0.20 * side), h = i == 0 ? h1 : h2, e = joint_between(s, h, 0.29, vec3(-0.5, -1.0, 0.5 * side));
            near(hit, min(limb(p, s, e, 0.082, 0.062), limb(p, e, h, 0.062, 0.044)), kind);
            near(hit, min(limb(p, mix(e, h, 0.55), h, 0.062, 0.055), length(p - h) - 0.062), kind + 2.0);
        }
        vec3 q = (p - chest) * vec3(1.0, 1.0, 0.80);
        vec3 low = (hip - chest) * vec3(1.0, 1.0, 0.80);
        float d = blend(limb(q, vec3(0.0, -0.05, 0.0), low, 0.165, 0.130), limb(p, chest + vec3(0.0, 0.02, -0.14), chest + vec3(0.0, 0.02, 0.14), 0.09, 0.09), 0.08);
        near(hit, d, kind);
        near(hit, limb(p, chest, head, 0.062, 0.055), kind + 1.0);
        near(hit, blend(egg(p - head, vec3(0.115, 0.135, 0.10)), egg(p - head - vec3(0.105, -0.015, 0.0), vec3(0.035, 0.03, 0.02)), 0.03), kind + 1.0);
    }
    """;

let RAYS = """
    // Step along a ray until it touches something. Returns the distance and what it touched.
    vec2 march(vec3 o, vec3 d, float from, float far, int steps) {
        float t = from;
        vec2 hit = vec2(0.0);
        for (int i = 0; i < steps; i++) {
            hit = scene(o + d * t);
            if (hit.x < 0.0010 * t + 0.0004) return vec2(t, hit.y);
            t += hit.x;
            if (t > far) break;
        }
        return vec2(far, 0.0);
    }
    vec3 facing(vec3 p, float e) {
        vec3 n = vec3(0.0);
        for (int i = 0; i < 4; i++) {
            vec3 k = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
            n += k * scene(p + k * e).x;
        }
        return normalize(n + vec3(0.0, 1e-7, 0.0));
    }
    // How much of the light gets here. Near misses leave a soft edge.
    float shadow(vec3 p, vec3 l, float far, float hard) {
        float open = 1.0, t = 0.03;
        for (int i = 0; i < 28; i++) {
            float h = scene(p + l * t).x;
            open = min(open, 0.5 + 0.5 * hard * h / t);
            if (open < 0.0 || t > far) break;
            t += clamp(h, 0.015 + 0.04 * t, 2.5);
        }
        open = clamp(open, 0.0, 1.0);
        return open * open * (3.0 - 2.0 * open);
    }
    // Corners see less of the sky.
    float corners(vec3 p, vec3 n, float reach) {
        float hidden = 0.0, w = 1.0;
        for (int i = 1; i < 5; i++) {
            float h = reach * float(i);
            hidden += (h - scene(p + n * h).x) * w;
            w *= 0.75;
        }
        return clamp(1.0 - 0.14 * hidden / reach, 0.0, 1.0);
    }
    // The highlight a light leaves on a surface. Low roughness: small and bright. High: wide and dim.
    float shine(vec3 n, vec3 v, vec3 l, float rough) {
        vec3 h = normalize(v + l);
        float a = rough * rough, a2 = a * a;
        float nh = max(dot(n, h), 0.0), nl = max(dot(n, l), 0.0), nv = max(dot(n, v), 0.05);
        float k = nh * nh * (a2 - 1.0) + 1.0;
        return nl * a2 / (12.6 * k * k * mix(nl * nv, 0.5 * (nl + nv), a) + 0.0001);
    }
    // Push colours away from grey (more than 1) or towards it (less than 1).
    vec3 vivid(vec3 c, float much) { return max(mix(vec3(dot(c, vec3(0.30, 0.59, 0.11))), c, much), 0.0); }
    // Fit bright light onto the screen, then encode it for the display.
    vec3 film(vec3 x) {
        x = clamp(x * (2.51 * x + 0.03) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0);
        return pow(x, vec3(1.0 / 2.2));
    }
    """;
