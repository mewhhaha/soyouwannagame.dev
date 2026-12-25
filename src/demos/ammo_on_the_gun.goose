namespace ammo_on_the_gun_lesson;
import stage;
import kit;
import wayfarer;
import std;
import math;

// The gun carries its own counter. The magazine is clear, so the rounds inside are the number,
// and a small screen on the back says the same thing in digits.

let LOOP = 15.0;
let EX = 26.0;
let EY = 50.0;
let EZ = 15.0;
let GAP = 0.23;          // seconds between shots
let RELOAD = 1.5;

let SPOTS = [[76.0, 26.0], [92.0, 47.0], [80.0, 70.0], [112.0, 34.0], [114.0, 62.0]];

struct Target { up: f64 = 0, live: bool = false, fell: f64 = -9, wait: f64 = 0 }

struct World {
    aim: f64 = 0, tip: f64 = 0.06,
    ammo: i64 = 12,
    slide: f64 = 0,          // how far the rounds still have to move up to the chamber
    shot: f64 = -9, dry: f64 = -9, reload: f64 = -9,
    tx: f64 = 0, ty: f64 = 0, tz: f64 = 0,
    targets: Target[5] = [Target {}; 5],
    next: i64 = 0, clock: f64 = 0.3, seed: i64 = 3, pull: f64 = 0,
    hits: i64 = 0,
}
var w = World {};

fn heading_to(i: i64) -> f64 { return atan2(SPOTS[i][1] - EY, SPOTS[i][0] - EX); }
fn tip_to(i: i64) -> f64 { return atan2(EZ - 10, hypot(SPOTS[i][1] - EY, SPOTS[i][0] - EX)); }

// Nobody playing: aim at whoever is up and shoot. Someone who can see the rounds reloads in a
// quiet moment. Someone who can't pulls the trigger until it clicks.
fn replay(sees: bool) -> Input {
    var best = -1;
    var gap = 9.0;
    for i in 5 {
        if w.targets[i].live && w.targets[i].up > 0.5 {
            let d = abs(heading_to(i) - w.aim);
            if d < gap { gap = d; best = i; }
        }
    }
    let now = sim_time();
    var out = Input {};
    if now - w.reload < RELOAD { return out; }
    if (sees && w.ammo <= 2) || (now - w.dry > 0.75 && now - w.dry < 0.85) { out.jump = true; return out; }
    if best >= 0 {
        out.x = clamp((heading_to(best) - w.aim) * 14, -1, 1);
        out.y = clamp((tip_to(best) - w.tip) * 14, -1, 1);
        if gap < 0.05 && now - w.shot > GAP + 0.03 && now - w.dry > 0.3 { out.action = true; }
    }
    return out;
}

fn step(ctrl: Pad, size: i64) {
    let now = sim_time();
    w.aim = clamp(w.aim + ctrl.x * 1.3 * STEP, -0.62, 0.62);
    w.tip = clamp(w.tip + ctrl.y * 0.7 * STEP, -0.12, 0.25);
    w.slide = settle(w.slide, 0, 22, STEP);
    w.clock -= STEP;
    if w.clock <= 0 {
        // One target after another, each in a new place.
        w.seed = (w.seed * 1103515245 + 12345) % 2147483648;
        let i = (w.seed / 65536) % 5;
        if !w.targets[i].live && now - w.targets[i].fell > 0.6 {
            w.targets[i] = Target { up: 0, live: true, fell: -9, wait: 2.6 };
            w.clock = 0.62;
        }
    }
    for i in 5 {
        var t .= w.targets[i];
        if t.live { t.wait -= STEP; if t.wait < 0 { t.live = false; } }
        t.up = settle(t.up, if t.live { 1.0 } else { 0.0 }, if t.live { 12.0 } else { 7.0 }, STEP);
    }
    let loading = now - w.reload < RELOAD;
    if ctrl.jump_pressed && !loading && w.ammo < size { w.reload = now; }
    if loading && now + STEP - w.reload >= RELOAD * 0.62 && w.ammo < size { w.ammo = size; w.slide = 0.6; }
    if ctrl.action && !(now - w.reload < RELOAD) && now - w.shot > GAP {
        if w.ammo > 0 {
            w.ammo -= 1;
            w.slide += 1;
            w.shot = now;
            w.tx = EX + 110 * cos(w.aim);
            w.ty = EY + 110 * sin(w.aim);
            w.tz = EZ - 110 * tan(w.tip);
            for i in 5 {
                var t .= w.targets[i];
                if t.live && abs(heading_to(i) - w.aim) < 0.075 && abs(tip_to(i) - w.tip) < 0.11 {
                    t.live = false;
                    t.fell = now;
                    w.hits += 1;
                    w.tx = SPOTS[i][0]; w.ty = SPOTS[i][1]; w.tz = 10;
                }
            }
        } else if ctrl.action_pressed || now - w.dry > 0.45 {
            w.dry = now;
        }
    }
}

