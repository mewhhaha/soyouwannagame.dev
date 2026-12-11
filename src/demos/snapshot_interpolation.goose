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

fn blob(x: f64, y: f64, body: const u8[:]) {
    radial_glow(x, y, 13, "#24ffcb77", "#24ffcb00");
    ell(x, y + 5.6, 5, 1.3, "#07080f");
    round_rect(x - 5, y - 5, 10, 10, 3, INK);
    round_rect(x - 4.3, y - 4.4, 8.6, 8.2, 2.7, body);
    round_rect(x - 3.4, y - 2.6, 6.8, 4.2, 1.7, "#182541");
    rect(x - 2.1, y - 1.8, 1.2, 2.2, WHITE);
    rect(x + 0.9, y - 1.8, 1.2, 2.2, WHITE);
}

export "snapshot-interpolation" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let rate = number_control("rate", 5);
    let interp = toggle("interp");
    let t = time + 1.0;

    draw_image("bg/reactor.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.36)");
    rect(6, 8, 148, 62, "rgba(18,23,42,0.24)");
    box(6, 8, 148, 62, "#4b6187");

    // Short trail of where the client has drawn the player, one dot per frame at 60 fps.
    // Jumps show up as gaps, smooth movement as an even line.
    for k in 30 {
        let age = (k + 1) / 60.0;
        let x, y = shown(t - age, rate, interp);
        opacity(0.9 * (1 - k / 30.0));
        rect(x - 1, y - 1, 2, 2, WHITE);
    }
    opacity(1);

    // The snapshots that have arrived lately, as small marks where the player was.
    let newest = floor((t - LATENCY) * rate);
    for k in 12 {
        let i = newest - k;
        let x, y = truth(i / rate);
        opacity(1 - k / 12.0);
        rect(x - 1.5, y - 1.5, 3, 3, SUN);
    }
    opacity(1);

    // The real player, which the client never sees.
    let rx, ry = truth(t);
    ring(rx, ry, 8, "#c8d1ff", 2, 1.5);

    // What the client draws.
    let sx, sy = shown(t, rate, interp);
    blob(sx, sy, MINT);

    // Timeline: snapshots leave the server, take a moment to arrive, and the client draws at the mint mark.
    rect(0, 71, W, 29, "#071022ee");
    label("SNAPSHOTS", 9, 73, SUN, 4.7);
    label("DISPLAY", 80, 73, MINT, 4.7, 1);
    label("NOW", NOW, 73, WHITE, 4.7, 1);
    label(if interp { "INTERPOLATED" } else { "LATEST ONLY" }, 7, 1.5, MINT, 5);
    label("SERVER", 153, 1.5, "#c8d1ff", 5, 2);
    line(LEFT - 4, 86, NOW + 2, 86, "#4b6187");
    let first = ceil((t - SPAN) * rate);
    let count = (floor(t * rate) - first) as i64 + 1;
    for k in count {
        let s = (first + k) / rate;
        let x = along(t, s);
        if x < LEFT - 3 { continue; }
        if s <= t - LATENCY {
            rect(x - 1, 82, 2, 8, SUN);
        } else {
            opacity(0.45);
            rect(x - 1, 83, 2, 6, SUN);
            opacity(1);
        }
    }
    // The server time the drawn player stands at, and how far behind "now" that is.
    let drawn = if interp { t - LATENCY - 1.0 / rate } else { floor((t - LATENCY) * rate) / rate };
    let mx = max(along(t, drawn), LEFT - 4);
    rect(mx - 1, 79, 2, 14, MINT);
    line(mx, 96, NOW, 96, MINT);
    rect(NOW - 1, 79, 2, 14, WHITE);
}
