# The Caldas Experience

Caldas and Amélia are Ragdoll kittens who explore your desktop, jump onto windows and nap by the Dock. Finnegan, a blue and red betta, swims over to see what they’re up to. Ducky, a yellow duckling with a pink-handled butter knife, sometimes gives chase. Your Mac draws all four in 3D using Swift and Metal.

<img src="docs/caldas.jpg" width="420" alt="Caldas, a cream Ragdoll kitten with blue eyes and a tilted head">

[Download for Mac](https://github.com/whoElseButUmar/the-caldas-experience/releases/latest/download/The-Caldas-Experience.dmg) · [Build from source](#build-from-source) · [Security and privacy](SECURITY.md) · [MIT license](LICENSE)

## Install

You need a Mac with Metal support and macOS 13 Ventura or newer. The disk image contains one app for Apple silicon and Intel.

**The download is ad hoc signed and has not been notarized by Apple.** macOS may block it. See [Apple’s guide to opening downloaded apps](https://support.apple.com/en-us/102445). If macOS blocks the download, you can review the source and build it locally. Leave Gatekeeper enabled.

1. Download the [illustrated installer](https://github.com/whoElseButUmar/the-caldas-experience/releases/latest/download/The-Caldas-Experience.dmg) and its [checksum](https://github.com/whoElseButUmar/the-caldas-experience/releases/latest/download/The-Caldas-Experience.dmg.sha256). To check the download, run `shasum -a 256 -c The-Caldas-Experience.dmg.sha256` in the folder containing both files.
2. Open the disk image and follow the paw prints to drag **The Caldas Experience** into **Applications**. Then eject the disk image.
3. Open the app. Look for the cat in the menu bar. Choose **Pet Size → Large** for a closer look at his face and fur.

To remove it, choose **Quit The Caldas Experience** in the cat menu and move the app to the Trash. There is no login item or permanent background service.

Try **Play with Caldas → Fish Treat** to see him lick his nose, or **Roll Over** to watch him flop onto his side. Hold Option and move the pointer slowly across his cheeks to pet him.

## Updates

Starting with 1.7.0, choose **Check for Updates…** in the cat menu. If a newer stable release is available on GitHub, choose **Install and Restart**. The app verifies the signed download, replaces the copy you opened in Applications and restarts with your settings.

For hands-free updates, turn on **Install Updates Automatically** in the same menu. It checks immediately and then once a day while the app is running. Turn it off at any time to return to manual checks. It’s off by default.

If you have 1.6.5 or earlier, install the latest DMG once to get these controls. Open the app from a writable `/Applications` or `~/Applications` folder and keep its original name. If an automatic check fails, use **Check for Updates…** to retry and see the error.

## Desktop Mischief

Open the cat menu and choose **Desktop Mischief** to play a prank now. Leave **Automatic Mischief** on and the pets occasionally surprise you during a quiet moment in free roam. Open the menu to clear a prank. Reduce Motion pauses them all.

- **Steal a Pointer Copy** lets you choose Caldas, Amélia or Ducky. Try **Kitten Chase** to watch one kitten pounce on the arrow and run. The other catches up, swipes it and races back with the first kitten in pursuit. Choosing a kitten game switches the kittens to free roam.
- **Take a Window Bite** leaves a scalloped mark and a few crumbs on an exposed window edge. The mark heals in three seconds. Your window still works as usual.
- **Sneeze Out Pointers** sends seven tiny arrows flying out of Ducky’s bill.
- **Leave Inky Paw Prints** sends Caldas or Amélia walking along the Dock. The prints fade behind them. Choosing this switches the kittens to free roam.
- **Blow a Pointer Bubble** lets Finnegan trap a little arrow in a bubble until it pops.

To let the pets carry your actual pointer, turn on **Allow Moving My Pointer**. Choose **Steal My Pointer → Kitten Chase**, move the pointer near the middle of the pets’ display and leave it still. The kittens can jump for a high catch. Move the pointer or press a mouse button to take it back. The pets use a copy if they can’t reach your pointer safely. Turn the option off to go back to copies for all three pets.

## Meet Ducky

<img src="docs/ducky.jpg" width="540" alt="Ducky tucks a pink-handled butter knife under one wing">

Ducky has a soft yellow coat, a tuft that bobs as he walks and a habit of stealing the butter knife. He picks his own games. To choose one of his 30 actions, open **Ducky** in the cat menu. Games with other pets appear when those pets are visible.

Hold **Option** and move the pointer over his head for scritches, his bill for a nibble or his belly for a tickle. Try **Quack Twice**, **Little Habits → Big Yawn** or **Games and Tricks → Catch a Pea** to see how Ducky moves his bill and tongue.

- **Little Habits** includes a feather shake, a one-wing stretch and a tiny sneeze.
- **Games and Tricks** lets him catch a pea, nudge a striped ball or race along the Dock.
- **Play with the Pointer** includes peekaboo and a short game of follow the leader.
- **With Friends** lets him lead the kittens, greet one, settle beside one for a nap or copy Finnegan’s fins. Starting a kitten game switches the kittens to Explore Freely.
- **Butter Knife Parade** gives Ducky a pink-handled butter knife and a very proud walk.
- **Chase the Kittens** sends both kittens running. If Amélia is hidden, choose **Chase Caldas** instead.
- **Chase Finnegan** sends Ducky fluttering after the fish. Finnegan darts away when Ducky gets close.
- **Ducky Sounds** turns on a quiet, locally synthesized quack. Sounds start off.

Ducky can start a chase alone, sometimes without the butter knife. Choose **Hide Ducky** to put the duckling away. To keep just Ducky, hide the kittens and Finnegan. Reduce Motion keeps Ducky still and disables the animation commands.

## Meet Amélia

<img src="docs/amelia.jpg" width="540" alt="Caldas rests his chin on Amélia’s head, with his gray tail curled around them both">

Look for the pink bow beside Amélia’s left ear. Hold Option and stroke the kitten closest to your pointer. If you had Finnegan swimming alone before updating, choose **Show Kittens** in the cat menu.

### Choose an activity

Open the cat menu and try **Together → Affection → Touch Noses**, **Together → Naps → Cuddle Up** or **Together → Play → Steal Amélia’s Bow**. The kittens walk over to each other first. A shared activity switches Movement to **Explore Freely**. Choose **Together → Stop Shared Activity** to interrupt it.

- Use **Play with Caldas** or **Play with Amélia** to give one kitten a toy, treat or trick. You can give the other kitten a different activity.
- Turn off **Together → Play Together Automatically** to let them roam separately until you choose a shared activity. The app remembers this setting.
- Window activities need an exposed ledge wide enough for both kittens. **With Finnegan** appears when the fish is visible. If the desktop is too narrow for the kittens to meet, choose a smaller **Pet Size**.
- **Join Caldas’s Nap** skips most of the wait before Amélia approaches.

[See how the kittens move and which studies informed the animation.](docs/motion.md)

Leave **Movement → Explore Freely** and **Play Together Automatically** on to see the kittens play together on their own. Either kitten can invite the other to play, cuddle or nap. Sometimes the other walks away. Each develops favorite activities and a preferred side to sleep on. Reduce Motion pauses their shared routines.

Watch for a longer nap. After Caldas has slept alone for a couple of minutes, Amélia may tiptoe over, circle him twice and lick his forehead before curling up beside him.

Choose **Hide Amélia** to go back to Caldas and Finnegan. Choose **Show Amélia** to bring her back.

## Meet Finnegan

<img src="docs/finnegan.jpg" width="540" alt="Finnegan with silver-blue scales and a flowing cobalt tail edged in red">

Try **Finnegan → Swim to the Surface**. He angles upward, fans his small fins to brake, takes one gulp and drifts away. Choose **Flare Fins** for a closer look at the red tips and the folds of his tail.

Choose **Finnegan → Visit Caldas** in the cat menu. Watch Caldas follow the fish with his eyes, tilt his head and lift a paw. If the paw comes close enough, Finnegan darts away. Try **Swim Around Caldas** while Caldas is awake.

Left alone, Finnegan cruises, hovers, takes breaks and visits Caldas. He can investigate a toy or a wet paw, startle at a sneeze or settle near the sleeping kitten. Each pet chooses what to do next based on movement, distance and what the other pet is doing.

Finnegan swims across the same desktop as Caldas. There’s no tank window. All four pets let clicks through.

Choose **Hide Kittens** and **Hide Ducky** to let Finnegan swim on his own. He still explores, rests and swims to the surface. If Amélia is already hidden, the command reads **Hide Caldas**. Choose **Hide Finnegan** to put the fish away. The app remembers these choices after you quit.

**Pet Size** scales all visible pets. With Ducky hidden, the menu calls it **Cat Size** or **Fish Size**. Reduce Motion holds Finnegan still and disables his swimming commands.

## Let Caldas explore

Caldas starts in **Movement → Explore Freely**. He walks along the Dock, stalks an imaginary target, breaks into a sprint and takes breaks to groom or play. He can hop onto a window, peer over the edge and visit a second window. When he gets tired, he comes down, yawns and curls up. He stretches when he wakes.

- Give him room above a window by dragging it down a little. He skips covered ledges and jumps down if you close the window. Smaller sizes fit in tighter spaces.
- Choose **Movement → Jump onto a Window**, **Walk Along the Dock** or **Nap by the Dock** to see one now. These commands also switch him to free roaming. If the Dock is hidden or on the side, he uses the bottom edge of the usable desktop.
- Caldas stays on one display while you work on another. Open his menu on the other display and choose **Explore Freely** to bring him there.
- Hold Option near a kitten to pet them.
- Under **Movement**, turn on **Amélia Follows Pointer**, **Caldas Follows Pointer**, or both. Each checkmark works independently. When both follow, they leave room for each other at the screen edges. The app remembers your choices.
- Choose **Explore Freely** to stop both kittens following the pointer. Starting a shared activity also turns off both checkmarks.

Reduce Motion keeps him in place in free roam and turns off automatic jumps.

## Try these gestures

These gestures work while a kitten follows your pointer. In free roam you can still pet Caldas, turn him with Option and Shift, or play with him from the menu.

| What you do | What Caldas does |
| --- | --- |
| Hold Option and move across the cat’s face | Stays put, closes its eyes and leans into the stroke. With Cat Sounds on, it purrs. |
| Hold Option and move just above its head | Looks up and reaches for your pointer. |
| Hold Option and Shift and move sideways | Turns in 3D. Move sideways for a profile view, then up to lift his chin. |
| Move slowly, then flick across the screen | Walks upright, picks up a trot and breaks into a gallop. His ears tilt back as he runs. |
| Trace a quick circle | Spins around. |
| Zigzag left and right | Alternates paws. |
| Scroll | Looks up or down. |
| Press and hold, then release | Crouches, wiggles and springs forward. Drag before releasing for a pounce. |
| Leave the pointer still | Sniffs, listens and slow-blinks. Caldas may try an antic, wash, knead or shake out his fur. Eventually he curls up for a nap. |
| Move after a nap | Wakes and stretches. Fast movement cuts the stretch short. |

Caldas lets clicks and drags reach the app underneath. Try click gestures on an empty part of the desktop.

## Kitten Antics

The cat menu has 32 animations under **Kitten Antics**. You can choose one or wait for Caldas to try one during a pause. In Follow Pointer mode, moving again interrupts a spontaneous antic. A trick you choose plays through unless you select **Stop Playing** or another trick. Reduce Motion turns off antics.

| Menu | Try it |
| --- | --- |
| Mischief → Bite the Pointer | Move the pointer toward the middle of the screen so he has room to catch it. A quick flick and a pause can also prompt a bite. |
| Mischief → Scratch the Screen | His paws leave two sets of claw marks on the screen. Scrolling can prompt this one. |
| Mischief → Potty Break | He squats, leaves a tiny smiling pile and kicks his back paws. He waits at least four minutes before doing this on his own again. |
| Grooming → Wash Between His Legs | He lifts one back paw and bends down to wash. |
| Playtime → Bunny Kicks | He rolls over and kicks with alternating back feet. |
| Quiet Moments → Dream of Running | His ears twitch and his front paws paddle in his sleep. |

## Clean up after Caldas

Hover over a mess to see what to do. Hold **Option (⌥)** and move the pointer. You don’t need to click. Clicking still goes through to the app underneath.

| What he leaves | How to clean it up |
| --- | --- |
| Scratches | Wipe the cloth up and down both sets of claw marks. |
| Poop | Move the shovel over the pile, then carry it to the bucket. Keep holding Option until you reach the bucket. |
| Drops from Shake a Wet Paw | Dab each drop with the sponge. |
| Dirt from Dig a Hole | Push each mound back into the hole with the shovel. |
| Fish Treat crumbs | Sweep the brush toward the dustpan. |
| Loose yarn | Trace a circle around the ball to wind the yarn. |

Marks stay where he left them, even when he walks away. Hiding Caldas hides the marks until he returns. Use **Clean Up Everything** in the cat menu to clear them all. Quitting also clears them.

Each mark uses a small transparent window that redraws only when needed. Once there are 12 marks, Caldas sticks to tidier antics on his own. You can still choose any trick from the menu. After 24 marks, each new one replaces the oldest.

<img src="docs/cleanup.jpg" width="480" alt="Cloth, shovel, bucket, sponge, soil, broom, dustpan and yarn">

## Play with Caldas

Choose **Play with Caldas** from the menu bar. The four toys run for 12 seconds each. Hold Option to keep Caldas in place and move the feather, butterfly or laser around the cat. Moving sideways nudges the ball of yarn. Choose **Stop Playing** to stop early.

The pets stay visible while you browse the cat menu. Reopening the app uses the running session. If you chose **Hide All Pets**, reopening brings back the pets you had on screen. Pets you hid individually stay hidden.

Cat Sounds defaults to off. It adds a purr during petting and a short chirrup for double-clicks, high fives and treats.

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

Packaging requires Python 3.9 or later. The first run downloads the tools listed in `Tools/Installer/requirements.txt` and checks their hashes. These tools stay in `.build/installer-env`. The finished disk image and checksum are in `.build`. See [Publishing updates](SECURITY.md#publishing-updates) for the release steps.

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
