namespace glory_kill_lesson;
import stage;
import kit;
import std;
import math;

// Push-forward combat: a badly hurt enemy staggers and glows. Finishing it up close drops
// health, so the way to heal is to charge in. Without the drops, the player has to hide.

let LOOP = 16.0;
let LEFT = 6.0;
let RIGHT = 154.0;
let TOP = 14.0;
let BOTTOM = 95.0;
let SPEED = 40.0;
let MAX_HP = 100.0;
let ENEMY_HP = 56.0;
let STAGGER_AT = 12.0;     // an enemy at or below this much health staggers
let STAGGER_TIME = 4.0;    // seconds it stays dazed before it recovers
let REACH = 13.0;          // how close the player must be to start a glory kill
let LUNGE = 0.16;          // seconds the finishing dash takes

// state 0 free slot, 1 chasing, 2 staggered
struct Enemy { x: f64 = 0, y: f64 = 0, hp: f64 = 0, state: i64 = 0, t: f64 = 0, cd: f64 = 0, flash: f64 = 0 }
struct Bullet { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, on: bool = false }
// A health pickup that bursts out of a finished enemy, then flies to the player.
struct Orb { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, age: f64 = 0, on: bool = false }
struct Ring { x: f64 = 0, y: f64 = 0, age: f64 = 9 }

struct World {
    x: f64 = 80, y: f64 = 60,
    hp: f64 = 70,
    aim: f64 = 0,
    cd: f64 = 0,
    hurt: f64 = 0,
    heal: f64 = 0,           // brief glow after healing
    lunge: f64 = 0,          // seconds of dash left, 0 when not dashing
    lx: f64 = 0, ly: f64 = 0, target: i64 = -1,
    kills: i64 = 0,
    spawn: f64 = 0.3,
    seed: i64 = 11,
    foes: Enemy[8] = [Enemy {}; 8],
    shots: Bullet[16] = [Bullet {}; 16],
    orbs: Orb[32] = [Orb {}; 32],
    orb_head: i64 = 0,
    ring: Ring = Ring {},
}
var w = World {};
var drops = true;

fn rnd() -> f64 {
    w.seed = (w.seed * 1103515245 + 12345) % 2147483648;
    return ((w.seed / 65536) % 32768) / 32768.0;
}

// The closest enemy in a state, or -1.
fn closest(state: i64, from_x: f64, from_y: f64, world: World) -> i64 {
    var best = -1;
    var best_d = 9999.0;
    for i in 8 {
        let e = world.foes[i];
        if e.state == state {
            let d = hypot(e.x - from_x, e.y - from_y);
            if d < best_d {
                best_d = d;
                best = i;
            }
        }
    }
    return best;
}

fn nearest_foe_distance(world: World) -> f64 {
    var best = 9999.0;
    for i in 8 {
        let e = world.foes[i];
        if e.state > 0 { best = min(best, hypot(e.x - world.x, e.y - world.y)); }
    }
    return best;
}

// Steer away from every enemy, with a pull toward the middle so the player never gets cornered.
fn flee(world: World) -> Input {
    var fx = (80.0 - world.x) * 0.012;
    var fy = (55.0 - world.y) * 0.012;
    for i in 8 {
        let e = world.foes[i];
        if e.state > 0 {
            let dx = world.x - e.x;
            let dy = world.y - e.y;
            let d = max(hypot(dx, dy), 1.0);
            fx += dx / d * 900.0 / (d * d + 200.0);
            fy += dy / d * 900.0 / (d * d + 200.0);
        }
    }
    let len = max(hypot(fx, fy), 0.001);
    return Input { x: fx / len, y: fy / len, action: true };
}

// What the autopilot is doing: 1 fighting, 2 charging a staggered enemy, 3 running away.
// With drops on it charges at any staggered enemy. With drops off it only fights while
// healthy and runs from the crowd when hurt.
fn mood(world: World) -> i64 {
    if drops && closest(2, world.x, world.y, world) >= 0 && world.hp > 15 { return 2; }
    if world.hp < (if drops { 30.0 } else { 55.0 }) { return 3; }
    return 1;
}

