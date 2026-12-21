namespace radial_menu_lesson;
import stage;
import kit;
import std;
import math;

let LOOP = 12.0;
let CX = 80.0;
let CY = 50.0;
let HOLE = 14.0;     // radius of the empty middle of the wheel
let RIM = 36.0;      // outer radius of the wheel
let NAMES = ["BLADE", "BOW", "BOMB", "SLING", "WAND", "SHIELD", "TORCH", "NET"];

struct World {
    open: bool = false, sel: i64 = 0, equipped: i64 = 0,
    wt: f64 = 0, scale: f64 = 1, sx: f64 = 0, sy: f64 = 0, repeat: f64 = 0,
}
var w = World {};

// A stick that sweeps round while the wheel is open, so every sector gets visited.
// While nobody plays, the replay is a pure function of the clock.
fn replay() -> Input {
    let t = sim_time();
    if t >= 1.0 && t < 4.4 {
        var a = 0.0;
        if t > 1.6 { a = min(t - 1.6, 1.8) / 1.8 * 4.2; }
        let m = if t < 1.4 { 0.0 } else { 0.9 };
        return Input { x: sin(a) * m, y: -cos(a) * m, action: true };
    }
    if t >= 7.0 && t < 10.2 {
        var a = 5.4;
        if t > 7.6 { a = 5.4 - min(t - 7.6, 1.6) / 1.6 * 2.6; }
        let m = if t < 7.4 { 0.0 } else { 0.9 };
        return Input { x: sin(a) * m, y: -cos(a) * m, action: true };
    }
    return Input {};
}

// The trick: the angle of the stick picks the sector. Zero degrees is straight up,
// and the sectors run clockwise. Inside the dead zone nothing is picked.
fn sector(x: f64, y: f64, n: i64) -> i64 {
    let a = atan2(x, -y);
    let k = floor(a / (6.2831853 / n) + 0.5) as i64;
    return ((k % n) + n) % n;
}

fn step(ctrl: Pad, wheel: bool, dead: f64, slow: bool) {
    w.sx = ctrl.x;
    w.sy = ctrl.y;
    let m = hypot(ctrl.x, ctrl.y);
    if ctrl.action && !w.open {
        w.open = true;
        w.sel = w.equipped;
        w.repeat = 0;
    }
    if w.open && !ctrl.action {
        w.open = false;
        w.equipped = w.sel;
    }
    if w.open {
        if wheel {
            if m > dead { w.sel = sector(ctrl.x, ctrl.y, 8); }
        } else {
            // A list moves one row at a time, and repeats while the stick is held.
            w.repeat = max(0.0, w.repeat - STEP);
            if abs(ctrl.y) > 0.5 && w.repeat <= 0 {
                w.sel = clamp(w.sel + (if ctrl.y > 0 { 1 } else { -1 }), 0, 7);
                w.repeat = 0.28;
            }
        }
    }
    // While the wheel is open the world slows down.
    let goal = if w.open && slow { 0.12 } else { 1.0 };
    w.scale = approach(w.scale, goal, 6.0 * STEP);
    w.wt += STEP * w.scale;
}

fn icon(i: i64, x: f64, y: f64) {
    draw_frame("sprites/armory.svg",i,0,8,1,x-6.7,y-6.7,13.4,13.4);
}

// The encounter and its effects share the slowed world clock. The selection
// pointer stays on the input clock so it responds at full speed.
fn encounter(t: f64) {
    scene3(t,0.12,0.82,1,"#491f38","#eb7e34",80,50,5,320);
    shape3(BLOCK,80,50,-4,230,200,7,"#883621",GRAIN);
    for i in 168 {
        let x = i%14*16-27;
        let y = i/14*16-37;
        shape3(BLOCK,x,y,-0.6,15.7,15.7,1.2,if scenic_seed(i) < 0.6 { "#c88e54" } else { "#b87d48" },GRAIN);
    }
    shape3(DRUM,80,50,0.2,90,90,0.4,"#96462f",GRAIN);
    hoop3(80,50,0.64,42,0.65,"#fdb943");
    for i in 16 {
        let a = i*PI/8;
        shape3(BLOCK,80+37*cos(a),50+37*sin(a),0.6,4,4,0.4,"#f6b954",0,a+PI/4);
    }
    for i in 12 {
        let x = 9+142*(i%2);
        let y = -16+i/2*27;
        shape3(HEX,x,y,3,16,16,6,"#67353a");
        shape3(HEX,x,y,11,11,11,14,"#d69d63",GRAIN);
        shape3(HEX,x,y,18,14,14,3,"#64403a");
        shape3(HEX,x,y,19,12,12,2,"#f7b347",METAL);
    }
    for i in 5 {
        let a = t*(1.1+i*0.15)+i*1.3;
        let r = 51+9*sin(t*3+i);
        let x = 80+cos(a)*r;
        let y = 50+sin(a)*r;
        push3(x,y,0.7,a+PI);
        scout3(t*14+i,"#542746","#cd3342",true);
        shape3(BALL,6,0,7,5,5,5,"#fa271d",NEON);
        for j in 2 { shape3(CONE,0,j*6-3,15,3,3,6,"#ffdf89"); }
        pop3();
        let d = r*(1-(t*0.82+i*0.2)%1);
        for j in 6 {
            let f = d+j*w.scale*1.75;
            let size = 3.8-j*0.6;
            shape3(BALL,80+cos(a)*f,50+sin(a)*f,7,size,size,size,if j == 0 { "#ffdd72" } else { "#ec3021" },NEON);
        }
    }
    push3(80,50,0.5,t*1.1,0,0,1.5);
    scout3(sin(t*4),"#285cae","#44d2ff",true);
    pop3();
    finish3();
    if w.open { rect(0,0,W,H,"rgba(11,7,28,0.51)"); }
    else {
        let x = 80+10*cos(t*1.1);
        let y = 50+10*sin(t*1.1);
        icon(w.equipped,screen3(0,x,y,10),screen3(1,x,y,10));
    }
    round_rect(1,1,39,24,2,"rgba(14,16,34,0.92)");
    round_rect(120,1,39,10,2,"rgba(14,16,34,0.92)");

}

