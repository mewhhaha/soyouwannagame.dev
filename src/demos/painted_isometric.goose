namespace painted_isometric_lesson;
import stage;
import std;
import math;
import gfx;

// The painted quay is static. Its matching surface map comes from
// scripts/quayside.py. Only the walker needs a live skeleton and mesh.
let LOOP = 18.0;
let P0_U = 0.504104;
let P0_V = 0.683055;
let DX_U = 0.062541;
let DX_V = 0.043150;
let DY_U = 0.048862;
let DY_V = -0.055229;
let DET = DX_U * DY_V - DY_U * DX_V;

// The pointer lights an area, not a single texel. Average its normal
// and height to soften the jump across eaves. Do this for just three
// vertices on the full-screen triangle, not once per screen pixel.
let LIGHT = embed_shader("vert", """
    #version 450
    layout(set=0,binding=0) uniform sampler2D relief;
    layout(set=1,binding=0) uniform Target {vec4 target;};
    layout(location=0) out vec2 uv;
    layout(location=1) out vec4 footprint;
    void main(){
        vec2 p=vec2((gl_VertexIndex<<1)&2,gl_VertexIndex&2);
        uv=vec2(p.x,1.-p.y);
        gl_Position=vec4(p*2.-1.,0.,1.);
        footprint=vec4(0.);
        for(int i=-3;i<=3;i++){
            for(int j=-3;j<=3;j++){
                vec2 d=vec2(float(i)+.23*float(j),float(j)-.21*float(i));
                vec3 g=textureLod(relief,target.zw+d*vec2(.007,.0112),0.).rgb;
                vec2 xy=g.gb*2.-1.;
                footprint+=vec4(xy,sqrt(max(0.,1.-dot(xy,xy))),g.r*(255./42.))/49.;
            }
        }
    }
    """);

