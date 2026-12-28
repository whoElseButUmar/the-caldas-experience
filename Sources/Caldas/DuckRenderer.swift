#if WINDOWS_PORT
import Foundation
#else
import Metal
import QuartzCore
#endif

struct DuckPose: GridPose {
    var time: Float = 0, yaw: Float = 0, glance: Float = 0, pitch: Float = 0
    var tilt: Float = 0, blink: Float = 0, bill: Float = 0, step: Float = 0
    var stride: Float = 0, flap: Float = 0, crouch: Float = 0, jump: Float = 0
    var carry: Float = 0, wag: Float = 0, lean: Float = 0, tuft: Float = 0
    var height: Float = 0, fluff: Float = 0, reach: Float = 0, spread: Float = 0
    var roll: Float = 0, bob: Float = 0, shift: Float = 0, counter: Float = 0
    var leftZ: Float = 0, leftY: Float = 0, leftToe: Float = 0, leftX: Float = 0
    var rightZ: Float = 0, rightY: Float = 0, rightToe: Float = 0, rightX: Float = 0

    var spin: Float = 0, balance: Float = 0, prop: Float = 0, propX: Float = 0
    var propY: Float = 0, tongue: Float = 0, swallow: Float = 0, peaDepth: Float = 0

    static func fibers(_ tier: Int) -> Int { [14500, 27500, 47500, 78000][tier] }

    static let size = CGSize(width: 154, height: 136)
    static let vertex = "waddle"
    static let fragment = "plumage"
    static let parts = 26

    static func resolution(_ part: Int, _ tier: Int) -> (Int, Int) {
        let n = [16, 20, 24, 32][tier]
        switch part {
        case 0, 1: return (n, n * 2)
        case 14, 15: return (n, n * 2)
        case 2...5, 16...17: return (n / 2, n)
        case 6, 7: return (max(20, n), max(24, n))
        case 22, 23: return (max(16, n / 2), max(16, n))
        case 18, 19: return (n, 16)
        case 24: return (1, 1)
        default: return (8, 12)
        }
    }

