namespace painted_isometric_lesson;
import stage;
import std;
import math;
import gfx;

// The painted quay is static. Its matching surface map comes from
// scripts/quayside.py. Only the walker needs a live skeleton and mesh.
// He is sculpted in scripts/lamplighter.py.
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
        vec4 frame;   // centre in UV, magnification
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
    // Blend only the texels he covers, or the empty ones around him
    // would leave a dark line. Returns his colour and height.
    vec4 figure(vec2 offset,out float cover){
        vec2 st=(offset+vec2(.09,.263))/vec2(.18,.32);
        cover=0.;
        if(any(greaterThan(abs(st-.5),vec2(.495))))return vec4(0.);
        vec2 q=st*vec2(textureSize(walker,0))-.5;
        vec2 f=fract(q);
        vec4 sum=vec4(0.);
        for(int i=0;i<4;i++){
            ivec2 o=ivec2(i&1,i>>1);
            vec4 c=texelFetch(walker,ivec2(floor(q))+o,0);
            float w=(o.x==1?f.x:1.-f.x)*(o.y==1?f.y:1.-f.y)*step(.01,c.a);
            sum+=c*w;
            cover+=w;
        }
        return sum/max(cover,.001);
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
        p=frame.xy+(p-.5)/frame.z;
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
            float seen;
            vec4 mirror=figure(vec2(delta.x+4.*ripple.x,-delta.y*1.14+.006*bristle),seen);
            c=mix(c,mirror.rgb*vec3(.55,.65,.76),wet*seen*.53*(1.-smoothstep(.0,.184,delta.y)));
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
        float cover;
        vec4 person=figure(delta,cover);
        // Alpha stores the height of the animated mesh at this pixel.
        if(!depth || person.a*2.5-.06>h-.05)c=mix(c,person.rgb,cover);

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

let CORNERS = 80883;

let CHAR_VS = embed_shader("vert", """
    #version 450
    layout(set=0,binding=0) uniform sampler2D u_mesh;
    layout(set=1,binding=0) uniform CharVertU {
        mat4 u_bones[25];
        vec4 feet;
    };

    layout(location=0) out vec3 v_world_pos;
    layout(location=1) out vec3 v_world_n;
    layout(location=2) out vec3 v_col;
    layout(location=3) out vec3 v_rest;
    layout(location=4) out vec2 v_cloth;

    const vec3 P0=vec3(.504104,.683055,24.449158);
    const vec3 DX=vec3(.062541,.043150,-.513391);
    const vec3 DY=vec3(.048862,-.055229,.657110);
    const vec3 DZ=vec3(0.,-.105890,-.551937);

    // Triangle corners fill the first rows. Each is the number of a
    // vertex, stored in seven bands below them.
    const int INDEX_ROWS=158;
    const int BAND=27;
    vec3 band(int id,int k){
        return texelFetch(u_mesh,ivec2(id&511,INDEX_ROWS+k*BAND+(id>>9)),0).rgb;
    }

    void main(){
        vec3 corner=floor(texelFetch(u_mesh,ivec2(gl_VertexIndex&511,gl_VertexIndex>>9),0).rgb*255.+.5);
        int id=int(corner.r)*256+int(corner.g);
        vec3 q=floor(band(id,0)*255.+.5)*256.+floor(band(id,1)*255.+.5);
        vec3 rest=q/65535.*4.-2.;
        vec3 n=band(id,2)*2.-1.;
        ivec3 bone=ivec3(floor(band(id,4)*255.+.5));
        vec3 w=band(id,5);
        w/=w.x+w.y+w.z;
        mat4 m=u_bones[bone.x]*w.x+u_bones[bone.y]*w.y+u_bones[bone.z]*w.z;
        vec3 wp=(m*vec4(rest,1.)).xyz;

        // Render the walking pose into a small rectangle around the feet.
        vec3 pr=P0+DX*wp.x+DY*wp.y+DZ*wp.z;
        v_world_pos=wp;
        v_world_n=mat3(m)*n;
        v_col=band(id,3);
        v_rest=rest;
        v_cloth=band(id,6).rg;
        vec2 st=(pr.xy-feet.xy+vec2(.09,.263))/vec2(.18,.32);
        gl_Position=vec4(st.x*2.-1.,1.-st.y*2.,clamp((pr.z-14.)/20.,0.,1.),1.);
    }
    """);

// Paint him the way the street was painted: a dark, cool underlayer, then
// a few flat steps of warm light whose edges follow the bristles.
let CHAR_FS = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 v_world_pos;
    layout(location=1) in vec3 v_world_n;
    layout(location=2) in vec3 v_col;
    layout(location=3) in vec3 v_rest;
    layout(location=4) in vec2 v_cloth;   // open to the sky, gloss
    layout(location=0) out vec4 color;
    layout(set=3,binding=0) uniform Lighting { vec4 light; };

    float hash(vec3 p){
        p=fract(p*vec3(.1031,.1030,.0973));
        p+=dot(p,p.yxz+33.33);
        return fract((p.x+p.y)*p.z);
    }
    float noise(vec3 p){
        vec3 i=floor(p),f=fract(p);
        f=f*f*(3.-2.*f);
        vec2 o=vec2(0.,1.);
        return mix(
            mix(mix(hash(i),hash(i+o.yxx),f.x),mix(hash(i+o.xyx),hash(i+o.yyx),f.x),f.y),
            mix(mix(hash(i+o.xxy),hash(i+o.yxy),f.x),mix(hash(i+o.xyy),hash(i+o.yyy),f.x),f.y),f.z);
    }
    // One lit band with a ragged edge.
    float dabbed(float edge,float v){return smoothstep(edge-.05,edge+.05,v);}

    void main(){
        vec3 eye=vec3(.513391,-.657110,.551937);
        // Strokes are fixed to the resting model, so they travel with the cloth.
        // They run down the garment and lean a little to one side.
        vec3 s=v_rest*vec3(46.,46.,11.)+vec3(0.,0.,v_rest.y*9.+v_rest.x*7.);
        float a=noise(s),b=noise(s*1.9+7.3),wide=noise(v_rest*vec3(13.,13.,6.)+3.1);
        float stroke=.6*a+.4*b-.5;
        vec3 n=normalize(normalize(v_world_n)+.42*vec3(a-.5,b-.5,wide-.5));
        float open=v_cloth.x;

        // Broken colour: neighbouring strokes lean warm or cool, and a dry
        // brush drags the odd streak of slate or ochre across the wool.
        vec3 ink=v_col*v_col;
        float streak=dabbed(.69,noise(s*vec3(1.5,1.5,.8)+19.));
        ink*=mix(vec3(.70,.90,1.35),vec3(1.26,1.02,.66),clamp(.5+2.1*(wide-.5)+.9*stroke,0.,1.));
        ink*=1.+.75*stroke;
        ink=mix(ink,ink*.45+vec3(.030,.052,.066),streak*.62);

        vec3 to=vec3(.74,.58,3.54)-v_world_pos;
        float reach=1./(.35+.085*dot(to,to));
        vec3 l=normalize(to);
        float key=dot(l,n)+.26*stroke;
        float lamp=(.30*dabbed(.02,key)+.38*dabbed(.34,key)+.42*dabbed(.68,key))*reach;

        // The café windows glow from behind him. The harbour sky is cold and wide.
        float window=dabbed(.25,dot(n,normalize(vec3(-.35,.90,.12)))+.22*stroke);
        float sky=clamp(.5+.5*dot(n,normalize(vec3(.25,-.45,.85))),0.,1.);
        sky=.55*sky+.45*dabbed(.62,sky+.16*stroke);
        vec3 torch=normalize(light.xyz-v_world_pos);
        float near=length((light.xyz-v_world_pos).xy);
        float beam=dabbed(.1,dot(torch,n)+.2*stroke)*exp(-.32*near*near);

        // Painters let the figure sink towards the ground and keep the
        // contrast around the head and shoulders.
        float fade=mix(.55,1.,smoothstep(.1,1.35,v_rest.z));
        vec3 lit=ink*(vec3(.085,.085,.16)+vec3(.40,.52,.78)*sky*sky)*(.12+.88*open*open)*fade;
        // The wet street throws some lamplight back up under the chin and cuffs.
        lit+=ink*vec3(.62,.40,.24)*clamp(.45-.55*n.z,0.,1.)*open*fade;
        lit+=ink*vec3(3.3,1.85,.66)*lamp*(.35+.65*open);
        lit+=ink*vec3(1.5,.66,.20)*window*.6*open;
        lit+=ink*vec3(1.5,1.2,.74)*beam*open;

        // Wet edges. The rim breaks up where a dry brush would skip.
        float grazing=1.-clamp(dot(normalize(v_world_n),eye),0.,1.);
        float rim=dabbed(.62,grazing+.35*stroke)*open;
        lit+=rim*(vec3(1.05,.55,.15)*clamp(key+.35,0.,1.)*reach+vec3(.03,.055,.10));
        vec3 h=normalize(l+eye),hs=normalize(normalize(vec3(-.2,.1,.97))+eye);
        float shine=pow(max(0.,dot(n,h)),mix(9.,46.,v_cloth.y))*reach;
        lit+=v_cloth.y*open*(vec3(1.2,.80,.38)*shine+vec3(.24,.32,.42)*pow(max(0.,dot(n,hs)),18.));
        // Nothing in the painting is pure black. Shadows sink into violet.
        lit=mix(vec3(.016,.013,.030),lit,smoothstep(-.02,.09,dot(lit,vec3(.3,.5,.2))));
        color=vec4(sqrt(clamp(lit/(1.+.22*lit),0.,1.)),(max(0.,v_world_pos.z)+.06)/2.5);
    }
    """);

// A Kuwahara filter. Average the four squares touching a pixel, and let
// the calmest one win. Shading settles into flat dabs and edges stay sharp.
let BRUSH_FS = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D walker;
    layout(set=3,binding=0) uniform Bristles { vec4 size; };
    void main(){
        vec2 texel=1./vec2(textureSize(walker,0));
        vec4 here=textureLod(walker,uv,0.);
        color=here;
        if(here.a<.01)return;
        vec3 blend=vec3(0.);
        float total=0.;
        for(int k=0;k<4;k++){
            vec2 way=vec2((k&1)*2-1,(k>>1)*2-1);
            vec3 sum=vec3(0.),square=vec3(0.);
            float count=0.;
            for(int i=0;i<int(size.x);i++)for(int j=0;j<int(size.x);j++){
                vec4 c=textureLod(walker,uv+texel*way*vec2(i,j),0.);
                float w=step(.01,c.a);
                sum+=c.rgb*w;
                square+=c.rgb*c.rgb*w;
                count+=w;
            }
            sum/=count;
            vec3 spread=square/count-sum*sum;
            float busy=spread.r+spread.g+spread.b+.02/count;
            float w=1./(1e-7+busy*busy*busy);
            blend+=sum*w;
            total+=w;
        }
        color.rgb=mix(here.rgb,blend/total,.78);
    }
    """);

