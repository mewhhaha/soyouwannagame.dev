namespace gun_feel_lesson;
import stage;
import kit;
import std;
import math;

// One gun, seven layers. The bullet's damage never changes: every layer is something
// that happens around it. Feel 0 is the pea shooter, Feel 6 is the cannon.

let LOOP = 16.0;     // the room starts over every 16 seconds
let FY = 72.0;       // the line everyone stands on
let FLOOR = 50.0;    // top edge of the floor
let SIZE = 1.6;      // how much the little people are scaled up
let RANGE = 112.0;   // bullets vanish past this x

struct Enemy { x: f64 = 0, hp: i64 = 0, speed: f64 = 0, kb: f64 = 0, flash: f64 = 0 }
struct Bullet { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, on: bool = false }
// state 0 = free slot, 1 = in the air, 2 = lying on the floor for good
struct Shell { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, floor: f64 = 0, bounces: i64 = 0, state: i64 = 0 }
struct Corpse { x: f64 = 0, lean: f64 = 0, on: bool = false }
// kind 0 = spark, 1 = blood
struct Bit { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, life: f64 = 0, kind: i64 = 0 }

struct World {
    px: f64 = 30,
    cd: f64 = 0,          // seconds until the next shot
    kick: f64 = 0,        // recoil, 1 right after a shot and dying away
    flash: f64 = 0,       // seconds of muzzle flash left
    lead: f64 = 0,        // how far the camera has moved toward where we aim
    trauma: f64 = 0,
    shx: f64 = 0, shy: f64 = 0,
    spawn: f64 = 0.4,
    seed: i64 = 7,
    foes: Enemy[12] = [Enemy {}; 12],
    shots: Bullet[24] = [Bullet {}; 24],
    shells: Shell[160] = [Shell {}; 160],
    shell_head: i64 = 0,
    dead: Corpse[20] = [Corpse {}; 20],
    dead_head: i64 = 0,
    bits: Bit[80] = [Bit {}; 80],
    bit_head: i64 = 0,
}
var w = World {};
var level = 6;       // the Feel slider, rounded

// A small random generator of our own, so every replay of the room is identical.
fn rnd() -> f64 {
    w.seed = (w.seed * 1103515245 + 12345) % 2147483648;
    return ((w.seed / 65536) % 32768) / 32768.0;
}

fn add_bit(x: f64, y: f64, vx: f64, vy: f64, life: f64, kind: i64) {
    w.bits[w.bit_head] = Bit { x, y, vx, vy, life, kind };
    w.bit_head = (w.bit_head + 1) % 80;
}

// Nobody playing: strafe back and forth and hold the trigger.
fn replay(world: World) -> Input {
    let t = sim_time() % 4.0;
    if t < 1.6 { return Input { x: 1, action: true }; }
    if t < 2.0 { return Input { x: 0.0, action: true }; }
    if t < 3.6 { return Input { x: -1, action: true }; }
    return Input { x: 0.0, action: true };
}

fn shoot() {
    let big = level >= 1;
    w.cd = if big { 0.11 } else { 0.5 };
    let speed = if big { 260.0 } else { 60.0 };
    // A little random spread keeps a stream of shots from looking like a ruler.
    let aim = if level >= 3 { (rnd() - 0.5) * 0.14 } else { 0.0 };
    for i in 24 {
        if !w.shots[i].on {
            w.shots[i] = Bullet { w.px + 17, FY - 12, speed, speed * aim, true };
            break;
        }
    }
    if level >= 2 { w.flash = 0.05; }
    if level >= 3 { w.kick = 1; }
    if level >= 5 {
        // The empty shell pops out, bounces and lands somewhere on the floor.
        w.shells[w.shell_head] = Shell {
            w.px + 4, FY - 12, -(14 + rnd() * 26), -(55 + rnd() * 40), 56 + rnd() * 40, 0, 1,
        };
        w.shell_head = (w.shell_head + 1) % 160;
    }
    if level >= 6 { w.trauma = min(1.0, w.trauma + 0.3); }
}

fn hit(i: i64, b: Bullet) {
    w.foes[i].hp = w.foes[i].hp - 1;
    if level >= 2 {
        for k in 4 {
            add_bit(b.x, b.y, -30 - rnd() * 50, (rnd() - 0.5) * 90, 0.18, 0);
        }
    }
    if level >= 4 {
        w.foes[i].flash = 0.09;
        w.foes[i].kb = 30;
    }
    if w.foes[i].hp <= 0 {
        // Without feel the enemy just disappears. With it, the body stays.
        if level >= 4 {
            let e = w.foes[i];
            w.dead[w.dead_head] = Corpse { e.x, rnd() - 0.5, true };
            w.dead_head = (w.dead_head + 1) % 20;
            for k in 8 {
                add_bit(e.x, FY - 9, (rnd() - 0.3) * 70, -20 - rnd() * 60, 0.45, 1);
            }
        }
    }
}