fn replay(world: World) -> Input {
    let m = mood(world);
    if m == 2 {
        let e = world.foes[closest(2, world.x, world.y, world)];
        let dx = e.x - world.x;
        let dy = e.y - world.y;
        let d = max(hypot(dx, dy), 0.001);
        return Input { x: dx / d, y: dy / d, action: true };
    }
    if m == 3 { return flee(world); }
    // Healthy: keep a little distance from the nearest chaser and circle it while shooting.
    let c = closest(1, world.x, world.y, world);
    if c < 0 { return Input { x: 0.0, y: 0.0, action: true }; }
    let e = world.foes[c];
    let dx = e.x - world.x;
    let dy = e.y - world.y;
    let d = max(hypot(dx, dy), 0.001);
    let toward = if d < 10 { -1.0 } else if d > 18 { 0.6 } else { 0.0 };
    let mx = dx / d * toward - dy / d * 0.7;
    let my = dy / d * toward + dx / d * 0.7;
    let len = max(hypot(mx, my), 0.001);
    return Input { x: mx / len, y: my / len, action: true };
}

fn add_orb(x: f64, y: f64) {
    let a = rnd() * 6.2832;
    let v = 30 + rnd() * 40;
    w.orbs[w.orb_head] = Orb { x, y, cos(a) * v, sin(a) * v, 0, true };
    w.orb_head = (w.orb_head + 1) % 32;
}

fn finish_enemy(i: i64) {
    let e = w.foes[i];
    w.foes[i].state = 0;
    w.kills += 1;
    w.ring = Ring { e.x, e.y, 0 };
    if drops {
        for k in 5 { add_orb(e.x, e.y); }
    }
}

