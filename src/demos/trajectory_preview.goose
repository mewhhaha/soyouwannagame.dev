namespace trajectory_preview_lesson;
import stage;
import kit;
import std;
import math;

let GRAVITY = 130.0;      // what the real flight uses
let DRAG = 0.25;          // air slows the pebble a little
let WRONG_G = 90.0;       // the gravity a hand-written formula assumed, long ago
let VMAX = 150.0;         // launch speed at full pull
let SLING_X = 24.0;
let SLING_Y = 64.0;
let GROUND = 84.0;
let R = 3.2;
let EVERY = 8;            // one dot per this many steps
let LOOP = 9.0;

struct Ball { x: f64, y: f64, vx: f64, vy: f64 }

// One step of flight. The real pebble and the preview both call this, so they cannot disagree.
fn fly(b: Ball&) {
    b.vx -= b.vx * DRAG * STEP;
    b.vy += GRAVITY * STEP;
    b.x += b.vx * STEP;
    b.y += b.vy * STEP;
}

struct Piece { x: f64, y: f64, vx: f64, vy: f64, kind: f64 }
struct Feather { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, ang: f64 = 0, life: f64 = 0 }

struct World {
    ang: f64 = 0.5, pow: f64 = 0.3,
    flying: bool = false, ball: Ball = Ball { SLING_X, SLING_Y, 0, 0 },
    landed: f64 = -1,                       // seconds since the pebble stopped
    trail: f64[64] = [0.0; 64], trail_n: i64 = 0, steps: i64 = 0,
    hit: bool = false, pieces: Piece[4] = [Piece { 0, 0, 0, 0, 0 }; 4],
    tries: i64 = 0,
    hit_t: f64 = -99.0,                     // visual rotation/feather timing only
    feathers: Feather[16] = [Feather {}; 16],
    next_feather: i64 = 0,
}
var w = World {};

fn rebuild_tower() {
    for i in 3 {
        w.pieces[i] = Piece { 118.0, GROUND - 8.0 * (i + 1), 0, 0, 0 };
    }
    w.pieces[3] = Piece { 118.0, GROUND - 28.0, 0, 0, 1 };
    w.hit = false;
    w.hit_t = -99.0;
}

fn puff_feathers(x: f64, y: f64, count: i64) {
    for k in count {
        let kf = k as f64;
        let a = kf * 2.0 * PI / (count as f64) + 0.35 + sin(sim_time() * 11.0 + kf) * 0.4;
        let spd = 16.0 + (k % 3) as f64 * 9.0;
        let slot = w.next_feather % 16;
        w.feathers[slot] = Feather { x, y, cos(a) * spd, sin(a) * spd - 12.0, a, 0.95 };
        w.next_feather += 1;
    }
}

// Two tries on a loop: the first is pulled back a little and falls short, the second is pulled
// further and aimed higher.
fn replay(world: World) -> Input {
    let t = sim_time();
    if t > 0.6 && t < 1.05 { return Input { x: 1 }; }
    if t > 1.9 && t < 2.0 { return Input { action: true }; }
    if t > 4.2 && t < 4.6 { return Input { x: 1, y: -1 }; }
    if t > 4.6 && t < 5.0 { return Input { x: 1 }; }
    if t > 5.4 && t < 5.5 { return Input { action: true }; }
    return Input {};
}