fn step(ctrl: Pad) {
    w.px = clamp(w.px + ctrl.x * 36.0 * STEP, 24.0, 76.0);
    w.cd -= STEP;
    if ctrl.action && w.cd <= 0 { shoot(); }

    // Bullets fly, and hit the first enemy in their way.
    for i in 24 {
        if w.shots[i].on {
            let b = w.shots[i];
            let nx = b.x + b.vx * STEP;
            let ny = b.y + b.vy * STEP;
            w.shots[i].x = nx;
            w.shots[i].y = ny;
            if nx > RANGE || ny < 20 || ny > FY { w.shots[i].on = false; }
            for j in 12 {
                let e = w.foes[j];
                if w.shots[i].on && e.hp > 0 && abs(nx - e.x) < 7 && ny > FY - 18 && ny < FY {
                    w.shots[i].on = false;
                    hit(j, Bullet { nx, ny, 0, 0, false });
                }
            }
        }
    }

    // Enemies walk in from the right.
    w.spawn -= STEP;
    if w.spawn <= 0 {
        for j in 12 {
            if w.foes[j].hp <= 0 {
                w.foes[j] = Enemy { 168, 5, 14 + rnd() * 10, 0, 0 };
                break;
            }
        }
        w.spawn = 0.5 + rnd() * 0.4;
    }
    for j in 12 {
        if w.foes[j].hp > 0 {
            let e = w.foes[j];
            w.foes[j].x = e.x - e.speed * STEP + e.kb * STEP;
            w.foes[j].kb = e.kb * 0.92;
            w.foes[j].flash = max(0.0, e.flash - STEP);
            if w.foes[j].x < w.px + 7 { w.foes[j].hp = 0; }
        }
    }

    // Shells fall, bounce twice and then stay where they land.
    for i in 160 {
        if w.shells[i].state == 1 {
            var s = w.shells[i];
            s.vy += 500 * STEP;
            s.x += s.vx * STEP;
            s.y += s.vy * STEP;
            if s.y >= s.floor {
                s.y = s.floor;
                s.vy = -s.vy * 0.45;
                s.vx = s.vx * 0.55;
                s.bounces += 1;
                if s.bounces >= 3 { s.state = 2; }
            }
            w.shells[i] = s;
        }
    }

    for i in 80 {
        if w.bits[i].life > 0 {
            let p = w.bits[i];
            w.bits[i].x = p.x + p.vx * STEP;
            w.bits[i].y = p.y + p.vy * STEP;
            w.bits[i].vy = p.vy + (if p.kind == 1 { 220.0 } else { 0.0 }) * STEP;
            w.bits[i].life = p.life - STEP;
        }
    }

    w.flash = max(0.0, w.flash - STEP);
    w.kick = w.kick * 0.93;
    w.trauma = max(0.0, w.trauma - 1.6 * STEP);
    let amp = w.trauma * w.trauma * 3.0;
    w.shx = (rnd() - 0.5) * 2 * amp;
    w.shy = (rnd() - 0.5) * 2 * amp;
    let target = if level < 6 { 0.0 } else if ctrl.action { 12.0 } else { 4.0 };
    w.lead += (target - w.lead) * 0.02;
}

// ---- drawing ----

fn enemy_sprite(e: Enemy) {
    let flashing = level >= 4 && e.flash > 0;
    let body = if flashing { WHITE } else { "#e0556b" };
    let dark = if flashing { WHITE } else { "#8a2a40" };
    let step_a = ((e.x * 0.35) as i64) % 2 == 0;
    save();
    translate(e.x, FY);
    scale(SIZE, SIZE);
    rect(-4, -4, 3, 4 + (if step_a { 0.0 } else { -1.0 }), dark);
    rect(1, -4, 3, 4 + (if step_a { -1.0 } else { 0.0 }), dark);
    rect(-4, -11, 8, 8, body);
    if !flashing {
        rect(-3, -9, 2, 2, INK);
        rect(-3, -9, 1, 1, WHITE);
    }
    restore();
}

fn corpse_sprite(c: Corpse) {
    save();
    translate(c.x, FY);
    scale(SIZE, SIZE);
    ell(0, -0.5, 8, 2, "#6e2338");
    rect(-5, -3, 9, 3, "#a83a52");
    rect(-5 + c.lean * 3, -4, 3, 2, "#e0556b");
    rect(2, -2, 3, 1, "#8a2a40");
    restore();
}

fn player_sprite() {
    let back = if level >= 3 { w.kick * 2.5 } else { 0.0 };
    ell(w.px, FY + 1, 10, 2.5, "#0a0a14");
    save();
    translate(w.px - back, FY);
    scale(SIZE, SIZE);
    rect(-3, -4, 2.5, 4, "#3a4a9a");
    rect(0.5, -4, 2.5, 4, "#3a4a9a");
    rect(-3, -12, 7, 8, SKY);
    rect(-2, -15, 6, 4, GOLD);
    rect(1, -14, 2, 1, INK);
    // The gun slides back further than the body.
    let gun = 1 - back;
    rect(gun, -9, 10, 3, "#cfd3ee");
    rect(gun + 1, -6, 2, 2, "#8d93b8");
    restore();
}