struct Skeleton { bones: gfx::mat4[25], feet: float4 }
struct Params { scene: float4, pose: float4, frame: float4 }
var street = gfx::Pipeline { 0 };
var character = gfx::Pipeline { 0 };
var brush = gfx::Pipeline { 0 };
var paint = gfx::Texture { 0 };
var surface = gfx::Texture { 0 };
var actor = [gfx::Texture { 0 }; 2];
var brushed = [gfx::Texture { 0 }; 2];
var depth = [gfx::Texture { 0 }; 2];
var sized = [false; 2];
var mesh = gfx::Texture { 0 };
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
        mesh = gfx::texture2d(512,347);
        linear = gfx::sampler(gfx::LINEAR,gfx::CLAMP);
        nearest = gfx::sampler(gfx::NEAREST,gfx::CLAMP);
        street = gfx::pipeline(LIGHT,QUAY);
        if street.id == 0 { gpu_complain(); }
        brush = screen_shader(BRUSH_FS);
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
fn turned(roll: f64, pitch: f64, yaw: f64) -> gfx::mat4 {
    return gfx::mul(m_rz(yaw),gfx::mul(m_rx(roll),m_ry(pitch)));
}
// Turn a bone about a joint given in the resting pose.
fn joint(parent: gfx::mat4, px: f64, py: f64, pz: f64, r: gfx::mat4) -> gfx::mat4 {
    return gfx::mul(parent,gfx::mul(m_tr(px,py,pz),gfx::mul(r,m_tr(-px,-py,-pz))));
}

