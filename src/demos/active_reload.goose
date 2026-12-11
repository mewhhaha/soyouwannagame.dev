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
    let shake = if w.mode == 2 && w.t < 0.28 { sin(w.t * 85.0) * 1.4 } else { 0.0 };
    let bx = BAR_X + shake;
    let y = 31.0;

    // Iconic Gears of War dark tactical HUD plate & silver-white active reload rail.
    opacity(0.86);
    round_rect(bx - 2.5, y - 5.5, BAR_W + 5.0, 17.5, 2.2, "#090c12");
    opacity(1.0);
    box(bx - 2.5, y - 5.5, BAR_W + 5.0, 17.5, if w.mode == 2 { "#b8303e" } else { "#768294" });
    label(if w.mode == 2 { "WEAPON JAMMED" } else if active { "ACTIVE RELOAD" } else { "RELOADING" }, bx, y - 4.4, if w.mode == 2 { "#ff6975" } else { "#c5cedb" }, 3.2);

    // Metallic reload trough.
    round_rect(bx, y + 1.0, BAR_W, 7.2, 1.2, if w.mode == 2 { "#38121a" } else { "#1a202c" });

    if w.mode == 1 && active {
        // Active zone (silver-emerald sweet zone) + blazing gold perfect strip in the center.
        let zx = bx + (ZONE_AT - zone / 2) * BAR_W;
        let zw = zone * BAR_W;
        grad_rect(zx, y + 1.0, zw, 7.2, "#4fe09f", "#279969");
        rect(zx, y + 1.0, zw, 1.2, "#d4ffec");
        let px = bx + (ZONE_AT - perfect_width() / 2) * BAR_W;
        let pw = perfect_width() * BAR_W;
        grad_rect(px, y + 0.5, pw, 8.2, "#fff29c", "#f5b822");
        rect(px, y + 0.5, pw, 1.5, "#ffffff");
    }

    if w.mode == 1 {
        let p = clamp(w.t / RELOAD, 0.0, 1.0);
        if active {
            let mx = bx + p * BAR_W;
            additive(true);
            opacity(0.6);
            radial_glow(mx, y + 4.6, 5.5, "#ffffff", "#00000000");
            additive(false);
            opacity(1.0);
            rect(mx - 1.1, y - 1.5, 2.2, 12.2, "#ffffff");
            tri(mx - 2.2, y - 2.6, mx + 2.2, y - 2.6, mx, y - 0.6, "#ffe46b");
            tri(mx - 2.2, y + 11.8, mx + 2.2, y + 11.8, mx, y + 9.8, "#ffe46b");
        } else {
            grad_rect(bx, y + 1.0, p * BAR_W, 7.2, "#9ec2f5", "#4c78ba");
        }
    }

    if w.mode == 2 {
        let p = clamp(w.t / JAM, 0.0, 1.0);
        grad_rect(bx, y + 1.0, (1.0 - p) * BAR_W, 7.2, "#ff4d5a", "#9e1925");
        if w.marks >= 0 {
            let mx = bx + w.marks * BAR_W;
            rect(mx - 1.0, y - 1.2, 2.0, 11.6, "#ffccd0");
        }
    }
    box(bx, y + 1.0, BAR_W, 7.2, "#99a6b8");
}

fn draw_ammo() {
    let y = 31.0;
    opacity(0.86);
    round_rect(BAR_X - 2.5, y - 5.5, BAR_W + 5.0, 17.5, 2.2, "#090c12");
    opacity(1.0);
    box(BAR_X - 2.5, y - 5.5, BAR_W + 5.0, 17.5, if w.big_mag { "#f5c542" } else { "#5d6878" });
    label(if w.big_mag { "ACTIVE BOOST x2" } else { "LANCER MAG" }, BAR_X, y - 4.4, if w.big_mag { "#ffd859" } else { "#aeb8c7" }, 3.2);

    for i in MAG {
        let full = i < w.ammo;
        let cx = BAR_X + i * 10.6;
        if full {
            let col = if w.big_mag { "#ffd647" } else { "#e6dec8" };
            let tip = if w.big_mag { "#ffffff" } else { "#d49a52" };
            if w.big_mag {
                additive(true);
                opacity(0.35);
                radial_glow(cx + 3.5, y + 4.8, 5.2, "#ffd447", "#00000000");
                additive(false);
                opacity(1.0);
            }
            round_rect(cx, y + 1.4, 7.2, 6.8, 1.0, col);
            rect(cx + 0.6, y + 1.4, 2.0, 6.8, tip);
        } else {
            round_rect(cx, y + 1.4, 7.2, 6.8, 1.0, "#1c222e");
            box(cx, y + 1.4, 7.2, 6.8, "#333c4d");
        }
    }
}

