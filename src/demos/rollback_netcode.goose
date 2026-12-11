namespace rollback_netcode_lesson;
import stage;
import std;
import math;

// Two fighters, you on the left. Your buttons are known at once. Your opponent's buttons
// arrive `delay` frames late. The game is a pure function of both players' buttons, frame by frame.

let LOOP = 240;       // frames before the match starts over (60 per second)
let SPEED = 1.0;
let REACH = 34.0;
let FLOOR = 69.0;

struct Keys { dir: i64 = 0, punch: bool = false }

// States: 0 free, 1 punch start-up, 2 punch active, 3 punch recovery, 4 knocked back.
struct Fighter { x: f64 = 0, state: i64 = 0, t: i64 = 0, landed: bool = false, hp: i64 = 5 }
struct Game { a: Fighter = Fighter { x: 40.0 }, b: Fighter = Fighter { x: 120.0 } }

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
        f.x = f.x + (keys.dir as f64) * SPEED;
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
        other.x = other.x + away * 4.0;
    }
}

// One frame of the game. Nothing here looks at the clock or at randomness, so the same
// buttons from the same start always play out the same way. Rollback depends on that.
fn step(g: Game&, left: Keys, right: Keys) {
    act(g.a, left);
    act(g.b, right);
    if g.a.x > g.b.x - 14.0 {
        let mid = (g.a.x + g.b.x) / 2.0;
        g.a.x = mid - 7.0;
        g.b.x = mid + 7.0;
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

// ---- Sleek Sunset Dojo Combat Arena ----

fn draw_dojo() {
    // Sunset Japanese dojo backdrop with glowing golden clouds & pagoda silhouettes.
    grad_rect(0.0, 0.0, 160.0, 77.0, "#1d142e", "#3d2236");
    draw_image("bg/sf2-dojo.webp", 0.0, -2.0, 160.0, 72.0);
    // Dark top vignette so the arcade fighting-game HUD reads razor sharp.
    grad_rect(0.0, 0.0, 160.0, 24.0, "rgba(8,10,20,0.78)", "rgba(8,10,20,0.0)");
    // Warm sunset horizon glow bathing the dojo floor.
    additive(true);
    radial_glow(80.0, 54.0, 56.0, "rgba(255,196,112,0.18)", "rgba(255,140,60,0.0)");
    additive(false);

    // Traditional wooden dojo rail & silhouette balustrade behind the arena deck.
    rect(0.0, 57.5, 160.0, 2.2, "#1c131d");
    line_w(0.0, 57.7, 160.0, 57.7, "#825548", 0.65);
    for i in 7 {
        let px = 12.0 + (i as f64) * 22.5;
        rect(px - 1.5, 55.2, 3.0, 8.0, "#160f18");
        rect(px - 1.0, 55.6, 1.0, 6.8, "#472f34");
    }

    // Polished lacquered timber dojo combat floor (`y = 62..77`).
    grad_rect(0.0, 62.0, 160.0, 15.0, "#3b2626", "#1d131a");
    line_w(0.0, 62.2, 160.0, 62.2, "#b57c58", 0.9);
    // Warm specular sunset reflection band across the polished wood planks.
    grad_rect(22.0, 63.0, 116.0, 11.0, "rgba(255,186,112,0.13)", "rgba(255,140,80,0.0)");
    // Perspective dojo floorboard joints radiating slightly outward.
    for i in 11 {
        let top_x = 10.0 + (i as f64) * 14.0;
        let bot_x = 80.0 + (top_x - 80.0) * 1.24;
        line_w(top_x, 62.4, bot_x, 77.0, "rgba(18,10,14,0.52)", 0.6);
    }
    line_w(0.0, 68.5, 160.0, 68.5, "rgba(18,10,14,0.34)", 0.5);
    // Subtle painted dojo center-ring duel mark.
    ell(80.0, FLOOR + 0.5, 22.0, 2.8, "rgba(255,212,150,0.06)");
    ring_w(80.0, FLOOR + 0.5, 2.0, "rgba(255,212,150,0.16)", 0.6);
}

// The prediction, corrected pose and confirmed history share one animation clock.
fn draw_fighter(f: Fighter, face: f64, ghost_alpha: f64, palette: const u8[:]) {
    let ghost = ghost_alpha < 1;
    let pose = match f.state { 1 => BRACE, 2 => REACH, 3 => BRACE, 4 => LAND, _ => STAND };
    let flash = !ghost && f.state == 4 && f.t < 3;
    let outfit = if face > 0 { "boxer" } else { "challenger" };
    let advance = if f.state == 2 { 5.0 } else { 0.0 };
    if !ghost { ell(f.x, FLOOR, 11, 2, "rgba(10,4,16,0.65)"); }
    opacity(ghost_alpha);
    actor(f.x + face * advance, FLOOR, pose, 3.2, if flash { "white" } else { palette }, outfit, face < 0);
    opacity(1);
    if !ghost && f.state == 4 && f.t < 8 {
        let u = (f.t as f64) / 8.0;
        let sx = f.x + face * 7.5;
        let sy = FLOOR - 26.0;
        additive(true);
        opacity(1.0 - u);
        radial_glow(sx, sy, 6.0 + u * 13.0, "rgba(255,236,150,0.92)", "rgba(255,90,48,0.0)");
        ring_w(sx, sy, 3.2 + u * 13.5, WHITE, 1.5 * (1.0 - u) + 0.4);
        ring_w(sx, sy, 2.0 + u * 9.0, SUN, 1.1);
        // Radiating golden-white anime hit-spark needles!
        for k in 8 {
            let a = (k as f64) * 0.7854 + 0.25;
            let r0 = 2.0 + u * 5.0;
            let r1 = (if k % 2 == 0 { 11.5 } else { 7.5 }) * (0.4 + 0.85 * u);
            line_w(
                sx + cos(a) * r0, sy + sin(a) * r0,
                sx + cos(a) * r1, sy + sin(a) * r1,
                if k % 2 == 0 { WHITE } else { SUN },
                if k % 2 == 0 { 1.3 } else { 0.9 }
            );
        }
        additive(false);
        opacity(1.0);
    }
}

// ---- Top Fighting-Game HUD & Polished Frame-by-Frame Rollback Timeline ----

fn draw_top_hud(shown: Game, pressed: bool, ping: f64, delay: i64, redo: f64, rollback: bool) {
    // Left Arcade Input Button Lamp ("the lamp lights when you press a button").
    round_rect(4.5, 4.0, 15.0, 15.2, 2.4, "rgba(9,12,24,0.88)");
    box(4.5, 4.0, 15.0, 15.2, if pressed { "#ffd447" } else { "#3b4766" });
    if pressed {
        additive(true);
        radial_glow(12.0, 10.2, 9.5, "rgba(255,216,74,0.85)", "rgba(255,140,20,0.0)");
        additive(false);
    }
    ell(12.0, 10.2, 4.6, 4.6, "#090b14");
    ell(12.0, 10.2, 3.8, 3.8, if pressed { "#ffbe2e" } else { "#2c344f" });
    ell(11.4, 9.4, 1.8, 1.4, if pressed { "#fffce0" } else { "#4d597a" });
    label("BTN", 12.0, 15.4, if pressed { "#ffe680" } else { "#7e8cb0" }, 2.9, 1.0);

    // P1 Emerald-Green Fighting Health Gauge (5 crisp segments).
    round_rect(22.0, 4.2, 44.0, 12.5, 2.0, "rgba(9,12,24,0.86)");
    label("P1 YOU", 24.0, 5.4, MINT, 3.1);
    for i in 5 {
        let sx = 24.0 + (i as f64) * 8.1;
        let full = i < shown.a.hp;
        round_rect(sx, 9.6, 6.8, 5.2, 0.9, "#111729");
        if full {
            grad_rect(sx + 0.3, 9.9, 6.2, 4.6, "#78f5c8", "#18a875");
            rect(sx + 0.4, 10.0, 6.0, 1.2, "rgba(255,255,255,0.45)");
        } else {
            box(sx, 9.6, 6.8, 5.2, "#293352");
        }
    }

    // P2 Rose-Pink Fighting Health Gauge (mirrored 5 segments).
    round_rect(94.0, 4.2, 44.0, 12.5, 2.0, "rgba(9,12,24,0.86)");
    label("P2 NET", 136.0, 5.4, PINK, 3.1, 2.0);
    for i in 5 {
        let sx = 129.2 - (i as f64) * 8.1;
        let full = i < shown.b.hp;
        round_rect(sx, 9.6, 6.8, 5.2, 0.9, "#111729");
        if full {
            grad_rect(sx + 0.3, 9.9, 6.2, 4.6, "#ff8fb3", "#cf295f");
            rect(sx + 0.4, 10.0, 6.0, 1.2, "rgba(255,255,255,0.42)");
        } else {
            box(sx, 9.6, 6.8, 5.2, "#293352");
        }
    }

    // Center Ping / Delay Pill (flashes crimson "<< ROLLBACK" when a misprediction snaps!).
    if redo > 0.0 {
        let a = clamp(redo, 0.35, 1.0);
        round_rect(68.2, 4.2, 23.6, 12.5, 2.0, "rgba(68,12,24,0.92)");
        box(68.2, 4.2, 23.6, 12.5, "#ff5468");
        opacity(a);
        tri(71.5, 8.8, 75.5, 6.4, 75.5, 11.2, "#ff6b7a");
        tri(76.2, 8.8, 80.2, 6.4, 80.2, 11.2, "#ff6b7a");
        label("REDO", 85.2, 6.8, "#ffd4d9", 3.2, 1.0);
        label("ROLLBACK", 80.0, 12.2, "#ff7888", 2.9, 1.0);
        opacity(1.0);
    } else {
        round_rect(68.2, 4.2, 23.6, 12.5, 2.0, "rgba(9,12,24,0.86)");
        box(68.2, 4.2, 23.6, 12.5, "#323d5c");
        label_number(round(ping), 0, 77.5, 5.6, WHITE, 3.8, 2.0);
        label("ms", 78.2, 6.2, "#8e9cc0", 3.0);
        label(if rollback { "ROLLBACK" } else { "DELAY" }, 80.0, 11.8, if rollback { GOLD } else { "#7e8cb0" }, 2.9, 1.0);
    }
}

fn draw_timeline(n: i64, delay: i64, rollback: bool, redo: f64) {
    // Sleek frame-by-frame rollback telemetry console below the arena (`y = 77..100`).
    grad_rect(0.0, 77.0, 160.0, 23.0, "#0b0e1b", "#070912");
    line_w(0.0, 77.2, 160.0, 77.2, "#354263", 0.75);

    // Compact legend row along the top of the console.
    ell(9.5, 80.7, 1.15, 1.15, SKY);
    label("CERTAIN", 12.2, 79.1, "#9cc8ff", 3.1);

    if rollback {
        ell(48.5, 80.7, 1.15, 1.15, if redo > 0.0 { RED } else { GOLD });
        label(if redo > 0.0 { "REPLAYING!" } else { "GUESSED" }, 51.2, 79.1, if redo > 0.0 { "#ff7b8a" } else { GOLD }, 3.1);
    } else {
        ell(48.5, 80.7, 1.15, 1.15, "#4c5678");
        label("INPUT DELAY", 51.2, 79.1, "#8591b5", 3.1);
    }

    label("NOW", 146.5, 79.1, WHITE, 3.1, 1.0);

    // 18 frame slots: blue = certain, gold = guessed, red = rolled back & replayed, dim = delayed.
    let base_x = 8.0;
    let pitch = 7.9;
    let bar_y = 85.2;
    let bar_h = 10.6;
    var split_x = -1.0;

    for a in 18 {
        let frame = n - 17 + a;
        let x = base_x + (a as f64) * pitch;
        let is_now = a == 17;

        if frame == n - delay {
            split_x = x + 6.8;
        }

        if frame <= n - delay {
            // Certain frame (both players' inputs arrived): electric sky blue.
            round_rect(x, bar_y, 6.2, bar_h, 1.0, "#14274a");
            grad_rect(x + 0.3, bar_y + 0.3, 5.6, bar_h - 0.6, "#6bb4ff", "#2566cc");
            rect(x + 0.5, bar_y + 0.5, 5.2, 1.5, "rgba(255,255,255,0.45)");
        } else if rollback {
            // Predicted / guessed frame: warm gold, flashing vivid crimson during rollback!
            if redo > 0.0 {
                round_rect(x, bar_y, 6.2, bar_h, 1.0, "#3b0c18");
                grad_rect(x + 0.3, bar_y + 0.3, 5.6, bar_h - 0.6, "#ff7888", "#c91c3b");
                rect(x + 0.5, bar_y + 0.5, 5.2, 1.5, "rgba(255,255,255,0.45)");
            } else {
                round_rect(x, bar_y, 6.2, bar_h, 1.0, "#38260c");
                grad_rect(x + 0.3, bar_y + 0.3, 5.6, bar_h - 0.6, "#ffe484", "#cf8c1d");
                rect(x + 0.5, bar_y + 0.5, 5.2, 1.5, "rgba(255,255,255,0.45)");
            }
        } else {
            // Delay-based netcode: stalled frames waiting for remote buttons.
            round_rect(x, bar_y + 1.8, 6.2, bar_h - 3.6, 0.9, "#1c2238");
            box(x, bar_y + 1.8, 6.2, bar_h - 3.6, "#374166");
        }

        // Crisp glowing playhead frame around NOW (the rightmost live frame).
        if is_now {
            box(x - 1.1, bar_y - 1.3, 8.4, bar_h + 2.6, WHITE);
            tri(x + 1.4, bar_y - 3.0, x + 4.8, bar_y - 3.0, x + 3.1, bar_y - 1.2, WHITE);
        }
    }

    // Rewind arrow sweeping from NOW back to the last certain frame when rollback fires!
    if rollback && redo > 0.0 && delay > 0 && split_x > 0.0 {
        let now_x = base_x + 17.0 * pitch + 3.1;
        let rx = max(base_x, split_x);
        additive(true);
        opacity(clamp(redo, 0.25, 1.0));
        line_w(now_x, bar_y + bar_h + 1.9, rx, bar_y + bar_h + 1.9, "#ff5c72", 1.1);
        tri(rx - 1.6, bar_y + bar_h + 1.9, rx + 1.4, bar_y + bar_h + 0.6, rx + 1.4, bar_y + bar_h + 3.2, "#ff7888");
        additive(false);
        opacity(1.0);
    }
}

export "rollback-netcode" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let ping = number_control("ping", 160.0);
    let rollback = toggle("rollback");
    let delay = floor(ping * 0.03 + 0.5) as i64;       // frames a message takes to arrive
    let n = floor((time % ((LOOP as f64) / 60.0)) * 60.0) as i64;

    // Detect if a late remote input just contradicted our recent guess.
    var redo = 0.0;
    var bad_frame = -1;
    if rollback && delay > 0 {
        for k in 6 {
            if changed(n - delay - k) {
                let s = 1.0 - (k as f64) / 6.0;
                if s > redo {
                    redo = s;
                    bad_frame = n - delay - k;
                }
            }
        }
    }

    // If a rollback just occurred, reconstruct where the stale wrong prediction placed P2!
    var has_wrong = false;
    var wrong = Game {};
    if rollback && delay > 0 && bad_frame >= 1 {
        wrong = certain(bad_frame - 1);
        let stale = Keys { them(bad_frame - 1).dir, false };
        for m in bad_frame..n + 1 {
            step(wrong, you(m), stale);
        }
        has_wrong = abs(wrong.b.x - 0.0) > 0.1;
    }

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

    draw_dojo();

    // Crisp translucent rollback ghost silhouettes!
    // 1. Subtle cyan-blue last-confirmed ghost when predicted position leads confirmed state.
    if rollback && delay > 0 {
        if abs(known.a.x - shown.a.x) > 1.5 || known.a.state != shown.a.state {
            draw_fighter(known.a, 1.0, 0.22, "sky");
        }
        if abs(known.b.x - shown.b.x) > 1.5 || known.b.state != shown.b.state {
            draw_fighter(known.b, -1.0, 0.22, "sky");
        }
    }
    // 2. Crimson-gold misprediction ghost snapping into the true P2 timeline on rollback!
    if has_wrong && redo > 0.0 && (abs(wrong.b.x - shown.b.x) > 0.8 || wrong.b.state != shown.b.state) {
        draw_fighter(wrong.b, -1.0, 0.45 * redo, "rose");
        // Horizontal snap-correction lines bridging the mispredicted ghost to the real P2!
        additive(true);
        opacity(0.65 * redo);
        line_w(wrong.b.x, FLOOR - 20.0, shown.b.x, FLOOR - 20.0, "#ff6b7a", 1.0, 2.2, 1.8);
        line_w(wrong.b.x, FLOOR - 12.0, shown.b.x, FLOOR - 12.0, "#ffd46b", 0.85, 2.0, 1.8);
        additive(false);
        opacity(1.0);
    }

    // Active fighting-game silhouettes: P1 emerald-green vs P2 rose-pink!
    draw_fighter(shown.a, 1.0, 1.0, "base");
    draw_fighter(shown.b, -1.0, 1.0, "base");

    // Your button lamp triggers whenever you pressed punch in the last 4 frames.
    var pressed = false;
    for k in 4 { if you(n - k).punch { pressed = true; } }

    draw_top_hud(shown, pressed, ping, delay, redo, rollback);
    draw_timeline(n, delay, rollback, redo);
}
