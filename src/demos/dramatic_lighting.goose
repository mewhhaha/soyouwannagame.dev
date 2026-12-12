namespace dramatic_lighting_lesson;
import stage;
import std;
import binary;
import math;
import vec;
import gfx;

// The walker, gantry lamp and hall share one indexed mesh. Draw exactly
// the same pose from the lamp and from the camera, so even the fingertips
// can cast shadows. Z is up and each world unit is a metre.
let HALL = embed_shader("vert", """
    #version 450
    layout(location=0) in vec4 hi;
    layout(location=1) in vec4 lo;
    layout(location=2) in vec4 norm;
    layout(location=3) in vec4 dye;
    layout(set=1,binding=0) uniform Rig {
        mat4 camera;
        mat4 lamp;
        vec4 pivot;
        vec4 stride;
        vec4 joints[45];
    };
    layout(location=0) out vec3 world;
    layout(location=1) out vec3 normal;
    layout(location=2) out vec4 paint;
    layout(location=3) out vec4 beam;
    void main(){
        vec3 p=(hi.xyz*256.+lo.xyz)*(255./1024.)-32.;
        vec3 n=norm.xyz*255.-128.;
        int a=int(hi.w*255.+0.5);
        if(a<15){
            int b=3*int(lo.w*255.+0.5);
            a*=3;
            vec4 x=mix(joints[a],joints[b],norm.a);
            vec4 y=mix(joints[a+1],joints[b+1],norm.a);
            vec4 z=mix(joints[a+2],joints[b+2],norm.a);
            mat3 bone=transpose(mat3(x.xyz,y.xyz,z.xyz));
            n=bone*n;
            p=bone*p+vec3(x.w,y.w,z.w);
            mat2 rot=mat2(stride.y,stride.z,-stride.z,stride.y);
            n.xy=rot*n.xy;
            p.xy=rot*p.xy+vec2(stride.x,stride.w);
        }else if(a==16){
            vec3 f=normalize(pivot.xyz);
            vec3 right=normalize(cross(vec3(0,0,1),f));
            mat3 tilt=mat3(right,-f,cross(f,right));
            p=tilt*(p-vec3(4.6,4.8,5.6))+vec3(4.6,4.8,5.6);
            n=tilt*n;
        }
        world=p;
        paint=dye;
        normal=normalize(n);
        beam=lamp*vec4(p,1.);
        gl_Position=pivot.w>0.5?beam:camera*vec4(p,1.);
    }
    """);

let DEPTH = embed_shader("frag", """
    #version 450
    layout(location=0) out vec4 color;
    void main(){color=vec4(0.);}
    """);

