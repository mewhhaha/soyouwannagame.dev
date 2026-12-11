namespace beat_window_lesson;
import stage;
import kit;
import std;
import math;

// Moving on the beat. The song is a clock that only counts up: beat number b happens at
// START + b * BEAT seconds. A press is stamped with the clock's time, compared with the nearest
// beat, and counts if it lands within `window` seconds either side. Nothing here asks which
// frame the press arrived on.

let BEAT = 0.5;        // 120 beats per minute
let START = 0.5;       // when beat 0 sounds
let LOOP = 8.9;
let HX = 40.0;         // where beats arrive on the strip
let SPEED = 60.0;      // strip units per second
let FPS = 8.0;         // the slow frame rate used when judging by frame

struct Mark { t: f64 = -99, stamp: f64 = -99, good: bool = false }

struct World {
    tile: i64 = 0, from: i64 = 0,
    hop_t: f64 = -9, stumble_t: f64 = -9,
    last_hit: i64 = -1,    // newest beat that was hit
    checked: i64 = -1,     // newest beat whose window has closed
    combo: i64 = 0,
    err: f64 = 0, shown: f64 = -9, shown_good: bool = false,
    marks: Mark[6] = [Mark {}; 6], head: i64 = 0,
}
var w = World {};

fn beat_time(b: i64) -> f64 { START + b * BEAT }

// The autopilot is a little early or late on every beat, and skips one.
let OFFSET = [0.0, 0.03, -0.04, 0.06, -0.02, 0.15, 0.01, -0.05, 0.04, -0.17, 0.02, 0.07, -0.03, 0.0, 0.12, -0.01];

fn replay() -> Input {
    let t = sim_time();
    for k in 16 {
        let tp = beat_time(k) + OFFSET[k];
        if k != 8 && t >= tp && t < tp + 0.04 { return Input { jump: true }; }
    }
    return Input {};
}

fn step(ctrl: Pad, window: f64, by_clock: bool) {
    let t = sim_time();
    if ctrl.jump_pressed || ctrl.action_pressed {
        // Judged by the music clock: the time of the press itself.
        // Judged by frame: the time of the next frame, which is when the game gets to look.
        let stamp = if by_clock { t } else { ceil(t * FPS) / FPS };
        let b = floor((stamp - START) / BEAT + 0.5) as i64;
        let err = stamp - beat_time(b);
        let good = b >= 0 && b > w.last_hit && abs(err) <= window;
        w.marks[w.head] = Mark { t, stamp, good };
        w.head = (w.head + 1) % 6;
        w.err = err;
        w.shown = t;
        w.shown_good = good;
        if good {
            w.from = w.tile;
            w.tile += 1;
            w.hop_t = t;
            w.last_hit = b;
            w.combo += 1;
        } else {
            w.stumble_t = t;
            w.combo = 0;
        }
    }
    // A beat nobody hit breaks the streak once its window has closed.
    while beat_time(w.checked + 1) + window < t {
        w.checked += 1;
        if w.checked > w.last_hit { w.combo = 0; }
    }
}

fn pulse(t: f64) -> f64 {
    let since = (t - START) % BEAT;
    if t < START { return 0.0; }
    return exp(-since * 9.0);
}

// Flickering NecroDancer dungeon wall torch.
fn draw_torch(x: f64, y: f64, t: f64, p: f64) {
    let flick = sin(t * 23.0 + x) * 0.55;
    additive(true);
    radial_glow(x, y - 2.5, 16.0 + 3.5 * p, "#ff913044", "#ff913000");
    additive(false);
    // Iron bracket & wooden handle.
    rect(x - 0.8, y, 1.6, 4.8, "#5e3f2b");
    rect(x - 1.3, y - 0.4, 2.6, 1.2, "#4a4e69");
    // Animated multi-layered flame.
    tri(x - 1.7, y - 0.4, x + 1.7, y - 0.4, x + flick, y - 5.2 - p * 1.4, "#ff5e2b");
    tri(x - 1.0, y - 0.4, x + 1.0, y - 0.4, x + flick * 0.6, y - 3.6 - p * 0.9, "#ffd94a");
    ell(x, y - 1.2, 0.7, 0.9, "#fff9d6");
}

