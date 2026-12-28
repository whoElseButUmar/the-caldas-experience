#define _WIN32_WINNT 0x0A00
#define NOMINMAX
#define WIN32_LEAN_AND_MEAN
#include "Overlay.h"
#include <shellapi.h>
#include <shellscalingapi.h>
#include <wtsapi32.h>
#include <dwmapi.h>
#include <cstdio>
#include <string>

using namespace pets;
namespace {
constexpr wchar_t Name[] = L"The Caldas Experience";
constexpr wchar_t ClassName[] = L"Caldas.DesktopPets.Main";
constexpr wchar_t Prefs[] = L"Software\\The Caldas Experience";
constexpr UINT Tray = WM_APP+1, Reopen = WM_APP+2;
constexpr int All=1, Pause=2, MoveHere=3, Games=4, Real=5, Nap=6, Quit=7, Releases=8;
constexpr int Visible=10, Follow=20, Size=30, Play=100, Theft=12, Perch=13;
constexpr const wchar_t* Names[] = {L"Caldas",L"Amélia",L"Ducky",L"Finnegan"};
constexpr double Scales[] = {0.75,1.,1.35,1.7};
DWORD readSetting(const wchar_t* key,DWORD fallback) {
    DWORD value=0, size=sizeof(value);
    return RegGetValueW(HKEY_CURRENT_USER,Prefs,key,RRF_RT_REG_DWORD,nullptr,&value,&size)==ERROR_SUCCESS
        ? value : fallback;
}
void saveSetting(const wchar_t* key,DWORD value) {
    RegSetKeyValueW(HKEY_CURRENT_USER,Prefs,key,REG_DWORD,&value,sizeof(value));
}
struct Edge { RECT area; POINT root; HWND found=nullptr; LONG y=0; };
BOOL CALLBACK findEdge(HWND hwnd,LPARAM param) {
    auto& e=*reinterpret_cast<Edge*>(param);
    if (!IsWindowVisible(hwnd) || IsIconic(hwnd) || IsZoomed(hwnd) ||
        (GetWindowLongPtrW(hwnd,GWL_EXSTYLE)&WS_EX_TOOLWINDOW)) return TRUE;
    DWORD cloaked=0;
    if (SUCCEEDED(DwmGetWindowAttribute(hwnd,DWMWA_CLOAKED,&cloaked,sizeof(cloaked))) && cloaked) return TRUE;
    RECT r{};
    if (FAILED(DwmGetWindowAttribute(hwnd,DWMWA_EXTENDED_FRAME_BOUNDS,&r,sizeof(r))) &&
        !GetWindowRect(hwnd,&r)) return TRUE;
    if (r.left>e.root.x-62 || r.right<e.root.x+62 || r.bottom-r.top<64 ||
        r.top<e.area.top || r.top>e.area.bottom) return TRUE;
    e.found=hwnd;
    e.y=r.top;
    return FALSE;
}

struct Desktop {
    HWND owner=nullptr;
    NOTIFYICONDATAW tray{};
    UINT taskbar=RegisterWindowMessageW(L"TaskbarCreated");
    ComPtr<IWICImagingFactory> factory;
    World world{GetTickCount()};
    std::array<Overlay,4> pets;
    Overlay arrow;
    RECT area{};
    HMONITOR display=nullptr;
    double scale=1;
    int size=1;
    bool paused=false, hidden=false, locked=false, inMenu=false, real=false, moving=false;
    bool trayV4=false, registered=false, testing=false, failed=false, reduced=false, suspended=false;
    POINT expected{};
    DWORD inputStamp=0;
    ULONGLONG previous=0, checkTime=0, retry=0, lastCarry=0;
    HWND ledges[2]{};

