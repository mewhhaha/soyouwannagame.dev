namespace pogo_bounce_lesson;
import stage;
import kit;
import std;
import math;

let RUN = 62.0;
let JUMP = 185.0;
let GRAVITY = 420.0;
let BOUNCE = 160.0;     // upward speed a successful downward strike gives
let TOP = 72.0;
let SPIKES = 92.0;      // the spikes' tips
let NAIL = 14.0;        // how far the strike reaches below the feet
let FOE = 6.0;          // enemy radius

let LEFT = Solid { 0, TOP, 24, 28 };
let RIGHT = Solid { 136, TOP, 24, 28 };
let BANKS = [LEFT, RIGHT];
let FOE_X = [68.0, 110.0];
let FOE_Y = 80.0;

struct World {
    hero: Body = Body { x: 12, y: TOP },
    age: f64 = 0,
    air_jump: bool = true,   // one extra jump, given back on every landing and every bounce
    strike: f64 = 0,         // time left on the downward strike
    blade: f64 = 0,          // how long the blade stays drawn, so a hit is easy to see
    flash: f64[2] = [0.0; 2],
    done: f64 = 0,           // time spent standing safe on the far bank
    hit_x: f64 = 0, hit_y: f64 = 0, hit_age: f64 = 9, hit_ok: bool = false,
}
var w = World {};
// Where the last run ended badly, kept when the world starts over.
var scar_x = 0.0;
var scar_y = 0.0;
var scar_age = 9.0;

fn foe_y(i: i64, age: f64) -> f64 { return FOE_Y + 3.0 * sin(age * 3.0 + i * 2.0); }

// The replay runs off the near bank, flies toward the next enemy and strikes down onto it
// from above. It never uses the extra jump.
fn replay(world: World) -> Input {
    let h = world.hero;
    if h.ground {
        return Input { x: 1.0, jump: h.x > 18 && h.x < 24 };
    }
    var goal = 152.0;
    for i in 0..2 {
        if FOE_X[i] > h.x + 6 && goal > 140 { goal = FOE_X[i]; }
    }
    let falling = h.vy > 0;
    var low = 999.0;
    for i in 0..2 {
        let top = foe_y(i, world.age) - FOE;
        if abs(FOE_X[i] - h.x) < 8 && top >= h.y && top - h.y < 20 { low = top - h.y; }
    }
    let go = falling && low < 20;
    return Input { x: if abs(goal - h.x) < 2 { 0.0 } else if goal > h.x { 1.0 } else { -1.0 }, y: if go { 1.0 } else { 0.0 }, action: go };
}

fn hurt(h: Body) -> bool {
    if h.y > SPIKES - 2 { return true; }
    for i in 0..2 {
        let dx = abs(FOE_X[i] - h.x);
        let ey = foe_y(i, w.age);
        if dx < FOE + h.w / 2 - 1 && h.y > ey - FOE + 1 && h.y - h.h < ey + FOE { return true; }
    }
    return false;
}

