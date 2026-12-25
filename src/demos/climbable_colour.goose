namespace climbable_colour_lesson;
import stage;
import wayfarer;
import std;
import math;

// One colour means one thing: you can use this. Nothing else in the city may wear it, and it
// only fades in when the runner is close enough to need it.

let ROOF = 0.0;

// The route is a list of moves. Each takes some seconds and goes from one place to the next.
let RUNNING = 0;
let BALANCE = 1;
let CLIMB = 2;
let ZIP = 3;
let LEAP = 4;
let THINK = 5;           // stand and look for the way on
let REST = 6;
struct Move { kind: i64, secs: f64, x: f64, y: f64, z: f64 }
// Every move ends at its x, y, z. The first one is where the run starts.
let ROUTE = [
    Move { 6, 0.5, 8, 56, 0 },
    Move { 0, 1.0, 40, 56, 0 },
    Move { 5, 2.6, 40, 56, 0 },
    Move { 1, 1.7, 76, 40, 0 },
    Move { 0, 0.8, 98, 40, 0 },
    Move { 5, 2.6, 98, 40, 0 },
    Move { 2, 1.7, 98, 40, 30 },
    Move { 0, 1.0, 126, 48, 30 },
    Move { 5, 2.6, 126, 48, 30 },
    Move { 3, 1.9, 186, 58, 8 },
    Move { 0, 0.9, 214, 58, 8 },
    Move { 6, 1.2, 214, 58, 8 },
];

// White to red in six steps. Colours are kept as text, so they are looked up, not mixed.
let FADE = ["#eef2f8", "#f3cfcd", "#f3a7a2", "#f07c74", "#ec5146", "#e62b20"];

var hx = 0.0;
var hy = 0.0;
var hz = 0.0;

fn mark(x: f64, y: f64, z: f64, on: bool, reach: f64) -> const u8[:] {
    if !on { return FADE[0]; }
    let d = hypot(hypot(x - hx, y - hy), z - hz);
    let u = 1 - smoothly(reach * 0.65, reach, d);
    return FADE[clamp(floor(u * 5.99) as i64, 0, 5)];
}

fn tower(x: f64, y: f64, w: f64, d: f64, top: f64, seed: f64) {
    let deep = 90.0;
    shape3(BLOCK, x, y, top - deep / 2, w, d, deep, "#eef2f8");
    shape3(BLOCK, x, y, top - 0.6, w + 1.6, d + 1.6, 1.8, "#ffffff");
    // A low wall round the roof, open where the route passes over it.
    for r in 5 {
        let z = top - 9 - r * 9.0;
        for i in 5 {
            let u = (i + 0.5) / 5 - 0.5;
            shape3(BLOCK, x + u * w, y + d / 2 + 0.1, z, w / 7, 0.6, 5, if scenic_seed(seed + r * 5.0 + i) < 0.3 { "#9fd4f2" } else { "#7db7e0" }, METAL);
            shape3(BLOCK, x - w / 2 - 0.1, y + u * d, z, 0.6, d / 7, 5, "#8cc3e8", METAL);
        }
    }
}

fn vent(x: f64, y: f64, z: f64, c: const u8[:]) {
    shape3(ROUND, x, y, z + 2.6, 8, 6, 5.2, c);
    for k in 4 { shape3(BLOCK, x - 2.7 + k * 1.8, y + 3, z + 2.8, 0.9, 0.4, 3.4, "#b9c6d8"); }
    shape3(DRUM, x, y, z + 5.6, 4.4, 4.4, 1, "#cfd9e6", METAL);
}

