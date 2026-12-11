namespace exploded_view_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let COUNT = 117768;
let ROWS = 58;

// The mesh is modelled assembled. Each vertex carries a part number. The
// separation vector is in model space so the entire assembly rotates as one.
let PARTS = embed_shader("vert", """
    #version 450
    layout(set=0,binding=0) uniform sampler2D mesh;
    layout(set=1,binding=0) uniform View {
        vec4 right;
        vec4 up;
        vec4 eye;
        vec4 offsets[12];
    };
    layout(location=0) out vec3 local;
    layout(location=1) out vec3 albedo;
    layout(location=2) flat out int part;
    void main() {
        int i=gl_VertexIndex;
        ivec2 at=ivec2(i%2048,i/2048);
        ivec2 band=ivec2(0,textureSize(mesh,0).y/3);
        vec3 v=round(texelFetch(mesh,at,0).rgb*255.)*256.+round(texelFetch(mesh,at+band,0).rgb*255.);
        albedo=texelFetch(mesh,at+band*2,0).rgb;
        part=int(v.y)/4096;
        local=vec3(v.x/128.-256.,mod(v.y,4096.)/32.-32.,v.z/128.-256.);
        vec3 p=local+offsets[part].xyz;
        gl_Position=vec4((dot(right.xyz,p)-right.w)*eye.w/80.,
                         (dot(up.xyz,p)-up.w)*eye.w/50.,
                         .5-dot(eye.xyz,p)*.003,1.);
    }
    """);

let FINISH = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 local;
    layout(location=1) in vec3 albedo;
    layout(location=2) flat in int part;
    layout(location=0) out vec4 color;
    layout(set=3,binding=0) uniform Studio { vec4 view; };
    float grain(vec3 p){
        vec3 a=fract(p*.1031);a+=dot(a,a.yzx+33.33);
        return fract((a.x+a.y)*a.z);
    }
    void main(){
        vec3 v=view.xyz;
        vec3 n=normalize(cross(dFdx(local),dFdy(local)));
        if(dot(n,v)<0.)n=-n;
        vec3 r=reflect(-v,n);
        float key=max(0.,dot(n,normalize(vec3(-.25,.84,.56))));
        float rim=pow(1.-clamp(dot(n,v),0.,1.),3.);
        float rough=grain(floor(local*3.1));
        vec3 c=albedo*(vec3(.39,.47,.59)+vec3(.72,.63,.54)*key);
        float metal=step(.3,albedo.r);
        float hot=pow(max(0.,dot(r,normalize(vec3(.71,.64,-.25)))),13.);
        float strip=smoothstep(.86,.99,cos(6.*r.x+1.6*r.y));
        c+=mix(.035,.31,metal)*vec3(.87,.92,.99)*(strip+hot+.6*rim);
        c+=vec3(.14,.28,.41)*rim;
        c+=(rough-.5)*.032;
        if(part==0 && albedo.r>albedo.g && albedo.r<.4){
            c+=vec3(.15,.089,.055)*(rough-.4);
        }
        // Optical coatings, curved reflections of the softboxes and an iris.
        if(albedo.r<.1 && albedo.b>.69){
            if(part==4) {
                vec2 q=local.xy/vec2(12.,8.);
                c=.49+.47*cos(vec3(.7,3.,4.7)+q.x*2.7+q.y*2.+3.*v.x);
                c*=.77+.2*cos(local.x*12.);
            } else {
                vec2 q=local.xy/(part==8?10.3:12.);
                float d=length(q);
                vec2 a=q+.31*v.xy;
                c=vec3(.014,.028,.078)+vec3(.07,.14,.31)*d*d;
                c+=vec3(.16,.045,.30)*exp(-9.*abs(d-.8));
                c+=vec3(.02,.31,.38)*exp(-15.*abs(length(a)-.45));
                c+=vec3(.1,.45,.73)*exp(-30.*dot(a+.36,a+.36));
                c+=vec3(.93,.99,1.)*smoothstep(.0,.08,.23-length((a-vec2(.34,.23))*vec2(.62,2.1)));
                c+=vec3(.52,.81,.97)*exp(-90.*dot(a+vec2(.52,-.12),a+vec2(.52,-.12)));
                if(d>.96)c*=.41;
            }
        }
        color=vec4(c,1);
    }
    """);

let BACKDROP = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    void main(){
        vec2 p=uv-.5;
        vec3 c=mix(vec3(.034,.054,.108),vec3(.22,.32,.412),exp(-3.9*dot(p,p)));
        vec2 lines=abs(fract(p*vec2(32.,20.)+.5)-.5);
        c+=.026*(1.-smoothstep(.0,.045,min(lines.x,lines.y)));
        c*=1.-.53*exp(-dot(p*vec2(2.6,14.)-vec2(0.,4.),p*vec2(2.6,14.)-vec2(0.,4.)));
        color=vec4(c,1);
    }
    """);

