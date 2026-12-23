namespace lead_the_target_lesson;
import stage;
import kit;
import std;
import math;

let LOOP = 30.0;
let FIRE = 0.5;        // seconds between shots
let SPEED = 34.0;      // how fast the target strafes
let TX = 8.0;          // both cannons stand on the left edge
let TOP_Y = 26.0;
let BOTTOM_Y = 74.0;
let HIT = 4.5;         // how close a bullet has to get to hit

struct Bullet { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, alive: bool = false, owner: i64 = 0 }
struct World {
    x: f64 = 122, y: f64 = 14, vx: f64 = 0, vy: f64 = 0, heading: f64 = 1.2,
    shoot: f64 = 0.25, shots: Bullet[40] = [Bullet {}; 40], next: i64 = 0,
    hits: i64[2] = [0; 2], flash: f64[2] = [-9.0; 2], spark: f64[2][2] = [[0.0; 2]; 2], bullet_speed: f64 = 80,
}
var w = World {};

// The target strafes up and down and drifts sideways. It changes direction now and then.
fn replay(world: World) -> Input {
    let t = sim_time();
    let up = (t % 4.4) < 2.2;
    let drift = (t % 3.8) < 1.9;
    return Input { x: if drift { 0.4 } else { -0.4 }, y: if up { 1.0 } else { -1.0 } };
}

struct Aim { x: f64, y: f64, time: f64, ok: bool }

// When can a bullet of speed `s` fired from (sx, sy) meet the target? Find t where the distance the
// bullet flies, s * t, equals the distance from the turret to where the target is then:
//   |P + V t| = s t   which is a quadratic in t. Take the smallest positive answer.
fn intercept(sx: f64, sy: f64, s: f64) -> Aim {
    let px = w.x - sx;
    let py = w.y - sy;
    let a = w.vx * w.vx + w.vy * w.vy - s * s;
    let b = 2 * (px * w.vx + py * w.vy);
    let c = px * px + py * py;
    var t = -1.0;
    if abs(a) < 0.0001 {
        if abs(b) > 0.0001 { t = -c / b; }
    } else {
        let disc = b * b - 4 * a * c;
        if disc >= 0 {
            let r = sqrt(disc);
            let t1 = (-b - r) / (2 * a);
            let t2 = (-b + r) / (2 * a);
            t = if t1 > 0 && (t1 < t2 || t2 <= 0) { t1 } else { t2 };
        }
    }
    // No solution: the target is too fast to catch, so aim at where it is.
    if t <= 0 { return Aim { w.x, w.y, 0, false }; }
    // The target cannot leave its arena, so neither does the aim point.
    return Aim { clamp(w.x + w.vx * t, 95.0, 152.0), clamp(w.y + w.vy * t, 10.0, 90.0), t, true };
}

fn turret_y(owner: i64) -> f64 { return if owner == 0 { TOP_Y } else { BOTTOM_Y }; }

fn aim_for(owner: i64, lead: bool) -> Aim {
    if owner == 1 && lead { return intercept(TX, turret_y(owner), w.bullet_speed); }
    return Aim { w.x, w.y, 0, false };
}

fn fire(owner: i64, lead: bool) {
    let a = aim_for(owner, lead);
    let dx = a.x - TX;
    let dy = a.y - turret_y(owner);
    let d = hypot(dx, dy);
    w.shots[w.next] = Bullet { TX, turret_y(owner), dx / d * w.bullet_speed, dy / d * w.bullet_speed, true, owner };
    w.next = (w.next + 1) % 40;
}

fn step(ctrl: Pad, lead: bool) {
    let nx = clamp(w.x + ctrl.x * SPEED * STEP, 95.0, 152.0);
    let ny = clamp(w.y + ctrl.y * SPEED * STEP, 10.0, 90.0);
    // The velocity the turrets can see is the one the target really moves at, walls included.
    w.vx = (nx - w.x) / STEP;
    w.vy = (ny - w.y) / STEP;
    w.x = nx;
    w.y = ny;
    // The bow swings round to the way it is going. This is only for show.
    if hypot(w.vx, w.vy) > 1 { w.heading += clamp(angle_delta(w.heading, atan2(w.vy, w.vx)), -7 * STEP, 7 * STEP); }
    w.shoot -= STEP;
    if w.shoot <= 0 {
        w.shoot += FIRE;
        fire(0, lead);
        fire(1, lead);
    }
    for &b in w.shots {
        if !b.alive { continue; }
        b.x += b.vx * STEP;
        b.y += b.vy * STEP;
        if b.x > 165 || b.y < -5 || b.y > 105 { b.alive = false; }
        if hypot(b.x - w.x, b.y - w.y) < HIT {
            b.alive = false;
            w.hits[b.owner] += 1;
            w.flash[b.owner] = sim_time();
            w.spark[b.owner] = [b.x, b.y];
        }
    }
}

