namespace swim_up_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// Look straight up. Is there a ceiling within reach? Is there room to stand on top of it? Then the
// hero turns collision off, swims through the rock, and comes out above.

let LOOP = 20.0;
let COLS = 20;
let ROWS = 12;
let S = 8.0;

// # rock, . air, t treasure
let MAP = "....................\n....................\n.............t......\n...######...#####...\n...######....###....\n......###...........\n...............#####\n.######........#####\n.######..####..#####\n.........####.......\n....................\n####################";
fn solid(c: i64, r: i64) -> bool { if c < 0 || c >= COLS { return true; } if r < 0 { return false; } if r >= ROWS { return true; } return MAP[r * (COLS + 1) + c] == '#'; }
fn floor_z(r: i64) -> f64 { return (ROWS - 2 - r) * S; }   // bottom edge of row r

struct World { x: f64 = 132, z: f64 = 0, vx: f64 = 0, vz: f64 = 0, face: f64 = 1, foot: f64 = 0, swim: f64 = -9, from: f64 = 0, to: f64 = 0, state: i64 = 0, hit: f64 = 0, top: f64 = 0, trips: i64 = 0, got: bool = false, no: f64 = -9, out: f64 = -9, stand: bool = true }
var w = World {};

fn row_at(z: f64) -> i64 { return ROWS - 1 - floor(z / S) as i64 - 1; }

// 0 nothing above, 1 good, 2 too far, 3 no room on top
fn look_up(reach: f64, room: bool) {
    let c = floor(w.x / S) as i64;
    var r = row_at(w.z + 1);
    while r >= 0 && !solid(c, r) { r -= 1; }
    if r < 0 { w.state = 0; w.hit = 96; return; }
    w.hit = floor_z(r);
    while r >= 0 && solid(c, r) { r -= 1; }
    w.top = floor_z(r + 1) + S;
    w.state = 1;
    if w.hit - w.z > reach { w.state = 2; }
    else if room && solid(c, r - 1) && r - 1 >= 0 { w.state = 3; }
}

fn step(ctrl: Pad, reach: f64, room: bool) {
    let now = sim_time();
    if w.swim > 0 {
        // Collision is off for the whole way.
        let u = (now - w.swim) / (0.35 + (w.to - w.from) / 34);
        w.z = w.from + (w.to - w.from) * (if u < 1 { u * u * (3 - 2 * u) } else { 1.0 });
        if u >= 1 { w.swim = -9; w.vz = 26; w.out = now; w.trips += 1; }
        return;
    }
    w.vx += clamp(ctrl.x * 30 - w.vx, -240 * STEP, 240 * STEP);
    if ctrl.x != 0 { w.face = ctrl.x; }
    let nx = w.x + w.vx * STEP;
    let side = floor((nx + 2.4 * (if w.vx > 0 { 1.0 } else { -1.0 })) / S) as i64;
    if !solid(side, row_at(w.z + 0.5)) { w.x = nx; w.foot += abs(w.vx) * STEP / 11; } else { w.vx = 0; }
    w.vz -= 130 * STEP;
    var nz = w.z + w.vz * STEP;
    w.stand = false;
    let c = floor(w.x / S) as i64;
    if w.vz < 0 && solid(c, row_at(nz)) { nz = floor(w.z / S + 0.01) * S; w.vz = 0; w.stand = true; }
    if nz < 0 { nz = 0; w.vz = 0; w.stand = true; }
    w.z = nz;
    look_up(reach, room);
    if hypot(w.x - 121, w.z - 64) < 10 { w.got = true; }
    if (ctrl.action_pressed || ctrl.jump_pressed) && w.stand {
        if w.state == 1 { w.swim = now; w.from = w.z; w.to = w.top; w.vx = 0; } else { w.no = now; }
    }
}

// Where to walk and swim: try the spot without room, then up to the first shelf, on to the high one, across, and to the chest.
let WAY = [[124.0, 1], [28.0, 1], [36.0, 1], [76.0, 0], [100.0, 1], [113.0, 0]];
var leg = 0;
var held = 0.0;
fn pilot(t: f64) -> Input {
    if t < 0.1 { leg = 0; held = 0; }
    if w.swim > 0 || leg >= 6 || t < 0.6 { return Input {}; }
    let p = WAY[leg];
    if abs(p[0] - w.x) > 1.2 { held = t; return Input { x: if p[0] > w.x { 1.0 } else { -1.0 }, .. }; }
    if t - held < 0.8 { return Input {}; }
    leg += 1; held = t;
    return Input { action: p[1] == 1 };
}