let QUAY = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=1) in vec4 footprint;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D paint;
    layout(set=2,binding=1) uniform sampler2D surface;
    layout(set=2,binding=2) uniform sampler2D walker;
    layout(set=3,binding=0) uniform Params {
        vec4 scene;   // seconds, use normals, cast shadows, show layers
        vec4 pose;    // feet in UV, light target in UV
    };

    const vec2 origin=vec2(.504104,.683055);
    const mat2 ground=mat2(.062541,.043150,.048862,-.055229);
    const vec2 rise=vec2(0.,-.10589);
    const vec2 aspect=vec2(1.6,1.);
    const vec3 eye=vec3(.513391,-.657110,.551937);
    const vec2 lamp=vec2(.555,.294);

    // Every pixel lies on a camera ray. Given its height the two ground
    // coordinates follow from the inverse of the floor projection.
    float heightAt(vec2 p){
        return textureLod(surface,p,0.).r*(255./42.);
    }
    vec3 world(vec2 p,float h){
        return vec3(inverse(ground)*(p-origin-rise*h),h);
    }
    vec3 normalAt(vec2 p){
        vec2 xy=textureLod(surface,p,0.).gb*2.-1.;
        return vec3(xy,sqrt(max(0.,1.-dot(xy,xy))));
    }
    float shadow(vec2 p,float h,vec2 light,float z){
        // Along an orthographic ray, a taller surface at the same
        // screen position is always nearer to the viewer.
        float block=0.;
        for(int i=1;i<=12;i++){
            float s=float(i)/13.;
            float obstacle=heightAt(mix(p,light,s))-mix(h,z,s);
            block=max(block,smoothstep(.07,.31,obstacle));
        }
        return 1.-.81*block;
    }
    float hash(vec2 p){
        vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973));
        q+=dot(q,q.yzx+33.33);
        return fract((q.x+q.y)*q.z);
    }
    vec4 figure(vec2 offset){
        vec2 st=(offset+vec2(.09,.263))/vec2(.18,.32);
        if(any(greaterThan(abs(st-.5),vec2(.5))))return vec4(0.);
        return textureLod(walker,st,0.);
    }
    float dab(vec2 v,float k){return exp(-k*dot(v,v));}

    // Broken rings left by rain, distributed in perspective on the ground.
    float rain(vec2 p,float t){
        vec2 q=p*vec2(15.,17.);
        float seed=hash(floor(q));
        vec2 d=(fract(q)-.24-.52*vec2(fract(seed*9.),fract(seed*37.)))*vec2(1.,1.43);
        float age=fract(t*(13./18.)+seed*13.);
        float ring=abs(length(d)-.63*age);
        return (1.-smoothstep(.006,.025,ring))*max(0.,1.-age*2.7)*smoothstep(.017,.07,age);
    }

    void main(){
        float t=scene.x;
        float phase=t*.34906585;
        bool normals=scene.y>.5, depth=scene.z>.5;
        bool grid=scene.w>.5;
        vec2 p=grid?fract(uv*2.):uv;
        float h=heightAt(p);
        vec3 pos=world(p,h);
        vec3 n=normalAt(p);
        vec3 base;

        // Show the same framing in every panel so a detail can be
        // compared directly with its normal and depth.
        if(grid && (uv.x<.5 || uv.y<.5)){
            float z=clamp(.52+dot(pos,eye)*.095,0.,1.);
            vec3 distanceColor=mix(vec3(.055,.105,.21),vec3(.93,.88,.68),z);
            vec3 layer=uv.y>.5?distanceColor:(uv.x<.5?textureLod(paint,p,0.).rgb:n*.5+.5);
            color=vec4(layer,1.);
            return;
        }

        // Treat the oil colour as finished diffuse light. Keep the
        // painted values, and add just the local changes in illumination.
        vec2 delta=p-pose.xy;
        float street=1.-smoothstep(.015,.1,h);
        float wet=street*smoothstep(.475,.59,p.y);
        float water=rain(p,t);
        float bristle=hash(floor(p*vec2(551.,866.)));
        float glint=sin(p.y*252.+sin(p.x*51.+phase*3.)+phase*6.);
        vec2 ripple=vec2((glint*.64+bristle-.5)*.0019+water*.004,water*.001);
        base=textureLod(paint,p+wet*ripple,0.).rgb;
        vec3 c=base*vec3(.80,.86,.97);
        float golden=smoothstep(.05,.4,base.r-base.b);
        c+=base*golden*vec3(.18,.12,.02);
        vec2 halo=(p-lamp)*aspect;
        float pulse=.95+.029*sin(phase*12.)+.017*sin(phase*43.)-.16*pow(max(0.,cos(phase*6.)),34.);
        c+=vec3(1.,.51,.13)*pulse*(.30*dab(halo,192.)+.36*dab(halo,1210.));
        c+=vec3(1.,.66,.27)*golden*wet*.065*(1.+glint);

        // Aiming at a wall places the light in front of the plaster.
        // On the pavement it floats just above the cursor.
        vec2 aim=pose.zw;
        vec3 light=world(aim,footprint.w)+footprint.xyz*.98+eye*.60;
        vec3 ray=light-pos;
        float dist2=dot(ray,ray);
        vec3 l=ray*inversesqrt(max(.0001,dist2));
        vec2 spot=(p-aim)*aspect;
        float beam=dab(spot,33.);
        float visibility=1.;
        if(depth && beam>.007){
            visibility=shadow(p,h,origin+ground*light.xy+rise*light.z,light.z);
        }
        vec3 tint=vec3(1.,.81,.50);
        float facing=normals?max(dot(l,n),0.):.79;
        float strength=normals?min(1.25,4.9/(2.+dist2)):1.;
        float lightness=beam*facing*strength*visibility;
        c+=tint*(.16+.44*base)*(1.-base*.53)*lightness;
        if(normals){
            vec3 halfdir=normalize(l+eye);
            vec3 gloss=normalize(n+vec3(ripple.x*60.,(bristle-.5)*.12,0.));
            c+=tint*visibility*beam*(.04+.29*wet)*pow(max(0.,dot(gloss,halfdir)),32.);
        }

        // A second sample of the live pose mirrors its silhouette in the
        // street. Break the reflection into strokes with the same ripples.
        if(wet>0. && delta.y>0.){
            vec4 mirror=figure(vec2(delta.x+4.*ripple.x,-delta.y*1.14+.006*bristle));
            c=mix(c,mirror.rgb*vec3(.55,.65,.76),wet*step(.01,mirror.a)*.53*(1.-smoothstep(.0,.184,delta.y)));
            c+=vec3(.50,.66,.82)*water*wet*.46;
        }
        if(depth && street>.0){
            vec2 dir=normalize((pose.xy-aim)*aspect+vec2(.0001));
            vec2 off=delta*aspect;
            float along=dot(off,dir);
            float across=dot(off,vec2(-dir.y,dir.x));
            float shade=dab(vec2(across,along*.32),750.)*smoothstep(-.012,.025,along);
            c*=1.-street*(.31*shade+.46*dab(vec2(off.x,off.y*2.1),493.));
        }
        vec4 person=figure(delta+vec2(.00085,.00052)*(bristle-.5));
        // Alpha stores the height of the animated mesh at this pixel.
        if(person.a>.012 && (!depth || person.a*2.5-.06>h-.05)){
            c=person.rgb;
        }

        // Sparse diagonal rain catches the light in the foreground.
        vec2 drop=vec2(p.x*119.+p.y*19.,p.y*7.-t*5.);
        float seed=hash(vec2(floor(drop.x),0.));
        drop.y+=seed*19.;
        drop.y=mod(drop.y,90.);
        float streak=(1.-smoothstep(.0,.092,abs(fract(drop.x)-.5)))*
            max(0.,1.-abs(fract(drop.y)-.5)*13.)*step(.54,hash(floor(drop)));
        c+=vec3(.77,.85,.92)*streak*(.16+.2*beam);
        c*=1.03-.27*dot(p-.5,p-.5);
        color=vec4(c,1.);
    }
    """);

let CHAR_VS = embed_shader("vert", """
    #version 450
    layout(set = 0, binding = 0) uniform sampler2D u_mesh;
    layout(set = 1, binding = 0) uniform CharVertU {
        mat4 u_bones[12];
        vec4 feet;
    };

    layout(location = 0) out vec3 v_world_pos;
    layout(location = 1) out vec3 v_world_n;
    layout(location = 2) out vec3 v_col;

    const vec3 P0 = vec3(0.504104, 0.683055, 24.449158);
    const vec3 DX = vec3(0.062541, 0.043150, -0.513391);
    const vec3 DY = vec3(0.048862, -0.055229, 0.657110);
    const vec3 DZ = vec3(0.0, -0.105890, -0.551937);
    const int H_BAND = 32;

    void main() {
        int vid = gl_VertexIndex;
        int tx = vid & 511;
        int ty = vid >> 9;

        vec3 p_hi = texelFetch(u_mesh, ivec2(tx, ty + 0 * H_BAND), 0).rgb;
        vec3 p_lo = texelFetch(u_mesh, ivec2(tx, ty + 1 * H_BAND), 0).rgb;
        vec3 n_c  = texelFetch(u_mesh, ivec2(tx, ty + 2 * H_BAND), 0).rgb;
        vec3 col  = texelFetch(u_mesh, ivec2(tx, ty + 3 * H_BAND), 0).rgb;
        vec3 sk   = texelFetch(u_mesh, ivec2(tx, ty + 4 * H_BAND), 0).rgb;

        vec3 pos_q = floor(p_hi * 255.0 + 0.5) * 256.0 + floor(p_lo * 255.0 + 0.5);
        vec3 pos_b = (pos_q / 65535.0) * 4.0 - 2.0;
        vec3 nrm_b = normalize(n_c * 2.0 - 1.0);

        int b0 = int(floor(sk.r * 255.0 + 0.5));
        int b1 = int(floor(sk.g * 255.0 + 0.5));
        float w0 = sk.b;
        float w1 = 1.0 - w0;

        mat4 m0 = u_bones[b0];
        mat4 m1 = u_bones[b1];
        vec4 wp = (m0 * vec4(pos_b, 1.0)) * w0 + (m1 * vec4(pos_b, 1.0)) * w1;
        vec3 wn = normalize((mat3(m0) * nrm_b) * w0 + (mat3(m1) * nrm_b) * w1);

        // Render the walking pose into a small rectangle centred above the feet.
        vec3 pr = P0 + DX * wp.x + DY * wp.y + DZ * wp.z;
        float depth01 = clamp((pr.z - 14.0) / 20.0, 0.0, 1.0);

        v_world_pos = wp.xyz;
        v_world_n = wn;
        v_col = col;


        vec2 st = (pr.xy-feet.xy+vec2(.09,.263))/vec2(.18,.32);
        gl_Position = vec4(st.x*2.-1.,1.-st.y*2.,depth01,1.);
    }
    """);


let CHAR_FS = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 v_world_pos;
    layout(location=1) in vec3 v_world_n;
    layout(location=2) in vec3 v_col;
    layout(location=0) out vec4 color;
    layout(set=3,binding=0) uniform Lighting { vec4 light; };

    void main(){
        vec3 n=normalize(v_world_n);
        vec3 eye=vec3(.513391,-.657110,.551937);
        vec3 ink=v_col;
        vec3 back=normalize(vec3(.74,.58,3.54)-v_world_pos);
        vec3 fill=normalize(light.xyz-v_world_pos);
        float key=dot(back,n);
        float edge=pow(1.-clamp(dot(n,eye),0.,1.),2.);
        vec3 lit=ink*(vec3(.50,.60,.77)+.12*n.z);
        lit+=ink*vec3(1.,.70,.29)*(.36*step(-.12,key)+.91*max(0.,key));
        lit+=ink*vec3(.62,.54,.39)*max(0.,dot(fill,n));
        lit+=vec3(1.,.73,.39)*edge*(.11+.58*max(0.,key));
        lit+=vec3(.11,.15,.19)*max(0.,n.z)*step(-.16,key);
        lit*=.92+.16*fract(dot(floor(v_world_pos*62.),vec3(.71,.81,.19)));
        color=vec4(lit,(max(0.,v_world_pos.z)+.06)/2.5);
    }
    """);

