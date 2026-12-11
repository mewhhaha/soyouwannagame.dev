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

// ---- Sunlit Dusty Nuclear Throne Wasteland Arena ----

fn draw_barrel(bx: f64, by: f64, rusty: bool) {
    // Ground contact shadow.
    opacity(0.42);
    ell(bx + 1.5, by + 1.0, 6.2, 2.0, "#241109");
    opacity(1.0);
    let ink = "#1c100c";
    let main_c = if rusty { "#b84528" } else { "#7d5438" };
    let hi_c = if rusty { "#e66f45" } else { "#a8744e" };
    let band_c = if rusty { "#e8b838" } else { "#4e5663" };

    round_rect(bx - 5.2, by - 12.2, 10.4, 13.0, 1.8, ink);
    grad_rect(bx - 4.3, by - 11.4, 8.6, 11.4, hi_c, main_c, true);
    // Hazard / steel barrel ribs.
    rect(bx - 4.3, by - 8.2, 8.6, 2.2, band_c);
    line_w(bx - 4.3, by - 8.2, bx + 4.3, by - 8.2, ink, 0.55);
    line_w(bx - 4.3, by - 6.0, bx + 4.3, by - 6.0, ink, 0.55);
    // Top rim ellipse with weathered specular rim.
    ell(bx, by - 11.2, 4.5, 1.5, ink);
    ell(bx, by - 11.3, 3.8, 1.05, "#42332c");
    // Bullet dent on barrel.
    ell(bx - 1.2, by - 4.2, 0.9, 0.7, "#24140e");
}

fn draw_wasteland_arena() {
    // Warm sunlit canyon sky & mesas behind the arena (oversized for camera lead & shake!).
    grad_rect(-34.0, -10.0, 234.0, 72.0, "#f2a452", "#ffd98a");
    draw_image("bg/pandora-desert.webp", -26.0, -8.0, 216.0, 72.0);
    // Subtle sun-baked golden haze along the mesa horizon.
    grad_rect(-34.0, 34.0, 234.0, 20.0, "rgba(255,204,120,0.0)", "rgba(218,136,72,0.45)");

    // Sunlit dusty Wasteland arena floor (warm terracotta & ochre desert earth).
    grad_rect(-34.0, FLOOR, 234.0, 60.0, "#cc864e", "#94522e");
    // Sun-bleached sandy arena fighting lane down the middle.
    grad_rect(-34.0, FLOOR + 12.0, 234.0, 24.0, "rgba(245,192,126,0.38)", "rgba(180,104,54,0.0)");

    // Rocky wasteland rim separating canyon wall from arena dirt.
    rect(-34.0, FLOOR - 2.0, 234.0, 3.4, "#6e3820");
    line_w(-34.0, FLOOR - 1.8, 200.0, FLOOR - 1.8, "#f0b475", 0.9);
    line_w(-34.0, FLOOR + 1.5, 200.0, FLOOR + 1.5, "#3a1b10", 0.8);

    // Cracked desert earth fissures & scattered sunlit pebbles.
    let cracks_x = [-8.0, 22.0, 56.0, 88.0, 124.0, 156.0];
    for i in 6 {
        let cx = cracks_x[i];
        let cy = FLOOR + 8.0 + ((i % 3) as f64) * 11.0;
        line_w(cx, cy, cx + 6.5, cy + 2.2, "rgba(74,35,18,0.48)", 0.65);
        line_w(cx + 6.5, cy + 2.2, cx + 11.0, cy - 0.6, "rgba(74,35,18,0.42)", 0.55);
        line_w(cx + 4.2, cy + 1.4, cx + 2.5, cy + 5.2, "rgba(74,35,18,0.36)", 0.5);
        // Scattered warm pebbles.
        ell(cx - 4.0, cy + 4.5, 1.5, 0.75, "#753c20");
        ell(cx - 4.3, cy + 4.2, 0.9, 0.45, "#e6a76c");
    }

    // Rusty wasteland barrels & scrap cover along the upper rim of the arena.
    draw_barrel(8.0, FLOOR + 3.0, true);
    draw_barrel(19.5, FLOOR + 4.2, false);
    draw_barrel(140.0, FLOOR + 3.4, true);
    draw_barrel(151.0, FLOOR + 5.0, false);

    // Persistent scorched bullet holes / craters in the dusty earth.
    for i in 28 {
        let h = w.holes[i];
        if h.on {
            ell(h.x, h.y, h.r * 1.4, h.r * 0.72, "rgba(58,28,14,0.65)");
            ell(h.x, h.y, h.r * 0.75, h.r * 0.38, "#1f0e08");
            arc_stroke(h.x, h.y, h.r * 1.1, 0.3, 2.7, "rgba(242,186,120,0.4)", 0.4);
        }
    }
}

