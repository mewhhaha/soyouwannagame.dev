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

// ---- F.E.A.R. industrial office & Replica soldier rendering ----

fn draw_replica(x: f64, armor: const u8[:], armor_hi: const u8[:], visor: const u8[:],
                crouch: bool, armed: bool, has_gren: bool, face: f64, stride: f64, moving: bool) {
    let swing = if moving { sin(stride * 0.45) * 2.4 } else { 0.0 };
    let bob = if moving { abs(sin(stride * 0.45)) * 0.7 } else { 0.0 };
    let hip_y = if crouch { FLOOR - 4.4 } else { FLOOR - 7.8 - bob };
    let torso_h = if crouch { 5.4 } else { 6.6 };
    let sh_y = hip_y - torso_h;

    // Grounded contact shadow on office floor.
    ell(x, FLOOR + 0.6, if crouch { 5.8 } else { 5.0 }, 1.6, "rgba(0,0,0,0.52)");

    // Articulated tactical legs & armored combat boots.
    if crouch {
        line_w(x - face * 1.4, hip_y, x - face * 3.4, FLOOR - 1.2, "#171d27", 2.0);
        line_w(x + face * 1.2, hip_y, x + face * 2.8, FLOOR - 2.6, "#202836", 2.0);
        line_w(x + face * 2.8, FLOOR - 2.6, x + face * 2.2, FLOOR - 0.8, "#141922", 1.9);
    } else {
        line_w(x - 1.1, hip_y, x - 1.2 - swing, FLOOR - 0.8, "#161c26", 2.0);
        line_w(x + 1.1, hip_y, x + 1.2 + swing, FLOOR - 0.8, "#222b3a", 2.0);
        rect(x - 2.1 - swing, FLOOR - 1.4, 2.3, 1.4, "#0d1118");
        rect(x + 0.1 + swing, FLOOR - 1.4, 2.3, 1.4, "#0d1118");
    }

    // Heavy armored ballistic vest & shoulder pauldrons.
    round_rect(x - 3.3, sh_y, 6.6, torso_h + 1.2, 1.4, armor);
    round_rect(x - 2.5, sh_y + 0.8, 5.0, torso_h - 1.0, 1.0, armor_hi);
    // Tactical chest pouches / webbing straps.
    rect(x - 2.2, sh_y + 3.0, 4.4, 1.1, "#121720");
    // Backpack / radio silhouette on back.
    round_rect(x - face * 4.4, sh_y + 0.8, 2.0, 4.6, 0.7, "#1a2230");

    // Armored Replica helmet + glowing tactical visor slit!
    let head_y = sh_y - 2.6;
    ell(x, head_y, 3.0, 2.9, "#151b24");
    ell(x - face * 0.2, head_y - 0.3, 2.4, 2.2, armor_hi);
    // Glowing tactical visor goggles.
    additive(true);
    radial_glow(x + face * 1.8, head_y - 0.2, 3.2, visor, "rgba(0,0,0,0.0)");
    additive(false);
    round_rect(x + (if face > 0 { 0.4 } else { -2.8 }), head_y - 0.9, 2.4, 1.35, 0.5, visor);

    // Weapon / grenade held ready.
    let gun_y = sh_y + 2.2;
    if armed {
        // Detailed F.E.A.R. G2A2 tactical assault rifle.
        line_w(x - face * 0.5, gun_y, x + face * 8.6, gun_y - 0.3, "#141a22", 1.7);
        line_w(x + face * 1.4, gun_y - 0.2, x + face * 6.8, gun_y - 0.4, "#5a6b82", 0.65);
        // Curved magazine + top rail scope.
        line_w(x + face * 3.8, gun_y + 0.3, x + face * 4.5, gun_y + 2.4, "#1e2633", 1.0);
        rect(x + (if face > 0 { 1.6 } else { -4.4 }), gun_y - 1.8, 2.8, 0.9, "#2d394b");
    } else if has_gren {
        line_w(x + face * 1.5, gun_y, x + face * 4.6, gun_y - 1.0, armor_hi, 1.3);
        ell(x + face * 5.2, gun_y - 1.2, 1.6, 1.6, "#8fa844");
        ell(x + face * 5.2, gun_y - 2.6, 0.7, 0.7, "#ffe066");
    } else {
        line_w(x + face * 1.2, gun_y, x + face * 3.8, gun_y + 1.4, armor_hi, 1.3);
    }
}

