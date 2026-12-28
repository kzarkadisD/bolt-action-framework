extends Resource
# The settings of one bolt-action rifle, for BoltRifle.gd. All places are in metres on the held rifle, in the space of
# the game's rigs: Z to the muzzle, Y up, X to the left. The start values are the FN Ballista's.

@export_group("Bolt")
## The middle of the knob the hand holds, with the bolt closed.
@export var knob := Vector3(-0.0397, -0.014, 0.007)
## How far the handle lifts, in degrees. It turns around the Bolt node's own origin.
@export_range(0.0, 120.0) var lift_angle := 65.0
## How far the bolt slides back.
@export_range(0.02, 0.2) var pull_length := 0.095
## Turns the wrist while it holds the knob, in degrees around the barrel. Below 0 is outwards, away from the grip.
@export_range(-180.0, 180.0) var wrist_roll := -48.0

@export_group("Loading")
## Where single rounds go in.
@export var opening := Vector3(-0.02, 0.024, 0.125)
## From which side the hand comes: 0 is from above, 90 from the right.
@export_range(-90.0, 90.0) var opening_side := 30.0
## Size of the round in the hand. 1 is the game's own rifle cartridge.
@export_range(0.5, 4.0) var round_size := 1.4
## For rifles that are open at the side and closed on top: where the middle of the round is once it lies in the opening.
## The round then goes in sideways and forward into the chamber. Leave it at zero for the M28's way, straight down.
@export var round_seat := Vector3.ZERO
## From where the VSD's magazine is to where this one is, so that the left hand finds it.
@export var magazine_shift := Vector3(0.0, 0.038, -0.047)

@export_group("Aiming")
## Height of the line of sight without an optic. With an optic it is the optic's own height.
@export var iron_height := 0.068
## Recoil while aiming through a sight. With more, the picture in a magnifying scope goes black with every shot.
@export var sighted_kick := 0.1
@export var scoped_climb := 0.03
@export var scoped_drift := 0.009
## Smoke comes out here with a suppressor. 0 leaves it to the game.
@export var suppressed_muzzle := 0.0

@export_group("Own scope")
## Name of an optic with a zoom of its own. Leave it empty for the game's zoom.
@export var scope := &""
## Degrees seen through it at each of its three zoom steps. The game's are 18, 10 and 3.
@export var scope_view := Vector3(12.0, 6.0, 2.4)
## The same for the whole screen, for players who have the zoomed lens picture switched off.
@export var screen_view := Vector3(40.0, 20.0, 8.0)