fn ground(u: f64, v: f64) -> f64, f64 {
    let du = u-P0_U;
    let dv = v-P0_V;
    return (DY_V*du-DY_U*dv)/DET, (-DX_V*du+DX_U*dv)/DET;
}

// His beat is two straight lines joined by half circles, wide enough to
// walk round. The return trip passes behind the parapet.
let LINE = 5.42;
let BEND = 0.62;
let ROUND = 2*LINE+2*PI*BEND;
fn heading_at(d: f64) -> f64 {
    let lap = floor(d/ROUND);
    let r = d-lap*ROUND;
    return 0.182-2*PI*lap-(clamp(r-LINE,0,PI*BEND)+max(0,r-2*LINE-PI*BEND))/BEND;
}

// Where he is after a given distance. He leans into a turn early, so
// average the heading over a stride.
fn place(d: f64) -> f64, f64, f64 {
    let r = d-floor(d/ROUND)*ROUND;
    let arc = PI*BEND;
    var along = r-LINE/2;
    var left = BEND;
    if r > 2*LINE+arc {
        let a = (r-2*LINE-arc)/BEND;
        along = -LINE/2-BEND*sin(a);
        left = -BEND*cos(a);
    } else if r > LINE+arc {
        along = LINE*1.5+arc-r;
        left = -BEND;
    } else if r > LINE {
        let a = (r-LINE)/BEND;
        along = LINE/2+BEND*sin(a);
        left = BEND*cos(a);
    }
    var heading = 0.0;
    for i in 5 { heading += heading_at(d+(i-2)*0.2)/5; }
    return -0.777+0.9835*along-0.1811*left, -1.258+0.1811*along+0.9835*left, heading;
}