// ---- Expressive Armored Desert Bandit Enemy & Fallen Corpse ----

fn enemy_sprite(e: Enemy) {
    let flashing = level >= 4 && e.flash > 0.0;
    let ink = "#1a0e0e";
    let armor = if flashing { WHITE } else { "#6b656e" };
    let armor_hi = if flashing { WHITE } else { "#a39da8" };
    let scarf = if flashing { WHITE } else { if e.variant == 0 { "#d93b44" } else { "#c9532b" } };
    let tunic = if flashing { WHITE } else { "#3b2c35" };
    let stride = sin(e.x * 0.5) * 2.6;
    let recoil_tilt = if flashing { 0.16 } else { 0.0 };

    // Ground contact shadow on the dusty arena floor.
    opacity(0.45);
    ell(e.x + 0.5, FY + 1.2, 8.2, 2.2, "#29120a");
    opacity(1.0);

    save();
    translate(e.x, FY);
    rotate(recoil_tilt);

    // Animated bandit combat boots.
    line_w(-2.2, -5.0, -3.5 - stride, -0.5, ink, 3.2);
    line_w(-2.2, -5.0, -3.5 - stride, -0.5, "#4a332a", 1.7);
    line_w(2.2, -5.0, 3.4 + stride, -0.5, ink, 3.2);
    line_w(2.2, -5.0, 3.4 + stride, -0.5, "#4a332a", 1.7);

    // Trailing tattered desert scarf behind shoulders.
    tri(3.0, -13.5, 9.2, -11.5 + stride * 0.5, 4.5, -8.5, ink);
    tri(3.0, -13.0, 8.2, -11.5 + stride * 0.5, 4.2, -9.2, scarf);

    // Stocky Nuclear Throne armored bandit body & scrap chestplate.
    round_rect(-6.4, -14.8, 12.8, 10.6, 3.2, ink);
    round_rect(-5.3, -13.8, 10.6, 8.8, 2.5, tunic);
    // Steel scrap chestplate & bright rim highlight.
    round_rect(-4.6, -12.8, 7.6, 5.4, 1.5, armor);
    rect(-4.2, -12.4, 6.8, 1.3, armor_hi);
    // Red desert bandana wrap around collar.
    round_rect(-5.6, -14.8, 11.2, 3.0, 1.2, scarf);

    // Scrap-metal desert helmet dome with rivets & glowing amber cyclops visor!
    ell(0.0, -17.5, 5.8, 5.0, ink);
    ell(0.0, -17.7, 4.8, 4.0, armor);
    arc_stroke(0.0, -17.8, 3.6, -2.5, -0.6, armor_hi, 1.0);
    // Helmet crest spike.
    tri(-1.4, -21.5, 1.4, -21.5, 0.2, -25.0, ink);
    tri(-0.8, -21.5, 0.9, -21.5, 0.2, -23.8, armor_hi);

    if !flashing {
        // Dark goggle recess & fierce glowing golden-amber bandit eye facing left.
        round_rect(-4.8, -18.8, 5.4, 2.8, 1.0, ink);
        ell(-2.8, -17.4, 1.5, 1.0, "#ffbe3b");
        ell(-3.2, -17.6, 0.65, 0.5, "#fff8d6");
        // Rusty scrap blaster held forward toward the mutant hero.
        round_rect(-10.5, -10.8, 6.8, 2.8, 0.8, ink);
        rect(-9.8, -10.1, 5.6, 1.4, "#857a72");
    }

    restore();

    // Crisp white hitstop impact ring right when struck!
    if flashing && e.flash > 0.055 {
        let u = (0.095 - e.flash) / 0.04;
        additive(true);
        opacity(1.0 - u * 0.7);
        ring_w(e.x - 4.0, FY - 12.0, 4.0 + u * 8.5, WHITE, 1.3);
        additive(false);
        opacity(1.0);
    }
}

