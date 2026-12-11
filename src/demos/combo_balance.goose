namespace combo_balance_lesson;
import stage;
import kit;
import std;
import math;

// A trick combo is a pot of points and a multiplier. Nothing counts until you land cleanly.
// A manual (balancing on two wheels) links one jump to the next so the pot keeps growing,
// but the balance meter gets harder the longer you hold it.

let LOOP = 17.0;
let GROUND = 80.0;
let SKX = 84.0;
let GRAVITY = 300.0;
let JUMP = 160.0;
let TRICK_TIME = 0.26;
let SPEED = 60.0;

struct World {
    y: f64 = 80, vy: f64 = 0,
    air: bool = false,
    air_t: f64 = 0,
    ground_t: f64 = 0,       // seconds since the last landing or bail
    trick: i64 = 0,          // 0 none, otherwise which trick is spinning
    trick_t: f64 = 0,
    tricks_done: i64 = 0,    // tricks since takeoff, to pick the next name
    pot: f64 = 0,
    mult: f64 = 1,
    score: f64 = 0,
    manual: bool = false,
    man_t: f64 = 0,
    bal: f64 = 0, bal_v: f64 = 0,
    bail: f64 = 0,           // seconds of bail left
    jumps: i64 = 0,
    popup: f64 = 0, popup_t: f64 = 0,    // the amount banked, and how long it keeps showing
    tag: i64 = 0, tag_t: f64 = 0,        // last trick name, and how long it keeps showing
    dist: f64 = 0,
}
var w = World {};
var link = true;

// Points for each trick, indexed by the trick number.
fn trick_points(n: i64) -> f64 {
    if n == 1 { return 100.0; }
    if n == 2 { return 100.0; }
    if n == 3 { return 150.0; }
    return 300.0;
}

// How many tricks the autopilot throws on each jump, in a repeating pattern of three.
fn plan_tricks(jump: i64) -> i64 {
    let p = jump % 3;
    if p == 2 { return 3; }
    return 2;
}

// The autopilot. After the first jump of each pattern it holds a manual and balances well, then
// jumps again and banks. After the third jump it holds a manual, lets go and bails.
fn replay(world: World) -> Input {
    var out = Input {};
    let done = (world.jumps - 1) % 3;
    if world.bail > 0 { return out; }
    if world.manual {
        let steady = done != 2 || world.man_t < 0.7;
        if steady { out.x = clamp(world.bal * 1.3 + world.bal_v * 0.3, -1.0, 1.0); }
        out.jump = steady && world.man_t > 1.8;
        return out;
    }
    if world.air {
        let k = world.tricks_done;
        let wanted = plan_tricks(world.jumps - 1);
        out.action = k < wanted && world.air_t > 0.06 + k * 0.3 && world.trick == 0;
        // On the way down, hold up so the landing turns into a manual.
        if world.vy > 0 && world.y > GROUND - 40 && (done == 0 || done == 2) { out.y = -1; }
        return out;
    }
    out.jump = world.ground_t > 0.5;
    return out;
}

fn bank() {
    if w.pot > 0 {
        w.popup = w.pot * w.mult;
        w.popup_t = 1.2;
        w.score += w.popup;
    }
    w.pot = 0;
    w.mult = 1;
    w.manual = false;
}

