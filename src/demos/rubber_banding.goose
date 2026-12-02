namespace rubber_banding_lesson;
import stage;
import kit;
import std;
import math;

let LOOP = 8.0;
let R = 28.0;                     // radius of the bends, on the centre line
let LAP = 144.0 + 2 * PI * R;     // two 72 px straights and two half circles
let NORM = 80.0;                  // a gap this big (a quarter lap) earns the full boost
let BASE = [80.0, 75.0, 70.0, 66.0, 62.0];
let LANES = [-3.5, 3.5, -3.5, 3.5, -3.5];
let PAINT = [RED, SUN, SKY, MOSS, PINK];

struct Kart { s: f64 = 0, boost: f64 = 1 }
struct World { pull: f64 = -1, karts: Kart[5] = [Kart { s: 30 }, Kart { s: 26 }, Kart { s: 20 }, Kart { s: 16 }, Kart { s: 10 }] }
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

fn draw_track() {
    let pieces = 64;
    for k in pieces {
        let a = k * LAP / pieces;
        let b = a + LAP / pieces + 0.6;  // overlap a little so no seams show
        ribbon(a, b, -8, 8, "#4b4a57");
        let kerb = if k % 2 == 0 { RED } else { WHITE };
        ribbon(a, b, 7, 8.5, kerb);
        ribbon(a, b, -8.5, -7, kerb);
    }
    for r in 7 {
        for c in 2 {
            rect(73 + c, 76 + 2 * r, 1, 2, if (r + c) % 2 == 0 { WHITE } else { INK });
        }
    }
}

fn kart(x: f64, y: f64, heading: f64, paint: const u8[:], boost: f64) {
    save();
    translate(x, y);
    rotate(heading);
    ell(0.5, 1.3, 4.6, 3, "rgba(0,0,0,0.35)");
    // The hidden boost, made visible as an exhaust flame.
    let flame = (boost - 1) * 14;
    if flame > 0.5 { quad(-4, -1.2, -4 - flame, 0, -4, 1.2, -4, 1.2, GOLD); }
    rect(-4, -3, 2, 1, INK);
    rect(-4, 2, 2, 1, INK);
    rect(2, -3, 2, 1, INK);
    rect(2, 2, 2, 1, INK);
    ell(0, 0, 4, 2.4, paint);
    ell(-0.7, 0, 1.4, 1.4, WHITE);
    restore();
}

fn gap_x(gap: f64) -> f64 { 150 - min(gap, LAP / 2) * 140 / (LAP / 2) }

export "rubber-banding" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let pull = number_control("pull", 0.6);
    if pull != w.pull { clock.started = false; }  // replay the race from the start with the new pull
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World { pull: pull, .. }; }
    for i in steps {
        tick(Input {});
        race_step(pull);
    }

    artwork("clearing");
    draw_track();
    var lead = 0.0;
    var last = 1e9;
    for k in w.karts {
        lead = max(lead, k.s);
        last = min(last, k.s);
    }
    for k, i in w.karts {
        let x, y, heading = track(k.s, LANES[i]);
        kart(x, y, heading, PAINT[i], k.boost);
    }
    // The gap bar: the leader sits at the right end, half a lap behind it at the left end.
    rect(8, 3, 146, 7, "rgba(14,15,38,0.85)");
    rect(gap_x(lead - last), 6, 150 - gap_x(lead - last), 1, WHITE);
    for k, i in w.karts { rect(gap_x(lead - k.s) - 1, 4, 2, 5, PAINT[i]); }
}