fn corpse_sprite(c: Corpse) {
    save();
    translate(c.x, FY + 0.5);
    // Dark crimson-dust stain pooling in the cracked dirt.
    opacity(0.68);
    ell(0.0, 0.4, 11.5, 2.8, "#5c1a24");
    ell(1.5, 0.2, 6.8, 1.6, "#8a2433");
    opacity(1.0);
    // Fallen armored bandit slumped sideways with rolled-off scrap helmet.
    round_rect(-7.5, -4.6, 13.0, 4.6, 2.0, "#1a0e0e");
    round_rect(-6.6, -3.9, 11.2, 3.2, 1.4, "#4f4952");
    rect(-5.0, -3.5, 5.5, 2.4, if c.variant == 0 { "#a82d35" } else { "#9c3e20" });
    // Knocked-off dented helmet resting beside the corpse.
    let hx = -6.5 + c.lean * 6.0;
    ell(hx, -2.5, 3.8, 2.8, "#1a0e0e");
    ell(hx, -2.6, 2.9, 2.0, "#756e78");
    restore();
}

// ---- Expressive Nuclear Throne Wasteland Mutant Hero ----

fn player_sprite() {
    let back = if level >= 3 { w.kick * 3.0 } else { 0.0 };
    let tilt = if level >= 3 { -w.kick * 0.14 } else { 0.0 };
    let stride = sin(w.px * 0.55) * 2.2;
    let scarf_wave = sin(sim_time() * 11.0) * 1.4 + back * 1.6;
    let ink = "#161012";

    // Contact shadow on desert arena floor.
    opacity(0.48);
    ell(w.px - back * 0.5, FY + 1.2, 9.5, 2.4, "#29120a");
    opacity(1.0);

    save();
    translate(w.px - back, FY);
    rotate(tilt * 0.45);

    // Fluttering orange desert wasteland poncho scarf!
    tri(-3.0, -13.5, -10.5 - scarf_wave * 0.6, -11.0 + scarf_wave * 0.4, -3.5, -7.5, ink);
    tri(-2.8, -12.8, -9.2 - scarf_wave * 0.6, -11.0 + scarf_wave * 0.4, -3.4, -8.4, "#f07c29");

    // Sturdy wasteland boots planted wide in shooting stance.
    line_w(-2.2, -5.0, -3.6 - stride, -0.5, ink, 3.4);
    line_w(-2.2, -5.0, -3.6 - stride, -0.5, "#42332c", 1.8);
    line_w(2.2, -5.0, 3.8 + stride, -0.5, ink, 3.4);
    line_w(2.2, -5.0, 3.8 + stride, -0.5, "#42332c", 1.8);

    // Mutant gunslinger armored vest & leather belt.
    round_rect(-5.6, -14.4, 11.2, 10.0, 3.0, ink);
    round_rect(-4.6, -13.5, 9.2, 8.2, 2.2, "#2f6b66");
    round_rect(-4.6, -13.5, 9.2, 3.6, 1.4, "#e87828");
    // Belt & brass buckle.
    rect(-4.6, -7.4, 9.2, 1.8, "#38241c");
    rect(0.2, -7.4, 2.4, 1.8, "#f5c542");

    // Expressive Nuclear Throne mutant head (vibrant teal-emerald amphibious crest + determined eyes!).
    // Head fin crest behind skull.
    tri(-4.6, -21.2, -1.2, -23.0, -7.4, -24.5, ink);
    tri(-4.2, -21.2, -1.4, -22.5, -6.2, -23.6, "#36d99a");
    ell(0.4, -18.5, 6.2, 5.4, ink);
    ell(0.4, -18.6, 5.2, 4.4, "#2cc98d");
    ell(1.4, -19.8, 3.6, 2.4, "#5ff0b4");
    // Expressive wide comic eyes & furrowed focus brow.
    ell(2.6, -18.6, 2.0, 2.1, ink);
    ell(2.6, -18.6, 1.35, 1.5, WHITE);
    ell(3.1, -18.6, 0.65, 0.85, ink);
    ell(-0.8, -18.7, 1.8, 1.9, ink);
    ell(-0.8, -18.7, 1.2, 1.35, WHITE);
    ell(-0.3, -18.7, 0.58, 0.75, ink);
    line_w(-2.4, -20.8, 4.4, -20.3, ink, 1.1);

    // Heavy wasteland automatic shotgun / rifle kicking back further than the body!
    let gun = 0.8 - back * 1.35;
    save();
    translate(gun, -11.5);
    rotate(tilt * 1.15);
    // Wooden stock & pistol grip.
    round_rect(-3.5, -0.5, 5.0, 3.4, 1.0, ink);
    rect(-2.8, 0.2, 3.8, 2.0, "#8f4e2b");
    round_rect(2.2, 1.6, 2.8, 3.6, 0.8, ink);
    rect(2.8, 2.0, 1.6, 2.6, "#573220");
    // Chunky gunmetal receiver & ventilated heavy barrel!
    round_rect(0.5, -2.5, 14.8, 5.2, 1.3, ink);
    grad_rect(1.4, -1.7, 13.0, 3.6, "#b5c0d1", "#5a6375");
    rect(1.6, -1.6, 12.6, 1.0, "#eef3ff");
    // Barrel vents & muzzle brake.
    rect(9.0, -0.8, 1.6, 1.4, "#252b36");
    rect(11.4, -0.8, 1.6, 1.4, "#252b36");
    round_rect(14.0, -2.8, 3.4, 5.8, 0.9, ink);
    rect(14.6, -2.1, 2.2, 4.4, "#8b96ab");
    restore();

    restore();
}

