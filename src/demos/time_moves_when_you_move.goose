namespace time_moves_when_you_move_lesson;
import stage;
import kit;
import std;
import math;

let RUN = 55.0;        // player speed in pixels per real second
let SHOT = 60.0;       // bullet speed in pixels per second of game time
let SLOWEST = 0.08;    // the world never quite stops
let REACH = 9.0;       // touch a gunman from this close to shatter him

struct Box { x: f64, y: f64, w: f64, h: f64 }
let COVER = [Box { 48, 30, 14, 24 }, Box { 92, 60, 26, 10 }, Box { 104, 22, 10, 12 }];
struct Gunman { x: f64, y: f64, phase: f64, every: f64 }
let GUNMEN = [Gunman { 146, 18, 1.41, 1.5 }, Gunman { 34, 7, 0.37, 1.0 }, Gunman { 152, 84, 0.54, 1.2 }];

struct Bullet { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, age: f64 = 0, live: bool = false }
struct Shard { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, turn: f64 = 0 }
struct World {
    x: f64 = 20, y: f64 = 80, travel: f64 = -0.6, stride: f64 = 0,
    clock: f64 = 0, scale: f64 = SLOWEST,
    bullets: Bullet[24] = [Bullet {}; 24], shots: i64 = 0,
    fired: i64[3] = [0; 3], flared: f64[3] = [-9; 3], alive: bool[3] = [true; 3],
    shards: Shard[10] = [Shard {}; 10], broke: f64 = -1,
    hits: i64 = 0, flash: f64 = 9, cleared: f64 = 0,
}
var w = World {};

// The trick: every object in the world advances by this fraction of the real time step.
// Standing still leaves a sliver of time, so bullets crawl instead of freezing.
fn time_scale(speed: f64, on: bool) -> f64 {
    return if on { max(SLOWEST, speed / RUN) } else { 1.0 };
}

fn blocked(x: f64, y: f64, margin: f64) -> bool {
    for c in COVER {
        if x > c.x - margin && x < c.x + c.w + margin && y > c.y - margin && y < c.y + c.h + margin { return true; }
    }
    return x < 4 || x > 156 || y < 4 || y > 96;
}

// The replay is a fixed list of keypresses: stand still to read the room, then a short dash
// toward the next point. It presses exactly the same keys with the effect on or off.
struct Dash { from: f64, to: f64, x: f64, y: f64 }
let ROUTE = [Dash { 0.84, 1.32, 81, 60 }, Dash { 1.93, 2.47, 81, 60 }, Dash { 3.01, 3.25, 81, 60 },
             Dash { 3.69, 4.25, 112, 50 }, Dash { 4.61, 4.7, 112, 50 }, Dash { 5.06, 5.62, 146, 18 },
             Dash { 6.08, 6.43, 146, 18 }];

fn pilot() -> Input {
    let t = sim_time();
    for d in ROUTE {
        let gap = hypot(d.x - w.x, d.y - w.y);
        if t >= d.from && t < d.to && gap > 1 && w.alive[0] { return Input { x: (d.x - w.x) / gap, y: (d.y - w.y) / gap }; }
    }
    return Input {};
}

fn step(ctrl: Pad, on: bool) {
    let push = min(1.0, hypot(ctrl.x, ctrl.y));
    // The player always moves in real time.
    if push > 0.05 {
        w.travel = atan2(ctrl.y, ctrl.x);
        let nx = w.x + cos(w.travel) * push * RUN * STEP;
        let ny = w.y + sin(w.travel) * push * RUN * STEP;
        w.stride += hypot(nx-w.x,ny-w.y)*0.46;
        if !blocked(nx, w.y, 3) { w.x = nx; }
        if !blocked(w.x, ny, 3) { w.y = ny; }
    }
    w.scale = time_scale(push * RUN, on);
    let dt = STEP * w.scale;
    w.clock += dt;
    w.flash += STEP;
    for g, k in GUNMEN {
        let due = floor((w.clock + g.phase) / g.every) as i64;
        if w.alive[k] && due > w.fired[k] {
            w.fired[k] = due;
            w.flared[k] = w.clock;
            let a = atan2(w.y - g.y, w.x - g.x);
            w.bullets[w.shots % 24] = Bullet { g.x + cos(a) * 6, g.y + sin(a) * 6, cos(a) * SHOT, sin(a) * SHOT, 0, true };
            w.shots += 1;
        }
        if w.alive[k] && hypot(w.x - g.x, w.y - g.y) < REACH {
            w.alive[k] = false;
            w.broke = w.clock;
            for &s, i in w.shards {
                let a = i * 2.4 + w.travel;
                s = Shard { g.x, g.y, cos(a) * (18 + i * 3), sin(a) * (18 + i * 3), i * 1.7 };
            }
        }
    }
    for &b in w.bullets {
        if !b.live { continue; }
        b.x += b.vx * dt;
        b.y += b.vy * dt;
        b.age += dt;
        if blocked(b.x, b.y, 0) { b.live = false; }
        if hypot(b.x - w.x, b.y - w.y) < 4 {
            b.live = false;
            w.hits += 1;
            w.flash = 0;
        }
    }
    for &s in w.shards {
        s.x += s.vx * dt;
        s.y += s.vy * dt;
        s.vx *= 1 - 2.5 * dt;
        s.vy *= 1 - 2.5 * dt;
    }
    // Someone playing who clears the room gets a fresh one after a moment.
    if !w.alive[0] && !w.alive[1] && !w.alive[2] { w.cleared += STEP; }
    if w.cleared > 2 { w = World {}; }
}

