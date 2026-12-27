# The Caldas Experience

Meet Pipkin, a 3D Ragdoll kitten who follows your pointer, naps on your desktop and occasionally leaves a mess. Everything from his coat to his purr is generated on your Mac with Swift and Metal.

<img src="docs/pipkin.jpg" width="420" alt="Pipkin, a cream Ragdoll kitten with blue eyes and a tilted head">

[Download for Mac](https://github.com/whoElseButUmar/the-caldas-experience/releases/latest) · [Build from source](#build-from-source) · [Security and privacy](SECURITY.md) · [MIT license](LICENSE)

## Install

You need a Mac with Metal support and macOS 13 Ventura or newer. The disk image contains one app for Apple silicon and Intel.

**The download is ad hoc signed and has not been notarized by Apple.** macOS may block it. See [Apple’s guide to opening downloaded apps](https://support.apple.com/en-us/102445). If macOS blocks the download, you can review the source and build it locally. Leave Gatekeeper enabled.

1. Download the universal DMG and `SHA256SUMS` from the same release. To check the download, run `shasum -a 256 -c SHA256SUMS` in the folder containing both files.
2. Open the disk image, drag **The Caldas Experience** into **Applications** and eject the disk image.
3. Open the app. Look for the cat in the menu bar. Choose **Cat Size → Large** for a closer look at his face and fur.

To remove it, choose **Quit The Caldas Experience** in the cat menu and move the app to the Trash. There is no background helper or login item.

Try **Play with Pipkin → Fish Treat** to see him lick his nose, or **Roll Over** to watch him flop onto his side. Hold Option and move the pointer slowly across his cheeks to pet him.

## Try these gestures

| What you do | What Pipkin does |
| --- | --- |
| Hold Option and move across the cat’s face | Stays put, closes its eyes and leans into the stroke. With Cat Sounds on, it purrs. |
| Hold Option and move just above its head | Looks up and reaches for your pointer. |
| Hold Option and Shift and move sideways | Turns in 3D. Move sideways for a profile view, then up to lift his chin. |
| Move slowly, then flick across the screen | Walks upright, picks up a trot and breaks into a gallop. His ears tilt back as he runs. |
| Trace a quick circle | Spins around. |
| Zigzag left and right | Alternates paws. |
| Scroll | Looks up or down. |
| Press and hold, then release | Crouches, wiggles and springs forward. Drag before releasing for a pounce. |
| Leave the pointer still | Sniffs, listens and slow-blinks. Pipkin may try an antic, wash, knead or shake out his fur. Eventually he curls up for a nap. |
| Move after a nap | Wakes and stretches. Fast movement cuts the stretch short. |

Pipkin lets clicks and drags reach the app underneath. Use the pond or an empty area for click gestures. The desktop keeps the macOS pointer. The pond uses a brown dot.

## Kitten Antics

The cat menu has 32 animations under **Kitten Antics**. You can choose one or wait for Pipkin to try one during a pause. Moving again interrupts a spontaneous antic. A trick you choose plays through unless you select **Back to Following** or another trick. Reduce Motion turns off antics.

| Menu | Try it |
| --- | --- |
| Mischief → Bite the Pointer | Move the pointer toward the middle of the screen so he has room to catch it. A quick flick and a pause can also prompt a bite. |
| Mischief → Scratch the Screen | His paws leave two sets of claw marks on the screen. Scrolling can prompt this one. |
| Mischief → Potty Break | He squats, leaves a tiny smiling pile and kicks his back paws. He waits at least four minutes before doing this on his own again. |
| Grooming → Wash Between His Legs | He lifts one back paw and bends down to wash. |
| Playtime → Bunny Kicks | He rolls over and kicks with alternating back feet. |
| Quiet Moments → Dream of Running | His ears twitch and his front paws paddle in his sleep. |

## Clean up after Pipkin

Hover over a mess to see what to do. Hold **Option (⌥)** and move the pointer. You don’t need to click. Clicking still goes through to the app underneath.

| What he leaves | How to clean it up |
| --- | --- |
| Scratches | Wipe the cloth up and down both sets of claw marks. |
| Poop | Move the shovel over the pile, then carry it to the bucket. Keep holding Option until you reach the bucket. |
| Drops from Shake a Wet Paw | Dab each drop with the sponge. |
| Dirt from Dig a Hole | Push each mound back into the hole with the shovel. |
| Fish Treat crumbs | Sweep the brush toward the dustpan. |
| Loose yarn | Trace a circle around the ball to wind the yarn. |

Marks stay where he left them, even when he walks away. Hiding Pipkin hides the marks until he returns. Use **Clean Up Everything** in the cat menu to clear them all. Quitting also clears them.

Each mark uses a small transparent window that redraws only when needed. Once there are 12 marks, Pipkin sticks to tidier antics on his own. You can still choose any trick from the menu. After 24 marks, each new one replaces the oldest.

<img src="docs/cleanup.jpg" width="480" alt="Cloth, shovel, bucket, sponge, soil, broom, dustpan and yarn">

## Play with Pipkin

Choose **Play with Pipkin** from the menu bar. The four toys run for 12 seconds each. Hold Option to keep Pipkin in place and move the feather, butterfly or laser around the cat. Moving sideways nudges the ball of yarn. Choose **Back to Following** to stop early.

In **Open Pond**, click the water or press Space to cycle through all 11 actions. Click a fish to offer a treat. Double-click for a jump. Escape or Command-W closes the pond. Opening the app again while it runs brings the pond back.

| Pond key | Action |
| --- | --- |
| 1 | Yarn ball |
| 2 | Butterfly |
| 3 | Feather |
| 4 | Laser dot |
| 5 | Fish treat |
| 6 | Chin scratches |
| 7 | High five |
| 8 | Roll over |
| 9 | Stand up |
| 0 | Back to following |

Spring Up and Take a Nap are also available from the menu or through Space. Cat Sounds defaults to off. It adds a purr during petting and a short chirrup for double-clicks, high fives and treats.

## How it works

Swift creates the kitten and toys in memory. Metal draws them on a transparent panel. The renderer bends 260,334 strands across the kitten and yarn, draws reflections on the eyes and moves the eyelids independently of the pupils. The tail bends through 16 linked sections. The model uses no downloaded assets, photos or third-party libraries.

Each leg has one continuous surface. The fur follows the bend from shoulder to wrist and from hip to ankle. The lower jaw pivots when Pipkin opens his mouth. His tongue curls toward his nose for a lick and reaches down when he washes.

Springs give the ears, neck and lifted paws a little extra movement. His shoulders dip on landing, and the tail follows a turn before settling. The poses guide these movements, so Pipkin keeps his balance.

At a walk, the shoulder blades slide under the coat and the hind paws land close to the tracks of the front paws. Pipkin trots on diagonal pairs of paws. When he gallops, he lowers his tail, rounds his back to bring his legs together and stretches forward as he pushes off. The fur hangs longer over the belly and back legs and shifts as he lands.

The movement references include [eight-week-old Ragdolls at play](https://www.youtube.com/watch?v=I9VXaOzgw18&t=153s) for paw placement and tail movement, [Bowie in slow motion](https://www.youtube.com/watch?v=uHHw-m6kBxE) for weight shifts and [a study of feline hip and knee movement](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0197837) for joint motion. The stride lengths and timing are hand-tuned for this model.

Pipkin reads pointer position, button state, scroll movement and modifier keys locally. It does not save pointer activity or contact a server. It pauses on display sleep. Reduce Motion simplifies the poses and freezes the fish.

## Build from source

Install Apple’s Command Line Tools with Swift 5.9 or newer. From a reviewed copy of the release source, run the following on a Metal-capable Mac.

```sh
./build.sh
open ".build/The Caldas Experience.app"
```

The script compiles both architectures, renders the icon, enables App Sandbox and the hardened runtime, and signs the app locally. No third-party packages are required. The SwiftPM executable is for development and does not apply the app bundle’s sandbox settings.

| Command | What it does |
| --- | --- |
| `./check.sh` | Checks motion, geometry, audio, gestures, panel lifetimes and tail stability. Use a logged-in Mac desktop. |
| `./audit.sh` | Runs those checks under Address Sanitizer to catch invalid memory access. |
| `./render-check.sh` | Renders test poses and checks framing and facial details. |
| `./benchmark.sh` | Measures GPU time at 1216 × 672 after a warmup. It excludes CPU work and desktop compositing. |
| `./preview.sh` | Renders a silent 32-second movie and a slow-motion gait study in `.build`. The studio background appears only in the preview. |
| `./package.sh` | Rebuilds the app and creates a read-only disk image and SHA-256 checksum in `.build`. |

## Resource use

The renderer batches strand geometry and skips shading hidden strands. It draws up to 60 frames per second during play and about eight when Pipkin sleeps. Low Power Mode or serious thermal pressure lowers the active cap to 30. Hiding Pipkin stops the animation timer and removes the scroll monitor. Display sleep pauses the companion too.

If performance drops, try **Cat Size → Tiny** or hide Pipkin from the menu bar. For bug reports, include your Mac model, macOS version, app version and the steps that trigger the problem. Keep private desktop content out of screenshots.
