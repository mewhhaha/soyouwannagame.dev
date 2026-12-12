namespace sunspire;
import stage;
import std;
import binary;
import math;
import vec;
import gfx;

// Bracken's rest mesh, joint weights and one complete sprint come from
// scripts/sunspire.py. Each frame has 36 affine transforms, three rows each.
let SKIN = embed_shader("vert", """
    #version 450
    layout(location=0) in vec4 hi;
    layout(location=1) in vec4 lo;
    layout(location=2) in vec4 norm;
    layout(location=3) in vec4 dye;
    layout(set=1,binding=0) uniform Rig { vec4 view; vec4 joints[108]; };
    layout(location=0) out vec3 normal;
    layout(location=1) out vec4 paint;
    layout(location=2) out vec3 position;
    void main(){
        vec4 v=vec4((hi.xyz*256.+lo.xyz)*(255./16384.)-2.,1.);
        int a=3*int(hi.w*255.+.5),b=3*int(lo.w*255.+.5);
        vec4 x=mix(joints[a],joints[b],norm.a);
        vec4 y=mix(joints[a+1],joints[b+1],norm.a);
        vec4 z=mix(joints[a+2],joints[b+2],norm.a);
        vec3 p=vec3(dot(x,v),dot(y,v),dot(z,v));
        vec3 n=transpose(mat3(x.xyz,y.xyz,z.xyz))*(norm.xyz*255.-128.);
        vec3 side=vec3(view.x,view.y,0.);
        vec3 toward=vec3(view.y,-view.x,0.);
        vec3 up=vec3(0.,0.,1.);
        mat3 basis=transpose(mat3(side,.995*up-.10*toward,.995*toward+.10*up));
        position=basis*p;
        normal=normalize(basis*n);
        paint=dye;
        float u=.5+(position.x+.164*view.x)*view.z/.8;
        float w=view.w-position.y*view.z;
        gl_Position=vec4(2.*u-1.,1.-2.*w,.5-.28*position.z,1.);
    }
    """);