// Distance is the clock of the walk. He shortens his pace round the bends.
fn travelled(t: f64) -> f64 {
    let s = t/LOOP;
    return ROUND*(s-0.17/(4*PI)*sin(4*PI*(s-0.462)))-0.55;
}

let THIGH = 0.44;
let SHIN = 0.41;
let STANCE = 0.62;
fn arch(v: f64) -> f64 { let t = clamp(v,0,1); return t*t*(3-2*t); }

struct Foot { x: f64, y: f64, z: f64, heading: f64, pitch: f64, toes: f64 }

// The boot stays where it landed. It rolls from the heel to the ball,
// then the ankle swings through to the next print.
fn step_foot(cycle: f64, length: f64, offset: f64, side: f64) -> Foot {
    let n = floor(cycle);
    let f = cycle-n;
    let plant = (n+STANCE/2-offset)*length;
    if f < STANCE {
        let heel = 0.36*(1-arch(f/0.11));
        let push = arch((f-0.34)/(STANCE-0.34));
        return print_foot(plant,side,-heel+0.80*push,push*0.80);
    }
    let s = (f-STANCE)/(1-STANCE);
    let from = print_foot(plant,side,0.80,0.80);
    let to = print_foot(plant+length,side,-0.36,0);
    let go = 0.35*s+0.65*arch(s);
    // The toe only just clears the wet stones.
    let lift = 0.045*sin(PI*s)+0.02*sin(2*PI*s);
    let bend = angle_delta(from.heading,to.heading);
    return Foot {
        x: mix_value(from.x,to.x,go), y: mix_value(from.y,to.y,go),
        z: mix_value(from.z,to.z,arch(s*1.25))+lift,
        heading: from.heading+bend*go,
        pitch: mix_value(0.80,-0.36,arch(s*1.12)), toes: 0.80*(1-arch(s*3)),
    };
}

