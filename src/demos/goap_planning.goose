namespace goap_planning_lesson;
import stage;
import kit;
import std;
import math;

// The soldier is never told what to do. It is given a goal (the target is down) and a list of
// things it knows how to do. Each action says what must be true before it, and what it changes.
// A search over those actions finds the cheapest chain that reaches the goal. When the world
// changes under it, it searches again, and the plan changes with no script saying how.

let LOOP = 34.0;
let CYCLE = 8.5;          // seconds before the room is set up again
let FLOOR = 80.0;
let NACT = 7;
let NATOM = 9;
let NSTATE = 512;

// The facts the planner reasons about, one bit each.
let GUN = 0;              // a gun lies on the table
let ARMED = 1;
let COVER = 2;            // there is a crate to hide behind
let IN_COVER = 3;
let DOOR_SHUT = 4;
let DOOR_OPEN = 5;
let GRENADE = 6;          // a grenade sits on the shelf
let HAS_GRENADE = 7;
let DEAD = 8;             // the goal: the target is down

// The actions. Row by row, one per action: what must be true first (1) and what it does to
// each fact (1 makes it true, -1 makes it false, 0 leaves it).
let PRE = [
    1, 0, 0, 0, 0, 0, 0, 0, 0,     // get gun
    0, 0, 0, 0, 1, 0, 0, 0, 0,     // open door
    0, 0, 1, 0, 0, 0, 0, 0, 0,     // take cover
    0, 1, 0, 1, 0, 1, 0, 0, 0,     // cover fire
    0, 1, 0, 0, 0, 1, 0, 0, 0,     // shoot
    0, 0, 0, 0, 0, 0, 1, 0, 0,     // get grenade
    0, 0, 0, 0, 0, 1, 0, 1, 0,     // throw
];
let EFF = [
    -1, 1, 0, -1, 0, 0, 0, 0, 0,
    0, 0, 0, -1, -1, 1, 0, 0, 0,
    0, 0, 0, 1, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 1,
    0, 0, 0, -1, 0, 0, 0, 0, 1,
    0, 0, 0, -1, 0, 0, -1, 1, 0,
    0, 0, 0, -1, 0, 0, 0, -1, 1,
];
let COST = [2.0, 1.0, 2.0, 1.0, 4.0, 2.0, 6.0];
let WHERE = [40.0, 96.0, 64.0, 64.0, 92.0, 14.0, 88.0];     // where the soldier does it
let TAKES = [0.7, 0.6, 0.5, 0.8, 0.8, 0.6, 0.9];            // how long it takes
let NAMES = ["GET GUN", "OPEN DOOR", "TAKE COVER", "COVER FIRE", "SHOOT", "GRENADE", "THROW"];
let SCRIPT = [0, 1, 2, 3];

struct World {
    x: f64 = 24, stride: f64 = 0, face: f64 = 1.0, moving: bool = false,
    armed: bool = false, in_cover: bool = false, opened: bool = false,
    gun_gone: bool = false, grenade_gone: bool = false, has_grenade: bool = false,
    dead: bool = false, dead_at: f64 = 0,
    progress: f64 = 0,
    plan: i64[8] = [0;8], plan_len: i64 = 0, plan_for: i64 = -1, plan_cost: f64 = 0,
    step_i: i64 = 0,                   // where the fixed script has got to
    shot: f64 = 0, blast: f64 = 0,
    cycle: i64 = -1, since: f64 = 0,
}
var w = World {};
var hovering = -1;                      // which prop the pointer is over: 0 gun, 1 crate, 2 door, 3 grenade
var dist: f64[512] = [999.0;512];
var from_state: i64[512] = [0;512];
var from_act: i64[512] = [0;512];

fn bit(s: i64, k: i64) -> bool { return (s / (1 << k)) % 2 == 1; }

// ---- the planner ----

// Can action a be done in state s, and what state does it lead to?
fn applies(s: i64, a: i64) -> bool {
    for k in NATOM {
        if PRE[a * NATOM + k] == 1 && !bit(s, k) { return false; }
    }
    return true;
}