fn city(t: f64, reach: f64, on: bool, lies: bool) {
    let odd = if lies { FADE[5] } else { "#eef2f8" };
    // Three roofs, the tall one with the pipe, and the landing after the wire.
    tower(20, 52, 48, 46, 0, 1);
    tower(94, 32, 38, 40, 0, 2);
    tower(118, 40, 34, 44, 30, 3);
    tower(206, 58, 46, 42, 8, 4);
    // Useful things: the plank, the pipe, the wire and the door.
    let plank = mark(48, 52, 0, on, reach);
    push3(59, 47.8, 0.7, -0.418);
    shape3(BLOCK, 0, 0, 0, 40, 4.4, 0.9, plank);
    pop3();
    let pipe = mark(100, 40, 4, on, reach);
    rod3(100.2, 42, 0, 100.2, 42, 33, 1.0, pipe);
    rod3(100.2, 42, 33, 106, 42, 33, 1.0, pipe);
    for k in 5 { shape3(ROUND, 100.5, 42, 3 + k * 6.6, 2, 3.6, 1.2, pipe); }
    let wire = mark(132, 48, 34, on, reach);
    rod3(130, 48, 30, 130, 48, 48, 1.1, wire);
    rod3(130, 48, 47, 192, 58, 25, 0.4, wire);
    rod3(192, 58, 8, 192, 58, 26, 1.1, mark(192, 58, 20, on, reach));
    let door = mark(222, 58, 14, on, reach);
    shape3(BLOCK, 224, 58, 15, 10, 16, 14, "#ffffff");
    shape3(BLOCK, 218.8, 58, 13.6, 0.8, 7, 11, door);
    shape3(BALL, 218, 60, 13.6, 0.9, 0.9, 0.9, "#ffd23c", METAL);
    // Things you can't use. They stay white, unless somebody breaks the rule.
    vent(14, 40, 0, odd);
    vent(30, 68, 0, "#eef2f8");
    vent(86, 20, 0, odd);
    vent(112, 28, 30, "#eef2f8");
    vent(206, 46, 8, odd);
    // Dead ends: a broken plank, a pipe that stops, a ladder that goes nowhere.
    push3(52, 66, 0.7, 0.12);
    shape3(BLOCK, -1, 0, 0, 16, 4.4, 0.9, odd);
    pop3();
    rod3(100.2, 25, 0, 100.2, 25, 16, 1.0, odd);
    rod3(100.2, 25, 16, 102, 25, 16, 1.0, odd);
    rod3(134, 30, 30, 134, 30, 42, 0.9, odd);
    rod3(134, 30, 41, 150, 26, 37, 0.4, odd);
    // A tank on legs and an aerial.
    for k in 4 { rod3(8 + (k % 2) * 7, 58 + (k / 2) * 7 + 6, 0, 8 + (k % 2) * 7, 64 + (k / 2) * 7, 8, 0.5, "#c3cedd"); }
    shape3(DRUM, 11.5, 67.5, 12, 11, 11, 9, "#f7f9fc");
    shape3(CONE, 11.5, 67.5, 18, 12, 12, 4, "#dbe4ee");
    rod3(120, 24, 30, 120, 24, 52, 0.4, "#c3cedd", METAL);
    for k in 3 { rod3(116 + k, 24, 40 + k * 4, 124 - k, 24, 40 + k * 4, 0.3, "#c3cedd", METAL); }
    // The rest of the city, below and beyond.
    for i in 70 {
        let x = -120 + 460 * scenic_seed(i * 2.0 + 4);
        let y = -190 + 300 * scenic_seed(i * 2.0 + 5);
        let near = y > 4 && y < 92 && x > -16 && x < 240;
        if near || y > 78 { continue; }
        let h = -46 + 70 * scenic_seed(i * 3.0) - (if y > -20 { 22.0 } else { 0.0 });
        let s = 18 + 16 * scenic_seed(i * 5.0);
        shape3(BLOCK, x, y, h - 50, s, s, 100, if i % 5 == 0 { "#cfe3f4" } else { "#f4f7fb" });
        shape3(BLOCK, x, y, h + 1, s * 0.5, s * 0.5, 4, "#e2eaf3");
        for k in 4 { shape3(BLOCK, x, y + s / 2, h - 7 - k * 9, s * 0.8, 0.6, 4.6, "#8fc4e6", METAL); }
    }
    shape3(BLOCK, 110, 20, -96, 700, 700, 4, "#a9cde6");
    for i in 5 {
        let x = 30 + i * 60.0 + 8 * sin(t * 0.4 + i);
        shape3(ROUND, x, 92 + 4 * sin(i * 2.0), -60, 5, 9, 4, ["#ffd23c", "#4fc0e8", "#ffffff"][i % 3]);
    }
}

