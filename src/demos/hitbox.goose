namespace hitbox_lesson;
import stage;
import sparring;
import std;
import math;

let LOOP = 84;
let FEET = 81.0;
let SCALE = 0.40;
let ARM_Y = FEET - 94*SCALE;

struct Move { start: i64, startup: i64, active: i64, recovery: i64 }
struct Fighter { x: f64, dir: f64, move: Move }
struct Box { x: f64, y: f64, w: f64, h: f64 }
let A = Fighter { 43.5, 1, Move { 10, 7, 4, 18 } };
let B = Fighter { 116.5, -1, Move { 22, 5, 3, 9 } };

// 0 ready, 1 startup, 2 active, 3 recovery.
fn phase(m: Move, f: i64) -> i64 {
    let t = f - m.start;
    if t < 0 { return 0; }
    if t < m.startup { return 1; }
    if t < m.startup + m.active { return 2; }
    if t < m.startup + m.active + m.recovery { return 3; }
    return 0;
}

// A's glove lingers after the attack stops being active. B can still hit it.
fn pose(m: Move, f: i64) -> i64 {
    let t = f - m.start;
    let back = t - m.startup - m.active;
    if phase(m,f) == 1 { return 8 + t*7/m.startup; }
    if phase(m,f) == 2 { return 15 + t - m.startup; }
    if phase(m,f) == 3 {
        if back < m.recovery/2 { return 18; }
        return 19 + (back-m.recovery/2)*7/(m.recovery-m.recovery/2);
    }
    return (f/3)%8;
}

// Foot-relative glove centres in the logical 208 × 160 cells of fighters.mjs.
// During the wind-up the arm folds back into the body box.
let REACH_X = [33,34,34,33,32,31,31,32, 30,27,0,0,0,45,62,
               84,85,85,84, 78,59,49,42,34,33,32];
fn glove(p: Fighter, cell: i64) -> f64 {
    return p.x + p.dir * SCALE * REACH_X[cell];
}
fn body(p: Fighter, cell: i64) -> Box {
    let lean = if cell >= 14 && cell <= 20 { 5.0 } else if cell >= 26 && cell < 34 { -6.0 } else { 0.0 };
    return Box { p.x + lean*p.dir - 10, FEET-54, 20, 54 };
}
fn exposed(cell: i64) -> bool {
    return cell < 10 || (cell > 12 && cell < 26);
}
fn arm(p: Fighter, cell: i64) -> Box {
    let x = glove(p,cell) + p.dir*4;
    let shoulder = p.x + 7*p.dir;
    let guard_y = if p.dir>0 { ARM_Y-5.0 } else { ARM_Y-3.0 };
    let y = if cell >= 13 && cell <= 22 { ARM_Y } else { guard_y };
    return Box { min(shoulder,x), y-4, abs(x-shoulder), 8 };
}
fn fist(p: Fighter, cell: i64) -> Box {
    return Box { glove(p,cell)-4.5, ARM_Y-4.5, 9, 9 };
}
fn overlap(a: Box, b: Box) -> bool {
    return a.x < b.x+b.w && b.x < a.x+a.w && a.y < b.y+b.h && b.y < a.y+a.h;
}

// Test the same boxes we draw. Only an active red box can score a hit.
fn first_hit(attacker: Fighter, defender: Fighter) -> i64 {
    for f in LOOP {
        if phase(attacker.move,f) != 2 { continue; }
        let red = fist(attacker,pose(attacker.move,f));
        let target = pose(defender.move,f);
        if overlap(red,body(defender,target)) || (exposed(target) && overlap(red,arm(defender,target))) { return f; }
    }
    return -1;
}

fn outline(b: Box, active: bool) {
    rect(b.x,b.y,b.w,b.h,if active { "rgba(255,24,47,0.42)" } else { "rgba(32,255,162,0.10)" });
    box(b.x,b.y,b.w,b.h,if active { "#ff3647" } else { "#57ffb6" });
}

fn draw_player(p: Fighter, f: i64, struck: i64, show: bool) {
    let age = f-struck;
    let hurt = struck >= 0 && age > 0;
    var me = p;
    var cell = pose(p.move,f);
    if hurt {
        let back = clamp(age/8.0,0.0,1.0)*clamp((LOOP-f)/22.0,0.0,1.0);
        me.x -= 9*back*p.dir;
        cell = if age <= 14 { 25+age } else { (f/3)%8 };
    }
    sparring::fighter(p.dir>0,cell,me.x,FEET,SCALE);
    if show {
        outline(body(me,cell),false);
        if exposed(cell) { outline(arm(me,cell),false); }
        if !hurt && phase(p.move,f)==2 { outline(fist(me,cell),true); }
    }
}

fn meter(m: Move, y: f64) {
    for i in 44 {
        let colour = match phase(m, i + 4) { 1 => SUN, 2 => RED, 3 => SKY, _ => "#343048" };
        rect(26+i*2.9,y,2.4,3.8,colour);
    }
}

export "hitbox" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let f = (floor(time*30) as i64)%LOOP;
    let hit = first_hit(B,A);
    let show = toggle("boxes");
    draw_image("bg/courtyard.webp");
    grad_rect(0,0,W,H,"rgba(34,9,38,0.12)","rgba(14,9,35,0.46)");
    draw_player(A,f,hit,show);
    draw_player(B,f,first_hit(A,B),show);
    if hit >= 0 && f > hit {
        // Leave the overlap visible on the exact contact frame.
        let x = (glove(A,pose(A.move,hit))+glove(B,pose(B.move,hit)))/2;
        sparring::impact(x,ARM_Y,f-hit-1,if show { 14.0 } else { 30.0 });
    }
    sparring::hud(if hit>=0 && f>=hit { 0.8+0.2*clamp((f-62)/22.0,0.0,1.0) } else { 1.0 },1,f);
    rect(3,85,154,13,"rgba(13,9,30,0.93)");
    label("ROOK",6,86.5,"#5bf7d1",3.9);
    label("SABLE",6,92.4,"#ff7b82",3.9);
    if hit>=0 { rect(25+(hit-4)*2.9,85.6,4.4,11.8,GOLD); }
    meter(A.move,86.8);
    meter(B.move,92.6);
    if f >= 4 && f < 48 { box(25.3+(f-4)*2.9,85.5,3.8,12,WHITE); }
}
