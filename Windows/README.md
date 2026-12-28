# The Caldas Experience for Windows

[Download the Windows installer](https://github.com/whoElseButUmar/the-caldas-experience/releases/download/windows-v1.0.0/The-Caldas-Experience-Setup-x64.exe) for Windows 10 or 11 on an Intel or AMD PC. For Windows 11 on Arm, use the [native Arm64 executable](https://github.com/whoElseButUmar/the-caldas-experience/releases/download/windows-v1.0.0/The-Caldas-Experience-arm64.exe). You can also [run the x64 executable directly](https://github.com/whoElseButUmar/the-caldas-experience/releases/download/windows-v1.0.0/The-Caldas-Experience-x64.exe).

The files are unsigned. Windows may show an unknown publisher warning. Keep Windows security protections enabled. You can check the SHA-256 hash against [the release checksums](https://github.com/whoElseButUmar/the-caldas-experience/releases/download/windows-v1.0.0/SHA256SUMS.txt) or build from source below.

## Meet the pets

Open the app, then click **Caldas in the system tray** near the clock. Look under the hidden icons arrow if you don't see him. The pets let clicks through to your windows.

- Pick a pet to hide them, have them follow your pointer or choose an activity. Try **Ducky → Butter Knife Parade** or **Finnegan → Fan Out Fins**.
- Choose **Nap Together** for the kittens. To put one on a window, move a window above that kitten and leave room at the top of the screen. Choose **Nap on Window Above** in their menu.
- Choose **Caldas → Steal a Pointer Copy** with both kittens visible. Watch Amélia take it back. **Desktop Mischief** controls spontaneous chases. The real pointer stays yours unless you turn on **Allow Moving My Pointer**. Moving the mouse interrupts a carry.
- To switch monitors, open the menu on the display you want and choose **Move Pets to This Display**. On a display without a tray, move the pointer there and launch the app again with the keyboard to open the menu.
- Choose **Pause** to hold the current poses or **Quit The Caldas Experience** to close the app. Use **View Releases on GitHub** for manual updates. Quit before installing a newer build.

The installer adds a Start menu shortcut for your account. Remove it through **Settings → Apps → Installed apps**. For a portable copy, quit and delete the executable.

![Windows animation preview of Caldas, Amélia, Ducky and Finnegan in five poses each](../docs/windows-poses.png)

## How this version works

The app uses native transparent windows. A C++ simulation directs the pets, tracks window ledges and times jumps, naps and chases. The Windows Imaging Component decodes animation strips rendered from the original Mac models. Each running frame includes the kitten's jaw position so the arrow travels with the mouth. All artwork is inside the executable.

This first release uses pre-rendered angles. Live 3D rendering, the full Mac interaction library, cleanup tools, sound and automatic updates remain Mac features.

## Build and test

Install Visual Studio 2022 or later with Desktop development with C++ and the Windows SDK. From the repository root, run this in a Developer Command Prompt for your processor.

~~~bat
Windows\build.cmd
.build\windows\Caldas.exe
~~~

The build runs the motion tests and the app's self-test. The latter displays transparent windows briefly, draws every frame and writes a preview to `.build\windows\Windows-check.bmp`. It leaves the system pointer and preferences alone. To build the x64 installer, compile **Windows\Setup.iss** with Inno Setup 6.7 after the x64 build.

The committed art lets you build entirely on Windows. To regenerate the animation strips on a Mac with Metal and the Swift compiler, run **Windows/render.sh**. The Windows icon uses the same artwork as **Tools/Art.swift**. For a cross-build with LLVM-MinGW on your PATH, run **Windows/cross.sh** or **TARGET=aarch64 Windows/cross.sh**.
