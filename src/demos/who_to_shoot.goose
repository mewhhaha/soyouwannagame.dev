namespace who_to_shoot_lesson;
import stage;
import kit;
import playset;
import std;
import math;

// A tower that can reach six balloons still has to choose one. Sort them by one number and take
// the top: how far they have come, how near they are, or how tough they are.

let LOOP = 30.0;
let MOST = 40;
let TX = 78.0;
let TY = 56.0;
let PACE = 0.42;         // seconds between two darts

let WAY = [[-8.0, 30.0], [40.0, 30.0], [40.0, 78.0], [66.0, 84.0], [66.0, 34.0], [92.0, 28.0], [98.0, 80.0], [124.0, 80.0], [124.0, 40.0], [172.0, 40.0]];
struct Balloon { d: f64 = -1, kind: i64 = 0, pop: f64 = -9, x: f64 = 0, y: f64 = 0 }
struct Dart { x: f64 = 0, y: f64 = 0, to: i64 = -1, z: f64 = 0 }
struct World { all: Balloon[40] = [Balloon {}; 40], darts: Dart[10] = [Dart {}; 10], sent: i64 = 0, wait: f64 = 0, aim: f64 = 0, pick: i64 = -1, out: i64 = 0, popped: i64 = 0, shift: i64 = 0, turn: i64 = 0, kick: f64 = 0, lost: f64 = -9 }
var w = World {};

fn way_at(d: f64) -> f64, f64, bool {
    var left = d;
    for i in 9 {
        let dx = WAY[i + 1][0] - WAY[i][0];
        let dy = WAY[i + 1][1] - WAY[i][1];
        let long = hypot(dx, dy);
        if left <= long { return WAY[i][0] + dx * left / long, WAY[i][1] + dy * left / long, false; }
        left -= long;
    }
    return 172.0, 40.0, true;
}
// Red, blue, green, yellow: each one tougher and faster than the last.
fn speed_of(kind: i64) -> f64 { return [16.0, 19.0, 23.0, 29.0][kind]; }

// The four ways to choose. The balloon with the highest score is the one.
fn score(b: Balloon, order: i64) -> f64 {
    if order == 0 { return b.d; }                                // first: closest to the exit
    if order == 1 { return -b.d; }                               // last: just came in
    if order == 2 { return -hypot(b.x - TX, b.y - TY); }         // close: nearest to the tower
    return b.kind * 1000 + b.d;                                  // strong: toughest, then first
}

fn step(ctrl: Pad, order: i64, reach: f64) {
    if ctrl.action_pressed || ctrl.jump_pressed { w.shift += 1; }
    // Balloons come in clumps, with a fast yellow one from behind now and then.
    let due = 0.8 + w.sent * 0.52 + floor(w.sent / 6.0) * 1.1;
    if sim_time() > due && w.sent < MOST {
        let kind = [0, 1, 0, 2, 1, 3, 1, 0, 2, 0, 3, 1, 2, 1, 0, 3, 2, 3, 1, 2][w.sent % 20];
        w.all[w.sent] = Balloon { d: 0, kind: kind, .. };
        w.sent += 1;
    }
    w.pick = -1;
    var best = -99999.0;
    for i in w.sent {
        var b .= w.all[i];
        if b.d < 0 { continue; }
        b.d += speed_of(b.kind) * STEP;
        let x, y, gone = way_at(b.d);
        b.x = x; b.y = y;
        if gone { b.d = -1; w.out += b.kind + 1; w.lost = sim_time(); continue; }
        // A balloon that already has enough darts on the way is not worth another.
        var coming = 0;
        for a in w.darts { if a.to == i { coming += 1; } }
        if hypot(x - TX, y - TY) < reach && coming <= b.kind {
            let s = score(w.all[i], order);
            if s > best { best = s; w.pick = i; }
        }
    }
    w.kick = max(0.0, w.kick - 6 * STEP);
    w.wait -= STEP;
    if w.pick >= 0 {
        let b = w.all[w.pick];
        w.aim += clamp(angle_delta(w.aim, atan2(b.y - TY, b.x - TX)), -16 * STEP, 16 * STEP);
        if w.wait <= 0 {
            w.wait = PACE; w.kick = 1;
            w.darts[w.turn % 10] = Dart { TX, TY, w.pick, 13 };
            w.turn += 1;
        }
    }
    for &a in w.darts {
        if a.to < 0 { continue; }
        var b .= w.all[a.to];
        if b.d < 0 { a.to = -1; continue; }
        let d = hypot(b.x - a.x, b.y - a.y);
        let go = 190 * STEP;
        if d < go + 1 {
            a.to = -1; b.pop = sim_time(); w.popped += 1;
            // Under the skin is the next weaker balloon.
            if b.kind == 0 { b.d = -1; } else { b.kind -= 1; }
        } else { a.x += (b.x - a.x) / d * go; a.y += (b.y - a.y) / d * go; }
    }
}

let SKIN = ["#ff4b57", "#3f9bff", "#5ccb4c", "#ffd23a"];

