namespace active_ragdoll_lesson;
import stage;
import kit;
import std;
import math;

// A ragdoll with muscles. The body is a handful of points held apart by fixed-length bones, so
// it flops like a rag doll. A muscle is a pull on a bone toward the angle a pose asks for.
// Strong muscles hold the pose, weak ones let it sag, and either way a shove still moves it.

let FLOOR = 88.0;
let LOOP = 10.0;
let HEAD = 0; let NECK = 1; let HIP = 2;
let KNEE_L = 3; let FOOT_L = 4; let KNEE_R = 5; let FOOT_R = 6;
let ELBOW_L = 7; let HAND_L = 8; let ELBOW_R = 9; let HAND_R = 10;
let NP = 11;
let NB = 10;

// Each bone joins two points, and has the length the pose gave it.
let BONE_A = [0, 1, 2, 3, 2, 5, 1, 7, 1, 9];
let BONE_B = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10];
let BONE_LEN = [5.0, 15.0, 9.5, 9.5, 9.5, 9.5, 7.0, 7.0, 7.0, 7.0];

struct Ball { live: bool = false, x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0 }

struct World {
    x: f64[11] = [0.0; 11],
    y: f64[11] = [0.0; 11],
    px: f64[11] = [0.0; 11],    // where each point was a step ago; the difference is its speed
    py: f64[11] = [0.0; 11],
    phase: f64 = 0,             // where the legs are in their walking cycle
    walk: f64 = 0,              // -1, 0 or 1: which way the pose is walking
    face: f64 = 1,
    ball: Ball = Ball {},
    hurled: i64 = 0,            // balls thrown by the autopilot so far
    hit_t: f64 = -99.0,         // last ball collision time (visual reaction only)
    hit_x: f64 = 80.0,
    hit_y: f64 = 60.0,
    ball_spin: f64 = 0.0,
}
var w = World {};

// The standing figure: the pelvis is 21 units above the floor, so the feet just touch it.
fn restart() {
    w = World {};
    let hx = 80.0;
    let hy = FLOOR - 21.0;
    w.x = [hx, hx, hx, hx, hx, hx, hx, hx, hx, hx, hx];
    w.y = [hy - 20, hy - 15, hy, hy + 9.5, hy + 19, hy + 9.5, hy + 19, hy - 8, hy - 1, hy - 8, hy - 1];
    w.x[KNEE_L] = hx + 1;
    w.x[FOOT_L] = hx + 2;
    w.x[KNEE_R] = hx - 1;
    w.x[FOOT_R] = hx - 2;
    for i in NP {
        w.px[i] = w.x[i];
        w.py[i] = w.y[i];
    }
}

// The autopilot: stand, get hit, walk a few steps, get hit again.
fn replay() -> Input {
    let t = sim_time();
    if t > 3.0 && t < 5.6 { return Input { x: 1 }; }
    return Input {};
}

fn turn(dx: f64, dy: f64, a: f64) -> f64, f64 {
    return dx * cos(a) - dy * sin(a), dx * sin(a) + dy * cos(a);
}

// One muscle. The bone from `pivot` to `end` should point `angle` turned away from the reference
// direction. Pull the end toward that spot, and push the other end of the reference bone the
// opposite way, as a real muscle pulls on both bones it joins. `other` is -1 for the spine.
fn muscle(pivot: i64, end: i64, ref_x: f64, ref_y: f64, angle: f64, other: i64, power: f64) {
    let len = hypot(ref_x, ref_y) + 0.0001;
    let dx, dy = turn(ref_x / len, ref_y / len, angle);
    let tx = w.x[pivot] + dx * hypot(w.x[end] - w.x[pivot], w.y[end] - w.y[pivot]);
    let ty = w.y[pivot] + dy * hypot(w.x[end] - w.x[pivot], w.y[end] - w.y[pivot]);
    let mx = (tx - w.x[end]) * power;
    let my = (ty - w.y[end]) * power;
    if other >= 0 {
        // Equal and opposite, so the muscle cannot push the whole body along by itself.
        w.x[end] = w.x[end] + mx * 0.5;
        w.y[end] = w.y[end] + my * 0.5;
        w.x[other] = w.x[other] - mx * 0.5;
        w.y[other] = w.y[other] - my * 0.5;
    } else {
        // The spine's reaction goes into the hips and the feet, as if the floor pushed back.
        w.x[end] = w.x[end] + mx;
        w.y[end] = w.y[end] + my;
        w.x[HIP] = w.x[HIP] - mx * 0.5;
        w.y[HIP] = w.y[HIP] - my * 0.5;
        w.x[FOOT_L] = w.x[FOOT_L] - mx * 0.25;
        w.y[FOOT_L] = w.y[FOOT_L] - my * 0.25;
        w.x[FOOT_R] = w.x[FOOT_R] - mx * 0.25;
        w.y[FOOT_R] = w.y[FOOT_R] - my * 0.25;
    }
}

