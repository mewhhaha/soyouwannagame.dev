namespace landing_shadow_lesson;
import stage;
import std;
import math;

// A camera above and in front of the course, tilted down. World units; y is up.
let PITCH = 0.45;
let CAM_Y = 80.0;
let CAM_Z = -150.0;
let FOCAL = 220.0;
let HALF = 10.0;      // platforms are 20 × 20
let THICK = 6.0;
let HOP = 1.5;        // seconds per hop: stand, then fly
let FLIGHT = 0.95;
let ARC = 14.0;       // how far each jump bows above a straight line

struct Platform { x: f64, z: f64, top: f64 }
let PLATFORMS = [Platform { x: -48, z: 8, top: 6 }, Platform { x: 0, z: 62, top: 24 },
                 Platform { x: 6, z: 14, top: 4 }, Platform { x: 48, z: 40, top: 14 }];
let ROUTE = [0, 1, 3, 2];
let FAR_TO_NEAR = [1, 3, 2, 0];

// Perspective: turn into the camera's frame, then divide by depth.
fn project(p: f64[3]) -> f64[3] {
    let dy = p[1] - CAM_Y;
    let dz = p[2] - CAM_Z;
    let depth = dz * cos(PITCH) - dy * sin(PITCH);
    let up = dy * cos(PITCH) + dz * sin(PITCH);
    let s = FOCAL / depth;
    return [80 + p[0] * s, 70 - up * s, s];
}

fn face(a: f64[3], b: f64[3], c: f64[3], d: f64[3], colour: const u8[:]) {
    let pa = project(a);
    let pb = project(b);
    let pc = project(c);
    let pd = project(d);
    quad(pa[0], pa[1], pb[0], pb[1], pc[0], pc[1], pd[0], pd[1], colour);
}

fn cut(a: f64[3], b: f64[3], c: f64[3], d: f64[3]) {
    let pa = project(a);
    let pb = project(b);
    let pc = project(c);
    let pd = project(d);
    clip_out_quad(pa[0], pa[1], pb[0], pb[1], pc[0], pc[1], pd[0], pd[1]);
}

fn draw_platform(p: Platform) {
    let x0 = p.x - HALF;
    let x1 = p.x + HALF;
    let z0 = p.z - HALF;
    let z1 = p.z + HALF;
    let y0 = p.top - THICK;
    let y1 = p.top;
    face([x0, y1, z0], [x1, y1, z0], [x1, y0, z0], [x0, y0, z0], DIRT);
    if x0 > 0 { face([x0, y1, z0], [x0, y1, z1], [x0, y0, z1], [x0, y0, z0], DIRT2); }
    if x1 < 0 { face([x1, y1, z0], [x1, y1, z1], [x1, y0, z1], [x1, y0, z0], DIRT2); }
    face([x0, y1, z0], [x1, y1, z0], [x1, y1, z1], [x0, y1, z1], "#ffe59f");
    face([x0, y1, z0], [x1, y1, z0], [x1, y1 - 1.6, z0], [x0, y1 - 1.6, z0], "#ed932d");
    for i in 4 {
        let px = x0 + 1.8 + 5 * i;
        let dot = project([px, y0 + 2.2, z0]);
        ell(dot[0], dot[1], dot[2] * 0.75, dot[2] * 0.75, "#ffbc60");
    }
    let a = project([x0, y1, z0]);
    let b = project([x1, y1, z0]);
    line(a[0], a[1], b[0], b[1], "#fff3cf");
}

// Where the hero is `t` seconds into the loop, and how fast it is rising.
fn hero_at(t: f64) -> f64[3], f64 {
    let leg = floor(t / HOP) as i64 % 4;
    let a = PLATFORMS[ROUTE[leg]];
    let b = PLATFORMS[ROUTE[(leg + 1) % 4]];
    let u = clamp((t % HOP - (HOP - FLIGHT)) / FLIGHT, 0.0, 1.0);
    let y = mix_value(a.top, b.top, u) + ARC * 4 * u * (1 - u);
    let rising = if u > 0 && u < 1 { (b.top - a.top + ARC * 4 * (1 - 2 * u)) / FLIGHT } else { 0.0 };
    return [mix_value(a.x, b.x, u), y, mix_value(a.z, b.z, u)], rising;
}

