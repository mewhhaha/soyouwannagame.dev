namespace timed_hits_lesson;
import stage;
import kit;
import std;
import math;

// A timed hit. The attack is an animation on a fixed clock with one instant of impact.
// Pressing the button in a short window just before that instant adds damage (on your attack)
// or blocks the blow (on theirs). Everything is judged from the time of the press compared with
// the time of the impact, so the timeline at the bottom is the whole mechanic.
// Turns alternate: your attack, then theirs. One press per turn counts.

let TURN = 2.2;       // seconds from the start of one turn to the start of the next
let IMPACT = 1.0;     // seconds into a turn when the blow lands
let END = 1.5;        // the move is over; the rest is a pause
let LOOP = 13.2;      // six turns, then it starts over
let HERO_X = 36.0;
let FOE_X = 122.0;
let FEET = 67.0;
let LANE_X = 8.0;
let LANE_W = 144.0;

// What the autopilot does each turn: the press time relative to the impact.
// Good presses sit inside the default window; the others are too early or too late.
fn habit(turn: i64) -> f64 {
    let k = turn % 6;
    if k == 0 { return -0.08; }
    if k == 1 { return -0.06; }
    if k == 2 { return -0.35; }
    if k == 3 { return 0.06; }
    if k == 4 { return -0.07; }
    return -0.09;
}

struct World {
    t: f64 = 0.0,
    turn: i64 = -1,
    hero_hp: f64 = 40.0, foe_hp: f64 = 80.0,
    press: f64 = -1.0,       // when the button went down this turn, in seconds into the turn
    good: bool = false,
    perfect: bool = false,
    landed: bool = false,
    result: i64 = 0,         // 0 pending, 1 good, 2 too early, 3 too late, 4 nothing pressed
    hit_at: f64 = -9.0,      // when a blow last landed, for the flash
    hit_foe: bool = false,
    amount: f64 = 0.0,
    bonus: bool = false,
    hit_perfect: bool = false,
}
var w = World {};

fn replay() -> Input {
    let turn = floor(w.t / TURN) as i64;
    let local = w.t - (turn as f64) * TURN;
    let at = IMPACT + habit(turn);
    if local >= at && local < at + 0.03 { return Input { action: true }; }
    return Input {};
}

fn step(ctrl: Pad, window: f64, timed: bool) {
    w.t += STEP;
    let turn = floor(w.t / TURN) as i64;
    let local = w.t - (turn as f64) * TURN;
    if turn != w.turn {
        w.turn = turn;
        w.press = -1.0;
        w.good = false;
        w.perfect = false;
        w.landed = false;
        w.result = 0;
    }
    let mine = turn % 2 == 0;

    // The press. Only the first one in a turn counts, so mashing does not help.
    if timed && ctrl.action_pressed && w.press < 0.0 && local < END {
        w.press = local;
        let early = IMPACT - window;
        if local >= early && local <= IMPACT {
            w.good = true;
            w.perfect = (IMPACT - local) <= min(0.075, window * 0.42);
            w.result = 1;
        } else if local < early {
            w.result = 2;
        } else {
            w.result = 3;
        }
    }

    // The blow lands at one instant. A good press has already been recorded by now.
    if local >= IMPACT && !w.landed {
        w.landed = true;
        w.hit_at = w.t;
        w.hit_foe = mine;
        w.hit_perfect = w.perfect;
        if timed && w.result == 0 { w.result = 4; }
        if mine {
            w.bonus = w.good;
            w.amount = if w.good { 20.0 } else { 10.0 };
            w.foe_hp -= w.amount;
            if w.foe_hp <= 0.0 { w.foe_hp = 80.0; }
        } else {
            w.bonus = w.good;
            w.amount = if w.good { 0.0 } else { 12.0 };
            w.hero_hp -= w.amount;
            if w.hero_hp <= 0.0 { w.hero_hp = 40.0; }
        }
    }
}

