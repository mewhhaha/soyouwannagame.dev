namespace brook;
import std;
import stage;
import gfx;
import math;
import binary;
import vec;

// The three reaches use the same world coordinates. A texel is a quarter
// of a world unit. R and G store bed elevation, B the depth above it.
let W = 96;
let H = 72;
var heights: u8[27648] = [0; 27648];
var bed_dirty = false;
var flow_dirty = false;
var currents: u8[27648] = [0; 27648];

fn cell(i: i64, bed: f64, water: f64, u: f64, v: f64) {
    set_bed(i, bed, water);
    set_velocity(i, u, v);
}

fn set_bed(i: i64, bed: f64, water: f64) {
    let code = (clamp(bed+2, 0, 7.99)*8192) as i64;
    bed_dirty = true;
    heights[4*i] = (code/256) as u8;
    heights[4*i+1] = (code%256) as u8;
    heights[4*i+2] = (clamp(water*72, 0, 255)+0.5) as u8;
    heights[4*i+3] = 255;
}

fn set_velocity(i: i64, u: f64, v: f64) {
    flow_dirty = true;
    currents[4*i] = clamp(u*31+128, 1, 255) as u8;
    currents[4*i+1] = clamp(v*31+128, 1, 255) as u8;
    currents[4*i+3] = 255;
}

fn bank(x: f64, z: f64) -> f64 {
    return abs(x-0.48*sin(z*0.83))-3.36-0.24*cos(z*1.67);
}

fn bed_at(x: f64, z: f64) -> f64 {
    let h = bank(x, z);
    let gravel = 0.065*sin(x*3+z*2)+0.038*sin(z*6-x*5)+0.08*cos(4*x-z);
    return clamp(h*0.99, -0.98+0.14*cos(1.33*x+0.64*z), 0.38+0.18*h)+gravel;
}

// Orthographic camera. Invert it at a given elevation for pointer picking.
var yaw = 0.0;
var tilt = 0.0;
var span = 0.0;
var focus = 0.0;
fn camera(angle: f64, pitch: f64, width: f64, height: f64) {
    yaw = angle*PI/180;
    tilt = pitch;
    span = width;
    focus = height;
}

fn pick(px: f64, py: f64, h: f64) -> f64, f64 {
    let dx = (px-80)*span/160;
    let dz = ((py-50)*span/160+cos(tilt)*(h-focus))/sin(tilt);
    return dx*cos(yaw)+dz*sin(yaw), dz*cos(yaw)-dx*sin(yaw);
}

let LAND = embed_shader("vert", """
    #version 450
    layout(location=0) in vec4 hi;
    layout(location=1) in vec4 lo;
    layout(location=2) in vec4 dye;
    layout(set=0,binding=0) uniform sampler2D altitude;
    layout(set=1,binding=0) uniform View { mat4 vp; vec4 shot; vec4 object; vec4 poses[24]; vec4 gait[8]; };
    layout(location=0) out vec3 pos;
    layout(location=1) out vec3 pigment;
    layout(location=2) out vec3 shadeUV;
    layout(location=3) out vec3 rest;
    layout(location=4) flat out int kind;
    void main() {
        vec3 p=(hi.xyz*256.+lo.xyz)*(255./2048.)-16.;
        float t=shot.x;
        rest=p;
        kind=int(hi.w*255.+.5);
        pigment=dye.rgb;
        if(kind<=4){
            vec2 anchor=p.xz+(vec2(lo.w,dye.w)*255.-128.)/32.;
            vec4 field=textureLod(altitude,anchor/vec2(24.,18.)+.5,0.);
            p.y+=dot(field.rg,vec2(256.,1.))*(255./8192.)-2.;
            if(kind==3){
                float wind=sin(2.2*t+anchor.x+anchor.y*.7);
                p.x+=.107*rest.y*wind;
                if(shot.y==3.)p.xz+=rest.y*vec2(.19,.12)*sin(dot(p.xz,vec2(2.3,.81))-3.2*t);
            }
        } else if(kind==5){
            p.y+=.013*sin(2.6*t+p.z*2.+p.x);
        } else if(kind==6){
            p*=object.z;
            p.xz+=object.xy;
        } else if(kind>=60){
            vec4 rock=poses[kind-60];
            p*=rock.z;
            p.xz+=rock.xy;
        } else if(kind>=30){
            vec4 leaf=poses[kind-30];
            p.xz=mat2(leaf.zw,-leaf.w,leaf.z)*p.xz+leaf.xy;
            p.y+=.028+.014*sin(p.z*4.+t*3.);
        } else if(kind>=10){
            int id=kind%10;
            vec4 fish=poses[id];
            vec4 swim=gait[id];
            float flex=1.-smoothstep(-.78,.35,p.x);
            p.z+=flex*flex*.22*sin(swim.y+5.*p.x)*swim.z;
            if(kind>=20 && p.x<.3)p.y+=.042*swim.z*sin(swim.y)*abs(p.z)*3.;
            p*=swim.x;
            p.xz=mat2(fish.zw,-fish.w,fish.z)*p.xz+fish.xy;
            p.y+=swim.w;
        }
        pos=p;
        vec3 light=normalize(vec3(-.69,.99,-.48));
        vec3 axis=normalize(vec3(-.48,0.,.69));
        vec2 plane=vec2(dot(p,axis),dot(p,cross(light,axis)))/12.;
        float depth=.5-dot(light,p)/46.;
        shadeUV=vec3(.5+plane*vec2(.5,-.5),depth);
        gl_Position=shot.z>0.?vec4(plane,depth,1.):vp*vec4(p,1.);
    }
    """);

