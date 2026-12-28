import Metal
import QuartzCore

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
    var propY: Float = 0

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
        case 2...7, 16...17: return (n / 2, n)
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
        float spin,balance,prop,propX,propY;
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
        bool head=(id==1 || (id>=4 && id<=12));
        if(id==0) {
            p*=float3(27.8-1.6*s.y,24.8+breath,35.4-2.2*s.y);
            p.y+=37.-2.9*s.z;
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
        } else if(id<=7) {
            // The lower bill hinges at the face, leaving room for a pink tongue.
            p*=float3((id==6 ? 10.55:9.88)*(1.+.205*s.z),id==6 ? 3.42:2.5,11.85);
            p.y+=id==6 ? 1.2:-.9;
            p.y+=.49*s.x*s.x-1.45*s.z+1.24*s.z*s.z;
            if(id==7) p.y-=(1.+s.z)*3.14*f.bill;
            p+=float3(0,-5.17,31.6);
        } else if(id<=9) {
            p*=float3(.84,.42,1.28);
            p+=float3(side*3.8,-.80,32.45);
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
        } else if(id<=23) {
            p*=id==22 ? float3(8.7,1.38+2.35*f.bill,9.8) : float3(5.9,1.,6.8);
            p+=float3(0.,-5.5-f.bill*(id==22 ? 2.5:3.9),id==22 ? 31.1:34.2);
            p.z-=10.*(1.-f.bill);
            head=true;
        }

        if(id==25) {
            if(f.prop>0.) {
                head=true;
                p*=3.7*f.prop;
                p+=float3(f.propX,.9+f.propY,39.);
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
        } else if(id==8 || id==9 || id==22) {
            c=float3(.38,.117,.031)+.1*key;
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
