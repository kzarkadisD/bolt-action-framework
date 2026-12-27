# Bolt Action Framework

![The example: the game's VSD as a bolt-action rifle](docs/example.jpg)

For makers of [Road to Vostok](https://store.steampowered.com/app/1963610/) weapon mods. The game has no bolt-action rifle with a removable magazine. With this framework you can make one, without writing the bolt, the hands or the animations yourself. It adds nothing to the game on its own.

**Download:** [Vostok Mods](https://vostokmods.net/mod/bolt-action-framework). Version 1.0.0, made and tested with game version 0.2.3.1 and Metro Mod Loader 3.5.0.

Your rifle gets:

- a bolt that is worked with the reload key after each shot, and an empty case that comes out with it
- magazine changes that end with the bolt when the rifle was empty
- single rounds loaded by hand through the open bolt, with or without a magazine, with the same keys as the game's M28
- hands that follow your bolt and your magazine
- softer recoil through sights, so that the picture in a scope stays visible, and a zoom of its own for your own scope
- a click on an empty chamber

It also works together with the mod ImmersiveXP.

It is not for semi-automatics, or for rifles with a built-in magazine. Build those on the game's M28.

## Making a rifle

The folder [example](example/mod/) is a complete mod of six small files that turns the game's VSD into a bolt-action rifle. Start from a copy of it.

**1. Ask for the framework** in your `mod.txt`. The mod loader then loads it first, and tells players when it is missing:

```ini
[dependencies]
required=["bolt-action-framework"]
```

**2. Build your rig on the game's `SVD_Rig.tscn`** and put your own meshes in, as for any weapon mod. Hide its `Slide`.

**3. Add your bolt below `References`:**

```
References
└─ Bolt          res://BoltAction/BoltRifle.gd, with your settings in "config"
   └─ Handle     the part that turns
```

The origin of `Bolt` has to be on the line the handle turns around. The bolt slides along Z, and `Handle` turns around Z. Meshes the player holds need `layers = 2`. The framework adds everything else when the rifle is drawn.

**4. Make a settings file** with `res://BoltAction/BoltConfig.gd`. All places are in metres on the held rifle: Z to the muzzle, Y up, X to the left.

| Setting | What it is |
|---|---|
| `knob` | The middle of the bolt's knob, with the bolt closed |
| `lift_angle`, `pull_length` | How far the handle lifts and the bolt slides |
| `wrist_roll` | Turns the wrist while it holds the knob. Below 0 is outwards, away from the grip |
| `opening`, `opening_side` | Where single rounds go in, and from which side: 0 is from above, 90 from the right |
| `round_size` | Size of the round in the hand. 1 is the game's own rifle cartridge |
| `magazine_shift` | From the VSD's magazine to yours, so that the left hand finds it |
| `iron_height` | Height of your iron sights |
| `sighted_kick`, `scoped_climb`, `scoped_drift` | Recoil through sights |
| `suppressed_muzzle` | Where smoke comes out with a suppressor. 0 leaves it to the game |
| `scope`, `scope_view`, `screen_view` | The name of your own scope and its three zoom steps. Leave `scope` empty for the game's zoom |

**5. Set these in your weapon's `.tres`:**

| Field | Value |
|---|---|
| `weaponAction` | `"Semi"`. The game treats the rifle as a semi-automatic, which is what gives it magazines |
| `slideLock` | `true` |
| `casing` | `0`. The bolt throws the case out |
| `magazineSize` | How many rounds your magazine holds |
| `reload`, `insertStart`, `insert`, `insertEnd` | The sounds of the bolt. The times of the animations match the game's `Mosin_...` sounds |
| `reloadEmpty`, `magazineAttachEmpty` | The same sounds as `reloadTactical` and `magazineAttachTactical`. The bolt's sound follows by itself |

**6. Register the weapon as usual**, and then make its animations, or the game stutters when the rifle is first drawn:

```gdscript
load("res://BoltAction/Stroke.gd").warm_up(load(DIR + "My_Rifle_Rig.tscn"))
```

## When something is wrong

If a rifle is not set up right, it stays a semi-automatic and the game's log says why, for example `[BoltAction] My_Rifle_Rig stays a semi-automatic: casing must be 0, the bolt throws the case out`.

`tools/preview.gd` draws your rifle at any moment of the bolt stroke and the reloads without starting the game, which is the quickest way to find the right settings. `tools/test_bolt.gd` plays your rifle with the game's own weapon code: every shot, reload and single round. The settings each tool needs are listed in the tool itself. They need Godot 4.6.3 and your own copy of the game.

Run the tools from an empty folder, and set `APPDATA` to a temporary folder first. Godot would otherwise use your real save folder.

Found a problem, or stuck with your rifle? Open an [issue](https://github.com/kzarkadisD/bolt-action-framework/issues), with the lines of the game's log that start with `[BoltAction]`.

## For your own scripts

`Bolt` has four signals: `shot`, `case_thrown`, `closed` and `round_loaded`.

Everything described on this page stays the same in all versions 1.x. Anything that starts with `_` can change at any time. To be sure a player's version is new enough:

```gdscript
Engine.get_meta("RTVModLib").has_mod("bolt-action-framework", "1.0.0")
```

Please don't put a copy of the framework into your own mod. Two copies would get in each other's way.

## Changes

**1.0.0**
- First version, made from the [FN Ballista](https://github.com/kzarkadisD/VostokMods/tree/main/fn-ballista)'s bolt

## Building it

```powershell
python tools/pack.py .
```

makes `build/BoltActionFramework.vmz` and `build/BoltExample.vmz`. `tools/test_setup.gd` checks the framework's messages and the example. `tools/ballista_on_framework.py` makes a test copy of the FN Ballista that uses the framework, to check changes against a finished rifle. It needs a copy of the [VostokMods](https://github.com/kzarkadisD/VostokMods) repository. No game files are included.

## Licence

[MIT](LICENSE). You can use the framework, the example and the tools in your own mods, free or not, as long as the licence text stays with them. Road to Vostok and its assets belong to their owner.