fn step(ctrl: Pad) {
    w.cd -= STEP;
    w.hurt = max(0.0, w.hurt - STEP);
    w.heal = max(0.0, w.heal - STEP);
    w.ring.age += STEP;

    if w.lunge > 0 {
        // The finishing dash: fast, and nothing can touch the player during it.
        w.lunge -= STEP;
        let e = w.foes[w.target];
        let u = 1 - max(0.0, w.lunge) / LUNGE;
        let dx = e.x - w.lx;
        let dy = e.y - w.ly;
        let d = max(hypot(dx, dy), 0.001);
        let gap = max(0.0, d - 6.0);
        w.x = w.lx + dx / d * gap * u;
        w.y = w.ly + dy / d * gap * u;
        w.aim = atan2(dy, dx);
        if w.lunge <= 0 {
            finish_enemy(w.target);
            w.target = -1;
        }
    } else {
        let len = hypot(ctrl.x, ctrl.y);
        let k = if len > 1 { 1.0 / len } else { 1.0 };
        w.x = clamp(w.x + ctrl.x * k * SPEED * STEP, LEFT + 4, RIGHT - 4);
        w.y = clamp(w.y + ctrl.y * k * SPEED * STEP, TOP + 4, BOTTOM - 4);

        // Held fire: a glory kill if a staggered enemy is in reach, otherwise a shot.
        let s = closest(2, w.x, w.y, w);
        if ctrl.action && s >= 0 && hypot(w.foes[s].x - w.x, w.foes[s].y - w.y) < REACH {
            w.lunge = LUNGE;
            w.lx = w.x;
            w.ly = w.y;
            w.target = s;
        } else {
            let c = closest(1, w.x, w.y, w);
            if c >= 0 { w.aim = atan2(w.foes[c].y - w.y, w.foes[c].x - w.x); }
            if ctrl.action && c >= 0 && w.cd <= 0 {
                w.cd = 0.17;
                for i in 16 {
                    if !w.shots[i].on {
                        w.shots[i] = Bullet { w.x, w.y, cos(w.aim) * 150, sin(w.aim) * 150, true };
                        break;
                    }
                }
            }
        }
    }

    // Slow recovery, but only while nothing is close. This is what hiding buys.
    if nearest_foe_distance(w) > 40 { w.hp = min(MAX_HP, w.hp + 3.5 * STEP); }

    for i in 16 {
        if w.shots[i].on {
            w.shots[i].x += w.shots[i].vx * STEP;
            w.shots[i].y += w.shots[i].vy * STEP;
            let b = w.shots[i];
            if b.x < LEFT || b.x > RIGHT || b.y < TOP || b.y > BOTTOM { w.shots[i].on = false; }
            for j in 8 {
                // Shots only hurt enemies that are still moving. A dazed one waits for the finisher.
                if w.shots[i].on && w.foes[j].state == 1 && hypot(b.x - w.foes[j].x, b.y - w.foes[j].y) < 6 {
                    w.shots[i].on = false;
                    w.foes[j].hp -= 8;
                    w.foes[j].flash = 0.08;
                    if w.foes[j].hp <= STAGGER_AT {
                        w.foes[j].state = 2;
                        w.foes[j].t = STAGGER_TIME;
                    }
                }
            }
        }
    }

    w.spawn -= STEP;
    if w.spawn <= 0 {
        for j in 8 {
            if w.foes[j].state == 0 {
                let side = rnd();
                let ex = if side < 0.5 { LEFT + 3 } else { RIGHT - 3 };
                w.foes[j] = Enemy { ex, TOP + 4 + rnd() * (BOTTOM - TOP - 8), ENEMY_HP, 1, 0, 0.4, 0 };
                break;
            }
        }
        w.spawn = 0.6 + rnd() * 0.4;
    }

    for j in 8 {
        let e = w.foes[j];
        if e.state > 0 {
            w.foes[j].flash = max(0.0, e.flash - STEP);
            w.foes[j].cd -= STEP;
            if e.state == 1 {
                let dx = w.x - e.x;
                let dy = w.y - e.y;
                let d = max(hypot(dx, dy), 0.001);
                if d > 7 {
                    w.foes[j].x = e.x + dx / d * 30.0 * STEP;
                    w.foes[j].y = e.y + dy / d * 30.0 * STEP;
                } else if e.cd <= 0 && w.lunge <= 0 {
                    w.hp -= 18;
                    w.hurt = 0.2;
                    w.foes[j].cd = 0.8;
                }
            } else {
                w.foes[j].t = e.t - STEP;
                if w.foes[j].t <= 0 {
                    w.foes[j].state = 1;
                    w.foes[j].hp = 20;
                }
            }
        }
    }

    for i in 32 {
        if w.orbs[i].on {
            var o = w.orbs[i];
            o.age += STEP;
            // First they scatter and slow down, then they home in on the player.
            let dx = w.x - o.x;
            let dy = w.y - o.y;
            let d = max(hypot(dx, dy), 0.001);
            if o.age < 0.3 {
                o.vx = o.vx * 0.96;
                o.vy = o.vy * 0.96;
            } else {
                o.vx += dx / d * 600 * STEP;
                o.vy += dy / d * 600 * STEP;
                let sp = hypot(o.vx, o.vy);
                if sp > 140 {
                    o.vx = o.vx / sp * 140;
                    o.vy = o.vy / sp * 140;
                }
            }
            o.x += o.vx * STEP;
            o.y += o.vy * STEP;
            if d < 4 && o.age > 0.3 {
                o.on = false;
                w.hp = min(MAX_HP, w.hp + 4);
                w.heal = 0.25;
            }
            w.orbs[i] = o;
        }
    }

    // Down: stand back up at full health with the room cleared.
    if w.hp <= 0 {
        w.hp = 70;
        for j in 8 { w.foes[j].state = 0; }
    }
}

// ---- drawing ----

let PITCH = 1.02;        // how far the camera looks down
// The floor is stretched away from us, so that after the tilt one unit of play is one unit of
// stage in both directions.
fn down(y: f64) -> f64 { return y / sin(PITCH); }