fn draw_cover_wall() {
    // Weathered concrete chest-high Gears cover barricade right in front of the COG soldier.
    let cx = 38.0;
    let cw = 12.0;
    let ch = 14.5;
    let cy = FY - ch;
    opacity(0.5);
    quad(cx + cw, FY, cx + cw + 7.0, FY + 3.0, cx - 2.0, FY + 3.0, cx, FY, "#06080d");
    opacity(1.0);
    // Concrete monolith with chipped top edge and battle pockmarks.
    grad_rect(cx, cy, cw, ch, "#6e7378", "#3e4247");
    quad(cx, cy, cx + cw, cy, cx + cw - 1.2, cy + 2.4, cx + 1.2, cy + 2.4, "#92989e");
    // Chipped corner notch & bullet holes.
    tri(cx + cw - 2.6, cy, cx + cw, cy, cx + cw, cy + 2.6, "#14181f");
    ell(cx + 4.0, cy + 6.2, 1.1, 0.9, "#2a2d33");
    ell(cx + 8.5, cy + 9.5, 1.3, 1.0, "#24272c");
    line_w(cx + 2.0, cy + 3.5, cx + 6.5, cy + 12.0, "#2a2d33", 0.55);
    box(cx, cy, cw, ch, "#23262b");
    // Sandbag reinforcement stacked at the foot of the wall.
    round_rect(cx + cw - 1.5, FY - 4.2, 6.2, 4.2, 1.8, "#7d715c");
    round_rect(cx + cw - 1.0, FY - 7.5, 5.2, 3.6, 1.6, "#8c7f68");
    line_w(cx + cw - 1.0, FY - 4.0, cx + cw + 4.4, FY - 4.0, "#3b352a", 0.6);
}

fn draw_cog_soldier(kick: f64) {
    let sx = 28.0;
    // Contact shadow.
    opacity(0.6);
    ell(sx, FY + 1.2, 11.5, 2.4, "#06080d");
    opacity(1.0);

    // Armored COG greaves & combat boots.
    round_rect(sx - 6.8, FY - 9.5, 5.2, 9.5, 1.2, "#243042");
    round_rect(sx + 0.6, FY - 9.5, 5.2, 9.5, 1.2, "#1c2536");
    rect(sx - 6.6, FY - 6.0, 4.8, 2.2, "#40526e");
    rect(sx + 0.8, FY - 6.0, 4.8, 2.2, "#35455e");

    // Heavy COG chestplate & shoulder pauldrons.
    let bx = sx - kick * 0.8;
    quad(bx - 7.5, FY - 21.5, bx + 6.5, FY - 21.5, bx + 5.5, FY - 9.0, bx - 6.5, FY - 9.0, "#2d3b52");
    quad(bx - 5.0, FY - 20.5, bx + 4.5, FY - 20.5, bx + 3.8, FY - 12.0, bx - 4.2, FY - 12.0, "#415575");
    // Iconic luminous cyan COG armor lights!
    rect(bx - 1.5, FY - 18.2, 2.2, 1.4, "#38ecff");
    rect(bx - 5.2, FY - 16.0, 1.5, 2.2, "#2ad4f0");
    // Bulky shoulder pauldron.
    ell(bx - 4.5, FY - 19.2, 4.8, 3.8, "#384a66");
    ring_w(bx - 4.5, FY - 19.2, 4.5, "#151c29", 0.8);

    // COG Combat Helmet & glowing cyan visor.
    ell(bx + 0.5, FY - 25.0, 4.8, 4.6, "#34445e");
    ring_w(bx + 0.5, FY - 25.0, 4.8, "#141a26", 0.8);
    quad(bx + 1.5, FY - 26.2, bx + 5.6, FY - 25.6, bx + 5.2, FY - 23.6, bx + 1.2, FY - 24.0, "#4cf2ff");

    // Iconic Gears Lancer Rifle with chainsaw bayonet braced over the chest-high cover!
    let gx = bx + 1.5 - kick * 1.4;
    let gy = FY - 18.0;
    // Stock & heavy gunmetal receiver.
    round_rect(gx - 2.0, gy, 21.5, 4.8, 0.8, "#2b323d");
    rect(gx + 1.0, gy + 0.6, 15.5, 1.4, "#576273");
    // Magazine & grip.
    quad(gx + 6.0, gy + 4.5, gx + 9.2, gy + 4.5, gx + 10.2, gy + 8.5, gx + 7.0, gy + 8.5, if w.big_mag { "#e0a92b" } else { "#444d5c" });
    // Chainsaw bayonet serrated blade under the barrel!
    rect(gx + 11.0, gy + 4.6, 9.5, 2.1, "#9aa6b8");
    for t in 5 {
        tri(gx + 11.8 + t * 1.8, gy + 6.7, gx + 13.0 + t * 1.8, gy + 6.7, gx + 12.4 + t * 1.8, gy + 7.7, "#dce4f0");
    }
    // Glowing active-boost stripe along receiver.
    rect(gx + 2.5, gy + 2.6, 8.0, 1.0, if w.mode == 2 { "#ff3b47" } else if w.big_mag { "#ffd84d" } else { "#3ce8ff" });

    // Smoke puffs rising from jammed Lancer!
    if w.mode == 2 {
        let sm = (w.t * 3.0) % 1.0;
        opacity(0.55 * (1.0 - sm));
        ell(gx + 14.0 + sm * 3.0, gy - 2.0 - sm * 8.0, 2.5 + sm * 2.5, 2.0 + sm * 2.0, "#b8bec9");
        opacity(1.0);
    }

    // Blazing muzzle flash burst when firing!
    if w.mode == 0 && w.cd > 0.095 {
        let mx = gx + 21.0;
        let my = gy + 2.0;
        let big = if w.big_mag { 1.45 } else { 1.0 };
        additive(true);
        opacity(0.85);
        radial_glow(mx + 2.0, my, 10.0 * big, if w.big_mag { "#ffe875" } else { "#ffb84d" }, "#ff4d0000");
        tri(mx - 1.0, my - 3.2 * big, mx + 10.5 * big, my, mx - 1.0, my + 3.2 * big, "#ffae2b");
        tri(mx - 0.5, my - 1.8 * big, mx + 7.0 * big, my, mx - 0.5, my + 1.8 * big, "#ffffff");
        additive(false);
        opacity(1.0);
    }
}

