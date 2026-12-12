namespace anime_3d_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

// Yura and the Sunbird. Blender exports the drawing, pose keys and palette
// in one versioned data texture. Each vertex belongs to a moving rigid part.
let MESH_W = 1024;
let MESH_H = 426;
let NUM_VERTS = 53454;
let SS_W = 1920;
let SS_H = 1200;

let SKY = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D city;
    layout(set=3,binding=0) uniform Sky { vec4 time; };
    float noise(vec2 p) {
        vec3 a=fract(p.xyx*.1031);
        a+=dot(a,a.yzx+33.33);
        return fract((a.x+a.y)*a.z);
    }
    void main() {
        vec2 p=uv;
        vec2 q=(p-.5)*vec2(.82,.913)+vec2(.51+.066*time.y,.485+.023*time.z);
        vec2 d=vec2(.0011,.0019);
        vec3 c=(texture(city,q+d).rgb+texture(city,q-d).rgb+
                texture(city,q+vec2(-d.x,d.y)).rgb+texture(city,q+vec2(d.x,-d.y)).rgb)*.25;
        c=mix(c*vec3(.68,.66,.83),vec3(.72,.36,.61),.13);
        c+=vec3(.48,.22,.11)*exp(-length((q-vec2(.785,.48))*vec2(8.,5.)));
        for(int i=1;i<=2;++i){
            vec2 tile=p*vec2(8.,5.)+vec2(.42,.27)*time.x*float(i);
            float k=noise(floor(tile));
            vec2 delta=fract(tile)-.13-.72*k;
            float dust=length(delta*vec2(.65,1.3));
            c+=vec3(.95,.62,.22)*(1.-smoothstep(.002,.021,dust))*step(.72,k);
        }
        c*=1.-.62*dot(p-.5,p-.5);
        color=vec4(c,1);
    }
    """);

let MODEL = embed_shader("vert", """
    #version 450
    layout(set=0,binding=0) uniform sampler2D mesh;
    layout(set=1,binding=0) uniform Camera { mat4 vp; vec4 eye; vec4 pose; };
    layout(location=0) out vec3 normal;
    layout(location=1) out vec3 raw;
    layout(location=2) out vec3 paint;
    layout(location=3) out vec3 tex;
    layout(location=4) out vec3 local;
    layout(location=5) out vec3 viewDir;

    vec3 data(int x,int y) { return texelFetch(mesh,ivec2(x,y),0).rgb; }
    vec3 unpackPair(vec3 hi,vec3 lo) {
        return (hi*256.+lo)*(4./257.)-2.;
    }
    vec3 columnAt(int x,int y) {
        return unpackPair(data(x,y),data(x+4,y));
    }
    vec3 columnBetween(int x,int a,int b){
        return mix(columnAt(x,a),columnAt(x,b),pose.z);
    }
    void main(){
        int h=textureSize(mesh,0).y;
        int rows=(h-55)/7;
        int x=gl_VertexIndex%1024, y=gl_VertexIndex/1024;
        local=unpackPair(data(x,y),data(x,y+rows));
        vec3 face=data(x,y+2*rows)*2.-1.;
        vec3 edited=data(x,y+3*rows)*2.-1.;
        vec3 shell=data(x,y+4*rows)*2.-1.;
        vec3 attr=data(x,y+5*rows);
        int mat=int(attr.r*255.+.5);
        int joint=int(data(x,y+6*rows).r*255.+.5);
        int start=joint*8;
        int a=rows*7+int(pose.x),b=rows*7+int(pose.y);
        mat3 rot=mat3(columnBetween(start,a,b),columnBetween(start+1,a,b),columnBetween(start+2,a,b));
        vec3 world=rot*local+columnBetween(start+3,a,b);
        viewDir=normalize(eye.xyz-world);
        raw=normalize(rot*face);
        normal=normalize(rot*edited);
        paint=data(mat,h-1);
        tex=vec3(float(mat)+(joint>=11?32.:0.),attr.gb);
        if(eye.w>0.){
            // Inflate the back faces with welded normals. Taper lines on
            // the face, gold fittings, and individual folds of the bird.
            float weight=mat<=1?.65:mat>=13?.50:1.;
            world+=(normalize(rot*shell)*weight-viewDir*.34)*eye.w;
        }
        gl_Position=vp*vec4(world,1.);
    }
    """);

let INK = embed_shader("frag", """
    #version 450
    layout(location=3) in vec3 tex;
    layout(location=0) out vec4 color;
    void main() {
        color=vec4(tex.x<1.5 ? vec3(.32,.08,.14) : vec3(.046,.025,.096),1.);
    }
    """);

let CEL = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 normal;
    layout(location=1) in vec3 raw;
    layout(location=2) in vec3 paint;
    layout(location=3) in vec3 tex;
    layout(location=4) in vec3 local;
    layout(location=5) in vec3 viewDir;
    layout(set=2,binding=0) uniform sampler2D portrait;
    layout(set=3,binding=0) uniform Light { vec4 light; vec4 options; };
    layout(location=0) out vec4 color;

    void main() {
        bool paper=tex.x>31.;
        int mat=int(mod(tex.x,32.)+.5);
        bool cel=options.x>.5, clean=options.y>.5;
        vec3 n=normalize(clean?normal:raw);
        vec3 v=normalize(viewDir), l=normalize(light.xyz);
        float diffuse=dot(n,l);
        float aa=clamp(fwidth(diffuse),.008,.04);
        float shade=cel?smoothstep(.15-aa,.15+aa,diffuse):clamp(.24+.78*diffuse,0.,1.);
        vec3 base=paint;
        if(mat==0){
            vec2 uv=tex.yz;
            // Keep the eye line on the modeled cheeks as the lids close.
            float blink=options.z;
            float eye=smoothstep(.025,.10,abs(uv.x-.5));
            float mask=smoothstep(.33,.4,uv.y)*(1.-smoothstep(.49,.53,uv.y))*eye;
            vec3 feature=texture(portrait,clamp(uv,.002,.998)).rgb;
            float dx=abs(uv.x-.5)-.21;
            float lash=abs(uv.y-.487+.60*dx*dx);
            vec3 closed=mix(vec3(1.,.855,.77),vec3(.095,.03,.095),1.-smoothstep(.007,.018,lash));
            base=mix(feature,closed,mask*blink);
            if(clean) shade=max(shade,.17);
            if(cel) shade*=mix(.42,1.,smoothstep(.21,.23,uv.y+.23*abs(uv.x-.45)));
        }
        if(mat==1 && cel && local.y>.34) shade*=1.-smoothstep(.365,.39,local.y);
        if(paper) {
            vec3 gold=mat==15?vec3(1.,1.,.85):mat==14?vec3(1.,.83,.24):vec3(1.,.58,.08);
            vec3 fold=mat==15?vec3(1.,.82,.29):mat==14?vec3(1.,.50,.08):vec3(.95,.28,.05);
            color=vec4(mix(fold,gold,shade),1.);
            return;
        }
        vec3 shadow=base*vec3(.48,.35,.60)+vec3(.025,.009,.052);
        if(mat<=1)shadow=base*vec3(.925,.638,.666);
        if(mat==7 || mat==8)shadow=base*vec3(.57,.31,.64)+vec3(.035,.02,.094);
        vec3 col=mix(shadow,base,shade);
        float shine=dot(n,normalize(v+l));
        float rim=1.-clamp(dot(normalize(raw),v),0.,1.);
        if(mat==3 || mat==4 || mat==16){
            // Draw the highlight over groups of locks, broken at the ridges.
            float lock=local.x*53.+local.z*8.-local.y*6.;
            float taper=abs(fract(lock)-.5);
            float tooth=abs(fract(lock*.39)-.5);
            float band=abs(n.y-.54+.10*tooth-.06*taper)+.17*taper;
            if(mat==16) col+=vec3(.048,.038,.071)*shade;
            float highlight=(1.-smoothstep(.082,.10,band))*smoothstep(.15,.55,shine)*step(-.14,local.x)*smoothstep(-.01,.026,local.z);
            col+=vec3(.21,.17,.29)*(cel?highlight:pow(max(0.,shine),20.));
        }
        if(mat==13 || mat==14 || mat==21){
            col=mix(col,vec3(1.,.99,.78),smoothstep(.66,.79,shine));
        }
        if(mat==15 || mat==6)col=base;
        if(cel && mat>0){
            float edge=smoothstep(.46,.60,rim);
            col+=edge*vec3(.86,.34,.19)*smoothstep(.12,.76,raw.x);
            col+=edge*vec3(.14,.28,.39)*smoothstep(.2,.8,-raw.x);
        }
        color=vec4(col,1.);
    }
    """);

