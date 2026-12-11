namespace rubber_banding_lesson;
import stage;
import diorama;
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

    if !diorama::begin(diorama::MEADOW, "meshes/meadow.png") { return; }

    var lead = 0.0;
    var last = 1e9;
    for k in w.karts {
        lead = max(lead, k.s);
        last = min(last, k.s);
    }
    for k, i in w.karts {
        let x, y, heading = track(k.s, LANES[i]);
        diorama::actor_at(x-80, y-55, heading, i, 1.0, k.s, 0.0);
    }
    diorama::render(diorama::MEADOW,time,0,0,-3,0.12*sin(time*0.49),0.90,159,0.62);
    for k,i in w.karts {
        let x,y,heading = track(k.s, LANES[i]);
        let length = 28*(k.boost-1);
        if length>0.25 {
            for j in 5 {
                let d = 4.5+length*(j+1)/5.0;
                diorama::puff(x-80-d*cos(heading),y-55-d*sin(heading),1.5,1.86-j*0.25,0.98-0.18*j,7);
            }
        }
    }

    diorama::finish();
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