// The pose the muscles aim for, as bend angles for the hips, knees and shoulders.
fn pose_hip(side: f64) -> f64 {
    let a = if w.walk != 0 { 0.5 * sin(w.phase + (if side > 0 { 0.0 } else { PI })) } else { 0.0 };
    return a + side * 0.1;
}
fn pose_knee(side: f64) -> f64 {
    if w.walk == 0 { return 0.05; }
    let c = cos(w.phase + (if side > 0 { 0.0 } else { PI }));
    return 0.1 + 0.9 * max(0.0, c);
}
fn pose_arm(side: f64) -> f64 {
    if w.walk == 0 { return side * 0.12; }
    return -0.5 * sin(w.phase + (if side > 0 { 0.0 } else { PI }));
}

fn all_muscles(power: f64) {
    let f = w.face;
    // Keep the body upright: the torso is asked to point straight up.
    muscle(HIP, NECK, 0.0, -1.0, 0.0, -1, power * 0.9);
    let up_x = w.x[NECK] - w.x[HIP];
    let up_y = w.y[NECK] - w.y[HIP];
    let down_x = -up_x;
    let down_y = -up_y;
    // The head stays on the end of the spine.
    muscle(NECK, HEAD, up_x, up_y, 0.0, HIP, power * 0.6);
    // Hips: each thigh is turned away from the line of the torso.
    muscle(HIP, KNEE_L, down_x, down_y, -pose_hip(1.0) * f, NECK, power);
    muscle(HIP, KNEE_R, down_x, down_y, -pose_hip(-1.0) * f, NECK, power);
    // Knees bend the shin backwards from the thigh.
    muscle(KNEE_L, FOOT_L, w.x[KNEE_L] - w.x[HIP], w.y[KNEE_L] - w.y[HIP], pose_knee(1.0) * f, HIP, power * 0.8);
    muscle(KNEE_R, FOOT_R, w.x[KNEE_R] - w.x[HIP], w.y[KNEE_R] - w.y[HIP], pose_knee(-1.0) * f, HIP, power * 0.8);
    // Shoulders and elbows.
    muscle(NECK, ELBOW_L, down_x, down_y, -pose_arm(1.0) * f, HIP, power * 0.6);
    muscle(NECK, ELBOW_R, down_x, down_y, -pose_arm(-1.0) * f, HIP, power * 0.6);
    muscle(ELBOW_L, HAND_L, w.x[ELBOW_L] - w.x[NECK], w.y[ELBOW_L] - w.y[NECK], -(if w.walk != 0 { 0.5 } else { 0.0 }) * f, NECK, power * 0.4);
    muscle(ELBOW_R, HAND_R, w.x[ELBOW_R] - w.x[NECK], w.y[ELBOW_R] - w.y[NECK], -(if w.walk != 0 { 0.5 } else { 0.0 }) * f, NECK, power * 0.4);
}

fn spawn_ball(from_x: f64, aim_x: f64) {
    // A lob that arrives at chest height.
    let dist = aim_x - from_x;
    let speed = 170.0;
    let t = abs(dist) / speed;
    w.ball = Ball { true, from_x, 58.0, speed * (if dist > 0 { 1.0 } else { -1.0 }), -130.0 * t };
}