let DEPTH = embed_shader("frag", """
    #version 450
    layout(location=0) out vec4 color;
    void main(){color=vec4(0.);}
    """);

let SURFACE = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 pos;
    layout(location=1) in vec3 pigment;
    layout(location=2) in vec3 shadeUV;
    layout(location=3) in vec3 rest;
    layout(location=4) flat in int kind;
    layout(set=2,binding=0) uniform sampler2DShadow shadow;
    layout(set=2,binding=1) uniform sampler2D altitude;
    layout(set=3,binding=0) uniform Day {vec4 eye; vec4 shot; vec4 object; vec4 options; vec4 actors[8];};
    layout(location=0) out vec4 color;

    float hash(vec2 p){
        vec3 q=fract(p.xyx*vec3(.1031,.103,.0973));
        q+=dot(q,q.yzx+33.33);
        return fract((q.x+q.y)*q.z);
    }
    float noise(vec2 p) {
        vec2 u=fract(p),k=floor(p);
        u=u*u*(3.-2.*u);
        return mix(mix(hash(k),hash(k+vec2(1,0)),u.x),mix(hash(k+vec2(0,1)),hash(k+1.),u.x),u.y);
    }
    void main(){
        float t=shot.x;
        vec2 p=pos.xz;
        vec3 n=normalize(cross(dFdx(pos),dFdy(pos)));
        if(dot(n,eye.xyz)<0.)n=-n;
        vec3 sun=normalize(vec3(-.69,.99,-.48));
        float vis=0.;
        for(int i=-1;i<=1;i+=2)for(int j=-1;j<=1;j+=2)
            vis+=.25*texture(shadow,shadeUV+vec3(vec2(i,j)*.00047,-.00087));
        float nl=max(0.,dot(n,sun));
        float dapple=smoothstep(.36,.61,noise(p*.67+.033*t)+.18*noise(p*2.7+.13*sin(t)));
        vis*=.61+.39*dapple;
        vec3 c=pigment;
        vec4 field=texture(altitude,p/vec2(24.,18.)+.5);
        float bed=dot(field.rg,vec2(256.,1.))*(255./8192.)-2.;
        float wet=shot.y==2. ? bed+field.b*(255./72.)-pos.y : -pos.y;
        if(kind==1){
            float rough=noise(3.6*p)+.5*noise(13.*p)+.21*noise(34.*p);
            float slope=1.-n.y;
            if(shot.y==2.){
                vec2 texel=1./vec2(96.,72.);
                vec2 uv=p/vec2(24.,18.)+.5;
                vec2 decode=vec2(256.,1.)*(255./8192.);
                vec2 dx=texture(altitude,uv-vec2(texel.x,0.)).rg-texture(altitude,uv+vec2(texel.x,0.)).rg;
                vec2 dz=texture(altitude,uv-vec2(0.,texel.y)).rg-texture(altitude,uv+vec2(0.,texel.y)).rg;
                vec3 normal=normalize(vec3(dot(dx,decode),.5,dot(dz,decode)));
                slope=1.-normal.y;
                nl=max(0.,dot(normal,sun));
            }
            float land=shot.y==2. ? .47+min(.21,.12*pos.y)-3.4*field.b : pos.y;
            vec3 moss=mix(vec3(.14,.37,.22),vec3(.72,.76,.35),clamp(.17+rough*.5+.2*noise(p),0.,1.));
            vec3 sand=mix(vec3(.46,.31,.21),vec3(.95,.83,.57),rough*.76);
            c=mix(sand,moss,smoothstep(.04,.31,land+.24*(rough-.9)-.23*slope));
            if(shot.y==2.)c=mix(c,vec3(.54,.44,.38)*(.72+.29*rough),smoothstep(.13,.41,slope+.09*rough));
            if(shot.y==2.){
                float band=fract(pos.y*4.+.39*noise(1.34*p)+.31*p.y);
                float strata=smoothstep(.15,.43,slope);
                c*=1.+strata*(.26*band+.16*rough-.19);
                c+=vec3(.094,.057,.042)*strata;
            }
            if(shot.y==3.){
                float patchLight=noise(p*.81)+.17*rough;
                vec3 turf=mix(vec3(.16,.39,.188),vec3(.61,.74,.24),smoothstep(.17,1.08,patchLight));
                turf*=.84+.23*rough+.11*noise(p*vec2(117.,41.));
                c=mix(sand,turf,smoothstep(.04,.31,land+.23*(rough-.9)));
            }
            c*=.81+.25*rough;
        } else if(kind==2||kind==6||kind>=60){
            float seam=sin(21.*pos.y+6.*p.x+4.*p.y+noise(p*3.)*3.);
            c*=.84+.23*noise(p*7.+pos.y*3.)+.067*seam;
            c*=.64+.36*smoothstep(-.05,.25,rest.y);
        } else if(kind>=10 && kind<20){
            vec2 q=rest.xz*vec2(7.,11.)+float(kind)*3.735;
            float mark=noise(q)+.29*noise(q*1.62);
            vec3 red=kind%3==0?vec3(1.,.43,.018):vec3(1.,.099,.019);
            c=mix(c,red,smoothstep(.59,.64,mark));
            if(kind%2==0)c=mix(c,vec3(.084,.088,.128),smoothstep(.72,.79,noise(q*.76+2.)));
            c+=.066*smoothstep(.88,.97,cos(rest.x*111.+.85*cos(rest.z*86.)));
        }
        vec3 light=vec3(.44,.55,.72)*(.81+.24*n.y)+vec3(.82,.68,.44)*vis*nl;
        if(kind==4||kind==7)light+=vec3(.18,.115,.08);
        if(kind>=10 && kind<60)light=vec3(.75,.68,.67)+.48*nl;
        if(kind==3 || kind==5)light+=vec3(.21,.18,.063);
        c*=light;
        if(wet>.015 && kind<10){
            vec2 q=p*5.+sin(4.2*p.yx+.97*t)*.46;
            float caustic=sin(q.x+t*.63)+sin(q.y-t*1.1)+sin(q.x*.68+1.34*q.y+t);
            c+=vec3(.41,.44,.28)*vis*exp(-7.*abs(caustic))*.57;
        }
        color=vec4(c,kind>=10 && kind<30?.99:clamp(wet/4.,0.,.67));
    }
    """);

// The second surface uses the same grid as the riverbed. Drawing against
// the bed's depth prevents a refracted fish or a bank from bleeding over land.
let RIVER = embed_shader("vert", """
    #version 450
    layout(location=0) in vec4 hi;
    layout(location=1) in vec4 lo;
    // Retain dye in the shared 12-byte vertex stride even on the water.
    layout(location=2) in vec4 dye;
    layout(set=0,binding=0) uniform sampler2D altitude;
    layout(set=1,binding=0) uniform View { mat4 vp; vec4 shot; vec4 object; vec4 poses[24]; vec4 gait[8]; };
    layout(location=0) out vec3 world;
    layout(location=1) out vec4 clip;
    layout(location=2) out float depth;
    void main(){
        vec3 p=(hi.xyz*256.+lo.xyz)*(255./2048.)-16.;
        vec4 field=textureLod(altitude,p.xz/vec2(24.,18.)+.5,0.);
        float bed=dot(field.rg,vec2(256.,1.))*(255./8192.)-2.;
        depth=field.b*(255./72.);
        p.y=shot.y==2.?bed+depth:0.;
        if(shot.y!=2.)p.y+=.008*sin(p.x*3.+p.z*5.-3.*shot.x);
        world=p;
        clip=vp*vec4(p,1.);
        gl_Position=clip;
    }
    """);

let WATER = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 world;
    layout(location=1) in vec4 clip;
    layout(location=2) in float depth;
    layout(set=2,binding=0) uniform sampler2D scenery;
    layout(set=2,binding=1) uniform sampler2D zbuffer;
    layout(set=2,binding=2) uniform sampler2D current;
    layout(set=2,binding=3) uniform sampler2D wakeMap;
    layout(set=3,binding=0) uniform Day { vec4 eye; vec4 shot; vec4 object; vec4 options; vec4 actors[8]; };
    layout(location=0) out vec4 color;
    float hash(vec2 p){
        vec3 q=fract(p.xyx*vec3(.1031,.103,.0973));
        q+=dot(q,q.yzx+33.33);
        return fract((q.x+q.y)*q.z);
    }
    float noise(vec2 p) {
        vec2 u=fract(p),k=floor(p);
        u=u*u*(3.-2.*u);
        return mix(mix(hash(k),hash(k+vec2(1,0)),u.x),mix(hash(k+vec2(0,1)),hash(k+1.),u.x),u.y);
    }
    vec2 flow(vec2 p){return (texture(current,p/vec2(24.,18.)+.5).rg*255.-128.)/31.;}
    float foamAt(vec2 q){
        vec2 silk=q*vec2(12.,1.96)+.4*sin(q.yx*5.+q*2.4);
        return noise(silk)*.76+.24*noise(q*18.);
    }
    // XY is the tilt of each patch of water, Z is the bright, broken
    // crest. Blend all three channels together before lighting the water.
    vec3 stream(vec2 p){
        vec2 q=p*vec2(2.8,5.1);
        q+=.34*sin(p.yx*6.4+p*3.1)+.22*cos(p*13.4);
        vec2 slope=vec2(noise(q),noise(q+16.9))-.5;
        slope+=.25*(vec2(noise(2.9*q),noise(2.9*q+5.1))-.5);
        float crest=noise(p*vec2(2.1,14.)+.32*sin(q.yx))*.77+.23*noise(21.*p);
        return vec3(slope,crest);
    }
    float arrow(vec2 p){
        vec2 m=(floor(p/.80)+.5)*.8;
        vec2 v=flow(m);
        float len=length(v);
        if(len<.08)return 0.;
        vec2 unit=v/len;
        vec2 q=vec2(dot(p-m,unit),abs(dot(p-m,vec2(-unit.y,unit.x))));
        float h=min(.29,.06+.089*len);
        float line=max(abs(q.x)-h,q.y-.019);
        float head=max(abs(q.y+.86*(q.x-h))-.026,q.y-.112);
        return 1.-smoothstep(.0,.012,min(line,head));
    }
    void main(){
        vec2 uv=clip.xy/clip.w*vec2(.5,-.5)+.5;
        if(depth<.009 || texture(zbuffer,uv).r < clip.z/clip.w)discard;
        float t=shot.x;
        vec2 p=world.xz;
        vec2 velocity=flow(p);
        float speed=length(velocity);
        vec2 a=p;
        vec2 d=p-object.xy;
        bool valley=shot.y==2.;
        bool meadow=shot.y==3.;
        bool rapids=shot.y==1.;
        float rad=length(d);
        float obstruction=0.;
        // The stream coordinate is constant along a path around the rock.
        if(rapids){
            float k=object.z*object.z/max(dot(d,d),.0001);
            a=object.xy+d*vec2(1.-k,1.+k);
            obstruction=1.-smoothstep(.0,.54,abs(rad-object.z));
        }
        vec2 q=a;
        // Two offsets a half-cycle apart hide each reset. Sample both
        // layers in the local flow direction on the winding valley floor.
        float phase=fract(shot.w);
        vec2 shift=valley?velocity*.85:vec2(0.);
        if(!valley) q.y-=shot.w;
        vec2 facet=q*vec2(5.,2.8);
        vec2 slope;
        float froth;
        if(meadow){
            vec3 first=stream(p-velocity*object.x);
            vec3 second=stream(p-velocity*object.y);
            vec3 samplePair=mix(second,first,object.z);
            slope=samplePair.xy;
            froth=samplePair.z;
        } else {
            facet+=.41*sin(q.yx*6.2+t*.46)+.34*sin(q*8.2-t*.96);
            slope=vec2(noise(facet)-.5,noise(facet+5.73)-.5);
            slope+=.19*sin(facet*3.1+facet.yx*1.51+t*.41);
            froth=foamAt(q-shift*phase);
            if(valley)froth=mix(foamAt(q-shift*fract(phase+.5)),froth,1.-abs(phase*2.-1.));
        }
        vec3 cut=vec3(0.);
        if(options.z>.5){
            vec2 st=p*.1+.5;
            cut=(texture(wakeMap,st).rgb*255.-128.)/85.;
            cut*=1.-smoothstep(.46,.49,max(abs(st.x-.5),abs(st.y-.5)));
            slope+=cut.xy*.67;
            uv+=cut.xy*vec2(.007,-.009);
        }
        float light=noise(p*.73+.04*t);
        vec4 bed=texture(scenery,uv+slope*vec2(.008,.012)*smoothstep(.02,.57,depth)*(shot.y<.5?.34:.88));
        if(bed.a<.001)bed=texture(scenery,uv);
        float fish=smoothstep(.87,.98,bed.a);
        float distance=mix(max(.01,bed.a*4.),.058,fish);
        vec3 glass=valley?vec3(.04,.59,.77):vec3(.019,.54,.56);
        glass=mix(glass,vec3(.023,.22,.33),smoothstep(.16,1.42,distance));
        if(meadow)glass=mix(vec3(.018,.73,.68),vec3(.019,.234,.37),smoothstep(.03,1.45,distance));
        float absorption=valley?3.9:1.04;
        vec3 c=mix(glass,bed.rgb,exp(-distance*absorption*vec3(2.61,1.14,.91)));
        c*=.92+.19*light;
        float gloss=(1.-fish*.87)*(shot.y<.5?.6:1.);
        float sky=smoothstep(.49,.77,noise(p*.86+1.07*slope)+.19*noise(facet));
        c+=vec3(.34,.66,.82)*(.033+.24*sky)*(.54+light)*gloss;
        float shine=dot(slope-vec2(-.37,.37),slope-vec2(-.37,.37));
        c+=vec3(1.,.98,.71)*(.72*exp(-shine*290.)+.09*exp(-shine*34.))*gloss;
        if(shot.y<.5){
            float shadow=0.;
            for(int i=0;i<8;i++){
                vec4 f=actors[i];
                vec2 q=p-f.xy-vec2(.21,.32);
                vec2 spot=vec2(dot(q,f.zw),dot(q,vec2(-f.w,f.z)));
                shadow+=exp(-dot(spot*spot,vec2(4.,26.)));
            }
            c*=1.-.52*min(1.,shadow)*(1.-fish);
        }
        float shore=(1.-smoothstep(.02,.23,distance))*(1.-fish);
        float foam=shore*smoothstep(.23,.71,froth)*(valley?.59:.88);
        foam+=smoothstep(.68,.81,froth)*(.027+.23*min(speed,3.))*gloss;
        if(meadow){
            // Clear shallows, blue-green pools and a narrow line of
            // white water where the current hits each mossy outcrop.
            float rim=0.;
            for(int i=0;i<3;i++){
                vec3 stone=actors[i].xyz;
                vec2 delta=p-stone.xy;
                float r=length(delta)/stone.z;
                rim+=1.-smoothstep(.04,.39,abs(r-1.));
                c*=1.-.39*exp(-2.*length(delta/stone.z-vec2(.61,.42)));
            }
            float glimmer=smoothstep(.53,.81,froth);
            foam+=rim*(.17+.91*glimmer);
            foam+=.25*glimmer*smoothstep(.3,1.71,speed);
            c+=vec3(.24,.43,.45)*smoothstep(.64,.74,froth);
            if(options.y>.5)c=mix(c,vec3(.41+.21*velocity,.65),.74);
        }
        if(valley){
            foam+=smoothstep(.6,.81,froth)*min(1.,speed*.83);
        }
        if(rapids){
            float wake=smoothstep(.4,1.2,d.y/object.z)*(1.-smoothstep(.03,.61+.15*d.y,abs(d.x)))*exp(-.51*abs(d.y-object.z));
            foam+=smoothstep(.25,.73,froth)*(1.34*obstruction+1.36*wake)*min(1.,speed);
            if(options.x>.5){
                float thread=abs(fract(a.x*2.5)-.5);
                float pulse=smoothstep(.0,.32,fract(q.y*.81));
                c=mix(c,vec3(1.,.93,.48),.82*(1.-smoothstep(.02,.05,thread))*pulse);
            }
        }
        c=mix(c,vec3(.92,1.,.95),clamp(foam,0.,1.));
        if(options.z>.5){
            float lip=dot(cut.xy,vec2(.79,.61));
            float crest=smoothstep(.04,.69,abs(lip)+.48*length(cut.xy)+.42*cut.z);
            c*=1.-.27*smoothstep(.01,.78,-cut.z)*(1.-.69*fish);
            c=mix(c,vec3(.69,.97,1.),crest*(.41+.19*sign(lip))*(.73+.27*noise(p*14.)));
        }
        if(shot.y<.5 && object.w>0.){
            float ripple=abs(fract((rad-object.z)*2.95)-.5);
            c+=vec3(.84,.99,1.)*object.w*exp(-2.2*abs(rad-object.z))*(1.-smoothstep(.01,.097,ripple));
        }
        if(options.y>.5)c=mix(c*.63,vec3(1.,.97,.71),arrow(p));
        color=vec4(c,1.);
    }
    """);

