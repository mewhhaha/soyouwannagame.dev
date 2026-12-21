namespace attack_tokens_lesson;
import stage;

import std;
import math;

let LOOP = 8.0;
let CX = 80.0;
let CY = 54.0;
let RING = 32.0;      // where waiting enemies circle
let NEAR = 12.0;      // striking distance
let APPROACH = 0.45;  // seconds to close in
let WINDUP = 0.4;     // the telegraph the player can react to
let STRIKE = 0.15;
let RETREAT = 0.45;
let HIT = APPROACH + WINDUP;                 // the moment the fist lands
let ATTACK = HIT + STRIKE + RETREAT;
let HAND_OUT = 0.25;  // the director waits this long between handing out tokens
let ORBIT = PI / 12;  // radians per second; a third of a turn per loop, so the ring lines up again

struct Enemy { attack: f64 = -1 }  // seconds into its attack, or -1 while circling without a token
struct World {
    tokens: f64 = -1, free: i64 = 0, next: i64 = 0, wait: f64 = 0.3, aim: f64 = -PI / 2, heading: f64 = -PI / 2,
    enemies: Enemy[6] = [Enemy {}; 6], hits: f64[2][24] = [[-9.0, 0.0]; 24], hit_count: i64 = 0,
}
var w = World {};


// The director: a free token goes to the next enemy in turn that is only circling.
// Holders close in, strike once, back off and hand the token back.
fn director_step() {
    w.wait -= STEP;
    if w.free > 0 && w.wait <= 0 {
        for tries in 6 {
            let i = w.next;
            w.next = (w.next + 1) % 6;
            if w.enemies[i].attack < 0 {
                w.enemies[i].attack = 0;
                w.free -= 1;
                w.wait = HAND_OUT;
                break;
            }
        }
    }
    for &e, i in w.enemies {
        if e.attack < 0 { continue; }
        let before = e.attack;
        e.attack += STEP;
        // The player turns to face each wind-up, and every strike lands.
        if before < APPROACH && e.attack >= APPROACH { w.aim = angle_of(i); }
        if before < HIT && e.attack >= HIT {
            w.hits[w.hit_count % 24] = [sim_time(), angle_of(i)];
            w.hit_count += 1;
        }
        if e.attack >= ATTACK {
            e.attack = -1;
            w.free += 1;
        }
    }
}

fn angle_of(i: i64) -> f64 { i * PI / 3 + ORBIT * sim_time() }

// Distance from the player `a` seconds into an attack.
fn reach(a: f64) -> f64 {
    if a < 0 { return RING; }
    if a < APPROACH { return mix_value(RING, NEAR, ease_in_out(a / APPROACH)); }
    if a < HIT { return NEAR + 2 * (a - APPROACH) / WINDUP; }  // lean back to swing
    if a < HIT + STRIKE { return NEAR - 2; }
    return mix_value(NEAR, RING, ease_in_out((a - HIT - STRIKE) / RETREAT));
}

// The gloves follow the same wind-up, contact and recovery clock as the hits.
fn fighter(x: f64, y: f64, a: f64, age: f64, step: f64, player: bool) {
    let active = age >= 0;
    let pull = clamp((age-APPROACH)/WINDUP,0,1);
    let jab = clamp((age-HIT+0.07)/0.07,0,1)*clamp((HIT+0.22-age)/0.13,0,1);
    let coat = if player { "#119fff" } else if active { "#ff8722" } else { "#bd3752" };
    let trim = if player { "#67ffff" } else if active { "#ffe55a" } else { "#56203d" };
    if active || player { hoop3(x,y,0.25,6.6,0.48,trim,NEON); }
    push3(x,y,0,a);
    for j in 2 {
        let s = 2*j-1;
        let foot = s*(1.9+step);
        rod3(0,s*1.6,5,foot,s*2.1,1,1.3,"#252243");
        shape3(ROUND,foot+0.5,s*2.1,1,3.8,2.7,2,coat);
    }
    push3(1.7*jab-0.8*pull,0,6+abs(step)*0.45,0.3*pull-jab*0.7);
    shape3(ROUND,0,0,0,5.8,7.6,6,coat);
    shape3(ROUND,0,0,-1.7,6,7.9,1.3,"#262037");
    shape3(ROUND,0,0,5,6.9,7.4,6.5,"#232039");
    shape3(ROUND,0,0,6,7.2,7.7,1.3,trim,NEON);
    shape3(ROUND,3.2,0,4.6,1.8,6,2.5,"#ec986a");
    for j in 2 {
        let s = j*2-1;
        let arm = if j == 0 { 4-2*pull+6*jab } else { 4.6 };
        rod3(0,3.4*s,1,arm,s*3.6,2.6,1.48,"#743f4a");
        shape3(BALL,0,s*3.6,1,4,4,4,coat);
        shape3(ROUND,arm,s*3.6,2.8,4.1,3.8,4.4,trim,METAL);
    }
    pop3();
    pop3();
}

