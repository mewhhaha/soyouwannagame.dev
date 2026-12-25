namespace snow_depth_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let LOOP = 60.0;        // the settlement starts over every minute
let STEP = 1.0 / 30.0;  // the snow rules run 30 times a second, whatever the frame rate
let PRE = 720;          // the world runs 24 seconds before the lesson starts, so the first frame has trails
let N = 160;            // the map is N by N cells
let AREA = 25600;
let CELL = 0.75;        // and one cell is this wide in the world
let MID = 80.0;         // the generator stands in the middle
let PEOPLE = 30;
let NODES = 18;
let SNOWH = 3.2;        // a snow depth of 1 comes up to a worker's chest
let DEEPEST = 1.4;      // the map's bytes run from 0 to this depth
// scripts/landscapes.py packs the static city and one articulated worker into
// a lossless mesh texture. The ground is generated fresh from the snow map.
let TOWER_VERTS = 20496;
let CITY_VERTS = 142962;
let WORKER_VERTS = 2424;
let MESH_ROWS = 71;
let GROUND_VERTS = AREA * 6;

let CITY_VS = embed_shader("vert", """
    #version 450
    layout(set=0, binding=0) uniform sampler2D mesh;
    layout(set=0, binding=1) uniform sampler2D heights;
    layout(set=1, binding=0) uniform Camera {
        mat4 vp;
        vec4 counts;     // tower vertices, city vertices, vertices per worker, relief
        vec4 part;       // 0 city, 1 workers, 2 ground. Then 0 the eye, 1 the moon, 2 the furnace
        vec4 walkers[32]; // x, z, heading and stride
        vec4 gait[32];    // where they are in the step, how far they lean
    };
    layout(location=0) out vec3 world;
    layout(location=1) out vec3 albedo;
    layout(location=2) flat out int kind;

    float snow(vec2 p) {
        return dot(textureLod(heights,p/120.0+0.5,0.0).rg,vec2(1.0,1.0/255.0))*4.48*counts.w;
    }
    // Turn a point in the plane of the walk (up, forward) round a joint.
    vec2 swing(vec2 p, float joint, float a) {
        p.x-=joint;
        return vec2(cos(a)*p.x+sin(a)*p.y,cos(a)*p.y-sin(a)*p.x)+vec2(joint,0);
    }

    void main() {
        int id = gl_VertexIndex;
        if (part.x>1.5) {
            // Two triangles for every cell of the map. The outside row
            // stretches out under the distant houses.
            int cell = id/6;
            int k = id%6;
            vec2 p = vec2(cell%160,cell/160) - 80.0
                   + vec2(k==1||k==2||k==4 ? 1:0, k==2||k==4||k==5 ? 1:0);
            p = p*.75 + step(79.5,abs(p))*sign(p)*40.0;
            world = vec3(p.x,snow(p),p.y);
            albedo = vec3(1);
            kind = 15;
        } else {
            int stride = int(counts.z);
            bool person = part.x>.5;
            int v = person ? int(counts.y)+id%stride : id;
            ivec2 at = ivec2(v%2048,v/2048);
            ivec2 row = ivec2(0,textureSize(mesh,0).y/3);
            vec3 code = round(texelFetch(mesh,at,0).rgb*255.0)*256.0
                      + round(texelFetch(mesh,at+row,0).rgb*255.0);
            kind = int(code.y)/4096;
            world = vec3(code.x/128.0-256.0,mod(code.y,4096.0)/32.0-32.0,code.z/128.0-256.0);
            albedo = texelFetch(mesh,at+row*2,0).rgb;
            if (person) {
                int who = id/stride;
                vec4 w = walkers[who], g = gait[who];
                bool left = kind==5||kind==8;
                float beat = g.x + (left ? 0.0 : 3.14159);
                if (kind==5||kind==6) {
                    // The knee folds while the leg comes forward, then
                    // the whole leg swings from the hip.
                    if (world.y<1.05) world.yz = swing(world.yz,1.05,-w.w*(.25+1.05*max(0.0,cos(beat))));
                    world.yz = swing(world.yz,2.0,.58*w.w*sin(beat)+.16*g.y*max(0.0,cos(beat)));
                } else {
                    if (kind>=8&&kind<=10) world.yz = swing(world.yz,3.1,(kind==8?-.62:-.2)*w.w*sin(beat));
                    // Deep snow makes them bend into it.
                    float back = smoothstep(1.2,3.2,world.y);
                    world.yz = swing(world.yz,1.6,g.y*back);
                    world.x += .09*w.w*sin(g.x)*back;
                }
                bool lantern = who%2==0;
                if ((kind==10&&!lantern)||(kind==11&&lantern)) world = vec3(0,1.8,0);
                if (kind==12||kind==8||kind==9) {
                    int dye = who%5;
                    albedo *= dye==0 ? vec3(.36,.27,.22) : dye==1 ? vec3(.22,.27,.36)
                            : dye==2 ? vec3(.42,.21,.16) : dye==3 ? vec3(.27,.29,.27) : vec3(.40,.34,.27);
                }
                kind = albedo.r>.95&&albedo.b<.5 ? 1:0;
                world.xz = mat2(sin(w.z),-cos(w.z),cos(w.z),sin(w.z))*world.xz+w.xy;
                world.y += max(0.0,snow(w.xy)-.55)+.1*abs(cos(g.x))*w.w;
            }
        }
        if (part.y<.5) {
            gl_Position = vp*vec4(world,1);
        } else if (part.y<1.5) {
            // Orthographic projection along the moonlight.
            vec3 light = normalize(vec3(-.66,.52,-.54));
            vec3 side = normalize(vec3(.54,0,-.66));
            gl_Position = vec4(vec2(dot(world,side),dot(world,cross(light,side)))/100.0,.5-dot(world,light)/320.0,1);
        } else {
            // The furnace looks straight down from its crown with a very wide
            // lens. Leave the tower out, or it would shade the whole city.
            float d = 29.0-world.y;
            gl_Position = part.x<.5&&id<int(counts.x) ? vec4(0,0,2,1)
                        : vec4(world.xz/2.8,32.0*(d-1.0)/31.0,d);
        }
    }
    """);

let SHADOW_FS = embed_shader("frag", """
    #version 450
    layout(location=0) out vec4 color;
    void main(){color=vec4(0);}
    """);

