namespace first_shot_misses_lesson;
import stage;
import std;
import math;

// A shooter the player has not seen yet opens fire. With the warning on, that first shot is
// aimed to pass beside the player. Everything here is a pure function of the time, so the
// timeline can be scrubbed freely.

let CX = 80.0;
let CY = 54.0;
let ROUND = 3.4;      // seconds per ambush
let ROUNDS = 6;
let FIRE = 1.0;       // when the first shot is fired
let TURN = 1.25;      // the player reacts to the shot, not to the shooter
let RETURN = 2.0;     // the player's answer
let RANGE = 40.0;
let HALF_VIEW = 0.9;  // half the field of view, in radians
let DAMAGE = 35.0;
let LOOP = ROUND * ROUNDS;

// Where the player looks, where the shooter stands relative to that, and how healthy the
// player is. The odd rounds are the dangerous ones: the player starts at 30 health.
let FACE = [-PI / 2, 0.0, PI, -PI / 2, 0.5, PI / 2];
let OFFSET = [2.6, -2.5, 0.25, 1.9, -2.9, 2.2];
let HEALTH = [100.0, 30.0, 100.0, 30.0, 100.0, 30.0];

// Smallest signed turn from one direction to another.
fn turn_between(a: f64, b: f64) -> f64 {
    var d = (b - a) % (2 * PI);
    if d > PI { d -= 2 * PI; }
    if d < -PI { d += 2 * PI; }
    return d;
}

// Is the shooter inside the player's field of view when it fires?
fn seen(r: i64) -> bool { abs(OFFSET[r]) < HALF_VIEW }

// What the first shot does: 0 = hits, 1 = deflected as a warning.
fn warned(r: i64, warning: bool) -> bool { warning && !seen(r) }

fn killed(r: i64, warning: bool) -> bool {
    return !warned(r, warning) && HEALTH[r] - DAMAGE <= 0;
}

// Crisp Art Deco bronze-trimmed HUD frame with corner rivets.
fn deco_panel(x: f64, y: f64, w: f64, h: f64) {
    round_rect(x + 0.8, y + 1.0, w, h, 2.2, "rgba(0,0,0,0.45)");
    round_rect(x, y, w, h, 2.0, "rgba(7,22,28,0.90)");
    box(x + 0.4, y + 0.4, w - 0.8, h - 0.8, "#c9a054");
    box(x + 1.5, y + 1.5, w - 3.0, h - 3.0, "rgba(232,196,118,0.34)");
    // Art Deco brass corner studs.
    ell(x + 2.2, y + 2.2, 0.65, 0.65, "#f0d084");
    ell(x + w - 2.2, y + 2.2, 0.65, 0.65, "#f0d084");
    ell(x + 2.2, y + h - 2.2, 0.65, 0.65, "#f0d084");
    ell(x + w - 2.2, y + h - 2.2, 0.65, 0.65, "#f0d084");
}

// Detailed Rapture Splicer in tattered 1950s coat & pale masquerade mask aiming a pistol/tommy gun.
fn shooter(x: f64, y: f64, angle: f64, danger: bool) {
    if danger {
        radial_glow(x, y, 10.5, "rgba(255,70,84,0.34)", "rgba(255,70,84,0.0)");
    }
    ell(x + 1.0, y + 1.4, 5.2, 4.4, "rgba(0,0,0,0.52)");
    save();
    translate(x, y);
    rotate(angle);
    // Tattered burgundy/plum 1950s overcoat shoulders.
    ell(-0.8, 0, 3.8, 5.4, "#240a12");
    ell(-0.5, 0, 3.1, 4.6, "#7e2236");
    ell(-0.9, 0, 2.1, 3.2, "#4a1220");
    // Raised shooting arm & brass-trimmed Rapture submachine gun.
    line_w(0.8, 2.1, 4.4, 1.5, "#6b1e30", 1.6);
    line_w(2.6, 1.5, 8.6, 1.1, "#1e1a18", 1.35);
    line_w(3.6, 1.4, 6.2, 1.2, "#a88346", 0.55);
    // Drum magazine detail.
    ell(4.8, 2.2, 1.15, 0.9, "#362f2b");
    // Pale creepy Art Deco masquerade mask & disheveled hair.
    ell(0.5, 0, 2.6, 2.6, "#2c1e1c");
    arc_fill(0.9, 0, 2.35, -1.3, 1.3, "#e8dfd0");
    // Dark eyeholes & crimson grin slash.
    ell(2.3, -0.75, 0.5, 0.42, "#140b0e");
    ell(2.3, 0.75, 0.5, 0.42, "#140b0e");
    restore();
}

