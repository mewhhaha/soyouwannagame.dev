namespace exploded_view_lesson;
import stage;
import std;
import math;
import vec;
import gfx;

let CELL = 10944;
let OPAQUE = 214686;
let ROWS = 116;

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
    layout(location=1) out vec3 normal;
    layout(location=2) flat out int part;
    layout(location=3) flat out int finish;
    layout(location=4) out float distanceToEye;
    layout(location=5) out vec2 screenUV;
    void main() {
        int i=gl_VertexIndex+int(offsets[0].w);
        ivec2 at=ivec2(i%2048,i/2048);
        ivec2 band=ivec2(0,textureSize(mesh,0).y/3);
        vec3 v=round(texelFetch(mesh,at,0).rgb*255.)*256.+round(texelFetch(mesh,at+band,0).rgb*255.);
        vec3 attr=round(texelFetch(mesh,at+band*2,0).rgb*255.);
        finish=int(attr.r);
        vec2 xy=(attr.gb-128.)/127.;
        vec3 n=vec3(xy,1.-abs(xy.x)-abs(xy.y));
        if(n.z<0.) n.xy=(1.-abs(n.yx))*sign(n.xy);
        normal=attr.g==0.?vec3(0.):normalize(n);
        part=int(v.y)/4096;
        local=vec3(v.x/128.-256.,mod(v.y,4096.)/32.-32.,v.z/128.-256.);
        vec3 p=local+offsets[part].xyz;
        // The screws turn about their own axes. Lens groups share an axis.
        float t=offsets[part].w;
        if(part==3 || part>=7){
            mat2 spin=mat2(cos(t),sin(t),-sin(t),cos(t));
            if(part==3){
                vec2 pivot=vec2(sign(p.x)*29.,1.);
                p.xz=pivot+spin*(p.xz-pivot);
                normal.xz=spin*normal.xz;
            }else{
                p.xy=spin*p.xy;
                normal.xy=spin*normal.xy;
                if(finish==9)local.xy=p.xy;
            }
        }
        distanceToEye=dot(eye.xyz,p);
        gl_Position=vec4((dot(right.xyz,p)-right.w)*eye.w/80.,
                         (dot(up.xyz,p)-up.w)*eye.w/50.,
                         .5-distanceToEye*.003,1.);
        screenUV=gl_Position.xy*vec2(.5,-.5)+.5;
    }
    """);

let FINISH = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 local;
    layout(location=1) in vec3 normal;
    layout(location=2) flat in int part;
    layout(location=3) flat in int finish;
    layout(location=4) in float distanceToEye;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D ink;
    layout(set=3,binding=0) uniform Studio { vec4 view; vec4 state; };
    const float TAU=6.2831853;
    float grain(vec3 p){
        vec3 a=fract(p*.1031);a+=dot(a,a.yzx+33.33);
        return fract((a.x+a.y)*a.z);
    }
    float panel(vec2 p,vec2 size,float blur){
        vec2 q=abs(p)-size;
        return 1.-smoothstep(-blur,blur,max(q.x,q.y));
    }
    // A tall softbox, overhead diffuser, black flags and warm strip light.
    // The width of each reflected edge depends on the surface roughness.
    vec3 studio(vec3 r,float blur){
        float x=r.x+.24*r.z, y=r.y-.12*r.x;
        vec3 light=mix(vec3(.115,.12,.14),vec3(.59,.66,.75),smoothstep(-.8,.85,y));
        light+=vec3(.76,.82,.92)*smoothstep(.72-blur,.82+blur,y);
        light*=1.-.78*panel(vec2(x,y+.13),vec2(.76,.25),blur);
        light+=vec3(.94,.97,1.)*panel(vec2(x+.59,y-.24),vec2(.18,.62),blur);
        light+=vec3(1.,.89,.71)*panel(vec2(x-.82,y-.18),vec2(.092,.84),blur);
        light+=vec3(.64,.76,.98)*panel(vec2(x,y+.74),vec2(.96,.074),blur);
        return light;
    }
    float transfer(float x,float y){
        return texture(ink,vec2(x,y/640.)).r;
    }
    void main(){
        vec3 v=view.xyz;
        vec3 n=dot(normal,normal)>.001?normalize(normal):normalize(cross(dFdx(local),dFdy(local)));
        if(dot(n,v)<0.)n=-n;
        vec3 p=local;
        vec3 r=reflect(-v,n);
        float key=max(0.,dot(n,normalize(vec3(-.43,.83,.47))));
        float rim=pow(1.-clamp(dot(n,v),0.,1.),4.);
        float rough=grain(floor(p*9.3))-.5;
        float radius=length(p.xy);
        float a=atan(p.x,p.y)/TAU;
        float occlusion=1.;
        float open=state.x;
        // Anodised barrel, rubber, satin aluminium, polished steel and plating.
        vec3 paint=vec3(.056,.063,.071);
        float gloss=.16;
        float blur=.17;
        if(finish==2 || finish==7 || finish==15 || finish==23){
            paint=finish==7?vec3(.77):vec3(.038,.042,.049);
            gloss=.068;
        }
        if(finish==3){
            float g=grain(floor(p*3.1));
            paint=vec3(.068,.063,.058)+.041*g;
            gloss=.106+.066*g+.09*rough;
        }
        if(finish==4 || finish==19 || finish==16 || finish==5 || finish==6 || finish==21){
            float brush=grain(floor(p*vec3(.38,15.,14.)))-.5;
            paint=vec3(.31,.315,.32)+.064*brush;
            gloss=.528+.055*brush;
            blur=.233;
            if(finish==16 || finish==5){paint=vec3(.135);gloss=.74;blur=.071;}
            if(finish==6){paint=vec3(.115,.12,.13);gloss=.32;blur=.115;}
            if(finish==21){paint=vec3(.17,.18,.2);gloss=.28;}
        }
        if(finish==8){paint=vec3(.77,.048,.018);gloss=.126;blur=.073;}
        if(finish==10 || finish==26){paint=vec3(.033,.265,.182);gloss=.107;}
        if(finish==12){paint=vec3(.76,.321,.046);gloss=.17;}
        if(finish==20 && abs(n.z)<.72){
            // Fine axial knurling with a bevel on each tooth.
            float f=fract(a*120.);
            float bevel=smoothstep(.04,.31,f)-smoothstep(.69,.96,f);
            n=normalize(n+vec3(n.y,-n.x,0)*(.54*sin(TAU*f)));
            r=reflect(-v,n);
            gloss=.21*bevel;
            paint*=.43+.65*bevel;
            blur=.32;
        }
        vec3 c=paint*(.46+.47*key+.13*n.y)+studio(r,blur)*(gloss+.22*rim);
        c+=rough*.025;
        if(finish==5)c*=vec3(1.11,.754,.382);
        if(finish==11){
            vec2 q=p.xy/vec2(12.,8.);
            float h=.95*q.x+.46*q.y+1.23*v.x;
            c=vec3(.057,.092,.146)+vec3(.036,.4,.324)*exp(-1.3*h*h);
            c+=vec3(.41,.084,.25)*exp(-1.6*(h+1.6)*(h+1.6));
            c+=vec3(.12,.14,.29)*exp(-3.*(h+.73)*(h+.73));
            c+=.16*panel(vec2(h-.45,q.y),vec2(.33,1.3),.2);
            c+=rough*.039;
        }
        if(finish==14 || finish==24){
            c=vec3(.024,.031,.047)+.19*studio(r,.1);
            c+=vec3(.068,.095,.123)*smoothstep(-1.,1.,.065*p.y-.043*p.x+v.x);
        }
        if(finish==14){
            float sky=smoothstep(.01,.055,.014*p.x+.033*p.y-.37*v.x-.3);
            c+=sky*vec3(.045,.054,.062);
        }
        if(finish==22){
            float edge=fract(a*9.+(12.-radius)*.088);
            c=vec3(.092,.108,.122)*(.57+edge)+.092*studio(r,.21);
            c*=smoothstep(0.,.04,edge)*(.8+.2*sin(floor(a*9.)*5.));
        }
        if(finish==10 || finish==26){
            vec2 b=p.xy;
            float t=fract((b.y+.62*min(abs(b.x),abs(b.y)))*1.48);
            c+=vec3(.039,.098,.042)*(1.-smoothstep(.08,.27,abs(t-.5)));
            if(finish==26){
                vec2 pad=fract(b*vec2(.78,.89))-.5;
                if(length(pad)<.19 && grain(floor(b*vec2(.78,.89)).xyx)>.7)c=vec3(.73,.55,.31);
            }
        }
        if(finish==19 && n.z>.98 && p.z>8. && abs(p.y-21.38)<2.06){
            c*=1.-.955*transfer(.5+p.x*.0169,48.-(p.y-21.38)*22.);
        }
        if(part==2 && finish==4 && n.z>.99 && p.x>19. && abs(p.y-18.)<1.46){
            c*=1.-.91*transfer(.5+(p.x-25.)*.024,464.-(p.y-18.)*35.);
        }
        if(finish==13 && radius>15.2 && abs(p.z-14.42)<1.17){
            float number=transfer(.5+1.94*a,565.+(p.z-14.42)*39.);
            c=mix(c,vec3(.94,.91,.82),number);
        }
        if(finish==17 && n.z>.9 && p.z>31.46){
            float text=p.y>0.?transfer(.5+a*1.72,141.-(radius-13.29)*23.):
                              transfer(.5+atan(p.x,-p.y)/TAU*1.72,220.+(radius-13.29)*23.);
            c=mix(c,vec3(.91,.887,.835),text);
        }
        if((finish==18 || finish==25) && n.y>.93){
            bool large=finish==18;
            vec2 q=large?(p.xz-vec2(21.,0.))/5.39:(p.xz-vec2(-15.,-1.7))/3.43;
            float f=atan(q.x,-q.y)/TAU;
            float d=length(q);
            float letters=transfer(.5+f,(large?302.:389.)-(d-.70)*196.);
            if(d>.51 && d<.88)c=mix(c,vec3(.94),letters);
            if(d>.87 && abs(fract(48.*f)-.5)<.084)c+=.47;
            if(d<.48)c+=.042+.025*sin(164.*d);
        }
        // Broad contact shadows on the rest pose fade as the parts lift.
        if(part==0){
            if(p.z>8. && p.z<8.5)occlusion*=1.-.69*exp(-.51*abs(radius-15.6));
            occlusion*=1.-.53*exp(-.62*abs(p.y-15.))*(1.-open);
            occlusion*=1.-.49*exp(-.75*abs(p.y+15.95));
        }
        if(part==2 && n.y>.9 && abs(p.y-20.42)<.2){
            float gap=min(length(p.xz-vec2(21.,0.))-5.68,length(p.xz+vec2(15.,1.7))-3.72);
            gap=min(gap,length(p.xz-vec2(-25.,2.4))-3.52);
            occlusion*=1.-.74*exp(-.73*max(0.,min(gap,abs(p.x)-10.8)));
        }
        if(part>=7 && part!=9 && radius<13. && dot(n.xy,p.xy)<-5.)occlusion*=.47;
        // A strip light passes over the metal as the mount releases and locks.
        float band=1.-smoothstep(.0,9.,abs(p.x+.32*p.y+.52*p.z-state.y));
        c+=vec3(.69,.78,.85)*band*gloss*state.z;
        c*=occlusion;
        c=min(c,.84)+.16*(1.-exp(-6.25*max(c-.84,0.)));
        color=vec4(c,.5+distanceToEye/266.);
    }
    """);