fn result(s: i64, a: i64) -> i64 {
    var n = s;
    for k in NATOM {
        let e = EFF[a * NATOM + k];
        if e == 1 && !bit(n, k) { n += 1 << k; }
        if e == -1 && bit(n, k) { n -= 1 << k; }
    }
    return n;
}

// Search the states reachable from `start` for the cheapest way to make DEAD true. Repeating
// the relaxation until nothing improves finds the cheapest chain, however it is ordered.
fn make_plan(start: i64) {
    for i in NSTATE { dist[i] = 999.0; }
    dist[start] = 0.0;
    for pass in 12 {
        var changed = false;
        for s in NSTATE {
            if dist[s] < 998.0 {
                for a in NACT {
                    if applies(s, a) {
                        let n = result(s, a);
                        if dist[s] + COST[a] < dist[n] {
                            dist[n] = dist[s] + COST[a];
                            from_state[n] = s;
                            from_act[n] = a;
                            changed = true;
                        }
                    }
                }
            }
        }
        if !changed { break; }
    }
    // Pick the cheapest goal state and walk its chain back to the start.
    var best = -1;
    for s in NSTATE {
        if bit(s, DEAD) && dist[s] < 998.0 && (best < 0 || dist[s] < dist[best]) { best = s; }
    }
    w.plan_len = 0;
    w.plan_cost = 0;
    if best < 0 { return; }
    w.plan_cost = dist[best];
    var chain: i64[8] = [0;8];
    var n = 0;
    var s = best;
    while s != start && n < 8 {
        chain[n] = from_act[s];
        n += 1;
        s = from_state[s];
    }
    for i in n { w.plan[i] = chain[n - 1 - i]; }
    w.plan_len = n;
}

// ---- the world ----

// What the room looks like this cycle: the first cycle is complete, then one thing goes missing.
fn gone(prop: i64) -> bool {
    if hovering == prop { return true; }
    if w.cycle == 1 && prop == 1 { return w.since > 3.4; }       // the crate
    if w.cycle == 2 && prop == 0 { return w.since > 0.3; }       // the gun
    if w.cycle == 3 && prop == 2 { return w.since > 1.6; }       // the door
    return false;
}

fn gun_here() -> bool { return !gone(0) && !w.gun_gone; }
fn cover_here() -> bool { return !gone(1); }
fn door_here() -> bool { return !gone(2); }
fn grenade_here() -> bool { return !gone(3) && !w.grenade_gone; }

// Everything the planner needs to know, as one number.
fn facts() -> i64 {
    var s = 0;
    if gun_here() { s += 1 << GUN; }
    if w.armed { s += 1 << ARMED; }
    if cover_here() { s += 1 << COVER; }
    if w.in_cover && cover_here() { s += 1 << IN_COVER; }
    if door_here() && !w.opened { s += 1 << DOOR_SHUT; }
    if !door_here() || w.opened { s += 1 << DOOR_OPEN; }
    if grenade_here() { s += 1 << GRENADE; }
    if w.has_grenade { s += 1 << HAS_GRENADE; }
    if w.dead { s += 1 << DEAD; }
    return s;
}

fn do_action(a: i64) {
    if a == 0 { w.armed = true; w.gun_gone = true; w.in_cover = false; }
    if a == 1 { w.opened = true; w.in_cover = false; }
    if a == 2 { w.in_cover = true; }
    if a == 3 { w.dead = true; w.shot = 0.22; }
    if a == 4 { w.dead = true; w.shot = 0.22; w.in_cover = false; }
    if a == 5 { w.has_grenade = true; w.grenade_gone = true; w.in_cover = false; }
    if a == 6 { w.dead = true; w.blast = 0.55; w.has_grenade = false; w.in_cover = false; }
    if w.dead { w.dead_at = sim_time(); }
}