export "swim-up" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let reach = number_control("reach", 34);
    let room = toggle("room");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(pilot(sim_time())), reach, room); }
    let t = sim_time();
    front3(t, 0, 0.16, 1.0, "#6fbff0", "#fbe8c8", 80, 48, 40, 400);
    clouds3(t, -70, 62, 7, 280, "#fff6ea");
    // Far mountains with green caps.
    for i in 7 { let x = -30 + i * 38.0; let s = scenic_seed(i + 21.0); shape3(PEAK, x, -46, 12 + 14 * s, 62, 30, 50 + 34 * s, if i % 2 == 0 { "#9fbfd8" } else { "#adc9de" }, GRAIN); }
    for c in COLS + 6 { let col = c - 3; shape3(BLOCK, col * S + S / 2, 40, -5, S, 40, 10, "#c99a62", GRAIN); shape3(BLOCK, col * S + S / 2, 40, -0.6, S, 40.6, 1.6, if c % 2 == 0 { "#7fcf55" } else { "#76c64d" }, GRAIN); }
    for r in ROWS - 1 {
        for c in COLS {
            if !solid(c, r) { continue; }
            let x = c * S + S / 2; let z = floor_z(r) + S / 2;
            let u = scenic_seed(c * 3.0 + r * 11);
            // The rock you swim through turns to rings of green light.
            let near = w.swim > 0 && abs(x - w.x) < 6 && abs(z - w.z - 5) < 11;
            shape3(BLOCK, x, 44, z, S, 22, S, if near { "#7fffc4" } else if u < 0.5 { "#d2a873" } else { "#c99c66" }, if near { NEON } else { GRAIN });
            if !solid(c, r - 1) { shape3(BLOCK, x, 44, z + S / 2, S + 0.4, 23, 1.8, if c % 2 == 0 { "#7fcf55" } else { "#76c64d" }, GRAIN); if u > 0.55 { for k in 3 { rod3(x - 2 + k * 2, 53, z + 4.6, x - 2.6 + k * 2.4 + 0.4 * sin(t * 2 + c), 53, z + 8, 0.8, "#5fb83e"); } } if u < 0.12 { leafy3(x, 36, z + 4.8, 0.8, 0); } }
            if !solid(c, r + 1) && u > 0.3 { shape3(CONE, x, 47, z - 5.4, 3.4, 3.4, 4.6 * u + 2, "#b98a56", GRAIN, 0, 0, PI); }
        }
    }
    for k in 5 { pine3([6.0, 74.0, 134.0, 146.0, 156.0][k], 28, 0.2, 1.1); }
    // The chest on the last shelf.
    push3(123, 46, 64.8, 0, 0, 0, 1.0);
    shape3(BLOCK, 0, 0, 2.6, 9, 6, 5, "#b5713c", GRAIN); shape3(BLOCK, 0, if w.got { -3.0 } else { 0.0 }, if w.got { 7.4 } else { 6.0 }, 9.4, 6.4, 2.4, "#d08a48", GRAIN, 0, if w.got { 1.0 } else { 0.0 }); shape3(BLOCK, 0, 3.2, 4.4, 2, 0.6, 2.4, "#ffd24a", METAL);
    if w.got { for k in 6 { let u = (t * 0.6 + k / 6.0) % 1; shape3(GEM, 8 * cos(k * 2.0) * u, 1, 6 + 13 * u, 2.4 * (1 - u), 2.4 * (1 - u), 3 * (1 - u), "#ffe27a", NEON); } }
    pop3();
    // The ray and what it found.
    if w.swim < 0 && w.stand {
        let c = if w.state == 1 { "#5fffb0" } else if w.state == 0 { "#ffffff" } else { "#ff5d6c" };
        let end = if w.state == 2 { w.z + reach } else { w.hit };
        let n = ((end - w.z - 13) / 4) as i64;
        for k in max(n, 0) { shape3(BALL, w.x, 54, w.z + 14 + k * 4 + (t * 6) % 4, 1.3, 1.3, 1.3, c, NEON); }
        if w.state == 1 || w.state == 3 { push3(w.x, 56, w.hit + 0.4, 0, 0, 0, 1); for k in 3 { ring3(0, -2, 0, 3 + ((t * 5 + k * 2.4) % 7.2), 0.7, c); } pop3(); ring3(w.x, 54, w.top + 1.2, 4, 0.9, c); }
        if w.state == 2 { rod3(w.x - 4, 54, end, w.x + 4, 54, end, 0.9, c, NEON); }
    }
    var p = Pose {};
    let swims = w.swim > 0;
    if swims { p.left = 1; p.right = 1; let a = t * 7; p.lx = 1 + 2 * sin(a); p.ly = -2.6; p.lz = 11 + 2 * cos(a); p.rx = 1 - 2 * sin(a); p.ry = 2.6; p.rz = 11 - 2 * cos(a); p.air = 1; }
    else { p.phase = w.foot; p.stride = min(1.0, abs(w.vx) / 20); if !w.stand { p.air = 1; } }
    push3(w.x, 54, w.z + 0.2, if swims { PI / 2 } else if w.face > 0 { 0.4 } else { PI - 0.4 }, 0, 0, 1.0);
    traveller3(p, if swims { "#3fe0a0" } else { "#3f9fd8" }, "#fff0d6", "#c98a3c");
    pop3();
    if swims { for k in 3 { ring3(w.x, 56, w.z + 2 + ((t * 22 + k * 6) % 18), 5.4, 0.9, "#a8ffdc"); } }
    if t - w.out < 0.5 { burst3(w.x, 55, w.z + 3, (t - w.out) / 0.5, 13, "#7fffc4", 12); }
    finish_front3();
    counter("SWIMS", w.trips, 4, 3, 34, "#7df7a8");
    counter("CEILING", if w.state == 0 { 0.0 } else { max(0.0, w.hit - w.z) }, 42, 3, 42);
    if w.swim > 0 { plate("SWIMMING", 118, 3, 38, "#7df7a8"); }
    else { plate(["OPEN SKY", "GO UP", "TOO HIGH", "NO ROOM"][w.state], 118, 3, 38, if w.state == 1 { "#7df7a8" } else { "#ff8d98" }); }
}