// Once a frame, turn the depth map into light: which way every bit of snow
// faces, and whether a bank stands between it and the furnace or the moon.
let RELIEF_FS = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D heights;
    layout(set=3,binding=0) uniform Shape { vec4 relief; };
    float at(vec2 q) { return dot(texture(heights,q).rg,vec2(1.,1./255.))*4.48; }
    // A smooth curve through the cells, from four filtered reads.
    float smoothed(vec2 q) {
        vec2 g=q*160.-.5,f=fract(g); g-=f;
        vec2 f2=f*f,f3=f2*f;
        vec2 w0=(1.-3.*f+3.*f2-f3)/6.,w1=(4.-6.*f2+3.*f3)/6.,w3=f3/6.,w2=1.-w0-w1-w3;
        vec2 a=w0+w1,b=w2+w3;
        vec2 u=(g-.5+w1/a)/160.,v=(g+1.5+w3/b)/160.;
        return (at(u)*a.x+at(vec2(v.x,u.y))*b.x)*a.y+(at(vec2(u.x,v.y))*a.x+at(v)*b.x)*b.y;
    }
    float open(vec2 q, float h, vec2 dir, float slope, float jitter) {
        float hidden=0.;
        for(int i=0;i<9;i++) {
            float t=.35+(float(i)+jitter)*.72;
            hidden=max(hidden,(at(q+dir*t/120.)-h-.1-slope*t)/(.16+.09*t));
        }
        return 1.-smoothstep(0.,1.,hidden);
    }
    void main() {
        vec2 p=(uv-.5)*120.;
        float e=.42/120.;
        float h=smoothed(uv);
        vec2 slope=vec2(smoothed(uv-vec2(e,0))-smoothed(uv+vec2(e,0)),
                        smoothed(uv-vec2(0,e))-smoothed(uv+vec2(0,e)))*relief.x;
        vec3 n=normalize(vec3(slope.x,.84,slope.y));
        float r=max(length(p),.5);
        float jitter=fract(52.98*fract(dot(floor(uv*512.),vec2(.0671,.00584))));
        float fire=open(uv,h,-p/r,(29.-h)/r,jitter);
        float moon=open(uv,h,normalize(vec2(-.66,-.54)),.61,jitter);
        color=vec4(n.xz*.5+.5,mix(vec2(1),vec2(fire,moon),relief.x));
    }
    """);

let CITY_FS = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 world;
    layout(location=1) in vec3 albedo;
    layout(location=2) flat in int kind;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D heights;
    layout(set=2,binding=1) uniform sampler2D shape;
    layout(set=2,binding=2) uniform sampler2DShadow moonCity;
    layout(set=2,binding=3) uniform sampler2DShadow moonPeople;
    layout(set=2,binding=4) uniform sampler2DShadow fireCity;
    layout(set=2,binding=5) uniform sampler2DShadow firePeople;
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
    // Four filtered depth comparisons, spread out to soften the edge.
    float soft(sampler2DShadow map, vec3 q, float s) {
        return .25*(texture(map,q+vec3(s,s*.4,0))+texture(map,q+vec3(-s*.4,s,0))
                   +texture(map,q+vec3(-s,-s*.4,0))+texture(map,q+vec3(s*.4,-s,0)));
    }
    void main() {
        vec2 p=world.xz;
        float h=world.y, r=length(p);
        vec3 ray=eye.xyz-world;
        float reach=length(ray);
        vec3 view=ray/reach;
        vec3 n=normalize(cross(dFdx(world),dFdy(world)));
        if(dot(n,view)<0.) n=-n;
        vec4 map=texture(heights,p/120.+.5);
        float inside=1.-smoothstep(56.,60.,max(abs(p.x),abs(p.y)));
        float burn=smoothstep(0.,16.,settings.y);
        float flicker=.94+.06*sin(settings.x*7.)*cos(settings.x*11.3);
        float glow=0.;
        vec3 base=albedo;
        float metal=kind==4 ? .7 : .04, gloss=22.;
        float powder=0.;
        float shut=1., clouded=1., occlusion=1.;
        float grit=hash(floor((p+vec2(.72,.41)*h)*7.));
        if(kind==15) {
            vec4 lit=mix(vec4(.5,.5,1.,1.),texture(shape,p/120.+.5),inside);
            float deep=dot(map.rg,vec2(1.,1./255.))*4.48;
            powder=smoothstep(.02,.4,deep)*map.b;
            n.xz=lit.xy*2.-1.;
            // Broken lumps on the banks, a fine crust everywhere else.
            float broken=smoothstep(.08,.5,length(n.xz));
            vec2 lump=vec2(noise2(p*2.7),noise2(p*2.7+41.))-.5;
            lump+=(noise2(p*6.1)-.5)*vec2(.6,-.6);
            n.xz+=lump*(.1+.27*broken)*powder*settings.z;
            n=normalize(vec3(n.xz,sqrt(max(.04,1.-min(.96,dot(n.xz,n.xz))))).xzy);
            shut=lit.z; clouded=lit.w;
            // Boots leave packed, dirty snow on the floor of a trench.
            float packed=1.-smoothstep(.25,1.5,deep);
            vec3 white=mix(vec3(.80,.88,.98),vec3(.50,.54,.62)*(.8+.35*noise2(p*3.1)),packed);
            white*=.93+.09*noise2(p*.4);
            float angle=atan(p.y,p.x);
            float seam=min(abs(fract(.36*r)-.5),abs(fract(angle*24./6.28318)-.5)*6.28318*r/24.);
            vec3 iron=vec3(.17,.165,.18)*(.5+.5*smoothstep(0.,.09,seam)+.18*grit);
            float slit=(1.-smoothstep(.16,.42,abs(r-12.6)))*smoothstep(0.,.5,sin(angle*48.));
            glow=slit*burn*(1.-powder);
            base=mix(iron,white,powder);
            // Melted ground is wet.
            float wet=(1.-powder)*(.4+.6*smoothstep(.3,.7,noise2(p*.6)));
            metal=mix(1.5*wet,.05,powder); gloss=mix(60.,14.,powder);
            occlusion=mix(1.,.72,packed*powder*settings.z);
        } else if(kind==3) {
            powder=1.;
            n=normalize(n+vec3(noise2(p*1.1)-.5,0,noise2(p*1.1+31.)-.5)*.28);
            if(r>21.&&r<41.&&h>8.) {
                int slot=int(floor(atan(p.x,-p.y)/1.047198+6.5))%6;
                float amount=slot<3 ? roofs[slot] : slot==4 ? roofs.w : north.x;
                powder=smoothstep(.05,.5,amount+.25*(noise2(p*.9)-.5));
            }
            base=mix(vec3(.21,.18,.18)*(.8+.4*step(.5,fract(h*1.6))),vec3(.80,.88,.98),powder);
        } else if(kind==7) {
            base*=.8+.35*noise2(vec2(atan(p.x,p.y)*34.,h*.35));
            metal=.35; gloss=30.;
        } else if(kind==1) {
            glow=smoothstep(.5,.97,base.r)*(.72+.38*noise2(vec2(p.x+p.y,h*.7)*.9));
        } else if(kind==2) {
            float lick=noise2(vec2(atan(p.x,p.y)*7.,h*.6-settings.x*3.))*.6
                      +noise2(vec2(p.x+p.y,h*1.7-settings.x*6.))*.4;
            if(r<6.3&&h>24.) lick=.35+.8*noise2(p*.9+vec2(0,settings.x*2.))*smoothstep(6.6,1.,r)+.25;
            glow=burn*flicker*(.45+.85*lick);
            base=vec3(.11,.09,.09);
        }

        // The moon, low and cold, through one shadow map for the city and one for the crowd.
        vec3 l=normalize(vec3(-.66,.52,-.54)), side=normalize(vec3(.54,0,-.66));
        vec3 q=vec3(.5+vec2(dot(world,side),dot(world,cross(l,side)))/100.*vec2(.5,-.5),.5-dot(world,l)/320.-.0016);
        float moon=soft(moonCity,q,.0007)*texture(moonPeople,q)*clouded;
        // The furnace is the main light. Its map was drawn looking down from the crown.
        vec3 toFire=vec3(0,29.-h,0)-vec3(p.x,0,p.y);
        float away=length(toFire);
        toFire/=away;
        float d=29.-h-.42;
        float flame=1.;
        if(d>1.2&&r<78.) {
            vec3 f=vec3(.5+p/(2.8*d)*vec2(.5,-.5),32.*(d-1.)/(31.*d));
            flame=soft(fireCity,f,.0011+.00002*r)*mix(1.,texture(firePeople,f),.85);
        }
        float power=burn*flicker*1.75/(1.+pow(away/(19.+.5*settings.y),2.));
        float wrap=powder>.5 ? .16 : 0.;
        float warm=max(0.,(dot(n,toFire)+wrap)/(1.+wrap))*flame*shut*power;
        // Tower walls face away from their own crown, so the fire doors light them.
        if(kind!=15&&r<18.) warm=max(warm,burn*flicker*.5*(1.-smoothstep(9.,18.,r))*(.35+.65*noise2(vec2(atan(p.x,p.y)*8.,h*.5))));
        float cold=max(0.,dot(n,l))*moon;

        // Eyes and cameras adjust to the fire, so the blue drops back where it is bright.
        vec3 sky=mix(vec3(.08,.115,.20),vec3(.20,.29,.46),n.y*.5+.5)*(1.-.62*min(1.,warm*1.3));
        vec3 fireTint=mix(vec3(1.,.42,.11),vec3(1.,.60,.25),clamp(power,0.,1.));
        vec3 col=base*(sky*occlusion+vec3(.40,.53,.78)*cold+fireTint*warm*1.75);
        // Light that sinks into a bank comes out blue.
        col+=vec3(.0,.035,.075)*powder*(1.-n.y);
        float lamp=map.a*inside*max(0.,1.-h*.11)*(.55+.45*max(0.,n.y));
        lamp+=exp(-pow((r-64.)/2.6,2.))*smoothstep(.35,.8,noise2(vec2(atan(p.x,p.y)*11.,2.)))*max(0.,1.-h*.13)*.75;
        col+=(base+.05)*vec3(1.,.50,.17)*lamp*1.25;
        float specFire=pow(max(0.,dot(n,normalize(toFire+view))),gloss)*flame*shut*power;
        float specMoon=pow(max(0.,dot(n,normalize(l+view))),gloss)*moon;
        // On wet ground a full moon glint would look like leftover snow, so keep it faint.
        col+=(fireTint*specFire+vec3(.45,.6,.85)*specMoon*(kind==15 ? .09 : .5))*metal;
        if(kind==15) {
            // A few crystals catch the light as the camera moves.
            vec2 cell=floor(p*6.);
            float star=step(.975,hash(cell))*smoothstep(.32,.05,length(p*6.-cell-.5))*pow(.5+.5*sin(hash(cell+7.)*40.+dot(view.xz,vec2(60.,47.))),24.);
            col+=star*powder*(fireTint*warm*.9+vec3(.5,.65,.9)*cold);
        }
        col*=.93+.1*grit;
        vec3 hot=mix(vec3(.95,.27,.04),vec3(1.35,.86,.40),clamp(glow*1.15-.2,0.,1.));
        col=mix(col,hot,clamp(glow,0.,1.));

        // Frozen air. It hides the far wall, and glows where the ray passes the fire.
        float haze=1.-exp(-max(0.,reach-72.)*.0085-smoothstep(64.,120.,r)*.5);
        vec3 air=mix(vec3(.12,.175,.285),vec3(.17,.23,.35),clamp(h/60.,0.,1.));
        col=mix(col,air,haze*(1.-.6*clamp(glow,0.,1.)));
        vec3 o=eye.xyz-vec3(0,21,0);
        float along=-dot(view,o);
        float miss=sqrt(max(0.,dot(o,o)-along*along))+5.;
        float scatter=(atan((reach-along)/miss)+atan(along/miss))/miss;
        col+=vec3(1.,.45,.15)*scatter*burn*flicker*.62;
        col=1.-exp(-col*1.6);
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
        vec3 pos, up=vec3(0,1,0);
        vec2 size;
        float a=random(i), b=random(i+174.43), c=random(i+61.19);
        if(i<70.) {
            // Smoke from the crown, lit from below and torn away by the wind.
            float f=fract(t*.13+i/70.);
            pos=vec3(f*f*46.+f*(a-.5)*17.,25.+f*42.,f*(b-.5)*17.-f*f*9.);
            size=vec2(3.6+f*13.)*(.8+.4*c);
            tint=vec4(mix(vec3(.13,.155,.21),vec3(1.,.42,.10),wind.y*exp(-f*6.5)),
                      smoothstep(0.,.07,f)*pow(1.-f,1.4)*.36*(.25+.75*wind.y));
        } else if(i<190.) {
            // Two chimneys on every hall.
            int j=int(i)-70, stack=j/12;
            float angle=radians(vec3[5](vec3(0),vec3(60),vec3(120),vec3(240),vec3(300))[stack/2].x);
            vec2 turn=vec2(cos(angle),sin(angle));
            float lx=stack%2==0?5.85:-2.65;
            vec3 source=vec3(31.*turn.y+turn.x*lx+2.*turn.y,stack%2==1&&(stack/2)%2==1?12.:15.4,
                             -31.*turn.x+turn.y*lx-2.*turn.x);
            float f=fract(t*.17+float(j)/12.+a*.03);
            pos=source+vec3(f*f*17.+f*(a-.5)*3.,f*11.,f*(b-.5)*3.-f*f*3.);
            size=vec2(.8+f*4.2);
            tint=vec4(vec3(.23,.27,.35),smoothstep(0.,.08,f)*(1.-f)*.34);
        } else if(i<250.) {
            // Tongues of flame in the open crown.
            float f=fract(t*(.8+.5*c)+a), turn=b*6.283;
            pos=vec3(cos(turn)*4.4*sqrt(c)*(1.-.5*f)+f*f*2.6,23.7+f*5.6,sin(turn)*4.4*sqrt(c)*(1.-.5*f));
            size=vec2(1.5,2.3)*(1.-.62*f);
            tint=vec4(1.,mix(.72,.24,f),mix(.27,.03,f),wind.y*smoothstep(0.,.15,f)*(1.-f)*.62);
        } else if(i<430.) {
            float f=fract(t*(.16+c*.2)+a);
            pos=vec3((b-.5)*8.+f*f*38.+sin(t*2.+a*40.)*f*2.,25.+f*34.,(c-.5)*8.+cos(t*1.7+b*40.)*f*2.5-f*f*8.);
            size=vec2(.13,.2);
            tint=vec4(1.,.62-.3*f,.16,wind.y*(1.-f));
        } else if(i<520.) {
            // Loose snow skims across the ground in sheets.
            float f=fract(t*(.05+.05*a)+b);
            float z=(c-.5)*120.;
            pos=vec3(f*150.-75.,1.3+1.4*a,z-f*14.);
            up=vec3(0,.62,-.5); size=vec2(6.+7.*b,1.4+1.2*a);
            float r=length(pos.xz);
            tint=vec4(mix(vec3(.45,.57,.76),vec3(.98,.60,.33),wind.y*exp(-r*.035)),
                      sin(f*3.14159)*.105*smoothstep(13.,24.,r)*wind.z);
        } else {
            vec3 fly=vec3(11.+a*7.,-(7.+c*5.),-3.);
            pos=vec3(mod(a*170.+t*fly.x+sin(t+b*58.),170.)-85.,mod(100.*b+t*fly.y,72.),
                     mod(c*170.+t*fly.z,170.)-85.);
            // A streak, drawn along the way the flake travels.
            up=fly*.055; size=vec2(.075,.6)*(.6+.8*b);
            tint=vec4(mix(vec3(.72,.82,.97),vec3(1.,.68,.36),wind.y*exp(-length(pos-vec3(0,20,0))*.06)),.62);
        }
        gl_Position=vp*vec4(pos+right.xyz*local.x*size.x+up*local.y*size.y,1.);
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

// Bloom. Shrink the glowing parts, blur them one way and then the other.
let BLOOM_FS = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D source;
    layout(set=3,binding=0) uniform Blur { vec4 dir; };
    vec3 bright(vec2 q) {
        vec4 s=texture(source,q);
        return dir.z>.5 ? s.rgb*s.a : s.rgb;
    }
    void main() {
        vec3 sum=bright(uv)*.16;
        for(int i=1;i<7;i++) {
            float k=float(i);
            float w=.16*exp(-k*k*.075);
            sum+=(bright(uv+dir.xy*k*1.5)+bright(uv-dir.xy*k*1.5))*w;
        }
        color=vec4(sum*.92,1.);
    }
    """);