struct Skeleton { bones: gfx::mat4[12], feet: float4 }
struct Params { scene: float4, pose: float4 }
var street = gfx::Pipeline { 0 };
var character = gfx::Pipeline { 0 };
var paint = gfx::Texture { 0 };
var surface = gfx::Texture { 0 };
var actor = gfx::Texture { 0 };
var mesh = gfx::Texture { 0 };
var depth = gfx::Texture { 0 };
var linear = gfx::Sampler { 0 };
var nearest = gfx::Sampler { 0 };
var painted = false;
var mapped = false;
var rigged = false;

fn load_scene() -> bool {
    if !gpu_ready(1440,900) { return false; }
    if paint.id == 0 {
        paint = gfx::texture2d(1585,992);
        surface = gfx::texture2d(1585,992);
        mesh = gfx::texture2d(512,160);
        actor = gfx::texture2d(384,432,gfx::RGBA8,gfx::SAMPLED | gfx::COLOR_TARGET);
        depth = gfx::depth_target(384,432);
        linear = gfx::sampler(gfx::LINEAR,gfx::CLAMP);
        nearest = gfx::sampler(gfx::NEAREST,gfx::CLAMP);
        street = gfx::pipeline(LIGHT,QUAY);
        if street.id == 0 { gpu_complain(); }
        character = gfx::pipeline(CHAR_VS, CHAR_FS, gfx::PipelineDesc {
            cull: gfx::CULL_BACK,
            depth_test: true,
            depth_write: true,
            depth_compare: gfx::COMPARE_LESS,
            ..
        });
        if character.id == 0 { gpu_complain(); }
    }
    if !painted { painted = gpu_upload_art(paint.id,"bg/quayside.webp"); }
    if !mapped { mapped = gpu_upload_art(surface.id,"meshes/quayside.png"); }
    if !rigged { rigged = gpu_upload_art(mesh.id,"meshes/porter.png"); }
    return painted && mapped && rigged;
}

