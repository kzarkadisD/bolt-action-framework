# Bolt Action Framework

![The example: the game's VSD as a bolt-action rifle](docs/example.jpg)

For makers of [Road to Vostok](https://store.steampowered.com/app/1963610/) weapon mods. The game has no bolt-action rifle with a removable magazine. With this framework you can make one, without writing the bolt, the hands or the animations yourself. It adds nothing to the game on its own.

**Download:** [Vostok Mods](https://vostokmods.net/mod/bolt-action-framework). Version 1.4.0, made and tested with game version 0.2.3.1 and Metro Mod Loader 3.5.0.

Your rifle gets:

- a bolt that is worked with the reload key after each shot, and an empty case that comes out with it
- magazine changes that end with the bolt when the rifle was empty
- single rounds loaded by hand through the open bolt, with or without a magazine, with the same keys as the game's M28
- magazine changes while the bolt is open: the bolt stays back, and loads the first round when it is closed
- inspecting while the bolt is open, with the game's own keys: the bolt stays back
- hands that follow your bolt and your magazine
- softer recoil through sights, so that the picture in a scope stays visible, and a zoom of its own for your own scope
- a click on an empty chamber

It also works together with the mods ImmersiveXP and [Mag Loader](https://vostokmods.net/mod/mag-loader) by Joni. With Mag Loader, your bolt, magazine and hands show while the player loads by hand, without anything to set up.

It is not for semi-automatics, or for rifles with a built-in magazine: the game's own M28 and Mosin already work that way.

## Making a rifle

You can build on four of the game's rifles. The hands decide which one suits yours:

| Build on | For rifles with | Where the movements come from |
|---|---|---|
| `SVD_Rig.tscn` | a pistol grip | The framework makes the whole bolt stroke. The magazine changes are the VSD's |
| `M28_Rig.tscn`, `M28_MOD_Rig.tscn`, `Mosin_Rig.tscn` | a classic wooden stock | The bolt stroke is the rifle's own. The framework adds the magazine changes |

Start from a copy of an example. [example](example/mod/) is a complete mod of a few small files that turns the game's VSD into a bolt-action rifle. [example-m28](example-m28/mod/) gives the M28 (MOD) and the Mosin a removable magazine.

![The M28 (MOD) and the Mosin with the VSD's magazine](docs/example-m28.jpg)

**1. Ask for the framework** in your `mod.txt`. The mod loader then loads it first, and tells players when it is missing:

```ini
[dependencies]
required=["bolt-action-framework"]
```

**2. Build your rig on one of these four** and put your own meshes in, as for any weapon mod. On the VSD, hide its `Slide`. On the others, hide `Bolt` and `Bolt_Handle` (on the Mosin `Handle`) if you bring your own bolt.

**3. Add your bolt below `References`:**

```
References
└─ Bolt          res://BoltAction/BoltRifle.gd, with your settings in "config"
   └─ Handle     the part that turns
└─ Magazine      only on the M28 and Mosin: a MeshInstance3D with your magazine, where it sits in the rifle
```

The origin of `Bolt` has to be on the line the handle turns around. The bolt slides along Z, and `Handle` turns around Z. Meshes the player holds need `layers = 2`. The framework adds everything else when the rifle is drawn.

On the M28 and Mosin, rounds that are seen in the magazine go into a node called `Bullets` below `Magazine`, with the two top rounds as its first two children. It can be left out.

**4. Make a settings file** with `res://BoltAction/BoltConfig.gd`. All places are in metres on the held rifle: Z to the muzzle, Y up, X to the left.

| Setting | What it is |
|---|---|
| `knob` | The middle of the bolt's knob, with the bolt closed |
| `lift_angle`, `pull_length` | How far the handle lifts and the bolt slides |
| `wrist_roll` | Turns the wrist while it holds the knob. Below 0 is outwards, away from the grip. Only for rifles built on the VSD |
| `opening`, `opening_side` | Where single rounds go in, and from which side: 0 is from above, 90 from the right |
| `round_size` | Size of the round in the hand. 1 is the game's own rifle cartridge |
| `round_seat` | Only for rifles that are open at the side and closed on top: where a single round lies once it is in the opening. It then goes in sideways and forward instead of straight down. Leave it out for the others |
| `magazine_shift` | From the VSD's magazine to yours, so that the left hand finds it |
| `iron_height` | Height of your iron sights |
| `sighted_kick`, `scoped_climb`, `scoped_drift` | Recoil through sights |
| `suppressed_muzzle` | Where smoke comes out with a suppressor. 0 leaves it to the game |
| `scope`, `scope_view`, `screen_view` | The name of your own scope and its three zoom steps. Leave `scope` empty for the game's zoom |

For the M28 and Mosin, the examples have the numbers of the rifles' own bolts and openings.

**5. Set these in your weapon's `.tres`:**

| Field | Value |
|---|---|
| `weaponAction` | `"Semi"`. The game treats the rifle as a semi-automatic, which is what gives it magazines |
| `slideLock` | `true` |
| `casing` | `0`. The bolt throws the case out |
| `magazineSize` | How many rounds your magazine holds |
| `reload`, `insertStart`, `insert`, `insertEnd` | The sounds of the bolt. The times of the animations match the game's `Mosin_...` sounds |
| `reloadEmpty`, `magazineAttachEmpty` | The same sounds as `reloadTactical` and `magazineAttachTactical`. The bolt's sound follows by itself |
| `ammoCheck` | The one of the rifle you build on, or it will not fit the movement: `SVD_Magazine_Check`, `M28_Ammo_Check` or `Mosin_Ammo_Check` |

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

Rifles built on the M28 or Mosin need `"1.1.0"`, and rifles that use `round_seat` need `"1.1.1"`. Magazine changes with the bolt open came with `"1.2.0"`, inspecting with it open with `"1.3.0"`, and Mag Loader with `"1.4.0"`.

Please don't put a copy of the framework into your own mod. Two copies would get in each other's way.

## Changes

**1.4.1**
- Fixed: with Mag Loader, the reload key put a loose round into an empty rifle when there was no loaded magazine. Single rounds now go in only with their own keys, or when you drag one onto the rifle. Every rifle on the framework gets this without a change

**1.4.0**
- New: works with Mag Loader. Loading magazines and single rounds by hand, clearing the chamber and changing magazines show your rifle's own bolt, magazine and hands. Every rifle on the framework gets this without a change

**1.3.0**
- New: with the bolt held open for single rounds, the rifle can be inspected from both sides, with the same keys as always. The bolt stays back. Every rifle on the framework gets this without a change
- `tools/preview.gd` can draw this as well

**1.2.1**
- Fixed: the inventory could not be closed for 3 to 6 seconds after a magazine was put in, taken out or swapped from the menu. It can now be closed at once, as with the game's own rifles

**1.2.0**
- New: with the bolt held open for single rounds, the reload key changes the magazine, or puts one in. The bolt stays back, and closing it loads the first round. Every rifle on the framework gets this without a change
- `tools/preview.gd` can draw this as well

**1.1.1**
- New: `round_seat`, for rifles that are open at the side and closed on top. Single rounds then go in from the side
- A scope stays clear and zoomed in while the bolt is worked, and clear while single rounds are loaded by hand
- Fixed: the inventory could not be closed after a magazine was changed from the menu
- On the M28 and Mosin, the left hand reaches for the magazine at a better moment

**1.1.0**
- New: rifles can be built on the game's M28, M28 (MOD) and Mosin as well
- Rifles made for 1.0.0 work as before

**1.0.0**
- First version, made from the [FN Ballista](https://github.com/kzarkadisD/VostokMods/tree/main/fn-ballista)'s bolt

## Building it

```powershell
python tools/pack.py .
```

makes the framework and both examples, in `build/`. `tools/test_setup.gd` checks the framework's messages and the examples. `tools/test_bolt.gd` checks a rifle's bolt and reloads. The [FN Ballista and Tikka T3](https://github.com/kzarkadisD/VostokMods) are finished rifles built on the framework, good to check changes against. No game files are included.

## Licence

[MIT](LICENSE). You can use the framework, the example and the tools in your own mods, free or not, as long as the licence text stays with them. Road to Vostok and its assets belong to their owner.
