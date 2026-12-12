namespace dissolve_lesson;
import stage;
import std;
import binary;
import math;
import vec;
import gfx;

// Morrow Station. Start at burnField and the discard in SUIT below.
// The camera and the animation change the projection, never the noise.
let COURIER = embed_shader("vert", """
    #version 450
    layout(location=0) in vec4 hi;
    layout(location=1) in vec4 lo;
    layout(location=2) in vec4 direction;
    layout(location=3) in vec4 dye;
    layout(set=1,binding=0) uniform Rig { mat4 vp; vec4 clock; vec4 bone[45]; };
    layout(location=0) out vec3 rest;
    layout(location=1) out vec3 world;
    layout(location=2) out vec3 normal;
    layout(location=3) out vec4 paint;
    layout(location=4) flat out int kind;
    void main() {
        rest=((hi.xyz*256.+lo.xyz)*(255./128.)-256.)*.01;
        int j=int(hi.w*255.+.5)*3;
        mat3 turn=transpose(mat3(bone[j].xyz,bone[j+1].xyz,bone[j+2].xyz));
        world=turn*rest+vec3(bone[j].w,bone[j+1].w,bone[j+2].w);
        normal=turn*(2.*direction.xyz-1.);
        paint=dye;
        kind=int(lo.w*255.+.5);
        gl_Position=vp*vec4(world,1.);
    }
    """);

