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

fn bullseye(x: f64, y: f64, flash: bool) {
    ell(x + 1, y + 2, TARGET_R, TARGET_R, "rgba(0,0,0,0.35)");
    ell(x, y, TARGET_R, TARGET_R, if flash { WHITE } else { "#f1e6cf" });
    ell(x, y, 3.5, 3.5, if flash { WHITE } else { RED });
    ell(x, y, 2, 2, if flash { WHITE } else { "#f1e6cf" });
    ell(x, y, 1, 1, if flash { GOLD } else { RED });
}

export "aim-assist" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let cone = number_control("assist", 8) * PI / 180;
    let aim = atan2(py - GUN_Y, px - GUN_X);
    if time < last_time || time - last_time > 0.5 { shots = [Shot {}; 8]; }
    last_time = time;
    let newest = floor(time / EVERY) as i64;
    for k in newest - 7..newest + 1 {
        if k < 0 || shots[k % 8].k == k { continue; }
        var ax, ay = auto_pointer(k * EVERY);
        if hover { ax = px; ay = py; }
        shots[k % 8] = fire(k, atan2(ay - GUN_Y, ax - GUN_X), cone);
    }

    draw_image("bg/reactor.webp");
    save();
    clip_sector(GUN_X, GUN_Y, aim, 2 * cone, RANGE);
    opacity(0.22);
    rect(0, 0, W, H, GOLD);
    restore();
    opacity(0.5);
    for side in [-1.0, 1.0] {
        let ex, ey = along(aim + side * cone, RANGE);
        line(GUN_X, GUN_Y, ex, ey, GOLD);
    }
    line(GUN_X, GUN_Y, px, py, WHITE, 1, 3);
    opacity(1);

    for i in 3 {
        var flash = false;
        for s in shots {
            let since = time - s.k * EVERY - s.hit_at;
            if s.k >= 0 && s.hit == i && since >= 0 && since < 0.15 { flash = true; }
        }
        let tx, ty = target(i, time);
        bullseye(tx, ty, flash);
    }
    for s in shots {
        let age = time - s.k * EVERY;
        if s.k < 0 || age < 0 { continue; }
        let colour = if s.gift { GOLD } else { WHITE };
        if age >= s.hit_at {
            let hx, hy = along(s.angle, BARREL + SPEED * s.hit_at);
            if age - s.hit_at < 0.2 { ring(hx, hy, 3 + 40 * (age - s.hit_at), colour); }
            continue;
        }
        let d = BARREL + SPEED * age;
        if s.gift {
            // Where the shot would have gone without help.
            let ax, ay = along(s.aim, BARREL);
            let bx, by = along(s.aim, d);
            opacity(0.6);
            line(ax, ay, bx, by, MAG, 1, 2);
            opacity(1);
        }
        let tx, ty = along(s.angle, d - 7);
        let x, y = along(s.angle, d);
        line(tx, ty, x, y, colour);
        ell(x, y, 1.3, 1.3, colour);
    }

    // The turret and the reticle. The reticle turns gold while a target sits in the cone.
    let unused, picked = magnetise(aim, time, cone);
    let armed = picked >= 0;
    ell(GUN_X, GUN_Y + 1, 8, 6, "rgba(0,0,0,0.35)");
    ell(GUN_X, GUN_Y, 7, 7, STONE2);
    save();
    translate(GUN_X, GUN_Y);
    rotate(aim);
    rect(0, -1.5, BARREL + 1, 3, STONE);
    restore();
    ell(GUN_X, GUN_Y, 3.5, 3.5, STONE);
    let mx, my = along(aim, BARREL + 2);
    if time - newest * EVERY < 0.04 { cross(mx, my, SUN, 3); }
    ring(px, py, 3, if armed { GOLD } else { WHITE });
    cross(px, py, if armed { GOLD } else { WHITE }, 5);

    // Finished shots: gold hits needed magnetism, white hits did not, dark ones missed.
    for s in shots {
        let age = time - s.k * EVERY;
        if s.k < 0 || age < min(s.hit_at, 0.8) { continue; }
        rect(3 + (newest - s.k) * 5, 3, 4, 4, if s.hit < 0 { INK } else if s.gift { GOLD } else { WHITE });
    }
}
