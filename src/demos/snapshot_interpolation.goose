namespace snapshot_interpolation_lesson;
import stage;
import std;
import math;

// Another player's real path. The server knows it exactly, but only sends a snapshot of it
// `rate` times a second, and each snapshot takes LATENCY seconds to arrive.
let LATENCY = 0.1;
let LEFT = 14.0;      // x of the timeline's left end
let NOW = 150.0;      // x of "now" on the timeline
let SPAN = 1.2;       // seconds shown on the timeline

fn truth(t: f64) -> f64, f64 {
    return 80 + 60 * sin(t), 38 + 20 * sin(1.7 * t + 0.8);
}

// Where the client draws the other player at time t.
// Without interpolation it jumps to each snapshot as it arrives. With it, the client draws one
// snapshot interval in the past, so there are always two snapshots to blend between.
fn shown(t: f64, rate: f64, interp: bool) -> f64, f64 {
    let newest = floor((t - LATENCY) * rate);
    if !interp { return truth(newest / rate); }
    let ax, ay = truth((newest - 1) / rate);
    let bx, by = truth(newest / rate);
    let u = (t - LATENCY) * rate - newest;
    return ax + (bx - ax) * u, ay + (by - ay) * u;
}

// Where on the timeline server time `s` sits.
fn along(t: f64, s: f64) -> f64 { return NOW - (t - s) * (NOW - LEFT) / SPAN; }

// ---- the picture ----
fn kart(x: f64, y: f64, head: f64, color: const u8[:], ghost: bool) {
    let m = if ghost { 8.0 } else { 0.0 };
    push3(x, y, 0, head, 0, 0, 0.95);
    for i in 4 {
        let a = (i % 2) * 7.0 - 3.5;
        let b = (i / 2) * 7.0 - 3.5;
        shape3(DRUM, a, b, 1.7, 3.4, 3.4, 2, if ghost { "#cdd6f2" } else { "#20222f" }, m, 0, PI / 2);
    }
    shape3(ROUND, 0, 0, 2.3, 10.5, 5, 2.2, color, m);
    shape3(ROUND, 4.4, 0, 2.6, 3.6, 7.4, 1.2, color, m);
    shape3(BLOCK, -5.2, 0, 5.4, 1.8, 7.6, 0.7, color, m);
    for k in 2 { rod3(-5, k * 5 - 2.5, 3, -5.2, k * 5 - 2.5, 5.2, 0.4, "#5b6078"); }
    shape3(BALL, -0.8, 0, 6, 4.8, 4.8, 4.8, if ghost { "#ffffff" } else { "#fff1d6" }, m);
    shape3(ROUND, 1, 0, 6.1, 1.8, 3.8, 1.8, "#16243f", METAL);
    pop3();
}

fn meadow(time: f64) {
    shape3(BLOCK, 80, 45, -4, 520, 340, 6, "#6dab4d", GRAIN);
    // A dirt arena with a striped kerb.
    shape3(BLOCK, 80, 38, -0.95, 142, 60, 0.3, "#d8a868", GRAIN);
    for i in 30 {
        let x = 80 - 69.6 + i * 4.8;
        let c = if i % 2 == 0 { "#f04a42" } else { "#ffffff" };
        for k in 2 { shape3(BLOCK, x, 8 + k * 60, -0.7, 4.8, 2, 0.9, c); }
        if i < 12 { for k in 2 { shape3(BLOCK, 9 + k * 142, 11.4 + i * 4.84, -0.7, 2, 4.84, 0.9, c); } }
    }
    for i in 24 { shape3(DRUM, 16 + 128 * scenic_seed(i), 13 + 50 * scenic_seed(i + 31), -0.79, 9 + 12 * scenic_seed(i + 3), 4 + 4 * scenic_seed(i + 5), 0.04, if i % 2 == 0 { "#cc9a5a" } else { "#e2b576" }, GRAIN); }
    for i in 30 {
        let a = i * 0.2094;
        pine3(80 + (92 + 14 * scenic_seed(i)) * cos(a), 36 + (50 + 10 * scenic_seed(i + 9)) * sin(a), -1, 0.7 + 0.5 * scenic_seed(i + 40));
    }
    lodge3(80, -12, -1, 0.9, "#d9513f");
    // Tyre stacks at the corners.
    for i in 6 {
        let x = [14, 18, 146, 142, 14, 146][i];
        let y = [13, 13, 13, 13, 63, 63][i];
        for k in 3 { shape3(DRUM, x, y, 0.2 + k * 1.7, 4, 4, 1.6, if k % 2 == 0 { "#f2f2f2" } else { "#e0483e" }); }
    }
}

