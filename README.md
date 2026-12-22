# Global Destruction

[![Download mod](media/download-mod.svg)](https://github.com/KubaCh7/beam_crash/releases/latest/download/GlobalDestruction.zip)
[![Watch preview](media/watch-preview.svg)](https://github.com/KubaCh7/beam_crash/raw/claude/focused-goodall-igzqdg/media/destruction-preview.mp4)

[![Preview frame](media/preview.jpg)](https://github.com/KubaCh7/beam_crash/raw/claude/focused-goodall-igzqdg/media/destruction-preview.mp4)

*The preview is a Blender simulation of the target look, not in-game footage. The current mod does not bend objects and has no buildings yet.*

A BeamNG.drive mod that makes roadside objects physical. It covers street lights, traffic signals, poles, posts, signs, guardrails, fences, gates, barriers and small props on any map.

**Status: early test version.** In-game tests of v0.1.1 confirmed that the mod loads and finds objects, but some poles were still solid. v0.1.2 fixes three possible causes and has only been tested against a mock of the engine API so far. Written for BeamNG.drive 0.41.

## Install

1. Press **Download mod** above. To build it yourself, run `./build.sh` (needs LuaJIT, Node, Python and zip).
2. Put `GlobalDestruction.zip` in the `mods` folder of your BeamNG user folder. Do not unpack it.

## Use

- Load a map, then press `Ctrl+Shift+J`, or open the ESC menu and pick **Destruction** in the top bar.
- Choose **Arcade** or **Realistic**, click **Enable destruction** and unpause the game. The mod prepares the map once, so expect one short freeze. Wait for the "Destruction is ready" message.
- **Disable destruction** puts the original map objects back.
- Without the window, use the console (`~`): `globalDestruction_main.enable()`, `globalDestruction_main.setMode("realistic")`, `globalDestruction_main.disable()`.

The mode and the HUD label setting are saved. The mod itself always starts disabled.

## How it works

1. Objects are recognized by model file name, using the keywords in `mod/lua/ge/extensions/globalDestruction/config.lua`. Unknown names are recognized by size: thin and tall is a post, low and long is a fence, small is a prop.
2. When you enable the mod, it creates a fixed pool of invisible JBeam bodies. Every recognized object is replaced by a copy without collision, the original goes under the map, and the map collision is reloaded once.
3. The mod then casts rays at a sample of objects to check that the old collision is really gone. The result is shown as **Collision check**.
4. While you drive, the nearest objects borrow bodies from the pool. Nothing is spawned and no collision is reloaded. A copy follows its body when it gets hit.

## Known limitations

- Models tip, snap off and fly, but do not bend. The visible model is rigid.
- The physics body is a simple box, so sign plates and lamp arms have no collision of their own.
- 32 objects near the player are physical at once. Other recognized objects have no collision, so traffic far away can drive through them.
- Objects built into a larger model, and pieces longer than 20 m, stay static. So do trees and buildings.
- Wires do not fall with their poles.
- Recognition by size can make mistakes. Add a word to `excludedWhenGuessing` in the config to exclude a model.
- Opening the World Editor disables the mod, so a map cannot be saved with hidden objects.

## Something does not break?

After a crash the window shows **Last hit** with the model name and the reason, for example `excluded name` or `physics body did not break`. The log lists the four nearest objects in lines starting with `[GlobalDestruction] impact:`.

## Tuning keywords

**Save shape report** writes every model name on the map to `settings/globalDestruction/shapes.json` in the user folder, with the matched category. It also lists sizes. Use it to find objects that were missed.