let BLIT = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D picture;
    void main(){color=texture(picture,uv);}
    """);

struct View { right: float4, up: float4, eye: float4, offsets: float4[12] }
var mesh = gfx::Texture { 0 };
var model = gfx::Pipeline { 0 };
var bg = gfx::Pipeline { 0 };
var copy = gfx::Pipeline { 0 };
var picture = gfx::Texture { 0 };
var depth = gfx::Texture { 0 };
var sampler = gfx::Sampler { 0 };
var loaded = false;

// Delays run from the outer covers towards the interior. Evaluating from
// the rest pose each time makes assembly the exact inverse of separation.
fn offset(amount: f64, delay: f64, y: f64, z: f64) -> float4 {
    let u = ease_in_out(clamp((amount-delay)/(1-delay),0.0,1.0));
    return float4 { 0,(u*y) as f32,(u*z) as f32,0 };
}

// Generated from the same vertices as the atlas, in assembled coordinates.
struct Bounds { x0: f64, x1: f64, y0: f64, y1: f64, z0: f64, z1: f64 }
let BOUNDS = [
    Bounds { -34.9, 34.9, -19.0, 16.31, -7.65, 14.0 },
    Bounds { -14.2, 14.2, -14.19, 14.19, 8.2, 10.66 },
    Bounds { -32.3, 32.3, 14.81, 26.31, -10.65, 8.1 },
    Bounds { -30.32, 30.32, 13.66, 21.44, -0.32, 2.32 },
    Bounds { -16.0, 16.0, -11.5, 11.5, -7.0, -3.76 },
    Bounds { -30.0, 30.0, -15.81, 14.5, -8.25, -5.63 },
    Bounds { -32.0, 32.0, -17.5, 15.5, -13.7, -7.67 },
    Bounds { -15.55, 15.55, -15.56, 15.56, 10.25, 16.0 },
    Bounds { -14.1, 14.1, -14.09, 14.09, 15.9, 18.65 },
    Bounds { -14.5, 14.5, -14.5, 14.5, 18.65, 19.75 },
    Bounds { -16.41, 16.41, -16.41, 16.41, 19.9, 28.5 },
    Bounds { -15.75, 15.75, -15.75, 15.75, 28.6, 31.62 },
];

fn project(x: f64, y: f64, z: f64, axis: float4) -> f64 {
    return x*axis.x + y*axis.y + z*axis.z - axis.w;
}

fn callout(view: View, part: i64, y: f64, z: f64, above: bool, text: const u8[:]) {
    let pos = view.offsets[part];
    let x = 80+project(0,y+pos.y,z+pos.z,view.right)*view.eye.w;
    let py = 50-project(0,y+pos.y,z+pos.z,view.up)*view.eye.w;
    let end = if above { 13.0 } else { 87.0 };
    line_w(x,py,x,end,"rgba(188,227,255,0.65)",0.25);
    ell(x,py,1.3,1.3,INK);
    ell(x,py,0.78,0.78,"#ffca73");
    label(text,x,if above { 7.0 } else { 89.0 },"#e1edff",3.9,1);
}

export "exploded-view" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if model.id == 0 {
        model = gfx::pipeline(PARTS,FINISH,gfx::PipelineDesc { depth_test:true, depth_write:true, .. });
        bg = screen_shader(BACKDROP);
        copy = screen_shader(BLIT);
        mesh = gfx::texture2d(2048,ROWS*3);
        sampler = gfx::sampler(gfx::LINEAR,gfx::CLAMP);
        picture = gfx::texture2d(1920,1200,gfx::RGBA8,gfx::SAMPLED|gfx::COLOR_TARGET);
        depth = gfx::depth_target(1920,1200);
    }
    if !loaded { loaded = gpu_upload_art(mesh.id,"meshes/lumen.png"); }
    if !loaded { return; }
    let spread = number_control("spread",100);
    let auto = toggle("cycle");
    let t = time%10.0;
    let u = if auto { clamp(min((t-0.8)/3,(9.7-t)/3),0.0,1.0) } else { spread/100 };
    let a = (number_control("yaw",-56)+(if auto { 10*cos(time*PI/5.0) } else { 0.0 }))*PI/180;
    let b = number_control("tilt",20)*PI/180;
    let zero = float4 { 0,0,0,0 };
    let parts = [zero,offset(u,0.34,0,13),offset(u,0.16,22,0),offset(u,0.0,31,0),
                 offset(u,0.34,0,-28),offset(u,0.16,0,-55),offset(u,0,0,-80),
                 offset(u,0.24,0,29),offset(u,0.18,0,44),offset(u,0.12,0,60),
                 offset(u,0.06,0,76),offset(u,0,0,91)];
    var right = float4 { cos(a) as f32,0,(-sin(a)) as f32,0 };
    var up = float4 { (-sin(a)*sin(b)) as f32, cos(b) as f32, (-cos(a)*sin(b)) as f32,0 };
    var left = 999.0;
    var bottom = 999.0;
    var far = -999.0;
    var top = -999.0;
    for bounds,i in BOUNDS {
        for j in 8 {
            let x = if j%2==0 { bounds.x0 } else { bounds.x1 };
            let y = parts[i].y + (if j%4<2 { bounds.y0 } else { bounds.y1 });
            let z = parts[i].z + (if j<4 { bounds.z0 } else { bounds.z1 });
            let sx = project(x,y,z,right);
            let sy = project(x,y,z,up);
            left=min(left,sx); far=max(far,sx);
            bottom=min(bottom,sy); top=max(top,sy);
        }
    }
    let zoom = min(148.0/(far-left),82.0/(top-bottom));
    right.w=((left+far)/2) as f32;
    up.w=((top+bottom)/2) as f32;
    let eye = float4 { (sin(a)*cos(b)) as f32,sin(b) as f32,(cos(a)*cos(b)) as f32,zoom as f32 };
    let view = View { right,up,eye,parts };
    gfx::begin_pass(picture,depth,zero);
    gfx::bind(bg);
    gfx::draw(3);
    gfx::bind(model);
    gfx::bind_texture(gfx::VERTEX,0,mesh,sampler);
    gfx::uniforms(gfx::VERTEX,0,view);
    gfx::uniforms(gfx::FRAGMENT,0,eye);
    gfx::draw(COUNT);
    gfx::end_pass();
    gfx::begin_screen(zero);
    gfx::bind(copy);
    gfx::bind_texture(gfx::FRAGMENT,0,picture,sampler);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
    if toggle("labels") && u>0.72 && abs(sin(a))>0.68 && abs(b)<0.73 {
        opacity(clamp((u-0.72)*12.0,0.0,1.0));
        callout(view,5,12,-7,true,"BOARD");
        callout(view,4,-7,-4,false,"SENSOR");
        callout(view,9,10,19,true,"IRIS");
        callout(view,11,-10,31,false,"GLASS");
        opacity(1);
    }
}