export "climbable-colour" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let on = toggle("colour");
    let lies = toggle("lies");
    let reach = number_control("reach", 46);
    // Without a clear mark, the runner has to stop and work out the way.
    let lost = !on || lies;
    var total = 0.0;
    for m in ROUTE { total += if m.kind == THINK && !lost { 0.0 } else { m.secs }; }
    var t = time % total;
    var at = 1;
    var u = 0.0;
    for i in ROUTE.len {
        let secs = if ROUTE[i].kind == THINK && !lost { 0.0 } else { ROUTE[i].secs };
        at = i;
        if t < secs { u = t / secs; break; }
        t -= secs;
    }
    let m = ROUTE[at];
    let from = ROUTE[max(at - 1, 0)];
    let e = if m.kind == ZIP { u * u * (1.6 - 0.6 * u) } else { u };
    hx = from.x + (m.x - from.x) * e;
    hy = from.y + (m.y - from.y) * e;
    hz = from.z + (m.z - from.z) * e;

    var p = Pose {};
    var face = 0.0;
    p.blink = if time % 2.9 < 0.1 { 1.0 } else { 0.0 };
    let gone = hypot(hx - ROUTE[0].x, hy - ROUTE[0].y);
    if m.kind == RUNNING || m.kind == BALANCE {
        face = atan2(m.y - from.y, m.x - from.x);
        p.phase = gone / STEP_LEN;
        p.stride = 1;
        p.lean = 0.2;
        if m.kind == BALANCE {
            hz = 1.1;
            p.lean = 0.05;
            p.side = 0.12 * sin(u * 17);
            p.left = 1; p.right = 1;
            p.lx = 0; p.ly = -5.2; p.lz = 4.6 + sin(u * 17); p.rx = 0; p.ry = 5.2; p.rz = 4.6 - sin(u * 17);
        }
    } else if m.kind == CLIMB {
        // Hand over hand, then a step onto the roof.
        let top = smoothly(0.86, 1, u);
        hx += 4 * top - 1.2 * smoothly(0, 0.08, u) * (1 - top);
        hy += 2 * smoothly(0, 0.08, u);
        hz = min(30.0, 31 * u);
        let a = sin(u * 26);
        p.left = 1; p.right = 1;
        p.lx = 3.6; p.ly = -0.8; p.lz = 6.4 + 1.8 * a; p.rx = 3.6; p.ry = 0.8; p.rz = 6.4 - 1.8 * a;
        p.air = 1;
        p.phase = u * 4;
        p.nod = -0.4;
    } else if m.kind == ZIP {
        face = 0.16;
        hx = 130 + 62 * e - 1; hy = 48 + 10 * e; hz = 30 - 22 * e;
        p.air = 1;
        p.left = 1; p.right = 1;
        p.lx = 0.4; p.ly = -0.8; p.lz = 10.6; p.rx = 0.4; p.ry = 0.8; p.rz = 10.6;
        p.lean = -0.3 * (1 - u);
    } else if m.kind == THINK {
        p.look = 1.0 * sin(u * 2 * PI * 1.25);
        p.eyes = 1.6 * sin(u * 2 * PI * 1.25);
        p.right = smoothly(0.1, 0.25, u) * (1 - smoothly(0.85, 1, u));
        p.rx = 2.6; p.ry = 1.6; p.rz = 7.8;
    }

    // Follow a little behind time, so the way ahead is on screen.
    let ahead = clamp(hx + 14, 34, 206);
    front3(time, -0.42, 0.5, 1.3, "#2f9be0", "#d9f0ff", ahead, 46, 8 + hz * 0.6, 330);
    city(time, reach, on, lies);
    push3(hx, hy, hz, face, 0, 0, 0.95);
    traveller3(p, "#33415f", "#ffffff", "#2b2438");
    pop3();
    if m.kind == THINK {
        // A question over the head, the only sign this page allows itself.
        push3(hx, hy, 23 + hz, 0.42, 0, 0, 0.9 + 0.08 * sin(time * 6));
        for k in 7 { let a = -0.5 + k * 0.62; shape3(BALL, -2 * cos(a + 0.3), 0, 3.4 + 2 * sin(a), 1.2, 1.2, 1.2, "#ffc53d", NEON); }
        rod3(0.6, 0, 1.6, 0.2, 0, 0.1, 0.6, "#ffc53d", NEON);
        shape3(BALL, 0.2, 0, -1.8, 1.3, 1.3, 1.3, "#ffc53d", NEON);
        pop3();
    }
    finish_front3();
}
