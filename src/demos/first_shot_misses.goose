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

fn fan(x: f64, y: f64, angle: f64, half: f64, radius: f64, colour: const u8[:]) {
    for i in 10 {
        let a = angle - half + 2 * half * i / 10.0;
        let b = angle - half + 2 * half * (i + 1) / 10.0;
        quad(x, y, x, y, x + radius * cos(a), y + radius * sin(a),
             x + radius * cos(b), y + radius * sin(b), colour);
    }
}

fn shooter(x: f64, y: f64, angle: f64) {
    save();
    translate(x, y);
    rotate(angle);
    ell(0.8, 0.8, 5, 5, "rgba(0,0,0,0.35)");
    quad(-4.5, 0, 0, -4.5, 4.5, 0, 0, 4.5, "#ff5d6c");
    quad(-2.5, 0, 0, -2.5, 2.5, 0, 0, 2.5, "#8a2033");
    rect(2, -1, 6, 2, "#2a1d1a");
    restore();
}

fn player(x: f64, y: f64, angle: f64, dead: bool) {
    if dead {
        ell(x, y, 4.8, 4.8, "#4a4f78");
        line(x - 3, y - 3, x + 3, y + 3, RED);
        line(x - 3, y + 3, x + 3, y - 3, RED);
        return;
    }
    ell(x + 0.8, y + 0.8, 5, 5, "rgba(0,0,0,0.35)");
    ell(x, y, 4.8, 4.8, SKY);
    ell(x, y, 3.2, 3.2, "#9ec4ff");
    ell(x + 3.4 * cos(angle), y + 3.4 * sin(angle), 1.8, 1.8, INK);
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

    artwork("slate");
    // The field of view: the only place the player can see a shooter.
    fan(CX, CY, face, HALF_VIEW, 58, "rgba(111,168,255,0.16)");
    fan(CX, CY, face, HALF_VIEW, 20, "rgba(111,168,255,0.14)");

    // The shooter fades in, stays until the player shoots back or the round ends.
    let alive = u < RETURN + 0.12 || dies;
    let show = clamp(u / 0.4, 0.0, 1.0) * (if dies { clamp((2.8 - u) / 0.4, 0.0, 1.0) } else { 1.0 });
    if alive && show > 0 {
        opacity(show);
        shooter(sx, sy, to_player);
        opacity(1);
        if u < FIRE && !seen(r) { label("unseen", sx, sy - 11, "#ffb3bd", 4, 1); }
    }

    // The first shot. A warning shot is aimed beside the player, so it passes close and goes on.
    if u >= FIRE && u < FIRE + 0.5 {
        let side = if OFFSET[r] > 0 { 1.0 } else { -1.0 };
        var ex = CX;
        var ey = CY;
        if warned(r, warning) {
            ex = CX - sin(to_player) * 9 * side;
            ey = CY + cos(to_player) * 9 * side;
        }
        let dx = ex - sx;
        let dy = ey - sy;
        let reach = if warned(r, warning) { 2.2 } else { 1.0 };
        let k = clamp((u - FIRE) / 0.08, 0.0, 1.0);
        opacity(1 - (u - FIRE) / 0.5);
        let tx = sx + dx * reach * k;
        let ty = sy + dy * reach * k;
        line(sx, sy, tx, ty, SUN);
        line(sx + 1, sy, tx + 1, ty, SUN);
        line(sx, sy, tx, ty, WHITE);
        opacity(1);
    }
    // What the player feels: a flash and a damage number, or the whoosh of a near miss.
    if u >= FIRE + 0.07 && u < FIRE + 0.9 {
        let a = (u - FIRE - 0.07) / 0.83;
        opacity(1 - a);
        if hit {
            ring(CX, CY, 6 + 14 * a, RED);
            label("-35", CX + 7, CY - 16 - 6 * a, "#ff8f9b", 5, 0);
        } else {
            ring(CX, CY, 8 + 10 * a, "#c8e6ff", 2, 2);
            label("warning shot", CX, CY - 17 - 4 * a, MINT, 4.5, 1);
        }
        opacity(1);
    }
    // The player shoots back, and the shooter pops.
    if !dies && u >= RETURN && u < RETURN + 0.1 {
        line(CX + 5 * cos(face), CY + 5 * sin(face), sx, sy, WHITE);
    }
    if !dies && u >= RETURN + 0.1 && u < RETURN + 0.45 {
        let a = (u - RETURN - 0.1) / 0.35;
        opacity(1 - a);
        ring(sx, sy, 3 + 9 * a, WHITE);
        opacity(1);
    }
    player(CX, CY, face, dies && u >= FIRE);
    if dies && u >= FIRE + 0.2 { label("from nowhere", CX, CY - 12, "#ff8f9b", 4.5, 1); }

    // Health bar and the count of deaths that came from nowhere.
    rect(3, 3, 54, 14, "rgba(14,15,38,0.85)");
    label("HEALTH", 6, 5, "#9aa0c8", 3.5);
    rect(6, 11, 48, 3.5, "#2a2f55");
    rect(6, 11, 48 * health / 100.0, 3.5, if health > 40 { MOSS } else { RED });
    rect(96, 3, 61, 14, "rgba(14,15,38,0.85)");
    label("DEATHS FROM NOWHERE", 99, 5, "#9aa0c8", 3.5);
    label_number(nowhere, 0, 154, 9.5, if nowhere > 0 { RED } else { MOSS }, 6, 2);
}
