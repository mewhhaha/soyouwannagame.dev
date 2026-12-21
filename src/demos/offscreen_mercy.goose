namespace offscreen_mercy_lesson;
import stage;
import kit;
import std;
import math;

// Six spitters circle the player and take turns to shoot. The bright rectangle is the camera.
// With mercy on, a spitter outside it charges its next shot slowly, so the player is rarely
// shot by something they cannot see.

let LOOP = 13.96;       // two laps of the autopilot's circle
let HALF_W = 40.0;      // half the camera rectangle
let HALF_H = 24.0;
let SPEED = 34.0;
let RELOAD = 1.7;       // seconds of charge before a spitter fires
let SHOT_SPEED = 42.0;
let FOES = 6;

// Each spitter has a seat on a slow circle around the player: starting angle, spin, distance.
let PHASE = [0.0, 1.05, 2.1, 3.15, 4.2, 5.25];
let SPIN = [0.5, -0.4, 0.35, -0.55, 0.45, -0.3];
let DIST = [34.0, 52.0, 38.0, 56.0, 32.0, 46.0];

struct Foe { x: f64 = 80, y: f64 = 50, charge: f64 = 0, flash: f64 = 0 }
// `unseen` remembers whether the shot was fired from outside the camera.
struct Shot { x: f64 = 0, y: f64 = 0, vx: f64 = 0, vy: f64 = 0, life: f64 = 0, unseen: bool = false }
struct World {
    x: f64 = 80, y: f64 = 50,
    stride: f64 = 0, face: f64 = 0,
    foes: Foe[6] = [Foe {}; 6],
    shots: Shot[24] = [Shot {}; 24],
    next: i64 = 0,
    seen_hits: i64 = 0, unseen_hits: i64 = 0, hurt: f64 = 0,
}
var w = World {};

fn fresh() -> World {
    var f = World { x: 96, y: 50, .. };
    for &e, i in f.foes {
        e.charge = i * 0.3;
        e.x = 80 + DIST[i] * cos(PHASE[i]);
        e.y = 50 + 0.7 * DIST[i] * sin(PHASE[i]);
    }
    return f;
}

// The camera follows the player but cannot leave the level.
fn camera() -> f64, f64 {
    return clamp(w.x, HALF_W, 160.0 - HALF_W), clamp(w.y, HALF_H, 100.0 - HALF_H);
}

fn on_screen(x: f64, y: f64) -> bool {
    let cx, cy = camera();
    return abs(x - cx) < HALF_W && abs(y - cy) < HALF_H;
}

// Two laps round a circle, then start over.
fn replay() -> Input {
    let a = 0.9 * sim_time();
    return Input { x: -0.42 * sin(a), y: 0.42 * cos(a) };
}

fn step(ctrl: Pad, mercy: bool, rate: f64) {
    if hypot(ctrl.x,ctrl.y) > 0 { w.face = atan2(ctrl.y,ctrl.x); w.stride += hypot(ctrl.x,ctrl.y)*SPEED*STEP*0.52; }
    w.x = clamp(w.x + ctrl.x * SPEED * STEP, 8.0, 152.0);
    w.y = clamp(w.y + ctrl.y * SPEED * STEP, 8.0, 92.0);
    w.hurt = max(0.0, w.hurt - STEP);
    let t = sim_time();
    for &e, i in w.foes {
        // Glide toward the seat, so the ring around the player keeps turning.
        let a = PHASE[i] + SPIN[i] * t;
        let sx = clamp(w.x + DIST[i] * cos(a), 6.0, 154.0);
        let sy = clamp(w.y + 0.7 * DIST[i] * sin(a), 6.0, 94.0);
        let d = hypot(sx - e.x, sy - e.y);
        if d > 0.01 {
            let m = min(d, 42 * STEP);
            e.x += (sx - e.x) / d * m;
            e.y += (sy - e.y) / d * m;
        }
        e.flash = max(0.0, e.flash - STEP);
        // The trick: a spitter out of sight charges at a fraction of the normal rate.
        let hidden = !on_screen(e.x, e.y);
        e.charge += STEP * (if hidden && mercy { rate } else { 1.0 });
        if e.charge >= RELOAD {
            e.charge = 0;
            e.flash = 0.3;
            let dx = w.x - e.x;
            let dy = w.y - e.y;
            let len = max(0.001,hypot(dx, dy));
            w.shots[w.next] = Shot {
                x: e.x, y: e.y, vx: dx / len * SHOT_SPEED, vy: dy / len * SHOT_SPEED,
                life: 2.4, unseen: hidden,
            };
            w.next = (w.next + 1) % 24;
        }
    }
    for &s in w.shots {
        if s.life <= 0 { continue; }
        s.x += s.vx * STEP;
        s.y += s.vy * STEP;
        s.life -= STEP;
        if hypot(s.x - w.x, s.y - w.y) < 5.5 {
            s.life = 0;
            w.hurt = 0.35;
            if s.unseen { w.unseen_hits += 1; } else { w.seen_hits += 1; }
        }
    }
}