// How far the attacker is along its move: runs in, leaps, lands, goes back.
fn reach(local: f64) -> f64 {
    if local < 0.5 { return 0.6 * ease_in_out(local / 0.5); }
    if local < IMPACT { return mix_value(0.6, 1.0, ease_in_out((local - 0.5) / 0.5)); }
    return 1.0 - ease_in_out(clamp((local - IMPACT) / 0.5, 0.0, 1.0));
}

// ---- Outlined RPG Floating Typography & Exploding Golden Star-Bursts ----

fn draw_outlined_label(text: const u8[:], x: f64, y: f64, col: const u8[:], size: f64, align: f64 = 1.0) {
    let o = max(0.55, size * 0.11);
    label(text, x - o, y, "#120c24", size, align);
    label(text, x + o, y, "#120c24", size, align);
    label(text, x, y - o, "#120c24", size, align);
    label(text, x, y + o, "#120c24", size, align);
    label(text, x + o * 0.7, y + o * 0.9, "#120c24", size, align);
    label(text, x, y, col, size, align);
}

fn draw_outlined_number(val: f64, x: f64, y: f64, col: const u8[:], size: f64) {
    let o = max(0.6, size * 0.11);
    label_number(val, 0, x - o, y, "#120c24", size, 1.0);
    label_number(val, 0, x + o, y, "#120c24", size, 1.0);
    label_number(val, 0, x, y - o, "#120c24", size, 1.0);
    label_number(val, 0, x, y + o, "#120c24", size, 1.0);
    label_number(val, 0, x + o * 0.7, y + o * 0.9, "#120c24", size, 1.0);
    label_number(val, 0, x, y, col, size, 1.0);
}

fn draw_star4(cx: f64, cy: f64, r_out: f64, r_in: f64, rot: f64, col: const u8[:]) {
    save();
    translate(cx, cy);
    rotate(rot);
    quad(0.0, -r_out, r_in, 0.0, 0.0, r_out, -r_in, 0.0, col);
    quad(-r_out, 0.0, 0.0, -r_in, r_out, 0.0, 0.0, r_in, col);
    restore();
}

fn draw_impact_burst(x: f64, y: f64, age: f64, big: bool) {
    guard age >= 0.0 && age < 0.44 else { return; }
    let dur = if big { 0.44 } else { 0.28 };
    if age >= dur { return; }
    let u = age / dur;
    let fade = 1.0 - u;

    additive(true);
    // Warm golden impact bloom & concentric shockwave rings.
    opacity(fade * (if big { 0.85 } else { 0.55 }));
    radial_glow(x, y, (if big { 24.0 } else { 14.0 }) * (0.45 + u * 0.9),
                if big { "#fff29e" } else { "#ffffff" },
                if big { "rgba(255,156,36,0.0)" } else { "rgba(180,220,255,0.0)" });
    ring_w(x, y, (if big { 4.5 } else { 3.0 }) + u * (if big { 22.0 } else { 11.0 }),
           if big { "#ffe875" } else { WHITE }, (if big { 2.0 } else { 1.2 }) * fade + 0.35);

    // Central Super Mario RPG crisp impact star flare!
    let core_r = (if big { 19.0 } else { 11.0 }) * (0.45 + 0.75 * fade);
    opacity(min(1.0, fade * 1.4));
    draw_star4(x, y, core_r, core_r * 0.22, age * 2.2, if big { "#ffbe2e" } else { "#a8d8ff" });
    draw_star4(x, y, core_r * 0.78, core_r * 0.16, -age * 1.5, WHITE);

    // Exploding Super Mario RPG golden star-bursts flying outward on timed hits!
    if big {
        for k in 8 {
            let a = (k as f64) * 0.7854 + 0.32;
            let spd = if k % 2 == 0 { 26.0 } else { 18.0 };
            let dist = 3.0 + spd * u * (1.15 - 0.35 * u);
            let sx = x + cos(a) * dist;
            let sy = y + sin(a) * dist - u * 4.5;
            let sr = (if k % 2 == 0 { 4.8 } else { 3.4 }) * (0.35 + 0.85 * fade);
            opacity(min(1.0, fade * 1.5));
            draw_star4(sx, sy, sr, sr * 0.36, a + age * 7.0, if k % 2 == 0 { "#ffe45e" } else { "#ffffff" });
        }
    } else {
        for k in 4 {
            let a = (k as f64) * 1.5708 + 0.78;
            let dist = 2.5 + 11.0 * u;
            draw_star4(x + cos(a) * dist, y + sin(a) * dist, 2.4 * fade, 0.8 * fade, a, WHITE);
        }
    }
    additive(false);
    opacity(1.0);
}

