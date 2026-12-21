namespace lock_on_targeting_lesson;
import stage;
import kit;
import std;
import math;

// Lock-on, seen from above. While locked, the stick no longer means north, east, south and west.
// It means "around the target" (left and right) and "closer or further" (up and down). The
// knight always faces the target, and the camera keeps both of them in the picture.

let LOOP = 24.0;
let SPEED = 46.0;
let SWING = 0.26;      // seconds a sword swing lasts
let REACH = 17.0;      // how far the sword reaches from the knight's middle
let ARC = 1.0;         // half the width of the swing, in radians

struct Hero {
    x: f64 = -40, y: f64 = 24, face: f64 = -0.5,
    cam_x: f64 = 0, cam_y: f64 = 0, zoom: f64 = 0.8,
    stride: f64 = 0,
    bars: f64 = 0,         // black bars slide in while locked, 0 to 1
    swing: f64 = -1,       // seconds into a swing, or -1
    checked: bool = false, // this swing has already been tested for a hit
    hits: i64 = 0, flash: f64 = 0, push_x: f64 = 0, push_y: f64 = 0,
}
var hero = Hero {};
var locked = true;
var framing = true;

// The enemy drifts in a slow figure of eight. It is a function of time, so scrubbing is free.
fn enemy_x(t: f64) -> f64 { return 44 * sin(0.45 * t) + hero.push_x; }
fn enemy_y(t: f64) -> f64 { return 22 * sin(0.9 * t) + hero.push_y; }

fn angle_gap(from: f64, to: f64) -> f64 { return atan2(sin(to - from), cos(to - from)); }

// The knight's sword hits if the enemy is in front of it, inside the swing's arc.
fn swing_hits(ex: f64, ey: f64) -> bool {
    let dx = ex - hero.x;
    let dy = ey - hero.y;
    return hypot(dx, dy) < REACH + 8 && abs(angle_gap(hero.face, atan2(dy, dx))) < ARC;
}

fn step(ctrl: Pad) {
    let t = sim_time();
    let ex = enemy_x(t);
    let ey = enemy_y(t);
    let dx = ex - hero.x;
    let dy = ey - hero.y;
    let dist = max(hypot(dx, dy), 0.001);
    let before_x = hero.x;
    let before_y = hero.y;
    if locked {
        // Up and down change the distance. Left and right slide round the target, staying the
        // same distance away, so the knight circles it while still facing it.
        let ahead = -ctrl.y;
        let dir_x = dx / dist;
        let dir_y = dy / dist;
        // Right-hand side of someone facing the target, on a screen where y points down.
        let side_x = -dir_y;
        let side_y = dir_x;
        let nx = hero.x + (side_x * ctrl.x + dir_x * ahead) * SPEED * STEP;
        let ny = hero.y + (side_y * ctrl.x + dir_y * ahead) * SPEED * STEP;
        let round = clamp(dist - ahead * SPEED * STEP, 13.0, 120.0);
        let ox = nx - ex;
        let oy = ny - ey;
        let on = max(hypot(ox, oy), 0.001);
        hero.x = ex + ox / on * round;
        hero.y = ey + oy / on * round;
        hero.face = atan2(ey - hero.y, ex - hero.x);
    } else {
        // Free movement: the stick is a direction on the map, and the knight faces the way it walks.
        let len = hypot(ctrl.x, ctrl.y);
        if len > 0.05 {
            let k = if len > 1 { 1 / len } else { 1.0 };
            hero.x += ctrl.x * k * SPEED * STEP;
            hero.y += ctrl.y * k * SPEED * STEP;
            let want = atan2(ctrl.y, ctrl.x);
            hero.face += clamp(angle_gap(hero.face, want), -16 * STEP, 16 * STEP);
        }
    }
    hero.x = clamp(hero.x, -104.0, 104.0);
    hero.y = clamp(hero.y, -64.0, 64.0);

    hero.stride += hypot(hero.x-before_x,hero.y-before_y)*0.47;
    if ctrl.action_pressed && hero.swing < 0 { hero.swing = 0; hero.checked = false; }
    if hero.swing >= 0 {
        hero.swing += STEP;
        if !hero.checked && hero.swing > 0.08 {
            hero.checked = true;
            if swing_hits(ex, ey) {
                hero.hits += 1;
                hero.flash = 0.22;
            }
        }
        if hero.swing > SWING { hero.swing = -1; }
    }
    hero.flash = max(0.0, hero.flash - STEP);

    // The camera: on the knight, or, while locked, in the middle of both and zoomed to fit them.
    var tx = hero.x;
    var ty = hero.y;
    var tz = 0.8;
    if locked && framing {
        tx = (hero.x + ex) / 2;
        ty = (hero.y + ey) / 2;
        tz = clamp(min(96 / max(abs(hero.x - ex), 1.0), 54 / max(abs(hero.y - ey), 1.0)), 0.5, 1.05);
    }
    let ease = 1 - exp(-5 * STEP);
    hero.cam_x += (tx - hero.cam_x) * ease;
    hero.cam_y += (ty - hero.cam_y) * ease;
    hero.zoom += (tz - hero.zoom) * ease;
    hero.bars += ((if locked { 1.0 } else { 0.0 }) - hero.bars) * (1 - exp(-8 * STEP));
}