fn step(ctrl: Pad) {
    if !w.flying {
        if w.landed < 0 {
            w.ang = clamp(w.ang - ctrl.y * 0.7 * STEP, 0.2, 1.3);
            w.pow = clamp(w.pow + ctrl.x * 0.4 * STEP, 0.3, 1.0);
        }
        if w.landed > 1.0 { w.landed = -1; w.trail_n = 0; w.ball = Ball { SLING_X, SLING_Y, 0, 0 }; }
        if w.landed < 0 && ctrl.action_pressed {
            if w.hit { rebuild_tower(); }
            let s = w.pow * VMAX;
            w.ball = Ball { SLING_X, SLING_Y, s * cos(w.ang), -s * sin(w.ang) };
            w.flying = true;
            w.trail_n = 0;
            w.steps = 0;
            puff_feathers(SLING_X, SLING_Y, 4);
        }
    } else {
        fly(w.ball);
        w.steps += 1;
        if w.steps % EVERY == 0 && w.trail_n < 32 {
            w.trail[w.trail_n * 2] = w.ball.x;
            w.trail[w.trail_n * 2 + 1] = w.ball.y;
            w.trail_n += 1;
        }
        // The tower: three crates and a raccoon on top.
        if !w.hit && w.ball.x > 113.0 && w.ball.x < 123.0 && w.ball.y > GROUND - 32.0 {
            w.hit = true;
            w.hit_t = sim_time();
            puff_feathers(w.ball.x, w.ball.y, 7);
            for i in 4 {
                w.pieces[i].vx = w.ball.vx * 0.25 + 10.0 * (i - 1.5);
                w.pieces[i].vy = -40.0 - 18.0 * i;
            }
            w.ball.vx = w.ball.vx * 0.2;
            w.ball.vy = -30.0;
        }
        if w.ball.y > GROUND - R {
            w.ball.y = GROUND - R;
            w.flying = false;
            w.landed = 0;
            puff_feathers(w.ball.x, w.ball.y, 4);
        }
    }
    if w.landed >= 0 { w.landed += STEP; }
    if w.hit {
        for i in 4 {
            let p = w.pieces[i];
            var vy = p.vy + GRAVITY * STEP;
            var y = p.y + vy * STEP;
            var vx = p.vx;
            if y > GROUND - 4 {
                y = GROUND - 4;
                vy = 0;
                vx = vx * 0.9;
            }
            w.pieces[i] = Piece { p.x + vx * STEP, y, vx, vy, p.kind };
        }
    }
    // Passive fluttering owl feathers
    for i in 16 {
        if w.feathers[i].life > 0 {
            w.feathers[i].vx *= 0.975;
            w.feathers[i].vy = w.feathers[i].vy * 0.96 + 22.0 * STEP;
            w.feathers[i].x += w.feathers[i].vx * STEP;
            w.feathers[i].y += w.feathers[i].vy * STEP;
            w.feathers[i].ang += 3.8 * STEP;
            w.feathers[i].life -= STEP;
        }
    }
}

// ---- Angry Birds sunny storybook painting ----

fn draw_cloud(x: f64, y: f64, s: f64) {
    ell(x, y + 1.2 * s, 9.5 * s, 3.8 * s, "#d2ecff");
    ell(x - 5.5 * s, y + 0.5 * s, 5.2 * s, 3.6 * s, "#ffffff");
    ell(x + 5.2 * s, y + 0.6 * s, 5.6 * s, 3.7 * s, "#ffffff");
    ell(x, y - 1.2 * s, 6.8 * s, 4.6 * s, "#ffffff");
}

