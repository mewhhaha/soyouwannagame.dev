namespace ledge_grab_lesson;
import stage;
import kit;
import std;
import math;

let RUN = 62.0;
let JUMP = 185.0;
let GRAVITY = 420.0;
let FLOOR = 92.0;
let WALL = 100.0;       // left face of the block
let TOP = 52.0;         // its top, the ledge
let CLIMB = 0.5;        // seconds a climb takes
let HANG = 0.7;         // seconds the replay hangs before it climbs

let LEVEL = [Solid { 0, FLOOR, 160, 8 }, Solid { WALL, TOP, 60, 48 }];

struct World {
    hero: Body = Body { x: 14, y: FLOOR },
    mode: i64 = 0,          // 0 free, 1 hanging, 2 climbing
    timer: f64 = 0,         // time in the current mode
    hang_x: f64 = 0, hang_y: f64 = 0,
    age: f64 = 0,
    mark_x: f64 = 0, mark_y: f64 = 0, mark_age: f64 = 9,
}
var w = World {};

fn solid_at(x: f64, y: f64) -> bool {
    for s in LEVEL {
        if x >= s.x && x < s.x + s.w && y >= s.y && y < s.y + s.h { return true; }
    }
    return false;
}

// The two probes sit at the front of the head, one just above the other. Both are drawn,
// and both are tested every frame.
fn probe_high(h: Body) -> f64, f64 { return h.x + h.facing * (h.w / 2 + 2), h.y - h.h - 3; }
fn probe_low(h: Body) -> f64, f64 { return h.x + h.facing * (h.w / 2 + 2), h.y - h.h + 3; }

// The replay runs at the wall, jumps, hangs for a moment and then climbs. Without the grab it
// slides down the wall and tries again.
fn replay(world: World) -> Input {
    let h = world.hero;
    if world.mode == 1 { return Input { x: 1, y: if world.timer > HANG { -1.0 } else { 0.0 } }; }
    if world.mode == 2 { return Input {}; }
    if h.ground && h.y < FLOOR - 1 { return Input { x: if world.timer > 0.6 { 0.0 } else { 1.0 } }; }
    return Input { x: 1, jump: h.ground && h.x > 66 };
}

fn step(ctrl: Pad, grab: bool) {
    var h .= w.hero;
    w.age += STEP;
    w.timer += STEP;
    if w.mode == 1 {
        // Hanging: nothing moves. Up climbs, down lets go.
        h.vx = 0;
        h.vy = 0;
        if ctrl.y < -0.5 { w.mode = 2; w.timer = 0; }
        else if ctrl.y > 0.5 { w.mode = 0; w.timer = 0; h.vy = 40; }
        return;
    }
    if w.mode == 2 {
        // Climbing: up the wall first, then over the edge, along a fixed path.
        let t = clamp(w.timer / CLIMB, 0.0, 1.0);
        let up = clamp(t / 0.65, 0.0, 1.0);
        let over = clamp((t - 0.65) / 0.35, 0.0, 1.0);
        h.y = w.hang_y + (TOP - w.hang_y) * up;
        h.x = w.hang_x + h.facing * 11.0 * over;
        if t >= 1 { w.mode = 0; w.timer = 0; h.ground = true; h.vy = 0; h.vx = 0; }
        return;
    }
    h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
    if ctrl.jump_pressed && h.ground { h.vy = -JUMP; }
    h.vy += GRAVITY * STEP;
    move_body(h, LEVEL[..], STEP);
    // The rule: falling, pushing toward the wall, the upper probe in open air and the lower
    // one inside the block. Then the hands have just passed the ledge.
    let ax, ay = probe_high(h);
    let bx, by = probe_low(h);
    if grab && !h.ground && h.vy > 0 && ctrl.x * h.facing > 0 && !solid_at(ax, ay) && solid_at(bx, by) {
        w.mode = 1;
        w.timer = 0;
        // Snap the hands to the ledge and the body to the wall.
        h.x = WALL - h.w / 2;
        h.y = TOP + h.h + 2;
        w.hang_x = h.x;
        w.hang_y = h.y;
        h.vx = 0;
        h.vy = 0;
        w.mark_x = bx;
        w.mark_y = TOP;
        w.mark_age = 0;
    }
    w.mark_age += STEP;
}

export "ledge-grab" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let grab = toggle("grab");
    let show = toggle("probes");
    let steps, reset = advance(time, dt, 7.0);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)), grab);
        if w.hero.y > 130 || (w.hero.ground && w.hero.y < FLOOR - 1 && w.timer > 1.2) { w = World {}; }
    }

    draw_image("bg/palace.webp");
    draw_solids(LEVEL[..], "sandstone");
    let h = w.hero;
    if w.mode == 0 {
        draw_body(h, "acrobat");
    } else {
        let frame = if w.mode == 1 { REACH } else if w.timer / CLIMB < 0.65 { REACH } else { TUCK };
        actor(h.x, h.y, frame, 2, "base", "acrobat", h.facing < 0);
    }

    if show {
        let ax, ay = probe_high(h);
        let bx, by = probe_low(h);
        // A probe in open air is green, a probe inside the block is red.
        let a_hit = solid_at(ax, ay);
        let b_hit = solid_at(bx, by);
        ring(ax, ay, 2.6, if a_hit { RED } else { MOSS });
        ring(bx, by, 2.6, if b_hit { RED } else { MOSS });
        if a_hit { ell(ax, ay, 1.8, 1.8, RED); }
        if b_hit { ell(bx, by, 1.8, 1.8, RED); }
        line(ax, ay + 2.5, bx, by - 2.5, WHITE);
    }
    if w.mark_age < 0.6 {
        opacity(1 - w.mark_age / 0.6);
        ring(w.mark_x, w.mark_y, 2 + 9 * w.mark_age, GOLD);
        opacity(1);
    }
    signal_jump(clock.prev.jump);
}