// Charming bouncing NecroDancer dungeon skeleton hopping on-beat in the background!
fn draw_skeleton(x: f64, y: f64, p: f64, arm_up: bool) {
    let hop = p * 2.6;
    let sy = y - hop;
    // Shadow.
    opacity(0.45);
    ell(x, y + 0.5, 3.2 - hop * 0.25, 0.9, "#070512");
    opacity(1);
    // Bony legs.
    line_w(x - 1.1, sy - 3.0, x - 1.3, sy, "#d9e0f2", 0.9);
    line_w(x + 1.1, sy - 3.0, x + 1.3, sy, "#d9e0f2", 0.9);
    // Ribcage spine & ribs.
    line_w(x, sy - 7.0, x, sy - 2.8, "#eef2ff", 1.1);
    line_w(x - 1.8, sy - 6.0, x + 1.8, sy - 6.0, "#eef2ff", 0.75);
    line_w(x - 1.6, sy - 4.7, x + 1.6, sy - 4.7, "#cfd7eb", 0.75);
    // Bony waving arms alternating on each beat!
    let a_l = if arm_up { sy - 8.6 } else { sy - 4.6 };
    let a_r = if arm_up { sy - 4.6 } else { sy - 8.6 };
    line_w(x - 1.8, sy - 6.2, x - 3.4, a_l, "#e2e8f7", 0.85);
    line_w(x + 1.8, sy - 6.2, x + 3.4, a_r, "#e2e8f7", 0.85);
    // Expressive pixel-clean skull.
    round_rect(x - 2.4, sy - 11.4, 4.8, 4.1, 1.3, "#f3f6ff");
    rect(x - 1.5, sy - 7.8, 3.0, 1.1, "#d9e0f2");
    ell(x - 0.9, sy - 9.4, 0.65, 0.75, "#151029");
    ell(x + 0.9, sy - 9.4, 0.65, 0.75, "#151029");
    // Tiny glowing cyan necromancy eye sparks.
    ell(x - 0.9, sy - 9.4, 0.3, 0.3, "#4df4ff");
    ell(x + 0.9, sy - 9.4, 0.3, 0.3, "#4df4ff");
}

// Charming Cadence-inspired armored dungeon hero hopping on the disco floor!
fn draw_hero(x: f64, y: f64, jump: f64, p: f64, stumbled: bool, combo: i64) {
    let squash = 1.0 + 0.14 * p;
    let hy = y - jump;

    // Ground contact shadow on the disco tile.
    opacity(0.5);
    ell(x, y + 0.6, 5.0 - jump * 0.18, 1.4, "#060410");
    opacity(1);

    // Golden multiplier aura behind hero when keeping a groove streak!
    if combo >= 2 && !stumbled {
        additive(true);
        radial_glow(x, hy - 6.0, 10.5 + 2.0 * p, "#ffd44744", "#ffd44700");
        additive(false);
    }

    save();
    translate(x, hy);
    scale(1.0 / squash, squash);

    let armor_main = if stumbled { "#ff5d6c" } else { "#2c8bd9" };
    let armor_hi = if stumbled { "#ff9aa6" } else { "#6ec6ff" };

    // Little boots.
    round_rect(-3.0, -2.6, 2.3, 2.4, 0.7, "#4d3228");
    round_rect(0.7, -2.6, 2.3, 2.4, 0.7, "#4d3228");

    // Gleaming dungeon shovel / dagger held ready at her right side!
    line_w(3.6, -4.5, 6.4, -9.2, "#a36c3e", 0.95);
    tri(5.6, -9.8, 7.6, -8.5, 7.2, -11.4, "#e6f2ff");
    line_w(5.8, -9.5, 7.2, -11.2, "#ffffff", 0.5);

    // Armored tunic & silver breastplate.
    round_rect(-3.8, -8.2, 7.6, 6.0, 1.6, armor_main);
    round_rect(-2.8, -7.8, 5.6, 3.8, 1.0, "#dce7f7");
    rect(-2.4, -7.4, 2.4, 1.4, "#ffffff");
    // Gold belt buckle.
    rect(-3.6, -3.6, 7.2, 1.1, "#4a2c24");
    rect(-1.0, -3.7, 2.0, 1.3, "#ffd447");

    // Flowing blonde ponytail bouncing behind her head.
    ell(-4.4, -10.4 + p * 0.8, 2.0, 2.8, "#f2b738");
    ell(-4.8, -10.8 + p * 0.8, 1.1, 1.6, "#ffe47a");

    // Hero head + rosy skin + blonde bangs & crimson adventurer headband.
    ell(0.0, -11.6, 4.1, 3.8, "#fad5b4");
    arc_fill(0.0, -12.1, 4.2, PI * 0.95, TAU * 1.02, "#f7c443");
    rect(-4.1, -13.1, 8.2, 1.3, "#e63956");
    rect(-3.8, -12.9, 4.2, 0.5, "#ff758f");
    // Expressive confident eyes!
    round_rect(-2.2, -11.6, 1.15, 1.65, 0.3, "#141226");
    round_rect(1.05, -11.6, 1.15, 1.65, 0.3, "#141226");
    rect(-2.05, -11.5, 0.42, 0.45, "#ffffff");
    rect(1.2, -11.5, 0.42, 0.45, "#ffffff");

    // Subtle crisp dark outline polish on head/shoulders.
    ring_w(0.0, -11.6, 4.1, "#140e2444", 0.5);
    restore();
}