// Which way the real player was heading at time t.
fn heading(t: f64) -> f64 {
    let ax, ay = truth(t - 0.01);
    let bx, by = truth(t + 0.01);
    return atan2(by - ay, bx - ax);
}

export "snapshot-interpolation" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let rate = number_control("rate", 5);
    let interp = toggle("interp");
    let t = time + 1.0;

    let newest = floor((t - LATENCY) * rate);
    // The server time the drawn player stands at.
    let drawn = if interp { t - LATENCY - 1.0 / rate } else { newest / rate };

    scene3(time, 0.03 * sin(time * 0.3), 0.92, 0.94, "#6cc3f2", "#fdf2c4", 80, 47, 0, 380);
    meadow(time);
    // Short trail of where the client has drawn the player, one dot per frame at 60 fps.
    // Jumps show up as gaps, smooth movement as an even line.
    for k in 30 {
        let x, y = shown(t - (k + 1) / 60.0, rate, interp);
        let r = 1.7 * (1 - k / 32.0);
        shape3(BALL, x, y, 0.4, r, r, r, "#aefce6", NEON);
    }
    // The snapshots that have arrived lately: gold flags where the player was.
    let flags = min(12, max(2, rate as i64)) as i64;
    for k in flags {
        let i = newest - k;
        let x, y = truth(i / rate);
        let tall = 11 * (1 - k / (flags + 1.0));
        shape3(DRUM, x, y, -0.6, 4, 4, 0.5, "#ffd02e", NEON);
        rod3(x, y, -0.8, x, y, tall, 0.35, "#fff3c4");
        shape3(BLOCK, x + 2.2, y + 0.3 * sin(time * 6 + k), tall - 1.3, 4.4, 0.3, 2.8, "#ffd02e");
    }
    // The real player, which the client never sees, and the one the client draws.
    let rx, ry = truth(t);
    let sx, sy = shown(t, rate, interp);
    kart(rx, ry, heading(t), "#eef2ff", true);
    kart(sx, sy, heading(drawn), "#19c79a", false);
    finish3();
    let lx = screen3(0, rx, ry, 9);
    let ly = screen3(1, rx, ry, 9);
    label("real", lx + 0.3, ly - 5.7, "#24304c", 3.8, 1.0);
    label("real", lx, ly - 6, WHITE, 3.8, 1.0);

    // Timeline: snapshots leave the server, take a moment to arrive, and the client draws at the
    // mint mark.
    opacity(0.88);
    round_rect(3, 72, 154, 25, 2.4, "#122039");
    round_rect(3, 3, if interp { 50.0 } else { 44.0 }, 9, 2.4, "#122039");
    opacity(1);
    label(if interp { "INTERPOLATED" } else { "LATEST ONLY" }, 7, 5.4, if interp { MINT } else { SUN }, 4.4);
    ell(9, 76.8, 1.4, 1.4, SUN);
    label("snapshots", 12, 74.8, "#d9e0f5", 3.6);
    ell(54, 76.8, 1.4, 1.4, MINT);
    label("drawn", 57, 74.8, "#d9e0f5", 3.6);
    label("now", NOW, 74.8, WHITE, 3.6, 1);
    round_rect(LEFT - 4, 85.4, NOW - LEFT + 6, 1.2, 0.6, "#3c5078");
    let first = ceil((t - SPAN) * rate);
    let count = (floor(t * rate) - first) as i64 + 1;
    for k in count {
        let s = (first + k) / rate;
        let x = along(t, s);
        if x < LEFT - 3 { continue; }
        // Pale until it has arrived.
        let here = s <= t - LATENCY;
        opacity(if here { 1.0 } else { 0.4 });
        round_rect(x - 1.1, if here { 82.0 } else { 83.0 }, 2.2, if here { 8.0 } else { 6.0 }, 1, SUN);
        opacity(1);
    }
    // How far behind "now" the drawn moment is.
    let mx = max(along(t, drawn), LEFT - 4);
    round_rect(mx - 1, 80.6, 2, 14, 1, MINT);
    round_rect(mx, 92.6, NOW - mx, 1.4, 0.7, MINT);
    round_rect(NOW - 1, 80.6, 2, 14, 1, WHITE);
}