// Composite the two optical cells over the opaque assembly. Reject the
// hidden faces against the depth saved before the studio sweep is added.
let GLASS = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 local;
    layout(location=1) in vec3 normal;
    layout(location=2) flat in int part;
    layout(location=4) in float distanceToEye;
    layout(location=5) in vec2 screenUV;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D picture;
    layout(set=3,binding=0) uniform Studio { vec4 view; vec4 state; };
    const float TAU=6.2831853;
    float panel(vec2 p,vec2 size,float blur){
        vec2 q=abs(p)-size;
        return 1.-smoothstep(-blur,blur,max(q.x,q.y));
    }
    void main(){
        vec3 v=view.xyz;
        if(dot(normal,v)<0.)discard;
        float z=texture(picture,screenUV).a;
        if((z-.5)*266.>distanceToEye+.46)discard;
        float open=smoothstep(.19,.62,state.x);
        vec2 p=local.xy/(part==8?9.35:10.95);
        if(v.z<0.) p.x=-p.x;
        vec2 shift=vec2(v.x,v.y)*vec2(.32,.23);
        if(v.z<0.) shift.x=-shift.x;
        float d=length(p);
        vec2 q=p+shift;
        float aperture=length(q)*cos(mod(atan(q.y,q.x),TAU/9.)-TAU/18.);
        vec3 c=vec3(.018,.021,.029);
        // Recessed pupil, baffles and reflections from successive elements.
        c+=vec3(.072,.114,.117)*smoothstep(.38,.4,aperture)*(1.-smoothstep(.43,.88,aperture));
        c+=vec3(.023,.037,.036)*pow(.5+.5*cos(length(q)*88.),6.)*smoothstep(.52,.61,length(q));
        c+=vec3(.123,.045,.147)*exp(-17.*abs(length(p-.32*shift)-.89));
        c+=vec3(.028,.16,.135)*exp(-48.*abs(length(q+.12*shift)-.58));
        c+=vec3(.022,.055,.14)*smoothstep(.25,1.,d);
        vec2 a=p+shift*(part==8?1.32:.76);
        a.x+=state.w;
        a*=mat2(.94,-.342,.342,.94);
        a*=1.+.27*dot(a,a);
        c+=vec3(.14,.28,.42)*panel(a-vec2(.33,.51),vec2(.56,.29),.23);
        c+=vec3(.63,.8,.93)*panel(a-vec2(.4,.55),vec2(.34,.112),.028);
        c+=vec3(.26,.31,.52)*panel(a-vec2(.4,.73),vec2(.34,.028),.02);
        c+=vec3(.33,.5,.89)*panel(a-vec2(.69,.26),vec2(.09,.053),.035);
        c+=vec3(.12,.39,.26)*panel(q+vec2(.31,.22),vec2(.062,.035),.026);
        c+=vec3(.15,.16,.12)*panel(q+vec2(.41,.19),vec2(.018,.014),.012);
        c+=vec3(.4,.11,.14)*exp(-112.*dot(q+vec2(.45,.37),q+vec2(.45,.37)));
        float edge=smoothstep(.82,1.,d);
        float fresnel=pow(1.-clamp(dot(normalize(normal),v),0.,1.),3.);
        vec3 tint=part==8?vec3(.039,.155,.143):vec3(.088,.098,.25);
        vec3 coated=tint*(.56+fresnel)+max(vec3(0.),c-.135)*1.32;
        float opacity=clamp(.26+.55*edge+.71*fresnel+max(c.g,c.b)*.73,0.,1.);
        color=vec4(mix(c,coated,open)*(1.-.65*edge),mix(1.,opacity,open));
    }
    """);

// The alpha channel holds linear depth, leaving zero for the studio sweep.
// Compare samples on opposite sides so sloping faces don't shadow themselves.
let BLIT = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D picture;
    layout(set=3,binding=0) uniform Floor {vec4 base; vec4 footprint;};
    float shadow(vec2 p,vec2 size){
        vec2 q=p/size;
        return exp(-dot(q,q));
    }
    void main(){
        vec4 c=texture(picture,uv);
        if(c.a==0.){
            vec2 p=uv-vec2(.51,.57);
            vec3 paper=mix(vec3(.056,.067,.085),vec3(.39,.445,.495),exp(-3.9*dot(p,p)));
            paper+=vec3(.082,.071,.061)*smoothstep(.41,.9,uv.y);
            vec2 q=uv-base.xy;
            float along=q.y-q.x*footprint.z;
            q.y-=q.x*footprint.z*.18;
            paper*=1.-.52*shadow(q,base.zw)-.24*shadow(q,base.zw*vec2(.85,.52));
            paper*=1.-.46*shadow(vec2(q.x-footprint.x,along),vec2(footprint.y,base.w*.85));
            paper*=1.-.34*shadow(vec2(q.x-footprint.w,along),vec2(footprint.y*.78,base.w));
            float noise=fract(52.982*fract(dot(gl_FragCoord.xy,vec2(.06711,.005837))));
            color=vec4(paper+.007*(noise-.5),1.);
            return;
        }
        float ao=0.;
        vec2 texel=1./vec2(textureSize(picture,0));
        for(int i=0;i<8;i++){
            float a=float(i)*2.39996;
            vec2 d=vec2(cos(a),sin(a))*texel*(3.+float(i*i)*.56);
            vec2 diff=(vec2(texture(picture,uv+d).a,texture(picture,uv-d).a)-c.a)*266.;
            // One unit of quantisation on a slope must never register as an edge.
            vec2 horizon=clamp(diff,-7.,7.)*(1.-smoothstep(7.,23.,abs(diff)));
            ao+=smoothstep(1.09,4.,horizon.x+horizon.y);
        }
        vec3 nearColor=texture(picture,uv+texel*vec2(.48,.48)).rgb
                          +texture(picture,uv+texel*vec2(-.48,.48)).rgb
                          +texture(picture,uv+texel*vec2(.48,-.48)).rgb
                          +texture(picture,uv-texel*vec2(.48,.48)).rgb;
        color=vec4(mix(c.rgb,.25*nearColor,.48)*max(.36,1.-ao*.105),1.);
    }
    """);

