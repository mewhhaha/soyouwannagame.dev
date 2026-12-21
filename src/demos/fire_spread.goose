namespace fire_spread_lesson;
import stage;
import std;
import math;
// Fire moves through a grid of fuel. The rendered field follows that same grid.
let W = 160;
let H = 100;
let N = 16000;
let STEP = 1.0 / 30.0;
let LOOP = 34.0;

let GRASS = 0;
let TALL = 1;
let BARE = 2;
let WATER = 3;
let TREE = 4;
let ROOF = 5;

let UNBURNT = 0;
let BURNING = 1;
let ASH = 2;

var kind: u8[16000] = [0; 16000];
var fuel: u8[16000] = [0; 16000];
var state: u8[16000] = [0; 16000];
var age: u8[16000] = [0; 16000];   // steps since the cell burned out, so embers can fade
var heat: f64[16000] = [0.0; 16000];
let TREES = [[34, 70], [48, 40], [66, 30], [96, 20], [104, 60], [92, 84], [142, 34], [150, 52], [20, 88], [58, 58], [120, 12]];
var seed = 1;
var ticks = 0;
var last_time = -1.0;
var built_break = false;
fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

// A fixed random number for a cell, so the simulation is reproducible.
fn hash(x: i64, y: i64) -> f64 {
    let h = (x * 374761393 + y * 668265263 + 1274126177) % 1000003;
    return (((h * h) % 1009) as f64) / 1009.0;
}

fn set_kind(x: i64, y: i64, k: i64) {
    if x < 0 || y < 0 || x >= W || y >= H { return; }
    kind[y * W + x] = k as u8;
}

fn disc(cx: i64, cy: i64, r: f64, k: i64) {
    let reach = r as i64 + 1;
    for y in cy - reach..cy + reach + 1 {
        for x in cx - reach..cx + reach + 1 {
            let dx = (x - cx) as f64;
            let dy = (y - cy) as f64;
            if dx * dx + dy * dy <= r * r { set_kind(x, y, k); }
        }
    }
}

fn build_map(firebreak: bool) {
    seed = 31;
    for i in N {
        let x = i % W;
        let y = i / W;
        // Patches of tall, dry savanna grass.
        let n = sin(x * 0.09 + 1.3) + sin(y * 0.13 + x * 0.05) + sin((x + y) * 0.04);
        let k = if n > 1.15 { TALL } else { GRASS };
        kind[i] = k as u8;
        state[i] = UNBURNT as u8;
        age[i] = 0;
        heat[i] = 0.0;
    }
    // A watering-hole pond, rocky bare patches, acacia trees, and weathered wooden outpost shacks.
    disc(128, 72, 13.0, WATER);
    for y in 62..82 {
        for x in 112..146 {
            if kind[y * W + x] == WATER && ((x - 128) * (x - 128) / 2 + (y - 72) * (y - 72)) > 150 {
                kind[y * W + x] = GRASS as u8;
            }
        }
    }
    disc(40, 22, 3.0, BARE);
    disc(60, 78, 2.5, BARE);
    for t in TREES {
        disc(t[0], t[1], 4.8, TREE);
        disc(t[0] + 2, t[1] - 1, 3.2, TREE);
    }
    // Main wooden outpost shack & smaller savanna watch lean-to
    for y in 24..34 { for x in 108..124 { set_kind(x, y, ROOF); } }
    for y in 74..82 { for x in 46..56 { set_kind(x, y, ROOF); } }
    // The firebreak: a strip of ploughed red earth right across the field.
    if firebreak {
        for y in 0..H { for x in 80..88 { set_kind(x, y, BARE); } }
    }
    for i in N {
        let k = kind[i];
        let burnable = k == GRASS || k == TALL || k == TREE || k == ROOF;
        fuel[i] = (if burnable { 255 } else { 0 }) as u8;
    }
    ticks = 0;
}

// How fast each kind burns, and how easily it catches.
fn burn_rate(k: i64) -> i64 {
    if k == TALL { return 7; }
    if k == TREE { return 3; }
    if k == ROOF { return 2; }
    return 9;
}

fn catch_level(k: i64) -> f64 {
    if k == TALL { return 0.8; }
    if k == TREE { return 1.5; }
    if k == ROOF { return 1.9; }
    return 1.0;
}

fn ignite(i: i64) {
    if state[i] == UNBURNT && fuel[i] > 0 {
        state[i] = BURNING as u8;
        heat[i] = 0.0;
    }
}