let SURFACE = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 world;
    layout(location=1) in vec3 normal;
    layout(location=2) in vec4 paint;
    layout(location=3) in vec4 beam;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2DShadow depth;
    layout(set=3,binding=0) uniform Light {
        vec4 eye;
        vec4 settings; // ambient, lamp, rim, fog
        vec4 boots;
    };
    float hash(vec2 p){
        vec3 q=fract(p.xyx*0.1031);q+=dot(q,q.yzx+33.33);
        return fract((q.x+q.y)*q.z);
    }
    float noise2(vec2 p){
        vec2 i=floor(p),u=fract(p);
        u=u*u*(3.-2.*u);
        return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),
                   mix(hash(i+vec2(0,1)),hash(i+1.),u.x),u.y);
    }
    float visible(vec3 q){
        vec2 d=vec2(0.00083,0.00035);
        return 0.25*(texture(depth,q+vec3(d,0.))+texture(depth,q-vec3(d,0.))
                  +texture(depth,q+vec3(d.y,-d.x,0.))+texture(depth,q-vec3(d.y,-d.x,0.)));
    }
    float contact(vec2 delta){
        vec2 d=delta*vec2(5.,9.);
        return exp(-dot(d,d));
    }
    void main(){
        int kind=int(255.*paint.a+0.5);
        vec3 n=normalize(normal);
        vec3 toLamp=vec3(4.6,4.8,5.6)-world;
        vec3 l=normalize(toLamp);
        vec3 v=normalize(eye.xyz-world);
        float diffuse=max(0.,dot(n,l));
        vec3 base=paint.rgb;
        vec3 spot=beam.xyz/max(0.01,beam.w);
        float key=settings.y*(1.-smoothstep(0.76,0.97,length(spot.xy)));
        if(key>0.){
            vec3 q=vec3(0.5+spot.xy*vec2(0.5,-0.5),spot.z-0.0005-0.0007*(1.-diffuse));
            key*=visible(q)*135./(48.+dot(toLamp,toLamp));
        }
        float gloss=0.;
        float ao=1.;
        float d=distance(eye.xyz,world);
        if(kind==1){
            float wet=noise2(world.xy*vec2(1.7,6.))*0.32+noise2(world.xy*0.86)*0.68;
            float grit=noise2(world.xy*17.);
            float slick=smoothstep(0.43,0.64,wet+0.07*grit);
            base*=0.98+0.09*grit-0.23*slick+0.08*(hash(floor(world.xy*76.))-0.5);
            ao=1.-0.52*max(contact(world.xy-boots.xy),contact(world.xy-boots.zw));
            ao*=0.52+0.48*smoothstep(-3.9,-1.7,world.y);
            gloss=0.07+0.65*slick;
        }else if(kind==2){
            gloss=0.27;
        }else if(kind==0){
            base*=0.93+0.09*noise2((world.xy+world.z*0.035)*6.);
        }
        // Start with flat fill, then add a single shadowed pool of light.
        vec3 sky=vec3(0.68,0.81,0.94)*(0.058+0.064*max(0.,n.z));
        vec3 c=base*(settings.x*0.84+sky);
        vec3 bulb=vec3(1.,0.959,0.86);
        c+=key*bulb*(base*diffuse*1.94+gloss*pow(max(0.,dot(n,normalize(l+v))),34.));
        if(kind==7){
            // A soft bounce lights the coat inside the pool. The separate
            // grazing light keeps the unlit shoulder readable outside it.
            c+=base*(0.112+0.26*key);
            float edge=pow(1.-clamp(dot(n,v),0.,1.),2.);
            float rim=max(0.,dot(n,normalize(vec3(-0.72,0.35,0.61))));
            c+=settings.z*vec3(0.63,0.78,0.87)*rim*(0.19+0.91*edge);
        }else if(kind==3){
            c=base*(0.83+0.39*noise2(world.xz*0.38));
        }else if(kind==4){
            c=base*(0.08+settings.y);
        }else if(kind==5){
            c=base;
        }
        c*=ao;
        // Distance separates the walkway from the far galleries.
        float mist=settings.w*(1.-exp(-0.073*max(d-13.,0.)));
        vec3 haze=vec3(0.205,0.256,0.29)*(0.64+0.46*smoothstep(-7.,5.,world.x));
        haze+=vec3(0.136,0.172,0.182)*exp(-0.019*dot(world.xz-vec2(-4.,7.),world.xz-vec2(-4.,7.)));
        // Backscatter under the high windows, strongest at the panes.
        vec2 window=world.xz-vec2(-2.7,6.3);
        float skyglow=exp(-0.035*dot(window,window)-0.055*abs(world.y-19.));
        haze+=skyglow*vec3(0.18,0.206,0.22);
        c=mix(c,haze,mist*0.79);
        color=vec4(c,d/44.);
    }
    """);

// Trace just the part of the viewing ray inside the lamp cone. Stop at
// the first visible surface (distance stored in the colour pass's alpha).
let AIR = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D hall;
    layout(set=2,binding=1) uniform sampler2DShadow depth;
    layout(set=3,binding=0) uniform Air {
        mat4 lamp;
        vec4 eye;
        vec4 ahead;
        vec4 settings;
    };
    float hash(vec2 p){
        vec3 q=fract(p.xyx*0.1031);q+=dot(q,q.yzx+33.33);
        return fract((q.x+q.y)*q.z);
    }
    float volume(vec3 ray,float distanceLimit,float jitter){
        // Lamp clip space has its apex at zero and the beam ends at r=0.97w.
        vec4 o=lamp*vec4(eye.xyz,1.),d=lamp*vec4(ray,0.);
        float a=dot(d.xy,d.xy)-0.94*d.w*d.w;
        float b=dot(o.xy,d.xy)-0.94*o.w*d.w;
        float c=dot(o.xy,o.xy)-0.94*o.w*o.w;
        float disc=b*b-a*c;
        if(disc<=0.||a<=0.)return 0.;
        float start=max(0.,(-b-sqrt(disc))/a);
        float end=min(distanceLimit,(-b+sqrt(disc))/a);
        if(end<=start)return 0.;
        float stepSize=(end-start)/12.;
        float total=0.;
        for(int i=0;i<12;i++){
            vec4 p=o+d*(start+(float(i)+jitter)*stepSize);
            if(p.w<0.49)continue;
            vec3 q=p.xyz/p.w;
            float density=(1.-smoothstep(0.63,0.98,length(q.xy)))/(4.+p.w*p.w);
            total+=density*texture(depth,vec3(0.5+q.xy*vec2(0.5,-0.5),q.z-0.0004));
        }
        return total*stepSize;
    }
    float dust(vec2 p,float t){
        p+=vec2(0.41*t+0.45*sin(t*0.43+p.y*0.8),-0.29*t);
        float seed=hash(floor(p));
        vec2 d=fract(p)-0.5-0.33*vec2(sin(seed*66.+t),cos(seed*39.+t*0.37));
        return exp(-dot(d,d)*980.)*smoothstep(0.77,1.,seed);
    }
    void main(){
        vec2 st=(uv-0.5)*vec2(1.6,-1.);
        vec3 right=normalize(cross(ahead.xyz,vec3(0,0,1)));
        vec3 ray=normalize(ahead.xyz+0.64*(st.x*right+st.y*cross(right,ahead.xyz)));
        vec4 frame=texture(hall,uv);
        vec3 c=frame.rgb;
        float jitter=hash(floor(uv*vec2(960.,600.)));
        if(settings.y>0.5){
            vec3 delta=ray-normalize(vec3(4.6,4.8,5.6)-eye.xyz);
            float r=length(delta);
            float glow=(0.38*exp(-r*22.)+0.083*exp(-r*6.))*smoothstep(15.,19.,frame.a*44.);
            if(settings.w>0.5){
                float light=volume(ray,frame.a*44.,jitter);
                float speck=dust(st*24.,eye.w)+dust(st*33.,-eye.w*0.67);
                c+=vec3(0.89,0.94,0.98)*light*(2.08+speck*3.1);
                c+=glow;
            }
        }
        // A short optical blur softens thin rails and wires against the mist.
        vec2 a=vec2(0.00046,0.00073);
        vec3 soft=texture(hall,uv+a).rgb+texture(hall,uv-a).rgb
                 +texture(hall,uv+vec2(a.x,-a.y)).rgb+texture(hall,uv+vec2(-a.x,a.y)).rgb;
        c+=0.52*(0.25*soft-frame.rgb);
        // Soft leakage from the two indicator bulbs.
        for(int i=0;i<2;i++){
            vec3 led=vec3(i==0?-4.65:5.25,2.19,1.06)-eye.xyz;
            vec3 d=ray-normalize(led);
            c+=vec3(0.25,0.027,0.008)*exp(-125.*length(d))*smoothstep(-0.4,0.,frame.a*44.-length(led));
        }
        c*=1.-0.64*dot(st,st);
        c+=vec3(0.006,0.009,0.014)+0.013*(jitter-0.5);
        color=vec4(c,1.);
    }
    """);