// Top-down Rapture protagonist (Jack) in knit sweater & pistol ready.
fn player(x: f64, y: f64, angle: f64, dead: bool, recoil: f64) {
    if dead {
        radial_glow(x, y, 11.0, "rgba(255,48,64,0.38)", "rgba(255,48,64,0.0)");
        ell(x, y, 5.2, 5.2, "#241926");
        ring_w(x, y, 5.4, "#ff5064", 0.9);
        line_w(x - 3.2, y - 3.2, x + 3.2, y + 3.2, "#ff5d6c", 1.3);
        line_w(x - 3.2, y + 3.2, x + 3.2, y - 3.2, "#ff5d6c", 1.3);
        return;
    }
    radial_glow(x, y, 9.0, "rgba(110,192,255,0.24)", "rgba(110,192,255,0.0)");
    ell(x + 1.0, y + 1.4, 5.2, 4.6, "rgba(0,0,0,0.48)");
    save();
    translate(x, y);
    rotate(angle);
    // Warm cream/slate knit sweater shoulders & jacket lapels.
    ell(-0.6, 0, 3.6, 5.1, "#18293a");
    ell(-0.3, 0, 2.9, 4.3, "#508ac4");
    ell(-0.5, 0, 1.9, 3.0, "#7eb8f0");
    // Extended arm holding revolver/wrench.
    let kick = recoil * 1.4;
    line_w(1.0, 2.0, 4.5 - kick, 1.4, "#4073a6", 1.45);
    line_w(3.6 - kick, 1.4, 7.6 - kick, 1.2, "#232a33", 1.15);
    line_w(4.2 - kick, 1.3, 6.8 - kick, 1.2, "#d8b468", 0.45);
    // Head & hair.
    ell(0.4, 0, 2.4, 2.4, "#3b2a20");
    arc_fill(0.8, 0, 2.0, -1.25, 1.25, "#e8c4a2");
    restore();
}