// One step of the fire.
fn fire_step() {
    let wind = number_control("wind", 0.6);
    let wet = toggle("wet");
    let wetness = if wet { 1.6 } else { 1.0 };
    // Every burning cell warms its neighbours up to three cells away.
    for i in N {
        if state[i] != BURNING { continue; }
        let x = i % W;
        let y = i / W;
        let power = if kind[i] == TREE { 0.04 } else if kind[i] == ROOF { 0.045 } else { 0.027 };
        for dy in -3..4 {
            for dx in -3..4 {
                if dx == 0 && dy == 0 { continue; }
                if dx * dx + dy * dy > 10 { continue; }
                let nx = x + dx;
                let ny = y + dy;
                if nx < 0 || ny < 0 || nx >= W || ny >= H { continue; }
                let n = ny * W + nx;
                if state[n] != UNBURNT || fuel[n] == 0 { continue; }
                let d2 = (dx * dx + dy * dy) as f64;
                // Closer cells get more. The wind adds heat downwind and takes it away upwind.
                let along = dx / sqrt(d2);
                let push = clamp(1.0 + 2.4 * wind * along, 0.1, 3.4);
                heat[n] = heat[n] + power * push / (d2 * 0.55 + 0.45);
            }
        }
        // Strong wind carries sparks a long way, sometimes over the firebreak.
        if rnd() < 0.0012 + 0.006 * wind * wind {
            let reach = 3.0 + 12.0 * abs(wind) * rnd();
            let sx = x + (if wind < 0 { -reach } else { reach }) as i64;
            let sy = y + ((rnd() - 0.5) * 5.0) as i64;
            if sx >= 0 && sy >= 0 && sx < W && sy < H { heat[sy * W + sx] = heat[sy * W + sx] + 0.9; }
        }
    }
    for i in N {
        if state[i] == UNBURNT {
            if fuel[i] > 0 {
                let need = catch_level(kind[i]) * wetness * (0.75 + 0.5 * hash(i % W, i / W));
                if heat[i] > need { ignite(i); }
                heat[i] = heat[i] * 0.93;
            }
        } else if state[i] == BURNING {
            let left = fuel[i] as i64 - burn_rate(kind[i]);
            if left <= 0 {
                fuel[i] = 0;
                state[i] = ASH as u8;
                age[i] = 0;
            } else {
                fuel[i] = left as u8;
            }
        } else if age[i] < 250 {
            age[i] = age[i] + 1;
        }
    }
}

// The autopilot's spark: a small patch lights on the left of the field.
fn lightning() {
    for dy in -1..2 {
        for dx in -1..2 { ignite((52 + dy) * W + 22 + dx); }
    }
}

fn advance(time: f64, firebreak: bool) {
    let t = time % LOOP;
    if t != last_time || firebreak != built_break {
        if last_time < 0.0 || t < last_time || t - last_time > 0.5 || firebreak != built_break {
            build_map(firebreak);
            built_break = firebreak;
        }
        let target = floor(t / STEP) as i64;
        while ticks < target {
            if ticks == 24 { lightning(); }
            fire_step();
            ticks = ticks + 1;
        }
        last_time = t;
    }
}

// Merge equal neighbours into strips instead of submitting 16,000 ground tiles.
fn ground_type(i: i64) -> i64 {
    if state[i] == ASH { return 4; }
    if state[i] == BURNING { return 5; }
    if heat[i]>0.23 { return 6; }
    if kind[i] == TALL { return 1; }
    if kind[i] == BARE { return 2; }
    if kind[i] == WATER { return 3; }
    return 0;
}