fn step(ctrl: Pad, muscle_power: f64) {
    // Autopilot throws.
    if !playing() {
        let t = sim_time();
        if w.hurled == 0 && t > 1.2 { spawn_ball(172, 80); w.hurled = 1; }
        if w.hurled == 1 && t > 4.4 { spawn_ball(-12, w.x[HIP]); w.hurled = 2; }
        if w.hurled == 2 && t > 7.2 { spawn_ball(172, w.x[HIP]); w.hurled = 3; }
    } else if ctrl.action_pressed {
        spawn_ball(w.x[HIP] + w.face * 70, w.x[HIP]);
    }
    if ctrl.x != 0 { w.face = if ctrl.x > 0 { 1.0 } else { -1.0 }; }
    w.walk = ctrl.x;
    if w.walk != 0 { w.phase = w.phase + STEP * 2 * PI * 1.7; }

    // Move every point on by the speed it already had, plus gravity (Verlet).
    for i in NP {
        let vx = (w.x[i] - w.px[i]) * 0.992;
        let vy = (w.y[i] - w.py[i]) * 0.992;
        w.px[i] = w.x[i];
        w.py[i] = w.y[i];
        w.x[i] = w.x[i] + vx;
        w.y[i] = w.y[i] + vy + 0.0125;
    }
    // Walking is a gentle push on the hips; the legs only have to keep up.
    let power = muscle_power * 0.6;
    if w.walk != 0 && (w.x[HIP] - w.px[HIP]) * w.walk < 0.2 {
        w.x[HIP] = w.x[HIP] + w.walk * 0.012 * muscle_power;
        w.x[NECK] = w.x[NECK] + w.walk * 0.012 * muscle_power;
    }
    if ctrl.jump_pressed && (w.y[FOOT_L] > FLOOR - 4 || w.y[FOOT_R] > FLOOR - 4) {
        for i in NP { w.py[i] = w.y[i] + 1.1 * (0.4 + muscle_power); }
    }
    all_muscles(power);

    // Keep the bones their length, and the points above the floor.
    for pass in 8 {
        for b in NB {
            let a = BONE_A[b];
            let c = BONE_B[b];
            let dx = w.x[c] - w.x[a];
            let dy = w.y[c] - w.y[a];
            let d = max(hypot(dx, dy), 0.0001);
            let k = (d - BONE_LEN[b]) / d * 0.5;
            w.x[a] = w.x[a] + dx * k;
            w.y[a] = w.y[a] + dy * k;
            w.x[c] = w.x[c] - dx * k;
            w.y[c] = w.y[c] - dy * k;
        }
        for i in NP {
            if w.y[i] > FLOOR - 2.4 {
                w.y[i] = min(w.y[i], FLOOR - 2.0);
                // Grip the floor: feet hold on harder than the rest.
                let grip = if i == FOOT_L || i == FOOT_R { 0.3 } else { 0.04 };
                w.px[i] = w.px[i] + (w.x[i] - w.px[i]) * grip;
            }
            w.x[i] = clamp(w.x[i], 4.0, 156.0);
        }
    }
    step_ball();
}

fn step_ball() {
    if !w.ball.live { return; }
    var b = w.ball;
    b.vy = b.vy + 260 * STEP;
    b.x = b.x + b.vx * STEP;
    b.y = b.y + b.vy * STEP;
    w.ball_spin += b.vx * STEP * 0.14;
    if b.y > FLOOR - 4 {
        b.y = FLOOR - 4;
        b.vy = -b.vy * 0.45;
    }
    // The ball is heavy: it pushes a point out of the way, and hands it some of its speed.
    for i in NP {
        let dx = w.x[i] - b.x;
        let dy = w.y[i] - b.y;
        let d = hypot(dx, dy);
        if d < 6.5 && d > 0.0001 {
            let nx = dx / d;
            let ny = dy / d;
            w.x[i] = b.x + nx * 6.5;
            w.y[i] = b.y + ny * 6.5;
            let rel = (b.vx * nx + b.vy * ny) * STEP * 0.5;
            if rel > 0 {
                w.px[i] = w.x[i] - nx * rel * 1.6;
                w.py[i] = w.y[i] - ny * rel * 1.6;
                b.vx = b.vx * 0.82;
                b.vy = b.vy * 0.82;
                if sim_time() - w.hit_t > 0.25 {
                    w.hit_t = sim_time();
                    w.hit_x = b.x + nx * 3.5;
                    w.hit_y = b.y + ny * 3.5;
                }
            }
        }
    }
    if b.x < -20 || b.x > 180 { b.live = false; }
    w.ball = b;
}

