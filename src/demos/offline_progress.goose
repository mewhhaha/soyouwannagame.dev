namespace offline_progress_lesson;
import stage;
import std;
import math;

// Earnings while the game is closed. Nothing runs while it is closed, so do not play the missed
// time back. On quit, store a timestamp. On return, work out the gap and pay out once:
//     earned = rate * min(gap, cap)
// One multiplication, however long the player was away.
// The toggle plays the gap back one second at a time instead, to show what that costs.

let RATE = 5.0;          // gems per second while playing
let OPEN = 3.0;          // seconds the game is open before it closes
let AWAY = 4.0;          // seconds the closed period takes on screen
let TPS = 6000.0;        // catch-up steps per second on this pretend machine
let START = 1000.0;
let PILE = ["#ff6b8b", "#4cc9f0", "#ffd166", "#b388ff", "#3ed598"];

fn smooth_step(u: f64) -> f64 {
    let c = clamp(u, 0.0, 1.0);
    return c * c * (3.0 - 2.0 * c);
}

// The ore press uses the same production clock as the payout. Freeze the
// crank, belt and falling gems together when the workshop shuts down.
fn cog(x: f64, y: f64, z: f64, radius: f64, phase: f64) {
    push3(x,y,z,0,-PI/2,0,radius);
    push3(0,0,0,phase);
    shape3(DRUM,0,0,0,1.76,1.76,0.28,"#bc6930");
    shape3(DRUM,0,0,0.15,1.4,1.4,0.08,"#673832");
    for i in 12 {
        let a=i*PI/6;
        shape3(BLOCK,0.92*cos(a),0.92*sin(a),0,0.34,0.28,0.29,"#ffc259",0,a);
        if i%2==0 { shape3(BLOCK,0,0,0.2,1.49,0.16,0.1,"#e99638",0,a); }
    }
    shape3(HEX,0,0,0.29,0.56,0.56,0.24,"#ffdf89",METAL);
    pop3();
    pop3();
}

fn workshop(t: f64, running: bool, earned: f64) {
    scene3(t,-0.28,0.4,1.12,"#142038","#442b3d",23,6,9,220);
    shape3(BLOCK,0,0,-3,450,320,4,"#211733");
    for i in 26 {
        shape3(BLOCK,i*8-80,0,-1,7.88,132,2,"#624244",GRAIN);
        shape3(BLOCK,i*8-80,-25,38,7.9,2,76,"#284454",GRAIN);
    }
    for i in 5 {
        let x=i*21-46;
        rod3(x,-21,0,x,-21,54,1.1,"#c96b32",METAL);
        for j in 4 { shape3(DRUM,x,-21,6+j*12,3,3,1.3,"#e9a24b"); }
        shape3(BLOCK,x+9,-21,18,14,2,24,"#112237");
        for j in 4 {
            shape3(BLOCK,x+9,-19.8,11+j*5,12,0.7,3.8,if running { "#ffa743" } else { "#326d93" },NEON);
        }
    }
    // Boiler and pressure wheels.
    for i in 2 {
        let x=i*28-15;
        shape3(DRUM,x,-4,20,10,10,39,"#17636c");
        for j in 4 { shape3(DRUM,x,-4,4+j*11,11,11,2,"#d88943",METAL); }
        shape3(BALL,x,-4,39,9.8,9.8,6,"#ef9b41");
    }
    shape3(ROUND,0,1,18,34,14,31,"#15334a");
    shape3(ROUND,0,2,28,30,16,10,"#21808b");
    cog(-5,11,24,8,t*2);
    cog(8.7,11,24,6.1,-t*2.62+0.25);
    shape3(ROUND,0,9,10,19,3,12,"#d8843f");
    shape3(BLOCK,0,10,9,16,2,9,"#1c1120");
    if running { light3(0,15,12,21); }
    // Faceted crystals travel from the hatch to a brass bin.
    shape3(ROUND,0,19,5,16,21,3,"#152536");
    for j in 9 {
        shape3(DRUM,0,11+2*j,6,1.8,1.8,15,"#7598a4",METAL,0,0,PI/2);
    }
    for j in 2 { shape3(BLOCK,j*16-8,20,6,1,20,2,"#ffab3d"); }
    for j in 4 {
        let u=(t*RATE+j)%4;
        shape3(GEM,0,11+5*u,9.6-max(0.0,u-3.4)*7,5.2,5.2,6,PILE[j],0,u);
    }
    shape3(ROUND,0,34,1,23,11,4,"#ba6234");
    for i in 2 { shape3(BLOCK,0,29+i*10,3,23,1,4,"#fdb251"); }
    for j in 6+min(44,(earned/2300) as i64) {
        shape3(GEM,(j%6)*3.3-8,32+(j%3)*1.6,4+j/6,4.2,4.2,4.8,PILE[j%5],0,j);
    }
    finish3();
}