struct View { right: float4, up: float4, eye: float4, offsets: float4[12] }
var mesh = gfx::Texture { 0 };
var model = gfx::Pipeline { 0 };
var glass = gfx::Pipeline { 0 };
var ink = gfx::Texture { 0 };
var printed = false;
var copy = gfx::Pipeline { 0 };
var picture = gfx::Texture { 0 };
var depth = gfx::Texture { 0 };
var sampler = gfx::Sampler { 0 };
var loaded = false;

// The same timeline can be evaluated at any frame, including after a seek.
// Each moving group has a release time. Outer pieces clear the inner ones first.
fn ramp(x: f64, start: f64, end: f64) -> f64 {
    let v = clamp((x-start)/(end-start),0.0,1.0);
    return v*v*(3-2*v);
}

struct Phase { progress: f64, closing: bool, manual: bool }

fn travel(phase: Phase, delay: f64) -> f64 {
    if phase.manual { return ramp(phase.progress,delay*0.52,1.0); }
    if phase.closing {
        // Seat the inner components before the housings, with a firm stop.
        let v = clamp((phase.progress-(0.52-delay)*0.92)/0.46,0.0,1.0);
        return (1-v*v)*(1-ramp(v,0.84,1.0));
    }
    // A quick lift, a short coast past the mark and one damped correction.
    let v = (phase.progress-delay)/0.48;
    return 1.048*ramp(v,0.0,0.61)-0.055*ramp(v,0.61,0.84)+0.007*ramp(v,0.84,1.0);
}