    POINT physical(Point a) const { return {area.left+std::lround(a.x*scale),area.top+std::lround(a.y*scale)}; }
    Point logical(POINT a) const { return {(a.x-area.left)/scale,(a.y-area.top)/scale}; }
    void setup(bool test) {
        testing=test;
        check(SUCCEEDED(CoCreateInstance(CLSID_WICImagingFactory,nullptr,CLSCTX_INPROC_SERVER,IID_PPV_ARGS(&factory))));
        for (auto& pet:pets) pet.create();
        arrow.create();
        if (!test) {
            size=int(std::min<DWORD>(3,readSetting(L"Size",1)));
            unsigned visible=readSetting(L"Shown",15)&15, follow=readSetting(L"Follow",0);
            for (auto& a:world.p) {
                int i=a.id;
                a.visible = !visible || (visible&(1u<<i));
                a.follow = (follow&(1u<<i))!=0;
            }
            world.mischief=readSetting(L"Mischief",1)!=0;
            real=readSetting(L"RealPointer",0)==1;
        }
        POINT cursor{};
        GetCursorPos(&cursor);
        layout(MonitorFromPoint(cursor,MONITOR_DEFAULTTOPRIMARY));
    }
    void save() {
        if (testing) return;
        unsigned shown=0,follow=0;
        for (const auto& a:world.p) {
            if (a.visible) shown|=1u<<a.id;
            if (a.follow) follow|=1u<<a.id;
        }
        saveSetting(L"Shown",shown);
        saveSetting(L"Follow",follow);
        saveSetting(L"Size",size);
        saveSetting(L"Mischief",world.mischief);
        saveSetting(L"RealPointer",real);
    }
    void layout(HMONITOR monitor) {
        MONITORINFO info{};
        info.cbSize=sizeof(info);
        if (!GetMonitorInfoW(monitor,&info)) {
            monitor=MonitorFromPoint({0,0},MONITOR_DEFAULTTOPRIMARY);
            check(GetMonitorInfoW(monitor,&info)!=FALSE);
        }
        area=info.rcWork;
        display=monitor;
        UINT dpi=96,dy=96;
        GetDpiForMonitor(display,MDT_EFFECTIVE_DPI,&dpi,&dy);
        scale=std::max(0.1,std::min({Scales[size]*dpi/96.,(area.right-area.left)/650.,(area.bottom-area.top)/390.}));
        world.reset((area.right-area.left)/scale,(area.bottom-area.top)/scale);
        moving=false;
        ledges[0]=ledges[1]=nullptr;
        BOOL animations=TRUE;
        SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION,0,&animations,0);
        reduced=!animations;
        previous=0;
    }
    bool addIcon() {
        tray.cbSize=sizeof(tray);
        tray.hWnd=owner;
        tray.uID=1;
        tray.uFlags=NIF_MESSAGE|NIF_ICON|NIF_TIP|NIF_SHOWTIP;
        tray.uCallbackMessage=Tray;
        tray.hIcon=LoadIconW(GetModuleHandleW(nullptr),MAKEINTRESOURCEW(1));
        lstrcpynW(tray.szTip,Name,128);
        registered=Shell_NotifyIconW(NIM_ADD,&tray)!=FALSE;
        if (registered) {
            tray.uVersion=NOTIFYICON_VERSION_4;
            trayV4=Shell_NotifyIconW(NIM_SETVERSION,&tray)!=FALSE;
        }
        return registered;
    }
    Edge ledge(int i) {
        auto& a=world.p[i];
        Edge e{area,physical({a.x,a.y})};
        e.area.top+=std::lround(209*scale);
        e.area.bottom-=std::lround(75*scale);
        EnumWindows(findEdge,reinterpret_cast<LPARAM>(&e));
        return e;
    }
    void interrupt() {
        moving=false;
        world.stopGame();
        arrow.hide();
    }
    void conceal() {
        for (auto& pet:pets) pet.hide();
        arrow.hide();
    }
    void paint() {
        if (hidden || locked || suspended) { conceal(); return; }
        for (auto& a:world.p) {
            auto& win=pets[a.id];
            if (!a.visible) win.hide();
            else win.draw(factory.Get(),a,physical({a.x,a.y}),scale);
        }
        if (world.carrier>=0 && !moving) arrow.pointer(physical(world.arrow),scale);
        else arrow.hide();
    }
    void carry(ULONGLONG now,POINT cursor,bool started) {
        if (testing || !real || inMenu || reduced || world.carrier<0) { moving=false; return; }
        LASTINPUTINFO input{sizeof(input),0};
        if (!GetLastInputInfo(&input)) { moving=false; return; }
        if (started && DWORD(GetTickCount()-input.dwTime)>6000 && PtInRect(&area,cursor)) {
            moving=true;
            inputStamp=input.dwTime;
            expected=cursor;
            lastCarry=now;
        }
        if (!moving) return;
        POINT next=physical(world.arrow);
        if (now-lastCarry>3500 || input.dwTime!=inputStamp || cursor.x!=expected.x || cursor.y!=expected.y ||
            !PtInRect(&area,next) || (GetAsyncKeyState(VK_LBUTTON)&0x8000) ||
            (GetAsyncKeyState(VK_RBUTTON)&0x8000) || (GetAsyncKeyState(VK_MBUTTON)&0x8000) ||
            (GetAsyncKeyState(VK_XBUTTON1)&0x8000) || (GetAsyncKeyState(VK_XBUTTON2)&0x8000)) {
            moving=false;
            return;
        }
        if (SetCursorPos(next.x,next.y)) expected=next;
        else moving=false;
    }
    void cadence() const {
        if (!testing) SetTimer(owner,1,hidden || paused || locked || suspended ? 500 : 31,nullptr);
    }
    void tick() {
        ULONGLONG now=GetTickCount64();
        if (!registered && now>=retry) { addIcon(); retry=now+4000; }
        if (locked || hidden || inMenu || paused || suspended) { previous=0; return; }
        POINT cursor{};
        if (!GetCursorPos(&cursor)) { moving=false; return; }
        if (now>=checkTime) {
            checkTime=now+400;
            for (int i=0;i<2;++i) if (ledges[i]) {
                auto& a=world.p[i];
                auto edge=ledge(i);
                if (edge.found!=ledges[i] || std::abs(physical({a.x,a.level}).y-edge.y)>3) {
                    ledges[i]=nullptr;
                    a.level=world.floor;
                    a.act(Idle,2);
                } else if (a.level==world.floor) ledges[i]=nullptr;
            }
        }
        double dt=previous ? (now-previous)*0.001 : 0.032;
        previous=now;
        if (dt>0.14) moving=false;
        bool free=world.carrier<0;
        world.step(reduced ? dt*0.35 : dt,logical(cursor));
        carry(now,cursor,free && world.carrier>=0);
        paint();
    }
    HMENU makeMenu() {
        HMENU menu=CreatePopupMenu();
        auto item=[](HMENU m,UINT id,const std::wstring& text,bool mark=false,bool enabled=true) {
            AppendMenuW(m,MF_STRING|(mark?MF_CHECKED:0)|(enabled?0:MF_GRAYED),id,text.c_str());
        };
        auto line=[](HMENU m){ AppendMenuW(m,MF_SEPARATOR,0,nullptr); };
        auto sub=[](HMENU m,HMENU child,const wchar_t* title) {
            AppendMenuW(m,MF_POPUP,reinterpret_cast<UINT_PTR>(child),title);
        };
        item(menu,All,hidden ? L"Show All Pets" : L"Hide All Pets");
        item(menu,Pause,paused ? L"Resume" : L"Pause");
        line(menu);
        for (auto& a:world.p) {
            int i=a.id,base=Play+16*i;
            HMENU m=CreatePopupMenu();
            item(m,Visible+i,std::wstring(a.visible && !hidden ? L"Hide " : L"Show ")+Names[i]);
            item(m,Follow+i,L"Follow My Pointer",a.follow);
            line(m);
            if (i<2) {
                item(m,base+Wave,L"High Five");
                item(m,base+Lick,L"Lick Nose");
                item(m,base+Jump,L"Spring Up");
                item(m,base+Run,L"Zoomies");
                item(m,base+Perch,L"Nap on Window Above",false,ledge(i).found!=nullptr);
            } else if (i==2) {
                item(m,base+Wave,L"Quack Twice");
                item(m,base+Jump,L"Happy Hop");
                item(m,base+Lick,L"Fluff Up and Shake");
                item(m,base+Carry,L"Butter Knife Parade");
            } else {
                item(m,base+Run,L"Dart Across the Screen");
                item(m,base+Jump,L"Fan Out Fins");
                item(m,base+Idle,L"Hover");
            }
            if (i<3) {
                item(m,base+Yawn,L"Big Yawn");
                item(m,base+pets::Sleep,L"Take a Nap");
                item(m,base+Theft,L"Steal a Pointer Copy");
            }
            sub(menu,m,Names[i]);
        }
        item(menu,Nap,L"Nap Together");
        line(menu);
        HMENU game=CreatePopupMenu();
        item(game,Games,L"Spontaneous Pointer Chases",world.mischief);
        item(game,Real,L"Allow Moving My Pointer",real,world.mischief && !reduced);
        sub(menu,game,L"Desktop Mischief");
        HMENU sizes=CreatePopupMenu();
        const wchar_t* labels[]={L"Small",L"Medium",L"Large",L"Extra Large"};
        for (int i=0;i<4;++i) item(sizes,Size+i,labels[i]);
        CheckMenuRadioItem(sizes,Size,Size+3,Size+size,MF_BYCOMMAND);
        sub(menu,sizes,L"Pet Size");
        item(menu,MoveHere,L"Move Pets to This Display");
        line(menu);
        item(menu,Releases,L"View Releases on GitHub");
        item(menu,Quit,L"Quit The Caldas Experience");
        return menu;
    }
    void command(int id,POINT point) {
        if (!id) return;
        if (id==Quit) { DestroyWindow(owner); return; }
        if (id==Releases) {
            if (!testing) ShellExecuteW(nullptr,L"open",L"https://github.com/whoElseButUmar/the-caldas-experience/releases",nullptr,nullptr,SW_SHOWNORMAL);
            return;
        }
        interrupt();
        if (id==All) {
            hidden=!hidden;
            if (!hidden) for (auto& a:world.p) a.visible=true;
        } else if (id==Pause) paused=!paused;
        else if (id==MoveHere) layout(MonitorFromPoint(point,MONITOR_DEFAULTTONEAREST));
        else if (id==Games) world.mischief=!world.mischief;
        else if (id==Real) real=!real;
        else if (id>=Size && id<Size+4) { size=id-Size; layout(display); }
        else if (id>=Visible && id<Visible+4) {
            auto& a=world.p[id-Visible];
            if (hidden) for (auto& pet:world.p) pet.visible=false;
            a.visible=!a.visible;
            hidden=std::none_of(world.p.begin(),world.p.end(),[](auto& x){return x.visible;});
        } else if (id>=Follow && id<Follow+4) {
            auto& a=world.p[id-Follow];
            a.follow=!a.follow;
            a.visible=true;
            a.level=a.id==3 ? a.level : world.floor;
            a.act(Idle,1);
            hidden=paused=false;
        } else if (id==Nap) {
            hidden=paused=false;
            world.p[0].visible=world.p[1].visible=true;
            world.napTogether();
        } else if (id>=Play && id<Play+64) {
            int i=(id-Play)/16, c=(id-Play)%16;
            auto& a=world.p[i];
            a.visible=true;
            hidden=paused=false;
            if (c==Perch && i<2) {
                auto edge=ledge(i);
                if (edge.found) {
                    ledges[i]=edge.found;
                    a.level=(edge.y-area.top)/scale;
                    a.act(pets::Sleep,world.random(18,35));
                }
            } else if (c==Theft && i<3) world.steal(i,logical(point));
            else if (c<=int(i==3 ? Jump : Carry)) world.command(i,Clip(c));
        }
        save();
        cadence();
        paint();
    }
    void popup() {
        if (inMenu || testing) return;
        inMenu=true;
        moving=false;
        POINT pt{};
        GetCursorPos(&pt);
        HMENU menu=makeMenu();
        SetForegroundWindow(owner);
        int cmd=TrackPopupMenuEx(menu,TPM_RIGHTBUTTON|TPM_RETURNCMD|TPM_NONOTIFY,pt.x,pt.y,owner,nullptr);
        DestroyMenu(menu);
        PostMessageW(owner,WM_NULL,0,0);
        inMenu=false;
        previous=0;
        POINT current=pt;
        GetCursorPos(&current);
        command(cmd,cmd==MoveHere ? pt : current);
    }
};

