namespace isometric_sort_lesson;
import stage;
import std;
import math;

// Isometric ground: a tile step along x goes 10 pixels right and 5 down, along y 10 left and 5 down.
let CX = 78.0;
let CY = 16.0;
let UNIT = 11.0;          // pixels per unit of height
let LOOP = 9.6;          // seconds for the walker to go once round the wall
let SPEED = 1.9;         // walker speed, tiles per second

fn sx(x: f64, y: f64) -> f64 { return CX + (x - y) * 10.0; }
fn sy(x: f64, y: f64, h: f64) -> f64 { return CY + (x + y) * 5.0 - h * UNIT; }

// One thing standing on the ground. (x, y) is the corner nearest the top of the screen,
// w and d are its size on the ground, h is its height.
struct Item { x: f64, y: f64, w: f64, d: f64, h: f64, kind: i64 }

// The sort key: how far the feet are down the screen. Bigger means nearer the viewer.
fn key_of(it: Item) -> f64 { return it.x + it.w / 2 + it.y + it.d / 2; }

fn face(ax: f64, ay: f64, ah: f64, bx: f64, by: f64, bh: f64, cx: f64, cy: f64, ch: f64,
        dx: f64, dy: f64, dh: f64, color: const u8[:]) {
    quad(sx(ax, ay), sy(ax, ay, ah), sx(bx, by), sy(bx, by, bh), sx(cx, cy), sy(cx, cy, ch), sx(dx, dy), sy(dx, dy, dh), color);
}

// Keep the wall in the painter's draw list. A depth buffer would hide
// the sorting mistake this lesson needs to demonstrate.
fn masonry(it: Item, z: f64, h: f64, top: const u8[:], lit: const u8[:], dark: const u8[:]) {
    let a=it.x;
    let b=it.y;
    let x=a+it.w;
    let y=b+it.d;
    face(x,b,z,x,y,z,x,y,h,x,b,h,dark);
    face(a,y,z,x,y,z,x,y,h,a,y,h,lit);
    face(a,b,h,x,b,h,x,y,h,a,y,h,top);
}

fn draw_box(it: Item) {
    let x=it.x+it.w/2;
    let y=it.y+it.d/2;
    let u=sx(x,y);
    let v=sy(x,y,it.h);
    if it.kind==1 {
        masonry(it,0,it.h,"#f2cd88","#bf8055","#724053");
        for j in 3 {
            let h=j*0.36;
            let b=it.y+it.d;
            line_w(sx(it.x,b),sy(it.x,b,h),sx(it.x+it.w,b),sy(it.x+it.w,b,h),"#573042",0.48);
            for k in floor(it.w/0.85) as i64 {
                let a=it.x+0.9*k+0.12+(j%2)*0.46;
                line_w(sx(a,b),sy(a,b,h),sx(a,b),sy(a,b,h+0.36),"#68353a",0.4);
            }
        }
        masonry(it,1.08,1.24,"#ffdf9a","#73424a","#492838");
        return;
    }
    masonry(it,0,it.h,"#fdc76c","#a6543d","#58283e");
    masonry(it,0,0.42,"#e5b472","#896458","#463343");
    masonry(it,1.68,2.77,"#fff49b","#ffb14f","#d46a36");
    for i in 3 { rect(u+i*6.4-6.8,v+4,0.95,13,"#532438"); }
    masonry(it,2.85,3,"#36526a","#2c3247","#241936");
    tri(u-10,v+1,u,v-6,u,v+5,"#247578");
    tri(u,v-6,u+10,v+1,u,v+5,"#184050");
    ell(u,v-6,1.25,1.45,"#ffd05e");
    radial_glow(u,v+10,9,"#ffb1348c","#ff6f1500");
}

fn walker(x: f64, y: f64, step: f64) {
    let px=sx(x,y);
    let py=sy(x,y,0);
    let a,b=path((step+0.04)%LOOP);
    ell(px,py,4.6,1.7,"#361c4b8c");
    actor(px,py,walk(step*0.9),1.6,"base","climber",sx(a,b)<px);
}

// The walker goes once round the wall: along the front, up the east side, back along the behind, down the west side.
fn path(t: f64) -> f64, f64 {
    let w = 7.6;             // east-west run
    let n = 1.5;             // north-south run
    var s = (t * SPEED) % (2 * (w + n));
    if s < w { return 0.1 + s, 3.95; }
    s = s - w;
    if s < n { return 7.7, 3.95 - s; }
    s = s - n;
    if s < w { return 7.7 - s, 2.45; }
    s = s - w;
    return 0.1, 2.45 + s;
}

