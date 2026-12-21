namespace door_sweep_lesson;
import stage;
import std;
import math;

// The pivot and the target share the floor plane. A miss leaves the target standing.
fn club(t: f64) {
    scene3(t,-0.23,0.86,1.08,"#171128","#34123f",80,54,4,300);
    shape3(BLOCK,80,54,-2,240,175,3,"#171630");
    for i in 180 {
        let x = i%15;
        let y = i/15;
        let c = if (x+y)%2 == 0 { "#433062" } else { "#2b264c" };
        shape3(BLOCK,x*14-18,y*14-21,-1,13.8,13.8,2,c,METAL);
    }
    for j in 2 {
        let x = 25+j*137;
        let neon = if j == 0 { "#fa387e" } else { "#21defa" };
        shape3(BLOCK,x,39,9,102,5,18,"#412142");
        shape3(BLOCK,x,39,18,102,5.5,1.5,"#b86445",METAL);
        for k in 3 { shape3(BLOCK,x,41.6,4+k*5,102,0.6,0.8,neon,NEON); }
        for i in 5 {
            push3(9+j*124,6+i*25,0);
            shape3(ROUND,0,0,3,14,24,6,"#b52059");
            shape3(ROUND,5*(j*2-1),0,7,5,24,10,"#6f194c");
            shape3(DRUM,15-30*j,0,3,12,12,6,"#141d3c");
            shape3(DRUM,15-30*j,0,6.1,10,10,0.6,neon,NEON);
            pop3();
        }
    }
    for i in 24 {
        let a = (i+0.5)*PI/48;
        shape3(BLOCK,76+34*cos(a),39+34*sin(a),0.14,0.6,1.45,0.25,"#ffc065",NEON,a);
    }
    hoop3(76,39,0.2,3,0.6,"#ffc045",NEON);
}

export "door-sweep" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let t = time%3;
    let angle = clamp((t-0.7)/0.42,0,1)*PI/2;
    let distance = number_control("distance",22);
    let age = t-0.91;
    let hit = age >= 0 && distance <= 34;
    let x = 76+distance*cos(PI/4);
    let y = 39+distance*sin(PI/4);
    club(t);
    push3(76,39,0,angle);
    shape3(BLOCK,17,0,10,34,2,20,"#c47338",GRAIN);
    shape3(BLOCK,17,0,11,30,2.1,14,"#602752");
    shape3(BLOCK,17,0,20,34,2.4,1,"#ffd04e",NEON);
    shape3(BALL,30,1.7,10,2.5,2.5,2.5,"#ffdb54",METAL);
    pop3();
    let walk = min(1,t/0.8);
    push3(92,4+28*walk,0,PI/2,0,0,1.35);
    scout3(walk*PI*3,"#2174a6","#5af7ff",true);
    pop3();
    let fall = if hit { clamp(age/0.32,0,1) } else { 0.0 };
    let slide = 11*fall*(2-fall);
    let turn = ease_in_out(fall)*PI/2;
    push3(x-slide*0.1,y+slide*0.95,5.5*sin(turn)+2.5*sin(fall*PI),-PI/4,0,-turn,1.3);
    scout3(fall*PI,"#cc2758","#ff7840",false);
    pop3();
    finish3();
    if hit && age < 0.32 {
        draw_frame("motion/impact.webp",floor(age*25),0,8,1,screen3(0,x,y,9)-12,screen3(1,x,y,9)-12,24,24);
    }
    if t >= 0.91 {
        round_rect(60,87,40,9,2,INK);
        label(if hit { "KNOCKDOWN" } else { "OUT OF REACH" },80,89,if hit { GOLD } else { SKY },4.7,1);
    }
}
