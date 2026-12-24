extends SceneTree

const ReelIn = preload("res://game/mini_games/reel_in.gd")
const DT := 1.0 / 60.0

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	run.call_deferred()


func started(tier: String, seed_value: int) -> ReelIn:
	var game := ReelIn.new()
	game.start(tier, seed_value)
	return game


# Reels while the cable has room and eases off when it is caught or tight.
func play(game: ReelIn, limit := 30.0) -> float:
	var time := 0.0
	while not game.done and time < limit:
		var reel := game.tension < (0.35 if game.caught else 0.68)
		game.step(DT, {"b_down": reel})
		time += DT
	return time


func run() -> void:
	for tier: String in ReelIn.TIERS:
		var always_snaps := true
		var ever_done := false
		for seed_value: int in range(1, 41):
			var game := started(tier, seed_value)
			var first_snap := false
			for i: int in range(1200):
				var events := game.step(DT, {"b_down": true})
				if "snap" in events and not first_snap:
					first_snap = true
					check(game.plug == game.tier["start"] and game.tension == 0.0, "A snap returns the plug to the start with a loose cable.")
					break
				ever_done = ever_done or game.done
			always_snaps = always_snaps and first_snap
		check(always_snaps and not ever_done, "Holding B without letting go always snaps it and never finishes (level %s)." % tier)

	var idle := started("03", 4)
	for i: int in range(1200):
		idle.step(DT, {})
	check(not idle.done and idle.plug < 0.12 and idle.tension == 0.0, "Pressing nothing never finishes it.")

	var easing := started("03", 4)
	for i: int in range(30):
		easing.step(DT, {"b_down": true})
	var tight: float = easing.tension
	var in_at: float = easing.plug
	for i: int in range(30):
		easing.step(DT, {})
	check(easing.tension < tight and easing.plug < in_at and easing.plug > in_at - 0.05, "Letting go loosens the cable and the plug slips back only a little.")

	var slack := started("03", 4)
	var easy := started("03", 4)
	for g: ReelIn in [slack, easy]:
		for i: int in range(60):
			g.step(DT, {"b_down": true})
	var before: float = slack.tension
	for i: int in range(20):
		slack.step(DT, {"a_down": true})
		easy.step(DT, {})
	check(slack.tension < easy.tension and slack.tension < before, "A gives slack faster than easing off.")
	var guarded := started("03", 4)
	var snapped := false
	for i: int in range(600):
		var near: bool = guarded.tension > 0.85
		snapped = snapped or "snap" in guarded.step(DT, {"b_down": not near, "a_down": near})
	check(not snapped, "Pressing A when about to snap saves the cable.")

	var times: Array[float] = []
	for tier: String in ReelIn.TIERS:
		for seed_value: int in range(1, 21):
			var game := started(tier, seed_value)
			var time := play(game)
			check(game.done and game.snaps == 0, "Reeling carefully finishes without a snap (level %s, seed %d)." % [tier, seed_value])
			times.append(time)
	check(times.min() > 2.5 and times.max() < 8.0, "A careful try takes a few seconds (%.1f to %.1f)." % [times.min(), times.max()])
	var finished := started("03", 4)
	play(finished)
	check("done" not in finished.step(DT, {"b_down": true}) and finished.edge() == "good", "A finished cable stays finished.")

	var a := started("03", 77)
	var b := started("03", 77)
	var other := started("03", 78)
	var same := true
	var differs := false
	for i: int in range(1200):
		var input := {"b_down": i % 90 < 50}
		a.step(DT, input)
		b.step(DT, input)
		other.step(DT, input)
		same = same and a.caught == b.caught and is_equal_approx(a.tension, b.tension) and is_equal_approx(a.plug, b.plug)
		differs = differs or a.caught != other.caught
	check(same and differs, "The catches repeat for the same seed and differ between seeds.")

	var hard := started("03", 4)
	var soft := started("03", 4)
	for i: int in range(3):
		check(not soft.easier, "No help is given before the third snap.")
		for n: int in range(400):
			if "snap" in soft.step(DT, {"b_down": true}):
				break
	check(soft.easier and soft.snaps == 3, "Three snaps in a row make it a little easier.")
	var assisted := started("03", 4)
	for i: int in range(3):
		for n: int in range(400):
			if "snap" in assisted.step(DT, {"b_down": true}):
				break
	for i: int in range(1800):
		assisted.step(DT, {"b_down": true})
	check(assisted.easier and not assisted.done, "Assistance does not let a continuous B hold complete the cable.")
	for i: int in range(30):
		assisted.step(DT, {})
	play(assisted)
	check(assisted.done, "After easing, an assisted cable can still be completed.")
	for g: ReelIn in [hard, soft]:
		g.caught = false
		g._until_change = 100.0
		g.tension = 0.0
		for i: int in range(30):
			g.step(DT, {"b_down": true})
	check(soft.tension < hard.tension, "Eased cables tighten more slowly.")
	soft.step(DT, {})
	play(soft)
	check(soft.done and soft.snaps == 0, "An eased cable can be finished and the count starts again.")

	var steady := started("03", 4)
	steady.tension = 0.9
	check(steady.plug_jitter(0.37, true) == 0.0 and steady.plug_jitter(0.37, false) != 0.0, "Reduced motion replaces the tremble with a steady cable.")

	var easy_tier: Dictionary = ReelIn.TIERS["03"]
	var hard_tier: Dictionary = ReelIn.TIERS["05"]
	check(hard_tier["tight"][1] > easy_tier["tight"][1] and hard_tier["caught"][1] > easy_tier["caught"][1], "Level 05 catches harder than level 03.")
	print("REEL_IN_TEST_COMPLETE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)
		print("FAIL: " + label)
