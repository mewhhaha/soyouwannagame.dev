namespace rally_health_lesson;
import stage;
import kit;
import playset;
import wayfarer;
import std;
import math;

// A blow takes health away in two parts: the loss itself, and a claim on it that runs out. Hit back
// before then and you earn some of it again. So the best answer to being hit is to step forward.

let LOOP = 27.0;

struct World { x: f64 = 52, life: f64 = 100, claim: f64 = 100, hurt: f64 = -9, cut: f64 = -9, bx: f64 = 108, beast: f64 = 100, state: i64 = 0, began: f64 = 0, foot: f64 = 0, moving: f64 = 0, won: f64 = 0, drip: f64 = -9, falls: i64 = 0, kills: i64 = 0, roll: f64 = -9, way: f64 = 1, blows: i64 = 0, struck: bool = false }
var w = World {};

fn step(ctrl: Pad, window: f64, back: f64) {
    let now = sim_time();
    let since = now - w.hurt;
    let stun = since < 0.3;
    let rolling = now - w.roll < 0.38;
    w.moving = if stun || now - w.cut < 0.25 { 0.0 } else { ctrl.x };
    if ctrl.jump_pressed && !stun && now - w.roll > 0.7 { w.roll = now; w.way = if ctrl.x > 0 { 1.0 } else { -1.0 }; }
    if rolling { w.x += w.way * 62 * STEP; } else { w.x += w.moving * 27 * STEP; }
    if stun { w.x -= 40 * STEP; }
    w.x = clamp(w.x, 26, max(26.0, w.bx - 15));
    w.foot += abs(w.moving) * 27 * STEP / 11;
    if ctrl.action_pressed && now - w.cut > 0.34 && !stun && !rolling {
        w.cut = now;
        if w.bx - w.x < 27 {
            w.beast -= 5; w.blows += 1;
            // Hitting back only returns what is still claimed.
            let got = min(back, w.claim - w.life);
            if got > 0 { w.life += got; w.won += got; w.drip = now; }
        }
    }
    // The claim waits a moment and then melts away.
    if since > window * 0.35 { w.claim = max(w.life, w.claim - (30 / max(window * 0.65, 0.05)) * STEP); }
    // The beast walks up, rears for a while, and swipes.
    let u = now - w.began;
    if w.state == 0 { let gap = w.bx - w.x; if gap > 24 { w.bx -= 13 * STEP; } if gap < 27 && u > 1.5 { w.state = 1; w.began = now; } }
    else if w.state == 1 { if u > 0.62 { w.state = 2; w.began = now; w.struck = false; } }
    else {
        if u > 0.08 && !w.struck { w.struck = true; if w.bx - w.x < 29 && !rolling { w.life -= 26; w.claim = max(w.life, min(w.claim, w.life + 26)); w.hurt = now; } }
        if u > 0.5 { w.state = 0; w.began = now; }
    }
    if w.life <= 0 { w.falls += 1; w.life = 100; w.claim = 100; w.x = 24; w.hurt = -9; w.state = 0; w.began = now; }
    if w.beast <= 0 { w.kills += 1; w.beast = 100; w.bx = 142; w.state = 0; w.began = now; }
}

// First it backs off after a hit and loses the claim. From the second hit on it strikes back.
fn pilot(t: f64) -> Input {
    let gap = w.bx - w.x;
    let since = t - w.hurt;
    if t < 0.6 { return Input {}; }
    if w.life > 70 && t < 9 { return if since < 3 && since > 0 { Input { x: -1 } } else { Input { x: if gap > 24 { 1.0 } else { 0.0 } } }; }
    if t < 9 { return Input { x: if gap < 44 { -1.0 } else { 0.0 } }; }
    let beat = (t % 0.4) < 0.1;
    if since < 2.2 && since > 0.3 { return Input { x: if gap > 24 { 1.0 } else { 0.0 }, action: beat && gap < 26, .. }; }
    return Input { x: if gap > 24 { 1.0 } else { 0.0 }, action: beat && w.state == 0 && gap < 26 && t % 3 < 0.9, .. };
}

