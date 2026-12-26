namespace procedural_legs_lesson;
import stage;
import kit;
import std;
import math;
import vec;
import gfx;
import sculpt;

// Rain World-inspired procedural IK locomotion:
// No walk cycle. Each foot stays planted on the steel deck until its
// home spot drifts past `distance`, then lifts and steps ahead while two-bone IK bends
// every articulated leg in real time.

let LOOP = 20.0;
let SPEED = 36.0;
let MAXL = 12;
let BONE = 13.0;        // each of the two leg bones
let STEP_TIME = 0.17;   // seconds a foot spends in the air

struct World {
    x: f64 = 80, y: f64 = 50, vx: f64 = 0, vy: f64 = 0, heading: f64 = 0,
    fx: f64[12] = [0.0; 12],      // where each foot is planted
    fy: f64[12] = [0.0; 12],
    sx: f64[12] = [0.0; 12],      // where the step started
    sy: f64[12] = [0.0; 12],
    tx: f64[12] = [0.0; 12],      // where it will land
    ty: f64[12] = [0.0; 12],
    air: f64[12] = [-1.0; 12],    // how far through a step, 0 to 1, or -1 on the ground
    dots_x: f64[160] = [0.0; 160],
    dots_y: f64[160] = [0.0; 160],
    dots_t: f64[160] = [-99.0; 160],
    next_dot: i64 = 0,
}
var w = World {};
var aim_x = 0.0;
var aim_y = 0.0;
var aiming = false;
var pairs = 3;

// Where leg `i` lives on the body, and where its foot would like to be, both in the body's
// own frame (x ahead, y to the side). The first half of the legs are on the left.
fn side_of(i: i64) -> f64 { return if i < pairs { -1.0 } else { 1.0 }; }
fn slot_of(i: i64) -> f64 { return (i % pairs) - (pairs - 1) / 2.0; }

fn to_world(lx: f64, ly: f64) -> f64, f64 {
    let c = cos(w.heading);
    let s = sin(w.heading);
    return w.x + lx * c - ly * s, w.y + lx * s + ly * c;
}

fn hip_of(i: i64) -> f64, f64 {
    return to_world(slot_of(i) * 4.0, side_of(i) * 5.0);
}

fn home_of(i: i64) -> f64, f64 {
    return to_world(slot_of(i) * 9.0 + 2.0, side_of(i) * 19.0);
}

fn restart() {
    w = World {};
    for i in MAXL {
        let hx, hy = home_of(i);
        w.fx[i] = hx;
        w.fy[i] = hy;
    }
}

// Nobody playing: follow a figure of eight. Pointing at the picture steers toward the pointer instead.
fn replay() -> Input {
    var dx = 0.0;
    var dy = 0.0;
    if aiming && !playing() {
        dx = aim_x - w.x;
        dy = aim_y - w.y;
    } else {
        let t = sim_time();
        dx = 80 + 52 * sin(0.4 * t) - w.x;
        dy = 50 + 26 * sin(0.8 * t) - w.y;
    }
    let d = max(hypot(dx, dy), 0.001);
    let go = clamp((d - 4) / 8, 0.0, 1.0);
    return Input { x: dx / d * go, y: dy / d * go };
}

fn lay_dot(x: f64, y: f64) {
    w.dots_x[w.next_dot] = x;
    w.dots_y[w.next_dot] = y;
    w.dots_t[w.next_dot] = sim_time();
    w.next_dot = (w.next_dot + 1) % 160;
}