LRESULT CALLBACK messages(HWND hwnd,UINT message,WPARAM w,LPARAM l) {
    auto d=reinterpret_cast<Desktop*>(GetWindowLongPtrW(hwnd,GWLP_USERDATA));
    if (!d) return DefWindowProcW(hwnd,message,w,l);
    try {
        switch (message) {
        case WM_TIMER: d->tick(); return 0;
        case Tray:
            if (d->trayV4 ? (LOWORD(l)==WM_CONTEXTMENU || LOWORD(l)==NIN_SELECT || LOWORD(l)==NIN_KEYSELECT)
                          : (l==WM_RBUTTONUP || l==WM_LBUTTONUP)) d->popup();
            return 0;
        case Reopen:
            if (d->hidden) d->command(All,{});
            else d->popup();
            return 0;
        case WM_WTSSESSION_CHANGE:
            if (w==WTS_SESSION_LOCK || w==WTS_SESSION_UNLOCK) {
                d->locked=w==WTS_SESSION_LOCK;
                d->interrupt();
                d->cadence();
                d->paint();
            }
            return 0;
        case WM_POWERBROADCAST:
            if (w==PBT_APMSUSPEND || w==PBT_APMRESUMEAUTOMATIC) {
                d->suspended=w==PBT_APMSUSPEND;
                d->interrupt();
                d->cadence();
                d->paint();
            }
            return TRUE;
        case WM_DISPLAYCHANGE:
        case WM_SETTINGCHANGE:
            if (message==WM_DISPLAYCHANGE || w==SPI_SETWORKAREA || w==SPI_SETCLIENTAREAANIMATION) {
                d->layout(d->display);
                d->paint();
            }
            return 0;
        case WM_DESTROY:
            KillTimer(hwnd,1);
            if (d->registered) Shell_NotifyIconW(NIM_DELETE,&d->tray);
            WTSUnRegisterSessionNotification(hwnd);
            SetWindowLongPtrW(hwnd,GWLP_USERDATA,0);
            PostQuitMessage(0);
            return 0;
        default:
            if (message==d->taskbar) { d->addIcon(); return 0; }
        }
    } catch (...) {
        d->failed=true;
        DestroyWindow(hwnd);
        return 0;
    }
    return DefWindowProcW(hwnd,message,w,l);
}