fn draw_storybook_world(time: f64) {
    // Bright sunny storybook sky gradient
    grad_rect(0, 0, 160, GROUND, "#359bf5", "#bdeeff");
    // Radiant warm sun in upper-right sky
    additive(true);
    radial_glow(138.0, 18.0, 22.0, "rgba(255,248,195,0.62)", "rgba(255,248,195,0.0)");
    additive(false);
    ell(138.0, 18.0, 6.2, 6.2, "#fff5b8");

    // Fluffy storybook clouds drifting across the sky
    let c1 = ((24.0 + time * 1.4) % 192.0) - 16.0;
    let c2 = ((96.0 + time * 1.0) % 192.0) - 16.0;
    let c3 = ((146.0 + time * 1.7) % 192.0) - 16.0;
    draw_cloud(c1, 20.0, 1.15);
    draw_cloud(c2, 14.0, 0.92);
    draw_cloud(c3, 27.0, 0.78);

    // Distant hazy blue-teal mountain silhouettes
    ell(26.0, 82.0, 44.0, 26.0, "#7ec7de");
    ell(92.0, 84.0, 54.0, 30.0, "#74bfd9");
    ell(148.0, 82.0, 42.0, 24.0, "#7ec7de");

    // Mid-ground lush sunlit rolling green hills
    ell(34.0, 86.0, 56.0, 22.0, "#5ec248");
    ell(34.0, 88.0, 52.0, 19.0, "#70d156");
    ell(118.0, 87.0, 62.0, 24.0, "#54b540");
    ell(118.0, 89.0, 58.0, 20.5, "#67c94f");

    // Foreground meadow hills & cozy storybook bushes
    ell(14.0, 90.0, 34.0, 14.0, "#439c31");
    ell(76.0, 92.0, 46.0, 14.0, "#48a636");
    ell(142.0, 90.0, 38.0, 14.0, "#439c31");

    // Cute rounded bushes tucked along the grass horizon
    ell(52.0, GROUND - 1.0, 5.5, 4.0, "#318526");
    ell(56.0, GROUND - 0.5, 4.0, 3.0, "#45ab35");
    ell(88.0, GROUND - 1.2, 6.2, 4.2, "#318526");
    ell(92.5, GROUND - 0.6, 4.4, 3.2, "#45ab35");
    ell(148.0, GROUND - 1.0, 6.0, 4.5, "#318526");
    ell(144.0, GROUND - 0.5, 4.0, 3.0, "#45ab35");

    // Rich storybook layered earth & lush overhanging grass turf
    grad_rect(0, GROUND, 160, 100 - GROUND, "#7d4928", "#572f18");
    // Embedded storybook soil pebbles & warm strata
    rect(0, GROUND + 3.2, 160, 3.2, "#8f5530");
    ell(18.0, GROUND + 10.5, 4.2, 2.2, "#693b20");
    ell(62.0, GROUND + 11.5, 5.0, 2.4, "#693b20");
    ell(105.0, GROUND + 9.5, 3.8, 1.9, "#693b20");
    ell(138.0, GROUND + 12.0, 5.4, 2.2, "#693b20");
    // Scalloped sunlit emerald grass lip
    rect(0, GROUND - 0.5, 160, 3.4, "#3b9424");
    rect(0, GROUND - 0.8, 160, 2.2, "#66d13d");
    for g in 20 {
        let gx = (g as f64) * 8.4 + 2.0;
        ell(gx, GROUND + 2.4, 3.2, 1.4, "#3b9424");
    }
}

fn draw_bird(x: f64, y: f64, ang: f64) {
    let sh = 11.2;
    let sw = sh * 0.9349;
    draw_frame("sprites/owl.webp", 0, 0, 1, 1, x - sw * 0.5, y - sh * 0.5, sw, sh, false, ang);
}

fn draw_piece(p: Piece, idx: i64, tumble: f64) {
    save();
    translate(p.x, p.y);
    if w.hit {
        let spin = (if idx % 2 == 0 { 1.0 } else { -1.0 }) * tumble * (1.8 + (idx as f64) * 0.5);
        rotate(spin);
    }
    if p.kind == 0 {
        if idx == 1 {
            // Shimmering Angry Birds translucent ice/glass fortress block
            round_rect(-4.6, -4.1, 9.2, 8.2, 1.1, "#2a6d8f");
            round_rect(-4.0, -3.5, 8.0, 7.0, 0.7, "#8ce6ff");
            opacity(0.65);
            quad(-3.2, -3.1, -0.8, -3.1, -3.2, 0.6, -3.2, -1.6, "#ffffff");
            quad(0.6, -3.1, 2.2, -3.1, -1.5, 3.1, -3.0, 3.1, "#e8fbff");
            opacity(1.0);
        } else {
            // Detailed warm oak wooden plank crate with dark storybook outline & nail studs
            round_rect(-4.8, -4.1, 9.6, 8.2, 1.0, "#3b200d");
            round_rect(-4.1, -3.4, 8.2, 6.8, 0.6, "#c9863c");
            // Top & bottom wooden cross-beams
            rect(-4.1, -3.4, 8.2, 1.6, "#dea04e");
            rect(-4.1, 1.8, 8.2, 1.6, "#a66929");
            // Diagonal wooden brace
            line_w(-3.4, -2.6, 3.4, 2.6, "#8c531e", 1.3);
            line_w(-3.4, -2.6, 3.4, 2.6, "#e3aa56", 0.55);
            // Tiny iron corner bolts
            ell(-3.1, -2.5, 0.5, 0.5, "#3b200d");
            ell(3.1, -2.5, 0.5, 0.5, "#3b200d");
            ell(-3.1, 2.5, 0.5, 0.5, "#3b200d");
            ell(3.1, 2.5, 0.5, 0.5, "#3b200d");
        }
    } else {
        // Smug Angry Birds Green Pig sprite (natural aspect 1.0909)
        let ph = 11.0;
        let pw = ph * 1.0909;
        draw_frame("sprites/bandit.webp", 0, 0, 1, 1, -pw * 0.5, -ph * 0.5, pw, ph, false, 0.0);
    }
    restore();
}

