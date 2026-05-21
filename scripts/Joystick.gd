## Virtual joystick — bottom-left corner.
## Exposes `axis: Vector2` (normalized) for camera panning.
extends Control

var axis:       Vector2 = Vector2.ZERO
var _dragging:  bool    = false
var _touch_idx: int     = -1
var _base_center: Vector2

const DEAD_ZONE: float = 8.0

@onready var knob: Control = $Knob

func _ready() -> void:
	# Anchor bottom-left
	_base_center = size / 2.0

func _gui_input(event: InputEvent) -> void:
	# ── Touch ────────────────────────────────────────────────────────────────
	if event is InputEventScreenTouch:
		if event.pressed and not _dragging:
			_dragging  = true
			_touch_idx = event.index
			_update_knob(event.position)
		elif not event.pressed and event.index == _touch_idx:
			_release()
	elif event is InputEventScreenDrag and event.index == _touch_idx:
		_update_knob(event.position)

	# ── Mouse (desktop / web) ────────────────────────────────────────────────
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and get_rect().has_point(event.position):
				_dragging = true
				_update_knob(event.position)
			elif not event.pressed:
				_release()
	elif event is InputEventMouseMotion and _dragging:
		_update_knob(event.position)

func _update_knob(local_pos: Vector2) -> void:
	var radius: float  = size.x / 2.0
	var offset: Vector2 = local_pos - _base_center
	if offset.length() > radius:
		offset = offset.normalized() * radius
	knob.position = _base_center + offset - knob.size / 2.0
	axis = offset / radius if offset.length() > DEAD_ZONE else Vector2.ZERO

func _release() -> void:
	_dragging  = false
	_touch_idx = -1
	axis       = Vector2.ZERO
	knob.position = _base_center - knob.size / 2.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_base_center = size / 2.0
		if not _dragging and knob:
			knob.position = _base_center - knob.size / 2.0
