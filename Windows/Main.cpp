#define _WIN32_WINNT 0x0A00
#define NOMINMAX
#define WIN32_LEAN_AND_MEAN
#include "Renderer.h"
#include "Effects.h"
#include "Updates.h"
#include <mmsystem.h>
#include <memory>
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
constexpr int All=1, Pause=2, MoveHere=3, Games=4, Real=5, Bites=6, Quit=7, Releases=8;
constexpr int Visible=10, Follow=20, Size=30, Play=100, Auto=40, Purr=41, Quack=42;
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

using Data = std::array<double,336>;
struct Scan {
    Data& data;
    RECT area;
    double scale;
};
BOOL CALLBACK collect(HWND hwnd, LPARAM param) {
    auto& s=*reinterpret_cast<Scan*>(param);
    if (!IsWindowVisible(hwnd) || IsIconic(hwnd) || (GetWindowLongPtrW(hwnd,GWL_EXSTYLE)&WS_EX_TOOLWINDOW)) return TRUE;
    DWORD pid=0,cloaked=0;
    GetWindowThreadProcessId(hwnd,&pid);
    if (pid==GetCurrentProcessId() || hwnd==GetShellWindow() ||
        (SUCCEEDED(DwmGetWindowAttribute(hwnd,DWMWA_CLOAKED,&cloaked,sizeof(cloaked))) && cloaked)) return TRUE;
    RECT r{},overlap{};
    if (FAILED(DwmGetWindowAttribute(hwnd,DWMWA_EXTENDED_FRAME_BOUNDS,&r,sizeof(r))) &&
        !GetWindowRect(hwnd,&r)) return TRUE;
    if (!IntersectRect(&overlap,&s.area,&r)) return TRUE;
    int k=16+5*int(s.data[9]++);
    s.data[k]=HandleToULong(hwnd);
    s.data[k+1]=(r.left-s.area.left)/s.scale;
    s.data[k+2]=(s.area.bottom-r.bottom)/s.scale;
    s.data[k+3]=(r.right-r.left)/s.scale;
    s.data[k+4]=(r.bottom-r.top)/s.scale;
    return s.data[9]<64;
}
bool key(int vk) { return (GetAsyncKeyState(vk)&0x8000)!=0; }
int buttons() {
    return key(VK_LBUTTON) | key(VK_MENU)*2 | key(VK_SHIFT)*4 |
        ((key(VK_CONTROL)||key(VK_RBUTTON)||key(VK_MBUTTON)||key(VK_XBUTTON1)||key(VK_XBUTTON2)||
          key(VK_LWIN)||key(VK_RWIN)) ? 32:0);
}
struct Desktop {
    HWND owner=nullptr;
    NOTIFYICONDATAW tray{};
    UINT taskbar=RegisterWindowMessageW(L"TaskbarCreated");
    updates::Controller updater;
    Renderer renderer;
    Overlay pets[4];
    std::unique_ptr<Gdiplus::Bitmap> piece;

