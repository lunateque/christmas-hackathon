class_name MachineTips
extends RefCounted
## The first machine the player buys comes with three notes on the HUD card (same card as the first steps):
##   1. get in (the marker shows where it is parked)   2. fill the hopper   3. unload it at the intake hatch
## Unloaded snow goes straight into the furnace and pays acorns. Runs once per computer, like the first steps.

const TOTAL := 3
const NEXT_DELAY := 0.9

enum Step { GET_IN, FILL, UNLOAD, DONE }

var active := false
var step := Step.GET_IN
var main: Node
var machine_id := ""

var _completing := false
var _pending := ""            # bought during the first steps: the notes wait for them to end
var _unloaded := false
var _card: TutorialCard


func _init(main_node: Node) -> void:
	main = main_node


static func seen() -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(Tutorial.save_path) == OK and bool(cfg.get_value("tutorial", "machine_done", false))


static func mark_seen() -> void:
	var cfg := ConfigFile.new()
	cfg.load(Tutorial.save_path)
	cfg.set_value("tutorial", "machine_done", true)
	cfg.save(Tutorial.save_path)


## A machine was just bought. Starts the notes once (and not over the first steps).
func on_machine_bought(id: String) -> void:
	if active or seen():
		return
	if main.tutorial.active:
		_pending = id
		return
	_pending = ""
	machine_id = id
	active = true
	step = Step.GET_IN
	_completing = false
	_unloaded = false
	_card = main.hud.tutorial_card()
	if not _card.stamped.is_connected(_on_stamped):
		_card.stamped.connect(_on_stamped)


func on_unload() -> void:
	if active:
		_unloaded = true      # also closes "fill" if the player unloads before the hopper is full


func showing() -> bool:
	return active or (_card != null and _card.visible and not main.tutorial.active)


func update(_delta: float) -> void:
	if _pending != "" and not main.tutorial.active and not main.tutorial.showing() and not main.finale.done:
		on_machine_bought(_pending)
	if not active or _completing or main.shop.is_open() or main.finale.done:
		return
	var m: Machine = main.machines.get(machine_id)
	if m == null:
		return
	var item_name: String = Catalog.item(machine_id).get("name", "machine")
	var in_it: bool = main.mode == main.Mode.DRIVE and main.driving == m
	_card.set_header(tr("NEW MACHINE"))
	match step:
		Step.GET_IN:
			_card.show_step(0, TOTAL, tr("Get in the {item}").format({"item": item_name}), ["E"], tr("It is parked by the workshop"))
			if in_it:
				_complete()
		Step.FILL:
			_card.show_step(1, TOTAL, tr("Fill the hopper"), ["W"], tr("Drive through the snow"), roundf(m.hopper), m.capacity())
			if m.is_full() or _unloaded:
				_complete()
		Step.UNLOAD:
			_card.show_step(2, TOTAL, tr("Unload at the melter"), ["E"], tr("Melt snow into acorns"))
			if _unloaded:
				_complete()


## Where the HUD marker should point, or null.
func marker() -> Variant:
	if not active or _completing:
		return null
	var m: Machine = main.machines.get(machine_id)
	if m == null:
		return null
	match step:
		Step.GET_IN:
			if main.mode == main.Mode.WALK:
				return m.global_position + Vector3.UP * 2.6
		Step.UNLOAD:
			return main.world.marker("IntakeHatch").origin + Vector3.UP * 1.9
	return null


func _complete() -> void:
	_completing = true
	_card.complete()


func _on_stamped() -> void:
	if not active or not is_instance_valid(main) or not main.is_inside_tree():
		return
	await main.get_tree().create_timer(NEXT_DELAY, true, false, true).timeout
	if not active or not is_instance_valid(main) or not is_instance_valid(_card):
		return
	_completing = false
	step = (step + 1) as Step
	if step == Step.DONE:
		active = false
		_card.dismiss()
		mark_seen()
