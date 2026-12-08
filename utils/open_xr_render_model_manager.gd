extends OpenXRRenderModelManager

@onready var fb_render_model: OpenXRFbRenderModel = get_parent().get_node_or_null("OpenXRFbRenderModel")

func _ready() -> void:
	render_model_added.connect(_on_render_model_added)
	render_model_removed.connect(_on_render_model_removed)


func _on_render_model_added(_render_model) -> void:
	if fb_render_model:
		fb_render_model.visible = false


func _on_render_model_removed(_render_model) -> void:
	# just in case we lose the OpenXR render model for some reason
	if fb_render_model:
		fb_render_model.visible = true
