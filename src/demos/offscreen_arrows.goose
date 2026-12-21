namespace offscreen_arrows_lesson;
import stage;
import std;
import math;

let LOOP = 8.0;
let SPEED = 80.0;
// Where the five flags stand in the world, measured from where the player starts.
let FLAG_X = [110.0, 60.0, -70.0, -110.0, -10.0];
let FLAG_Y = [-20.0, 90.0, 60.0, -50.0, -110.0];
let COLOURS = ["#ffd447", "#ff769d", "#8ae2cf", "#6fa8ff", "#b58cff"];

struct World { x: f64 = 0, y: f64 = 0, found: bool[5] = [false; 5], next: i64 = 0, facing: f64 = 0, stride: f64 = 0 }
var w = World {};

// Walk to each flag in turn.
fn replay() -> Input {
    if w.next >= 5 { return Input {}; }
    let dx = FLAG_X[w.next] - w.x;
    let dy = FLAG_Y[w.next] - w.y;
    let len = max(0.001, hypot(dx, dy));
    return Input { x: dx / len, y: dy / len };
}

fn step(ctrl: Pad) {
    var sx = ctrl.x;
    var sy = ctrl.y;
    let m = hypot(sx, sy);
    if m > 1 {
        sx = sx / m;
        sy = sy / m;
    }
    w.x = w.x + sx * SPEED * STEP;
    w.y = w.y + sy * SPEED * STEP;
    if m > 0.01 { w.facing = atan2(sy,sx); w.stride += STEP*19; }
    for i in 5 {
        if !w.found[i] && hypot(FLAG_X[i] - w.x, FLAG_Y[i] - w.y) < 7 { w.found[i] = true; }
    }
    if w.next < 5 && w.found[w.next] { w.next += 1; }
}

fn tuft(ix: i64, iy: i64) -> i64 { abs(ix * 7919 + iy * 104729 + ix * iy * 13) % 100 }

// The trick, in one function. The target is somewhere off the screen. Follow the straight
// line from the centre of the screen toward it, and stop where that line meets the
// screen's edge, pulled in by a margin.
fn edge_point(dx: f64, dy: f64, margin: f64) -> f64, f64 {
    let hx = 80.0 - margin;
    let hy = 50.0 - margin;
    // How far along the line each edge is. Whichever is reached first wins.
    let tx = if abs(dx) > 0.001 { hx / abs(dx) } else { 1000.0 };
    let ty = if abs(dy) > 0.001 { hy / abs(dy) } else { 1000.0 };
    let t = min(tx, ty);
    return 80.0 + dx * t, 50.0 + dy * t;
}

fn arrow(x: f64, y: f64, dx: f64, dy: f64, c: const u8[:]) {
    let len = hypot(dx, dy);
    let ux = dx / len;
    let uy = dy / len;
    let nx = -uy;
    let ny = ux;
    // Dark outline first, so the arrow reads on any ground.
    quad(x + ux * 6.0, y + uy * 6.0, x - ux * 3.5 + nx * 5.0, y - uy * 3.5 + ny * 5.0,
         x - ux * 1.0, y - uy * 1.0, x - ux * 3.5 - nx * 5.0, y - uy * 3.5 - ny * 5.0, INK);
    quad(x + ux * 4.5, y + uy * 4.5, x - ux * 2.5 + nx * 3.4, y - uy * 2.5 + ny * 3.4,
         x - ux * 0.5, y - uy * 0.5, x - ux * 2.5 - nx * 3.4, y - uy * 2.5 - ny * 3.4, c);
}

