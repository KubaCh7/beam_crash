# Global Destruction

[![Download mod](media/download-mod.svg)](https://github.com/KubaCh7/beam_crash/releases/latest/download/GlobalDestruction.zip)
[![Watch preview](media/watch-preview.svg)](https://github.com/KubaCh7/beam_crash/raw/claude/focused-goodall-igzqdg/media/destruction-preview.mp4)

[![Preview frame](media/preview.jpg)](https://github.com/KubaCh7/beam_crash/raw/claude/focused-goodall-igzqdg/media/destruction-preview.mp4)

*The preview is a Blender simulation of the target look, not in-game footage. The current mod does not bend objects and has no buildings yet.*

A BeamNG.drive mod that makes roadside objects physical. Stage 1 covers street lights, traffic signals, poles, signs and guardrails.

**Status: not yet tested in the game.** The code passes tests against a mock of the engine API and a simplified physics check. Written for BeamNG.drive 0.41.

## Install

1. Press **Download mod** above. To build it yourself, run `./build.sh` (needs LuaJIT, Node, Python and zip).
2. Put `GlobalDestruction.zip` in the `mods` folder of your BeamNG user folder. Do not unpack it.

## Use

- Load a map, then press `Ctrl+Shift+J`, or open the ESC menu and pick **Destruction** in the top bar.
- Click **Enable destruction** and choose **Arcade** or **Realistic**.
- **Disable destruction** puts the original map objects back.
- Without the window, use the console (`~`): `globalDestruction_main.enable()`, `globalDestruction_main.setMode("realistic")`, `globalDestruction_main.disable()`.

The mode and the HUD label setting are saved. The mod itself always starts disabled.

## How it works

Objects are matched by model file name, using the keywords in `mod/lua/ge/extensions/globalDestruction/config.lua`. Near the player, the original is moved underground, an invisible JBeam body takes its place, and a copy of the original model follows that body.

## Known limitations

- Models tip, snap off and fly, but do not bend. The visible model is rigid.
- The physics body is a simple box, so sign plates and lamp arms have no collision of their own.
- At most 30 objects are physical at once.
- Static collision is reloaded on every swap, which may cause a stutter on large maps.
- Guardrails modelled as one piece longer than 16 m stay static.
- Opening the World Editor disables the mod, so a map cannot be saved with hidden objects.

## Tuning keywords

**Save shape report** writes every model name on the map to `settings/globalDestruction/shapes.json` in the user folder, with the matched category. Use it to find missing keywords.
