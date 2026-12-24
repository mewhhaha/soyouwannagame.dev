namespace thrust_vector_lesson;
import stage;
import std;
import math;

// The flight is worked out with y pointing down, as on a screen. The scene has z pointing up.
fn high(y: f64) -> f64 { 96 - y }

fn moon(t: f64) {
    for i in 130 {
        let r = 0.5 + 0.9 * scenic_seed(i + 700) + 0.25 * sin(i + t * 2);
        shape3(GEM, -50 + 260 * scenic_seed(i), -150, 24 + 170 * scenic_seed(i + 250), r, r, r, if i % 7 == 0 { "#ffe0a8" } else { "#d5e4ff" }, NEON);
    }
    shape3(BALL, 128, -80, 88, 40, 40, 40, "#3f9bf0", PLANET);
    for i in 7 {
        let a = i * 1.1 + t * 0.05;
        shape3(ROCK, 128 + 17 * cos(a), -80 + 17 * abs(sin(a)), 88 + 24 * scenic_seed(i) - 12, 11, 6, 7, if i % 2 == 0 { "#58c46f" } else { "#ffffff" }, GRAIN, a);
    }
    // Hills, ground and craters.
    for i in 12 { shape3(ROCK, -40 + i * 22.0, -56 - 20 * scenic_seed(i), -2, 44, 30, 20 + 26 * scenic_seed(i + 5), if i % 2 == 0 { "#7d7a9c" } else { "#8d89ac" }, GRAIN, i); }
    shape3(BLOCK, 80, 30, -4, 460, 180, 8, "#a9a3c2");
    for i in 13 {
        let x = -6 + scenic_seed(i + 50) * 172;
        let y = 2 + 88 * scenic_seed(i + 70);
        let r = 4 + 6 * scenic_seed(i + 90);
        hoop3(x, y, 0.2, r, 1.2, "#d6d0e6", GRAIN);
        shape3(DRUM, x, y, 0.1, 2 * r, 2 * r, 0.6, "#8a84a6");
    }
    // The base: domes, a tunnel, a mast and the launch pad.
    push3(118, 14, 0);
    for i in 3 {
        let r = 20 - i * 4.0;
        shape3(BALL, i * 17.0, 0, 0, r, r, r, "#eef2ff");
        shape3(BALL, i * 17.0, 2.4, 2, r * 0.86, r * 0.9, r * 0.8, "#6fd0ff", METAL);
        shape3(DRUM, i * 17.0, 0, 1, r * 1.12, r * 1.12, 2.4, "#ff9a4a");
    }
    rod3(0, 0, 4, 34, 0, 4, 2.6, "#cfd6ea");
    rod3(-15, 0, 0, -15, 0, 24, 0.6, "#cfd6ea", METAL);
    shape3(BALL, -15, 0, 25, 2.4, 2.4, 2.4, "#ff5468", NEON);
    pop3();
    shape3(HEX, 17, 50, 1, 24, 24, 2.6, "#5b6186", METAL);
    for i in 6 { shape3(BALL, 17 + 10.6 * cos(i * PI / 3), 50 + 10.6 * sin(i * PI / 3), 2.6, 2, 2, 2, if (t * 2 + i) % 2.0 < 1 { "#ffd35c" } else { "#8a6a3a" }, NEON); }
}

