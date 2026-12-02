namespace bullet_hell_hitbox_lesson;
import stage;
import kit;
import std;
import math;

let FLY = 70.0;         // pixels per second
let FOCUS_FLY = 28.0;   // holding focus slows the ship down
let DOT = 1.0;          // radius of the real hitbox
let SHOT = 2.0;         // radius of a bullet
let GRAZE = 7.0;        // closer than this without a hit is a graze
let SAFE = 1.0;         // seconds of blinking after a hit
let LIFE = 3.2;         // seconds before a bullet leaves the screen
let BOSS_X = 80.0;
let BOSS_Y = 15.0;

// Two spirals turning in opposite directions. Each arm fires one bullet every `every` seconds.
struct Spiral { arms: i64, every: f64, spin: f64, speed: f64 }
let SPIRALS = [Spiral { arms: 5, every: 0.1, spin: 1.4, speed: 36 },
               Spiral { arms: 6, every: 0.15, spin: -0.87, speed: 27 }];

struct Spark { x: f64 = 0, y: f64 = 0, age: f64 = 9 }
struct World {
    x: f64 = 80, y: f64 = 84, focus: bool = false,
    safe: f64 = 0, hits: i64 = 0, grazes: i64 = 0,
    sparks: Spark[12] = [Spark {}; 12], grazed: i64[64] = [-1; 64],
    mx: f64 = 0, my: f64 = 0,
}
var w = World {};

// The pattern is already in full swing when the replay starts.
fn pattern_time() -> f64 { sim_time() + 3.0 }

// Every bullet in the air at time t, with an id that never repeats.
fn each_bullet<F>(t: f64) {
    for s, si in SPIRALS {
        let first = ceil((t - LIFE) / s.every) as i64;
        let last = floor(t / s.every) as i64;
        for k in first..last + 1 {
            let fired = k * s.every;
            let reach = s.speed * (t - fired);
            for arm in s.arms {
                let a = PI / 2 + s.spin * fired + 2 * PI * arm / s.arms;
                F(BOSS_X + cos(a) * reach, BOSS_Y + sin(a) * reach, (k * 8 + arm) * 2 + si, si);
            }
        }
    }
}

// The trick: a bullet only counts when it reaches a 2 px dot at the centre of the ship.
// Switched off, the whole 14 × 13 sprite is the hitbox.
fn touches(bx: f64, by: f64, x: f64, y: f64, tiny: bool) -> bool {
    if tiny {
        return hypot(bx - x, by - y) < SHOT + DOT;
    }
    return hypot(bx - clamp(bx, x - 7, x + 7), by - clamp(by, y - 7, y + 6)) < SHOT;
}

// The replay pilot weaves the way practised players do: it only keeps bullets off the dot.
fn pilot() -> Input {
    let t = pattern_time();
    var nearest = 99.0;
    each_bullet(t) { bx, by, id, si => nearest = min(nearest, hypot(bx - w.x, by - w.y)); };
    let focus = nearest < 16;
    let speed = if focus { FOCUS_FLY } else { FLY };
    let home_x = 80 + 36 * sin(t * 0.55);
    var best = 1e9;
    var pick = Input {};
    for dir in 9 {
        let dx = (dir % 3 - 1) as f64;
        let dy = (dir / 3 - 1) as f64;
        let len = max(1.0, hypot(dx, dy));
        var cost = if dx == w.mx && dy == w.my { 0.0 } else { 0.6 };
        for ahead in 1..4 {
            let x = clamp(w.x + dx / len * speed * ahead * 0.08, 8, 152);
            let y = clamp(w.y + dy / len * speed * ahead * 0.08, 40, 94);
            cost += 0.02 * abs(x - home_x) + 0.04 * abs(y - 68);
            each_bullet(t + ahead * 0.08) { bx, by, id, si =>
                let d = hypot(bx - x, by - y);
                if d < 3.5 { cost += 60; } else if d < 4.5 { cost += 4.5 - d; }
            };
        }
        if cost < best {
            best = cost;
            pick = Input { x: dx, y: dy, action: focus };
        }
    }
    w.mx = pick.x;
    w.my = pick.y;
    return pick;
}

