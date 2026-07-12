## StatusEffect.gd
## A Resource that describes a single status effect instance on a character.
## Loaded onto CombatCharacter.active_effects and consulted each tick/turn.
class_name StatusEffect
extends Resource

# ---------------------------------------------------------------------------
# ENUMS
# ---------------------------------------------------------------------------

## The mechanical category of this effect.
enum EffectType {
	NONE,
	## Deals damage each turn (Fire DoT, Poison, etc.)
	DAMAGE_OVER_TIME,
	## Reduces a target stat by a percentage.
	STAT_DOWN,
	## Increases a target stat by a percentage.
	STAT_UP,
	## Applies STUN state — unit skips their next N turns.
	STUN,
	## Applies RAGED state — unit attacks randomly.
	RAGE,
	## Applies FEAR state — unit can only use support/item actions.
	FEAR,
	## Restores HP each turn.
	HEAL_OVER_TIME,
}

## Which stat this effect modifies (used for STAT_DOWN / STAT_UP).
enum AffectedStat {
	NONE,
	STR,
	AGI,
	INT,
	HP,
	MP,
}

# ---------------------------------------------------------------------------
# EXPORTED PROPERTIES
# ---------------------------------------------------------------------------

## Human-readable name shown in the combat log and UI.
@export var effect_name: String = "Unknown Effect"

## The mechanical category of this status effect.
@export var effect_type: EffectType = EffectType.NONE

## How many turns this effect remains active.
## Decrements by 1 at the end of the affected unit's turn.
@export var duration: int = 1

## Base potency value.
## For DAMAGE_OVER_TIME / HEAL_OVER_TIME: raw HP value per tick.
## For STAT_DOWN / STAT_UP: percentage modifier (e.g. 20 = 20% reduction).
@export var potency: float = 0.0

## Which stat is modified (only meaningful for STAT_DOWN/STAT_UP).
@export var affected_stat: AffectedStat = AffectedStat.NONE

## Whether this effect can be cleansed by support skills.
@export var is_cleansable: bool = true

## Icon path for UI (optional — can be left empty in prototyping).
@export var icon_path: String = ""

# ---------------------------------------------------------------------------
# RUNTIME STATE  (not exported — set at runtime)
# ---------------------------------------------------------------------------

## Reference to the CombatCharacter who inflicted this effect (for scaling).
var source_character: Object = null

# ---------------------------------------------------------------------------
# METHODS
# ---------------------------------------------------------------------------

## Returns true if the effect still has remaining duration.
func is_active() -> bool:
	return duration > 0


## Called at the end of the affected unit's turn. Returns true when expired.
func tick_duration() -> bool:
	duration -= 1
	return duration <= 0


## Returns a debug-friendly summary string.
func get_debug_string() -> String:
	return "%s [Type:%s | Dur:%d | Pot:%.1f]" % [
		effect_name,
		EffectType.keys()[effect_type],
		duration,
		potency
	]
