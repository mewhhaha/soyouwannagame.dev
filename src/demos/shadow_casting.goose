namespace shadow_casting_lesson;
import stage;
import std;
import math;

struct Tomb { x: f64, y: f64, w: f64, h: f64 }
let TOMBS = [Tomb { 38, 22, 18, 18 }, Tomb { 100, 16, 14, 28 }, Tomb { 66, 62, 30, 12 }, Tomb { 24, 64, 12, 12 }, Tomb { 126, 62, 14, 14 }];

// Something waits in each dark corner: x, y.
let WATCHERS = [[29.0, 30.0], [123.0, 26.0], [83.0, 81.0], [16.0, 72.0], [148.0, 70.0], [80.0, 14.0], [62.0, 48.0], [112.0, 88.0]];

fn crypt(time: f64) {
    shape3(BLOCK, 80, 50, -4, 190, 140, 5, "#2c2c44");
    for i in 96 {
        let x = i % 12;
        let y = i / 12;
        let k = scenic_seed(i);
        shape3(BLOCK, x * 13.6 + 5.2, y * 12.8 + 5.2, -1.2 + k * 0.4, 13.2, 12.4, 2, if k < 0.45 { "#8b8aa6" } else { "#9d9ab2" }, GRAIN, 0.02 * (k - 0.5));
    }
    shape3(BLOCK, 80, -3, 8, 190, 6, 16, "#6b6884", GRAIN);
    for i in 7 {
        let x = 8 + i * 24.0;
        shape3(DRUM, x, 0.6, 8, 5, 5, 16, "#8a86a2", GRAIN);
        shape3(BLOCK, x, 0.6, 16, 7, 7, 2, "#a29eb8");
    }
    for i in 26 {
        // Moss and bones between the slabs.
        let x = 6 + 148 * scenic_seed(i + 200);
        let y = 6 + 90 * scenic_seed(i + 300);
        if i < 15 {
            shape3(ROCK, x, y, 0, 5, 3.6, 0.9, "#5f8f64", GRAIN, i);
        } else {
            rod3(x, y, 0.8, x + 3 * cos(i * 2.0), y + 3 * sin(i * 2.0), 0.8, 0.4, "#f0ead2");
            shape3(BALL, x + 3 * cos(i * 2.0), y + 3 * sin(i * 2.0), 0.8, 1.3, 1.3, 1.2, "#f0ead2");
        }
    }
    for i in 5 {
        let b = TOMBS[i];
        let x = b.x + b.w / 2;
        let y = b.y + b.h / 2;
        wall3(b.x, b.y, b.w, b.h, 13);
        shape3(BLOCK, x, y, 5, b.w, b.h, 11, "#8784a4", GRAIN);
        shape3(BLOCK, x, y, 1, b.w + 1.6, b.h + 1.6, 2, "#a3a0ba", GRAIN);
        shape3(BLOCK, x, y, 11.6, b.w + 1.6, b.h + 1.6, 2, "#b4b1ca", GRAIN);
        shape3(BLOCK, x, y, 12.9, b.w - 3, b.h - 3, 1, "#9b98b6", GRAIN);
        // A carved cross on every lid.
        let long = min(b.w, b.h) - 5;
        shape3(BLOCK, x, y, 13.5, 1.8, long, 0.8, "#c9a45c", METAL);
        shape3(BLOCK, x, y - long * 0.14, 13.5, long * 0.68, 1.8, 0.8, "#c9a45c", METAL);
        shape3(ROCK, b.x + 1, b.y + b.h, 0.8, 7, 4, 2.4, "#5f8f64", GRAIN, i);
    }
}

fn watcher(i: i64, time: f64, lx: f64, ly: f64) {
    let x = WATCHERS[i][0];
    let y = WATCHERS[i][1];
    let look = atan2(ly - y, lx - x);
    push3(x, y, 0.3 * sin(time * 2 + i), look, 0, 0, 1.05);
    unseen3(true);
    shape3(CONE, 0, 0, 6, 9, 9, 15, "#4d3f86", GRAIN);
    shape3(ROUND, 0.4, 0, 9.4, 6.6, 6.8, 6, "#5f4ea6");
    for s in 2 { shape3(CONE, -0.4, s * 5 - 2.5, 13.4, 2.2, 2.2, 4.4, "#ece2c4"); }
    unseen3(false);
    // The eyes show in the dark too, and blink.
    let open = if (time * 0.7 + i * 0.37) % 2.0 < 0.14 { 0.3 } else { 1.9 };
    for s in 2 { shape3(BALL, 3.8, s * 3 - 1.5, 10, 0.9, 1.4, open, "#ff7a58", NEON); }
    pop3();
}

export "shadow-casting" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    scene3(time, 0, 1.14, 0.98, "#07071a", "#07071a", 80, 47.5, 0, 420);
    night3(0.17);
    let lx = clamp(pick3(0, px, py, 6), 2.0, 158.0);
    let ly = clamp(pick3(1, px, py, 6), 4.0, 98.0);
    crypt(time);
    for i in WATCHERS.len { watcher(i, time, lx, ly); }

    // The lantern. Each tomb blocks its light from every corner outward.
    let flicker = 1 + 0.03 * sin(time * 13) + 0.03 * sin(time * 7.3);
    torch3(lx, ly, 8.5, 0, PI, 130 * flicker, "#ffc67c", 1.5);
    let swing = 0.12 * sin(time * 2.2);
    push3(lx, ly, 7, time * 0.4, swing, 0, 1);
    shape3(GEM, 0, 0, 0, 5, 5, 6, "#fff0b8", NEON);
    for k in 4 {
        let a = k * PI / 2;
        rod3(2.3 * cos(a), 2.3 * sin(a), -3, 2.3 * cos(a), 2.3 * sin(a), 3, 0.28, "#6b4a2c", METAL);
    }
    shape3(HEX, 0, 0, -3.2, 7, 7, 0.9, "#c98a45", METAL);
    shape3(CONE, 0, 0, 4.4, 4, 4, 2.4, "#c98a45", METAL);
    hoop3(0, 0, 6.4, 0.9, 0.2, "#c99a55", METAL);
    pop3();
    finish3();
}