fn step(ctrl: Pad, reach: f64, stepping: bool) {
    // The body glides toward where the controls point, and turns to face the way it goes.
    w.vx = approach(w.vx, ctrl.x * SPEED, 160 * STEP);
    w.vy = approach(w.vy, ctrl.y * SPEED, 160 * STEP);
    w.x = clamp(w.x + w.vx * STEP, 26.0, 134.0);
    w.y = clamp(w.y + w.vy * STEP, 24.0, 76.0);
    let speed = hypot(w.vx, w.vy);
    if speed > 4 {
        let want = atan2(w.vy, w.vx);
        w.heading = w.heading + angle_delta(w.heading, want) * min(1.0, 5 * STEP);
    }

    for i in pairs * 2 {
        let hx, hy = home_of(i);
        if !stepping {
            // No stepping: the foot is simply glued to its home, so it drags along.
            w.fx[i] = hx;
            w.fy[i] = hy;
            w.air[i] = -1.0;
            continue;
        }
        if w.air[i] >= 0 {
            // In the air: slide from the start to the landing spot, and land.
            w.air[i] = w.air[i] + STEP / STEP_TIME;
            let u = min(w.air[i], 1.0);
            let e = u * u * (3 - 2 * u);
            w.fx[i] = w.sx[i] + (w.tx[i] - w.sx[i]) * e;
            w.fy[i] = w.sy[i] + (w.ty[i] - w.sy[i]) * e;
            if w.air[i] >= 1 {
                w.air[i] = -1.0;
                lay_dot(w.fx[i], w.fy[i]);
            }
        } else {
            // On the ground: step when the home spot has got `reach` away. Legs are in two
            // groups, and one group never steps while the other is in the air.
            let far = hypot(hx - w.fx[i], hy - w.fy[i]);
            let ax, ay = hip_of(i);
            let stretched = hypot(w.fx[i] - ax, w.fy[i] - ay) > BONE * 1.85;
            let mine = (i % pairs + (if side_of(i) > 0 { 1 } else { 0 })) % 2;
            var blocked = false;
            for j in pairs * 2 {
                let theirs = (j % pairs + (if side_of(j) > 0 { 1 } else { 0 })) % 2;
                if w.air[j] >= 0 && theirs != mine { blocked = true; }
            }
            if (far > reach && !blocked) || stretched {
                w.sx[i] = w.fx[i];
                w.sy[i] = w.fy[i];
                // Land a little ahead of home, in the direction of travel.
                w.tx[i] = hx + w.vx * 0.12;
                w.ty[i] = hy + w.vy * 0.12;
                w.air[i] = 0;
            }
        }
    }
}

fn angle_delta(from: f64, to: f64) -> f64 {
    var d = to - from;
    while d > PI { d = d - 2 * PI; }
    while d < -PI { d = d + 2 * PI; }
    return d;
}

