namespace rollback_netcode_lesson;
import stage;
import std;
import math;

// Two fighters, you on the left. Your buttons are known at once. Your opponent's buttons
// arrive `delay` frames late. The game is a pure function of both players' buttons, frame by frame.

let LOOP = 240;       // frames before the match starts over (60 per second)
let SPEED = 1.0;
let REACH = 34.0;
let FLOOR = 72.0;

struct Keys { dir: i64 = 0, punch: bool = false }

// States: 0 free, 1 punch start-up, 2 punch active, 3 punch recovery, 4 knocked back.
struct Fighter { x: f64 = 0, state: i64 = 0, t: i64 = 0, landed: bool = false, hp: i64 = 5 }
struct Game { a: Fighter = Fighter { x: 40 }, b: Fighter = Fighter { x: 120 } }

// The scripted buttons of the two players, as a function of the frame number.
fn you(n: i64) -> Keys {
    if n < 0 { return Keys {}; }
    let m = n % 120;
    let dir = if m < 22 { 1 } else if m >= 60 && m < 82 { -1 } else { 0 };
    return Keys { dir, m == 24 };
}
fn them(n: i64) -> Keys {
    if n < 0 { return Keys {}; }
    let m = n % 120;
    let dir = if m < 30 { -1 } else if m >= 70 && m < 100 { 1 } else { 0 };
    return Keys { dir, m == 50 };
}

fn act(f: Fighter&, keys: Keys) {
    if f.state == 0 {
        f.x = f.x + keys.dir * SPEED;
        if keys.punch { f.state = 1; f.t = 0; f.landed = false; }
        return;
    }
    f.t = f.t + 1;
    let length = if f.state == 1 { 5 } else if f.state == 2 { 4 } else if f.state == 3 { 10 } else { 16 };
    if f.t >= length {
        f.state = if f.state == 1 { 2 } else if f.state == 2 { 3 } else { 0 };
        f.t = 0;
    }
}

fn strike(f: Fighter&, other: Fighter&, away: f64) {
    if f.state == 2 && !f.landed && abs(f.x - other.x) < REACH && other.state != 4 {
        f.landed = true;
        other.state = 4;
        other.t = 0;
        other.hp = other.hp - 1;
        other.x = other.x + away * 4;
    }
}

// One frame of the game. Nothing here looks at the clock or at randomness, so the same
// buttons from the same start always play out the same way. Rollback depends on that.
fn step(g: Game&, left: Keys, right: Keys) {
    act(g.a, left);
    act(g.b, right);
    if g.a.x > g.b.x - 14 {
        let mid = (g.a.x + g.b.x) / 2;
        g.a.x = mid - 7;
        g.b.x = mid + 7;
    }
    g.a.x = clamp(g.a.x, 14.0, 146.0);
    g.b.x = clamp(g.b.x, 14.0, 146.0);
    strike(g.a, g.b, 1.0);
    strike(g.b, g.a, -1.0);
}

// The game as it is certain to be: every button from both players is known up to `frame`.
var sure = Game {};
var sure_frame = -1;

fn certain(frame: i64) -> Game {
    if frame < sure_frame || frame < 0 {
        sure = Game {};
        sure_frame = -1;
    }
    while sure_frame < frame {
        sure_frame = sure_frame + 1;
        step(sure, you(sure_frame), them(sure_frame));
    }
    return sure;
}

// Their buttons changed this frame, so a guess that they kept doing the same thing was wrong.
fn changed(frame: i64) -> bool {
    return frame >= 1 && (them(frame).dir != them(frame - 1).dir || them(frame).punch);
}

