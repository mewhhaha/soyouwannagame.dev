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
    let pulse = 0.5 + 0.5 * sin(sim_time() * 15.0);
    let in_reach = hypot(e.x - w.x, e.y - w.y) < REACH * 1.45;

    // Iconic DOOM 2016 stagger highlight: blazing orange when within Glory Kill lunge reach,
    // pulsing electric cyan-orange when staggered further away!
    if dazed {
        let hot = in_reach || pulse > 0.55;
        let aura = if hot { "#ff7a14" } else { "#24dcff" };
        let rim = if hot { "#ffbe45" } else { "#7af2ff" };
        additive(true);
        opacity(0.32 + 0.30 * pulse);
        radial_glow(e.x, e.y, 13.5 + 2.0 * pulse, aura, "#00000000");
        opacity(0.82);
        ring_w(e.x, e.y, 8.6 + 1.4 * pulse, rim, 1.15, if in_reach { 0.0 } else { 2.5 }, 1.5);
        additive(false);
        opacity(1.0);
    }

    // Ground contact shadow.
    opacity(0.55);
    ell(e.x, e.y + 4.8, 6.2, 2.2, "#060304");
    opacity(1.0);

    // Horned Hell Imp / Demon body.
    let body_dark = if e.flash > 0 { WHITE } else if dazed { (if in_reach { "#b84312" } else { "#1a526e" }) } else { "#6b1b1f" };
    let body_mid = if e.flash > 0 { WHITE } else if dazed { (if in_reach { "#ff8826" } else { "#36c8f5" }) } else { "#b52f2c" };
    let horn_col = if e.flash > 0 { WHITE } else if dazed { "#ffe6a8" } else { "#d9c29c" };

    // Swept demon horns.
    tri(e.x - 3.6, e.y - 3.0, e.x - 1.4, e.y - 4.4, e.x - 6.6, e.y - 7.8, "#170b0b");
    tri(e.x - 3.4, e.y - 3.2, e.x - 1.8, e.y - 4.3, e.x - 6.1, e.y - 7.2, horn_col);
    tri(e.x + 3.6, e.y - 3.0, e.x + 1.4, e.y - 4.4, e.x + 6.6, e.y - 7.8, "#170b0b");
    tri(e.x + 3.4, e.y - 3.2, e.x + 1.8, e.y - 4.3, e.x + 6.1, e.y - 7.2, horn_col);

    // Armored demonic shoulders & head.
    ell(e.x, e.y + 0.5, 6.0, 5.4, "#1a0a0c");
    ell(e.x, e.y + 0.4, 5.2, 4.7, body_dark);
    ell(e.x, e.y - 0.6, 4.3, 3.8, body_mid);
    // Glowing demonic eyes & jagged maw.
    let eye_col = if dazed { "#fff5b8" } else { "#ffdf40" };
    tri(e.x - 3.0, e.y - 1.8, e.x - 0.8, e.y - 0.8, e.x - 2.6, e.y - 0.3, eye_col);
    tri(e.x + 3.0, e.y - 1.8, e.x + 0.8, e.y - 0.8, e.x + 2.6, e.y - 0.3, eye_col);
    rect(e.x - 2.0, e.y + 1.4, 4.0, 1.3, "#1a0808");
    rect(e.x - 1.2, e.y + 1.5, 0.8, 0.8, "#f0e2c8");
    rect(e.x + 0.4, e.y + 1.5, 0.8, 0.8, "#f0e2c8");

    // Crisp mini demon HP bar.
    round_rect(e.x - 5.8, e.y - 10.6, 11.6, 2.3, 0.7, "#0b0708");
    rect(e.x - 5.2, e.y - 10.1, 10.4 * max(0.0, e.hp) / ENEMY_HP, 1.3, if dazed { (if in_reach { "#ff9429" } else { "#3de6ff" }) } else { "#eb363e" });
}

fn draw_orb(o: Orb) {
    // Glowing faceted DOOM green health shard!
    additive(true);
    opacity(0.55);
    radial_glow(o.x, o.y, 5.2, "#3eff94", "#00000000");
    additive(false);
    opacity(1.0);
    quad(o.x, o.y - 3.0, o.x + 2.3, o.y, o.x, o.y + 3.0, o.x - 2.3, o.y, "#137a46");
    quad(o.x, o.y - 2.4, o.x + 1.7, o.y, o.x, o.y + 2.4, o.x - 1.7, o.y, "#48ff9b");
    quad(o.x, o.y - 2.0, o.x + 0.9, o.y - 0.3, o.x, o.y + 0.8, o.x - 0.9, o.y - 0.3, "#dcffea");
}

