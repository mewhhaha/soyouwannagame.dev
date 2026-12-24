namespace offline_progress_lesson;
import stage;
import std;
import math;

// Earnings while the game is closed. Nothing runs while it is closed, so do not play the missed
// time back. On quit, store a timestamp. On return, work out the gap and pay out once:
//     earned = rate * min(gap, cap)
// One multiplication, however long the player was away.
// The toggle plays the gap back one second at a time instead, to show what that costs.

let RATE = 5.0;          // gems per second while playing
let OPEN = 3.0;          // seconds the game is open before it closes
let AWAY = 4.0;          // seconds the closed period takes on screen
let TPS = 6000.0;        // catch-up steps per second on this pretend machine
let START = 1000.0;
let PILE = ["#ff6b8b", "#4cc9f0", "#ffd166", "#b388ff", "#3ed598"];

fn smooth_step(u: f64) -> f64 {
    let c = clamp(u, 0.0, 1.0);
    return c * c * (3.0 - 2.0 * c);
}

// ---- drawing ----

fn cog(x: f64, y: f64, z: f64, radius: f64, turn: f64, c: const u8[:]) {
    push3(x, y, z, 0, 0, turn, radius);
    for i in 8 { shape3(BLOCK, 0.95 * cos(i * PI / 4), 0, 0.95 * sin(i * PI / 4), 0.42, 0.5, 0.4, c, METAL, 0, 0, -i * PI / 4); }
    shape3(DRUM, 0, 0, 0, 1.8, 1.8, 0.42, c, METAL, 0, PI / 2);
    shape3(DRUM, 0, 0.2, 0, 0.7, 0.7, 0.4, "#fff3c4", METAL, 0, PI / 2);
    pop3();
}

// The mine: a drill in a hill, a belt, and a heap of gems. `spin` stops when the game is closed.
fn mine(t: f64, spin: f64, running: bool, hour: f64, earned: f64) {
    // The sun and the moon go round once a day. Being away shows as days flying past.
    let a = (hour - 6) / 24 * 2 * PI;
    let night = clamp(0.5 - 1.6 * sin(a), 0.0, 1.0);
    let shade = min(4, floor(night * 5) as i64);
    scene3(t, 0, 0.3, 1, ["#4aa8ff", "#5a8cf0", "#5a62cc", "#3a3c98", "#22246c"][shade], ["#ffe3b8", "#ffc99a", "#ffa08a", "#a86ab0", "#5a4aa0"][shade], 80, 0, 17, 420);
    shape3(BALL, 80 - 92 * cos(a), -120, 24 + 62 * sin(a), 20, 10, 20, "#ffd23c", NEON);
    shape3(BALL, 80 + 92 * cos(a), -120, 24 - 62 * sin(a), 15, 9, 15, "#f0f4ff", NEON);
    if night > 0.4 { for i in 26 { let d = 1.6 * night * (0.6 + 0.4 * sin(t * 3 + i)); shape3(ROCK, -10 + 180 * scenic_seed(i), -130, 44 + 46 * scenic_seed(i + 40), d, d, d, "#ffffff", NEON); } }
    night3(1 - 0.62 * night);

    shape3(BLOCK, 80, 20, -3, 320, 130, 6, "#8fdc6c", GRAIN);
    for i in 7 { shape3(BALL, -20 + i * 34, -62, -4, 60, 34, 40 + 16 * scenic_seed(i), if i % 2 == 0 { "#6fc46a" } else { "#86d46a" }); }
    for i in 5 { pine3([-2.0, 8.0, 150.0, 162.0, 70.0][i], [-26.0, -34.0, -30.0, -20.0, -40.0][i], 0, 1.1 + 0.3 * scenic_seed(i)); }
    // The hill, with a timber mouth.
    for i in 6 { shape3(ROCK, 108 + [0.0, -17.0, 18.0, -8.0, 10.0, 0.0][i], -20 + (i % 2) * 5, [14.0, 9.0, 8.0, 26.0, 24.0, 35.0][i], [40.0, 26.0, 28.0, 26.0, 26.0, 22.0][i], 26, [32.0, 22.0, 20.0, 22.0, 24.0, 18.0][i], if i % 2 == 0 { "#c4a4e8" } else { "#b494dc" }, GRAIN, i); }
    shape3(ROUND, 108, -4, 11, 24, 5, 24, "#3a2450");
    for s in 2 { shape3(BLOCK, 108 + (s * 2 - 1.0) * 12, -1, 11, 4, 5, 24, "#d08a4a", GRAIN); }
    shape3(BLOCK, 108, -1, 24, 32, 6, 4.4, "#e09a56", GRAIN);
    for s in 2 { shape3(BALL, 108 + (s * 2 - 1.0) * 12, 3.4, 27.5, 4, 4, 5, if running { "#ffe27a" } else { "#6a5a80" }, if running { NEON } else { 0.0 }); }
    if running { light3(108, 6, 16, 30); }
    // The machine turns the belt.
    shape3(ROUND, 141, 2, 11, 24, 15, 22, "#ff7a5c");
    shape3(ROUND, 141, 2, 23, 27, 17, 4, "#ffcf5c");
    shape3(DRUM, 148, -1, 31, 7, 7, 14, "#8f78d8");
    cog(136, 11, 13, 7, spin * 2, "#ffcf3c");
    cog(148.4, 11, 13, 5.4, -spin * 2.6 + 0.3, "#5fe0c8");
    if running { for i in 5 { let u = (spin * 0.8 + i * 0.2) % 1.0; shape3(BALL, 148 + 10 * u, -1, 40 + 22 * u, 5 + 8 * u, 5 + 8 * u, 5 + 7 * u, "#ffffff", GHOST); } }
    // The belt runs from the mouth to the heap.
    shape3(ROUND, 88, 14, 4, 48, 11, 5, "#5b48a0");
    for i in 12 { shape3(BLOCK, 68 + i * 4 - spin * 14 % 4, 14, 6.8, 1.4, 10, 0.6, "#8f7ae0"); }
    for i in 5 {
        let u = (spin * RATE * 0.25 + i * 0.2) % 1.0;
        shape3(GEM, 110 - 46 * u, 14 - 12 * (1 - min(1.0, u * 5)), 10.4, 6, 6, 7, PILE[i], METAL, u * 6);
    }
    // The heap grows with what has been earned.
    let count = 14 + min(76, (earned / 1700) as i64);
    for i in count {
        let layer = if i < 34 { 0 } else if i < 60 { 1 } else if i < 78 { 2 } else { 3 };
        let r = [20.0, 14.0, 9.0, 4.0][layer] * sqrt(scenic_seed(i * 3 + 1));
        let b = i * 2.4;
        shape3(GEM, 40 + r * cos(b), 20 + r * 0.7 * sin(b), 3 + layer * 5.4, 7, 7, 8, PILE[i % 5], METAL, b, 0.5 * sin(i * 2.0));
    }
}

