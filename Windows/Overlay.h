#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <windows.h>
#include <d3d11.h>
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
    int width=0, height=0;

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
    }
    void present(POINT pos) {
        SIZE size{width,height};
        POINT origin{};
        BLENDFUNCTION blend{AC_SRC_OVER,0,255,AC_SRC_ALPHA};
        check(UpdateLayeredWindow(hwnd,nullptr,&pos,&size,dc,&origin,0,&blend,ULW_ALPHA)!=FALSE);
        if (!IsWindowVisible(hwnd)) ShowWindow(hwnd,SW_SHOWNOACTIVATE);
        position = pos;
    }
};
} // namespace pets
