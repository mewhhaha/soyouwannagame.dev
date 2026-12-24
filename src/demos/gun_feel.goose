namespace gun_feel_lesson;
import stage;
import kit;
import std;
import math;

// One gun, seven layers. The bullet's damage never changes: every layer is something
// that happens around it. Feel 0 is the pea shooter, Feel 6 is the cannon.

let LOOP = 16.0;     // the room starts over every 16 seconds
let FY = 74.0;       // the sunlit desert arena line everyone stands on
let FLOOR = 50.0;    // top edge of the wasteland arena floor
let RANGE = 118.0;   // bullets vanish past this x

struct Enemy { x: f64 = 0, hp: i64 = 0, speed: f64 = 0, kb: f64 = 0, flash: f64 = 0, variant: i64 = 0 }
struct Bullet { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, on: bool = false }
// state 0 = free slot, 1 = spinning in the air, 2 = lying on the desert floor for good
struct Shell {
    x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0,
    floor: f64 = 0, bounces: i64 = 0, state: i64 = 0,
    rot: f64 = 0, vrot: f64 = 0,
}
struct Corpse { x: f64 = 0, lean: f64 = 0, on: bool = false, variant: i64 = 0 }
// kind 0 = spark, 1 = blood/scrap, 2 = billowing smoke puff
struct Bit { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, life: f64 = 0, max_life: f64 = 0.3, size: f64 = 2.0, kind: i64 = 0 }
struct Hole { x: f64 = 0, y: f64 = 0, r: f64 = 1.5, on: bool = false }

struct World {
    px: f64 = 30.0,
    cd: f64 = 0.0,          // seconds until the next shot
    kick: f64 = 0.0,        // recoil, 1 right after a shot and dying away
    flash: f64 = 0.0,       // seconds of muzzle flash left
    flash_seed: f64 = 0.0,  // rotates muzzle star spikes per shot
    hit_pulse: f64 = 0.0,   // crisp hitstop visual pop when a shot strikes
    lead: f64 = 0.0,        // how far the camera has moved toward where we aim
    trauma: f64 = 0.0,
    shx: f64 = 0.0, shy: f64 = 0.0,
    spawn: f64 = 0.4,
    seed: i64 = 7,
    foes: Enemy[12] = [Enemy {}; 12],
    shots: Bullet[24] = [Bullet {}; 24],
    shells: Shell[160] = [Shell {}; 160],
    shell_head: i64 = 0,
    dead: Corpse[20] = [Corpse {}; 20],
    dead_head: i64 = 0,
    bits: Bit[110] = [Bit {}; 110],
    bit_head: i64 = 0,
    holes: Hole[28] = [Hole {}; 28],
    hole_head: i64 = 0,
}
var w = World {};
var level = 6;       // the Feel slider, rounded

// A small random generator of our own, so every replay of the room is identical.
fn rnd() -> f64 {
    w.seed = (w.seed * 1103515245 + 12345) % 2147483648;
    return ((w.seed / 65536) % 32768) / 32768.0;
}

fn add_bit(x: f64, y: f64, vx: f64, vy: f64, life: f64, size: f64, kind: i64) {
    w.bits[w.bit_head] = Bit { x, y, vx, vy, life, life, size, kind };
    w.bit_head = (w.bit_head + 1) % 110;
}

fn add_hole(x: f64, y: f64, r: f64) {
    w.holes[w.hole_head] = Hole { x, y, r, true };
    w.hole_head = (w.hole_head + 1) % 28;
}

// Nobody playing: strafe back and forth and hold the trigger.
fn replay(world: World) -> Input {
    let t = sim_time() % 4.0;
    if t < 1.6 { return Input { x: 1.0, action: true }; }
    if t < 2.0 { return Input { x: 0.0, action: true }; }
    if t < 3.6 { return Input { x: -1.0, action: true }; }
    return Input { x: 0.0, action: true };
}

