class_name FovVignette
extends MeshInstance3D
## Darkens the edges of the view (field-of-view restriction) to reduce motion sickness.
## PlayerRig creates it under the XRCamera3D. `restriction` runs from 0 (clear) to 1 (tunnel vision).
## It closes quickly when movement starts and opens gently when it stops.

## Preloaded (not loaded by a path string) so the exporter always packs the shader into the APK.
const SHADER: Shader = preload("res://player/smooth/fov_vignette.gdshader")

## Clear half-angle (rad) at rest. Just past the corners of a Quest's view, so nothing is darkened.
@export var aperture_open := 1.3
## Clear half-angle (rad) at full restriction.
@export var aperture_closed := 0.55
@export var feather := 0.3
## How fast the view closes / opens (exponential rate per second).
@export var tighten_rate := 8.0
@export var relax_rate := 2.5

## The aperture currently shown (radians).
var aperture := 1.3

var _material: ShaderMaterial


func _ready() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.3  # encloses both eyes; the near clip plane is much closer than this
	sphere.height = 0.6
	sphere.radial_segments = 24
	sphere.rings = 12
	mesh = sphere
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	_material.render_priority = 100  # draw over everything, including head-locked text
	_material.set_shader_parameter("feather", feather)
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 16.0  # never cull the sphere while the head is inside it
	aperture = aperture_open
	_apply()


func target_aperture(restriction: float) -> float:
	return lerpf(aperture_open, aperture_closed, clampf(restriction, 0.0, 1.0))


## Move the shown aperture toward the one for `restriction`.
func apply_restriction(restriction: float, delta: float) -> void:
	var target := target_aperture(restriction)
	var rate := tighten_rate if target < aperture else relax_rate
	aperture = lerpf(aperture, target, 1.0 - exp(-rate * delta))
	_apply()


## How far toward full tunnel vision the view currently is (0..1).
func current_restriction() -> float:
	return clampf((aperture_open - aperture) / (aperture_open - aperture_closed), 0.0, 1.0)


func _apply() -> void:
	# Hide the sphere entirely when fully open: no overdraw cost at rest.
	visible = aperture < aperture_open - 0.01
	if _material != null:
		_material.set_shader_parameter("aperture", aperture)
