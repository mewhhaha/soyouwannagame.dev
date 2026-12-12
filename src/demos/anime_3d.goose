namespace anime_3d_lesson;
import stage;
import std;
import binary;
import math;
import vec;
import gfx;

// Yura and the Sunbird. Share an indexed mesh across all three shots.
// A small texture holds the transforms, lip shapes, corrective and palette.
// Follow the lesson in FACE below. Compare the normal of a triangle
// (raw) with the direction painted in Blender (normal). The MODEL
// shader poses both the geometry and its lighting before that comparison.
struct Range { offset: i64, turn: i64, flight: i64, landing: i64, orbit: i64 }
let MESH_W = 1024;
// Blender export. Byte offset and index counts for turn, flight, landing and free orbit.
let MESH_H = 73;
let VERTEX_BYTES = 935640;
let CAMERA_OFFSET = 1521534;
let MODEL_BYTES = 1528158;
let FACE_RANGE = Range { 0, 15834, 17040, 17544, 19344 };
let CURL_RANGE = Range { 38688, 31254, 35070, 36069, 54588 };
let CEL_RANGE = Range { 147864, 32775, 46923, 63744, 84363 };
let INK_RANGE = Range { 316590, 61791, 77778, 93951, 134652 };
// End export
let SS_W = 1440;
let SS_H = 900;

let MODEL = embed_shader("vert", """
    #version 450
    layout(set=0,binding=0) uniform sampler2D mesh;
    layout(set=1,binding=0) uniform Camera { mat4 vp; vec4 eye; vec4 pose; };
    layout(location=0) out vec3 normal;
    layout(location=1) out vec3 worldPos;
    layout(location=2) out vec3 paint;
    layout(location=3) out vec3 tex;
    layout(location=4) out vec3 local;
    layout(location=5) out vec3 viewDir;
    layout(location=6) out vec2 visibility;
    layout(location=7) out vec3 volume;

    vec3 data(int x,int y) { return texelFetch(mesh,ivec2(x,y),0).rgb; }
    vec3 unpackPair(vec3 hi,vec3 lo) {
        return (hi*256.+lo)*(4./257.)-2.;
    }
    vec3 columnAt(int x,int y) {
        return unpackPair(data(x,y),data(x+4,y));
    }
    vec3 columnBetween(int x,int a,int b){
        vec3 first=columnAt(x,a);
        if(pose.z==0.)return first;
        return mix(first,columnAt(x,b),pose.z);
    }
    layout(location=0) in vec4 highBytes;
    layout(location=1) in vec4 lowBytes;
    layout(location=2) in vec4 cleanAO;
    layout(location=3) in vec4 shellRim;
    layout(location=4) in vec4 atlas;
    layout(location=5) in vec4 weights;
    void main(){
        local=unpackPair(highBytes.xyz,lowBytes.xyz);
        int mat=int(highBytes.w*255.+.5);
        int joint=int(lowBytes.w*255.+.5);
        if(pose.w>0. && ((joint>=11 && joint<=13) || mat>=54)){
            // In the studio, isolate the figure from the crane and rooftop.
            gl_Position=vec4(0.,0.,-2.,1.);
            return;
        }
        int start=joint*8;
        int a=int(pose.x),b=(a+1)%72;
        mat3 rot=mat3(columnBetween(start,a,b),columnBetween(start+1,a,b),columnBetween(start+2,a,b));
        if(mat==24 || (mat>=50 && mat<=53)){
            int index=int(weights.g*255.+.5)+int(weights.b*255.+.5)*256;
            // The fixed border of the mouth shares the cheek's rest pose.
            if(index!=65535)local=columnBetween(240+(index/4)*8+index%4,a,b);
        }else if(mat==23 || mat==28 || mat==29){
            // Use one packed morph for the blink, including the lashes.
            vec3 delta=(vec3(weights.gb,shellRim.a)*255.-128.)/(16.*400.);
            local+=delta*pose.y;
        }else if(weights.b>0.){
            int end=int(weights.g*255.+.5)*8;
            mat3 tip=mat3(columnBetween(end,a,b),columnBetween(end+1,a,b),columnBetween(end+2,a,b));
            rot=rot*(1.-weights.b)+tip*weights.b;
        }
        if(mat>=54)local*=3.;
        // Blend the low-angle shape key in head space. The last 128
        // texels per row hold 64 offsets each, in vertex buffer order.
        // Leave local alone so the ink and highlights stay on the skin.
        vec3 shaped=local;
        if(pose.w>1. && (mat==0 || (mat>=23 && mat<=29 && mat!=27) || (mat>=50 && mat<=53))){
            int id=gl_VertexIndex;
            int x=textureSize(mesh,0).x-128+((id/4)%16)*8+id%4;
            // Offsets use a hundredth of the actor's position range.
            shaped+=columnAt(x,id/64)*(.01*(pose.w-1.));
        }
        vec3 world=rot*shaped+columnBetween(start+3,a,b);
        viewDir=normalize(eye.xyz-world);
        worldPos=world;
        if(mat==0 || (mat>=23 && mat<=29) || (mat>=50 && mat<=53)){
            // The face uses two high-precision slopes in head space.
            // The last low byte fits beside the joint weights.
            vec2 slope=(cleanAO.xy*256.+vec2(cleanAO.z,weights.w))*(4./257.)-2.;
            normal=rot*vec3(slope,1.);
        }else{
            normal=normalize(rot*(cleanAO.rgb*2.-1.));
        }
        // Skin has no sunset rim mask. Send the view along the head's
        // right axis in its place so the nose can turn into profile.
        visibility=vec2(cleanAO.a,mat==0?dot(viewDir,rot[0]):shellRim.a);
        // The cornea uses its own paint. Pass the head-relative view
        // in place of its constant palette colour.
        paint=mat==28?transpose(rot)*viewDir:data(mat,textureSize(mesh,0).y-1);
        tex=vec3(float(mat)+(joint>=11&&joint<=13?128.:0.),(atlas.xy*256.+atlas.zw)/257.);
        volume=normalize(rot*(shellRim.rgb*2.-1.));
        if(eye.w>0.){
            float width=weights.r;
            if(mat==0){
                // Only ink the nose in profile. From above the expanded
                // underside otherwise grazes the skin in tiny black dashes.
                float nose=smoothstep(.103,.111,local.z)*(1.-smoothstep(.012,.024,abs(local.x)));
                width*=1.-nose*(1.-smoothstep(.71,.95,abs(visibility.y)));
            }else if(mat==24){
                width*=smoothstep(.73,.95,abs(dot(viewDir,rot[0])));
            }
            world+=(volume*width-viewDir*.34)*eye.w;
        }
        gl_Position=vp*vec4(world,1.);
    }
    """);

let INK = embed_shader("frag", """
    #version 450
    layout(location=3) in vec3 tex;
    layout(location=0) out vec4 color;
    void main() {
        bool skin=tex.x<1.5 || abs(tex.x-24.)<.5;
        vec3 ink=skin?vec3(.136,.032,.072):vec3(.046,.025,.096);
        color=vec4(tex.x>127.?vec3(.55,.18,.04):ink,1.);
    }
    """);

