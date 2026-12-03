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
            }
        }
    }
    if b.x < -20 || b.x > 180 { b.live = false; }
    w.ball = b;
}

// ---- drawing ----

fn limb(a: i64, b: i64, wid: f64, fill: const u8[:], edge: const u8[:]) {
    let dx = w.x[b] - w.x[a];
    let dy = w.y[b] - w.y[a];
    let d = max(hypot(dx, dy), 0.0001);
    let nx = -dy / d * wid;
    let ny = dx / d * wid;
    let e = wid + 0.8;
    let ex = -dy / d * e;
    let ey = dx / d * e;
    quad(w.x[a] + ex, w.y[a] + ey, w.x[b] + ex, w.y[b] + ey, w.x[b] - ex, w.y[b] - ey, w.x[a] - ex, w.y[a] - ey, edge);
    ell(w.x[a], w.y[a], e, e, edge);
    ell(w.x[b], w.y[b], e, e, edge);
    quad(w.x[a] + nx, w.y[a] + ny, w.x[b] + nx, w.y[b] + ny, w.x[b] - nx, w.y[b] - ny, w.x[a] - nx, w.y[a] - ny, fill);
    ell(w.x[a], w.y[a], wid, wid, fill);
    ell(w.x[b], w.y[b], wid, wid, fill);
}

fn draw_arena() {
    rect(0, 0, 160, 100, "#2d3358");
    rect(0, 40, 160, 60, "#363d68");
    // Banners on the back wall.
    for i in 5 {
        rect(14 + i * 32.0, 10, 14, 22, if i % 2 == 0 { "#4a5290" } else { "#5a4a90" });
    }
    rect(0, FLOOR, 160, 12, "#8d93b8");
    rect(0, FLOOR, 160, 1.5, "#d6daf0");
    for i in 16 { rect(i * 10.0, FLOOR + 5, 5, 7, "#7a80a6"); }
}

fn draw_pose_ghost() {
    // Where the muscles are asking the body to be, standing over the hips.
    let f = w.face;
    let hx = w.x[HIP];
    let hy = FLOOR - 21.0;
    let ny = hy - 15;
    opacity(0.85);
    line(hx, hy, hx, ny, WHITE);
    ring(hx, ny - 6, 5, WHITE);
    for s in 2 {
        let side = if s == 0 { 1.0 } else { -1.0 };
        let dx, dy = turn(0.0, 9.5, -pose_hip(side) * f);
        let sx, sy = turn(dx, dy, pose_knee(side) * f);
        let ax, ay = turn(0.0, 7.0, -pose_arm(side) * f);
        line(hx, hy, hx + dx, hy + dy, WHITE);
        line(hx + dx, hy + dy, hx + dx + sx, hy + dy + sy, WHITE);
        line(hx, ny, hx + ax, ny + ay, WHITE);
        ell(hx + dx + sx, hy + dy + sy, 1, 1, WHITE);
    }
    opacity(1);
}

fn draw_ragdoll() {
    // The far limbs are a shade darker.
    limb(HIP, KNEE_R, 2.7, "#3a8bb5", "#1b2f55");
    limb(KNEE_R, FOOT_R, 2.4, "#3a8bb5", "#1b2f55");
    limb(NECK, ELBOW_R, 2.0, "#3a8bb5", "#1b2f55");
    limb(ELBOW_R, HAND_R, 1.8, "#3a8bb5", "#1b2f55");
    limb(NECK, HIP, 4.4, "#58bce8", "#1b2f55");
    limb(HIP, KNEE_L, 2.9, "#58bce8", "#1b2f55");
    limb(KNEE_L, FOOT_L, 2.5, "#58bce8", "#1b2f55");
    limb(NECK, ELBOW_L, 2.1, "#58bce8", "#1b2f55");
    limb(ELBOW_L, HAND_L, 1.9, "#58bce8", "#1b2f55");
    // The head, with a face that looks the way the pose walks.
    let hx = w.x[HEAD];
    let hy = w.y[HEAD];
    let dx = hx - w.x[NECK];
    let dy = hy - w.y[NECK];
    let lean = atan2(dx, -dy);
    ell(hx, hy - 0.5, 6.4, 6.4, "#1b2f55");
    ell(hx, hy - 0.5, 5.6, 5.6, "#58bce8");
    save();
    translate(hx, hy - 0.5);
    rotate(lean);
    ell(w.face * 2.6, -1.0, 1.4, 1.9, WHITE);
    ell(w.face * 3.0, -1.0, 0.8, 1.2, INK);
    ell(-w.face * 0.6, -1.0, 1.4, 1.9, WHITE);
    ell(-w.face * 0.2, -1.0, 0.8, 1.2, INK);
    restore();
}

export "active-ragdoll" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let strength = number_control("muscle", 0.6);
    let show = toggle("pose");
    let steps, reset = advance(time, dt, LOOP);
    if reset { restart(); }
    for i in steps {
        step(tick(replay()), strength);
    }
    draw_arena();
    draw_ragdoll();
    if show { draw_pose_ghost(); }
    if w.ball.live {
        ell(w.ball.x, w.ball.y, 4.4, 4.4, "#1b2f55");
        ell(w.ball.x, w.ball.y, 3.6, 3.6, "#ff6a5a");
        ell(w.ball.x - 1, w.ball.y - 1, 1.2, 1.2, "#ffd0c8");
    }
}
