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
let NAMES = ["get gun", "open door", "take cover", "cover fire", "shoot", "get grenade", "throw"];
let SCRIPT = [0, 1, 2, 3];

struct World {
    x: f64 = 24, armed: bool = false, in_cover: bool = false, opened: bool = false,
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
    if a == 3 { w.dead = true; w.shot = 0.15; }
    if a == 4 { w.dead = true; w.shot = 0.15; w.in_cover = false; }
    if a == 5 { w.has_grenade = true; w.grenade_gone = true; w.in_cover = false; }
    if a == 6 { w.dead = true; w.blast = 0.5; w.has_grenade = false; w.in_cover = false; }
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
        w.x += clamp(tx - w.x, -38.0 * STEP, 38.0 * STEP);
        w.progress = 0;
        return;
    }
    w.progress += STEP / TAKES[act];
    if w.progress >= 1.0 {
        w.progress = 0;
        do_action(act);
        w.plan_for = -1;
        if !planned { w.step_i += 1; }
    }
}

// ---- drawing ----

fn soldier(x: f64, tone: const u8[:], crouch: bool, armed: bool, face: f64) {
    let h = if crouch { 6.0 } else { 11.0 };
    rect(x - 3, FLOOR - h, 6, h, tone);
    ell(x, FLOOR - h - 2.8, 3.0, 3.0, tone);
    ell(x + face * 1.2, FLOOR - h - 3.2, 0.8, 0.8, "#0b0d1a");
    if armed { line(x + face * 2, FLOOR - h + 2, x + face * 9, FLOOR - h + 2, "#d8dcff"); }
}

fn ghost(x: f64, y: f64, rw: f64, rh: f64) {
    dash_box(x, y, rw, rh, "rgba(243,244,255,0.45)", 2.0);
}

fn chip(x: f64, text: const u8[:], state: i64, fill: f64) {
    // state 0 waiting, 1 current, 2 done, 3 stuck
    var back = "#1d2240";
    if state == 1 { back = "#2b4a5a"; }
    if state == 2 { back = "#171b30"; }
    if state == 3 { back = "#5a2630"; }
    rect(x, 6, 27, 9, back);
    if state == 1 { rect(x, 6, 27 * clamp(fill, 0.0, 1.0), 9, "#3ed598"); }
    box(x, 6, 27, 9, if state == 3 { "#ff5d6c" } else if state == 1 { "#79d6c0" } else { "#3a4268" });
    label(text, x + 13.5, if text.len > 10 { 8.7 } else { 8.2 }, if state == 1 { "#0b0d1a" } else if state == 2 { "#586088" } else { "#c8ccee" }, if text.len > 10 { 3.3 } else { 4.0 }, 1);
}

export "goap-planning" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let planned = toggle("planner");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }

    // The pointer takes things away while it rests on them.
    hovering = -1;
    if hover {
        if px > 31 && px < 49 && py > 60 && py < 80 { hovering = 0; }
        if px > 69 && px < 83 && py > 64 && py < 80 { hovering = 1; }
        if px > 96 && px < 106 && py > 46 && py < 80 { hovering = 2; }
        if px > 8 && px < 22 && py > 56 && py < 70 { hovering = 3; }
    }
    for i in steps { step(planned); tick(Input {}); }

    // The room: two rooms, a wall with a doorway, a table, a shelf and a crate.
    rect(0, 0, W, H, "#141728");
    rect(0, FLOOR, W, H - FLOOR, "#202544");
    rect(0, FLOOR, W, 1.2, "#49527e");
    rect(100, 24, 6, 28, "#2b3252");        // wall above the doorway
    rect(100, 24, 6, 1.4, "#49527e");

    // Shelf and grenade.
    rect(6, 70, 18, 1.5, "#49527e");
    if grenade_here() {
        ell(15, 67.6, 2.4, 2.4, "#c9a54a");
        rect(14.3, 64, 1.4, 1.6, "#8d93b8");
    } else { ghost(11, 64, 8, 6); }
    // Table and gun.
    rect(32, 70, 16, 2, "#6b4f3f");
    rect(34, 72, 2, 8, "#6b4f3f");
    rect(44, 72, 2, 8, "#6b4f3f");
    if gun_here() {
        rect(36, 67.6, 8, 2.2, "#d8dcff");
        rect(36, 69, 2.4, 3, "#d8dcff");
    } else { ghost(34, 64, 12, 7); }
    // Cover.
    if cover_here() {
        rect(70, 66, 13, 14, "#7a5b44");
        rect(70, 66, 13, 1.5, "#a07c5c");
        line(70, 73, 83, 73, "#5b4332");
    } else { ghost(70, 66, 13, 14); }
    // Door.
    if door_here() {
        if w.opened {
            rect(100, 50, 1.6, 30, "#8a6648");
        } else {
            rect(100, 52, 6, 28, "#8a6648");
            rect(102.5, 66, 1.2, 1.2, "#d8c08a");
        }
    } else { ghost(100, 52, 6, 28); }

    // Soldier and target.
    let down = w.dead && sim_time() - w.dead_at > 0.1;
    soldier(w.x, "#79d6c0", w.in_cover && cover_here(), w.armed, 1.0);
    if down {
        rect(124, FLOOR - 4, 14, 4, "#7a3a4a");
        ell(139, FLOOR - 2.5, 2.6, 2.6, "#7a3a4a");
    } else {
        soldier(132, "#d8556a", false, true, -1.0);
    }
    if w.shot > 0 {
        let y = FLOOR - (if w.in_cover { 9.0 } else { 9.0 });
        line(w.x + 9, y, 129, FLOOR - 10, "#ffe07a");
    }
    if w.blast > 0 {
        ring(132, FLOOR - 6, (0.5 - w.blast) * 40, "#ffb347");
        ell(132, FLOOR - 6, w.blast * 14, w.blast * 14, "#ffcf70");
    }

    // The plan, above: one chip per action.
    rect(0, 0, W, 25, "rgba(8,10,22,0.8)");
    var stuck = false;
    if w.dead {
        label("goal reached: the target is down", 80, 8, "#3ed598", 5, 1);
    } else if !planned {
        for i in 4 {
            var st = 0;
            if i < w.step_i { st = 2; }
            if i == w.step_i { st = 1; }
            if i == w.step_i && !applies(facts(), SCRIPT[i]) { st = 3; stuck = true; }
            chip(4 + i * 31, NAMES[SCRIPT[i]], st, if i == w.step_i { w.progress } else { 0.0 });
        }
    } else if w.plan_len == 0 {
        label("no plan reaches the goal", 4, 8, "#ff5d6c", 4.5, 0);
    } else {
        for i in w.plan_len {
            chip(4 + i * 31, NAMES[w.plan[i]], if i == 0 { 1 } else { 0 }, if i == 0 { w.progress } else { 0.0 });
        }
    }
    if planned && w.plan_len > 0 && !w.dead {
        label("plan cost", 4, 18.5, "#8d93b8", 4, 0);
        label_number(w.plan_cost, 0, 27, 18.5, "#c8ccee", 4, 0);
    }
    if stuck { label("stuck: it cannot do the next step", 4, 18.5, "#ff5d6c", 4, 0); }
    label(if planned { "searching for the cheapest chain" } else { "fixed script" }, 156, 18.5, "#8d93b8", 4, 2);
}