// The miner digs while the game runs and sleeps on the spot while it is closed.
fn miner(t: f64, running: bool, closed: bool, back: bool) {
    let hop = if back { 6 * abs(sin(t * 6)) } else { 0.0 };
    push3(76, 34, hop, if closed { 0.2 } else { 0.5 }, 0, if closed { 0.32 } else { 0.0 }, 1.35);
    bot3(if running { t * 9 } else { 0.0 }, "#ffffff");
    shape3(BALL, 0, 0, 14.4, 12, 9, 5, "#ffb52e");
    shape3(DRUM, 0, 4, 15.6, 3, 3, 1.4, "#fff6c0", if closed { 0.0 } else { NEON }, 0, PI / 2);
    pop3();
    if closed {
        for i in 3 {
            let u = (t * 0.45 + i * 0.333) % 1.0;
            let d = 2 + 3 * u;
            let x = 84 + 10 * u + 2 * sin(u * 9);
            let z = 24 + 24 * u;
            rod3(x, 36, z + d, x + d, 36, z + d, 0.6, "#ffffff", NEON);
            rod3(x + d, 36, z + d, x, 36, z, 0.6, "#ffffff", NEON);
            rod3(x, 36, z, x + d, 36, z, 0.6, "#ffffff", NEON);
        }
    }
}

