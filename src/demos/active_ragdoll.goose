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

// ---- drawing ----

// The physics is flat: x across and y down. The picture stands it up in a ring and gives it thickness.
fn high(y: f64) -> f64 { 100 - y }

let CROWD = ["#ffd23c", "#4fd68a", "#5aa8ff", "#ff8fc0", "#b58cff", "#ff9a4a"];

fn fan(x: f64, y: f64, z: f64, i: i64, t: f64, shock: f64) {
    let c = CROWD[(i * 5 + i / 7) % 6];
    let up = z + abs(sin(t * 3.4 + i * 1.7)) * (1.4 + 6 * shock);
    shape3(BALL, x, y, up, 11, 9, 15, c);
    let look = clamp((w.x[HIP] - x) / 60, -1.0, 1.0);
    for s in 2 {
        let side = s * 2 - 1.0;
        shape3(ROCK, x + side * 1.7 + look, y + 4.2, up + 3, 2, 1.2, 2.6, "#221836");
        if (i + s) % 3 != 0 { rod3(x + side * 5, y, up, x + side * 7.5, y + 1, up + 6 + 2 * sin(t * 7 + i), 1.4, c); }
    }
}

fn arena(t: f64, shock: f64) {
    scene3(t, 0, 0.14, 1, "#2b2a7a", "#ff86b4", 80, 0, 50, 420);
    for r in 3 {
        shape3(BLOCK, 80, -66 - r * 17, 6 + r * 11, 330, 17, 12 + r * 22, if r % 2 == 0 { "#5b459e" } else { "#6a50b0" });
        for i in 13 { fan(-4 + i * 14.0 + (r % 2) * 7, -64 - r * 17, 24 + r * 22, i + r * 13, t, shock); }
    }
    // Lamps on a truss.
    rod3(-40, -40, 92, 200, -40, 92, 1.2, "#8d9ad0", METAL);
    for i in 5 {
        shape3(DRUM, 16 + i * 32, -39, 88, 9, 9, 7, "#3a3f70", METAL, 0, 0.5);
        shape3(DRUM, 16 + i * 32, -37, 84.6, 7, 7, 1, "#fff6c8", NEON, 0, 0.5);
    }
    // The ring: a mat on a skirted platform, with posts and ropes behind.
    shape3(BLOCK, 80, 0, 5.4, 190, 60, 10.8, "#4a7cff");
    for i in 19 { if i % 2 == 0 { shape3(BLOCK, -10 + i * 10, 30.3, 5, 10, 0.8, 10, "#ffffff"); } }
    shape3(BLOCK, 80, 0, 11, 192, 62, 2, "#e8f4ff", GRAIN);
    shape3(DRUM, 80, 0, 11.6, 50, 50, 1, "#ffd76a");
    shape3(DRUM, 80, 0, 11.7, 43, 43, 1, "#bfe2ff");
    let ropes = ["#ff4a5f", "#ffffff", "#3f8cff"];
    for k in 3 {
        let z = 30 + k * 12.0;
        for j in 8 {
            // The ropes shake when a ball lands.
            let a = 1.4 * shock * sin(t * 40 + k + j) * sin(j * PI / 8);
            let b = 1.4 * shock * sin(t * 40 + k + j + 1) * sin((j + 1) * PI / 8);
            rod3(2 + j * 19.5, -27, z + a, 2 + (j + 1) * 19.5, -27, z + b, 0.8, ropes[k]);
        }
    }
    for s in 2 {
        let x = 1 + s * 158.0;
        shape3(DRUM, x, -28, 36, 4, 4, 52, "#ffcf5c", METAL);
        for k in 3 { shape3(ROUND, x, -26, 30 + k * 12, 9, 6, 9, if s == 0 { "#ff4a5f" } else { "#3f8cff" }); }
        shape3(BALL, x, -28, 63, 6, 6, 6, "#ffcf5c", METAL);
    }
}

