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
let AIM = 60.0;          // how fast the crosshair can move, per real second
let FOCUS = 6.0;         // real seconds of bullet time in a full meter
let END = 4.2;           // world seconds the scene lasts before it starts over

let LEVEL = [Solid { 0, 78, 160, 22 }];

struct Foe {
    x: f64 = 0, hp: i64 = 3, alive: bool = true,
    next: f64 = 0,         // world time of the next shot
    flash: f64 = -9, died: f64 = -9,
}
struct Shot { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, live: bool = false, mine: bool = false }
struct Shell { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, ang: f64 = 0, spin: f64 = 0, life: f64 = 0 }

struct World {
    hero: Body = Body { x: 22, y: 78 },
    wt: f64 = 0,           // world time: the sum of every scaled step
    scale: f64 = 1,        // the number everything is multiplied by
    meter: f64 = 1, spent: bool = false,
    ax: f64 = 96, ay: f64 = 58,   // the crosshair
    foes: Foe[3] = [Foe { 118, 3, true, 0.30 }, Foe { 134, 3, true, 0.18 }, Foe { 148, 3, true, 0.06 }],
    shots: Shot[40] = [Shot {}; 40], head: i64 = 0,
    shells: Shell[24] = [Shell {}; 24], shell_head: i64 = 0,
    cool: f64 = 0,
    last_muzzle: f64 = -9,
    hits: i64 = 0, hurt: f64 = -9,
}
var w = World {};

fn add_shot(x: f64, y: f64, vx: f64, vy: f64, mine: bool) {
    w.shots[w.head] = Shot { x, y, vx, vy, true, mine };
    w.head = (w.head + 1) % 40;
}