fn arena(t: f64) {
    scene3(t, 0, PITCH, 1, "#4a1f6e", "#ff7a4a", 80, down(50), 0, 100000);
    // A pool of candy lava round a tiled platform.
    shape3(BLOCK, 80, down(50), -14, 300, 220, 4, "#ff6a2e", WAVES);
    let deep = down(BOTTOM) - down(TOP);
    let mid = (down(TOP) + down(BOTTOM)) / 2;
    shape3(ROUND, 80, mid, -5, RIGHT - LEFT + 8, deep + 8, 8, "#5a3a9c");
    for i in 10 {
        for j in 6 {
            let c = if (i + j) % 2 == 0 { "#c79cff" } else { "#b588f6" };
            shape3(ROUND, LEFT + (i + 0.5) * 14.8, down(TOP) + (j + 0.5) * deep / 6, -1.2, 14.5, deep / 6 - 0.3, 2.4, c);
        }
    }
    // Two gates where the imps come in, and torches on the corners.
    for s in 2 {
        let x = 3 + s * 154.0;
        for k in 6 { shape3(ROUND, x, down(TOP) + (k + 0.5) * deep / 6, 2, 5, deep / 6 - 1, 8, if k % 2 == 0 { "#ff5f7c" } else { "#ffd76a" }); }
        for k in 2 {
            let y = down(TOP) + k * deep;
            shape3(DRUM, x, y, 3, 8, 8, 12, "#7a55d0");
            shape3(DRUM, x, y, 9.4, 9.4, 9.4, 1.6, "#ffd23c", METAL);
            shape3(GEM, x, y, 14 + sin(t * 13 + k + s), 5, 5, 9, "#ffb02e", NEON, t * 5);
        }
    }
    for i in 9 { shape3(ROCK, (i * 37 % 170) - 4, down(4) - (i % 2) * 3, -10, 11, 8, 6, "#8a3f7c", 0, i); }
}

// Characters lean back a little, so the camera sees their faces.
fn stand(x: f64, y: f64, z: f64, face: f64, size: f64) {
    push3(x, down(y), z, 0, 0.42);
    push3(0, 0, 0, face + 0.55 * cos(face), 0, 0, size);
}
fn stood() { pop3(); pop3(); }

fn imp(i: i64, e: Enemy, t: f64) {
    let dazed = e.state == 2;
    let near = hypot(e.x - w.x, e.y - w.y) < REACH * 1.45;
    let face = atan2(w.y - e.y, w.x - e.x);
    let beat = t * 11 + i * 1.7;
    let hop = if dazed { 0.0 } else { 2.2 * abs(sin(beat)) };
    let squash = if dazed { 0.84 + 0.05 * sin(t * 6) } else { 1 + 0.1 * sin(beat * 2) };
    let skin = if e.flash > 0 { "#ffffff" } else if dazed { "#ffd23c" } else { ["#ff4f6e", "#4f8cff", "#ff8a2e"][i % 3] };
    let glow = if e.flash > 0 || dazed && sin(t * 15) > 0.5 { NEON } else { 0.0 };
    stand(e.x, e.y, hop + 0.2, face, 1.0);
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(BALL, 1 + (if dazed { 1.0 } else { sin(beat) * s * 1.6 }), s * 2.4, 0.8, 3.8, 2.8, 2, "#3a2060");
        rod3(0, s * 4, 5, 2.6, s * 5.6, if dazed { 2.0 } else { 7 + sin(beat) * s }, 1, skin, glow);
    }
    shape3(BALL, 0, 0, 5.4 * squash, 9.4, 10, 9.6 * squash, skin, glow);
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(CONE, -0.4, s * 3.3, 10.8 * squash, 2.6, 2.6, 4.6, "#fff4dc", 0, 0, s * -0.4);
        shape3(BALL, 3.5, s * 1.9, 6.6 * squash, 2.2, 2.9, if dazed { 1.8 } else { 3.2 }, "#ffffff");
        shape3(BALL, 4.5, s * 1.8, 6.4 * squash, 0.9, 1.2, if dazed { 1.0 } else { 1.7 }, "#24103c");
        shape3(CONE, 4, s * 1.4, 3 * squash, 1.1, 1.1, 1.8, "#ffffff", 0, 0, PI);
    }
    shape3(BALL, 3.8, 0, 3.7 * squash, 1.8, 4.6, 1.4, "#5a1440");
    stood();
    if dazed {
        // The cue. A gold ring on the floor, solid once you are close enough to finish.
        let r = 9 + sin(t * 9);
        for k in 20 {
            if !near && k % 2 == 1 { continue; }
            let a = k * PI / 10 + t * 2;
            shape3(ROUND, e.x + r * cos(a), down(e.y) + r * sin(a), 0.6, 1.4, 3, 1, if near { "#fff27a" } else { "#ffb02e" }, NEON, a);
        }
        for k in 4 {
            let a = t * 5 + k * PI / 2;
            shape3(GEM, e.x + 5.4 * cos(a), down(e.y) + 3.4 * sin(a) - 4, 13, 2, 2, 2.4, "#fff6c0", NEON, a);
        }
    }
}