    bool takeBite(HWND window,POINT edge,bool left) {
        RECT bounds{},visible{};
        DWORD affinity=0;
        if (testing || !IsWindowVisible(window) || IsIconic(window) || !GetWindowRect(window,&bounds)
            || FAILED(DwmGetWindowAttribute(window,DWMWA_EXTENDED_FRAME_BOUNDS,&visible,sizeof(visible)))
            || (GetWindowDisplayAffinity(window,&affinity) && affinity!=WDA_NONE)) return false;
        const int width=int(std::lround(112*scale)),height=int(std::lround(144*scale));
        const int x=edge.x-(left ? 0:width), y=edge.y-height/2;
        if (std::abs(edge.x-(left ? visible.left:visible.right))>1 || y<visible.top ||
            y+height>visible.bottom || x<visible.left || x+width>visible.right) return false;
        RECT patch{x,y,x+width,y+height};
        int remaining=512;
        for (HWND other=GetWindow(window,GW_HWNDPREV); other; other=GetWindow(other,GW_HWNDPREV)) {
            if (!remaining--) return false;
            DWORD pid=0,cloaked=0;
            GetWindowThreadProcessId(other,&pid);
            RECT r{},overlap{};
            if (pid!=GetCurrentProcessId() && IsWindowVisible(other) && !IsIconic(other)
                && GetWindowRect(other,&r) && IntersectRect(&overlap,&patch,&r)
                && (FAILED(DwmGetWindowAttribute(other,DWMWA_CLOAKED,&cloaked,sizeof(cloaked))) || !cloaked))
                return false;
        }
        auto image=std::make_unique<Gdiplus::Bitmap>(width,height,PixelFormat32bppRGB);
        if (image->GetLastStatus()!=Gdiplus::Ok) return false;
        Gdiplus::Graphics g(image.get());
        HDC src=GetWindowDC(window);
        if (!src) return false;
        HDC dst=g.GetHDC();
        const bool ok=dst && BitBlt(dst,0,0,width,height,src,x-bounds.left,y-bounds.top,SRCCOPY);
        if (dst) g.ReleaseHDC(dst);
        ReleaseDC(window,src);
        if (!ok) return false;
        piece=std::move(image);
        return true;
    }
    void releaseBite() {
        if (!piece) return;
        piece.reset();
        for (size_t i=0;i<fx.size();++i)
            if (previousEffect[i][0]==11) fx[i].reset();
    }
    std::array<std::unique_ptr<Overlay>,36> fx;
    std::array<std::array<double,12>,36> previousEffect{};
    std::array<std::vector<BYTE>,3> sounds;
    RECT area{};
    HMONITOR display=nullptr;
    double scale=1, clock=1, wheel=0;
    int size=1, shown=15, follow=0, flags=5, perches=0;
    bool paused=false, hidden=false, locked=false, inMenu=false, moving=false;
    bool trayV4=false, registered=false, testing=false, failed=false, reduced=false, suspended=false;
    UINT interval=0;
    bool behind=false, reject=false, joined=false;
    ULONGLONG previous=0, scanAt=0, retry=0, lastCarry=0, painted[4]{};
    POINT physical(double x,double y) const {
        return {area.left+std::lround(x*scale),area.bottom-std::lround(y*scale)};
    }
    void setup(bool test) {
        testing=test;
        auto library=LoadLibraryExW(L"CaldasEngine.dll",nullptr,LOAD_LIBRARY_SEARCH_APPLICATION_DIR|LOAD_LIBRARY_SEARCH_SYSTEM32);
        check(library!=nullptr);
        engine=reinterpret_cast<API>(GetProcAddress(library,"pet_call"));
        check(engine!=nullptr);
        renderer.start();
        for (auto& pet:pets) pet.create();
        if (!test) {
            engine(Memory,0,0,nullptr);
            size=int(std::min<DWORD>(3,readSetting(L"Size",1)));
            shown=readSetting(L"Shown",15)&15;
            if (!shown) shown=15;
            follow=readSetting(L"Follow",0)&15;
            flags=(readSetting(L"Mischief",1)?1:0) | (readSetting(L"RealPointer",0)==1 ? 2:0)
                  | (readSetting(L"Activities",1)?4:0) | (readSetting(L"CatSounds",0)?8:0)
                  | (readSetting(L"DuckSounds",0)?16:0) | (readSetting(L"WindowBites",0)==1 ? 32:0);
        }
        POINT cursor{};
        GetCursorPos(&cursor);
        layout(MonitorFromPoint(cursor,MONITOR_DEFAULTTOPRIMARY));
    }
    void save() {
        if (testing) return;
        saveSetting(L"Shown",shown);
        saveSetting(L"Follow",follow);
        saveSetting(L"Size",size);
        saveSetting(L"WindowBites",(flags>>5)&1);
        saveSetting(L"Mischief",flags&1);
        saveSetting(L"RealPointer",(flags>>1)&1);
        saveSetting(L"Activities",(flags>>2)&1);
        saveSetting(L"CatSounds",(flags>>3)&1);
        saveSetting(L"DuckSounds",(flags>>4)&1);
    }
    void interrupt() {
        releaseBite();
        moving=false;
        engine(Cancel,0,0,nullptr);
        PlaySoundW(nullptr,nullptr,0);
        for (auto& panel:fx) if (panel) panel->hide();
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
        BOOL animations=TRUE;
        SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION,0,&animations,0);
        reduced=!animations;
        previous=scanAt=0;
        interrupt();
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