fn add_shell(x: f64, y: f64, seed: i64) {
    let r1 = ((seed * 37 + 11) % 100) / 100.0;
    let r2 = ((seed * 73 + 29) % 100) / 100.0;
    w.shells[w.shell_head] = Shell {
        x: x, y: y,
        vx: -18.0 - r1 * 22.0,
        vy: -36.0 - r2 * 24.0,
        ang: r1 * 6.28,
        spin: 12.0 + r2 * 14.0,
        life: 1.4,
    };
    w.shell_head = (w.shell_head + 1) % 24;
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
        add_shell(h.x + 3.0, h.y - 14.0, w.head * 13 + w.shell_head);
        w.last_muzzle = w.wt;
    }

    // Ejected brass shell casings tumble in world time too.
    for i in 24 {
        if w.shells[i].life > 0 {
            w.shells[i].vy += 220.0 * d;
            w.shells[i].x += w.shells[i].vx * d;
            w.shells[i].y += w.shells[i].vy * d;
            w.shells[i].ang += w.shells[i].spin * d;
            if w.shells[i].y > 77.5 {
                w.shells[i].y = 77.5;
                w.shells[i].vy = -abs(w.shells[i].vy) * 0.38;
                w.shells[i].vx *= 0.72;
                w.shells[i].spin *= 0.5;
            }
            w.shells[i].life -= d;
        }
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

// ---- Max Payne Neo-Noir Rendering ----

fn draw_rain() {
    // Raindrops fall in world time (`w.wt`), visibly freezing into hanging streaks during Bullet Time!
    let k = clamp((1.0 - w.scale) / 0.8, 0.0, 1.0);
    let len = mix_value(5.5, 2.2, k);
    for i in 36 {
        let rx = ((i * 19.3 + w.wt * (24.0 + (i % 4) * 5.0)) % 172.0 + 172.0) % 172.0 - 6.0;
        let ry = ((i * 27.7 + w.wt * (135.0 + (i % 5) * 20.0)) % 84.0 + 84.0) % 84.0;
        opacity(0.18 + (i % 3) * 0.07);
        line_w(rx, ry, rx - len * 0.25, ry + len, "#b8d0ec", 0.45);
    }
    opacity(1.0);
}

fn draw_mobster(f: Foe) {
    let age = w.wt - f.died;
    let lit = w.wt - f.flash < 0.12;
    let fired = w.wt - (f.next - 1.0);
    let flash_gun = f.alive && fired >= 0.0 && fired < 0.08;

    // Ground contact shadow on wet cobblestone.
    opacity(0.55);
    ell(f.x + (if f.alive { 0.0 } else { 7.0 }), 78.8, if f.alive { 6.0 } else { 9.5 }, 1.6, "#04050a");
    opacity(1.0);

    save();
    translate(f.x, 78.0);
    if !f.alive {
        rotate(-min(1.52, age * 5.2));
    }
    let coat = if lit { "#ffffff" } else { "#1a1f2c" };
    let trim = if lit { "#ffffff" } else { "#3c485e" };
    let skin = if lit { "#ffffff" } else { "#d6aa8a" };

    // Silhouetted mobster legs & long dark overcoat.
    rect(-3.0, -8.5, 2.4, 8.5, "#11141e");
    rect(0.8, -8.5, 2.4, 8.5, "#11141e");
    quad(-4.6, -6.5, 4.6, -6.5, 3.8, -19.5, -3.8, -19.5, coat);
    // Warm amber rim light from the alley streetlamp on the right edge.
    line_w(3.7, -19.2, 4.5, -6.8, if lit { "#ffffff" } else { "#c98b44" }, 0.8);
    // Crimson tie & white shirt collar.
    tri(-1.4, -19.5, 1.4, -19.5, 0.0, -15.5, "#dde4f0");
    line_w(0.0, -19.0, 0.0, -14.2, "#a82436", 0.9);
    // Head & classic noir fedora hat.
    ell(0.0, -22.2, 2.9, 3.1, skin);
    rect(-5.4, -24.8, 10.8, 1.4, coat);
    round_rect(-3.2, -27.4, 6.4, 3.0, 0.9, coat);
    rect(-3.1, -25.4, 6.2, 0.8, "#8f2c3c");
    // Extended arm & submachine gun pointing left.
    line_w(-1.5, -16.0, -6.2, -13.0, trim, 2.2);
    rect(-11.5, -14.4, 6.8, 2.2, "#121520");
    rect(-8.6, -12.2, 1.6, 3.0, "#121520");

    if flash_gun {
        additive(true);
        opacity(0.9);
        radial_glow(-12.5, -13.3, 6.5, "#ffae42", "#00000000");
        tri(-11.5, -13.3, -17.5, -15.4, -16.8, -11.4, "#fff2b2");
        additive(false);
        opacity(1.0);
    }
    restore();
}

fn draw_max_payne() {
    let h = w.hero;
    let hurt = w.wt - w.hurt < 0.15;
    let aim_ang = atan2(w.ay - (h.y - 13.0), w.ax - (h.x + 5.0));
    let diving = !h.ground;
    let muzzle = w.wt - w.last_muzzle >= 0.0 && w.wt - w.last_muzzle < 0.055;

    // Ground shadow beneath Max.
    let lift = max(0.0, 78.0 - h.y);
    opacity(clamp(0.55 - lift * 0.012, 0.15, 0.55));
    ell(h.x, 78.8, 7.5 + (if diving { 3.5 } else { 0.0 }), 1.8, "#030408");
    opacity(1.0);

    let coat = if hurt { "#ffffff" } else { "#181c26" };
    let highlight = if hurt { "#ffffff" } else { "#424f68" };
    let skin = if hurt { "#ffffff" } else { "#e6b896" };

    save();
    translate(h.x, h.y);
    if diving {
        // Iconic Max Payne horizontal Shootdodge dive!
        translate(0.0, -11.0);
        let tilt = clamp(0.95 + h.vy * 0.0022, 0.55, 1.32);
        rotate(tilt);
        // Flowing black leather trenchcoat tail trailing behind in slow-motion!
        let billow = sin(w.wt * 10.0) * 1.6;
        quad(-2.8, 4.0, 3.2, 4.0, 5.8 + billow, 16.0, -5.2 + billow, 15.0, "#12151e");
        // Striding diving boots.
        line_w(-1.8, 4.0, -4.0, 12.5, "#10131c", 2.6);
        line_w(1.6, 4.0, 3.4, 11.8, "#1c202e", 2.6);
        // Trenchcoat torso & popped collar.
        round_rect(-3.8, -6.5, 7.6, 11.0, 1.5, coat);
        line_w(3.4, -6.0, 3.8, 4.0, highlight, 0.8);
        // White shirt & dark noir tie.
        tri(-1.4, -6.5, 1.4, -6.5, 0.0, -2.5, "#eef2fa");
        line_w(0.0, -6.0, 0.5, -1.2, "#b5283a", 0.9);
        // Max's head.
        ell(0.2, -9.2, 2.8, 3.0, skin);
        arc_fill(0.0, -9.8, 3.0, 3.3, 6.2, "#1c1714");
        restore();
    } else {
        // Striding noir silhouette on wet alley floor.
        let stride = if abs(h.vx) > 4.0 { sin(w.wt * 14.0) * 3.8 } else { 1.4 };
        // Billowing leather trenchcoat.
        quad(-5.5, -4.0, 4.5, -4.0, 3.4, -17.0, -3.8, -17.0, coat);
        tri(-4.0, -14.0, -8.5 - abs(h.vx) * 0.04, -3.5, -3.5, -4.0, "#121620");
        // Legs & boots.
        line_w(-1.4, -7.5, -1.6 - stride, -0.5, "#10131c", 2.4);
        line_w(1.4, -7.5, 1.8 + stride, -0.5, "#1c2130", 2.4);
        // Torso, popped collar & crimson tie.
        round_rect(-3.6, -18.2, 7.2, 10.5, 1.4, coat);
        line_w(3.4, -17.8, 4.2, -4.5, highlight, 0.8);
        tri(-1.2, -18.2, 1.4, -18.2, 0.2, -14.5, "#e8edf8");
        line_w(0.2, -17.8, 0.2, -13.2, "#b82a3c", 0.9);
        // Head & swept-back hair.
        ell(0.2, -21.0, 2.9, 3.1, skin);
        arc_fill(-0.2, -21.6, 3.1, 3.1, 6.1, "#1e1815");
        restore();
    }

    // Twin Beretta pistols aimed accurately toward the crosshair (w.ax, w.ay).
    let sx = h.x + 2.0;
    let sy = h.y - 13.5;
    let cx = cos(aim_ang);
    let cy = sin(aim_ang);
    // Back arm + pistol.
    line_w(sx - 1.2, sy + 1.2, sx + cx * 5.8 - 1.0, sy + cy * 5.8 + 1.2, "#242c3d", 1.8);
    line_w(sx + cx * 5.2 - 1.0, sy + cy * 5.2 + 1.2, sx + cx * 9.0 - 1.0, sy + cy * 9.0 + 1.2, "#8c9bb8", 1.3);
    // Front arm + pistol.
    line_w(sx, sy, sx + cx * 6.5, sy + cy * 6.5, "#364159", 2.0);
    line_w(sx + cx * 5.8, sy + cy * 5.8, sx + cx * 10.0, sy + cy * 10.0, "#cad6eb", 1.5);

    if muzzle {
        let mx = sx + cx * 10.5;
        let my = sy + cy * 10.5;
        additive(true);
        opacity(0.92);
        radial_glow(mx, my, 6.2, "#ffd970", "#00000000");
        ell(mx + cx * 1.4, my + cy * 1.4, 2.2, 1.4, "#fffbe0");
        additive(false);
        opacity(1.0);
    }
}

fn draw_shells() {
    for i in 24 {
        let sh = w.shells[i];
        if sh.life > 0 {
            let alpha = clamp(sh.life * 2.5, 0.0, 1.0);
            save();
            translate(sh.x, sh.y);
            rotate(sh.ang);
            opacity(alpha);
            rect(-1.0, -0.45, 2.0, 0.9, "#d49a2a");
            rect(-0.8, -0.35, 1.4, 0.35, "#fff0a8");
            restore();
            opacity(1.0);
        }
    }
}

fn draw_bullets(k: f64) {
    for i in 40 {
        let s = w.shots[i];
        if s.live {
            let len = max(1.0, hypot(s.vx, s.vy));
            let ux = s.vx / len;
            let uy = s.vy / len;
            let nx = -uy;
            let ny = ux;
            let tail = if s.mine { 18.0 } else { 20.0 + 6.0 * k };
            let core_c = if s.mine { "#fff4c2" } else { "#ffb870" };
            let glow_c = if s.mine { "#ffcf54" } else { "#ff5c4a" };

            // Shimmering golden bullet shockwave air-wake cone (iconic Max Payne ripple!).
            additive(true);
            opacity(0.24 + 0.24 * k);
            quad(
                s.x, s.y,
                s.x - ux * tail + nx * 2.6, s.y - uy * tail + ny * 2.6,
                s.x - ux * tail - nx * 2.6, s.y - uy * tail - ny * 2.6,
                s.x, s.y,
                glow_c
            );
            // Shockwave distortion rings trailing along the golden bullet wake.
            for r in 3 {
                let dist = 3.2 + r * 4.5;
                let rx = s.x - ux * dist;
                let ry = s.y - uy * dist;
                let spread = 1.2 + r * 0.75;
                opacity((0.52 - r * 0.14) * (0.55 + 0.45 * k));
                line_w(rx + nx * spread, ry + ny * spread, rx - nx * spread, ry - ny * spread, "#ffe89e", 0.7);
            }
            // Bright molten tracer core.
            opacity(0.92);
            line_w(s.x, s.y, s.x - ux * (tail * 0.45), s.y - uy * (tail * 0.45), core_c, if s.mine { 1.1 } else { 1.4 });
            radial_glow(s.x, s.y, if s.mine { 3.5 } else { 4.8 }, glow_c, "#00000000");
            additive(false);
            opacity(1.0);
            // Brass/crimson bullet slug head.
            ell(s.x, s.y, if s.mine { 1.1 } else { 1.5 }, if s.mine { 1.1 } else { 1.5 }, "#ffffff");
        }
    }
}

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

    // Moody rainy neo-noir alley backdrop.
    rect(0.0, 0.0, 160.0, 100.0, "#0b0e18");
    draw_image("bg/noir-alley.webp", 0.0, 0.0, 160.0, 86.0);
    // Subtle dark atmosphere wash so hero, mobsters, and golden tracers pop.
    opacity(0.28);
    rect(0.0, 0.0, 160.0, 84.0, "#090c14");
    opacity(1.0);

    // Wet cobblestone alley floor strip with subtle streetlamp reflections.
    grad_rect(0.0, 77.5, 160.0, 6.5, "#191c26", "#0b0d14");
    line_w(0.0, 78.0, 160.0, 78.0, "#4a433d", 0.8);
    opacity(0.25);
    ell(105.0, 80.5, 24.0, 2.2, "#f0a648");
    ell(62.0, 81.2, 16.0, 1.8, "#d84c5c");
    opacity(1.0);

    draw_rain();

    // Silhouetted mobsters on the right.
    for i in 3 {
        draw_mobster(w.foes[i]);
    }

    // Spinning brass shell casings & Max Payne!
    draw_shells();
    draw_max_payne();

    // Bullet-time intensity factor 0..1.
    let k = clamp((1.0 - w.scale) / 0.8, 0.0, 1.0);
    draw_bullets(k);

    // Crosshair & aim lag indicator (a long dashed tether shows the "mud" when slowaim is on).
    var tx = 96.0;
    var ty = 58.0;
    for i in 3 {
        if w.foes[2 - i].alive && w.wt > 0.4 { tx = w.foes[2 - i].x; ty = 66.0; }
    }
    if hypot(tx - w.ax, ty - w.ay) > 5.0 && !(hover && pad_live()) {
        line_w(w.ax, w.ay, tx, ty, "#c4b69a", 0.7, 1.8, 1.8);
        ring_w(tx, ty, 3.2, "#c4b69a", 0.7);
    }
    ring_w(w.ax, w.ay, 4.4, "#0a0c14", 1.7);
    ring_w(w.ax, w.ay, 4.4, "#ffd452", 0.9);
    line_w(w.ax - 6.8, w.ay, w.ax - 2.6, w.ay, "#fff4c2", 0.9);
    line_w(w.ax + 2.6, w.ay, w.ax + 6.8, w.ay, "#fff4c2", 0.9);
    line_w(w.ax, w.ay - 6.8, w.ax, w.ay - 2.6, "#fff4c2", 0.9);
    line_w(w.ax, w.ay + 2.6, w.ax, w.ay + 6.8, "#fff4c2", 0.9);
    ell(w.ax, w.ay, 0.8, 0.8, "#ff4d5a");

    // Subtle sepia / desaturated Max Payne slow-mo tint & cinematic vignette.
    if k > 0.01 {
        opacity(0.16 * k);
        rect(0.0, 0.0, 160.0, 84.0, "#c89b5a");
        opacity(0.22 * k);
        rect(0.0, 0.0, 160.0, 84.0, "#1c1814");
        opacity(0.55 * k);
        grad_rect(0.0, 0.0, 160.0, 12.0, "#040302", "#00000000");
        grad_rect(0.0, 72.0, 160.0, 12.0, "#00000000", "#040302");
        grad_rect(0.0, 0.0, 14.0, 84.0, "#040302", "#00000000", true);
        grad_rect(146.0, 0.0, 14.0, 84.0, "#00000000", "#040302", true);
        opacity(1.0);
    }

    // Top-left Bullet Time status pill when slowing (clear of the jump indicator).
    if k > 0.25 {
        opacity(0.82 * k);
        round_rect(21.0, 4.5, 42.0, 8.5, 1.5, "#0d0b0a");
        opacity(k);
        box(21.0, 4.5, 42.0, 8.5, "#c99a4a");
        label("BULLET TIME", 25.0, 6.8, "#ffe08a", 3.6);
        opacity(1.0);
    }

    // Sleek Noir HUD Tray along the bottom.
    grad_rect(0.0, 84.0, 160.0, 16.0, "#12131a", "#08090d");
    line_w(0.0, 84.0, 160.0, 84.0, "#8f754c", 0.9);

    label("WORLD SPEED", 6.0, 86.0, "#a89c88", 3.5);
    label_number(w.scale, 2, 6.0, 91.2, if k > 0.2 { "#ffe08a" } else { WHITE }, 5.8);

    // Sleek Noir Focus Gauge (hourglass gold bar).
    label("FOCUS", 52.0, 86.0, "#a89c88", 3.5);
    round_rect(51.5, 91.8, 49.0, 5.4, 1.2, "#07080c");
    let fw = 47.0 * w.meter;
    if fw > 0.2 {
        grad_rect(52.5, 92.8, fw, 3.4, if w.spent { "#e03848" } else { "#f2be4c" }, if w.spent { "#8a1822" } else { "#b5741e" }, true);
        opacity(0.55);
        rect(52.5, 92.8, fw, 1.1, "#fff6d1");
        opacity(1.0);
    }
    box(51.5, 91.8, 49.0, 5.4, if k > 0.2 && !w.spent { "#f2c86b" } else { "#5e5446" });

    label("HITS", 122.0, 86.0, "#a89c88", 3.5, 2);
    label_number(w.hits, 0, 122.0, 91.2, if w.hits > 0 { "#ff5d6c" } else { WHITE }, 5.8, 2);

    label("DOWN", 154.0, 86.0, "#a89c88", 3.5, 2);
    for i in 3 {
        let bx = 128.0 + i * 9.0;
        round_rect(bx, 91.8, 7.2, 5.2, 1.0, if w.foes[i].alive { "#1f2433" } else { "#34c77b" });
        box(bx, 91.8, 7.2, 5.2, if w.foes[i].alive { "#4a536b" } else { "#96ffcb" });
    }
    signal_jump(clock.prev.jump);
}