fn draw_ghost_prop(x: f64, y: f64, rw: f64, rh: f64, is_hover: bool) {
    round_rect(x, y, rw, rh, 1.2, if is_hover { "rgba(255,82,102,0.14)" } else { "rgba(180,210,255,0.07)" });
    dash_box(x, y, rw, rh, if is_hover { "#ff687a" } else { "rgba(200,224,255,0.48)" }, 2.0);
}

// High-contrast glowing GOAP action-plan card with progress fill & causal arrow.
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
        if px > 31 && px < 49 && py > 60 && py < 80 { hovering = 0; }
        if px > 69 && px < 83 && py > 64 && py < 80 { hovering = 1; }
        if px > 96 && px < 106 && py > 46 && py < 80 { hovering = 2; }
        if px > 8 && px < 22 && py > 56 && py < 70 { hovering = 3; }
    }
    for i in steps { step(planned); tick(Input {}); }

    // Moody F.E.A.R. dim industrial office 3D Blender diorama.
    draw_image("blender/fear-office.webp", 0, 0, W, H);
    // Atmospheric industrial cool-slate mood grading + subtle fluorescent cone falloff.
    grad_rect(0, 0, W, H, "rgba(8,14,24,0.44)", "rgba(6,10,18,0.52)", false);
    additive(true);
    radial_glow(80, 26, 46, "rgba(140,188,230,0.14)", "rgba(60,90,120,0.0)");
    radial_glow(12, 26, 32, "rgba(130,175,215,0.10)", "rgba(60,90,120,0.0)");
    radial_glow(148, 26, 32, "rgba(130,175,215,0.10)", "rgba(60,90,120,0.0)");
    additive(false);

    // Subtle grounded industrial floor plane rail at FLOOR = 80.
    grad_rect(0, FLOOR, W, H - FLOOR, "rgba(12,18,28,0.62)", "rgba(6,9,16,0.84)", false);
    line_w(0, FLOOR, W, FLOOR, "rgba(120,152,188,0.48)", 0.9);
    // Tactical floor sector guide ticks.
    opacity(0.28);
    for fx in 1..16 { line_w(fx * 10.0, FLOOR + 0.5, fx * 10.0, FLOOR + 3.0, "#6889ad", 0.5); }
    opacity(1);

    // Partition bulkhead above the steel office doorway.
    rect(106.5, 25, 2.5, 27, "rgba(0,0,0,0.38)");
    grad_rect(99.5, 25, 7.0, 27.0, "#3b495c", "#26303e", true);
    rect(99.5, 25, 0.9, 27, "#647a96");
    rect(99.0, 50.6, 8.0, 1.6, "#1b232e");
    // Electronic door status LED above frame.
    let led_col = if !door_here() || w.opened { "#48f5a8" } else { "#ff485c" };
    ell(103.0, 48.2, 1.1, 1.1, led_col);
    additive(true);
    radial_glow(103.0, 48.2, 4.0, if !door_here() || w.opened { "rgba(72,245,168,0.45)" } else { "rgba(255,72,92,0.45)" }, "rgba(0,0,0,0.0)");
    additive(false);

    // Wall Shelf & Frag Grenade (left).
    rect(6, 70, 18, 1.8, "#4b5b70");
    rect(6, 70, 18, 0.6, "#88a0bd");
    line_w(9, 71.8, 7, 74.5, "#323d4d", 0.9);
    line_w(21, 71.8, 23, 74.5, "#323d4d", 0.9);
    if grenade_here() {
        ell(15, 69.5, 3.0, 0.8, "rgba(0,0,0,0.45)");
        ell(15, 67.2, 2.5, 2.7, "#5e7532");
        ell(14.3, 66.5, 1.1, 1.2, "#92b050");
        line_w(13.2, 67.2, 16.8, 67.2, "#35441b", 0.5);
        rect(14.1, 63.6, 1.8, 1.6, "#9aa9be");
        ring_w(16.6, 64.4, 1.0, "#ffd866", 0.5);
    } else {
        draw_ghost_prop(11, 63.5, 8, 6.2, hovering == 3);
    }

    // Weapons Table & G2A2 Tactical Assault Rifle.
    ell(40, FLOOR + 0.5, 9.5, 1.4, "rgba(0,0,0,0.45)");
    grad_rect(31.5, 69.8, 17.0, 2.3, "#6d7888", "#3e4856", false);
    rect(33.5, 72.0, 1.8, 8.0, "#2f3846");
    rect(44.7, 72.0, 1.8, 8.0, "#2f3846");
    line_w(35.0, 76.5, 45.0, 76.5, "#232a36", 0.8);
    if gun_here() {
        // Crisp tactical rifle on table.
        round_rect(34.2, 66.6, 11.4, 2.2, 0.6, "#18202c");
        rect(36.0, 66.8, 6.2, 0.8, "#6f85a3");
        rect(45.2, 67.2, 2.4, 0.9, "#2d394a");
        rect(38.6, 68.4, 1.7, 2.3, "#263140");
        rect(36.6, 65.4, 3.0, 1.1, "#334257");
        ell(38.2, 65.8, 0.45, 0.45, "#ff4d5f");
    } else {
        draw_ghost_prop(33.5, 64.0, 13.0, 6.2, hovering == 0);
    }

    // Tactical Office Cover Barricade / Armored Desk Crate.
    if cover_here() {
        ell(76.5, FLOOR + 0.6, 8.5, 1.6, "rgba(0,0,0,0.52)");
        round_rect(70, 65.8, 13, 14.2, 1.0, "#283240");
        grad_rect(70.5, 66.2, 12.0, 13.4, "#5a697d", "#344052", false);
        rect(70.4, 65.8, 12.2, 1.6, "#8fa4bf");
        // Reinforced metallic desk drawers / armor ribs.
        line_w(71.5, 71.0, 81.5, 71.0, "#222b38", 0.9);
        line_w(71.5, 75.5, 81.5, 75.5, "#222b38", 0.9);
        rect(74.8, 68.4, 3.4, 0.8, "#9fb4ce");
        rect(74.8, 73.0, 3.4, 0.8, "#9fb4ce");
    } else {
        draw_ghost_prop(70, 65.8, 13, 14.2, hovering == 1);
    }

    // Heavy Industrial Security Door.
    if door_here() {
        if w.opened {
            // Swung-open slim steel door edge with glowing green threshold cue.
            rect(100.0, 52.0, 1.9, 28.0, "#4c6278");
            rect(100.0, 52.0, 0.7, 28.0, "#8eb4d6");
        } else {
            rect(106.0, 52.5, 2.2, 27.5, "rgba(0,0,0,0.42)");
            grad_rect(100.0, 52.0, 6.0, 28.0, "#5c6c80", "#344050", true);
            box(100.0, 52.0, 6.0, 28.0, "#202834");
            // Armored observation slit & brass lever handle.
            rect(101.6, 56.0, 2.8, 6.5, "#192634");
            rect(102.0, 56.4, 2.0, 5.7, "#3a5b75");
            rect(101.8, 66.0, 2.6, 1.2, "#e0c278");
            // Hazard stripe at bottom kickplate.
            rect(100.4, 76.2, 5.2, 3.2, "#232c38");
        }
    } else {
        draw_ghost_prop(100, 52, 6, 28, hovering == 2);
    }

    // Armored Replica Soldier (GOAP AI) and Rival Squad Target.
    let down = w.dead && sim_time() - w.dead_at > 0.1;
    let crouch = w.in_cover && cover_here() && w.shot <= 0;
    draw_replica(w.x, "#2a3c4d", "#486580", "#4ef7d4", crouch, w.armed, w.has_grenade, w.face, w.stride, w.moving);

    if down {
        ell(133, FLOOR + 0.5, 9.0, 1.6, "rgba(0,0,0,0.52)");
        round_rect(124, FLOOR - 3.6, 13.5, 3.8, 1.2, "#3c232d");
        ell(138.8, FLOOR - 2.3, 2.5, 2.3, "#2a1820");
        ell(139.6, FLOOR - 2.6, 0.9, 0.7, "#702834");
    } else {
        draw_replica(132, "#3a232d", "#6e3848", "#ff5268", false, true, false, -1.0, 0.0, false);
    }

    // Muzzle flash & blazing F.E.A.R. tactical tracer burst!
    if w.shot > 0 {
        let u = w.shot / 0.22;
        let gy = FLOOR - 12.6;
        let mx = w.x + 8.8;
        additive(true);
        opacity(clamp(u * 1.4, 0.0, 1.0));
        radial_glow(mx, gy, 7.5 * u + 2.0, "rgba(255,235,140,0.95)", "rgba(255,140,30,0.0)");
        line_w(mx, gy, 129, FLOOR - 11.0, "rgba(255,168,46,0.65)", 2.8);
        line_w(mx, gy, 129, FLOOR - 11.0, "#ffe478", 1.3);
        line_w(mx, gy, 129, FLOOR - 11.0, "#ffffff", 0.55);
        // Second burst streak slightly offset for full-auto F.E.A.R. gunfire energy!
        line_w(mx + 6.0, gy + 0.4, 127, FLOOR - 9.0, "rgba(255,204,96,0.7)", 0.9);
        // Hit impact spark spray on the rival soldier.
        radial_glow(130, FLOOR - 11.0, 6.0 * u + 1.5, "rgba(255,210,110,0.9)", "rgba(255,90,30,0.0)");
        for sp in 5 {
            let sa = 2.4 + (sp - 2) * 0.45;
            let sd = (1.0 - u) * 8.0 + 2.0;
            line_w(130, FLOOR - 11.0, 130 + cos(sa) * sd, FLOOR - 11.0 + sin(sa) * sd, "#ffe596", 0.65);
        }
        opacity(1);
        additive(false);
    }

    // Fiery grenade blast shockwave!
    if w.blast > 0 {
        let u = 1.0 - w.blast / 0.55;
        additive(true);
        opacity(1.0 - u);
        radial_glow(132, FLOOR - 6, 12 + u * 26, "rgba(255,172,56,0.92)", "rgba(255,64,20,0.0)");
        radial_glow(132, FLOOR - 6, 8 + u * 10, "rgba(255,250,210,0.95)", "rgba(255,180,60,0.0)");
        ring_w(132, FLOOR - 6, 4 + u * 36, "#ffd26a", 1.3);
        for sp in 8 {
            let sa = -PI * 0.1 - (sp as f64) * 0.36;
            let sd = 6.0 + u * 24.0;
            line_w(132 + cos(sa) * sd * 0.6, FLOOR - 6 + sin(sa) * sd * 0.6,
                   132 + cos(sa) * sd, FLOOR - 6 + sin(sa) * sd, "#ffdf80", 0.8);
        }
        opacity(1);
        additive(false);
    }

    // Sleek high-contrast glowing GOAP Action-Plan HUD at top.
    grad_rect(0, 0, W, 25.0, "rgba(5,9,17,0.94)", "rgba(8,14,26,0.88)", false);
    rect(0, 24.7, W, 0.55, if planned { "rgba(78,247,200,0.5)" } else { "rgba(255,112,126,0.45)" });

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