// ---- Sleek Wasteland Feel HUD (CLEAR OF signal_jump at x=5..18!) ----

fn draw_hud() {
    // Starts cleanly at x = 22.0 so top-left signal_jump never overlaps!
    round_rect(22.0, 4.2, 134.0, 12.2, 2.4, "rgba(22,13,10,0.86)");
    box(22.0, 4.2, 134.0, 12.2, "#78492e");
    line_w(23.5, 4.6, 154.5, 4.6, "rgba(255,200,120,0.28)", 0.55);

    // Six gleaming Feel meter pips.
    for i in 6 {
        let on = i < level;
        let px = 25.2 + (i as f64) * 5.2;
        if on {
            grad_rect(px, 7.0, 4.0, 6.4, "#fff29c", "#eb931c");
            rect(px, 7.0, 4.0, 1.4, "#ffffff");
        } else {
            round_rect(px, 7.0, 4.0, 6.4, 0.6, "#2c1d18");
            box(px, 7.0, 4.0, 6.4, "#543628");
        }
    }

    var name: const u8[:] = "TINY SLOW BULLETS";
    if level == 1 { name = "BIG FAST BULLETS"; }
    if level == 2 { name = "FLASH + PUFFS"; }
    if level == 3 { name = "RECOIL + SPREAD"; }
    if level == 4 { name = "KNOCKBACK + CORPSES"; }
    if level == 5 { name = "SHELLS STAY"; }
    if level == 6 { name = "CAMERA KICK + SHAKE"; }
    label(name, 59.5, 8.2, "#fff3d6", 3.9);
    label_number(level as f64, 0, 146.5, 8.2, SUN, 4.0, 2.0);
    label("/6", 147.0, 8.2, "#9e816b", 3.6);
}

