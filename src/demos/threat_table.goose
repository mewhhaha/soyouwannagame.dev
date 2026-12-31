namespace threat_table_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// The boss keeps a list with one number for every hero. Damage adds to it, and the knight's hits
// count several times. It attacks the top name, but only changes its mind for a clear lead.

let LOOP = 30.0;
let KNIGHT = 0;

struct Hero { threat: f64 = 0, life: f64 = 100, x: f64 = 0, y: f64 = 0, wait: f64 = 0, hit: f64 = -9, struck: f64 = -9, down: f64 = -9 }
struct World { all: Hero[4] = [Hero {}; 4], target: i64 = 0, yaw: f64 = 0, bx: f64 = 80, by: f64 = 44, swing: f64 = 1.5, blow: f64 = -9, turned: f64 = -9, falls: i64 = 0, turns: i64 = 0, taunt: f64 = -9, ready: f64 = 0, damage: f64 = 0 }
var w = World {};

let HOME = [[57.0, 50.0], [104.0, 30.0], [116.0, 72.0], [78.0, 84.0]];
let RATE = [7.0, 9.0, 12.0, 7.0];       // damage each second; the healer's is healing
let GAP = [0.8, 0.6, 1.1, 1.4];

fn start() { w = World {}; for i in 4 { w.all[i].x = HOME[i][0]; w.all[i].y = HOME[i][1]; w.all[i].wait = 0.3 * i; } }

fn step(ctrl: Pad, more: f64, lead: f64, rage: bool) {
    let now = sim_time();
    if (ctrl.action_pressed || ctrl.jump_pressed) && now >= w.ready && w.all[KNIGHT].down < 0 {
        // A taunt puts you level with whoever is on top, and the boss looks at you.
        var top = 0.0;
        for h in w.all { top = max(top, h.threat); }
        w.all[KNIGHT].threat = max(w.all[KNIGHT].threat, top * 1.02);
        w.target = KNIGHT; w.turned = now; w.taunt = now; w.ready = now + 6;
    }
    for i in 4 {
        var h .= w.all[i];
        if h.down > 0 { if now - h.down > 4 { h.down = -9; h.life = 60; h.threat = 0; } continue; }
        h.wait -= STEP;
        if h.wait <= 0 {
            h.wait += GAP[i]; h.hit = now;
            // In the middle of the fight the wizard forgets to hold back.
            let burst = if i == 2 && rage && now > 9 && now < 17 { 5.0 } else { 1.0 };
            let hurt = RATE[i] * GAP[i] * burst;
            if i < 3 { w.damage += hurt; }
            h.threat += hurt * (if i == KNIGHT { more } else if i == 3 { 0.5 } else { 1.0 });
            if i == 3 { for &o in w.all { if o.down < 0 { o.life = min(100.0, o.life + 9); } } }
        }
        // The wizard steps back from a boss that comes too close.
        let far = hypot(HOME[i][0] - w.bx, HOME[i][1] - w.by);
        let push = if i == KNIGHT { 0.0 } else { max(0.0, 25 - far) };
        let tx = if i == KNIGHT { w.bx + 21 * cos(w.yaw) } else { HOME[i][0] + (HOME[i][0] - w.bx) / max(far, 1.0) * push };
        let ty = if i == KNIGHT { w.by + 21 * sin(w.yaw) } else { HOME[i][1] + (HOME[i][1] - w.by) / max(far, 1.0) * push };
        if i != KNIGHT || w.target == KNIGHT { h.x += (tx - h.x) * 2.4 * STEP; h.y += (ty - h.y) * 2.4 * STEP; }
        else { let d = hypot(w.bx - h.x, w.by - h.y); if d > 20 { h.x += (w.bx - h.x) / d * 20 * STEP; h.y += (w.by - h.y) / d * 20 * STEP; } }
    }
    // Change target only for a lead of so many percent.
    let mine = if w.all[w.target].down > 0 { -1.0 } else { w.all[w.target].threat * lead / 100 };
    var best = w.target;
    var most = mine;
    for h, i in w.all { if h.down < 0 && i != w.target && h.threat > most { most = h.threat; best = i; } }
    if best != w.target { w.target = best; w.turned = now; w.turns += 1; }
    let a .= w.all[w.target];
    w.yaw += angle_delta(w.yaw, atan2(a.y - w.by, a.x - w.bx)) * 4 * STEP;
    let d = hypot(a.x - w.bx, a.y - w.by);
    if d > 22 { w.bx += (a.x - w.bx) / d * 15 * STEP; w.by += (a.y - w.by) / d * 15 * STEP; }
    w.bx += (80 - w.bx) * 0.12 * STEP; w.by += (46 - w.by) * 0.12 * STEP;
    w.swing -= STEP;
    if w.swing <= 0 && d < 26 {
        w.swing = 1.3; w.blow = now;
        // Plate armour takes the blow. A robe does not.
        a.life -= if w.target == KNIGHT { 9.0 } else { 38.0 };
        a.struck = now;
        if a.life <= 0 { a.life = 0; a.down = now; w.falls += 1; }
    }
}