fn valley(wind: f64, time: f64) {
    let colours = ["#9da640","#edb146","#b26036","#21a5ad","#312633","#883724","#ff9c32"];
    shape3(BLOCK,80,50,-2.1,220,160,4,"#9da640",GRAIN);
    for y in H {
        var x = 0;
        while x<W {
            let from = x;
            let surface = ground_type(y*W+x);
            x += 1;
            while x<W && ground_type(y*W+x)==surface { x += 1; }
            let material = if surface==3 { WAVES } else { GRAIN };
            shape3(BLOCK,(x+from)*0.5,y+0.5,-0.1,x-from+0.02,1.02,0.2,colours[surface],material);
        }
    }
    for i in 820 {
        let x = (hash(i,153)*W) as i64;
        let y = (hash(51,i)*H) as i64;
        let k = y*W+x;
        if state[k]==ASH && age[k]<48 {
            let size = (1-age[k]/48.0)*(0.8+0.38*sin(i+time*11));
            shape3(GEM,x,y,0.2,size,size,0.4,"#fe5221",NEON);
        }
        if state[k]!=UNBURNT || kind[k]>TALL { continue; }
        let gold = kind[k]==TALL;
        let shade = if gold { "#ffdd73" } else { "#c4cc54" };
        let lean = wind*0.43 + sin(x*0.25-time*4+y*0.16)*0.18;
        shape3(PEAK,x,y,0.8,1.4,0.75,if gold { 3.8 } else { 2.4 },shade,0,i,0,lean);
    }
    for tree in TREES {
        let x=tree[0];
        let y=tree[1];
        let s=state[y*W+x];
        shape3(HEX,x,y,3,1.6,1.6,6,"#4c3029");
        for j in 5 {
            let a = j*2.4;
            let u = x+2.9*cos(a);
            let v = y+2.9*sin(a);
            rod3(x,y,3,u,v,6,0.45,"#4c3029");
            if s!=ASH {
                let foliage = if s==BURNING { "#bf441e" } else { ["#588638","#758d2f","#3d703b"][j%3] };
                shape3(ROCK,u,v,6+j%3,6,6,5,foliage,GRAIN,a);
            }
        }
        if s==UNBURNT { shape3(ROCK,x,y,9,7,7,5,"#a4bf3a",GRAIN); }
    }
    for hut in [[116,29],[51,78]] {
        let x=hut[0];
        let y=hut[1];
        if state[y*W+x]!=ASH {
            lodge3(x,y,0,if x==116 { 1.12 } else { 0.84 },"#bd462b");
        } else {
            for j in 4 { shape3(BLOCK,x-4+j*2.6,y,0.6,1.4,7,1.1,"#211e28",GRAIN,j*0.2); }
        }
    }
}

// Use the fire atlas only on active fuel. The same seed keeps each flame
// anchored as it curls, and the smoke rises downwind from that cell.
fn flames(time: f64, wind: f64) {
    for i in N {
        if state[i]!=BURNING { continue; }
        let x=i%W;
        let y=i/W;
        let seed=hash(x,y);
        if seed>0.14 && i!=52*W+22 { continue; }
        let tall = kind[i]==TREE || kind[i]==ROOF;
        let sx=screen3(0,x,y,0);
        let sy=screen3(1,x,y,0);
        let f=fuel[i]/255.0;
        let h=(if tall { 23.0 } else { 12.0 })*(0.6+f*0.5+seed);
        let rise=(time*0.72+seed*62)%1;
        if seed<0.043 {
            let smoke_x=sx+wind*rise*18;
            let smoke_y=sy-0.7*h-rise*12;
            radial_glow(smoke_x,smoke_y,4+rise*8,"#32253658","#37263900");
            ell(smoke_x,smoke_y,0.28,0.4,"#ffd882");
        }
        save();
        translate(sx,sy);
        rotate(wind*0.29);
        opacity(0.43);
        fire_frame(0,-h*0.32,h,time*10+seed*70,false);
        restore();
    }
}

export "fire-spread" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    let firebreak = toggle("break");
    let wind = number_control("wind", 0.6);
    let wet = toggle("wet");

    advance(time, firebreak);
    scene3(time,0,1.13,0.99,"#d28b44","#fec86f",80,50,0,1700);
    // The pointer is a match.
    if hover {
        let cx = floor(pick3(0,px,py)) as i64;
        let cy = floor(pick3(1,px,py)) as i64;
        for dy in -1..2 {
            for dx in -1..2 {
                if cx + dx >= 0 && cy + dy >= 0 && cx + dx < W && cy + dy < H {
                    ignite((cy + dy) * W + cx + dx);
                }
            }
        }
    }

    valley(wind,time);
    finish3();
    if wet { rect(0,0,160,100,"#10356b4a"); }
    flames(time,wind);
    if hover { ring_w(px,py,1.7,"#ffed91",0.4); }

    // Crisp wind ribbons drifting across the savanna (speed & direction match slider)
    for k in 14 {
        let seedy = (k * 37 % 96 + 2) as f64;
        let speed = 38.0 + 28.0 * hash(k, 3);
        var wx = (time * speed * wind + k * 53) % 200.0 - 20.0;
        if wind < 0 { wx = 180.0 - ((time * speed * -wind + k * 53) % 200.0); }
        let span = wind * 14.0;
        if abs(span) > 0.6 {
            opacity(0.26);
            line_w(wx, seedy, wx + span, seedy, "#fff8dc", 0.45);
        }
    }
    opacity(1.0);

    // Slanted savanna rain streaks when Wet ground is toggled ON
    if wet {
        for k in 52 {
            let rx = (hash(k, 7) * 160.0 + time * (10.0 + wind * 28.0) + 320.0) % 160.0;
            let ry = (hash(k, 9) * 100.0 + time * 135.0) % 100.0;
            opacity(0.45);
            line_w(rx, ry, rx + wind * 2.2 - 0.8, ry + 4.2, "#c8e0ff", 0.35);
        }
        opacity(1.0);
    }
}
