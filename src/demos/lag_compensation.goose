namespace lag_compensation_lesson;
import stage;
import std;
import math;

// You aim at what your screen shows. Your screen is one way-trip behind the server, and your
// shot takes another way-trip to get there, so by the time the server checks it the target has
// moved on. Lag compensation makes the server check against where you saw the target instead.

let RUN = 2.4;            // how fast the target swings up and down
let PERIOD = 2 * PI / RUN;  // one shot per swing, in seconds
let FIRE = PI / RUN;      // the shot leaves the gun when the target crosses the middle
let LANE = 118.0;         // x of the target's lane
let GUN_X = 22.0;
let GUN_Y = 42.0;
let HALF = 7.5;           // half the height of the target's hitbox

// The target runs up and down its lane. The server knows its true position at every instant.
fn lane_y(t: f64) -> f64 { return 42 + 30 * sin(RUN * t); }

// Use a near-parallel camera so the run, rewind and crosshair share a scale.
fn range_y(y: f64) -> f64 { 50+(y-50+5.88)/0.8 }

fn runner(t: f64, body: const u8[:], ghost: bool) {
    let a = PI-1.42*cos(RUN*t);
    let stride = 9*sin(RUN*t);
    push3(LANE,range_y(lane_y(t)),0,a,0,0,1.36);
    if ghost {
        shape3(ROUND,0,0,5.6,6,7,6,body,GHOST);
        shape3(ROUND,0,0,11,8,8,7.2,body,GHOST);
        for j in 2 {
            let s = 2*j-1;
            let x = s*2.2*sin(stride);
            rod3(0,s*1.4,5,x,s*1.6,1,1.35,body,GHOST);
            rod3(0,s*3.1,7,-x,s*3,4,1.35,body,GHOST);
        }
    } else { scout3(stride,"#8d193e",body,false); }
    pop3();
}

fn range(t: f64) {
    scene3(t,0,asin(0.8),1,"#112139","#424467",80,50,0,100000);
    shape3(BLOCK,80,50,-2,175,145,3,"#1b243a");
    for i in 88 {
        let x = i%11*15+5;
        let y = i/11*17-6;
        shape3(BLOCK,x,y,-0.5,14.8,16.75,1,"#3d4c65",METAL);
        shape3(BLOCK,x-5,y-6,0.08,1.7,0.44,0.12,"#8793ae");
    }
    for j in 2 {
        let s = j*2-1;
        shape3(BLOCK,LANE+s*12,50,0.1,0.6,130,0.1,"#ff6a44",NEON);
        for i in 12 {
            shape3(BLOCK,LANE+s*14,i*10,0.1,2.4,4,0.1,"#ffb346",0,0.4);
            shape3(BLOCK,80+s*77,i*11-6,4,7,10,8,"#202640");
            shape3(BLOCK,80+s*77,i*11-6,8.2,1.5,8,0.6,"#56ecfb",NEON);
        }
    }
    for i in 5 {
        let x = 20+i*17;
        shape3(ROUND,x,98,4,16,11,8,"#162541");
        shape3(ROUND,x,98,8,12,8,1,"#6e89a6");
        shape3(BLOCK,x,92.4,4,8,0.5,1.6,"#47cdf2",NEON);
    }
}

export "lag-compensation" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let ping = number_control("ping", 200);
    let comp = toggle("comp");
    let half_trip = ping / 2000.0;       // seconds from the server to you, or back
    let p = time % PERIOD;               // seconds into this shot
    let start = time - p;
    let sent = start + FIRE;             // when the shot leaves your gun
    let arrives = sent + half_trip;      // when the server gets it

    let seen = lane_y(time - half_trip);
    var body = PINK;
    let aim = lane_y(sent - half_trip);   // what you were aiming at when you fired
    let tested = if comp { aim } else { lane_y(arrives) };
    let hit = abs(aim - tested) < HALF;
    let since = time - arrives;
    if hit && since > 0 && since < 0.09 { body = WHITE; }
    range(time);
    runner(time,body,false);
    if ping > 0 { runner(time-half_trip,"#76deff",true); }
    let y = if p < FIRE { seen } else { aim };
    let a = atan2((y-GUN_Y)/0.8,LANE-GUN_X);
    let kick = clamp(1-abs(time-sent-0.03)*9,0,1);
    let length = 16.8-2*kick;
    let muzzle = GUN_X+length*cos(a);
    let my = GUN_Y+length*sin(a)*0.8;
    push3(GUN_X+3.78*sin(a)-2*kick*cos(a),range_y(GUN_Y)-3.78*cos(a)-2*kick*sin(a),0,a,0,0,1.4);
    scout3(0,"#27719c","#4affc8",true);
    carbine3();
    pop3();
    if kick > 0 { light3(muzzle,range_y(my),10,25*kick); }
    finish3();
    ring_w(LANE,seen,8.5,"#7aeaff",0.7,2,1);
    rect(0,86,160,14,"#101a2d");
    label("YOUR VIEW",6,90,"#7aeaff",5);
    label("SERVER",43,90,"#ff7995",5);
    label(if comp { "REWIND" } else { "LIVE" },80,90,SUN,5);

    // Before you fire, you track what you see. After, the shot flies to the server.
    if p < FIRE {
        line(muzzle, my, LANE, seen, SKY, 2, 2);
    } else {
        let flown = if half_trip > 0 { min((time - sent) / half_trip, 1.0) } else { 1.0 };
        line(muzzle, my, muzzle + (LANE - muzzle) * flown, my + (aim - my) * flown, SKY);
        if time - sent < 0.1 {
            opacity(1 - (time - sent) / 0.1);
            draw_frame("motion/impact.webp",floor((time-sent)*80),0,8,1,muzzle-8,my-8,16,16);
            opacity(1);
        }
        cross(LANE, aim, SKY, 3);
    }

    // When the shot arrives the server tests it against one hitbox: where the target is now,
    // or, with lag compensation, where it was on your screen.
    if since >= 0 {
        let fade = min(1.0, (PERIOD - p) / 0.4);
        opacity(fade);
        let colour = if comp { SUN } else { RED };
        dash_box(LANE - 9, tested - HALF, 18, 2 * HALF, colour, 2);
        if hit {
            opacity(fade * max(0.0, 1 - since / 0.5));
            ring(LANE, aim, 6 + 26 * since, SUN);
            ring(LANE, aim, 3 + 18 * since, WHITE);
        } else {
            cross(LANE, aim, RED, 4);
        }
        opacity(fade);
        label(if hit { "HIT" } else { "MISS" },155,89,if hit { MINT } else { RED },7,2);
        opacity(1);
    }
}
