namespace independent_upper_body_lesson;
import stage;
import std;
import math;

var body = CourierTurn {};

// How big the courier is on the roof.
let SIZE = 2.1;
let LANE = 60.0;

// The boots and legs follow the hips. Each boot stays where it was put down until its next step.
fn legs(x: f64, y: f64) {
    for i in 2 {
        let foot = body.feet[i];
        let s = i * 2 - 1.0;
        let up = if body.swing == i { body.lift * 3.2 } else { 0.0 };
        let fx = foot.x * SIZE + 2.4 * cos(foot.yaw);
        let fy = foot.y * SIZE + 2.4 * sin(foot.yaw);
        let hx = x - s * 2.6 * sin(body.hips);
        let hy = y + s * 2.6 * cos(body.hips);
        // A knee in the middle, pushed forward.
        let kx = (fx + hx) / 2 + 1.4 * cos(body.hips);
        let ky = (fy + hy) / 2 + 1.4 * sin(body.hips);
        rod3(hx, hy, 9.6, kx, ky, 5.6 + up, 1.9, "#38456e");
        rod3(kx, ky, 5.6 + up, fx, fy, 2 + up, 1.7, "#38456e");
        shape3(BALL, kx, ky, 5.6 + up, 4, 4, 4, "#4c5c90");
        shape3(ROUND, fx + 1.2 * cos(foot.yaw), fy + 1.2 * sin(foot.yaw), 1.6 + up, 8.4, 4.4, 3.2, "#ff9d3c", 0, foot.yaw);
    }
    push3(x, y, 10.4, body.hips);
    shape3(ROUND, 0, 0, 0, 7, 9, 4.4, "#38456e");
    shape3(BLOCK, 3.6, 0, 0.6, 0.8, 2.6, 2, "#ffd35c", METAL);
    pop3();
}

// Everything above the belt follows the aim.
fn torso(x: f64, y: f64, facing: f64, t: f64) {
    push3(x, y, 12.4 + 0.25 * sin(t * 6), facing);
    shape3(ROUND, 0, 0, 3.4, 8, 11.4, 8.4, "#ff9d3c");
    shape3(ROUND, -4.4, 0, 3.8, 4, 8, 7.4, "#8b4a2a");
    for i in 2 { shape3(BALL, 0, i * 12 - 6.0, 5, 5.4, 4.6, 5.4, "#ffb964"); }
    // Both hands hold the lamp out in front.
    rod3(0, 6, 4.8, 7, 2.6, 4, 1.7, "#ffb964");
    rod3(0, -6, 4.8, 7, -1.4, 4, 1.7, "#ffb964");
    rod3(5, 0.6, 4, 12, 0.6, 4.4, 1.5, "#2a3352", METAL);
    shape3(DRUM, 13, 0.6, 4.4, 5, 5, 2.6, "#ffd35c", METAL, 0, 0, PI / 2);
    shape3(BALL, 14.4, 0.6, 4.4, 3.6, 4.4, 4.4, "#fffbd0", NEON);
    shape3(BALL, 0.6, 0, 12, 11, 11.4, 10.6, "#5b3a2c");
    shape3(ROUND, 3, 0, 11.6, 6.4, 9.4, 6.6, "#ffd9b0");
    for i in 2 { shape3(BALL, 6.4, i * 3.6 - 1.8, 12, 1, 1.4, 2.2, "#2a1c2c"); }
    shape3(ROUND, 1, 0, 16.2, 10, 11, 2.6, "#e2524a");
    shape3(ROUND, 6.4, 0, 15.4, 5, 8.6, 1, "#e2524a");
    pop3();
}

// A flat arrow on the ground.
fn arrow(x: f64, y: f64, a: f64, near: f64, far: f64, c: const u8[:]) {
    rod3(x + near * cos(a), y + near * sin(a), 0.5, x + far * cos(a), y + far * sin(a), 0.5, 0.7, c, NEON);
    for s in 2 {
        let b = a + (s * 2 - 1) * 2.5;
        let ex = x + far * cos(a);
        let ey = y + far * sin(a);
        rod3(ex, ey, 0.5, ex + 4.4 * cos(b), ey + 4.4 * sin(b), 0.5, 0.7, c, NEON);
    }
}

