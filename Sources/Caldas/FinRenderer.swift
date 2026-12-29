#if WINDOWS_PORT
import Foundation
#else
import Metal
import QuartzCore
#endif

// Coordinates run from the lips toward the tail. Each fin is a separate
// membrane, parameterized from its attachment to its free edge.
private let bettaSource = """
    #include <metal_stdlib>
    using namespace metal;
    struct Frame {
        float time,phase,effort,yaw,pitch,bank,spread,breath,paddle,brake,trail,gulp;
        float flex,gaze,sweep,flutter;
        float4 bubbleA,bubbleB,bubbleC,pellet;
    };
    struct Sample {
        float4 clip [[position]];
        float3 world;
        float3 local;
        float2 uv;
        float action;
        uint part [[flat]];
    };
    float2 rotate2(float2 p,float a) {
        float s=sin(a),c=cos(a);
        return float2(c*p.x-s*p.y,s*p.x+c*p.y);
    }
    float2 arc(float2 a, float2 b, float2 c, float t) {
        return mix(mix(a,b,t),mix(b,c,t),t);
    }
    float hash(float2 p) {
        float3 q=fract(p.xyx*float3(.1031,.1030,.0973));
        q+=dot(q,q.yzx+33.33);
        return fract((q.x+q.y)*q.z);
    }
    float noise(float2 p) {
        float2 i=floor(p), f=fract(p);
        f=f*f*(3.-2.*f);
        return mix(mix(hash(i),hash(i+float2(1,0)),f.x),
                   mix(hash(i+float2(0,1)),hash(i+1.),f.x),f.y);
    }
    float3 sphere(float u,float v) {
        float a=6.283185*v, b=3.141593*u;
        return float3(-cos(b),sin(b)*cos(a),sin(b)*sin(a));
    }
    vertex Sample swim(uint vertexNumber [[vertex_id]],constant Frame &f [[buffer(0)]]) {
        uint id=vertexNumber>>20;
        float u=float(vertexNumber & 1023)/960., v=float((vertexNumber>>10)&1023)/960.;
        if(id>=12) {
            float4 bead=id==12 ? f.bubbleA : id==13 ? f.bubbleB : id==14 ? f.bubbleC : f.pellet;
            float2 q=float2(u,v)*2.-1.;
            float2 pos=bead.xy+q*bead.z;
            return {float4(pos.x/79.,pos.y/63.8,.03,1.),float3(pos,0.),float3(q,0.),float2(u,v),bead.w,id};
        }
        float t=f.time, wave=f.phase;
        float3 p;
        float side=(id%2==0) ? 1. : -1.;
        if (id==0) {
            // Rounded forehead and jaw converge at the caudal peduncle.
            float a=v*6.283185;
            float x=321.+299.*u;
            float jaw=1.-smoothstep(0.,.16,u);
            float cheek=exp(-powr(abs(u-.256)*7.5,2.));
            float spine=-121.+143.*sin(1.52*u)+2.*sin(6.283*u);
            float h=77.*powr(max(.0,sin(3.141593*u)),.72)*(1.-.70*u)+19.*u;
            h+=8.*jaw+6.*cheek;
            h*=1.-smoothstep(.86,1.,u);
            float w=h*(.64-.26*u)+8.*cheek;
            p=float3(x,spine+h*cos(a),w*sin(a));
            p.x-=cos(a)*h*.11;
            p.y+=cos(a)*5.*smoothstep(.04,.15,u)*(1.-smoothstep(.19,.42,u));
            p.y-=jaw*(4.+f.breath*2.+f.gulp*8.)*max(.0,-cos(a));
            float gill=exp(-powr(abs((p.x-419.-.2*(p.y+74.))*.052),2.));
            p.z*=1.+(.065*f.breath+.18*f.spread)*gill;
            p.y-=5.*smoothstep(.85,1.,u);
        } else if(id<=5) {
            float2 root,mid,tip;
            float rays=1.;
            if (id==1) {
                root=float2(559.+25.*sin(3.14*v),43.-52.*v);
                mid=arc(float2(653,99),float2(808,6),float2(673,-139),v);
                tip=arc(float2(766,132),float2(1018,9),float2(840,-169),v);
                tip.x+=13.*sin(17.*v)+8.*sin(33.*v+1.);
                tip.y+=13.*sin(9.*v)+10.*cos(17.*v);
                rays=18.;
            } else if(id==2) {
                root=arc(float2(454,12),float2(509,45),float2(578,38),v);
                mid=arc(float2(531,149),float2(660,181),float2(690,57),v);
                tip=arc(float2(638,171),float2(733,267),float2(825,64),v);
                tip.y+=13.*cos(10.*v);
                rays=12.;
            } else if(id==3) {
                root=arc(float2(434,-96),float2(500,-61),float2(575,-1),v);
                mid=arc(float2(500,-93),float2(614,-161),float2(741,-112),v);
                tip=arc(float2(648,-132),float2(835,-207),float2(846,-147),v);
                rays=14.;
            } else {
                root=float2(433.+v*18.,-105.+v*4.);
                mid=float2(522.+32.*v,-50.+14.*v);
                tip=float2(559.+side*23.+v*6.,-81.+side*12.+9.*sin(3.*t-u*4.+side));
                rays=3.;
            }
            float k=v*rays*6.283185;
            float current=t*2.0+f.trail*1.7;
            float eddy=sin(1.4*t-v*7.-u*5.+f.trail)+.52*sin(2.8*t+v*19.-u*8.);
            mid.y+=8.*eddy;
            tip.x+=9.*eddy;
            tip.y+=10.*eddy;
            float ripple=sin(k*.46+u*3.7-current*.70)+.55*sin(k+u*5.+sin(16.*v)-current*.40);
            float frill=sin(k*.27+1.)+.54*sin(k*.83+v*5.)+.34*sin(k*1.57);
            float s=u+powr(u,4.)*frill*(id>=4 ? .007:.026);
            float2 q=arc(root,mid,tip,s);
            float r=smoothstep(.02,1.,u);
            q.y+=r*(ripple*5.4+8.*sin(current+v*9.-u*4.)+3.*sin(k*.17-u*5.+current));
            float fan=.97+.18*f.spread+.095*f.brake-.17*f.effort;
            q.y=mix(root.y,q.y,fan);
            q.x-=r*(8.*f.spread+16.*f.brake+7.*cos(current+v*12.));
            float z=(id==2 ? 8.:id==3 ? -7.:id>=4 ? 26.*side:0.);
            p=float3(q,z+u*(ripple*11.+13.*sin(v*4.+current-3.*u)));
        } else if(id<=7) {
            float phase=f.paddle+side*(.97+f.bank+.52*f.flex);
            // The inner fin brakes while its partner rows into a turn.
            float stroke=sin(phase);
            float spread=.84+.15*cos(phase)+f.brake*.29;
            float a=.53+1.19*(v-.39)*spread+stroke*.47-.26*f.brake;
            float r=u*(37.+38.*sin(v*3.14159)+1.1*sin(71.*v));
            float reach=.34+.28*cos(phase)+.18*f.brake+.13*f.sweep-.1*side*f.flex;
            p=float3(431,-90,side*41.)+r*float3(cos(a)*(.92-.29*stroke),sin(a),side*reach);
            p.z+=u*2.*sin(57.*v+u*3.-phase);
        } else if(id<=9) {
            p=float3(365,-101,side*31.8)+sphere(u,v)*float3(16.,15.8,12.8);
        } else {
            float gape=1.92+1.12*f.breath+4.7*f.gulp;
            p=sphere(u,v)*float3(14.3,3.7,12.5);
            p.y+=.21*p.x+side*gape+.023*p.z*p.z;
            p+=float3(331,-121.-f.gulp*3.,0);
        }
        float3 local=p;
        if(id==8 || id==9) {
            // The pupil sits on the curved cornea. A forward glance across
            // both eyes remains visible while he turns toward the viewer.
            float z=side*p.z-31.8;
            float inward=.19+.68*abs(sin(f.yaw));
            local.x=365.+(p.x-365.)*cos(inward)+z*sin(inward)-1.8*f.gaze;
        }
        float x=clamp((p.x-364.)/557.,0.,1.08);
        // The head starts the turn, then the peduncle and the veil follow.
        float tail=smoothstep(.08,.98,x);
        float steering=mix(f.bank,f.trail,smoothstep(.28,.92,x));
        float bend=(11.+98.*f.effort+56.*f.flutter)*sin(wave-5.3*x)+144.*steering;
        // A wave travels along the spine. The free edge of the veil lags
        // behind the attachment and folds inward as the fish brakes.
        float spine=smoothstep(.04,.43,x)*(1.-smoothstep(.43,.88,x));
        p.z+=spine*(22.*f.flex+13.*f.sweep*sin(wave-3.6*x));
        if(id>=1 && id<=5) {
            float hem=u*u;
            float wake=sin(wave-4.8*u+v*4.)*(13.*f.sweep+19.*f.flutter);
            p.z+=hem*(wake+23.*f.trail*sin(v*5.-u*3.));
            p.x-=hem*(6.*f.sweep+.19*abs(wake));
            p.y+=hem*(.42*wake+6.*sin(wave-5.2*u)*f.flutter);
        }
        // Roll the long veil out to one side on a frontal approach.
        p.z+=tail*(bend+sin(f.yaw)*(89.+32.*sin(wave-2.7*x)));
        p.x-=tail*bend*bend*.00183;
        p.y+=tail*(3.+6.*f.effort)*sin(wave-6.*x+.97);
        p.xy-=float2(615,0);
        p.xy=rotate2(p.xy,f.pitch);
        p.xz=rotate2(p.xz,f.yaw);
        p.yz=rotate2(p.yz,-f.bank*.25);
        return {float4(p.x/395.,p.y/319.,.5-p.z/930.,1),p,local,float2(u,v),f.breath+.9*f.spread,id};
    }

    fragment float4 silk(Sample in [[stage_in]]) {
        float3 p=in.local;
        if(in.part>=12) {
            float2 q=p.xy;
            float d=dot(q,q);
            if(d>=1.) discard_fragment();
            float z=sqrt(max(0.,1.-d));
            float3 n=float3(q,z);
            float sheen=powr(saturate(dot(n,float3(-.43,.61,.665))),29.);
            float edge=smoothstep(.36,1.,d);
            float alpha=in.action*(1.-smoothstep(.88,1.,d));
            float3 tint;
            if(in.part==15) {
                float sun=saturate(dot(n,float3(-.36,.7,.61)));
                tint=mix(float3(.39,.115,.037),float3(1.,.79,.27),sun)+.17*sheen;
                tint*=.84+.23*noise(q*13.);
            } else {
                float shimmer=.5+.5*sin(10.*q.y+6.*q.x);
                float3 film=mix(float3(.26,.74,1.),float3(.96,.69,1.),shimmer);
                tint=mix(film,float3(1.,.99,.96),saturate(.24+sheen+.42*edge));
                alpha*=saturate(.09+.72*edge+.96*sheen+.32*smoothstep(.36,.85,-q.y));
            }
            return float4(saturate(tint)*alpha,alpha);
        }
        float u=in.uv.x,v=in.uv.y;
        float3 N=normalize(cross(dfdx(in.world),dfdy(in.world)));
        if(N.z<0.) N=-N;
        float3 L=normalize(float3(-.43,.8,.51));
        float light=saturate(dot(N,L));
        float spec=powr(saturate(dot(N,normalize(float3(-.32,.52,1)))),14.);
        float grain=noise(p.xy*.51);
        float3 c;
        if(in.part==0) {
            float y=cos(6.283185*v);
            float2 q=float2(u*33.-1.42*y,acos(clamp(y,-1.,1.))*7.8);
            q+=.39*noise(q*.74)+.18*sin(q.yx*.93);
            q.x+=.5*floor(q.y);
            float2 tile=fract(q)-.5;
            float seed=hash(floor(q));
            float d=length((tile+float2(.18,0.))*float2(.8,1.));
            float edge=smoothstep(.36,.6,d);
            float glint=exp(-43.*dot(tile+float2(.09,.17),tile+float2(.09,.17)));
            float stain=noise(p.xy*.05)+.47*noise(p.xy*.13);
            float fade=smoothstep(.57,.89,u-.22*y+stain*.14);
            float silver=saturate(.99-u+.47*y+.21*(stain-.6));
            float3 base=mix(float3(.078,.11,.17),float3(.31,.59,1.03),silver);
            base=mix(base,float3(.94,.92,1.),saturate(.24+.85*y-u*.48));
            base=mix(base,float3(.125,.097,.114),fade*.85);
            float iridescence=saturate(.21+N.y+seed*.6+.3*sin(6.*N.x));
            float3 flash=mix(float3(.32,.16,.58),float3(.38,.86,1.),iridescence);
            float enamel=smoothstep(.035,.19,u)*(.66+.34*(1.-fade));
            c=base*(.82+.27*light);
            c+=enamel*(flash*(.3*glint+.155*seed+.105*spec)-.32*base*edge+.09*tile.y);
            c=mix(c,float3(.62,.44,.28)*(.8+.24*stain),smoothstep(.39,1.,-y)*(.94-.95*u));
            c=mix(c,float3(.97,.82,.61),1.-smoothstep(326.,355.,p.x+4.*stain));
            c+=.115*(grain-.5)+.12*(stain-.74);
            // Operculum and suborbital plate, with the rim opening on each breath.
            float h=p.y+78.;
            float fold=p.x-(425.-.007*h*h+.27*h+3.4*in.action);
            float cheek=smoothstep(-136.,-104.,p.y)*(1.-smoothstep(-54.,-15.,p.y));
            c*=1.-.65*exp(-abs(fold)*.19)*cheek;
            c+=cheek*exp(-abs(fold+5.)*.39)*float3(.43,.28,.18);
            float socket=length((p.xy-float2(365,-101))*float2(.97,1.));
            c*=1.-.47*exp(-abs(socket-16.)*.27);
            c+=.28*exp(-abs(socket-19.)*.51);
            c*=1.-.75*exp(-.3*length(p.xy-float2(345,-98)));
            float stem=smoothstep(.75,.97,u);
            c=mix(c,float3(.043,.094,.19)+.049*sin(y*47.+4.*u),stem);
            c*=1.-.69*exp(-.23*abs(p.y+122.-.25*(p.x-331.)))*(1.-smoothstep(327.,352.,p.x));
        } else if(in.part>=10) {
            c=float3(.97,.8,.58)*(.53+.47*light)+spec*.27+.07*grain;
        } else if(in.part>=8) {
            float2 xy=(p.xy-float2(365,-101))/16.;
            float r=length(xy);
            float iris=.5+.5*cos(atan2(xy.y,xy.x)*43.);
            c=mix(float3(.012,.026,.066),float3(.25,.41,.62)+.105*iris,smoothstep(.57,.69,r));
            c=mix(c,float3(.92,.76,.56),smoothstep(.74,.95,r));
            c*=.68+.35*light;
            c+=float3(.31,.46,.72)*smoothstep(.08,.58,xy.y)*.49;
            float2 catchlight=xy+float2(.31,-.39);
            c+=.73*exp(-96.*dot(catchlight,catchlight))+.31*spec;
        } else {
            float rays=in.part==1 ? 19. : in.part==2 ? 12.: in.part==3 ? 14.:in.part>=6 ? 13.:3.;
            float k=v*rays+.18*sin(v*24.+u*4.)+.05*sin(v*36.-u*12.);
            float filament=noise(float2(u*4.3,k*24.));
            float fork=smoothstep(.42,.88,u)*(.14+.06*sin(v*24.));
            float cloud=noise(float2(u*4.,k*1.09));
            float streak=noise(float2(u*5.,k*9.));
            float fold=.5+.5*sin(6.283185*k+.83*sin(2.1*k+u*4.)+cloud*1.86);
            float ray=abs(sin(k*8.83+.7*sin(k*3.4+u*4.)+cloud*.84));
            float line=1.-smoothstep(.04,.29,abs(ray-fork));
            float detail=1.-smoothstep(.035,.22,fwidth(v)*rays);
            line=mix(.20,line,detail);
            float bands=noise(float2(u*1.88,k*.72));
            float red=smoothstep(.89,1.1,u+.48*bands-.20*streak+.16*cloud-(in.part==2 ? .014:.211));
            if(in.part==4||in.part==5) red=smoothstep(.28,.59,v);
            float3 ink=float3(.014,.029,.072);
            float3 blue=mix(ink,float3(.16,.39,.99),saturate(.74*fold+.59*streak-.36*bands-.11));
            float satin=.62*streak+.38*cloud;
            blue+=float3(.61,.59,.66)*smoothstep(.38,.89,satin)*(.18+line*.45+.41*fold);
            blue+=float3(.37,.23,.31)*smoothstep(.57,1.,u)*fold;
            c=mix(blue,mix(float3(.36,.014,.071),float3(1.19,.093,.055),fold*.43+streak*.71),red);
            c*=.62+.48*light+.23*streak;
            c+=float3(.51,.62,.81)*(.18*spec+.09*line+.05*grain);
            c+=detail*(filament-.5)*.156;
            c*=.62+.38*smoothstep(.0,.47,u);
            if(in.part>=6) {
                c=mix(float3(.036,.046,.058),float3(.42,.63,.73),streak*fold*.65+line*.52);
                c+=float3(.93,.52,.43)*exp(-8.*u);
            }
            float edge=smoothstep(.7,1.,u);
            float alpha=1.-edge*(.095+.41*streak)*(1.-line);
            if(in.part>=6) alpha=.83-.47*u+.16*line;
            if(in.part<=3) {
                float fray=(.025+.029*cloud)*powr(abs(sin(k*4.1)),2.)+.02*streak;
                if(u>1.-fray) discard_fragment();
                c+=.25*float3(.9,.79,.9)*smoothstep(.84,1.,u)*line;
            }
            return float4(saturate(c)*alpha,alpha);
        }
        return float4(saturate(c),1);
    }
    """

#if !WINDOWS_PORT
typealias FinRenderer = GridRenderer<FinPose>
#if !OFFLINE_RENDER
    typealias FishView = GridView<FinPose>
#endif

#endif

extension FinPose: GridPose {
    static let size = CGSize(width: 158, height: 127.6)
    static let shader = bettaSource
    static let vertex = "swim"
    static let fragment = "silk"
    static let parts = 16

    static func resolution(_ part: Int, _ tier: Int) -> (Int, Int) {
        if part >= 12 { return (1, 1) }
        let cols: Int
        let rows: Int
        switch part {
        case 0:
            cols = [32, 40, 48, 64][tier]
            rows = [20, 24, 32, 40][tier]
        case 1...3:
            cols = [12, 16, 20, 24][tier]
            rows = [64, 80, 96, 120][tier]
        case 4...5:
            cols = [8, 10, 12, 16][tier]
            rows = 8
        case 6...7:
            cols = [8, 10, 12, 16][tier]
            rows = [16, 20, 24, 32][tier]
        case 8...9:
            cols = [12, 16, 20, 24][tier]
            rows = [12, 16, 20, 24][tier]
        default:
            cols = 12
            rows = 12
        }
        return (cols, rows)
    }
}