let FACE = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 normal;
    layout(location=1) in vec3 worldPos;
    layout(location=2) in vec3 paint;
    layout(location=3) in vec3 tex;
    layout(location=4) in vec3 local;
    layout(location=5) in vec3 viewDir;
    layout(location=6) in vec2 visibility;
    layout(location=7) in vec3 volume;
    layout(set=2,binding=0) uniform sampler2D sheet;
    layout(set=3,binding=0) uniform Light { vec4 light; vec4 options; vec4 headLight; };
    layout(location=0) out vec4 color;

    // Distances on the eye painting, in sheet pixels.
    vec2 eyelids(float x) {
        if(x< -34.8)return vec2(-27.7,-26.7)+.47*(x+80.);
        if(x>55.2)return vec2(18.3,19.3)+.37*(x-55.2);
        float outside=min(x,0.);
        return vec2(-8.41+.129*x+.00657*x*x,5.96+.185*x-.00445*outside*outside+.00079*x*x);
    }

    vec3 lidPaint(vec3 face,vec3 skin,vec2 uv,float key,float shine) {
        vec2 q=uv*vec2(1536.,1024.)-vec2(591.5,231.7);
        vec2 lids=eyelids(q.x);
        float above=lids.x-q.y,below=q.y-lids.y;
        float reach=smoothstep(-48.,-31.,q.x)*(1.-smoothstep(46.,61.,q.x));
        // Cover the last few texels of baked colour at the wet edge.
        float distanceToEdge=max(above,below);
        float line=1.-smoothstep(1.59,2.77,distanceToEdge);
        vec3 ink=vec3(.143,.039,.063);
        float flick=smoothstep(-79.,-47.,q.x)*(1.-smoothstep(28.,71.,q.x));
        float width=1.-smoothstep(.41,1.43,distanceToEdge-1.42*flick);
        float close=smoothstep(.22,.91,options.z);
        float crease=1.-smoothstep(.51,1.24,abs(above-10.6+.00055*q.x*q.x));
        vec3 fold=mix(skin,vec3(.75,.35,.32),.43*exp2(-.18*abs(above))+.17*crease);
        vec3 liner=mix(fold,ink,width);
        face=mix(face,ink,reach*line*.96);
        face=mix(face,liner,close*smoothstep(-82.,-69.,q.x)*(1.-smoothstep(59.,75.,q.x)));
        // A warm fold above the lash and a narrow highlight below it.
        float roll=1.-smoothstep(2.,11.,abs(above-6.));
        face*=mix(vec3(1.),mix(vec3(.71,.56,.58),vec3(1.10,1.14,1.15),key*.5+.5),reach*roll);
        float rim=(1.-smoothstep(.42,1.62,abs(below-3.1)))*reach;
        return face+vec3(.148,.107,.079)*rim*smoothstep(.46,.93,shine);
    }

    vec3 cornea(vec2 uv,vec3 p,vec3 hl,vec3 v,vec3 l) {
        // The lid rolls over a stationary iris. Evaluate its position
        // on the exposed arc even as that arc narrows during a blink.
        vec2 eye=uv*vec2(1536.,1024.)-vec2(591.5,231.7);
        vec2 lids=eyelids(eye.x);
        float arc=max(0.,1.-.000453*(eye.x-7.5)*(eye.x-7.5));
        float closed=mix(lids.x,lids.y,.85)+6.*arc-2.4;
        float distanceFromLid=(eye.y-lids.x)*(1.-options.z);
        eye.y=mix(eye.y,closed,options.z);
        // The paint is mirrored. Use a common axis for parallax, gaze
        // and reflections so both eyes catch the same source of light.
        vec2 socket=vec2(-sign(p.x)*eye.x,eye.y-.152*eye.x);
        vec2 gaze=vec2(light.w,headLight.w);
        vec3 view=normalize(paint);
        vec2 iris=socket-gaze-view.xy*vec2(3.2,-2.36);
        float r=length(iris*vec2(1.,.94));
        float grad=smoothstep(-10.,9.,iris.y);
        vec3 amber=mix(vec3(.36,.065,.046),vec3(1.,.684,.084),grad);
        float ring=1.-smoothstep(.96,3.3,abs(r-12.5));
        amber+=vec3(.39,.21,.03)*ring*grad;
        amber+=vec3(.54,.43,.115)*smoothstep(.55,.82,grad);
        float crescent=1.-smoothstep(.63,1.54,abs(r-15.9));
        amber+=crescent*vec3(.64,.36,.078)*smoothstep(-5.,6.,iris.y);
        float pupil=1.-smoothstep(2.36,3.56,abs(iris.x)+.31*abs(iris.y+.7));
        amber=mix(amber,vec3(.159,.033,.039),pupil);
        amber=mix(amber,vec3(.137,.025,.048),smoothstep(17.,18.65,r));
        vec3 white=mix(vec3(.693,.48,.46),vec3(1.,.964,.922),smoothstep(1.5,9.,distanceFromLid));
        float facing=max(.0,dot(volume,v));
        vec3 colour=mix(amber,white,smoothstep(20.3,21.5,r));
        float veil=1.-smoothstep(1.7,4.7,distanceFromLid-1.6*hl.y);
        colour*=mix(vec3(1.),vec3(.63,.48,.59),veil);
        colour*=.89+.11*facing;
        vec3 halfDir=normalize(view+hl);
        vec2 q=socket-vec2(-12.2+9.4*halfDir.x,-1.65-3.9*halfDir.y)-.24*gaze;
        q.y+=q.x*.071;
        float fleck=1.-smoothstep(1.33,2.42,length(q*vec2(.78,1.)));
        float stroke=1.-smoothstep(.61,1.37,abs(q.y+.5)+.118*abs(q.x+1.9));
        float fine=1.-smoothstep(.64,1.19,length((q-vec2(18.,4.7))*vec2(.36,1.)));
        float sparkle=exp2(-.33*length(q));
        float gloss=smoothstep(.884,.989,dot(volume,normalize(l+v)));
        float flash=fleck*.78+stroke*(.46+.76*options.w)+sparkle*(.3+options.w)+fine*.69;
        colour+=vec3(.99,.88,.64)*(flash*(.86+.25*gloss)+.14*gloss);
        return mix(colour,vec3(.119,.027,.063),smoothstep(.80,.98,options.z));
    }

    vec3 nosePaint(vec3 face,vec3 p,float key,vec3 hl,float shine,float shade) {
        vec2 q=vec2(p.x,p.y+15.);
        float sideView=visibility.y;
        float turn=smoothstep(.04,.44,abs(sideView));
        // Shape the light over the bridge. The softer half tone stops
        // short of the tiny, hard-edged shadow where the tip turns under.
        float ridge=smoothstep(40.2,45.8,p.z);
        float bridge=(1.-smoothstep(2.6,5.8,abs(q.x)))*smoothstep(-2.,2.,q.y)*(1.-smoothstep(6.,14.,q.y));
        float halfTone=1.-smoothstep(.04,.68,key);
        float edge=smoothstep(.57,.98,key);
        vec3 warm=mix(vec3(.29,.085,.141),vec3(.65,.289,.233),shade);
        face=mix(face,warm,bridge*halfTone*.46);
        face+=vec3(.047,.093,.092)*edge*bridge*(.64+.47*ridge);
        // Wrap a single tapered wedge around the far side of the tip.
        float tilt=mix(hl.x,sign(sideView),turn);
        float plane=abs(q.x+tilt*(1.62-.13*q.y))+.61*abs(q.y+1.12);
        float side=1.-smoothstep(1.38,1.71,plane);
        // Curl the contact shadow under the raised tip. Its two wings
        // change length with the light and taper towards the nostrils.
        float x=q.x+.97*hl.x;
        float arc=abs(q.y+1.83-.093*x*x-.34*hl.x*x);
        float overhang=1.-smoothstep(.32,.79,arc+.136*x*x);
        float folded=(1.-smoothstep(-.04,.24,key))*(1.-smoothstep(.78,1.77,arc+.18*x*x));
        float front=max(overhang*(.24+.32*max(hl.y,0.)),folded*.35);
        float shadow=max(side*min(.94,.84*turn+.38*abs(hl.x)),front*(1.-.85*turn));
        face=mix(face,warm,shadow);
        // The highlight narrows to a sharp point on the ridge.
        vec2 d=q-vec2(1.26*tilt,1.66);
        float shape=abs(d.x)+.64*abs(d.y-.62*d.x*tilt)+.19*(1.-turn);
        float diamond=1.-smoothstep(.97,1.36,shape-.33*turn);
        float glint=smoothstep(.85,.992,shine)*smoothstep(-.3,1.46,q.y);
        face=mix(face,vec3(1.,.959,.86),max(diamond*(.67+.26*edge),.43*glint*ridge)*(.63+.33*shade));
        float offset=abs(q.x)-2.84;
        float arch=abs(q.y+2.35+.41*offset*offset+.11*offset);
        float line=1.-smoothstep(.073,.25,arch+.109*offset*offset);
        float weight=smoothstep(-.69,.99,(2.3*sideView-.56*hl.x)*q.x-.06);
        float wing=(1.-smoothstep(.27,1.54,arch+.42*offset*offset))*weight;
        face=mix(face,warm,wing*.37);
        return mix(face,vec3(.22,.042,.063),line*weight);
    }

    vec3 lipPaint(vec3 base,vec3 skin,vec3 p,float key,float shine,vec3 hl) {
        // Cross-section from the nose to the chin. In the mouth
        // opening (4..10) separate surfaces carry the teeth and tongue.
        float rail=visibility.y*16.;
        float lower=step(9.,rail);
        float edge=mix(4.-rail,rail-10.,lower);
        float depth=1.-smoothstep(.8,2.1,abs(edge-1.6));
        float core=(1.-smoothstep(5.,10.,abs(p.x)))*depth;
        float mouth=smoothstep(1.,2.8,rail)*(1.-smoothstep(12.5,14.25,rail));
        vec3 tint=mix(vec3(.78,.51,.55),vec3(1.02,1.062,1.041),smoothstep(-.23,.86,key));
        vec3 lip=base*mix(vec3(1.),tint,core);
        lip*=mix(vec3(1.),vec3(.74,.50,.54),.8*(1.-smoothstep(.08,.78,edge))*mouth);
        // Small pools of gloss slide across the two rounded pads.
        float wet=smoothstep(.85,.981,shine);
        float line=abs(rail-12.07+.039*p.x);
        float dx=p.x-2.1*hl.x+.93;
        float spark=1.-smoothstep(.069,.38,line+.22*dx*dx);
        lip+=vec3(.31,.41,.35)*lower*core*(.33*wet+spark*.89);
        lip+=vec3(.18,.13,.09)*(1.-lower)*core*wet;
        vec3 face=mix(skin,lip,smoothstep(.04,.95,rail)*(1.-smoothstep(13.18,14.2,rail)));
        float penumbra=abs(rail-14.44+.071*p.x)+.029*p.x*p.x;
        float shadow=1.-smoothstep(.46,.64,penumbra);
        return face*mix(vec3(1.),vec3(.69,.45,.4),shadow*(.55+.45*max(hl.y,0.)));
    }

    vec3 jawPaint(vec3 face,vec3 p,float key,float facing,float shade) {
        // The signed distance in the skin UV keeps the ink stroke
        // and warm reflected light attached to the chin in every view.
        float chin=(tex.y-.5)*256.;
        float jaw=1.-smoothstep(-.13,.19,chin);
        float warm=smoothstep(-.52,.83,key);
        float stroke=1.-smoothstep(.12,.59,abs(chin+.16));
        float roll=1.-smoothstep(.0,5.,chin);
        float plane=smoothstep(-1.,-.1,chin+.64*abs(p.x)-9.);
        vec3 throat=mix(vec3(.15,.037,.091),vec3(.63,.221,.208),warm);
        throat*=.70+.30*plane;
        throat+=vec3(.15,.037,.007)*(1.-smoothstep(.26,5.,-chin));
        face*=mix(vec3(1.),vec3(.96,.835,.8),roll);
        face=mix(face,throat,jaw);
        face=mix(face,vec3(.134,.026,.057),stroke*.86);
        float rim=1.-smoothstep(.0,.37,facing);
        float edge=smoothstep(.22,.74,key);
        face+=vec3(.46,.29,.19)*rim*edge;
        // A short glint only catches the raised, sunlit cheek.
        vec2 d=vec2(abs(p.x)-16.,p.y+7.4);
        float accent=1.-smoothstep(.08,.51,abs(d.y+d.x*.34)+.18*abs(d.x));
        face+=vec3(.092,.152,.162)*accent*shade*smoothstep(.48,.93,key);
        return face;
    }

    void main() {
        // The intermediate image has Y down. Cross the derivatives
        // in this order to recover a front-facing plane normal.
        vec3 raw=normalize(cross(dFdy(worldPos),dFdx(worldPos)));
        int mat=int(mod(tex.x,128.)+.5);
        bool cel=options.x>.5, clean=options.y>.5;
        vec3 n=normalize(clean?normal:raw);
        vec3 v=normalize(viewDir), l=normalize(light.xyz);
        // The small-scale occlusion is baked in Blender. The angle to
        // the key light and the two paint colours are chosen at runtime.
        float ao=visibility.x;
        bool portraitInk=mat==0 || (mat>=23 && mat<=29) || mat>=50;
        float diffuse=dot(n,l)-(portraitInk?0.:.45*(1.-ao));
        float aa=clamp(fwidth(diffuse),.008,.04);
        float threshold=.34;
        float shade=cel?smoothstep(threshold-aa,threshold+aa,diffuse):clamp(.20+.82*diffuse,0.,1.);
        vec3 hl=normalize(headLight.xyz);
        if(mat>=50){
            vec3 mouth=paint*mix(vec3(.66,.53,.61),vec3(1.),shade);
            float rail=visibility.y*16.;
            if(mat==51)mouth*=mix(vec3(.61,.46,.54),vec3(1.),smoothstep(4.96,5.63,rail));
            if(mat==53)mouth*=.69+.38*smoothstep(7.92,8.74,rail);
            if(mat==52)mouth*=.51+.33*abs(rail-7.);
            color=vec4(mouth,1.);
            return;
        }
        if(portraitInk){
            vec3 p=local*400.-vec3(0.,21.,4.);
            vec2 uv=tex.yz;
            vec3 skin=vec3(.951,.74,.636)+vec3(.018,.021,.022)*smoothstep(27.,41.,p.z);
            vec3 face=skin;
            float eyeLight=0.;
            if(mat==28){
                face=cornea(uv,p,hl,v,l);
                eyeLight=1.;
            }else if(mat==29){
                face=paint+vec3(.11,.021,.029)*smoothstep(.29,.92,dot(volume,l));
            }else if(mat!=0){
                vec3 makeup=texture(sheet,uv).rgb;
                float pigment=1.-smoothstep(.055,.175,length(makeup-skin));
                face=mix(makeup,skin,pigment*.96);
                if(mat==24)face=lipPaint(face,skin,p,dot(volume,l),dot(volume,normalize(v+l)),hl);
                if(mat==23)face=lidPaint(face,skin,uv,dot(volume,l),dot(volume,normalize(v+l)));
            }
            // Warm the cheek and the edge of the cel shadow without
            // blurring the split between the light and dark paint.
            vec2 cheek=(vec2(abs(p.x),p.y)-vec2(17.,-11.))*vec2(.079,.154);
            float blush=exp2(-dot(cheek,cheek));
            float roundness=smoothstep(0.,.94,diffuse);
            float bounce=cel?1.-smoothstep(0.,.062,abs(diffuse-threshold)):0.;
            vec2 arc=vec2(p.x*.028,(p.y+14.)*.031);
            float fold=smoothstep(.23,1.15,dot(arc,arc));
            vec3 tint=vec3(1.)-vec3(.007,.13,.099)*blush;
            tint+=vec3(.095,.138,.11)*(roundness-.53);
            tint-=vec3(.067,.20,.222)*fold;
            tint+=vec3(.084,-.056,-.082)*bounce;
            face*=mix(tint,vec3(1.),eyeLight);
            // The hair casts a broad shape over the brow.
            float under=1.-smoothstep(8.,20.,p.z);
            float band=abs(p.x+4.+.39*p.y+5.*hl.x)-clamp(2.5+.24*p.y,0.,10.);
            float lock=(1.-smoothstep(-.2,.3,band))*smoothstep(-9.,-7.,p.y);
            float crest=p.y+.58*abs(p.x+3.*hl.x)-21.+4.*hl.y;
            float crown=smoothstep(-.24,.25,crest);
            if(cel) shade*=1.-.49*max(under,max(lock,crown));
            if(mat==27)shade*=.84;
            // Keep the eye colour visible in shadow.
            vec3 shadowPaint=mix(vec3(.49,.346,.486),vec3(.88,.81,.76),eyeLight);
            face*=mix(shadowPaint,vec3(1.),shade);
            if(mat==0){
                float key=dot(volume,l);
                if(abs(p.x)<6.6 && p.z>37. && p.y>-20.5 && p.y<-.9)
                    face=nosePaint(face,p,key,hl,dot(volume,normalize(v+l)),shade);
                face=jawPaint(face,p,key,dot(v,volume),shade);
            }
            // The hair occlusion is baked once across skin and makeup.
            // Spare the iris so the gaze stays legible in silhouette.
            face*=mix(vec3(.39,.17,.23),vec3(1.),ao+eyeLight*(1.-ao));
            color=vec4(face,1.);
            return;
        }
        if(mat==1 && local.y>.39){
            vec3 p=local*400.+vec3(38.,0.,0.);
            // The jaw casts a wedge across the throat.
            vec2 q=vec2(p.x+2.5,p.y-203.);
            float cut=q.y-11.3+q.x*.64+.17*(p.z+17.)+2.2*l.x;
            float castShadow=cel?smoothstep(-.38,.38,cut):smoothstep(-6.,6.,cut);
            float contact=smoothstep(-1.,15.,cut);
            float tendon=abs(q.x-1.)-.44*q.y-2.8;
            float facing=smoothstep(-.15,.84,dot(n,l));
            float arc=smoothstep(-1.6,.8,tendon);
            vec3 sun=vec3(.984,.738,.613);
            vec3 halfTone=vec3(.67,.338,.293);
            vec3 umbra=vec3(.19,.052,.098);
            vec3 neck=mix(halfTone,sun,.48+.37*shade+.15*facing);
            neck=mix(neck,mix(halfTone,umbra,.08+.92*contact),castShadow);
            neck*=.84+.16*ao;
            neck*=1.-.17*arc*smoothstep(-30.,-18.,p.z);
            color=vec4(neck,1.);
            return;
        }
        color=vec4(paint*mix(vec3(.925,.638,.666),vec3(1.),shade),1.);
    }
    """);

let CURL = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 normal;
    layout(location=1) in vec3 worldPos;
    layout(location=2) in vec3 paint;
    layout(location=3) in vec3 tex;
    layout(location=4) in vec3 local;
    layout(location=5) in vec3 viewDir;
    layout(location=6) in vec2 visibility;
    layout(set=2,binding=0) uniform sampler2D sheet;
    layout(set=3,binding=0) uniform Light { vec4 light; vec4 options; vec4 headLight; };
    layout(location=0) out vec4 color;

    void main() {
        // The intermediate image has Y down. Cross the derivatives
        // in this order to recover a front-facing plane normal.
        vec3 raw=normalize(cross(dFdy(worldPos),dFdx(worldPos)));
        int mat=int(mod(tex.x,128.)+.5);
        bool cel=options.x>.5, clean=options.y>.5;
        vec3 n=normalize(clean?normal:raw);
        vec3 v=normalize(viewDir), l=normalize(light.xyz);
        // The small-scale occlusion is baked in Blender. The angle to
        // the key light and the two paint colours are chosen at runtime.
        float ao=visibility.x;
        float diffuse=dot(n,l)-.45*(1.-ao);
        float aa=clamp(fwidth(diffuse),.008,.04);
        float threshold=.34;
        float shade=cel?smoothstep(threshold-aa,threshold+aa,diffuse):clamp(.20+.82*diffuse,0.,1.);
        vec3 base=paint;
        vec3 col=base;
        float rim=1.-clamp(dot(raw,v),0.,1.);
        if(mat==3 || mat==5 || mat==16 || mat==30){
            // Vary the light by clump. Dark undersides, reflective brush
            // strokes and fine creases are part of the colour of the lock.
            vec3 wash=base;
            if(mat==3){
                vec3 ink=texture(sheet,tex.yz).rgb;
                wash=mix(ink,vec3(.135,.108,.19),.15);
                float band=dot(normalize(v+l),n)+.052*ink.b;
                float sparkle=smoothstep(.86,.90,band)*(1.-smoothstep(.915,.952,band));
                wash+=vec3(.138,.083,.162)*sparkle*smoothstep(.072,.34,ink.b);
            }else if(mat==5 || mat==30){
                vec3 jade=texture(sheet,tex.yz).rgb;
                wash=mix(jade,vec3(.016,.51,.55),.28)*vec3(.91,.97,.99);
                if(mat==30) wash*=vec3(.40,.41,.60);
            }else wash=vec3(.059,.045,.089);
            float edge=1.-clamp(dot(n,v),0.,1.);
            col=wash*mix(vec3(.41,.36,.51),vec3(1.09,1.04,1.06),shade);
            col+=vec3(.28,.158,.225)*smoothstep(.64,.77,edge)*smoothstep(.27,.70,n.x);
        }
        if((mat>=32 && mat<=35) || mat==20){
            vec3 jacquard=texture(sheet,tex.yz).rgb;
            vec3 dark=jacquard*vec3(.54,.44,.69)+vec3(.018,.006,.02);
            col=mix(dark,jacquard,shade);
        }
        // Warm contact shadows. Only a rim which can see the sunset
        // gets an orange edge. This keeps seams and overlapping locks dark.
        col*=mix(vec3(.31,.22,.35),vec3(1.05,1.04,1.03),smoothstep(.06,.97,ao));
        if(cel && mat<45){
            float edge=smoothstep(.47,.65,rim)*smoothstep(.08,.58,raw.x);
            col+=edge*vec3(.56,.236,.153)*(.13+.87*visibility.y);
            col+=smoothstep(.49,.65,rim)*vec3(.12,.144,.20)*smoothstep(.28,.92,-raw.x)*ao;
        }
        color=vec4(col,1.);
    }
    """);

