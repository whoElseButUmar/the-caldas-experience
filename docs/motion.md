# How Caldas and Amélia move

The app calculates poses in Swift and draws them in Metal. The studies below informed the movements. Most measured adult cats, often walking in a straight line. The kittens’ proportions, turning speeds, distances and play timing are animation choices. The app uses no recorded motion or downloaded models.

## Interrupt a gesture

Ask for a high five and switch to a roll while the paw is up. The paw carries its speed into the new gesture. The head responds faster than the chest, and the shoulders settle as the paw comes down. If you change direction with the pointer, the kittens slow down before they head back. A change of activity during a jump leaves time to land.

Ducky’s head and wings settle separately. His feet drive the sway of his body as he waddles and turns. Finnegan slows his fins and breathing as he comes to rest. When he starts swimming again halfway through a gulp, his mouth finishes closing gradually.

Run `./check.sh` to exercise these transitions. [TransitionChecks.swift](../Tools/TransitionChecks.swift) interrupts gestures at 15, 30, 60 and 120 updates per second. It checks the first step after the switch and gives the pets time to settle.

## Watch the feet

During a walk, each paw spends part of the stride supporting the body and the rest swinging forward. [Stabilization of cat paw trajectory during locomotion](https://pmc.ncbi.nlm.nih.gov/articles/PMC4137248/) reported about 64% contact for the front paws and 60% for the hind paws on level ground. Those fractions set the walking rhythm in [Rig.swift](../Sources/Caldas/Rig.swift). A [review of ground forces in cats](https://pubmed.ncbi.nlm.nih.gov/26118478/) found a higher peak vertical force on the front limbs. Look for the chest to settle as a front paw takes weight.

Both kittens shorten the time each paw stays down as they accelerate. Work on [speed and coordination](https://pubmed.ncbi.nlm.nih.gov/24523521/) and [how kittens learn to walk](https://pubmed.ncbi.nlm.nih.gov/7589328/) informed the transitions. Amélia takes more steps to cover the same distance at walking speed because her body is smaller.

[Motion.swift](../Sources/Caldas/Motion.swift) remembers the ground position of each supporting paw during straight travel. It compensates for changes in stride length until the paw lifts, the kitten turns or the correction reaches the joint’s limit. This follows the idea behind [Footskate Cleanup for Motion Capture Editing](https://graphics.cs.wisc.edu/Papers/2002/KSG02/). During shared activities, the app also tracks each supporting paw across turns. When the kitten rotates too far to keep a paw planted, it lifts that paw and sets it down again.

## Watch the eyes and ears

The head sways once per walking stride and nods twice. See [Head movement during walking in the cat](https://pubmed.ncbi.nlm.nih.gov/27339731/). Eye movements include short glances aligned with the steps. The timing draws on [gaze coordination with strides](https://pubmed.ncbi.nlm.nih.gov/31460673/) and [gaze shifts and fixations during walking](https://pubmed.ncbi.nlm.nih.gov/24973656/).

## Watch the other kitten

Try **Together → Affection → Touch Noses**. One kitten can approach while the other waits. The ears orient toward the partner and the tail can rise with a hooked tip. See [the social function of a raised tail](https://pubmed.ncbi.nlm.nih.gov/18930121/) and [ear and tail signals during encounters](https://pmc.ncbi.nlm.nih.gov/articles/PMC8469685/). [Company.swift](../Sources/Caldas/Company.swift) uses both head positions after the movement settles for each frame. The nose target uses the same surface and muzzle shape as the visible model.

In **Groom Ears**, one kitten lowers its head before the other starts licking. They can pause and swap roles. [Van den Bos’s observations of grooming](https://gwern.net/doc/cat/psychology/1998-vandenbos.pdf) describe the preference for the head and neck. In **Wrestle**, one leads, both pause and the other can take a turn. [A study of 105 cat encounters](https://www.nature.com/articles/s41598-022-26121-1) associated reciprocal wrestling with play. The app’s tag game also gives the follower a turn leading.

The kittens slow down and turn their shoulders before meeting. During a crossing, the app checks the distance between their heads, chests and hips. When two body parts get too close, it separates the kittens in depth. It allows closer contact under Caldas’s chin in **Cuddle Up**. The kittens can stay seated when an activity ends and turn back to the desktop at different times.

## Check a change

Run `./check.sh` on a logged-in Mac to check foot placement, all shared activities and interruptions. The nose check samples a vertex from the finished face and compares the two nose tips during the greeting. Run `./render-check.sh` to check the drawing edges and `./preview.sh .build/Kittens.mp4 --kittens` to inspect selected scenes. These checks cover specific poses and conditions. Fur can still overlap and the app does not simulate every collision.


To review the whole set, run `./preview.sh .build/Activities.mp4 --review`. The preview runs the simulation at 60 updates per second and records 15 frames per second. Each chapter starts from the same desktop setup and includes two seconds after the activity. The kittens can take different roles on different runs.

In `.build/Activities/frames.txt`, each row gives the first frame, the frame after the last one and the activity name. Frame and file numbers start at zero. The numbered files record one row per video frame. Each row starts with time in the activity and the lap count, followed by Caldas’s measurements and then Amélia’s. For each kitten the first six values give the foot position on the desktop (x and y), heading in radians, running weight, lying weight and sitting weight. The remaining values give x, y and z for the head, chest, hips, front paws and hind paws, left before right. One position unit equals 40 points at the preview scale.