fn roof(t: f64) {
    scene3(t,0.12*sin(t*PI/4),0.85,1.17,"#391847","#de5471",CX,CY,5,260);
    for i in 32 {
        let x = 14*(i%16)-25;
        let y = if i < 16 { -38 } else { -16 };
        let z = scenic_seed(i)*66-30;
        shape3(BLOCK,x,y,z-52,13,16,104,"#302754");
        for j in 9 {
            let c = if scenic_seed(39*i+j) > 0.6 { "#ff7585" } else { "#4850a3" };
            shape3(BLOCK,x,y+8,z-3-6*j,9,0.4,1.6,c,NEON);
        }
    }
    shape3(BLOCK,CX,CY,-24,119,96,47,"#131837");
    for i in 80 {
        shape3(BLOCK,26+12*(i%10),12+12*(i/10),-0.5,11.86,11.86,1,"#485372",METAL);
    }
    for j in 2 {
        let s = j*2-1;
        shape3(BLOCK,CX,CY+s*46,0,119,1,1.2,"#fd488b",NEON);
        shape3(BLOCK,CX+s*57,CY,0,1,92,1.2,"#fd488b",NEON);
        for i in 7 {
            shape3(BLOCK,CX+s*53,18+i*12,1,4,6,2,"#202340");
            shape3(BLOCK,CX+s*53,18+i*12,2,2,4,0.4,"#83efff",NEON);
        }
    }
    hoop3(CX,CY,0.09,39,0.38,"#b6baff");
    for i in 36 {
        let a = i*PI/18;
        shape3(BLOCK,CX+36*cos(a),CY+36*sin(a),0.1,2.5,0.54,0.1,"#bcc8fb",0,a);
    }
}

export "attack-tokens" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let tokens = number_control("tokens", 2);
    if tokens != w.tokens { clock.started = false; }  // replay from the start with the new count
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World { tokens: tokens, free: tokens as i64, .. }; }
    for i in steps {
        tick(Input {});
        director_step();
        let turn = w.aim-w.heading;
        w.heading += atan2(sin(turn),cos(turn))*STEP*17;
    }

    let t = sim_time();
    roof(t);
    for e, i in w.enemies {
        let angle = angle_of(i);
        let r = reach(e.attack);
        let x = CX + r*cos(angle);
        let y = CY + r*sin(angle);
        let stride = if e.attack < 0 { 0.46 } else { 1.65 };
        fighter(x,y,angle+PI,e.attack,stride*sin(t*16+i),false);
        if e.attack >= APPROACH && e.attack < HIT {
            light3(x,y,8,24*(e.attack-APPROACH)/WINDUP);
        }
    }
    fighter(CX,CY,w.heading,-1,0.55*sin(t*10),true);
    finish3();
    for h in w.hits {
        let age = t - h[0];
        if age < 0 || age >= 0.28 { continue; }
        let x = CX+5*cos(h[1]);
        let y = CY+5*sin(h[1]);
        draw_frame("motion/impact.webp",floor(age*8/0.28),0,8,1,screen3(0,x,y,9)-14,screen3(1,x,y,9)-14,28,28);
    }
    // Pressure meter: one pip per recent hit, newest on the left, fading as it ages.
    rect(2, 2, 43, 10, "rgba(14,15,38,0.85)");
    var slot = 0;
    for n in min(w.hit_count, 24) {
        let age = t - w.hits[(w.hit_count - 1 - n) % 24][0];
        if age > 1.6 || slot > 7 { continue; }
        opacity(1 - age / 1.6);
        rect(4 + slot * 5, 4, 4, 6, RED);
        slot += 1;
    }
    opacity(1);
    // The director's tokens: lit while free, dim while an enemy holds one.
    let plate = 7 * tokens + 4;
    rect(156 - plate, 2, plate, 10, "rgba(14,15,38,0.85)");
    for k in tokens as i64 {
        let x = 152 - k * 7;
        ell(x, 7, 2.2, 2.2, if k < w.free { GOLD } else { "#5a4d2c" });
    }
}