let SUIT = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 rest;
    layout(location=1) in vec3 world;
    layout(location=2) in vec3 normal;
    layout(location=3) in vec4 paint;
    layout(location=4) flat in int kind;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D sky;
    layout(set=3,binding=0) uniform Light { vec4 eye; vec4 burn; vec4 contact; };

    float hash(float x){
        x=fract(x*.1031); x*=x+33.33; x*=x+x;
        return fract(x);
    }
    float noise3(vec3 p) {
        vec3 u=fract(p);
        u=u*u*(3.-2.*u);
        float k=dot(floor(p),vec3(1.,57.,113.));
        vec4 a=vec4(hash(k),hash(k+1.),hash(k+57.),hash(k+58.));
        vec4 b=vec4(hash(k+113.),hash(k+114.),hash(k+170.),hash(k+171.));
        vec4 v=mix(a,b,u.z);
        return mix(mix(v.x,v.y,u.x),mix(v.z,v.w,u.x),u.y);
    }

    // Distance sets the direction of travel. Noise cuts holes in the front.
    // Fade the noise in over the first few cm so the shot always starts it.
    float burnField(vec3 point) {
        vec3 offset=point-vec3(0.,1.31,.2);
        float d=length(offset*vec3(1.,.72,.73));
        d*=1.-.24*smoothstep(.22,.34,abs(point.x));
        d+=.13*smoothstep(1.48,1.66,point.y);
        vec3 p=point*burn.z*2.35;
        float grain=.56*noise3(p)+.29*noise3(p*2.15+11.)+.15*noise3(p*5.7);
        // A second pass starts at the boots and reconstructs upward.
        if(eye.w>=4.2)return 1.07-.56*point.y+.21*(grain-.5);
        return d+smoothstep(.03,.24,d)*.48*(grain-.5);
    }

    vec3 glass(vec3 n,vec3 v,vec3 l) {
        vec3 r=reflect(-v,n);
        vec2 uv=vec2(.5+atan(r.x,r.z)*.153,.64-.49*r.y);
        vec3 reflected=texture(sky,clamp(uv,.001,.999)).rgb;
        float horizon=r.y+.14*r.x-.045;
        vec3 amber=vec3(.22,.083,.045)+vec3(1.,.47,.065)*pow(max(.0,1.-abs(horizon)),3.);
        vec3 c=amber*(.34+reflected.g*1.35);
        if(horizon<0.)c=mix(vec3(.054,.028,.051),c*.21,exp(5.*horizon));
        c+=vec3(.94,.46,.085)*exp(-72.*abs(horizon));
        c+=vec3(.86,.74,.5)*pow(max(0.,dot(r,l)),40.);
        c+=vec3(.31,.6,.77)*max(0.,r.y)*max(0.,r.y);
        c+=vec3(.24,.57,.76)*pow(1.-max(0.,dot(v,n)),2.);
        c+=vec3(1.,.72,.42)*smoothstep(.8,.95,reflected.r);
        c+=vec3(1.,.51,.1)*pow(max(0.,1.-abs(r.x+.46)*.84-abs(r.y-.23)*.38),5.);
        float arc=length((r.xy-vec2(.08,.84))*vec2(.9,1.6));
        c+=vec3(.84,.97,1.)*.45*exp(-136.*abs(arc-.54))*smoothstep(.18,.48,r.y);
        return c;
    }

    void main(){
        float field=burnField(rest);
        float remaining=field-burn.x;
        if(remaining<0.)discard;
        // Only a narrow strip on the surviving side emits light.
        float heat=burn.y>0.?1.-smoothstep(.0,burn.y,remaining):0.;
        vec3 n=normalize(normal),v=normalize(eye.xyz-world);
        vec3 l=normalize(vec3(-.84,.58,.29));
        float nl=dot(n,l);
        float rim=pow(1.-abs(dot(n,v)),3.);
        float ao=.21+.79*paint.a;
        vec3 albedo=paint.rgb;
        float dirt=noise3(rest*29.);
        albedo*=.91+.14*dirt;
        vec3 fill=vec3(.32,.4,.52)+vec3(.15,.16,.18)*n.y;
        vec3 c=albedo*(fill+vec3(.85,.76,.58)*max(0.,nl));
        float metallic=kind==2?1.:0.;
        c+=vec3(.51,.76,.98)*pow(max(0.,dot(n,normalize(vec3(.72,.49,-.41)))),4.)*(.44+metallic);
        c+=pow(max(0.,dot(n,normalize(l+v))),kind==2?52.:19.)*(kind==1?.038:.17+.59*metallic);
        c+=rim*vec3(.17,.34,.51)*(.7+.5*n.y);
        if(kind==1)c*=.945+.055*sin(1680.*rest.y+100.*rest.z);
        if(kind==3)c=glass(n,v,l);
        c*=ao*ao;
        if(kind==4)c=paint.rgb*1.48;
        c+=vec3(1.,.43,.14)*contact.w/(1.+13.*dot(world-contact.xyz,world-contact.xyz));
        if(burn.w>.5)c=vec3(clamp(field*.93,.04,1.));
        vec3 fire=mix(vec3(1.,.073,.003),vec3(1.,.88,.21),heat*heat);
        if(eye.w>=4.2)fire=mix(vec3(.015,.34,1.),vec3(.6,1.,1.),heat);
        c=mix(c,fire,smoothstep(.0,.32,heat));
        c+=heat*heat*vec3(.48,.28,.26);
        // Alpha holds both coverage and a glow mask for the composite.
        color=vec4(c,.5+.5*max(heat,kind==4?.43:0.));
    }
    """);

// Build a camera-facing strip between two points in the scene. The
// sleeve can pass in front of it when the viewer changes the angle.
let BOLT = embed_shader("vert", """
    #version 450
    layout(set=1,binding=0) uniform Pulse { mat4 vp; vec4 chest; };
    layout(location=0) out vec3 local;
    void main(){
        float elapsed=chest.w;
        vec3 from=vec3(-1.,-.19,.93);
        vec4 tip=vp*vec4(chest.xyz+from*max(0.,-elapsed*3.67),1.);
        vec4 tail=vp*vec4(chest.xyz+from*(.13-elapsed)*3.67,1.);
        vec2 aspect=vec2(1.6,1.);
        vec2 delta=(tail.xy/tail.w-tip.xy/tip.w)*aspect*.5;
        float len=length(delta);
        vec2 dir=delta/max(.00001,len);
        int k=gl_VertexIndex;
        bool end=k==1||k==4||k==5;
        vec4 pos=end?tail:tip;
        vec2 padding=vec2(end?.12:-.12,k==0||k==1||k==4?-.12:.12);
        pos.xy+=mat2(dir,vec2(-dir.y,dir.x))*padding*2.*pos.w/aspect;
        gl_Position=pos;
        local=vec3(padding+vec2(end?len:0.,0.),len);
    }
    """);

let STREAK = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 local;
    layout(location=0) out vec4 color;
    void main(){
        vec3 amber=vec3(1.,.31,.048);
        float d=abs(local.y);
        float pulse=smoothstep(-.012,0.,local.x)*smoothstep(0.,.11,local.z-local.x);
        vec3 c=pulse*(vec3(1.,.89,.57)*(1.-smoothstep(.002,.005,d))+amber*(.94*exp(-d*95.)+.37*exp(-d*27.)));
        c+=vec3(1.,.86,.42)*exp(-65.*length(local.xy))*2.*smoothstep(.0,.13,local.z);
        color=vec4(c,0.);
    }
    """);

