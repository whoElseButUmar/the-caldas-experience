#pragma once
#include <windows.h>
#include <string>

namespace updates {
constexpr UINT Check=60, Auto=61;
constexpr UINT_PTR Timer=2;
constexpr DWORD Day=86400;
constexpr wchar_t Settings[]=L"Software\\The Caldas Experience";

inline DWORD now() {
    FILETIME utc{};
    GetSystemTimeAsFileTime(&utc);
    ULARGE_INTEGER ticks{};
    ticks.HighPart=utc.dwHighDateTime;
    ticks.LowPart=utc.dwLowDateTime;
    return DWORD(ticks.QuadPart/10000000ULL-11644473600ULL);
}

inline bool due(DWORD current,DWORD last) {
    return current<last || current-last>=Day;
}

inline std::wstring folder(const std::wstring& id) {
    wchar_t path[MAX_PATH]{};
    DWORD n=GetModuleFileNameW(nullptr,path,MAX_PATH);
    if (!n || n>=MAX_PATH) return {};
    std::wstring file(path,n);
    auto pos=file.find_last_of(L'\\');
    if (pos==std::wstring::npos || _wcsicmp(file.c_str()+pos+1,L"Caldas.exe")!=0) return {};
    return file.substr(0,pos+1)+L".caldas-"+id;
}

inline bool clean(const std::wstring& work) {
    if (work.empty()) return true;
    DWORD attr=GetFileAttributesW(work.c_str());
    if (attr==INVALID_FILE_ATTRIBUTES || (attr&FILE_ATTRIBUTE_REPARSE_POINT)) return true;
    DeleteFileW((work+L"\\Check.exe").c_str());
    return RemoveDirectoryW(work.c_str())!=FALSE;
}

struct Controller {
    HANDLE child=nullptr, close=nullptr;
    std::wstring work, previous;
    DWORD last=0;
    bool automatic=false;
    int retries=0;
    ~Controller() {
        if (child) CloseHandle(child);
        if (close) CloseHandle(close);
    }
    void saved(const wchar_t* key,DWORD value) {
        RegSetKeyValueW(HKEY_CURRENT_USER,Settings,key,REG_DWORD,&value,sizeof(value));
    }
    void start(HWND owner,const std::wstring& cmd) {
        DWORD size=sizeof(last),enabled=0;
        RegGetValueW(HKEY_CURRENT_USER,Settings,L"LastUpdateCheck",RRF_RT_REG_DWORD,nullptr,&last,&size);
        size=sizeof(enabled);
        automatic=RegGetValueW(HKEY_CURRENT_USER,Settings,L"AutomaticUpdates",
            RRF_RT_REG_DWORD,nullptr,&enabled,&size)==ERROR_SUCCESS && enabled==1;
        if (cmd.size()==42 && cmd.compare(0,10,L"--updated=")==0 &&
            cmd.find_first_not_of(L"0123456789abcdef",10)==std::wstring::npos) {
            std::wstring id=cmd.substr(10);
            HANDLE ready=OpenEventW(EVENT_MODIFY_STATE,FALSE,(L"Local\\Caldas.Ready."+id).c_str());
            if (ready) {
                previous=folder(id);
                SetEvent(ready);
                CloseHandle(ready);
            }
        }
        schedule(owner);
    }
    void schedule(HWND owner) const {
        if (child || !previous.empty() || (automatic && due(now(),last)))
            SetTimer(owner,Timer,1000,nullptr);
        else if (automatic)
            SetTimer(owner,Timer,60000,nullptr);
        else KillTimer(owner,Timer);
    }
    bool launch(bool background) {
        GUID guid{};
        if (FAILED(CoCreateGuid(&guid))) return false;
        std::wstring id;
        constexpr wchar_t hex[]=L"0123456789abcdef";
        for (size_t i=0;i<sizeof(guid);++i) {
            BYTE b=reinterpret_cast<const BYTE*>(&guid)[i];
            id+=hex[b>>4];
            id+=hex[b&15];
        }
        work=folder(id);
        if (work.empty() || !CreateDirectoryW(work.c_str(),nullptr)) return false;
        auto file=work+L"\\Check.exe";
        auto resource=FindResourceW(nullptr,MAKEINTRESOURCEW(110),RT_RCDATA);
        DWORD count=SizeofResource(nullptr,resource), written=0;
        auto bytes=LockResource(LoadResource(nullptr,resource));
        HANDLE out=CreateFileW(file.c_str(),GENERIC_WRITE,0,nullptr,CREATE_NEW,FILE_ATTRIBUTE_NORMAL,nullptr);
        if (out==INVALID_HANDLE_VALUE) { RemoveDirectoryW(work.c_str()); return false; }
        bool ok=bytes && count && WriteFile(out,bytes,count,&written,nullptr) && written==count;
        CloseHandle(out);
        close=CreateEventW(nullptr,TRUE,FALSE,(L"Local\\Caldas.Close."+id).c_str());
        bool fresh=close && GetLastError()!=ERROR_ALREADY_EXISTS;
        STARTUPINFOW startup{};
        startup.cb=sizeof(startup);
        PROCESS_INFORMATION info{};
        auto args=L"\""+file+L"\" "+std::to_wstring(GetCurrentProcessId())+L" "+id+
                  (background ? L" auto" : L" manual");
        if (ok && fresh && CreateProcessW(file.c_str(),args.data(),nullptr,nullptr,FALSE,0,
                                         nullptr,work.c_str(),&startup,&info)) {
            child=info.hProcess;
            CloseHandle(info.hThread);
            if (!background) AllowSetForegroundWindow(info.dwProcessId);
            return true;
        }
        if (close) CloseHandle(close);
        close=nullptr;
        clean(work);
        return false;
    }
    void checkNow(HWND owner,bool background) {
        if (child) return;
        if (!launch(background) && !background)
            MessageBoxW(owner,L"Couldn’t start the updater. Keep Caldas.exe in a writable folder with its original name.",
                        L"The Caldas Experience",MB_OK|MB_ICONWARNING);
        if (owner) schedule(owner);
    }
    void toggle(HWND owner) {
        if (child) return;
        automatic=!automatic;
        last=0;
        saved(L"AutomaticUpdates",automatic);
        saved(L"LastUpdateCheck",last);
        schedule(owner);
    }
    void poll(HWND owner,bool busy) {
        if (!previous.empty() && (clean(previous) || ++retries>=90)) previous.clear();
        if (child) {
            if (WaitForSingleObject(child,0)==WAIT_OBJECT_0) {
                CloseHandle(child);
                CloseHandle(close);
                child=close=nullptr;
                clean(work);
            } else if (!busy && WaitForSingleObject(close,0)==WAIT_OBJECT_0) {
                DestroyWindow(owner);
                return;
            }
        } else if (!busy && automatic && due(now(),last)) {
            last=now();
            saved(L"LastUpdateCheck",last);
            checkNow(owner,true);
        }
        if (owner) schedule(owner);
    }
};
} // namespace updates