    void scrollInput() const {
        if (testing) return;
        bool listen=(shown & follow & 3) && !hidden && !paused && !locked && !suspended;
        RAWINPUTDEVICE mouse{1,2, DWORD(listen ? RIDEV_INPUTSINK : RIDEV_REMOVE),listen ? owner : nullptr};
        RegisterRawInputDevices(&mouse,1,sizeof(mouse));
    }
    UINT delay(int quiet) const {
        if (hidden || paused || locked || suspended) return registered ? 0 : 4000;
        if (reduced) return 170;
        if (renderer.software) return 88;
        if ((shown & quiet)==shown && !moving) return 80;
        const int activePets=shown & ~(quiet | (quiet>>4));
        return activePets || moving ? 16 : 32;
    }
    void schedule(int quiet) {
        const UINT next=delay(quiet);
        if (testing || next==interval) return;
        if (next) check(SetTimer(owner,1,next,nullptr)!=0);
        else KillTimer(owner,1);
        interval=next;
    }
    void cadence() {
        scrollInput();
        schedule(0);
    }
    void carry(POINT pt, const Data& frame, ULONGLONG now, DWORD stamp) {
        if (frame[10]<0) { moving=false; return; }
        if (!moving) lastCarry=now;
        POINT target=physical(frame[10],frame[11]),current{};
        LASTINPUTINFO last{sizeof(last),0};
        if (!(flags&2) || inMenu || testing || reduced || now-lastCarry>22000 || buttons()!=0 ||
            !PtInRect(&area,target) || !GetCursorPos(&current) || !GetLastInputInfo(&last) ||
            last.dwTime!=stamp || current.x!=pt.x || current.y!=pt.y ||
            !SetCursorPos(target.x,target.y)) {
            reject=true;
            moving=false;
        } else moving=true;
    }
    void paint(const Data& out,ULONGLONG now,bool refresh) {
        const bool joint=out[8]!=0;
        if (joint!=joined) {
            joined=joint;
            painted[0]=painted[1]=0;
        }
        bool update[4]{};
        POINT positions[4]{};
        constexpr double widths[]={304,304,154,158}, heights[]={168,168,136,127.6}, base[]={24,24,14,63.8};
        for (int i=0;i<4;i++) {
            if (hidden || suspended || locked || !(shown&(1<<i)) || (joint && i==1)) {
                pets[i].hide();
                painted[i]=0;
                continue;
            }
            const int quiet=int(out[15]);
            const bool napping=joint && i==0 ? (quiet&3)==3 : (quiet&(1<<i))!=0;
            const bool slow=joint && i==0 ? (quiet&48)==48 : (quiet&(16<<i))!=0;
            const int delay=napping ? 108 : slow ? 29 : 14;
            if (!refresh && now-painted[i]<UINT(delay)) continue;
            const double x=joint && i==0 ? (out[0]+out[2])*0.5 : out[i*2];
            positions[i]=physical(x-widths[i]/2,out[i*2+1]+heights[i]-base[i]);
            update[i]=true;
            renderer.render(i,UINT(std::lround(widths[i]*scale)),UINT(std::lround(heights[i]*scale)),joint && i==0);
            painted[i]=now;
        }
        for (int i=0;i<4;++i) if (update[i]) {
            renderer.targets[i].transfer(renderer.ctx.Get(),pets[i]);
            pets[i].present(positions[i]);
        }
        if (behind!=(out[14]!=0) && !joint) {
            behind=out[14]!=0;
            SetWindowPos(pets[behind?0:1].hwnd,HWND_TOPMOST,0,0,0,0,SWP_NOMOVE|SWP_NOSIZE|SWP_NOACTIVATE);
        }
        bool biting=false;
        for (int i=0;i<int(fx.size());++i) {
            if (i>=int(out[12])) { if (fx[i]) fx[i]->hide(); continue; }
            std::array<double,12> info{};
            engine(Effect,i,0,info.data());
            if (info[0]==7) {
                biting=true;
                if (!piece && !takeBite(static_cast<HWND>(ULongToHandle(ULONG(info[5]))),
                                        physical(info[1],info[2]),info[4]>0)) {
                    interrupt();
                    return;
                }
            }
            if (!refresh && fx[i] && info==previousEffect[i] && IsWindowVisible(fx[i]->hwnd)) continue;
            previousEffect[i]=info;
            if (!fx[i]) { fx[i]=std::make_unique<Overlay>(); fx[i]->create(); }
            effect(*fx[i],info.data(),physical(info[1],info[2]),scale,piece.get());
        }
        if (!biting) releaseBite();
    }
    void tick() {
        ULONGLONG now=GetTickCount64();
        if (!testing && !registered && now>=retry) { addIcon(); retry=now+4000; schedule(0); }
        if (locked || hidden || suspended || paused) { previous=0; return; }
        POINT pt{};
        if (!GetCursorPos(&pt)) { reject=true; return; }
        if (follow&shown) {
            auto screen=MonitorFromPoint(pt,MONITOR_DEFAULTTONEAREST);
            if (screen!=display) layout(screen);
        }
        const double dt=previous ? (now-previous)*0.001 : 1./30;
        const bool refresh=!previous;
        previous=now;
        clock+=std::min(dt,0.085);
        LASTINPUTINFO input{sizeof(input),0};
        bool recent=!(flags&2) || !GetLastInputInfo(&input) || DWORD(GetTickCount()-input.dwTime)<650;
        SYSTEMTIME time{};
        GetLocalTime(&time);
        Data data{clock,(area.right-area.left)/scale,(area.bottom-area.top)/scale,
                  (pt.x-area.left)/scale,(area.bottom-pt.y)/scale,
                  double((inMenu ? 16 : buttons())|(reduced?8:0)|(recent?64:0)|
                         (reject || (moving && dt>0.2) ? 128:0)|(time.wHour==0?256:0)),
                  double(shown),double(follow),double(flags),-1,wheel};
        wheel=0;
        reject=false;
        if (now>=scanAt) {
            data[9]=0;
            Scan scan{data,area,scale};
            if ((shown&7) && !reduced) EnumWindows(collect,reinterpret_cast<LPARAM>(&scan));
            scanAt=now+330;
        }
        engine(Advance,0,0,data.data());
        perches=int(data[13]);
        carry(pt,data,now,input.dwTime);
        const int audio=int(data[9]);
        if (audio>=0 && audio<3 && !inMenu && !testing) {
            auto& clip=sounds[audio];
            if (clip.empty()) clip=read(Audio,audio);
            PlaySoundW(reinterpret_cast<LPCWSTR>(clip.data()),nullptr,SND_MEMORY|SND_ASYNC|SND_NODEFAULT);
        }
        try {
            paint(data,now,refresh);
        } catch (const std::runtime_error&) {
            if (SUCCEEDED(renderer.dev->GetDeviceRemovedReason())) throw;
            // A graphics adapter can change after sleep or a display disconnect.
            renderer=Renderer{};
            renderer.start();
            paint(data,now,true);
        }
        schedule(int(data[15]));
    }
    void paint() {
        if (hidden || locked || suspended) {
            for (auto& pet:pets) pet.hide();
            for (auto& panel:fx) if (panel) panel->hide();
        } else {
            previous=0;
            for (int i=0;i<4;++i) if (!(shown&(1<<i))) pets[i].hide();
            if (!testing && !paused) tick();
        }
    }