// Pitch above zero raises the heel around the ball. Below zero it raises
// the toe around the heel.
fn print_foot(distance: f64, side: f64, pitch: f64, toes: f64) -> Foot {
    let x,y,heading = place(distance);
    let out = heading+side*0.16;
    let pivot = if pitch > 0 { 0.115 } else { -0.055 };
    let forward = pivot-pivot*cos(pitch)+0.09*sin(pitch);
    let z = 0.09*cos(pitch)+pivot*sin(pitch);
    let across = side*0.068;
    return Foot {
        x: x+cos(out)*forward-sin(heading)*across,
        y: y+sin(out)*forward+cos(heading)*across,
        z: z, heading: out, pitch: pitch, toes: toes,
    };
}

struct Leg { thigh: gfx::mat4, shin: gfx::mat4, foot: gfx::mat4, toe: gfx::mat4, swing: f64 }

// Two bones, a hip and a known ankle leave one unknown: how far the knee bends.
fn reach(hips: gfx::mat4, heading: f64, f: Foot, side: f64) -> Leg {
    let hip = gfx::mul(hips,float4 { 0, (0.1*side) as f32, 0.94, 1 });
    let dx = f.x-hip.x;
    let dy = f.y-hip.y;
    let forward = cos(heading)*dx+sin(heading)*dy;
    let left = cos(heading)*dy-sin(heading)*dx;
    let down = hip.z-f.z;
    let out = atan2(left,down);
    let drop = hypot(left,down);
    let d = min(hypot(forward,drop),THIGH+SHIN-0.003);
    let lead = acos((THIGH*THIGH+d*d-SHIN*SHIN)/(2*THIGH*d));
    let knee = PI-acos((THIGH*THIGH+SHIN*SHIN-d*d)/(2*THIGH*SHIN));
    let swing = atan2(forward,drop)+lead;
    let y = 0.1*side;
    let base = gfx::mul(m_tr(hip.x,hip.y,hip.z),gfx::mul(turned(out,-swing,heading+side*0.08),m_tr(0,-y,-0.94)));
    let shin = joint(base,0,y,0.50,m_ry(knee));
    let ankle = gfx::mul(shin,float4 { 0, y as f32, 0.09, 1 });
    let foot = gfx::mul(m_tr(ankle.x,ankle.y,ankle.z),gfx::mul(turned(0,f.pitch,f.heading),m_tr(0,-y,-0.09)));
    let toe = joint(foot,0.115,y,0.02,m_ry(-f.toes));
    return Leg { thigh: base, shin: shin, foot: foot, toe: toe, swing: swing };
}