// A flooded machine hall in the rain. The floor is the picture: ten units to a metre.
let HALL = embed_shader("frag", sculpt::HEAD, """
    layout(set = 3, binding = 0) uniform Numbers {
        vec4 u_body;       // x, z, heading, height
        vec4 u_view;       // middle of the picture x and z, time, number of legs
        vec4 u_state;      // speed, half the length of the body, show home spots
        vec4 u_hip[12];
        vec4 u_knee[12];
        vec4 u_foot[12];   // the last number: 1 on the ground, 0 in the air
        vec4 u_step[16];   // footprints: x, z, age
    };
    const float ZOOM = 1.22;
    """, sculpt::TOOLS, """
    // 1 floor, 2 water, 3 orange shell, 4 steel, 5 dark rubber, 6 eye, 7 cream, 8 lit foot, 9 red lamp, 10 pipe, 11 moss, 12 grating.
    float drains(vec2 p) { return max(abs(abs(p.y) - 2.6) - 0.34, 0.0); }
    vec2 scene(vec3 p) {
        vec2 hit = vec2(1e5, 0.0);
        // Steel plates with bolts; channels of water run between them.
        vec2 g = p.xz / 1.6, f = (0.5 - abs(fract(g) - 0.5)) * 1.6;
        float drain = drains(p.xz);
        float ground = p.y + 0.03 * smoothstep(0.05, 0.015, min(f.x, f.y)) - 0.016 * smoothstep(0.055, 0.04, length(f - 0.16));
        // Raised tread on the plates: short bars that point two ways.
        vec2 t = vec2(p.x + p.z, p.x - p.z) * 5.2, tc = fract(t) - 0.5;
        float flip = mod(floor(t.x) + floor(t.y), 2.0);
        tc = flip > 0.5 ? tc.yx : tc;
        if (hash21(floor(g) + 2.0) > 0.35) ground -= 0.010 * smoothstep(0.02, -0.04, max(abs(tc.x) - 0.36, abs(tc.y) - 0.10));
        near(hit, max(ground, 0.02 - drain) * 0.8, 1.0);
        near(hit, p.y + 0.30 - 0.010 * sin(p.x * 9.0 + u_view.z * 3.0) * sin(p.z * 13.0 - u_view.z * 2.0), 2.0);
        // Gratings lie over some of the channel.
        float bridge = mod(p.x + 1.6, 6.4) - 3.2;
        vec3 q = vec3(bridge, p.y + 0.02, abs(p.z) - 2.6);
        if (abs(q.x) < 1.2) near(hit, max(box(q, vec3(0.8, 0.03, 0.40), 0.01), -(0.055 - abs(mod(q.x, 0.16) - 0.08))), 12.0);
        // Pipes and tanks at the edges, with moss over them.
        q = vec3(p.x, p.y - 0.42, abs(p.z) - 5.6);
        near(hit, min(length(q.yz) - 0.32, length(vec2(q.y + 0.18, q.z + 0.55)) - 0.15), 10.0);
        float ring = abs(mod(p.x, 2.2) - 1.1);
        near(hit, max(length(q.yz) - 0.38, ring - 0.09), 10.0);
        q = vec3(abs(p.x) - 9.2, p.y, mod(p.z + 1.3, 2.6) - 1.3);
        near(hit, can(q - vec3(0.0, 0.7, 0.0), 0.85, 0.7, 0.16), 10.0);
        near(hit, hoop(q - vec3(0.0, 1.0, 0.0), 0.86, 0.06), 10.0);
        float mossy = fbm(p.xz * 0.9 + 3.0);
        if (mossy > 0.52) near(hit, hit.x - 0.10 * smoothstep(0.52, 0.66, mossy) * vnoise(p.xz * 11.0) * smoothstep(3.0, 4.6, max(abs(p.z), abs(p.x) - 3.0)), 11.0);

        // The walker. Legs are a hip, a knee and a foot, wherever the lesson puts them.
        q = p - vec3(u_body.x, 0.7, u_body.y);
        float d = length(q) - 3.1;
        if (d > 0.5) { near(hit, d, 3.0); return hit; }
        for (int i = 0; i < int(u_view.w); i++) {
            vec3 hip = u_hip[i].xyz, knee = u_knee[i].xyz, foot = u_foot[i].xyz;
            float far = length(p - knee) - 1.55;
            if (far > hit.x) continue;
            vec3 up = knee - hip, down = foot - knee;
            near(hit, limb(p, hip, knee, 0.09, 0.07), 4.0);
            near(hit, limb(p, hip + up * 0.22, knee - up * 0.18, 0.155, 0.12), 3.0);
            near(hit, length(p - knee) - 0.15, 5.0);
            near(hit, limb(p, knee, foot, 0.055, 0.045), 4.0);
            near(hit, limb(p, knee + down * 0.10, knee + down * 0.62, 0.11, 0.075), 5.0);
            // The piston beside the shin.
            vec3 side = normalize(vec3(-down.z, 0.0, down.x) + 0.0001) * 0.10;
            near(hit, limb(p, knee + side, knee + side + down * 0.5, 0.028, 0.028), 4.0);
            near(hit, max(length(p - foot - vec3(0.0, 0.02, 0.0)) - 0.17, foot.y - 0.10 - p.y), 5.0);
            near(hit, hoop(p - foot - vec3(0.0, 0.07, 0.0), 0.15, 0.028), 8.0 + 0.1 * u_foot[i].w);
        }
        q = p - vec3(u_body.x, u_body.w, u_body.y);
        q.xz = turn(u_body.z) * q.xz;
        float half_long = u_state.y;
        vec3 m = vec3(q.x, q.y, abs(q.z));
        near(hit, box(q - vec3(0.0, 0.0, 0.0), vec3(half_long, 0.22, 0.46), 0.16), 5.0);
        d = box(q - vec3(-0.05, 0.20, 0.0), vec3(half_long - 0.05, 0.27, 0.50), 0.22);
        // Panel lines pressed into the shell.
        d += 0.022 * smoothstep(0.035, 0.012, min(abs(q.x + half_long * 0.25), abs(q.x + half_long * 0.62)));
        near(hit, max(d, -box(m - vec3(-half_long * 0.45, 0.46, 0.18), vec3(half_long * 0.12, 0.05, 0.10), 0.02)), 3.0);
        near(hit, box(m - vec3(-half_long * 0.45, 0.40, 0.18), vec3(half_long * 0.12, 0.03, 0.10), 0.02), 5.0);
        // The head on a short neck, with two round eyes that look ahead.
        vec3 h = q - vec3(half_long + 0.20, 0.26, 0.0);
        near(hit, box(h, vec3(0.30, 0.24, 0.42), 0.18), 7.0);
        near(hit, box(h - vec3(0.13, 0.02, 0.0), vec3(0.22, 0.15, 0.36), 0.12), 5.0);
        near(hit, length(vec3(h.x - 0.27, h.y - 0.07, abs(h.z) - 0.16)) - 0.125, 6.0);
        near(hit, limb(vec3(h.xy, abs(h.z)), vec3(-0.05, 0.2, 0.25), vec3(-0.22, 0.62 + 0.03 * sin(u_view.z * 7.0), 0.42), 0.022, 0.014), 5.0);
        near(hit, length(vec3(h.x + 0.22, h.y - 0.63 - 0.03 * sin(u_view.z * 7.0), abs(h.z) - 0.42)) - 0.05, 9.0);
        near(hit, limb(q, vec3(-half_long + 0.1, 0.3, 0.0), vec3(-half_long - 0.35, 0.62, 0.0), 0.07, 0.03), 5.0);
        near(hit, length(q - vec3(-half_long - 0.37, 0.64, 0.0)) - 0.075, 9.0);
        return hit;
    }
    """, sculpt::RAYS, """
    void main() {
        vec3 at = vec3((uv.x - 0.5) * 16.0 / ZOOM + u_view.x, 0.0, (0.5 - uv.y) * 10.0 / ZOOM + u_view.y);
        vec3 o = vec3(u_view.x, 0.0, u_view.y) + vec3(0.0, 12.0, -7.6) / ZOOM, d = normalize(at - o);
        vec2 hit = march(o, d, 7.0, 24.0, 120);
        vec3 p = o + d * hit.x, n = facing(p, 0.003), paint = vec3(0.4), glow = vec3(0.0);
        float t = u_view.z, kind = hit.y, shiny = 0.3, rough = 0.35;
        // Rain has left puddles in the low spots. They ripple where a drop lands.
        float wet = 0.0;
        if (kind < 1.5) {
            float worn = fbm(p.xz * 1.7), rust = smoothstep(0.55, 0.68, fbm(p.xz * 1.1 + 8.0) + 0.1 * vnoise(p.xz * 9.0));
            paint = mix(vec3(0.115, 0.145, 0.165), vec3(0.20, 0.235, 0.25), worn) * (0.8 + 0.4 * hash21(floor(p.xz / 1.6)));
            paint = mix(paint, vec3(0.26, 0.11, 0.045), rust * 0.8);
            vec2 g = p.xz / 1.6;
            if (abs(abs(p.z) - 2.6) < 0.52) paint = fract((p.x + p.z) * 1.4) > 0.5 ? vec3(0.62, 0.42, 0.06) * (0.6 + 0.5 * worn) : vec3(0.05);
            wet = smoothstep(0.50, 0.60, fbm(p.xz * 0.55 + 21.0)) * step(0.55, abs(abs(p.z) - 2.6));
            shiny = mix(0.45, 0.2, rust);
        }
        else if (kind < 2.5) { paint = vec3(0.008, 0.035, 0.040); wet = 1.0; }
        else if (kind < 3.5) { paint = mix(vec3(1.0, 0.22, 0.015), vec3(0.42, 0.13, 0.04), smoothstep(0.62, 0.74, fbm(p.xz * 5.0 + p.y * 4.0))); shiny = 0.7; rough = 0.25; }
        else if (kind < 4.5) { paint = vec3(0.45, 0.50, 0.54); shiny = 1.3; rough = 0.28; }
        else if (kind < 5.5) { paint = vec3(0.035, 0.045, 0.065); shiny = 0.5; }
        else if (kind < 6.5) glow = vec3(0.25, 2.6, 2.1) * (0.35 + 0.65 * pow(max(dot(n, -d), 0.0), 2.0)) * (fract(t * 0.23) > 0.97 ? 0.08 : 1.0);
        else if (kind < 7.5) { paint = vec3(0.86, 0.76, 0.56); shiny = 0.5; }
        else if (kind < 8.5) glow = kind > 8.05 ? vec3(0.10, 1.6, 1.2) : vec3(3.0, 0.7, 0.05);
        else if (kind < 9.5) glow = vec3(3.4, 0.20, 0.06) * (0.6 + 0.4 * sin(t * 6.0));
        else if (kind < 10.5) { paint = mix(vec3(0.16, 0.24, 0.24), vec3(0.30, 0.13, 0.06), smoothstep(0.45, 0.65, fbm(p.xz * 1.6 + p.y * 2.0))); shiny = 0.6; }
        else if (kind < 11.5) { paint = mix(vec3(0.03, 0.10, 0.03), vec3(0.16, 0.27, 0.05), vnoise(p.xz * 14.0)); shiny = 0.05; }
        else { paint = vec3(0.16, 0.17, 0.18); shiny = 0.8; }

        float ao = corners(p, n, 0.09);
        if (wet > 0.0) {
            vec3 flat_n = vec3(0.0, 1.0, 0.0);
            for (int i = 0; i < 2; i++) {
                vec2 g = p.xz * 1.3 + float(i) * 7.7, id = floor(g);
                float h = hash21(id), age = fract(t * 0.8 + h * 9.0);
                vec2 c = fract(g) - 0.5 - 0.3 * (vec2(hash21(id + floor(t * 0.8 + h * 9.0)), h) - 0.5);
                float r = length(c), wave = sin((r - age * 0.45) * 60.0) * smoothstep(0.10, 0.0, abs(r - age * 0.45)) * (1.0 - age);
                flat_n.xz += c / max(r, 0.01) * wave * 0.22;
            }
            n = normalize(mix(n, normalize(flat_n), wet));
        }
        vec3 key = normalize(vec3(-0.42, 0.80, 0.43));
        float open = (dot(n, key) > 0.0 ? shadow(p + n * 0.012, key, 5.0, 10.0) : 0.0);
        vec3 lit = vec3(0.70, 0.88, 1.0) * 1.25 * max(dot(n, key), 0.0) * open + vec3(0.10, 0.15, 0.20) * ao * (0.7 + 0.3 * n.y);
        lit += vec3(0.20, 0.28, 0.36) * 0.6 * max(dot(n, normalize(vec3(0.35, 0.3, -0.85))), 0.0) * ao;
        // Sodium lamps over the pipes, and the headlight of the walker.
        for (int i = 0; i < 4; i++) {
            vec3 way = vec3(i < 2 ? -4.5 : 4.5, 2.6, i % 2 == 0 ? 5.0 : -5.0) - p;
            lit += vec3(1.0, 0.46, 0.12) * 7.0 * ao * (0.2 + 0.8 * max(dot(n, normalize(way)), 0.0)) / (1.2 + dot(way, way));
        }
        vec2 ahead = vec2(cos(u_body.z), sin(u_body.z));
        vec3 eye = vec3(u_body.x, u_body.w + 0.3, u_body.y) + vec3(ahead.x, 0.0, ahead.y) * (u_state.y + 0.45), way = p - eye;
        float far = length(way), cone = smoothstep(0.80, 0.96, dot(way / far, normalize(vec3(ahead.x, -0.22, ahead.y))));
        lit += vec3(0.45, 1.0, 0.85) * 7.0 * cone * max(dot(n, -way / far) + 0.25, 0.0) / (1.0 + far * far * 0.55);
        vec3 back = reflect(d, n);
        vec3 col = paint * lit * (1.0 - 0.55 * wet) + glow;
        col += shiny * mix(vec3(0.5), paint, 0.5) * (vec3(0.8, 0.95, 1.0) * shine(n, -d, key, rough) * open * 1.6 + vec3(0.18, 0.24, 0.30) * smoothstep(0.1, 1.0, back.y) * ao);
        if (wet > 0.0) {
            // The puddles mirror the walker and the lamps.
            vec2 echo = march(p + n * 0.03, back, 0.02, 5.0, 40);
            vec3 seen_in = vec3(0.05, 0.075, 0.095) + vec3(0.30, 0.42, 0.50) * pow(max(dot(back, key), 0.0), 6.0);
            if (echo.y > 0.5) seen_in = echo.y > 2.5 && echo.y < 3.5 ? vec3(0.42, 0.12, 0.015) : echo.y > 5.5 && echo.y < 6.5 ? vec3(0.1, 1.2, 1.0) : echo.y > 7.5 && echo.y < 8.5 ? vec3(0.06, 0.8, 0.6) : vec3(0.03, 0.035, 0.04);
            col = mix(col, seen_in, wet * (0.25 + 0.6 * pow(1.0 - max(dot(n, -d), 0.0), 2.0)));
            col += wet * vec3(0.8, 0.95, 1.0) * shine(n, -d, key, 0.10) * open * 0.12;
        }
        if (kind < 2.5 || kind > 11.5) {
            // Where feet have landed, the plate glows for a moment.
            for (int i = 0; i < 16; i++) {
                if (u_step[i].z > 1.3) continue;
                float r = length(p.xz - u_step[i].xy), k = 1.0 - u_step[i].z / 1.3;
                col += vec3(0.05, 1.3, 1.05) * k * (0.9 * smoothstep(0.035, 0.01, abs(r - 0.20 - 0.35 * (1.0 - k))) + 0.35 * exp(-r * r * 40.0));
            }
        }
        // Fine streaks of rain in front of everything.
        vec2 q = uv * vec2(160.0, 100.0);
        q.x += q.y * 0.10;
        for (int i = 0; i < 2; i++) {
            float size = 1.6 + float(i), lane = floor(q.x / size), h = hash11(lane + 100.0 * float(i));
            float y = fract(q.y / 70.0 - t * (1.7 + h) - h * 7.0);
            col += vec3(0.35, 0.48, 0.55) * 0.22 * smoothstep(0.93, 1.0, y) * smoothstep(0.10, 0.0, abs(fract(q.x / size) - 0.5)) * step(0.45, h);
        }
        col = film(vivid(col * 0.62, 1.15));
        vec2 v = uv - 0.5;
        color = vec4(col * (1.0 - 0.8 * dot(v, v)) + (hash21(gl_FragCoord.xy) - 0.5) / 255.0, 1.0);
    }
    """);

