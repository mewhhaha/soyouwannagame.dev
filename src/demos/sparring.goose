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

// Both sword lessons use this pose, with planted feet at y=0. The blade
// supplies the hand position so the grip can't separate from the weapon.
fn duelist(hx: f64, hy: f64, lean: f64, wave: f64) {
    let hip = 3.8*lean;
    let low = 2.8*lean*lean;
    let sx = 6*lean;
    let sy = -27+low;
    ell(0,0,20,2.1,"#100e2266");
    for i in 2 {
        let side = i*2-1;
        let foot = side*13.0;
        let knee = foot*0.68+3+lean*3;
        let y = -9+low*0.55;
        line_w(knee,y,foot,-1.7,"#0e1226",4.4);
        line_w(knee,y,foot,-3.3,"#dfbe91",3);
        line_w(knee,y,knee*0.4+foot*0.6,-4.7,"#834033",2.5);
        line_w(foot-1,-1.1,foot+3,-1.1,"#171629",2.5);
        quad(hip-4,-17+low,hip+5,-17+low,knee+4.4,y+1,knee-4.1,y+1,"#131830");
        tri(hip+1,-16+low,knee+3.6,y,knee-2,y,"#363955");
    }

    // Two tails bend behind the collar as the weight comes forward.
    let x = sx-16-lean*3;
    let y = sy+wave;
    quad(sx,sy-2,x,y-1,x-3,y+3,sx,sy+2,"#b41f3a");
    tri(x+4,y-1,x-12,y-3-wave,x-3,y+3,"#ff4337");
    tri(sx,sy,x-4,y+8,x,y+3,"#ef282c");

    save();
    translate(hip,-15+low);
    rotate(lean*0.19);
    draw_image("expedition/haori.svg",-12,-14,22,24);
    restore();
    save();
    translate(sx+1,sy-1);
    rotate(0.12*lean+wave*0.018);
    draw_image("expedition/reed-hat.svg",-11,-16,24,18);
    restore();

    let ex = (sx+hx)*0.5-2;
    let ey = (sy+hy)*0.5+5;
    line_w(ex,ey,hx,hy,"#10152c",5.5);
    line_w(ex,ey,hx,hy,"#bb6034",3.9);
    line_w(ex,ey,hx,hy,"#ffd886",1);
    save();
    translate(sx-3,sy+2);
    rotate(atan2(ey-sy-2,ex-sx+3));
    let cuff = hypot(ey-sy-2,ex-sx+3);
    quad(-4,-2,cuff+1,-4,cuff+2,5,-3,6,"#10152c");
    quad(-3,-1,cuff,-3,cuff+1,4,-2,5,"#25727e");
    tri(-3,-1,cuff,-3,1,1,"#63cabc");
    tri(-2,5,cuff,-1,cuff,4,"#183650");
    line_w(cuff-1,-3,cuff,4,"#ffbf61",0.9);
    ring_w(1,1.1,1.65,"#ffeab1",0.6);
    restore();
    ell(hx,hy,2.9,2.9,"#14142b");
    ell(hx,hy-0.6,2.25,1.8,"#ba3541");
}
