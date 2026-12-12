namespace sparring;
import stage;
import math;
import std;

// The GIFs in art-source/motion are drawn at 2x. Each logical
// 208 x 160 cell has a foot anchor at (88,154).
// 0–7 guard, 8–14 wind-up, 15–18 contact, 19–25 return, 26–39 recoil.
fn fighter(left: bool, cell: i64, x: f64, feet: f64, size: f64, lift: f64 = 0.0) {
    ell(x, feet, 56*size, 7*size, "rgba(14,7,30,0.42)");
    ell(x, feet, 44*size, 3*size, "rgba(15,9,31,0.54)");
    let path = if left { "motion/rook.webp" } else { "motion/sable.webp" };
    let anchor = if left { 88.0 } else { 120.0 };
    draw_frame(path, cell%8, cell/8, 8, 5, x-anchor*size, feet-154*size-lift, 208*size, 160*size, !left);
}

fn impact(x: f64, y: f64, frame: i64, size: f64) {
    if frame < 0 || frame >= 8 { return; }
    opacity(1.0-frame/9.0);
    additive(true);
    radial_glow(x,y,size*0.52,"#ff852b","#ff3d0000");
    additive(false);
    draw_frame("motion/impact.webp",frame,0,8,1,x-size/2,y-size/2,size,size);
    opacity(1);
}

// Mirror each player's bar so damage eats into the outside edge.
fn bar(left: bool, health: f64) {
    save();
    if !left { translate(160,0); scale(-1,1); }
    quad(4,4,73,4,70,11,7,11,INK);
    quad(6,5,72,5,70,10,8,10,"#861e43");
    let start = 7+62*(1-health);
    quad(start,5,71,5,69,10,start+2,10,if left { "#14cdc1" } else { "#ff5268" });
    quad(start,5,71,5,70.5,6.3,start+0.5,6.3,if left { "#a4ffe2" } else { "#ffbd8b" });
    for i in 9 {
        let x = 14.0+i*6.2;
        line_w(x,5,x+1.6,10,"rgba(25,11,45,0.48)",0.42);
    }
    quad(7,11,36,11,33,16.3,9,16.3,"rgba(15,9,30,0.91)");
    restore();
    if left { label("ROOK",11,11.2,WHITE,4.2); }
    else { label("SABLE",149,11.2,WHITE,4.2,2); }
}
fn hud(hp1: f64, hp2: f64, frame: i64 = -1) {
    bar(true,hp1);
    bar(false,hp2);
    quad(71,3,89,3,86,13,74,13,INK);
    if frame >= 0 {
        label("F",75.3,5.1,SUN,4.6);
        label_number(frame,0,84.8,5.1,WHITE,4.6,2);
    } else {
        label("VS",80,4.4,SUN,5.7,1);
    }
}

let CONTACT = 1.0;
let FEET = 91.0;

fn exchange(t: f64) {
    let elapsed = t - CONTACT;
    let frame = floor(elapsed*30) as i64;
    let idle = (t*10) as i64 % 8;
    let strike = if frame < -7 || frame > 10 { idle } else { 15+frame };
    let recoil = if frame < 0 || frame > 13 { idle } else { frame+26 };
    let step = clamp((t-0.65)/0.35,0.0,1.0);
    let reset = ease_in_out(clamp((t-1.6)/0.72,0.0,1.0));
    let forward = (step*step)*(1-reset);
    let back = (1-pow(1-clamp(elapsed/0.43,0.0,1.0),3.0))*(1-reset);
    let hop = max(0.0,86*elapsed-216*elapsed*elapsed);

    draw_image("bg/harbour.webp");
    grad_rect(0,0,W,H,"rgba(17,9,47,0.22)","rgba(12,5,35,0.41)");
    fighter(false,recoil,104+15*back,FEET,0.49,hop);
    fighter(true,strike,39+19*forward,FEET,0.49);
    impact(99,45,frame,48);
    hud(1,1-0.28*clamp(elapsed*9,0.0,1.0)*(1-reset));
}
