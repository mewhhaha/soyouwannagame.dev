namespace gravity_flip_lesson;
import stage;
import kit;
import std;
import math;

// No jump at all. One button turns gravity upside down, and it only works while you are
// standing on something. The rooms do the rest.

let TILE = 10.0;
let TOP = 5.0;           // the room is drawn this far down the stage
let RUN = 88.0;
let LOOP = 120.0;

// Each room is a floor and a ceiling with spikes on them. '^' stands on the floor, 'v' hangs
// from the ceiling. Sixteen tiles across.
let FLOOR = ["......^^^.......",
             "....^^......^^..",
             ".....^...^...^.."];
let CEIL  = ["...........vvv..",
             "........vv......",
             ".....v...v...v.."];

struct Level {
    hero: Body = Body { x: 12, y: 80, w: 8, h: 9 },
    rotation: f64 = 0,
    gs: f64 = 1,             // 1 is gravity down, -1 is gravity up
    room: i64 = 0, flips: i64 = 0, dead: f64 = 0,
    ring: f64 = 0, cool: f64 = 0, deaths: i64 = 0,
    // The last few places the hero was in the air, so a flip shows as a path.
    trail_x: f64[12] = [0.0; 12], trail_y: f64[12] = [0.0; 12], ticks: i64 = 0,
}
var lv = Level {};

let SOLIDS = [Solid { 0, 0, 160, 10 }, Solid { 0, 80, 160, 10 }];

fn start_room(room: i64) {
    lv.room = room;
    lv.hero = Body { x: 12, y: 80, w: 8, h: 9 };
    lv.gs = 1;
    lv.rotation = 0;
}

fn spike_floor(col: i64) -> bool { col >= 0 && col < 16 && FLOOR[lv.room][col] == '^' }
fn spike_ceil(col: i64) -> bool { col >= 0 && col < 16 && CEIL[lv.room][col] == 'v' }

fn standing() -> bool { return if lv.gs > 0 { lv.hero.ground } else { lv.hero.ceiling }; }

// Does anything on the hero's body touch a spike?
fn on_spike() -> bool {
    let h = lv.hero;
    for col in 16 {
        let x = col * TILE + 2.0;
        let overlap_x = h.x + 4 > x && h.x - 4 < x + 6;
        if spike_floor(col) && overlap_x && h.y > 74.5 { return true; }
        if spike_ceil(col) && overlap_x && h.y - 9 < 15.5 { return true; }
    }
    return false;
}

// Autopilot. With the standing rule it walks right and flips when a spike is coming up on the
// surface it is walking on. When flips work in mid-air it can do better: hover in the middle.
fn replay(midair: bool) -> Input {
    let h = lv.hero;
    var flip = false;
    if midair {
        let yc = h.y - 4.5;
        let want = if 45.0 - yc - 0.12 * h.vy > 0 { 1.0 } else { -1.0 };
        flip = want != lv.gs && lv.cool <= 0;
    } else if standing() {
        let col = floor((h.x + 4 + 14) / TILE) as i64;
        flip = if lv.gs > 0 { spike_floor(col) } else { spike_ceil(col) };
    }
    return Input { x: 1, action: flip && !clock.prev.action };
}

fn step(ctrl: Pad, midair: bool, gravity: f64) {
    lv.ring -= STEP;
    lv.cool -= STEP;
    if lv.dead > 0 {
        lv.dead -= STEP;
        if lv.dead <= 0 { start_room(lv.room); }
        return;
    }
    var h .= lv.hero;
    if (ctrl.action_pressed || ctrl.jump_pressed) && (standing() || midair) {
        lv.gs = -lv.gs;
        lv.flips += 1;
        lv.ring = 0.3;
        lv.cool = 0.05;
    }
    // A second flip reverses the turn from the current pose.
    lv.rotation = approach(lv.rotation,if lv.gs < 0 { PI } else { 0.0 },STEP*PI/0.22);
    h.vx = approach(h.vx, ctrl.x * RUN, 1200 * STEP);
    h.vy = clamp(h.vy + lv.gs * gravity * STEP, -300.0, 300.0);
    move_body(h, SOLIDS[..], STEP);
    if h.x < 4 { h.x = 4; h.vx = 0; }
    if h.x > 164 {
        // Through the door: the next room, still upside down if you were.
        let keep = lv.gs;
        let y = h.y;
        start_room((lv.room + 1) % 3);
        lv.hero.y = y;
        lv.hero.x = 4;
        lv.gs = keep;
        if keep < 0 { lv.rotation = PI; }
        return;
    }
    lv.ticks += 1;
    if lv.ticks % 4 == 0 {
        for i in 11 {
            lv.trail_x[11 - i] = lv.trail_x[10 - i];
            lv.trail_y[11 - i] = lv.trail_y[10 - i];
        }
        lv.trail_x[0] = if standing() { -99.0 } else { h.x };
        lv.trail_y[0] = h.y - 4.5;
    }
    if on_spike() { lv.dead = 0.6; lv.deaths += 1; }
}