let ASH = embed_shader("vert", """
    #version 450
    layout(location=0) in vec4 hi;
    layout(location=1) in vec4 lo;
    layout(set=1,binding=0) uniform Rig { mat4 vp; vec4 clock; vec4 bone[45]; };
    layout(location=0) out vec2 local;
    layout(location=1) out vec4 tint;
    float hash(float x){
        x=fract(x*.1031); x*=x+33.33; x*=x+x;
        return fract(x);
    }
    void main(){
        vec3 rest=((hi.xyz*256.+lo.xyz)*(255./128.)-256.)*.01;
        int j=int(hi.w*255.+.5)*3;
        mat3 turn=transpose(mat3(bone[j].xyz,bone[j+1].xyz,bone[j+2].xyz));
        vec3 p=turn*rest+vec3(bone[j].w,bone[j+1].w,bone[j+2].w);
        float id=float(gl_VertexIndex/6);
        float a=hash(id+1.),b=hash(id+362.),c=hash(id+732.);
        float d=length((rest-vec3(0.,1.31,.2))*vec3(1.,.72,.73));
        d*=1.-.24*smoothstep(.22,.34,abs(rest.x));
        d+=.13*smoothstep(1.48,1.66,rest.y);
        float age=(clock.y+max(clock.x-3.66,0.)-d+.17*(a-.5))/(.28+.40*b);
        bool spark=id<170.;
        if(spark){
            p=vec3(bone[3].w,bone[4].w,bone[5].w)+
                transpose(mat3(bone[3].xyz,bone[4].xyz,bone[5].xyz))*vec3(0.,1.31,.21);
            age=(clock.x-1.1)/(.18+.58*b);
        }
        if(age<0.||age>=1.||clock.x>4.19||clock.x<1.1){
            gl_Position=vec4(0.,0.,-2.,1.);return;
        }
        vec3 travel=vec3(.18+.98*a,.22+c*.87,b-.38);
        if(spark)travel=vec3(1.84*cos(6.283*a)+.46,1.52*sin(6.283*a),.16+c)*(.25+1.25*b);
        p+=travel*age;
        p.y-=age*age*(spark?1.13:.28);
        p.x+=.10*sin(7.*age+c*25.)*age;
        vec4 pos=vp*vec4(p,1.);
        vec2 dir=normalize((vp*vec4(travel,0.)).xy*vec2(1.6,1.)+.001);
        int k=int(lo.w*255.+.5);
        local=vec2(k%2,k/2)*2.-1.;
        float size=(.0022+.010*b*b)*(1.-age*.66);
        vec2 off=local*vec2(spark?6.+7.*b:1.48,1.)*size;
        pos.xy+=mat2(dir,vec2(-dir.y,dir.x))*off*vec2(1.25,2.);
        gl_Position=pos;
        tint=vec4(mix(vec3(1.,.75,.22),vec3(1.,.14,.015),age*1.35),1.-age);
    }
    """);

let SPARK = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 local;
    layout(location=1) in vec4 tint;
    layout(location=0) out vec4 color;
    void main(){
        float k=1.-smoothstep(.08,1.,dot(local,local));
        color=vec4(tint.rgb*k*tint.a*1.6,0.);
    }
    """);

let GLOW = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D source;
    layout(set=3,binding=0) uniform Blur { vec4 pass; };
    void main(){
        float light=0.;
        for(int i=-2;i<=2;i++){
            for(int j=-2;j<=2;j++){
                vec2 d=vec2(i,j);
                vec4 s=texture(source,uv+pass.xy*d);
                float e=pass.z>.5?max(0.,2.*s.a-1.):s.r;
                light+=e*exp2(-.49*dot(d,d));
            }
        }
        color=vec4(vec3(light*.115),1.);
    }
    """);