fn step(ctrl: Pad, bounce: bool) {
    var h .= w.hero;
    h.vx = approach(h.vx, ctrl.x * RUN, 900 * STEP);
    if ctrl.jump_pressed {
        if h.ground { h.vy = -JUMP; }
        else if w.air_jump { h.vy = -JUMP * 0.9; w.air_jump = false; }
    }
    // Pressing the action button while holding down in the air starts a downward strike.
    if ctrl.action_pressed && ctrl.y > 0.5 && !h.ground && w.strike <= 0 { w.strike = 0.3; w.blade = 0.3; }
    h.vy += GRAVITY * STEP;
    move_body(h, BANKS[..], STEP);
    if h.ground { w.air_jump = true; w.strike = 0; w.done += STEP; } else { w.done = 0; }
    if w.strike > 0 {
        w.strike -= STEP;
        // The strike's reach: a box under the feet. It counts as a hit on anything it touches.
        var target = h.y + NAIL >= SPIKES;
        var hit_y = SPIKES;
        for i in 0..2 {
            let ey = foe_y(i, w.age);
            if abs(FOE_X[i] - h.x) < FOE + 4 && h.y + NAIL >= ey - FOE && h.y <= ey + FOE {
                target = true;
                hit_y = ey - FOE;
                w.flash[i] = 0.15;
            }
        }
        if target && h.vy > -50 {
            w.hit_x = h.x; w.hit_y = hit_y; w.hit_age = 0; w.hit_ok = bounce;
            if bounce {
                // The bounce: send the body upward and hand back the extra jump.
                h.vy = -BOUNCE;
                w.air_jump = true;
                w.strike = 0;
                w.blade = 0.14;
            }
        }
    }
    for i in 0..2 { w.flash[i] = max(0.0, w.flash[i] - STEP); }
    w.blade = max(0.0, w.blade - STEP);
    w.age += STEP;
    w.hit_age += STEP;
    scar_age += STEP;
    h.x = clamp(h.x, 6.0, 154.0);
    if hurt(h) {
        scar_x = h.x;
        scar_y = h.y - 8;
        scar_age = 0;
        w = World {};
    } else if w.done > 0.8 {
        w = World {};
    }
}

// Glowing pale crystal pillar rising out of the Hallownest cavern mist.
fn draw_crystal(x: f64, base_y: f64, w_c: f64, h_c: f64, tilt: f64, glow_alpha: f64) {
    let tip_x = x + tilt;
    let tip_y = base_y - h_c;
    additive(true);
    opacity(glow_alpha);
    radial_glow(x + tilt * 0.5, base_y - h_c * 0.55, h_c * 0.72, "rgba(165,232,255,0.45)", "rgba(92,140,255,0.0)");
    additive(false);
    opacity(1.0);
    // Left shaded crystal facet & right sunlit luminous facet
    tri(x - w_c, base_y, x, base_y, tip_x, tip_y, "#4c72b8");
    tri(x, base_y, x + w_c, base_y, tip_x, tip_y, "#9cdfff");
    line_w(x, base_y - 1.0, tip_x, tip_y, "#e8faff", 0.65);
}

// Atmospheric deep blue-indigo Hallownest underground cavern with pale crystal pillars & misty arches!
fn draw_hallownest_cavern(time: f64) {
    draw_image("bg/bluebell.webp");
    rect(0, 0, W, H, "rgba(7,13,39,0.48)");

    // Glowing pale crystal clusters rising in the cavern mist
    draw_crystal(36.0, 94.0, 4.5, 28.0, -3.0, 0.55);
    draw_crystal(42.0, 95.0, 3.0, 17.0, 2.5, 0.45);
    draw_crystal(88.0, 94.0, 5.2, 34.0, 2.0, 0.6);
    draw_crystal(95.0, 95.0, 3.2, 20.0, 5.0, 0.45);
    draw_crystal(125.0, 94.0, 4.2, 25.0, -2.5, 0.5);
    // Hanging pale crystal stalactites from the cavern vault
    draw_crystal(28.0, 0.0, 3.4, -14.0, 1.5, 0.35);
    draw_crystal(118.0, 0.0, 4.0, -17.0, -2.0, 0.38);

    // Soft drifting Hallownest cavern mist & floating lumafly spores
    additive(true);
    opacity(0.14);
    ell(55.0 + sin(time * 0.4) * 12.0, 86.0, 48.0, 11.0, "#94ccff");
    ell(115.0 - sin(time * 0.35) * 10.0, 88.0, 44.0, 10.0, "#a8dcff");
    for s in 14 {
        let sx = ((s * 53 + 11) % 152) + sin(time * (0.7 + (s % 3) * 0.3) + s) * 3.5;
        let sy = 14.0 + ((s * 29 + 7) % 68) + cos(time * 0.9 + s * 1.4) * 2.5;
        let a = 0.25 + 0.35 * sin(time * 2.6 + s * 1.7);
        opacity(a);
        ell(sx, sy, 0.75, 0.75, "#dff6ff");
    }
    additive(false);
    opacity(1.0);
}