fn draw_fighter(f: Fighter, face: f64, body: const u8[:]) {
    var lean = 0.0;
    var coat = body;
    if f.state == 4 {
        lean = -face * 3;
        if f.t < 3 { coat = WHITE; }
    }
    ell(f.x, FLOOR + 1, 9, 2, "#07080f");
    rect(f.x - 5, FLOOR - 21, 10, 21, INK);
    rect(f.x - 4, FLOOR - 20, 8, 19, coat);
    rect(f.x - 4, FLOOR - 4, 8, 4, "#2a3050");
    ell(f.x + lean, FLOOR - 28, 6.4, 6.4, INK);
    ell(f.x + lean, FLOOR - 28, 5.6, 5.6, coat);
    rect(f.x + lean + face * 2 - 1, FLOOR - 30, 2, 3, INK);
    // The punching arm: it grows through start-up, holds while active, and pulls back.
    var reach = 0.0;
    if f.state == 1 { reach = 20.0 * f.t / 5; }
    if f.state == 2 { reach = 20.0; }
    if f.state == 3 { reach = 20.0 * (1 - f.t / 10.0); }
    if reach > 0 {
        let from = f.x + face * 3;
        let to = from + face * reach;
        rect(min(from, to), FLOOR - 17, abs(to - from), 4, INK);
        rect(min(from, to), FLOOR - 16, abs(to - from), 2, coat);
        rect(to - 3 + face * 2, FLOOR - 19, 6, 8, if f.state == 2 { SUN } else { coat });
    }
    if f.state == 4 && f.t < 6 {
        let r = 3 + 2.2 * f.t;
        opacity(1 - f.t / 6.0);
        ring(f.x + face * 7, FLOOR - 16, r, WHITE);
        ring(f.x + face * 7, FLOOR - 16, r * 0.5, SUN);
        opacity(1);
    }
}

export "rollback-netcode" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let ping = number_control("ping", 160);
    let rollback = toggle("rollback");
    let delay = floor(ping * 0.03 + 0.5) as i64;       // frames a message takes to arrive
    let n = floor((time % (LOOP / 60.0)) * 60.0) as i64;

    // Both players' buttons for frames up to n - delay have arrived.
    let known = certain(n - delay);
    var shown = known;
    if rollback {
        // Guess that the other player keeps doing what they were doing, with no new button,
        // and play your own buttons forward to now. When the real buttons arrive and the guess
        // was wrong, this whole line is simply played again from the certain frame.
        let guess = Keys { them(n - delay).dir, false };
        for m in n - delay + 1..n + 1 {
            step(shown, you(m), guess);
        }
    }

    rect(0, 0, 160, 100, "#101322");
    rect(6, 6, 148, 72, "#161a2e");
    box(6, 6, 148, 72, "#2a3050");
    rect(7, FLOOR, 146, 5, "#232844");

    draw_fighter(shown.a, 1.0, MINT);
    draw_fighter(shown.b, -1.0, PINK);

    // Your button lamp, and how many hits each side has left.
    var pressed = false;
    for k in 4 { if you(n - k).punch { pressed = true; } }
    ell(16, 16, 5, 5, INK);
    ell(16, 16, 4, 4, if pressed { SUN } else { "#3a3f5e" });
    for i in 5 {
        rect(28 + 7 * i, 13, 5, 6, if i < shown.a.hp { MINT } else { "#2a3050" });
        rect(150 - 7 * (i + 1) - 5, 13, 5, 6, if i < shown.b.hp { PINK } else { "#2a3050" });
    }

    // The last frames: certain ones in blue, guessed ones in gold. A late button that
    // contradicts the guess turns the guessed frames red, because they are played again.
    var redo = 0.0;
    if rollback {
        for k in 6 {
            if changed(n - delay - k) { redo = max(redo, 1 - k / 6.0); }
        }
    }
    for a in 18 {
        let frame = n - 17 + a;
        let x = 12 + 7.5 * a;
        if frame <= n - delay {
            rect(x, 84, 6, 10, SKY);
        } else if rollback {
            rect(x, 84, 6, 10, if redo > 0 { RED } else { GOLD });
        } else {
            rect(x, 86, 6, 6, "#2a3050");
        }
    }
    rect(12 + 7.5 * 17 - 1, 82, 8, 14, WHITE);
    if redo > 0 {
        opacity(redo);
        quad(70, 12, 76, 8, 76, 16, 76, 16, RED);
        quad(78, 12, 84, 8, 84, 16, 84, 16, RED);
        opacity(1);
    }
}