fn m_tr(x: f64, y: f64, z: f64) -> gfx::mat4 { return gfx::translate(float3 { x as f32, y as f32, z as f32 }); }
fn m_rx(a: f64) -> gfx::mat4 { return gfx::rotate(float3 { 1.0, 0.0, 0.0 }, a as f32); }
fn m_ry(a: f64) -> gfx::mat4 { return gfx::rotate(float3 { 0.0, 1.0, 0.0 }, a as f32); }
fn m_rz(a: f64) -> gfx::mat4 { return gfx::rotate(float3 { 0.0, 0.0, 1.0 }, a as f32); }
fn piv_rot(px: f64, py: f64, pz: f64, r: gfx::mat4) -> gfx::mat4 {
    return gfx::mul(m_tr(px, py, pz), gfx::mul(r, m_tr(-px, -py, -pz)));
}


fn ground(u: f64, v: f64) -> f64, f64 {
    let du = u-P0_U;
    let dv = v-P0_V;
    return (DY_V*du-DY_U*dv)/DET, (-DX_V*du+DX_U*dv)/DET;
}

// The return trip passes behind the parapet. Sample distance down
// the curve so a slower turn also slows the feet.
fn route(t: f64) -> f64, f64 {
    let a = 2*PI*t/LOOP-1.05;
    return 0.394+0.236*sin(a), 0.719+0.103*sin(a)-0.054*cos(a);
}

