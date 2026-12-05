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

fn draw_enemy(e: Enemy) {
    let dazed = e.state == 2;
    let pulse = 0.5 + 0.5 * sin(sim_time() * 14);
    if dazed {
        // The cue: an orange glow that pulses while the enemy can be finished.
        additive(true);
        opacity(0.25 + 0.25 * pulse);
        ell(e.x, e.y, 11, 11, "#ff8a1f");
        opacity(0.5);
        ell(e.x, e.y, 8, 8, "#ffb347");
        opacity(1);
        additive(false);
        ring(e.x, e.y, 9 + 1.5 * pulse, "#ffb347");
    }
    ell(e.x, e.y + 3, 6, 2.5, "#00000070");
    let body = if e.flash > 0 { WHITE } else if dazed { "#ffb347" } else { "#d94a63" };
    ell(e.x, e.y, 5.5, 5.5, body);
    ell(e.x - 1.5, e.y - 1, 1, 1, INK);
    ell(e.x + 1.5, e.y - 1, 1, 1, INK);
    // Small hp bar.
    rect(e.x - 5, e.y - 9, 10, 1.5, "#00000090");
    rect(e.x - 5, e.y - 9, 10 * max(0.0, e.hp) / ENEMY_HP, 1.5, if dazed { "#ffb347" } else { RED });
}

fn draw_orb(o: Orb) {
    additive(true);
    opacity(0.4);
    ell(o.x, o.y, 4, 4, MOSS);
    opacity(1);
    additive(false);
    rect(o.x - 1, o.y - 2.5, 2, 5, "#b8ffd8");
    rect(o.x - 2.5, o.y - 1, 5, 2, "#b8ffd8");
}

export "glory-kill" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    drops = toggle("drops");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)));
    }

    rect(0, 0, 160, 100, "#0c0e1a");
    rect(LEFT, TOP, RIGHT - LEFT, BOTTOM - TOP, "#1a1e34");
    for i in 8 {
        line(LEFT + (i + 1) * 16.4, TOP, LEFT + (i + 1) * 16.4, BOTTOM, "#20254a");
    }
    for i in 5 {
        line(LEFT, TOP + (i + 1) * 13.5, RIGHT, TOP + (i + 1) * 13.5, "#20254a");
    }
    box(LEFT, TOP, RIGHT - LEFT, BOTTOM - TOP, "#4a5080");

    for i in 32 {
        if w.orbs[i].on { draw_orb(w.orbs[i]); }
    }
    for j in 8 {
        if w.foes[j].state > 0 { draw_enemy(w.foes[j]); }
    }
    if w.ring.age < 0.35 {
        opacity(1 - w.ring.age / 0.35);
        ring(w.ring.x, w.ring.y, 4 + w.ring.age * 50, WHITE);
        opacity(1);
    }

    for i in 16 {
        let b = w.shots[i];
        if b.on { line(b.x, b.y, b.x - b.vx * 0.03, b.y - b.vy * 0.03, "#ffe9a8"); }
    }

    // The player, a blob with a nub pointing where it aims.
    if w.lunge > 0 {
        line(w.lx, w.ly, w.x, w.y, WHITE);
    }
    ell(w.x, w.y + 3, 6, 2.5, "#00000070");
    let hurt = w.hurt > 0;
    ell(w.x, w.y, 5, 5, if hurt { RED } else { SKY });
    ell(w.x + cos(w.aim) * 5, w.y + sin(w.aim) * 5, 2, 2, WHITE);
    if w.heal > 0 { ring(w.x, w.y, 7, MOSS); }

    // Health and kills.
    rect(3, 3, 52, 7, "#000000b0");
    rect(4, 4, 50 * w.hp / MAX_HP, 5, if w.hp < 30 { RED } else { MOSS });
    if !playing() {
        let m = mood(w);
        if m == 2 { label("PUSHING IN", 58, 5, "#ffb347", 4.5); }
        if m == 3 { label("RETREATING", 58, 5, RED, 4.5); }
    }
    label("KILLS", 154, 2, "#8d93b8", 4, 2);
    label_number(w.kills, 0, 154, 7, WHITE, 5, 2);
    signal_jump(clock.prev.jump);
}