// ---- Lush Vibrant Super Mario RPG Fantasy Battle Stage ----

fn draw_fantasy_stage() {
    // Sunny vibrant RPG meadow hills & bright blue skies!
    grad_rect(0.0, 0.0, 160.0, 76.0, "#46a6ff", "#a8e6ff");
    draw_image("bg/pokemon-route.webp", 0.0, 0.0, 160.0, 75.0);

    // Gentle sunlit golden sky shafts drifting across the vibrant battlefield.
    additive(true);
    opacity(0.16);
    quad(18.0, 0.0, 44.0, 0.0, 76.0, FEET, 42.0, FEET, "#fff5c2");
    quad(84.0, 0.0, 108.0, 0.0, 140.0, FEET, 112.0, FEET, "#fff5c2");
    // Drifting golden sunlit pollen sparkles.
    for i in 10 {
        let px = (((i as f64) * 23.0 + w.t * (3.2 + ((i % 3) as f64))) % 160.0);
        let py = 16.0 + ((i * 17) % 44) as f64 + sin(w.t * 2.2 + (i as f64)) * 2.5;
        let pulse = 0.35 + 0.65 * abs(sin(w.t * 2.5 + (i as f64) * 1.3));
        opacity(pulse * 0.45);
        ell(px, py, 1.0, 1.0, "#fff8c2");
    }
    additive(false);
    opacity(1.0);

    // Subtle dark gradient at the very top edge behind HP bars for crisp readability.
    grad_rect(0.0, 0.0, 160.0, 18.0, "rgba(12,18,38,0.42)", "rgba(12,18,38,0.0)");

    // Lush emerald grass & sunlit flagstone RPG battle terrace (`FEET` down to `76`).
    grad_rect(0.0, FEET, 160.0, 9.0, "#63c94b", "#287535");
    grad_rect(0.0, FEET + 3.6, 160.0, 5.4, "#8a5c3c", "#543522");
    // Crisp sunlit grass rim & tufted blades along the arena line.
    line_w(0.0, FEET + 0.3, 160.0, FEET + 0.3, "#b7ff75", 1.1);
    for i in 16 {
        let gx = 4.0 + (i as f64) * 10.2;
        tri(gx, FEET + 0.6, gx + 1.8, FEET - 2.0, gx + 3.0, FEET + 0.8, "#7ce352");
        if i % 3 == 0 {
            ell(gx + 5.5, FEET + 1.5, 1.2, 0.7, "#ffe46b");
        }
    }
}

// Armoured beetle with impact recoil.

fn draw_scarab(x: f64, lift: f64, hit_age: f64, running: bool) {
    let flash = hit_age < 0.14;
    let recoil_ang = if hit_age < 0.24 { (1.0 - hit_age / 0.24) * 0.24 } else { 0.0 };
    let squash = if hit_age < 0.18 { 1.4 } else { sin(w.t * 4.2) * 0.55 };
    let scurry = if running { sin(w.t * 24.0) * 2.6 } else { 0.0 };

    // Grounded contact shadow at FEET (shrinks smoothly during its leap!).
    let sh_scale = clamp(1.0 - lift / 26.0, 0.55, 1.0);
    opacity(0.45 * sh_scale);
    ell(x, FEET + 1.1, 14.2 * sh_scale, 2.7 * sh_scale, "#0a120a");
    opacity(1.0);

    save();
    translate(x, FEET - lift);
    rotate(recoil_ang);

    // Keep the feet anchored during the wind-up. The shell recoils on impact.
    let height = 22.0 - squash - abs(scurry) * 0.45;
    let width = 28.0 + squash;
    draw_image("sprites/scarab.webp", -width * 0.5, -height, width, height);
    if flash {
        additive(true);
        radial_glow(-6, -12, 19, "#fff8a4", "#ff802000");
        additive(false);
    }
    restore();
}