export "offline-progress" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let away = number_control("away", 9);
    let cap = number_control("cap", 8);
    let replay = toggle("steps");

    let counted = min(away, cap);            // hours that earn
    let ticks = counted * 3600.0;            // one step per second of game time
    let earned = RATE * ticks;
    let back = if replay { 0.6 + ticks / TPS + 2.5 } else { 4.8 };
    let loop_len = OPEN + AWAY + back;
    let t = time % loop_len;

    // Which part of the story we are in: 0 playing, 1 closed, 2 back.
    let phase = if t < OPEN { 0 } else if t < OPEN + AWAY { 1 } else { 2 };
    let into = t - OPEN - AWAY;

    var total = START + RATE * min(t, OPEN);
    var steps = 0.0;
    var gone = 0.0;                          // hours the player has been away so far
    if phase == 1 {
        gone = away * smooth_step((t - OPEN) / AWAY);
    } else if phase == 2 {
        gone = away;
        if replay {
            steps = clamp((into - 0.6) * TPS, 0.0, ticks);
            total = START + RATE * OPEN + RATE * steps;
        } else {
            total = START + RATE * OPEN + earned * smooth_step(into / 1.2);
        }
    }
    let working = replay && phase == 2 && steps < ticks;

    let running = phase == 0 || working;
    let spin = min(t, OPEN) + steps / TPS * 3;
    let paid = if replay { RATE * steps } else { earned * smooth_step(into / 1.2) };
    mine(t, spin, running, 10 + gone, total - START);
    miner(t, running, phase == 1, phase == 2 && !working && into < 2.4);
    if phase == 2 && !replay && into < 1.6 {
        // One payout, all at once.
        for i in 26 {
            let u = clamp(into / 1.1 - i * 0.012, 0.0, 1.0);
            if u > 0 && u < 1 { shape3(GEM, 40 + 26 * cos(i * 2.4) * u, 20 + 12 * sin(i * 2.4) * u, 14 + 150 * u * (1 - u) * (0.5 + 0.5 * scenic_seed(i)), 6, 6, 7, PILE[i % 5], NEON, u * 9); }
        }
    }
    finish3();

    round_rect(4, 4, 62, 13, 4, "rgba(44,28,104,0.92)");
    label("GEMS", 8, 8.8, "#c9b8ff", 4);
    label_number(total, 0, 62, 6.8, WHITE, 7.6, 2);
    round_rect(70, 4, 38, 13, 4, if phase == 0 { "rgba(14,122,76,0.95)" } else if phase == 1 { "rgba(178,28,60,0.95)" } else { "rgba(224,120,20,0.96)" });
    label(if phase == 0 { "PLAYING" } else if phase == 1 { "CLOSED" } else if working { "REPLAYING" } else { "BACK" }, 89, 8.2, WHITE, 5, 1);
    let done = if phase < 2 { 0.0 } else if replay { steps } else { 1.0 };
    round_rect(112, 4, 44, 13, 4, "rgba(44,28,104,0.92)");
    label("STEPS", 116, 8.8, "#c9b8ff", 4);
    label_number(done, 0, 152, 7.4, if replay && phase == 2 { "#ffb52e" } else { "#5dffb0" }, 6.4, 2);

    if phase == 2 {
        // The welcome-back card.
        let slide = smooth_step(into / 0.35);
        save();
        translate(0, -14 * (1 - slide));
        opacity(slide);
        round_rect(4, 20, 62, 24, 4, "rgba(255,250,238,0.97)");
        label("WELCOME BACK", 35, 22.6, "#7a5ce0", 4.2, 1);
        label("+", 8, 29.4, "#12a066", 8);
        label_number(paid, 0, 62, 29.4, "#12a066", 8, 2);
        label(if !replay { "RATE x TIME, ONCE" } else if working { "ONE STEP PER SECOND" } else { "DONE AT LAST" }, 35, 39, "#7a6a98", 3.4, 1);
        opacity(1);
        restore();
    }

    // The gap, to scale: the whole bar is 72 hours. Green pays, grey is lost to the cap.
    round_rect(4, 81, 152, 16, 4, "rgba(44,28,104,0.92)");
    label("TIME AWAY", 8, 83.4, "#c9b8ff", 3.6);
    label_number(gone, 1, 146, 83, WHITE, 4.4, 2);
    label("H", 148, 83.4, "#c9b8ff", 3.6);
    let pw = 144.0 / 72.0;
    round_rect(8, 89.6, 144, 4.6, 1.6, "#5a48a0");
    if gone > cap { round_rect(8, 89.6, gone * pw, 4.6, 1.6, "#a59cc4"); }
    if gone > 0 { round_rect(8, 89.6, max(2.0, min(gone, cap) * pw), 4.6, 1.6, "#2fe08a"); }
    let mark = 8 + cap * pw;
    rect(mark - 0.6, 88, 1.2, 7.6, "#ffd23c");
    label("CAP", clamp(mark + 2, 40.0, 118.0), 83.4, "#ffd23c", 3.6);
}
