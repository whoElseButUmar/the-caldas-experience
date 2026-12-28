#pragma once
#include "Overlay.h"
#include <objidl.h>
#include <gdiplus.h>
namespace pets {
struct Brushes {
    ULONG_PTR token{};
    Brushes() { Gdiplus::GdiplusStartupInput input; check(Gdiplus::GdiplusStartup(&token,&input,nullptr)==0); }
    ~Brushes(){ if (token) Gdiplus::GdiplusShutdown(token); }
};

// Desktop marks live independently of the moving models. The shared Swift
// cleanup code supplies the actual wiped segments, drop positions and tool.
inline void effect(Overlay& panel,const double* a,POINT p,double scale) {
    using namespace Gdiplus;
    const int type=int(a[0]),clean=int(a[3]);
    const float t=float(a[3]),progress=float(a[4]),dir=float(a[8]);
    int r=int(std::ceil(scale*(type<6 ? (a[5]?126:46) : type==9 ? 20 : type==6 ? 38 : type==8 ? 163 : 150)));
    panel.resize(2*r,2*r);
    {
        Bitmap bitmap(2*r,2*r,8*r,PixelFormat32bppPARGB,reinterpret_cast<BYTE*>(panel.pixels));
        Graphics g(&bitmap);
        g.Clear(Color(0,0,0,0));
        g.SetSmoothingMode(SmoothingModeAntiAlias);
        g.TranslateTransform(float(r),float(r));
        g.ScaleTransform(float(scale),-float(scale));
        auto oval=[&](float x,float y,float w,float h,ARGB light,ARGB dark) {
            LinearGradientBrush brush(PointF(x,y+h),PointF(x,y-h),Color(light),Color(dark));
            g.FillEllipse(&brush,x-w,y-h,2*w,2*h);
        };
        auto line=[&](float x,float y,float u,float v,float w,ARGB color) {
            Pen pen(Color(color),w);
            pen.SetLineCap(LineCapRound,LineCapRound,DashCapRound);
            g.DrawLine(&pen,x,y,u,v);
        };
        auto fade=[&](float start,float span) { return std::clamp(1-(t-start)/span,0.f,1.f); };
        auto alpha=[](float opacity) { return ARGB(255*std::clamp(opacity,0.f,1.f))<<24; };
        auto arrow=[&](float x,float y,float s,float angle,float opacity) {
            if (s<=0 || opacity<=0) return;
            auto saved=g.Save();
            g.TranslateTransform(x,y);
            g.RotateTransform(57.29578f*angle);
            x=y=0;
            PointF points[]={{x,y},{x+1*s,y-19*s},{x+5*s,y-15*s},{x+9*s,y-23*s},
                             {x+12*s,y-21*s},{x+8*s,y-14*s},{x+15*s,y-14*s}};
            SolidBrush fill(Color(alpha(opacity)|0x14181e));
            Pen edge(Color(alpha(opacity)|0xf8f9fe),1.3f*s);
            g.FillPolygon(&fill,points,7); g.DrawPolygon(&edge,points,7);
            g.Restore(saved);
        };
        switch(type) {
        case 0:
            for (int i=0;i<24;++i) if (!(clean&(1<<i))) {
                float y=(i%12)*3.6f-19.8f;
                for (int j=-1;j<=1;++j) {
                    float x=(i<12?-1:1)*(20+.15f*y)+j*5.f;
                    line(x,y,x+.63f,y+3.75f,2,0xb5161a2b);
                    line(x+1,y,x+1.63f,y+3.75f,.85f,0xe9ffffff);
                }
            }
            break;
        case 1:
            if (!a[9]) {
                oval(0,-4,16,5,0x850b0402,0x18000000);
                for (int i=0;i<3;++i) oval(float(i),i*5.f,13.f-3*i,5.8f,0xffb37747,0xff432415);
            }
            break;
        case 2: {
            constexpr float drops[][2]={{-18,6},{2,-1},{18,9},{20,-9},{-17,-10}};
            for (int i=0;i<5;++i) if (!(clean&(1<<i))) {
                auto x=drops[i][0],y=drops[i][1];
                oval(x,y,8,5,0x9a17355a,0xaff3feff);
                oval(x-3,y+2,2,1,0xffffffff,0xa0acdfff);
            }
            break;
        }
        case 3:
            oval(0,0,19,8,0xff090504,0xc6533825);
            for (int i=0;i<2;++i) if (!(clean&(1<<i)))
                for (int j=0;j<8;++j) oval((i?26.f:-26.f)+4*std::sin(float(j)),float(j)-1,5,3,0xffa87b54,0xff543421);
            break;
        case 4:
            for (int i=0;i<14;++i)
                oval((a[5]?dir:1)*(progress*77+(1-progress)*16*std::cos(4.f*i)),8*std::sin(7.f*i),2.6f,2,0xfff4c683,0xff89451b);
            break;
        case 5:
            for (int j=1;j<96*(1-progress);++j) {
                float x=j*.32f-16;
                line(x,9*std::sin(j*.18f),x+.42f,9*std::sin((j+1)*.18f),2.4f,0xffc94262);
            }
            oval(-15,0,7+9*progress,7+9*progress,0xffffa3a8,0xff912137);
            break;
        case 6:
            arrow(0,0,1,-progress*.29f*std::sin(12*t)*fade(0,.8f),fade(.65f,.45f));
            break;
        case 7: {
            float heal=fade(2.4f,.58f);
            if (heal>0) {
                PointF bite[]={{0,28},{9,28},{13,22},{12,16},{21,17},{27,9},{23,2},
                               {31,-3},{25,-15},{16,-14},{16,-22},{8,-28},{0,-27}};
                auto saved=g.Save();
                g.ScaleTransform(progress*heal,std::sqrt(heal));
                GraphicsPath path;
                path.AddBeziers(bite,13);
                LinearGradientBrush shade(PointF(0,28),PointF(0,-27),Color(0xff201b2a),Color(0xff665968));
                Pen rim(Color(0xfffff8eb),3);
                g.DrawPath(&rim,&path);
                g.FillPath(&shade,&path);
                g.Restore(saved);
            }
            if (t<1.05f) for (int j=0;j<13;++j) {
                float x=10+t*(std::sin(j*8.f)*64-14);
                float y=std::cos(j*11.f)*17+(43+62*std::sin(j*3.7f))*t-137*t*t;
                float size=1.1f+(j%4)*.65f;
                auto a=alpha(fade(.58f,.47f));
                oval(progress*x,y,size*1.1f,size*.625f,a|0xfffdf8,a|0xbda69d);
            }
            break;
        }
        case 8:
            for (int j=0;j<7;++j) {
                float age=std::max(0.f,t-j*.022f);
                arrow(((j-3)*38+progress*12)*age,(86+55*std::sin(j*2.7f))*age-130*age*age,
                      (.42f+.09f*(j%4))*std::min(1.f,age*12),(j-3)*age*2.5f,fade(.74f,.52f));
            }
            break;
        case 9: {
            g.RotateTransform(-progress*79.07f);
            auto a=alpha(.83f*fade(1.4f,1));
            oval(0,-3,7,5,a|0x62587d,a|0x201e35);
            for (float x:{-8.f,-3.f,3.f,8.f}) oval(x,std::abs(x)>4 ? 2.f:6.7f,2.2f,3.1f,a|0x62587d,a|0x201e35);
            break;
        }
        case 10:
            for (int j=0;j<5;++j) {
                float age=t-j*.13f;
                if (age<=0 || age>=1.84f) continue;
                float radius=(j ? 3.f+j : 22.f)*std::min(1.f,age*4);
                float x=progress*(15*std::sin(age*3+j)*age+j*6),y=age*(51+3*j);
                if (age>=1.59f) {
                    float spread=radius*(1+(age-1.59f)*3);
                    auto a=alpha((1.84f-age)*4);
                    for (int k=0;k<9;++k) {
                        float angle=k*.698132f;
                        oval(x+spread*std::cos(angle),y+spread*std::sin(angle),1,2,a|0xdaf9ff,a|0xb7f2ff);
                    }
                    continue;
                }
                oval(x,y,radius,radius,0x8591ddff,0x38cfabff);
                Pen ring(Color(0xb3ddfcff),1.3f);
                g.DrawEllipse(&ring,x-radius,y-radius,2*radius,2*radius);
                oval(x-.44f*radius,y+.64f*radius,.285f*radius,.085f*radius,0xffffffff,0x00ffffff);
                if (!j) arrow(x-.3f*radius,y+.5f*radius,radius/22,std::sin(age*5)*.42f,1);
            }
            break;
        case 11: {
            float radius=9*fade(.38f,.28f);
            auto a=alpha(fade(.52f,.13f));
            g.RotateTransform(progress*34.38f);
            if (radius>0) oval(0,0,radius*.6f,radius,a|0xffffff,a|0xc3b9b3);
            break;
        }
        }
        if (type<6 && a[5]) {
            float x=float(a[6]),y=float(a[7]);
            if (type==1 || type==4) {
                float bx=dir*81;
                line(bx,-6,bx,8,24,0xff486678);
                oval(bx,8,15,5,0xffd6e5eb,0xff7595a3);
                oval(bx,8,12,3,0xff1a3139,0xff354956);
            }
            g.TranslateTransform(x,y);
            g.RotateTransform(float(a[10])*57.29578f);
            x=y=0;
            if (type==0 || type==2) {
                line(x-9,y,x+9,y,19,0xff5396c8);
                line(x-10,y+5,x+9,y+6,6,0xffafdafa);
            } else if (type!=5) {
                line(x,y,x+14,y+25,5,0xffa97857);
                oval(x,y,11,7,0xffefefeb,0xff68798d);
                if (a[9]) oval(x,y+4,9,6,0xffb37f4a,0xff52351e);
            }
        }
    }
    panel.present({p.x-r,p.y-r});
}
} // namespace pets
