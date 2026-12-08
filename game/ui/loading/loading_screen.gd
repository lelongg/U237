class_name LoadingScreen
extends CanvasLayer

@onready var bar: ProgressBar = %Bar
@onready var stage_label: Label = %Stage


func show_progress(value: float, stage: String) -> void:
	bar.value = value * bar.max_value
	stage_label.text = stage
	show()