// With nobody at the keys, play the same plan whether or not the lock is on: circle the enemy,
// step in, swing while circling, back off, circle the other way. The plan is turned into the
// stick for the current mode, so the lock changes what the same plan looks like.
fn autopilot() -> Input {
    let t = sim_time();
    let p = t % 8.0;
    var strafe = 1.0;
    var radius = 36.0;
    var swing = false;
    if p >= 3.5 && p < 5.9 { strafe = 0.55; radius = 17.0; }
    if p >= 5.9 && p < 6.6 { strafe = 0.0; radius = 36.0; }
    if p >= 6.6 { strafe = -1.0; }
    if (p > 4.5 && p < 4.54) || (p > 5.0 && p < 5.04) || (p > 5.5 && p < 5.54) { swing = true; }
    let dx = enemy_x(t) - hero.x;
    let dy = enemy_y(t) - hero.y;
    let dist = max(hypot(dx, dy), 0.001);
    let ahead = clamp((dist - radius) * 0.2, -1.0, 1.0);
    if locked { return Input { x: strafe, y: -ahead, action: swing }; }
    // The same plan as a direction on the map.
    let vx = dx / dist * ahead + -dy / dist * strafe;
    let vy = dy / dist * ahead + dx / dist * strafe;
    return Input { x: vx, y: vy, action: swing };
}

// The combat floor is also a ruler. Each gold dash lies on the actual
// circle the knight follows when strafing.
fn court(t: f64, ex: f64, ey: f64) {
    scene3(t,0,0.93,hero.zoom*1.17,"#33233f","#ed945d",hero.cam_x,hero.cam_y,6,550);
    shape3(BLOCK,0,0,-6,620,510,9,"#6a4450",GRAIN);
    for j in 12 {
        for i in 16 {
            let x = i*18-135;
            let y = j*18-99;
            let c = if (i+j)%2==0 { "#695570" } else { "#60536e" };
            shape3(BLOCK,x,y,-1.2,17.8,17.8,2.4,c,GRAIN);
            shape3(ROUND,x-8.8,y-8.8,0,2,2,0.25,"#b18562",METAL,PI/4);
        }
    }
    for i in 2 {
        hoop3(0,0,0,64+i*3,0.38,"#c7935d",METAL);
        let s=i*2-1;
        for j in 9 {
            let x=j*30-120;
            let y=s*88;
            shape3(BLOCK,x,y,4,30,10,8,"#372c47",GRAIN);
            shape3(HEX,x,y,10,13,13,22,"#54405b",GRAIN);
            shape3(HEX,x,y,21,15,15,2,"#e19040",METAL);
            shape3(GEM,x,y,27+sin(t*3+j),6,6,10,"#ff6e29",NEON);
        }
    }
    if locked {
        let r = hypot(hero.x-ex,hero.y-ey);
        for i in 40 {
            let a = i*PI/20;
            rod3(ex+r*cos(a),ey+r*sin(a),0.3,ex+r*cos(a+0.07),ey+r*sin(a+0.07),0.3,0.35,"#ffcf60",NEON);
        }
        rod3(hero.x,hero.y,0.4,ex,ey,0.4,0.28,"#ffcf60",NEON);
    }
}

fn knight() {
    push3(hero.x,hero.y,0,hero.face);
    scout3(hero.stride,"#ca2134","#b5ccde",true);
    shape3(ROUND,-0.5,0,15,7,2.4,2.8,"#e63731");
    shape3(BALL,-4,0,15+sin(hero.stride)*0.6,6,2.3,3,"#bd1839");
    shape3(BLOCK,-3.6,0,5,0.9,7.6,8,"#b9283e",0,0,0,0.3);
    push3(4,-4,6,0,0,PI/2);
    shape3(HEX,0,0,0,10,9,1.5,"#ffbe53",METAL);
    shape3(HEX,0,0,1,8,7.2,1.2,"#22538c");
    shape3(GEM,0,0,2,4,4,2,"#f8cb61");
    pop3();
    let swing = clamp(hero.swing/SWING,0,1);
    let sweep = 0.88-2.2*sin(PI*swing);
    push3(3.8,3,7,sweep,0,-0.42+0.5*sin(PI*swing));
    rod3(-1,0,0,3,0,0,0.65,"#663122");
    rod3(2,-2.7,0,2,2.7,0,0.52,"#ffce61",METAL);
    shape3(BLOCK,7,0,0,10,1.75,0.7,"#def7ff",METAL);
    shape3(GEM,12,0,0,4,1.8,0.7,"#c1edff",NEON);
    pop3();
    pop3();
}