struct Rig { camera:gfx::mat4, lamp:gfx::mat4, pivot:float4, stride:float4, joints:float4[45] }
struct Air { lamp:gfx::mat4, eye:float4, ahead:float4, settings:float4 }
var rig=Rig {gfx::mat4_identity,gfx::mat4_identity,float4 {0,0,0,0},float4 {0,0,0,0},[float4 {0,0,0,0};45]};
var skin=gfx::Buffer {0};
var faces=gfx::Buffer {0};
var cast=gfx::Pipeline {0};
var shade=gfx::Pipeline {0};
var fog=gfx::Pipeline {0};
var stage_color=gfx::Texture {0};
var stage_depth=gfx::Texture {0};
var shadow=gfx::Texture {0};
var linear=gfx::Sampler {0};
var compare=gfx::Sampler {0};
var count=0;
var motion:f32[5760]=[0;5760];

fn load() -> bool {
    if count>0 { return true; }
    let file="meshes/sluice.bin";
    let size=mesh_size(file);
    if size==0 { return false; }
    var data:u8[>..]=[];
    data.resize(size,0);
    read_mesh(file,data[..]);
    let vb,_=binary::read_u32le(data[..],0);
    let ib,_=binary::read_u32le(data[..],4);
    let first=8+vb as i64;
    let track=first+ib as i64;
    if size!=track+motion.len*4 { gpu_log("Spillway mesh and animation disagree"); return false; }
    skin=gfx::vertex_buffer(data[8..first]);
    faces=gfx::index_buffer(data[first..track]);
    for i in motion.len {
        let v,ok=binary::read_f32le(data[..],track+i*4);
        if !ok { return false; }
        motion[i]=v;
    }
    var formats:u8[16]=[0;16];
    for i in 4 { formats[i]=gfx::VERTEX_UBYTE4_NORM; }
    let desc=gfx::PipelineDesc {depth_test:true,depth_write:true,formats:formats,..};
    cast=gfx::pipeline(HALL,DEPTH,desc);
    shade=gfx::pipeline(HALL,SURFACE,desc);
    fog=screen_shader(AIR);
    if cast.id==0 || shade.id==0 || fog.id==0 { gpu_complain();return false; }
    compare=gfx::shadow_sampler();
    linear=gfx::sampler(gfx::LINEAR,gfx::CLAMP);
    shadow=gfx::depth_target(1024,1024);
    stage_color=gfx::texture2d(1280,800,gfx::RGBA8,gfx::COLOR_TARGET|gfx::SAMPLED);
    stage_depth=gfx::depth_target(1280,800);
    count=ib as i64/2;
    return true;
}