    static let shader = """
    #include <metal_stdlib>
    using namespace metal;

    struct Duck {
        float time,yaw,glance,pitch,tilt,blink,bill,step,stride,flap,crouch,jump,carry,wag,lean,tuft,height;
        float fluff,reach,spread,roll,bob,shift,counter;
        float4 leftFoot,rightFoot;
        float spin,balance,prop,propX,propY,tongue,swallow,peaDepth;
    };
    struct Sample {
        float4 position [[position]];
        float3 normal, local;
        float2 uv;
        uint part [[flat]];
        float lid;
    };
    float2 rot(float2 v,float a) {
        return float2(v.x*cos(a)-v.y*sin(a),v.y*cos(a)+v.x*sin(a));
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

    float3 model(uint id,float u,float v,constant Duck &f,thread float3 &local, float3 offset=float3(0)) {
        float a=3.141593*u,b=6.283185*v;
        float3 s=float3(sin(a)*cos(b),-cos(a),sin(a)*sin(b));
        float side=(id%2==0) ? -1. : 1.;
        float breath=.63*sin(3.68*f.time);
        float sway=sin(f.step)*f.stride;
        float rise=f.bob-7.3*f.crouch;
        float3 p=s;
        local=s;
        bool head=(id==1 || (id>=4 && id<=12) || id==22 || id==23);
        if(id==0) {
            p*=float3(27.8-1.6*s.y,24.8+breath,35.4-2.2*s.y);
            p.y+=37.-2.9*s.z;
            p.z+=1.8*f.swallow*smoothstep(.56,1.,s.z)*smoothstep(32.,46.,p.y);
            p.z+=6.1*s.y-6.8;
            local=p;
        } else if(id==1) {
            float cheeks=1.+.1*exp(-8.*(s.y+.32)*(s.y+.32));
            p*=float3(25.9*cheeks,24.8,25.);
            p.z+=1.2*(1.-s.y);
            local=p;
        } else if(id<=3) {
            // Swing from the shoulder. The left tip wraps around the grip.
            float t=.5-.5*s.y, hold=id==2 ? f.carry : 0.;
            float angle=.16+f.flap*1.32+.078*side*sway+side*f.spread;
            float2 arm=rot(float2(1.+s.x*(6.5-2.8*t),-22.*t),angle);
            p=float3(side*(22.+arm.x),48.+arm.y,4.+s.z*(14.2-3.7*t)-27.*t*(1.-.9*f.flap));
            float3 grab=float3(-23.-6.*sin(t*3.14)+5.*t+s.x*5.9,46.-25.*t,7.+28.*sin(t*1.72)+s.z*7.);
            p=mix(p,grab,hold);
        } else if(id<=5) {
            p*=float3(4.09,mix(4.53,.56,f.blink),mix(3.55,1.32,f.blink));
            p.y+=.85*f.blink*(1.-s.x*s.x);
            p.xz=rot(p.xz,-side*.61);
            p+=float3(side*15.45,.92,22.12);
        } else if(id<=9 || id==22 || id==23) {
            // The lip, palate and tongue share the same hinge behind the cheeks.
            float t=.5-.5*cos(a);
            float x=cos(b), y=sin(b);
            float open=saturate(f.bill);
            float jaw=.397*open;
            float lift=.073*open;
            float2 pivot=float2(-5.3,19.);
            if(id==6 || id==7) {
                bool top=id==6;
                float r=sqrt(saturate(1.-powr(abs(2.*t-1.),3.6)));
                float width=(top ? 10.6:10.05)*r*(.88+.12*smoothstep(.18,.76,t));
                float z=18.+(top ? 24.:23.48)*t;
                float rim=-5.6-1.26*t+.59*t*t+1.32*x*x*r*r+.40*smoothstep(.82,1.,t);
                float crown=2.1+4.62*(1.-smoothstep(.08,.65,t));
                float thick=top ? (y>0. ? crown:.43) : (y>0. ? .35:2.26);
                float h=r*thick*y;
                p=float3(width*x,rim+h+(top ? .22:-.30),z);
                local=float3(p.x,y,z);
                p.yz=pivot+rot(p.yz-pivot,top ? -lift:jaw);
            } else if(id==22 || id<=9) {
                // The lining runs from the palate down to the inside of the jaw.
                float across=id==22 ? 2.*u-1. : side;
                float z=id==22 ? 27.46+.43*across*across : 18.+9.89*u;
                float w=(id==22 ? 8.22 : 8.22*sqrt(u))*(1.-.068*sin(3.14159*v));
                float cheek=abs(across);
                float h=-6.02+.62*cheek*cheek;
                p=float3(across*w,h,z);
                p.y+=mix(.81,-.87,v);
                p.z-=.61*sin(3.14159*v);
                p.yz=pivot+rot(p.yz-pivot,mix(-lift,jaw,v));
                local=float3(cheek,v,z);
            } else {
                float r=sqrt(saturate(1.-powr(abs(2.*t-1.),3.)));
                float reach=clamp(f.tongue,-1.,1.);
                float z=19.+t*(19.3+2.4*reach-3.4*f.swallow);
                float arch=(1.16+.63*t*t)*smoothstep(.0,.47,t);
                arch+=(.88*y-.21*exp(-19.*x*x))*r;
                p=float3(6.42*r*x,-6.51+open*(arch+1.08*reach*t*t)+.19*y*r,z);
                local=float3(x,y,t);
                p.yz=pivot+rot(p.yz-pivot,jaw);
            }
        } else if(id<=12) {
            float i=float(id)-11., t=.5+.5*s.y;
            p*=float3(1.52-1.1*t,5.,1.4);
            p.y=22.+(8.6-2.35*abs(i))*t;
            p.x+=i*(.9+1.7*t*t)+t*t*(f.tuft+3.7);
            p.z-=1.+8.*t*t;
        } else if(id==13) {
            p*=float3(13.,8.6,15.);
            p.yz=rot(p.yz,.42);
            p+=float3(7.*f.wag,42.+2.*f.wag,-35.);
        } else if(id<=17) {
            float4 foot=side<0. ? f.leftFoot:f.rightFoot;
            float high=max(0.,side*f.balance);
            foot.y+=high*11.;
            foot.x+=high*4.;
            foot.z+=high*.42;
            float tuck=smoothstep(0.,15.,f.jump+f.height);
            float3 ankle=float3(side*10.9+foot.w,3.4+foot.y+4.6*tuck,foot.x-3.-11.*tuck);
            if(id<=15) {
                // Wide web, three scalloped toe tips and a narrow heel.
                float fan=smoothstep(-.62,.72,s.z);
                p.x*=4.4+7.1*fan;
                p.z*=11.4;
                float lobes=cos(p.x*.88);
                p.z+=6.3+(lobes*1.24+abs(p.x)*.32)*smoothstep(.0,.8,s.z);
                p.y=p.y*(2.2-1.15*fan)-.54*fan+.36*lobes*fan-.68;
                p.yz=rot(p.yz,foot.z+.4*tuck);
                p.xz=rot(p.xz,-side*.16);
                p+=ankle;
            } else {
                float t=.5+s.y*.5;
                float3 hock=float3(side*10.+f.shift,22.+rise,-5.);
                p=mix(ankle,hock,t)+float3(s.x*2.65,0.,s.z*2.55-2.8*sin(t*3.14));
            }
        } else if(id<=21) {
            // Rounded steel spreader, candy-pink grip and two pearl rivets.
            float t=.5+.5*s.y;
            if(id==18) {
                float r=powr(max(.0,sin(a)),.42);
                p=float3(-37.+30.*t,4.55*r*cos(b),3.65*r*sin(b));
            } else if(id==19) {
                float r=powr(max(.0,sin(a)),.365);
                float w=2.4+3.34*smoothstep(.08,.41,t);
                p=float3(-11.+35.*t,2.1-w+r*w*cos(b)+1.9*t*t,1.22*r*sin(b));
            } else {
                p*=1.03;
                p+=float3(id==20 ? -31.:-14.,0.,3.21);
            }
            p.xy=rot(p.xy,.16+f.lean*.27+.035*sin(f.time*4.));
            p+=float3(0.,31.,34.2);
            p=mix(float3(-22,32,5),p,f.carry);
        }

        if(id==25) {
            if(f.prop>0.) {
                head=true;
                p*=3.29*f.prop;
                p+=float3(f.propX,f.propY,f.peaDepth);
            } else {
                local.xy=rot(local.xy,(f.propX-24.)/9.);
                p*=-9.*f.prop;
                p+=float3(f.propX,9.+f.propY,36.);
            }
        }
        p+=offset;
        if(head) {
            p.xy=rot(p.xy,f.tilt-.84*f.roll);
            p.yz=rot(p.yz,-f.pitch);
            p.xz=rot(p.xz,-f.glance);
            p+=float3(0.,64.+breath-4.*f.crouch-15.*f.reach-.6*f.bob,10.6+5.*f.lean+f.counter+14.*f.reach);
        }
        if(id<14 || (id>17 && (id!=25 || f.prop>0.))) {
            p.y-=30.;
            p.yz=rot(p.yz,(head ? .04:.12)*f.lean);
            p.xy=rot(p.xy,f.roll);
            p.y+=30.+rise;
            p.x+=f.shift-5.7*f.balance;
        }
        if(id!=25 || f.prop>0.) p.y+=f.jump;
        p.xz=rot(p.xz,-f.yaw-f.spin);
        p.yz=rot(p.yz,.124);
        return p;
    }

    // Scatter roots in object space. Short facial down gives way to a longer,
    // loosely clumped coat on the crown, throat, folded wings and rump.
    uint scramble(uint x) {
        x ^= x >> 16; x *= 0x7feb352du; x ^= x >> 15; x *= 0x846ca68bu;
        return x ^ (x >> 16);
    }
    float rand01(uint k) { return float(scramble(k) & 0xffffffu) / 16777216.; }

    Sample down(uint index,constant Duck &f) {
        uint seed=((index>>2)&0x3fffffu)*13;
        uint corner=index&3, tier=(index>>24)&3;
        float pick=rand01(seed);
        uint id=pick<.425 ? 1 : pick<.842 ? 0 : pick<.90 ? 2 : pick<.958 ? 3 : pick<.99 ? 13 : 10+seed%3;
        float v=rand01(seed+1), a=6.283185*v;
        float y=rand01(seed+2)*2.-1.;
        float u=acos(-y)/3.141593, r=sqrt(saturate(1.-y*y));
        float3 n=float3(r*cos(a),y,r*sin(a));
        float3 g=n;
        float chin=0., face=0.;
        if(id==1) {
            face=smoothstep(.24,.87,n.z)*(1.-smoothstep(.15,.86,y));
            chin=smoothstep(.18,.8,-y);
            float socket=length(float2(abs(n.x)-.545,y-.037));
            face=max(face,(1.-smoothstep(.15,.37,socket))*smoothstep(.28,.52,n.z));
            g+=float3(n.x*.43, .63*tanh(y*6.)-.31*chin,-.34);
        } else if(id==0) {
            g+=float3(.12*n.x,-.8,-.61);
        } else if(id==2 || id==3) {
            g=float3(id==2 ? -n.x:n.x,n.y*.48,n.z*.8);
            g+=float3(id==2 ? -.24:.24,-.53,-.76);
        } else if(id==13) {
            g+=float3(0,.3,-1.);
        } else {
            g+=float3(.62,.86,-.68);
        }
        float3 lock=sin(n.zxy*25.+n.yzx*6.)*.18+cos(n.yzx*14.+n.xyz*9.)*.11;
        float3 jitter=float3(rand01(seed+5),rand01(seed+6),rand01(seed+7))-.5;
        g=normalize(g+lock+.55*jitter+float3(.1*f.tuft,-.095*f.stride,.13*f.wag));
        float len=(id==1 ? 5.35 : id==0 ? 5.8 : 4.1)*(.53+.69*rand01(seed+3));
        len*=1.+.18*lock.y+f.fluff*.48;
        if(id==1) {
            len*=mix(1.,.115,face);
            len*=1.-.93*smoothstep(.89,.955,n.z)*(1.-smoothstep(-.13,-.02,y));
            len*=1.-.68*chin;
        }
        if(id==0) len*=1.-.6*f.carry*smoothstep(.43,.86,n.z);
        float3 local;
        float3 p=model(id,u,v,f,local,corner==2 ? len*g : -.33*n);
        float3 unit=normalize(n+g*.53);
        if(id==2) unit.x=-unit.x;
        if(id==1 || (id>=10 && id<=12)) {
            unit.xy=rot(unit.xy,f.tilt-.84*f.roll);
            unit.yz=rot(unit.yz,-f.pitch);
            unit.xz=rot(unit.xz,-f.glance);
        }
        unit.xy=rot(unit.xy,f.roll);
        unit.xz=rot(unit.xz,-f.yaw-f.spin);
        unit.yz=rot(unit.yz,.124);
        float width=(.59-.099*float(tier))*(.76+.42*rand01(seed+8));
        float2 across=float2(-unit.y,unit.x)+jitter.xy*.33;
        if(corner!=2) p.xy+=across*rsqrt(.015+dot(across,across))*width*(corner==0 ? -1.:1.);
        float shade=.5*rand01(seed+9)+.46*lock.z+.15*lock.x;
        return {float4(p.x/77.,(p.y-54.)/68.,.5-p.z/200.,1.),unit,local,
                float2(shade,corner==2 ? 1.:0.),id+32,f.blink};
    }

    vertex Sample waddle(uint index [[vertex_id]],constant Duck &f [[buffer(0)]]) {
        if((index&0x40000000u)!=0) return down(index,f);
        uint id=index>>20;
        float u=float(index&1023)/960., v=float((index>>10)&1023)/960.;
        if(id==24) {
            float2 d=float2(u,v)*2.-1.;
            return {float4(d.x*.68,(d.y*13.-54.)/68.,.98,1.),float3(0),float3(0),d,id,f.jump+8.*f.height};
        }
        float3 local, unused;
        float3 p=model(id,u,v,f,local);
        // Derivatives of the curved surface give smooth highlights even on the smallest mesh.
        float t=clamp(u,.003,.997);
        float3 du=model(id,t+.002,v,f,unused)-model(id,t-.002,v,f,unused);
        float3 dv=model(id,t,v+.002,f,unused)-model(id,t,v-.002,f,unused);
        float3 n=cross(du,dv);
        n*=rsqrt(max(dot(n,n),1.e-12));
        return {float4(p.x/77.,(p.y-54.)/68.,.5-p.z/200.,1.),n,local,float2(u,v),id,id==25 ? f.prop : f.blink};
    }

    fragment float4 plumage(Sample in [[stage_in]]) {
        bool fiber=in.part>=32;
        uint id=in.part%32;
        if(id==24) {
            float shade=.34*max(0.,exp(-4.6*dot(in.uv,in.uv))-.012)/(1.+.07*in.lid);
            return float4(float3(.23,.105,.04)*shade,shade);
        }
        float3 n=normalize(in.normal);
        if(n.z<0. && !fiber) n=-n;
        float3 light=normalize(float3(-.47,.85,.68));
        float key=saturate(dot(n,light));
        float rim=powr(saturate(1.-n.z),2.);
        float spec=saturate(dot(n,normalize(float3(-.26,.42,.94))));
        float3 p=in.local;
        float3 c;
        if(id<=3 || (id>=10 && id<=13)) {
            float2 q=float2(in.uv.y*126.,in.uv.x*42.);
            q.x+=noise(q*.28)*2.1;
            float down=.10*(noise(q*float2(2.6,.68))-.5)+.072*(noise(q*float2(1.,.34))-.5);
            if(fiber) down=(in.uv.x-.25)*.55+.2*in.uv.y-.085;
            float glow=.29+.62*key+.17*rim+down;
            c=mix(float3(.86,.47,.04),float3(1.09,1.01,.54),glow);
            c+=float3(.04,.085,.145)*rim;
            if(id==1 && p.z>0.) {
                float2 cheek=(float2(abs(p.x),p.y)-float2(18.8,-5.7))/float2(7.,3.94);
                c=mix(c,float3(1.,.51,.33),.39*exp(-dot(cheek,cheek)));
                float socket=length(float2(abs(p.x)-15.45,p.y-.92));
                c*=1.-.36*exp(-.04*socket*socket);
                c*=1.-.14*exp(-.019*p.x*p.x-.073*(p.y+5.)*(p.y+5.));
            }
            if(id==0) {
                c=mix(c,float3(1.,.967,.70),.65*smoothstep(-3.,26.,p.z)*(1.-smoothstep(30.,52.,p.y)));
                c*=1.-.22*smoothstep(28.,49.,p.y)*smoothstep(-5.,21.,p.z);
            }
            if(id==2 || id==3) c*=.92+.08*smoothstep(-.96,.35,p.y);
            c+=.08*powr(spec,7.);
        } else if(id<=5) {
            float2 d=(n.xy-float2(-.29,.38))*float2(1.,.99);
            float sparkle=(1.-smoothstep(.168,.255,length(d)))+.7*exp(-230.*dot(n.xy-float2(.33,-.24),n.xy-float2(.33,-.24)));
            c=float3(.058,.034,.021)+float3(.16,.106,.06)*smoothstep(.49,.81,length(n.xy));
            c+=float3(.11,.097,.09)*max(0.,-n.y)+.042*key;
            c+=(sparkle+.22*powr(spec,9.))*(1.-in.lid);
        } else if(id==6 || id==7) {
            bool top=id==6;
            float z=p.z;
            float outside=top ? p.y:-p.y;
            float border=smoothstep(-.42,-.09,outside);
            float tip=smoothstep(38.7,42.,z);
            float3 honey=mix(float3(.91,.335,.075),float3(1.,.735,.26),.12+.87*key);
            honey*=.82+.18*smoothstep(23.,29.,z);
            honey+=.14*powr(spec,23.)+.055*rim;
            if(top) {
                float nail=tip*(1.-smoothstep(2.1,3.8,abs(p.x)));
                honey=mix(honey,float3(1.,.72,.37),.43*nail);
                float2 q=float2((abs(p.x)-3.94)-.17*(z-30.35),z-30.35)/float2(.78,1.19);
                float pit=length(q);
                honey+=.10*exp(-21.*(pit-1.)*(pit-1.));
                honey=mix(honey,float3(.34,.115,.044)+.14*saturate(q.y),1.-smoothstep(.54,1.06,pit));
            } else {
                honey*=.87;
            }
            float3 lining=mix(float3(.24,.047,.045),float3(.73,.27,.16),smoothstep(26.,41.,z));
            c=mix(lining,honey,border);
            if(!top) c+=float3(.11,.068,.02)*exp(-42.*outside*outside);
        } else if(id==8 || id==9 || id==22) {
            c=mix(float3(.225,.042,.054),float3(.56,.16,.093),powr(p.x,5.)*.75);
            c*=.78+.22*sin(p.y*3.14);
        } else if(id==23) {
            float pink=smoothstep(.35,1.,p.z);
            c=mix(float3(.42,.075,.09),float3(1.,.47,.45),pink)*(.72+.28*key);
            c+=.16*powr(spec,13.);
        } else if(id==25) {
            if(abs(in.lid)<.02) discard_fragment();
            float stripe=1.-smoothstep(.20,.27,abs(p.y));
            c=in.lid>0. ? float3(.52,.86,.19) : mix(float3(1.,.27,.48),float3(1.,.92,.71),stripe);
            c*=.6+.4*key;
            c+=.3*powr(spec,16.);
        } else if(id==23) {
            c=float3(.98,.41,.4);
        } else if(id==18) {
            c=mix(float3(.85,.16,.36),float3(1.,.59,.76),key)+.29*powr(spec,35.)+.09*rim;
        } else if(id>=19 && id<=21) {
            c=mix(float3(.36,.47,.61),float3(.92,.97,1.),smoothstep(-.26,.2,n.y));
            c+=.32*powr(spec,16.)+.13*rim+.08*sin(in.uv.x*15.);
        } else {
            c=mix(float3(.88,.31,.036),float3(1.,.72,.225),.2+.8*key);
            c+=.21*powr(spec,20.);
            if(id==7) c*=.84;
        }
        float opacity=fiber ? 1.-.41*in.uv.y : 1.;
        return float4(saturate(c)*opacity,opacity);
    }
    """
}