let LANTERN_FS = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D scene;
    layout(set=2,binding=1) uniform sampler2D bloom;
    void main() {
        vec3 col=texture(scene,uv).rgb+texture(bloom,uv).rgb*vec3(.85,.66,.5);
        // Frost creeps in from the corners.
        vec2 c=uv-.5;
        col*=1.06-.95*dot(c,c);
        col=mix(vec3(dot(col,vec3(.3,.55,.15))),col,1.08);
        // A little noise keeps the dark air from showing bands.
        col+=(fract(52.98*fract(dot(gl_FragCoord.xy,vec2(.0671,.00584))))-.5)/200.;
        color=vec4(col,1.);
    }
    """);

struct View { vp: gfx::mat4, counts: float4, part: float4, walkers: float4[32], gait: float4[32] }
// Too big for the stack, so there is one, and it stays here.
var view = View {
    gfx::mat4_identity, float4 { 0.0, 0.0, 0.0, 0.0 }, float4 { 0.0, 0.0, 0.0, 0.0 },
    [float4 { 0.0, 0.0, 0.0, 0.0 }; 32], [float4 { 0.0, 0.0, 0.0, 0.0 }; 32],
};
struct Weather { eye: float4, settings: float4, roofs: float4, north: float4 }
struct Wind { vp: gfx::mat4, wind: float4, right: float4 }
var city = gfx::Pipeline { 0 };
var shadows = gfx::Pipeline { 0 };
var weather = gfx::Pipeline { 0 };
var shaping = gfx::Pipeline { 0 };
var blooming = gfx::Pipeline { 0 };
var finish = gfx::Pipeline { 0 };
var depth_map = gfx::Texture { 0 };
var mesh = gfx::Texture { 0 };
var shape = gfx::Texture { 0 };
// The city never moves, so its two shadow maps are drawn once. The crowd gets its own pair.
var moon_city = gfx::Texture { 0 };
var moon_people = gfx::Texture { 0 };
var fire_city = gfx::Texture { 0 };
var fire_people = gfx::Texture { 0 };
var scene = gfx::Texture { 0 };
var zbuffer = gfx::Texture { 0 };
var bloom_a = gfx::Texture { 0 };
var bloom_b = gfx::Texture { 0 };
var linear_sampler = gfx::Sampler { 0 };
var shadow_sampler = gfx::Sampler { 0 };
var resident = false;

// The map: one number per ground cell. 0 is bare ground, 1 is a full layer of snow.
var snow: f32[25600] = [0.0; 25600];
var heat: f32[25600] = [0.0; 25600];   // how much depth the generator melts from each cell per step
var solid: u8[25600] = [0; 25600];     // 1 where a building, the generator or a pile stands
var lay: u8[25600] = [0; 25600];       // how deep the snow settles where nobody has walked, in 200ths: the drifts
var cap: f32[25600] = [0.0; 25600];    // the same, thinned toward the generator: snow settles up to this depth
var near: u8[25600] = [0; 25600];      // 1 within a cell or so of one: people keep out
var pixels: u8[102400] = [0; 102400];    // the map packed as RGBA, ready to upload as a texture
var lamps: u8[25600] = [0; 25600];  // lamplight that never moves: doors, tents and lamp posts
var light: u8[25600] = [0; 25600];  // the same, plus the lanterns people carry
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
var wx: f64[30] = [0.0; 30];
var wy: f64[30] = [0.0; 30];
var wface: f64[30] = [0.0; 30];     // the direction they are heading, in radians
var wwant: f64[30] = [0.0; 30];     // the direction they have chosen; they turn toward it
var wgoal: f64[30] = [0.0; 30];     // node number they are walking to
var wwait: f64[30] = [0.0; 30];     // seconds left to stand still
var wbase: f64[30] = [9.0; 30];    // speed on bare ground
var warr: f64[30] = [3.0; 30];      // how close counts as arrived
var wade: f64[30] = [0.0; 30];      // how deep the snow is that they are pushing through, smoothed
var wphase: f64[30] = [0.0; 30];    // stride cycle, for the swing of the arms and legs
var wmove: f64[30] = [0.0; 30];     // 1 while walking
var wstuck: f64[30] = [0.0; 30];    // ticks spent blocked by a building
var lastx: f64[30] = [0.0; 30];     // where they stood one tick ago, so frames in between can blend
var lasty: f64[30] = [0.0; 30];
var lastf: f64[30] = [0.0; 30];
var lastp: f64[30] = [0.0; 30];
var pace: f64[30] = [0.0; 30];      // eases the arms and legs in and out of a walk

fn rnd() -> f64 {
    seed = (seed * 1103515245 + 12345) % 2147483648;
    return ((seed / 65536) % 32768) / 32768.0;
}

// Places on the map are easiest to give as a distance from the generator and an angle round it.
// Angle 0 is the far side, and 180 is the wide street that faces the camera.
fn round_x(r: f64, degrees: f64) -> f64 { return MID + r / CELL * sin(degrees * PI / 180.0); }
fn round_y(r: f64, degrees: f64) -> f64 { return MID - r / CELL * cos(degrees * PI / 180.0); }
fn hall_angle(b: i64) -> f64 { let v = [0.0, 60.0, 120.0, 240.0, 300.0]; return v[b]; }
fn site_angle(n: i64) -> f64 { return 30.0 + 60.0 * n; }

// Where a trip can start or end: the doors of the five halls, six warm spots by the generator,
// the six work sites (coal, timber and steel), and the brazier in the wide street.
fn node_x(n: i64) -> f64 {
    if n == 17 { return MID; }
    if n < 5 { return round_x(21.5, hall_angle(n)); }
    if n < 11 { return round_x(16.5, site_angle(n - 5)); }
    return round_x(42.5, site_angle(n - 11));
}
fn node_y(n: i64) -> f64 {
    if n == 17 { return round_y(33.0, 180.0); }
    if n < 5 { return round_y(21.5, hall_angle(n)); }
    if n < 11 { return round_y(16.5, site_angle(n - 5)); }
    return round_y(42.5, site_angle(n - 11));
}

// What stands at a spot: 0 nothing, 1 to 5 a hall, 6 the generator, 7 a work site, 8 a tent.
// `room` grows everything by that many cells.
fn kind_at(x: f64, y: f64, room: f64) -> i64 {
    let from = hypot(x - MID, y - MID) * CELL;
    if from < 11 + room * CELL { return 6; }
    if from < 22 { return 0; }
    for b in 5 {
        let a = hall_angle(b) * PI / 180.0;
        // Along the front of the hall, and out from the generator.
        let across = ((x - MID) * cos(a) + (y - MID) * sin(a)) * CELL;
        let out = ((x - MID) * sin(a) - (y - MID) * cos(a)) * CELL;
        if abs(across) < 8.8 + room * CELL && abs(out - 31) < 5.0 + room * CELL { return 1 + b; }
        if abs(abs(across) - 6.2) < 5.2 + room * CELL && abs(out - 49) < 4.2 + room * CELL { return 8; }
    }
    if hypot(x - MID, y - round_y(36.0, 180.0)) < 1.0 + room { return 7; }
    for n in 6 {
        if hypot(x - round_x(51.0, site_angle(n)), y - round_y(51.0, site_angle(n))) * CELL < 5.4 + room * CELL { return 7; }
    }
    return 0;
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
// long ridges across the wind, plus the drifts and hollows round the halls and work sites.
fn drift(x: f64, y: f64) -> f64 {
    var d = 0.94;
    let ph = x * 0.2 + 2.4 * sin(y * 0.045 + 1.0) + 1.1 * sin(y * 0.12 + x * 0.015);
    let env = 0.5 + 0.5 * sin(y * 0.04 + x * 0.018 + 2.0);
    d += 0.075 * (0.35 + env) * (sin(ph) + 0.4 * sin(2 * ph + 0.9));
    for b in 5 {
        let a = hall_angle(b) * PI / 180.0;
        let hw = (abs(cos(a)) * 8.8 + abs(sin(a)) * 5.0) / CELL;
        let hd = (abs(sin(a)) * 8.8 + abs(cos(a)) * 5.0) / CELL;
        d += drift_obstacle(x - round_x(31.0, hall_angle(b)), y - round_y(31.0, hall_angle(b)), hw, hd);
    }
    for n in 6 { d += drift_obstacle(x - round_x(51.0, site_angle(n)), y - round_y(51.0, site_angle(n)), 5.5, 5.5); }
    return clamp(d, 0.4, 1.22);
}

// Add a pool of lamplight to a map, r cells wide. The brightest lamp wins, so pools never burn out.
fn shine(map: u8[:], cx: f64, cy: f64, r: f64, power: f64) {
    for y in max(floor(cy - r) as i64, 0)..min(ceil(cy + r) as i64, N) {
        for x in max(floor(cx - r) as i64, 0)..min(ceil(cx + r) as i64, N) {
            let q = 1 - hypot(x + 0.5 - cx, y + 0.5 - cy) / r;
            if q > 0 {
                let i = y * N + x;
                let old = map[i] / 255.0;
                let add = power * q * q;
                map[i] = (min(old + add * (1 - old * 0.6), 1.0) * 255) as u8;
            }
        }
    }
}

// Initialise building footprints, wind drifts and lamps.
fn build_statics() {
    for y in N {
        for x in N {
            let i = y * N + x;
            solid[i] = (if kind_at(x + 0.5, y + 0.5, 0.0) > 0 { 1 } else { 0 }) as u8;
            near[i] = (if kind_at(x + 0.5, y + 0.5, 1.3) > 0 { 1 } else { 0 }) as u8;
            lay[i] = (drift(x + 0.5, y + 0.5) * 200) as u8;
        }
    }
    for b in 5 {
        let a = hall_angle(b);
        shine(lamps[..], round_x(23.5, a), round_y(23.5, a), 8.5, 1.0);
        for k in 2 {
            let turn = a + (k * 2 - 1) * 8.2;
            shine(lamps[..], round_x(42.5, turn), round_y(42.5, turn), 7.0, 0.75);
        }
    }
    for n in 6 {
        for k in 2 {
            let turn = site_angle(n) + (k * 2 - 1) * 7.8;
            shine(lamps[..], round_x(47.0, turn), round_y(47.0, turn), 9.5, 0.85);
        }
    }
    shine(lamps[..], MID, round_y(36.0, 180.0), 15.0, 1.0);
    for n in 8 { shine(lamps[..], round_x(17.0, 15.0 + 45.0 * n), round_y(17.0, 15.0 + 45.0 * n), 6.0, 0.5); }
}

// Heat: the generator melts snow within `radius`, and less and less beyond it.
fn build_heat(radius: f64) {
    let reach = 0.5 * radius + 2.0;
    for y in N {
        for x in N {
            let i = y * N + x;
            // A ragged edge: the melt runs further along some rays than others.
            let angle = atan2(y + 0.5 - MID, x + 0.5 - MID);
            let d = hypot(x + 0.5 - MID, y + 0.5 - MID) * CELL + 0.7 * sin(angle * 5 + 1) + 0.4 * sin(angle * 13);
            let t = if radius > 0 { clamp(1 - (d - radius) / reach, 0.0, 1.0) } else { 0.0 };
            var h = 0.05 * t * t;
            // A small heater at every door keeps the doorstep clear.
            for n in 5 {
                let dd = hypot(x + 0.5 - node_x(n), y + 0.5 - node_y(n));
                h = max(h, 0.002 * clamp(1 - dd / 5.0, 0.0, 1.0));
            }
            // The brazier in the street melts a hollow of its own.
            let fire = clamp(1.3 - hypot(x + 0.5 - MID, y + 0.5 - round_y(36.0, 180.0)) / 8.5, 0.0, 1.0);
            h = max(h, 0.004 * fire);
            heat[i] = h as f32;
            // Snow settles thinner and thinner toward the generator: slush, then a wet bare patch.
            cap[i] = (lay[i] / 200.0 * (1 - smoothstep(0.03, 0.62, t)) * (1 - 0.8 * fire)) as f32;
        }
    }
    let t = if radius > 0 { clamp(1 - (28 - radius) / reach, 0.0, 1.0) } else { 0.0 };
    for b in 5 { roof_melt[b] = 0.0016 * t * (0.8 + 0.1 * b); }
    heat_radius = radius;
}

// ---- People: choosing a goal, and the way there ----

fn angle_diff(a: f64, b: f64) -> f64 {
    var d = (a - b) % TAU;
    if d > PI { d = d - TAU; }
    if d < -PI { d = d + TAU; }
    return d;
}

// Where to go next: mostly out to a site to work, then back in to warm up or go home.
// Many stop at the brazier on the way, and go on from there to the two sites beside the wide street.
fn next_goal(i: i64) -> i64 {
    let r = rnd();
    let from = wgoal[i] as i64;
    var g = 0;
    if from != 17 && r < 0.3 { g = 17; }
    else if from == 17 && r < 0.65 { g = 13 + floor(rnd() * 2) as i64; }
    else if from < 11 && r < 0.8 {
        // One of the three nearest sites.
        let side = if from < 5 { floor(hall_angle(from) / 60.0) as i64 } else { from - 5 };
        g = 11 + (side + 5 + floor(rnd() * 2.6) as i64) % 6;
    }
    else if from >= 11 && from < 17 && r < 0.65 { g = 5 + from - 11; }
    else { g = i % 5; }
    if g == from { g = 5 + (i + tick) % 6; }
    return g;
}

fn snow_at(x: f64, y: f64) -> f64 {
    let cx = clamp(floor(x), 0.0, N - 1.0) as i64;
    let cy = clamp(floor(y), 0.0, N - 1.0) as i64;
    return snow[cy * N + cx] as f64;
}

fn blocked_at(x: f64, y: f64) -> bool {
    let cx = floor(x) as i64;
    let cy = floor(y) as i64;
    if hypot(x - MID, y - MID) > 76 { return true; }
    return near[cy * N + cx] > 0;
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
    let x1 = min(ceil(cx + reach) as i64, N - 1);
    let y0 = max(floor(cy - reach) as i64, 0);
    let y1 = min(ceil(cy + reach) as i64, N - 1);
    var removed = 0.0;
    var side_total = 0.0;
    var ahead_total = 0.0;
    for y in y0..y1 + 1 {
        for x in x0..x1 + 1 {
            let i = y * N + x;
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
            let i = y * N + x;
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
    for y in N {
        for x in N - 1 { settle(y * N + x, y * N + x + 1); }
    }
    for y in N - 1 {
        for x in N { settle(y * N + x, y * N + x + N); }
    }
}

// One tick for one person.
fn walk(i: i64, follow: f64) {
    wmove[i] = 0;
    lastx[i] = wx[i];
    lasty[i] = wy[i];
    lastf[i] = wface[i];
    lastp[i] = wphase[i];
    if wwait[i] > 0 {
        wwait[i] = wwait[i] - STEP;
        return;
    }
    let gx = node_x(wgoal[i] as i64);
    let gy = node_y(wgoal[i] as i64);
    if hypot(gx - wx[i], gy - wy[i]) < warr[i] {
        // Arrived. Stand for a while, then pick the next goal.
        let g = wgoal[i] as i64;
        wwait[i] = if g >= 11 { 1.0 + 2.5 * rnd() } else if g >= 5 { 1 + 2 * rnd() } else { 0.5 + 1.5 * rnd() };
        wgoal[i] = next_goal(i);
        return;
    }
    if (tick + i) % 3 == 0 { steer(i, follow); }
    wface[i] = wface[i] + clamp(angle_diff(wwant[i], wface[i]), -0.14, 0.14);
    let hx = cos(wface[i]);
    let hy = sin(wface[i]);
    // Wading: the deeper the snow under and just ahead of them, the slower they go.
    let deep = min(1.0, 0.5 * (snow_at(wx[i], wy[i]) + snow_at(wx[i] + hx * 2, wy[i] + hy * 2)));
    let speed = wbase[i] * (1 - 0.55 * deep);
    // Nobody walks through anybody else. Close by, they shuffle apart.
    var sx = 0.0;
    var sy = 0.0;
    for j in PEOPLE {
        let dx = wx[i] - wx[j];
        let dy = wy[i] - wy[j];
        let gap = hypot(dx, dy);
        if j != i && gap < 2.6 {
            let push = 5.0 * (1 - gap / 2.6) / max(gap, 0.1);
            sx += dx * push;
            sy += dy * push;
        }
    }
    let nx = wx[i] + (hx * speed + sx) * STEP;
    let ny = wy[i] + (hy * speed + sy) * STEP;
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
    wphase[i] = (wphase[i] + speed * STEP * 1.25) % TAU;
    // How deep the snow they are pushing through is (before they plough it), for the picture.
    wade[i] = wade[i] + (snow_at(wx[i] + hx * 2.5, wy[i] + hy * 2.5) - wade[i]) * 0.2;
    plough(wx[i], wy[i], hx, hy, 1.75, min(0.9, 1.3 * speed * STEP));
}

// ---- Snapshots ----

// Jumping back in time would mean simulating again from the start. Instead the whole simulation
// state (the snow map, roof snow, every person, the random seed) is copied every 12 seconds as it
// runs. A jump back restores the latest copy at or before the target and catches up from there.
// The rules are deterministic, so the frame you reach is the same as the one you played through.
let SNAPS = 5;
let SNAP_EVERY = 360;      // ticks: 12 seconds
let SNAP_SIZE = 400;       // numbers per snapshot besides the snow map
var snap_snow: f32[128000] = [0.0; 128000];
var snap_data: f64[2000] = [0.0; 2000];
var snap_have: u8[5] = [0; 5];
var recording = false;
var last_amount = -1.0;
var last_radius = -1.0;
var last_follow = -1.0;

fn snap_clear() {
    for k in SNAPS { snap_have[k] = 0; }
}

fn save_snap(k: i64) {
    for i in AREA { snap_snow[k * AREA + i] = snow[i]; }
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

// After a jump there is no earlier tick to blend from.
fn stand_still(i: i64) {
    lastx[i] = wx[i];
    lasty[i] = wy[i];
    lastf[i] = wface[i];
    lastp[i] = wphase[i];
    pace[i] = wmove[i];
}

fn load_snap(k: i64) {
    for i in AREA { snow[i] = snap_snow[k * AREA + i]; }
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
        stand_still(i);
    }
    tick = k * SNAP_EVERY;
}

fn build_world(fall: f64, follow: f64) {
    seed = 11;
    tick = 0;
    built = true;
    for y in N {
        for x in N {
            let i = y * N + x;
            snow[i] = cap[i];
        }
    }
    for b in 5 { roof_snow[b] = 0.7 + 0.05 * b; }
    for i in PEOPLE {
        let n = i * 7 % NODES;
        wx[i] = node_x(n) + (rnd() - 0.5) * 3;
        wy[i] = node_y(n) + 0.5 + rnd() * 2;
        wgoal[i] = n;
        wgoal[i] = next_goal(i);
        wface[i] = atan2(node_y(wgoal[i] as i64) - wy[i], node_x(wgoal[i] as i64) - wx[i]);
        wwant[i] = wface[i];
        wwait[i] = 0.25 * i + rnd();    // people leave one after another, not all at once
        wbase[i] = 8 + 2.5 * rnd();
        warr[i] = 2.6 + 1.6 * rnd();
        wade[i] = 1.0;
        wphase[i] = 0;
        wmove[i] = 0;
        wstuck[i] = 0;
        stand_still(i);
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
    for i in AREA {
        if solid[i] > 0 {
            snow[i] = 0.0;
        } else {
            var v = snow[i] as f64;
            // New snow settles up to the drift surface; anything higher slowly settles down to it.
            let c = cap[i] as f64;
            if v < c { v = min(c, v + fall); } else if v > c { v = max(c, v - 0.0004); }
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
// Alpha holds the lamplight.
fn upload_map(blend: f64) {
    for i in AREA { light[i] = lamps[i]; }
    for i in PEOPLE {
        if i % 2 == 0 {
            // The lantern hangs from the right hand, a little ahead.
            let x = lerp(lastx[i], wx[i], blend) + 1.6 * cos(wface[i] + 0.7);
            let y = lerp(lasty[i], wy[i], blend) + 1.6 * sin(wface[i] + 0.7);
            shine(light[..], x, y, 7.0, 0.95);
        }
    }
    for y in N {
        for x in N {
            let i = y * N + x;
            // Under a building the snow just carries on, so no gap opens along its walls.
            let deep = (if solid[i] > 0 { cap[i] * 0.8 } else { snow[i] }) as f64;
            let depth = clamp(deep / DEEPEST, 0.0, 1.0) * 255.0;
            let coarse = floor(depth);
            var snowy = 0.0;
            for dy in 3 {
                for dx in 3 {
                    let n = min(max(y + dy - 1, 0), N - 1) * N + min(max(x + dx - 1, 0), N - 1);
                    let weight = (if dx == 1 { 2.0 } else { 1.0 }) * (if dy == 1 { 2.0 } else { 1.0 });
                    if (if solid[n] > 0 { cap[n] } else { snow[n] }) > 0.02 { snowy += weight; }
                }
            }
            pixels[i * 4] = coarse as u8;
            pixels[i * 4 + 1] = ((depth - coarse) * 255.0 + 0.5) as u8;
            pixels[i * 4 + 2] = (snowy * 255.0 / 16.0 + 0.5) as u8;
            pixels[i * 4 + 3] = light[i];
        }
    }
    gfx::update_texture(depth_map, pixels[..]);
}

// Unproject a pointer through the same perspective camera used for drawing.
// Intersect it with successively lower layers until it enters the snow.
fn pick_ground(px: f64, py: f64, yaw: f64, pitch: f64, distance: f64, relief: bool) {
    let x = (px-80.0)/50.0*LENS;
    let y = (50.0-py)/50.0*LENS;
    let dy = sin(pitch)-y*cos(pitch);
    if dy <= 0.0 { return; }
    for i in 25 {
        let h = 4.8-i*0.2;
        let t = (LOOK+distance*sin(pitch)-h)/dy;
        let z = distance*cos(pitch)-t*(cos(pitch)+y*sin(pitch));
        aim_x = MID + (x*t*cos(yaw)+z*sin(yaw))/CELL;
        aim_y = MID + (z*cos(yaw)-x*t*sin(yaw))/CELL;
        if relief && h <= snow_at(aim_x, aim_y)*SNOWH { break; }
    }
}

let LOOK = 1.5;     // the camera looks at a point this high up the generator
let LENS = 0.31;    // half the height of the view, one unit away

// part 0 is the city, 1 the crowd and 2 the ground. from 0 is the eye, 1 the moon and 2 the furnace.
fn draw_part(part: i64, from: i64) {
    view.part = float4 { part as f32, from as f32, 0.0, 0.0 };
    gfx::uniforms(gfx::VERTEX, 0, view);
    gfx::bind_texture(gfx::VERTEX, 0, mesh, linear_sampler);
    gfx::bind_texture(gfx::VERTEX, 1, depth_map, linear_sampler);
    gfx::draw(if part == 0 { CITY_VERTS } else if part == 1 { PEOPLE * WORKER_VERTS } else { GROUND_VERTS });
}

fn draw_shadows(target: gfx::Texture, part: i64, from: i64) {
    gfx::begin_pass(gfx::Texture { 0 }, target, float4 { 0.0, 0.0, 0.0, 0.0 });
    gfx::bind(shadows);
    draw_part(part, from);
    gfx::end_pass();
}

fn blur(from: gfx::Texture, to: gfx::Texture, x: f64, y: f64, first: f64) {
    gfx::begin_pass(to, gfx::Texture { 0 }, float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(blooming);
    gfx::bind_texture(gfx::FRAGMENT, 0, from, linear_sampler);
    gfx::uniforms(gfx::FRAGMENT, 0, float4 { x as f32, y as f32, first as f32, 0.0 });
    gfx::draw(3);
    gfx::end_pass();
}

export "snow-depth" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    let amount = number_control("snowfall", 1.0);
    let radius = number_control("heat", 13.0);
    let follow = number_control("follow", 1.0);
    let sloped = toggle("slope");
    let yaw = number_control("orbit", 16.0)*PI/180.0 + 0.16*sin(time*0.16);
    let pitch = 0.60 + 0.04*cos(time*0.13);
    let distance = 102.0;
    if !ready {
        let solid_desc = gfx::PipelineDesc { depth_test: true, depth_write: true, .. };
        city = gfx::pipeline(CITY_VS, CITY_FS, solid_desc);
        shadows = gfx::pipeline(CITY_VS, SHADOW_FS, solid_desc);
        weather = gfx::pipeline(WEATHER_VS, WEATHER_FS, gfx::PipelineDesc {
            depth_test: true, depth_write: false, blend: gfx::BLEND_ALPHA, ..
        });
        shaping = screen_shader(RELIEF_FS);
        blooming = screen_shader(BLOOM_FS);
        finish = screen_shader(LANTERN_FS);
        depth_map = gfx::texture2d(N, N);
        linear_sampler = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
        shadow_sampler = gfx::shadow_sampler();
        mesh = gfx::texture2d(2048, MESH_ROWS*3);
        scene = gfx::texture2d(1152, 720, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        zbuffer = gfx::depth_target(1152, 720);
        shape = gfx::texture2d(512, 512, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        bloom_a = gfx::texture2d(240, 150, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        bloom_b = gfx::texture2d(240, 150, gfx::RGBA8, gfx::SAMPLED | gfx::COLOR_TARGET);
        moon_city = gfx::depth_target(2048, 2048);
        moon_people = gfx::depth_target(1024, 1024);
        fire_city = gfx::depth_target(1536, 1536);
        fire_people = gfx::depth_target(1280, 1280);
        build_statics();
        ready = true;
        heat_radius = -1;
    }
    if !resident {
        if !gpu_upload_art(mesh.id, "meshes/caldera.png") { return; }
        resident = true;
        view.counts = float4 { TOWER_VERTS as f32, CITY_VERTS as f32, WORKER_VERTS as f32, 1.0 };
        draw_shadows(moon_city, 0, 1);
        draw_shadows(fire_city, 0, 2);
    }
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
    aiming = hover && aim_x >= 0 && aim_x < N && aim_y >= 0 && aim_y < N;

    // Follow the timeline: start over when it loops or jumps back, and catch up when it jumps ahead.
    let target = time % LOOP;
    let fall = 0.0005 * amount;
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

    // Frames land between two ticks. Draw everyone part of the way from the last one to this one.
    let blend = clamp((target - (tick - 1) * STEP) / STEP - 1, 0.0, 1.0);
    upload_map(blend);
    let relief = if sloped { 1.0 } else { 0.0 };
    view.counts.w = relief as f32;
    for i in PEOPLE {
        pace[i] = pace[i] + (wmove[i] - pace[i]) * min(1.0, dt * 9);
        let face = lastf[i] + angle_diff(wface[i], lastf[i]) * blend;
        let phase = lastp[i] + angle_diff(wphase[i], lastp[i]) * blend;
        view.walkers[i] = float4 {
            ((lerp(lastx[i], wx[i], blend) - MID) * CELL) as f32,
            ((lerp(lasty[i], wy[i], blend) - MID) * CELL) as f32,
            face as f32, (pace[i] * (1.0 - 0.25*wade[i])) as f32,
        };
        view.gait[i] = float4 { phase as f32, (0.06 + pace[i] * (0.08 + 0.3*wade[i])) as f32, 0.0, 0.0 };
    }
    let eye = float3 { (distance*cos(pitch)*sin(yaw)) as f32, (LOOK+distance*sin(pitch)) as f32,
                       (distance*cos(pitch)*cos(yaw)) as f32 };
    let camera = gfx::look_at(eye, float3 { 0.0, LOOK as f32, 0.0 }, float3 { 0.0, 1.0, 0.0 });
    view.vp = gfx::mul(gfx::perspective((2*atan(LENS)) as f32, 1.6, 2.0, 420.0), camera);

    // The crowd's shadows, from the moon and from the furnace, then the lie of the snow.
    draw_shadows(moon_people, 1, 1);
    draw_shadows(fire_people, 1, 2);
    gfx::begin_pass(shape, gfx::Texture { 0 }, float4 { 0.5, 0.5, 1.0, 1.0 });
    gfx::bind(shaping);
    gfx::bind_texture(gfx::FRAGMENT, 0, depth_map, linear_sampler);
    gfx::uniforms(gfx::FRAGMENT, 0, float4 { relief as f32, 0.0, 0.0, 0.0 });
    gfx::draw(3);
    gfx::end_pass();

    // From the eye, compare each visible point with the shadow maps.
    gfx::begin_pass(scene, zbuffer, float4 { 0.17, 0.23, 0.34, 0.0 });
    gfx::bind(city);
    gfx::bind_texture(gfx::FRAGMENT, 0, depth_map, linear_sampler);
    gfx::bind_texture(gfx::FRAGMENT, 1, shape, linear_sampler);
    gfx::bind_texture(gfx::FRAGMENT, 2, moon_city, shadow_sampler);
    gfx::bind_texture(gfx::FRAGMENT, 3, moon_people, shadow_sampler);
    gfx::bind_texture(gfx::FRAGMENT, 4, fire_city, shadow_sampler);
    gfx::bind_texture(gfx::FRAGMENT, 5, fire_people, shadow_sampler);
    gfx::uniforms(gfx::FRAGMENT, 0, Weather {
        float4 { eye.x, eye.y, eye.z, 1.0 },
        float4 { time as f32, radius as f32, relief as f32, amount as f32 },
        float4 { roof_snow[0] as f32, roof_snow[1] as f32, roof_snow[2] as f32, roof_snow[3] as f32 },
        float4 { roof_snow[4] as f32, 0.0, 0.0, 0.0 },
    });
    for part in 3 { draw_part(part, 0); }
    gfx::bind(weather);
    gfx::uniforms(gfx::VERTEX, 0, Wind {
        view.vp, float4 { time as f32, clamp(radius/13.0,0.0,1.0) as f32, min(amount, 1.3) as f32, 0.0 },
        float4 { cos(yaw) as f32, 0.0, (-sin(yaw)) as f32, 0.0 },
    });
    gfx::draw((520 + (amount*1700) as i64)*6);
    gfx::end_pass();

    blur(scene, bloom_a, 1.0/240, 0.0, 1.0);
    blur(bloom_a, bloom_b, 0.0, 1.0/150, 0.0);
    gfx::begin_screen(float4 { 0.0, 0.0, 0.0, 1.0 });
    gfx::bind(finish);
    gfx::bind_texture(gfx::FRAGMENT, 0, scene, linear_sampler);
    gfx::bind_texture(gfx::FRAGMENT, 1, bloom_b, linear_sampler);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
