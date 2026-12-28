// An old-version host for the release check. Only built in the disposable Windows runner.
#define NOMINMAX
#include <windows.h>
#include <objbase.h>
#include "../Windows/Updates.h"

int main() {
    HANDLE lock=CreateMutexW(nullptr,FALSE,L"Local\\Caldas.DesktopPets");
    if (!lock || GetLastError()==ERROR_ALREADY_EXISTS) return 1;
    updates::Controller controller;
    controller.automatic=true;
    controller.poll(nullptr,false);
    if (!controller.child) return 2;
    HANDLE wait[]={controller.close,controller.child};
    if (WaitForMultipleObjects(2,wait,FALSE,180000)!=WAIT_OBJECT_0) {
        DWORD status=0;
        GetExitCodeProcess(controller.child,&status);
        return status ? int(status) : 3;
    }
    // Exit with the real product mutex held until process teardown.
    return 0;
}
