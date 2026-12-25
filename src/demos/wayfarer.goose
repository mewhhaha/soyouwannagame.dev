import stage;
import std;
import math;

// The traveller and the cameras shared by the lessons about showing rules without words.
// Local +X is forward, +Y is the traveller's right hand and Z is up. Feet stand on Z = 0.

// ---- cameras ----

// The sun in these scenes shines from the far left. Turn the whole world half way round and look
// at it from the other side, and the sun is behind the camera and lights the faces.
fn front3(t: f64, yaw: f64, look: f64, zoom: f64, sky: const u8[:], horizon: const u8[:], x: f64, y: f64, z: f64, distance: f64 = 400) {
    scene3(t, PI + yaw, look, zoom, sky, horizon, 160 - x, 100 - y, z, distance);
    push3(160, 100, 0, PI);
}
fn finish_front3() { pop3(); finish3(); }
fn front_at(axis: f64, x: f64, y: f64, z: f64) -> f64 { return screen3(axis, 160 - x, 100 - y, z); }
fn front_light(x: f64, y: f64, z: f64, reach: f64) { light3(160 - x, 100 - y, z, reach); }
fn front_torch(x: f64, y: f64, z: f64, reach: f64, colour: const u8[:], core: f64 = 1.0) {
    torch3(160 - x, 100 - y, z, 0, 2 * PI, reach, colour, core);
}

// Look out of someone's eyes. heading turns in the ground plane, pitch looks down.
fn eyes3(t: f64, x: f64, y: f64, z: f64, heading: f64, pitch: f64, sky: const u8[:], horizon: const u8[:]) {
    let d = 40.0;
    scene3(t, -heading - PI / 2, pitch, 2.4, sky, horizon,
           x + d * cos(heading) * cos(pitch), y + d * sin(heading) * cos(pitch), z - d * sin(pitch), d);
}

// ---- small helpers ----

fn smoothly(a: f64, b: f64, v: f64) -> f64 {
    let u = clamp((v - a) / (b - a), 0.0, 1.0);
    return u * u * (3 - 2 * u);
}
// Ease a value toward a target. rate is how much of the gap closes in a second, roughly.
fn settle(value: f64, target: f64, rate: f64, dt: f64) -> f64 { return value + (target - value) * (1 - exp(-rate * dt)); }
// The shortest turn from one angle to another.
fn turn_to(from: f64, to: f64) -> f64 { return atan2(sin(to - from), cos(to - from)); }

// Two bones between a and b. The joint in the middle sticks out along (u, v, w).
fn limb3(ax: f64, ay: f64, az: f64, bx: f64, by: f64, bz: f64, bone: f64, u: f64, v: f64, w: f64, r: f64, upper: const u8[:], lower: const u8[:]) {
    let d = sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay) + (bz - az) * (bz - az));
    let out = sqrt(max(0.0, bone * bone - d * d / 4));
    let x = (ax + bx) / 2 + u * out;
    let y = (ay + by) / 2 + v * out;
    let z = (az + bz) / 2 + w * out;
    rod3(ax, ay, az, x, y, z, r, upper);
    shape3(BALL, x, y, z, r * 2, r * 2, r * 2, upper);
    rod3(x, y, z, bx, by, bz, r * 0.88, lower);
}

// ---- the traveller ----

// Everything that can change about how the body is held. The lessons only write to this.
struct Pose {
    phase: f64 = 0,          // one whole step cycle is 1. Drive it with distance / STEP_LEN.
    stride: f64 = 0,         // 0 stands still, 1 walks
    limp: f64 = 0,           // how much the right leg is spared
    lean: f64 = 0,           // the chest tips forward
    side: f64 = 0,           // and to the right
    sink: f64 = 0,           // the hips drop
    look: f64 = 0, nod: f64 = 0,      // the head, turned and tipped down
    eyes: f64 = 0,                    // the pupils, further than the head
    air: f64 = 0,                     // legs tucked for a jump
    left: f64 = 0, lx: f64 = 0, ly: f64 = 0, lz: f64 = 0,     // 1 puts the left hand at a point
    right: f64 = 0, rx: f64 = 0, ry: f64 = 0, rz: f64 = 0,
    blink: f64 = 0,
}
let STEP_LEN = 11.6;       // ground covered by one step cycle at size 1

// Where a foot is in its cycle. On the ground it moves back exactly as fast as the body moves
// forward, so it never slides. A spared leg stays on the ground for a shorter time.
fn foot_at(phase: f64, stance: f64) -> f64, f64 {
    let u = phase - floor(phase);
    let half = STEP_LEN * stance / 2;
    if u < stance { return half - STEP_LEN * u, 0.0; }
    let s = (u - stance) / (1 - stance);
    return -half + 2 * half * s * s * (3 - 2 * s), sin(PI * s);
}