// ---- Gang Beasts clay rendering ----

fn clay_capsule(ax: f64, ay: f64, bx: f64, by: f64, wid: f64, rim: const u8[:], shade: const u8[:], base: const u8[:], hi: const u8[:]) {
    line_w(ax, ay, bx, by, rim, wid * 2.0 + 1.5);
    line_w(ax, ay, bx, by, shade, wid * 2.0);
    line_w(ax - 0.35, ay - 0.45, bx - 0.35, by - 0.45, base, wid * 1.68);
    opacity(0.65);
    line_w(ax - wid * 0.32, ay - wid * 0.36, bx - wid * 0.32, by - wid * 0.36, hi, wid * 0.58);
    opacity(1.0);
}

fn draw_spectator(x: f64, y: f64, t: f64, phase: f64, shock: f64, rim: const u8[:], shade: const u8[:], body: const u8[:], hi: const u8[:], look_x: f64) {
    let bob = sin(t * 4.2 + phase) * 1.2 + shock * 2.8 * abs(sin(t * 22.0));
    let cy = y - bob;
    let dir = if look_x >= x { 1.0 } else { -1.0 };
    // Stubby cheering clay arms behind the ropes
    let wave = sin(t * 7.5 + phase) * 2.5 + shock * 5.0;
    clay_capsule(x - 4.2, cy + 1.5, x - 7.5, cy - 2.0 - wave, 1.8, rim, shade, body, hi);
    clay_capsule(x + 4.2, cy + 1.5, x + 7.5, cy - 2.0 - wave, 1.8, rim, shade, body, hi);
    // Plump gumdrop shoulders/torso
    ell(x, cy + 4.0, 5.8, 5.2, rim);
    ell(x, cy + 4.0, 5.1, 4.6, shade);
    ell(x - 0.4, cy + 3.4, 4.3, 3.8, body);
    // Round clay head
    ell(x, cy - 3.6, 5.1, 4.9, rim);
    ell(x, cy - 3.6, 4.4, 4.2, shade);
    ell(x - 0.4, cy - 4.1, 3.8, 3.6, body);
    opacity(0.75);
    ell(x - 1.5, cy - 5.6, 1.4, 0.9, hi);
    opacity(1.0);
    // Cute Gang Beasts eyes
    ell(x + dir * 1.8, cy - 4.0, 0.95, 1.15, "#191522");
    ell(x - dir * 0.5, cy - 4.0, 0.95, 1.15, "#191522");
    ell(x + dir * 1.5, cy - 4.4, 0.35, 0.35, WHITE);
    ell(x - dir * 0.8, cy - 4.4, 0.35, 0.35, WHITE);
    if shock > 0.25 {
        ell(x + dir * 0.7, cy - 1.8, 1.1, 1.2, "#24101c");
    }
}

