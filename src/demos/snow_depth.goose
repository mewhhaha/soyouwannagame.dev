namespace snow_depth_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let LOOP = 60.0;        // the settlement starts over every minute
let STEP = 1.0 / 30.0;  // the snow rules run 30 times a second, whatever the frame rate
let PRE = 300;          // the world runs 10 seconds before the lesson starts, so the first frame has trails
let GX = 80.0;          // the generator
let GY = 50.0;
let PEOPLE = 16;
let NODES = 11;
let SNOWH = 3.65;        // a snow depth of 1 is this many cells tall
// scripts/landscapes.py packs the static city and one articulated worker into
// a lossless mesh texture. The ground is generated fresh from the snow map.
let CITY_VERTS = 208950;
let WORKER_VERTS = 972;
let MESH_ROWS = 103;
let GROUND_VERTS = 162 * 102 * 6;

let CITY_VS = embed_shader("vert", """
    #version 450
    layout(set=0, binding=0) uniform sampler2D mesh;
    layout(set=0, binding=1) uniform sampler2D heights;
    layout(set=1, binding=0) uniform Camera {
        mat4 vp;
        vec4 counts; // static vertices, vertices per worker, shadow pass, relief
        vec4 walkers[16]; // x, z, heading and stride
    };
    layout(location=0) out vec3 world;
    layout(location=1) out vec3 albedo;
    layout(location=2) flat out int kind;
    layout(location=3) out vec3 sunCoord;

    float snow(vec2 p) {
        vec2 layer = textureLod(heights,p/vec2(160,100)+0.5,0.0).rg;
        return dot(layer,vec2(1.0,1.0/255.0))*4.38*counts.w;
    }

    void main() {
        int id = gl_VertexIndex;
        int city = int(counts.x), stride = int(counts.y);
        int start = city + 16*stride;
        if (id >= start) {
            // The outside row stretches out under the distant city.
            int cell = (id-start)/6;
            int k = id%6;
            vec2 p = vec2(cell%162,cell/162) - vec2(81,51)
                   + vec2(k==1||k==2||k==4 ? 1:0, k==2||k==4||k==5 ? 1:0);
            p += sign(p)*max(abs(p)-vec2(80,50),vec2(0))*130.0;
            world = vec3(p.x,snow(p),p.y);
            albedo = vec3(1);
            kind = 15;
        } else {
            int v = id<city ? id : city+(id-city)%stride;
            ivec2 at = ivec2(v%2048,v/2048);
            ivec2 row = ivec2(0,textureSize(mesh,0).y/3);
            vec3 code = round(texelFetch(mesh,at,0).rgb*255.0)*256.0
                      + round(texelFetch(mesh,at+row,0).rgb*255.0);
            kind = int(code.y)/4096;
            world = vec3(code.x/128.0-256.0,mod(code.y,4096.0)/32.0-32.0,code.z/128.0-256.0);
            albedo = texelFetch(mesh,at+row*2,0).rgb;
            if (id>=city) {
                vec4 w = walkers[(id-city)/stride];
                // Walk in local coordinates. Opposing hips and shoulders swing
                // together, then the whole body turns to follow the path.
                if (kind>=5) {
                    float joint = kind<8 ? 1.72 : 2.91;
                    float a = w.w*(kind==5||kind==9 ? .54 : -.54);
                    world.yz = mat2(cos(a),sin(a),-sin(a),cos(a))*(world.yz-vec2(joint,0))+vec2(joint,0);
                    kind = albedo.r>.95 ? 1:0;
                }
                world.xz = mat2(sin(w.z),-cos(w.z),cos(w.z),sin(w.z))*world.xz+w.xy;
                world.y += max(0.0,snow(w.xy)-.74)+.18*abs(w.w);
            }
        }
        // Orthographic projection along the winter sun for the shadow map.
        vec3 light = normalize(vec3(-.69,.75,-.39));
        vec3 side = normalize(vec3(.39,0,-.69));
        vec2 xy = vec2(dot(world,side),dot(world,cross(light,side)))/104.0;
        float z = .5-dot(world,light)/320.0;
        sunCoord = vec3(.5+xy*vec2(.5,-.5),z);
        gl_Position = counts.z>.5 ? vec4(xy,z,1) : vp*vec4(world,1);
    }
    """);

let SHADOW_FS = embed_shader("frag", """
    #version 450
    layout(location=0) out vec4 color;
    void main(){color=vec4(0);}
    """);