// Two cannons on a sea wall, and a speedboat that will not hold still.
fn cannon(y: f64, target: Aim, c: const u8[:], coat: const u8[:]) {
    let a = atan2(target.y - y, target.x - TX);
    let kick = clamp((w.shoot - 0.35) / 0.15, 0.0, 1.0);
    shape3(DRUM, TX, y, 7, 23, 23, 4, "#d8cdb4", GRAIN);
    shape3(DRUM, TX, y, 9.4, 18, 18, 1.4, c);
    push3(TX, y, 10, a);
    shape3(ROUND, -1, 0, 3, 11, 10, 6, coat);
    for s in 2 { shape3(DRUM, -1, s * 11 - 5.5, 2.6, 8, 8, 2, "#7a4f35", 0, 0, PI / 2); }
    rod3(-4 - kick * 3, 0, 5.4, 14 - kick * 4, 0, 5.4, 2.7, "#39405e", METAL);
    rod3(11 - kick * 4, 0, 5.4, 14.6 - kick * 4, 0, 5.4, 3.3, c, METAL);
    if w.shoot > FIRE - 0.09 {
        shape3(GEM, 18, 0, 5.4, 10, 7, 7, "#fff0b0", NEON, sim_time() * 30);
    }
    for k in 3 {
        // Smoke drifts off after each shot.
        let u = (FIRE - w.shoot) / FIRE + k * 0.12;
        if u < 1 { shape3(ROCK, 17 + 10 * u + k * 2, 2 * sin(k * 2.0), 6 + 5 * u, 6 * (1 - u), 6 * (1 - u), 6 * (1 - u), "#ffffff"); }
    }
    pop3();
}

fn boat() {
    let t = sim_time();
    let speed = hypot(w.vx, w.vy);
    // The wake: foam that widens where the boat has been, drawn along the way it came.
    for i in 16 {
        let u = (i as f64) / 16;
        let back = 9 + u * 30;
        let sway = 1.2 * sin(t * 6 - i);
        for s in 2 {
            let side = (s * 2 - 1) * (2 + u * 7) + sway * u;
            let x = w.x - cos(w.heading) * back - sin(w.heading) * side;
            let y = w.y - sin(w.heading) * back + cos(w.heading) * side;
            shape3(ROCK, x, y, 0.2, 5.4 * (1 - u) + 0.8, 2.6 * (1 - u) + 0.6, 0.8, "#f2ffff", 0, w.heading);
        }
    }
    let hit = max(0.0, 1 - (t - max(w.flash[0], w.flash[1])) / 0.3);
    push3(w.x, w.y, 2.4 + 0.6 * sin(t * 5), w.heading, 0, -0.12 * speed / SPEED + 0.05 * sin(t * 6), 1.25);
    let hull = if hit > 0.5 { "#ffffff" } else { "#ff7a2f" };
    shape3(BLOCK, -1.5, 0, 0, 13, 7, 3.6, hull);
    shape3(WEDGE, 6, 0, 0, 9, 8, 3.6, hull);
    shape3(BLOCK, -1.5, 0, 1.9, 12, 5.6, 0.6, "#fff3de");
    shape3(BLOCK, -1.5, 0, 0.4, 13.2, 7.3, 0.9, "#ffe3a8");
    shape3(ROUND, 1.6, 0, 3.4, 3.4, 5.4, 2.8, "#4fc3e8", METAL);
    shape3(ROUND, -2.2, 0, 4, 3.4, 3.8, 4, "#3c4b8f");
    shape3(BALL, -2, 0, 7.4, 4, 4, 4, "#ffd4a6");
    shape3(BALL, -2.3, 0, 8.2, 4.4, 4.4, 3.4, "#fbfbff");
    shape3(ROUND, -8.4, 0, 2.4, 2.4, 3, 4, "#39405e", METAL);
    pop3();
}