fn step(ctrl: Pad) {
    w.dist += SPEED * STEP;
    w.ground_t += STEP;
    w.popup_t = max(0.0, w.popup_t - STEP);
    w.tag_t = max(0.0, w.tag_t - STEP);

    if w.bail > 0 {
        w.bail -= STEP;
        if w.bail <= 0 { w.ground_t = 0; }
        return;
    }

    if w.manual {
        // The meter gets harder the longer you hold it: the push and the lean both grow with time.
        w.man_t += STEP;
        let hard = 1.0 + 0.9 * w.man_t;
        let push = 5.0 * sin(w.man_t * 7.3) + 3.5 * sin(w.man_t * 11.1 + 1.0);
        w.bal_v += (push * hard + w.bal * 3.0 * hard - ctrl.x * 16.0) * STEP;
        w.bal_v = w.bal_v * 0.99;
        w.bal += w.bal_v * STEP;
        w.pot += 120 * STEP;
        if abs(w.bal) > 1.0 {
            // Lost the balance: the whole pot is gone.
            w.manual = false;
            w.pot = 0;
            w.mult = 1;
            w.bail = 0.9;
            w.air = false;
            w.trick = 0;
            return;
        }
        if ctrl.jump_pressed {
            w.manual = false;
            w.air = true;
            w.air_t = 0;
            w.vy = -JUMP;
            w.jumps += 1;
            w.tricks_done = 0;
        }
        // A manual keeps the combo open until you jump or let it end with down.
        if ctrl.y > 0.5 { bank(); w.ground_t = 0; }
        return;
    }

    if !w.air {
        if ctrl.jump_pressed {
            w.air = true;
            w.air_t = 0;
            w.vy = -JUMP;
            w.jumps += 1;
            w.tricks_done = 0;
        }
        return;
    }

    // In the air.
    w.air_t += STEP;
    w.vy += GRAVITY * STEP;
    w.y += w.vy * STEP;
    if w.trick > 0 {
        w.trick_t += STEP;
        if w.trick_t >= TRICK_TIME {
            // A trick only counts when it is finished: it adds to the pot and raises the multiplier.
            w.pot += trick_points(w.trick);
            w.mult += 1;
            w.tag = w.trick;
            w.tag_t = 0.7;
            w.trick = 0;
            w.tricks_done += 1;
        }
    } else if ctrl.action_pressed {
        w.trick = w.tricks_done % 4 + 1;
        w.trick_t = 0;
    }

    if w.y >= GROUND {
        w.y = GROUND;
        w.vy = 0;
        w.air = false;
        w.ground_t = 0;
        if w.trick > 0 {
            // Landing in the middle of a trick is a bail.
            w.trick = 0;
            w.pot = 0;
            w.mult = 1;
            w.bail = 0.9;
        } else if link && ctrl.y < -0.5 && w.pot > 0 {
            w.manual = true;
            w.man_t = 0;
            w.bal = 0;
            w.bal_v = 0;
            w.mult += 1;
        } else {
            bank();
        }
    }
}

// ---- drawing ----

fn trick_name(n: i64) -> const u8[:] {
    if n == 1 { return "KICKFLIP"; }
    if n == 2 { return "HEELFLIP"; }
    if n == 3 { return "SHOVE IT"; }
    return "360 FLIP";
}

fn draw_world() {
    // Sunny California concrete skatepark backdrop.
    grad_rect(0.0, 0.0, 160.0, 100.0, "#5fa4e8", "#ded5c5");
    draw_image("bg/skatepark.webp", 0.0, 0.0, 160.0, 100.0);

    // Scrolling concrete skatepark ledge with gleaming metallic grind coping rail at y = GROUND!
    grad_rect(0.0, GROUND, 160.0, 20.0, "#c7bfb0", "#8a8275");
    // Scrolling concrete expansion seams & shadow streaks to sell rolling speed.
    for i in 10 {
        let sx = (i * 22.0 - w.dist % 220.0 + 220.0) % 220.0 - 20.0;
        line_w(sx, GROUND + 3.2, sx - 6.0, 100.0, "#756e63", 0.65);
        rect(sx + 5.0, GROUND + 10.0, 8.0, 1.1, "#9e9688");
    }
    // Metallic brushed-steel grind coping rail along the ledge edge.
    rect(0.0, GROUND - 0.6, 160.0, 3.4, "#5d6570");
    grad_rect(0.0, GROUND - 0.4, 160.0, 2.2, "#eef4fa", "#8894a6");
    rect(0.0, GROUND - 0.2, 160.0, 0.7, "#ffffff");
    line_w(0.0, GROUND + 2.9, 160.0, GROUND + 2.9, "#363b42", 0.9);
    // Bolted steel coping rail stanchions scrolling underneath.
    for i in 6 {
        let px = (i * 34.0 - w.dist % 204.0 + 204.0) % 204.0 - 20.0;
        rect(px, GROUND + 2.8, 3.2, 3.6, "#49505c");
        rect(px + 0.5, GROUND + 3.2, 1.0, 2.6, "#8a95a6");
    }
}