fn draw_label() {
    rect(0, 0, 160, 9, "#000000a0");
    for i in 6 {
        let on = i < level;
        box(3 + i * 5, 2, 4, 5, if on { SUN } else { "#3a3a4a" });
        if on { rect(3 + i * 5, 2, 4, 5, SUN); }
    }
    var name: const u8[:] = "TINY SLOW BULLETS";
    if level == 1 { name = "BIG FAST BULLETS"; }
    if level == 2 { name = "FLASH + PUFFS"; }
    if level == 3 { name = "RECOIL + SPREAD"; }
    if level == 4 { name = "KNOCKBACK + CORPSES"; }
    if level == 5 { name = "SHELLS STAY"; }
    if level == 6 { name = "CAMERA KICK + SHAKE"; }
    write(name, 36, 2);
}

// A 3x5 pixel font, one bit per dot, so the label needs no text support.
let CHARS = "ABCDEFGHIKLMNOPRSTUWXY+0123456";
let FONT = [11245, 27566, 14627, 27502, 31143, 31140, 14699, 23533, 29847, 23469, 18727, 24557, 27501, 11114, 27556, 27565, 14478, 29842, 23407, 23549, 23213, 23186, 1488, 31599, 11415, 29671, 29647, 23497, 31183, 31215];

fn write(text: const u8[:], x: f64, y: f64) {
    for n in 0..text.len {
        for k in 0..CHARS.len {
            if CHARS[k] == text[n] {
                let g = FONT[k];
                for dot in 15 {
                    if (g / (1 << (14 - dot))) % 2 == 1 {
                        rect(x + n * 4 + dot % 3, y + dot / 3, 1, 1, WHITE);
                    }
                }
            }
        }
    }
}

export "gun-feel" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    level = clamp(number_control("feel", 6) + 0.5, 0.0, 6.0) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)));
    }

    // The camera: leads toward where we aim, is kicked back by each shot, and shakes.
    let cx = -w.lead + (if level >= 6 { w.kick * 1.5 + w.shx } else { 0.0 });
    let cy = if level >= 6 { w.shy } else { 0.0 };
    rect(0, 0, 160, 100, "#10121f");
    save();
    translate(cx, cy);

    rect(-30, 0, 230, FLOOR, "#171a2e");
    rect(-30, 30, 230, 20, "#1c2038");
    rect(-30, FLOOR, 230, 60, "#2a2f48");
    rect(-30, FLOOR, 230, 2, "#40466a");
    for i in 6 {
        rect(-20 + i * 45, 8, 7, 42, "#1f2340");
        rect(-20 + i * 45, 8, 7, 2, "#2c3158");
    }
    for i in 12 {
        rect(-30, FLOOR + 6 + i * 4, 230, 1, "#252a42");
    }

    for i in 20 {
        if w.dead[i].on { corpse_sprite(w.dead[i]); }
    }
    for i in 160 {
        let s = w.shells[i];
        if s.state > 0 {
            rect(s.x, s.y, 2, 1, "#ffd447");
            rect(s.x, s.y + 1, 2, 1, "#a8841f");
        }
    }
    for j in 12 {
        if w.foes[j].hp > 0 { enemy_sprite(w.foes[j]); }
    }
    player_sprite();

    for i in 24 {
        let b = w.shots[i];
        if b.on {
            if level >= 1 {
                rect(b.x - 6, b.y - 1.5, 8, 3, "#ffb020");
                rect(b.x - 2, b.y - 1.5, 4, 3, WHITE);
            } else {
                rect(b.x, b.y, 2, 1, "#9a9fc0");
            }
        }
    }

    for i in 80 {
        let p = w.bits[i];
        if p.life > 0 {
            opacity(min(1.0, p.life * 6));
            if p.kind == 1 { rect(p.x, p.y, 2, 2, "#e0556b"); } else { rect(p.x, p.y, 2, 2, "#fff3b0"); }
        }
    }
    opacity(1);

    // One bright burst at the muzzle, bigger than the bullet.
    if level >= 2 && w.flash > 0 {
        let mx = w.px + 17 - (if level >= 3 { w.kick * 4.0 } else { 0.0 });
        let my = FY - 12;
        ell(mx + 3, my, 11, 7, "#ffb020");
        ell(mx + 2, my, 7, 4, WHITE);
        line(mx, my, mx + 22, my - 8, WHITE);
        line(mx, my, mx + 22, my + 7, WHITE);
    }
    restore();

    draw_label();
    signal_jump(clock.prev.jump);
}