    static void item(HMENU m,UINT id,const std::wstring& label,bool mark=false,bool enabled=true) {
        AppendMenuW(m,MF_STRING|(mark?MF_CHECKED:0)|(enabled?0:MF_GRAYED),id,label.c_str());
    }
    static void line(HMENU m){ AppendMenuW(m,MF_SEPARATOR,0,nullptr); }
    static HMENU sub(HMENU m,const wchar_t* title) {
        HMENU child=CreatePopupMenu();
        AppendMenuW(m,MF_POPUP,reinterpret_cast<UINT_PTR>(child),title);
        return child;
    }
    void options(HMENU m,int group) {
        HMENU children[12]{};
        std::wstring sections[12];
        int n=engine(Label,group,-1,nullptr);
        for (int i=0;i<n;++i) {
            if (group==6) {
                if ((i==7 || i==8 || i==9 || i==11 || i==12 || i==13) && !(shown&3)) continue;
                if (i==20 && (shown&3)!=3) continue;
                if (i==21 && !(shown&4)) continue;
            }
            if (group==5 && i==22) continue; // Follow My Pointer already has a persistent control.
            if (group==3 && (i==0 || i==1 || i==2 || i==7 || i==14)) continue;
            auto utf8=read(Label,group,i);
            wchar_t text[192]{};
            check(MultiByteToWideChar(CP_UTF8,0,reinterpret_cast<char*>(utf8.data()),-1,text,192)>0);
            std::wstring title=text;
            if (group==7 && !(flags&2) && title.rfind(L"Steal the Pointer|",0)==0)
                title=L"Steal a Pointer Copy|"+title.substr(title.find(L'|')+1);
            HMENU parent=m;
            auto split=title.find(L'|');
            if (split!=std::wstring::npos) {
                std::wstring section=title.substr(0,split);
                title.erase(0,split+1);
                for (int j=0;j<12;++j) {
                    if (!children[j]) { children[j]=sub(m,section.c_str()); sections[j]=section; }
                    if (sections[j]==section) { parent=children[j]; break; }
                }
            }
            const bool needsLedge=(group==4 && (i==17 || i==21)) || ((group==8 || group==9)&&i==2);
            item(parent,Play+100*group+i,title,false,!needsLedge || perches>0);
        }
    }
    HMENU makeMenu() {
        HMENU menu=CreatePopupMenu();
        item(menu,All,hidden ? L"Show All Pets" : L"Hide All Pets");
        item(menu,Pause,paused ? L"Resume" : L"Pause");
        line(menu);
        for (int i=0;i<4;++i) {
            HMENU m=sub(menu,Names[i]);
            item(m,Visible+i,std::wstring((shown&(1<<i)) && !hidden ? L"Hide " : L"Show ")+Names[i]);
            item(m,Follow+i,L"Follow My Pointer",follow&(1<<i));
            line(m);
            if (i<2) {
                options(sub(m,L"Movement"),8+i);
                options(sub(m,L"Play"),i);
                options(sub(m,L"Kitten Antics"),2+i);
            } else options(m,i+3);
        }
        auto both=sub(menu,L"Together");
        options(both,4);
        line(both);
        item(both,Auto,L"Play Together Automatically",flags&4);
        item(both,50,L"Stop Shared Activity");
        auto game=sub(menu,L"Desktop Mischief");
        options(game,7);
        line(game);
        item(game,Games,L"Spontaneous Mischief",flags&1);
        item(game,Bites,L"Allow Automatic Window Bites",flags&32,!reduced);
        item(game,Real,L"Allow Moving My Pointer",flags&2,!reduced);
        options(menu,10);
        line(menu);
        auto sound=sub(menu,L"Sounds");
        item(sound,Purr,L"Kitten Sounds",flags&8);
        item(sound,Quack,L"Ducky Sounds",flags&16);
        auto sizes=sub(menu,L"Pet Size");
        const wchar_t* labels[]={L"Small",L"Medium",L"Large",L"Extra Large"};
        for (int i=0;i<4;++i) item(sizes,Size+i,labels[i]);
        CheckMenuRadioItem(sizes,Size,Size+3,Size+size,MF_BYCOMMAND);
        item(menu,MoveHere,L"Move Pets to This Display");
        line(menu);
        item(menu,updates::Check,updater.child ? L"Update in Progress…" : L"Check for Updates…",false,!updater.child);
        item(menu,updates::Auto,L"Install Updates Automatically",updater.automatic,!updater.child);
        item(menu,Releases,L"View Releases on GitHub");
        item(menu,Quit,L"Quit The Caldas Experience");
        return menu;
    }
    void command(int id,POINT point) {
        if (!id) return;
        if (id==Quit) { DestroyWindow(owner); return; }
        if (id==updates::Check || id==updates::Auto) {
            if (!testing) {
                if (id==updates::Check) updater.checkNow(owner,false);
                else updater.toggle(owner);
            }
            return;
        }
        if (id==Releases) {
            if (!testing) ShellExecuteW(nullptr,L"open",L"https://github.com/whoElseButUmar/the-caldas-experience/releases",nullptr,nullptr,SW_SHOWNORMAL);
            return;
        }
        interrupt();
        if (id==All) {
            hidden=!hidden;
            if (!hidden) shown=15;
        } else if (id==Pause) paused=!paused;
        else if (id==MoveHere) layout(MonitorFromPoint(point,MONITOR_DEFAULTTONEAREST));
        else if (id==Games) flags^=1;
        else if (id==Bites) {
            if ((flags&32) || MessageBoxW(owner,
                L"Ducky may copy a small part of a visible window, including private text, during spontaneous mischief. "
                L"The piece stays on screen until you catch him or open the menu. The app never saves or sends it. "
                L"Allow automatic window bites?",Name,MB_YESNO|MB_DEFBUTTON2)==IDYES) flags^=32;
        }
        else if (id==Real) flags^=2;
        else if (id==Auto) { flags^=4; if (!(flags&4)) engine(Memory,1,0,nullptr); }
        else if (id==Purr) flags^=8;
        else if (id==Quack) flags^=16;
        else if (id==50) engine(Memory,1,0,nullptr);
        else if (id>=Size && id<Size+4) { size=id-Size; layout(display); }
        else if (id>=Visible && id<Visible+4) {
            int bit=1<<(id-Visible);
            shown=hidden ? bit : shown^bit;
            hidden=shown==0;
        } else if (id>=Follow && id<Follow+4) {
            int bit=1<<(id-Follow);
            follow^=bit;
            shown|=bit;
            hidden=paused=false;
            engine(Memory,1,0,nullptr);
        } else if (id>=Play && id<Play+1100) {
            int group=(id-Play)/100,n=(id-Play)%100;
            if (group<4) shown|=1<<(group%2);
            if (group==4) { shown|=n>=35 ? 11:3; follow&=~3; }
            if (group==5) {
                shown|=4;
                follow&=~4;
                if (n==7 || (n>=26 && n<=28) || n==37 || n==38) shown|=3;
                if (n==8 || n==29 || n==39 || n==40) shown|=8;
            }
            if (group==6) {
                shown|=8;
                follow&=~8;
                if (n==21) follow&=~4;
            }
            if (group==7) {
                constexpr int mask[]={4,1,3,3,4,4,1,8,8};
                if (n<9) shown|=mask[n];
                follow=0;
            }
            if (group==8 || group==9) {
                int bit=1<<(group-8);
                shown|=bit;
                follow&=~bit;
            }
            hidden=paused=false;
            scanAt=0;
            engine(Choose,group,n,nullptr);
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
        case WM_INPUT: {
            RAWINPUT input{};
            UINT bytes=sizeof(input);
            if (!d->inMenu && GetRawInputData(reinterpret_cast<HRAWINPUT>(l),RID_INPUT,&input,
                &bytes,sizeof(RAWINPUTHEADER))!=UINT(-1) && input.header.dwType==RIM_TYPEMOUSE &&
                (input.data.mouse.usButtonFlags & RI_MOUSE_WHEEL))
                d->wheel+=short(input.data.mouse.usButtonData)/10.;
            return DefWindowProcW(hwnd,message,w,l);
        }
        case WM_TIMER:
            if (w==updates::Timer) d->updater.poll(hwnd,d->inMenu || d->locked || d->suspended);
            else if (w==1) d->tick();
            return 0;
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
                d->cadence();
                d->paint();
            }
            return 0;
        case WM_DESTROY:
            d->interrupt();
            KillTimer(hwnd,1);
            KillTimer(hwnd,updates::Timer);
            if (d->registered) Shell_NotifyIconW(NIM_DELETE,&d->tray);
            WTSUnRegisterSessionNotification(hwnd);
            SetWindowLongPtrW(hwnd,GWLP_USERDATA,0);
            PostQuitMessage(0);
            return 0;
        default:
            if (message==d->taskbar) { d->addIcon(); d->cadence(); return 0; }
        }
    } catch (...) {
        d->failed=true;
        DestroyWindow(hwnd);
        return 0;
    }
    return DefWindowProcW(hwnd,message,w,l);
}


