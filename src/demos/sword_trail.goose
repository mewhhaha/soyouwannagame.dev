namespace sword_trail_lesson;
import stage;
import std;
import math;

// A weapon trail is a ribbon. Every game frame, remember where the blade's base and tip are.
// Keep the last N of those pairs. Draw a quad between each pair and the next, and make it fainter
// toward the oldest, so the ribbon fades out behind the blade.
// The catch is that a fast swing moves a long way each frame. Straight quads between frames then
// make a fan of flat pieces. So draw a smooth curve through the stored points (a Catmull-Rom
// spline) and cut the ribbon along that curve instead.

let FPS = 60.0;
let LOOP = 220;        // frames in the whole animation
let CAP = 64;          // the most points the history can hold
let SHOULDER_X = 60.0;
let SHOULDER_Y = 46.0;
let ARM = 8.0;         // the hand is this far from the shoulder
let BASE = 12.0;       // the ribbon starts this far along the blade from the hand
let BLADE = 36.0;      // length of the blade from the hand
let DEG = PI / 180.0;

// The ribbon fades by changing colour toward the background, in 64 steps, so each piece can be
// drawn solid. Pieces are drawn oldest first and overlap a little, so no seams show between them.
// Each step is a colour string like "#5fb4ff", built once into these two tables.
let STEPS = 64;
var body_tints: u8[448] = [0; 448];
var edge_tints: u8[448] = [0; 448];
var tints_ready = false;

fn hex_digit(n: i64) -> u8 { if n < 10 { return (48 + n) as u8; } return (87 + n) as u8; }

fn make_tints(table: u8[:], r: f64, g: f64, b: f64, amount: f64) {
    // The background colour is #0f1030.
    for i in STEPS {
        let u = amount * i / (STEPS - 1.0);
        let c = [15 + (r - 15) * u, 16 + (g - 16) * u, 48 + (b - 48) * u];
        table[i * 7] = 35;
        for k in 3 {
            let v = c[k] as i64;
            table[i * 7 + 1 + 2 * k] = hex_digit(v / 16);
            table[i * 7 + 2 + 2 * k] = hex_digit(v % 16);
        }
    }
}

struct Blade { bx: f64 = 0, by: f64 = 0, tx: f64 = 0, ty: f64 = 0 }
var history: Blade[64] = [Blade {}; 64];   // a ring: frame f lives at f % 64
var last = -1;                             // the newest frame stored

fn ease(x: f64) -> f64 { let c = clamp(x, 0.0, 1.0); return c * c * (3 - 2 * c); }

// The blade's angle in degrees in each frame, 0 is pointing right and 90 is down.
// Two quick slashes with slow, plain movement around them.
fn angle_at(f: i64) -> f64 {
    if f < 40 { return mix_value(20.0, -140.0, ease(f / 40.0)); }
    if f < 47 { return mix_value(-140.0, 55.0, (f - 40) / 7.0); }       // slash one, seven frames
    if f < 90 { return mix_value(55.0, 45.0, (f - 47) / 43.0); }
    if f < 97 { return mix_value(45.0, -140.0, (f - 90) / 7.0); }       // slash two, seven frames
    if f < 150 { return mix_value(-140.0, -130.0, (f - 97) / 53.0); }
    if f < 190 { return mix_value(-130.0, 20.0, ease((f - 150) / 40.0)); }
    return 20.0;
}

// Where the blade is in a frame.
fn blade_at(f: i64) -> Blade {
    let a = angle_at(f % LOOP) * DEG;
    let hx = SHOULDER_X + ARM * cos(a);
    let hy = SHOULDER_Y + ARM * sin(a);
    return Blade { hx + BASE * cos(a), hy + BASE * sin(a), hx + BLADE * cos(a), hy + BLADE * sin(a) };
}

// Keep the history up to date. When the clock jumps (the timeline is scrubbed, or the demo
// restarts), rebuild it from the animation instead of trusting what was stored.
fn update_history(frame: i64) {
    if last < 0 || frame < last || frame - last > CAP {
        for k in CAP {
            let f = frame - CAP + 1 + k;
            if f >= 0 { history[f % CAP] = blade_at(f); }
        }
    } else {
        for k in frame - last { history[(last + 1 + k) % CAP] = blade_at(last + 1 + k); }
    }
    last = frame;
}

// The point `i` frames before the newest, kept inside what has really been stored.
fn stored(frame: i64, i: i64, count: i64) -> Blade {
    let k = clamp(i, 0, count - 1);
    return history[max(frame - (count - 1) + k, 0) % CAP];
}

fn catmull(p0: f64, p1: f64, p2: f64, p3: f64, t: f64) -> f64 {
    return 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t * t * t);
}