fn assembly(phase: Phase, delay: f64, y: f64, z: f64, turn: f64 = 0.0) -> float4 {
    let d = travel(phase,delay);
    return float4 { 0,(d*y) as f32,(d*z) as f32,turn as f32 };
}

fn pose(phase: Phase, unlock: f64) -> float4[12] {
    let zero = float4 { 0,0,0,0 };
    // Carry the loose screws with the top plate after they clear its threads.
    let plate = assembly(phase,0.32,22,0);
    var screws = assembly(phase,0.0,9,0,travel(phase,0.0)*4*PI);
    screws.y += plate.y;
    let twist = unlock*0.53;
    return [zero,assembly(phase,0.52,0,13),
            plate,screws,
            assembly(phase,0.45,0,-28),assembly(phase,0.30,0,-55),assembly(phase,0.15,0,-80),
            assembly(phase,0.45,0,29,twist),assembly(phase,0.38,0,44,twist),
            assembly(phase,0.31,0,60,twist-0.8*travel(phase,0.31)),
            assembly(phase,0.24,0,76,twist+1.36*travel(phase,0.24)),
            assembly(phase,0.17,0,91,twist-0.66*travel(phase,0.17))];
}

// Round off changes of framing when a different part becomes the widest point.
fn wider(x: f64, y: f64, softness: f64) -> f64 {
    let overlap = max(softness-abs(x-y),0.0);
    return max(x,y)+overlap*overlap/(4*softness);
}

