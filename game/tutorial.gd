class_name Tutorial
extends RefCounted
## First steps for a new player, one task at a time on the HUD note. Each task closes by doing it:
##   1. fill the bucket   2. carry it to the snow melter   3. load the snow melter   4. look at the tower clock (T)
##   5. buy a better tool
## main.gd calls update() every frame and reports the bucket on the belt, the look at the clock and purchases.
## It runs once per computer: when it is done (or the player already has progress) it never shows again.

static var save_path := "user://tutorial.cfg"    # tests point it elsewhere
const TOTAL := 5
const START_DELAY := 1.2      # seconds of looking at the town before the first note slides in
const NEXT_DELAY := 0.9       # the done note stays this long with its seal before the next one

enum Step { DIG, CARRY, BELT, CLOCK, BUY, DONE }

var active := false
var step := Step.DIG
var main: Node

var _wait := START_DELAY
var _completing := false
var _bought := false
var _placed := false          # a bucket went on the belt (also while note 2 was still stamping)
var _card: TutorialCard


func _init(main_node: Node) -> void:
	main = main_node


static func seen() -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(save_path) == OK and bool(cfg.get_value("tutorial", "done", false))


static func mark_seen() -> void:
	var cfg := ConfigFile.new()
	cfg.load(save_path)      # keep the other notes' marks
	cfg.set_value("tutorial", "done", true)
	cfg.save(save_path)


func start(delay := START_DELAY) -> void:
	active = true
	step = Step.DIG
	_wait = delay
	_completing = false
	_bought = false
	_placed = false
	_card = main.hud.tutorial_card()
	_card.set_header(tr("FIRST STEPS"))
	if not _card.stamped.is_connected(_on_stamped):
		_card.stamped.connect(_on_stamped)


## The player put a bucket on the belt.
func on_bucket_placed() -> void:
	if not active or step < Step.CARRY or step > Step.BELT:
		return
	_placed = true
	if step == Step.BELT and not _completing:
		_complete()


## The camera reached the tower clock (T held).
func on_clock_looked() -> void:
	if active and step == Step.CLOCK and showing() and not _completing and not main.finale.done:
		_complete()


## The player bought something (the step closes when the shop is closed, so the seal is seen).
func on_purchase() -> void:
	if active and step == Step.BUY:
		_bought = true


## Is the note on screen (the regular objective hides meanwhile)?
func showing() -> bool:
	# the last note still slides away after the tutorial ends: the objective waits for it
	return (active and _wait <= 0.0) or (_card != null and _card.visible)


func update(delta: float) -> void:
	if not active or main.finale.done:
		return
	if _wait > 0.0:
		_wait -= delta
		return
	if _completing or main.shop.is_open():
		return
	var p: Progress = main.progress
	var carried: float = main.carried_load()
	var total := TOTAL - 1 if main.is_online() else TOTAL
	match step:
		Step.DIG:
			var cap := float(p.bucket_capacity())
			_card.show_step(0, total, tr("Fill your bucket"), ["LMB"], tr("Dig the Mouse King's snow"), roundf(p.bucket), cap)
			if p.bucket_full():
				_complete()
		Step.CARRY:
			_card.show_step(1, total, tr("Carry it to the melter"), [], tr("Follow the marker"))
			if carried <= 0.0:
				step = Step.DIG          # snow dropped on the way: start again quietly
			elif _placed or (not main.world.is_inside(main.player.global_position) and main._near("IntakeHatch", main.HATCH_RANGE)) \
					or main.world.is_inside(main.player.global_position):
				_complete()
		Step.BELT:
			_card.show_step(2, total, tr("Load the snow melter"), ["E"], tr("Melt snow into acorns"))
			if _placed:
				_complete()
			elif carried <= 0.0:
				step = Step.DIG
		Step.CLOCK:
			_card.show_step(3, total, tr("Look at the clock tower"), ["T"], tr("Beat the Mouse King by midnight"))
			if main.is_online():    # online there is no T view: close cleanly if reached directly
				_complete()
		Step.BUY:
			var target := _cheapest()
			if target == "":        # everything is bought already
				_complete()
				return
			var buy_idx := total - 1
			var price := Catalog.price(target)
			var item_name: String = Catalog.item(target).get("name", "tool")
			if _bought:
				_complete()
			elif p.acorns < price:
				_card.show_step(buy_idx, total, tr("Buy the {item}").format({"item": item_name}), [], tr("Earn acorns bucket by bucket"), p.acorns, price)
			else:
				_card.show_step(buy_idx, total, tr("Buy the {item}").format({"item": item_name}), ["E"], tr("Talk to Drosselmeyer"), price, price)


## Where the marker should point for this task, or null to leave it to the game.
func marker() -> Variant:
	if not showing() or _completing:
		return null
	match step:
		Step.CARRY:
			return main.world.marker("IntakeHatch").origin + Vector3.UP * 1.9
		Step.BELT:
			return main.world.marker("IntakeHatch").origin + Vector3.UP * 1.9
		Step.BUY:
			if _cheapest() != "" and main.progress.acorns >= Catalog.price(_cheapest()):
				return main.world.marker("ShopCounter").origin + Vector3.UP * 1.4
	return null


func _cheapest() -> String:
	var best := ""
	var best_price := 1 << 30
	for it in Catalog.shop_items():
		var id: String = it["id"]
		if Catalog.is_consumable(id):
			continue
		var price := Catalog.price(id)
		if price > 0 and price < best_price and not main.progress.has(id):
			best = id
			best_price = price
	return best


func _complete() -> void:
	_completing = true
	_card.complete()


func _on_stamped() -> void:
	if not active or not is_instance_valid(main) or not main.is_inside_tree():
		return
	var delay := 0.45 if (main.is_online() and main.is_blitz()) else NEXT_DELAY
	await main.get_tree().create_timer(delay, true, false, true).timeout
	if not active or not is_instance_valid(main) or not is_instance_valid(_card):
		return
	_completing = false
	step = (step + 1) as Step
	if step == Step.CLOCK and main.is_online():
		step = Step.BUY
	if step == Step.DONE:
		active = false
		_card.dismiss()
		Audio.play("town_bells")
		mark_seen()