fn draw_arena(time: f64, shock: f64) {
    // Fallback tone before webp decode
    grad_rect(0, 0, 160, 100, "#4c5870", "#7f9bb8");
    // Blender 3D miniature Gang Beasts boxing ring backdrop (shifted +3y so feet sit solidly on the blue mat)
    draw_image("blender/gang-beasts-ring.webp", 0, 3, 160, 97);

    // Subtle overhead arena softbox light beams onto the mat
    additive(true);
    opacity(0.09);
    tri(36, 18, 68, 18, 84, 88, "#d9ecff");
    tri(90, 18, 122, 18, 134, 88, "#d9ecff");
    additive(false);
    opacity(1.0);

    // Cheering gelatinous Gang Beasts spectators peeking over the rear ring ropes
    draw_spectator(24.0, 49.0, time, 0.0, shock, "#523a08", "#d69412", "#ffd230", "#fff4ad", w.x[HIP]);
    draw_spectator(136.0, 49.5, time, 2.4, shock, "#0e472c", "#1ea35b", "#3ee082", "#baffd6", w.x[HIP]);

    // Redraw crisp subtle specular gleam on the back ring ropes so spectators sit neatly behind them
    opacity(0.85);
    line_w(10.5, 42.8, 149.5, 42.8, "#f0f4ff", 1.1);
    line_w(10.5, 51.0, 149.5, 51.0, "#f0f4ff", 1.1);
    opacity(1.0);

    // Vibrant Gang Beasts corner turnbuckle cushions on the golden ring posts
    round_rect(4.2, 32.5, 6.2, 19.5, 2.2, "#1c1f30");
    round_rect(4.8, 33.1, 5.0, 18.3, 1.8, "#e63946");
    opacity(0.45);
    round_rect(5.4, 34.0, 1.6, 15.0, 0.8, "#ffa8b0");
    opacity(1.0);

    round_rect(149.6, 32.5, 6.2, 19.5, 2.2, "#1c1f30");
    round_rect(150.2, 33.1, 5.0, 18.3, 1.8, "#2b82f6");
    opacity(0.45);
    round_rect(150.8, 34.0, 1.6, 15.0, 0.8, "#9ecaff");
    opacity(1.0);

    // Vibrant wrestling props resting near the mat corners: miniature kettlebell & rubber training dumbbell
    ell(17.5, 86.2, 4.5, 1.5, "rgba(18,24,42,0.28)");
    ring_w(17.5, 81.2, 2.0, "#232a3d", 1.1);
    ell(17.5, 84.4, 3.2, 2.8, "#1f2436");
    ell(17.5, 84.4, 2.6, 2.2, "#35415e");
    ell(16.6, 83.4, 0.9, 0.7, "#8295bd");

    // Cute miniature wrestling traffic cone on right mat corner
    ell(143.5, 86.0, 4.4, 1.4, "rgba(18,24,42,0.28)");
    round_rect(139.8, 84.4, 7.4, 1.9, 0.7, "#d95b16");
    tri(140.8, 84.6, 146.2, 84.6, 143.5, 78.0, "#ff7b24");
    quad(141.7, 82.6, 145.3, 82.6, 144.8, 81.2, 142.2, 81.2, "#fff7e6");
}

fn draw_pose_ghost() {
    // Where the muscles are asking the body to be, standing over the hips.
    let f = w.face;
    let hx = w.x[HIP];
    let hy = FLOOR - 21.0;
    let ny = hy - 15;
    opacity(0.88);
    line_w(hx, hy, hx, ny, "#ffffff", 1.3, 2.0, 1.5);
    ring_w(hx, ny - 6, 5.2, "#ffffff", 1.2, 2.2, 1.4);
    for s in 2 {
        let side = if s == 0 { 1.0 } else { -1.0 };
        let dx, dy = turn(0.0, 9.5, -pose_hip(side) * f);
        let sx, sy = turn(dx, dy, pose_knee(side) * f);
        let ax, ay = turn(0.0, 7.0, -pose_arm(side) * f);
        line_w(hx, hy, hx + dx, hy + dy, "#80f0ff", 1.2, 1.8, 1.4);
        line_w(hx + dx, hy + dy, hx + dx + sx, hy + dy + sy, "#80f0ff", 1.2, 1.8, 1.4);
        line_w(hx, ny, hx + ax, ny + ay, "#80f0ff", 1.1, 1.8, 1.4);
        ell(hx + dx + sx, hy + dy + sy, 1.4, 1.4, WHITE);
    }
    opacity(1.0);
}