fn craft(power: f64, t: f64) {
    shape3(BALL, 0, 0, 0, 20, 7.4, 7.4, "#f4f6ff");
    shape3(CONE, 10.6, 0, 0, 5.4, 5.4, 6, "#ff7a2e", 0, 0, 0, PI / 2);
    shape3(BALL, 3.6, 2, 1.4, 5.4, 4.6, 4.6, "#2b6fd0", METAL);
    shape3(DRUM, -2, 0, 0, 7.5, 7.5, 2, "#ff7a2e", 0, 0, 0, PI / 2);
    for i in 3 {
        let a = i * 2 * PI / 3 + PI / 2;
        shape3(ROUND, -7.4, 4.6 * cos(a), 4.6 * sin(a), 6, if i == 0 { 1.4 } else { 4.4 }, if i == 0 { 6 } else { 4.4 }, "#ff7a2e");
    }
    shape3(DRUM, -10, 0, 0, 5, 5, 3, "#4a5276", METAL, 0, 0, PI / 2);
    if power > 0 {
        for k in 6 {
            let u = (t * 6 + k / 6.0) % 1.0;
            let s = (2.2 + power * 0.16) * (1 - u * 0.8);
            shape3(ROCK, -12 - u * (3 + power * 0.8), 0.6 * sin(k * 5.0 + t * 20) * u, 0, s, s, s, if u < 0.4 { "#fff2ac" } else { "#ff8a35" }, NEON, k);
        }
    }
}

// An arrow from one point toward another.
fn arrow(x: f64, z: f64, a: f64, long: f64, c: const u8[:]) {
    rod3(x, 58, z, x + long * cos(a), 58, z + long * sin(a), 0.9, c, NEON);
    shape3(CONE, x + (long + 2) * cos(a), 58, z + (long + 2) * sin(a), 4.2, 4.2, 5, c, NEON, 0, 0, PI / 2 - a);
}

// Rebuild the short flight from the same initial conditions on every seek.
// Orange is the nose. Blue is the velocity left over from earlier thrust.
export "thrust-vector" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(t, 0, 0.16 + angle3() * 0.7, 0.97, "#120f34", "#4b3a7c", 80, 50, 42, 480);
    moon(t);
    let steer = if hover { (-150 + px * 0.75) * PI / 180 } else { number_control("turn", -110) * PI / 180 };
    let power = number_control("power", 14);
    var x = 17.0;
    var y = 54.0;
    var vx = 22.0;
    var vy = -11.0;
    var h = 0.0;
    let dtick = 1.0 / 60;
    // Freeze the last pose briefly so the two directions are easy to compare.
    for i in floor(min(t % 3.5, 2.7) * 60) as i64 {
        h = steer * ease_in_out(clamp((i - 24) / 66.0, 0, 1));
        vx += cos(h) * power * dtick;
        vy += (sin(h) * power + 10) * dtick;
        x += vx * dtick;
        y += vy * dtick;
        if i % 6 == 0 { shape3(ROCK, x, 50, high(y), 1.5, 1.5, 1.5, "#fff3b8", NEON); }
    }
    let z = high(y);
    push3(x, 50, z, 0, 0, h, 1);
    craft(power, t);
    pop3();
    let speed = hypot(vx, vy);
    let going = -atan2(vy, vx);
    let far = 8 + speed * 0.45;
    arrow(x, z, going, far, "#4fc8ff");
    arrow(x + 15 * cos(h), z - 15 * sin(h), -h, 8, "#ff8a35");
    finish3();

    // Name each arrow at its tip.
    let names = ["NOSE", "VELOCITY"];
    let inks = ["#ffab6a", "#8ee2ff"];
    var before = 0.0;
    for i in 2 {
        let a = if i == 0 { -h } else { going };
        let r = if i == 0 { 32.0 } else { far + 10 };
        let u = clamp(screen3(0, x + r * cos(a), 58, z + r * sin(a)), 17.0, 143.0);
        var v = clamp(screen3(1, x + r * cos(a), 58, z + r * sin(a)), 6.0, 94.0);
        // Early on both point the same way: stack the names.
        if i == 1 && abs(v - before) < 8 && abs(angle_delta(-h, going)) < 0.7 { v = before + 8.4; }
        before = v;
        let wide = names[i].len * 2.8 + 6;
        round_rect(u - wide / 2, v - 3.6, wide, 7.2, 2, "rgba(20,14,50,0.88)");
        label(names[i], u, v - 2.3, inks[i], 4.6, 1);
    }
}