// Iconic Crypt of the NecroDancer pulsing golden heart at bottom center!
fn draw_necro_heart(x: f64, y: f64, p: f64, combo: i64) {
    let sc = 1.0 + 0.32 * p;
    additive(true);
    let glow_c = if combo >= 2 { "#ffd44799" } else { "#ff598888" };
    radial_glow(x, y, 13.0 + 6.5 * p, glow_c, "#00000000");
    additive(false);

    save();
    translate(x, y);
    scale(sc, sc);
    // Dark outline halo.
    ell(-2.5, -1.6, 3.4, 3.4, "#240a18");
    ell(2.5, -1.6, 3.4, 3.4, "#240a18");
    tri(-5.6, -0.5, 5.6, -0.5, 0.0, 5.8, "#240a18");
    // Vibrant golden-crimson NecroDancer heart core.
    let main_c = if combo >= 2 { "#ffc833" } else { "#ff4d6d" };
    let hi_c = if combo >= 2 { "#fff29c" } else { "#ff99ac" };
    ell(-2.3, -1.5, 2.8, 2.8, main_c);
    ell(2.3, -1.5, 2.8, 2.8, main_c);
    tri(-4.9, -0.5, 4.9, -0.5, 0.0, 4.9, main_c);
    // Glossy inner shine.
    ell(-2.6, -2.3, 1.2, 0.9, hi_c);
    ell(-2.8, -2.5, 0.55, 0.45, "#ffffff");
    restore();

    // Expanding beat pulse ring out of the heart.
    opacity(p * 0.75);
    ring_w(x, y, 6.0 + 11.0 * (1.0 - p), if combo >= 2 { "#ffe885" } else { "#5ef2ff" }, 0.85);
    opacity(1);
}