struct Numbers { u_body: float4, u_view: float4, u_state: float4, u_hip: float4[12], u_knee: float4[12], u_foot: float4[12], u_step: float4[16] }
var effect = gfx::Pipeline { 0 };

fn spot(x: f64, y: f64, h: f64, extra: f64 = 0.0) -> float4 {
    return float4 { ((x - 80)*0.1) as f32, (h*0.1) as f32, ((50 - y)*0.1) as f32, extra as f32 };
}

// The knee is on the perpendicular bisector of the hip-foot line. Bend
// toward the sky in the vertical plane that contains both endpoints.
fn knee_of(ax: f64, ay: f64, z: f64, x: f64, y: f64, foot: f64) -> float4 {
    let flat = max(0.01, hypot(x - ax, y - ay));
    let d = hypot(flat, foot - z);
    let h = sqrt(max(0.0, BONE * BONE - d * d * 0.25));
    let u = 0.5 + h * (z - foot) / (flat * d);
    return spot(ax + u * (x - ax), ay + u * (y - ay), (z + foot) * 0.5 + h * flat / d);
}

let ZOOM = 1.22;
var mid_x = 80.0;
var mid_y = 50.0;
fn on_stage(x: f64, y: f64) -> f64, f64 { return 80 + (x - mid_x)*ZOOM, 50 + (y - mid_y)*ZOOM; }

