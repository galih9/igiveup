## CharacterData.gd
## A custom Resource that stores all IMMUTABLE base stats for a character
## (both player and enemy). This is the "template" — in-combat mutable
## state lives on CombatCharacter.gd, not here.
##
## Usage: Create .tres files in the editor (e.g. hero_knight.tres) and
## assign them to CombatCharacter nodes.
class_name CharacterData
extends Resource

# ---------------------------------------------------------------------------
# ENUMS
# ---------------------------------------------------------------------------

## Defines the elemental/physical attack and affinity categories.
## These are used for weakness/resistance matching in the damage pipeline.
enum DamageType {
	## ── PHYSICAL ──────────────────────────────────────────────────────────
	## Mitigated by STR-based armor reduction.
	SLASH,
	BLUNT,
	PIERCE,
	## ── MAGICAL ───────────────────────────────────────────────────────────
	## Amplified by the attacker's INT stat.
	FIRE,
	ELECTRO,
	WIND,
	## ── SPECIAL ───────────────────────────────────────────────────────────
	## Buffs, debuffs, and unique ultimates — not mitigated normally.
	BUFF,
	DEBUFF,
	ULTIMATE,
}

## Broad category used by the damage formula to select the right mitigation path.
enum DamageCategory {
	PHYSICAL,  ## Slash, Blunt, Pierce
	MAGICAL,   ## Fire, Electro, Wind
	SPECIAL,   ## Buff, Debuff, Ultimate
}

## The team this character belongs to. Determines tie-breaker priority
## and friendly-fire rules.
enum TeamAffinity {
	PLAYER,
	ENEMY,
}

# ---------------------------------------------------------------------------
# IDENTITY
# ---------------------------------------------------------------------------

## Display name used in logs and UI.
@export var character_name: String = "Unnamed"

## Which side of combat this character is on.
@export var team: TeamAffinity = TeamAffinity.PLAYER

# ---------------------------------------------------------------------------
# BASE STATS
# ---------------------------------------------------------------------------

## Maximum hit points.
@export_range(1, 9999) var max_hp: int = 100

## Maximum magic points (resource for skills).
@export_range(0, 999) var max_mp: int = 50

## STRENGTH — governs physical armor mitigation.
## Formula: physical_damage_taken = raw_damage / (1 + STR * 0.02)
@export_range(1, 99) var str_stat: int = 10

## AGILITY — governs AP accumulation speed, starting AP, and evasion.
## AP per tick = agility. Starting AP = agility * 2 (capped at 99).
## Evasion: each point gives ~0.5% base evasion vs targeted attacks.
@export_range(1, 99) var agi_stat: int = 10

## INTELLIGENCE — amplifies magic damage, healing volume, and debuff duration.
## Magic damage multiplier = 1.0 + (INT * 0.03)
## Healing multiplier      = 1.0 + (INT * 0.025)
## Debuff duration bonus   = floor(INT / 10) extra turns
@export_range(1, 99) var int_stat: int = 10

# ---------------------------------------------------------------------------
# AFFINITIES
# ---------------------------------------------------------------------------

## Types this character takes DOUBLE damage from (1.5× multiplier).
## Populate in the editor using the DamageType enum integer values.
@export var weaknesses: Array[int] = []

## Types this character takes HALF damage from (0.5× multiplier).
@export var resistances: Array[int] = []

## Types this character is completely immune to (0× multiplier).
@export var immunities: Array[int] = []

# ---------------------------------------------------------------------------
# ROLE / JOB
# ---------------------------------------------------------------------------

## The Role resource equipped to this character.
## Can be null for enemies that have no role.
@export var active_role: Resource = null  # Will be typed as Role once that class exists.

## All skills this character can use during their turn.
## Index 0 is treated as the "basic attack" — 0 MP cost, always available.
## Enemy AI cycles through available skills automatically.
@export var skills: Array[Skill] = []

# ---------------------------------------------------------------------------
# HELPER METHODS
# ---------------------------------------------------------------------------

## Returns the DamageCategory for a given DamageType.
## Used by the damage formula to pick the right mitigation path.
static func get_damage_category(damage_type: DamageType) -> DamageCategory:
	match damage_type:
		DamageType.SLASH, DamageType.BLUNT, DamageType.PIERCE:
			return DamageCategory.PHYSICAL
		DamageType.FIRE, DamageType.ELECTRO, DamageType.WIND:
			return DamageCategory.MAGICAL
		_:
			return DamageCategory.SPECIAL


## Returns true if this character has a weakness to the given damage type.
func has_weakness(damage_type: DamageType) -> bool:
	return int(damage_type) in weaknesses


## Returns true if this character has a resistance to the given damage type.
func has_resistance(damage_type: DamageType) -> bool:
	return int(damage_type) in resistances


## Returns true if this character is immune to the given damage type.
func has_immunity(damage_type: DamageType) -> bool:
	return int(damage_type) in immunities


## Calculates the starting AP for this character (capped at 99).
func get_starting_ap() -> int:
	return min(agi_stat * 2, 99)


## Returns a formatted debug string of all base stats.
func get_debug_string() -> String:
	return "[%s] HP:%d MP:%d STR:%d AGI:%d INT:%d" % [
		character_name, max_hp, max_mp, str_stat, agi_stat, int_stat
	]