// Weight drops onto each step. Shoulders answer the hips late, the free
// arm later still, and the coat and scarf last of all.
fn skeleton(cx: f64, cy: f64, heading: f64, distance: f64, glance: f64) -> gfx::mat4[25] {
    let length = ROUND/12;
    let c = distance/length;
    let turn = 2*PI*c;
    let over = cos(turn-2*PI*0.29);      // 1 with his weight on the left foot
    let sway = 0.030*over;
    let bob = 0.024*cos(2*turn-4*PI*0.33)-0.006*cos(turn);
    let hips = gfx::mul(m_tr(cx-sin(heading)*sway,cy+cos(heading)*sway,bob-0.046),
        gfx::mul(m_rz(heading),joint(m_tr(0,0,0),0,0,0.94,
            turned(0.075*cos(turn-1.35),0.05,-0.13*cos(turn)))));

    let left = reach(hips,heading,step_foot(c,length,0,1),1);
    let right = reach(hips,heading,step_foot(c+0.5,length,0.5,-1),-1);

    let spine = joint(hips,0,0,1.02,turned(-0.07*cos(turn-1.5),0.07,0.10*cos(turn-0.25)));
    let chest = joint(spine,-0.01,0,1.20,
        turned(-0.075*cos(turn-1.75),0.13+0.022*cos(2*turn-0.6),0.13*cos(turn-0.45)));
    let head = joint(chest,-0.01,0,1.52,
        turned(0.07*cos(turn-1.6)+0.04,-0.12-0.035*cos(2*turn-1.5),glance*0.75-0.10*cos(turn-0.4)));

    // One arm swings from the shoulder. The other hand stays in its pocket.
    let swing = -cos(turn-0.35);
    let late = -cos(turn-0.80);
    let arm_l = joint(chest,-0.015,0.18,1.42,turned(-0.21+0.03*over,-0.20-0.36*swing,-0.08));
    let fore_l = joint(arm_l,-0.02,0.28,1.15,turned(-0.04,-0.30-0.20*(1+late)/2,-0.25));
    let hand_l = joint(fore_l,0.02,0.36,0.91,turned(0.05,-0.10-0.24*(-cos(turn-1.5)),-0.2));
    let arm_r = joint(chest,-0.015,-0.18,1.42,turned(0.15-0.02*over,0.10+0.06*swing,0.10));
    let fore_r = joint(arm_r,-0.02,-0.28,1.15,turned(0.30,-0.62+0.04*swing,0));
    let hand_r = joint(fore_r,0.02,-0.36,0.91,turned(0.10,0.25,0));

    // Each half of the coat rides over the thigh beneath it and falls back late.
    let drag = 0.05*cos(2*turn-2.2);
    let fan = 0.05*sin(turn-1.2);
    let front_l = joint(hips,0.02,0.1,0.98,turned(0.05+fan,-0.04-0.62*max(0,left.swing-0.12)+drag,0));
    let front_r = joint(hips,0.02,-0.1,0.98,turned(-0.05+fan,-0.04-0.62*max(0,right.swing-0.12)+drag,0));
    let trail_l = 0.09+0.40*max(0,0.10-left.swing)+0.10*cos(turn-3.6);
    let trail_r = 0.09+0.40*max(0,0.10-right.swing)-0.10*cos(turn-3.6);
    let back_l = joint(hips,-0.04,0.1,0.98,turned(0.05+fan,trail_l+drag,0));
    let back_r = joint(hips,-0.04,-0.1,0.98,turned(-0.05+fan,trail_r+drag,0));

    let scarf = joint(chest,0.13,0.04,1.45,turned(0.12*cos(turn-2.2),-0.10-0.07*cos(2*turn-1.6),0));
    let scarf_end = joint(scarf,0.185,0.06,1.22,turned(0.20*cos(turn-2.9),-0.05-0.16*cos(2*turn-2.5),0));
    let satchel = joint(hips,-0.10,-0.16,1.02,
        turned(-0.05-0.06*(1+cos(turn-2.6)),0.08*cos(2*turn-2.4)+0.07*cos(turn-0.8),0));

    return [
        hips, spine, chest, head,
        left.thigh, left.shin, left.foot, left.toe,
        right.thigh, right.shin, right.foot, right.toe,
        arm_l, fore_l, hand_l, arm_r, fore_r, hand_r,
        front_l, front_r, back_l, back_r,
        scarf, scarf_end, satchel,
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
var glance = 0.0;
var last_time = -10.0;

export "painted-isometric" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !load_scene() { return; }
    let t = time%LOOP;
    let walked = travelled(t);
    let x,y,heading = place(walked);
    let u = P0_U+DX_U*x+DY_U*y;
    let v = P0_V+DX_V*x+DY_V*y;
    let layers = toggle("buffers");
    let close = toggle("closeup");
    let zoom = if close { 2.4 } else { 1.0 };
    let cam_u = clamp(u,0.5/zoom,1-0.5/zoom);
    let cam_v = clamp(v-0.085,0.5/zoom,1-0.5/zoom);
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
        spot_u = cam_u+(spot_u-0.5)/zoom;
        spot_v = cam_v+(spot_v-0.5)/zoom;
    }
    if hover {
        aim_u = if layers { (px/80)%1.0 } else { px/160 };
        aim_v = if layers { (py/50)%1.0 } else { py/100 };
        aim_u = cam_u+(aim_u-0.5)/zoom;
        aim_v = cam_v+(aim_v-0.5)/zoom;
    } else {
        let weight = clamp((last_press+2.5-time)*2,0,1);
        aim_u = mix_value(aim_u,spot_u,weight);
        aim_v = mix_value(aim_v,spot_v,weight);
    }
    let lx,ly = ground(aim_u,aim_v);
    let pose = float4 { u as f32, v as f32, aim_u as f32, aim_v as f32 };
    let look = atan2(ly-y,lx-x)-heading;
    let turn = clamp(atan2(sin(look),cos(look)),-0.6,0.6);
    // Ease the glance towards the light. After a seek, jump straight there.
    if abs(time-last_time) > 0.25 { glance = turn; }
    else { glance = mix_value(glance,turn,1-exp(-5*abs(time-last_time))); }
    last_time = time;
    let bones = skeleton(x,y,heading,walked,glance);

    // Use more pixels for him when the camera moves in.
    let k = if close { 1 } else { 0 };
    if !sized[k] {
        let w = if close { 768 } else { 384 };
        let h = if close { 864 } else { 432 };
        actor[k] = gfx::texture2d(w,h,gfx::RGBA8,gfx::SAMPLED | gfx::COLOR_TARGET);
        brushed[k] = gfx::texture2d(w,h,gfx::RGBA8,gfx::SAMPLED | gfx::COLOR_TARGET);
        depth[k] = gfx::depth_target(w,h);
        sized[k] = true;
    }
    gfx::begin_pass(actor[k],depth[k],float4 { 0,0,0,0 });
    gfx::bind(character);
    gfx::bind_texture(gfx::VERTEX,0,mesh,nearest);
    gfx::uniforms(gfx::VERTEX,0,Skeleton { bones, pose });
    gfx::uniforms(gfx::FRAGMENT,0,float4 { lx as f32, ly as f32, 1.4, 0 });
    gfx::draw(CORNERS);
    gfx::end_pass();

    gfx::begin_pass(brushed[k],gfx::Texture { 0 },float4 { 0,0,0,0 });
    gfx::bind(brush);
    gfx::bind_texture(gfx::FRAGMENT,0,actor[k],nearest);
    gfx::uniforms(gfx::FRAGMENT,0,float4 { if close { 5 } else { 3 }, 0,0,0 });
    gfx::draw(3);
    gfx::end_pass();

    let scene = float4 {
        t as f32, if toggle("normals") { 1 } else { 0 },
        if toggle("shadows") { 1 } else { 0 }, if layers { 1 } else { 0 },
    };
    let frame = float4 { cam_u as f32, cam_v as f32, zoom as f32, 0 };
    gfx::begin_screen(float4 { 0,0,0,1 });
    gfx::bind(street);
    gfx::bind_texture(gfx::VERTEX,0,surface,linear);
    gfx::uniforms(gfx::VERTEX,0,pose);
    gfx::bind_texture(gfx::FRAGMENT,0,paint,linear);
    gfx::bind_texture(gfx::FRAGMENT,1,surface,nearest);
    gfx::bind_texture(gfx::FRAGMENT,2,brushed[k],nearest);
    gfx::uniforms(gfx::FRAGMENT,0,Params { scene,pose,frame });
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