export "trajectory-preview" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let show = toggle("preview");
    let formula = toggle("formula");
    let count = number_control("dots", 14) as i64;
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; rebuild_tower(); }
    for i in steps { step(tick(replay(w))); }

    draw_storybook_world(time);

    // Ground shadows beneath the slingshot base and the wooden fortress
    ell(SLING_X, GROUND + 0.5, 6.5, 1.6, "rgba(25,52,18,0.42)");
    if !w.hit {
        ell(118.0, GROUND + 0.6, 10.0, 2.0, "rgba(25,52,18,0.42)");
    }

    // Slingshot geometry
    let pull = 8.0 + 14.0 * w.pow;
    let pouch_x = SLING_X - cos(w.ang) * pull;
    let pouch_y = SLING_Y + sin(w.ang) * pull;
    let held = !w.flying && w.landed < 0;

    // Back fork of the sturdy wooden Y-slingshot & back taut rubber band (drawn behind the bird)
    line_w(SLING_X + 0.6, SLING_Y + 4.5, SLING_X + 3.4, SLING_Y - 2.6, "#2e190b", 3.6);
    line_w(SLING_X + 0.6, SLING_Y + 4.5, SLING_X + 3.4, SLING_Y - 2.6, "#784521", 2.2);
    if held {
        line_w(SLING_X + 3.4, SLING_Y - 2.2, pouch_x, pouch_y, "#2b1610", 2.2);
        line_w(SLING_X + 3.4, SLING_Y - 2.2, pouch_x, pouch_y, "#4f2c22", 1.2);
    }

    // Trajectory prediction dots (crisp dark-outlined pure white dots, or white-outlined red dots for wrong formula)
    if show {
        let s = w.pow * VMAX;
        var ghost = Ball { SLING_X, SLING_Y, s * cos(w.ang), -s * sin(w.ang) };
        let total = count * EVERY;
        for n in 1..total + 1 {
            var gx = 0.0;
            var gy = 0.0;
            if formula {
                // A closed-form parabola with gravity typed in by hand: no drag, and the wrong g.
                let t = (n as f64) * STEP;
                gx = SLING_X + s * cos(w.ang) * t;
                gy = SLING_Y - s * sin(w.ang) * t + 0.5 * WRONG_G * t * t;
            } else {
                fly(ghost);
                gx = ghost.x;
                gy = ghost.y;
            }
            if gy > GROUND { break; }
            if n % EVERY == 0 {
                let k = (n as f64) / (EVERY * count) as f64;
                let r = 1.65 - 0.55 * k;
                opacity(1.0 - 0.48 * k);
                if formula {
                    ell(gx, gy, r + 0.55, r + 0.55, "#ffffff");
                    ell(gx, gy, r, r, "#ff3b52");
                } else {
                    ell(gx, gy, r + 0.55, r + 0.55, "rgba(18,32,58,0.52)");
                    ell(gx, gy, r, r, "#ffffff");
                }
            }
        }
        opacity(1.0);
    }

    // Where the real bird actually flew (crisp blue rings)
    for i in 0..w.trail_n {
        let tx = w.trail[i * 2];
        let ty = w.trail[i * 2 + 1];
        opacity(0.88);
        ring_w(tx, ty, 1.5, "#ffffff", 1.1);
        ring_w(tx, ty, 1.5, "#2b82f6", 0.7);
    }
    opacity(1.0);

    // Wooden-and-glass plank fortress & smug green raccoon
    // Subtle decorative wooden side buttress struts flanking the tower while intact
    if !w.hit {
        round_rect(110.2, GROUND - 2.6, 15.6, 2.8, 0.7, "#3b200d");
        round_rect(110.8, GROUND - 2.1, 14.4, 1.8, 0.5, "#b37332");
    }
    let tumble = if w.hit { clamp(sim_time() - w.hit_t, 0.0, 2.0) } else { 0.0 };
    for i in 4 { draw_piece(w.pieces[i], i, tumble); }

    // Fluttering red Angry Bird feather puffs
    for i in 16 {
        let f = w.feathers[i];
        if f.life > 0 {
            save();
            translate(f.x, f.y);
            rotate(f.ang);
            opacity(min(1.0, f.life * 1.4));
            ell(0, 0, 1.8, 0.85, "#e62b38");
            ell(0.5, -0.2, 0.9, 0.35, "#ff7a84");
            restore();
        }
    }
    opacity(1.0);

    // The Angry Bird itself (held in leather pouch or soaring along its flight vector)
    if held {
        // Leather pouch cupping behind the bird
        ell(pouch_x - cos(w.ang) * 1.6, pouch_y + sin(w.ang) * 1.6, 2.7, 2.7, "#3d2214");
        draw_bird(pouch_x, pouch_y, -w.ang * 0.45);
    } else {
        let fly_ang = if w.flying { clamp(atan2(w.ball.vy, w.ball.vx), -1.2, 1.2) } else { 0.0 };
        draw_bird(w.ball.x, w.ball.y, fly_ang);
    }

    // Front wooden Y-fork, trunk & front taut rubber band (drawn in front of the bird!)
    if held {
        line_w(SLING_X - 3.4, SLING_Y - 2.2, pouch_x, pouch_y, "#2b1610", 2.3);
        line_w(SLING_X - 3.4, SLING_Y - 2.2, pouch_x, pouch_y, "#5c3327", 1.25);
    } else {
        // Relaxed snapped band hanging between the forks after launch
        line_w(SLING_X - 3.4, SLING_Y - 2.2, SLING_X + 3.4, SLING_Y - 2.2, "#4f2c22", 1.2);
    }
    // Sturdy wooden trunk & front fork prong with dark storybook outline & wood grain highlight
    line_w(SLING_X, GROUND - 0.5, SLING_X, SLING_Y + 4.5, "#2e190b", 4.4);
    line_w(SLING_X, GROUND - 0.5, SLING_X, SLING_Y + 4.5, "#8f562a", 2.9);
    line_w(SLING_X - 0.6, GROUND - 1.0, SLING_X - 0.6, SLING_Y + 4.5, "#ba7841", 0.85);
    line_w(SLING_X - 0.6, SLING_Y + 4.5, SLING_X - 3.4, SLING_Y - 2.6, "#2e190b", 3.6);
    line_w(SLING_X - 0.6, SLING_Y + 4.5, SLING_X - 3.4, SLING_Y - 2.6, "#9c5e2e", 2.2);
    line_w(SLING_X - 1.0, SLING_Y + 4.0, SLING_X - 3.5, SLING_Y - 2.4, "#c7844a", 0.7);
    // Cute grass tuft hugging the base of the slingshot
    ell(SLING_X, GROUND - 0.2, 4.4, 1.8, "#56bd35");

    // Crisp readable dark translucent HUD pills over the sunny sky
    round_rect(2.5, 2.5, 36.5, 14.5, 3.0, "rgba(12,16,30,0.8)");
    label("angle", 5.0, 4.4, "#dce6ff", 3.8);
    label_number(w.ang * 180.0 / 3.14159265, 0, 35.5, 4.4, "#ffd447", 4.0, 2);
    label("pull", 5.0, 10.4, "#dce6ff", 3.8);
    label_number(w.pow * 100.0, 0, 35.5, 10.4, "#ffd447", 4.0, 2);

    round_rect(76.0, 2.5, 81.5, 8.5, 3.0, "rgba(12,16,30,0.8)");
    let note = if !show { "no preview" } else if formula { "formula, wrong gravity" } else { "same step as the flight" };
    label(note, 154.5, 4.8, if formula { "#ff7b8a" } else { "#ffffff" }, 3.8, 2.0);
}