// Project the crane pivot once per screen triangle so the little trail of
// sunlight stays on the folds as the lens and the wings move independently.
let GLINT = embed_shader("vert", """
    #version 450
    layout(set=0,binding=0) uniform sampler2D mesh;
    layout(set=1,binding=0) uniform Camera { mat4 vp; vec4 eye; vec4 pose; };
    layout(location=0) out vec2 uv;
    layout(location=1) out vec2 bird;
    vec3 crane(float key) {
        int y=textureSize(mesh,0).y-55+int(key);
        int x=11*8+3;
        vec3 hi=texelFetch(mesh,ivec2(x,y),0).rgb;
        vec3 lo=texelFetch(mesh,ivec2(x+4,y),0).rgb;
        return (hi*256.+lo)*(4./257.)-2.;
    }
    void main() {
        vec2 p=vec2((gl_VertexIndex<<1)&2,gl_VertexIndex&2);
        uv=vec2(p.x,1.-p.y);
        gl_Position=vec4(p*2.-1.,0.,1.);
        vec4 pos=vp*vec4(mix(crane(pose.x),crane(pose.y),pose.z),1.);
        bird=.5+vec2(.5,-.5)*pos.xy/pos.w;
    }
    """);

let RESOLVE = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D picture;
    layout(location=1) in vec2 bird;
    layout(set=3,binding=0) uniform FX { vec4 time; };
    void main(){
        vec3 c=texture(picture,uv).rgb;
        vec2 p=(uv-bird)*vec2(1.6,1.);
        vec3 warmth=vec3(1.,.59,.18);
        c+=warmth*.36*exp(-16.*length(p));
        if(dot(p,p)<.068){
            for(int i=0;i<7;i++){
                float a=float(i)*2.399+time.x*1.047;
                float k=fract(float(i)*.402+time.x*.5);
                vec2 d=abs(p-vec2(cos(a),sin(a))*(.065+.17*k));
                float size=sin(k*3.14159)*.004;
                float star=sqrt(d.x*d.y)+.13*d.x+.08*d.y;
                c+=vec3(1.,.87,.48)*(1.-smoothstep(size,size+.001,star));
            }
        }
        color=vec4(c,1.);
    }
    """);

struct Camera { vp: gfx::mat4, eye: float4, pose: float4 }
var mesh=gfx::Texture { 0 };
var face=gfx::Texture { 0 };
var city=gfx::Texture { 0 };
var result=gfx::Texture { 0 };
var depth=gfx::Texture { 0 };
var point=gfx::Sampler { 0 };
var linear=gfx::Sampler { 0 };
var bg=gfx::Pipeline { 0 };
var ink=gfx::Pipeline { 0 };
var cel=gfx::Pipeline { 0 };
var resolve=gfx::Pipeline { 0 };
var ready=false;
var have_mesh=false;
var have_face=false;
var have_city=false;
var last_pose = -1.0;
var last_x = -1.0;
var last_y = -1.0;
var last_flags = -1;

fn load() -> bool {
    if !ready {
        mesh=gfx::texture2d(MESH_W,MESH_H);
        face=gfx::texture2d(768,768);
        city=gfx::texture2d(1672,941);
        result=gfx::texture2d(SS_W,SS_H,gfx::RGBA8,gfx::SAMPLED|gfx::COLOR_TARGET);
        depth=gfx::depth_target(SS_W,SS_H);
        point=gfx::sampler(gfx::NEAREST,gfx::CLAMP);
        linear=gfx::sampler(gfx::LINEAR,gfx::CLAMP);
        bg=screen_shader(SKY);
        ink=gfx::pipeline(MODEL,INK,gfx::PipelineDesc { cull:gfx::CULL_FRONT, depth_test:true, depth_write:true, .. });
        cel=gfx::pipeline(MODEL,CEL,gfx::PipelineDesc { cull:gfx::CULL_BACK, depth_test:true, depth_write:true, .. });
        if ink.id==0 || cel.id==0 { gpu_complain(); }
        resolve=gfx::pipeline(GLINT,RESOLVE);
        ready=true;
    }
    if !have_mesh { have_mesh=gpu_upload_art(mesh.id,"meshes/yura.png"); }
    if !have_face { have_face=gpu_upload_art(face.id,"blender/yura-face.webp"); }
    if !have_city { have_city=gpu_upload_art(city.id,"bg/yura-city.webp"); }
    return have_mesh && have_face && have_city;
}

export "anime-3d" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() || !load() { return; }
    let two_tone = toggle("tone");
    let tidy = toggle("normals");
    let outline = toggle("outline");
    let hold = toggle("hold");
    let pt = if hold { floor(time * 9.0) / 9.0 } else { time };
    let x = if hover { px } else { -1.0 };
    let y = if hover { py } else { -1.0 };
    let flags = (if two_tone { 1 } else { 0 }) + (if tidy { 2 } else { 0 }) + (if outline { 4 } else { 0 });
    if pt == last_pose && x == last_x && y == last_y && flags == last_flags {
        gpu_present();
        return;
    }
    last_pose = pt;
    last_x = x;
    last_y = y;
    last_flags = flags;

    let t = pt - floor(pt/6.0)*6.0;
    let a = t*PI/3.0;
    let frame = t*9.0;
    let f = (floor(frame+0.00001) as i64)%54;
    let blend = if hold { 0.0 } else { frame-floor(frame+0.00001) };
    let pose = float4 { f as f32, ((f+1)%54) as f32, blend as f32, 0 };
    let wide = 0.5+0.5*cos(a+1.46);
    let arc = -0.22+0.19*sin(a-1.6);
    let flying = ease_in_out(clamp((t-1.70)/1.12,0.0,1.0))*ease_in_out(clamp((5.2-t)/1.14,0.0,1.0));
    let span = 0.625+0.44*wide+0.21*flying;
    let focus = float3 { (0.155+0.095*cos(a)+0.045*sin(a)-0.065*flying) as f32, (0.611-0.142*wide+0.225*flying) as f32, 0.03 };
    let eye = focus+float3 { (sin(arc)*2.65) as f32, -0.22, (cos(arc)*2.65) as f32 };
    let view=gfx::look_at(eye,focus,float3 { 0,1,0 });
    let proj=gfx::perspective((2*atan(span/5.3)) as f32,1.6,0.12,12);
    let vp=gfx::mul(proj,view);
    let lx=if hover { (px-80)/65 } else { 0.64+0.45*sin(a) };
    let ly=if hover { (60-py)/50 } else { 0.64 };
    let blink=1.0-clamp(abs(t-1.89)*9.0,0.0,1.0);
    gfx::begin_pass(result,depth,float4 { 0,0,0,1 });
    gfx::bind(bg);
    gfx::bind_texture(gfx::FRAGMENT,0,city,linear);
    gfx::uniforms(gfx::FRAGMENT,0,float4 { t as f32,sin(arc) as f32,cos(a) as f32,0 });
    gfx::draw(3);
    if outline {
        gfx::bind(ink);
        gfx::bind_texture(gfx::VERTEX,0,mesh,point);
        gfx::uniforms(gfx::VERTEX,0,Camera { vp,float4 { eye.x,eye.y,eye.z,(0.0032*span) as f32 },pose });
        gfx::draw(NUM_VERTS);
    }
    gfx::bind(cel);
    gfx::bind_texture(gfx::VERTEX,0,mesh,point);
    gfx::bind_texture(gfx::FRAGMENT,0,face,linear);
    gfx::uniforms(gfx::VERTEX,0,Camera { vp,float4 { eye.x,eye.y,eye.z,0 },pose });
    gfx::uniforms(gfx::FRAGMENT,0,[float4 { lx as f32,ly as f32,0.75,0 },
        float4 { if two_tone { 1 } else { 0 },if tidy { 1 } else { 0 },blink as f32,0 }]);
    gfx::draw(NUM_VERTS);
    gfx::end_pass();

    gfx::begin_screen(float4 { 0,0,0,1 });
    gfx::bind(resolve);
    gfx::bind_texture(gfx::VERTEX,0,mesh,point);
    gfx::uniforms(gfx::VERTEX,0,Camera { vp,float4 { 0,0,0,0 },pose });
    gfx::uniforms(gfx::FRAGMENT,0,float4 { t as f32,0,0,0 });
    gfx::bind_texture(gfx::FRAGMENT,0,result,linear);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