export "who-to-shoot" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let base = number_control("order", 0) as i64;
    let reach = number_control("reach", 36);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(Input {}), (base + w.shift) % 4, reach); }
    let order = (base + w.shift) % 4;
    let t = sim_time();
    scene3(t, 0, 0.98, 1.0, "#9ae0ee", "#d9f3d8", 80, 53, 0, 420);
    meadow3(t, 31);
    woods3(2, 4);
    for i in 130 {
        let x, y, gone = way_at(i * 2.9);
        if gone { break; }
        shape3(DRUM, x, y, 0.1, 14.5, 14.5, 0.9, "#c9a26a", GRAIN);
        shape3(DRUM, x, y, 0.2, 12, 12, 1.0, if i % 2 == 0 { "#e6c78e" } else { "#e0bf84" }, GRAIN);
    }
    leafy3(18, 62, 0, 1.4); leafy3(20, 84, 0, 1.1); leafy3(146, 78, 0, 1.4); leafy3(112, 58, 0, 0.8); pine3(52, 58, 0, 0.9); leafy3(148, 20, 0, 1.0);
    for i in 7 { shape3(ROCK, 10 + i * 22.0, 96 - 4 * scenic_seed(i), 1, 8, 6, 5, "#a9adb8", GRAIN, i); }
    // The tower: a cannon on a drum, and the ring of its reach.
    shape3(DRUM, TX, TY, 0.45, reach * 2, reach * 2, 0.5, "#8fd46a");
    ring3(TX, TY, 1.0, reach, 0.9, "#ffffff");
    for i in 45 {
        // The road shows through the disc.
        let x, y, gone = way_at(60 + i * 5.4);
        if hypot(x - TX, y - TY) < reach + 4 { shape3(DRUM, x, y, 0.62, 12, 12, 0.6, "#edd3a0", GRAIN); }
    }
    shape3(DRUM, TX, TY, 3, 16, 16, 6, "#b7bfd6", GRAIN);
    shape3(DRUM, TX, TY, 6.6, 13, 13, 2, "#7f8bb0", GRAIN);
    push3(TX, TY, 8, w.aim);
    shape3(BALL, 0, 0, 3, 11, 11, 9, "#4f5d92", METAL);
    rod3(0, 0, 4.4, 12 - w.kick * 3, 0, 5, 2.4, "#39426e", METAL);
    rod3(9.4 - w.kick * 3, 0, 4.9, 12.6 - w.kick * 3, 0, 5, 3, "#ffc94a", METAL);
    pop3();
    for i in w.sent {
        let b = w.all[i];
        let since = t - b.pop;
        if since < 0.25 && b.pop > 0 { burst3(b.x, b.y, 12, since / 0.25, 9, SKIN[min(b.kind + 1, 3)], 8); }
        if b.d < 0 { continue; }
        let bob = 0.6 * sin(t * 4 + i);
        let s = 0.9 + b.kind * 0.1;
        shape3(DRUM, b.x, b.y, 0.9, 5, 5, 0.3, "#8f7a50");
        push3(b.x, b.y, 9 + bob, 0, 0, 0, s);
        shape3(BALL, 0, 0, 4, 8.4, 8.4, 10, SKIN[b.kind], METAL);
        shape3(CONE, 0, 0, -1.4, 2, 2, 1.6, SKIN[b.kind]);
        rod3(0, 0, -1.6, 0.5 * sin(t * 3 + i), 0, -6, 0.2, "#ffffff");
        shape3(BALL, -2, 1.6, 6.8, 1.6, 1.6, 2.4, "#ffffff", NEON);
        pop3();
        if i == w.pick { ring3(b.x, b.y, 13 + bob, 8, 1, "#fff6c4"); }
    }
    for a in w.darts {
        if a.to < 0 { continue; }
        let b = w.all[a.to];
        let d = max(hypot(b.x - a.x, b.y - a.y), 0.1);
        rod3(a.x, a.y, 13, a.x + (b.x - a.x) / d * 6, a.y + (b.y - a.y) / d * 6, 13, 0.7, "#fff3b8", NEON);
    }
    finish3();
    if w.pick >= 0 {
        // The number the choice was made on.
        let b = w.all[w.pick];
        let v = if order < 2 { b.d / 3.2 } else if order == 2 { hypot(b.x - TX, b.y - TY) } else { b.kind + 1.0 };
        let sx = screen3(0, b.x, b.y, 24);
        let sy = max(screen3(1, b.x, b.y, 24), 21);
        round_rect(sx - 7, sy - 7, 14, 7.4, 2, PANEL_INK);
        label_number(v, 0, sx, sy - 5.8, "#fff6c4", 5, 1);
    }
    let names = ["FIRST", "LAST", "CLOSE", "STRONG"];
    for i in 4 {
        let on = i == order;
        round_rect(26 + i * 27.0, 87, 25.4, 9.4, 2.4, if on { "#ffd24a" } else { PANEL_INK });
        label(names[i], 38.7 + i * 27, 89.6, if on { "#2a2440" } else { "#c9d2f4" }, 4.4, 1);
    }
    counter("POPPED", w.popped, 4, 3, 42, "#7df7a8");
    counter("GOT AWAY", w.out, 110, 3, 46, if t - w.lost < 0.5 { "#ffffff" } else { "#ff8d98" });
}