// ---- Sleek Bottom Timing Gauge (Blue run-in, Purple leap, Gold window, Red impact, White now!) ----

fn lane_x(local: f64) -> f64 { LANE_X + local / END * LANE_W }

fn draw_timing_lane(window: f64, timed: bool, mine: bool, local: f64) {
    // Rich dark-indigo RPG command tray with gold trim.
    grad_rect(0.0, 75.0, 160.0, 25.0, "#121836", "#080b1c");
    line_w(0.0, 75.3, 160.0, 75.3, "#ffda83", 0.8);
    line_w(0.0, 76.2, 160.0, 76.2, "#39487a", 0.5);

    // Header: Turn badge on left, timing verdict on right.
    let turn_c = if mine { GOLD } else { PINK };
    ell(LANE_X + 1.6, 80.1, 1.3, 1.3, turn_c);
    label(if mine { "YOUR ATTACK" } else { "THEIR ATTACK" }, LANE_X + 4.4, 78.2, turn_c, 3.8);

    if !timed {
        label("NO TIMING BONUS", 152.0, 78.2, "#8792bd", 3.8, 2.0);
    } else if w.landed || w.result >= 2 {
        let r = w.result;
        var text: const u8[:] = "";
        var c: const u8[:] = WHITE;
        if r == 1 {
            if mine {
                text = if w.perfect { "PERFECT! 2x" } else { "NICE! 2x" };
                c = "#ffe066";
            } else {
                text = "BLOCKED!";
                c = MOSS;
            }
        }
        if r == 2 { text = "TOO EARLY"; c = "#9aa5cc"; }
        if r == 3 { text = "TOO LATE"; c = "#9aa5cc"; }
        if r == 4 { text = "NO PRESS"; c = "#9aa5cc"; }
        label(text, 152.0, 78.2, c, 3.9, 2.0);
    } else {
        label("PRESS X AT RED LINE", 152.0, 78.2, "#9ca8d4", 3.6, 2.0);
    }

    // Track recessed frame.
    let ty = 87.5;
    let th = 6.2;
    round_rect(LANE_X - 1.2, ty - 1.2, LANE_W + 2.4, th + 2.4, 1.8, "#070a18");
    box(LANE_X - 1.2, ty - 1.2, LANE_W + 2.4, th + 2.4, "#3b4978");

    // Three move phases: Blue = run-in, Purple = leap, Slate = recovery.
    let x0 = lane_x(0.0);
    let x1 = lane_x(0.5);
    let x2 = lane_x(IMPACT);
    let x3 = lane_x(END);
    grad_rect(x0, ty, x1 - x0, th, "#4374e0", "#254696");
    grad_rect(x1, ty, x2 - x1, th, "#9a66f2", "#5931a3");
    grad_rect(x2, ty, x3 - x2, th, "#40385c", "#26203b");
    // Top specular glass highlight along the timing track.
    rect(x0, ty + 0.4, LANE_W, 1.3, "rgba(255,255,255,0.22)");

    // Gold timing window band right before IMPACT!
    if timed {
        let wx = lane_x(IMPACT - window);
        let ww = max(1.5, x2 - wx);
        let in_win = local >= IMPACT - window && local <= IMPACT;
        if in_win {
            additive(true);
            radial_glow(wx + ww * 0.5, ty + th * 0.5, ww * 0.9 + 5.0, "rgba(255,224,102,0.55)", "rgba(255,180,40,0.0)");
            additive(false);
        }
        round_rect(wx - 0.5, ty - 2.6, ww + 1.0, th + 3.2, 1.2, "#241606");
        grad_rect(wx, ty - 2.1, ww, th + 2.2, "#fff29e", "#e89d1c");
        rect(wx, ty - 2.1, ww, 1.5, "#ffffff");
    }

    // Crisp red IMPACT line + top/bottom pointers + micro label.
    rect(x2 - 0.8, ty - 3.4, 1.6, th + 6.4, RED);
    tri(x2 - 2.0, ty - 4.4, x2 + 2.0, ty - 4.4, x2, ty - 2.2, RED);
    label("IMPACT", x2 + 2.5, 95.3, "#ff8e98", 3.1);

    // Recorded button press marker (bright emerald if good, cool slate if missed).
    if w.press >= 0.0 {
        let px = lane_x(w.press);
        let pc = if w.good { MOSS } else { "#9aa5cc" };
        rect(px - 0.8, ty - 3.0, 1.6, th + 6.0, pc);
        if w.good {
            draw_star4(px, ty - 3.6, 2.8, 1.0, 0.0, "#b8ffdf");
        }
    }

    // Crisp glowing white playhead needle showing NOW.
    let head_x = lane_x(clamp(local, 0.0, END));
    additive(true);
    radial_glow(head_x, ty + th * 0.5, 5.2, "rgba(255,255,255,0.45)", "rgba(255,255,255,0.0)");
    additive(false);
    rect(head_x - 0.65, ty - 3.6, 1.3, th + 7.2, WHITE);
    quad(head_x, ty - 5.2, head_x + 1.8, ty - 3.4, head_x, ty - 1.6, head_x - 1.8, ty - 3.4, WHITE);
}