let CITY_FS = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 world;
    layout(location=1) in vec3 albedo;
    layout(location=2) flat in int kind;
    layout(location=3) in vec3 sunCoord;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D heights;
    layout(set=2,binding=1) uniform sampler2DShadow shade;
    layout(set=3,binding=0) uniform Weather {
        vec4 eye;
        vec4 settings; // seconds, heat, relief, snowfall
        vec4 roofs;
        vec4 north;
    };
    float hash(vec2 p) {
        vec3 q=fract(p.xyx*vec3(.1031,.103,.0973));
        q+=dot(q,q.yzx+33.33);
        return fract((q.x+q.y)*q.z);
    }
    float noise2(vec2 p) {
        vec2 i=floor(p),f=smoothstep(0.0,1.0,fract(p));
        return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
                   mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
    }
    vec3 field(vec2 p) {
        return texture(heights,p/vec2(160,100)+.5).rgb;
    }
    float depth(vec2 p) {
        return dot(field(p).rg,vec2(1.,1./255.))*4.38;
    }
    float lamp(vec2 d) { return exp(-.043*dot(d,d)); }
    void main() {
        vec2 p=world.xz;
        float h=world.y, r=length(p);
        vec3 view=normalize(eye.xyz-world);
        vec3 n=normalize(cross(dFdx(world),dFdy(world)));
        if(dot(n,view)<0.) n=-n;
        vec3 l=normalize(vec3(-.69,.75,-.39));
        float burn=smoothstep(0.,19.,settings.y);
        float flicker=.95+.05*sin(settings.x*6.)*cos(settings.x*9.);
        float glow=0.;
        vec3 base=albedo;
        float occlusion=1.;
        float metal=kind==4 ? .8 : .08;
        float powder=0.;
        float grit=hash(floor((p+vec2(.72,.41)*h)*6.));
        if(kind==15) {
            vec3 layer=field(p);
            float snowH=depth(p);
            powder=smoothstep(.03,.52,snowH)*layer.b;
            // Differences on each side give a normal. The larger neighbourhood
            // also tells us how much sky the banks of a trench obscure.
            float a=depth(p+vec2(.73,0)),b=depth(p-vec2(.73,0));
            float c=depth(p+vec2(0,.73)),d=depth(p-vec2(0,.73));
            n=normalize(vec3((b-a)*settings.z,1.46,(d-c)*settings.z));
            float rim=.25*(depth(p+vec2(1.7,0))+depth(p-vec2(1.7,0))
                     +depth(p+vec2(0,1.7))+depth(p-vec2(0,1.7)));
            occlusion=1.-clamp((rim-snowH)*.65,0.,.74)*settings.z;
            float angle=atan(p.y,p.x);
            float seam=min(abs(fract(.38*r)-.5),abs(sin(angle*12.))*r/12.);
            vec3 iron=vec3(.132,.14,.17)*(.55+.4*smoothstep(0.,.1,seam)+.16*grit);
            float rail=min(abs(r-11.6),abs(r-15.6));
            iron+=vec3(.29,.2,.13)*(1.-smoothstep(.07,.34,rail));
            float slit=(1.-smoothstep(.11,.38,abs(r-13.7)))*smoothstep(.0,.6,sin(angle*64.));
            glow=slit*burn*(1.-powder);
            base=mix(iron,vec3(.90,.947,1.)*(.86+.105*noise2(p*.61)),powder);
            metal=.42*(1.-powder);
        } else if(kind==3) {
            powder=1.;
            if(abs(p.x)<51. && abs(p.y)<41. && h>8.5) {
                float amount=abs(p.x)<11. ? north.x : roofs[(p.x>0.?1:0)+(p.y>0.?2:0)];
                powder=smoothstep(.0,.42,amount);
                base=mix(vec3(.25,.23,.24),base,powder);
            }
        } else if(kind==1) {
            glow=smoothstep(.5,.97,base.r);
        } else if(kind==2) {
            glow=burn*flicker*(.81+.28*noise2(vec2(h*.86-settings.x*2.,p.x+p.y)));
            base=vec3(.3,.16,.09);
        }
        // Four filtered depth comparisons soften shadows on the banks.
        vec3 q=sunCoord-vec3(0,0,.00064);
        float sun=.25*(texture(shade,q+vec3(.00052,0,0))+texture(shade,q-vec3(.00052,0,0))
                      +texture(shade,q+vec3(0,.00052,0))+texture(shade,q-vec3(0,.00052,0)));
        if(kind==15 && settings.z<.5) sun=.7;
        float diffuse=max(dot(n,l),0.)*sun;
        float spec=pow(max(0.,dot(n,normalize(l+view))),17.)*sun;
        vec3 ambient=mix(vec3(.24,.30,.41),vec3(.45,.58,.77),n.y*.5+.5);
        vec3 col=base*(ambient+vec3(.64,.59,.48)*diffuse)*occlusion;
        col+=vec3(.85,.89,1.)*spec*metal;
        col*=.89+.15*grit+.08*noise2(p*.92+h);
        // Tungsten spill from doors and the furnace. Upward facing roof
        // panels catch the cold sky, the sides are lit by the fire.
        float stove=exp(-max(0.,r-5.)*.099)*burn*flicker;
        float face=max(0.,dot(n,normalize(vec3(-p.x,14.-h,-p.y))));
        float doors=lamp(vec2(abs(p.x)-39.,p.y+14.5))+lamp(vec2(abs(p.x)-39.,p.y-23.5))
                   +lamp(p-vec2(0,-29))+lamp(vec2(abs(p.x)-59.,p.y-3.))+lamp(vec2(abs(p.x)-16.,p.y-26.));
        col+=vec3(1.,.34,.045)*(stove*(.15+.85*face)*(.54+.46*powder)+doors*max(0.,1.-h*.12)*.81);
        col=mix(col,vec3(1.45,.39+.32*glow,.055+.145*glow),min(1.,glow));
        float fog=clamp(smoothstep(45.,112.,r)*.64+.15*smoothstep(140.,212.,length(eye.xyz-world)),0.,.9);
        col=mix(col,vec3(.54,.65,.79),fog*(1.-glow*.45));
        color=vec4(col,clamp(glow,0.,1.));
    }
    """);

// Each puff, ember and flake has a world-space trajectory. Test against the
// scene depth so particles disappear behind roofs and inside the snow.
let WEATHER_VS = embed_shader("vert", """
    #version 450
    layout(set=1,binding=0) uniform Wind { mat4 vp; vec4 wind; vec4 right; };
    layout(location=0) out vec2 local;
    layout(location=1) out vec4 tint;
    float random(float n) { return fract(sin(n*15.719+1.23)*2174.31); }
    void main(){
        int k=gl_VertexIndex%6;
        local=vec2(k==1||k==2||k==4 ? 1:-1,k==2||k==4||k==5 ? 1:-1);
        float i=float(gl_VertexIndex/6);
        float t=wind.x;
        vec3 pos;
        vec2 size;
        float a=random(i), b=random(i+174.43), c=random(i+61.19);
        if(i<155.) {
            int j=int(i)/31;
            vec3 source[5]=vec3[5](vec3(0,32.8,0),vec3(-32.4,17,-22.5),vec3(45.6,17,-22.5),
                                  vec3(-32.4,17,15.5),vec3(45.6,17,15.5));
            float f=fract(t*.21+i/31.);
            float width=j==0?1.:.46;
            pos=source[j]+vec3(f*f*29.+f*(a-.5)*16.,f*31.,f*(b-.5)*14.)*width;
            size=vec2(3.4+f*9.4)*width;
            float heat=j==0?wind.y:0.;
            tint=vec4(mix(vec3(.105,.142,.19),vec3(1.,.44,.075),heat*exp(-f*13.)),
                      (1.-f)*.47*(j==0?wind.y:.7));
        } else if(i<265.) {
            float f=fract(t*(.4+c*.27)+a);
            pos=vec3((b-.5)*7.+f*f*15.,32.9+f*21.,(c-.5)*7.);
            size=vec2(.127,.31);
            tint=vec4(1.,.56,.12,wind.y*(1.-f));
        } else {
            pos=vec3(mod(a*200.+t*7.,200.)-100.+sin(t+b*58.),mod(100.*b-t*(9.+a*5.),100.),
                     c*168.-84.);
            size=vec2(.094,.16)*(.55+a);
            tint=vec4(.9,.95,1.,.77);
        }
        gl_Position=vp*vec4(pos+right.xyz*local.x*size.x+vec3(0,local.y*size.y,0),1.);
    }
    """);
let WEATHER_FS = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 local;
    layout(location=1) in vec4 tint;
    layout(location=0) out vec4 color;
    void main(){
        vec2 wrinkled=local+.093*sin(local.yx*6.+sin(local*13.)*.63);
        float f=max(0.,1.-dot(wrinkled,wrinkled));
        color=vec4(tint.rgb,tint.a*f*f);
    }
    """);