fn draw_ragdoll(shock: f64) {
    let rim = "#3b0d19";
    // Far limbs (deeper berry-crimson clay)
    let f_shade = "#991b2e";
    let f_base = "#cc2940";
    let f_hi = "#ff7888";
    // Near limbs & torso (vibrant glossy Gang Beasts cherry-red clay)
    let n_shade = "#bd2035";
    let n_base = "#f23d52";
    let n_hi = "#ff9ea8";

    // Grounded contact shadows on the wrestling mat beneath feet & torso
    let hip_h = max(0.0, (FLOOR - 2.0) - w.y[HIP]);
    let body_sh_scale = clamp(1.15 - hip_h / 55.0, 0.35, 1.15);
    ell(w.x[HIP], FLOOR - 1.2, 11.5 * body_sh_scale, 2.8 * body_sh_scale, "rgba(18,28,50,0.22)");
    for fi in 2 {
        let idx = if fi == 0 { FOOT_L } else { FOOT_R };
        let fh = max(0.0, (FLOOR - 2.0) - w.y[idx]);
        let fs = clamp(1.0 - fh / 28.0, 0.2, 1.0);
        ell(w.x[idx], FLOOR - 1.3, 4.4 * fs, 1.4 * fs, "rgba(16,24,46,0.34)");
    }

    // Far leg & arm
    clay_capsule(w.x[HIP], w.y[HIP], w.x[KNEE_R], w.y[KNEE_R], 3.1, rim, f_shade, f_base, f_hi);
    clay_capsule(w.x[KNEE_R], w.y[KNEE_R], w.x[FOOT_R], w.y[FOOT_R], 2.8, rim, f_shade, f_base, f_hi);
    // Stubby wrestling boot on far foot
    ell(w.x[FOOT_R] + w.face * 1.1, w.y[FOOT_R] + 0.3, 3.6, 2.3, rim);
    ell(w.x[FOOT_R] + w.face * 1.1, w.y[FOOT_R] + 0.2, 2.9, 1.8, "#1c54b8");
    ell(w.x[FOOT_R] + w.face * 0.6, w.y[FOOT_R] - 0.3, 1.4, 0.7, "#7bb4ff");

    clay_capsule(w.x[NECK], w.y[NECK] + 1.2, w.x[ELBOW_R], w.y[ELBOW_R], 2.4, rim, f_shade, f_base, f_hi);
    clay_capsule(w.x[ELBOW_R], w.y[ELBOW_R], w.x[HAND_R], w.y[HAND_R], 2.2, rim, f_shade, f_base, f_hi);
    // Chunky clay mitten
    ell(w.x[HAND_R], w.y[HAND_R], 2.9, 2.8, rim);
    ell(w.x[HAND_R], w.y[HAND_R], 2.3, 2.2, f_base);

    // Plump gelatinous clay torso (wider squishy belly at hips, tapered rounded chest)
    let tx = w.x[NECK] - w.x[HIP];
    let ty = w.y[NECK] - w.y[HIP];
    let t_ang = atan2(tx, -ty);
    let mid_x = (w.x[NECK] + w.x[HIP]) * 0.5;
    let mid_y = (w.y[NECK] + w.y[HIP]) * 0.5;

    clay_capsule(w.x[NECK], w.y[NECK] + 1.0, w.x[HIP], w.y[HIP], 5.3, rim, n_shade, n_base, n_hi);
    // Extra squishy belly bulge & wrestling trunks + championship gold belt
    save();
    translate(mid_x, mid_y);
    rotate(t_ang);
    ell(0.0, 3.8, 6.9, 5.8, rim);
    ell(0.0, 3.8, 6.1, 5.1, n_shade);
    ell(-0.5, 3.1, 5.4, 4.4, n_base);
    // Glossy clay sheen across upper chest
    opacity(0.6);
    ell(-2.0, -2.5, 1.9, 3.6, n_hi);
    opacity(1.0);
    // Royal-blue Gang Beasts wrestling trunks & gold belt
    round_rect(-6.1, 4.0, 12.2, 5.2, 2.4, "#153d8a");
    round_rect(-5.6, 4.2, 11.2, 4.4, 2.0, "#2979f2");
    round_rect(-6.2, 2.8, 12.4, 2.4, 1.0, "#b87a0c");
    round_rect(-5.8, 3.0, 11.6, 1.8, 0.8, "#ffd447");
    ell(w.face * 1.4, 3.9, 2.1, 1.5, "#ffe98a");
    ell(w.face * 1.4, 3.9, 1.1, 0.8, "#e89c14");
    restore();

    // Near leg & boot
    clay_capsule(w.x[HIP], w.y[HIP], w.x[KNEE_L], w.y[KNEE_L], 3.2, rim, n_shade, n_base, n_hi);
    clay_capsule(w.x[KNEE_L], w.y[KNEE_L], w.x[FOOT_L], w.y[FOOT_L], 2.9, rim, n_shade, n_base, n_hi);
    ell(w.x[FOOT_L] + w.face * 1.2, w.y[FOOT_L] + 0.3, 3.8, 2.4, rim);
    ell(w.x[FOOT_L] + w.face * 1.2, w.y[FOOT_L] + 0.2, 3.1, 1.9, "#2979f2");
    ell(w.x[FOOT_L] + w.face * 0.6, w.y[FOOT_L] - 0.3, 1.5, 0.7, "#a6d0ff");

    // Near arm & glossy clay mitten
    clay_capsule(w.x[NECK], w.y[NECK] + 1.2, w.x[ELBOW_L], w.y[ELBOW_L], 2.5, rim, n_shade, n_base, n_hi);
    clay_capsule(w.x[ELBOW_L], w.y[ELBOW_L], w.x[HAND_L], w.y[HAND_L], 2.3, rim, n_shade, n_base, n_hi);
    ell(w.x[HAND_L], w.y[HAND_L], 3.1, 3.0, rim);
    ell(w.x[HAND_L], w.y[HAND_L], 2.5, 2.4, n_base);
    opacity(0.75);
    ell(w.x[HAND_L] - 0.8, w.y[HAND_L] - 0.8, 1.0, 0.8, n_hi);
    opacity(1.0);

    // Oversized chunky glossy clay gumdrop head
    let hx = w.x[HEAD];
    let hy = w.y[HEAD];
    let dx = hx - w.x[NECK];
    let dy = hy - w.y[NECK];
    let lean = atan2(dx, -dy);
    let head_speed = hypot(w.x[HEAD] - w.px[HEAD], w.y[HEAD] - w.py[HEAD]);
    let panicked = shock > 0.1 || head_speed > 0.65 || abs(lean) > 0.6;

    save();
    translate(hx, hy - 1.2);
    rotate(lean);
    // Gumdrop clay sphere with soft glossy highlight
    ell(0, 0, 7.2, 6.9, rim);
    ell(0, 0, 6.4, 6.1, n_shade);
    ell(-0.4, -0.5, 5.8, 5.4, n_base);
    // Top-left gelatinous sheen
    opacity(0.72);
    ell(-2.2, -3.1, 2.3, 1.3, "#ffb5be");
    ell(-2.8, -3.5, 1.0, 0.6, "#fff0f2");
    opacity(1.0);

    // Bright yellow wrestling headband + cute fluttering knot tails
    round_rect(-6.1, -3.7, 12.2, 2.1, 0.9, "#c4840a");
    round_rect(-5.9, -3.5, 11.8, 1.6, 0.7, "#ffd447");
    line_w(-w.face * 5.6, -2.6, -w.face * 8.6, -1.2 + sin(sim_time() * 14.0) * 1.1, "#ffd447", 1.4);

    // Expressive Gang Beasts face
    let eye_rx = if panicked { 1.65 } else { 1.45 };
    let eye_ry = if panicked { 2.05 } else { 1.75 };
    ell(w.face * 2.8, -0.3, eye_rx, eye_ry, WHITE);
    ell(-w.face * 0.6, -0.3, eye_rx, eye_ry, WHITE);
    // Pupils look slightly toward incoming ball if live
    let pup_off = if panicked { 0.1 } else { w.face * 0.45 };
    let pup_r = if panicked { 0.65 } else { 0.85 };
    ell(w.face * 2.8 + pup_off, -0.3, pup_r, pup_r * 1.2, "#191522");
    ell(-w.face * 0.6 + pup_off, -0.3, pup_r, pup_r * 1.2, "#191522");
    ell(w.face * 2.5, -0.9, 0.35, 0.35, WHITE);
    ell(-w.face * 0.9, -0.9, 0.35, 0.35, WHITE);

    // Rosy clay cheek blush
    opacity(0.42);
    ell(w.face * 4.2, 1.6, 1.2, 0.7, "#ff8ca0");
    ell(-w.face * 2.0, 1.6, 1.2, 0.7, "#ff8ca0");
    opacity(1.0);

    // Mouth: hilarious panicked 'O' when bonked or stumbling, cheeky smile when steady
    if panicked {
        ell(w.face * 1.1, 2.5, 1.45, 1.7, "#2e0b16");
        ell(w.face * 1.1, 3.2, 0.8, 0.55, "#ff6b81");
    } else {
        arc_stroke(w.face * 1.1, 1.6, 1.6, 0.25, PI - 0.25, "#3b0d19", 0.85);
    }
    restore();
}

