class_name Relationship
extends RefCounted
## The marriage as a number, not as a story: love 0-100, trust, mood, the daily
## cap and the cooldowns.
##
## Love goes up with every kind act, but each kind has a cooldown of its own and
## the day has a cap, so a player cannot spam the hug button to 100. The cap is
## shared by all kinds; [method gain] returns what it actually added, so the UI
## can show the real number.
##
## A fight lowers love and trust and can make the spouse stop talking for a day
## or two. An apology, a flower or a gift repairs part of it. The spouse starts
## a kiss or a hug herself only above [constant INITIATIVE_LOVE], at most once a
## day and with a low chance, as the owner asked.

enum Mood { HAPPY, NEUTRAL, TIRED, ANGRY }

const MAX_LOVE: float = 100.0
const MAX_TRUST: float = 100.0
const DAILY_CAP: float = 12.0
const INITIATIVE_LOVE: float = 70.0
const INITIATIVE_CHANCE: float = 0.35
## Minutes a kind act has to wait before it counts again.
const COOLDOWNS: Dictionary = {
	"talk": 30.0,
	"hug": 45.0,
	"kiss": 90.0,
	"head_pat": 60.0,
	"joke": 40.0,
	"gift": 240.0,
	"flower": 240.0,
	"dinner": 180.0,
	"coffee": 120.0,
	"tv": 180.0,
	"sea": 300.0,
	"bed": 480.0,
}
## Love and trust a kind act adds before the daily cap.
const GAINS: Dictionary = {
	"talk": 3.0,
	"hug": 4.0,
	"kiss": 4.0,
	"head_pat": 2.0,
	"joke": 3.0,
	"gift": 8.0,
	"flower": 7.0,
	"dinner": 5.0,
	"coffee": 4.0,
	"tv": 4.0,
	"sea": 6.0,
	"bed": 8.0,
}

var love: float = 50.0
var trust: float = 50.0
var mood: int = Mood.NEUTRAL
## Day the daily cap was last reset.
var day: int = 1
var gained_today: float = 0.0
## Last minute each kind was used, keyed by kind. Not a day number: the clock
## runs 0-1440 and the cooldown is in game minutes.
var last_minute: Dictionary = {}
## Day the spouse said she would not talk. -1 means never.
var silent_day: int = -1
## Day the spouse last started a kiss or a hug. -1 means never.
var initiative_day: int = -1
## Number of fights fought and repairs made, for the save and the report.
var fights: int = 0
var makeups: int = 0


## Resets a new day. Called by the controller on a clock wrap.
func new_day(new_day: int) -> void:
	if new_day <= day:
		return
	day = new_day
	gained_today = 0.0
	last_minute.clear()


## True when [param kind] is off cooldown at [param minute].
func off_cooldown(kind: String, minute: float) -> bool:
	var wait := float(COOLDOWNS.get(kind, 0.0))
	var last := float(last_minute.get(kind, -100000.0))
	if last <= -1000.0:
		return true
	var delta := fposmod(minute - last, 1440.0)
	return delta >= wait


## Remaining minutes of the cooldown of [param kind], 0 when ready.
func cooldown_left(kind: String, minute: float) -> float:
	var wait := float(COOLDOWNS.get(kind, 0.0))
	if not last_minute.has(kind) or wait <= 0.0:
		return 0.0
	var delta := fposmod(minute - float(last_minute[kind]), 1440.0)
	return maxf(0.0, wait - delta)


## True when a kind act can add love right now. A silent spouse refuses talk,
## hugs and kisses; a gift still reaches her.
func can_act(kind: String, minute: float, current_day: int) -> bool:
	new_day(current_day)
	if silent_day >= current_day and kind != "gift" and kind != "flower":
		return false
	if gained_today >= DAILY_CAP:
		return false
	return off_cooldown(kind, minute)


## Adds the love and trust of [param kind]. Returns the love that was added.
##
## The cap and the cooldown are checked here too, so a caller that forgets
## [method can_act] still cannot push the number past the rules.
func gain(kind: String, minute: float, current_day: int) -> float:
	if not can_act(kind, minute, current_day):
		return 0.0
	var base := float(GAINS.get(kind, 2.0))
	var remaining := maxf(0.0, DAILY_CAP - gained_today)
	# Diminishing returns: the more love the day already gave, the smaller
	# the next gift feels.
	var factor := clampf(1.0 - gained_today / DAILY_CAP, 0.25, 1.0)
	var applied := minf(base * factor, remaining)
	love = clampf(love + applied, 0.0, MAX_LOVE)
	trust = clampf(trust + applied * 0.3, 0.0, MAX_TRUST)
	gained_today += applied
	last_minute[kind] = minute
	return applied