let LANTERN_FS = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D scene;
    void main() {
        vec3 col=texture(scene,uv).rgb;
        float fire=0.;
        for(int i=0;i<16;i++){
            float a=float(i)*2.39996;
            vec2 offset=vec2(cos(a),sin(a))*(1.5+float(i)*.97)/vec2(960,600);
            vec4 s=texture(scene,uv+offset);
            fire+=s.a*max(0.,s.r-s.b);
        }
        col+=vec3(1.,.44,.12)*fire*.12;
        col*=1.08-.59*dot(uv-.5,uv-.5);
        color=vec4(max(vec3(.0),(col-.16)*1.09+.13),1.);
    }
    """);

struct View { vp: gfx::mat4, counts: float4, walkers: float4[16] }
struct Weather { eye: float4, settings: float4, roofs: float4, north: float4 }
struct Wind { vp: gfx::mat4, wind: float4, right: float4 }
var city = gfx::Pipeline { 0 };
var shadows = gfx::Pipeline { 0 };
var weather = gfx::Pipeline { 0 };
var finish = gfx::Pipeline { 0 };
var depth_map = gfx::Texture { 0 };
var mesh = gfx::Texture { 0 };
var sunlight = gfx::Texture { 0 };
var scene = gfx::Texture { 0 };
var zbuffer = gfx::Texture { 0 };
var linear_sampler = gfx::Sampler { 0 };
var shadow_sampler = gfx::Sampler { 0 };
var resident = false;

// The map: one number per ground cell. 0 is bare ground, 1 is a full layer of snow.
var snow: f32[16000] = [0.0; 16000];
var heat: f32[16000] = [0.0; 16000];   // how much depth the generator melts from each cell per step
var solid: u8[16000] = [0; 16000];     // 1 where a building, the generator or a pile stands
var lay: f32[16000] = [0.0; 16000];    // how deep the snow settles where nobody has walked: the drifts
var cap: f32[16000] = [0.0; 16000];    // the same, thinned toward the generator: snow settles up to this depth
var near: u8[16000] = [0; 16000];      // 1 within a cell or so of one: people keep out
var pixels: u8[64000] = [0; 64000];    // the map packed as RGBA, ready to upload as a texture
var roof_snow: f64[5] = [0.0; 5];
var roof_melt: f64[5] = [0.0; 5];      // how much of its snow the generator melts from each roof per step
var heat_radius = -1.0;
var seed = 1;
var tick = 0;
var ready = false;
var built = false;
var aim_x = 0.0;
var aim_y = 0.0;
var aim_hx = 0.0;
var aim_hy = 1.0;
var aiming = false;

// People. Each one walks to a goal, picks its own way there step by step, and waits a while on arrival.
var wx: f64[16] = [0.0; 16];
var wy: f64[16] = [0.0; 16];
var wface: f64[16] = [0.0; 16];     // the direction they are heading, in radians
var wwant: f64[16] = [0.0; 16];     // the direction they have chosen; they turn toward it
var wgoal: f64[16] = [0.0; 16];     // node number they are walking to
var wwait: f64[16] = [0.0; 16];     // seconds left to stand still
var wbase: f64[16] = [14.0; 16];    // speed on bare ground
var warr: f64[16] = [3.0; 16];      // how close counts as arrived
var wade: f64[16] = [0.0; 16];      // how deep the snow is that they are pushing through, smoothed
var wphase: f64[16] = [0.0; 16];    // stride cycle, for the swing of the arms and legs
var wmove: f64[16] = [0.0; 16];     // 1 while walking
var wstuck: f64[16] = [0.0; 16];    // ticks spent blocked by a building

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

// Where a trip can start or end: building doors, the generator's two doors, and a spot beside each pile.
fn node_x(n: i64) -> f64 {
    let xs = [41.0, 119.0, 41.0, 119.0, 80.0, 71.0, 89.0, 31.0, 129.0, 64.0, 96.0];
    return xs[n];
}
fn node_y(n: i64) -> f64 {
    let ys = [36.0, 36.0, 74.0, 74.0, 22.0, 61.0, 61.0, 49.0, 49.0, 73.0, 73.0];
    return ys[n];
}

// Collision footprints and stockpiles below the tents.
fn house_x(b: i64) -> f64 { let v = [31.0, 109.0, 31.0, 109.0, 72.0]; return v[b]; }
fn house_y(b: i64) -> f64 { let v = [25.0, 25.0, 63.0, 63.0, 11.0]; return v[b]; }
fn house_w(b: i64) -> f64 { return if b == 4 { 16.0 } else { 20.0 }; }
fn pile_x(n: i64) -> f64 { let v = [21.0, 139.0, 64.0, 96.0]; return v[n]; }
fn pile_y(n: i64) -> f64 { return if n < 2 { 49.0 } else { 80.0 }; }

fn kind_at(x: f64, y: f64) -> i64 {
    var k = 0;
    for b in 5 {
        let qx = x - house_x(b);
        let qy = y - house_y(b);
        if qx >= 0 && qx <= house_w(b) && qy >= 0 && qy <= 9 { k = 1 + b; }
    }
    if hypot(x - GX, y - GY) < 8 { k = 6; }
    for n in 4 {
        let dx = (x - pile_x(n)) / 6.5;
        let dy = (y - pile_y(n)) / 4.0;
        if dx * dx + dy * dy < 1 { k = 7 + n; }
    }
    return k;
}

// Snow only keeps out of the core of a pile. Its sloping edge is buried, so the heap pokes out of the snow.
fn standing_at(x: f64, y: f64) -> bool {
    let k = kind_at(x, y);
    if k < 7 { return k > 0; }
    let dx = (x - pile_x(k - 7)) / 6.5;
    let dy = (y - pile_y(k - 7)) / 4.0;
    return dx * dx + dy * dy < 0.6;
}

// ---- Drifts ----

// The wind blows from the west, toward +x. Where it meets something standing, snow piles up on the
// windward side, a hollow is scoured right behind it, and a low tail trails off downwind.
// dx, dy are measured from the thing's centre, hw and hd are its half sizes.
fn drift_obstacle(dx: f64, dy: f64, hw: f64, hd: f64) -> f64 {
    let ax = abs(dx) - hw;
    let ay = abs(dy) - hd;
    let dist = hypot(max(ax, 0.0), max(ay, 0.0));
    let along = 1 - clamp(ay / 9.0, 0.0, 1.0);
    if dx < 0 { return 0.3 * exp(-(dist * dist) / 20.0) * along; }
    let side = max(ay, 0.0);
    return -0.42 * exp(-(dist * dist) / 16.0) * along + 0.1 * exp(-((ax - 11) * (ax - 11)) / 30.0) * exp(-(side * side) / 16.0);
}

// How deep the snow wants to lie at a spot when nobody has walked there: a gentle landscape of
// long ridges across the wind, plus the drifts and hollows round buildings and piles.
fn drift(x: f64, y: f64) -> f64 {
    var d = 0.92;
    let ph = x * 0.2 + 2.4 * sin(y * 0.045 + 1.0) + 1.1 * sin(y * 0.12 + x * 0.015);
    let env = 0.5 + 0.5 * sin(y * 0.04 + x * 0.018 + 2.0);
    d += 0.06 * (0.35 + env) * (sin(ph) + 0.4 * sin(2 * ph + 0.9));
    for b in 5 { d += drift_obstacle(x - (house_x(b) + house_w(b) * 0.5), y - (house_y(b) + 4.5), house_w(b) * 0.5, 4.5); }
    for n in 4 { d += drift_obstacle(x - pile_x(n), y - pile_y(n), 5.0, 3.2); }
    return clamp(d, 0.35, 1.19);
}

// Initialise building footprints and wind drifts.
fn build_statics() {
    for y in 100 {
        for x in 160 {
            var inside = 0;
            var close = 0;
            for oy in 3 {
                for ox in 3 {
                    if standing_at(x + 0.5 + (ox - 1) * 0.4, y + 0.5 + (oy - 1) * 0.4) { inside = 1; }
                    if kind_at(x + 0.5 + (ox - 1) * 1.3, y + 0.5 + (oy - 1) * 1.3) > 0 { close = 1; }
                }
            }
            solid[y * 160 + x] = inside as u8;
            near[y * 160 + x] = close as u8;
            var depth_here = 0.0;
            if inside == 0 { depth_here = drift(x + 0.5, y + 0.5); }
            lay[y * 160 + x] = depth_here as f32;
        }
    }
}

// Heat: the generator melts snow within `radius`, and less and less beyond it.
fn build_heat(radius: f64) {
    let reach = 0.6 * radius + 3.0;
    for y in 100 {
        for x in 160 {
            let d = hypot(x - GX, y - GY);
            let t = clamp(1 - (d - radius) / reach, 0.0, 1.0);
            var h = 0.05 * t * t;
            // A small heater at every door keeps the doorstep clear.
            for n in 5 {
                let dd = hypot(x + 0.5 - node_x(n), y + 0.5 - node_y(n) + 1.0);
                h = max(h, 0.002 * clamp(1 - dd / 5.0, 0.0, 1.0));
            }
            heat[y * 160 + x] = h as f32;
            // Snow settles thinner and thinner toward the generator: slush, then a wet bare patch.
            cap[y * 160 + x] = (lay[y * 160 + x] * (1 - smoothstep(0.03, 0.62, t))) as f32;
        }
    }
    for b in 5 {
        let d = hypot(house_x(b) + house_w(b) * 0.5 - GX, house_y(b) + 4.0 - GY);
        let t = clamp(1 - (d - radius) / reach, 0.0, 1.0);
        roof_melt[b] = 0.05 * t * t * 30.0;
    }
    heat_radius = radius;
}

// ---- People: choosing a goal, and the way there ----

fn angle_diff(a: f64, b: f64) -> f64 {
    var d = (a - b) % TAU;
    if d > PI { d = d - TAU; }
    if d < -PI { d = d + TAU; }
    return d;
}

// Where to go next: mostly a pile to work at, or the generator to warm up, sometimes home or a visit.
fn next_goal(i: i64) -> i64 {
    let r = rnd();
    var g = 0;
    if r < 0.4 { g = 7 + floor(rnd() * 4) as i64; }
    else if r < 0.58 { g = 5 + floor(rnd() * 2) as i64; }
    else if r < 0.82 { g = i % 4; }
    else { g = floor(rnd() * 5) as i64; }
    if g == (wgoal[i] as i64) { g = (g + 3) % NODES; }
    return g;
}

fn snow_at(x: f64, y: f64) -> f64 {
    let cx = clamp(floor(x), 0.0, 159.0) as i64;
    let cy = clamp(floor(y), 0.0, 99.0) as i64;
    return snow[cy * 160 + cx] as f64;
}

fn blocked_at(x: f64, y: f64) -> bool {
    let cx = floor(x) as i64;
    let cy = floor(y) as i64;
    if hypot((x - GX) / 67.0, (y - 48.0) / 35.0) > 1.0 { return true; }
    return near[cy * 160 + cx] > 0;
}

// The path choice. Look a few cells ahead in nine directions around the bearing to the goal.
// Each direction costs the snow along it (deep snow is slow work, so a trench is cheap), plus a
// charge for turning away from the goal, plus a small charge for turning away from where they
// already face, plus a big charge for running into a building. Take the cheapest.
// `follow` says how much the snow matters: at 0 people walk straight, higher they seek trenches.
fn steer(i: i64, follow: f64) {
    let bearing = atan2(node_y(wgoal[i] as i64) - wy[i], node_x(wgoal[i] as i64) - wx[i]);
    let turns = [-1.9, -1.3, -0.8, -0.4, 0.0, 0.4, 0.8, 1.3, 1.9];
    let weights = [0.5, 0.3, 0.2];
    var best = 1000000.0;
    var best_angle = bearing;
    for k in 9 {
        let a = bearing + turns[k];
        var snowy = 0.0;
        var hits = 0.0;
        for s in 3 {
            let reach = 2.5 + 3.0 * s;
            let sx = wx[i] + cos(a) * reach;
            let sy = wy[i] + sin(a) * reach;
            snowy += weights[s] * snow_at(sx, sy);
            if blocked_at(sx, sy) { hits += weights[s]; }
        }
        let cost = follow * 2.4 * snowy + 0.9 * abs(turns[k]) + 0.3 * abs(angle_diff(a, wface[i])) + 5.0 * hits;
        if cost < best { best = cost; best_angle = a; }
    }
    // A little wander, so no two people draw the same line.
    wwant[i] = best_angle + 0.12 * sin(tick * 0.05 + i * 1.7);
}

// ---- Ploughing ----

// How much of the pushed snow lands at a spot beside the walker, or just ahead of them. a is how far
// to the side, f how far ahead, r the width of the furrow; both rise to a peak and fall to nothing.
fn side_weight(a: f64, f: f64, r: f64) -> f64 {
    let t = (a - r) / (0.9 * r);
    let l = 1 - (f * f) / (2.25 * r * r);
    if t <= 0 || t >= 1 || l <= 0 { return 0.0; }
    return sin(PI * t) * l;
}
fn ahead_weight(a: f64, f: f64, r: f64) -> f64 {
    let t = (f - 1.1 * r) / (1.2 * r);
    let l = 1 - (a * a) / (1.21 * r * r);
    if t <= 0 || t >= 1 || l <= 0 { return 0.0; }
    return sin(PI * t) * l;
}

// The plough rule. Under the feet (a furrow r wide, a little longer than wide) the snow is
// pressed down toward the ground, never quite to it. That snow is not deleted: 60 percent goes up
// into banks along both sides, 20 percent in a heap just ahead, and the rest is packed away.
// hx, hy is the direction of travel and press is how much of the depth to press out.
fn plough(cx: f64, cy: f64, hx: f64, hy: f64, r: f64, press: f64) {
    let reach = r * 2.6 + 1.0;
    let x0 = max(floor(cx - reach) as i64, 0);
    let x1 = min(ceil(cx + reach) as i64, 159);
    let y0 = max(floor(cy - reach) as i64, 0);
    let y1 = min(ceil(cy + reach) as i64, 99);
    var removed = 0.0;
    var side_total = 0.0;
    var ahead_total = 0.0;
    for y in y0..y1 + 1 {
        for x in x0..x1 + 1 {
            let i = y * 160 + x;
            if solid[i] == 0 {
                let ox = x + 0.5 - cx;
                let oy = y + 0.5 - cy;
                let f = ox * hx + oy * hy;
                let a = abs(oy * hx - ox * hy);
                let q = (a * a) / (r * r) + (f * f) / (1.44 * r * r);
                if q < 1 {
                    let d = snow[i] as f64;
                    let bottom = 0.05 + 0.2 * q;
                    if d > bottom {
                        let cut = (d - bottom) * press * (1 - q);
                        snow[i] = (d - cut) as f32;
                        removed += cut;
                    }
                }
                side_total += side_weight(a, f, r);
                ahead_total += ahead_weight(a, f, r);
            }
        }
    }
    if removed <= 0 { return; }
    for y in y0..y1 + 1 {
        for x in x0..x1 + 1 {
            let i = y * 160 + x;
            if solid[i] == 0 {
                let ox = x + 0.5 - cx;
                let oy = y + 0.5 - cy;
                let f = ox * hx + oy * hy;
                let a = abs(oy * hx - ox * hy);
                var add = 0.0;
                if side_total > 0 { add += removed * 0.6 * side_weight(a, f, r) / side_total; }
                if ahead_total > 0 { add += removed * 0.2 * ahead_weight(a, f, r) / ahead_total; }
                if add > 0 { snow[i] = min(1.35, snow[i] + add) as f32; }
            }
        }
    }
}

// Snow stands up on its own only so steeply. Where one cell is more than 0.2 higher than its
// neighbour, move a share of the excess down, so banks slump and stay soft.
fn settle(a: i64, b: i64) {
    if solid[a] > 0 || solid[b] > 0 { return; }
    let diff = (snow[a] - snow[b]) as f64;
    // A little of every difference evens out, which also smooths away the grid. Above the steep
    // limit a much bigger share goes.
    let m = diff * 0.008 + (if diff > 0.2 { (diff - 0.2) * 0.3 } else if diff < -0.2 { (diff + 0.2) * 0.3 } else { 0.0 });
    snow[a] = (snow[a] - m) as f32;
    snow[b] = (snow[b] + m) as f32;
}

fn slump() {
    for y in 100 {
        for x in 159 { settle(y * 160 + x, y * 160 + x + 1); }
    }
    for y in 99 {
        for x in 160 { settle(y * 160 + x, y * 160 + x + 160); }
    }
}

// One tick for one person.
fn walk(i: i64, follow: f64) {
    wmove[i] = 0;
    if wwait[i] > 0 {
        wwait[i] = wwait[i] - STEP;
        return;
    }
    let gx = node_x(wgoal[i] as i64);
    let gy = node_y(wgoal[i] as i64);
    if hypot(gx - wx[i], gy - wy[i]) < warr[i] {
        // Arrived. Stand for a while, then pick the next goal.
        let g = wgoal[i] as i64;
        wwait[i] = if g >= 7 { 2.5 + 2.5 * rnd() } else if g >= 5 { 2.5 + 3 * rnd() } else { 1 + 2 * rnd() };
        wgoal[i] = next_goal(i);
        return;
    }
    if (tick + i) % 3 == 0 { steer(i, follow); }
    wface[i] = wface[i] + clamp(angle_diff(wwant[i], wface[i]), -0.14, 0.14);
    let hx = cos(wface[i]);
    let hy = sin(wface[i]);
    // Wading: the deeper the snow under and just ahead of them, the slower they go.
    let deep = min(1.0, 0.5 * (snow_at(wx[i], wy[i]) + snow_at(wx[i] + hx * 2, wy[i] + hy * 2)));
    let speed = wbase[i] * (1 - 0.7 * deep);
    let nx = wx[i] + hx * speed * STEP;
    let ny = wy[i] + hy * speed * STEP;
    if blocked_at(nx, ny) {
        wstuck[i] = wstuck[i] + 1;
        wface[i] = wface[i] + 0.4;
        if wstuck[i] > 40 { wstuck[i] = 0; wgoal[i] = next_goal(i); }
        return;
    }
    wstuck[i] = 0;
    wx[i] = nx;
    wy[i] = ny;
    wmove[i] = 1;
    wphase[i] = (wphase[i] + speed * STEP * 2.45) % TAU;
    // How deep the snow they are pushing through is (before they plough it), for the picture.
    wade[i] = wade[i] + (snow_at(wx[i] + hx * 2.5, wy[i] + hy * 2.5) - wade[i]) * 0.2;
    plough(wx[i], wy[i], hx, hy, 1.44, 0.44 * speed * STEP);
}

// ---- Snapshots ----

// Jumping back in time would mean simulating again from the start. Instead the whole simulation
// state (the snow map, roof snow, every person, the random seed) is copied every 5 seconds as it
// runs. A jump back restores the latest copy at or before the target and catches up from there.
// The rules are deterministic, so the frame you reach is the same as the one you played through.
let SNAPS = 12;
let SNAP_EVERY = 150;      // ticks: 5 seconds
let SNAP_SIZE = 200;       // numbers per snapshot besides the snow map
var snap_snow: f32[192000] = [0.0; 192000];
var snap_data: f64[2400] = [0.0; 2400];
var snap_have: u8[12] = [0; 12];
var recording = false;
var last_amount = -1.0;
var last_radius = -1.0;
var last_follow = -1.0;

fn snap_clear() {
    for k in SNAPS { snap_have[k] = 0; }
}

fn save_snap(k: i64) {
    for i in 16000 { snap_snow[k * 16000 + i] = snow[i]; }
    let o = k * SNAP_SIZE;
    for b in 5 { snap_data[o + b] = roof_snow[b]; }
    snap_data[o + 5] = seed;
    for i in PEOPLE {
        let q = o + 6 + i * 12;
        snap_data[q] = wx[i];
        snap_data[q + 1] = wy[i];
        snap_data[q + 2] = wface[i];
        snap_data[q + 3] = wwant[i];
        snap_data[q + 4] = wgoal[i];
        snap_data[q + 5] = wwait[i];
        snap_data[q + 6] = wbase[i];
        snap_data[q + 7] = warr[i];
        snap_data[q + 8] = wade[i];
        snap_data[q + 9] = wphase[i];
        snap_data[q + 10] = wmove[i];
        snap_data[q + 11] = wstuck[i];
    }
    snap_have[k] = 1;
}

fn load_snap(k: i64) {
    for i in 16000 { snow[i] = snap_snow[k * 16000 + i]; }
    let o = k * SNAP_SIZE;
    for b in 5 { roof_snow[b] = snap_data[o + b]; }
    seed = snap_data[o + 5] as i64;
    for i in PEOPLE {
        let q = o + 6 + i * 12;
        wx[i] = snap_data[q];
        wy[i] = snap_data[q + 1];
        wface[i] = snap_data[q + 2];
        wwant[i] = snap_data[q + 3];
        wgoal[i] = snap_data[q + 4];
        wwait[i] = snap_data[q + 5];
        wbase[i] = snap_data[q + 6];
        warr[i] = snap_data[q + 7];
        wade[i] = snap_data[q + 8];
        wphase[i] = snap_data[q + 9];
        wmove[i] = snap_data[q + 10];
        wstuck[i] = snap_data[q + 11];
    }
    tick = k * SNAP_EVERY;
}

fn build_world(fall: f64, follow: f64) {
    seed = 11;
    tick = 0;
    built = true;
    for y in 100 {
        for x in 160 {
            let i = y * 160 + x;
            snow[i] = cap[i];
        }
    }
    for b in 5 { roof_snow[b] = 0.3 + 0.05 * b; }
    let starts = [0, 1, 2, 3, 4, 7, 8, 9, 10, 5, 6, 0, 1, 2, 3, 7];
    for i in PEOPLE {
        let n = starts[i];
        wx[i] = node_x(n) + (rnd() - 0.5) * 3;
        wy[i] = node_y(n) + 0.5 + rnd() * 2;
        wgoal[i] = n;
        wgoal[i] = next_goal(i);
        wface[i] = atan2(node_y(wgoal[i] as i64) - wy[i], node_x(wgoal[i] as i64) - wx[i]);
        wwant[i] = wface[i];
        wwait[i] = 0.45 * i + rnd();    // people leave one after another, not all at once
        wbase[i] = 15 + 5 * rnd();
        warr[i] = 2.6 + 1.6 * rnd();
        wade[i] = 1.0;
        wphase[i] = 0;
        wmove[i] = 0;
        wstuck[i] = 0;
    }
    let was_aiming = aiming;
    aiming = false;
    recording = false;
    for n in PRE { world_step(fall, follow); }
    aiming = was_aiming;
    tick = 0;
    snap_clear();
    recording = true;
    save_snap(0);
}

// One step of the whole world.
fn world_step(fall: f64, follow: f64) {
    for i in PEOPLE { walk(i, follow); }
    if aiming {
        plough(aim_x, aim_y, aim_hx, aim_hy, 2.2, 0.25);
        snap_clear();   // the visitor changed the snow, so earlier copies no longer match
    }
    // Snowfall adds a little everywhere, heat takes some away, and a ridge that is too high settles.
    for i in 16000 {
        if solid[i] > 0 {
            snow[i] = 0.0;
        } else {
            var v = snow[i] as f64;
            // New snow settles up to the drift surface; anything higher slowly settles down to it.
            let c = cap[i] as f64;
            if v < c { v = min(c, v + fall); } else if v > c { v = max(c, v - 0.0006); }
            v = v - heat[i];
            if v < 0 { v = 0.0; }
            snow[i] = v as f32;
        }
    }
    if tick % 2 == 0 { slump(); }
    // Roofs collect snow too, and the generator's heat thins it on roofs it can reach.
    for b in 5 {
        roof_snow[b] = clamp(roof_snow[b] + fall * 1.2 - roof_melt[b], 0.0, 1.3);
    }
    tick += 1;
    if recording && tick % SNAP_EVERY == 0 && tick / SNAP_EVERY < SNAPS && !aiming { save_snap(tick / SNAP_EVERY); }
}

// Pack the depth map into the texture's bytes: the coarse part of each depth in red and the
// fine part in green, which keeps shallow ripples smooth. Blue says where there is snow, with
// the edges softened over a few cells so the bare patch round the generator comes out round.
fn upload_map() {
    for y in 100 {
        for x in 160 {
            let i = y * 160 + x;
            let depth = clamp((snow[i] as f64) / 1.2, 0.0, 1.0) * 255.0;
            let coarse = floor(depth);
            var snowy = 0.0;
            for dy in 3 {
                for dx in 3 {
                    let n = min(max(y + dy - 1, 0), 99) * 160 + min(max(x + dx - 1, 0), 159);
                    let weight = (if dx == 1 { 2.0 } else { 1.0 }) * (if dy == 1 { 2.0 } else { 1.0 });
                    if snow[n] > 0.02 { snowy += weight; }
                }
            }
            pixels[i * 4] = coarse as u8;
            pixels[i * 4 + 1] = ((depth - coarse) * 255.0 + 0.5) as u8;
            pixels[i * 4 + 2] = (snowy * 255.0 / 16.0 + 0.5) as u8;
            pixels[i * 4 + 3] = 255;
        }
    }
    gfx::update_texture(depth_map, pixels[..]);
}

// Unproject a pointer through the same perspective camera used for drawing.
// Intersect it with successively lower layers until it enters the snow.
fn pick_ground(px: f64, py: f64, yaw: f64, pitch: f64, distance: f64, relief: bool) {
    let x = (px-80.0)/50.0*0.32;
    let y = (50.0-py)/50.0*0.32;
    let dy = sin(pitch)-y*cos(pitch);
    if dy <= 0.0 { return; }
    for i in 25 {
        let h = 4.8-i*0.2;
        let t = (6+distance*sin(pitch)-h)/dy;
        let z = distance*cos(pitch)-t*(cos(pitch)+y*sin(pitch));
        aim_x = 80 + x*t*cos(yaw)+z*sin(yaw);
        aim_y = 50 - x*t*sin(yaw)+z*cos(yaw);
        if relief && h <= snow_at(aim_x, aim_y)*SNOWH { break; }
    }
}

fn draw_city(vp: gfx::mat4, walkers: float4[16], relief: f32, shadow: f32) {
    gfx::bind_texture(gfx::VERTEX, 0, mesh, linear_sampler);
    gfx::bind_texture(gfx::VERTEX, 1, depth_map, linear_sampler);
    gfx::uniforms(gfx::VERTEX, 0, View {
        vp, float4 { CITY_VERTS as f32, WORKER_VERTS as f32, shadow, relief }, walkers,
    });
    gfx::draw(CITY_VERTS + 16 * WORKER_VERTS + GROUND_VERTS);
}

export "snow-depth" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    let amount = number_control("snowfall", 1.0);
    let radius = number_control("heat", 13.0);
    let follow = number_control("follow", 1.0);
    let sloped = toggle("slope");
    let yaw = number_control("orbit", 16.0)*PI/180.0 + 0.18*sin(time*0.18);
    let pitch = 0.77 + 0.06*cos(time*0.15);
    let distance = 144.0;
    if !ready {
        let solid_desc = gfx::PipelineDesc { depth_test: true, depth_write: true, .. };
        city = gfx::pipeline(CITY_VS, CITY_FS, solid_desc);
        shadows = gfx::pipeline(CITY_VS, SHADOW_FS, solid_desc);
        weather = gfx::pipeline(WEATHER_VS, WEATHER_FS, gfx::PipelineDesc {
            depth_test: true, depth_write: false, blend: gfx::BLEND_ALPHA, ..
        });
        finish = screen_shader(LANTERN_FS);
        depth_map = gfx::texture2d(160, 100);
        linear_sampler = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        shadow_sampler = gfx::shadow_sampler();
        mesh = gfx::texture2d(2048, MESH_ROWS*3);
        scene = gfx::texture2d(1152, 720, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        zbuffer = gfx::depth_target(1152, 720);
        sunlight = gfx::depth_target(1536, 1536);
        build_statics();
        ready = true;
        heat_radius = -1;
    }
    if !resident { resident = gpu_upload_art(mesh.id, "meshes/caldera.png"); }
    if !resident { return; }
    if abs(radius - heat_radius) > 0.01 { build_heat(radius); }

    if hover {
        let lx = aim_x;
        let ly = aim_y;
        pick_ground(px, py, yaw, pitch, distance, sloped);
        let dx = aim_x - lx;
        let dy = aim_y - ly;
        let len = hypot(dx, dy);
        if aiming && len > 0.3 && len < 30 {
            aim_hx = 0.7 * aim_hx + 0.3 * dx / len;
            aim_hy = 0.7 * aim_hy + 0.3 * dy / len;
            let n = max(hypot(aim_hx, aim_hy), 0.01);
            aim_hx = aim_hx / n;
            aim_hy = aim_hy / n;
        }
    }
    aiming = hover && aim_x >= 0 && aim_x < 160 && aim_y >= 0 && aim_y < 100;

    // Follow the timeline: start over when it loops or jumps back, and catch up when it jumps ahead.
    let target = time % LOOP;
    let fall = 0.0008 * amount;
    // A control that changes the rules makes the old copies wrong.
    if amount != last_amount || radius != last_radius || follow != last_follow { snap_clear(); }
    last_amount = amount;
    last_radius = radius;
    last_follow = follow;
    if !built {
        build_world(fall, follow);
    } else if target < tick * STEP - 0.05 {
        // Jumped back: restore the latest snapshot at or before the target, if there is one.
        var found = -1;
        let first = min(floor(target / (SNAP_EVERY * STEP)) as i64, SNAPS - 1);
        for j in SNAPS {
            if first - j >= 0 && found < 0 && snap_have[first - j] > 0 { found = first - j; }
        }
        if found >= 0 { load_snap(found); } else { build_world(fall, follow); }
    }
    let behind = floor((target - tick * STEP) / STEP) as i64;
    let cap = if dt == 0 { 2000 } else { 90 };
    for n in min(behind, cap) { world_step(fall, follow); }

    upload_map();
    var walkers = [float4 { 0.0, 0.0, 0.0, 0.0 }; 16];
    for i in PEOPLE {
        let stride = if wmove[i] > 0 { sin(wphase[i]) * (1.0 - 0.42*wade[i]) } else { 0.0 };
        walkers[i] = float4 { (wx[i]-80) as f32, (wy[i]-50) as f32, wface[i] as f32, stride as f32 };
    }
    let eye = float3 { (distance*cos(pitch)*sin(yaw)) as f32, (6+distance*sin(pitch)) as f32,
                       (distance*cos(pitch)*cos(yaw)) as f32 };
    let view = gfx::look_at(eye, float3 { 0.0, 6.0, 0.0 }, float3 { 0.0, 1.0, 0.0 });
    let vp = gfx::mul(gfx::perspective(0.6194059, 1.6, 2.0, 420.0), view);
    let relief = if sloped { 1.0 as f32 } else { 0.0 as f32 };

    // From the sun, draw only depth. From the eye, compare each visible point with it.
    gfx::begin_pass(gfx::Texture { 0 }, sunlight, float4 { 0.0, 0.0, 0.0, 0.0 });
    gfx::bind(shadows);
    draw_city(vp, walkers, relief, 1.0);
    gfx::end_pass();
    gfx::begin_pass(scene, zbuffer, float4 { 0.6, 0.7, 0.81, 0.0 });
    gfx::bind(city);
    gfx::bind_texture(gfx::FRAGMENT, 0, depth_map, linear_sampler);
    gfx::bind_texture(gfx::FRAGMENT, 1, sunlight, shadow_sampler);
    gfx::uniforms(gfx::FRAGMENT, 0, Weather {
        float4 { eye.x, eye.y, eye.z, 1.0 },
        float4 { time as f32, radius as f32, relief, amount as f32 },
        float4 { roof_snow[0] as f32, roof_snow[1] as f32, roof_snow[2] as f32, roof_snow[3] as f32 },
        float4 { roof_snow[4] as f32, 0.0, 0.0, 0.0 },
    });
    draw_city(vp, walkers, relief, 0.0);
    gfx::bind(weather);
    gfx::uniforms(gfx::VERTEX, 0, Wind {
        vp, float4 { time as f32, clamp(radius/13.0,0.0,1.0) as f32, 0.0, 0.0 },
        float4 { cos(yaw) as f32, 0.0, (-sin(yaw)) as f32, 0.0 },
    });
    gfx::draw((265 + (amount*1500) as i64)*6);
    gfx::end_pass();

    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(finish);
    gfx::bind_texture(gfx::FRAGMENT, 0, scene, linear_sampler);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
