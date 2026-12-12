namespace crt_phosphors_lesson;
import stage;
import sparring;
import moonvale;
import math;
import std;
import vec;
import gfx;

// Start with the arcade signal. Approximate the wide veil of light scattered in
// the faceplate with separable Gaussian passes. Store sqrt(light) between passes
// to keep the darker levels in an 8-bit target.
let SCATTER = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D signal;
    layout(set=3,binding=0) uniform Spread { vec4 dir; };
    void main() {
        vec3 light=vec3(0.);
        float sum=0.;
        for(int i=-7;i<=7;i++){
            float w=exp(-float(i*i)/21.);
            vec3 c=texture(signal,uv+dir.xy*float(i)).rgb;
            light+=w*pow(c,vec3(dir.z));
            sum+=w;
        }
        color=vec4(sqrt(light/sum),1.);
    }
    """);

let TUBE = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D signal;
    layout(set=2,binding=1) uniform sampler2D scattered;
    layout(set=3,binding=0) uniform Tube {
        vec4 video;     // horizontal voltage falloff
        vec4 optics;    // magnification, spot size, glass scatter, misconvergence
        vec4 screen;    // focal point, phosphor pattern, tube enabled
        vec4 timing;    // slow scan, sweep phase, persistence in ms, curvature
    };
    const vec2 res=vec2(320.,240.);
    float boxDist(vec2 p,vec2 size,float r){
        vec2 d=abs(p)-size+r;
        return min(max(d.x,d.y),0.)+length(max(d,0.))-r;
    }
    float grain(vec2 p) {
        vec3 q=fract(p.xyx*.1031); q+=dot(q,q.yzx+33.33);
        return fract((q.x+q.y)*q.z);
    }
    // Video bandwidth spreads each sample along the line. Reconstruct the
    // voltage first, then apply the tube's nonlinear voltage-to-light response.
    vec3 voltage(vec2 pos){
        vec2 pixel=floor(pos);
        vec3 sum=vec3(0.),weight=vec3(0.);
        vec3 shift=vec3(-1.,0.,1.)*optics.w;
        for(int k=-2;k<=2;k++){
            vec3 d=fract(pos.x)-float(k)+shift;
            vec3 w=exp(-video.x*d*d);
            sum+=texture(signal,(pixel+vec2(float(k),0.)+.5)/res).rgb*w;
            weight+=w;
        }
        return sum/weight;
    }
    vec3 raster(vec2 pos,float footprint){
        vec3 sum=vec3(0.);
        float row=floor(pos.y);
        for(int i=-1;i<=2;i++){
            float y=row+float(i);
            vec3 light=pow(voltage(vec2(pos.x,y)),vec3(2.45));
            // Bright lines broaden. Normalise the spot so widening it does
            // not also multiply the total energy on the screen.
            vec3 sigma=optics.y*(.19+.23*sqrt(light));
            vec3 variance=sigma*sigma+footprint*footprint/12.;
            float dy=pos.y-y;
            vec3 beam=.398942*inversesqrt(variance)*exp(-.5*dy*dy/variance);
            if(timing.x>.5){
                float age=fract(timing.y-(y+.5+pos.x/res.x)/res.y);
                light*=exp(-age*16.667/timing.z)*3.4;
            }
            sum+=light*beam;
        }
        return sum;
    }
    // Integrate an RGB stripe across the output pixel's footprint. When a
    // triad falls below two pixels its colour modulation must disappear.
    vec3 prefix(vec3 x,float duty){
        return floor(x)*duty+min(fract(x),vec3(duty));
    }
    vec3 phosphor(vec2 pos){
        vec2 lattice=pos*vec2(288.,432.);
        float dx=clamp(fwidth(lattice.x),.001,1.);
        float dy=fwidth(lattice.y);
        float visible=1.-smoothstep(.20,.5,dx);
        vec3 u=lattice.x-vec3(0.,1.,2.)/3.;
        float duty=.269;
        vec3 open=(prefix(u+dx*.5,duty)-prefix(u-dx*.5,duty))/(dx*duty);
        if(screen.z>1.5){
            vec3 rows=fract(lattice.y+.5*mod(floor(3.*vec3(lattice.x)-vec3(0.,1.,2.)),2.));
            // Rounded slot ends and a short diffusion tail across the dark grille.
            vec3 tip = abs(fract(u)-duty*.5)/duty;
            vec3 edge = min(rows,1.-rows)-.31*tip*tip;
            vec3 gaps=smoothstep(vec3(.0),vec3(.103),edge)/.84;
            open*=mix(gaps,vec3(1.),smoothstep(.12,.45,dy));
        }
        float strength=screen.z<.5?0.:.88*visible;
        return mix(vec3(1.),open,strength);
    }
    vec3 cabinet(vec2 p,float glass){
        float r=boxDist(p,vec2(.98,.989),.095);
        vec3 c=vec3(.033,.03,.046);
        if(r<0.){
            float g=.096-.052*p.y+.028*grain(floor(p*500.));
            g+=.095*exp(-abs(r+.009)*270.)-.068*exp(-abs(r+.035)*220.);
            if(glass<.062)g=.025+.18*glass*max(0.,1.+p.y);
            vec2 vent=abs(p)-vec2(.887,.065);
            if(abs(vent.x)<.044 && p.y>-.6 && p.y<.56){
                float grille=fract(p.y*44.);
                g*=.25+.75*smoothstep(.55,.65,grille)+.45*smoothstep(.88,.96,grille);
            }
            c=vec3(.91,.97,1.08)*g;
            vec2 dial=vec2(1.6,1.)*(vec2(abs(p.x),p.y)-vec2(.886,.69));
            float d=length(dial);
            if(d<.057)c=vec3(.017);
            if(d<.047)c=vec3(.11-1.6*dial.y+.017*cos(atan(dial.y,dial.x)*36.));
            if(d<.038 && abs(dial.x+.45*dial.y)<.003)c=vec3(.75);
            c+=vec3(.12,.94,.59)*exp(-length((p-vec2(.883,.816))*vec2(126.,85.)));
        }
        return c;
    }
    void main(){
        vec2 p=(uv*2.-1.)/optics.x+screen.xy*(1.-1./optics.x);
        vec2 tube=p/vec2(.742,.89);
        vec2 curved=tube*(1.+timing.w*.037*dot(tube,tube));
        float rim=boxDist(curved,vec2(1.),.105);
        vec2 st=curved*.5+.5;
        vec2 pos=st*res-.5;
        float footprint=fwidth(pos.y);
        vec3 mask=phosphor(tube*.5+.5);
        if(screen.w<.5){
            color=vec4(max(abs(tube.x),abs(tube.y))<1.?texture(signal,tube*.5+.5).rgb:vec3(.018),1.);
            return;
        }
        if(rim>=0.) { color=vec4(cabinet(p,rim),1.); return; }
        vec3 light=raster(pos,footprint);
        vec3 haze=texture(scattered,st).rgb;
        haze*=haze;
        if(timing.x>.5)haze*=3.4*exp(-fract(timing.y-st.y)*16.667/timing.z);
        vec3 emitted=light*mask;
        vec3 c=emitted*(1.-optics.z)+haze*optics.z;
        c*=1.24*(1.-.185*dot(tube,tube));
        // Soft shoulder above diffuse white and reflected room light.
        c=c/(1.+.21*c);
        c+=vec3(.0018,.0022,.0038);
        c+=vec3(.013,.018,.024)*exp(-dot(tube+vec2(.56,.85),tube+vec2(.56,.85))*4.);
        c+=vec3(.09,.12,.15)*exp(-abs(rim+.016)*185.)*max(-tube.y,0.);
        c*=smoothstep(.0,.018,-rim);
        color=vec4(pow(c,vec3(1./2.2)),1.);
    }
    """);

