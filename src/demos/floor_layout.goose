namespace floor_layout_lesson;
import stage;
import std;
import math;

// A floor of rooms on a grid. Start in the middle and walk outwards: each room looks at its four
// neighbours and may add one. Rooms with a single door are dead ends, and dead ends are where the
// special rooms go.

let GW = 9;
let GH = 7;
let CW = 16.0;        // size of one grid cell on the stage
let CH = 16.0;
let ROUND = 9.0;

var placed: u8[63] = [0; 63];
var order: i64[63] = [0; 63];    // 0 is the start room, then 1, 2, 3 ...
var from_room: i64[63] = [0; 63]; // the room that added this one
var dist: i64[63] = [0; 63];     // doors between this room and the start
var role: u8[63] = [0; 63];      // 0 plain, 1 start, 2 boss, 3 treasure, 4 shop
var queue: i64[63] = [0; 63];
var count = 0;
var dead_ends = 0;

var seed = 1;
var built_round = -1;
var built_rooms = -1;
var built_skip = false;

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

fn is_room(x: i64, y: i64) -> bool {
    return x >= 0 && y >= 0 && x < GW && y < GH && placed[y * GW + x] == 1;
}

// How many of the four neighbours are rooms.
fn doors(x: i64, y: i64) -> i64 {
    var n = 0;
    if is_room(x + 1, y) { n = n + 1; }
    if is_room(x - 1, y) { n = n + 1; }
    if is_room(x, y + 1) { n = n + 1; }
    if is_room(x, y - 1) { n = n + 1; }
    return n;
}

// One attempt at growing a floor.
fn grow(target: i64, skip: bool) {
    for i in 63 { placed[i] = 0; role[i] = 0; }
    let start = (GH / 2) * GW + GW / 2;
    placed[start] = 1;
    order[start] = 0;
    from_room[start] = -1;
    count = 1;
    var head = 0;
    var tail = 1;
    queue[0] = start;
    while head < tail && count < target {
        let here = queue[head];
        head = head + 1;
        let hx = here % GW;
        let hy = here / GW;
        for d in 4 {
            let nx = hx + (if d == 0 { 1 } else if d == 1 { -1 } else { 0 });
            let ny = hy + (if d == 2 { 1 } else if d == 3 { -1 } else { 0 });
            if nx < 0 || ny < 0 || nx >= GW || ny >= GH { continue; }
            if placed[ny * GW + nx] == 1 { continue; }
            // A room that would touch two existing rooms makes a loop, so it is not allowed.
            if doors(nx, ny) > 1 { continue; }
            if count >= target { continue; }
            // Half the time, skip this neighbour. This is what makes branches and dead ends.
            if skip && rnd() < 0.5 { continue; }
            let n = ny * GW + nx;
            placed[n] = 1;
            order[n] = count;
            from_room[n] = here;
            count = count + 1;
            queue[tail] = n;
            tail = tail + 1;
        }
    }
}

fn build(round: i64, target: i64, skip: bool) {
    seed = 31 + round * 577 + target * 13;
    // Not every try reaches the room count, so start over until one does.
    var tries = 0;
    grow(target, skip);
    while count < target && tries < 60 {
        grow(target, skip);
        tries = tries + 1;
    }

    // Distance from the start, room by room, in the order they were added.
    for i in 63 { dist[i] = 0; }
    var k = 1;
    while k < count {
        for i in 63 {
            if placed[i] == 1 && order[i] == k { dist[i] = dist[from_room[i]] + 1; }
        }
        k = k + 1;
    }
    role[(GH / 2) * GW + GW / 2] = 1;

    // Dead ends: rooms with one door, apart from the start. The farthest becomes the boss room,
    // and the next two become the treasure room and the shop.
    dead_ends = 0;
    for pass in 4 {
        // pass 0 boss, 1 treasure, 2 shop, 3 nothing more
        if pass == 3 { continue; }
        var best = -1;
        var best_d = -1;
        for i in 63 {
            if placed[i] == 0 || role[i] != 0 { continue; }
            if doors(i % GW, i / GW) != 1 { continue; }
            // The boss is the farthest dead end. The others are picked from what is left.
            let score = if pass == 0 { dist[i] * 10 + (i % 7) } else { (i * 7 + round * 3) % 50 };
            if score > best_d { best_d = score; best = i; }
        }
        if best >= 0 { role[best] = (2 + pass) as u8; }
    }
    for i in 63 {
        if placed[i] == 1 && doors(i % GW, i / GW) == 1 && i != (GH / 2) * GW + GW / 2 { dead_ends = dead_ends + 1; }
    }
}

let ROLE_COL = ["#6e78b0", "#46c2a0", "#d9534f", "#ffd447", "#4fb0ff"];
let ROLE_NAME = ["", "start", "boss", "loot", "shop"];