fn floor_tiles(t: f64) {
    grad_rect(0,0,160,100,"#317e92","#17506a");
    for i in 150 {
        let x=scenic_seed(i)*160;
        let y=scenic_seed(i+320)*100;
        let u=x+sin(t*2+y)*2;
        line_w(u,y,u+1+scenic_seed(i+80)*6,y,"#68ccbe85",0.55);
    }
    let base=Item { 0,0,8,7,0,0 };
    masonry(base,-0.6,0,"#a97c56","#6f4946","#472f46");
    for i in 8 {
        for j in 7 {
            let path_tile=j>=2 && j<=4;
            let tint=if path_tile { "#e4b470" } else { "#8cac4f" };
            let tile=Item { i+0.015,j+0.015,0.97,0.97,0,0 };
            masonry(tile,0,0.03,tint,tint,tint);
            if !path_tile {
                let u=sx(i+0.5,j+0.5);
                let v=sy(i+0.5,j+0.5,0);
                for k in 5 {
                    let x=u+scenic_seed(i*3+j+k)*9-4;
                    let y=v+scenic_seed(k*7+i)*3-1.5;
                    line_w(x,y,x+0.4,y-1.3,"#476f40",0.6);
                    if k==2 { ell(x,y-1.6,0.68,0.58,"#ffe384"); }
                }
            }
        }
    }
    for i in 3 {
        let x=81+i*24;
        let y=23+i*12;
        draw_image("expedition/quay-house.svg",x-14,y-28,29,29);
        for j in 3 {
            let p=(t*0.6+j/3.0)%1;
            ell(x-2+3*p,y-26-p*9,0.9+p*1.5,0.9+p,"#fffbd692");
        }
    }
    draw_frame("motion/gull.webp",floor(t*18)%8,0,8,1,160-(t*13)%195,3+4*sin(t*2),16,16);
}

export "isometric-sort" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let sort_on = toggle("sort");
    let split = toggle("split");
    let keys = toggle("keys");

    // The things in the order they were created: a front pillar, the wall, the two gate pillars, the walker last.
    var items = [Item { 0, 0, 0, 0, 0, 0 }; 14];
    var count = 0;
    items[count] = Item { 5.7, 5.9, 0.7, 0.7, 3.0, 0 };
    count = count + 1;
    if split {
        for i in 6 {
            items[count] = Item { 1.1 + 0.9 * i, 2.95, 0.9, 0.6, 1.2, 1 };
            count = count + 1;
        }
    } else {
        items[count] = Item { 1.1, 2.95, 5.4, 0.6, 1.2, 1 };
        count = count + 1;
    }
    items[count] = Item { 0.4, 2.9, 0.7, 0.7, 3.0, 0 };
    count = count + 1;
    items[count] = Item { 6.5, 2.9, 0.7, 0.7, 3.0, 0 };
    count = count + 1;
    let wx, wy = path(time % LOOP);
    items[count] = Item { wx, wy, 0.0, 0.0, 0.0, 2 };
    count = count + 1;

    // Sort by key, farthest first, so nearer things are drawn over them. Without it: creation order.
    if sort_on {
        for i in count {
            for j in count - 1 {
                if key_of(items[j]) > key_of(items[j + 1]) {
                    let tmp = items[j];
                    items[j] = items[j + 1];
                    items[j + 1] = tmp;
                }
            }
        }
    }

    rect(0,0,160,100,"#317e92");
    save();
    translate(0,8);
    scale(1,0.89);
    floor_tiles(time);
    for i in count {
        let it = items[i];
        if it.kind == 2 { walker(it.x, it.y, time); } else { draw_box(it); }
    }

    if keys {
        for i in count {
            let it = items[i];
            let fx = it.x + it.w / 2;
            let fy = it.y + it.d / 2;
            let lx = sx(fx, fy);
            let ly = sy(fx, fy, 0.0);
            ell(lx, ly, 0.9, 0.9, "#ffd447");
            let moving=it.kind==2;
            let y=if moving { ly-27 } else { min(ly+9,84.5) };
            if !moving { line_w(lx,ly+0.9,lx,y,"#332034bb",0.48); }
            round_rect(lx-4.4,y,8.8,5.1,0.9,if moving { "#0c4250" } else { "#261c37ee" });
            label_number(key_of(it),1,lx,y+0.6,if moving { "#98ffdf" } else { "#fff2dc" },3.6,1);
        }
    }

    restore();
    rect(0,89,160,11,"#191932ed");
    if !sort_on {
        label("Creation order", 5, 91, "#ff7a7a", 5.0);
    } else if !split {
        label("Sorted, wall has one key", 5, 91, "#ffb35c", 5.0);
    } else {
        label("Sorted, wall split", 5, 91, "#8ae2cf", 5.0);
    }
    if keys { label("key = feet x + y", 155, 91, "#ffffffbb", 4.0, 2.0); }
}
