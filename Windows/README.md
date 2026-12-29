# The Caldas Experience for Windows

Caldas, Amélia, Ducky and Finnegan move around your desktop in real time. Open the cat icon near the clock to choose an activity. Look under the hidden icons arrow if you don't see it.

| Your PC | Windows 2.4.0 |
| --- | --- |
| Intel or AMD, Windows 10 or 11 | [Install for x64](https://github.com/whoElseButUmar/the-caldas-experience/releases/download/windows-v2.4.0/The-Caldas-Experience-Setup-x64.exe) or [download the portable x64 ZIP](https://github.com/whoElseButUmar/the-caldas-experience/releases/download/windows-v2.4.0/The-Caldas-Experience-x64.zip) |
| Arm, including Snapdragon, Windows 11 | [Install for Arm64](https://github.com/whoElseButUmar/the-caldas-experience/releases/download/windows-v2.4.0/The-Caldas-Experience-Setup-arm64.exe) or [download the portable Arm64 ZIP](https://github.com/whoElseButUmar/the-caldas-experience/releases/download/windows-v2.4.0/The-Caldas-Experience-arm64.zip) |

Check **Settings → System → About → System type** if you're unsure. Both installers work offline and add a Start menu shortcut for your account. They don’t need administrator access or start the pets when you sign in.

For a ZIP, choose **Extract All** and open **Caldas.exe** inside the extracted folder. Keep the DLL files beside it. Both formats include the Swift runtime.

Windows may show an unknown publisher warning because the files are unsigned. Keep Windows security protections enabled. You can [check the SHA-256 hashes](https://github.com/whoElseButUmar/the-caldas-experience/releases/download/windows-v2.4.0/SHA256SUMS.txt) or build from source.

![The Windows installer with all four pets and the Install and Cancel buttons](../docs/windows-setup.png)

## Try it

- **Together → Naps → Cuddle Up** brings the kittens together. You can pick from all 39 routines or let them choose. A window nap needs a visible top edge with room above it.
- **Caldas** and **Amélia** each have their own **Movement**, **Play** and **Kitten Antics** menus. Turn on **Follow My Pointer** for either or both. Hold **Alt** to pet a kitten. Add **Shift** and move sideways to turn the kitten. Scroll while following to change where the kitten looks.
- Try **Ducky → Butter Knife Parade** or **Finnegan → Feed a Pellet**. [Finnegan’s games](../docs/pet-guide.md#meet-finnegan) include pointer kisses, bubble blowing and a dance with Ducky. Hold **Alt** over Ducky's head, bill or belly for different reactions. You can turn on purring, chirrups and quacks under **Sounds**.
- Choose **Desktop Mischief → Take a Window Bite**. Hover over Ducky to get the piece back. Try **Steal a Pointer Copy → Finnegan** to chase a fish instead.
- **Desktop Mischief → Steal a Pointer Copy → Kitten Chase** starts a chase. The real pointer stays under your control unless you turn on **Allow Moving My Pointer**. Move the mouse to interrupt a carry. The pets let clicks reach your windows.
- Hold **Alt** over a mess to clean it. Wipe both sets of scratches, scoop into the bucket, dab water drops, push soil back into the hole, sweep crumbs or circle the yarn. **Clean Up Everything** removes all marks.
- Use **Pet Size** to change the scale or **Move Pets to This Display** to switch monitors. To open the menu on another display, put the pointer there and launch the app again with the keyboard.

![Caldas and Amélia in Cuddle Up, drawn on Windows](../docs/windows-cuddle.png)

## Updates

Version 2.1.0 added the updater. If you have 2.0.0 or earlier, quit the pets and install the current version once. If you use a portable copy, extract the new ZIP into a writable folder and launch the new **Caldas.exe**.

Automatic updates are off by default. Turn on **Install Updates Automatically** in the tray menu for an immediate check and daily checks while the app is running. When an update is available, the pets download the matching Windows release, verify it and restart in place with your settings.

For a one-time check, choose **Check for Updates…** and then **Install and Restart** or **Later**. Use a manual check to see any connection errors. Keep **Caldas.exe** under its original name in a folder your account can write to. **View Releases on GitHub** opens the download page.

Uninstall through **Settings → Apps → Installed apps** or delete the extracted folder for a portable build.

![Five Windows renders of each pet](../docs/windows-poses.png)

## Privacy

The pets use window edges and pointer movement locally. Only **Take a Window Bite** copies a small image of a visible window edge. The app keeps it in memory during the chase and never saves or sends it. Automatic bites are off by default. The app never reads your clipboard or sends usage reports. If you ask for updates, GitHub receives a download request, including your IP address. [What the pets can access and save](../SECURITY.md#windows)

## How it works

Windows compiles the same Swift model, skeleton, animation and behavior sources as the Mac app. The build translates the Metal shaders into HLSL for Direct3D 11. Both kittens share a depth buffer during close poses. The renderer changes fur, feather and fin detail with size, reuses the geometry between frames and slows down for sleeping pets.

The app uses transparent Win32 windows and draws cleanup tools and prank effects with GDI+. A GPU supporting Direct3D feature level 11.0 is recommended. Windows' software renderer can run the app at lower detail and frame rates. Turning off Windows animation effects limits movement.

## Build and test

Install Visual Studio 2022 with Desktop development with C++, a Windows SDK with FXC, [Swift 6.3.2 for Windows](https://www.swift.org/install/windows/manual/), Python 3.10 or later and PowerShell 7. Use a Developer Command Prompt matching your processor. Run the following commands from the repository root.

```bat
Windows\build.cmd
.build\windows\Caldas.exe
```

The build uses the Windows .NET Framework compiler for the embedded update helper. It checks signature verification, wrong-architecture downloads, unsafe ZIP paths, locked files and rollback. It also runs the desktop self-test, which writes `Windows-check.bmp` and `Cuddle.bmp` to `.build\windows`. The test also steps through the activity commands, checks pose values and exercises the cleanup and mischief overlays. On a Mac, `Windows/check.sh` tests the Windows simulation bridge without Direct3D.

The [Windows workflow](../.github/workflows/windows.yml) builds and tests both architectures, extracts the portable downloads and checks duplicate launch and shutdown. It builds both installers with Inno Setup 6. Each Windows runner checks cancellation, compares installed files against the portable ZIP, opens the pets and verifies that uninstall leaves unrelated files alone.