var stride = [0.0; 1081];
fn gait(t: f64) -> f64 {
    if stride[1080] == 0 {
        var x = 0.0;
        var y = 0.0;
        for i in 1081 {
            let u,v = route(i/60.0);
            let a,b = ground(u,v);
            if i > 0 { stride[i] = stride[i-1]+hypot(a-x,b-y); }
            x = a;
            y = b;
        }
    }
    let i = floor(t*60) as i64;
    let distance = mix_value(stride[i],stride[i+1],t*60-i);
    let steps = round(stride[1080]/1.48);
    return distance*steps*2*PI/stride[1080];
}

fn skeleton(cx: f64, cy: f64, heading: f64, ph: f64, torch_x: f64, torch_y: f64) -> gfx::mat4[12] {
    let bob = -0.017 + 0.036 * cos(2.0 * ph);
    let hip_sway = 0.028 * sin(ph);

    let m_root = gfx::mul(m_tr(cx, cy, bob), gfx::mul(m_rz(heading), piv_rot(0.0, 0.0, 0.94, m_rx(hip_sway))));

    let chest_twist = -0.10 * sin(ph);
    let m_chest = gfx::mul(m_root, piv_rot(0.0, 0.0, 1.06, gfx::mul(m_ry(0.09), m_rz(chest_twist))));

    let look_ang = atan2(torch_y - cy, torch_x - cx);
    let rel_look = clamp(atan2(sin(look_ang - heading), cos(look_ang - heading)), -0.65, 0.65);
    let m_head = gfx::mul(m_chest, piv_rot(0.01, 0.0, 1.54, gfx::mul(m_rz(rel_look * 0.55), m_ry(-0.08))));

    let l_hip = 0.395 * sin(ph);
    let l_knee = max(0.0, 0.63 * cos(ph)) + 0.06;
    let m_lt = gfx::mul(m_root, piv_rot(0.0, 0.115, 0.92, m_ry(-l_hip)));
    let m_ls = gfx::mul(m_lt, piv_rot(0.0, 0.115, 0.48, m_ry(l_knee)));

    let r_hip = 0.395 * sin(ph + PI);
    let r_knee = max(0.0, 0.63 * cos(ph + PI)) + 0.06;
    let m_rt = gfx::mul(m_root, piv_rot(0.0, -0.115, 0.92, m_ry(-r_hip)));
    let m_rs = gfx::mul(m_rt, piv_rot(0.0, -0.115, 0.48, m_ry(r_knee)));

    let l_arm = 0.24 * sin(ph + PI);
    let m_lua = gfx::mul(m_chest, piv_rot(0.0, 0.245, 1.44, m_ry(-l_arm)));
    let m_lfa = gfx::mul(m_lua, piv_rot(0.0, 0.265, 1.14, m_ry(-0.28 - max(0.0, l_arm * 0.3))));

    let r_arm = 0.26 * sin(ph);
    let m_rua = gfx::mul(m_chest, piv_rot(0.0, -0.245, 1.44, m_ry(-r_arm)));
    let m_rfa = gfx::mul(m_rua, piv_rot(0.0, -0.265, 1.14, m_ry(-0.22 - max(0.0, r_arm * 0.36))));

    let scarf = gfx::mul(m_chest, piv_rot(0.185, 0.0, 1.40, gfx::mul(m_ry(-0.14 + 0.06 * sin(2.0 * ph)), m_rx(0.10 * sin(ph)))));

    return [
        m_root, m_chest, m_head,
        m_lt, m_ls, m_rt, m_rs,
        m_lua, m_lfa, m_rua, m_rfa,
        scarf,
    ];
}