export "beat-window" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let window = number_control("window", 0.1);
    let by_clock = toggle("clock");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()), window, by_clock);
    }
    let t = sim_time();
    let p = pulse(t);
    let bar = floor((t - START) / BEAT) as i64;
    let parity = if t >= START { bar % 2 } else { 0 };
    let groove = w.combo >= 2;

    // 1. Subterranean Crypt of the NecroDancer dungeon backdrop.
    grad_rect(0, 0, 160, 100, "#0d091c", "#170f2e");

    // Stone crypt back wall (y = 30..48) with masonry courses & gothic arch alcove.
    grad_rect(0, 30, 160, 19, "#1c1536", "#130d26");
    opacity(0.32);
    for r in 4 {
        let by = 31.0 + (r as f64) * 4.5;
        line_w(0, by, 160, by, "#3d3166", 0.45);
        for c in 10 {
            let bx = (c as f64) * 16.0 + (if r % 2 == 0 { 0.0 } else { 8.0 });
            line_w(bx, by, bx, by + 4.5, "#3d3166", 0.45);
        }
    }
    opacity(1);
    // Central recessed dungeon archway glowing softly with disco club-crypt ambiance.
    round_rect(64, 33, 32, 16, 12.0, "#0b0718");
    additive(true);
    radial_glow(80, 46, 26.0 + 6.0 * p, if groove { "#ffd44733" } else { "#ff2bd633" }, "#00000000");
    additive(false);
    // Two flickering dungeon wall torches.
    draw_torch(22, 41, t, p);
    draw_torch(138, 41, t + 0.7, p);

    // 2. Iconic Glowing Disco-Lit Dungeon Checkerboard Floor (3 rows x 8 cols)!
    let row_y = [48.0, 56.0, 65.0];
    let row_h = [7.6, 8.6, 10.0];
    for r in 3 {
        let ry = row_y[r];
        let rh = row_h[r];
        for c in 8 {
            let tx = 16.0 + (c as f64) * 16.0;
            let checker_a = ((r + c) % 2) == parity;
            let is_hero_tile = (r == 2) && (c == (w.tile % 8));
            // Vibrant magenta / cyan / gold disco pulse alternating on every beat!
            var base_col = "#1b1636";
            var glow_col = "#302659";
            if checker_a {
                if groove {
                    base_col = if (c + r) % 3 == 0 { "#6b3e14" } else if (c % 2) == 0 { "#61165e" } else { "#12526b" };
                    glow_col = if (c + r) % 3 == 0 { "#ffd447" } else if (c % 2) == 0 { "#ff36d8" } else { "#2eeeff" };
                } else {
                    base_col = if (c % 2) == 0 { "#52185c" } else { "#144966" };
                    glow_col = if (c % 2) == 0 { "#ff36d8" } else { "#2eeeff" };
                }
            }
            round_rect(tx + 0.5, ry, 15.0, rh, 1.2, base_col);
            // Beat-pulsed disco neon tile glow!
            if checker_a {
                opacity(0.22 + 0.62 * p);
                round_rect(tx + 1.1, ry + 0.6, 13.8, rh - 1.2, 0.9, glow_col);
                opacity(0.35 + 0.45 * p);
                rect(tx + 1.8, ry + 0.9, 12.4, 1.3, "#ffffff");
                opacity(1);
            } else {
                // Dark stone dungeon floor bevel.
                rect(tx + 1.2, ry + 0.6, 13.6, 1.1, "#332b5e");
            }
            if is_hero_tile {
                box(tx + 0.5, ry, 15.0, rh, "#ffffffaa");
            } else {
                box(tx + 0.5, ry, 15.0, rh, "#0c081a");
            }
        }
    }

    // 3. Charming bouncing skeletons on the back dungeon row!
    let arm_flip = (bar % 2) == 0;
    draw_skeleton(40.0, 54.0, p, arm_flip);
    draw_skeleton(120.0, 54.0, p, !arm_flip);

    // 4. Armored hero hopping along the playable front disco row!
    let since = t - w.hop_t;
    let u = clamp(since / 0.18, 0.0, 1.0);
    let to = (w.tile % 8) as f64;
    let from = if w.tile % 8 == 0 { to } else { (w.from % 8) as f64 };
    let slide = 24.0 + 16.0 * mix_value(from, to, ease_in_out(u));
    let jump = 7.5 * sin(PI * u);
    let bad = t - w.stumble_t;
    let shake = if bad < 0.25 { 1.8 * sin(bad * 70) } else { 0.0 };
    // Crisp dust sparkle ring on beat-land!
    if since >= 0.14 && since < 0.34 {
        let ld = (since - 0.14) / 0.20;
        opacity(0.75 * (1.0 - ld));
        ring_w(slide, 70.5, 2.5 + 5.0 * ld, if groove { "#ffe066" } else { "#5ef2ff" }, 0.7);
        opacity(1);
    }
    draw_hero(slide + shake, 70.5, jump, p, bad < 0.25, w.combo);

    // 5. Iconic NecroDancer Bottom Rhythm Track: turquoise beat bars converging into the golden heart!
    opacity(0.86);
    rect(0, 77, 160, 23, "#090614");
    opacity(1);
    line_w(0, 77, 160, 77, "#5ef2ff44", 0.6);
    // Subtle dark beat rail guide line.
    line_w(4, 88.5, 156, 88.5, "#2b2554", 1.2);
    // Highlight the exact timing window symmetrically around the pulsing golden heart!
    let h_half = window * 52.0;
    opacity(0.24);
    round_rect(80.0 - h_half, 81.5, h_half * 2.0, 14.0, 2.0, if by_clock { "#3ed598" } else { "#ffd447" });
    opacity(1);

    let first_b = max(0.0, floor((t - START) / BEAT) - 1) as i64;
    for k in 8 {
        let b = first_b + k;
        let dt_b = beat_time(b) - t;
        let dist = dt_b * 52.0;
        if dist >= -2.0 && dist <= 78.0 {
            let prox = clamp(1.0 - abs(dist) / 68.0, 0.15, 1.0);
            let lx = 80.0 - dist;
            let rx = 80.0 + dist;
            let bh = 10.5 + 2.5 * prox;
            let by = 88.5 - bh * 0.5;
            // Left incoming turquoise beat bar + right mirrored turquoise beat bar!
            additive(true);
            opacity(0.45 * prox);
            round_rect(lx - 1.8, by - 1.0, 3.6, bh + 2.0, 1.2, "#19d8ff");
            round_rect(rx - 1.8, by - 1.0, 3.6, bh + 2.0, 1.2, "#19d8ff");
            additive(false);
            opacity(0.45 + 0.55 * prox);
            round_rect(lx - 1.0, by, 2.0, bh, 0.8, "#52f7ff");
            round_rect(rx - 1.0, by, 2.0, bh, 0.8, "#52f7ff");
            rect(lx - 0.35, by + 1.0, 0.7, bh - 2.0, "#ffffff");
            rect(rx - 0.35, by + 1.0, 0.7, bh - 2.0, "#ffffff");
        }
    }
    opacity(1);
    draw_necro_heart(80.0, 88.5, p, w.combo);

    // 6. Crisp Top Timing Window HUD Strip (preserving exact `HX = 40.0`, `SPEED = 60.0`, `clock` vs `frame` clarity!).
    opacity(0.92);
    rect(0, 9, 160, 16, "#120d29");
    opacity(1);
    line_w(0, 9, 160, 9, "#ffffff26", 0.5);
    line_w(0, 25, 160, 25, "#ffffff26", 0.5);

    let half = window * SPEED;
    opacity(0.44);
    rect(HX - half, 9.5, half * 2, 15.0, if by_clock { "#3ed598" } else { "#ffd447" });
    opacity(0.85);
    line_w(HX - half, 9.5, HX - half, 24.5, if by_clock { "#66ffbe" } else { "#ffe37a" }, 0.6);
    line_w(HX + half, 9.5, HX + half, 24.5, if by_clock { "#66ffbe" } else { "#ffe37a" }, 0.6);
    opacity(1);

    for k in 8 {
        let b = first_b + k;
        let x = HX + (beat_time(b) - t) * SPEED;
        if x > -2 && x < 162 {
            let near = max(0.0, 1 - abs(x - HX) / 20.0);
            round_rect(x - 0.9, 11.2, 1.8, 11.6, 0.5, if near > 0.6 { "#70f8ff" } else { "#7e85b8" });
        }
    }
    rect(HX - 0.45, 8.0, 0.9, 18.0, WHITE);

    // Where each recent press landed: green when on-beat, red when off-beat, with red tether in frame mode.
    for m in w.marks {
        let x = HX + (m.stamp - t) * SPEED;
        if m.stamp > -50 && x > 0 && x < 160 {
            if !by_clock {
                let rx = HX + (m.t - t) * SPEED;
                line_w(rx, 17, x, 17, "#ff5d6c", 0.9);
                ring_w(rx, 17, 1.4, WHITE, 0.6);
            }
            ell(x, 17, 2.2, 2.2, if m.good { MOSS } else { RED });
            ell(x - 0.5, 16.5, 0.6, 0.6, "#ffffff");
        }
    }

    // Four counting beat gems cleanly placed on the left crypt header.
    for i in 4 {
        let lit = t >= START && bar % 4 == i;
        let gx = 10.0 + (i as f64) * 7.0;
        if lit {
            radial_glow(gx, 29.0, 4.2, "#5ef2ff88", "#5ef2ff00");
        }
        ell(gx, 29.0, 2.0, 2.0, if lit { "#ffffff" } else { "#2c2459" });
        if lit { ell(gx, 29.0, 1.1, 1.1, "#5ef2ff"); }
    }

    // What the last press was (crisp feedback pill centered at y = 26.2).
    if t - w.shown < 1.4 {
        let early = w.err < 0;
        let alpha = clamp(1.4 - (t - w.shown), 0.0, 1.0);
        opacity(alpha * 0.8);
        round_rect(47, 26.2, 74, 7.2, 2.0, "#0b071a");
        opacity(alpha);
        let col = if w.shown_good { MOSS } else { RED };
        label(if w.shown_good { "on the beat" } else if early { "early" } else { "late" }, 76, 27.5, col, 4.4, 1.0);
        label_number(w.err * 1000, 0, 108, 27.5, col, 4.4, 2.0);
        label("ms", 110, 27.5, col, 4.4, 0.0);
        opacity(1);
    }

    // Crisp top telemetry readouts.
    label("window +/-", 4, 2, "#a3abdb", 4.0);
    label_number(window * 1000, 0, 46, 2, WHITE, 4.0);
    label("ms", 62, 2, "#a3abdb", 3.6);
    label("combo", 136, 2, "#a3abdb", 4.0, 2.0);
    label_number(w.combo as f64, 0, 156, 1.5, if groove { GOLD } else { WHITE }, 5.0, 2.0);
}
