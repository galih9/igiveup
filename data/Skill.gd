## Skill.gd
## A Resource that defines a single usable skill or ability.
## Skills are assigned to CharacterData.skills and used during combat.
##
## Skill Type determines the damage formula:
##   PHYSICAL — scales with attacker STR, mitigated by target STR.
##   MAGICAL  — scales with attacker INT, NOT mitigated by STR.
##   SPECIAL  — buffs/debuffs/heals; formula handled case-by-case.
##
## Target Type determines who gets hit:
##   SINGLE_ENEMY  — Player selects one specific enemy.
##   ALL_ENEMIES   — Hits every living enemy (no target selection needed).
##   RANDOM_ENEMY  — Randomly picks one living enemy (no selection needed).
class_name Skill
extends Resource

# ---------------------------------------------------------------------------
# ENUMS
# ---------------------------------------------------------------------------

## Broad category driving the damage formula and mitigation path.
enum SkillType {
	PHYSICAL,  ## STR-scaling, reduced by target STR armor.
	MAGICAL,   ## INT-scaling, bypasses STR mitigation.
	SPECIAL,   ## Healing / buffs / debuffs — handled separately.
}

## Who this skill targets when used.
enum TargetType {
	SINGLE_ENEMY,  ## User picks one enemy → shows target buttons.
	ALL_ENEMIES,   ## Hits all living enemies → no selection required.
	RANDOM_ENEMY,  ## Randomly picks one living enemy → no selection required.
}

# ---------------------------------------------------------------------------
# EXPORTED PROPERTIES
# ---------------------------------------------------------------------------

## Display name shown on skill buttons and in the combat log.
@export var skill_name: String = "Unnamed Skill"

## Short flavour description shown in the tooltip (UI can display this later).
@export var description: String = ""

## Physical, Magical, or Special.
@export var skill_type: SkillType = SkillType.PHYSICAL

## Who this skill can target.
@export var target_type: TargetType = TargetType.SINGLE_ENEMY

## The elemental/physical damage sub-type.
## Used for weakness/resistance/immunity checks.
## For SPECIAL skills (heals/buffs) this can be left at SLASH — it won't
## be used in the damage formula.
@export var damage_type: int = 0  # Stores CharacterData.DamageType as int to avoid circular deps.

## Base power value before stat scaling is applied.
##   PHYSICAL: final ≈ base_power + STR*0.5  (then mitigated by target STR)
##   MAGICAL:  final ≈ base_power * (1 + INT*0.03)
##   SPECIAL:  used as the raw heal/buff amount
@export_range(0, 999) var base_power: int = 20

## MP cost to use this skill. 0 = free (basic attacks).
@export_range(0, 999) var mp_cost: int = 0

# ---------------------------------------------------------------------------
# HELPERS
# ---------------------------------------------------------------------------

## Returns a one-character icon representing the skill type.
func get_type_icon() -> String:
	match skill_type:
		SkillType.PHYSICAL: return "⚔"
		SkillType.MAGICAL:  return "✨"
		SkillType.SPECIAL:  return "◆"
	return "?"


## Returns a one-character icon representing the target type.
func get_target_icon() -> String:
	match target_type:
		TargetType.SINGLE_ENEMY: return "🎯"
		TargetType.ALL_ENEMIES:  return "💥"
		TargetType.RANDOM_ENEMY: return "🎲"
	return "?"


## Returns true if the player must select a specific target before this
## skill can be executed (i.e., target_type is SINGLE_ENEMY).
func requires_target_selection() -> bool:
	return target_type == TargetType.SINGLE_ENEMY


## Returns a compact UI label: "⚔ Slash  🎯  0 MP"
func get_button_label() -> String:
	var mp_text: String = "%d MP" % mp_cost if mp_cost > 0 else "Free"
	return "%s %s  %s  %s" % [get_type_icon(), skill_name, get_target_icon(), mp_text]