fn traveller3(p: Pose, coat: const u8[:], scarf: const u8[:], hair: const u8[:]) {
    let skin = "#f2b58c";
    let trousers = "#3a3558";
    let boot = "#6b3f2e";
    let good = 0.55 + 0.13 * p.limp;
    let bad = 0.55 - 0.23 * p.limp;
    // The body drops onto the good leg in a limp, and bobs twice a cycle in a healthy walk.
    let cycle = p.phase * 2 * PI;
    let bob = p.stride * (0.32 * cos(cycle * 2 - 1.0) * (1 - p.limp) - p.limp * 0.95 * max(0.0, sin(cycle - 0.2)));
    let hip = 6.1 + bob - p.sink + p.air * 0.6;
    for i in 2 {
        let s = i * 2 - 1.0;
        let x, lift = foot_at(p.phase + i * 0.5, if i == 1 { bad } else { good });
        let reach = mix_value(x * p.stride, if i == 0 { 2.4 } else { -1.8 }, p.air);
        let rise = mix_value(lift * p.stride * (if i == 1 { 1.9 - 1.3 * p.limp } else { 1.9 }), if i == 0 { 2.6 } else { 1.2 }, p.air);
        limb3(0, s * 1.25, hip, reach, s * 1.35, 1.2 + rise, 2.72, 0.94, 0, 0.34, 1.0, trousers, trousers);
        push3(reach, s * 1.35, rise, 0, 0, if p.air > 0.5 { 0.35 } else { -0.25 * lift * p.stride });
        shape3(ROUND, 0.55, 0, 0.8, 3.5, 2, 1.7, boot);
        shape3(ROUND, -0.3, 0, 2, 2.1, 2.1, 1.7, boot);
        shape3(BLOCK, 0.6, 0, 0.14, 3.5, 2, 0.4, "#33222c");
        pop3();
    }
    push3(0, 0, hip, 0, p.side, p.lean);
    // Coat, belt and pack.
    shape3(ROUND, 0, 0, 0.4, 4, 4.9, 2.6, coat);
    shape3(ROUND, 0, 0, 3, 3.7, 4.6, 5.6, coat);
    shape3(ROUND, 0, 0, 1.2, 4.1, 5, 0.8, "#5a3428");
    shape3(BLOCK, 2, 0, 1.2, 0.4, 1.2, 1, "#ffcf5a", METAL);
    shape3(ROUND, -2.9, 0, 3.4, 2.8, 4, 4.6, "#a8683e");
    shape3(ROUND, -4.2, 0, 2.6, 0.8, 2.8, 2.2, "#c98850");
    shape3(DRUM, -2.9, 0, 6.3, 1.9, 1.9, 5, "#e8d6a8", 0, 0, PI / 2);
    // Arms. They swing against the legs unless a hand has been given a place to be.
    for i in 2 {
        let s = i * 2 - 1.0;
        let swing = sin(cycle + i * PI) * p.stride * (1 - 0.6 * p.limp);
        let held = if i == 0 { p.left } else { p.right };
        let hx = mix_value(swing * 3.4 + 0.5 - p.air * 1.5, if i == 0 { p.lx } else { p.rx }, held);
        let hy = mix_value(s * (3.1 + p.air * 2), if i == 0 { p.ly } else { p.ry }, held);
        let hz = mix_value(0.2 + abs(swing) * 0.8 + p.air * 5, if i == 0 { p.lz } else { p.rz }, held);
        shape3(BALL, 0, s * 2.4, 4.9, 2.3, 2, 2.3, coat);
        limb3(0, s * 2.6, 4.8, hx, hy, hz, 2.75, -0.55, s * 0.55, -0.6, 0.86, coat, coat);
        shape3(BALL, hx, hy, hz, 1.9, 1.9, 1.9, "#6b3f2e");
    }
    // The scarf, with a tail that trails behind.
    shape3(DRUM, 0.1, 0, 6.1, 3.9, 4.1, 1.4, scarf);
    let wave = sin(cycle * 2 + 1);
    rod3(-1.4, -1.2, 6.2, -4.8 - p.stride, -1.8 + 0.5 * wave, 5.6 + p.stride * 0.8, 0.6, scarf);
    rod3(-4.8 - p.stride, -1.8 + 0.5 * wave, 5.6 + p.stride * 0.8, -7 - 1.6 * p.stride, -1.6 - 0.8 * wave, 4 + 1.8 * p.stride + 0.5 * wave, 0.5, scarf);
    // The head keeps itself level-ish while the chest tips.
    push3(0.3, 0, 8.7, p.look, -p.side * 0.7, p.nod - p.lean * 0.5);
    shape3(BALL, 0, 0, 0, 5.4, 5.4, 5.4, skin);
    shape3(BALL, -0.7, 0, 0.6, 5.7, 5.9, 5.4, hair);
    shape3(BALL, 1.3, -1.3, 2.1, 3.4, 3.2, 1.9, hair, 0, 0.4, 0, 0.3);
    shape3(BALL, 1.2, 1.4, 2.2, 3, 2.8, 1.7, hair, 0, -0.5, 0, 0.3);
    shape3(CONE, -2.6, 0, 1.6, 2, 2.4, 3, hair, 0, 0, 0, -1.9);
    shape3(BALL, 2.75, 0, -0.55, 0.9, 0.9, 0.8, skin);
    for i in 2 {
        let s = i * 2 - 1.0;
        shape3(BALL, 0, s * 2.7, -0.2, 1.1, 0.7, 1.4, skin);
        let open = 1 - p.blink;
        let turn = s * 0.42;
        shape3(BALL, 2.42 * cos(turn), 2.75 * sin(turn), 0.1, 0.8, 1.35, 1.75 * open + 0.1, "#ffffff");
        let gaze = turn * 0.86 + p.eyes * 0.17;
        shape3(BALL, 2.76 * cos(gaze), 2.86 * sin(gaze), 0.05, 0.42, 0.72, 1.12 * open + 0.05, "#1d2340");
        rod3(2.5, s * 0.6, 1.35 - p.limp * 0.1, 2.3, s * 1.75, 1.4 - p.limp * 0.4, 0.17, hair);
    }
    pop3();
    pop3();
}