fn draw_skater() {
    let height = max(0.0, GROUND - w.y);
    let sh = clamp(1.0 - height / 65.0, 0.3, 1.0);
    // Contact shadow on the sunny concrete ledge.
    opacity(0.42 * sh);
    ell(SKX, GROUND + 1.8, 12.0 * sh, 2.4 * sh, "#26221c");
    opacity(1.0);

    let sw = 33.0;
    let sh_img = 34.0;

    if w.bail > 0 {
        // Dramatic bail: skateboard shoots off down the ledge while skater tumbles!
        let u = 0.9 - w.bail;
        let bx = SKX + 10.0 + u * 54.0;
        // Scuff dust puffs.
        opacity(clamp(w.bail, 0.0, 0.7));
        ell(SKX - 4.0 - u * 10.0, GROUND - 1.5, 4.5 + u * 4.0, 2.4 + u * 1.5, "#e6dfd1");
        ell(SKX + 5.0 - u * 6.0, GROUND - 2.0, 3.5 + u * 3.0, 2.0 + u * 1.5, "#d4cbb8");
        opacity(1.0);
        // Runaway red-deck skateboard.
        round_rect(bx - 7.5, GROUND - 3.6, 15.0, 2.2, 1.0, "#e63946");
        ell(bx - 4.5, GROUND - 1.0, 1.4, 1.4, "#ffd43b");
        ell(bx + 4.5, GROUND - 1.0, 1.4, 1.4, "#ffd43b");
        // Sprawled skater rotated sideways on the ledge.
        draw_frame("sprites/skater-thps.webp", 0.0, 0.0, 1.0, 1.0, SKX - sw * 0.5, GROUND - 21.0, sw, sh_img, false, 1.38);
        return;
    }

    // Golden rail/manual sparks spraying off the metallic coping while holding a manual!
    if w.manual {
        additive(true);
        opacity(0.65);
        radial_glow(SKX - 6.0, GROUND - 0.5, 6.5, "#ffe46b", "#ff7a0000");
        for k in 8 {
            let phase = (w.man_t * 3.8 + k * 0.137) % 1.0;
            let spx = SKX - 6.0 - phase * (12.0 + (k % 3) * 7.0);
            let spy = GROUND - 1.0 - (14.0 + (k % 4) * 5.0) * phase + 32.0 * phase * phase;
            if spy < GROUND + 2.0 {
                opacity((1.0 - phase) * 0.95);
                line_w(spx, spy, spx + 2.6, spy + 1.0, if k % 2 == 0 { "#fff4a8" } else { "#ff9f24" }, 1.0);
            }
        }
        additive(false);
        opacity(1.0);
    }

    // Smooth leaning manual angle or dynamic midair trick flip shimmer!
    var lean = 0.0;
    if w.manual {
        lean = -0.32 + w.bal * 0.24;
    } else if w.air {
        lean = clamp(w.vy * 0.0012, -0.22, 0.22);
    }

    // Visual trick spin aura & flashing board gleam during an active air trick!
    if w.trick > 0 {
        let u = w.trick_t / TRICK_TIME;
        let spin_ang = u * 2.0 * PI;
        additive(true);
        opacity(0.45);
        radial_glow(SKX, w.y - 6.0, 14.0, "#75f0ff", "#00000000");
        opacity(0.85);
        arc_stroke(SKX, w.y - 5.5, 11.5, spin_ang, spin_ang + 2.4, "#ffe45e", 1.5);
        arc_stroke(SKX, w.y - 5.5, 11.5, spin_ang + PI, spin_ang + PI + 2.0, "#5cf2ff", 1.2);
        additive(false);
        opacity(1.0);
        // Subtle hop tuck during the trick flip.
        draw_frame("sprites/skater-thps.webp", 0.0, 0.0, 1.0, 1.0, SKX - sw * 0.5, w.y - 34.5 - sin(u * PI) * 2.5, sw, sh_img, false, lean + sin(u * 2.0 * PI) * 0.18);
        return;
    }

    // Normal skating or manual pivot around rear wheels.
    save();
    translate(SKX - 5.5, w.y);
    rotate(lean);
    translate(-(SKX - 5.5), -w.y);
    draw_frame("sprites/skater-thps.webp", 0.0, 0.0, 1.0, 1.0, SKX - sw * 0.5, w.y - 33.2, sw, sh_img, false, 0.0);
    restore();
}

// Iconic sleek THPS curved yellow-red manual balance meter arcing cleanly above the skater!
fn draw_meter() {
    let cx = SKX;
    let cy = 46.0;
    let r = 21.0;
    let half_span = PI * 0.34;
    let mid = -PI * 0.5;
    let a0 = mid - half_span;
    let a1 = mid + half_span;

    // Dark curved meter shell.
    opacity(0.86);
    arc_stroke(cx, cy, r, a0 - 0.05, a1 + 0.05, "#0d111a", 6.2);
    opacity(1.0);

    // Outer crimson danger ends, warm orange flanks, and golden-yellow sweet center!
    arc_stroke(cx, cy, r, a0, a1, "#e63240", 3.8);
    arc_stroke(cx, cy, r, mid - half_span * 0.65, mid + half_span * 0.65, "#ff9d24", 3.8);
    arc_stroke(cx, cy, r, mid - half_span * 0.30, mid + half_span * 0.30, "#ffe43b", 3.8);
    // Crisp center tick.
    line_w(cx, cy - r - 2.2, cx, cy - r + 2.2, "#0d111a", 1.0);

    // Sweeping balance needle indicator.
    let danger = abs(w.bal) > 0.72;
    let na = mid + clamp(w.bal, -1.0, 1.0) * half_span;
    let nx = cx + cos(na) * r;
    let ny = cy + sin(na) * r;
    let ox = cx + cos(na) * (r + 4.4);
    let oy = cy + sin(na) * (r + 4.4);
    let ix = cx + cos(na) * (r - 4.0);
    let iy = cy + sin(na) * (r - 4.0);

    if danger {
        additive(true);
        opacity(0.75);
        radial_glow(nx, ny, 6.5, "#ff3b47", "#00000000");
        additive(false);
        opacity(1.0);
    }
    line_w(ix, iy, ox, oy, "#0d111a", 3.0);
    line_w(ix, iy, ox, oy, if danger { "#ff5964" } else { "#ffffff" }, 1.6);
    ell(nx, ny, 2.0, 2.0, if danger { "#ff3b47" } else { "#ffe85c" });

    // Clean pill-backed BALANCE label.
    opacity(0.84);
    round_rect(cx - 16.0, cy - r + 4.6, 32.0, 6.6, 1.8, "#0d111a");
    opacity(1.0);
    label("BALANCE", cx, cy - r + 6.1, if danger { "#ff707a" } else { "#ffe46b" }, 3.6, 1.0);
}