// ---- the shooting gallery ----

fn gallery(t: f64) {
    for i in 12 {
        for j in 9 {
            let v = scenic_seed((i * 11 + j) as f64);
            shape3(ROUND, 28 + i * 12.0, 2 + j * 12.0, -1.5, 11.6, 11.6, 3, if v < 0.4 { "#d98b5a" } else if v < 0.75 { "#e39a62" } else { "#c97c55" }, GRAIN);
        }
    }
    // The back wall, striped like a fairground tent, with a row of bulbs.
    for j in 15 {
        shape3(ROUND, 146, -34 + j * 12.0, 28, 4, 12.2, 60, if j % 2 == 0 { "#f4e6cf" } else { "#e4574f" }, GRAIN);
        shape3(WEDGE, 141, -34 + j * 12.0, 53, 6, 12, 10, if j % 2 == 0 { "#e4574f" } else { "#fff3da" });
        shape3(BALL, 139, -28 + j * 12.0, 47, 2, 2, 2, if ((t * 3) as i64 + j) % 3 == 0 { "#fff2a8" } else { "#ffb347" }, NEON);
    }
    shape3(ROUND, 143, 50, 59, 8, 190, 5, "#3b4a86");
    // Shelves of prizes.
    for s in 2 {
        let y = 4 + s * 92.0;
        shape3(ROUND, 104, y, 8, 60, 7, 2, "#3b4a86", GRAIN);
        shape3(ROUND, 104, y, 20, 60, 7, 2, "#3b4a86", GRAIN);
        for k in 7 {
            let c = ["#4fd0c8", "#ffd23c", "#ff7fa8", "#8f7cf0"][(k + s) % 4];
            push3(78 + k * 8.6, y, if k % 2 == 0 { 9.0 } else { 21.0 }, PI / 2, 0, 0, 0.62);
            if k % 3 == 0 { bot3(0, c); } else { shape3(BALL, 0, 0, 3.6, 7, 7, 7, c); shape3(BALL, -2.4, 0, 7.8, 3, 3, 3, c); shape3(BALL, 2.4, 0, 7.8, 3, 3, 3, c); }
            pop3();
        }
    }
    // Cover for each target to hide behind.
    for i in 5 {
        let x = SPOTS[i][0] - 6;
        let y = SPOTS[i][1];
        for k in 3 {
            shape3(ROUND, x, y - 6 + k * 6, 3, 5, 5.8, 6, if k % 2 == 0 { "#4a63b8" } else { "#5877cf" }, GRAIN);
            shape3(BLOCK, x - 2.4, y - 6 + k * 6, 3, 0.6, 4.4, 0.9, "#ffd23c");
        }
        shape3(ROUND, x, y, 6.4, 6, 18.4, 1.2, "#fff3da");
    }
}

fn target(i: i64) {
    let t = w.targets[i];
    if t.up < 0.02 { return; }
    let x = SPOTS[i][0];
    let y = SPOTS[i][1];
    let since = sim_time() - t.fell;
    push3(x, y, -15 + 16.5 * t.up, PI / 2, if since < 2 { -1.1 * (1 - t.up) } else { 0.0 }, 0.08 * sin(sim_time() * 6 + i), 1.05);
    bot3(0, ["#ff7a4d", "#38c6b4", "#ffc53d", "#ff6f9c", "#8f7cf0"][i]);
    pop3();
    if since < 0.4 {
        for k in 12 {
            let a = k * 2.4;
            let v = 10 + 16 * scenic_seed(k);
            shape3(GEM, x - 5, y + v * cos(a) * since * 2, 11 + v * sin(a) * since * 2 - 30 * since * since, 1.5, 1.5, 1.5, if k % 2 == 0 { "#fff2a8" } else { "#ffffff" }, NEON);
        }
    }
}

// ---- the gun. Local X runs along the barrel. ----

let ROUNDS_BACK = -3.4;  // where the next round sits, close to the player
let MAG_LEN = 11.6;