fn pilot(t: f64) -> Input { return Input { action: t > 14.7 && t < 14.9 }; }

let COAT = ["#3f7be0", "#43b070", "#a14fe0", "#fff0d6"];
let NAMES = ["KNIGHT", "ARCHER", "WIZARD", "HEALER"];
let INK = ["#8fc0ff", "#8df0b0", "#d8a6ff", "#fff0d6"];

export "threat-table" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let more = number_control("knight", 4);
    let lead = number_control("lead", 120);
    let rage = toggle("burst");
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); }
    for i in steps { step(tick(pilot(sim_time())), more, lead, rage); }
    let t = sim_time();
    scene3(t, 0, 0.86, 1.0, "#2a1420", "#5a2a2a", 80, 50, 8, 380);
    night3(0.42);
    // A round arena over lava.
    shape3(BLOCK, 80, 50, -18, 800, 600, 6, "#ff5a1a", NEON);
    for i in 50 { let x = -60 + 280 * scenic_seed(i * 3.0); let y = -50 + 210 * scenic_seed(i * 3.0 + 1); shape3(ROCK, x, y, -15 + 0.6 * sin(t + i), 26 + 22 * scenic_seed(i + 5.0), 18 + 16 * scenic_seed(i + 8.0), 6, "#3a2430", GRAIN, i); }
    shape3(DRUM, 80, 54, -8, 162, 100, 15, "#6a5264", GRAIN); shape3(DRUM, 80, 54, -0.6, 152, 92, 1.8, "#8a7082", GRAIN);
    for k in 3 { ring3(80, 54, 0.5, 14 + k * 14.0, 1, "#b8926a"); }
    for k in 12 { let a = k * PI / 6 + 0.26; let x = 80 + 76 * cos(a); let y = 54 + 45 * sin(a); if sin(a) > 0.6 { continue; } shape3(DRUM, x, y, 8, 6, 6, 18, "#8a7082", GRAIN); shape3(BLOCK, x, y, 17.6, 8.4, 8.4, 2.4, "#a88a98"); shape3(CONE, x, y, 21.4 + 0.6 * sin(t * 12 + k), 5, 5, 7, "#ff9a2e", NEON); }
    // The boss: a horned beast with a club.
    let blow = t - w.blow;
    let arm = if blow < 0.25 { 1 - blow / 0.25 } else { 0.0 };
    push3(w.bx, w.by, 1, w.yaw, 0, 0, 1.25);
    let c = if (t - w.turned) < 0.5 { "#ff7a4a" } else { "#b8443a" };
    for k in 2 { let m = k * 2 - 1.0; shape3(ROUND, 0, m * 4.4, 3, 6, 5, 7, "#7a2c30"); shape3(BALL, 1.6, m * 4.6, 1, 8, 5.4, 3.4, "#5a2028"); }
    shape3(BALL, 0, 0, 12, 14, 17, 15, c, GRAIN); shape3(BALL, 3, 0, 10.4, 10, 12, 11, "#e8a070", GRAIN);
    shape3(BALL, 4.6, 0, 21, 10, 10.6, 9.4, c, GRAIN); shape3(BALL, 9, 0, 19.2, 5, 7, 4.4, "#e8a070");
    for k in 2 {
        let m = k * 2 - 1.0;
        shape3(BALL, 9, m * 2.6, 22.6, 1.9, 2.2, 2.2, "#ffe27a", NEON); rod3(3, m * 4, 24.6, 3, m * 9, 27, 2.6, "#fff0d6"); rod3(3, m * 9, 27, 5.6, m * 9.6, 32, 1.9, "#fff0d6"); shape3(CONE, 10.6, m * 2, 17.6, 1.2, 1.2, 2.2, "#ffffff");
        let lift = if k == 1 { 7 - 12 * arm } else { -3.0 };
        rod3(0, m * 8, 16, 8, m * 10.5, 13 + lift, 4.4, c); shape3(BALL, 8, m * 10.5, 13 + lift, 5, 5, 5, "#7a2c30");
        if k == 1 { rod3(8, m * 10.5, 13 + lift, 15, m * 8, 22 + lift - 14 * arm, 2.4, "#6a4226"); shape3(BALL, 16.5, m * 7.4, 24 + lift - 16 * arm, 7, 7, 8.6, "#8a5a34", GRAIN); }
    }
    pop3();
    if blow < 0.3 { let h = w.all[w.target]; burst3(h.x, h.y, 5, blow / 0.3, 15, "#ffb93f", 12); }
    let on = w.all[w.target];
    arrow3(w.bx + 15 * cos(w.yaw), w.by + 15 * sin(w.yaw), w.bx + (on.x - w.bx) * 0.86, w.by + (on.y - w.by) * 0.86, 0.9, 3.4, "#ff5d4a");
    ring3(on.x, on.y, 0.9, 7, 1.1, "#ff5d4a");
    for h, i in w.all {
        let hit = t - h.hit;
        let face = atan2(w.by - h.y, w.bx - h.x);
        var p = Pose {};
        p.right = 1; p.rx = 3 + (if hit < 0.2 { 2.4 } else { 0.0 }); p.ry = 2.4; p.rz = 7;
        if i == 0 { p.left = 1; p.lx = 4; p.ly = -1.6; p.lz = 6; }
        let fall = if h.down > 0 { min(1.0, (t - h.down) * 3) } else { 0.0 };
        push3(h.x, h.y, 0.4 + 3 * fall, face, 0, -PI / 2 * fall, 1.25);
        traveller3(p, if t - h.struck < 0.15 { "#ffffff" } else { COAT[i] }, ["#c9d2e6", "#ffd24a", "#ffd24a", "#ff8ab0"][i], ["#8a5a3c", "#c98a3c", "#e8e8f8", "#e07a3c"][i]);
        if i == 0 { shape3(BLOCK, 5.4, -1.4, 6, 1, 6, 7.4, "#c9d2e6", METAL); shape3(BLOCK, 6, -1.4, 6, 0.6, 1.4, 6, "#ffd24a", METAL); rod3(p.rx + 0.6, 2.8, 7, p.rx + 5, 2.4, 11, 1, "#e8f0ff", METAL); }
        else if i == 1 { for k in 6 { let a = -1.2 + k * 0.48; rod3(3.4 + 2.4 * cos(a), 2.6, 7 + 5 * sin(a), 3.4 + 2.4 * cos(a + 0.48), 2.6, 7 + 5 * sin(a + 0.48), 0.8, "#b5713c"); } }
        else { rod3(p.rx + 0.8, 2.8, 1, p.rx + 0.8, 2.8, 14, 0.8, "#9a6a3c"); shape3(BALL, p.rx + 0.8, 2.8, 15, 3, 3, 3, if i == 2 { "#d07aff" } else { "#ffe27a" }, NEON); }
        pop3();
        if h.down < 0 && i > 0 && i < 3 && hit < 0.3 { let u = hit / 0.3; shape3(BALL, h.x + (w.bx - h.x) * u, h.y + (w.by - h.y) * u, 10, 2.4, 2.4, 2.4, if i == 1 { "#c8ffd8" } else { "#d07aff" }, NEON); }
        torch3(h.x, h.y, 18, 0, 2 * PI, 40, "#ffd9b0", 0.6);
    }
    torch3(w.bx, w.by + 8, 40, 0, 2 * PI, 90, "#ffb080", 0.8);
    if t - w.taunt < 0.7 { ring3(w.all[0].x, w.all[0].y, 2, 6 + 30 * (t - w.taunt), 1.6, "#8fc0ff"); }
    finish3();
    // The table itself, longest bar first in the boss's eyes.
    var top = 1.0;
    for h in w.all { top = max(top, h.threat); }
    round_rect(3, 66, 60, 31, 2.4, PANEL_INK);
    for h, i in w.all {
        let y = 68.4 + i * 7.0;
        label(NAMES[i], 6, y, INK[i], 3.6);
        round_rect(26, y, 34, 3.8, 1.2, "#3a4270");
        if h.threat > 0 { round_rect(26, y, max(1.4, 34 * h.threat / top), 3.8, 1.2, INK[i]); }
        if i == w.target { round_rect(23, y, 1.8, 3.8, 0.8, "#ff5d4a"); }
    }
    counter("KNOCKED OUT", w.falls, 4, 3, 48, if w.falls > 0 { "#ff8d98" } else { "#7df7a8" });
    gauge("TAUNT", clamp(1 - (w.ready - t) / 6, 0, 1), 116, 14, 40, "#8fc0ff");
}