fn crypt(t: f64) {
    scene3(t,0,asin(0.8),1,"#162238","#24354a",80,62.5,0,100000);
    shape3(BLOCK,80,60,-2,179,140,3,"#171830");
    for i in 160 {
        let x = i%16*10+5;
        let y = (i/16)*12.5+6.25;
        let c = if scenic_seed(i) > 0.6 { "#3b5358" } else { "#31464a" };
        shape3(BLOCK,x,y,-0.5,9.85,12.35,1,c,GRAIN);
        if scenic_seed(i+230) > 0.76 {
            shape3(ROCK,x+3,y+4,0.1,3,4,0.7,"#467052");
            shape3(ROCK,x+1,y+3,0.1,1.8,2,1.5,"#5e7674");
        }
    }
    for j in 2 {
        hoop3(80,60,0.12,35+3*j,0.39,"#938059");
        for i in 10 {
            let x = 8+16*i;
            shape3(BLOCK,x,3+j*117,3,15.8,6,6,"#262944");
            shape3(BLOCK,x,3+j*117,6,14,5,1.5,"#55526b");
        }
        for i in 4 {
            let x = 4+152*j;
            let y = 16+26*i;
            shape3(HEX,x,y,4,9,10,8,"#3b3557");
            shape3(HEX,x,y,8,7,8,1,"#f4741d",NEON);
            if i%2 == 0 { light3(x,y,10,26); }
        }
    }
    for e,i in w.foes {
        let pulse = min(e.charge/RELOAD,1.0);
        let a = atan2((w.y-e.y)*1.25,w.x-e.x);
        push3(e.x,e.y*1.25+4,0,a);
        for j in 6 {
            let b = j*PI/3;
            let r = 5+sin(t*9+j*3.0);
            rod3(0,0,4,r*cos(b),r*sin(b),1,1.1,"#5d2785");
            shape3(BALL,r*cos(b),r*sin(b),1,2.1,2.1,2,"#bf60c6");
        }
        let z = 6+0.9*sin(i+t*6);
        shape3(BALL,0,0,z,9,10,8,"#a046e5");
        shape3(BALL,2,0,z+2,7,7,6,"#241432");
        shape3(BALL,3.8,0,z+3,4,4,4,"#ffe489",NEON);
        shape3(BALL,4.9,0,z+4,2,1.4,2.6,"#3c1330");
        for j in 2 {
            shape3(CONE,-2,3*(2*j-1),z+4,3,3,6,"#ecd5ac",0,0,-0.42);
        }
        let size = 1+4*pulse;
        shape3(BALL,5.5,0,z-1,size,size,size,"#ff983d",NEON);
        pop3();
    }
    push3(w.x,w.y*1.25+4,0,w.face,0,0,0.99);
    scout3(w.stride,"#1774da",if w.hurt > 0 { "#ff5443" } else { "#5de5ff" },false);
    pop3();
    finish3();
    for j in 2 {
        for i in 4 { fire_frame(4+j*152,3+i*20.8,13,t*11+i,false); }
    }
}

export "offscreen-mercy" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let mercy = toggle("mercy");
    let rate = number_control("rate", 0.05);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = fresh(); }
    for i in steps {
        step(tick(replay()), mercy, rate);
    }

    crypt(sim_time());
    let cx, cy = camera();
    // Shots and spitters, with the charge of each spitter drawn under it.
    for s in w.shots {
        if s.life <= 0 { continue; }
        line_w(s.x,s.y,s.x-s.vx*0.13,s.y-s.vy*0.13,if s.unseen { RED } else { GOLD },1.2);
        ell(s.x, s.y, 2.0, 2.0, if s.unseen { RED } else { GOLD });
        ell(s.x, s.y, 0.9, 0.9, WHITE);
    }
    for e in w.foes {
        let hidden = !on_screen(e.x, e.y);
        let slow = hidden && mercy;
        if e.flash > 0 { ring(e.x, e.y, 6 + 10 * (0.3 - e.flash), WHITE); }

        rect(e.x - 5, e.y + 6, 10, 1.6, "rgba(14,15,38,0.8)");
        rect(e.x - 5, e.y + 6, 10 * min(e.charge / RELOAD, 1.0), 1.6, if slow { MINT } else { GOLD });
    }
    if w.hurt > 0 { ring(w.x, w.y, 6 + 14 * (0.35 - w.hurt), RED); }

    // Everything outside the camera is what the player cannot see.
    let dim = "rgba(5,6,20,0.49)";
    rect(0, 0, 160, cy - HALF_H, dim);
    rect(0, cy + HALF_H, 160, 100 - cy - HALF_H, dim);
    rect(0, cy - HALF_H, cx - HALF_W, 2 * HALF_H, dim);
    rect(cx + HALF_W, cy - HALF_H, 160 - cx - HALF_W, 2 * HALF_H, dim);
    box(cx - HALF_W, cy - HALF_H, 2 * HALF_W, 2 * HALF_H, WHITE);
    label("CAMERA", cx - HALF_W + 2, cy - HALF_H + 2, WHITE, 3.5);

    // Hits taken, split by whether the shooter was on screen when it fired.
    rect(3, 85, 76, 12, "rgba(14,15,38,0.88)");
    ell(8, 91, 2, 2, GOLD);
    label("HITS SEEN", 12, 88.5, "#c4c9ee", 4);
    label_number(w.seen_hits, 0, 76, 88, GOLD, 5.5, 2);
    rect(81, 85, 76, 12, "rgba(14,15,38,0.88)");
    ell(86, 91, 2, 2, RED);
    label("HITS FROM OFF SCREEN", 90, 88.5, "#c4c9ee", 4);
    label_number(w.unseen_hits, 0, 154, 88, RED, 5.5, 2);
}