// Use the same coordinates for the map and its compass, including the edge test.
fn valley(t: f64, margin: f64) {
    let pitch = 0.94;
    let stretch = 1/sin(pitch);
    scene3(t,0,pitch,1,"#164845","#3f8869",w.x,w.y*stretch,0,100000);
    shape3(BLOCK,w.x,w.y*stretch,-4,320,250,6,"#207c99",WAVES);
    let col = floor(w.x/60) as i64;
    let row = floor(w.y/60) as i64;
    for i in 25 {
        let u = (col+i%5-2)*60;
        let v = (row+i/5-2)*60;
        let y = v*stretch;
        if abs(u-w.x) > 115 || abs(v-w.y) > 98 { continue; }
        let h = tuft(u/60,v/60);
        let moss = if h < 45 { "#619547" } else { "#4e8d49" };
        shape3(ROUND,u,y,-4,55,55*stretch,7,"#b58555",GRAIN);
        shape3(ROUND,u,y,-2.1,54,54*stretch,4.2,moss,GRAIN);
        for j in 2 {
            push3(u,y,0.12,j*PI/2);
            let d = if j == 0 { 30.0 } else { 30*stretch };
            shape3(ROUND,0,0,0,2*d-8,6,0.16,"#caaa6d",GRAIN);
            for k in 6 { shape3(BLOCK,d-5+k*2,0,0.2,1.8,9,0.6,"#9f6542",GRAIN); }
            pop3();
        }
        for j in 4 {
            let a = u+(j%2*2-1)*(14+h%6);
            let b = y+(j/2*2-1)*18;
            // Lower nearby scenery below the ground to keep the walker visible.
            let z = -24*clamp((17-hypot(a-w.x,b-w.y*stretch))/8,0,1);
            if z < -23 { continue; }
            if (h+j)%5 == 0 {
                lodge3(a,b,z,0.75,"#e25333");
            } else {
                pine3(a,b,z,1.04+0.38*sin(h+1.0*j));
                pine3(a+7,b+5,z,0.56);
                shape3(ROCK,a-4,b+5,z+1.2,6,5,4,"#9ca692");
            }
        }
    }
    for i in 5 {
        let x = FLAG_X[i];
        let y = FLAG_Y[i]*stretch;
        if w.found[i] || abs(x-w.x) >= 80-margin || abs(FLAG_Y[i]-w.y) >= 50-margin { continue; }
        hoop3(x,y,0.8,6,0.65,COLOURS[i],NEON);
        rod3(x,y,0,x,y,19,0.62,"#fff8cd");
        shape3(BALL,x,y,19,2,2,2,"#ffdf69",METAL);
        for j in 9 {
            shape3(BLOCK,x+0.8+j,y+sin(j*0.68-t*7),14.6+0.4*sin(j-t*6),1.2,0.9,6-j*0.28,COLOURS[i],NEON);
        }
    }
    push3(w.x,w.y*stretch,0.6,w.facing);
    scout3(w.stride,"#275aff","#71ceff",false);
    pop3();
    finish3();
}

export "offscreen-arrows" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let arrows = toggle("arrows");
    let margin = number_control("margin", 9);
    let steps, reset = advance(time, dt, LOOP);
    if reset { w = World {}; }
    for i in steps {
        step(tick(if playing() { Input {} } else { replay() }));
    }

    valley(sim_time(),margin);
    // The flags. One in view is drawn where it stands. One out of view gets an arrow.
    var shown = 0;
    for i in 5 {
        if w.found[i] { shown += 1; }
        if !w.found[i] {
            let dx = FLAG_X[i] - w.x;
            let dy = FLAG_Y[i] - w.y;
            let on_screen = abs(dx) < 80.0 - margin && abs(dy) < 50.0 - margin;
            if !on_screen && arrows {
                let ex, ey = edge_point(dx, dy, margin);
                line_w(80,50,ex,ey,INK,1.25,1.5,3);
                line_w(80,50,ex,ey,COLOURS[i],0.74,1.5,3);
                arrow(ex, ey, dx, dy, COLOURS[i]);
                // The distance, set a little inward so it stays on the screen.
                let len = hypot(dx, dy);
                let lx = ex - dx / len * 14;
                let ly = ey - dy / len * 9 - 2;
                ell(lx,ly+2,5.4,3.8,INK);
                label_number(len / 8.0, 0, lx, ly, WHITE, 4.5, 1.0);
            }
        }
    }

    rect(1,1,39,7,INK);
    label("FLAGS", 3, 2.5, "#c8d0e8", 3.8);
    label_number(shown, 0, 22, 2.5, GOLD, 3.8);
    label("/ 5", 26, 2.5, "#c8d0e8", 3.8);
}
