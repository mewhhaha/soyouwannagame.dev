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

// A dance floor of light tiles. Each one lifts and lights as something passes over it.
fn floor_tiles(gx: f64, gy: f64) {
    let inks = ["#6d5cc4", "#4f4aa6", "#7d63d2", "#4a62b8"];
    for i in 160 {
        let x = i % 16 * 10 + 5.0;
        let y = i / 16 * 10 + 5.0;
        let slow = clamp(1 - hypot(x - w.followers[0].x, y - w.followers[0].y) / 17, 0.0, 1.0);
        let fast = clamp(1 - hypot(x - w.followers[1].x, y - w.followers[1].y) / 17, 0.0, 1.0);
        let goal = clamp(1 - hypot(x - gx, y - gy) / 15, 0.0, 1.0);
        let up = 1.8 * max(goal, max(slow, fast));
        shape3(BLOCK, x, y, -3 + up, 9.4, 9.4, 6, inks[(i % 16 * 3 + i / 16 * 5) % 7 % 4], GRAIN);
    }
}

fn drone(f: Follower, z: f64, c: const u8[:], coat: const u8[:]) {
    shape3(DRUM, f.x, f.y, z - 1.8, 9, 9, 1.2, "#20264a", METAL);
    shape3(BALL, f.x, f.y, z, 10, 10, 8, coat);
    hoop3(f.x, f.y, z, 6.6, 0.8, c, NEON);
    shape3(BALL, f.x, f.y, z + 3.8, 3.6, 3.6, 1.8, c, NEON);
}

export "lerp" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let timed = toggle("fixed");
    scene3(time, 0, 1.0, 0.98, "#0c0a24", "#1a1440", 80, 49, 0, 420);
    // The pointer is on the screen. The chase happens on the floor under it.
    let mx = clamp(pick3(0, px, py, 5), 6.0, 154.0);
    let my = clamp(pick3(1, px, py, 5), 6.0, 94.0);
    let now = floor(time * TICKS) as i64;
    if w.tick < 0 || now < w.tick || now - w.tick > 3 * TICKS || timed != w.timed {
        // Replay the last three seconds; anything older has long faded out of the followers.
        let start = max(0, now - 3 * TICKS);
        let x, y = goal(start as f64 / TICKS, mx, my, hover);
        w = World { tick: start, timed: timed,
                    followers: [Follower { fps: 20, x: x, y: y, .. }, Follower { fps: 144, x: x, y: y, .. }] };
    }
    while w.tick < now {
        w.tick += 1;
        let gx, gy = goal(w.tick as f64 / TICKS, mx, my, hover);
        for &f in w.followers {
            if w.tick % (TICKS / f.fps) != 0 { continue; }
            let step = 1.0 / f.fps;
            f.x = follow(f.x, gx, step, timed);
            f.y = follow(f.y, gy, step, timed);
            f.trail[f.head] = [f.x, f.y, w.tick as f64];
            f.head = (f.head + 1) % TRAIL;
        }
    }

    let gx, gy = goal(time, mx, my, hover);
    let inks = ["#ff6fa5", "#5cc8ff"];
    let slow = w.followers[0];
    let fast = w.followers[1];
    night3(0.62);
    floor_tiles(gx, gy);
    shape3(BLOCK, 80, 50, -9, 172, 112, 8, "#2a2856", METAL);
    for s in 2 {
        shape3(BLOCK, 80, -4 + s * 108.0, -2, 168, 1.2, 1.2, "#8f7bff", NEON);
        shape3(BLOCK, -3 + s * 166.0, 50, -2, 1.2, 108, 1.2, "#8f7bff", NEON);
    }

    // The target.
    let spin = time * 1.6;
    shape3(GEM, gx, gy, 9 + sin(time * 3), 4.6, 4.6, 7, "#ffd65c", NEON, spin);
    hoop3(gx, gy, 2.6, 8.4, 0.5, "#ffd65c", NEON);
    for k in 4 {
        let a = spin * 0.5 + k * PI / 2;
        rod3(gx + 7 * cos(a), gy + 7 * sin(a), 2.6, gx + 10.4 * cos(a), gy + 10.4 * sin(a), 2.6, 0.5, "#ffd65c", NEON);
    }
    torch3(gx, gy, 14, 0, PI, 24, "#ffc85c", 0.7);
    torch3(slow.x, slow.y, 12, 0, PI, 26, "#ff4f92", 1.0);
    torch3(fast.x, fast.y, 12, 0, PI, 26, "#3aa8ff", 1.0);

    // One bead per update: sparse at 20 fps, a near-solid line at 144 fps.
    for f, k in w.followers {
        for e in f.trail {
            let age = (w.tick - e[2]) / TICKS;
            if age > SHOWN { continue; }
            let size = (if k == 0 { 4.6 } else { 2.4 }) * (1 - age / SHOWN);
            shape3(GEM, e[0], e[1], if k == 0 { 6.5 } else { 5.5 }, size, size, size, inks[k], NEON);
        }
    }
    let gap = hypot(slow.x - fast.x, slow.y - fast.y);
    if gap > 3 { rod3(slow.x, slow.y, 7, fast.x, fast.y, 7, 0.22, "#ffffff", NEON); }
    drone(slow, 8, inks[0], "#ffd3e2");
    drone(fast, 7, inks[1], "#d6f0ff");
    finish3();

    round_rect(28, 88, 104, 9.6, 2.4, "rgba(8,8,28,0.88)");
    ell(34, 92.8, 1.7, 1.7, inks[0]);
    label("20 FPS", 38, 90.4, inks[0], 5);
    ell(65, 92.8, 1.7, 1.7, inks[1]);
    label("144 FPS", 69, 90.4, inks[1], 5);
    label("APART", 101, 91, "#a9acd6", 4);
    label_number(gap, 0, 128, 90.4, if gap > 1.5 { "#ffd65c" } else { "#8dffc0" }, 5, 2);
}