// The Windows test follows the same WIC decode and layered-window path.
// Save the exact premultiplied pixels over a solid desktop for visual checks.
void smoke(Desktop& d) {
    auto& w=d.world;
    auto identities = [&]() {
        for (int i=0;i<4;++i) {
            if (auto out=std::fopen("check.log","a")) {
                std::fprintf(out,"slot %d pet %d at %.1f,%.1f\n",i,w.p[i].id,w.p[i].x,w.p[i].y);
                std::fclose(out);
            }
            check(w.p[i].id==i);
        }
    };
    identities();
    w.reset(1200,680);
    identities();
    d.scale=1;
    HMENU menu=d.makeMenu();
    check(menu && GetMenuItemCount(menu)>12);
    DestroyMenu(menu);
    d.command(All,{});
    check(d.hidden);
    d.command(All,{});
    d.command(Visible+1,{});
    check(!w.p[1].visible && !IsWindowVisible(d.pets[1].hwnd));
    d.command(Visible+1,{});
    d.command(Pause,{});
    check(d.paused);
    d.command(Pause,{});
    d.command(Play+Theft,{330,350});
    check(w.carrier==0 && !d.moving);
    d.interrupt();
    identities();
    constexpr int width=1200,height=840;
    std::vector<Pixel> desktop(width*height,0xff263e50);
    unsigned checked=0;
    for (int index=0;index<4;++index) {
        Pet a=w.p.at(index);
        check(a.id==index);
        auto& win=d.pets.at(index);
        check((GetWindowLongPtrW(win.hwnd,GWL_EXSTYLE)&WS_EX_TRANSPARENT)!=0);
        for (int c=0;c<=(a.id==3 ? Jump : Carry);++c) {
            a.clip=Clip(c);
            for (int f=0;f<a.strip().count;++f) {
                a.progress=(f+0.5)/a.strip().count;
                a.dir=a.id==3 ? -1 : 1;
                win.draw(d.factory.Get(),a,{240,260},1.25);
                check(win.lastFrame==f);
                ++checked;
                check(std::any_of(win.pixels,win.pixels+win.width*win.height,[](Pixel b){return b>>24>180;}));
            }
        }
        int row=0;
        for (auto c : {Idle,Walk,Carry,pets::Sleep,Jump}) {
            a.clip=a.id==3 && c==Carry ? Run : a.id==3 && c==pets::Sleep ? Turn : c;
            a.progress=0.5;
            a.dir=row==1 ? -1 : 1;
            POINT feet{150+300*index,145+row*168};
            win.draw(d.factory.Get(),a,feet,1.);
            check(IsWindowVisible(win.hwnd)!=FALSE);
            check(std::abs(win.position.x-feet.x)<160 && std::abs(win.position.y-feet.y)<160);
            int covered=0;
            for (int j=0;j<win.height;++j) for (int i=0;i<win.width;++i) {
                int x=win.position.x+i,y=win.position.y+j;
                if (x<0 || x>=width || y<0 || y>=height) continue;
                auto b=win.pixels[j*win.width+i];
                auto& bg=desktop[y*width+x];
                bg=b+lerp(bg,0,b>>24);
                if (b>>24>180) ++covered;
            }
            if (auto out=std::fopen("check.log","a")) {
                std::fprintf(out,"pet %d frame %d at %ld,%ld size %dx%d opaque %d\n",
                    index,row,win.position.x,win.position.y,win.width,win.height,covered);
                std::fclose(out);
            }
            check(covered>550);
            ++row;
        }
    }
    unsigned count=0;
    for (const auto& strip:strips) count+=strip.count;
    check(checked==count);
    for (int column=0;column<4;++column) {
        for (int row=0;row<5;++row) {
            int samples=0;
            for (int y=row*168;y<(row+1)*168;++y) for (int x=column*300;x<(column+1)*300;++x)
                if (desktop[y*width+x]!=0xff263e50) ++samples;
            check(samples>500);
        }
    }
    BITMAPFILEHEADER file{};
    BITMAPINFOHEADER info{};
    info.biSize=sizeof(info); info.biWidth=width; info.biHeight=-height;
    info.biBitCount=32; info.biPlanes=1;
    file.bfType=0x4d42; file.bfOffBits=sizeof(file)+sizeof(info);
    file.bfSize=file.bfOffBits+width*height*4;
    FILE* out=std::fopen("Windows-check.bmp","wb");
    check(out!=nullptr);
    std::fwrite(&file,sizeof(file),1,out);
    std::fwrite(&info,sizeof(info),1,out);
    std::fwrite(desktop.data(),4,desktop.size(),out);
    check(std::fclose(out)==0);
}

