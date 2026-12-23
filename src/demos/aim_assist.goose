namespace aim_assist_lesson;
import stage;
import std;
import math;

let GUN_X = 80.0;
let GUN_Y = 92.0;
let BARREL = 9.0;
let EVERY = 0.25;      // seconds between shots
let SPEED = 150.0;     // shot speed in pixels per second
let RANGE = 120.0;
let TARGET_R = 5.0;
let ANCHORS = [[40.0, 46.0], [80.0, 28.0], [124.0, 46.0]];

fn target(i: i64, t: f64) -> f64, f64 {
    let a = t * (0.5 + 0.13 * i) + i * 2.1;
    return ANCHORS[i][0] + 9 * cos(a), ANCHORS[i][1] + 5 * sin(a * 1.3);
}

// A point `d` pixels from the turret in direction `angle`.
fn along(angle: f64, d: f64) -> f64, f64 {
    return GUN_X + cos(angle) * d, GUN_Y + sin(angle) * d;
}

// Where the page's pointer drifts when nobody is pointing.
fn auto_pointer(t: f64) -> f64, f64 {
    return 80 + cos(t * 0.7) * 52, 50 + sin(t * 1.1) * 26;
}

// Bullet magnetism. As a shot leaves the barrel, look for a target inside a narrow cone around
// the aim. If one is there, send the shot straight at it instead.
fn magnetise(aim: f64, t: f64, cone: f64) -> f64, i64 {
    var best = -1;
    var best_off = cone;
    for i in 3 {
        let tx, ty = target(i, t);
        let off = abs(angle_delta(aim, atan2(ty - GUN_Y, tx - GUN_X)));
        if off <= best_off && hypot(tx - GUN_X, ty - GUN_Y) < RANGE {
            best = i;
            best_off = off;
        }
    }
    if best < 0 { return aim, -1; }
    let tx, ty = target(best, t);
    return atan2(ty - GUN_Y, tx - GUN_X), best;
}

// A fired shot. `gift` marks shots that only hit because magnetism turned them.
struct Shot { k: i64 = -1, aim: f64 = 0, angle: f64 = 0, gift: bool = false, hit: i64 = -1, hit_at: f64 = 9 }
var shots = [Shot {}; 8];
var last_time = -1.0;

// Follow a shot fired at time t until it reaches a target or leaves the range.
fn flight(t: f64, angle: f64) -> i64, f64 {
    for n in 1..96 {
        let age = n / 120.0;
        let x, y = along(angle, BARREL + SPEED * age);
        for i in 3 {
            let tx, ty = target(i, t + age);
            if hypot(x - tx, y - ty) < TARGET_R + 1 { return i, age; }
        }
    }
    return -1, 9.0;
}

fn fire(k: i64, aim: f64, cone: f64) -> Shot {
    let t = k * EVERY;
    let angle, picked = magnetise(aim, t, cone);
    let hit, hit_at = flight(t, angle);
    let plain, plain_at = flight(t, aim);
    return Shot { k: k, aim: aim, angle: angle, gift: hit >= 0 && plain < 0, hit: hit, hit_at: hit_at };
}

// A practice yard at dusk, walled with sandbags and crates.
fn yard(time: f64) {
    shape3(BLOCK, 80, 50, -4, 420, 330, 5, "#5b5a80", GRAIN);
    for i in 70 {
        let x = i % 10 * 17 + 3.0;
        let y = i / 10 * 17 - 3.0;
        shape3(BLOCK, x, y, -1.4, 16.6, 16.6, 2.6, if scenic_seed(i) < 0.5 { "#a79ac6" } else { "#978bb9" }, GRAIN);
    }
    for i in 34 {
        let x = -2 + i % 17 * 10.2 + i / 17 * 5;
        shape3(ROUND, x, -1, 2 + i / 17 * 3.4, 10, 6, 3.8, "#a99b86", GRAIN);
    }
    for i in 6 {
        let x = 14 + i * 26.0;
        rod3(x, -5, 0, x, -5, 19, 0.8, "#3b3c5c", METAL);
        shape3(ROUND, x, -4, 19, 8, 3, 3, "#3b3c5c", METAL);
        shape3(BLOCK, x, -2.3, 19, 6.6, 0.6, 1.8, "#ffd89a", NEON);
    }
    for i in 7 {
        let s = if i % 2 == 0 { 5.0 } else { 155.0 };
        let y = 14 + i * 12.0;
        shape3(BLOCK, s, y, 4, 9, 9, 9, "#96704c", GRAIN, 0.1 * i);
        shape3(BLOCK, s, y, 8.4, 9.4, 1.6, 0.8, "#c9a06c", 0, 0.1 * i);
    }
}

// A balloon-tyred practice robot with a target on its chest.
fn dummy(x: f64, y: f64, time: f64, i: i64, flash: bool) {
    let lean = 0.16 * sin(time * 2 + i * 2);
    let coat = if flash { "#ffffff" } else { "#f6ead2" };
    shape3(BALL, x, y, 2.6, 6.6, 6.6, 5.6, "#343a5e", METAL);
    push3(x, y, 5, 0, 0.5, lean, 1.15);
    shape3(ROUND, 0, 0, 5, 11, 5, 10, coat);
    for k in 3 {
        shape3(DRUM, 0, 2.7 + k * 0.25, 5, 8.6 - k * 2.9, 8.6 - k * 2.9, 0.5, if k % 2 == 0 { "#ef4b57" } else { "#fff6e4" }, 0, 0, PI / 2);
    }
    shape3(ROUND, 0, 0, 12.6, 7, 5, 5, coat);
    for s in 2 { shape3(BALL, s * 2.8 - 1.4, 2.6, 12.8, 1.2, 0.8, 1.8, if flash { "#ff4a55" } else { "#27304f" }); }
    rod3(0, 0, 15, 0, 0, 17.4, 0.3, "#343a5e");
    shape3(BALL, 0, 0, 17.8, 1.8, 1.8, 1.8, "#ff6d5e", NEON);
    pop3();
}