fn rooftop(t: f64) {
    for r in 6 {
        for c in 9 { shape3(BLOCK, 4 + c * 19.0, 2 + r * 19.0, -1.5, 18.6, 18.6, 3, if (r + c) % 2 == 0 { "#6a7396" } else { "#747da2" }, GRAIN); }
    }
    // The running lane.
    shape3(BLOCK, 80, LANE + 5, 0.2, 116, 17, 0.4, "#b9583f", GRAIN);
    for i in 2 { shape3(BLOCK, 80, LANE - 3 + i * 16, 0.6, 116, 0.8, 0.3, "#fff0d8"); }
    for i in 13 { shape3(BLOCK, 26 + i * 9.0, LANE + 5, 0.6, 4, 0.8, 0.3, "#fff0d8"); }
    // Along the back: a parapet, air conditioners, a water tank and strings of lamps.
    shape3(BLOCK, 80, -8, 4, 190, 5, 14, "#8d5f52", GRAIN);
    shape3(BLOCK, 80, -8, 11.4, 190, 6.6, 1.4, "#c99a80", GRAIN);
    for i in 2 {
        push3(24 + i * 26.0, 3, 0);
        shape3(ROUND, 0, 0, 5, 19, 12, 10, "#a9b4c8", METAL);
        for k in 2 {
            shape3(DRUM, k * 9 - 4.5, 0, 10.2, 7.6, 7.6, 0.8, "#38415c");
            for b in 3 { shape3(BLOCK, k * 9 - 4.5, 0, 10.8, 6.6, 1, 0.3, "#d8e2f0", 0, t * 7 + b * PI / 3); }
        }
        pop3();
    }
    shape3(DRUM, 137, 4, 12, 21, 21, 17, "#9a6440", GRAIN);
    shape3(CONE, 137, 4, 25, 25, 25, 9, "#5f7396");
    for i in 4 { rod3(130 + (i % 2) * 14, -2 + (i / 2) * 12, 4, 130 + (i % 2) * 14, -2 + (i / 2) * 12, -2, 0.8, "#3c4666"); }
    let inks = ["#ffd35c", "#ff7d6a", "#6fe8ff", "#a8f07a"];
    for i in 20 {
        let u = i / 19.0;
        shape3(BALL, 4 + 152 * u, 1, 24 - 6 * sin(PI * ((u * 3) % 1.0)), 2, 2, 2.6, inks[i % 4], NEON);
    }
    for i in 3 {
        push3(12 + i * 68.0, 95, 0);
        shape3(ROUND, 0, 0, 2.4, 20, 7, 5, "#7a4a34", GRAIN);
        for k in 5 { shape3(ROCK, k * 4 - 8.0, 0, 6.4, 5, 5, 6, if k % 2 == 0 { "#4fae62" } else { "#3f9a58" }, 0, k); }
        pop3();
    }
}

export "independent-upper-body" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(time, 0, 0.98, 0.98, "#1c2150", "#1c2150", 80, 48, 0, 420);
    let phase = time * 0.55;
    let x = 80 + 36 * sin(phase);
    let tx = if hover { pick3(0, px, py, 0) } else { x + 38 * sin(phase * 1.7) };
    let ty = if hover { pick3(1, px, py, 0) } else { LANE - 38 * cos(phase * 1.7) };
    let split = toggle("split");
    // The open stance lets either foot lead when the courier changes direction.
    let stance = if split { -PI / 2 } else { -acos(clamp(cos(phase) * 5, -1.0, 1.0)) };
    let aim = if split { atan2(ty - LANE, tx - x) } else { stance };
    let facing = steer_courier(body, time, x, LANE, 0, stance, aim, SIZE, !split);

    night3(0.8);
    torch3(x, LANE + 12, 26, 0, 2 * PI, 46, "#ffb27a", 0.45);
    rooftop(time);
    torch3(x, LANE, 13, facing, 0.34, 70, "#ffe7a0", 1.1);
    legs(x, LANE);
    torso(x, LANE, facing, time);
    arrow(x, LANE, body.hips, 13, 20, "#5cc8ff");
    arrow(x, LANE, facing, 14, max(20.0, min(34.0, hypot(tx - x, ty - LANE) - 9)), "#ff6fa8");

    // The thing to look at: a paper lantern on the wind.
    let bob = 8 + 1.2 * sin(time * 2.4);
    hoop3(tx, ty, 0.5, 5.4, 0.5, "#ff6fa8", NEON);
    shape3(BALL, tx, ty, bob + 2, 8, 8, 8.6, "#ff7d9f", NEON);
    for i in 2 { shape3(DRUM, tx, ty, bob - 2 + i * 8, 4.4, 4.4, 1, "#5a2540"); }
    finish3();

    round_rect(4, 88, 60, 9, 3, "rgba(18,20,54,0.90)");
    ell(9.5, 92.5, 1.6, 1.6, "#5cc8ff");
    label("HIPS", 13, 90.4, "#ffffff", 4.6);
    ell(33.5, 92.5, 1.6, 1.6, "#ff6fa8");
    label("AIM", 37, 90.4, "#ffffff", 4.6);
    label_number(abs(angle_delta(body.hips, facing)) * 180 / PI, 0, 60, 90.4, "#ffd35c", 4.6, 2);
}