let CEL = embed_shader("frag", """
    #version 450
    layout(location=0) in vec3 normal;
    layout(location=1) in vec3 worldPos;
    layout(location=2) in vec3 paint;
    layout(location=3) in vec3 tex;
    layout(location=4) in vec3 local;
    layout(location=5) in vec3 viewDir;
    layout(location=6) in vec2 visibility;
    layout(location=7) in vec3 volume;
    layout(set=2,binding=0) uniform sampler2D sheet;
    layout(set=3,binding=0) uniform Light { vec4 light; vec4 options; vec4 headLight; };
    layout(location=0) out vec4 color;

    void main() {
        // The intermediate image has Y down. Cross the derivatives
        // in this order to recover a front-facing plane normal.
        vec3 raw=normalize(cross(dFdy(worldPos),dFdx(worldPos)));
        bool paper=tex.x>127.;
        int mat=int(mod(tex.x,128.)+.5);
        bool cel=options.x>.5, clean=options.y>.5;
        vec3 n=normalize(clean?normal:raw);
        vec3 v=normalize(viewDir), l=normalize(light.xyz);
        // The small-scale occlusion is baked in Blender. The angle to
        // the key light and the two paint colours are chosen at runtime.
        float ao=visibility.x;
        float diffuse=dot(n,l)-.45*(1.-ao);
        float aa=clamp(fwidth(diffuse),.008,.04);
        float threshold=mat==10?.66:.34;
        float shade=cel?smoothstep(threshold-aa,threshold+aa,diffuse):clamp(.20+.82*diffuse,0.,1.);
        vec3 base=paint;
        if(mat>=54){
            color=vec4(paint,1.);
            return;
        }
        if(paper) {
            // Separate the warm creases from the bright leading edge
            // even while the wings pass in front of the sun.
            vec3 gold=mat==15?vec3(1.,.992,.85):mat==14?vec3(1.,.72,.133):vec3(1.,.47,.05);
            vec3 fold=mat==15?vec3(1.,.83,.21):mat==14?vec3(.91,.34,.02):vec3(.63,.152,.04);
            float tip=smoothstep(.018,.094,length(local));
            vec3 foil=mix(fold,gold,shade)+tip*vec3(.137,.157,.068);
            if(mat==17) foil=vec3(.64,.185,.056);
            if(mat==13) foil=mix(vec3(.39,.102,.056),vec3(.916,.306,.066),shade);
            color=vec4(foil,1.);
            return;
        }
        vec3 shadow=base*vec3(.48,.35,.60)+vec3(.025,.009,.052);
        if(mat==7 || mat==8)shadow=base*vec3(.57,.31,.64)+vec3(.035,.02,.094);
        vec3 col=mix(shadow,base,shade);
        float shine=dot(n,normalize(v+l));
        // The same broad edge crosses the sleeve, glove and piping.
        vec3 contour=clean?normalize(volume):raw;
        float rim=1.-clamp(dot(contour,v),0.,1.);
        if(mat==40 || mat==42){
            vec3 pigment=texture(sheet,tex.yz).rgb;
            col=pigment*mix(vec3(.69,.60,.77),vec3(1.02,1.015,1.01),shade);
        }
        if(mat==10 || mat==11 || mat==37){
            vec3 indigo=mat==10?vec3(.249,.219,.31):mat==11?vec3(.125,.101,.153):vec3(.18,.145,.215);
            vec3 ink=vec3(.061,.046,.09);
            col=mix(ink,indigo,shade);
            col+=vec3(.105,.085,.133)*smoothstep(.935,.978,shine)*shade;
        }
        if(mat==39 || mat==41 || mat==43 || mat>=45){
            vec3 shadows=base*vec3(.62,.54,.73);
            col=mix(shadows,base,shade);
            if(mat==39)col+=vec3(.049,.04,.064)*smoothstep(.85,.928,shine)*shade;
            if(mat==47)col=base;
        }
        if(mat==7 || mat==8 || mat==9){
            col*=.78+.22*smoothstep(-.19,.19,local.y);
            col+=vec3(.148,.042,.024)*smoothstep(.87,.902,shine);
            col+=vec3(.052,.0,.005)*shade;
        }
        if(mat==13 || mat==14 || mat==21){
            float reflection=dot(normalize(raw),normalize(l+v));
            float plane=.466+.31*reflection+.13*raw.y;
            vec3 metal=mix(vec3(.44,.195,.093),vec3(.91,.591,.235),smoothstep(.38,.41,plane));
            metal=mix(metal,vec3(1.,.839,.51),smoothstep(.57,.60,plane));
            metal=mix(metal,vec3(1.,1.,.866),smoothstep(.792,.823,plane));
            col=cel?metal:mix(col,vec3(1.,.96,.79),smoothstep(.6,.9,reflection));
        }
        // Warm contact shadows. Only a rim which can see the sunset
        // gets an orange edge. This keeps seams and overlapping locks dark.
        col*=mix(vec3(.31,.22,.35),vec3(1.05,1.04,1.03),smoothstep(.06,.97,ao));
        if(cel && mat<45){
            float edge=smoothstep(.47,.65,rim)*smoothstep(.08,.58,contour.x);
            col+=edge*vec3(.56,.236,.153)*(.13+.87*visibility.y);
            col+=smoothstep(.49,.65,rim)*vec3(.12,.144,.20)*smoothstep(.28,.92,-contour.x)*ao;
        }
        if(mat==6)col=vec3(.11,.76,.83)*(.55+.45*ao);
        if(mat==38){
            vec2 q=vec2(local.x,local.y+.045)*400.;
            float facet=q.x<0.? .24:.77;
            if(q.y<0.)facet=1.-facet;
            vec3 gem=mix(vec3(.965,.534,.043),vec3(1.,.977,.756),facet);
            gem=mix(gem,vec3(1.,.998,.922),1.-smoothstep(.76,.81,abs(q.x)*.34+abs(q.y)*.105));
            color=vec4(gem,1.);
            return;
        }
        if(mat==15)col=mix(vec3(.97,.635,.10),vec3(1.,1.,.954),.63+.37*raw.y);
        color=vec4(col,1.);
    }
    """);

