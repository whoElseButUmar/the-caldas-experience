<p align="center">
  <a href="https://the-caldas-experience.umaraderkaoui.workers.dev/"><img src="docs/caldas-and-friends.jpg" width="100%" alt="The Caldas Experience — Desktop pets for Mac and Windows. Finnegan swims above Caldas, Ducky and Amélia in a sunny meadow."></a>
</p>

<p align="center">
  <strong>Two kittens, a betta fish and a duckling who found the butter knife.</strong><br>
  They live on your desktop. Your windows double as nap spots.
</p>

<p align="center">
  <a href="https://github.com/whoElseButUmar/the-caldas-experience/releases/latest/download/The-Caldas-Experience.dmg"><img src="docs/download-mac.png" alt="Download for Mac (.dmg)" width="282"></a><br>
  macOS 13 or later · Apple silicon &amp; Intel<br><br>
  <a href="https://github.com/whoElseButUmar/the-caldas-experience/releases/download/windows-v2.1.0/The-Caldas-Experience-Setup-x64.exe"><strong>Download for Windows (.exe)</strong></a> ·
  <a href="Windows/README.md">Arm64, portable builds and Windows guide</a><br>
  Windows 10 &amp; 11 · Free &amp; open source
</p>

<p align="center">
  <a href="https://the-caldas-experience.umaraderkaoui.workers.dev/">Visit the meadow</a> ·
  <a href="#install">Install</a> ·
  <a href="docs/pet-guide.md">Pet guide</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="https://github.com/whoElseButUmar/the-caldas-experience/releases/latest">Release notes</a>
</p>

## Meet the four

Pick a photo to watch a short clip. On your Mac, the pets wander right over your windows and let your clicks pass through.

<p align="center">
  <a href="https://the-caldas-experience.umaraderkaoui.workers.dev/clips/caldas.mp4"><img src="docs/watch-caldas.png" width="46%" alt="Watch Caldas, the blue-eyed Ragdoll kitten"></a>
  <a href="https://the-caldas-experience.umaraderkaoui.workers.dev/clips/amelia.mp4"><img src="docs/watch-amelia.png" width="46%" alt="Watch Amélia curl up under Caldas’s chin"></a><br>
  <a href="https://the-caldas-experience.umaraderkaoui.workers.dev/clips/finnegan.mp4"><img src="docs/watch-finnegan.png" width="46%" alt="Watch Finnegan swim with his red and blue fins spread wide"></a>
  <a href="https://the-caldas-experience.umaraderkaoui.workers.dev/clips/ducky.mp4"><img src="docs/watch-ducky.png" width="46%" alt="Watch Ducky parade around with his pink-handled butter knife"></a>
</p>

**[Caldas](docs/pet-guide.md#let-caldas-explore)** likes the view from the top of a window. Drag one down a little to leave him room to jump.

**[Amélia](docs/pet-guide.md#meet-amélia)** sometimes waits until Caldas falls asleep, circles him twice, licks his forehead and curls up beside him.

**[Finnegan](docs/pet-guide.md#meet-finnegan)** will swim right up to a kitten. Watch how quickly he changes his mind when a paw goes up.

**[Ducky](docs/pet-guide.md#meet-ducky)** can sneeze seven tiny mouse pointers across your screen. Nobody knows where he keeps them.

## Install

**Windows** · [Install the pets or download the portable version](Windows/README.md). Click the cat near the clock and try **Together → Naps → Cuddle Up**. All four pets render in real time with Direct3D 11 and use the Mac animation and behavior code. The Windows downloads are unsigned, so you may see an unknown publisher warning.

### Mac

You’ll need a Mac with Metal support running macOS 13 Ventura or later.

**Apple hasn’t notarized this app.** The download is ad hoc signed, so macOS may block it. Keep Gatekeeper enabled. See [Apple’s guide to opening downloaded apps](https://support.apple.com/en-us/102445) or [build from source](#build-from-source).

1. Download the [illustrated installer](https://github.com/whoElseButUmar/the-caldas-experience/releases/latest/download/The-Caldas-Experience.dmg). To check it before opening, see the verification steps below.
2. Open the disk image. Follow the paw prints and drag **The Caldas Experience** into **Applications**. Eject the disk image.
3. Open the app from **Applications**. Look for the little cat in your menu bar.

**Your first head scratch** · Hold <kbd>⌥ Option</kbd> and slowly move your pointer across a kitten’s cheeks. Try the same thing on Ducky’s bill for a nibble.

<details>
<summary>Verify the download</summary>

Save the [checksum](https://github.com/whoElseButUmar/the-caldas-experience/releases/latest/download/The-Caldas-Experience.dmg.sha256) beside the installer. Run this in Terminal from that folder and look for `OK`.

```sh
shasum -a 256 -c The-Caldas-Experience.dmg.sha256
```

</details>

## Living with the pets on Mac

- **Plan a nap.** Choose **Together → Naps → Cuddle Up** or let the kittens [choose their own activities](docs/pet-guide.md#choose-an-activity).
- **Start a chase.** Try **Desktop Mischief → Steal a Pointer Copy → Kitten Chase**. The kittens chase a copy unless you turn on **Allow Moving My Pointer**. Move your mouse to take it back.
- **Clean up the evidence.** Hold <kbd>⌥ Option</kbd> over a scratch and wipe it with the cloth. There’s [a tool for every mess](docs/pet-guide.md#clean-up-after-caldas).
- **Keep just your favorites.** Hide individual pets in the cat menu. The app remembers who stayed.

The pets use window positions and pointer movement to get around. They don’t capture your screen, read your clipboard or collect analytics. [Security and privacy](SECURITY.md)

## Windows updates

From 2.1.0, open the cat near the clock and choose **Install Updates Automatically**. The app checks daily while open and restarts after a verified update. For a one-time check, choose **Check for Updates…**. [Windows update instructions](Windows/README.md#updates)

## Mac updates

Choose **Check for Updates…** in the cat menu, then **Install and Restart**. [Automatic updates](docs/pet-guide.md#updates) are optional and off by default.

To uninstall, choose **Quit The Caldas Experience** and move the app to the Trash.

## Build from source

For Windows, see the [Visual Studio build instructions](Windows/README.md#build-and-test).

Install Apple’s Command Line Tools with Swift 5.9 or later. From a reviewed copy of the source, run the following on your Mac.

```sh
./build.sh
open ".build/The Caldas Experience.app"
```

Swift builds the pets in memory and Metal draws them, down to the little folds in Finnegan’s fins. The app build needs no third-party packages.

[Build and test guide](docs/development.md#build-from-source) · [How the kittens move](docs/motion.md) · [Resource use](docs/development.md#resource-use) · [MIT license](LICENSE)