// A heart, made of two balls and a cone.
fn heart(x: f64, y: f64, z: f64, size: f64, t: f64) {
    push3(x, down(y), z, 0.4 * sin(t * 6 + x), 0.5, 0, size);
    for k in 2 { shape3(BALL, k * 1.7 - 0.85, 0, 0.6, 2.2, 1.6, 2.2, "#ff4f8a", NEON); }
    shape3(CONE, 0, 0, -0.9, 3.5, 1.5, 2.8, "#ff4f8a", NEON, 0, PI);
    pop3();
}

// The player: a rabbit knight with a big blaster.
fn knight(t: f64) {
    let dash = w.lunge > 0;
    let hurt = w.hurt > 0 && (t * 24) % 1 < 0.5;
    let steel = if hurt { "#ffffff" } else { "#4fe0c0" };
    let fur = if hurt { "#ffffff" } else { "#fff4ec" };
    let glow = if hurt { NEON } else { 0.0 };
    let beat = t * 13;
    stand(w.x, w.y, if dash { 2.0 } else { 0.3 }, w.aim, 1.06);
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(ROUND, 0.6 + sin(beat) * s * 1.8, s * 2.2, 1, 4.6, 3, 2.2, "#3a4a9c");
        shape3(BALL, 0, s * 4, 6.4, 4, 3.4, 4, steel, METAL);
    }
    shape3(ROUND, 0, 0, 5, 6.6, 7.4, 6.4, steel, METAL);
    shape3(ROUND, 3, 0, 5.4, 1.2, 3.6, 3, "#ffd23c", METAL);
    // A short cape that streams out in a dash.
    push3(-3, 0, 7.6, 0, 0, if dash { 1.2 } else { 0.3 + 0.12 * sin(beat) });
    shape3(ROUND, 0, 0, -3.4, 1, 7, 7.4, "#ff4f6e");
    pop3();
    push3(0.4, 0, 11);
    shape3(BALL, 0, 0, 0, 7.6, 8, 7.2, fur, glow);
    shape3(DRUM, -0.2, 0, 1.7, 8, 8.4, 2, steel, METAL);
    for k in 2 {
        let s = k * 2 - 1.0;
        shape3(BALL, 3.2, s * 1.7, -0.2, 1, 1.3, 2, "#2a1448");
        push3(-0.6, s * 1.8, 2.6, 0, 0, if dash { -0.9 } else { -0.2 - 0.1 * sin(beat + k) });
        shape3(BALL, 0, 0, 3.4, 1.8, 2.6, 7.4, fur, glow);
        shape3(BALL, 0.6, 0, 3.4, 1.2, 1.6, 5.4, "#ff9fc4");
        pop3();
    }
    shape3(BALL, 3.7, 0, -1.4, 1, 1.4, 1, "#ff6f9c");
    pop3();
    if dash {
        // The finisher: both fists out in front.
        for k in 2 { shape3(BALL, 7, k * 3 - 1.5, 6.4, 4.6, 3.6, 4, "#ffe27a", NEON); }
    } else {
        let kick = max(0.0, w.cd) / 0.17;
        shape3(ROUND, 5 - kick * 1.6, 3.2, 5.4, 9, 2.8, 3.4, "#ff8a2e", METAL);
        rod3(8 - kick * 1.6, 3.2, 5.8, 12 - kick * 1.6, 3.2, 5.8, 1.1, "#fff4dc", METAL);
        if w.cd > 0.115 { shape3(GEM, 15, 3.2, 5.8, 4, 4, 7, "#fff27a", NEON, 0, 0, PI / 2); }
    }
    stood();
    if w.heal > 0 {
        let u = 1 - w.heal / 0.25;
        for k in 12 {
            let a = k * PI / 6;
            shape3(GEM, w.x + (6 + 6 * u) * cos(a), down(w.y) + (6 + 6 * u) * sin(a), 2 + 6 * u, 1.6, 1.6, 2.6, "#7dff9c", NEON);
        }
    }
}

