namespace mass_propulsion_lesson;
import stage;
import std;
import math;

let EXHAUST = 34.0;    // how much slower than the parent each droplet leaves
let BEAT = 0.56;       // seconds between pulses
let FLOOR = 0.0;

// A jelly creature. Its silhouette shows its mass, so the radius goes with the square root.
fn jelly(x: f64, z: f64, r: f64, c: const u8[:], t: f64, push: f64) {
    let long = 1 + 0.28 * push;
    push3(x, 50, z, 0, 0, 0, r);
    shape3(BALL, 0, 0, 0, 2 * long, 2 - 0.2 * push, 2 - 0.24 * push, c);
    shape3(BALL, 0.1, 0.35, 0.42, 1.2 * long, 1.4, 1, "#9df0ff");
    for i in 7 {
        let a = i * 0.9 + t * 0.7;
        shape3(BALL, 0.95 * long * cos(a), 0.5, 0.92 * sin(a), 0.2, 0.2, 0.2, "#c9fbff");
    }
    // A face that looks where it is going.
    for e in 2 {
        shape3(BALL, 0.24 + e * 0.46, 0.84 - 0.1 * e, 0.16, 0.34, 0.26, 0.5, "#ffffff");
        shape3(BALL, 0.31 + e * 0.46, 0.95 - 0.1 * e, 0.15, 0.17, 0.14, 0.28, "#1d1440");
    }
    shape3(BALL, 0.5, 0.92, -0.26, 0.3 + 0.1 * push, 0.12, 0.10 + 0.22 * push, "#1d1440");
    for k in 3 {
        // Tentacles stream out behind.
        for n in 9 {
            let y = (k - 1.0) * (0.5 + 0.03 * n) + 0.022 * n * sin(t * 5 - n * 0.6 + k);
            let size = 0.36 - n * 0.032;
            shape3(ROCK, -0.78 * long - n * 0.13, 0.1, y, size * 1.3, size, size, if n % 2 == 0 { "#37b6ee" } else { "#4fd8ff" });
        }
    }
    pop3();
}

fn reef(t: f64) {
    shape3(BLOCK, 80, 40, FLOOR - 5, 420, 200, 6, "#c9a878", GRAIN);
    for i in 9 { shape3(ROCK, -20 + i * 26.0, -40 - 14 * scenic_seed(i), FLOOR + 2, 40, 26, 24 + 42 * scenic_seed(i + 4), "#24477c", GRAIN, i); }
    for i in 26 {
        let x = -10 + i * 7.2;
        let y = if i % 3 == 0 { 78.0 } else { 14 + 16 * scenic_seed(i) };
        let k = scenic_seed(i + 30);
        if y > 60 && k < 0.6 { continue; }
        if i % 4 == 1 {
            let inks = ["#ff6f91", "#ff9d4d", "#b46bff"];
            for n in 5 {
                let a = n * 1.26 + i;
                rod3(x, y, FLOOR - 2, x + 4 * cos(a), y + 3 * sin(a), FLOOR + 6 + 6 * k, 0.9, inks[i % 3]);
                shape3(ROCK, x + 4 * cos(a), y + 3 * sin(a), FLOOR + 6.6 + 6 * k, 2.8, 2.8, 2.8, inks[i % 3]);
            }
        } else if i % 4 == 3 {
            for n in 7 {
                let sway = 0.35 * n * sin(t * 1.3 + i + n * 0.4);
                shape3(ROCK, x + sway, y, FLOOR + n * 4.4, 2.6, 1.2, 5.6, if n % 2 == 0 { "#2fae7b" } else { "#259a70" }, 0, 0, 0, 0.2 * sin(t + n));
            }
        } else {
            shape3(ROCK, x, y, FLOOR, 7 + 6 * k, 6, 4 + 4 * k, "#56709c", GRAIN, k * 6);
        }
    }
    for i in 34 {
        // Bubbles.
        let u = (t * (0.05 + 0.06 * scenic_seed(i)) + scenic_seed(i + 60)) % 1.0;
        let r = 0.5 + 1.4 * scenic_seed(i + 90);
        shape3(ROCK, scenic_seed(i + 120) * 170 - 5, 10 + 30 * scenic_seed(i + 150), FLOOR + 90 * u, 1.3 * r, 1.3 * r, 1.3 * r, "#bff4ff");
    }
}

// A pulse splits off a fixed fraction. Momentum before and after the
// split must agree, so recoil depends on the expelled mass.
export "mass-propulsion" fn draw(t: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let age = t % 4;
    let f = number_control("share", 12) / 100;
    let pulses = number_control("pulses", 4) as i64;
    scene3(t, 0, 0.20 + angle3() * 0.7, 0.98, "#0b2a5e", "#2f8db8", 80, 50, 36, 420);
    reef(t);

    var mass = 1.0;
    var speed = 0.0;
    var x = 40.0;
    var push = 0.0;
    let z = 40 + 1.4 * sin(t * PI / 2);
    for i in pulses {
        let since = age - i * BEAT;
        if since < 0 { break; }
        let drop = mass * f;
        let exhaust = speed - EXHAUST;
        let r = 19 * sqrt(drop);
        let dx = x + since * exhaust;
        // Each droplet leaves through the back, trailing a thread of beads.
        shape3(BALL, dx - 10, 50, z, 2 * r, 1.9 * r, 2 * r, "#ff5fa8");
        shape3(BALL, dx - 10 - 0.35 * r, 50 + 0.7 * r, z + 0.4 * r, 0.4 * r, 0.3 * r, 0.4 * r, "#ffffff", NEON);
        for k in 5 {
            let u = (k + 1) / 6.0;
            let s = r * 0.5 * max(0.0, 1 - since * 1.8) * (1 - 0.4 * u);
            shape3(BALL, dx - 10 + (x + since * speed - dx) * u, 50, z, s, s, s, "#ff8cc4");
        }
        push = max(push, 1 - since / 0.4);
        mass -= drop;
        speed += EXHAUST * drop / mass;
        x += speed * (if i == pulses - 1 { since } else { min(BEAT, since) });
    }
    push = max(0.0, push);
    jelly(x, z, 19 * sqrt(mass), "#4fd8ff", t, push);
    // Speed lines, longer the faster it goes.
    for k in 5 {
        let u = (t * 2.4 + k * 0.2) % 1.0;
        let back = x - 16 - 26 * u;
        let h = z - 16 + k * 8.0;
        if speed > 1 { rod3(back, 62, h, back - speed * 0.7 * (1 - u), 62, h, 0.22, "#c9f7ff", NEON); }
    }
    finish3();

    round_rect(3, 3, 154, 13, 3, "rgba(10,24,64,0.88)");
    label("MASS", 8, 7.4, "#7fe6ff", 4.6);
    round_rect(25, 7, 44, 5, 1.6, "#24406f");
    round_rect(25, 7, 44 * mass, 5, 1.6, "#4fd8ff");
    label_number(mass * 100, 0, 81, 6.9, WHITE, 5.4, 2);
    label("SPEED", 90, 7.4, "#ffb0d4", 4.6);
    round_rect(109, 7, 30, 5, 1.6, "#24406f");
    if speed > 1.5 { round_rect(109, 7, 30 * min(1.0, speed / 30), 5, 1.6, "#ff5fa8"); }
    label_number(speed, 1, 154, 6.9, WHITE, 5.4, 2);
}