// Carved Hallownest dark-indigo stone ledges with pale filigree rim.
fn draw_hallownest_banks() {
    for s in BANKS {
        grad_rect(s.x, s.y, s.w, s.h, "#222e54", "#0e1429");
        // Pale carved White Palace top stone cornice
        rect(s.x, s.y, s.w, 2.6, "#8fa8d4");
        rect(s.x, s.y, s.w, 1.0, "#d9e8ff");
        // Subtle carved stone masonry lines
        line_w(s.x, s.y + 8.0, s.x + s.w, s.y + 8.0, "rgba(8,12,26,0.55)", 0.65);
        line_w(s.x, s.y + 16.0, s.x + s.w, s.y + 16.0, "rgba(8,12,26,0.55)", 0.65);
        line_w(s.x + 12.0, s.y + 2.6, s.x + 12.0, s.y + 8.0, "rgba(8,12,26,0.55)", 0.65);
        // Tiny glowing crystal sprig on ledge
        let cx = if s.x < 50.0 { 5.0 } else { 154.0 };
        draw_crystal(cx, s.y, 1.8, 6.2, if s.x < 50.0 { -1.2 } else { 1.2 }, 0.45);
    }
}

// Razor-sharp pale metallic White Palace thorns / spikes across the pit floor!
fn draw_spikes() {
    grad_rect(24, SPIKES + 4, 112, 8, "#161d36", "#090c1a");
    var x = 24.0;
    while x < 136 {
        // Dark forged steel base + gleaming pale razor edge
        tri(x, SPIKES + 4.5, x + 3.0, SPIKES - 0.3, x + 6.0, SPIKES + 4.5, "#3a4566");
        tri(x + 3.0, SPIKES - 0.3, x + 6.0, SPIKES + 4.5, x + 3.0, SPIKES + 4.5, "#8b9ec4");
        line_w(x + 3.0, SPIKES - 0.3, x + 0.5, SPIKES + 4.2, "#eef5ff", 0.55);
        x += 6.0;
    }
}

// Sleek spinning metallic White Palace sawblade!
fn draw_sawblade(x: f64, y: f64, age: f64, lit: bool) {
    let spin = age * 8.5;
    // Faint icy-steel spinning motion halo
    additive(true);
    radial_glow(x, y, FOE + 4.2, if lit { "rgba(255,255,255,0.8)" } else { "rgba(180,224,255,0.22)" }, "rgba(120,180,255,0.0)");
    additive(false);

    // 10 razor-sharp curved saw teeth rotating smoothly!
    for i in 10 {
        let a0 = spin + i * 0.62832;
        let a1 = a0 + 0.36;
        let a_tip = a0 + 0.14;
        let r_in = FOE - 1.2;
        let r_out = FOE + 2.3;
        tri(x + cos(a0) * r_in, y + sin(a0) * r_in,
            x + cos(a1) * r_in, y + sin(a1) * r_in,
            x + cos(a_tip) * r_out, y + sin(a_tip) * r_out,
            if lit { WHITE } else { "#c8d9f2" });
    }
    // Concentric brushed-steel White Palace saw disc & dark engraved hub
    ell(x, y, FOE + 0.3, FOE + 0.3, "#1b243b");
    ell(x, y, FOE - 0.3, FOE - 0.3, if lit { WHITE } else { "#99aecf" });
    ell(x, y, FOE - 1.4, FOE - 1.4, if lit { WHITE } else { "#dce8fa" });
    ring_w(x, y, FOE - 2.3, if lit { "#e8f4ff" } else { "#465578" }, 0.7);
    ell(x, y, 2.0, 2.0, if lit { WHITE } else { "#202a45" });
    ell(x, y, 0.85, 0.85, "#eef6ff");
}