fn caption(x: f64, y: f64, text: const u8[:]) {
    round_rect(x, y, 22, 6, 1, "rgba(10,17,25,.89)");
    label(text, x+11, y+1.6, "#fff0d6", 2.7, 1);
}

// Touch can end between frames. Hold the spot long enough to inspect it,
// then let the automatic sweep pick up again.
var last_press = -10.0;
var spot_u = 0.0;
var spot_v = 0.0;

export "painted-isometric" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !load_scene() { return; }
    let t = time%LOOP;
    let u,v = route(t);
    let x,y = ground(u,v);
    let next_u,next_v = route(t+0.02);
    let a,b = ground(next_u,next_v);
    let heading = atan2(b-y,a-x);
    let layers = toggle("buffers");
    var aim_u = 0.47+0.285*sin(t*2*PI/LOOP);
    var aim_v = 0.51+0.175*sin(t*2*PI/9.0+0.42);
    if time < last_press { last_press = -10; }
    if press_x() >= 0 {
        last_press = time;
        spot_u = press_x()/160;
        spot_v = press_y()/100;
        if layers {
            spot_u = (spot_u*2)%1.0;
            spot_v = (spot_v*2)%1.0;
        }
    }
    if hover {
        aim_u = if layers { (px/80)%1.0 } else { px/160 };
        aim_v = if layers { (py/50)%1.0 } else { py/100 };
    } else {
        let weight = clamp((last_press+2.5-time)*2,0,1);
        aim_u = mix_value(aim_u,spot_u,weight);
        aim_v = mix_value(aim_v,spot_v,weight);
    }
    let lx,ly = ground(aim_u,aim_v);
    let pose = float4 { u as f32, v as f32, aim_u as f32, aim_v as f32 };
    let bones = skeleton(x,y,heading,gait(t),lx,ly);

    gfx::begin_pass(actor,depth,float4 { 0,0,0,0 });
    gfx::bind(character);
    gfx::bind_texture(gfx::VERTEX,0,mesh,nearest);
    gfx::uniforms(gfx::VERTEX,0,Skeleton { bones, pose });
    gfx::uniforms(gfx::FRAGMENT,0,float4 { lx as f32, ly as f32, 1.4, 0 });
    gfx::draw(9528);
    gfx::end_pass();

    let scene = float4 {
        t as f32, if toggle("normals") { 1 } else { 0 },
        if toggle("shadows") { 1 } else { 0 }, if layers { 1 } else { 0 },
    };
    gfx::begin_screen(float4 { 0,0,0,1 });
    gfx::bind(street);
    gfx::bind_texture(gfx::VERTEX,0,surface,linear);
    gfx::uniforms(gfx::VERTEX,0,pose);
    gfx::bind_texture(gfx::FRAGMENT,0,paint,linear);
    gfx::bind_texture(gfx::FRAGMENT,1,surface,nearest);
    gfx::bind_texture(gfx::FRAGMENT,2,actor,linear);
    gfx::uniforms(gfx::FRAGMENT,0,Params { scene,pose });
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
    if layers {
        rect(79.85,0,0.3,100,"#15202b");
        rect(0,49.85,160,0.3,"#15202b");
        caption(2,2,"PAINT");
        caption(82,2,"NORMALS");
        caption(2,52,"DEPTH");
        caption(82,52,"LIT");
    }
}