// The dashed figure from the lesson: where the muscles ask the body to be.
fn pose_rod(ax: f64, ay: f64, bx: f64, by: f64, y: f64, c: const u8[:]) {
    for k in 3 {
        let u = k / 3.0 + 0.04;
        let v = u + 0.22;
        rod3(mix_value(ax, bx, u), y, high(mix_value(ay, by, u)), mix_value(ax, bx, v), y, high(mix_value(ay, by, v)), 0.7, c, NEON);
    }
}
fn pose_ghost() {
    let f = w.face;
    let hx = w.x[HIP];
    let hy = FLOOR - 21.0;
    let ny = hy - 15;
    pose_rod(hx, hy, hx, ny, 12, "#ffffff");
    for k in 12 { shape3(ROCK, hx + 6 * cos(k * PI / 6), 12, high(ny - 7) + 6 * sin(k * PI / 6), 1.5, 1.5, 1.5, "#ffffff", NEON); }
    for s in 2 {
        let side = 1.0 - 2 * s;
        let dx, dy = turn(0.0, 9.5, -pose_hip(side) * f);
        let sx, sy = turn(dx, dy, pose_knee(side) * f);
        let ax, ay = turn(0.0, 13.0, -pose_arm(side) * f);
        pose_rod(hx, hy, hx + dx, hy + dy, 12, "#ffffff");
        pose_rod(hx + dx, hy + dy, hx + dx + sx, hy + dy + sy, 12, "#ffffff");
        pose_rod(hx, ny, hx + ax, ny + ay, 12, "#ffffff");
    }
}

// A limb is two rods with a ball at each joint, so it bends without a gap.
fn limb(a: i64, b: i64, c: i64, ya: f64, y: f64, r: f64, colour: const u8[:]) {
    rod3(w.x[a], ya, high(w.y[a]), w.x[b], y, high(w.y[b]), r, colour);
    rod3(w.x[b], y, high(w.y[b]), w.x[c], y, high(w.y[c]), r, colour);
    shape3(BALL, w.x[a], ya, high(w.y[a]), r * 2.2, r * 2.2, r * 2.2, colour);
    shape3(BALL, w.x[b], y, high(w.y[b]), r * 2.1, r * 2.1, r * 2.1, colour);
}