fn gun(clear: bool, warn: bool, size: i64) {
    let now = sim_time();
    let teal = "#2f8f9d";
    shape3(ROUND, 0, 0, 0, 13, 3.4, 3.6, teal, METAL);
    shape3(ROUND, -4.6, 0, 0.3, 4.2, 4.2, 4.6, "#24505f", METAL);
    shape3(ROUND, 7.4, 0, 0.3, 5, 2.4, 2.4, "#24505f", METAL);
    shape3(DRUM, 11.6, 0, 0.4, 1.7, 1.7, 6, "#e9dcc0", METAL, 0, 0, PI / 2);
    shape3(DRUM, 14.6, 0, 0.4, 2.6, 2.6, 1.6, "#ff8a3c", METAL, 0, 0, PI / 2);
    shape3(ROUND, -3.4, 0, -3.6, 2.6, 2.4, 5.4, "#24505f", 0, 0, 0, 0.3);
    for s in 2 { shape3(ROUND, 2.5, (s * 2 - 1.0) * 1.8, 0, 8, 0.4, 0.8, "#ffc53d", METAL); }
    // A gloved hand on the grip.
    shape3(ROUND, -3.2, 0.9, -3.4, 3.6, 3.6, 3.4, "#6b3f2e");
    rod3(-4, 1.4, -4, -13, 5, -9, 1.9, "#2f9e9a");

    // Reloading: the magazine lifts off, a full one drops in.
    let r = (now - w.reload) / RELOAD;
    var lift = 0.0;
    if r < 1 {
        lift = if r < 0.5 { smoothly(0.12, 0.45, r) * 13 } else { (1 - smoothly(0.6, 0.85, r)) * 13 };
    }
    push3(0.9, 0, 3.6 + lift, 0, 0, -0.03 * lift);
    let dark = "#1d3a49";
    shape3(ROUND, 0, 0, -1.5, MAG_LEN + 1.4, 4.7, 0.8, dark, METAL);
    if clear {
        // A frame with nothing in it is the easiest glass: only the edges and a highlight show.
        for s in 2 {
            let y = (s * 2 - 1.0) * 2.2;
            rod3(-MAG_LEN / 2 - 0.4, y, 1.3, MAG_LEN / 2 + 0.4, y, 1.3, 0.22, "#c9f6ff", METAL);
            for e in 2 { rod3((e * 2 - 1.0) * (MAG_LEN / 2 + 0.4), y, -1.4, (e * 2 - 1.0) * (MAG_LEN / 2 + 0.4), y, 1.3, 0.25, "#c9f6ff", METAL); }
        }
        for e in 2 { rod3((e * 2 - 1.0) * (MAG_LEN / 2 + 0.4), -2.2, 1.3, (e * 2 - 1.0) * (MAG_LEN / 2 + 0.4), 2.2, 1.3, 0.25, "#c9f6ff", METAL); }
        let rows = size / 2;
        let pitch = MAG_LEN / rows;
        let low = warn && w.ammo <= max(2, size / 4);
        let blink = low && (now * 5) as i64 % 2 == 0;
        // Rounds sit in pairs. The spring at the front pushes them back toward the chamber.
        for k in w.ammo {
            let row = (k + (if w.ammo % 2 == 1 { 1 } else { 0 })) / 2;
            let side = if (k + w.ammo) % 2 == 0 { -1.0 } else { 1.0 };
            let x = -MAG_LEN / 2 + pitch * (row + 0.5 + w.slide * 0.5);
            let c = if low { if blink { "#ff8a6a" } else { "#ff3d3d" } } else { "#ffd23c" };
            shape3(DRUM, x, side * 1.05, 0, min(pitch * 0.78, 1.9), min(pitch * 0.78, 1.9), 2.1, c, METAL);
            shape3(BALL, x, side * 1.05, 1.05, min(pitch * 0.78, 1.9), min(pitch * 0.78, 1.9), 1.1, if low { "#ff6a5a" } else { "#fff0a8" }, if blink { NEON } else { METAL });
        }
        let plate = -MAG_LEN / 2 + pitch * ((w.ammo + 1) / 2 + w.slide * 0.5) + 0.3;
        if plate < MAG_LEN / 2 {
            shape3(BLOCK, plate, 0, 0, 0.5, 4, 2.4, "#ff6a4d");
            // The spring behind it stretches as the magazine empties.
            let long = MAG_LEN / 2 - plate;
            for k in 9 {
                let x = plate + long * (k + 0.5) / 9;
                rod3(x - long / 20, -1.5, 0, x + long / 20, 1.5, 0, 0.16, "#dfe9f2", METAL);
            }
        }
    } else {
        shape3(ROUND, 0, 0, 0.1, MAG_LEN + 1, 4.7, 3, "#3f6f80", METAL);
        for k in 5 { shape3(BLOCK, -4.4 + k * 2.2, 0, 1.7, 1, 3.4, 0.3, dark); }
    }
    pop3();
}

