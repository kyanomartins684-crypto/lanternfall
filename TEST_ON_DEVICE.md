# Testing Lanternfall on a device

This file explains how to put Lanternfall on a real iPhone or iPad and what to look for. Automated simulator checks cannot replace a physical-device run.

## What you need

- A Mac with Xcode 18 or newer (Xcode 26 is fine) and a wired connection or paired device
- An iPhone or iPad on iOS/iPadOS 18 or newer
- An Apple ID added to Xcode (Xcode > Settings > Accounts) for free provisioning

## Install on the device

1. Open `Lanternfall.xcodeproj` in Xcode.
2. Select the `Lanternfall` target, then Signing & Capabilities.
3. Turn on "Automatically manage signing" and choose your personal team.
4. If Xcode reports a bundle identifier conflict, change `PRODUCT_BUNDLE_IDENTIFIER` (for example `com.yourname.lanternfall`). If you regenerate the project with XcodeGen, make the same change in `project.yml`.
5. Connect the iPhone or iPad, trust the computer, enable Developer Mode on the device if iOS asks for it, and select the device as the run destination.
6. Press Run. On first launch, trust your developer certificate in Settings > General > VPN & Device Management if the app does not open.

For simulator testing, follow `README.md`; the required simulator is an iPhone 16 Pro running iOS 18.

## Manual test checklist

Use a new Survival world with the default seed unless stated otherwise.

1. **Launch and menu**: the title screen appears in landscape; New World, Settings, saved worlds and Quit (Mac) work; create a world with a custom seed and name. Open Settings > Remap Touch & Controller Controls… and confirm all six touch buttons and all nine controller actions appear with pickers, plus the left-handed layout toggle and Reset to Defaults.
2. **Movement**: left joystick moves; dragging the view turns the camera; Jump, Sneak and Run work; the world loads around the player without falling through the ground.
3. **Mine and place**: hold Mine to break a tree log and a grass block; select a block in the quick bar and press Use to place it; confirm placed blocks persist after walking away and returning.
4. **Craft**: open Pack/Crafting; craft planks from a log; place a Workbench and craft a workbench recipe standing near it; verify station requirements for kiln/forge recipes.
5. **Survival loop**: eat Emberberry with Q or Pack > Eat; check hunger, stamina and health bars; let a Hollowling hit you at night; confirm torch light keeps Hollowlings away; die and recover the soul lantern at the death spot.
6. **Farming**: craft a hoe if needed, till soil with Use, plant Emberberry, Moonwheat or Sunroot, and watch the crop advance stages (faster near water or in rain).
7. **Lighting and weather**: check day, dusk, night and dawn; place a torch and a lumen lamp in a cave or at night; confirm the blocks light nearby terrain; verify fog, rain, snow and lumen storms fit the biome.
8. **Village and trade**: find the Tinkerfolk stilt village, talk to all four villagers, trade copper coins for items and confirm recipes unlock.
9. **Creatures and bosses**: trigger an arena beacon; check each boss has three phases; confirm The Hollow King and final Unlit lamps can be relit with Use while holding torches/lanterns; confirm The Unlit stays asleep until the other four beacons are lit; confirm the victory message after The Unlit falls.
10. **Saving**: pause, Save, force-quit the app, reopen, load the world and confirm position, inventory, time, crops and modified blocks. Check the 60-second autosave and that Save & Quit to Title lists the world.
11. **Audio and sliders**: confirm the four-chord background music loop, menu clicks and footsteps, mining, placing, hits, crafting, pickups and boss sounds are audible. Open Settings on the title screen and the Pause menu, move the Music volume and Sound volume sliders, and confirm music and effects change independently and the values are remembered after a restart. Audio is generated procedurally; no external files are used.
12. **Controllers and remapping**: connect a Bluetooth or wired game controller; left/right sticks move and look. Test the default buttons listed in the Pause menu, then remap one action to a different button in Remap Controls and confirm it takes effect and survives an app restart. Test the left-handed touch layout and a changed touch button, and confirm those also survive a restart. Reset to Defaults should restore both touch and controller layouts.
13. **Performance and thermal**: check frame rate in the Debug Menu and on the debug overlay (J) on the target device, both while standing still and while walking or sprinting into new terrain; the chunk under the player should appear first, with the rest of the area filling in without freezing the screen. Watch for overheating during long play. If the frame rate drops, note whether it happens while chunks are loading or while idle. Core CPU timings improved a lot on Mac, but the real iPhone frame rate has not been measured yet, so this item is still open.

## On-device status

This build has been compiled for macOS and iOS Simulator, and the non-UI core tests (including the performance probe, control remapping, audio loop/volume saving, the app-level save/reopen path, inventory/crafting, health/hunger and weapons/creatures) are the only automated checks that have run. On the iPhone 16 Pro iOS 18.5 simulator the app was previously installed, launched and checked on the title screen only; the automated world-loop test compiled but did not run because the simulator was shut down (the host was under heavy load from other builds). The project owner then instructed the agent to stop launching the app and simulators entirely, so no further runtime checks or screenshots were taken after the performance and remapping changes. Walking, mining, placing, crafting, saving and loading on a simulator or device, the control remapping screen itself, controller input, audio output and sliders, and the real iPhone frame rate therefore still need to be checked with the commands in `README.md` or by hand using the checklist above. **The real iPhone frame rate is not measured yet.** A physical-device run has not been performed, because no device is connected. Complete the checklist before treating the app as device-verified.
