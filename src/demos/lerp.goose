namespace lerp_lesson;
import stage;
import std;
import math;

let TICKS = 720;        // ticks per second: both frame rates land exactly on this clock
let SPEED = -log(0.9) * 60.0;  // the per-second pull that equals 0.1 per frame at 60 fps
let TRAIL = 96;
let SHOWN = 0.6;        // seconds of trail to draw
let STOPS = [[26.0, 24.0], [134.0, 24.0], [134.0, 76.0], [26.0, 76.0]];

struct Follower { fps: i64, x: f64 = 0, y: f64 = 0, trail: f64[3][96] = [[0.0, 0.0, -1e9]; 96], head: i64 = 0 }
struct World { tick: i64 = -1, timed: bool = false,
               followers: Follower[2] = [Follower { fps: 20, .. }, Follower { fps: 144, .. }] }
var w = World {};

fn lerp(a: f64, b: f64, t: f64) -> f64 { a + (b - a) * t }

// One update of the follower. A fixed 0.1 is a tenth of the gap per frame, so more frames
// means more pull per second. 1 − exp(−speed × dt) gives the same pull per second at any rate.
fn follow(x: f64, target: f64, dt: f64, timed: bool) -> f64 {
    let fraction = if timed { 1 - exp(-SPEED * dt) } else { 0.1 };
    return lerp(x, target, fraction);
}

// The pointer, or without one a target that rests at a corner, then flicks to the next.
fn goal(t: f64, px: f64, py: f64, hover: bool) -> f64, f64 {
    if hover { return px, py; }
    let leg = floor(t / 1.5);
    let i = leg as i64 % 4;
    let u = ease_in_out(clamp((t - leg * 1.5 - 1.1) / 0.4, 0.0, 1.0));
    let a = STOPS[i];
    let b = STOPS[(i + 1) % 4];
    return lerp(a[0], b[0], u), lerp(a[1], b[1], u);
}

export "lerp" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let timed = toggle("fixed");
    let now = floor(time * TICKS) as i64;
    if w.tick < 0 || now < w.tick || now - w.tick > 3 * TICKS || timed != w.timed {
        // Replay the last three seconds; anything older has long faded out of the followers.
        let start = max(0, now - 3 * TICKS);
        let x, y = goal(start as f64 / TICKS, px, py, hover);
        w = World { tick: start, timed: timed,
                    followers: [Follower { fps: 20, x: x, y: y, .. }, Follower { fps: 144, x: x, y: y, .. }] };
    }
    while w.tick < now {
        w.tick += 1;
        let gx, gy = goal(w.tick as f64 / TICKS, px, py, hover);
        for &f in w.followers {
            if w.tick % (TICKS / f.fps) != 0 { continue; }
            let step = 1.0 / f.fps;
            f.x = follow(f.x, gx, step, timed);
            f.y = follow(f.y, gy, step, timed);
            f.trail[f.head] = [f.x, f.y, w.tick as f64];
            f.head = (f.head + 1) % TRAIL;
        }
    }

    draw_image("bg/cosmos.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.35)");
    let gx, gy = goal(time, px, py, hover);
    ring(gx, gy, 8, MAG, 2, 1.5);
    cross(gx, gy, MAG, 1);
    let inks = [PINK, SKY];
    for f, k in w.followers {
        // One dot per update: sparse at 20 fps, a near-solid line at 144 fps.
        for e in f.trail {
            let age = (w.tick - e[2]) / TICKS;
            if age > SHOWN { continue; }
            opacity(1 - age / SHOWN);
            rect(e[0] - 0.5, e[1] - 0.5, 1, 1, inks[k]);
        }
        opacity(1);
    }
    // The 20 fps follower is a ring and the 144 fps one a dot, so both show when they overlap.
    round_rect(42, 87, 76, 11, 3, "rgba(6,10,26,0.82)");
    ring(50, 92.5, 2.1, PINK);
    label("20 FPS", 55, 90, PINK, 5);
    ell(85, 92.5, 1.7, 1.7, SKY);
    label("144 FPS", 90, 90, SKY, 5);
    let slow = w.followers[0];
    ring(slow.x, slow.y, 5.4, INK);
    ring(slow.x, slow.y, 4.5, PINK);
    ring(slow.x, slow.y, 3.6, INK);
    let fast = w.followers[1];
    ell(fast.x, fast.y, 2.8, 2.8, INK);
    ell(fast.x, fast.y, 2, 2, SKY);
}