// Generated from the same vertices as the atlas, in assembled coordinates.
struct Bounds { x0: f64, x1: f64, y0: f64, y1: f64, z0: f64, z1: f64 }
let BOUNDS = [
    Bounds { -35.52, 35.52, -19.09, 16.16, -8.4, 15.25 },
    Bounds { -14.26, 14.26, -14.25, 14.25, 8.65, 10.66 },
    Bounds { -32.73, 32.73, 15.06, 26.16, -10.62, 8.52 },
    Bounds { -30.32, 30.32, 13.66, 21.62, -0.32, 2.32 },
    Bounds { -16.0, 16.0, -11.5, 11.5, -7.45, -3.78 },
    Bounds { -30.0, 30.0, -15.81, 14.19, -11.05, -7.74 },
    Bounds { -32.45, 32.45, -17.5, 15.56, -18.09, -7.95 },
    Bounds { -15.55, 15.55, -15.56, 15.56, 10.25, 16.2 },
    Bounds { -14.1, 14.1, -14.09, 14.09, 15.9, 18.62 },
    Bounds { -14.5, 14.5, -14.5, 14.5, 18.65, 19.94 },
    Bounds { -16.33, 16.33, -16.34, 16.34, 19.9, 28.5 },
    Bounds { -15.75, 15.75, -15.75, 15.75, 27.52, 32.4 },
];