// Project the moving sources of light once per screen triangle. Keep the
// glow attached to the pendants and the bird across all three shots.
let GLINT = embed_shader("vert", """
    #version 450
    layout(set=0,binding=0) uniform sampler2D mesh;
    layout(set=1,binding=0) uniform Camera { mat4 vp; vec4 eye; vec4 pose; };
    layout(location=0) out vec2 uv;
    layout(location=1) out vec2 bird;
    layout(location=2) out vec4 gems;
    layout(location=3) out vec4 before;
    layout(location=4) out vec4 earlier;
    layout(location=5) out vec4 release;
    vec3 part(int x, float key) {
        int y=int(key);
        vec3 hi=texelFetch(mesh,ivec2(x,y),0).rgb;
        vec3 lo=texelFetch(mesh,ivec2(x+4,y),0).rgb;
        return (hi*256.+lo)*(4./257.)-2.;
    }
    vec3 between(int x){
        return mix(part(x,pose.x),part(x,mod(pose.x+1.,72.)),pose.z);
    }
    vec2 project(vec3 p){
        vec4 pos=vp*vec4(p,1.);
        return .5+vec2(.5,-.5)*pos.xy/pos.w;
    }
    vec2 pendant(int joint){
        return project(between(joint*8+3)-between(joint*8+1)*.045);
    }
    // Project the last few crane poses with this frame's camera.
    // The wake follows the flight path even during the pull back.
    vec2 past(float dt){
        float at=mod(pose.x+pose.z-dt+72.,72.);
        int x=11*8+3;
        vec3 centre=mix(part(x,floor(at)),part(x,mod(floor(at)+1.,72.)),fract(at));
        return project(centre);
    }
    void main() {
        vec2 p=vec2((gl_VertexIndex<<1)&2,gl_VertexIndex&2);
        uv=vec2(p.x,1.-p.y);
        gl_Position=vec4(p*2.-1.,0.,1.);
        if(pose.w>0.){
            // Project a contact shadow under each boot for the turntable.
            bird=project(vec3(-.052,-1.58,.087));
            gems.xy=project(vec3(.487,-1.58,-.16));
            return;
        }
        bird=project(between(11*8+3));
        gems=vec4(pendant(6),pendant(7));
        before=vec4(past(.95),past(1.9));
        earlier=vec4(past(2.85),past(3.8));
        // The glimmer hangs in the air where the paper leaves her hand.
        // Project its width too, so the returning glimmer is much smaller.
        float frame=pose.x<52.?26.:53.;
        vec3 point=part(11*8+3,frame)-vec3(0.,.068,0.);
        vec2 centre=project(point);
        release=vec4(centre,length(centre-project(point+vec3(0.,.15,0.))),pose.x+pose.z-frame);
    }
    """);

