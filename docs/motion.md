# How Caldas and Amélia move

The app calculates poses in Swift and draws them in Metal. The studies below informed the movements. Most measured adult cats, often walking in a straight line. The kittens’ proportions, turning speeds, distances and play timing are animation choices. The app uses no recorded motion or downloaded models.

## Watch the feet

During a walk, each paw spends part of the stride supporting the body and the rest swinging forward. [Stabilization of cat paw trajectory during locomotion](https://pmc.ncbi.nlm.nih.gov/articles/PMC4137248/) reported about 64% contact for the front paws and 60% for the hind paws on level ground. Those fractions set the walking rhythm in [Rig.swift](../Sources/Caldas/Rig.swift). A [review of ground forces in cats](https://pubmed.ncbi.nlm.nih.gov/26118478/) found a higher peak vertical force on the front limbs. Look for the chest to settle as a front paw takes weight.

Both kittens shorten the time each paw stays down as they accelerate. Work on [speed and coordination](https://pubmed.ncbi.nlm.nih.gov/24523521/) and [how kittens learn to walk](https://pubmed.ncbi.nlm.nih.gov/7589328/) informed the transitions. Amélia takes more steps to cover the same distance at walking speed because her body is smaller.

[Motion.swift](../Sources/Caldas/Motion.swift) remembers the ground position of each supporting paw during straight travel. It compensates for changes in stride length until the paw lifts, the kitten turns or the correction reaches the joint’s limit. This follows the idea behind [Footskate Cleanup for Motion Capture Editing](https://graphics.cs.wisc.edu/Papers/2002/KSG02/). Tight turns use separate weight shifts and stepping poses.

## Watch the eyes and ears

The head sways once per walking stride and nods twice. See [Head movement during walking in the cat](https://pubmed.ncbi.nlm.nih.gov/27339731/). Eye movements include short glances aligned with the steps. The timing draws on [gaze coordination with strides](https://pubmed.ncbi.nlm.nih.gov/31460673/) and [gaze shifts and fixations during walking](https://pubmed.ncbi.nlm.nih.gov/24973656/).

## Watch the other kitten

Try **Together → Affection → Touch Noses**. One kitten can approach while the other waits. The ears orient toward the partner and the tail can rise with a hooked tip. See [the social function of a raised tail](https://pubmed.ncbi.nlm.nih.gov/18930121/) and [ear and tail signals during encounters](https://pmc.ncbi.nlm.nih.gov/articles/PMC8469685/). [Company.swift](../Sources/Caldas/Company.swift) uses both head positions after the movement settles for each frame. The nose target uses the same surface and muzzle shape as the visible model.

In **Groom Ears**, one kitten lowers its head before the other starts licking. They can pause and swap roles. [Van den Bos’s observations of grooming](https://gwern.net/doc/cat/psychology/1998-vandenbos.pdf) describe the preference for the head and neck. In **Wrestle**, one leads, both pause and the other can take a turn. [A study of 105 cat encounters](https://www.nature.com/articles/s41598-022-26121-1) associated reciprocal wrestling with play. The app’s tag game also gives the follower a turn leading.

## Check a change

Run `./check.sh` on a logged-in Mac to check foot placement, all shared activities and interruptions. The nose check samples a vertex from the finished face and compares the two nose tips during the greeting. Run `./render-check.sh` to check the drawing edges and `./preview.sh .build/Kittens.mp4 --kittens` to inspect selected scenes. These checks cover specific poses and conditions. Fur can still overlap and the app does not simulate every collision.
