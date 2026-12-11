namespace rubber_banding_lesson;
import stage;
import kit;
import std;
import math;

let LOOP = 8.0;
let R = 28.0;                     // radius of the bends, on the centre line
let LAP = 144.0 + 2 * PI * R;     // two 72 px straights and two half circles
let NORM = 80.0;                  // a gap this big (a quarter lap) earns the full boost
let BASE = [80.0, 74.0, 68.0, 62.0];
let LANES = [-3.6, 3.6, -3.6, 3.6];
let PAINT = ["#ef3b42", "#358ef5", "#f8c934", "#35c768"];
let KART_ART = ["sprites/kart-red.webp", "sprites/kart-blue.webp", "sprites/kart-yellow.webp", "sprites/kart-green.webp"];

struct Kart { s: f64 = 0, boost: f64 = 1 }
struct World { pull: f64 = -1, karts: Kart[4] = [Kart { s: 30 }, Kart { s: 24 }, Kart { s: 17 }, Kart { s: 10 }] }
var w = World {};

// The catch-up rule: speed is scaled up by how far a kart trails the leader.
// The leader gets nothing; a quarter lap back or more gets the full `1 + pull`.
fn rubber_band(gap: f64, pull: f64) -> f64 {
    return 1 + pull * min(gap / NORM, 1.0);
}

fn race_step(pull: f64) {
    var lead = 0.0;
    for k in w.karts { lead = max(lead, k.s); }
    for &k, i in w.karts {
        let wobble = 1 + 0.08 * sin(sim_time() * (1.3 + 0.4 * i) + 2.1 * i);  // bumps and small mistakes
        k.boost = rubber_band(lead - k.s, pull);
        k.s += BASE[i] * wobble * k.boost * STEP;
    }
}

// A point on the stadium-shaped track, `s` pixels along the centre line from the
// bottom-left corner, moved `lane` pixels sideways. Also returns the heading.
fn track(s: f64, lane: f64) -> f64, f64, f64 {
    let d = s % LAP;
    let bend = PI * R;
    var x = 44 + d;
    var y = 83.0;
    var heading = 0.0;
    if d >= 72 && d < 72 + bend {
        heading = -(d - 72) / R;
        x = 116 + R * sin(-heading);
        y = 55 + R * cos(heading);
    } else if d >= 72 + bend && d < 144 + bend {
        x = 116 - (d - 72 - bend);
        y = 27;
        heading = PI;
    } else if d >= 144 + bend {
        heading = -PI - (d - 144 - bend) / R;
        x = 44 + R * sin(-heading);
        y = 55 + R * cos(heading);
    }
    return x - sin(heading) * lane, y + cos(heading) * lane, heading;
}

fn ribbon(a: f64, b: f64, inner: f64, outer: f64, colour: const u8[:]) {
    let ax, ay, ah = track(a, inner);
    let bx, by, bh = track(a, outer);
    let cx, cy, ch = track(b, outer);
    let dx, dy, dh = track(b, inner);
    quad(ax, ay, bx, by, cx, cy, dx, dy, colour);
}

fn draw_tree(x: f64, y: f64, r: f64) {
    ell(x + 1.1, y + 1.3, r * 1.08, r * 0.9, "rgba(18,46,20,0.34)");
    ell(x, y, r, r, "#227a32");
    ell(x - r * 0.22, y - r * 0.22, r * 0.72, r * 0.72, "#39ad42");
    ell(x - r * 0.34, y - r * 0.34, r * 0.36, r * 0.36, "#80e662");
}

fn draw_boost_chevron(cx: f64, cy: f64, dir: f64, t: f64) {
    // Glowing Mario Kart rainbow boost pad chevrons pulsing in travel direction
    let cols = ["#38f2ff", "#52f778", "#ffd447", "#ff4fd8"];
    save();
    translate(cx, cy);
    if dir < 0 { rotate(PI); }
    round_rect(-8.5, -5.2, 17.0, 10.4, 1.8, "rgba(16,20,36,0.75)");
    additive(true);
    radial_glow(0, 0, 10.5, "rgba(110,235,255,0.28)", "rgba(110,235,255,0.0)");
    for k in 4 {
        let phase = (t * 4.2 - (k as f64) * 0.28) % 1.0;
        let pulse = 0.55 + 0.45 * sin(phase * 2.0 * PI);
        let ox = -6.0 + (k as f64) * 3.8;
        opacity(pulse);
        line_w(ox - 1.2, -3.5, ox + 1.8, 0.0, cols[k], 1.45);
        line_w(ox + 1.8, 0.0, ox - 1.2, 3.5, cols[k], 1.45);
    }
    additive(false);
    opacity(1.0);
    restore();
}