export "offline-progress" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let away = number_control("away", 9);
    let cap = number_control("cap", 8);
    let replay = toggle("steps");

    let counted = min(away, cap);            // hours that earn
    let ticks = counted * 3600.0;            // one step per second of game time
    let earned = RATE * ticks;
    let back = if replay { 0.6 + ticks / TPS + 2.5 } else { 4.8 };
    let loop_len = OPEN + AWAY + back;
    let t = time % loop_len;

    // Which part of the story we are in: 0 playing, 1 closed, 2 back.
    let phase = if t < OPEN { 0 } else if t < OPEN + AWAY { 1 } else { 2 };
    let into = t - OPEN - AWAY;

    var total = START + RATE * min(t, OPEN);
    var steps = 0.0;
    var gone = 0.0;                          // hours the player has been away so far
    if phase == 1 {
        gone = away * smooth_step((t - OPEN) / AWAY);
    } else if phase == 2 {
        gone = away;
        if replay {
            steps = clamp((into - 0.6) * TPS, 0.0, ticks);
            total = START + RATE * OPEN + RATE * steps;
        } else {
            total = START + RATE * OPEN + earned * smooth_step(into / 1.2);
        }
    }
    let working = replay && phase == 2 && steps < ticks;

    let running = phase == 0 || working;
    let spin = min(t,OPEN)+steps/TPS;
    workshop(spin,running,total-START);
    round_rect(96,4,63,64,2,"#08142af5");
    round_rect(4,8,36,9,2,"#08142af5");
    rect(0,74,160,26,"#091126ed");
    if phase == 1 {
        rect(0,0,160,100,"#050d2c68");
        round_rect(16,30,65,21,2,"#09132add");
        ell(78, 20, 6, 6, "#e8e6ff");
        ell(81, 18, 5, 5, "#05040c");
        for i in 9 {
            rect(10 + ((i * 47) % 80), 12 + ((i * 29) % 30), 1, 1, "#c9dfef");
        }
        label("game closed", 50, 34, WHITE, 6.0, 1.0);
        label("nothing runs", 50, 43, "#c9dfef", 4.5, 1.0);
    }
    if phase == 2 {
        // The welcome-back card.
        let slide = smooth_step(into / 0.4);
        opacity(slide);
        rect(10, 15, 80, 53, "#1d1946");
        box(10, 15, 80, 53, "#7a5cff");
        label("welcome back", 50, 18, SUN, 6.0, 1.0);
        label("away", 16, 27, "#c9dfef", 4.5);
        label_number(away, 1, 84, 27, WHITE, 4.5, 2.0);
        label("h", 86, 27, "#c9dfef", 4.5);
        label("counted", 16, 34, "#c9dfef", 4.5);
        label_number(counted, 1, 84, 34, if away > cap { RED } else { WHITE }, 4.5, 2.0);
        label("h", 86, 34, "#c9dfef", 4.5);
        let paid = if replay { RATE * steps } else { earned * smooth_step(into / 1.2) };
        label("+", 16, 47, MOSS, 9.0);
        label_number(paid, 0, 84, 47, MOSS, 9.0, 2.0);
        if !replay {
            label("rate x time, once", 50, 59, "#c9dfef", 4.0, 1.0);
        } else if working {
            label("catching up", 50, 59, SUN, 4.0, 1.0);
        } else {
            label("done, finally", 50, 59, "#c9dfef", 4.0, 1.0);
        }
        opacity(1);
    }

    // State tag.
    ell(8, 13, 1.6, 1.6, if phase == 0 { MOSS } else if phase == 1 { RED } else { SUN });
    label(if phase == 0 { "playing" } else if phase == 1 { "closed" } else { "returned" }, 12, 10.5, "#c9dfef", 4.0);

    // Right column: the total and the cost.
    label("gems", 100, 8, "#c9dfef", 4.5);
    label_number(total, 0, 156, 14, WHITE, 8.0, 2.0);
    label("steps run", 100, 32, "#c9dfef", 4.5);
    var done = 0.0;
    if phase == 2 { done = if replay { steps } else { 1.0 }; }
    label_number(done, 0, 156, 38, if replay && phase == 2 { SUN } else { MOSS }, 8.0, 2.0);
    if replay {
        label("one per second away", 156, 49, "#c9dfef", 4.0, 2.0);
        // Catch-up progress.
        rect(100, 58, 56, 4, "#241f52");
        if phase == 2 { rect(100, 58, 56 * steps / ticks, 4, SUN); }
        if working {
            for k in 6 {
                let a = t * 8 + k * PI / 3;
                opacity(0.2 + 0.8 * (k / 5.0));
                ell(128 + 4 * cos(a), 68 + 4 * sin(a), 0.9, 0.9, SUN);
            }
            opacity(1);
        }
    } else {
        label("one multiplication", 156, 49, "#c9dfef", 4.0, 2.0);
    }

    // The gap, to scale: the whole bar is 72 hours. Teal pays, grey is lost to the cap.
    rect(4, 78, 152, 6, "#241f52");
    let pw = 152.0 / 72.0;
    rect(4, 78, min(gone, cap) * pw, 6, "#3ed598");
    if gone > cap { rect(4 + cap * pw, 78, (gone - cap) * pw, 6, "#4a4768"); }
    rect(4 + cap * pw - 0.5, 75, 1, 12, SUN);
    round_rect(0,69,12+cap*pw,7,1,"#091126");
    label("cap", max(8,4+cap*pw), 70, SUN, 4.0, 1.0);
    label("time away", 4, 90, "#c9dfef", 4.0);
    label_number(gone, 1, 150, 90, WHITE, 4.0, 2.0);
    label("h", 152, 90, "#c9dfef", 4.0);
}
