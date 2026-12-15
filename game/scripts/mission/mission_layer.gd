## Drop-in mission layer: the director plus its UI. A level instantiates this once and the whole
## objective chain, belt, carry and extraction HUD come with it.
class_name MissionLayer
extends Node

signal ready_for_play

@onready var director: MissionDirector = $Director
@onready var hud: MissionHud = $UI/MissionHud
@onready var debug_panel: MissionDebugPanel = $UI/DebugPanel
@onready var complete_screen: MissionCompleteScreen = $UI/MissionComplete


func _ready() -> void:
	hud.bind(director)
	debug_panel.director = director
	complete_screen.director = director
	if not director.mission_finished.is_connected(complete_screen.show_stats):
		director.mission_finished.connect(complete_screen.show_stats)
	ready_for_play.emit()