let COPY = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D scenery;
    void main(){color=vec4(texture(scenery,uv).rgb,1.);}
    """);

struct View { vp: gfx::mat4, shot: float4, object: float4, poses: float4[24], gait: float4[8] }
struct Day { eye: float4, shot: float4, object: float4, options: float4, actors: float4[8] }
var poses = [float4 { 0, 0, 0, 0 }; 24];
var gait = [float4 { 0, 0, 0, 0 }; 8];
var mesh = gfx::Buffer { 0 };
var index = gfx::Buffer { 0 };
var count = 0;
var ground = gfx::Pipeline { 0 };
var shadow = gfx::Pipeline { 0 };
var water = gfx::Pipeline { 0 };
var copy = gfx::Pipeline { 0 };
var scene = gfx::Texture { 0 };
var depth = gfx::Texture { 0 };
var shade = gfx::Texture { 0 };
var alt = gfx::Texture { 0 };
var speed = gfx::Texture { 0 };
var wake_map = gfx::Texture { 0 };
fn upload_wake(side: i64, data: const u8[:]) {
    if wake_map.id == 0 { wake_map = gfx::texture2d(side, side); }
    gfx::update_texture(wake_map, data);
}
var linear = gfx::Sampler { 0 };
var nearest = gfx::Sampler { 0 };
var filter = gfx::Sampler { 0 };
let BLACK = float4 { 0, 0, 0, 1 };

// scripts/brook.py writes a little-endian vertex count, 12-byte
// vertices and 16-bit indices. Only the selected scene is downloaded.
fn begin(file: const u8[:]) -> bool {
    if !gpu_ready() { return false; }
    if count > 0 { return true; }
    let size = mesh_size(file);
    if size < 4 { return false; }
    var data: u8[>..] = [];
    data.resize(size, 0);
    read_mesh(file, data[..]);
    let n, _ = binary::read_u32le(data[..], 0);
    let at = 4+12*(n as i64);
    if at >= size || n < 6912 { return false; }
    mesh = gfx::vertex_buffer(data[4..at]);
    index = gfx::index_buffer(data[at..size]);
    var formats: u8[16] = [0; 16];
    for i in 3 { formats[i] = gfx::VERTEX_UBYTE4_NORM; }
    let solid = gfx::PipelineDesc { depth_test: true, depth_write: true, formats: formats, .. };
    ground = gfx::pipeline(LAND, SURFACE, solid);
    shadow = gfx::pipeline(LAND, DEPTH, solid);
    water = gfx::pipeline(RIVER, WATER, gfx::PipelineDesc { formats: formats, .. });
    copy = screen_shader(COPY);
    if ground.id == 0 || shadow.id == 0 || water.id == 0 || copy.id == 0 { gpu_complain(); return false; }
    scene = gfx::texture2d(1152, 720, gfx::RGBA8, gfx::SAMPLED|gfx::COLOR_TARGET);
    depth = gfx::depth_target(1152, 720);
    shade = gfx::depth_target(1536, 1536);
    alt = gfx::texture2d(W, H);
    speed = gfx::texture2d(W, H);
    linear = gfx::sampler(gfx::LINEAR, gfx::CLAMP);
    nearest = gfx::sampler(gfx::NEAREST, gfx::CLAMP);
    filter = gfx::shadow_sampler();
    count = (size-at)/2;
    return true;
}

fn stone(i: i64, x: f64, z: f64, radius: f64) {
    poses[i] = float4 { x as f32, z as f32, radius as f32, 0 };
}

fn leaf(i: i64, x: f64, z: f64, angle: f64) {
    poses[i] = float4 { x as f32, z as f32, cos(angle) as f32, sin(angle) as f32 };
}

fn actor(i: i64, x: f64, z: f64, angle: f64, size: f64, phase: f64, strength: f64, height: f64) {
    poses[i] = float4 { x as f32, z as f32, cos(angle) as f32, sin(angle) as f32 };
    gait[i] = float4 { size as f32, phase as f32, strength as f32, height as f32 };
}

fn draw_set(view: View, amount: i64) {
    gfx::bind_vertex_buffer(mesh);
    gfx::bind_index_buffer(index, 2, 0);
    gfx::uniforms(gfx::VERTEX, 0, view);
    gfx::bind_texture(gfx::VERTEX, 0, alt, linear);
    gfx::draw_indexed(amount);
}

fn render(mode: i64, t: f64, travel: f64, object: float4, options: float4) {
    if bed_dirty { gfx::update_texture(alt, heights[..]); bed_dirty = false; }
    if flow_dirty { gfx::update_texture(speed, currents[..]); flow_dirty = false; }
    let dir = float3 { (cos(tilt)*sin(yaw)) as f32, sin(tilt) as f32, (cos(tilt)*cos(yaw)) as f32 };
    let center = float3 { 0, focus as f32, 0 };
    let cam = gfx::look_at(center+dir*25, center, float3 { 0, 1, 0 });
    let size = (span/2) as f32;
    let vp = gfx::mul(gfx::ortho(-size, size, -size/1.6, size/1.6, 1, 54), cam);
    var view = View { vp, float4 { t as f32, mode as f32, 1, travel as f32 }, object, poses, gait };
    gfx::begin_pass(gfx::Texture { 0 }, shade, BLACK);
    gfx::bind(shadow);
    draw_set(view, count);
    gfx::end_pass();

    view.shot.z = 0;
    var actors = [float4 { 0, 0, 0, 0 }; 8];
    for i in 8 { actors[i] = poses[i]; }
    let day = Day { float4 { dir.x, dir.y, dir.z, 1 }, view.shot, object, options, actors };
    gfx::begin_pass(scene, depth, BLACK);
    gfx::bind(ground);
    gfx::uniforms(gfx::FRAGMENT, 0, day);
    gfx::bind_texture(gfx::FRAGMENT, 0, shade, filter);
    gfx::bind_texture(gfx::FRAGMENT, 1, alt, linear);
    draw_set(view, count);
    gfx::end_pass();

    gfx::begin_screen(BLACK);
    gfx::bind(copy);
    gfx::bind_texture(gfx::FRAGMENT, 0, scene, linear);
    gfx::draw(3);
    gfx::bind(water);
    gfx::uniforms(gfx::FRAGMENT, 0, day);
    gfx::bind_texture(gfx::FRAGMENT, 0, scene, linear);
    gfx::bind_texture(gfx::FRAGMENT, 1, depth, nearest);
    gfx::bind_texture(gfx::FRAGMENT, 2, speed, linear);
    gfx::bind_texture(gfx::FRAGMENT, 3, if wake_map.id > 0 { wake_map } else { speed }, linear);
    draw_set(view, (W-1)*(H-1)*6);
    gfx::end_pass();
    gpu_present();
}