fn draw_arena() {
    // Fiery Martian Hell industrial arena backdrop.
    grad_rect(0.0, 0.0, 160.0, 100.0, "#1c0907", "#0b0506");
    draw_image("bg/doom-arena.webp", 0.0, 0.0, 160.0, 100.0);

    // Translucent dark industrial steel combat deck overlay so top-down gameplay pops crisply.
    opacity(0.54);
    round_rect(LEFT, TOP, RIGHT - LEFT, BOTTOM - TOP, 2.5, "#0d080a");
    opacity(0.18);
    for i in 8 {
        let gx = LEFT + (i + 1) * 16.4;
        line_w(gx, TOP + 1.0, gx, BOTTOM - 1.0, "#ff9952", 0.45);
    }
    for i in 5 {
        let gy = TOP + (i + 1) * 13.5;
        line_w(LEFT + 1.0, gy, RIGHT - 1.0, gy, "#ff9952", 0.45);
    }
    opacity(1.0);
    // Steel arena frame with fiery Hell-forge corner accents.
    box(LEFT, TOP, RIGHT - LEFT, BOTTOM - TOP, "#59484a");
    line_w(LEFT, TOP, LEFT + 8.0, TOP, "#ff7a29", 1.2);
    line_w(RIGHT - 8.0, TOP, RIGHT, TOP, "#ff7a29", 1.2);
    line_w(LEFT, BOTTOM, LEFT + 8.0, BOTTOM, "#ff7a29", 1.2);
    line_w(RIGHT - 8.0, BOTTOM, RIGHT, BOTTOM, "#ff7a29", 1.2);
}

fn draw_slayer() {
    let flip = cos(w.aim) < 0;
    let sh = 21.0;
    let sw = sh * 0.7396;

    // Blazing glory-kill lunge dash trail & afterimage!
    if w.lunge > 0 {
        additive(true);
        opacity(0.75);
        line_w(w.lx, w.ly, w.x, w.y, "#ff7e24", 4.5);
        opacity(0.95);
        line_w(w.lx, w.ly, w.x, w.y, "#fff0b8", 1.6);
        radial_glow(w.x, w.y, 12.0, "#ff8b26", "#00000000");
        additive(false);
        opacity(0.35);
        draw_frame("sprites/cosmonaut.webp", 0.0, 0.0, 1.0, 1.0, (w.lx + w.x) * 0.5 - sw * 0.5, (w.ly + w.y) * 0.5 - sh * 0.55, sw, sh, flip, 0.0);
        opacity(1.0);
    }

    // Contact shadow.
    opacity(0.58);
    ell(w.x, w.y + 6.0, 6.8, 2.2, "#050304");
    opacity(1.0);

    // Muzzle flash burst when firing the Super Shotgun.
    if w.cd > 0.115 && w.lunge <= 0 {
        let mx = w.x + cos(w.aim) * 8.5;
        let my = w.y + sin(w.aim) * 8.5;
        additive(true);
        opacity(0.88);
        radial_glow(mx, my, 7.5, "#ffe478", "#ff590000");
        ell(mx, my, 2.4, 2.4, "#ffffff");
        additive(false);
        opacity(1.0);
    }

    // Render DOOM Slayer sprite with aggressive lunge lean.
    let tilt = if w.lunge > 0 { (if flip { -0.26 } else { 0.26 }) } else { 0.0 };
    draw_frame("sprites/cosmonaut.webp", 0.0, 0.0, 1.0, 1.0, w.x - sw * 0.5, w.y - sh * 0.56, sw, sh, flip, tilt);

    // Healing emerald burst / damage crimson warning ring.
    if w.heal > 0 {
        let u = w.heal / 0.25;
        additive(true);
        opacity(0.75 * u);
        ring_w(w.x, w.y, 8.5 + (1.0 - u) * 5.0, "#48ff9b", 1.5);
        radial_glow(w.x, w.y, 11.0, "#38ff8c66", "#00000000");
        additive(false);
        opacity(1.0);
    }
    if w.hurt > 0 {
        let u = w.hurt / 0.2;
        additive(true);
        opacity(0.7 * u);
        ring_w(w.x, w.y, 9.0, "#ff2e3b", 1.8);
        additive(false);
        opacity(1.0);
    }
}