fn row(i:i64) -> float4 { return float4 {motion[i],motion[i+1],motion[i+2],motion[i+3]}; }

fn boot(j:i64,side:f32) -> float2 {
    let v=float4 {0.05,side,0,1};
    let x=dot(rig.joints[j],v);
    let y=dot(rig.joints[j+1],v);
    let s=rig.stride;
    return float2 {s.x+s.y*x-s.z*y,s.w+s.z*x+s.y*y};
}

fn walk(t:f64) -> float4 {
    // Two straight crossings and two half circles at 1.4 m/s.
    // Walking the turns keeps both feet moving instead of spinning in place.
    let leg=(t+2.5)%16.0;
    let u=leg%8.0;
    let direction=if leg<8 { 1.0 } else { -1.0 };
    let angle=PI*0.5*max(0.0,u-6);
    let radius=2.8/PI;
    let x=direction*((min(u,6.0)-3)*1.4+radius*sin(angle));
    let y=0.55-direction*radius*cos(angle);
    rig.stride=float4 {x as f32,(direction*cos(angle)) as f32,(direction*sin(angle)) as f32,y as f32};
    let frame=(u*32.0+2.0)%32.0;
    let a=floor(frame) as i64;
    let b=(a+1)%32;
    let f=(frame-a) as f32;
    for i in 45 {
        let p=row((a*45+i)*4);
        rig.joints[i]=p+(row((b*45+i)*4)-p)*f;
    }
    let l=boot(15,0.08);
    let r=boot(24,-0.08);
    return float4 {l.x,l.y,r.x,r.y};
}

fn geometry(pass:f32) {
    rig.pivot.w=pass;
    gfx::bind_vertex_buffer(skin);
    gfx::bind_index_buffer(faces,2);
    gfx::uniforms(gfx::VERTEX,0,rig);
    gfx::draw_indexed(count);
}

export "dramatic-lighting" fn draw(time:f64,dt:f64,px:f64,py:f64,hover:bool) {
    if !gpu_ready() || !load() { return; }
    let boots=walk(time);
    let t=time*PI/8;
    let up=float3 {0,0,1};
    let eye=float3 {2+rig.stride.x*0.31,-15+cos(t) as f32*0.6,4.42};
    let target=float3 {rig.stride.x*0.23,0,2.4};
    let forward=normalize(target-eye);
    let camera=gfx::look_at(eye,target,up);
    rig.camera=gfx::mul(gfx::perspective(0.6194059,1.6,0.3,60),camera);

    let source=float3 {4.6,4.8,5.6};
    var aim=float3 {(-0.8+3.7*sin(2*t)) as f32,-0.55,0};
    if hover {
        // Intersect the pointer ray with the apron. Beyond its edges,
        // slide along the kerb so the light stays in the scene.
        let right=normalize(cross(forward,up));
        let ray=forward+right*((px-80)*0.0064) as f32+cross(right,forward)*((50-py)*0.0064) as f32;
        let ground=eye.z/max(-ray.z,0.01);
        let depth=clamp(eye.y+ray.y*ground,-3.6,3.7);
        aim=float3 {clamp(eye.x+ray.x*(depth-eye.y)/ray.y,-7.0,7.0),depth,0};
    }
    let toward=aim-source;
    rig.pivot=float4 {toward.x,toward.y,toward.z,0};
    rig.lamp=gfx::mul(gfx::perspective(0.56,1,0.76,36),gfx::look_at(source,aim,up));
    let settings=float4 {number_control("ambient",0.08) as f32,if toggle("key") {1} else {0},
        if toggle("rim") {1} else {0},if toggle("fog") {1} else {0}};
    let view=float4 {eye.x,eye.y,eye.z,time as f32};

    gfx::begin_pass(gfx::Texture {0},shadow,float4 {0,0,0,0});
    gfx::bind(cast);
    if settings.y>0.5 { geometry(1); }
    gfx::end_pass();

    gfx::begin_pass(stage_color,stage_depth,float4 {0.1,0.12,0.14,1});
    gfx::bind(shade);
    gfx::bind_texture(gfx::FRAGMENT,0,shadow,compare);
    gfx::uniforms(gfx::FRAGMENT,0,[view,settings,boots]);
    geometry(0);
    gfx::end_pass();

    gfx::begin_screen(float4 {0,0,0,1});
    gfx::bind(fog);
    gfx::bind_texture(gfx::FRAGMENT,0,stage_color,linear);
    gfx::bind_texture(gfx::FRAGMENT,1,shadow,compare);
    gfx::uniforms(gfx::FRAGMENT,0,Air {rig.lamp,view,float4 {forward.x,forward.y,forward.z,0},settings});
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
