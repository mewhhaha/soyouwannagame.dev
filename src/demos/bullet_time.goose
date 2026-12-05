namespace bullet_time_lesson;
import stage;
import kit;
import std;
import math;

// Bullet time is one number. Everything in the world advances by its own time step times that
// number, so bullets crawl, enemies move in slow motion and a jump hangs in the air. The
// player's aim is the exception: the crosshair moves by the real time step, so it stays quick
// while the world is slow. That gap is the whole power of it.

let LOOP = 9.0;
let RUN = 55.0;
let JUMP = 150.0;
let GRAVITY = 420.0;
let FOE_SHOT = 100.0;    // speed of an enemy bullet, in world units per world second
let MY_SHOT = 280.0;
let AIM = 60.0;         // how fast the crosshair can move, per real second
let FOCUS = 6.0;         // real seconds of bullet time in a full meter
let END = 4.2;           // world seconds the scene lasts before it starts over

let LEVEL = [Solid { 0, 78, 160, 22 }];

struct Foe {
    x: f64 = 0, hp: i64 = 3, alive: bool = true,
    next: f64 = 0,         // world time of the next shot
    flash: f64 = -9, died: f64 = -9,
}
struct Shot { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, live: bool = false, mine: bool = false }
struct World {
    hero: Body = Body { x: 22, y: 78 },
    wt: f64 = 0,           // world time: the sum of every scaled step
    scale: f64 = 1,        // the number everything is multiplied by
    meter: f64 = 1, spent: bool = false,
    ax: f64 = 96, ay: f64 = 58,   // the crosshair
    foes: Foe[3] = [Foe { 118, 3, true, 0.30 }, Foe { 134, 3, true, 0.18 }, Foe { 148, 3, true, 0.06 }],
    shots: Shot[40] = [Shot {}; 40], head: i64 = 0,
    cool: f64 = 0,
    hits: i64 = 0, hurt: f64 = -9,
}
var w = World {};

fn add_shot(x: f64, y: f64, vx: f64, vy: f64, mine: bool) {
    w.shots[w.head] = Shot { x, y, vx, vy, true, mine };
    w.head = (w.head + 1) % 40;
}

// Nobody playing: hold the bullet-time button for the middle of the scene and jump over the
// first volley. It is read off the world clock, so it gives the same moves at any speed.
fn pilot() -> Input {
    let t = w.wt;
    let slowing = t > 0.3 && t < 3.4;
    let jumping = t > 1.0 && t < 1.04;
    return Input { action: slowing, jump: jumping };
}

fn step(ctrl: Pad, slow: bool, speed: f64, slowaim: bool, hover: bool, px: f64, py: f64) {
    // The meter: bullet time drains it, and it fills slowly again when you let go.
    var want = slow && ctrl.action && w.meter > 0 && !w.spent;
    if !ctrl.action { w.spent = false; }
    if want {
        w.meter = max(0.0, w.meter - STEP / FOCUS);
        if w.meter <= 0 { w.spent = true; }
    } else {
        w.meter = min(1.0, w.meter + STEP * 0.1);
    }
    w.scale = approach(w.scale, if want { speed } else { 1.0 }, 9 * STEP);

    // Everything in the world runs on this step.
    let d = STEP * w.scale;
    w.wt += d;

    var h .= w.hero;
    h.vx = approach(h.vx, ctrl.x * RUN, 900 * d);
    if ctrl.jump_pressed && h.ground { h.vy = -JUMP; }
    h.vy += GRAVITY * d;
    move_body(h, LEVEL[..], d);
    h.x = clamp(h.x, 8.0, 64.0);

    for i in 3 {
        let f = w.foes[i];
        if f.alive && w.wt >= f.next {
            w.foes[i].next = f.next + 1.0;
            let dx = h.x - (f.x - 6);
            let dy = (h.y - 11) - 66;
            let len = hypot(dx, dy);
            add_shot(f.x - 6, 66, dx / len * FOE_SHOT, dy / len * FOE_SHOT, false);
        }
    }

    // You fire at the crosshair.
    w.cool -= d;
    if w.wt > 0.4 && w.cool <= 0 {
        w.cool = 0.1;
        let dx = w.ax - (h.x + 5);
        let dy = w.ay - (h.y - 13);
        let len = max(1.0, hypot(dx, dy));
        add_shot(h.x + 5, h.y - 13, dx / len * MY_SHOT, dy / len * MY_SHOT, true);
    }

    for i in 40 {
        if w.shots[i].live {
            let s = w.shots[i];
            let nx = s.x + s.vx * d;
            let ny = s.y + s.vy * d;
            w.shots[i].x = nx;
            w.shots[i].y = ny;
            if nx < -4 || nx > 164 || ny < -4 || ny > 80 {
                w.shots[i].live = false;
            } else if s.mine {
                for k in 3 {
                    let f = w.foes[k];
                    if f.alive && abs(nx - f.x) < 5 && ny > 56 && ny < 78 {
                        w.shots[i].live = false;
                        w.foes[k].flash = w.wt;
                        w.foes[k].hp = f.hp - 1;
                        if f.hp - 1 <= 0 {
                            w.foes[k].alive = false;
                            w.foes[k].died = w.wt;
                        }
                    }
                }
            } else if abs(nx - h.x) < 5 && ny > h.y - 22 && ny < h.y {
                w.shots[i].live = false;
                w.hits += 1;
                w.hurt = w.wt;
            }
        }
    }

    // The aim. The crosshair moves by the real step. Switch the slow aim on and it moves by
    // the world's step instead, which is the same as dragging a mouse through mud.
    var gx = 96.0;
    var gy = 58.0;
    if hover && pad_live() {
        gx = clamp(px, 0.0, 160.0);
        gy = clamp(py, 0.0, 78.0);
    } else if w.wt > 0.4 {
        for i in 3 {
            if w.foes[2 - i].alive { gx = w.foes[2 - i].x; gy = 66.0; }
        }
    }
    let reach = AIM * STEP * (if slowaim { w.scale } else { 1.0 });
    let ex = gx - w.ax;
    let ey = gy - w.ay;
    let gap = hypot(ex, ey);
    if gap > 0.01 {
        let go = min(gap, reach);
        w.ax += ex / gap * go;
        w.ay += ey / gap * go;
    }
}