fn draw_hud() {
    // Sleek DOOM 2016 top-left health HUD bar inside dark armored frame (clear of play cue).
    opacity(0.86);
    round_rect(21.0, 4.5, 49.0, 9.8, 2.0, "#0b0e12");
    opacity(1.0);
    box(21.0, 4.5, 49.0, 9.8, "#3e5363");
    // Health cross badge.
    rect(24.2, 6.9, 1.6, 5.0, if w.hp < 30 { "#ff3b47" } else { "#48f08c" });
    rect(22.5, 8.6, 5.0, 1.6, if w.hp < 30 { "#ff3b47" } else { "#48f08c" });
    // Segmented glowing HP bar.
    let bx = 30.5;
    let bw = 36.5;
    rect(bx, 6.7, bw, 5.4, "#182026");
    let fill_w = bw * clamp(w.hp / MAX_HP, 0.0, 1.0);
    if w.hp < 30 {
        grad_rect(bx, 6.7, fill_w, 5.4, "#ff4d57", "#b81a24");
    } else {
        grad_rect(bx, 6.7, fill_w, 5.4, "#4af292", "#1c9c56");
    }
    rect(bx, 6.7, fill_w, 1.3, "#d4ffdf");
    for s in 4 {
        line_w(bx + (s + 1) * (bw / 5.0), 6.7, bx + (s + 1) * (bw / 5.0), 12.1, "#0b0e12", 0.7);
    }

    // Center-top tactical AI state badge (dark pill backed for crisp readability).
    if !playing() {
        let m = mood(w);
        if m == 2 {
            opacity(0.86);
            round_rect(73.0, 4.5, 44.0, 9.2, 2.0, "#1c0f08");
            opacity(1.0);
            box(73.0, 4.5, 44.0, 9.2, "#ff8b26");
            label("PUSHING IN", 95.0, 6.9, "#ffb84d", 4.3, 1.0);
        }
        if m == 3 {
            opacity(0.86);
            round_rect(73.0, 4.5, 44.0, 9.2, 2.0, "#1c090c");
            opacity(1.0);
            box(73.0, 4.5, 44.0, 9.2, "#ff3b4a");
            label("RETREATING", 95.0, 6.9, "#ff6b76", 4.3, 1.0);
        }
    }

    // Top-right KILLS badge.
    opacity(0.86);
    round_rect(123.0, 2.0, 34.0, 9.8, 2.0, "#0b0e12");
    opacity(1.0);
    box(123.0, 2.0, 34.0, 9.8, "#5e4638");
    label("KILLS", 126.0, 4.7, "#c9966b", 3.8);
    label_number(w.kills, 0, 154.0, 4.1, WHITE, 5.2, 2.0);
}

export "glory-kill" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    drops = toggle("drops");
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)));
    }

    draw_arena();

    // Glowing health shards.
    for i in 32 {
        if w.orbs[i].on { draw_orb(w.orbs[i]); }
    }
    // Horned Hell demons.
    for j in 8 {
        if w.foes[j].state > 0 { draw_enemy(w.foes[j]); }
    }

    // Fiery glory-kill explosion ring & radial spark eruption!
    if w.ring.age < 0.35 {
        let u = w.ring.age / 0.35;
        let fade = 1.0 - u;
        additive(true);
        opacity(fade * 0.7);
        radial_glow(w.ring.x, w.ring.y, 8.0 + u * 16.0, "#ff7a1f", "#00000000");
        opacity(fade * 0.95);
        ring_w(w.ring.x, w.ring.y, 4.0 + w.ring.age * 50.0, "#ffb84d", 1.8 * fade + 0.4);
        for s in 10 {
            let ang = s * 0.6283 + 0.3;
            let r0 = 3.0 + u * 12.0;
            let r1 = 7.0 + u * 21.0;
            line_w(w.ring.x + cos(ang) * r0, w.ring.y + sin(ang) * r0,
                   w.ring.x + cos(ang) * r1, w.ring.y + sin(ang) * r1,
                   if s % 2 == 0 { "#ffe47a" } else { "#ff5b24" }, 1.0 * fade + 0.3);
        }
        additive(false);
        opacity(1.0);
    }

    // Fiery shotgun slugs / plasma tracers.
    additive(true);
    for i in 16 {
        let b = w.shots[i];
        if b.on {
            line_w(b.x, b.y, b.x - b.vx * 0.036, b.y - b.vy * 0.036, "#ff8b26", 2.0);
            line_w(b.x, b.y, b.x - b.vx * 0.025, b.y - b.vy * 0.025, "#fff4c2", 0.9);
        }
    }
    additive(false);

    draw_slayer();
    draw_hud();
    signal_jump(clock.prev.jump);
}