fn hud() {
    let low = w.hp < 30;
    round_rect(20, 3, 58, 9.4, 3, "rgba(44,26,110,0.94)");
    ell(25.2, 6.8, 1.6, 1.6, "#ff5f94");
    ell(27.8, 6.8, 1.6, 1.6, "#ff5f94");
    tri(23.8, 7.5, 29.2, 7.5, 26.5, 10.4, "#ff5f94");
    round_rect(32, 5.4, 43, 4.6, 2, "#1c1048");
    let fill = 43 * clamp(w.hp / MAX_HP, 0.0, 1.0);
    if fill > 3 { round_rect(32, 5.4, fill, 4.6, 2, if low { "#ff3f5e" } else { "#4fe08a" }); }
    round_rect(125, 3, 32, 9.4, 3, "rgba(44,26,110,0.94)");
    label("KILLS", 128.6, 5.6, "#d9ccff", 4.4);
    label_number(w.kills, 0, 153.6, 5.4, "#ffe27a", 4.8, 2);
    if !playing() {
        let m = mood(w);
        if m == 2 {
            round_rect(81, 3, 41, 9.4, 3, "rgba(200,110,10,0.95)");
            label("CHARGING IN", 101.5, 5.6, WHITE, 4.4, 1);
        }
        if m == 3 {
            round_rect(81, 3, 41, 9.4, 3, "rgba(150,24,60,0.95)");
            label("RUNNING", 101.5, 5.6, WHITE, 4.4, 1);
        }
    }
}

export "glory-kill" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    drops = toggle("drops");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)));
    }

    let t = sim_time();
    arena(t);
    for j in 8 { if w.foes[j].state > 0 { imp(j, w.foes[j], t); } }
    for o in w.orbs { if o.on { heart(o.x, o.y, 4 + 8 * max(0.0, 0.3 - o.age) / 0.3, 1.25, t); } }
    for b in w.shots {
        if b.on {
            let a = atan2(b.vy, b.vx);
            shape3(BALL, b.x, down(b.y), 5.4, 6, 2.6, 2.6, "#fff27a", NEON, a);
        }
    }
    if w.lunge > 0 {
        // Streaks behind the dash.
        for k in 5 {
            let side = (k - 2) * 1.8;
            let a = w.aim + PI / 2;
            rod3(w.lx + cos(a) * side, down(w.ly) + sin(a) * side, 3 + k, w.x + cos(a) * side, down(w.y) + sin(a) * side, 3 + k, 0.5, if k % 2 == 0 { "#ffffff" } else { "#ffd23c" }, NEON);
        }
    }
    if w.ring.age < 0.45 {
        // The burst when an imp is finished.
        let u = w.ring.age / 0.45;
        let x = w.ring.x;
        let y = down(w.ring.y);
        if u < 0.35 { shape3(BALL, x, y, 6, 20 * (1 - u), 20 * (1 - u), 14 * (1 - u), "#fff27a", NEON); }
        for k in 14 {
            let a = k * 0.449;
            let r = 4 + 20 * sqrt(u);
            let d = 5 * (1 - u);
            shape3(if k % 2 == 0 { BALL } else { GEM }, x + r * cos(a), y + r * sin(a), 4 + 12 * u * (1 - u) * (1 + k % 3), d, d, d, ["#ff8a2e", "#ffffff", "#ff5f94", "#ffe27a"][k % 4], if k % 2 == 0 { 0.0 } else { NEON });
        }
    }
    knight(t);
    finish3();

    // Health left, over each imp.
    for e in w.foes {
        if e.state != 1 { continue; }
        round_rect(e.x - 6, e.y - 14.4, 12, 2.6, 1.2, "#2a1448");
        round_rect(e.x - 5.5, e.y - 13.9, max(1.4, 11 * e.hp / ENEMY_HP), 1.6, 0.8, "#ff5f7c");
    }
    hud();
    signal_jump(clock.prev.jump);
}