void screenshot(const char* path,const Pixel* pixels,int width,int height) {
    BITMAPFILEHEADER file{};
    BITMAPINFOHEADER info{};
    info.biSize=sizeof(info); info.biWidth=width; info.biHeight=-height;
    info.biBitCount=32; info.biPlanes=1;
    file.bfType=0x4d42; file.bfOffBits=sizeof(file)+sizeof(info);
    file.bfSize=file.bfOffBits+width*height*4;
    FILE* out=std::fopen(path,"wb");
    check(out!=nullptr);
    std::fwrite(&file,sizeof(file),1,out);
    std::fwrite(&info,sizeof(info),1,out);
    std::fwrite(pixels,4,size_t(width)*height,out);
    check(std::fclose(out)==0);
}

void smoke(Desktop& d) {
    d.registered=true;
    d.paused=true;
    check(d.delay(0)==0);
    d.paused=false;
    const bool software=d.renderer.software;
    const bool reduced=d.reduced;
    d.renderer.software=false;
    d.reduced=false;
    check(d.delay(0)==16 && d.delay(15)==80 && d.delay(240)==32);
    check(d.delay(48|128)==16 && d.delay(48|64)==16);
    d.renderer.software=software;
    d.reduced=reduced;
    HMENU menu=d.makeMenu();
    check(menu && GetMenuItemCount(menu)>12);
    check(GetMenuState(menu,updates::Check,MF_BYCOMMAND)==MF_ENABLED);
    check(GetMenuState(menu,updates::Auto,MF_BYCOMMAND)==MF_UNCHECKED);
    check(!updates::due(86400,1) && updates::due(86401,1) && updates::due(1,2));
    DestroyMenu(menu);
    d.command(All,{});
    check(d.hidden);
    d.command(All,{});
    d.command(Visible+1,{});
    check(!(d.shown&2));
    d.command(Visible+1,{});
    d.command(Pause,{});
    check(d.paused);
    d.command(Pause,{});
    check(engine(Label,4,-1,nullptr)==39);
    check(engine(Label,6,-1,nullptr)==22);
    d.shown=8;
    d.command(Play+600+15,{});
    check(d.shown==8);
    d.shown=15;
    constexpr int width=1200,height=840;
    std::vector<Pixel> desktop(width*height,0xff263e50);
    double t=1;
    Data data{};
    auto step=[&](int count){
        while (count-->0) {
            t+=1./30;
            data={t,1280,760,500,133,0,15,0,0,1,0};
            data[16]=10; data[17]=40; data[18]=70; data[19]=900; data[20]=294;
            engine(Advance,0,0,data.data());
            for (int i=0;i<16;++i) check(std::isfinite(data[i]));
            check(data[10]<0);
        }
    };
    step(35);
    for (int row=0;row<5;++row) {
        if (row>0) {
            engine(Choose,2,row==1 ? 26:row==2 ? 8:row==3 ? 28:16,nullptr);
            engine(Choose,3,row==1 ? 12:row==2 ? 15:row==3 ? 30:17,nullptr);
            engine(Choose,5,row==1 ? 1:row==2 ? 6:row==3 ? 9:3,nullptr);
            engine(Choose,6,row==1 ? 6:row==2 ? 4:row==3 ? 3:1,nullptr);
            step(row==3 ? 93:42);
        }
        for (int i=0;i<4;++i) {
            auto& win=d.pets[i];
            check((GetWindowLongPtrW(win.hwnd,GWL_EXSTYLE)&WS_EX_TRANSPARENT)!=0);
            d.renderer.render(i,i<2 ? 304:158,i<2 ? 168:136,false);
            d.renderer.targets[i].transfer(d.renderer.ctx.Get(),win);
            win.present({300*i+(300-win.width)/2,168*row+(168-win.height)/2});
            check(IsWindowVisible(win.hwnd)!=FALSE);
            int covered=0;
            for (int j=0;j<win.height;++j) for (int k=0;k<win.width;++k) {
                int x=win.position.x+k,y=win.position.y+j;
                if (x<0 || x>=width || y<0 || y>=height) continue;
                auto b=win.pixels[j*win.width+k];
                auto& bg=desktop[y*width+x];
                bg=b+lerp(bg,0,b>>24);
                if ((b>>24)>150) ++covered;
            }
            if (auto out=std::fopen("check.log","a")) {
                std::fprintf(out,"pet %d pose %d opaque %d\n",i,row,covered);
                std::fclose(out);
            }
            check(covered>200);
        }
    }
    engine(Choose,4,10,nullptr);
    bool met=false;
    for (int i=0;i<1100 && !met;++i) {
        step(1);
        met=data[8]>0;
    }
    check(met);
    step(65);
    check(data[8]>0);
    // Exercise full coat detail on machines using the software device, too.
    d.renderer.software=false;
    d.renderer.render(0,456,252,true);
    d.renderer.targets[0].transfer(d.renderer.ctx.Get(),d.pets[0]);
    check(d.pets[0].width==456);
    screenshot("Windows-check.bmp",desktop.data(),width,height);
    auto& joint=d.pets[0];
    for (int i=0;i<joint.width*joint.height;++i) {
        Pixel& pixel=joint.pixels[i];
        pixel+=lerp(0xff263e50,0,pixel>>24);
    }
    screenshot("Cuddle.bmp",joint.pixels,joint.width,joint.height);
    for (int i=0;i<4;++i) {
        d.renderer.render(i,i<2 ? 608:444,i<2 ? 336:360,false);
        d.renderer.targets[i].transfer(d.renderer.ctx.Get(),d.pets[i]);
    }
    // Exercise cleanup tools and desktop effects on live layered windows.
    Overlay panel;
    panel.create();
    Gdiplus::Bitmap sample(112,144,PixelFormat32bppRGB);
    { Gdiplus::Graphics fill(&sample); fill.Clear(Gdiplus::Color(0xfff7bd27)); }
    for (int kind=0;kind<12;++kind) {
        double info[12]{double(kind),0,0,0.22,kind<6 ? 0.15:1.,1,0,0,1,0,.2,0};
        effect(panel,info,{80,80},1,&sample);
        check(std::any_of(panel.pixels,panel.pixels+panel.width*panel.height,[](Pixel px){return px>>24;}));
    }
    for (int group=0;group<=10;++group) {
        int count=engine(Label,group,-1,nullptr);
        check(count>0 && count<100);
        for (int n=0;n<count;++n) {
            check(engine(Choose,group,n,nullptr)==0);
            for (int sample=0;sample<(group==4 ? 33:11);++sample) {
                step(30);
                for (int pet=0;pet<4;++pet) {
                    alignas(16) float values[1024]{400,230};
                    int bytes=engine(Pose,pet,sample%4,values);
                    check(bytes>0 && bytes<=4096 && bytes%4==0);
                    for (int k=0;k<bytes/4;++k) check(std::isfinite(values[k]));
                }
            }
        }
    }
}

int run(HINSTANCE instance,bool test,PWSTR cmd) {
    Brushes brushes;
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
    d.cadence();
    d.updater.start(d.owner,cmd);
    MSG msg{};
    while (GetMessageW(&msg,nullptr,0,0)>0) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
    if (d.failed) throw std::runtime_error("display");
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
    SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_APPLICATION_DIR|LOAD_LIBRARY_SEARCH_SYSTEM32);
    int result=1;
    if (SUCCEEDED(CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED))) {
        try { result=run(instance,test,cmd); }
        catch (const std::exception& error) {
            if (test) {
                if (auto out=std::fopen("check.log","a")) {
                    std::fprintf(out,"%s\n",error.what());
                    std::fclose(out);
                }
            }
            if (!test && wcsncmp(cmd,L"--updated=",10)!=0) {
                const bool engineMissing=!engine;
                MessageBoxW(nullptr,engineMissing ?
                    L"Windows couldn’t load the pet files. Extract the entire ZIP or run the installer again." :
                    L"Windows couldn’t display the pets. Check your graphics driver and reopen the app.",
                    Name,MB_ICONERROR);
            }
        }
        CoUninitialize();
    }
    CloseHandle(lock);
    return result;
}
