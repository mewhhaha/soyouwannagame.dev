namespace multi_target_camera_lesson;
import stage;
import kit;
import std;
import math;

// A camera for several players: find the box around all of them, put the camera in the middle
// of it, and zoom out until the box fits inside the screen with a margin to spare.

let LOOP = 14.0;
let WW = 480.0;          // the world
let WH = 300.0;
let SPEED = 70.0;
let ZOOM_MAX = 1.1;      // a lone player is never zoomed in more than this
let FOLLOW_ZOOM = 0.8;   // the zoom when the camera only follows player one

struct Guy { x: f64 = 240, y: f64 = 150, heading: f64 = 0, phase: f64 = 0 }
struct World {
    p: Guy[4] = [Guy {}; 4],
    cx: f64 = 240, cy: f64 = 150, zoom: f64 = 1,
}
var w = World {};

// The four wander in and out from the middle of the world, two turning one way and two the other,
// so they gather, drift to the corners and come back together once per loop.
fn target(i: i64, t: f64) -> Guy {
    let a = 2 * PI * t / LOOP;
    let s = 0.5 - 0.5 * cos(a);
    let dir = if i % 2 == 0 { 1.0 } else { -1.0 };
    let th = i * PI / 2 + 0.6 + dir * a * (1.0 + i * 0.25);
    return Guy { x: 240 + (16 + 206 * s) * cos(th), y: 150 + (12 + 124 * s) * sin(th) };
}

fn steer(g: Guy, tx: f64, ty: f64) -> Input {
    let dx = tx - g.x;
    let dy = ty - g.y;
    let len = hypot(dx, dy);
    if len < 0.01 { return Input {}; }
    let k = min(1.0, len / 10.0) / len;
    return Input { x: dx * k, y: dy * k };
}

fn bounds() -> f64[4] {
    var x0 = 1000.0;
    var y0 = 1000.0;
    var x1 = -1000.0;
    var y1 = -1000.0;
    for g in w.p {
        x0 = min(x0, g.x);
        y0 = min(y0, g.y);
        x1 = max(x1, g.x);
        y1 = max(y1, g.y);
    }
    return [x0, y0, x1, y1];
}

// Where the camera wants to be: the middle of the box, and the zoom that fits it.
fn want(frame: bool, margin: f64, limit: f64) -> f64[3] {
    if !frame { return [w.p[0].x, w.p[0].y, FOLLOW_ZOOM]; }
    let b = bounds();
    let bw = max(b[2] - b[0], 1.0);
    let bh = max(b[3] - b[1], 1.0);
    let fit = min((160 - 2 * margin) / bw, (100 - 2 * margin) / bh);
    return [(b[0] + b[2]) / 2, (b[1] + b[3]) / 2, clamp(fit, limit, ZOOM_MAX)];
}

fn step(frame: bool, margin: f64, limit: f64, smooth: f64) {
    let t = sim_time();
    let c = tick(steer(w.p[0], target(0, t).x, target(0, t).y));
    for i in 4 {
        var g .= w.p[i];
        let inp = if i == 0 { Input { x: c.x, y: c.y } } else { steer(g, target(i, t).x, target(i, t).y) };
        let speed=hypot(inp.x,inp.y);
        if speed>0.01 { g.heading=atan2(inp.y,inp.x); }
        g.phase+=speed*SPEED*STEP*0.38;
        g.x = clamp(g.x + inp.x * SPEED * STEP, 4.0, WW - 4);
        g.y = clamp(g.y + inp.y * SPEED * STEP, 4.0, WH - 4);
    }
    // Ease the camera toward its wish, and ease the zoom in log space so zooming in and out feel alike.
    let g = want(frame, margin, limit);
    let k = if smooth < 0.02 { 1.0 } else { 1 - exp(-STEP / smooth) };
    w.cx += (g[0] - w.cx) * k;
    w.cy += (g[1] - w.cy) * k;
    w.zoom = exp(log(w.zoom) + (log(g[2]) - log(w.zoom)) * k);
}

// ---- drawing ----

let CAPES = ["#2984ff","#ffac16","#ef236a","#16c7af"];

// Shrink tall scenery near a player so it never hides the subject of
// the camera test. All four players can cross the entire map.
fn clearance(x: f64, y: f64) -> f64 {
    var size=1.0;
    for g in w.p { size=min(size,clamp((hypot(g.x-x,g.y-y)-9)/15,0.0,1.0)); }
    return size;
}