fn chamber(i: i64, job: i64, time: f64) {
    shape3(ROCK,0,0,-4,14,13,9,"#474267",GRAIN,i);
    shape3(BLOCK,0,0,-0.65,12.6,11.4,1.6,"#686081",GRAIN);
    for j in 9 {
        shape3(BLOCK,(j%3-1)*3.94,(j/3-1)*3.42,0.18,3.84,3.32,0.48,"#aaa1a0",GRAIN);
    }
    for j in 4 {
        let x=(j%2*2-1)*5.35;
        let y=(j/2*2-1)*4.65;
        shape3(BLOCK,x,y,1.25,2,2,2.9,"#676480",GRAIN);
        shape3(BLOCK,x,y,2.8,2.35,2.35,0.61,"#c0ab9a");
        if j==0 || j==3 { shape3(GEM,x,y,3.6,1.1,1.1,2.6+0.48*sin(time*13+i),"#ff9c35",NEON); }
    }
    if job==0 {
        for j in 3 {
            shape3(BLOCK,-3+j*2.9,-3.95,1,2.8,1.6,1.7,"#777187");
        }
        if i%2==0 { shape3(HEX,-2,-1,1.4,2.4,2.4,2,"#85513a"); }
        return;
    }
    let c=ROLE_COL[job];
    shape3(BLOCK,0,0,0.49,6.8,8.5,0.18,c);
    if job==1 {
        rod3(-1,0,0,-1,0,8,0.28,GOLD);
        shape3(BLOCK,1,0,6.5,4,0.5,2.8,c,NEON,sin(time*4)*0.25);
    } else if job==2 {
        shape3(ROUND,0,0,3.2,6,4,5.4,"#fff1c8");
        for j in 2 {
            let s=j*2-1;
            shape3(BALL,s*1.35,1.96,3.3,1.8,0.9,2,INK);
            shape3(CONE,s*2.9,0,5.4,2.5,2,5,"#f52b47",0,0,0,s*0.52);
        }
    } else if job==3 {
        shape3(BLOCK,0,0,2.1,6,4.8,3.2,"#ae4721");
        shape3(ROUND,0,0,4,6.2,5,1.7,c);
        shape3(BLOCK,0,2.44,2.6,1.3,0.42,1.6,c,NEON);
    } else {
        for j in 2 { shape3(BLOCK,j*6-3,0,2.5,0.5,1,5,"#562d25"); }
        for j in 5 { shape3(BLOCK,(j-2)*1.6,0,5,1.65,5,0.85,if j%2==0 { c } else { WHITE },0,0,-0.25); }
    }
}

export "floor-layout" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let target = clamp(number_control("rooms", 14) as i64, 6, 24);
    let skip = toggle("skip");
    let special = toggle("special");
    let round = floor(time / ROUND) as i64;
    if round != built_round || target != built_rooms || skip != built_skip {
        built_round = round;
        built_rooms = target;
        built_skip = skip;
        build(round, target, skip);
    }
    let t = time - round * ROUND;
    // Fit the completed floor so the view stays still as new rooms arrive.
    var lo_x = GW;
    var hi_x = 0;
    var lo_y = GH;
    var hi_y = 0;
    for i in 63 {
        if placed[i]==0 { continue; }
        lo_x=min(lo_x,i%GW); hi_x=max(hi_x,i%GW);
        lo_y=min(lo_y,i/GW); hi_y=max(hi_y,i/GW);
    }
    let zoom=min(1.72,min(150.0/((hi_x-lo_x+1)*CW),89.0/((hi_y-lo_y+1)*CH)));
    scene3(time,0,1.08,zoom,"#191331","#54354b",(lo_x+hi_x)*CW/2,(lo_y+hi_y)*CH/2,1,650);
    shape3(BLOCK,80,40,-11,350,240,4,"#262037",GRAIN);
    for j in 94 {
        let x=scenic_seed(j)*170-20;
        let y=scenic_seed(j+144)*135-30;
        shape3(ROCK,x,y,-9,12,10,9,"#39294b",GRAIN,j);
        shape3(GEM,x,y,-3+2*sin(t+j),0.38,0.38,0.8,"#ff9b51",NEON);
    }
    let step = 3.4 / target;
    let growth_end = 0.4 + step * count;
    let newest = clamp(floor((t-0.4)/step) as i64,-1,count-1);
    var jobs: i64[63] = [0;63];
    var parent = -1;
    for i in 63 {
        if placed[i]==0 || order[i]>newest { continue; }
        let x=(i%GW)*CW;
        let y=(i/GW)*CH;
        let a=from_room[i];
        if a>=0 {
            let dx=(a%GW)*CW-x;
            let dy=(a/GW)*CH-y;
            push3(x+dx/2,y+dy/2,0,atan2(dy,dx));
            for j in 6 { shape3(BLOCK,j-2.5,0,0.15,0.92,3.8,0.6,"#d69254",GRAIN); }
            for j in 2 { shape3(BLOCK,0,j*4-2,0.45,6,0.42,0.74,"#864134"); }
            pop3();
            if order[i]==newest && t<growth_end { parent=a; }
        }
        let job:i64=role[i];
        if job==1 || (special && t>growth_end+0.4+0.35*(job-1)) { jobs[i]=job; }
        let scale_in = clamp((t-0.4-step*order[i])/0.18,0.01,1);
        push3(x,y,-4*(1-scale_in),0,0,0,scale_in);
        chamber(i,jobs[i],time);
        pop3();
    }
    finish3();
    for i in 63 {
        if placed[i]==0 || order[i]>newest { continue; }
        let x=screen3(0,(i%GW)*CW,(i/GW)*CH,1);
        let y=screen3(1,(i%GW)*CW,(i/GW)*CH,1);
        let job=jobs[i];
        if i==parent { box(x-6.7*zoom,y-5.8*zoom,13.4*zoom,11*zoom,WHITE); }
        if job>0 {
            let yy=y+2.6*zoom;
            round_rect(x-7,yy,14,4.7,1,"#110f20");
            label(ROLE_NAME[job],x,yy+0.5,ROLE_COL[job],3.2,1);
        } else if special && t>growth_end+0.1 && doors(i%GW,i/GW)==1 {
            ring_w(x,y,2.4*zoom,"#ffae43",0.9);
        }
    }
    round_rect(3,3,33,8,2,"#120e24");
    round_rect(114,3,43,8,2,"#120e24");
    label("rooms",6,5,"#ddd9fc",4);
    label_number(newest+1,0,32,5,WHITE,4,2);
    label("dead ends",117,5,"#ddd9fc",4);
    label_number(if t>growth_end+0.1 { dead_ends } else { 0 },0,154,5,SUN,4,2);
}