// The landing shadow's one question: looking straight down from the hero, what is the
// highest surface? Returns that platform, or -1 for the ground.
fn surface_below(p: f64[3]) -> i64 {
    var best = -1;
    for s, i in PLATFORMS {
        let under = abs(p[0] - s.x) <= HALF && abs(p[2] - s.z) <= HALF && s.top <= p[1] + 0.01;
        if under && (best < 0 || s.top > PLATFORMS[best].top) { best = i; }
    }
    return best;
}

// A dark disc on that surface, smaller and fainter the higher the hero is.
// On a platform it is trimmed at the edges, so it never hangs in the air.
fn shadow(p: f64[3], below: i64) {
    let floor_y = if below < 0 { 0.0 } else { PLATFORMS[below].top };
    let fade = clamp(1 - (p[1] - floor_y) / 80, 0.45, 1.0);
    let r = 6.5 * fade;
    save();
    if below >= 0 {
        let s = PLATFORMS[below];
        let x0 = s.x - HALF;
        let x1 = s.x + HALF;
        let z0 = s.z - HALF;
        let z1 = s.z + HALF;
        let y = s.top;
        cut([x0 - 9, y, z0 - 9], [x0, y, z0 - 9], [x0, y, z1 + 9], [x0 - 9, y, z1 + 9]);
        cut([x1, y, z0 - 9], [x1 + 9, y, z0 - 9], [x1 + 9, y, z1 + 9], [x1, y, z1 + 9]);
        cut([x0 - 9, y, z0 - 9], [x1 + 9, y, z0 - 9], [x1 + 9, y, z0], [x0 - 9, y, z0]);
        cut([x0 - 9, y, z1], [x1 + 9, y, z1], [x1 + 9, y, z1 + 9], [x0 - 9, y, z1 + 9]);
    }
    let near = project([p[0] - r, floor_y, p[2] - r]);
    let far = project([p[0] + r, floor_y, p[2] + r]);
    opacity(0.3 + 0.4 * fade);
    ell((near[0] + far[0]) / 2, (near[1] + far[1]) / 2, (far[0] - near[0]) / 2, (near[1] - far[1]) / 2, INK);
    restore();
}

fn draw_hero(p: f64[3], rising: f64, t: f64) {
    let screen = project(p);
    let leg = floor(t / HOP) as i64 % 4;
    let left = PLATFORMS[ROUTE[(leg + 1) % 4]].x < PLATFORMS[ROUTE[leg]].x;
    let pose = if rising != 0 { air_pose(rising) } else if t % HOP < 0.12 { LAND } else { STAND };
    actor(screen[0], screen[1], pose, 14 * screen[2] / 12, "base", "courier-tail", left);
}

export "landing-shadow" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let t = time % (4 * HOP);
    let hero, rising = hero_at(t);
    let below = if toggle("shadow") { surface_below(hero) } else { -2 };

    // Ground: a checkerboard far below the platforms.
    draw_image("bg/sunmeadow.webp");
    grad_rect(0, 13, W, 87, "#a9e676", "#338735");
    opacity(0.45);
    for i in 14 {
        for j in 14 {
            if (i + j) % 2 == 0 { continue; }
            let x = -140.0 + i * 20;
            let z = -40.0 + j * 20;
            face([x, 0, z], [x + 20, 0, z], [x + 20, 0, z + 20], [x, 0, z + 20], "#9fd550");
        }
    }
    opacity(1);
    if below == -1 { shadow(hero, below); }

    // Far to near, so nearer platforms cover farther ones. The hero goes just before the
    // first platform wholly in front of it, and the shadow right after the platform it is on.
    var drawn = false;
    for k in FAR_TO_NEAR {
        let p = PLATFORMS[k];
        if !drawn && p.z + HALF < hero[2] {
            draw_hero(hero, rising, t);
            drawn = true;
        }
        draw_platform(p);
        if below == k { shadow(hero, below); }
    }
    if !drawn { draw_hero(hero, rising, t); }
}