export "gun-feel" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    level = clamp(number_control("feel", 6.0) + 0.5, 0.0, 6.0) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(replay(w)));
    }

    // The camera: leads toward where we aim, is kicked back by each shot, and shakes.
    let cx = -w.lead + (if level >= 6 { w.kick * 1.8 + w.shx } else { 0.0 });
    let cy = if level >= 6 { w.shy } else { 0.0 };
    rect(0.0, 0.0, 160.0, 100.0, "#7a3f22");
    save();
    translate(cx, cy);

    draw_wasteland_arena();

    // Persistent fallen armored bandit corpses.
    for i in 20 {
        if w.dead[i].on { corpse_sprite(w.dead[i]); }
    }

    // Gleaming spinning & resting brass shell casings littering the wasteland floor!
    for i in 160 {
        let s = w.shells[i];
        if s.state > 0 {
            if s.state == 2 {
                opacity(0.35);
                ell(s.x, s.y + 0.8, 1.8, 0.65, "#261208");
                opacity(1.0);
            }
            save();
            translate(s.x, s.y);
            rotate(s.rot);
            round_rect(-1.8, -0.95, 3.6, 1.9, 0.45, "#241408");
            grad_rect(-1.4, -0.65, 2.8, 1.3, "#fff099", "#b87414");
            rect(-1.2, -0.55, 2.2, 0.4, "#ffffff");
            restore();
        }
    }

    // Armored desert bandit enemies.
    for j in 12 {
        if w.foes[j].hp > 0 { enemy_sprite(w.foes[j]); }
    }

    // Nuclear Throne wasteland mutant hero.
    player_sprite();

    // Bullets: tiny grey pea at Feel 0, glowing oversized Nuclear Throne slugs at Feel 1+!
    for i in 24 {
        let b = w.shots[i];
        if b.on {
            if level >= 1 {
                additive(true);
                radial_glow(b.x, b.y, 7.5, "rgba(255,196,60,0.45)", "rgba(255,110,20,0.0)");
                additive(false);
                round_rect(b.x - 8.5, b.y - 2.2, 11.5, 4.4, 2.0, "#241008");
                grad_rect(b.x - 7.8, b.y - 1.6, 10.2, 3.2, "#ff7e24", "#ffe46b", true);
                round_rect(b.x - 3.0, b.y - 1.2, 5.2, 2.4, 1.0, "#ffffff");
            } else {
                round_rect(b.x - 1.2, b.y - 0.8, 2.6, 1.6, 0.5, "#2b2420");
                rect(b.x - 0.8, b.y - 0.5, 1.8, 1.0, "#c2bbb0");
            }
        }
    }

    // Sparks, scrap/blood bits & billowing muzzle/impact smoke puffs!
    for i in 110 {
        let p = w.bits[i];
        if p.life > 0.0 {
            let u = clamp(p.life / max(0.01, p.max_life), 0.0, 1.0);
            if p.kind == 2 {
                // Expanding warm-grey billowing smoke puff.
                let rad = p.size * (1.75 - 0.75 * u);
                opacity(u * 0.55);
                ell(p.x, p.y, rad, rad * 0.9, "#dfd5c5");
                opacity(u * 0.35);
                ell(p.x - rad * 0.2, p.y - rad * 0.2, rad * 0.65, rad * 0.6, "#fff8eb");
            } else if p.kind == 1 {
                opacity(min(1.0, u * 2.0));
                ell(p.x, p.y, p.size * 0.8, p.size * 0.8, "#c92c3e");
                ell(p.x - 0.3, p.y - 0.3, p.size * 0.35, p.size * 0.35, "#ff7a6b");
            } else {
                additive(true);
                opacity(min(1.0, u * 2.2));
                line_w(p.x, p.y, p.x - p.vx * 0.025, p.y - p.vy * 0.025, "#ffcf4a", 1.3);
                ell(p.x, p.y, 1.1, 1.1, "#ffffff");
                additive(false);
            }
        }
    }
    opacity(1.0);

    // Dramatic layered golden muzzle flash burst at Feel 2+!
    if level >= 2 && w.flash > 0.0 {
        let fu = clamp(w.flash / 0.058, 0.0, 1.0);
        let mx = w.px + 17.5 - (if level >= 3 { w.kick * 4.5 } else { 0.0 });
        let my = FY - 12.2;
        additive(true);
        // Wide golden light wash illuminating hero & arena floor.
        opacity(0.65 * fu);
        radial_glow(mx + 4.0, my, 22.0 * (0.7 + 0.3 * fu), "rgba(255,196,64,0.85)", "rgba(255,100,20,0.0)");
        // Jagged outer orange-gold star spikes!
        opacity(0.95);
        for k in 6 {
            let a = (k as f64) * 1.047 + w.flash_seed;
            let len = (if k % 2 == 0 { 14.5 } else { 9.5 }) * (0.7 + 0.35 * fu);
            let dir_boost = if cos(a) > 0.2 { 1.45 } else { 0.72 };
            tri(
                mx + cos(a - 0.24) * 2.4, my + sin(a - 0.24) * 2.4,
                mx + cos(a + 0.24) * 2.4, my + sin(a + 0.24) * 2.4,
                mx + cos(a) * len * dir_boost, my + sin(a) * len,
                "#ffaa24"
            );
        }
        // Hot yellow-white flame tongue & blazing core!
        ell(mx + 4.5, my, 10.0 * fu + 3.0, 5.8 * fu + 2.0, "#ffe46b");
        ell(mx + 3.2, my, 6.5 * fu + 2.0, 3.6 * fu + 1.2, "#ffffff");
        line_w(mx, my, mx + 24.0 * fu, my - 7.0, "#fff8d6", 1.1);
        line_w(mx, my, mx + 24.0 * fu, my + 6.5, "#fff8d6", 1.1);
        additive(false);
        opacity(1.0);
    }

    restore();

    draw_hud();
    signal_jump(clock.prev.jump);
}