export "first-shot-misses" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let warning = toggle("warning");
    let t = time % LOOP;
    let r = min(floor(t / ROUND), ROUNDS - 1.0) as i64;
    let u = t - r * ROUND;

    // Deaths so far from a first shot the player never saw coming.
    var nowhere = 0;
    for k in r {
        if killed(k, warning) && !seen(k) { nowhere += 1; }
    }
    let dies = killed(r, warning);
    if dies && !seen(r) && u >= FIRE { nowhere += 1; }

    let toward = FACE[r] + OFFSET[r];
    let sx = CX + RANGE * cos(toward);
    let sy = CY + 0.8 * RANGE * sin(toward);
    let to_player = atan2(CY - sy, CX - sx);

    // The player's facing: held until the shot, then turns toward the shooter.
    var face = FACE[r];
    if !dies && u > TURN {
        face += turn_between(FACE[r], toward) * ease_in_out(clamp((u - TURN) / 0.3, 0.0, 1.0));
    }

    var health = HEALTH[r];
    let hit = !warned(r, warning) && u >= FIRE;
    if hit { health = max(health - DAMAGE, 0.0); }

    // Rapture Art Deco underwater corridor 3D Blender diorama!
    draw_image("blender/rapture-hall.webp", 0, 0, W, H);

    // Subtle animated underwater ocean caustic light shimmer drifting in from the top & bottom windows.
    additive(true);
    for k in 3 {
        let wx = 26.0 + k * 54.0 + sin(time * 1.1 + k * 2.1) * 5.0;
        radial_glow(wx, 5.0, 22.0, "rgba(70,220,235,0.16)", "rgba(30,140,160,0.0)");
        radial_glow(wx - 4.0, 95.0, 22.0, "rgba(70,220,235,0.16)", "rgba(30,140,160,0.0)");
    }
    additive(false);
    // Moody Art Deco vignette depth.
    grad_rect(0, 0, W, 16, "rgba(2,12,16,0.45)", "rgba(2,12,16,0.0)", false);
    grad_rect(0, 84, W, 16, "rgba(2,12,16,0.0)", "rgba(2,12,16,0.48)", false);

    // The player's blue field of view cone: crisp translucent sector + Art Deco range arcs.
    arc_fill(CX, CY, 58, face - HALF_VIEW, face + HALF_VIEW, "rgba(86,184,255,0.16)");
    arc_fill(CX, CY, 26, face - HALF_VIEW, face + HALF_VIEW, "rgba(116,208,255,0.14)");
    arc_stroke(CX, CY, 58, face - HALF_VIEW, face + HALF_VIEW, "rgba(130,212,255,0.45)", 0.7);
    arc_stroke(CX, CY, 32, face - HALF_VIEW, face + HALF_VIEW, "rgba(130,212,255,0.22)", 0.45);
    line_w(CX, CY, CX + 58 * cos(face - HALF_VIEW), CY + 58 * sin(face - HALF_VIEW), "rgba(135,214,255,0.52)", 0.7);
    line_w(CX, CY, CX + 58 * cos(face + HALF_VIEW), CY + 58 * sin(face + HALF_VIEW), "rgba(135,214,255,0.52)", 0.7);

    // The Splicer fades in, stays until the player shoots back or the round ends.
    let alive = u < RETURN + 0.12 || dies;
    let show = clamp(u / 0.4, 0.0, 1.0) * (if dies { clamp((2.8 - u) / 0.4, 0.0, 1.0) } else { 1.0 });
    if alive && show > 0 {
        opacity(show);
        shooter(sx, sy, to_player, !seen(r));
        opacity(1);
        if u < FIRE && !seen(r) {
            let ly = max(19.0, sy - 13.0);
            round_rect(sx - 13.5, ly, 27.0, 5.4, 1.4, "rgba(28,8,14,0.88)");
            box(sx - 13.3, ly + 0.2, 26.6, 5.0, "rgba(255,112,128,0.55)");
            label("UNSEEN", sx, ly + 1.0, "#ffb8c0", 3.4, 1);
        }
    }

    // Blazing golden-amber first shot tracer streak & ricochet sparks!
    if u >= FIRE && u < FIRE + 0.52 {
        let side = if OFFSET[r] > 0 { 1.0 } else { -1.0 };
        var ex = CX;
        var ey = CY;
        let is_warn = warned(r, warning);
        if is_warn {
            ex = CX - sin(to_player) * 9 * side;
            ey = CY + cos(to_player) * 9 * side;
        }
        let mx = sx + cos(to_player) * 7.5;
        let my = sy + sin(to_player) * 7.5;
        let dx = ex - mx;
        let dy = ey - my;
        let reach = if is_warn { 2.15 } else { 1.0 };
        let k = clamp((u - FIRE) / 0.075, 0.0, 1.0);
        let fade = 1.0 - (u - FIRE) / 0.52;
        let tx = mx + dx * reach * k;
        let ty = my + dy * reach * k;

        additive(true);
        opacity(fade);
        // Blazing muzzle flare at Splicer's barrel.
        if u < FIRE + 0.16 {
            let mf = 1.0 - (u - FIRE) / 0.16;
            radial_glow(mx, my, 8.5 * mf + 2.0, "rgba(255,232,140,0.95)", "rgba(255,130,30,0.0)");
            for sp in 6 {
                let sa = to_player + (sp - 2.5) * 0.32;
                line_w(mx, my, mx + cos(sa) * 5.5 * mf, my + sin(sa) * 5.5 * mf, "#fff4b8", 0.6);
            }
        }
        // Layered glowing golden-amber tracer streak.
        line_w(mx, my, tx, ty, "rgba(255,152,32,0.55)", 3.2);
        line_w(mx, my, tx, ty, "#ffd24c", 1.5);
        line_w(mx, my, tx, ty, "#ffffff", 0.55);

        // Ricochet sparks at the missed graze / wall impact point!
        if is_warn && k > 0.7 {
            let sp_u = clamp((u - FIRE - 0.06) / 0.42, 0.0, 1.0);
            let rx = mx + dx * reach;
            let ry = my + dy * reach;
            radial_glow(rx, ry, 5.5 * (1.0 - sp_u) + 1.0, "rgba(255,220,110,0.85)", "rgba(255,120,20,0.0)");
            for s in 7 {
                let sa = to_player + PI + (s - 3) * 0.44;
                let sd = (3.5 + (s % 3) * 2.4) * sp_u;
                line_w(rx + cos(sa) * sd * 0.45, ry + sin(sa) * sd * 0.45,
                       rx + cos(sa) * sd, ry + sin(sa) * sd, "#ffe896", 0.65);
            }
            // Also a tiny near-miss air spark right as it whips past Jack!
            radial_glow(ex, ey, 4.0 * (1.0 - sp_u) + 0.5, "rgba(255,215,100,0.45)", "rgba(255,215,100,0.0)");
        }
        opacity(1);
        additive(false);
    }

    // Impact ring & damage / warning shot callout.
    if u >= FIRE + 0.07 && u < FIRE + 0.92 {
        let a = (u - FIRE - 0.07) / 0.85;
        opacity(1.0 - a);
        if hit {
            ring_w(CX, CY, 6 + 15 * a, "#ff4759", 1.2);
            round_rect(CX + 6.5, CY - 17.5 - 6 * a, 16.0, 6.2, 1.5, "rgba(42,8,14,0.88)");
            label("-35", CX + 14.5, CY - 16.4 - 6 * a, "#ff8b96", 4.6, 1);
        } else {
            ring_w(CX, CY, 8 + 11 * a, "#96e8ff", 0.85, 2.0, 1.8);
            let ly = CY - 19.0 - 4.0 * a;
            round_rect(CX - 23.0, ly, 46.0, 6.0, 1.6, "rgba(6,24,28,0.88)");
            box(CX - 22.8, ly + 0.2, 45.6, 5.6, "rgba(116,242,208,0.5)");
            label("WARNING SHOT", CX, ly + 1.1, "#7ef5d8", 3.9, 1);
        }
        opacity(1);
    }

    // Player's return fire & impact pop on the Splicer.
    let recoil = if !dies && u >= RETURN && u < RETURN + 0.14 { 1.0 - (u - RETURN) / 0.14 } else { 0.0 };
    if !dies && u >= RETURN && u < RETURN + 0.12 {
        let px0 = CX + 7.0 * cos(face);
        let py0 = CY + 7.0 * sin(face);
        additive(true);
        radial_glow(px0, py0, 6.5, "rgba(170,240,255,0.95)", "rgba(80,190,255,0.0)");
        line_w(px0, py0, sx, sy, "rgba(110,220,255,0.7)", 2.2);
        line_w(px0, py0, sx, sy, "#ffffff", 0.8);
        additive(false);
    }
    if !dies && u >= RETURN + 0.1 && u < RETURN + 0.45 {
        let a = (u - RETURN - 0.1) / 0.35;
        additive(true);
        opacity(1.0 - a);
        radial_glow(sx, sy, 8.0 * (1.0 - a) + 2.0, "rgba(255,235,170,0.85)", "rgba(255,150,60,0.0)");
        ring_w(sx, sy, 3.0 + 11.0 * a, "#fff2c6", 0.9);
        opacity(1);
        additive(false);
    }

    player(CX, CY, face, dies && u >= FIRE, recoil);
    if dies && u >= FIRE + 0.2 {
        round_rect(CX - 22.0, CY - 15.5, 44.0, 6.2, 1.6, "rgba(38,6,12,0.90)");
        box(CX - 21.8, CY - 15.3, 43.6, 5.8, "rgba(255,92,110,0.65)");
        label("FROM NOWHERE", CX, CY - 14.3, "#ff9aa5", 3.9, 1);
    }

    // Art Deco bronze-trimmed Health & Deaths From Nowhere HUD.
    deco_panel(3.0, 2.5, 58.0, 15.0);
    label("HEALTH", 7.0, 4.6, "#e6c782", 3.4);
    label_number(health, 0, 57.0, 4.6, if health > 40 { "#8cf0be" } else { "#ff7e8a" }, 3.4, 2);
    round_rect(7.0, 10.6, 50.0, 4.2, 1.2, "#12242c");
    let hw = 50.0 * health / 100.0;
    if hw > 0.5 {
        grad_rect(7.0, 10.8, hw, 3.8,
            if health > 40 { "#34d98e" } else { "#ff4759" },
            if health > 40 { "#1a9c64" } else { "#a81e30" }, false);
        rect(7.4, 11.0, max(0.0, hw - 0.8), 0.9, "rgba(255,255,255,0.28)");
    }
    box(7.0, 10.6, 50.0, 4.2, "rgba(214,174,98,0.45)");

    deco_panel(92.0, 2.5, 65.0, 15.0);
    label("DEATHS FROM NOWHERE", 96.0, 4.6, "#e6c782", 3.3);
    label_number(nowhere, 0, 153.0, 9.2, if nowhere > 0 { "#ff6070" } else { "#5ff2ac" }, 6.2, 2);
}
