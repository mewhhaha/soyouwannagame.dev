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

// A gem lying in the basket. The index decides where, so the pile is the same every frame.
fn gem(i: i64, x: f64, y: f64, size: f64) {
    let c = PILE[i % 5];
    quad(x, y - size, x + size, y, x, y + size, x - size, y, c);
    quad(x, y - size, x + size * 0.4, y - size * 0.3, x, y, x - size * 0.4, y - size * 0.3, WHITE);
}

fn pile(count: i64) {
    ell(52, 62, 26, 5, "#0d0b1f");
    rect(26, 46, 52, 16, "#3a2d6e");
    rect(28, 48, 48, 14, "#241b50");
    let n = min(count, 70);
    for i in n {
        let col = i % 14;
        let row = i / 14;
        let jitter = ((i * 53) % 7) * 0.35;
        gem(i, 31 + col * 3.1 + jitter, 60 - row * 2.6, 1.9);
    }
}

fn machine(spin: f64, running: bool) {
    rect(36, 14, 32, 24, "#2e2965");
    rect(38, 16, 28, 20, "#1d1946");
    save();
    translate(52, 26);
    rotate(spin);
    for k in 8 {
        save();
        rotate(k * PI / 4);
        rect(-1.6, -11.5, 3.2, 5, if running { SUN } else { "#6d7299" });
        restore();
    }
    ell(0, 0, 8, 8, if running { SUN } else { "#6d7299" });
    ell(0, 0, 5, 5, "#1d1946");
    rect(-0.8, -6.5, 1.6, 6.5, if running { SUN } else { "#6d7299" });
    restore();
    rect(48, 38, 8, 8, "#2e2965");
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

    // The room.
    draw_image("bg/storybook.webp");
    rect(0, 0, W, H, "rgba(6,9,26,0.74)");
    rect(4, 8, 92, 62, if phase == 1 { "#07060f" } else { "#171436" });
    machine(if phase == 0 || working { t * 3.0 } else { 0.0 }, phase == 0 || working);
    pile((6 + (total - START) / 2500.0) as i64);
    if phase == 0 {
        // A gem pops out of the machine now and then.
        let k = (t * 5.0) % 1.0;
        gem((t * 5.0) as i64, 52 + 10 * k, 40 + 20 * k * k, 1.8);
    }
    if phase == 1 {
        // Closed: the moon crosses, the clock runs, nothing is simulated.
        opacity(0.82);
        rect(4, 8, 92, 62, "#05040c");
        opacity(1);
        ell(78, 20, 6, 6, "#e8e6ff");
        ell(81, 18, 5, 5, "#05040c");
        for i in 9 {
            rect(10 + ((i * 47) % 80), 12 + ((i * 29) % 30), 1, 1, "#8d93b8");
        }
        label("game closed", 50, 34, WHITE, 6.0, 1.0);
        label("nothing runs", 50, 43, "#8d93b8", 4.5, 1.0);
    }
    if phase == 2 {
        // The welcome-back card.
        let slide = smooth_step(into / 0.4);
        opacity(slide);
        rect(10, 15, 80, 53, "#1d1946");
        box(10, 15, 80, 53, "#7a5cff");
        label("welcome back", 50, 18, SUN, 6.0, 1.0);
        label("away", 16, 27, "#8d93b8", 4.5);
        label_number(away, 1, 84, 27, WHITE, 4.5, 2.0);
        label("h", 86, 27, "#8d93b8", 4.5);
        label("counted", 16, 34, "#8d93b8", 4.5);
        label_number(counted, 1, 84, 34, if away > cap { RED } else { WHITE }, 4.5, 2.0);
        label("h", 86, 34, "#8d93b8", 4.5);
        let paid = if replay { RATE * steps } else { earned * smooth_step(into / 1.2) };
        label("+", 16, 47, MOSS, 9.0);
        label_number(paid, 0, 84, 47, MOSS, 9.0, 2.0);
        if !replay {
            label("rate x time, once", 50, 59, "#8d93b8", 4.0, 1.0);
        } else if working {
            label("catching up", 50, 59, SUN, 4.0, 1.0);
        } else {
            label("done, finally", 50, 59, "#8d93b8", 4.0, 1.0);
        }
        opacity(1);
    }

    // State tag.
    ell(8, 13, 1.6, 1.6, if phase == 0 { MOSS } else if phase == 1 { RED } else { SUN });
    label(if phase == 0 { "playing" } else if phase == 1 { "closed" } else { "returned" }, 12, 10.5, "#8d93b8", 4.0);

    // Right column: the total and the cost.
    label("gems", 100, 8, "#8d93b8", 4.5);
    label_number(total, 0, 156, 14, WHITE, 8.0, 2.0);
    label("steps run", 100, 32, "#8d93b8", 4.5);
    var done = 0.0;
    if phase == 2 { done = if replay { steps } else { 1.0 }; }
    label_number(done, 0, 156, 38, if replay && phase == 2 { SUN } else { MOSS }, 8.0, 2.0);
    if replay {
        label("one per second away", 156, 49, "#8d93b8", 4.0, 2.0);
        // Catch-up progress.
        rect(100, 58, 56, 4, "#241f52");
        if phase == 2 { rect(100, 58, 56 * steps / ticks, 4, SUN); }
        if working {
            for k in 6 {
                let a = t * 8 + k * PI / 3;
                opacity(0.2 + 0.8 * (k / 5.0));
                ell(128 + 4 * cos(a), 68 + 4 * sin(a), 0.9, 0.9, SUN);
            }
            opacity(1);
        }
    } else {
        label("one multiplication", 156, 49, "#8d93b8", 4.0, 2.0);
    }

    // The gap, to scale: the whole bar is 72 hours. Teal pays, grey is lost to the cap.
    rect(4, 78, 152, 6, "#241f52");
    let pw = 152.0 / 72.0;
    rect(4, 78, min(gone, cap) * pw, 6, "#3ed598");
    if gone > cap { rect(4 + cap * pw, 78, (gone - cap) * pw, 6, "#4a4768"); }
    rect(4 + cap * pw - 0.5, 75, 1, 12, SUN);
    label("cap", 4 + cap * pw, 71, SUN, 4.0, 1.0);
    label("time away", 4, 90, "#8d93b8", 4.0);
    label_number(gone, 1, 150, 90, WHITE, 4.0, 2.0);
    label("h", 152, 90, "#8d93b8", 4.0);
}