// One piece of ribbon, from the base and tip of one moment to the next. It starts a little
// behind `a` (by `overlap`), so it covers the join with the piece before it.
fn piece(a: Blade, b: Blade, fade: f64, overlap: f64) {
    let shade = clamp(floor(fade * STEPS), 0.0, STEPS - 1.0) as i64;
    let bx = a.bx - overlap * (b.bx - a.bx);
    let by = a.by - overlap * (b.by - a.by);
    let tx = a.tx - overlap * (b.tx - a.tx);
    let ty = a.ty - overlap * (b.ty - a.ty);
    quad(bx, by, tx, ty, b.tx, b.ty, b.bx, b.by, body_tints[shade * 7..shade * 7 + 7]);
    // A brighter edge along the tip side.
    quad(mix_value(bx, tx, 0.7), mix_value(by, ty, 0.7), tx, ty, b.tx, b.ty,
         mix_value(b.bx, b.tx, 0.7), mix_value(b.by, b.ty, 0.7), edge_tints[shade * 7..shade * 7 + 7]);
}

fn draw_trail(frame: i64, count: i64, smooth_it: bool) {
    let n = count - 1;
    for i in n {
        let a = stored(frame, i, count);
        let b = stored(frame, i + 1, count);
        if !smooth_it {
            // Straight quads, one flat piece per frame.
            piece(a, b, pow((i + 0.5) / n, 1.4), 0.06);
        } else {
            // Curve through four stored points, cut into small steps between a and b.
            let before = stored(frame, i - 1, count);
            let after = stored(frame, i + 2, count);
            let steps = 8;
            var from = a;
            for j in steps {
                let t = (j + 1.0) / steps;
                let to = Blade {
                    catmull(before.bx, a.bx, b.bx, after.bx, t), catmull(before.by, a.by, b.by, after.by, t),
                    catmull(before.tx, a.tx, b.tx, after.tx, t), catmull(before.ty, a.ty, b.ty, after.ty, t),
                };
                piece(from, to, pow((i + (j + 0.5) / steps) / n, 1.4), 0.35);
                from = to;
            }
        }
    }
}

// A stand-in knight: a cloak, a round helmet with a plume, and an arm along the blade.
fn knight(a: f64) {
    ell(SHOULDER_X + 1, 85, 17, 3, "rgba(0,0,0,.4)");
    rect(SHOULDER_X - 8, 70, 6, 15, "#2a2d5c");
    rect(SHOULDER_X + 2, 70, 6, 15, "#2a2d5c");
    rect(SHOULDER_X - 10, 46, 20, 25, "#3f6fd0");
    rect(SHOULDER_X - 10, 62, 20, 3, "#ffda83");
    ell(SHOULDER_X, 38, 8, 8, "#c9cfee");
    rect(SHOULDER_X - 8, 37, 16, 2, "#1b1d3a");
    ell(SHOULDER_X - 8, 31, 3.5, 5, "#ff5d6c");
    let hx = SHOULDER_X + ARM * cos(a);
    let hy = SHOULDER_Y + ARM * sin(a);
    line(SHOULDER_X, SHOULDER_Y, hx, hy, "#c9cfee");
    ell(hx, hy, 2.4, 2.4, "#c9cfee");
}

export "sword-trail" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !tints_ready {
        make_tints(body_tints[..], 95, 180, 255, 0.8);
        make_tints(edge_tints[..], 234, 248, 255, 0.95);
        tints_ready = true;
    }
    let count = clamp(floor(number_control("length", 22) + 0.5), 3.0, 63.0) as i64;
    let smooth_it = toggle("smooth");
    let frame = floor(time * FPS) as i64;
    update_history(frame);

    rect(0, 0, W, H, "#0f1030");
    ell(138, 26, 12, 12, "#1d2152");
    rect(0, 85, W, 15, "#191b45");
    rect(0, 85, W, 1, "#34388a");

    draw_trail(frame, count, smooth_it);
    knight(angle_at(frame % LOOP) * DEG);

    // The blade on top of its own trail.
    let now = history[frame % CAP];
    line(now.bx, now.by, now.tx, now.ty, "#ffffff");
    line(now.bx, now.by + 0.5, now.tx, now.ty + 0.5, "#c9cfee");

    // The stored points: where the tip was in each of the last frames.
    for i in count {
        let p = stored(frame, i, count);
        ell(p.tx, p.ty, 0.7, 0.7, "#ffd447");
    }

    label("points stored", 4, 4, "#8d93b8", 4.5);
    label_number(count, 0, 43, 4, WHITE, 4.5);
    label(if smooth_it { "curve" } else { "straight" }, 156, 4, if smooth_it { MINT } else { PINK }, 4.5, 2.0);
}