// Dark horned Hollow Knight armored shell bug hovering over the abyss!
fn draw_shell_bug(x: f64, y: f64, age: f64, lit: bool) {
    let ink = "#070914";
    let shell = if lit { WHITE } else { "#1f2745" };
    let shell_hi = if lit { WHITE } else { "#4a5c8a" };
    let horn = if lit { WHITE } else { "#e6f0ff" };
    let flap = sin(age * 36.0) * 2.8;

    // Beating translucent pale insect wings
    opacity(0.62);
    ell(x - 4.2, y - 4.2 + flap * 0.4, 3.8, 1.8, "#c2e4ff");
    ell(x + 4.2, y - 4.2 - flap * 0.4, 3.8, 1.8, "#c2e4ff");
    opacity(1.0);

    // Curved pale carapace horns jutting upward (looks dangerous to touch!)
    tri(x - 2.8, y - 3.6, x - 0.8, y - 4.8, x - 6.6, y - 8.6, ink);
    tri(x - 2.5, y - 3.8, x - 1.0, y - 4.6, x - 5.9, y - 7.8, horn);
    tri(x + 2.8, y - 3.6, x + 0.8, y - 4.8, x + 6.6, y - 8.6, ink);
    tri(x + 2.5, y - 3.8, x + 1.0, y - 4.6, x + 5.9, y - 7.8, horn);

    // Armored dark-indigo segmented beetle carapace
    ell(x, y, FOE + 0.7, FOE - 0.1, ink);
    ell(x, y, FOE - 0.1, FOE - 0.9, shell);
    arc_stroke(x, y - 0.4, FOE - 1.2, 3.5, 5.9, shell_hi, 1.2);
    // Gleaming pale Hollow Knight mask face & void eyes
    ell(x, y + 1.2, 3.8, 3.2, if lit { WHITE } else { "#dce6fa" });
    ell(x - 1.5, y + 1.2, 0.95, 1.2, ink);
    ell(x + 1.5, y + 1.2, 0.95, 1.2, ink);
    // Small mandibles beneath
    tri(x - 2.2, y + 4.0, x - 0.6, y + 4.0, x - 1.6, y + 6.4, horn);
    tri(x + 2.2, y + 4.0, x + 0.6, y + 4.0, x + 1.6, y + 6.4, horn);
}

// Razor-sharp glowing white crescent Hollow Knight nail down-slash!
fn draw_nail_downslash(b: Body, blade_left: f64) {
    let u = clamp(blade_left / 0.3, 0.0, 1.0);
    let cx = b.x;
    let cy = b.y - 1.0;

    additive(true);
    // Soft pale-cyan nail slash bloom
    opacity(0.65 * min(1.0, u * 2.0));
    radial_glow(cx, cy + NAIL * 0.6, 12.5, "rgba(220,248,255,0.8)", "rgba(110,190,255,0.0)");
    // Outer sweeping pale-cyan crescent arc
    arc_stroke(cx, cy, NAIL - 1.5, 0.42, PI - 0.42, "#8ce0ff", 3.6);
    additive(false);

    // Crisp razor-sharp tapered pure white Hollow Knight crescent sweep!
    opacity(min(1.0, u * 2.5));
    for i in 8 {
        let t0 = (i as f64) / 8.0;
        let t1 = (i as f64 + 1.0) / 8.0;
        let a0 = mix_value(0.32, PI - 0.32, t0);
        let a1 = mix_value(0.32, PI - 0.32, t1);
        let thick0 = 4.6 * sin(t0 * PI);
        let thick1 = 4.6 * sin(t1 * PI);
        let r_out = NAIL + 0.8;
        quad(cx + cos(a0) * r_out, cy + sin(a0) * r_out,
             cx + cos(a1) * r_out, cy + sin(a1) * r_out,
             cx + cos(a1) * (r_out - thick1), cy + sin(a1) * (r_out - thick1),
             cx + cos(a0) * (r_out - thick0), cy + sin(a0) * (r_out - thick0),
             WHITE);
    }
    // Gleaming silver nail blade thrust straight down into the crescent center
    tri(cx - 1.6, b.y - 2.0, cx + 1.6, b.y - 2.0, cx, b.y + NAIL - 1.5, "#e6f4ff");
    line_w(cx, b.y - 2.0, cx, b.y + NAIL - 2.0, WHITE, 0.8);
    opacity(1.0);
}