fn start() { w = World {}; }

export "bullet-time" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let slow = toggle("slow");
    let slowaim = toggle("slowaim");
    let speed = number_control("speed", 0.2);
    let steps, reset = advance(time, dt, LOOP);
    if reset { start(); }
    for i in steps {
        if w.wt >= END { start(); }
        step(tick(pilot()), slow, speed, slowaim, hover, px, py);
    }

    // The city, and the floor.
    rect(0, 0, 160, 78, "#141a2c");
    for i in 9 {
        let bx = i * 19 - 4;
        let bh = 22 + ((i * 37) % 5) * 7;
        rect(bx, 78 - bh, 16, bh, "#1b2238");
        for r in 3 {
            rect(bx + 3, 78 - bh + 5 + r * 8, 3, 3, "#2a3350");
            rect(bx + 9, 78 - bh + 5 + r * 8, 3, 3, "#232b45");
        }
    }
    rect(0, 78, 160, 6, "#232842");
    rect(0, 78, 160, 1.5, "#3a4268");

    // The gunmen: blocks with a head and a gun, original shapes.
    for i in 3 {
        let f = w.foes[i];
        let age = w.wt - f.died;
        let lit = w.wt - f.flash < 0.12;
        save();
        translate(f.x, 78);
        if !f.alive {
            // Tip over from the feet.
            rotate(-min(1.5, age * 5));
        }
        rect(-4, -20, 8, 20, if lit { WHITE } else { "#c8506a" });
        ell(0, -23, 3.6, 3.6, if lit { WHITE } else { "#e2788d" });
        rect(-10, -14, 7, 2.4, "#7a2e40");
        restore();
    }

    // The player.
    let h = w.hero;
    let pose = if !h.ground { air_pose(-h.vy) } else if abs(h.vx) > 4 { walk(w.wt * abs(h.vx) / 50.0) } else { STAND };
    actor(h.x, h.y, pose, 2, if w.wt - w.hurt < 0.15 { "white" } else { "base" }, "runner", false);

    // Bullets, with a short streak so you can see which way they fly.
    for i in 40 {
        let s = w.shots[i];
        if s.live {
            let len = hypot(s.vx, s.vy);
            let c = if s.mine { MINT } else { "#ff6a7a" };
            let big = if s.mine { 1.2 } else { 1.9 };
            opacity(0.55);
            line(s.x, s.y, s.x - s.vx / len * 14, s.y - s.vy / len * 14, c);
            opacity(1);
            line(s.x, s.y, s.x - s.vx / len * 6, s.y - s.vy / len * 6, WHITE);
            ell(s.x, s.y, big, big, c);
        }
    }

    // Where you are aiming, and where you want to be: a long gap is the mud.
    var tx = 96.0;
    var ty = 58.0;
    for i in 3 {
        if w.foes[2 - i].alive && w.wt > 0.4 { tx = w.foes[2 - i].x; ty = 66.0; }
    }
    if hypot(tx - w.ax, ty - w.ay) > 5 && !(hover && pad_live()) {
        line(w.ax, w.ay, tx, ty, "#8d93b8", 1.5, 2);
        ring(tx, ty, 3, "#8d93b8");
    }
    ring(w.ax, w.ay, 4, MINT);
    cross(w.ax, w.ay, MINT, 6);

    // The look of it: cold tint and dark edges while the world is slow.
    let k = clamp((1 - w.scale) / 0.8, 0.0, 1.0);
    opacity(0.14 * k);
    rect(0, 0, 160, 100, "#4a7cff");
    opacity(0.35 * k);
    rect(0, 0, 160, 7, "#02030a");
    rect(0, 71, 160, 7, "#02030a");
    rect(0, 0, 7, 78, "#02030a");
    rect(153, 0, 7, 78, "#02030a");
    opacity(1);

    // The readouts.
    rect(0, 84, 160, 16, "#10131f");
    label("world speed", 6, 85.5, "#8d93b8", 4);
    label_number(w.scale, 2, 6, 91, WHITE, 6);
    label("focus", 56, 85.5, "#8d93b8", 4);
    rect(56, 92, 46, 5, "#1b1b22");
    rect(57, 93, 44 * w.meter, 3, if w.spent { RED } else { "#6f9bff" });
    label("down", 154, 85.5, "#8d93b8", 4, 2);
    for i in 3 {
        rect(129 + i * 9, 92, 7, 5, if w.foes[i].alive { "#2a2f45" } else { MOSS });
    }
    label("hits taken", 122, 85.5, "#8d93b8", 4, 2);
    label_number(w.hits, 0, 122, 91, if w.hits > 0 { RED } else { WHITE }, 6, 2);
    signal_jump(clock.prev.jump);
}