export "aim-assist" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let cone = number_control("assist", 8) * PI / 180;
    scene3(time, 0, 0.92, 0.94, "#2a1d4c", "#5a3a68", 80, 47, 0, 420);
    // Aim at the spot on the ground under the pointer.
    let mx = pick3(0, px, py, 5);
    let my = pick3(1, px, py, 5);
    let aim = atan2(my - GUN_Y, mx - GUN_X);
    if time < last_time || time - last_time > 0.5 { shots = [Shot {}; 8]; }
    last_time = time;
    let newest = floor(time / EVERY) as i64;
    for k in newest - 7..newest + 1 {
        if k < 0 || shots[k % 8].k == k { continue; }
        var ax, ay = auto_pointer(k * EVERY);
        if hover { ax = px; ay = py; }
        let gx = pick3(0, ax, ay, 5);
        let gy = pick3(1, ax, ay, 5);
        shots[k % 8] = fire(k, atan2(gy - GUN_Y, gx - GUN_X), cone);
    }

    night3(0.66);
    yard(time);
    // The assist cone, lit on the ground. Any target it touches counts as aimed at.
    if cone > 0.001 { torch3(GUN_X, GUN_Y, 9, aim, cone, RANGE, "#ffc04a", 0.8); }
    torch3(GUN_X, GUN_Y, 16, 0, PI, 20, "#8fb8ff", 0.5);
    for side in [-1.0, 1.0] {
        let ex, ey = along(aim + side * cone, RANGE);
        rod3(GUN_X, GUN_Y, 0.8, ex, ey, 0.8, 0.2, "#ffc45c", NEON);
    }
    for i in 3 {
        var flash = false;
        for s in shots {
            let since = time - s.k * EVERY - s.hit_at;
            if s.k >= 0 && s.hit == i && since >= 0 && since < 0.13 { flash = true; }
        }
        let tx, ty = target(i, time);
        dummy(tx, ty, time, i, flash);
    }

    for s in shots {
        let age = time - s.k * EVERY;
        if s.k < 0 || age < 0 { continue; }
        let colour = if s.gift { "#ffcb45" } else { "#ffffff" };
        if age >= s.hit_at {
            let since = age - s.hit_at;
            let hx, hy = along(s.angle, BARREL + SPEED * s.hit_at);
            if since < 0.24 {
                for k in 7 {
                    let a = k * 0.9 + s.k;
                    let r = 2 + 34 * since;
                    let size = 2.6 * (1 - since / 0.24);
                    shape3(GEM, hx + cos(a) * r, hy + 3 + sin(a) * r * 0.4, 9 + sin(a) * r, size, size, size, colour, NEON);
                }
            }
            continue;
        }
        let d = BARREL + SPEED * age;
        let x, y = along(s.angle, d);
        let ux, uy = along(s.angle, max(BARREL, d - 10));
        rod3(ux, uy, 7, x, y, 7, 0.6, colour, NEON);
        shape3(BALL, x, y, 7, 2.6, 2.6, 2.6, colour, NEON);
        if s.gift {
            // Beads mark where the shot would have gone without help.
            let n = (d / 5) as i64;
            for k in 2..n {
                let bx, by = along(s.aim, k * 5.0);
                shape3(GEM, bx, by, 7, 1.2, 1.2, 1.2, "#ff5fd0", NEON);
            }
        }
    }

    // The gun. It recoils, and the reticle turns gold while a target sits in the cone.
    let unused, picked = magnetise(aim, time, cone);
    let armed = picked >= 0;
    let kick = max(0.0, 1 - (time - newest * EVERY) / 0.12) * 2;
    shape3(DRUM, GUN_X, GUN_Y, 1.4, 17, 17, 3, "#3c4270", METAL);
    push3(GUN_X, GUN_Y, 0, aim);
    shape3(ROUND, -kick, 0, 6, 10, 10, 7, "#5a7fd0");
    shape3(BLOCK, -kick, 0, 9.6, 5, 4, 1, "#ffcb45");
    for s in 2 { rod3(3 - kick, s * 4 - 2.0, 7, 12 - kick, s * 4 - 2.0, 7, 1.3, "#c9d2ea", METAL); }
    if time - newest * EVERY < 0.05 { shape3(GEM, 14, 0, 7, 8, 5, 5, "#fff0a8", NEON, time * 40); }
    pop3();
    let ink = if armed { "#ffcb45" } else { "#ffffff" };
    hoop3(mx, my, 5, 4.6, 0.4, ink, NEON);
    for k in 4 {
        let a = k * PI / 2;
        rod3(mx + 3 * cos(a), my + 3 * sin(a), 5, mx + 7 * cos(a), my + 7 * sin(a), 5, 0.36, ink, NEON);
    }
    finish3();

    // Finished shots: gold needed the help, white did not, dark ones missed.
    round_rect(3, 88, 48, 9, 2.2, "rgba(16,12,40,0.88)");
    for s in shots {
        let age = time - s.k * EVERY;
        if s.k < 0 || age < min(s.hit_at, 0.8) { continue; }
        let c = if s.hit < 0 { "#4a4672" } else if s.gift { "#ffcb45" } else { "#ffffff" };
        ell(9 + (newest - s.k) * 5.2, 92.5, 2, 2, c);
    }
}
