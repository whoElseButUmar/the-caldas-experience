import AppKit
import Metal
import QuartzCore

private let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Vertex { float4 pos, normal, tint, strand; };
    struct Output {
        float4 pos [[position]];
        float3 color, normal, local;
        float material;
        float4 detail;
    };
    struct Settings { float4 gaze, camera, state, movement, expression, spine, coat, placement, neighbor, ruff, paw; };
    float4 project(float3 p, constant Settings &u) {
        float a = u.camera.z;
        float y = p.y*cos(a)-p.z*sin(a);
        return float4(p.x/u.camera.x, (y-u.camera.w)/u.camera.y, 0.5-0.088*(p.z*cos(a)+p.y*sin(a)),1);
    }
    float sq(float a) { return a*a; }
    float bell(float a) { return exp(-a*a); }

    inline Output deform(uint id, constant Settings &u, constant float4x4 *bones,
                         device const Vertex *model, bool fur) {
        Vertex v = model[fur ? id/7 : id];
        int b = int(v.pos.w);
        float4x4 m = bones[b];
        float3x3 r = float3x3(m[0].xyz,m[1].xyz,m[2].xyz);
        float3 p = (m * float4(v.pos.xyz,1)).xyz;
        float3 t = v.normal.xyz;
        float3 n = normalize(r*(t/max(float3(0.0001),float3(dot(r[0],r[0]),dot(r[1],r[1]),dot(r[2],r[2])))));
        float3 rgb = v.tint.xyz;
        // Pigment follows the undeformed roots, including the flyaways.
        if(u.coat.z>0.5) {
            float3 root=v.pos.xyz;
            if (b==3 && v.normal.w<1.5 && (fur || root.z<0.73)) {
                float y=root.y, x=abs(root.x+0.012*sin(12*y));
                // Round the forehead and bring the cheeks forward. Keep the
                // center of the muzzle fixed for nose touches and grooming.
                float side=smoothstep(0.31,0.58,abs(root.x));
                float cheek=side*bell((y+0.14)*4.5);
                float jaw=side*smoothstep(0.14,0.436,-y);
                float forehead=smoothstep(0.10,0.39,y);
                p+=r*float3(-root.x*(0.061*cheek+0.285*jaw),0.034*forehead+0.020*jaw,
                            (0.052*cheek+0.032*forehead)*smoothstep(0.0,0.28,root.z));
                if(fur) {
                    v.strand.x*=1.0-0.25*cheek-0.36*jaw;
                    v.strand.y-=0.28*cheek*abs(v.strand.x);
                }
                float blaze=0.052+0.032*smoothstep(0.04,0.47,y)+0.156*smoothstep(0.02,0.3,-y);
                float edge=x-blaze;
                float patch=smoothstep(-0.025,0.05,edge)*smoothstep(-0.28,0.098,y+0.064*sin(x*5));
                patch*=smoothstep(-0.33,0.24,root.z)*(1-smoothstep(0.34,0.64,x));
                float brow=bell((x-0.237)*5.5)*bell((y-0.055)*6);
                float3 peach=mix(float3(1.002,0.855,0.775),float3(0.929,0.716,0.627),brow);
                float3 dye=mix(float3(1.014,0.985,0.959),peach,patch);
                float variation=fur ? 0.074*v.strand.w : 0.0;
                float preserve=1.0-smoothstep(-0.326,-0.234,y);
                rgb=mix(dye*(1.0+variation),rgb,preserve*smoothstep(0.46,0.61,root.z));
            } else if (b==3 && v.normal.w==4) {
                p-=r[0]*(0.19*root.x);
                rgb=float3(0.33,0.157,0.183)+rgb*float3(1.88,1.91,1.99);
            } else if (b==9 || b==10) {
                rgb=mix(float3(0.54,0.32,0.32),float3(1.04,0.81,0.721),saturate((rgb.r-0.33)*1.72));
            } else if (b>=\(tailIndex)) {
                rgb=rgb*float3(0.491,0.642,0.67)+float3(0.641,0.401,0.322);
                v.strand.xyz*=1.115;
            } else if (b<=2 || (b>=11 && b<=22)) {
                rgb*=float3(1.052,1.013,0.997);
            }
        }
        if (b==11 || b==12 || b==17 || b==18) {
            // Continuous cubic curves through the joints, including the forepaw
            // and hock. Skin, normals and coat share the same moving frame.
            bool hind=b>=17;
            float s=v.pos.y;
            float j=hind ? 0.411:0.456, k=hind ? 0.762:0.895;
            float3 a=m[0].xyz, e=m[1].xyz, w=m[2].xyz, f=m[3].xyz;
            float3 de=(w-a)*0.43, dw=(f-e)*(hind ? 0.39:0.21);
            float3 c0,c1,v0,v1;
            float q;
            if(s<j) {
                c0=a; c1=e; v0=e-a; v1=de; q=s/j;
            } else if(s<k) {
                c0=e; c1=w; v0=de; v1=dw; q=(s-j)/(k-j);
            } else {
                c0=w; c1=f; v0=dw*(hind ? 0.8:0.54); v1=f-w; q=(s-k)/(1-k);
            }
            float3 center=mix(c0,c1,q*q*(3-2*q))+q*(1-q)*((1-q)*v0-q*v1);
            float3 axis=normalize(6*q*(1-q)*(c1-c0)+(1-4*q+3*q*q)*v0+(3*q*q-2*q)*v1+float3(0,-0.00001,0));
            float3 z=normalize(cross(axis,float3(1,0.0001,0)));
            float3 x=cross(z,axis);
            float4x4 root=bones[b+2];
            float3x3 basis=float3x3(root[0].xyz,root[1].xyz,root[2].xyz);
            r=basis*float3x3(x,axis,z);
            p=(root*float4(center,1)).xyz+r*float3(v.pos.x,0,v.pos.z);
            n=normalize(r*t);
        }
        if (b==1 || b==2) {
            // Flex the entire back between pelvis and shoulders, including roots.
            // The raised shoulder blade travels under the coat on the loaded side.
            float along=v.pos.y;
            float3 slope=float3(0);
            if (b==1) {
                float arch = u.spine.x;
                float bow = 1.0-along*along;
                p.y+=arch*bow;
                slope=2.0*along*arch*r[1]/max(dot(r[1],r[1]),0.001);
            } else {
                float ridge=dot(u.spine.yz,float2(saturate(-v.pos.x*3),saturate(v.pos.x*3)));
                float lift=ridge*smoothstep(-0.24,0.38,along);
                p.y+=lift;
                p+=r[0]*(v.pos.x*lift);
            }
            n=normalize(n+slope*n.y);
        }
        float3 view = float3(0,sin(u.camera.z),cos(u.camera.z));
        // Every vertex of a strand shares its root normal. Reject the whole
        // ribbon before computing the curve, lighting and face deformation.
        if (fur && dot(n,view)<-0.72) {
            Output hidden = {};
            hidden.pos=float4(2,2,2,1);
            return hidden;
        }
        float4 detail = float4(0);
        if (!fur && v.normal.w==2) {
            // Move the lid margins over the eye. The iris stays round as it disappears.
            float x=v.pos.x, y=v.pos.y, d=v.pos.z, rad=v.strand.x;
            float close=smoothstep(0.0,1.0,max(u.gaze.w,d<0 ? u.expression.x:0.0));
            float h=y*(1.0-0.175*x*x)*(y<0.0 ? 0.075:0.081);
            float corner=x*d;
            h*=(1-0.091*max(0.0,-corner))*(1.0-0.941*close);
            h-=0.013*close*max(0.0,1.0-x*x)+0.009*sq(min(0.0,corner));
            bool amelia=u.coat.z>0.5;
            float radius=amelia ? 0.119 : 0.109;
            if(amelia) h*=1.0+0.31*(1.0-close);
            float px=x*radius;
            float py=h + px*d*(amelia ? 0.056 : 0.112);
            float depth=0.514-0.395*px*d-3.41*(px*px+h*h)-0.162*min(h,0.0);
            if(amelia) depth+=0.012+0.87*(px*px+h*h);
            float3 local=float3(d*0.236+px,0.029+py,depth);
            p=(m*float4(local,1)).xyz;
            n=normalize(r*normalize(float3(px*7.5+d*0.21,h*7.4,1.0)));
            t=float3(px/radius,h/radius,rad);
            detail=float4(normalize(transpose(r)*view),d);
        }
        if (b==3 && v.normal.w<1.5 && u.expression.z>0.0 && v.pos.y < -0.304) {
            float3 face=v.pos.xyz;
            float corner=smoothstep(0.108,0.249,abs(face.x));
            float lip=smoothstep(0.304,0.332+0.106*corner,-face.y);
            float jaw=lip*smoothstep(0.08,0.36,face.z);
            float angle=u.expression.z*jaw;
            float2 offset=face.yz-float2(-0.191,0.233);
            float2 swung=cos(angle)*offset+sin(angle)*float2(-offset.y,offset.x);
            p+=r*float3(0,swung-offset);
            // Only the lip opens. The hinge also bends the fur under the chin.
            float gap=sin(3.14159*lip)*smoothstep(0.36,0.51,face.z)
                *smoothstep(0.0,0.22,u.expression.z)*(1.0-corner);
            p-=r*float3(0,0,0.107*gap);
            rgb=mix(rgb,float3(0.163,0.044,0.052),gap);
        }
        if (!fur && b==6 && m[3].w!=0) {
            // Follow the curve with a moving cross section so the tip can
            // roll up over the nose or flatten against a paw.
            float s=v.pos.z;
            float3 a=mix(m[0].xyz,m[1].xyz,s);
            float3 mid=mix(m[1].xyz,m[2].xyz,s);
            float3 end=mix(m[2].xyz,m[3].xyz,s);
            float3 q=mix(a,mid,s), h=mix(mid,end,s);
            float3 tangent=normalize(h-q);
            float3 up=normalize(cross(tangent,float3(1,0,0)));
            float3 side=cross(up,tangent);
            float press=smoothstep(0.35,1.0,s)*u.movement.x*u.movement.w;
            float width=1.0+0.25*u.expression.w+0.16*press;
            float depth=(1.0-0.45*press)*smoothstep(0.0,0.115,u.expression.z);
            float3 local=mix(q,h,s)+side*v.pos.x*width+up*v.pos.y*depth;
            float4x4 head=bones[3];
            p=(head*float4(local,1)).xyz;
            n=normalize((head*float4(t.x*side+t.y*up+t.z*tangent,0)).xyz);
        }
        if(fur) {
            float3 flow = r*v.strand.xyz;
            int k=id%7;
            float f=float(k/2)*0.3333333;
            if (u.coat.y>0.5 && (k==2 || k==3)) f=0.5;
            float l=length(flow);
            float seed=v.strand.w;
            float3 axis=normalize(cross(flow,view)+float3(0.00001));
            float3 gust=float3(u.state.x*0.132,-0.083*u.movement.y,0.041*abs(u.state.x));
            float3 curve=l*(0.344*n+float3(0,0.17,0)+seed*0.072*axis);
            float3 bend=gust*l*smoothstep(0.02,0.29,l);
            if (b<=2) {
                float lag=u.spine.w*(1.0+0.32*sin(6.0*v.pos.y+v.pos.x*3.0));
                bend.y+=lag*l*smoothstep(0.05,0.24,l);
            }
            float3 tangent=normalize(flow+curve*(1.0-2.0*f)+bend*2.0*f);
            float3 wing=normalize(cross(tangent,view)+0.00001);
            float width=v.tint.w*u.coat.x*(1.0-f*0.88);
            if (k==6) width=0.0;
            if (k<2) width*=0.76;
            p+=f*flow+f*(1.0-f)*curve+f*f*bend+wing*width*(k%2==0?-1.0:1.0);
            if(b==2 || b==1) {
                float phase=sin(v.pos.x*21+v.pos.z*17+v.pos.y*6);
                p+=l*(0.047*phase*sin(5.82*f))*axis;
            }
            float root=smoothstep(0.027,0.215,l);
            rgb*=0.924+0.104*f-0.096*(1-f)*root+0.019*seed;
            n=normalize(n+axis*seed*0.1);
            detail=float4(tangent,f);
        }
        // Light the lower face and the separate jaw as one patch of cream fur.
        // Use the hair roots so the lighting stays put as the jaw swings.
        float chin = b==4 ? 1.0 : 0.0;
        if (b==3 && v.normal.w<1.5 && v.pos.y < -0.316) {
            chin=smoothstep(0.316,0.436,-v.pos.y)*smoothstep(-0.08,0.2,v.pos.z)
                *(1.0-smoothstep(0.16,0.48,abs(v.pos.x)));
        }
        if (chin>0.0) {
            n=mix(n,view,0.62*chin);
            // Carry the white blaze onto the moving chin as the jaw opens.
            if(u.coat.z>0.5) rgb*=1.0+float3(0.037,0.058,0.066)*chin;
        }
        if (b<=3 || (b>=9 && b<23) || b==30 || b==31 || b>=\(tailIndex)) {
            float3 dh=p-bones[3][3].xyz;
            float3 dc=p-bones[2][3].xyz;
            float3 db=p-bones[1][3].xyz;
            float ao=1.0;
            if(b<3 || b>=11) ao-=(b<3 ? 0.168:0.26)*saturate((1.04-length(dh))*2.5);
            if(b!=2) ao-=(b==1 ? 0.078:0.171)*saturate((0.84-length(dc))*3.1);
            if(b!=1 && b!=0) ao-=0.116*saturate((0.89-length(db))*2.9);
            if(b==2) ao+=0.074;
            if(b==3) {
                ao=mix(ao,1.0,chin)+0.023;
                float3 face=v.pos.xyz;
                if(v.normal.w<1.5) {
                    float muzzle=bell((face.y+0.295)*10)*bell(face.x*4.3)*smoothstep(0.26,0.61,face.z);
                    ao+=0.178*muzzle;

                    float2 lid=u.coat.z>0.5 ? float2(0.119,0.101) : float2(0.11,0.075);
                    float2 eye=(float2(abs(face.x),face.y)-float2(0.236,0.029))/lid;
                    float lidShadow=bell((length(eye)-1.01)*2.8)*smoothstep(0.36,0.465,face.z);
                    ao-=0.148*lidShadow*(1.0-u.gaze.w);
                }
            }
            if(b<3 || (b>=11 && b<23)) {
                float3 toKey=normalize(float3(-0.74,0.86,0.71));
                float occluder=max(0.0,dot(-dh,toKey));
                float penumbra=length(dh+occluder*toKey);
                ao-=0.168*smoothstep(0.0,0.8,occluder)*(1-smoothstep(0.23,1.03,penumbra));
            }
            if(b==2) {
                float throat=smoothstep(0.12,0.4,v.pos.z)*smoothstep(-0.08,0.32,v.pos.y);
                ao=mix(ao,1.0,throat);
            }
            if(b!=3 && (b<9 || b>10)) p.y=max(p.y,0.01+min(p.y,0.0)*0.046);
            rgb *= ao*(0.67+0.33*smoothstep(-0.04,0.26,p.y));
        }
        Output o;
        float3 world=p*u.placement.w+u.placement.xyz;
        if(u.neighbor.w>0.0) {
            float cover=saturate((0.8-length(world-u.neighbor.xyz))*3.1);
            float shoulder=saturate((0.72-length(world-u.ruff.xyz))*3.1);
            float contact=0.22*max(cover,shoulder);
            if(u.paw.w>0.0) {
                float3 under=world-u.paw.xyz;
                float shade=1.0-smoothstep(0.135,0.42,length(under));
                contact+=0.25*shade*u.paw.w;
            }
            rgb*=1.0-contact;
        }
        o.pos=project(world,u);
        if(m[3].w==0) o.pos=float4(2,2,2,1);
        if (v.normal.w==0 && b==3) { detail=float4(v.pos.xyz,2); }
        o.normal=n; o.local=t; o.material=v.normal.w; o.detail=detail; o.color=rgb;
        return o;
    }

    vertex Output model(uint id [[vertex_id]],constant Settings &u [[buffer(0)]],
                        constant float4x4 *bones [[buffer(1)]],device const Vertex *vertices [[buffer(2)]]) {
        return deform(id,u,bones,vertices,false);
    }

    struct Fiber {
        float4 pos [[position]];
        half3 color, normal;
        half4 detail;
    };
    vertex Fiber hair(uint id [[vertex_id]],constant Settings &u [[buffer(0)]],
                      constant float4x4 *bones [[buffer(1)]],device const Vertex *vertices [[buffer(2)]]) {
        Output o=deform(id,u,bones,vertices,true);
        return Fiber{o.pos,half3(o.color),half3(o.normal),half4(o.detail)};
    }

    float3 eye(Output o, float3 v, constant Settings &u) {
        float3 n=normalize(o.normal);
        float2 xy=o.local.xy;
        float rad=o.local.z;
        float side=o.detail.w;
        float3 localView=o.detail.xyz;
        float2 shift=0.137*localView.xy-float2(side*0.037,0.0);
        float2 q=xy-u.gaze.xy*0.98-shift;
        q.x*=1.0+0.3*abs(localView.x);
        float r=length(q), a=atan2(q.y,q.x);
        float streak=0.56*sin(92*a+sin(a*14)+2*r)+0.45*sin(149*a+sin(37*a)+1.2*r);
        float cold=0.5+0.5*sin(a*14+sin(a*37)+r*8.0);
        float3 iris=mix(float3(0.055,0.083,0.126),float3(0.368,0.478,0.594),saturate(0.458-q.y*0.85));
        bool amelia=u.coat.z>0.5;
        if(amelia) iris=mix(float3(0.128,0.197,0.36),float3(0.455,0.598,0.806),saturate(0.52-q.y*0.81));
        iris*=0.918+0.064*streak+0.153*cold+0.069*sin(a*4+sin(16*r));
        iris=mix(iris,float3(0.122,0.172,0.196),0.45*bell((r-0.53)*9));
        float3 border=amelia ? float3(0.145,0.115,0.137) : float3(0.099,0.088,0.091);
        iris=mix(iris,border,smoothstep(amelia ? 0.749 : 0.693,0.928,r));
        float dilation=clamp(u.gaze.z,0.23,0.58);
        float pupil=length(q/float2(0.156+1.13*dilation,0.398+0.56*dilation));
        if(amelia) pupil*=1.04;
        float3 color=mix(float3(0.024,0.021,0.028),iris,smoothstep(0.93,1.044,pupil));
        // A broad reflected skylight and a narrower, offset reflection off the cornea.
        float3 refl=reflect(-v,n);
        float fres=pow(1.0-saturate(dot(n,v)),3.0);
        float2 glint=xy-0.29*localView.xy+float2(side*0.048,0.0);
        glint.y+=0.079*glint.x;
        float window=exp(-pow(abs((glint.x+0.16)*4.6),4.0)-pow(abs((glint.y-0.288)*7.6),4.0));
        float catchlight=exp(-sq((glint.x+0.391)*17)-sq((glint.y+0.133)*21));
        float spark=exp(-sq((glint.x-0.315)*17)-sq((glint.y+0.28)*15));
        float sky=smoothstep(-0.12,0.92,refl.y);
        float bounce=exp(-sq((glint.x-0.073)*4.46)-sq((glint.y+0.185)*7.1));
        color+=float3(0.161,0.164,0.182)*bounce;
        float wet=bell((rad-0.909)*38.0)*saturate(-xy.y*1.39)*0.077;
        color*=(0.99-0.46*smoothstep(0.045,0.63,xy.y))*(1.0-0.37*smoothstep(0.75,0.98,rad));
        color+=float3(0.042,0.05,0.073)*sky+float3(0.31,0.36,0.43)*fres;
        color+=float3(0.84,0.935,1.0)*(0.182*window+0.841*catchlight+0.193*spark+wet);
        if(amelia) {
            float daylight=exp(-sq((glint.x+0.26)*8.7)-sq((glint.y-0.29)*9.8));
            color+=float3(0.81,0.90,1.0)*(0.77*daylight+0.17*window+0.31*spark+wet);
        }
        float upper=smoothstep(-0.18,0.13,xy.y);
        float3 lower=amelia ? float3(0.446,0.306,0.267) : float3(0.133,0.104,0.091);
        float3 liner=mix(lower,border,upper);
        float3 end=mix(color,liner,smoothstep(amelia ? 0.882 : 0.829,0.99,rad));
        float lid=smoothstep(0.795,0.98,max(u.gaze.w,side<0 ? u.expression.x:0.0));
        end=mix(end,float3(0.162,0.107,0.114),lid);
        end*=1-0.17*upper*smoothstep(0.72,1.0,rad);
        return end*(0.89+0.128*dot(n,normalize(float3(-0.62,0.54,0.74))));
    }

    inline float4 illuminate(Output o,constant Settings &u) {
        float3 n=normalize(o.normal);
        float3 v=float3(0,sin(u.camera.z),cos(u.camera.z));
        float3 sun=normalize(float3(-0.74,0.86,0.71));
        float3 back=normalize(float3(0.8,0.66,-0.48));
        float d=dot(n,sun);
        float nv=saturate(dot(n,v));
        float3 c=o.color;
        if(o.material>1.5 && o.material<2.5) return float4(eye(o,v,u),1);
        if(o.material>5.5) {
            if(dot(n,v)<0) n=-n;
            float sheen=pow(saturate(dot(n,normalize(sun+v))),19.0);
            float edge=pow(1.0-saturate(dot(n,v)),2.1);
            float light=0.74+0.27*dot(sun,n);
            return float4(c*light+float3(1,0.91,0.86)*(0.24*sheen+0.18*edge),1);
        }
        if(o.material>4.5) return float4(1.0,0.02+0.91*pow(nv,10.0),0.11+0.72*pow(nv,9.0),1);
        if(o.material>2.5 && o.material<3.5) return float4(c*0.682,1);
        float3 light=float3(0.686,0.66,0.618)+0.09*n.y;
        light+=float3(0.262,0.252,0.232)*d+float3(0.029,0.039,0.052)*saturate(n.x);
        float edge=pow(1-nv,2.2);
        float rim=pow(saturate(dot(n,back)),2.6);
        float3 lit=c*light+float3(1.0,0.91,0.78)*(0.147*rim+0.067*edge);
        if(o.material>0.5 && o.material<1.5) {
            float3 halfVector=normalize(sun+v);
            float lobe=pow(saturate(1-sq(dot(o.detail.xyz,halfVector)+0.13)),18.0);
            lit+=float3(1,0.918,0.85)*(0.055*lobe+0.043*edge)*o.detail.w;
        }
        if(o.material<0.5 && o.detail.w>1) {
            float2 coord=o.detail.xy;
            float a=atan2(coord.y+0.18,coord.x);
            float b=length(coord+float2(0,0.18));
            float grain=sin(a*291+76*b+sin(a*56))+sin(a*507+65*b+sin(34*b));
            lit *= 1+grain*0.046;
        }
        if(o.material>3.5) {
            float2 pore=o.local.xy;
            float bumps=sin(87*pore.x+sin(22*pore.y))*sin(91*pore.y-1.66*cos(pore.x*23));
            float shine=pow(saturate(dot(n,normalize(sun+v))),23.0);
            lit+=0.065*shine+bumps*(0.021+0.03*shine);
        }
        return float4(lit,1);
    }
    fragment float4 shade(Output o [[stage_in]],constant Settings &u [[buffer(0)]]) {
        return illuminate(o,u);
    }
    fragment float4 silk(Fiber f [[stage_in]],constant Settings &u [[buffer(0)]]) {
        Output o={};
        o.material=1;
        o.normal=float3(f.normal);
        o.color=float3(f.color);
        o.detail=float4(f.detail);
        return illuminate(o,u);
    }
    vertex float4 floorVertex(uint id [[vertex_id]]) {
        return float4(id==1 ? 3:-1,id==2 ? 3:-1,0.95,1);
    }
    // The fine guard hairs are much thinner than a display pixel. Filter the
    // resolved color and alpha together so the silhouette stays transparent.
    fragment half4 coatFilter(float4 p [[position]],texture2d<half> frame [[texture(0)]],
                              constant float& radius [[buffer(0)]]) {
        constexpr sampler linear(coord::pixel, address::clamp_to_edge, filter::linear);
        float2 uv=p.xy;
        half4 sum=frame.sample(linear,uv)*0.22h;
        for(int i=0;i<6;++i) {
            float a=float(i)*1.04719755;
            sum+=frame.sample(linear,uv+radius*float2(cos(a),sin(a)))*0.1h;
            sum+=frame.sample(linear,uv+radius*2.21*float2(cos(a+0.52),sin(a+0.52)))*0.03h;
        }
        return sum;
    }
    fragment float4 shadow(float4 p [[position]],constant Settings &u [[buffer(0)]],
                           constant float4x4 *bones [[buffer(1)]]) {
        float2 q=(p.xy/u.state.zw-0.5)*float2(2*u.camera.x,-2*u.camera.y);
        q.y+=u.camera.w;
        q=(q-u.placement.xy)/u.placement.w;
        float y=q.y+0.048;
        float a=exp(-38*y*y-1.53*q.x*q.x)*0.24;
        if(abs(q.y)<0.68) {
            // Ground each paw at its projected joint. The shadow spreads as the toes lift.
            for(int k=0;k<4;k++) {
                int index=k<2 ? k+15:k+19;
                float3 joint=bones[index][3].xyz;
                float height=max(0.0,joint.y-0.135);
                float2 delta=q-float2(joint.x,-(joint.z+0.052)*sin(u.camera.z));
                float2 size=float2(0.213,0.059)+float2(0.14,0.081)*height;
                float2 uv=delta/size;
                a+=0.442*exp(-dot(uv,uv)-height*4.5);
            }
            for(int i=\(tailIndex+4);i<\(boneCount);i+=3) {
                float3 tail=bones[i][3].xyz;
                float2 uv=(q-float2(tail.x,-tail.z*sin(u.camera.z)))/float2(0.308,0.084);
                a+=0.161*exp(-dot(uv,uv)-4*max(0.0,tail.y-0.21));
            }
        }
        if(u.expression.y>0.0) {
            float2 under=(q-float2(-1.241,-0.417*sin(u.camera.z)))/float2(0.282,0.064);
            a+=0.391*u.expression.y*exp(-dot(under,under));
        }
        a=min(0.635,a)*saturate(u.state.y);
        return float4(float3(0.105,0.071,0.14)*a,a);
    }
    """

struct CompanionDraw {
    let pose: Pose
    let separation: Float
}

struct Camera {
    var halfWidth: Float = 3.8
    var halfHeight: Float = 2.1
    var tilt: Float = 0.185
    var center: Float = 1.49
}

private enum RenderFailure: LocalizedError {
    case missingDevice, outOfMemory
    var errorDescription: String? {
        switch self {
        case .missingDevice: return "The Caldas Experience needs a Mac with Metal support."
        case .outOfMemory: return "Metal couldn't allocate graphics memory. Close some apps and try again."
        }
    }
}

// Keep the same roots from one tier to the next. The model groups
// neighbors by normal, so sampling within each group preserves coverage.
struct CoatDetail {
    let keep: Int
    let width: Float
    let compact: Bool
    let offset: Int
    var triangles: Int { compact ? 3 : 5 }
    func count(_ roots: Int) -> Int {
        roots / 8 * keep + Self.rank.prefix(roots % 8).filter { $0 < keep }.count
    }
    static let rank = [0, 4, 2, 6, 1, 5, 3, 7]
}

final class Renderer {
    let gpu: MTLDevice
    let queue: MTLCommandQueue
    let surface, coat, floor, filter: MTLRenderPipelineState
    let mesh, indices, strands, ribbons: MTLBuffer
    let indexCount, hairCount: Int
    let depth: MTLDepthStencilState
    var colorBuffer, depthBuffer, resolved, output: MTLTexture?
    let samples: Int
    private let batch = 8192
    private let coats: [CoatDetail]

    func coatDetail(panelWidth: CGFloat) -> CoatDetail {
        coats[panelWidth < 240 ? 0 : panelWidth < 380 ? 1 : panelWidth < 540 ? 2 : 3]
    }

    init() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw RenderFailure.missingDevice }
        gpu = device
        guard let queue = device.makeCommandQueue() else { throw RenderFailure.outOfMemory }
        self.queue = queue
        let lib = try device.makeLibrary(source: shader, options: nil)
        let count = device.supportsTextureSampleCount(4) ? 4 : 1
        samples = count
        func pipeline(_ v: String, _ f: String, resolve: Bool = false) throws -> MTLRenderPipelineState {
            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = lib.makeFunction(name: v)
            desc.fragmentFunction = lib.makeFunction(name: f)
            desc.rasterSampleCount = resolve ? 1 : count
            desc.colorAttachments[0].pixelFormat = .bgra8Unorm
            if f == "shadow" {
                let color = desc.colorAttachments[0]!
                color.isBlendingEnabled = true
                color.destinationRGBBlendFactor = .oneMinusSourceAlpha
                color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            if !resolve { desc.depthAttachmentPixelFormat = .depth32Float }
            return try device.makeRenderPipelineState(descriptor: desc)
        }
        surface = try pipeline("model", "shade")
        coat = try pipeline("hair", "silk")
        floor = try pipeline("floorVertex", "shadow")
        filter = try pipeline("floorVertex", "coatFilter", resolve: true)
        let ds = MTLDepthStencilDescriptor()
        ds.isDepthWriteEnabled = true
        ds.depthCompareFunction = .lessEqual
        guard let depth = device.makeDepthStencilState(descriptor: ds) else { throw RenderFailure.outOfMemory }
        self.depth = depth
        let model = Model()
        func upload<T>(_ array: [T]) throws -> MTLBuffer {
            try array.withUnsafeBytes { bytes in
                guard let address = bytes.baseAddress,
                    let buffer = device.makeBuffer(bytes: address, length: bytes.count, options: .storageModeShared)
                else { throw RenderFailure.outOfMemory }
                return buffer
            }
        }
        mesh = try upload(model.vertices)
        indices = try upload(model.elements)
        strands = try upload(model.hairs)
        indexCount = model.elements.count
        hairCount = model.hairs.count
        var order = [UInt16]()
        var levels = [CoatDetail]()
        for (keep, width, compact) in [(4, Float(1.8), true), (6, 1.27, true), (7, 1.12, false), (8, 1, false)] {
            let level = CoatDetail(keep: keep, width: width, compact: compact, offset: order.count * 2)
            let path = compact ? [0, 1, 2, 2, 1, 3, 2, 3, 6] : [0, 1, 2, 2, 1, 3, 2, 3, 4, 4, 3, 5, 4, 5, 6]
            for j in 0..<batch where CoatDetail.rank[j % 8] < keep {
                for k in path { order.append(UInt16(j * 7 + k)) }
            }
            levels.append(level)
        }
        coats = levels
        ribbons = try upload(order)
    }

    @discardableResult func draw(
        _ pose: Pose, to texture: MTLTexture, camera: Camera = Camera(), panelWidth: CGFloat = 608,
        companion: CompanionDraw? = nil, drawable: CAMetalDrawable? = nil
    ) -> MTLCommandBuffer? {
        let w = texture.width
        let h = texture.height
        if depthBuffer?.width != w || depthBuffer?.height != h {
            func buffer(_ format: MTLPixelFormat) -> MTLTexture? {
                let d = MTLTextureDescriptor.texture2DDescriptor(
                    pixelFormat: format, width: w, height: h, mipmapped: false)
                d.storageMode = gpu.supportsFamily(.apple1) ? .memoryless : .private
                d.usage = .renderTarget
                d.sampleCount = samples
                if samples > 1 { d.textureType = .type2DMultisample }
                return gpu.makeTexture(descriptor: d)
            }

            let resolvedColor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
            resolvedColor.storageMode = .private
            resolvedColor.usage = [.renderTarget, .shaderRead]
            guard let newDepth = buffer(.depth32Float),
                let newResolved = gpu.makeTexture(descriptor: resolvedColor)
            else { return nil }
            let newColor = samples > 1 ? buffer(.bgra8Unorm) : nil
            guard samples == 1 || newColor != nil else { return nil }
            depthBuffer = newDepth
            resolved = newResolved
            colorBuffer = newColor
        }
        let pass = MTLRenderPassDescriptor()
        let color = pass.colorAttachments[0]!
        color.texture = samples > 1 ? colorBuffer : resolved
        color.loadAction = .clear
        color.clearColor = MTLClearColorMake(0, 0, 0, 0)
        color.storeAction = samples > 1 ? .multisampleResolve : .store
        if samples > 1 { color.resolveTexture = resolved }
        pass.depthAttachment.texture = depthBuffer
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .dontCare
        guard let cmd = queue.makeCommandBuffer(),
            let enc = cmd.makeRenderCommandEncoder(descriptor: pass)
        else { return nil }
        // Both coats must use one depth buffer when the kittens overlap.
        // Draw the two shadows before either coat, then resolve just once.
        let bones = pose.skeleton()
        let other = companion?.pose.skeleton()
        let root = Q(-(companion?.separation ?? 0) * 0.5, 0, 0, 1)
        let second = Q(-root.x, 0, 0, 0.923)
        enc.setDepthStencilState(depth)
        func encode(_ pose: Pose, _ bones: [M], _ placement: Q, _ other: [M]?, _ otherRoot: Q, shadow: Bool) {

            let arch = 0.205 * pose.gather - 0.052 * pose.gallop + 0.023 * pose.moving
            let left = bones[Part.armL.rawValue].columns.0.y
            let right = bones[Part.armR.rawValue].columns.0.y
            let ridge = (left - right) * pose.moving * 0.71
            let lag = pose.moving * (0.049 * sin(2 * pose.phase - 1.1) + 0.134 * pose.gallop * sin(pose.phase))
            let level = coatDetail(panelWidth: panelWidth * CGFloat(placement.w))
            let otherHead =
                other.map { $0[Part.head.rawValue].columns.3 * otherRoot.w + Q(otherRoot.x, 0, 0, 0) } ?? .zero
            let otherChest =
                other.map { $0[Part.bib.rawValue].columns.3 * otherRoot.w + Q(otherRoot.x, 0, 0, 0) } ?? .zero
            var restingPaw = Q.zero
            if pose.nest > 0, let other {
                let paw = other[Part.pawR.rawValue].columns.3
                restingPaw = paw * otherRoot.w + Q(otherRoot.x, 0, 0, 0)
                restingPaw.w = pose.nest
            }
            let settings = [
                Q(pose.gaze.x, pose.gaze.y, pose.pupil, pose.lid),
                Q(camera.halfWidth, camera.halfHeight, camera.tilt, camera.center),
                Q(pose.wind, (1 - 0.74 * pose.jump) * (1 - pose.airborne), Float(w), Float(h)),
                Q(max(pose.wash, max(pose.toeWash, pose.furWash)), pose.jump, pose.mouth, pose.lick),
                Q(pose.wink, pose.pile, pose.jawAngle, pose.yawn),
                Q(arch, max(0, ridge), max(0, -ridge), lag),
                Q(level.width, level.compact ? 1 : 0, pose.amelia ? 1 : 0, 0), placement, otherHead, otherChest, restingPaw,
            ]
            settings.withUnsafeBytes {
                enc.setVertexBytes($0.baseAddress!, length: $0.count, index: 0)
                enc.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0)
            }
            bones.withUnsafeBytes {
                enc.setVertexBytes($0.baseAddress!, length: $0.count, index: 1)
                enc.setFragmentBytes($0.baseAddress!, length: $0.count, index: 1)
            }
            if shadow {
                enc.setRenderPipelineState(floor)
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                return
            }
            enc.setRenderPipelineState(surface)
            enc.setVertexBuffer(mesh, offset: 0, index: 2)
            enc.drawIndexedPrimitives(
                type: .triangle, indexCount: indexCount, indexType: .uint32, indexBuffer: indices,
                indexBufferOffset: 0)
            enc.setRenderPipelineState(coat)
            for start in stride(from: 0, to: hairCount, by: batch) {
                enc.setVertexBuffer(strands, offset: start * MemoryLayout<Vertex>.stride, index: 2)
                enc.drawIndexedPrimitives(
                    type: .triangle, indexCount: level.count(min(batch, hairCount - start)) * level.triangles * 3,
                    indexType: .uint16, indexBuffer: ribbons, indexBufferOffset: level.offset)
            }
        }
        for shadow in [true, false] {
            encode(pose, bones, root, other, second, shadow: shadow)
            if let companion, let other { encode(companion.pose, other, second, bones, root, shadow: shadow) }
        }
        enc.endEncoding()
        let composite = MTLRenderPassDescriptor()
        composite.colorAttachments[0].texture = texture
        composite.colorAttachments[0].loadAction = .dontCare
        composite.colorAttachments[0].storeAction = .store
        guard let outputPass = cmd.makeRenderCommandEncoder(descriptor: composite) else { return nil }
        outputPass.setRenderPipelineState(filter)
        outputPass.setFragmentTexture(resolved, index: 0)
        var radius = min(3.4, max(0.51, 0.00294 * Float(h) / (2 * camera.halfHeight)))
        outputPass.setFragmentBytes(&radius, length: MemoryLayout<Float>.stride, index: 0)
        outputPass.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        outputPass.endEncoding()
        if let drawable { cmd.present(drawable) }
        cmd.commit()
        if drawable == nil {
            cmd.waitUntilCompleted()
            precondition(cmd.error == nil)
        }
        return cmd
    }

    #if OFFLINE_RENDER
        func snapshot(
            _ pose: Pose, width: Int, height: Int, camera: Camera = Camera(), panelWidth: CGFloat = 608,
            companion: CompanionDraw? = nil
        )
            -> CGImage
        {
            if output?.width != width || output?.height != height {
                let d = MTLTextureDescriptor.texture2DDescriptor(
                    pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
                d.storageMode = .shared
                d.usage = [.renderTarget, .shaderRead]
                output = gpu.makeTexture(descriptor: d)!
            }
            precondition(
                draw(pose, to: output!, camera: camera, panelWidth: panelWidth, companion: companion) != nil)
            var pixels = Data(count: width * height * 4)
            pixels.withUnsafeMutableBytes {
                output!.getBytes(
                    $0.baseAddress!, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height),
                    mipmapLevel: 0)
            }
            return CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: [
                    .byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue),
                ],
                provider: CGDataProvider(data: pixels as CFData)!, decode: nil, shouldInterpolate: true,
                intent: .defaultIntent)!
        }
    #endif
}