fn step(planned: bool) {
    // A new cycle sets the room up again.
    let c = floor(sim_time() / CYCLE) as i64;
    if c != w.cycle {
        w = World {};
        w.cycle = c;
    }
    w.since = sim_time() - w.cycle * CYCLE;
    w.moving = false;
    if w.shot > 0 { w.shot -= STEP; }
    if w.blast > 0 { w.blast -= STEP; }
    if w.dead { return; }

    var act = -1;
    if planned {
        // Plan again whenever the facts are not the ones the plan was made for.
        let now = facts();
        if now != w.plan_for {
            make_plan(now);
            w.plan_for = now;
            w.progress = 0;
        }
        if w.plan_len > 0 { act = w.plan[0]; }
    } else {
        // The fixed script: the same four actions in the same order, whatever has happened.
        if w.step_i < 4 {
            act = SCRIPT[w.step_i];
            if !applies(facts(), act) { act = -2; }
        }
    }
    if act < 0 { return; }

    // Walk to where the action is done, then do it.
    let tx = WHERE[act];
    if abs(tx - w.x) > 1.0 {
        let dx = clamp(tx - w.x, -38.0 * STEP, 38.0 * STEP);
        w.x += dx;
        w.stride += abs(dx);
        w.face = if dx >= 0 { 1.0 } else { -1.0 };
        w.moving = true;
        w.progress = 0;
        return;
    }
    w.face = 1.0;
    w.progress += STEP / TAKES[act];
    if w.progress >= 1.0 {
        w.progress = 0;
        do_action(act);
        w.plan_for = -1;
        if !planned { w.step_i += 1; }
    }
}

// ---- the picture ----
let LANE = 50.0;                        // everyone walks along this line
// The things the pointer can take away: where each stands, and where that is on the screen.
let PROP_X = [40.0, 76.0, 103.0, 14.0];
let PROP_Z = [9.0, 6.0, 12.0, 12.0];
var prop_sx: f64[4] = [-99.0; 4];
var prop_sy: f64[4] = [-99.0; 4];

fn office(time: f64) {
    shape3(BLOCK, 80, 40, -3, 420, 320, 6, "#3b4560", GRAIN);
    for i in 66 {
        let x = 4 + (i % 11) * 15.2;
        let y = 20 + (i / 11) * 12.0;
        shape3(BLOCK, x, y, 0, 15, 11.8, 0.3, if (i % 11 + i / 11) % 2 == 0 { "#7382a8" } else { "#66749a" }, GRAIN);
    }
    // Back wall with windows over a city at night.
    shape3(BLOCK, 80, 12, 25, 260, 3, 52, "#5c6f8f", GRAIN);
    shape3(BLOCK, 80, 14, 2, 260, 2, 5, "#2f3a52");
    for i in 6 {
        let x = 2 + i * 31.0;
        shape3(BLOCK, x, 13.6, 29, 23, 1, 19, "#2b3650", METAL);
        shape3(BLOCK, x, 14.2, 29, 20.6, 1, 16.6, "#16224a");
        for k in 9 {
            let h = 3 + 9 * scenic_seed(i * 9 + k);
            shape3(BLOCK, x - 8.8 + k * 2.2, 14.6, 20.8 + h / 2, 1.9, 0.5, h, "#24356b");
            for q in 3 {
                if scenic_seed(i * 40 + k * 7 + q) > 0.45 && q * 2.6 + 1.5 < h { shape3(BLOCK, x - 8.8 + k * 2.2, 14.9, 22 + q * 2.6, 0.9, 0.4, 0.8, "#ffcf6b", NEON); }
            }
        }
        shape3(BLOCK, x, 15, 29, 0.9, 0.8, 18, "#2b3650", METAL);
    }
    // Desks along the back, each with a screen.
    for i in 3 {
        let x = [24, 62, 140][i];
        shape3(BLOCK, x, 24, 8, 22, 9, 1.2, "#c08a55", GRAIN);
        for k in 2 { shape3(BLOCK, x + (k * 2 - 1) * 10, 24, 4, 1.2, 8, 7.4, "#7c5636", GRAIN); }
        shape3(BLOCK, x - 3, 22, 13.4, 9, 0.9, 6, "#1b2133", METAL);
        shape3(BLOCK, x - 3, 22.6, 13.4, 8, 0.4, 5, "#4ad6d0", NEON);
        shape3(BLOCK, x + 6, 24, 9.4, 4, 3, 1.4, "#f2ead6");
    }
    pine3(118, 22, 0, 0.7);
    // Lamps.
    for i in 3 {
        let x = 26 + i * 54.0;
        rod3(x, 40, 44, x, 40, 60, 0.3, "#20283c");
        shape3(CONE, x, 40, 43, 13, 13, 5, "#2c3850", METAL);
        shape3(BALL, x, 40, 41, 4, 4, 2.6, "#fff1c4", NEON);
        light3(x, LANE, 1, 34);
    }
}