// Looking straight across the station keeps the floor and spikes on the
// collision plane. The astronaut turns about the centre of the same body.
fn station(t: f64, ready: bool) {
    scene3(t,0,0,1,"#070b26","#532553",80,0,50,400);
    for i in 145 {
        let r = 0.4+scenic_seed(i);
        shape3(BALL,scenic_seed(i+145)*265-52,-205,scenic_seed(i+290)*150-25,r,r,r,"#b5cdff",NEON);
    }
    let worlds = ["#358bd8","#df5331","#9e63ea"];
    shape3(BALL,54+lv.room*25,-133,19,90,90,90,worlds[lv.room],PLANET,t*0.14);
    for i in 6 {
        let x = i*38-14;
        shape3(BLOCK,x,-35,50,4,5,85,"#324460",METAL);
        for j in 2 {
            let s = j*2-1;
            rod3(x,-35,50+s*16,x+19,-35,50+s*38,1.3,"#43617b");
            shape3(BLOCK,x,-32,50+s*22,1,1,10,"#5bf8ff",NEON);
        }
    }
    for j in 2 {
        let s = 1-2*j;
        let z = 50+s*35;
        for i in 16 {
            let x = 5+i*TILE;
            shape3(BLOCK,x,-7,z+8*s,9.85,22,16,"#202a43",METAL);
            shape3(BLOCK,x,4,z+1.6*s,9.6,1,3,"#63758a",METAL);
            shape3(BLOCK,x,4.6,z+0.6*s,8,1,0.8,if lv.gs == -s { "#41eefd" } else { "#496587" },NEON);
            if i%2 == 0 { shape3(BLOCK,x,4,z+7*s,4,1,3,"#d68633",0,0,0,0.4); }
            if (j == 0 && spike_ceil(i)) || (j == 1 && spike_floor(i)) {
                for k in 2 {
                    shape3(CONE,x-2.5+k*5,0,z-2.75*s,5,5,5.5,"#ff393b",NEON,0,PI*(1-j));
                }
            }
        }
    }
    let h = lv.hero;
    if lv.dead <= 0 {
        let a = if h.facing < 0 { PI } else { 0.0 };
        push3(h.x,0,100-TOP-h.y+4.5,a,PI*ease_in_out(lv.rotation/PI),0,0.64);
        push3(0,0,-7);
        scout3(if standing() { h.x*0.42 } else { 0.9 },"#e66016","#faffff",false);
        shape3(ROUND,-3,0,6,3,7,7,"#ffb11a",NEON);
        shape3(BLOCK,0,0,7,4.4,8.2,1.3,"#ffe75b",NEON);
        shape3(BLOCK,0,3.8,10,5.4,1,3.7,"#1677bc",NEON);
        shape3(BLOCK,0,-3.8,10,5.4,1,3.7,"#1677bc",NEON);
        shape3(BALL,2,0,15,2.1,2.1,2.1,if ready { "#50ffbc" } else { "#e55528" },NEON);
        pop3();
        pop3();
        light3(h.x,7,100-TOP-h.y+5,15);
    }
    finish3();
    rect(0,0,160,11,"#090e22");
}

export "gravity-flip" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let midair = toggle("midair");
    let gravity = number_control("gravity", 700);
    let steps, reset = advance(time, dt, LOOP);
    if reset { lv = Level {}; }
    for i in steps {
        let ctrl = tick(if playing() { Input {} } else { replay(midair) });
        step(ctrl, midair, gravity);
    }

    station(sim_time(),midair || standing());
    label("ROOM", 4, 3, WHITE, 5.0);
    label_number(lv.room + 1, 0, 24, 3, WHITE, 5.0);
    label("FLIPS", 136, 3, WHITE, 5.0, 2);
    label_number(lv.flips, 0, 156, 3, WHITE, 5.0, 2);

    for i in 12 {
        if lv.trail_x[i] > -50 && lv.dead <= 0 {
            opacity(0.5 * (1.0 - i / 12.0));
            ell(lv.trail_x[i], TOP + lv.trail_y[i], 1.75, 1.75, MINT);
            opacity(1.0);
        }
    }
    let h = lv.hero;
    if lv.dead > 0 {
        let p = 1.0 - lv.dead / 0.6;
        opacity(1.0 - p);
        ring(h.x, TOP + h.y - 4.5, 3.0 + 14.0 * p, RED);
        ring(h.x, TOP + h.y - 4.5, 1.0 + 8.0 * p, RED);
        opacity(1.0);
    } else {
        if lv.ring > 0 {
            opacity(lv.ring / 0.3);
            ring(h.x, TOP + h.y - 4.5, 4.0 + 18.0 * (1.0 - lv.ring / 0.3), WHITE);
            opacity(1.0);
        }

    }
}