fn sea(time: f64) {
    shape3(BLOCK, 80, 50, -4, 520, 420, 4, "#2c9fc4", WAVES);
    // The wall the cannons stand on.
    for i in 9 {
        let y = -26 + i * 19.0;
        shape3(BLOCK, -6, y, 0, 30, 18.6, 10, if i % 2 == 0 { "#e4d7bb" } else { "#dccdaf" }, GRAIN);
        shape3(BLOCK, 8.4, y - 4.6, 6.4, 2.6, 7, 3, "#f1e8d3", GRAIN);
        shape3(ROCK, 12, y + 4, -1.6, 8, 11, 5, "#8f8a86", GRAIN, i);
    }
    // Rocks, buoys and an island on the horizon.
    for i in 9 {
        let a = i * 2.4;
        shape3(ROCK, 86 + 90 * cos(a), -34 + 14 * sin(a), 1, 24 + 16 * scenic_seed(i), 13, 9 + 12 * scenic_seed(i + 4), if i % 2 == 0 { "#7dbb69" } else { "#93a07c" }, GRAIN, a);
    }
    for i in 4 { pine3(60 + i * 22.0, -30, 7, 1); }
    for s in 2 {
        // The boat stays between these two rows of buoys.
        for i in 5 {
            let y = 6 + i * 22.0;
            let bob = 0.7 * sin(time * 2 + i + s * 2);
            shape3(BALL, 90 + s * 67.0, y, 0.4 + bob, 3.6, 3.6, 3.4, "#ff5f57");
            shape3(BALL, 90 + s * 67.0, y, 1.8 + bob, 2.6, 2.6, 2.6, "#fff6e6");
        }
    }
}

export "lead-the-target" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let lead = toggle("lead");
    let speed = number_control("speed", 80);
    if speed != w.bullet_speed { clock.started = false; }
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World { bullet_speed: speed, .. }; }
    for i in steps { step(tick(replay(w)), lead); }

    // Where each cannon is pointing. The leading one also shows where it expects to meet the boat.
    let naive = Aim { w.x, w.y, 0, false };
    let ahead = aim_for(1, lead);
    let red = "#ff4b5c";
    let mint = "#1fd6a5";
    scene3(time, 0, 1.0, 0.93, "#8fdcf2", "#c9f1f2", 80, 48, 0, 420);
    sea(time);
    cannon(TOP_Y, naive, red, "#d9485a");
    cannon(BOTTOM_Y, ahead, mint, "#23a98a");
    boat();
    for i in 1..14 {
        // Dotted sight lines.
        let u = i / 14.0;
        shape3(GEM, TX + (naive.x - TX) * u, TOP_Y + (naive.y - TOP_Y) * u, 5 + 6 * (1 - u), 1.3, 1.3, 1.3, red, NEON);
        shape3(GEM, TX + (ahead.x - TX) * u, BOTTOM_Y + (ahead.y - BOTTOM_Y) * u, 5 + 6 * (1 - u), 1.3, 1.3, 1.3, mint, NEON);
    }
    if lead && ahead.ok {
        hoop3(ahead.x, ahead.y, 1.6, 6.4, 0.6, "#d8fff2", NEON);
        hoop3(ahead.x, ahead.y, 1.6, 2.4, 0.5, "#d8fff2", NEON);
        rod3(w.x, w.y, 1.4, ahead.x, ahead.y, 1.4, 0.45, "#ffe27a", NEON);
    }
    for b in w.shots {
        if !b.alive { continue; }
        let c = if b.owner == 0 { red } else { mint };
        let z = 4 + 7 * clamp(1 - (b.x - TX) / 80, 0.0, 1.0);
        let len = hypot(b.vx, b.vy);
        rod3(b.x - b.vx / len * 9, b.y - b.vy / len * 9, z, b.x, b.y, z, 0.7, c, NEON);
        shape3(BALL, b.x, b.y, z, 4.4, 4.4, 4.4, "#2b3150", METAL);
    }
    for i in 2 {
        let age = sim_time() - w.flash[i];
        if age < 0 || age > 0.45 { continue; }
        let u = age / 0.45;
        for k in 9 {
            let a = k * 0.7;
            let size = 5 * (1 - u);
            shape3(ROCK, w.spark[i][0] + cos(a) * 13 * u, w.spark[i][1] + sin(a) * 13 * u, 6 + 26 * u * (1 - u), size, size, size,
                   if k % 3 == 0 { "#ffffff" } else { "#ffc24d" }, if k % 3 == 0 { 0.0 } else { NEON }, a);
        }
    }
    finish3();

    let names = ["AIMS AT IT", if lead { "AIMS AHEAD" } else { "AIMS AT IT TOO" }];
    let inks = ["#ff8d98", "#7df2d0"];
    for i in 2 {
        let y = 2.5 + i * 86;
        round_rect(26, y, 66, 9, 2.4, "rgba(14,26,52,0.88)");
        label(names[i], 30, y + 2.4, inks[i], 4.4);
        label_number(w.hits[i], 0, 88, y + 1.9, WHITE, 5.4, 2);
    }
}
