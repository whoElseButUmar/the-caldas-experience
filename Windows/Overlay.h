#pragma once
#include "World.h"
#include <windows.h>
#include <wincodec.h>
#include <wrl/client.h>
#include <cstdint>
#include <vector>
#include <stdexcept>
#include <string>

namespace pets {
using Microsoft::WRL::ComPtr;
using Pixel = uint32_t;
inline void verify(bool ok,const char* file,int line) {
    if (!ok) throw std::runtime_error(std::string(file)+" line "+std::to_string(line)+
                                     " (Windows error "+std::to_string(GetLastError())+")");
}
#define check(ok) verify((ok),__FILE__,__LINE__)

struct Image {
    const Strip* strip = nullptr;
    std::vector<Pixel> data;
    void load(IWICImagingFactory* factory, const Strip& s) {
        if (strip == &s) return;
        HRSRC res = FindResourceW(nullptr,MAKEINTRESOURCEW(s.id),RT_RCDATA);
        check(res != nullptr);
        auto bytes = static_cast<BYTE*>(LockResource(LoadResource(nullptr,res)));
        check(bytes != nullptr);
        ComPtr<IWICStream> stream;
        ComPtr<IWICBitmapDecoder> decoder;
        ComPtr<IWICBitmapFrameDecode> frame;
        ComPtr<IWICFormatConverter> converter;
        check(SUCCEEDED(factory->CreateStream(&stream)));
        check(SUCCEEDED(stream->InitializeFromMemory(bytes,SizeofResource(nullptr,res))));
        check(SUCCEEDED(factory->CreateDecoderFromStream(stream.Get(),nullptr,WICDecodeMetadataCacheOnLoad,&decoder)));
        check(SUCCEEDED(decoder->GetFrame(0,&frame)));
        UINT w=0,h=0;
        check(SUCCEEDED(frame->GetSize(&w,&h)) && w==UINT(s.width*6) && h==UINT((s.count+5)/6*s.height));
        check(SUCCEEDED(factory->CreateFormatConverter(&converter)));
        check(SUCCEEDED(converter->Initialize(frame.Get(),GUID_WICPixelFormat32bppPBGRA,
              WICBitmapDitherTypeNone,nullptr,0,WICBitmapPaletteTypeCustom)));
        data.resize(w*h);
        check(SUCCEEDED(converter->CopyPixels(nullptr,4*w,4*w*h,reinterpret_cast<BYTE*>(data.data()))));
        strip = &s;
    }
};

// Interpolate premultiplied colors to keep the tips of the fur translucent.
inline Pixel lerp(Pixel a, Pixel b, unsigned t) {
    constexpr Pixel mask = 0x00ff00ff;
    auto pair = [&](Pixel x, Pixel y) { return ((((x&mask)*(256-t)+(y&mask)*t)>>8)&mask); };
    return pair(a,b) | (pair(a>>8,b>>8)<<8);
}
struct Overlay {
    HWND hwnd = nullptr;
    HDC dc = nullptr;
    HBITMAP dib = nullptr;
    HGDIOBJ old = nullptr;
    Pixel* pixels = nullptr;
    int width=0, height=0, lastFrame=-1;
    bool mirrored=false;
    Image image;
    POINT position{};
    Overlay() = default;
    Overlay(const Overlay&) = delete;
    Overlay& operator=(const Overlay&) = delete;
    ~Overlay() {
        if (dc) {
            if (old) SelectObject(dc,old);
            if (dib) DeleteObject(dib);
            DeleteDC(dc);
        }
        if (hwnd && IsWindow(hwnd)) DestroyWindow(hwnd);
    }
    void create() {
        hwnd = CreateWindowExW(WS_EX_TOOLWINDOW|WS_EX_NOACTIVATE|WS_EX_LAYERED|WS_EX_TRANSPARENT|WS_EX_TOPMOST,
            L"STATIC",L"",WS_POPUP,0,0,1,1,nullptr,nullptr,GetModuleHandleW(nullptr),nullptr);
        dc = CreateCompatibleDC(nullptr);
        check(hwnd && dc);
    }
    void hide() {
        if (IsWindowVisible(hwnd)) ShowWindow(hwnd,SW_HIDE);
        lastFrame = -1;
    }
    void resize(int w,int h) {
        if (w==width && h==height) return;
        BITMAPINFO info{};
        auto& header = info.bmiHeader;
        header.biSize = sizeof(header);
        header.biWidth = w;
        header.biHeight = -h;
        header.biPlanes = 1;
        header.biBitCount = 32;
        header.biCompression = BI_RGB;
        void* bits = nullptr;
        auto fresh = CreateDIBSection(dc,&info,DIB_RGB_COLORS,&bits,nullptr,0);
        check(fresh && bits);
        HGDIOBJ prev = SelectObject(dc,fresh);
        if (dib) DeleteObject(dib); else old = prev;
        pixels = static_cast<Pixel*>(bits);
        dib = fresh;
        width = w;
        height = h;
        lastFrame = -1;
    }
    void present(POINT pos) {
        SIZE size{width,height};
        POINT origin{};
        BLENDFUNCTION blend{AC_SRC_OVER,0,255,AC_SRC_ALPHA};
        check(UpdateLayeredWindow(hwnd,nullptr,&pos,&size,dc,&origin,0,&blend,ULW_ALPHA)!=FALSE);
        if (!IsWindowVisible(hwnd)) ShowWindow(hwnd,SW_SHOWNOACTIVATE);
        position = pos;
    }
    void draw(IWICImagingFactory* factory,const Pet& a,POINT feet,double scale) {
        auto& s = a.strip();
        bool mirror = a.id==3 ? a.dir>0 : a.dir<0;
        double r = scale*a.size()/1.5;
        resize(std::max(1,int(std::round(s.width*r))),std::max(1,int(std::round(s.height*r))));
        POINT pos{feet.x-std::lround((mirror ? s.width-s.anchorX : s.anchorX)*r),
                  feet.y-std::lround(s.anchorY*r)};
        int frame = a.frame();
        if (image.strip==&s && lastFrame==frame && mirror==mirrored) {
            if (pos.x!=position.x || pos.y!=position.y) {
                SetWindowPos(hwnd,nullptr,pos.x,pos.y,0,0,SWP_NOZORDER|SWP_NOSIZE|SWP_NOACTIVATE);
                position=pos;
            }
            return;
        }
        image.load(factory,s);
        int pitch = s.width*6;
        auto first = image.data.data()+pitch*(frame/6)*s.height+s.width*(frame%6);
        for (int y=0;y<height;++y) {
            int fy = std::max(0,(2*y+1)*128*s.height/height-128);
            int row = fy>>8;
            auto prev = first + pitch*row;
            auto next = first + pitch*std::min(row+1,s.height-1);
            for (int x=0;x<width;++x) {
                int fx = std::max(0,(2*x+1)*128*s.width/width-128);
                int i = fx>>8, j = std::min(i+1,s.width-1);
                pixels[y*width+(mirror ? width-1-x : x)] =
                    lerp(lerp(prev[i],prev[j],fx&255),lerp(next[i],next[j],fx&255),fy&255);
            }
        }
        present(pos);
        lastFrame = frame;
        mirrored = mirror;
    }
    void pointer(POINT pos,double scale) {
        int side = std::max(16,int(29*scale));
        if (width!=side) {
            resize(side,side);
            std::fill_n(pixels,side*side,0);
            DrawIconEx(dc,0,0,LoadCursorW(nullptr,IDC_ARROW),side,side,0,nullptr,DI_NORMAL);
        }
        present(pos);
        SetWindowPos(hwnd,HWND_TOPMOST,0,0,0,0,SWP_NOACTIVATE|SWP_NOMOVE|SWP_NOSIZE);
    }
};
} // namespace pets
