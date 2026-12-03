namespace invincibility_frames_lesson;
import stage;
import kit;
import std;
import math;

// After a hit the knight is pushed away and cannot be hurt again for a short while. The
// flicker only shows that window to the player; the rule is a timer that blocks damage.

let RUN = 52.0;
let JUMP = 140.0;
let GRAVITY = 420.0;
let LOOP = 6.0;
let HEARTS = 5;
let LEVEL = [Solid { 0, 78, 160, 22 }, Solid { -10, 0, 10, 100 }, Solid { 160, 0, 10, 100 }];

struct World {
    hero: Body = Body { x: 18, y: 78, w: 10, h: 22 },
    hp: i64 = 5,
    safe: f64 = 0,       // seconds of invulnerability left
    stun: f64 = 0,       // seconds the stick is ignored after a hit
    hurt: f64 = 9,       // seconds since the last hit, for the spark
    dead: f64 = 0,
    ex: f64 = 112,       // the patrolling blob
    edir: f64 = -1,
    t: f64 = 0,
}
var w = World {};

// Walk straight at the blob, hop once, walk back. Hits come from the blob walking into us.
fn replay() -> Input {
    let t = w.t;
    if t < 0.3 { return Input { x: 0.0 }; }
    if t < 3.4 { return Input { x: 1 }; }
    if t < 4.6 { return Input { x: -1 }; }
    return Input { x: 1 };
}

fn step(ctrl: Pad, rule: bool, window: f64) {
    var h .= w.hero;
    w.t += STEP;
    w.hurt += STEP;
    w.safe = max(0.0, w.safe - STEP);
    w.stun = max(0.0, w.stun - STEP);

    // The blob patrols the middle of the floor.
    w.ex += w.edir * 40 * STEP;
    if w.ex < 64 { w.edir = 1; }
    if w.ex > 142 { w.edir = -1; }

    if w.hp <= 0 {
        w.dead += STEP;
        h.vx = 0;
        if w.dead > 1.4 { w = World {}; return; }
    } else if w.stun <= 0 {
        h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
        if ctrl.jump_pressed && h.ground { h.vy = -JUMP; }
    }
    h.vy += GRAVITY * STEP;
    move_body(h, LEVEL[..], STEP);

    // Contact damage. With the rule on, a hit starts the timer and nothing can hurt us until it ends.
    let touching = h.x + 5 > w.ex - 8 && h.x - 5 < w.ex + 8 && h.y > 66;
    if touching && w.hp > 0 && (w.safe <= 0 || !rule) {
        w.hp -= 1;
        w.hurt = 0;
        w.stun = 0.22;
        if rule { w.safe = window; }
        let away = if h.x < w.ex { -1.0 } else { 1.0 };
        h.vx = away * 80;
        h.vy = -90;
    }
}

fn heart(x: f64, y: f64, full: bool) {
    let c = if full { RED } else { "#3a2030" };
    ell(x - 1.6, y, 2.2, 2.2, c);
    ell(x + 1.6, y, 2.2, 2.2, c);
    quad(x - 3.6, y + 0.8, x + 3.6, y + 0.8, x, y + 5, x, y + 5, c);
}

fn blob(x: f64, t: f64) {
    let squash = 1 + 0.08 * sin(t * 9);
    opacity(0.45);
    ell(x, 78, 10, 2, "#000000");
    opacity(1);
    for k in 5 {
        let a = -PI + PI * (k + 0.5) / 5;
        let bx = x + cos(a) * 7;
        let by = 72 + sin(a) * 6 / squash;
        quad(bx - 1.6, by + 2, bx + 1.6, by + 2, bx + cos(a) * 3.5, by + sin(a) * 3.5 - 1, bx + cos(a) * 3.5, by + sin(a) * 3.5 - 1, PINK);
    }
    ell(x, 72, 8, 6 * squash, "#b0307a");
    ell(x, 71, 6, 4 * squash, MAG);
    rect(x - 4, 69, 2, 3, WHITE);
    rect(x + 2, 69, 2, 3, WHITE);
    rect(x - 3, 70, 1, 2, INK);
    rect(x + 3, 70, 1, 2, INK);
}

export "invincibility-frames" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let rule = toggle("frames");
    let flicker = toggle("flicker");
    let window = number_control("window", 1.0);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()), rule, window);
    }

    artwork("cave");
    opacity(0.5);
    rect(0, 0, 160, 100, "#0b1024");
    opacity(1);
    ledge(0, 78, 160, 22);

    blob(w.ex, w.t);

    let h = w.hero;
    // The flicker: drawn on one slice of a short cycle and skipped on the next.
    let shown = w.safe <= 0 || !flicker || ((w.safe / 0.06) as i64) % 2 == 0;
    let pose = if w.hurt < 0.3 { BRACE } else if !h.ground { air_pose(-h.vy) } else if abs(h.vx) > 4 { walk(w.t * abs(h.vx) / 50.0) } else { STAND };
    opacity(0.45);
    ell(h.x, 78, 7, 1.5, "#000000");
    opacity(1);
    if w.hp <= 0 {
        opacity(max(0.0, 1 - w.dead / 1.2));
        actor(h.x, h.y - 6 * min(1.0, w.dead * 3), LAND, 2, "base", "knight", h.facing < 0);
        opacity(1);
    } else if shown {
        actor(h.x, h.y, pose, 2, "base", "knight", h.facing < 0);
    }

    // A ring where the hit landed.
    if w.hurt < 0.18 {
        let u = w.hurt / 0.18;
        opacity(1 - u);
        ring(h.x, h.y - 11, 4 + 12 * u, WHITE);
        opacity(1);
    }

    // Health, and the invulnerable timer under it.
    for i in HEARTS {
        heart(28 + i * 9, 8, i < w.hp);
    }
    rect(24, 16, 46, 3, "#1b2036");
    if w.safe > 0 { rect(24, 16, 46 * w.safe / window, 3, SUN); }
    signal_jump(clock.prev.jump);
}