export "rally-health" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let window = number_control("window", 2.5);
    let back = number_control("back", 8);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps { step(tick(pilot(sim_time())), window, back); }
    let t = sim_time();
    let since = t - w.hurt;
    front3(t, 0, 0.24, 1.0, "#2a2544", "#c9705a", 80, 46, 26, 330);
    night3(0.62);
    // A gothic street at dusk: a low moon, tall houses, lamps, wet stones.
    shape3(BALL, 122, -120, 74, 42, 10, 42, "#ffe0b0", NEON);
    for i in 11 {
        let x = -28 + i * 21.0; let s = scenic_seed(i * 3.0 + 2); let tall = 42 + 26 * s;
        shape3(BLOCK, x, -28, tall / 2, 19, 18, tall, if i % 2 == 0 { "#5a4a68" } else { "#66546e" }, GRAIN); shape3(PEAK, x, -28, tall + 11, 21, 20, 22, "#3a304e", GRAIN); rod3(x, -28, tall + 20, x, -28, tall + 30, 0.7, "#2a2340");
        for k in 2 { for r in 2 { let lit = scenic_seed(i * 5.0 + k + r * 7) > 0.4; shape3(ROUND, x - 4 + k * 8, -18.6, 15 + r * 15.0, 4.4, 1, 8, if lit { "#ffb45a" } else { "#2e2742" }, if lit { NEON } else { 0.0 }); } }
        shape3(ROUND, x, -18.4, 4.4, 6, 1, 10, "#4a2c30", GRAIN);
    }
    paving3(-30, -16, 220, 112, 13, "#7a6c88", "#726480", "#82748f");
    for i in 3 { let x = 14 + i * 66.0; rod3(x, 2, 0, x, 2, 27, 1.4, "#2a2340", METAL); shape3(BLOCK, x, 2, 29, 5, 5, 6, "#ffc46a", NEON); shape3(PEAK, x, 2, 33.6, 7, 7, 4, "#2a2340", METAL); front_torch(x, 8, 26, 62, "#ffb46a", 1.0); }
    for i in 9 { shape3(CUBE, -6 + i * 22.0, 88, 4, 1, 1, 9, "#2a2340", METAL); if i > 0 { rod3(-28 + i * 22.0, 88, 7, -6 + i * 22.0, 88, 7, 0.8, "#2a2340", METAL); } }
    // The beast.
    let u = t - w.began;
    let rear = if w.state == 1 { smoothly(0, 0.5, u) } else if w.state == 2 { 1 - smoothly(0, 0.12, u) } else { 0.0 };
    let claw = if w.state == 2 { max(0.0, 1 - u / 0.4) } else { 0.0 };
    let hit = t - w.cut < 0.2 && w.bx - w.x < 28;
    push3(w.bx + (if hit { 1.6 } else { 0.0 }) - 5 * claw, 46, 0, PI, 0, -0.55 * rear, 1.35);
    let fur = if hit { "#fff0f0" } else { "#7a6288" };
    shape3(BALL, -3, 0, 13, 20, 15, 16, fur, GRAIN); shape3(BALL, 4, 0, 18, 15, 16, 15, "#8a7098", GRAIN); shape3(BALL, 12, 0, 20, 11, 9.4, 9, fur, GRAIN); shape3(BALL, 17, 0, 18.6, 9, 6, 5, "#a088a8");
    for k in 9 { shape3(CONE, -10 + k * 2.2, (k % 3 - 1) * 2.6, 23 + (k % 2), 4, 4, 7, "#2e2436", 0, 0, 0, -0.7); }
    for k in 2 {
        let m = k * 2 - 1.0; let s = sin(t * 7 + k * PI) * (if w.state == 0 && w.bx - w.x > 24 { 1.0 } else { 0.0 });
        shape3(BALL, 14.6, m * 2.8, 22.6, 2, 1.8, 2, "#ff5a3a", NEON); shape3(CONE, 9, m * 3.6, 26, 3.4, 3.4, 6, fur); shape3(CONE, 19, m * 1.8, 15.6, 1.2, 1.2, 3, "#fff6e6", 0, 0, 0, PI);
        rod3(-8, m * 5, 10, -9 + 3 * s, m * 6, 1, 5, fur, GRAIN); shape3(BALL, -7 + 3 * s, m * 6, 1, 7, 4.4, 2.6, "#2e2436");
        let ax = 10 + 9 * claw - 3 * s; let az = 3 + 17 * rear * (if k == 1 { 1.0 } else { 0.4 });
        rod3(5, m * 7, 17, ax, m * 8, az, 5.4, fur, GRAIN); for j in 3 { shape3(CONE, ax + 3, m * 8 - 2 + j * 2, az, 1.5, 1.5, 5, "#fff0d6", 0, 0, 0, PI / 2); }
    }
    rod3(-12, 0, 14, -24, 3 * sin(t * 3), 20, 2.4, "#2e2436");
    pop3();
    if claw > 0 { for k in 3 { rod3(w.bx - 20, 54, 24 - k * 4.4, w.bx - 32, 56, 8 - k * 3.0, 1.1 * claw, "#ffe0d0", NEON); } }
    // The hunter in a long coat with a saw blade.
    var p = Pose {};
    let slash = max(0.0, 1 - (t - w.cut) / 0.25);
    p.phase = w.foot; p.stride = abs(w.moving); p.right = 1; p.rx = 2 + 5 * slash; p.ry = 2.4 - 3 * slash; p.rz = 8 + 3 * slash; p.lean = if since < 0.3 { -0.4 } else { 0.18 };
    let rolling = t - w.roll < 0.38;
    push3(w.x, 48, if rolling { 3.0 } else { 0.0 }, 0.3, 0, if rolling { w.way * (t - w.roll) / 0.38 * 2 * PI } else { 0.0 }, if rolling { 1.15 } else { 1.5 });
    traveller3(p, if since < 0.12 { "#ffffff" } else { "#7a4a3c" }, "#c9384e", "#2b2230");
    shape3(DRUM, 0, 0, 15.6, 10.6, 10.6, 1, "#33283c"); shape3(DRUM, 0, 0, 17.4, 6, 6, 3.6, "#33283c"); shape3(DRUM, 0, 0, 16.4, 6.4, 6.4, 0.9, "#c9384e");
    push3(p.rx + 0.6, p.ry, p.rz, 0, 0, 0.4 + 1.3 * slash); shape3(BLOCK, 0, 0, 5, 1.8, 0.7, 11, "#d8e0ee", METAL); for k in 4 { shape3(CONE, 1.4, 0, 1.4 + k * 2.4, 1.4, 0.8, 1.8, "#d8e0ee", METAL, 0, 0, PI / 2); } pop3();
    pop3();
    if slash > 0 { for k in 7 { let a = -0.9 + k * 0.32; shape3(BALL, w.x + 10 + 14 * cos(a), 58, 14 + 13 * sin(a), 3 * slash, 1, 3 * slash, "#ffffff", NEON); } }
    // What you win back flies home.
    if t - w.drip < 0.5 { let v = (t - w.drip) / 0.5; for k in 9 { let q = clamp(v * 1.4 - k * 0.05, 0, 1); shape3(BALL, w.bx - 16 + (w.x - w.bx + 16) * q, 60, 20 + 14 * q * (1 - q) + 5 * sin(k * 2.0) * (1 - q), 2.6, 2.6, 2.6, "#ff9a3d", NEON); } }
    if since < 0.3 { burst3(w.x + 3, 58, 14, since / 0.3, 13, "#ff4b5c", 12); }
    finish_front3();
    // The bar: red is yours, orange can still be won back.
    round_rect(4, 3, 88, 9, 2, PANEL_INK);
    round_rect(6.4, 5.2, 83, 4.6, 1.2, "#3a2a40");
    if w.claim > w.life { round_rect(6.4, 5.2, 83 * w.claim / 100, 4.6, 1.2, if sin(t * 14) > -0.4 { "#ff9a3d" } else { "#ffc46a" }); }
    round_rect(6.4, 5.2, max(1.6, 83 * w.life / 100), 4.6, 1.2, "#ff4b5c");
    counter("WON BACK", w.won, 104, 3, 52, "#ffb46a");
    gauge("BEAST", w.beast / 100, 104, 14, 52, "#b8a0d8");
    if w.claim > w.life + 1 && since > 0.3 { plate("HIT BACK", 30, 14, 36, "#ffb46a"); }
}
