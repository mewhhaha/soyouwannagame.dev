namespace vision_cone_lesson;
import stage;
import std;
import math;


var body = CourierTurn {};

const eye_x = 55.0;
const eye_y = 52.0;
const reach = 68.0;
struct Cabinet { x: f64, y: f64, w: f64, h: f64 }
let cabinets = [Cabinet { x: 23, y: 20, w: 20, h: 12 },
                Cabinet { x: 79, y: 46, w: 11, h: 12 },
                Cabinet { x: 71, y: 78, w: 16, h: 12 }];

// Both passes use the same overhead projection. The second contains the patrol
// and is clipped by the beam and by the near edges of the cabinets.
fn room(time: f64, aim: f64, lit: bool) {
    scene3(time,0,PI/2,1,"#171528","#272033",80,50,0,100000);
    shape3(BLOCK,80,50,-2,165,110,3,"#2a1921");
    for i in 153 {
        let x = i%9*22-10+(i/9)%2*11;
        let y = i/9*6+3;
        let c = if scenic_seed(i) < 0.6 { "#805245" } else { "#744739" };
        shape3(BLOCK,x,y,-0.5,21.85,5.83,1,c,GRAIN);
    }
    for j in 2 {
        shape3(BLOCK,80,4+j*92,6,160,8,12,"#3e2d36",GRAIN);
        shape3(BLOCK,80,8+j*84,4,160,1,8,"#a4774d");
        for i in 6 {
            let x = 14+i*27;
            shape3(BLOCK,x,4+j*92,12,17,5,0.4,"#1b2437");
            shape3(BLOCK,x,4+j*92,12.4,14,1.7,0.6,"#7ab7ea",NEON);
        }
        shape3(BLOCK,4+j*152,50,6,8,100,12,"#382939");
        for i in 3 {
            let x = 16+j*128;
            let y = 17+i*33;
            shape3(DRUM,x,y,3,8,8,6,"#c57b43");
            for k in 6 {
                let b = k*PI/3;
                shape3(ROCK,x+3*cos(b),y+3*sin(b),7,8,4,4,"#42905a",GRAIN,b,0,0.4);
            }
        }
    }
    for j in 3 {
        shape3(BLOCK,68,52,0.12+j*0.12,117-j*3,26-j*3,0.18,if j == 1 { "#eab566" } else { "#9a3340" },GRAIN);
    }
    for c in cabinets {
        let x = c.x+c.w/2;
        let y = c.y+c.h/2;
        shape3(BLOCK,x,y,5,c.w,c.h,10,"#492339",GRAIN);
        shape3(BLOCK,x,y,10,c.w-1,c.h-1,1,"#db8445",GRAIN);
        shape3(BLOCK,x,y,11,c.w-3,c.h-3,1,"#8a4938",GRAIN);
        for j in 2 {
            shape3(BLOCK,c.x+2+j*(c.w-4),y,11.4,1.4,c.h,1,"#322837",METAL);
        }
        shape3(BLOCK,x,y+4.8,11.8,3,2,1,"#ffc45c",METAL);
    }
    push3(eye_x,eye_y,0,aim,0,0,1.17);
    scout3(0,"#293e7b","#55afff",true);
    rod3(4,2,6,9,0,7,1.4,"#24324c");
    shape3(BALL,9,0,7,3,3,3,"#fffdae",NEON);
    shape3(BLOCK,3.8,0,13,1.6,7,1,"#a4faff",NEON);
    shape3(ROUND,-4,0,9,2.4,6,4,"#243959");
    pop3();
    if lit {
        let a = time*0.85;
        push3(102+6*cos(a),52+23*sin(a),0,atan2(23*cos(a),-6*sin(a)),0,0,1.2);
        scout3(time*6,"#842744","#ff5824",false);
        shape3(ROUND,-4,0,9,3,6,5,"#502735");
        shape3(BLOCK,3.8,0,13,1.6,7,1,"#391c38");
        shape3(BLOCK,4,0,13.7,1,4,0.8,"#ffeb69",NEON);
        pop3();
    }
    finish3();
}

// Extend a near edge away from the eye until its far edge lies beyond the cone.
fn block_edge(ax: f64, ay: f64, bx: f64, by: f64, distance: f64) {
    let scale = 1 + reach / distance;
    clip_out_quad(ax, ay, bx, by,
        eye_x + (bx - eye_x) * scale, eye_y + (by - eye_y) * scale,
        eye_x + (ax - eye_x) * scale, eye_y + (ay - eye_y) * scale);
}

fn block_cabinet(c: Cabinet) {
    let right = c.x + c.w;
    let bottom = c.y + c.h;
    if eye_x < c.x { block_edge(c.x, c.y, c.x, bottom, c.x - eye_x); }
    if eye_x > right { block_edge(right, c.y, right, bottom, eye_x - right); }
    if eye_y < c.y { block_edge(c.x, c.y, right, c.y, c.y - eye_y); }
    if eye_y > bottom { block_edge(c.x, bottom, right, bottom, eye_y - bottom); }
}

export "vision-cone" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let target = if hover { atan2(py - eye_y, px - eye_x) } else { 0.18 * sin(time * 0.9) };
    let aim = steer_courier(body, time, eye_x, eye_y, 0, 0, target);
    room(time,aim,false);
    rect(0,0,W,H,"rgba(4,11,34,0.45)");
    radial_glow(eye_x,eye_y,13,"rgba(91,172,255,0.14)","rgba(0,0,0,0)");
    save();
    clip_sector(eye_x,eye_y,aim,number_control("width",66)*PI/180,reach);
    if toggle("occlusion") {
        for c in cabinets { block_cabinet(c); }
    }
    room(time,aim,true);
    radial_glow(eye_x,eye_y,reach,"rgba(255,235,143,0.50)","rgba(255,240,179,0.16)");
    ring_w(eye_x,eye_y,reach-0.7,"#ffdc82",1.3);
    restore();
    ring_w(eye_x,eye_y,6.7,"#77caff",0.6);
}