// A thing that is not there any more leaves a dashed outline on the floor.
fn missing(x: f64, w: f64, d: f64) {
    for k in 4 {
        let u = -0.375 + k * 0.25;
        for q in 2 {
            let s = q - 0.5;
            rod3(x + u * w - w * 0.07, LANE + s * d, 0.4, x + u * w + w * 0.07, LANE + s * d, 0.4, 0.3, "#ff5d73", NEON);
            rod3(x + s * w, LANE + u * d - d * 0.07, 0.4, x + s * w, LANE + u * d + d * 0.07, 0.4, 0.3, "#ff5d73", NEON);
        }
    }
}

fn rifle(x: f64, y: f64, z: f64, yaw: f64) {
    push3(x, y, z, yaw);
    shape3(BLOCK, 0, 0, 0, 8.6, 1.1, 1.5, "#2a3350", METAL);
    rod3(4, 0, 0.2, 9, 0, 0.2, 0.4, "#141a2a", METAL);
    shape3(BLOCK, -5, 0, -0.4, 3, 1, 2, "#a66a3a");
    shape3(BLOCK, 1, 0, -1.6, 1.3, 0.9, 2.4, "#141a2a");
    rod3(-1.4, 0, 1.5, 2, 0, 1.5, 0.5, "#4ff0d0", NEON);
    pop3();
}

fn grenade(x: f64, y: f64, z: f64) {
    shape3(BALL, x, y, z, 3, 3, 3.6, "#6f9a3a", GRAIN);
    shape3(DRUM, x, y, z + 2, 1.5, 1.5, 1.2, "#cfd6e6", METAL);
    hoop3(x + 1.2, y, z + 2.6, 0.9, 0.3, "#ffd447", METAL);
}

// One action of the plan, as a card that fills while the soldier does it.
fn chip(x: f64, text: const u8[:], state: i64, fill: f64, arrow: bool) {
    // state: 0 waiting, 1 current, 2 done, 3 stuck
    var bg = "rgba(18,26,42,0.92)";
    var border = "rgba(96,128,176,0.45)";
    var tcol = "#c8daef";
    if state == 1 {
        bg = "rgba(16,46,56,0.95)";
        border = "#4ef7c8";
        tcol = "#ffffff";
    } else if state == 2 {
        bg = "rgba(14,20,30,0.75)";
        border = "rgba(74,98,128,0.32)";
        tcol = "#5f748f";
    } else if state == 3 {
        bg = "rgba(68,16,26,0.95)";
        border = "#ff4c60";
        tcol = "#ffd2d8";
    }

    if state == 1 {
        additive(true);
        radial_glow(x + 14.5, 9.5, 16.0, "rgba(64,242,190,0.22)", "rgba(64,242,190,0.0)");
        additive(false);
    }
    round_rect(x, 4.2, 29.0, 10.2, 1.8, bg);
    if state == 1 && fill > 0.01 {
        let fw = 28.4 * clamp(fill, 0.0, 1.0);
        round_rect(x + 0.3, 4.5, fw, 9.6, 1.5, "rgba(44,218,162,0.48)");
        rect(x + 0.4, 13.0, fw, 1.1, "#5ff7cc");
    }
    box(x + 0.2, 4.4, 28.6, 9.8, border);
    let sz = if text.len > 9 { 3.1 } else { 3.6 };
    let ty = if text.len > 9 { 7.6 } else { 7.3 };
    label(text, x + 14.5, ty, tcol, sz, 1);

    if arrow {
        let ax = x + 30.2;
        let ay = 9.3;
        let acol = if state == 2 { "#4e647d" } else if state == 1 { "#5ff7cc" } else { "#7ea2c9" };
        line_w(ax, ay, ax + 3.2, ay, acol, 0.8);
        tri(ax + 4.4, ay, ax + 2.4, ay - 1.4, ax + 2.4, ay + 1.4, acol);
    }
}