export "pogo-bounce" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let bounce = toggle("on");
    let steps, reset = advance(time, dt, 12.0);
    if reset { w = World {}; scar_age = 9; }
    for i in steps {
        step(tick(replay(w)), bounce);
    }

    draw_hallownest_cavern(time);
    draw_hallownest_banks();
    draw_spikes();

    // Enemy 0: spinning White Palace sawblade; Enemy 1: hovering dark horned shell bug!
    draw_sawblade(FOE_X[0], foe_y(0, w.age), w.age, w.flash[0] > 0);
    draw_shell_bug(FOE_X[1], foe_y(1, w.age), w.age, w.flash[1] > 0);

    // Razor-sharp glowing white crescent Hollow Knight nail down-slash!
    if w.blade > 0 {
        draw_nail_downslash(w.hero, w.blade);
    }

    draw_body(w.hero, "wisp", "base");

    // Glowing Soul-orb indicator above the explorer for the spare double jump!
    let jx = w.hero.x;
    let jy = w.hero.y - 27.5;
    if w.air_jump {
        additive(true);
        radial_glow(jx, jy, 5.5, "rgba(130,255,212,0.58)", "rgba(62,213,152,0.0)");
        additive(false);
        ell(jx, jy, 2.2, 2.2, MOSS);
        ell(jx - 0.5, jy - 0.5, 0.9, 0.9, WHITE);
        ring_w(jx, jy, 2.8, "#d4fff0", 0.65);
    } else {
        ring_w(jx, jy, 2.5, "rgba(140,160,205,0.4)", 0.65);
    }

    // Dramatic Hollow Knight metallic clang spark burst on pogo bounce!
    if w.hit_age < 0.5 {
        let u = w.hit_age / 0.5;
        let col = if w.hit_ok { GOLD } else { RED };
        additive(true);
        opacity(1.0 - u);
        radial_glow(w.hit_x, w.hit_y, 5.0 + 12.0 * u,
                    if w.hit_ok { "rgba(255,250,210,0.92)" } else { "rgba(255,90,104,0.7)" },
                    "rgba(0,0,0,0.0)");
        ring_w(w.hit_x, w.hit_y, 2.0 + 13.0 * u, col, 1.15);
        if w.hit_ok {
            for k in 8 {
                let ang = k * 0.7854 + 0.2;
                let r0 = 1.5 + 8.0 * u;
                let r1 = r0 + (4.5 + (k % 2) * 3.0) * (1.0 - u);
                line_w(w.hit_x + cos(ang) * r0, w.hit_y + sin(ang) * r0,
                       w.hit_x + cos(ang) * r1, w.hit_y + sin(ang) * r1,
                       if k % 2 == 0 { WHITE } else { "#ffe27a" }, 0.95);
            }
        }
        additive(false);
        opacity(1.0);
    }

    if scar_age < 0.8 {
        opacity(1.0 - scar_age / 0.8);
        line_w(scar_x - 4.5, scar_y - 4.5, scar_x + 4.5, scar_y + 4.5, RED, 1.3);
        line_w(scar_x - 4.5, scar_y + 4.5, scar_x + 4.5, scar_y - 4.5, RED, 1.3);
        opacity(1.0);
    }

    // Crisp dark-pill status indicator clear of the jump indicator
    round_rect(21.0, 4.5, 50.0, 7.6, 2.0, "rgba(8,12,26,0.84)");
    line_w(23.0, 4.9, 69.0, 4.9, if bounce { "#d8f4ff" } else { RED }, 0.55);
    label(if bounce { "NAIL POGO: ON" } else { "NAIL POGO: OFF" }, 46.0, 6.5, if bounce { "#e6f6ff" } else { "#ff8f9b" }, 3.5, 1.0);

    signal_jump(clock.prev.jump);
}
