extends Node
## Global input hub (autoload "Controls").
##
## The HUD touch pads write the `touch_*` flags.
## This script adds the keyboard fallback, then publishes one clean input state.
## The car, the camera and the challenges only ever read the final values below.

var steer := 0.0        # -1 = full left, +1 = full right
var throttle := 0.0     # 0..1
var brake := 0.0        # 0..1 (also reverse)
var handbrake := false
var nitro := false      # true while boost is held

# Set by the touch pads in the HUD.
var touch_steer_left := false
var touch_steer_right := false
var touch_throttle := false
var touch_brake := false
var touch_handbrake := false
var touch_nitro := false


func _process(delta: float) -> void:
	# Keyboard fallback, mainly for desktop testing. The mobile HUD hides
	# these key hints; the touch pads write the touch_* flags above.
	var left: bool = touch_steer_left or Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var right: bool = touch_steer_right or Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	var gas: bool = touch_throttle or Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var back: bool = touch_brake or Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)

	handbrake = touch_handbrake or Input.is_physical_key_pressed(KEY_SPACE)
	nitro = touch_nitro or Input.is_physical_key_pressed(KEY_SHIFT)

	# Smooth steering: eases in, and auto-centers on release.
	var steer_target: float = (1.0 if right else 0.0) - (1.0 if left else 0.0)
	if steer_target == 0.0:
		steer = move_toward(steer, 0.0, delta * 9.0)
	else:
		steer = move_toward(steer, steer_target, delta * 5.5)
	throttle = 1.0 if gas else 0.0
	brake = 1.0 if back else 0.0


## Used by the HUD when the garage panel opens, so the car cannot keep driving.
func clear_touch() -> void:
	touch_steer_left = false
	touch_steer_right = false
	touch_throttle = false
	touch_brake = false
	touch_handbrake = false
	touch_nitro = false
