# Behind the whiskers

[Home](../README.md) · [Animation notes](motion.md) · [Build and test](#build-from-source) · [Resource use](#resource-use)

## How it works

Swift creates the kitten and toys in memory. Metal draws them on a transparent panel. At full detail, the renderer bends 260,334 strands across the kitten and yarn, draws reflections on the eyes and moves the eyelids independently of the pupils. The tail bends through 16 linked sections. The model uses no downloaded assets, photos or third-party libraries.

Finnegan’s body bends into each turn. His small paired fins paddle as he hovers, while his tail beats harder as he accelerates. The model draws individual scale highlights and ripples along the fin rays. The motion takes cues from [a fish veterinarian’s observations of bettas at rest and in motion](https://cafishvet.com/betta/give-your-betta-a-break/). Finnegan also visits the surface sooner after prolonged activity. This draws on [research into air breathing in displaying bettas](https://pubmed.ncbi.nlm.nih.gov/23178457/). His breathing and swimming intervals are tuned for the desktop. The backgrounds appear only in the previews.

Each leg has one continuous surface. The fur follows the bend from shoulder to wrist and from hip to ankle. The lower jaw pivots when Caldas opens his mouth. His tongue cups during a yawn and curls over his nose after a treat. When he washes, the tip follows the position of his raised paw.

Springs give the ears, neck and lifted paws a little extra movement. His tail extends as he jumps. His front paws land first, then his hind legs bend to absorb the impact. The poses guide these movements, so Caldas keeps his balance.

At a walk, the shoulder blades slide under the coat and the hind paws land close to the tracks of the front paws. Caldas trots on diagonal pairs of paws. When he gallops, he lowers his tail, rounds his back to bring his legs together and stretches forward as he pushes off. The fur hangs longer over the belly and back legs and shifts as he lands.

The movement references include [eight-week-old Ragdolls at play](https://www.youtube.com/watch?v=I9VXaOzgw18&t=153s) for paw placement and tail movement, [Bowie in slow motion](https://www.youtube.com/watch?v=uHHw-m6kBxE) for weight shifts and [a study of feline hip and knee movement](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0197837) for joint motion. The stride lengths and timing are hand-tuned for this model.

The pets check visible window positions to find ledges and window edges. They react to pointer position, button state and modifier keys locally. Only Follow Pointer uses scroll distances. During a real pointer heist the app checks how recently you typed or scrolled. It does not save pointer activity or contact a server. It pauses on display sleep. Reduce Motion simplifies the poses.

## Build from source

Install Apple’s Command Line Tools with Swift 5.9 or newer. From a reviewed copy of the release source, run the following on a Metal-capable Mac.

```sh
./build.sh
open ".build/The Caldas Experience.app"
```

The script compiles both architectures, renders the icon, enables App Sandbox for the pets and the hardened runtime for both the pets and updater, and signs the app locally. No third-party packages are required. The SwiftPM executable is for development and does not apply the app bundle’s sandbox settings.

| Command | What it does |
| --- | --- |
| `./check.sh` | Checks kitten handoffs, pointer flights and interruptions, click-through prank panels, 30 Ducky actions, planted feet, 39 shared kitten routines, fish encounters, window jumps, naps, motion, geometry, audio, gestures, panel lifetimes, menu visibility, duplicate launches, update handoff and tail stability. Use a logged-in Mac desktop. |
| `./audit.sh` | Runs those checks under Address Sanitizer to catch invalid memory access. |
| `./render-check.sh` | Checks framing, face and jaw movement, and pixel differences from full detail at each size. |
| `./duck-review.sh` | Renders six poses per action to `.build/ducky-*.png` and checks sampled frames for clipping at the edges. |
| `./detail-check.sh` | Alternates size-based and full-detail renders of the same poses. Reports median and 95th percentile GPU times per pet after warmup. |
| `./benchmark.sh` | Measures Caldas’s GPU time at 1216 × 672 after a warmup. It excludes CPU work and desktop compositing. |
| `./preview.sh` | Renders a silent 32-second movie and a slow-motion gait study in `.build`. The studio background appears only in the preview. |
| `./preview.sh .build/Couple.mp4 --kittens` | Renders a short selection of shared routines and two stills. The movie skips the wait before Amélia joins Caldas. |
| `./preview.sh .build/Activities.mp4 --review` | Films all 39 shared activities from approach through exit. The chapter list and joint positions go in `.build/Activities/`. |
| `./preview.sh .build/Kitten-Chase.mp4 --heist` | Shows Amélia catching a simulated pointer and Caldas stealing it from her. |
| `./preview.sh .build/Mischief.mp4 --mischief` | Shows the pointer heist, window bite and sneeze using a simulated desktop. |
| `./preview.sh .build/Ducky.mp4 --ducky` | Renders Ducky’s portrait and a silent movie with both chases. |
| `./preview.sh .build/Ducky-Close-Up.mp4 --bill` | Shows the bill and tongue during quacks, nibbles, a sneeze, two pea catches and a yawn. |
| `./package.sh` | Rebuilds the app, creates the illustrated installer and verifies its contents, Finder layout and checksum. |

Packaging requires Python 3.9 or later. The first run downloads the tools listed in `Tools/Installer/requirements.txt` and checks their hashes. These tools stay in `.build/installer-env`. The finished disk image and checksum are in `.build`. See [Publishing updates](../SECURITY.md#publishing-updates) for the release steps.

## Resource use

**Pet Size** adjusts all four pets automatically. At smaller sizes the renderer keeps a stable subset of the coat, adjusts hair width and simplifies short curves. Finnegan keeps more detail across the folds of his fins than along each ray. The eyes and mouth have their own meshes. Ducky keeps the same feather roots as he changes size, from 14,500 strands at Tiny to 78,000 at Large.

| Size | Caldas’s fur triangles | Finnegan’s total triangles | Ducky’s total triangles |
| --- | ---: | ---: | ---: |
| Tiny | 390,501 | 7,808 | 25,830 |
| Small | 585,753 | 12,320 | 42,510 |
| Medium | 1,138,965 | 18,304 | 67,278 |
| Large | 1,301,670 | 27,840 | 110,450 |

The renderer batches strand geometry and skips shading hidden strands. It draws up to 60 frames per second during play and about eight when Caldas sleeps. Low Power Mode or serious thermal pressure lowers the active cap to 30. Finnegan has a separate transparent panel. It redraws at about 30 frames per second during a swim and 15 during a rest. The kittens share the same 3D model and renderer. Hiding Amélia releases her panel. Hiding both kittens also releases their renderer. When Finnegan swims alone, the app also stops checking for windows to jump onto and listening for scroll events. Hiding all four pets stops the timer and removes the scroll monitor. Display sleep pauses all four pets. Ducky uses a separate panel that redraws up to 30 times per second during play and about eight times per second during naps.

If performance drops, try **Pet Size → Tiny** or hide Amélia from the menu bar. For bug reports, include your Mac model, macOS version, app version and the steps that trigger the problem. Keep private desktop content out of screenshots.
