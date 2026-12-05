namespace active_reload_lesson;
import stage;
import kit;
import std;
import math;

// A reload is dead time. Active reload puts a skill check in it: a marker sweeps along a bar,
// and pressing the button while it is inside the zone finishes the reload early.

let LOOP = 12.0;
let FY = 70.0;        // the floor line
let MAG = 6;          // bullets per magazine
let RELOAD = 1.5;     // seconds for a plain reload
let JAM = 1.9;        // seconds a jam locks the gun
let ZONE_AT = 0.62;   // where the zone is centred along the bar
let BAR_X = 6.0;
let BAR_W = 66.0;
let TARGET_X = 126.0;

struct Bullet { x: f64 = 0, on: bool = false, big: bool = false }

struct World {
    mode: i64 = 0,           // 0 ready, 1 reloading, 2 jammed
    ammo: i64 = 6,
    t: f64 = 0,              // seconds into the reload or jam
    cd: f64 = 0,             // seconds until the next shot
    big_mag: bool = false,   // this magazine hits twice as hard
    reloads: i64 = 0,
    tog: bool = false,
    msg: i64 = 0,            // 1 active, 2 perfect, 3 jam
    msg_t: f64 = 0,
    kick: f64 = 0,
    hp: f64 = 100,
    flash: f64 = 0,
    kills: i64 = 0,
    shots: Bullet[12] = [Bullet {}; 12],
    head: i64 = 0,
    marks: f64 = -1,         // where the last press landed on the bar
}
var w = World {};
var active = true;
var zone = 0.16;

fn perfect_width() -> f64 { return max(0.02, zone * 0.25); }

// The autopilot holds the trigger, then hits the zone, hits the tiny gold zone,
// presses too early, and hits the zone again, on a repeating cycle of four reloads.
fn replay(world: World) -> Input {
    if world.mode == 0 {
        if world.ammo > 0 { return Input { action: true }; }
        return Input { action: world.tog };
    }
    if world.mode == 2 { return Input {}; }
    let p = world.t / RELOAD;
    let lap = world.reloads % 4;
    var at = ZONE_AT;
    if lap == 1 { at = ZONE_AT; }
    if lap == 2 { at = 0.2; }
    if lap == 3 { at = ZONE_AT - zone * 0.3; }
    return Input { action: p >= at };
}

fn shoot() {
    w.shots[w.head] = Bullet { 20, true, w.big_mag };
    w.head = (w.head + 1) % 12;
    w.ammo -= 1;
    w.cd = 0.13;
    w.kick = 1;
}

fn finish(msg: i64) {
    w.mode = 0;
    w.ammo = MAG;
    w.cd = 0.15;
    w.msg = msg;
    w.msg_t = 0.9;
}

fn step(ctrl: Pad) {
    w.tog = !w.tog;
    w.cd -= STEP;
    w.kick = max(0.0, w.kick - 6 * STEP);
    w.msg_t = max(0.0, w.msg_t - STEP);
    w.flash = max(0.0, w.flash - STEP);

    if w.mode == 0 && ctrl.action {
        if w.ammo > 0 && w.cd <= 0 {
            shoot();
        } else if w.ammo == 0 && ctrl.action_pressed {
            w.mode = 1;
            w.t = 0;
            w.marks = -1;
            w.big_mag = false;
            w.reloads += 1;
        }
    } else if w.mode == 1 {
        let p = w.t / RELOAD;
        if active && ctrl.action_pressed && w.t > 0.1 {
            w.marks = p;
            let lo = ZONE_AT - zone / 2;
            if p >= lo && p <= lo + zone {
                // Inside the zone: done now. A press inside the gold strip also boosts the mag.
                let gold = abs(p - ZONE_AT) <= perfect_width() / 2;
                w.big_mag = gold;
                finish(if gold { 2 } else { 1 });
            } else {
                w.mode = 2;
                w.t = 0;
                w.msg = 3;
                w.msg_t = 0.9;
            }
        } else {
            w.t += STEP;
            if w.t >= RELOAD { finish(0); }
        }
    } else if w.mode == 2 {
        w.t += STEP;
        if w.t >= JAM { finish(0); }
    }

    for i in 12 {
        if w.shots[i].on {
            w.shots[i].x += 300 * STEP;
            if w.shots[i].x >= TARGET_X - 8 {
                w.hp -= if w.shots[i].big { 20.0 } else { 10.0 };
                w.shots[i].on = false;
                w.flash = 0.07;
                if w.hp <= 0 {
                    w.hp = 100;
                    w.kills += 1;
                }
            }
        }
    }
}