export "goap-planning" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let planned = toggle("planner");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }

    // The pointer takes things away while it rests on them.
    hovering = -1;
    if hover {
        for i in 4 {
            if hypot(px - prop_sx[i], (py - prop_sy[i]) * 0.8) < 8 { hovering = i; }
        }
    }
    for i in steps { step(planned); tick(Input {}); }

    scene3(time, 0.03 * sin(time * 0.3), 0.33, 0.98, "#141b38", "#38457a", 80, 40, 23, 330);
    office(time);
    // The shelf with the grenade.
    shape3(BLOCK, 14, LANE - 3, 8, 13, 7, 1.2, "#c08a55", GRAIN);
    for k in 2 { rod3(9 + k * 10, LANE - 3, 0, 9 + k * 10, LANE - 3, 7.6, 0.8, "#4a5574", METAL); }
    if grenade_here() { grenade(14, LANE - 2, 10.6); } else { missing(14, 9, 9); }
    // The table with the gun.
    shape3(BLOCK, 40, LANE - 5, 5.6, 18, 7, 1.1, "#c08a55", GRAIN);
    for k in 4 { rod3(33 + (k % 2) * 14, LANE - 7.6 + (k / 2) * 5, 0, 33 + (k % 2) * 14, LANE - 7.6 + (k / 2) * 5, 5.2, 0.7, "#7c5636"); }
    if gun_here() { rifle(39, LANE - 4, 7.4 + 0.3 * sin(time * 3), 0.1); } else { missing(40, 16, 9); }
    // The crate.
    if cover_here() {
        shape3(BLOCK, 76.5, LANE, 5, 11, 13, 10, "#d9a04c", GRAIN);
        for k in 2 {
            shape3(BLOCK, 76.5, LANE, 0.9 + k * 8.2, 11.6, 13.6, 1.5, "#8f5e2b", GRAIN);
            shape3(BLOCK, 71.8 + k * 9.4, LANE, 5, 1.4, 13.6, 10.2, "#8f5e2b", GRAIN);
        }
    } else {
        missing(76.5, 11, 13);
    }
    // The wall across the room, with a doorway in it. The door swings away when it is open.
    shape3(BLOCK, 103, 27, 16, 2.6, 28, 32, "#7688ad", GRAIN);
    shape3(BLOCK, 103, 27, 32.6, 3.4, 29, 1.4, "#33405c", METAL);
    for k in 2 { rod3(103, 41 + k * 17, 0, 103, 41 + k * 17, 27, 1.1, "#33405c", METAL); }
    rod3(103, 41, 27, 103, 58, 27, 1.1, "#33405c", METAL);
    let open = !door_here() || w.opened;
    shape3(BALL, 103, 49.5, 29.6, 2.6, 2.6, 2.6, if open { "#48f59a" } else { "#ff485c" }, NEON);
    if door_here() {
        push3(103, 42, 0, if w.opened { 0.15 } else { PI / 2 });
        shape3(BLOCK, 7.4, 0, 13, 14.6, 1.4, 25, "#c4503f", METAL);
        shape3(BLOCK, 7.4, 0, 18, 7, 1.7, 7, "#8fd8ff", NEON);
        shape3(BALL, 12.6, 0, 12, 1.6, 3.4, 1.6, "#ffd447", METAL);
        pop3();
    } else {
        missing(103, 4, 15);
    }

    // The soldier who plans, and the target.
    let crouch = w.in_cover && cover_here() && w.shot <= 0;
    push3(w.x, LANE, 0, if w.face > 0 { 0.12 } else { PI - 0.12 }, 0, 0, if crouch { 0.84 } else { 1.12 });
    scout3(if w.moving { w.stride * 0.42 } else { 0.0 }, "#1fa98c", "#e8f2ff", w.armed);
    if w.armed { rifle(6.4, 2.6, 7, 0); }
    if w.has_grenade { grenade(4, 3.4, 6.6); }
    pop3();
    let gone_for = if w.dead { sim_time() - w.dead_at } else { 0.0 };
    let fall = clamp((gone_for - 0.08) / 0.35, 0.0, 1.0);
    push3(134 + 7 * fall, LANE, 1.6 * fall, PI - 0.12, 0, -fall * PI / 2, 1.12);
    scout3(0, "#c93a52", "#4b2636", !w.dead);
    if !w.dead { rifle(6.4, -2.6, 7, 0); }
    pop3();

    if w.shot > 0 {
        let u = w.shot / 0.22;
        for k in 3 {
            let a = w.x + 14 + k * 5.0;
            rod3(a + (1 - u) * 60, LANE - 2.6, 8.4 + k * 0.3, min(a + 24 + (1 - u) * 60, 130), LANE - 2.6, 8.4 + k * 0.3, 0.45, "#ffe26a", NEON);
        }
        shape3(GEM, w.x + 16, LANE + 2.6, 8.2, 6 * u, 6 * u, 6 * u, "#fff0a0", NEON, u * 9);
    }
    if w.blast > 0 {
        let u = 1.0 - w.blast / 0.55;
        for k in 22 {
            let a = k * 2.39996;
            let up = 0.15 + 0.85 * k / 22.0;
            let d = 4 + 30 * sqrt(u) * (0.6 + 0.4 * scenic_seed(k));
            let r = 7 * (1 - u) * (0.6 + 0.8 * scenic_seed(k + 30));
            shape3(ROCK, 134 + d * cos(a) * (1 - up * 0.5), LANE + d * sin(a) * 0.5, 3 + d * up, r, r, r, if k % 3 == 0 { "#fff0a0" } else if k % 3 == 1 { "#ffa02e" } else { "#ff4f2e" }, NEON, a);
        }
        hoop3(134, LANE, 1, 6 + 34 * u, 1.2 * (1 - u), "#ffd26a", NEON);
    }
    finish3();
    for i in 4 {
        prop_sx[i] = screen3(0, PROP_X[i], LANE, PROP_Z[i]);
        prop_sy[i] = screen3(1, PROP_X[i], LANE, PROP_Z[i]);
    }

    // The plan: a card for each action still to do.
    grad_rect(0, 0, W, 27.0, "rgba(9,13,32,0.92)", "rgba(9,13,32,0.0)", false);

    var stuck = false;
    if w.dead {
        round_rect(34, 4.2, 92, 10.6, 2.2, "rgba(14,48,38,0.90)");
        box(34.2, 4.4, 91.6, 10.2, "#48f2b2");
        label("GOAL REACHED: TARGET DOWN", 80, 7.2, "#78ffd0", 4.3, 1);
    } else if !planned {
        for i in 4 {
            var st = 0;
            if i < w.step_i { st = 2; }
            if i == w.step_i { st = 1; }
            if i == w.step_i && !applies(facts(), SCRIPT[i]) { st = 3; stuck = true; }
            chip(4.0 + i * 35.5, NAMES[SCRIPT[i]], st, if i == w.step_i { w.progress } else { 0.0 }, i < 3);
        }
    } else if w.plan_len == 0 {
        round_rect(4, 4.2, 80, 10.2, 2.0, "rgba(58,14,22,0.90)");
        box(4.2, 4.4, 79.6, 9.8, "#ff5064");
        label("NO PLAN REACHES THE GOAL", 44, 7.3, "#ff9aa6", 4.0, 1);
    } else {
        for i in w.plan_len {
            chip(4.0 + i * 35.5, NAMES[w.plan[i]], if i == 0 { 1 } else { 0 },
                 if i == 0 { w.progress } else { 0.0 }, i < w.plan_len - 1);
        }
    }

    if planned && w.plan_len > 0 && !w.dead {
        label("PLAN COST", 4.5, 18.0, "#8ba4c4", 3.8, 0);
        label_number(w.plan_cost, 0, 29.0, 18.0, "#5ff7cc", 3.9, 0);
    }
    if stuck {
        label("STUCK: PRECONDITION MISSING", 4.5, 18.0, "#ff6b7c", 3.8, 0);
    }
    label(if planned { "GOAP SEARCH" } else { "FIXED SCRIPT" }, 155.5, 18.0,
          if planned { "#78d6c2" } else { "#ff98a4" }, 3.8, 2);
}