fn shoot() {
    let big = level >= 1;
    w.cd = if big { 0.11 } else { 0.5 };
    let speed = if big { 260.0 } else { 60.0 };
    // A little random spread keeps a stream of shots from looking like a ruler.
    let aim = if level >= 3 { (rnd() - 0.5) * 0.14 } else { 0.0 };
    let mx = w.px + 18.0;
    let my = FY - 12.5;
    for i in 24 {
        if !w.shots[i].on {
            w.shots[i] = Bullet { mx, my, speed, speed * aim, true };
            break;
        }
    }
    if level >= 2 {
        w.flash = 0.058;
        w.flash_seed = rnd() * 6.283;
        // Billowing smoke puffs rising from the hot wasteland muzzle!
        for k in 3 {
            let svx = 12.0 + rnd() * 24.0;
            let svy = -10.0 - rnd() * 22.0;
            add_bit(mx + 1.5, my + (rnd() - 0.5) * 3.0, svx, svy, 0.28 + rnd() * 0.18, 2.2 + rnd() * 1.6, 2);
        }
    }
    if level >= 3 { w.kick = 1.0; }
    if level >= 5 {
        // Gleaming brass shell ejects spinning from the receiver, bounces and stays on the floor.
        w.shells[w.shell_head] = Shell {
            x: w.px + 4.5, y: FY - 13.5,
            vx: -(16.0 + rnd() * 28.0), vy: -(62.0 + rnd() * 44.0),
            floor: 58.0 + rnd() * 36.0, bounces: 0, state: 1,
            rot: rnd() * 6.283, vrot: -(14.0 + rnd() * 18.0),
        };
        w.shell_head = (w.shell_head + 1) % 160;
    }
    if level >= 6 { w.trauma = min(1.0, w.trauma + 0.3); }
}

fn hit(i: i64, b: Bullet) {
    w.foes[i].hp = w.foes[i].hp - 1;
    if level >= 2 {
        for k in 5 {
            add_bit(b.x, b.y, -35.0 - rnd() * 55.0, (rnd() - 0.5) * 100.0, 0.18 + rnd() * 0.06, 1.5, 0);
        }
        // Impact dust puff & occasional scorched bullet hole in the desert dirt.
        add_bit(b.x, b.y, -8.0 + (rnd() - 0.5) * 14.0, -14.0 - rnd() * 14.0, 0.30, 2.8, 2);
        if rnd() < 0.45 {
            add_hole(b.x + (rnd() - 0.5) * 10.0, FY - 6.0 + rnd() * 14.0, 1.1 + rnd() * 0.7);
        }
    }
    if level >= 4 {
        w.foes[i].flash = 0.095;
        w.foes[i].kb = 32.0;
        w.hit_pulse = 0.045;
    }
    if w.foes[i].hp <= 0 {
        // Without feel the enemy just disappears. With it, the armored bandit corpse stays.
        if level >= 4 {
            let e = w.foes[i];
            w.dead[w.dead_head] = Corpse { e.x, rnd() - 0.5, true, e.variant };
            w.dead_head = (w.dead_head + 1) % 20;
            for k in 9 {
                add_bit(e.x, FY - 10.0, (rnd() - 0.3) * 76.0, -24.0 - rnd() * 64.0, 0.46, 1.8, 1);
            }
            for k in 3 {
                add_bit(e.x + (rnd() - 0.5) * 6.0, FY - 8.0, (rnd() - 0.5) * 20.0, -12.0 - rnd() * 18.0, 0.40, 3.6, 2);
            }
        }
    }
}

