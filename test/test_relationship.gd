extends GutTest
## The marriage math: the daily cap, the cooldowns, the fights and the save.
## These numbers drive the menu buttons, so they are pinned here.


func test_a_kind_act_adds_love_once() -> void:
	var bond := Relationship.new()
	var before := bond.love
	var added := bond.gain("hug", 600.0, 1)
	assert_gt(added, 0.0, "the hug adds love")
	assert_almost_eq(bond.love, before + added, 0.01, "the love went up by that much")
	assert_eq(bond.gain("hug", 620.0, 1), 0.0, "the same hug is on cooldown")


func test_the_daily_cap_stops_the_hug_spam() -> void:
	var bond := Relationship.new()
	var minute := 400.0
	var total := 0.0
	for kind: String in ["talk", "hug", "kiss", "head_pat", "joke", "dinner", "coffee"]:
		total += bond.gain(kind, minute, 1)
		minute += 30.0
	assert_lte(total, Relationship.DAILY_CAP + 0.01, "the day gave no more than the cap")
	assert_almost_eq(bond.gained_today, total, 0.01, "the spent cap is recorded")


func test_the_second_day_resets_the_cap() -> void:
	var bond := Relationship.new()
	bond.gain("gift", 100.0, 1)
	assert_gt(bond.gained_today, 0.0, "the gift counts")
	bond.new_day(2)
	assert_eq(bond.gained_today, 0.0, "the new day starts clean")
	assert_eq(bond.day, 2, "the day is kept")


func test_a_heavy_fight_makes_the_spouse_silent() -> void:
	var bond := Relationship.new()
	var love := bond.love
	bond.fight(2, 4, 2)
	assert_lt(bond.love, love, "the love dropped")
	assert_eq(bond.mood, Relationship.Mood.ANGRY, "the mood is angry")
	assert_true(bond.is_silent(4), "silent on the day of the fight")
	assert_true(bond.is_silent(5), "still silent the next day")
	assert_false(bond.is_silent(6), "the two days are over")
	assert_false(bond.can_act("hug", 600.0, 5), "a hug does not reach a silent spouse")
	assert_true(bond.can_act("gift", 601.0, 5), "a gift still reaches her")


func test_an_apology_ends_the_silence() -> void:
	var bond := Relationship.new()
	bond.fight(2, 3)
	assert_true(bond.is_silent(3), "silent after the fight")
	assert_true(bond.make_up(6.0, 3), "the apology is accepted")
	assert_false(bond.is_silent(3), "the spouse talks again")
	assert_eq(bond.mood, Relationship.Mood.NEUTRAL, "the mood is back to normal")


func test_the_initiative_needs_love_time_and_luck() -> void:
	var bond := Relationship.new()
	bond.love = 80.0
	assert_true(bond.initiative(1, 0.1), "high love and a lucky roll start it")
	assert_false(bond.initiative(1, 0.1), "only once a day")
	assert_true(bond.initiative(2, 0.1), "the next day can start it again")
	var low := Relationship.new()
	low.love = 40.0
	assert_false(low.initiative(1, 0.0), "low love never starts it")


func test_a_relationship_round_trips_through_a_dictionary() -> void:
	var bond := Relationship.new()
	bond.love = 77.0
	bond.trust = 63.0
	bond.fight(1, 2)
	bond.last_minute["hug"] = 321.0
	var copy := Relationship.from_dict(bond.to_dict())
	assert_almost_eq(copy.love, bond.love, 0.01, "love came back")
	assert_almost_eq(copy.trust, bond.trust, 0.01, "trust came back")
	assert_eq(copy.silent_day, bond.silent_day, "silence came back")
	assert_almost_eq(float(copy.last_minute["hug"]), 321.0, 0.01, "the cooldown came back")


func test_a_broken_save_block_is_clamped() -> void:
	var copy := Relationship.from_dict({"love": 500.0, "trust": -20.0, "mood": 99, "day": -3})
	assert_almost_eq(copy.love, Relationship.MAX_LOVE, 0.01, "love is clamped")
	assert_almost_eq(copy.trust, 0.0, 0.01, "trust is clamped")
	assert_eq(copy.mood, Relationship.Mood.size() - 1, "the mood is a real one")
	assert_eq(copy.day, 1, "the day is at least one")
	assert_eq(Relationship.from_dict("broken").love, 50.0, "a bad value gives the default")