fn project(x: f64, y: f64, z: f64, axis: float4) -> f64 {
    return x*axis.x + y*axis.y + z*axis.z - axis.w;
}

fn callout(view: View, part: i64, y: f64, z: f64, above: bool, text: const u8[:], reveal: f64) {
    if reveal<=0 { return; }
    opacity(ramp(reveal,0.0,0.35));
    let pos = view.offsets[part];
    // From behind, place the dots on the exposed sides of the electronics.
    let side = if (part==4 || part==5) && view.eye.z<0 { 8.0*view.eye.x } else { 0.0 };
    let x = 80+project(side,y+pos.y,z+pos.z,view.right)*view.eye.w;
    let py = 50-project(side,y+pos.y,z+pos.z,view.up)*view.eye.w;
    let end = if above { 13.0 } else { 87.0 };
    line_w(x,py,x,py+(end-py)*ramp(reveal,0.0,0.74),"rgba(188,227,255,0.65)",0.21);
    ell(x,py,1.02,1.02,INK);
    ell(x,py,0.64,0.64,"#ffca73");
    opacity(ramp(reveal,0.45,1.0));
    label(text,x,if above { 7.0 } else { 89.0 },"#e1edff",3.9,1);
}

export "exploded-view" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready(1920,1200) { return; }
    if model.id == 0 {
        model = gfx::pipeline(PARTS,FINISH,gfx::PipelineDesc { depth_test:true, depth_write:true, .. });
        glass = gfx::pipeline(PARTS,GLASS,gfx::PipelineDesc { blend:gfx::BLEND_ALPHA, .. });
        ink = gfx::texture2d(2048,640);
        copy = screen_shader(BLIT);
        mesh = gfx::texture2d(2048,ROWS*3);
        sampler = gfx::sampler(gfx::LINEAR,gfx::CLAMP);
        picture = gfx::texture2d(1920,1200,gfx::RGBA8,gfx::SAMPLED|gfx::COLOR_TARGET);
        depth = gfx::depth_target(1920,1200);
    }
    if !loaded { loaded = gpu_upload_art(mesh.id,"meshes/lumen.png"); }
    if !printed { printed = gpu_upload_art(ink.id,"meshes/lumen-print.png"); }
    if !loaded || !printed { return; }
    // The local offsets drive all render passes and the screen-space labels.
    let spread = number_control("spread",100);
    let auto = toggle("cycle");
    let t = time%10.0;
    let closing = t>=6.5;
    let progress = if !auto { spread/100 } else if closing { (t-6.5)/2.54 } else { (t-0.74)/2.44 };
    let phase = Phase { progress,closing,!auto };
    let unlock = if auto { ramp(t,0.51,1.02)-ramp(t,8.69,9.12) } else { ramp(progress,0.0,0.15) };
    let parts = pose(phase,unlock);
    let u = clamp(parts[11].z/91.0,0.0,1.0);
    // Lead the release with a push in. Catch the final lock with a smaller recoil.
    let swing = ramp(t,0.83,2.7)-ramp(t,7.36,9.21);
    let drift = ramp(t,2.7,6.83)-ramp(t,6.83,9.34);
    let push = ramp(t,0.16,0.93)-ramp(t,0.93,1.49);
    let kick = ramp(t,8.91,9.12)-ramp(t,9.12,9.37);
    let orbit = 21-33*swing+11*drift+4*push-2*kick;
    let a = (number_control("yaw",-56)+(if auto { orbit } else { 0.0 }))*PI/180;
    let b = (number_control("tilt",20)+(if auto { -6*push+3*swing-6*drift+kick } else { 0.0 }))*PI/180;
    let zero = float4 { 0,0,0,0 };
    let sweep = ramp(t,0.38,1.33)-ramp(t,8.54,9.53);
    let light = float4 { u as f32,(-48+96*sweep) as f32,
                         if auto { 1.0 } else { 0.0 },if auto { ((sweep-0.5)*0.46) as f32 } else { 0.0 } };
    var right = float4 { cos(a) as f32,0,(-sin(a)) as f32,0 };
    var up = float4 { (-sin(a)*sin(b)) as f32, cos(b) as f32, (-cos(a)*sin(b)) as f32,0 };
    var left = 999.0;
    var bottom = 999.0;
    var far = -999.0;
    var top = -999.0;
    for bounds,i in BOUNDS {
        // Each rotating lens group has a circular outline in local XY.
        let reach = if i>=7 { bounds.x1 } else { 0.0 };
        for j in 8 {
            let x = if j%2==0 { bounds.x0 } else { bounds.x1 };
            let y = parts[i].y + (if j%4<2 { min(-reach,bounds.y0) } else { max(reach,bounds.y1) });
            let z = parts[i].z + (if j<4 { bounds.z0 } else { bounds.z1 });
            let sx = project(x,y,z,right);
            let sy = project(x,y,z,up);
            left=min(left,sx); far=max(far,sx);
            bottom=min(bottom,sy); top=max(top,sy);
        }
    }
    let room = if auto { 1.0-0.065*(1-swing)+0.065*push-0.048*kick } else { 1.0 };
    let zoom = room/wider((far-left)/148.0,(top-bottom)/86.0,0.078);
    right.w=((left+far)/2) as f32;
    up.w=((top+bottom)/2) as f32;
    let eye = float4 { (sin(a)*cos(b)) as f32,sin(b) as f32,(cos(a)*cos(b)) as f32,zoom as f32 };
    let view = View { right,up,eye,parts };
    gfx::begin_pass(picture,depth,zero);
    gfx::bind(model);
    gfx::bind_texture(gfx::FRAGMENT,0,ink,sampler);
    gfx::bind_texture(gfx::VERTEX,0,mesh,sampler);
    gfx::uniforms(gfx::VERTEX,0,view);
    gfx::uniforms(gfx::FRAGMENT,0,[eye,light]);
    gfx::draw(OPAQUE);
    gfx::end_pass();
    gfx::begin_screen(zero);
    gfx::bind(copy);
    gfx::bind_texture(gfx::FRAGMENT,0,picture,sampler);
    let cx = 0.5-right.w*zoom/160;
    let cy = 0.5+(up.w+25.4*cos(b))*zoom/100;
    let slope = if abs(sin(a))>0.15 { -1.6*cos(a)*sin(b)/sin(a) } else { 0.0 };
    let floor = float4 { cx as f32,cy as f32,((24+9*abs(cos(a)))*zoom/160) as f32,(4.8*zoom/100) as f32 };
    let shadows = float4 { (-(20+53*u)*sin(a)*zoom/160) as f32,((14+12*u)*zoom/160) as f32,
                         (clamp(slope,-0.6,0.6)*u) as f32,((9+47*u)*sin(a)*zoom/160) as f32 };
    gfx::uniforms(gfx::FRAGMENT,0,[floor,shadows]);
    gfx::draw(3);
    gfx::bind(glass);
    gfx::bind_texture(gfx::FRAGMENT,0,picture,sampler);
    gfx::bind_texture(gfx::VERTEX,0,mesh,sampler);
    gfx::uniforms(gfx::FRAGMENT,0,[eye,light]);
    var optics = view;
    for i in 2 {
        let index = if eye.z>0 { i } else { 1-i };
        optics.offsets[0].w = (OPAQUE+index*CELL) as f32;
        gfx::uniforms(gfx::VERTEX,0,optics);
        gfx::draw(CELL);
    }
    gfx::end_pass();
    gpu_present();
    // Draw the leaders out from their anchors after the parts have cleared.
    let reveal = if auto { min(t-2.67,6.95-t)/0.42 } else { (progress-0.72)*12 };
    if toggle("labels") && reveal>0 && abs(sin(a))>0.68 && abs(b)<0.73 {
        let lag = if auto { 0.32 } else { 0.0 };
        callout(view,5,8,-9.6,true,"BOARD",reveal);
        callout(view,4,-7,-4,false,"SENSOR",reveal-lag);
        callout(view,9,10,19,true,"IRIS",reveal-2*lag);
        callout(view,11,-7,31,false,"GLASS",reveal-3*lag);
        opacity(1);
    }
}