// ---- Top RPG HP Bars (CLEAR OF signal_jump at x=5..18!) ----

fn draw_hp_panel(x: f64, w_panel: f64, name: const u8[:], hp: f64, max_hp: f64, c_hi: const u8[:], c_lo: const u8[:], accent: const u8[:]) {
    round_rect(x, 3.6, w_panel, 11.4, 2.0, "rgba(10,14,30,0.86)");
    box(x, 3.6, w_panel, 11.4, "#536599");
    label(name, x + 2.6, 4.9, accent, 3.2);
    label_number(max(0.0, hp), 0, x + w_panel - 2.6, 4.9, WHITE, 3.2, 2.0);
    let bx = x + 2.6;
    let bw = w_panel - 5.2;
    round_rect(bx, 9.4, bw, 4.2, 1.0, "#191c33");
    let fill_w = bw * clamp(hp / max_hp, 0.0, 1.0);
    if fill_w > 0.3 {
        grad_rect(bx, 9.4, fill_w, 4.2, c_hi, c_lo);
        rect(bx, 9.6, fill_w, 1.2, "rgba(255,255,255,0.38)");
    }
}

export "timed-hits" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let window = number_control("window", 0.2);
    let timed = toggle("timed");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay()), window, timed);
    }

    draw_fantasy_stage();

    let turn = max(w.turn, 0);
    let mine = turn % 2 == 0;
    let local = w.t - (turn as f64) * TURN;
    let r = reach(local);
    var hx = HERO_X;
    var fx = FOE_X;
    var hlift = 0.0;
    var flift = 0.0;
    if mine { hx = mix_value(HERO_X, FOE_X - 25.0, r); }
    else { fx = mix_value(FOE_X, HERO_X + 25.0, r); }

    // The leap is a crisp hop arc; the landing is the instant of impact.
    if local > 0.5 && local < IMPACT {
        let hop = sin(PI * (local - 0.5) / 0.5) * 11.5;
        if mine { hlift = hop; } else { flift = hop; }
    }
    let hit_age = w.t - w.hit_at;

    // Subtle golden leap motion arc trail behind the jumping hero!
    if mine && local > 0.52 && local < IMPACT {
        let u = (local - 0.5) / 0.5;
        additive(true);
        for k in 3 {
            let tu = max(0.0, u - ((k + 1) as f64) * 0.08);
            let tr = mix_value(0.6, 1.0, ease_in_out(tu));
            let tx = mix_value(HERO_X, FOE_X - 25.0, tr);
            let ty = FEET - sin(PI * tu) * 11.5 - 11.0;
            opacity(0.24 * (1.0 - (k as f64) * 0.28));
            ell(tx, ty, 5.5 - (k as f64), 5.5 - (k as f64), "#ffe47a");
        }
        additive(false);
        opacity(1.0);
    }

    // Expressive spiky armored fantasy monster!
    draw_scarab(fx, flift, if w.hit_foe { hit_age } else { 9.0 }, !mine && local < 0.5);

    // Hero explorer knight & contact shadow!
    let hsh = clamp(1.0 - hlift / 26.0, 0.55, 1.0);
    opacity(0.45 * hsh);
    ell(hx, FEET + 1.0, 7.5 * hsh, 1.7 * hsh, "#0a120a");
    opacity(1.0);
    let pose = if mine && local > 0.5 && local < 1.2 {
        REACH
    } else if mine && local < 0.5 {
        walk(w.t * 3.0)
    } else if !mine && !w.hit_foe && hit_age < 0.3 {
        if w.bonus { BRACE } else { LAND }
    } else {
        STAND
    };
    actor(hx, FEET - hlift, pose, 2.0, "base", "courier-tail", false);
    if !w.hit_foe && !w.bonus && hit_age < 0.15 {
        opacity(1.0 - hit_age / 0.15);
        actor(hx, FEET, pose, 2.0, "white", "courier-tail", false);
        opacity(1.0);
    }

    // Impact effects at the point of contact!
    if w.hit_foe {
        draw_impact_burst(FOE_X - 11.0, FEET - 13.0, hit_age, w.bonus);
    } else if w.bonus {
        // Timed block: shimmering emerald-cyan RPG guard barrier dome + sparkle!
        if hit_age < 0.38 {
            let u = hit_age / 0.38;
            let fade = 1.0 - u;
            let sx = HERO_X + 12.0;
            let sy = FEET - 13.0;
            additive(true);
            opacity(fade * 0.75);
            radial_glow(sx, sy, 14.0 + u * 8.0, "#66ffbe", "rgba(32,200,140,0.0)");
            arc_stroke(sx - 4.0, sy, 13.0 + u * 5.0, -1.05, 1.05, "#9effd6", 2.4 * fade + 0.5);
            ring_w(sx, sy, 3.0 + u * 16.0, WHITE, 1.2 * fade);
            draw_star4(sx + 2.0, sy - 6.0 * u, 5.5 * fade, 1.5 * fade, hit_age * 4.0, "#d6fff0");
            additive(false);
            opacity(1.0);
        }
    } else {
        draw_impact_burst(HERO_X + 12.0, FEET - 13.0, hit_age, false);
    }

    // Bold floating RPG callout ("NICE! 2x" / "PERFECT!" / "BLOCKED!") + damage pop!
    if hit_age < 0.95 {
        let pop = 1.0 + 0.45 * max(0.0, 1.0 - hit_age / 0.12);
        let fade = clamp((0.95 - hit_age) / 0.25, 0.0, 1.0);
        let cx = if w.hit_foe { FOE_X - 4.0 } else { HERO_X + 2.0 };
        let cy = FEET - 36.0 - hit_age * 10.5;
        opacity(fade);
        if w.hit_foe && w.bonus {
            let call = if w.hit_perfect { "PERFECT!" } else { "NICE! 2x" };
            draw_outlined_label(call, cx, cy - 9.0, "#ffe45e", 5.2 * min(1.25, pop), 1.0);
            draw_outlined_number(w.amount, cx, cy - 1.5, "#ffffff", 7.8 * pop);
        } else if !w.hit_foe && w.bonus {
            draw_outlined_label("BLOCKED!", cx, cy - 6.0, "#75ffb8", 5.4 * min(1.25, pop), 1.0);
        } else {
            draw_outlined_number(w.amount, cx, cy - 2.0, WHITE, 6.2 * pop);
        }
        opacity(1.0);
    }

    // Top RPG HP bars — cleanly positioned at x >= 22.5 so signal_jump is completely unobstructed!
    draw_hp_panel(22.5, 55.0, "HERO", w.hero_hp, 40.0, "#66f2ad", "#189e64", "#98ffd0");
    draw_hp_panel(99.5, 56.5, "SCARAB", w.foe_hp, 80.0, "#ff7885", "#c4233b", "#ffb0b8");

    draw_timing_lane(window, timed, mine, local);
    signal_jump(clock.prev.action);
}