export "procedural-legs" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if effect.id == 0 { effect = screen_shader(HALL); }
    let stepping = toggle("stepping");
    let reach = number_control("distance", 7);
    let count = clamp(number_control("legs", 3), 2.0, 6.0) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset || count != pairs {
        pairs = count;
        restart();
    }
    mid_x = 80 + (w.x - 80)*0.55;
    mid_y = 50 + (w.y - 50)*0.8 - 3;
    aiming = hover;
    aim_x = mid_x + (px - 80)/ZOOM;
    aim_y = mid_y + (py - 50)/ZOOM;
    for i in steps { step(tick(replay()), reach, stepping); }

    let height = 7.5 + 0.35 * sin(sim_time()*18) * hypot(w.vx, w.vy) / SPEED;
    let body = spot(w.x, w.y, height);
    let middle = spot(mid_x, mid_y, 0);
    var hips = [float4 { 0.0, 0.0, 0.0, 0.0 }; 12];
    var knees = [float4 { 0.0, 0.0, 0.0, 0.0 }; 12];
    var feet = [float4 { 0.0, 0.0, 0.0, 0.0 }; 12];
    for i in pairs * 2 {
        let ax, ay = hip_of(i);
        let foot = 0.5 + 4.5 * sin(PI * max(0.0, w.air[i]));
        hips[i] = spot(ax, ay, height);
        knees[i] = knee_of(ax, ay, height, w.fx[i], w.fy[i], foot);
        feet[i] = spot(w.fx[i], w.fy[i], foot, if w.air[i] < 0 { 1.0 } else { 0.0 });
    }
    var marks = [float4 { 0.0, 0.0, 9.0, 0.0 }; 16];
    for i in 16 {
        let k = (w.next_dot + 159 - i) % 160;
        marks[i] = float4 { ((w.dots_x[k] - 80)*0.1) as f32, ((50 - w.dots_y[k])*0.1) as f32, min(sim_time() - w.dots_t[k], 9) as f32, 0.0 };
    }
    fill_screen_smooth(effect, Numbers {
        float4 { body.x, body.z, (0 - w.heading) as f32, body.y },
        float4 { middle.x, middle.z, time as f32, (pairs*2) as f32 },
        float4 { hypot(w.vx, w.vy) as f32, (0.2*pairs + 0.12) as f32, 0.0, 0.0 },
        hips, knees, feet, marks,
    });
    if toggle("homes") {
        for i in pairs*2 {
            let hx, hy = home_of(i);
            let x, y = on_stage(hx, hy);
            let fx, fy = on_stage(w.fx[i], w.fy[i]);
            line_w(x,y,fx,fy,"#ffe994",0.6,1,1);
            ring_w(x,y,2.4,"#ffe994",0.7);
        }
    }
}