export "combo-balance" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    link = toggle("link");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)));
    }

    draw_world();
    draw_skater();

    // Bold THPS live combo counter pill (top-left).
    let live = w.pot > 0 || w.manual;
    opacity(0.86);
    round_rect(18.0, 3.0, 66.0, 11.8, 2.4, "#0d111a");
    opacity(1.0);
    box(18.0, 3.0, 66.0, 11.8, if live { "#ffd63b" } else { "#465066" });
    if live {
        rect(18.0, 3.0, 2.4, 11.8, "#ff9924");
    }
    label_number(w.pot, 0, 56.0, 5.2, if live { "#ffe047" } else { "#6c7691" }, 7.0, 2.0);
    label("X", 59.5, 6.4, if live { "#ff8829" } else { "#6c7691" }, 5.0);
    label_number(w.mult, 0, 66.5, 5.2, if live { WHITE } else { "#6c7691" }, 7.0);

    // Top-right SCORE pill.
    opacity(0.86);
    round_rect(114.0, 2.5, 43.0, 13.0, 2.4, "#0d111a");
    opacity(1.0);
    box(114.0, 2.5, 43.0, 13.0, "#5a667d");
    label("SCORE", 154.0, 3.8, "#b0bcd4", 3.6, 2.0);
    label_number(w.score, 0, 154.0, 8.2, WHITE, 5.8, 2.0);

    if w.manual { draw_meter(); }

    // Crisp pill-backed trick name callout.
    if w.tag_t > 0 && w.tag > 0 {
        let ty = max(26.0, w.y - 34.0) - (0.7 - w.tag_t) * 7.0;
        let tx = clamp(SKX + 18.0, 26.0, 128.0);
        let a = clamp(w.tag_t * 2.5, 0.0, 1.0);
        opacity(a * 0.86);
        round_rect(tx - 2.0, ty - 1.2, 34.0, 7.6, 1.8, "#0d111a");
        opacity(a);
        rect(tx - 2.0, ty - 1.2, 2.0, 7.6, "#3ef0d0");
        label(trick_name(w.tag), tx + 1.5, ty + 0.4, "#7dfae6", 4.6);
        opacity(1.0);
    }

    // Banked combo payout popup.
    if w.popup_t > 0 {
        let digits = if w.popup >= 10000 { 5.0 } else if w.popup >= 1000 { 4.0 } else { 3.0 };
        let py = 18.0 + (1.2 - w.popup_t) * 6.0;
        let a = clamp(w.popup_t * 1.8, 0.0, 1.0);
        opacity(a * 0.86);
        round_rect(154.0 - digits * 4.2 - 9.0, py - 1.2, digits * 4.2 + 12.0, 8.4, 2.0, "#0b1a14");
        opacity(a);
        label("+", 154.0 - digits * 3.8 - 2.0, py, "#52ff9a", 5.8, 2.0);
        label_number(w.popup, 0, 154.0, py, "#52ff9a", 5.8, 2.0);
        opacity(1.0);
    }

    // Bold BAIL banner!
    if w.bail > 0 {
        opacity(0.9);
        round_rect(SKX - 18.0, 38.0, 36.0, 11.5, 2.4, "#24090e");
        opacity(1.0);
        box(SKX - 18.0, 38.0, 36.0, 11.5, "#ff3b47");
        label("BAIL!", SKX, 40.4, "#ff5964", 6.8, 1.0);
    }

    signal_jump(clock.prev.jump);
}