fn draw_bar() {
    let y = 36.0;
    rect(BAR_X - 1, y - 1, BAR_W + 2, 9, "#000000b0");
    rect(BAR_X, y, BAR_W, 7, if w.mode == 2 { "#4a1f2a" } else { "#2a2f48" });
    if w.mode == 1 && active {
        // The zone, and the tiny gold strip inside it.
        let zx = BAR_X + (ZONE_AT - zone / 2) * BAR_W;
        rect(zx, y, zone * BAR_W, 7, MOSS);
        rect(BAR_X + (ZONE_AT - perfect_width() / 2) * BAR_W, y, perfect_width() * BAR_W, 7, SUN);
    }
    if w.mode == 1 {
        let p = clamp(w.t / RELOAD, 0.0, 1.0);
        if active {
            rect(BAR_X + p * BAR_W - 1, y - 3, 2, 13, WHITE);
        } else {
            rect(BAR_X, y, p * BAR_W, 7, SKY);
        }
    }
    if w.mode == 2 {
        let p = clamp(w.t / JAM, 0.0, 1.0);
        rect(BAR_X, y, (1 - p) * BAR_W, 7, RED);
        if w.marks >= 0 { rect(BAR_X + w.marks * BAR_W - 1, y - 3, 2, 13, WHITE); }
    }
}

fn draw_ammo() {
    for i in MAG {
        let full = i < w.ammo;
        rect(BAR_X + i * 9, 38, 7, 5, if full { (if w.big_mag { SUN } else { "#e8e0c0" }) } else { "#2a2f48" });
    }
}

export "active-reload" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    active = toggle("active");
    zone = number_control("zone", 0.16);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)));
    }

    rect(0, 0, 160, 100, "#10121f");
    for i in 5 {
        rect(14 + i * 34, 30, 9, FY - 30, "#171a2e");
        rect(14 + i * 34, 30, 9, 2, "#262b48");
    }
    rect(0, FY, 160, 30, "#232842");
    rect(0, FY, 160, 2, "#40466a");

    // The target dummy.
    let tc = if w.flash > 0 { WHITE } else { "#e0556b" };
    rect(TARGET_X - 7, FY - 22, 14, 22, tc);
    rect(TARGET_X - 5, FY - 17, 3, 3, INK);
    rect(TARGET_X - 12, FY - 36, 24, 3, "#00000090");
    rect(TARGET_X - 12, FY - 36, 24 * w.hp / 100, 3, RED);

    // The shooter: a round blob with a gun that kicks back.
    let kick = w.kick * 2.5;
    ell(30, FY + 1, 11, 2.5, "#0a0a14");
    rect(24, FY - 8, 4, 8, "#3a4a9a");
    rect(31, FY - 8, 4, 8, "#3a4a9a");
    ell(30 - kick, FY - 14, 8, 8, SKY);
    rect(31 - kick, FY - 18, 3, 2, INK);
    rect(32 - kick, FY - 13, 16, 4, "#cfd3ee");
    rect(38 - kick, FY - 9, 4, 5, "#8d93b8");
    if w.mode == 0 && w.cd > 0.1 { rect(49 - kick, FY - 14, 4, 6, "#ffd447"); }

    for i in 12 {
        let b = w.shots[i];
        if b.on {
            if b.big {
                rect(b.x - 5, FY - 13, 9, 3, "#ffb020");
                rect(b.x - 1, FY - 13, 5, 3, WHITE);
            } else {
                rect(b.x - 4, FY - 12.5, 6, 2, "#ffe9a8");
            }
        }
    }

    if w.mode == 0 { draw_ammo(); } else { draw_bar(); }

    if w.msg_t > 0 {
        var text: const u8[:] = "";
        var col = MOSS;
        if w.msg == 1 { text = "ACTIVE"; }
        if w.msg == 2 { text = "PERFECT"; col = SUN; }
        if w.msg == 3 { text = "JAMMED"; col = RED; }
        if w.msg > 0 { label(text, BAR_X + BAR_W / 2, 22 - (0.9 - w.msg_t) * 4, col, 6, 1); }
    }

    label("KILLS", 154, 4, "#8d93b8", 4, 2);
    label_number(w.kills, 0, 154, 10, WHITE, 6, 2);
    signal_jump(clock.prev.jump);
}
