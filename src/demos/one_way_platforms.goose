namespace one_way_platforms_lesson;
import stage;
import kit;
import std;
import math;

let RUN = 62.0;
let JUMP = 185.0;
let GRAVITY = 420.0;
let FLOOR = 92.0;

let GROUND = [Solid { -40, FLOOR, 240, 8 }];
// Two thin platforms. Their tops are 28 and 56 px above the next level down.
let LOW = Solid { 20, 64, 70, 4 };
let HIGH = Solid { 70, 36, 70, 4 };
let BOTH = [GROUND[0], LOW, HIGH];

struct World {
    hero: Body = Body { x: 10, y: FLOOR },
    visited: bool = false,   // the replay has stood on the high platform this lap
    rest: f64 = 0,           // seconds spent standing on the high platform
    mark_x: f64 = 0, mark_y: f64 = 0, mark_age: f64 = 9, mark_kind: i64 = 0,
}
var w = World {};

fn on_top(h: Body, p: Solid) -> bool {
    return h.ground && abs(h.y - p.y) < 0.5 && h.x > p.x && h.x < p.x + p.w;
}

// The replay: jump up through the low platform, then the high one, drop back down through the
// high one, and walk off the low platform's edge to start again.
fn replay(world: World) -> Input {
    let h = world.hero;
    if !h.ground {
        // Hold down just long enough to fall out of the high platform.
        return Input { y: if world.visited && h.vy > 0 && h.y < 46 { 1.0 } else { 0.0 } };
    }
    var goal = 50.0;
    if on_top(h, LOW) { goal = if world.visited { 200.0 } else { 80.0 }; }
    if on_top(h, HIGH) { goal = 80.0; }
    let off = goal - h.x;
    let walk = if abs(off) <= 1.5 { 0.0 } else if off > 0 { 1.0 } else { -1.0 };
    let ready = walk == 0 && abs(h.vx) < 1;
    if on_top(h, HIGH) {
        return Input { x: walk, y: if ready && world.rest > 0.6 { 1.0 } else { 0.0 } };
    }
    return Input { x: walk, jump: ready };
}

// Which side of a platform's top the feet are on: negative above it, positive below.
fn side(y: f64, p: Solid) -> f64 { return y - p.y; }

fn step(ctrl: Pad, oneway: bool, check: bool) {
    var h .= w.hero;
    h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
    if ctrl.jump_pressed && h.ground { h.vy = -JUMP; }
    h.vy += GRAVITY * STEP;
    let was = h.y;     // where the feet were last frame
    if oneway {
        move_body(h, GROUND[..], STEP);
        for p in [LOW, HIGH] {
            let inside_x = h.x + h.w / 2 > p.x && h.x - h.w / 2 < p.x + p.w;
            // The rule: only a falling body, whose feet were above the top last frame, lands.
            // Holding down turns it off, so you fall through.
            let lands = h.vy >= 0 && ctrl.y < 0.5 && (!check || was <= p.y + 0.001);
            if lands && overlaps(h, p) {
                if was > p.y + 0.5 {
                    // Without the "last frame" test, a body that is already inside gets thrown up.
                    w.mark_x = h.x; w.mark_y = p.y; w.mark_age = 0; w.mark_kind = 2;
                }
                h.y = p.y;
                h.vy = 0;
                h.ground = true;
            } else if inside_x && side(was, p) * side(h.y, p) < 0 && w.mark_age > 0.3 {
                // Feet crossed the top without landing: a clean pass through.
                w.mark_x = h.x; w.mark_y = p.y; w.mark_age = 0; w.mark_kind = 1;
            }
        }
    } else {
        // Solid from every side: the head stops on the underside.
        move_body(h, BOTH[..], STEP);
        if h.ceiling { w.mark_x = h.x; w.mark_y = h.y - h.h; w.mark_age = 0; w.mark_kind = 0; }
    }
    if h.y >= FLOOR - 0.01 { w.visited = false; }
    if on_top(h, HIGH) { w.visited = true; w.rest += STEP; } else { w.rest = 0; }
    w.mark_age += STEP;
    if h.x > 172 { h.x -= 200; }
    if h.x < -28 { h.x += 200; }
}

export "one-way-platforms" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let oneway = toggle("on");
    let check = toggle("check");
    let steps, reset = advance(time, dt, 12.0);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)), oneway, check);
    }

    draw_image("bg/belfry.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.2)");
    draw_solids(GROUND[..], "sandstone");
    for p in [LOW, HIGH] {
        ledge(p.x, p.y, p.w, p.h, "sandstone");
        // The top edge is what the rule tests the feet against.
        if oneway { line(p.x, p.y + 0.5, p.x + p.w, p.y + 0.5, MOSS, 2, 2); }
    }
    draw_body(w.hero, "rogue");

    if w.mark_age < 0.8 {
        opacity(1 - w.mark_age / 0.8);
        if w.mark_kind == 1 {
            ring(w.mark_x, w.mark_y, 3 + 10 * w.mark_age, MOSS);
        } else {
            ring(w.mark_x, w.mark_y, 2 + 8 * w.mark_age, RED);
        }
        opacity(1);
    }
    signal_jump(clock.prev.jump);
}
