import Metal
import QuartzCore

struct DuckPose: GridPose {
    var time: Float = 0, yaw: Float = 0, glance: Float = 0, pitch: Float = 0
    var tilt: Float = 0, blink: Float = 0, bill: Float = 0, step: Float = 0
    var stride: Float = 0, flap: Float = 0, crouch: Float = 0, jump: Float = 0
    var carry: Float = 0, wag: Float = 0, lean: Float = 0, tuft: Float = 0
    var height: Float = 0

    static let size = CGSize(width: 154, height: 136)
    static let vertex = "waddle"
    static let fragment = "plumage"
    static let parts = 25

    static func resolution(_ part: Int, _ tier: Int) -> (Int, Int) {
        let n = [16, 20, 24, 32][tier]
        switch part {
        case 0, 1: return (n, n * 2)
        case 2...7, 14...17: return (n / 2, n)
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

    float3 model(uint id,float u,float v,constant Duck &f,thread float3 &local) {
        float a=3.141593*u,b=6.283185*v;
        float3 s=float3(sin(a)*cos(b),-cos(a),sin(a)*sin(b));
        float side=(id%2==0) ? -1. : 1.;
        float breath=.63*sin(3.68*f.time);
        float sway=sin(f.step)*f.stride;
        float rise=abs(sway)*2.15-6.*f.crouch;
        float3 p=s;
        local=s;
        bool head=(id==1 || (id>=4 && id<=12));
        if(id==0) {
            p*=float3(32.5-2.5*s.y,29.+breath,29.-2.*s.y);
            p.y+=33.;
            p.z-=1.9;
            local=p;
        } else if(id==1) {
            float cheeks=1.+.1*exp(-8.*(s.y+.32)*(s.y+.32));
            p*=float3(27.8*cheeks,26.3,26.);
            p.z+=1.3*(1.-s.y);
            local=p;
        } else if(id<=3) {
            // Swing from the shoulder. The left tip wraps around the grip.
            float t=.5-.5*s.y, hold=id==2 ? f.carry : 0.;
            float angle=.2+f.flap*1.29+.13*side*sway;
            float2 arm=rot(float2(2.+s.x*(6.7-2.8*t),-30.*t),angle);
            p=float3(side*(23.+arm.x),47.+arm.y,5.+s.z*(11.2-4.7*t)-10.*t);
            float3 grab=float3(-23.-6.*sin(t*3.14)+5.*t+s.x*5.9,46.-25.*t,7.+26.*sin(t*1.72)+s.z*7.);
            p=mix(p,grab,hold);
        } else if(id<=5) {
            p*=float3(3.57,mix(4.06,.53,f.blink),mix(3.36,1.46,f.blink));
            p.y+=.85*f.blink*(1.-s.x*s.x);
            p.xz=rot(p.xz,-side*.47);
            p+=float3(side*13.5,.5,24.3);
        } else if(id<=7) {
            // The lower bill hinges at the face, leaving room for a pink tongue.
            p*=float3((id==6 ? 10.3:9.3)*(1.+.12*s.z),id==6 ? 3.55:2.5,7.9);
            p.y+=id==6 ? 1.2:-.9;
            p.y+=.62*s.x*s.x-.62*s.z;
            if(id==7) p.y-=(1.+s.z)*3.86*f.bill;
            p+=float3(0,-4.7,30.);
        } else if(id<=9) {
            p*=float3(.84,.42,1.28);
            p+=float3(side*3.65,-.58,31.6);
        } else if(id<=12) {
            float i=float(id)-11., t=.5+.5*s.y;
            p*=float3(1.98-.93*t,5.,2.);
            p.y=22.+(10.-2.6*abs(i))*t;
            p.x+=i*(1.1+5.2*t*t)+t*t*(f.tuft+1.6);
            p.z-=1.+5.*t*t;
        } else if(id==13) {
            p*=float3(15.,10.,13.);
            p.yz=rot(p.yz,.68);
            p+=float3(9.*f.wag,38.+3.*f.wag,-26.);
        } else if(id<=17) {
            float stroke=side*cos(f.step)*f.stride;
            float lift=max(0.,-side*sway);
            if(id<=15) {
                p*=float3(10.7+3.5*s.z,3.95,12.7);
                p.z+=1.8*cos(s.x*8.)*smoothstep(.38,.9,s.z);
                p.yz=rot(p.yz,.42*stroke*lift);
                p.y+=4.2+7.*lift;
                p.z+=6.+stroke*11.;
            } else {
                p*=float3(3.5,8.,3.3);
                p.y+=10.+3.*lift;
                p.z+=stroke*8.;
            }
            p.xz=rot(p.xz,-side*.15);
            p.x+=side*12.6;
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
            p+=float3(0.,31.,31.7);
            p=mix(float3(-22,32,5),p,f.carry);
        } else if(id<=23) {
            p*=id==22 ? float3(8.7,1.54+2.9*f.bill,6.7) : float3(5.5,1.,4.4);
            p+=float3(0.,-5.-f.bill*(id==22 ? 3.:4.6),id==22 ? 29.7:32.2);
            p.z-=10.*(1.-f.bill);
            head=true;
        }

        if(head) {
            p.xy=rot(p.xy,f.tilt-.034*sway);
            p.yz=rot(p.yz,-f.pitch);
            p.xz=rot(p.xz,-f.glance);
            p+=float3(0.,58.5+breath-3.*f.crouch,3.4+3.*f.lean);
        }
        if(id<14 || id>17) {
            p.y-=30.;
            p.yz=rot(p.yz,.15*f.lean);
            p.xy=rot(p.xy,.076*sway);
            p.y+=30.+rise;
            p.x+=2.5*sway;
        }
        p.y+=f.jump;
        p.xz=rot(p.xz,-f.yaw);
        p.yz=rot(p.yz,.124);
        return p;
    }

    vertex Sample waddle(uint index [[vertex_id]],constant Duck &f [[buffer(0)]]) {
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
        return {float4(p.x/77.,(p.y-54.)/68.,.5-p.z/200.,1.),n,local,float2(u,v),id,f.blink};
    }

    fragment float4 plumage(Sample in [[stage_in]]) {
        uint id=in.part;
        if(id==24) {
            float shade=.34*max(0.,exp(-4.6*dot(in.uv,in.uv))-.012)/(1.+.07*in.lid);
            return float4(float3(.23,.105,.04)*shade,shade);
        }
        float3 n=normalize(in.normal);
        if(n.z<0.) n=-n;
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
            float glow=.37+.53*key+.18*rim+down;
            c=mix(float3(1.,.55,.026),float3(1.,.975,.50),glow);
            c+=float3(.02,.1,.20)*rim;
            if(id==1 && p.z>0.) {
                float2 cheek=(float2(abs(p.x),p.y)-float2(18.,-5.7))/float2(7.,3.94);
                c=mix(c,float3(1.,.51,.33),.63*exp(-dot(cheek,cheek)));
                float socket=length(float2(abs(p.x)-13.5,p.y-.5));
                c*=1.-.22*exp(-.054*socket*socket);
                c*=1.-.14*exp(-.019*p.x*p.x-.073*(p.y+5.)*(p.y+5.));
            }
            if(id==0) {
                c=mix(c,float3(1.,.967,.70),.74*smoothstep(7.,26.,p.z)*(1.-smoothstep(22.,40.,p.y)));
                c*=1.-.14*smoothstep(30.,45.,p.y);
            }
            if(id==2 || id==3) c*=.92+.08*smoothstep(-.96,.35,p.y);
            c+=.08*powr(spec,7.);
        } else if(id<=5) {
            float2 d=(n.xy-float2(-.29,.38))*float2(1.,.99);
            float sparkle=(1.-smoothstep(.168,.255,length(d)))+.7*exp(-230.*dot(n.xy-float2(.33,-.24),n.xy-float2(.33,-.24)));
            c=float3(.108,.058,.037)+float3(.15,.13,.11)*max(0.,-n.y)+.08*key;
            c+=(sparkle+.22*powr(spec,9.))*(1.-in.lid);
        } else if(id==8 || id==9 || id==22) {
            c=float3(.38,.117,.031)+.1*key;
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
        return float4(saturate(c),1.);
    }
    """
}