// The city is one static painting. Convolve it with a circular aperture
// just once, then pull focus with a sharp and a soft sample per pixel.
let DEFOCUS = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D city;
    void main() {
        vec3 light=vec3(0.);
        vec2 radius=vec2(16.)/vec2(textureSize(city,0));
        for(int i=0;i<36;i++) {
            float angle=float(i)*2.399963;
            vec2 disc=vec2(cos(angle),sin(angle))*sqrt((float(i)+.5)/36.);
            vec3 c=texture(city,uv+disc*radius).rgb;
            light+=c*c;
        }
        color=vec4(sqrt(light/36.),1.);
    }
    """);

let RESOLVE = embed_shader("frag", """
    #version 450
    layout(location=0) in vec2 uv;
    layout(location=1) in vec2 bird;
    layout(location=2) in vec4 gems;
    layout(location=3) in vec4 before;
    layout(location=4) in vec4 earlier;
    layout(location=5) in vec4 release;
    layout(location=0) out vec4 color;
    layout(set=2,binding=0) uniform sampler2D picture;
    layout(set=3,binding=0) uniform FX { vec4 time; };
    layout(set=2,binding=1) uniform sampler2D city;
    layout(set=2,binding=2) uniform sampler2D soft;

    float noise(vec2 p) {
        vec3 a=fract(p.xyx*.1031);
        a+=dot(a,a.yzx+33.33);
        return fract((a.x+a.y)*a.z);
    }
    vec3 sunset(vec2 p) {
        vec2 q=(p-.5)*vec2(.77,.896)+vec2(.5-.177*time.z,.485+.023*time.w);
        float depth=smoothstep(.22,1.52,time.y);
        vec3 c=mix(texture(soft,q).rgb,texture(city,q).rgb,.04+.85*depth);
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
        return c;
    }

    const vec3 warmth=vec3(1.,.61,.14);
    float glow(vec2 centre){
        vec2 p=(uv-centre)*vec2(1.6,.69)*time.y;
        if(max(abs(p.x),abs(p.y))>.08)return 0.;
        // Hide the bloom when a dark lock crosses the bright crystal.
        vec4 sampleAt=texture(picture,centre);
        float visibility=smoothstep(.78,.97,min(sampleAt.g,sampleAt.r));
        return visibility*exp2(-110.*length(p));
    }
    float grain(vec2 p) {
        return fract(52.982*fract(dot(p,vec2(.06711056,.00583715))))-.5;
    }
    void main(){
        // Only the model needs supersampling. Resolve its coverage and
        // paint the soft skyline once, skipping fully covered pixels.
        // The intermediate image is 3:2 relative to the canvas. Move
        // each bilinear tap to pick up two thirds of the nearest texel.
        vec2 size=vec2(textureSize(picture,0));
        vec2 tap=uv+(fract(uv*size)-.5)/(size*3.);
        vec4 model=texture(picture,tap);
        vec3 c=model.rgb;
        if(time.y<0.){
            vec2 st=(uv-.5)*vec2(1.6,1.);
            vec3 studio=mix(vec3(.985,.896,.83),vec3(.67,.62,.76),smoothstep(.0,1.1,length(st)+uv.y*.21));
            vec2 left=vec2(1.6,5.5)*(uv-bird)*time.y;
            vec2 right=vec2(1.6,5.5)*(uv-gems.xy)*time.y;
            float contact=exp2(-62.*dot(left,left))+exp2(-62.*dot(right,right));
            studio*=1.-.45*contact;
            color=vec4(c+(1.-model.a)*studio,1.);
            return;
        }
        if(model.a<1.) c+=(1.-model.a)*sunset(uv);
        float halo=glow(gems.xy)+glow(gems.zw);
        c+=warmth*halo*.59;
        vec2 p=(uv-bird)*vec2(1.6,1.);
        float d=length(p);
        if(d<.27){
            c+=warmth*.40*exp2(-18.*d)*(1.-smoothstep(.17,.27,d));
            for(int i=0;i<7;i++){
                float a=float(i)*2.399+time.x*1.047;
                float k=fract(float(i)*.402+time.x*.5);
                vec2 dp=p-vec2(cos(a),sin(a))*(.045+.17*k);
                float life=sin(k*3.14159);
                float size=life*(.003+.001*cos(5.*a));
                if(i<4) {
                    vec2 u=abs(dp);
                    float star=sqrt(u.x*u.y)+.16*u.x+.09*u.y;
                    c+=vec3(1.,.87,.48)*(1.-smoothstep(size,size+.001,star))*life;
                }else {
                    vec2 v=vec2(cos(2.*a),sin(2.*a));
                    vec2 q=vec2(dot(dp,v),dot(dp,v.yx*vec2(1.,-1.)));
                    float paper=max(-q.x,abs(q.y)*.87+q.x*.45);
                    c+=vec3(1.,.59,.18)*(1.-smoothstep(size,size+.001,paper))*life;
                }
            }
        }
        if(release.w>=-1. && release.w<5.){
            float t=(release.w+1.)/6.;
            vec2 q=(uv-release.xy)*vec2(1.6,1.)/release.z;
            float range=dot(q,q);
            if(range<2.){
                q=mat2(.983,.184,-.184,.983)*q;
                float energy=sin(3.14159*sqrt(t))*(1.-smoothstep(1.09,2.,range));
                vec2 ring=q*vec2(1.,3.7);
                float radius=1.-(1.-t)*(1.-t);
                float line=abs(length(ring)-radius);
                float stroke=1.-smoothstep(.013,.029+.033*energy,line);
                float taper=smoothstep(-.44,.37,ring.x+ring.y);
                c+=warmth*energy*(stroke*(.2+.65*taper)+.22*exp2(-9.*line));
                vec2 tip=abs(q)*vec2(1.92,3.8);
                float star=tip.x+tip.y+34.*tip.x*tip.y;
                c+=vec3(1.,.94,.76)*energy*(1.-smoothstep(.57,1.21,star));
                c+=warmth*energy*exp2(-4.3*length(q));
            }
        }
        float flight=smoothstep(2.88,3.47,time.x)*(1.-smoothstep(5.45,6.17,time.x));
        vec2 low=min(bird,min(min(before.xy,before.zw),min(earlier.xy,earlier.zw)));
        vec2 high=max(bird,max(max(before.xy,before.zw),max(earlier.xy,earlier.zw)));
        if(flight>0. && all(greaterThan(uv,low-.082)) && all(lessThan(uv,high+.11))){
            vec2 path[5]=vec2[](bird,before.xy,before.zw,earlier.xy,earlier.zw);
            for(int i=1;i<=4;i++){
                float age=float(i)*.2;
                vec2 dir=path[i]-path[i-1];
                vec2 q=uv-path[i];
                float t=clamp(-dot(q,dir)/max(dot(dir,dir),.0001),0.,1.);
                float tail=length((q+t*dir)*vec2(1.6,1.));
                c+=warmth*.22*exp2(-160.*tail)*flight*(1.-age+.2*t);
                for(int k=0;k<3;k++){
                    float a=float(i*3+k)*2.39996+time.x*2.094;
                    vec2 offset=vec2(cos(a),sin(a));
                    vec2 p=(q+dir*float(k)*.333)*vec2(1.6,1.);
                    p+=offset*(.013+.033*age)-vec2(.0,.065*age*age);
                    float fleck=abs(p.x)*1.6+abs(p.y);
                    c+=vec3(1.,.79,.38)*flight*(1.-smoothstep(.001,.002+.006*(1.-age),fleck))*(1.-age);
                }
            }
        }
        // A little warm light from the horizon over the cool city shadows.
        float sun=1.-smoothstep(.0,.54,length((uv-vec2(.85,.46))*vec2(1.3,1.)));
        c+=sun*vec3(.078,.031,.009);
        c=mix(c,c*vec3(1.018,.999,.994)+vec3(.018,.004,.012),1.-c.g);
        c+=grain(gl_FragCoord.xy)*.018;
        color=vec4(c,1.);
    }
    """);

struct Camera { vp: gfx::mat4, eye: float4, pose: float4 }
var mesh=gfx::Texture { 0 };
var sheet=gfx::Texture { 0 };
var city=gfx::Texture { 0 };
var soft=gfx::Texture { 0 };
var result=gfx::Texture { 0 };
var depth=gfx::Texture { 0 };
var point=gfx::Sampler { 0 };
var linear=gfx::Sampler { 0 };
var ink=gfx::Pipeline { 0 };
var face=gfx::Pipeline { 0 };
var curl=gfx::Pipeline { 0 };
var cel=gfx::Pipeline { 0 };
var resolve=gfx::Pipeline { 0 };
var ready=false;
var have_mesh=false;
var have_sheet=false;
var have_city=false;
var last_pose = -1.0;
var last_x = -1.0;
var last_y = -1.0;
var last_flags = -1;
var last_yaw = 0.0;
var last_tilt = 0.0;
var last_zoom = 0.0;

// The Blender export includes framing, head basis, light and gaze for
// each pose. Interpolate within a shot, never through an edit.
var track: f32[1656] = [0;1656];
fn channel(key: i64, field: i64, blend: f64) -> f64 {
    let a=track[key*23+field];
    let b=track[((key+1)%72)*23+field];
    return mix_value(a as f64,b as f64,blend);
}

fn vector(key: i64, field: i64, blend: f64) -> float3 {
    return float3 { channel(key,field,blend) as f32, channel(key,field+1,blend) as f32, channel(key,field+2,blend) as f32 };
}

var vertices=gfx::Buffer { 0 };
var indices=gfx::Buffer { 0 };

fn load_geometry() -> bool {
    if indices.id!=0 { return true; }
    let file="meshes/yura.bin";
    let size=mesh_size(file);
    if size==0 { return false; }
    if size!=MODEL_BYTES { gpu_log("Yura geometry does not match the animation"); return false; }
    var data: u8[>..] = [];
    data.resize(size,0);
    read_mesh(file,data[..]);
    vertices=gfx::vertex_buffer(data[..VERTEX_BYTES]);
    indices=gfx::index_buffer(data[VERTEX_BYTES..CAMERA_OFFSET]);
    for i in track.len {
        let v,ok=binary::read_f32le(data[..],CAMERA_OFFSET+i*4);
        if !ok { return false; }
        track[i]=v;
    }
    if vertices.id==0 || indices.id==0 { gpu_complain(); return false; }
    return true;
}

fn smoothstep(a: f64, b: f64, x: f64) -> f64 {
    let v=clamp((x-a)/(b-a),0.0,1.0);
    return v*v*(3.0-2.0*v);
}

// Follow the head through its turn and bank. A fixed world-space
// tilt would also change the cheek in profile. See drive_portrait.
fn low_angle(eye: float3, f: i64, blend: f64) -> f32 {
    let up=vector(f,14,blend);
    let forward=vector(f,17,blend);
    // Undo the offset from neck pivot to portrait centre in yura_mesh.py.
    let pivot=vector(f,8,blend)-up*((19.0/400.0) as f32)-forward*((7.0/400.0) as f32);
    let sight=normalize(eye-pivot);
    let low=smoothstep(0.16,0.72,-dot(sight,up) as f64);
    let front=smoothstep(0.26,0.65,dot(sight,forward) as f64);
    return (low*front) as f32;
}

fn geometry(range: Range, key: i64) {
    var count=range.orbit;
    if key<72 {
        count=if key<24 { range.turn } else { if key<52 { range.flight } else { range.landing } };
    }
    gfx::bind_vertex_buffer(vertices);
    gfx::bind_index_buffer(indices,2,range.offset);
    gfx::draw_indexed(count);
}

fn color_pass(program: gfx::Pipeline, range: Range, key: i64, camera: Camera, lighting: float4[3]) {
    gfx::bind(program);
    gfx::bind_texture(gfx::VERTEX,0,mesh,point);
    gfx::bind_texture(gfx::FRAGMENT,0,sheet,linear);
    gfx::uniforms(gfx::VERTEX,0,camera);
    gfx::uniforms(gfx::FRAGMENT,0,lighting);
    geometry(range,key);
}

fn load() -> bool {
    if !ready {
        mesh=gfx::texture2d(MESH_W,MESH_H);
        sheet=gfx::texture2d(1536,1024);
        city=gfx::texture2d(1672,941);
        result=gfx::texture2d(SS_W,SS_H,gfx::RGBA8,gfx::SAMPLED|gfx::COLOR_TARGET);
        depth=gfx::depth_target(SS_W,SS_H);
        point=gfx::sampler(gfx::NEAREST,gfx::CLAMP);
        linear=gfx::sampler(gfx::LINEAR,gfx::CLAMP);
        var formats:u8[16]=[0;16];
        for i in 6 { formats[i]=gfx::VERTEX_UBYTE4_NORM; }
        ink=gfx::pipeline(MODEL,INK,gfx::PipelineDesc { cull:gfx::CULL_FRONT, depth_test:true, depth_write:true, formats:formats, .. });
        face=gfx::pipeline(MODEL,FACE,gfx::PipelineDesc { cull:gfx::CULL_BACK, depth_test:true, depth_write:true, formats:formats, .. });
        curl=gfx::pipeline(MODEL,CURL,gfx::PipelineDesc { cull:gfx::CULL_BACK, depth_test:true, depth_write:true, formats:formats, .. });
        cel=gfx::pipeline(MODEL,CEL,gfx::PipelineDesc { cull:gfx::CULL_BACK, depth_test:true, depth_write:true, formats:formats, .. });
        resolve=gfx::pipeline(GLINT,RESOLVE);
        if face.id==0 || curl.id==0 || ink.id==0 || cel.id==0 || resolve.id==0 { gpu_complain(); }
        ready=true;
    }
    if !have_mesh { have_mesh=gpu_upload_art(mesh.id,"meshes/yura.png"); }
    if !have_sheet { have_sheet=gpu_upload_art(sheet.id,"blender/yura-paint.webp"); }
    if !have_city && gpu_upload_art(city.id,"bg/yura-city.webp") {
        have_city=true;
        let blur=screen_shader(DEFOCUS);
        soft=gfx::texture2d(206,116,gfx::RGBA8,gfx::SAMPLED|gfx::COLOR_TARGET);
        gfx::begin_pass(soft,gfx::Texture { 0 },float4 { 0,0,0,1 });
        gfx::bind(blur);
        gfx::bind_texture(gfx::FRAGMENT,0,city,linear);
        gfx::draw(3);
        gfx::end_pass();
    }
    let geometry_ready=load_geometry();
    return have_mesh && have_sheet && have_city && geometry_ready;
}

fn present(seconds: f64) {
    gpu_present();
    let t=seconds-floor(seconds/8.0)*8.0;
    if !toggle("inspect") && toggle("subtitles") && t*9+0.00001>=4 && t*9+0.00001<23 {
        subtitle("You’re such a punk.");
    }
}

export "anime-3d" fn draw(time: f64, dt: f64, px: f64, py: f64, hover: bool) {
    if !gpu_ready() || !load() { return; }
    let two_tone = toggle("tone");
    let tidy = toggle("normals");
    let outline = toggle("outline");
    let hold = toggle("hold");
    let pt = if hold { floor(time * 9.0+0.00001) / 9.0 } else { time };
    let x = if hover { px } else { -1.0 };
    let y = if hover { py } else { -1.0 };
    let studio=toggle("inspect");
    let spin=studio && toggle("spin");
    let turn=if spin { time*45.0-number_control("origin",0) } else { 0.0 };
    let yaw=(number_control("yaw",0)+turn)*PI/180.0;
    let elevation=number_control("elevation",0)*PI/180.0;
    let zoom=number_control("zoom",90)*0.01;
    let correct=studio && toggle("correct");
    let flags = (if two_tone { 1 } else { 0 }) + (if tidy { 2 } else { 0 }) + (if outline { 4 } else { 0 })
        + (if studio { 8 } else { 0 }) + (if correct { 16 } else { 0 });
    if pt == last_pose && x == last_x && y == last_y && flags == last_flags && yaw == last_yaw && elevation == last_tilt && zoom == last_zoom {
        present(pt);
        return;
    }
    last_pose = pt;
    last_x = x;
    last_y = y;
    last_flags = flags;
    last_yaw = yaw;
    last_tilt = elevation;
    last_zoom = zoom;

    let t = pt - floor(pt/8.0)*8.0;
    let a = t*PI/4.0;
    let frame = t*9.0;
    let f = (floor(frame+0.00001) as i64)%72;
    let blend = if hold { 0.0 } else { max(0.0,frame-floor(frame+0.00001)) };
    let key=if studio { 72 } else { f };
    let mix=if f==23 || f==51 || f==71 { 0.0 } else { blend };
    var focus=vector(f,0,mix);
    var span=channel(f,3,mix);
    var arc=channel(f,4,mix);
    var tilt=channel(f,5,mix);
    var roll=channel(f,6,mix);
    var dist=channel(f,7,mix);
    if studio {
        // Keep the pivot near the head for the portrait, near the
        // centre of the character's height for a full turntable.
        span=3.12*exp(-2.16*zoom);
        let rise=((3.12-span)/2.76) as f32;
        focus=lerp(float3 {0.036,-0.32,0},vector(f,8,blend),rise);
        arc=yaw;
        tilt=elevation;
        roll=0;
        dist=5.8;
    }
    let eye=focus+float3 { (sin(arc)*cos(tilt)*dist) as f32, (sin(tilt)*dist) as f32, (cos(arc)*cos(tilt)*dist) as f32 };
    // Zero for the film. In Inspect model the last channel runs
    // from one (rest) to two (full corrective).
    let shape=if correct { low_angle(eye,f,blend) } else { 0 as f32 };
    let blink=max(1.0-clamp(abs(frame-23.0),0,1),
        0.13*ease_in_out(clamp((frame-15.0)/5.0,0,1))*ease_in_out(clamp((23.0-frame)/2.0,0,1)));
    let pose = float4 { f as f32, blink as f32, blend as f32, if studio { 1+shape } else { 0 } };
    let view=gfx::look_at(eye,focus,float3 {(-cos(arc)*sin(roll)) as f32,cos(roll) as f32,(sin(arc)*sin(roll)) as f32});
    let proj=gfx::perspective((2*atan(span/(2.0*dist))) as f32,1.6,0.12,12);
    let vp=gfx::mul(proj,view);
    let lx=if hover { (px-80)/65 } else { 0.64+0.45*sin(a) };
    let ly=if hover { (60-py)/50 } else { 0.64 };
    let pulse=1.0-clamp(abs(frame-18.0)/3.2,0.0,1.0);
    gfx::begin_pass(result,depth,float4 { 0,0,0,0 });
    if outline {
        gfx::bind(ink);
        gfx::bind_texture(gfx::VERTEX,0,mesh,point);
        gfx::uniforms(gfx::VERTEX,0,Camera { vp,float4 { eye.x,eye.y,eye.z,(0.0032*span) as f32 },pose });
        geometry(INK_RANGE,key);
    }
    let camera=Camera { vp,float4 { eye.x,eye.y,eye.z,0 },pose };
    let key_depth=if hover || studio { 0.75 } else { channel(f,20,blend) };
    let light_x=if studio { cos(arc)*lx+sin(arc)*0.75 } else { lx };
    let light_z=if studio { cos(arc)*0.75-sin(arc)*lx } else { key_depth };
    let world=float3 { light_x as f32,ly as f32,light_z as f32 };
    let side=dot(world,vector(f,11,blend));
    let high=dot(world,vector(f,14,blend));
    let forward=dot(world,vector(f,17,blend));
    let glance=channel(f,21,blend);
    let drop=channel(f,22,blend);
    let lighting=[float4 { world.x,world.y,world.z,glance as f32 },
        float4 { if two_tone { 1 } else { 0 },if tidy { 1 } else { 0 },blink as f32,pulse as f32 },float4 { side,high,forward,drop as f32 }];
    color_pass(face,FACE_RANGE,key,camera,lighting);
    color_pass(curl,CURL_RANGE,key,camera,lighting);
    color_pass(cel,CEL_RANGE,key,camera,lighting);
    gfx::end_pass();

    gfx::begin_screen(float4 { 0,0,0,1 });
    gfx::bind(resolve);
    gfx::bind_texture(gfx::VERTEX,0,mesh,point);
    gfx::uniforms(gfx::VERTEX,0,Camera { vp,float4 { 0,0,0,0 },pose });
    gfx::uniforms(gfx::FRAGMENT,0,float4 { t as f32,(if studio { -span } else { span }) as f32,sin(arc) as f32,cos(a) as f32 });
    gfx::bind_texture(gfx::FRAGMENT,0,result,linear);
    gfx::bind_texture(gfx::FRAGMENT,1,city,linear);
    gfx::bind_texture(gfx::FRAGMENT,2,soft,linear);
    gfx::draw(3);
    gfx::end_pass();
    present(pt);
}