fn draw_meadow() {
    // Vibrant sunlit Mario Kart meadow grass with diagonal mowing stripes
    rect(0, 0, 160, 100, "#43a33c");
    for s in 14 {
        let x0 = -36.0 + (s as f64) * 18.0;
        quad(x0, 0, x0 + 9.0, 0, x0 - 21.0, 100, x0 - 30.0, 100, "#4fb647");
    }

    // Sunlit scenic trees & wildflowers in the outer corners
    draw_tree(8.0, 22.0, 4.8);
    draw_tree(14.5, 18.5, 3.6);
    draw_tree(152.0, 22.5, 4.9);
    draw_tree(145.5, 18.5, 3.5);
    draw_tree(8.5, 89.0, 5.0);
    draw_tree(152.0, 89.5, 4.8);

    // Charming stadium infield with pond, flowers & Mario Kart circuit plaza
    ell(80.0, 55.0, 34.0, 14.0, "#4eb846");
    round_rect(54.0, 46.5, 52.0, 17.0, 7.5, "#3a8f34");
    // Decorative little sunlit infield pond on left & striped racing pavilion on right
    ell(67.0, 55.0, 9.5, 5.2, "#3598eb");
    ell(65.5, 53.6, 5.5, 2.2, "#7bd4ff");
    round_rect(82.0, 50.5, 19.0, 9.0, 2.0, "#f7f8fc");
    for p in 5 {
        if p % 2 == 0 {
            rect(82.5 + (p as f64) * 3.6, 50.8, 3.6, 8.4, "#e63946");
        }
    }
    label("CIRCUIT", 91.5, 53.4, "#141828", 3.0, 1);
}

fn draw_track(t: f64) {
    let pieces = 64;
    // Pass 1: warm gravel/sand shoulder
    for k in pieces {
        let a = (k as f64) * LAP / (pieces as f64);
        let b = a + LAP / (pieces as f64) + 0.8;
        ribbon(a, b, -10.0, 10.0, "#cab583");
    }
    // Pass 2: textured dark asphalt, sunlit mid-lane strip & bold red-white striped curbs
    for k in pieces {
        let a = (k as f64) * LAP / (pieces as f64);
        let b = a + LAP / (pieces as f64) + 0.7;  // overlap a little so no seams show
        ribbon(a, b, -8.5, 8.5, "#323745");
        ribbon(a, b, -6.0, 6.0, "#3d4354");
        let kerb = if k % 2 == 0 { "#e63946" } else { "#f7f8fc" };
        ribbon(a, b, 7.2, 9.0, kerb);
        ribbon(a, b, -9.0, -7.2, kerb);
        if k % 2 == 0 {
            let ax, ay, ah = track(a, 0.0);
            let bx, by, bh = track(a + 2.4, 0.0);
            line_w(ax, ay, bx, by, "rgba(255,244,210,0.42)", 0.55);
        }
    }

    // Glowing rainbow boost chevrons on top & bottom straights
    draw_boost_chevron(80.0, 27.0, -1.0, t);
    draw_boost_chevron(102.0, 83.0, 1.0, t);

    // Checkered Start/Finish tarmac line
    for r in 8 {
        for c in 2 {
            rect(72.0 + 1.8 * (c as f64), 75.8 + 1.8 * (r as f64), 1.8, 1.8, if (r + c) % 2 == 0 { "#f7f8fc" } else { "#151722" });
        }
    }
    // Overhead checkered Start/Finish gantry banner posts
    round_rect(71.5, 72.0, 4.6, 3.6, 1.0, "#171b2b");
    rect(72.1, 72.6, 1.7, 2.4, "#e63946");
    rect(73.8, 72.6, 1.7, 2.4, "#ffffff");
    round_rect(71.5, 90.4, 4.6, 3.6, 1.0, "#171b2b");
    rect(72.1, 91.0, 1.7, 2.4, "#ffffff");
    rect(73.8, 91.0, 1.7, 2.4, "#e63946");
}