fn draw_ball_and_impact(shock: f64) {
    if w.ball.live {
        let b = w.ball;
        // Grounded floor shadow directly under ball
        let bh = max(0.0, (FLOOR - 2.0) - b.y);
        let bs = clamp(1.0 - bh / 60.0, 0.25, 1.0);
        ell(b.x, FLOOR - 1.3, 5.2 * bs, 1.5 * bs, "rgba(18,26,48,0.32)");

        // Subtle motion smear behind flying dodgeball
        let spd = hypot(b.vx, b.vy);
        if spd > 40.0 {
            opacity(0.32);
            line_w(b.x, b.y, b.x - b.vx * 0.045, b.y - b.vy * 0.045, "#ffd447", 5.5);
            opacity(1.0);
        }

        // Glossy textured Gang Beasts heavy rubber dodgeball
        save();
        translate(b.x, b.y);
        rotate(w.ball_spin);
        ell(0, 0, 4.9, 4.9, "#361808");
        ell(0, 0, 4.2, 4.2, "#ff7b1c");
        ell(-0.3, -0.4, 3.6, 3.5, "#ffaa24");
        // Spinning wrestling dodgeball stripe
        line_w(-3.7, 0.0, 3.7, 0.0, "#e64129", 1.3);
        ell(0, 0, 1.1, 1.1, "#ffe896");
        restore();
        // Fixed top-left studio specular highlight
        opacity(0.8);
        ell(b.x - 1.4, b.y - 1.5, 1.4, 0.9, "#fff6d6");
        opacity(1.0);
    }

    // Comic impact starburst when the ball slams into the brawler
    if shock > 0.0 {
        let expand = (1.0 - shock) * 9.0;
        additive(true);
        opacity(shock * 0.85);
        radial_glow(w.hit_x, w.hit_y, 7.0 + expand, "rgba(255,235,120,0.85)", "rgba(255,120,40,0.0)");
        for k in 8 {
            let a = (k as f64) * PI / 4.0 + 0.2;
            let r0 = 2.5 + expand * 0.5;
            let r1 = 6.5 + expand * 1.1;
            line_w(w.hit_x + cos(a) * r0, w.hit_y + sin(a) * r0, w.hit_x + cos(a) * r1, w.hit_y + sin(a) * r1, "#fff3a8", 1.2);
        }
        additive(false);
        opacity(1.0);
    }
}