// Keep the orthographic ground plane in the same units as the framing box.
// Compensate for the tilt so zoom and the on-screen count stay exact.
fn draw_world(t: f64) {
    let pitch=0.96;
    let stretch=1/sin(pitch);
    scene3(t,0,pitch,w.zoom,"#86cfda","#fdeab0",w.cx,w.cy*stretch,0,100000);
    shape3(BLOCK,240,180,-12,1100,900,20,"#1996a6",WAVES);
    shape3(ROUND,240,150*stretch,-5,488,300*stretch+8,8,"#efbe75",GRAIN);
    shape3(ROUND,240,150*stretch,-3,480,300*stretch,6,"#8fbd50",GRAIN);
    for j in 2 {
        let x=110+270*j;
        let y=(80+150*j)*stretch;
        shape3(DRUM,x,y,0,84,58,0.5,"#dbbd71");
        shape3(DRUM,x,y,0.3,76,51,0.4,"#3da9b7",WAVES);
    }
    for j in 24 {
        shape3(BLOCK,j*20+10,150*stretch,0,20.2,18+scenic_seed(j)*4,0.3,"#e2bc79",GRAIN);
        shape3(BLOCK,240,j*15.25+7,0,16+scenic_seed(j+4)*3,15.4,0.32,"#e2bc79",GRAIN);
    }
    for site in [[174,113],[199,113],[313,204],[268,59],[82,194],[392,113]] {
        let x=site[0];
        let y=site[1];
        let size=clearance(x,y);
        if size<0.02 { continue; }
        lodge3(x,y*stretch,0,1.65*size,"#c44c28");
        shape3(BLOCK,x,(y+14*size)*stretch,0.12,6*size,16*size,0.25,"#d6b170",GRAIN);
    }
    for i in 36 {
        let x=10+i*13;
        let y=(150+(i%2*2-1)*11)*stretch;
        shape3(ROCK,x,y,0.2,3+scenic_seed(i)*2,2,1.1,"#e1cc91",GRAIN,i);
        for j in 3 {
            let v=y+(i%2*2-1)*(3+j);
            shape3(BALL,x+j*1.6,v,1.1,1.6,1.6,1.5,if i%3==0 { "#ffe696" } else { "#fff4d7" });
        }
    }
    for j in 210 {
        let x=10+scenic_seed(j)*460;
        let y=10+scenic_seed(j+444)*280;
        if abs(x-240)<13 || abs(y-150)<12 { continue; }
        if hypot(x-110,y-80)<43 || hypot(x-380,y-230)<43 { continue; }
        let size=clearance(x,y);
        if j<67 && size>0.02 {
            pine3(x,y*stretch,0,size*(0.78+scenic_seed(j+16)*0.72));
        } else {
            shape3(ROCK,x,y*stretch,0,6,5,2,"#689f43",GRAIN,j);
            shape3(BALL,x,y*stretch,1,1.8,1.8,1.7,"#ffdf78");
        }
    }
    for i in 4 {
        let g=w.p[i];
        let size=0.83/sqrt(w.zoom);
        push3(g.x,g.y*stretch,0,g.heading,0,0,size);
        scout3(g.phase,CAPES[i],CAPES[i],false);
        shape3(ROUND,-3,0,6,3.2,5,5.4,"#783e27");
        shape3(BLOCK,-4.6,0,6.6,0.4,4,0.8,"#ffbe5a");
        shape3(BALL,0,0,15,3.5,3.5,3.5,"#fffae5");
        pop3();
    }
    finish3();
}

fn draw_player(i: i64, sx: f64, sy: f64) {
    let y = if sy<21 { sy+7 } else { sy-15*sqrt(w.zoom) };
    let x = clamp(sx,4,156);
    ell(x,y,4.15,4.15,"#122137");
    ring_w(x,y,3.9,CAPES[i],0.92);
    label_number(i+1,0,x,y-2.2,WHITE,4.5,1);
}

export "multi-target-camera" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let frame = toggle("frame");
    let show_box = toggle("box");
    let margin = number_control("margin", 14);
    let limit = number_control("limit", 0.3);
    let smooth = number_control("smooth", 0.35);
    let steps, reset = advance(time, dt, LOOP);
    if reset {
        w = World {};
        for i in 4 {
            w.p[i] = target(i, 0);
        }
        let g = want(frame, margin, limit);
        w.cx = g[0];
        w.cy = g[1];
        w.zoom = g[2];
    }
    for i in steps {
        step(frame, margin, limit, smooth);
    }

    draw_world(sim_time());

    // The box around everyone, and the frame it is being fitted to.
    if show_box {
        let b = bounds();
        let x0 = 80 + (b[0] - w.cx) * w.zoom;
        let y0 = 50 + (b[1] - w.cy) * w.zoom;
        dash_box(x0, y0, (b[2] - b[0]) * w.zoom, (b[3] - b[1]) * w.zoom, WHITE, 2.5);
        dash_box(margin, margin, 160 - 2 * margin, 100 - 2 * margin, "#203545", 1.5);
    }
    var seen = 0;
    for i in 4 {
        let sx = 80 + (w.p[i].x - w.cx) * w.zoom;
        let sy = 50 + (w.p[i].y - w.cy) * w.zoom;
        if sx > 0 && sx < 160 && sy > 0 && sy < 100 {
            seen += 1;
            draw_player(i, sx, sy);
        }
    }
    round_rect(2,1,50,8,1.5,"#132239e6");
    label("ON SCREEN", 4, 3, if seen < 4 { RED } else { MINT }, 4.5);
    label_number(seen, 0, 37, 3, if seen < 4 { RED } else { MINT }, 4.5);
    label("/ 4", 41, 3, if seen < 4 { RED } else { MINT }, 4.5);
}