var tube = gfx::Pipeline { 0 };
var scatter = gfx::Pipeline { 0 };
var signal = gfx::Texture { 0 };
var row = gfx::Texture { 0 };
var glass = gfx::Texture { 0 };
var point = gfx::Sampler { 0 };
var smooth_light = gfx::Sampler { 0 };
struct Tube { video: float4, optics: float4, screen: float4, timing: float4 }

fn spread(src: gfx::Texture, dest: gfx::Texture, direction: float4) {
    gfx::begin_pass(dest,gfx::Texture { 0 },float4 { 0,0,0,1 });
    gfx::bind(scatter);
    gfx::bind_texture(gfx::FRAGMENT,0,src,point);
    gfx::uniforms(gfx::FRAGMENT,0,direction);
    gfx::draw(3);
    gfx::end_pass();
}

export "crt-phosphors" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() { return; }
    if tube.id == 0 {
        tube = screen_shader(TUBE);
        scatter = screen_shader(SCATTER);
        point = gfx::sampler(gfx::NEAREST,gfx::CLAMP);
        smooth_light = gfx::sampler(gfx::LINEAR,gfx::CLAMP);
        signal = gfx::texture2d(320,240,gfx::RGBA8,gfx::SAMPLED|gfx::COLOR_TARGET);
        row = gfx::texture2d(320,240,gfx::RGBA8,gfx::SAMPLED|gfx::COLOR_TARGET);
        glass = gfx::texture2d(320,240,gfx::RGBA8,gfx::SAMPLED|gfx::COLOR_TARGET);
    }
    let scan = toggle("scan");
    if toggle("cascade") {
        if !moonvale::paint(signal,if scan { 0.39 } else { time }) { return; }
    } else {
        buffer_start(320,240,2);
        scale(1,1.2);
        let t = time%2.8;
        let action = if t<1 { t } else { max(1.0,t-0.22) };
        sparring::exchange(if scan { 1.0 } else { action });
        buffer_end();
        gpu_upload_buffer(signal.id);
    }
    if toggle("tube") && number_control("scatter",0.12)>0 {
        spread(signal,row,float4 { 1.0/320.0,0,2.45,0 });
        spread(row,glass,float4 { 0,1.0/240.0,2,0 });
    }
    let x = if hover { clamp(px/80-1,-0.65,0.65) } else { 0.13 };
    let y = if hover { clamp(py/50-1,-0.78,0.78) } else { -0.07 };
    let params = Tube {
        float4 { if toggle("bandwidth") { 0.82 } else { 2.3 },0,0,0 },
        float4 { number_control("zoom",1) as f32,number_control("beam",1) as f32,
                 number_control("scatter",0.12) as f32,number_control("offset",0.06) as f32 },
        float4 { x as f32,y as f32,number_control("mask",2) as f32,if toggle("tube") { 1.0 } else { 0.0 } },
        float4 { if scan { 1.0 } else { 0.0 }, ((time/4)%1.0) as f32,number_control("decay",4) as f32,
                 if toggle("curve") { 1.0 } else { 0.0 } },
    };
    gfx::begin_screen(float4 { 0,0,0,1 });
    gfx::bind(tube);
    gfx::bind_texture(gfx::FRAGMENT,0,signal,point);
    gfx::bind_texture(gfx::FRAGMENT,1,glass,smooth_light);
    gfx::uniforms(gfx::FRAGMENT,0,params);
    gfx::draw(3);
    gfx::end_pass();
    gpu_present();
}
