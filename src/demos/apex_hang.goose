namespace apex_hang_lesson;
import stage;
import kit;
import std;
import math;

let HANG_SPEED = 40.0;   // below this vertical speed, a held jump counts as "at the top"
let RUN = 60.0;
let JUMP = 150.0;
let GRAVITY = 420.0;
let TOP = 74.0;
let PILLAR = 82.0;       // the pillar's left edge; its top is 20 px above the start ledge
let LEVEL = [Solid { -40, TOP, 90, 26 }, Solid { PILLAR, TOP - 20, 12, 46 }, Solid { 118, TOP, 90, 26 }];

// The feet every third step of the latest jump, gold where the half gravity applied.
struct Dot { x: f64 = 0, y: f64 = 0, hang: bool = false }

struct World {
    hero: Body = Body { x: 14, y: TOP },
    age: f64 = 0,      // seconds since the world started
    rest: f64 = 0,     // seconds spent standing on the pillar
    dots: Dot[48] = [Dot {}; 48], count: i64 = 0, ticks: i64 = 0,
}
var w = World {};

// The last landing or miss. It outlives a respawn so the miss stays on screen.
struct Mark { x: f64 = 0, y: f64 = 0, age: f64 = 9, ok: bool = false }
var mark = Mark {};

// The apex hang: near the top of a held jump, gravity pulls half as hard.
fn hang_applies(vy: f64, holding: bool, enabled: bool) -> bool {
    return enabled && holding && abs(vy) < HANG_SPEED;
}

fn on_pillar(h: Body) -> bool {
    return h.ground && h.x > PILLAR - 5 && h.x < PILLAR + 17;
}

// The replay runs off the ledge holding right and jump, waits on the pillar, then hops on.
fn replay(world: World) -> Input {
    let h = world.hero;
    if on_pillar(h) {
        return Input { x: 0, jump: world.rest > 0.4 };
    }
    if h.ground && h.x < 50 {
        return Input { x: if world.age < 0.3 { 0.0 } else { 1.0 }, jump: h.x >= 42 };
    }
    return Input { x: 1, jump: !h.ground };
}

fn step(ctrl: Pad, enabled: bool) {
    var h .= w.hero;
    h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
    if ctrl.jump_pressed && h.ground {
        h.vy = -JUMP;
        w.count = 0;
        w.ticks = 0;
    }
    let hang = hang_applies(h.vy, ctrl.jump, enabled);
    h.vy += GRAVITY * (if hang { 0.5 } else { 1.0 }) * STEP;
    let was_ground = h.ground;
    move_body(h, LEVEL[..], STEP);
    if !h.ground && w.ticks % 3 == 0 && w.count < 48 {
        w.dots[w.count] = Dot { h.x, h.y, hang };
        w.count += 1;
    }
    w.ticks += 1;
    // Green ring on landing on the pillar top, red where the runner hits its side.
    if on_pillar(h) && !was_ground { mark = Mark { h.x, h.y, 0, true }; }
    if h.wall != 0 && !h.ground && mark.age > 1 { mark = Mark { h.x + 5 * h.wall, h.y - 11, 0, false }; }
    w.rest = if on_pillar(h) { w.rest + STEP } else { 0.0 };
    mark.age += STEP;
    w.age += STEP;
    if h.x > 172 { h.x -= 200; }
    if h.y > 140 { w = World { age: 1 }; }
}

export "apex-hang" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let enabled = toggle("hang");
    let steps, reset = advance(time, dt, 3.4);
    if reset {
        w = World {};
        mark = Mark {};
    }
    for i in steps {
        step(tick(replay(w)), enabled);
    }

    draw_image("bg/belfry.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.2)");
    draw_solids(LEVEL[..], "snow");
    grad_rect(0, 35, W, 65, "rgba(45,28,93,0)", "rgba(97,36,101,0.27)");
    flurries(time);
    // The pillar's top edge, the height the jump has to stay above.
    line(PILLAR - 30, TOP - 19.5, PILLAR, TOP - 19.5, MAG, 2, 2);
    for i in w.count {
        let d = w.dots[i];
        rect(d.x - 0.75, d.y - 0.75, 1.5, 1.5, if d.hang { SUN } else { WHITE });
    }
    draw_body(w.hero, "climber");
    if mark.age < 1 {
        opacity(1 - mark.age);
        ring(mark.x, mark.y, 3 + 8 * mark.age, if mark.ok { MOSS } else { RED });
        opacity(1);
    }
    signal_jump(clock.prev.jump);
}