fn fighter(shock: f64) {
    let red = "#ff4560";
    let f = w.face;
    for s in 2 {
        let side = 1.0 - 2 * s;
        limb(HIP, KNEE_L + s * 2, FOOT_L + s * 2, side * 2.6, side * 3.4, 2.9, red);
        limb(NECK, ELBOW_L + s * 2, HAND_L + s * 2, side * 4.6, side * 7.2, 2.3, red);
        shape3(BALL, w.x[HAND_L + s * 2], side * 7.4, high(w.y[HAND_L + s * 2]), 6.6, 6, 6.6, "#ffd23c");
        // Boots point along the shin.
        let knee = KNEE_L + s * 2;
        let foot = FOOT_L + s * 2;
        push3(w.x[foot], side * 3.4, high(w.y[foot]), 0, 0, -atan2(w.x[foot] - w.x[knee], w.y[foot] - w.y[knee]));
        shape3(ROUND, f * 1.4, 0, 0.6, 8.6, 5.6, 4.6, "#3f7ff0");
        shape3(ROUND, f * 1.4, 0, -1.4, 9, 6, 1.4, "#ffffff");
        pop3();
    }
    // Torso, trunks and a champion's belt, lined up with the spine.
    let dx = w.x[NECK] - w.x[HIP];
    let dz = w.y[HIP] - w.y[NECK];
    push3((w.x[NECK] + w.x[HIP]) / 2, 0, high((w.y[NECK] + w.y[HIP]) / 2), 0, 0, atan2(dx, dz));
    shape3(BALL, 0, 0, 1.4, 12.6, 13, 19, red);
    shape3(BALL, 0, 0, -4.4, 13.6, 13.6, 12.4, "#3f7ff0");
    shape3(DRUM, 0, 0, -2.4, 14, 14, 2.6, "#ffffff");
    shape3(DRUM, f * 5, 5, -2.4, 5.4, 5.4, 2, "#ffcf3c", METAL, -f * 0.8, PI / 2);
    pop3();

    // The head: eyes go wide when it is hit or losing its balance.
    let lean = atan2(w.x[HEAD] - w.x[NECK], w.y[NECK] - w.y[HEAD]);
    let speed = hypot(w.x[HEAD] - w.px[HEAD], w.y[HEAD] - w.py[HEAD]);
    let panicked = shock > 0.1 || speed > 0.65 || abs(lean) > 0.6;
    push3(w.x[HEAD], 0, high(w.y[HEAD]) + 1.6, 0, 0, lean);
    push3(0, 0, 0, -f * 0.5);
    shape3(BALL, 0, 0, 0, 15.6, 14.4, 14.6, red);
    shape3(DRUM, 0, 0, 3.4, 14.8, 13.8, 2.2, "#ffd23c");
    for s in 2 {
        let side = s * 2 - 1.0;
        let big = if panicked { 1.35 } else { 1.0 };
        shape3(BALL, side * 2.7, 6, -0.2, 3.8 * big, 2.6, 4.4 * big, "#ffffff");
        shape3(BALL, side * 2.7 + (if panicked { 0.0 } else { 0.4 }), 7.1, -0.2, 1.6, 1.2, 2.1, "#1c1430");
        rod3(side * 1.6, -6.6, 3.4, side * 3, -11, 1.6 + 1.6 * sin(sim_time() * 12 + s), 0.8, "#ffd23c");
    }
    if panicked { shape3(BALL, 0, 6.4, -4, 3, 1.8, 3.4, "#4a0f24"); }
    else { shape3(ROUND, 0, 6.4, -3.8, 4.4, 1.4, 1.1, "#4a0f24"); }
    pop3();
    pop3();
}

fn heavy_ball(shock: f64) {
    if w.ball.live {
        let b = w.ball;
        push3(b.x, 0, high(b.y), 0, 0, w.ball_spin);
        shape3(BALL, 0, 0, 0, 10, 10, 10, "#ff9a2f");
        for k in 3 { shape3(DRUM, 0, 0, 0, 10.3, 10.3, 0.7, "#5a2a1c", 0, k * PI / 3, PI / 2, 0); }
        pop3();
        // Streaks behind it.
        for k in 5 {
            let u = (k + 1) * 0.022;
            shape3(ROCK, b.x - b.vx * u, (k % 3 - 1) * 3, high(b.y - b.vy * u) + (k % 2) * 3 - 1.5, 2.2 - k * 0.35, 1, 1.6 - k * 0.25, "#ffe27a", NEON);
        }
    }
    if shock > 0 {
        for k in 14 {
            let a = k * 0.449;
            let r = 3 + 17 * (1 - shock);
            let d = 3 * shock;
            shape3(GEM, w.hit_x + r * cos(a), 9, high(w.hit_y) + r * sin(a), d, d, d * 1.5, if k % 2 == 0 { "#fff1a0" } else { "#ff9a2f" }, NEON, 0, 0, PI / 2 - a);
        }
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

    arena(sim_time(), shock);
    fighter(shock);
    if show { pose_ghost(); }
    heavy_ball(shock);
    finish3();

    round_rect(4, 4, 62, 10, 3, "rgba(30,22,84,0.90)");
    label("MUSCLE", 8, 6.8, "#c9d4ff", 4.4);
    let mood = if strength < 0.15 { "LIMP" } else if strength < 0.55 { "WOBBLY" } else if strength < 0.88 { "BOUNCY" } else { "STIFF" };
    let mcol = if strength < 0.15 { "#ff8b9c" } else if strength < 0.55 { "#ffd447" } else if strength < 0.88 { "#5dffb0" } else { "#8fd0ff" };
    label(mood, 62, 6.8, mcol, 4.4, 2.0);
}