let STATION = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D suit;
    layout(set=2,binding=1) uniform sampler2D sky;
    layout(set=2,binding=2) uniform sampler2D inner;
    layout(set=2,binding=3) uniform sampler2D outerGlow;
    layout(set=3,binding=0) uniform Scene {
        vec4 eye; vec4 side; vec4 up; vec4 forward; vec4 shot; vec4 fx;
    };
    float noise(vec2 p){
        vec3 q=fract(p.xyx*vec3(.1031,.103,.0973));
        q+=dot(q,q.yzx+33.33);
        return fract((q.x+q.y)*q.z);
    }
    float line(float d,float w,float aa){
        return 1.-smoothstep(w,w+aa,abs(d));
    }
    vec3 surface(vec2 p,float aa){
        vec2 st=p*vec2(.69,1.08);
        vec2 q=abs(fract(st)-.5);
        float tile=noise(floor(st));
        float joint=max(max(q.x,q.y),q.x+q.y-.41);
        float crevice=smoothstep(.481-aa,.49,joint);
        float bevel=line(joint-.467,.002,aa);
        vec3 c=vec3(.107,.165,.211)*(.71+.36*tile);
        c+=vec3(.3,.53,.69)*(.38+.22*tile)*smoothstep(1.,5.,length(p));
        float lane=line(abs(p.x)-1.82,.095,aa);
        float guide=line(abs(p.x)-1.56,.017,aa);
        c=mix(c,vec3(.91,.42,.13),lane*.76);
        c=mix(c,vec3(.53,.73,.77),guide);
        // Inset fasteners, radial alignment marks and grippy rubber inserts.
        float socket=length(q-vec2(.411,.354));
        c*=1.-.73*line(socket,.021,aa);
        c+=.18*line(socket-.024,.003,aa);
        float mat=1.-smoothstep(.133,.14,abs(q.x-.24)+.45*abs(q.y-.29));
        c*=1.-.32*mat*(.61+.39*cos(st.y*194.78));
        float r=length(p);
        float ticks=abs(fract(atan(p.y,p.x)*20.372)-.5);
        float circle=max(line(r-1.189,.012,aa),line(r-1.131,.004,aa));
        circle=max(circle,line(r-1.07,.041,aa)*line(ticks,.081,aa*6.));
        float band=line(r-1.31,.064,aa)*smoothstep(.32,.33,abs(p.x));
        c=mix(c,vec3(.91,.34,.08),.86*band);
        c=mix(c,vec3(.83,.88,.84),.69*circle);
        c+=vec3(.86,.64,.34)*pow(max(0.,1.-abs(p.x+1.77+p.y*.26)*.51),5.)*.26;
        float scuff=noise(floor(p*vec2(48.,284.)));
        c*=.81+.37*scuff;
        c*=1.-.72*crevice;
        c+=bevel*.087;
        c+=vec3(.54,.77,.94)*line(abs(p.x)-2.15,.036,aa)*line(fract(p.y*.82)-.5,.22,aa);
        // Long shadows and two tighter contact patches at the soles.
        vec2 d=p-vec2(.39,-.27);
        vec2 axis=vec2(d.x*.72-d.y*.47,d.x*.57+d.y*.88);
        float shadow=exp(-dot(axis*axis,vec2(2.,7.)));
        shadow+=1.34*exp(-6.*dot(p,p));
        for(int i=-1;i<=1;i+=2){
            vec2 boot=p-vec2(.2,-.12)*float(i);
            shadow+=1.97*exp(-dot(boot,boot)*37.);
        }
        c*=exp(-shadow*fx.y);
        c+=vec3(1.,.32,.055)*(fx.z+.32*fx.w*shot.z)*exp(-1.35*dot(p,p));
        if(fx.x>4.2){
            float radius=(fx.x-4.2)*1.48;
            float wave=exp(-18.*abs(r-radius));
            c+=vec3(.11,.76,1.)*fx.w*(wave+.32*exp(-r*r)+circle);
        }
        return c;
    }
    vec3 station(vec2 xy){
        vec3 ray=forward.xyz+eye.w*(side.xyz*xy.x-up.xyz*xy.y);
        vec2 q=(uv-.5)*vec2(.748,.712)+vec2(.512,.607)+vec2(.1*forward.x,-.50*forward.y);
        vec3 c=texture(sky,clamp(q,0.,1.)).rgb;
        c*=vec3(.84,.93,.97);
        float dist=eye.y/max(.0001,-ray.y);
        vec2 p=eye.xz+dist*ray.xz;
        float aa=min(.041,.002+.0013*dist);
        if(dot(p,p)<70.){
            vec3 deck=surface(p,aa);
            float horizon=smoothstep(2.2,5.1,length(p));
            deck+=vec3(.31,.53,.66)*.26*smoothstep(.7,3.8,length(p));
            c=mix(deck,c,horizon);
        }
        return c;
    }
    void main(){
        vec2 xy=(uv-.5)*vec2(1.6,1.);
        vec4 body=texture(suit,uv);
        float coverage=min(1.,body.a*2.);
        vec3 c=body.rgb;
        if(coverage<1.)c+=(1.-coverage)*station(xy);
        float t=fx.x;
        vec2 delta=(uv-shot.xy)*vec2(1.6,1.);
        float d=length(delta);
        float elapsed=t-1.10;
        vec3 amber=vec3(1.,.31,.048);
        if(fx.z>.001){
            float halo=exp(-d*10.);
            float star=exp(-125.*abs(delta.y+.033*delta.x))*exp(-abs(delta.x)*4.);
            float ripple=line(d-.64*elapsed,.001,.005)*max(0.,1.-elapsed*5.);
            c+=fx.z*(amber*(1.9*halo+star+ripple)+vec3(1.,.9,.7)*exp(-d*26.)*3.);
        }
        if(fx.w>0.){
            float light=texture(inner,uv).r*.52+texture(outerGlow,uv).r*1.72;
            c+=fx.w*light*(t>4.2?vec3(.11,.67,1.):amber);
        }
        // Windborne frost. Each layer makes a full loop in six seconds.
        for(int i=1;i<=2;i++){
            vec2 tile=uv*vec2(19.,12.)+vec2(-4.,2.)*float(i)*t/6.;
            float k=noise(floor(tile));
            vec2 fleck=fract(tile)-.13-.73*k;
            fleck.y-=.056*sin(k*31.+t*2.0943951);
            c+=vec3(.76,.92,1.)*smoothstep(.66,.97,k)*(1.-smoothstep(.003,.034,length(fleck*vec2(.63,1.52))))*.56;
        }
        c*=1.02-.39*dot(xy,xy);
        c+=vec3(.006,.009,.017);
        c+=(noise(gl_FragCoord.xy)-.5)*.021;
        color=vec4(c,1.);
    }
    """);

struct Rig { vp: gfx::mat4, clock: float4, bone: float4[45] }
struct Pulse { vp: gfx::mat4, chest: float4 }
struct Light { eye: float4, burn: float4, contact: float4 }
struct Scene { eye: float4, side: float4, up: float4, forward: float4, shot: float4, fx: float4 }
var model=gfx::Buffer { 0 };
var faces=gfx::Buffer { 0 };
var seeds=gfx::Buffer { 0 };
var index_count=0;
var spark_count=0;
var animation:f32[32580]=[0;32580];
var actor_pass=gfx::Pipeline { 0 };
var bolt=gfx::Pipeline { 0 };
var embers=gfx::Pipeline { 0 };
var glow=gfx::Pipeline { 0 };
var near_glow=gfx::Texture { 0 };
var far_glow=gfx::Texture { 0 };
var composite=gfx::Pipeline { 0 };
var image=gfx::Texture { 0 };
var depth=gfx::Texture { 0 };
var sky=gfx::Texture { 0 };
var linear=gfx::Sampler { 0 };
var loaded=false;
var background=false;

fn load_model() -> bool {
    if loaded { return true; }
    let file="meshes/morrow.bin";
    let size=mesh_size(file);
    if size<12 { return false; }
    var data:u8[>..]=[];
    data.resize(size,0);
    read_mesh(file,data[..]);
    let vb,_=binary::read_u32le(data[..],0);
    let ib,_=binary::read_u32le(data[..],4);
    let sb,_=binary::read_u32le(data[..],8);
    let first=12+vb as i64;
    let second=first+ib as i64;
    let track=second+sb as i64;
    if size!=track+animation.len*4 { gpu_log("Invalid courier animation"); return false; }
    model=gfx::vertex_buffer(data[12..first]);
    faces=gfx::index_buffer(data[first..second]);
    seeds=gfx::vertex_buffer(data[second..track]);
    index_count=(ib as i64)/2;
    spark_count=(sb as i64)/8;
    for i in animation.len {
        let v,ok=binary::read_f32le(data[..],track+i*4);
        if !ok { return false; }
        animation[i]=v;
    }
    var formats:u8[16]=[0;16];
    for i in 4 { formats[i]=gfx::VERTEX_UBYTE4_NORM; }
    actor_pass=gfx::pipeline(COURIER,SUIT,gfx::PipelineDesc { cull:gfx::CULL_BACK, depth_test:true, depth_write:true, formats:formats, .. });
    var particle:u8[16]=[0;16];
    for i in 2 { particle[i]=gfx::VERTEX_UBYTE4_NORM; }
    embers=gfx::pipeline(ASH,SPARK,gfx::PipelineDesc { depth_test:true, depth_write:false, blend:gfx::BLEND_PREMULTIPLIED, formats:particle, .. });
    bolt=gfx::pipeline(BOLT,STREAK,gfx::PipelineDesc { depth_test:true, depth_write:false, blend:gfx::BLEND_PREMULTIPLIED, .. });
    composite=screen_shader(STATION);
    glow=screen_shader(GLOW);
    near_glow=gfx::texture2d(320,200,gfx::RGBA8,gfx::SAMPLED|gfx::COLOR_TARGET);
    far_glow=gfx::texture2d(160,100,gfx::RGBA8,gfx::SAMPLED|gfx::COLOR_TARGET);
    if bolt.id==0 || composite.id==0 || glow.id==0 || actor_pass.id==0 || embers.id==0 || model.id==0 || seeds.id==0 || faces.id==0 { gpu_complain(); return false; }
    image=gfx::texture2d(1440,900,gfx::RGBA8,gfx::SAMPLED|gfx::COLOR_TARGET);
    depth=gfx::depth_target(1440,900);
    sky=gfx::texture2d(1774,887);
    linear=gfx::sampler(gfx::LINEAR,gfx::CLAMP);
    loaded=true;
    return true;
}

fn bloom(src:gfx::Texture, dst:gfx::Texture, params:float4) {
    gfx::begin_pass(dst,gfx::Texture {0},float4 {0,0,0,0});
    gfx::bind(glow);
    gfx::bind_texture(gfx::FRAGMENT,0,src,linear);
    gfx::uniforms(gfx::FRAGMENT,0,params);
    gfx::draw(3);
    gfx::end_pass();
}

fn ramp(t:f64,a:f64,b:f64) -> f64 {
    let v=clamp((t-a)/(b-a),0,1);
    return v*v*(3-2*v);
}

fn row(i:i64) -> float4 {
    return float4 { animation[i], animation[i+1], animation[i+2], animation[i+3] };
}

fn vector4(v:float3,k:f64=0.0) -> float4 {
    return float4 {v.x,v.y,v.z,k as f32};
}

// Seek directly to any time. Every joint is a 3x4 transform from the
// Blender file. Interpolate adjacent samples for slow playback.
export "dissolve" fn draw(time:f64,dt:f64,px:f64,py:f64,hover:bool) {
    if !gpu_ready() || !load_model() { return; }
    if !background { background=gpu_upload_art(sky.id,"bg/morrow.webp"); }
    if !background { return; }
    let t=time%6.0;
    let hit=t-1.1;
    let flash=if hit<0 {0.0} else {exp(-12*hit)};
    let recoil=ramp(hit,0,0.12)*(1-ramp(hit,0.13,0.68));
    let close=ramp(t,0.0,1.08)*(1-ramp(t,1.47,2.29));
    let arc=ramp(t,1.08,3.72)*(1-ramp(t,3.9,5.99));
    let span=2.29-1.14*close+0.115*recoil;
    let yaw=(26-49*arc-8*close+number_control("yaw",0))*PI/180;
    let pitch=0.032-0.112*close+0.074*arc;
    let dist=3.64-0.38*close;
    let focus=float3 { (0.03+0.2*recoil+0.031*flash*sin(123*hit)) as f32,
        (0.94+0.433*close-0.068*arc+0.044*flash*sin(96*hit)) as f32,0 };
    let forward=float3 { (-sin(yaw)*cos(pitch)) as f32,(-sin(pitch)) as f32,(-cos(yaw)*cos(pitch)) as f32 };
    let eye=focus-forward*(dist as f32);
    let side=normalize(cross(forward,float3 {0,1,0}));
    let up=cross(side,forward);
    let vp=gfx::mul(gfx::perspective((2*atan(span/(2*dist))) as f32,1.6,0.08,18),gfx::look_at(eye,focus,up));

    let index=floor(t*30) as i64;
    let u=(t*30-floor(t*30)) as f32;
    var joints=[float4 {0,0,0,0};45];
    for i in 45 {
        let at=index*180+i*4;
        joints[i]=row(at)*(1-u)+row(at+180)*u;
    }
    let center=float4 {0,1.31,0.2,1};
    let contact=float3 {dot(joints[3],center),dot(joints[4],center),dot(joints[5],center)};
    let pos=gfx::mul(vp,vector4(contact,1));
    let target=float4 {0.5+0.5*pos.x/pos.w,0.5-0.5*pos.y/pos.w,
        (ramp(t,1.92,2.98)*(1-ramp(t,3.06,3.59))) as f32,0};

    let edge=number_control("edge",0.08);
    let scale=number_control("scale",3);
    let cutoff=if t<4.2 { -0.19+0.2*ramp(hit,-0.016,0.055)+1.26*(0.54*clamp(hit/2.56,0,1)+0.46*ramp(hit,0.08,2.56)) }
        else { 1.27-1.46*ramp(t,4.2,5.64) };
    let burn=float4 { cutoff as f32, (edge*0.68) as f32,scale as f32,if toggle("field") {1} else {0} };
    let rig=Rig {vp,float4 {t as f32,cutoff as f32,0,0},joints};
    gfx::begin_pass(image,depth,float4 {0,0,0,0});
    gfx::bind(actor_pass);
    gfx::bind_vertex_buffer(model);
    gfx::bind_index_buffer(faces,2,0);
    gfx::bind_texture(gfx::FRAGMENT,0,sky,linear);
    gfx::uniforms(gfx::VERTEX,0,rig);
    gfx::uniforms(gfx::FRAGMENT,0,Light {vector4(eye,t),burn,vector4(contact,flash*2.5)});
    gfx::draw_indexed(index_count);
    if hit> -0.5 && hit<0.13 {
        gfx::bind(bolt);
        gfx::uniforms(gfx::VERTEX,0,Pulse {vp,vector4(contact,hit)});
        gfx::draw(6);
    }
    if toggle("sparks") && hit>=0 && t<4.19 {
        gfx::bind(embers);
        gfx::bind_vertex_buffer(seeds);
        gfx::uniforms(gfx::VERTEX,0,rig);
        gfx::draw(spark_count);
    }
    gfx::end_pass();
    let shadow=1-ramp(cutoff,0.65,1.13);
    let halo=if edge>0 {ramp(cutoff,-0.17,0.07)*(1-ramp(cutoff,0.91,1.16))} else {0.0};
    if halo>0 {
        bloom(image,near_glow,float4 {0.00115,0.00184,1,0});
        bloom(near_glow,far_glow,float4 {0.0058,0.00928,0,0});
    }
    gfx::begin_screen(float4 {0,0,0,1});
    gfx::bind(composite);
    gfx::bind_texture(gfx::FRAGMENT,0,image,linear);
    gfx::bind_texture(gfx::FRAGMENT,1,sky,linear);
    gfx::bind_texture(gfx::FRAGMENT,2,near_glow,linear);
    gfx::bind_texture(gfx::FRAGMENT,3,far_glow,linear);
    gfx::uniforms(gfx::FRAGMENT,0,Scene {vector4(eye,span/dist),vector4(side),vector4(up),vector4(forward),
        target,float4 { t as f32,shadow as f32,flash as f32,halo as f32 }});
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