// Everything in the range except the runner uses the scaled game clock.
fn range_floor() {
    scene3(w.clock,0,1.14,0.98,"#6389ad","#90cde6",80,50,2,3000);
    shape3(BLOCK,80,50,-4,210,150,6,"#477196");
    for i in 10 {
        for j in 6 {
            shape3(BLOCK,8+i*16,10+j*16,-1,15.88,15.88,2,"#b6d5e0");
        }
    }
    for j in 2 {
        let y=96*j+2;
        shape3(BLOCK,80,y,0.1,160,1,0.2,"#31749b");
        for i in 10 {
            shape3(BLOCK,8+16*i,j*110-5,0,15.7,9,6,"#456686",METAL);
            shape3(BLOCK,8+16*i,j*110-5,3.1,10,0.8,0.3,"#a4ffff",NEON);
        }
        shape3(BLOCK,j*158+1,50,0,2,105,4,"#5b87a0");
    }
    for c in COVER {
        let x=c.x+c.w/2;
        let y=c.y+c.h/2;
        shape3(ROUND,x,y,5,c.w,c.h,10,"#5994b2",METAL);
        shape3(BLOCK,x,y,6,c.w+0.12,c.h+0.12,1,"#eaffff",NEON);
        shape3(ROUND,x,y,10,c.w,c.h,3,"#f7ffff");
        for i in 3 {
            shape3(BLOCK,x-2+i*2,y,11.55,0.8,4,0.2,"#7191a9",0,0.4);
        }
    }
}

fn gunman(g: Gunman, k: i64) {
    let a=atan2(w.y-g.y,w.x-g.x);
    push3(g.x,g.y,0,a);
    for j in 2 {
        let s=j*2-1;
        rod3(0,s*1.6,5,s*2,s*2,0.6,1.3,"#940d39");
        rod3(0,s*3,7,5,s,6,1.22,"#d21c38");
    }
    shape3(ROCK,0,0,6,5.6,8.5,8,"#dd1634");
    shape3(GEM,0,0,11,7,7,8,"#fa2536",METAL);
    shape3(BLOCK,2.48,0,11,1.4,4.2,1.5,"#5b1232");
    shape3(BLOCK,6,0,6,5,1.8,2.4,"#202030");
    if w.clock-w.flared[k]<0.065 {
        shape3(GEM,10,0,6,6,4,4,"#ffcc42",NEON);
    }
    pop3();
}

fn range_scene() {
    range_floor();
    for g,k in GUNMEN { if w.alive[k] { gunman(g,k); } }
    for s in w.shards {
        if w.broke<0 { break; }
        let age=w.clock-w.broke;
        let z=max(1.0,6+age*(25-46*age));
        shape3(GEM,s.x,s.y,z,4.4,2.1,3.6,"#e11432",METAL,s.turn+min(age,0.7)*6,s.turn);
    }
    push3(w.x,w.y,0,w.travel,0,0,0.85);
    scout3(w.stride,"#173657","#253557",false);
    shape3(ROUND,-3,0,7,3,5,6,"#0ed9ed");
    shape3(BLOCK,0,0,14.6,4,1.4,0.4,"#52ffff",NEON);
    pop3();
    for b in w.bullets {
        if !b.live { continue; }
        let tail = min(b.age,0.55);
        rod3(b.x,b.y,6,b.x-b.vx*tail,b.y-b.vy*tail,6,0.27,"#dd2537");
        shape3(BALL,b.x,b.y,6,3.6,3.6,3.6,"#681330");
        shape3(BALL,b.x,b.y,7,2.5,2.5,2.5,"#ff2716",NEON);
    }
    finish3();
}

export "time-moves-when-you-move" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let on = toggle("on");
    let steps, reset = advance(time, dt, 8.0);
    if reset { w = World {}; }
    for i in steps {
        let replay = if playing() { Input {} } else { pilot() };
        step(tick(replay), on);
    }

    range_scene();

    // How fast the world runs right now: a cold rim while time is nearly still, and a bar.
    for k in 6 {
        opacity(0.1 * (1 - w.scale));
        rect(k, k, W - 2 * k, 1, "#7f9cff");
        rect(k, H - k - 1, W - 2 * k, 1, "#7f9cff");
        rect(k, k + 1, 1, H - 2 * k - 2, "#7f9cff");
        rect(W - k - 1, k + 1, 1, H - 2 * k - 2, "#7f9cff");
    }
    opacity(1);
    round_rect(2,89,52,9,1,"#152239e8");
    label("TIME",4,91.6,"#dafbff",3.6);
    label_number(w.scale,2,52,91,"#ffffff",4.4,2);
    rect(16,92,22,2.6,"#698298");
    rect(16, 92, 22 * w.scale, 2.6, "#e8333a");
    for i in min(w.hits, 10) { rect(156 - i * 4, 4, 3, 3, "#d8142a"); }
    if w.flash < 0.3 {
        opacity(0.4 * (1 - w.flash / 0.3));
        rect(0, 0, W, H, "#ff2a2a");
        opacity(1);
        ring(screen3(0,w.x,w.y,5), screen3(1,w.x,w.y,5), 4 + w.flash * 40, "#d8142a");
    }
}