let LIGHT = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 normal;
    layout(location=1) in vec4 paint;
    layout(location=2) in vec3 position;
    layout(set=3,binding=0) uniform Light {vec4 options;};
    layout(location=0) out vec4 color;
    void main(){
        vec3 n=normalize(normal);
        vec3 key=normalize(vec3(.64,.79,.39));
        vec3 albedo=paint.rgb;
        float diffuse=dot(n,key);
        float spec=pow(max(0.,dot(n,normalize(key+vec3(0.,0.,1.)))),22.);
        float metal=step(.002,paint.a);
        vec3 shade=albedo*vec3(.52,.46,.70)+vec3(.022,.014,.067);
        vec3 mid=albedo*vec3(.94,.89,.95);
        vec3 lit=albedo*vec3(1.13,1.08,1.01)+vec3(.04,.023,.016);
        float edge=pow(1.-abs(n.z),2.)*max(0.,dot(n,vec3(-.84,.53,.0)));
        vec3 c;
        if(options.x>.5){
            // Preserve a small hand-picked ramp for each material.
            c=diffuse<-.18?shade:(diffuse<.54?mid:lit);
            if(metal>.5 && spec>.56)c=vec3(1.,.92,.59);
        }else{
            c=mix(shade,mid,smoothstep(-.65,.24,diffuse));
            c=mix(c,lit,smoothstep(.22,.96,diffuse));
            c+=spec*vec3(1.,.84,.57)*(.045+.58*metal);
            c+=edge*vec3(1.,.49,.18)*.78;
            c*=.93+.084*smoothstep(-.4,.43,position.z);
        }
        color=vec4(c,1.);
    }
    """);

struct Rig { view: float4, joints: float4[108] }
struct Target { color: gfx::Texture, depth: gfx::Texture }
var body = gfx::Buffer { 0 };
var faces = gfx::Buffer { 0 };
var figure = gfx::Pipeline { 0 };
var count = 0;
var motion:f32[13824] = [0;13824];
var rig = Rig { float4 {0,0,0,0}, [float4 {0,0,0,0};108] };
var linear = gfx::Sampler { 0 };
var nearest = gfx::Sampler { 0 };
let empty = Target { gfx::Texture { 0 }, gfx::Texture { 0 } };

fn target(w:i64,h:i64) -> Target {
    return Target {
        gfx::texture2d(w,h,gfx::RGBA8,gfx::COLOR_TARGET|gfx::SAMPLED),
        gfx::depth_target(w,h),
    };
}

fn load() -> bool {
    if count > 0 { return true; }
    let file="meshes/bracken.bin";
    let size=mesh_size(file);
    if size==0 { return false; }
    var data:u8[>..]=[];
    data.resize(size,0);
    read_mesh(file,data[..]);
    let vb,_=binary::read_u32le(data[..],0);
    let ib,_=binary::read_u32le(data[..],4);
    let first=8+vb as i64;
    let track=first+ib as i64;
    if size!=track+motion.len*4 { gpu_log("Courier mesh and animation disagree"); return false; }
    body=gfx::vertex_buffer(data[8..first]);
    faces=gfx::index_buffer(data[first..track]);
    for i in motion.len {
        let v,ok=binary::read_f32le(data[..],track+i*4);
        if !ok { return false; }
        motion[i]=v;
    }
    var formats:u8[16]=[0;16];
    for i in 4 { formats[i]=gfx::VERTEX_UBYTE4_NORM; }
    figure=gfx::pipeline(SKIN,LIGHT,gfx::PipelineDesc {
        depth_test:true, depth_write:true, formats:formats, ..
    });
    if figure.id==0 { gpu_complain(); return false; }
    nearest=gfx::sampler(gfx::NEAREST,gfx::CLAMP);
    linear=gfx::sampler(gfx::LINEAR,gfx::CLAMP);
    count=ib as i64 / 2;
    return true;
}

fn row(i:i64) -> float4 {
    return float4 {motion[i],motion[i+1],motion[i+2],motion[i+3]};
}

fn pose(t:f64,angle:f64) {
    let frame=(t*60)%32.0;
    let a=floor(frame) as i64;
    let b=(a+1)%32;
    let u=(frame-a) as f32;
    rig.view=float4 {sin(angle) as f32,cos(angle) as f32,0.425,0.861};
    for i in 108 {
        let p=row((a*108+i)*4);
        let q=row((b*108+i)*4);
        rig.joints[i]=p+(q-p)*u;
    }
}

// Project the centre of a boot sole onto the ground for the contact shadow.
fn boot(left:bool) -> float4 {
    let i=if left {15} else {24};
    let p=float4 {0.05, if left {0.08} else {-0.08}, 0,1};
    let x=dot(rig.joints[i],p);
    let y=dot(rig.joints[i+1],p);
    let z=dot(rig.joints[i+2],p);
    let view=rig.view;
    return float4 {
        0.5+((x+0.164)*view.x+y*view.y)*view.z/0.8,
        view.w+0.1*view.z*(x*view.y-y*view.x),
        z,0,
    };
}

// One reusable allocation per target. The viewport limits rasterisation
// to the requested pixel grid without reallocating on each slider move.
fn draw_pose(dst:Target,w:i64,h:i64,steps:bool) {
    gfx::begin_pass(dst.color,dst.depth,float4 {0,0,0,0});
    gfx::viewport(0,0,w as f32,h as f32);
    gfx::bind(figure);
    gfx::bind_vertex_buffer(body);
    gfx::bind_index_buffer(faces,2);
    gfx::uniforms(gfx::VERTEX,0,rig);
    gfx::uniforms(gfx::FRAGMENT,0,float4 {if steps {1} else {0},0,0,0});
    gfx::draw_indexed(count);
    gfx::end_pass();
}