fn draw_locust() {
    let tx = TARGET_X;
    let fl = w.flash > 0;
    // Contact shadow.
    opacity(0.6);
    ell(tx, FY + 1.2, 12.0, 2.5, "#06080d");
    opacity(1.0);

    let armor = if fl { WHITE } else { "#5e252a" };
    let skin = if fl { WHITE } else { "#756e64" };
    let trim = if fl { WHITE } else { "#2c282b" };

    // Heavy armored Locust legs.
    round_rect(tx - 6.5, FY - 10.5, 5.4, 10.5, 1.4, trim);
    round_rect(tx + 1.5, FY - 10.5, 5.4, 10.5, 1.4, trim);
    // Hulking armored torso & spiked crimson pauldrons.
    quad(tx - 9.0, FY - 24.0, tx + 9.0, FY - 24.0, tx + 7.0, FY - 9.5, tx - 7.0, FY - 9.5, armor);
    quad(tx - 6.5, FY - 22.5, tx + 6.5, FY - 22.5, tx + 5.0, FY - 12.0, tx - 5.0, FY - 12.0, skin);
    ell(tx - 8.2, FY - 21.5, 4.4, 3.8, armor);
    ell(tx + 8.2, FY - 21.5, 4.4, 3.8, armor);
    tri(tx - 10.5, FY - 23.5, tx - 7.0, FY - 24.5, tx - 12.5, FY - 27.5, trim);
    tri(tx + 10.5, FY - 23.5, tx + 7.0, FY - 24.5, tx + 12.5, FY - 27.5, trim);
    // Locust head & glowing amber-crimson goggles.
    ell(tx - 1.0, FY - 27.2, 5.2, 4.8, skin);
    ring_w(tx - 1.0, FY - 27.2, 5.2, "#171416", 0.8);
    rect(tx - 5.4, FY - 28.5, 6.2, 2.2, "#1f181a");
    ell(tx - 4.0, FY - 27.4, 1.1, 1.0, if fl { WHITE } else { "#ff5c38" });
    ell(tx - 1.2, FY - 27.4, 1.1, 1.0, if fl { WHITE } else { "#ff5c38" });
    // Hammerburst rifle aimed left.
    rect(tx - 17.0, FY - 18.0, 14.0, 3.4, "#24262b");
    rect(tx - 15.0, FY - 17.4, 9.0, 1.1, "#4c5059");

    // Impact sparks when hit!
    if fl {
        additive(true);
        opacity(0.9);
        radial_glow(tx - 8.0, FY - 16.5, 8.5, "#ffe48f", "#ff4a1a00");
        for k in 5 {
            let ang = 2.1 + k * 0.55;
            line_w(tx - 8.0, FY - 16.5, tx - 8.0 + cos(ang) * 8.0, FY - 16.5 + sin(ang) * 8.0, "#fff2b3", 0.9);
        }
        additive(false);
        opacity(1.0);
    }

    // Crisp Locust health bar.
    opacity(0.84);
    round_rect(tx - 14.5, FY - 39.5, 29.0, 5.2, 1.2, "#0a0c10");
    opacity(1.0);
    rect(tx - 13.5, FY - 38.5, 27.0, 3.2, "#2b1418");
    grad_rect(tx - 13.5, FY - 38.5, 27.0 * clamp(w.hp / 100.0, 0.0, 1.0), 3.2, "#e83846", "#961722");
    box(tx - 14.5, FY - 39.5, 29.0, 5.2, "#6b4348");
}

