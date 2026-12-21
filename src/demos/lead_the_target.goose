namespace lead_the_target_lesson;
import stage;
import kit;
import std;
import math;

let LOOP = 30.0;
let FIRE = 0.5;        // seconds between shots
let SPEED = 34.0;      // how fast the target strafes
let TX = 8.0;          // both turrets stand on the left edge
let TOP_Y = 26.0;
let BOTTOM_Y = 74.0;
let HIT = 4.5;         // how close a bullet has to get to hit

struct Bullet { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, alive: bool = false, owner: i64 = 0 }
struct World {
    x: f64 = 122, y: f64 = 14, vx: f64 = 0, vy: f64 = 0,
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

fn turret(y: f64, target: Aim, tint: const u8[:]) {
    let a = atan2(target.y-y,target.x-TX);
    let kick = clamp((w.shoot-0.35)/0.15,0,1);
    shape3(DRUM,TX,y,-4,20,20,5,"#22233c",METAL);
    shape3(DRUM,TX,y,-1,17,17,2,tint,NEON);
    shape3(DRUM,TX,y,1,16,16,3,"#445574",METAL);
    push3(TX,y,4,a);
    for j in 2 {
        let s = 2*j-1;
        shape3(ROUND,0,s*4,1,11,3,4,"#9da5ba",METAL);
        shape3(BLOCK,1,s*4,3.2,6,1,0.6,tint,NEON);
        rod3(1,s*2,1,14-kick*3,s*2,1,1.3,"#222637");
        rod3(10-kick*3,s*2,1,13-kick*3,s*2,1,1.65,tint,NEON);
    }
    shape3(ROUND,-2,0,3,8,7,5,"#273353");
    shape3(BLOCK,-2,0,5.6,2,5,0.4,tint,NEON);
    pop3();
}

fn orbit(naive: Aim, ahead: Aim) {
    let t = sim_time();
    scene3(t,0,PI/2,1,"#070b24","#0d1533",80,50,0,100000);
    stars3(t);
    shape3(BALL,51,119,-180,115,115,115,"#3d88cb",PLANET,t*0.06,0.5);
    for j in 18 {
        let r = 2+scenic_seed(j)*6;
        shape3(ROCK,22+scenic_seed(j+19)*130,((j*37+t*2)%120)-10,-69,r,r*0.84,r,"#62637b",GRAIN,t*0.21+j);
    }
    for i in 10 {
        shape3(BLOCK,3,5+i*10,-10,17,9.8,8,"#485575",METAL);
        shape3(BLOCK,11,5+i*10,-5,1.2,6,1,"#5dd4ff",NEON);
    }
    turret(TOP_Y,naive,RED);
    turret(BOTTOM_Y,ahead,MINT);
    push3(w.x,w.y,4,w.vy*0.012,0.013*w.vy);
    for j in 2 {
        let s = 2*j-1;
        shape3(ROUND,-2,4*s,0,8,3,1.5,"#ff6231",METAL,-s*0.7);
        shape3(BLOCK,-5,4*s,1,4,1.5,2,"#443e61");
        shape3(BALL,-8,4*s,1,4+sin(t*42),1.2,1.2,"#79fdff",NEON);
    }
    shape3(BALL,0,0,0,14,6,5,"#ffbe29",METAL);
    shape3(BALL,1,0,2,6,3.7,2.4,"#25547d",METAL);
    pop3();
    finish3();
    rect(17,1,78,8,"rgba(6,9,26,0.85)");
    rect(17,91,78,8,"rgba(6,9,26,0.85)");
}

export "lead-the-target" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let lead = toggle("lead");
    let speed = number_control("speed", 80);
    if speed != w.bullet_speed { clock.started = false; }
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World { bullet_speed: speed, .. }; }
    for i in steps {
        step(tick(replay(w)), lead);
    }

    // Where each turret is pointing. The leading one also shows where it expects to meet the target.
    let naive = Aim { w.x, w.y, 0, false };
    let ahead = aim_for(1, lead);
    orbit(naive,ahead);
    line(TX, TOP_Y, naive.x, naive.y, "rgba(255,93,108,0.45)", 2, 2);
    line(TX, BOTTOM_Y, ahead.x, ahead.y, "rgba(138,226,207,0.55)", 2, 2);
    if lead && ahead.ok {
        line(w.x, w.y, ahead.x, ahead.y, "rgba(255,212,71,0.6)");
        ring(ahead.x, ahead.y, 4, MINT);
        cross(ahead.x, ahead.y, MINT, 2);
    }
    // Bullets, with a short streak behind each.
    for b in w.shots {
        if !b.alive { continue; }
        let col = if b.owner == 0 { RED } else { MINT };
        line(b.x, b.y, b.x - b.vx * 0.09, b.y - b.vy * 0.09, col);
        ell(b.x, b.y, 1.9, 1.9, col);
        ell(b.x, b.y, 1.0, 1.0, WHITE);
    }

    for i in 2 {
        let age = sim_time() - w.flash[i];
        if age >= 0 && age < 0.3 {
            draw_frame("motion/impact.webp",floor(age*8/0.3),0,8,1,w.spark[i][0]-10,w.spark[i][1]-10,20,20);
            opacity(1 - age / 0.3);
            ring(w.spark[i][0], w.spark[i][1], 2 + 14 * age, if i == 0 { RED } else { MINT });
            opacity(1);
        }
    }

    // Names and hit counts.
    label("AIMS AT IT", 20, 3, RED, 4);
    label_number(w.hits[0], 0, 92, 3, RED, 4, 2);
    label(if lead { "AIMS AHEAD" } else { "AIMS AT IT TOO" }, 20, 93, MINT, 4);
    label_number(w.hits[1], 0, 92, 93, MINT, 4, 2);
}