int run(HINSTANCE instance,bool test) {
    Desktop d;
    WNDCLASSW wc{};
    wc.lpfnWndProc=messages;
    wc.hInstance=instance;
    wc.lpszClassName=ClassName;
    check(RegisterClassW(&wc)!=0);
    d.owner=CreateWindowExW(WS_EX_TOOLWINDOW,ClassName,Name,WS_POPUP,0,0,1,1,nullptr,nullptr,instance,nullptr);
    check(d.owner!=nullptr);
    d.setup(test);
    SetWindowLongPtrW(d.owner,GWLP_USERDATA,reinterpret_cast<LONG_PTR>(&d));
    if (test) {
        smoke(d);
        DestroyWindow(d.owner);
        return 0;
    }
    WTSRegisterSessionNotification(d.owner,NOTIFY_FOR_THIS_SESSION);
    d.addIcon();
    d.paint();
    check(SetTimer(d.owner,1,31,nullptr)!=0);
    MSG msg{};
    while (GetMessageW(&msg,nullptr,0,0)>0) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
    check(!d.failed);
    return 0;
}
} // namespace

int WINAPI wWinMain(HINSTANCE instance,HINSTANCE,PWSTR cmd,int) {
    bool test=lstrcmpW(cmd,L"--self-test")==0;
    HANDLE lock=CreateMutexW(nullptr,FALSE,test ? L"Local\\Caldas.Preview" : L"Local\\Caldas.DesktopPets");
    if (!lock) return 1;
    if (GetLastError()==ERROR_ALREADY_EXISTS) {
        HWND previous=FindWindowW(ClassName,Name);
        if (previous && !test) PostMessageW(previous,Reopen,0,0);
        CloseHandle(lock);
        return test ? 2 : 0;
    }
    SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_SYSTEM32);
    int result=1;
    if (SUCCEEDED(CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED))) {
        try { result=run(instance,test); }
        catch (const std::exception& error) {
            if (test) {
                if (auto out=std::fopen("check.log","a")) {
                    std::fprintf(out,"%s\n",error.what());
                    std::fclose(out);
                }
            }
            if (!test) MessageBoxW(nullptr,L"Windows couldn’t display the pets. Try reopening the app.",Name,MB_ICONERROR);
        }
        CoUninitialize();
    }
    CloseHandle(lock);
    return result;
}