// A floating, horned sentry turns to track the knight.
fn sentry(x: f64, y: f64, t: f64) {
    let c = if hero.flash>0.14 { "#fff8d6" } else { "#41295f" };
    push3(x,y,10+1.6*sin(t*4),atan2(hero.y-y,hero.x-x));
    shape3(ROCK,0,0,0,18,19,17,c,METAL,t*0.4);
    shape3(ROUND,6,0,1,7,15,7,"#1b142b");
    for i in 2 {
        let s=i*2-1;
        shape3(BALL,9,s*3,1,3,4,2,"#ff4821",NEON,0,s*0.42);
        rod3(0,s*6,4,-2,s*10,8,2.2,"#eb864b");
        shape3(CONE,-2,s*10,11,5,5,9,"#ffe7b5",0,0,-s*0.32,-0.45);
        shape3(ROCK,4,s*11,-3+sin(t*4+s),7,6,8,c,METAL);
        for j in 3 { shape3(CONE,7,s*11+j*1.5-1.5,-4,1.6,1.6,5,"#ffbd64",0,0,0,2.2); }
    }
    shape3(GEM,3,0,7,6,6,6,"#ff4a26",NEON);
    pop3();
    light3(x,y,14,24);
}

fn reticle(x: f64, y: f64, t: f64) {
    let sx = screen3(0,x,y,11);
    let sy = screen3(1,x,y,11);
    save();
    translate(sx,sy);
    rotate(t*0.65);
    for i in 4 {
        rotate(PI/2);
        let r = 13*hero.zoom+2;
        tri(r-1,0,r+5,-3.5,r+5,3.5,"#251531");
        tri(r,0,r+4,-2.4,r+4,2.4,"#ffde48");
    }
    restore();
    if hero.flash>0 {
        let p=1-hero.flash/0.22;
        for i in 12 {
            let a=i*2.4;
            let d=10+p*(10+i);
            line_w(sx+cos(a)*d,sy+sin(a)*d,sx+cos(a)*(d+7-7*p),sy+sin(a)*(d+7-7*p),"#ffeb89",1.3);
        }
    }
}

export "lock-on-targeting" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    locked = toggle("lock");
    framing = toggle("frame");
    let steps, reset = advance(time, dt, LOOP);
    if reset { hero = Hero {}; hero.cam_x = hero.x; hero.cam_y = hero.y; }
    for i in steps {
        step(tick(if playing() { Input {} } else { autopilot() }));
    }
    let t = sim_time();
    let ex = enemy_x(t);
    let ey = enemy_y(t);

    court(t,ex,ey);
    sentry(ex,ey,t);
    knight();
    finish3();
    if locked { reticle(ex,ey,t); }

    let bar_h = 5.0 * hero.bars;
    if bar_h > 0.2 {
        rect(0, 0, 160, bar_h, "#040406");
        rect(0, 100 - bar_h, 160, bar_h, "#040406");
        opacity(0.55 * hero.bars);
        rect(0, bar_h - 0.5, 160, 0.5, "#d8af46");
        rect(0, 100 - bar_h, 160, 0.5, "#d8af46");
        opacity(1);
    }

    // Crisp HD HUD pills positioned cleanly just below the letterbox bar.
    let hud_y = 3.0 + bar_h * 0.9;
    let mode_w = if locked { 42.0 } else { 36.0 };
    round_rect(3.5, hud_y, mode_w, 8.6, 2.0, "rgba(8,10,16,0.84)");
    box(3.7, hud_y + 0.2, mode_w - 0.4, 8.2, if locked { "rgba(255,212,71,0.65)" } else { "rgba(180,192,220,0.35)" });
    if locked {
        // Mini golden Z-target triangle emblem.
        tri(8.8, hud_y + 2.4, 11.4, hud_y + 6.2, 6.2, hud_y + 6.2, "#ffd43b");
        label("LOCKED", 14.0, hud_y + 2.3, "#ffe066", 4.1, 0);
    } else {
        label("FREE CAM", 21.5, hud_y + 2.3, "#cfd6ec", 3.9, 1);
    }

    round_rect(118.5, hud_y, 38.0, 8.6, 2.0, "rgba(8,10,16,0.84)");
    box(118.7, hud_y + 0.2, 37.6, 8.2, if hero.flash > 0 { "#ffe066" } else { "rgba(180,192,220,0.35)" });
    label("HITS", 122.5, hud_y + 2.4, "#b8c2dc", 3.9, 0);
    label_number(hero.hits, 0, 152.5, hud_y + 2.0, if hero.flash > 0 { "#ffe066" } else { "#ffffff" }, 4.6, 2);
}