## A fight. [param severity] 1 is a small argument, 2 is a heavy one. Love and
## trust drop, the mood turns angry and a heavy fight makes the spouse silent
## for [param silent_days] days.
func fight(severity: int, current_day: int, silent_days: int = 1) -> void:
	fights += 1
	var scale := clampf(float(severity), 1.0, 2.0)
	love = clampf(love - 4.0 * scale, 0.0, MAX_LOVE)
	trust = clampf(trust - 6.0 * scale, 0.0, MAX_TRUST)
	mood = Mood.ANGRY
	if severity >= 2:
		# `silent_days` days count today as the first one, so two days mean
		# today and tomorrow, and the spouse talks again on the day after.
		silent_day = current_day + maxi(0, silent_days) - 1


## True while the spouse refuses to talk on [param current_day].
func is_silent(current_day: int) -> bool:
	return silent_day >= current_day


## An apology or a present after a fight. Returns false when there was nothing
## to repair.
func make_up(amount: float, current_day: int) -> bool:
	if silent_day < current_day and mood != Mood.ANGRY:
		return false
	makeups += 1
	love = clampf(love + amount, 0.0, MAX_LOVE)
	trust = clampf(trust + amount * 0.5, 0.0, MAX_TRUST)
	silent_day = -1
	mood = Mood.NEUTRAL
	return true


## True when the spouse starts a kiss or a hug herself. At most once a day,
## above [constant INITIATIVE_LOVE], with a low chance.
func initiative(current_day: int, roll: float) -> bool:
	if love < INITIATIVE_LOVE or initiative_day == current_day:
		return false
	if is_silent(current_day):
		return false
	if roll > INITIATIVE_CHANCE:
		return false
	initiative_day = current_day
	return true


## Mood for the hour: tired late at night, happy in the evening when love is
## high, neutral otherwise. A fight overrides it.
func mood_for(hour: int) -> int:
	if mood == Mood.ANGRY:
		return Mood.ANGRY
	if hour >= 23 or hour < 7:
		return Mood.TIRED
	if love >= 65.0 and hour >= 17:
		return Mood.HAPPY
	return Mood.NEUTRAL


## The mood name the dialogue conditions and the UI use.
static func mood_name(value: int) -> StringName:
	match value:
		Mood.HAPPY:
			return &"happy"
		Mood.TIRED:
			return &"tired"
		Mood.ANGRY:
			return &"angry"
	return &"neutral"


## One line for the HUD and the save screen.
func summary() -> String:
	return "♥ %d · güven %d" % [roundi(love), roundi(trust)]


func to_dict() -> Dictionary:
	return {
		"love": love,
		"trust": trust,
		"mood": mood,
		"day": day,
		"gained_today": gained_today,
		"last_minute": last_minute.duplicate(),
		"silent_day": silent_day,
		"initiative_day": initiative_day,
		"fights": fights,
		"makeups": makeups,
	}


## A relationship from a save block. Every value is clamped, so a hand-edited
## save cannot put love at 500 or a negative day.
static func from_dict(data: Variant) -> Relationship:
	var out := Relationship.new()
	if not data is Dictionary:
		return out
	var block: Dictionary = data
	out.love = clampf(float(block.get("love", out.love)), 0.0, MAX_LOVE)
	out.trust = clampf(float(block.get("trust", out.trust)), 0.0, MAX_TRUST)
	out.mood = clampi(int(block.get("mood", out.mood)), 0, Mood.size() - 1)
	out.day = maxi(1, int(block.get("day", 1)))
	out.gained_today = clampf(float(block.get("gained_today", 0.0)), 0.0, DAILY_CAP)
	out.silent_day = int(block.get("silent_day", -1))
	out.initiative_day = int(block.get("initiative_day", -1))
	out.fights = maxi(0, int(block.get("fights", 0)))
	out.makeups = maxi(0, int(block.get("makeups", 0)))
	if block.get("last_minute") is Dictionary:
		for key: Variant in (block["last_minute"] as Dictionary).keys():
			out.last_minute[str(key)] = clampf(float(block["last_minute"][key]), 0.0, 1440.0)
	return out