fn step(ctrl: Pad) {
    w.px = clamp(w.px + ctrl.x * 36.0 * STEP, 24.0, 76.0);
    w.cd -= STEP;
    if ctrl.action && w.cd <= 0.0 { shoot(); }

    // Bullets fly, and hit the first enemy in their way.
    for i in 24 {
        if w.shots[i].on {
            let b = w.shots[i];
            let nx = b.x + b.vx * STEP;
            let ny = b.y + b.vy * STEP;
            w.shots[i].x = nx;
            w.shots[i].y = ny;
            if nx > RANGE || ny < 20.0 || ny > FY + 2.0 {
                w.shots[i].on = false;
                if level >= 2 && ny > FLOOR {
                    add_hole(min(nx, 152.0), clamp(ny, FLOOR + 3.0, 92.0), 1.0 + rnd() * 0.5);
                }
            }
            for j in 12 {
                let e = w.foes[j];
                if w.shots[i].on && e.hp > 0 && abs(nx - e.x) < 7.5 && ny > FY - 20.0 && ny < FY + 1.0 {
                    w.shots[i].on = false;
                    hit(j, Bullet { nx, ny, 0.0, 0.0, false });
                }
            }
        }
    }

    // Armored desert bandits charge in from the right.
    w.spawn -= STEP;
    if w.spawn <= 0.0 {
        for j in 12 {
            if w.foes[j].hp <= 0 {
                w.foes[j] = Enemy { 168.0, 5, 14.0 + rnd() * 10.0, 0.0, 0.0, (w.seed % 2) as i64 };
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
            if w.foes[j].x < w.px + 7.5 { w.foes[j].hp = 0; }
        }
    }

    // Brass shells spin, fall, bounce twice and settle on the dusty wasteland earth.
    for i in 160 {
        if w.shells[i].state == 1 {
            var s = w.shells[i];
            s.vy += 500.0 * STEP;
            s.x += s.vx * STEP;
            s.y += s.vy * STEP;
            s.rot += s.vrot * STEP;
            if s.y >= s.floor {
                s.y = s.floor;
                s.vy = -s.vy * 0.45;
                s.vx = s.vx * 0.55;
                s.vrot = s.vrot * 0.55;
                s.bounces += 1;
                if s.bounces >= 3 {
                    s.state = 2;
                    s.rot = (s.rot % 0.6) - 0.3;
                }
            }
            w.shells[i] = s;
        }
    }

    for i in 110 {
        if w.bits[i].life > 0.0 {
            let p = w.bits[i];
            w.bits[i].x = p.x + p.vx * STEP;
            w.bits[i].y = p.y + p.vy * STEP;
            if p.kind == 1 {
                w.bits[i].vy = p.vy + 220.0 * STEP;
            } else if p.kind == 2 {
                w.bits[i].vx = p.vx * 0.96;
                w.bits[i].vy = p.vy * 0.96 - 10.0 * STEP;
            }
            w.bits[i].life = p.life - STEP;
        }
    }

    w.flash = max(0.0, w.flash - STEP);
    w.hit_pulse = max(0.0, w.hit_pulse - STEP);
    w.kick = w.kick * 0.92;
    w.trauma = max(0.0, w.trauma - 1.6 * STEP);
    let amp = w.trauma * w.trauma * 3.0;
    w.shx = (rnd() - 0.5) * 2.0 * amp;
    w.shy = (rnd() - 0.5) * 2.0 * amp;
    let target = if level < 6 { 0.0 } else if ctrl.action { 12.0 } else { 4.0 };
    w.lead += (target - w.lead) * 0.02;
}

// ---- drawing ----

// Positions in the simulation are flat: x across, y down the screen. Everyone stands on the
// line y = FY, so anything in the air above it is that far off the ground.
fn high(y: f64) -> f64 { max(0.4, FY - y) }

fn cactus(x: f64, y: f64, size: f64) {
    push3(x, y, 0, 0, 0, 0, size);
    rod3(0, 0, 0, 0, 0, 17, 2.6, "#58b368");
    shape3(BALL, 0, 0, 17, 5.2, 5.2, 5.2, "#58b368");
    for s in 2 {
        let side = s * 2 - 1.0;
        rod3(0, 0, 7 + s * 3, side * 6, 0, 7 + s * 3, 1.7, "#58b368");
        rod3(side * 6, 0, 7 + s * 3, side * 6, 0, 13 + s * 3, 1.7, "#58b368");
        shape3(BALL, side * 6, 0, 13 + s * 3, 3.4, 3.4, 3.4, "#58b368");
    }
    shape3(ROCK, 0.6, 1.4, 20, 3, 3, 2.4, "#ff7fb0");
    pop3();
}

fn barrel(x: f64, y: f64, c: const u8[:]) {
    shape3(DRUM, x, y, 7, 11, 11, 14, c);
    for k in 3 { shape3(DRUM, x, y, 1.4 + k * 5.6, 11.8, 11.8, 1.4, "#fff0d0"); }
}

fn desert(cx: f64, cy: f64) {
    scene3(sim_time(), 0, 0.5, 1.05, "#37b3f0", "#ffd9a0", 80 - cx, -10 + cy, 16, 420);
    shape3(BLOCK, 80, 20, -3, 420, 180, 6, "#ffbf78", GRAIN);
    for i in 9 { shape3(BALL, 0 + i * 26 + 9 * scenic_seed(i), -8 + 44 * scenic_seed(i + 5), -0.9, 30, 13, 2.4, "#ffcf90"); }
    // Mesas behind, in stripes.
    for i in 7 {
        let x = -46 + i * 42.0;
        let r = 15 + 6 * scenic_seed(i);
        for k in 3 + i % 2 { shape3(DRUM, x, -74 - (i % 2) * 14, 5 + k * 9, r * 2.4 - k * 5, r * 2 - k * 4, 9.4, ["#ff9a5c", "#ffc07a", "#f5835a", "#ffb06c"][(k + i) % 4]); }
    }
    cactus(12, -34, 1.5);
    cactus(66, -40, 1.2);
    cactus(122, -36, 1.6);
    cactus(168, -30, 1.3);
    barrel(28, -32, "#ff5f5c");
    barrel(37, -36, "#4fa8e0");
    barrel(146, -34, "#ff5f5c");
    for i in 8 { shape3(ROCK, 2 + i * 23.0, -44 + 5 * scenic_seed(i), 3, 13 + 8 * scenic_seed(i + 3), 9, 9 + 5 * scenic_seed(i + 8), "#e08a60", GRAIN, i); }
    // Bullet marks in the sand.
    for h in w.holes { if h.on { shape3(DRUM, h.x, h.y - FY, 0.1, h.r * 3, h.r * 2.4, 0.6, "#8a5038"); } }
}

// A bandit: a walking dustbin with one eye.
fn bandit(x: f64, phase: f64, flash: bool, variant: i64, kb: f64) {
    push3(x, 0, 0, PI - 0.6, 0, -kb * 0.012, 1.25);
    let body = if flash { "#ffffff" } else if variant == 0 { "#8f6be0" } else { "#e0507c" };
    let glow = if flash { NEON } else { 0.0 };
    for s in 2 {
        let side = s * 2 - 1.0;
        let step = sin(phase) * side;
        rod3(0, side * 2.2, 4, step * 2.4, side * 2.4, 0.8, 1.2, "#3a2a4a");
        shape3(ROUND, step * 2.4 + 0.8, side * 2.4, 0.9, 4.6, 3.2, 2, "#3a2a4a");
        rod3(0, side * 4.6, 8, 4.6, side * 4.4, 7, 1.2, body, glow);
    }
    shape3(DRUM, 0, 0, 7.4, 10, 10, 8.6, body, glow);
    shape3(BALL, 0, 0, 11.6, 10.4, 10.4, 8.4, if flash { "#ffffff" } else { "#c9d0ec" }, if flash { NEON } else { METAL });
    shape3(DRUM, 0, 0, 11.4, 11, 11, 1.2, if flash { "#ffffff" } else { "#5a4a78" });
    for s in 2 { shape3(CONE, 0, s * 8 - 4.0, 15.6, 2.4, 2.4, 4.6, if flash { "#ffffff" } else { "#ffe9c0" }, 0, 0, 0.5 - s); }
    if !flash {
        shape3(BALL, 4.4, 0, 11.8, 3, 5.4, 4.4, "#fff7d6");
        shape3(BALL, 5.8, 0, 11.6, 1, 2.2, 2.6, "#e01f3c");
        rod3(5, -4.4, 7, 11, -3.4, 7, 1.1, "#4a4468", METAL);
    }
    pop3();
}

fn fallen(c: Corpse) {
    push3(c.x, 1 + c.lean * 8, 2.6, PI - 0.6 + c.lean, 0, -PI / 2 + 0.2, 1.15);
    let body = if c.variant == 0 { "#7355bc" } else { "#b84468" };
    shape3(DRUM, 0, 0, 1, 10, 10, 8, body);
    shape3(BALL, 0, 0, 5.4, 10, 10, 8, "#a4aac4", METAL);
    for s in 2 { rod3(0, s * 4 - 2.0, -2, 2, s * 6 - 3.0, -7, 1.2, "#3a2a4a"); }
    pop3();
    shape3(DRUM, c.x, 1 + c.lean * 8, 0.05, 22, 15, 0.5, "#c9785c");
}

// The hero: a green frog with a gun as long as itself.
fn frog() {
    let kick = if level >= 3 { w.kick } else { 0.0 };
    let phase = w.px * 0.55;
    push3(w.px - kick * 3, 0, 0, 0.28, 0, -kick * 0.13, 1.3);
    let green = "#4fe07c";
    for s in 2 {
        let side = s * 2 - 1.0;
        let step = sin(phase) * side;
        rod3(0, side * 2.2, 4.4, step * 2.4, side * 2.8, 0.8, 1.3, green);
        shape3(ROUND, step * 2.4 + 1, side * 2.8, 0.8, 5.4, 3.6, 1.8, "#ff8a3c");
    }
    shape3(BALL, 0, 0, 7, 9, 9, 9, "#ff8a3c");
    shape3(BALL, 0.6, 0, 13, 10.6, 11.6, 8.6, green);
    shape3(BALL, 2.4, 0, 11.6, 8, 9.6, 4.6, "#d4ffc0");
    for s in 2 {
        let side = s * 2 - 1.0;
        shape3(BALL, 1.6, side * 3.2, 17, 4.6, 4.4, 4.8, green);
        shape3(BALL, 3, side * 3.2, 17.2, 3, 3.4, 3.6, "#ffffff");
        shape3(BALL, 4.3, side * 3.2, 17.1, 1, 1.7, 2, "#241a3c");
    }
    // A scarf that whips with each shot.
    shape3(DRUM, 0, 0, 9.6, 9.4, 9.4, 1.8, "#ff4f74");
    for s in 2 { rod3(-4, 0, 9.6, -10 - kick * 2, s * 3 - 1.5, 9 + 2 * sin(sim_time() * 11 + s), 0.9, "#ff4f74"); }
    // The gun slides back further than the body.
    push3(-kick * 3, 4.6, 8, 0, 0, -kick * 0.1);
    shape3(ROUND, 5, 0, 0, 14, 3.4, 4, "#5b6fe0", METAL);
    rod3(10, 0, 0.6, 17, 0, 0.6, 1.5, "#e8ecff", METAL);
    shape3(DRUM, 16.4, 0, 0.6, 4.8, 4.8, 3, "#ffcf3c", METAL, 0, 0, PI / 2);
    shape3(DRUM, 5, 0, -3.4, 5, 5, 2.6, "#ffcf3c", METAL, 0, PI / 2);
    shape3(BALL, 1.4, 0, -1.8, 3.4, 3.4, 3.4, green);
    shape3(BALL, 9.4, 0, -1.8, 3.4, 3.4, 3.4, green);
    pop3();
    pop3();
}

fn meter() {
    round_rect(4, 4, 152, 11, 4, "rgba(60,26,88,0.92)");
    label("FEEL", 8.4, 7.4, "#ffd9a0", 4.6);
    for i in 6 { round_rect(25 + i * 7.4, 6.6, 6, 5.8, 1.6, if i < level { "#ffc02e" } else { "#7a5a9c" }); }
    var name: const u8[:] = "TINY SLOW BULLETS";
    if level == 1 { name = "BIG FAST BULLETS"; }
    if level == 2 { name = "+ FLASH AND PUFFS"; }
    if level == 3 { name = "+ RECOIL AND SPREAD"; }
    if level == 4 { name = "+ KNOCKBACK, CORPSES"; }
    if level == 5 { name = "+ SHELLS THAT STAY"; }
    if level == 6 { name = "+ CAMERA KICK, SHAKE"; }
    label(name, 152, 7.4, WHITE, 4.6, 2);
}

export "gun-feel" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    level = clamp(number_control("feel", 6.0) + 0.5, 0.0, 6.0) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)));
    }

    // The camera leads toward where we aim, is kicked back by each shot, and shakes.
    let cx = -w.lead + (if level >= 6 { w.kick * 1.8 + w.shx } else { 0.0 });
    let cy = if level >= 6 { w.shy } else { 0.0 };
    desert(cx, cy);
    for c in w.dead { if c.on { fallen(c); } }

    // Spent brass. Every shell has its own spot on the ground, nearer or further away.
    for s in w.shells {
        if s.state > 0 {
            shape3(DRUM, s.x, s.floor - FY, max(0.6, s.floor - s.y), 1.7, 1.7, 3.6, "#ffcf3c", METAL, s.floor, 0, PI / 2 + s.rot);
        }
    }
    for e in w.foes { if e.hp > 0 { bandit(e.x, e.x * 0.5, level >= 4 && e.flash > 0, e.variant, e.kb); } }
    frog();

    for b in w.shots {
        if !b.on { continue; }
        let z = high(b.y);
        if level >= 1 {
            let a = atan2(b.vy, b.vx);
            push3(b.x, 5, z, 0, 0, a);
            shape3(BALL, 0, 0, 0, 13, 5.4, 5.4, "#ffb01f", NEON);
            shape3(BALL, 2, 1, 0, 8, 4, 3.6, "#fff6c0", NEON);
            pop3();
        } else {
            shape3(ROCK, b.x, 5, z, 1.8, 1.8, 1.8, "#6a5a70");
        }
    }

    for p in w.bits {
        if p.life <= 0 { continue; }
        let u = clamp(p.life / max(0.01, p.max_life), 0.0, 1.0);
        let z = high(p.y);
        if p.kind == 2 {
            let d = p.size * 1.5 * (1.6 - 0.8 * u) * min(1.0, u * 2.4);
            shape3(BALL, p.x, 5, z, d, d, d, "#fff4e4");
        } else if p.kind == 1 {
            shape3(BLOCK, p.x, 4, z, p.size * 1.5, p.size * 1.5, p.size * 1.5, "#b494f0", METAL, p.life * 20, p.life * 14);
        } else {
            rod3(p.x, 5, z, p.x - p.vx * 0.03, 5, z + p.vy * 0.03, 0.6, "#ffe27a", NEON);
        }
    }

    // One bright frame at the muzzle, bigger than the bullet.
    if level >= 2 && w.flash > 0 {
        let u = w.flash / 0.058;
        let x = w.px + 24;
        let z = 11.4;
        light3(x, 8, z, 40 * u);
        shape3(BALL, x, 7, z, 11 * u + 4, 6, 8 * u + 3, "#fff6c8", NEON);
        for k in 7 {
            let a = k * 0.898 + w.flash_seed;
            let long = (if k % 2 == 0 { 15.0 } else { 9.0 }) * (if cos(a) > 0.2 { 1.4 } else { 0.8 }) * (0.6 + 0.4 * u);
            shape3(GEM, x + long * 0.4 * cos(a), 7, z + long * 0.4 * sin(a), 4, 3, long, "#ffb52e", NEON, 0, 0, PI / 2 - a);
        }
    }
    finish3();
    meter();
}