export "ammo-on-the-gun" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let clear = toggle("clear");
    let screen = toggle("screen");
    let corner = toggle("corner");
    let warn = toggle("warn");
    let size = number_control("size", 12) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; w.ammo = size; }
    if w.ammo > size { w.ammo = size; }
    for i in steps { step(tick(replay(clear || screen || corner)), size); }
    let now = sim_time();

    let since = now - w.shot;
    let kick = if since < 0.3 { exp(-since * 14) } else { 0.0 };
    let r = (now - w.reload) / RELOAD;
    let work = if r < 1 { smoothly(0, 0.18, r) * (1 - smoothly(0.82, 1, r)) } else { 0.0 };
    eyes3(time, EX, EY, EZ, w.aim, w.tip - kick * 0.012, "#5aa9d6", "#ffd9a0");
    gallery(time);
    for i in 5 { target(i); }

    // The gun follows the view. Low and to the right, turned a little so its back is easy to read.
    push3(EX, EY, EZ, w.aim, 0, w.tip);
    push3(17.6 - kick * 1.6, 5.1 - work * 2.2, -4.7 + 0.12 * sin(time * 1.7) + work * 1.0, -0.2 - work * 0.35, 0, 0.02 - kick * 0.1 - work * 0.12, 0.8);
    gun(clear, warn, size);
    let show = screen;
    if show { shape3(ROUND, -6.9, 0, 0.8, 0.8, 3.8, 3.2, "#0c1c26"); shape3(BLOCK, -7.35, 0, 0.8, 0.1, 3.2, 2.6, "#12303c", NEON); }
    if since < 0.07 {
        for k in 5 { shape3(GEM, 18 + k % 2, 0, 0.4, 7 - k, 1.4 + k % 3, 1.4 + (k * 2) % 3, "#fff0a0", NEON, 0, k * 1.2, 0); }
    }
    pop3();
    pop3();

    // Where the last shot went, and a spent case hopping out.
    if since < 0.06 {
        let mx = EX + 32 * cos(w.aim + 0.16);
        let my = EY + 32 * sin(w.aim + 0.16);
        rod3(mx, my, EZ - 5, w.tx, w.ty, w.tz, 0.22, "#fff0a0", NEON);
    }
    if since < 0.5 {
        push3(EX, EY, EZ, w.aim);
        push3(18 - since * 6, 7 + since * 16, -5 + since * 16 - since * since * 60, since * 18, 0, since * 20);
        shape3(DRUM, 0, 0, 0, 0.8, 0.8, 1.8, "#ffd23c", METAL);
        pop3();
        pop3();
    }
    if since < 0.08 { light3(EX + 34 * cos(w.aim), EY + 34 * sin(w.aim), EZ - 4, 40); }
    finish3();

    // Digits on the little screen: find where the plate landed on the stage and draw into that frame.
    if show {
        let a = w.aim;
        let yaw = -0.2 - work * 0.35;
        let f = 17.6 - kick * 1.6;
        let s = 5.1 - work * 2.2;
        let lx = f - 6.0 * cos(yaw);
        let ly = s - 6.0 * sin(yaw);
        let lz = -4.7 + 0.12 * sin(time * 1.7) + work * 1.0 + 0.64;
        // From the view's own axes back to the world.
        let wx = EX + (lx * cos(w.tip) + lz * sin(w.tip)) * cos(a) - ly * sin(a);
        let wy = EY + (lx * cos(w.tip) + lz * sin(w.tip)) * sin(a) + ly * cos(a);
        let wz = EZ - lx * sin(w.tip) + lz * cos(w.tip);
        let low = warn && w.ammo <= max(2, size / 4);
        label_number(w.ammo as f64, 0, screen3(0, wx, wy, wz) - 2.4, screen3(1, wx, wy, wz) - 5.4, if low { "#ff6a5a" } else { "#8ffcf0" }, 10.5, 1);
    }
    // The sight.
    ring_w(80, 50, 2.2, "rgba(255,255,255,0.9)", 0.6);
    ell(80, 50, 0.5, 0.5, WHITE);
    let click = now - w.dry;
    if click >= 0 && click < 0.6 {
        round_rect(66, 58 - click * 4, 28, 7.6, 2.4, "rgba(40,18,40,0.85)");
        label("CLICK", 80, 59.6 - click * 4, "#ff9a8a", 4.8, 1);
    }
    if corner {
        round_rect(128, 5, 27, 11, 2.6, "rgba(20,28,56,0.85)");
        label_number(w.ammo as f64, 0, 141.5, 7, WHITE, 7.4, 1);
    }
}