fn draw_kart(x: f64, y: f64, heading: f64, art: const u8[:], boost: f64, idx: i64, t: f64) {
    let bx = -cos(heading);
    let by = -sin(heading);
    let nx = -by;
    let ny = bx;

    // Subtle animated tire dust puffs behind the rear wheels
    for d in 3 {
        let phase = (t * 5.2 + (idx as f64) * 0.37 + (d as f64) * 0.33) % 1.0;
        let dist = 4.2 + phase * 6.5;
        let side = if (d + idx) % 2 == 0 { -2.2 } else { 2.2 };
        let px = x + bx * dist + nx * (side + sin(phase * 6.0) * 0.7);
        let py = y + by * dist + ny * (side + sin(phase * 6.0) * 0.7);
        opacity((1.0 - phase) * 0.34);
        ell(px, py, 1.0 + phase * 1.4, 1.0 + phase * 1.4, "#f0efe8");
    }
    opacity(1.0);

    // The hidden rubber-band boost, made visible as a radiant golden exhaust flame
    let flame = (boost - 1.0) * 16.0;
    if flame > 0.5 {
        let flick = flame * (0.85 + 0.25 * sin(t * 42.0 + (idx as f64) * 1.9));
        let fx = x + bx * 4.6;
        let fy = y + by * 4.6;
        additive(true);
        radial_glow(fx + bx * 1.8, fy + by * 1.8, 3.2 + flick * 0.45, "rgba(255,190,45,0.75)", "rgba(255,110,15,0.0)");
        tri(fx - nx * 1.6, fy - ny * 1.6, fx + nx * 1.6, fy + ny * 1.6, fx + bx * (2.2 + flick), fy + by * (2.2 + flick), "#ff9e24");
        tri(fx - nx * 0.85, fy - ny * 0.85, fx + nx * 0.85, fy + ny * 0.85, fx + bx * (1.2 + flick * 0.6), fy + by * (1.2 + flick * 0.6), "#fff6c2");
        additive(false);
    }

    // Crisp colorful Mario Kart SVG rotating cleanly along the stadium track
    let kw = 14.0;
    let kh = kw / 1.4491;
    draw_frame(art, 0, 0, 1, 1, x - kw * 0.5, y - kh * 0.5, kw, kh, false, heading);
}

fn gap_x(gap: f64) -> f64 { 148.0 - min(gap, LAP / 2) * 116.0 / (LAP / 2) }

export "rubber-banding" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let pull = number_control("pull", 0.6);
    if pull != w.pull { clock.started = false; }  // replay the race from the start with the new pull
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World { pull: pull, .. }; }
    for i in steps {
        tick(Input {});
        race_step(pull);
    }

    draw_meadow();
    draw_track(sim_time());

    var lead = 0.0;
    var last = 1e9;
    for k in w.karts {
        lead = max(lead, k.s);
        last = min(last, k.s);
    }
    for k, i in w.karts {
        let x, y, heading = track(k.s, LANES[i]);
        draw_kart(x, y, heading, KART_ART[i], k.boost, i, sim_time());
    }

    // Sleek position progress & pack-spread gap bar along the top
    round_rect(4.5, 2.0, 151.0, 11.5, 3.5, "rgba(11,14,26,0.86)");
    label("PACK", 8.0, 5.6, "#9aa6c4", 3.5);
    // Rail track background & active pack spread span
    round_rect(31.0, 6.7, 118.0, 2.2, 1.0, "#242a40");
    let x_last = gap_x(lead - last);
    round_rect(x_last, 6.7, 148.0 - x_last, 2.2, 1.0, "rgba(255,255,255,0.75)");
    // Color-coded kart position pips (Leader pinned on the right)
    for k, i in w.karts {
        let mx = gap_x(lead - k.s);
        ell(mx, 7.8, 3.0, 3.0, "#ffffff");
        ell(mx, 7.8, 2.2, 2.2, PAINT[i]);
    }
}