export "active-ragdoll" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let strength = number_control("muscle", 0.6);
    let show = toggle("pose");
    let steps, reset = advance(time, dt, LOOP);
    if reset { restart(); }
    for i in steps {
        step(tick(replay()), strength);
    }

    let since_hit = sim_time() - w.hit_t;
    let shock = if since_hit >= 0.0 && since_hit < 0.45 { 1.0 - since_hit / 0.45 } else { 0.0 };

    draw_arena(time, shock);
    draw_ragdoll(shock);
    if show { draw_pose_ghost(); }
    draw_ball_and_impact(shock);

    // Clean readable HUD pill showing muscle tension
    round_rect(3.5, 3.0, 56.0, 9.5, 3.0, "rgba(14,18,34,0.78)");
    label("MUSCLE", 6.5, 5.5, "#b6c8eb", 4.0, 0.0);
    let mood = if strength < 0.15 { "LIMP" } else if strength < 0.55 { "WOBBLY" } else if strength < 0.88 { "BOUNCY" } else { "STIFF" };
    let mcol = if strength < 0.15 { "#ff6b7a" } else if strength < 0.55 { "#ffd447" } else if strength < 0.88 { "#4ef0a8" } else { "#6ec3ff" };
    label(mood, 56.5, 5.5, mcol, 4.0, 2.0);
}