fn at(deg: f64, r: f64, cx: f64, cy: f64) -> f64, f64 {
    let a = deg * 3.14159265 / 180.0;
    return cx + r * sin(a), cy - r * cos(a);
}

// One wedge of the ring, cut into a few slices so the edges follow the circle.
fn wedge(i: i64, c: const u8[:]) {
    let from = i * 45.0 - 22.5 + 1.0;
    for s in 4 {
        let a0 = from + s * 10.25;
        let a1 = a0 + 10.25;
        let x0, y0 = at(a0, HOLE + 2, CX, CY);
        let x1, y1 = at(a1, HOLE + 2, CX, CY);
        let x2, y2 = at(a1, RIM, CX, CY);
        let x3, y3 = at(a0, RIM, CX, CY);
        quad(x0, y0, x1, y1, x2, y2, x3, y3, c);
    }
}

export "radial-menu" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let wheel = toggle("wheel");
    let slow = toggle("slow");
    let dead = number_control("dead", 0.3);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(if playing() { Input {} } else { replay() }), wheel, dead, slow);
    }

    encounter(w.wt);
    label("EQUIPPED", 4, 4, "#9aa0c8", 4.0);
    icon(w.equipped, 8, 17);
    label(NAMES[w.equipped], 16, 14, WHITE, 5.0);
    label(if w.open && slow { "TIME SLOWED" } else { "TIME NORMAL" }, 156, 4, if w.open && slow { GOLD } else { "#9aa0c8" }, 4.0, 2.0);

    if !w.open {
        round_rect(63,88,34,10,2,INK);
        label("HOLD X", 80, 90, WHITE, 4.5, 1.0);
        return;
    }

    if wheel {
        ring_w(CX,CY,RIM+0.65,GOLD,0.7);
        round_rect(132,74,27,18,2,INK);
        for i in 8 {
            let c = if i == w.sel { "#4f7fe0" } else { "rgba(14,16,34,0.88)" };
            wedge(i, c);
            let ix, iy = at(i * 45.0, (HOLE + RIM) / 2 + 1, CX, CY);
            icon(i,ix,iy);
        }
        // The stick: its dot inside the hole, and the dead zone it must leave first.
        ell(CX, CY, HOLE - 1, HOLE - 1, "rgba(14,16,34,0.88)");
        ring(CX, CY, (HOLE - 1) * dead, "#6d7299", 2, 2);
        let m = hypot(w.sx, w.sy);
        let out = m > dead;
        if m > 0.01 { line(CX, CY, CX + w.sx / max(m, 1.0) * (HOLE - 3), CY + w.sy / max(m, 1.0) * (HOLE - 3), if out { GOLD } else { "#6d7299" }); }
        ell(CX + w.sx / max(m, 1.0) * m * (HOLE - 3), CY + w.sy / max(m, 1.0) * m * (HOLE - 3), 1.8, 1.8, if out { GOLD } else { "#6d7299" });
        round_rect(63,88,34,10,2,INK);
        label(NAMES[w.sel], CX, CY + RIM + 4, WHITE, 5.0, 1.0);
        var deg = atan2(w.sx, -w.sy) * 180.0 / 3.14159265;
        if deg < 0 { deg += 360.0; }
        label("ANGLE", 156, 76, "#9aa0c8", 4.0, 2.0);
        label_number(if out { deg } else { 0.0 }, 0, 156, 82, if out { GOLD } else { "#6d7299" }, 7.0, 2.0);
    } else {
        // The plain list for comparison.
        box(48, 11, 64, 80, "#2a2f48");
        rect(49, 12, 62, 78, "rgba(14,16,34,0.9)");
        for i in 8 {
            let y = 14.0 + i * 9.5;
            if i == w.sel { rect(50, y, 60, 9, "#4f7fe0"); }
            save();
            translate(58, y + 4.5);
            scale(0.6, 0.6);
            icon(i,0,0);
            restore();
            label(NAMES[i], 68, y + 2, if i == w.sel { WHITE } else { "#9aa0c8" }, 4.5);
        }
    }
}
