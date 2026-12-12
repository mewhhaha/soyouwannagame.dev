namespace moonvale;
import stage;
import sunspire;
import math;
import std;
import vec;
import gfx;

// All art decisions here happen on the 320 x 240 input grid, before
// the CRT sees the signal. No opacity channel is needed for water.
let VALE = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D hills;
    layout(set=2,binding=1) uniform sampler2D actor;
    layout(set=3,binding=0) uniform Run {vec4 clock;};

    const vec3 ink=vec3(.045,.027,.154);
    const vec3 white=vec3(.94,1.,1.);
    const vec3 aqua=vec3(.15,.88,1.);
    const vec3 blue=vec3(.035,.41,.88);
    float hash(vec2 p){
        vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);
        return fract((q.x+q.y)*q.z);
    }
    float checker(vec2 p){return mod(p.x+p.y,2.);}
    bool star(vec2 d,float span){
        d=abs(d);
        return d.x+d.y<1.6 || (min(d.x,d.y)<.5 && max(d.x,d.y)<span);
    }

    // Alternate columns carry either the scenery or an opaque blue.
    // Thin shafts of white are the highlights that bloom on the tube.
    vec3 fall(vec2 p,float t,vec3 under){
        float x=p.x;
        float phase=p.y*.063-t*9.;
        float edge=min(x-120.+1.9*sin(phase),181.-x+2.6*cos(phase*.64));
        float fringe=min(x-108.,114.-x)+1.4*cos(phase);
        float thread=min(x-188.,190.-x)+1.3*sin(phase*.71);
        float gap=max(edge,max(fringe,thread));
        float strand=hash(vec2(floor(x/3.),1.));
        float cascade=floor(t*(150.+floor(strand*6.)*22.));
        float dash=mod(p.y-cascade+floor(strand*273.),73.);
        float sweep=sin(phase*.46+x*.74)+.48*cos(x*.34-phase*.58);
        if(gap>=0. && p.y<207.){
            if(mod(x,2.)<.5){
                vec3 stripe=mix(blue,aqua,.07+.61*strand+.17*sweep);
                if(dash<10. || sweep>1.1)stripe=aqua;
                if(gap<2. || dash<2.)stripe=white;
                return stripe;
            }
            if(dash<5. && strand>.85 && mod(x,3.)<1.)return aqua;
            if(gap<3. && dash<24.)return white;
        }
        if(gap>-8. && gap<0. && dash<5. && p.y<196.)return aqua;
        return under;
    }
    vec3 masonry(vec2 p,float scroll){
        vec2 st=p+vec2(scroll,0.);
        float row=floor(st.y/13.);
        float x=st.x+16.*mod(row,2.);
        vec2 cell=vec2(floor(x/32.),row);
        float seed=hash(cell);
        float cut=hash(floor(st/vec2(4.,2.)));
        float y=mod(st.y,13.);
        float edge=min(mod(x,32.),31.-mod(x,32.));
        vec3 c=vec3(.105,.078,.264);
        if(seed>.5)c+=vec3(.057,.062,.1);
        if(cut>.79)c+=vec3(.05,.042,.087);
        if(y<2.)c=vec3(.29,.239,.49);
        if(edge<1. || y>10. || y+edge<2.)c=ink;
        if(p.y<9.){
            c=p.y<2.?vec3(.58,.82,.96):vec3(.19,.48,.66);
            if(p.y>=4.)c=vec3(.085,.18,.41);
            if(edge<1. || p.y>6.)c=ink;
        }
        float moss=4.+4.*sin(x*.11)+3.*cos(x*.23)+4.*cut;
        if(p.y>=7. && p.y<moss+4.){
            c=vec3(.02,.24,.31);
            if(p.y<moss+1.)c=vec3(.025,.54,.49);
            if(p.y<moss-1.)c=vec3(.24,.80,.54);
        }
        return c;
    }
    vec4 texel(vec2 st){
        if(any(lessThan(st,vec2(0.)))||any(greaterThanEqual(st,vec2(112.,140.))))return vec4(0.);
        return texelFetch(actor,ivec2(st),0);
    }
    vec3 gem(vec2 p,vec3 c,float t){
        float x=abs(p.x)/(.43+.57*abs(sin(t)));
        float d=x*.14+abs(p.y)*.093;
        if(d>1.17)return c;
        if(d>1.)return ink;
        if(d>.8)return vec3(1.,.51,.10);
        if(p.y<0.)return p.x<0.?white:vec3(1.,.95,.42);
        return p.x>0.?vec3(1.,.72,.10):vec3(1.,.28,.07);
    }

    void main(){
        float t=clock.x;
        vec2 p=floor(uv*vec2(320.,240.));
        vec3 c=texture(hills,uv).rgb;
        // A two-colour screen-door pattern fills the missing sky tones.
        c=floor(c*12.+.2+.6*checker(p))/12.;
        float road=floor(t*143.);
        vec2 fly=vec2(p.x+floor(t*25.),p.y+floor(t*11.));
        float seed=hash(floor(fly/32.));
        vec2 spark=mod(fly,32.)-floor(vec2(seed,fract(seed*29.))*26.+3.);
        if(p.y<192. && seed>.53 && star(spark,1.3+1.6*sin(t*5.+seed*20.)))c=vec3(1.,.87,.34);
        // Golden pickups on a floating arc.
        float lane=p.x+road;
        float j=floor(lane/41.);
        if(mod(j,9.)<3.){
            vec2 d=vec2(mod(lane,41.)-20.,p.y-89.-floor(10.*cos(j*2.15+t*2.)));
            c=gem(d,c,t*5.+j);
        }
        if(p.y>=199.)c=masonry(vec2(p.x,p.y-199.),road);
        float x=floor(clock.y);
        vec2 foot=p-vec2(x+10.,199.);
        if(dot(foot*vec2(.022,.24),foot*vec2(.022,.24))<1. && checker(p)<1.)c=ink;
        vec2 at=p-vec2(x-56.,79.);
        vec4 fox=texel(at);
        if(fox.a>.5)c=fox.rgb;
        else if(texel(at+vec2(1,0)).a+texel(at-vec2(1,0)).a+
                texel(at+vec2(0,1)).a+texel(at-vec2(0,1)).a>.5)c=ink;
        c=fall(p,t,c);

        // A row of overlapping crests. Single white pixels in the
        // spray excite the wide part of the beam and light up the glass.
        if(abs(p.x-148.)<75. && p.y>161.){
            float d=100.;
            for(int i=-4;i<=4;i++){
                float k=float(i);
                float rise=.5+.5*sin(t*9.+k*13.);
                float radius=14.+4.*rise-1.6*abs(k);
                vec2 delta=p-vec2(148.+k*13.+2.*sin(t*5.+k),204.+abs(k)-rise*3.);
                d=min(d,length(delta*vec2(1.,1.24))-radius);
            }
            float noise=hash(floor(p*.45)+floor(t*8.));
            if(d<noise*2.){
                c=blue;
                if(d>-7. && p.y<205.)c=aqua;
                if(d>-2. && p.y<205.)c=white;
                if(p.y>206.)c=checker(p)>.5?aqua:ink;
                if(noise>.83)c=white;
            }
            vec2 seed=vec2(floor(p.x/6.),0.);
            float u=fract(t*1.72+hash(seed));
            float arc=4.*u*(1.-u)*(11.+21.*hash(seed+1.));
            vec2 drop=vec2(mod(p.x,6.)-floor(u*4.),p.y-floor(201.-arc));
            if(length(drop)<1.36)c=white;
        }
        color=vec4(c,1.);
    }
    """);

var hills=gfx::Texture {0};
var fox=sunspire::empty;
var stage_pipe=gfx::Pipeline {0};
var ready=false;

fn paint(signal:gfx::Texture,t:f64) -> bool {
    if !sunspire::load() { return false; }
    if hills.id==0 {
        hills=gfx::texture2d(320,240);
        fox=sunspire::target(112,140);
        stage_pipe=screen_shader(VALE);
    }
    if !ready { ready=gpu_upload_art(hills.id,"bg/moonvale.webp"); }
    if !ready { return false; }
    sunspire::pose(t,1.18);
    sunspire::draw_pose(fox,112,140,true);
    let x=142+81*sin((t-0.38)*2*PI/6.4);
    gfx::begin_pass(signal,gfx::Texture {0},float4 {0,0,0,1});
    gfx::bind(stage_pipe);
    gfx::bind_texture(gfx::FRAGMENT,0,hills,sunspire::nearest);
    gfx::bind_texture(gfx::FRAGMENT,1,fox.color,sunspire::nearest);
    gfx::uniforms(gfx::FRAGMENT,0,float4 { t as f32,x as f32,0,0 });
    gfx::draw(3);
    gfx::end_pass();
    return true;
}