fn step(ctrl: Pad, tiny: bool) {
    w.focus = ctrl.action;
    let speed = if w.focus { FOCUS_FLY } else { FLY };
    let len = max(1.0, hypot(ctrl.x, ctrl.y));
    w.x = clamp(w.x + ctrl.x / len * speed * STEP, 8, 152);
    w.y = clamp(w.y + ctrl.y / len * speed * STEP, 40, 94);
    w.safe = max(0.0, w.safe - STEP);
    for &s in w.sparks { s.age += STEP; }
    each_bullet(pattern_time()) { bx, by, id, si =>
        if w.safe <= 0 && touches(bx, by, w.x, w.y, tiny) {
            w.hits += 1;
            w.safe = SAFE;
        } else if hypot(bx - w.x, by - w.y) < GRAZE && w.grazed[id % 64] != id {
            // A near miss scores once per bullet.
            w.grazed[id % 64] = id;
            w.grazes += 1;
            w.sparks[w.grazes % 12] = Spark { bx, by, 0 };
        }
    };
}

fn ship(x: f64, y: f64, hurt: bool) {
    let body = if hurt { RED } else { STONE };
    quad(x - 7, y + 4, x - 2, y - 3, x + 2, y - 3, x + 7, y + 4, if hurt { RED } else { STONE2 });
    rect(x - 7, y + 3, 2, 3, SKY);
    rect(x + 5, y + 3, 2, 3, SKY);
    quad(x, y - 7, x + 2.5, y + 2, x, y + 5, x - 2.5, y + 2, body);
    ell(x, y - 1.5, 1, 2, SKY);
    rect(x - 1, y + 5, 2, 1 + (sim_time() * 30) % 2, SUN);
}

export "bullet-hell-hitbox" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let tiny = toggle("tiny");
    let steps, reset = advance(time, dt, 6.0);
    if reset { w = World {}; }
    for i in steps {
        let replay = if playing() { Input {} } else { pilot() };
        step(tick(replay), tiny);
    }
    let t = pattern_time();

    rect(0, 0, W, H, "#0b0a1c");
    for i in 36 {
        let fast = i % 3 == 0;
        let sy = (i * 37 + t * (if fast { 24 } else { 9 })) % 100;
        rect((i * 53) % 160, sy, 1, if fast { 2 } else { 1 }, if fast { STONE2 } else { LINE });
    }
    opacity(0.5 + 0.2 * sin(t * 6));
    ring(BOSS_X, BOSS_Y, 9, MAG);
    opacity(1);
    draw_prop("crystal", BOSS_X - 7, BOSS_Y - 9, 14, 18);

    let blink = w.safe > 0 && (w.safe * 12) as i64 % 2 == 0;
    opacity(if blink { 0.3 } else { 1.0 });
    ship(w.x, w.y, w.safe > SAFE - 0.15);
    opacity(1);
    // Bullets are drawn over the ship, so you can see them cross its wings.
    each_bullet(t) { bx, by, id, si =>
        ell(bx, by, SHOT, SHOT, if si == 0 { MAG } else { SKY });
        ell(bx, by, 1, 1, WHITE);
    };
    if tiny {
        opacity(if w.focus { 1.0 } else { 0.55 });
        ring(w.x, w.y, if w.focus { 3.5 } else { 2.5 }, if w.focus { WHITE } else { RED });
        opacity(1);
        ell(w.x, w.y, DOT, DOT, WHITE);
    } else {
        dash_box(w.x - 7, w.y - 7, 15, 14, RED, 2);
    }
    for s in w.sparks {
        if s.age < 0.25 {
            let r = 2 + s.age * 16;
            opacity(1 - s.age / 0.25);
            line(s.x - r, s.y, s.x + r, s.y, GOLD);
            line(s.x, s.y - r, s.x, s.y + r, GOLD);
            opacity(1);
        }
    }
    if w.safe > SAFE - 0.2 {
        opacity((w.safe - SAFE + 0.2) * 1.2);
        rect(0, 0, W, H, RED);
        opacity(1);
        ring(w.x, w.y, 4 + (SAFE - w.safe) * 60, RED);
    }
    // Hits so far in red, grazes in gold.
    for i in min(w.hits, 12) { rect(3 + i * 4, 3, 3, 3, RED); }
    rect(157 - min(w.grazes, 60) as f64, 3, min(w.grazes, 60) as f64, 2, GOLD);
}