export "active-reload" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    active = toggle("active");
    zone = number_control("zone", 0.16);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)));
    }

    // Gritty warzone backdrop darkened slightly for crisp foreground readability.
    rect(0.0, 0.0, 160.0, 100.0, "#12151a");
    draw_image("bg/fps-battlefield.webp", 0.0, 0.0, 160.0, 100.0);
    opacity(0.36);
    grad_rect(0.0, 0.0, 160.0, 100.0, "#0b0f17", "#14171c");
    opacity(1.0);

    // Subtle drifting battlefield ash & sparks.
    for i in 12 {
        let ax = ((i * 31.0 - time * (6.0 + (i % 3) * 3.0)) % 160.0 + 160.0) % 160.0;
        let ay = 14.0 + ((i * 19.0 + sin(time + i) * 5.0) % 52.0);
        opacity(0.45);
        ell(ax, ay, 0.7, 0.5, if i % 4 == 0 { "#ff9442" } else { "#a8b0bc" });
    }
    opacity(1.0);

    // Gritty cobblestone / asphalt warzone floor at FY = 70.
    opacity(0.84);
    grad_rect(0.0, FY, 160.0, 30.0, "#242830", "#101217");
    opacity(1.0);
    line_w(0.0, FY, 160.0, FY, "#5d6470", 1.1);
    for i in 9 {
        round_rect(8.0 + i * 18.0, FY + 6.0 + (i % 3) * 5.0, 5.0 + (i % 2) * 3.0, 1.8, 0.6, "#323742");
    }

    draw_locust();
    let kick = w.kick * 2.5;
    draw_cog_soldier(kick);
    draw_cover_wall();

    // Kinetic Lancer tracer bursts mapped cleanly from rifle muzzle to Locust target!
    additive(true);
    for i in 12 {
        let b = w.shots[i];
        if b.on {
            let u = clamp((b.x - 20.0) / (TARGET_X - 28.0), 0.0, 1.0);
            let vx = 49.0 + u * (TARGET_X - 58.0);
            let vy = FY - 16.0;
            if b.big {
                line_w(vx - 11.0, vy, vx + 3.0, vy, "#ff991a", 3.2);
                line_w(vx - 6.0, vy, vx + 3.5, vy, "#fff7cc", 1.3);
            } else {
                line_w(vx - 8.0, vy, vx + 2.0, vy, "#ffcb59", 2.0);
                line_w(vx - 4.0, vy, vx + 2.2, vy, "#ffffff", 0.85);
            }
        }
    }
    additive(false);

    if w.mode == 0 { draw_ammo(); } else { draw_bar(); }

    // Crisp pill-backed ACTIVE / PERFECT / JAMMED callout feedback.
    if w.msg_t > 0 && w.msg > 0 {
        var text: const u8[:] = "";
        var col = "#5be8a6";
        var border = "#39b57d";
        if w.msg == 1 { text = "ACTIVE!"; }
        if w.msg == 2 { text = "PERFECT!"; col = "#ffe159"; border = "#f5b822"; }
        if w.msg == 3 { text = "JAMMED!"; col = "#ff5c68"; border = "#d92b3a"; }
        let my = 15.0 - (0.9 - w.msg_t) * 4.0;
        let cx = BAR_X + BAR_W / 2.0;
        opacity(min(1.0, w.msg_t * 2.2) * 0.86);
        round_rect(cx - 24.0, my - 1.5, 48.0, 9.5, 2.2, "#090c12");
        opacity(min(1.0, w.msg_t * 2.2));
        box(cx - 24.0, my - 1.5, 48.0, 9.5, border);
        label(text, cx, my + 0.6, col, 5.6, 1.0);
        opacity(1.0);
    }

    // Top-right KILLS tactical badge.
    opacity(0.84);
    round_rect(121.0, 3.0, 35.0, 12.5, 2.2, "#090c12");
    opacity(1.0);
    box(121.0, 3.0, 35.0, 12.5, "#677282");
    label("KILLS", 152.5, 4.5, "#a6b1c2", 3.6, 2.0);
    label_number(w.kills, 0, 152.5, 8.8, WHITE, 5.8, 2.0);

    signal_jump(clock.prev.jump);
}
