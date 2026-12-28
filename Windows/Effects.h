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
    int r=int(std::ceil(scale*(type<6 ? (a[5]?126:46) : type==9 ? 20 : type==6 ? 34 : 150)));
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
        auto arrow=[&](float x,float y,float s) {
            PointF points[]={{x,y},{x+1*s,y-19*s},{x+5*s,y-15*s},{x+9*s,y-23*s},
                             {x+12*s,y-21*s},{x+8*s,y-14*s},{x+15*s,y-14*s}};
            SolidBrush fill(Color(0xff14181e));
            Pen edge(Color(0xfff8f9fe),1.3f);
            g.FillPolygon(&fill,points,7); g.DrawPolygon(&edge,points,7);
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
        case 6: arrow(0,0,std::max(0.01f,1-t)); break;
        case 7:
            for (int j=-2;j<=2;++j) {
                float x=progress*(std::abs(j)*6.f-4);
                oval(x,j*8.f,10,8,0xcb151520,0xee454053);
                oval(x+3,j*8.f+3,1,1,0xfff6f5e8,0xff9e886e);
            }
            break;
        case 8:
            for (int j=-2;j<=2;++j) arrow(progress*(30+9*j)*t*2,95*t-108*t*t+19*j*t,1.1f-.7f*t);
            break;
        case 9: {
            auto color=ARGB(std::clamp(230-std::max(0.f,t-1.45f)*238,0.f,230.f))<<24;
            oval(0,0,6,5,color|0x413e4b,color|0x191721);
            for (int j=0;j<4;++j) oval(-6.f+4*j,7-std::abs(j-1.5f)*2,1.9f,2.6f,color|0x302d39,color|0x161420);
            break;
        }
        case 10: {
            float y=46*t,x=std::sin(3*t)*14;
            oval(x,y,22,22,0x854391ad,0x8df9caff);
            Pen ring(Color(0xb3ddfcff),1.3f);
            g.DrawEllipse(&ring,x-22,y-22,44.f,44.f);
            oval(x-9,y+13,5,2,0xffffffff,0x00ffffff);
            arrow(x-5,y+8,.9f);
            break;
        }
        case 11: oval(0,0,8,4,0xfff0f2fa,0xff595965); break;
        }
        if (type<6 && a[5]) {
            float x=float(a[6]),y=float(a[7]);
            if (type==1 || type==4) {
                float bx=dir*81;
                line(bx,-6,bx,8,24,0xff486678);
                oval(bx,8,15,5,0xffd6e5eb,0xff7595a3);
                oval(bx,8,12,3,0xff1a3139,0xff354956);
            }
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
